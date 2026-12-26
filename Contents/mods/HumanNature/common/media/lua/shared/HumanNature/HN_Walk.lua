-- Human Nature: walking and doors.
--
-- Read from the 42.23 jar:
--  * IsoZombie:pathToLocation(x, y, z) starts the engine pathfinder. Vanilla's own
--    debug menu walks a selected zombie this way (DebugContextMenu.lua).
--  * But pathToLocation picks the straight-line state (WalkTowardState) whenever the
--    line to the target looks clear (IsoGameCharacter.pathToAux), and
--    WalkTowardState.enter sends a useless zombie straight back to ZombieIdleState.
--    PathFindState has no such check. So after every walk order we force the
--    pathfinder state: bPathfind = true, not moving. ProjectSurvivors does the same.
--    (v0.1.3 test: walkers sat in ZombieIdleState 2-6 tiles from goals with no door.)
--  * The engine opens doors on the path only for non-zombies:
--    PathFindBehavior2.update calls checkDoorHoppableWindow only when the walker is
--    not an IsoZombie. So a zombie body walks into a closed door and stops.
--    Human Nature opens doors itself, one tile ahead of the body.
--  * Opening a door: see openDoor() below. IsoDoor.ToggleDoor throws for a zombie body
--    after opening (42.23), so IsoDoor goes through ToggleDoorSilent plus the missing
--    updates. Vanilla's canBeOpenFromInside needs an IsoPlayer, so a locked door stays
--    shut for a body even from inside (only hoppable half doors unlock).
--    Choosing a route, a locked door counts only if it is an interior door (a room on
--    both sides); the walk then finds it locked and logs it.
--  * IsoGridSquare:getDoorTo(other) returns the door between two squares, or nil.
--  * In game (v0.1.1 test) a body whose only way to the goal led through a closed door
--    never moved: it stayed in ZombieIdleState. The zombie pathfinder treats a closed
--    door as a wall and gives up. So a walk through a door goes in two legs: first to
--    the square on the near side of the door (the "via" point), open the door, then on
--    to the goal. A walk that stalls looks for a closed door toward the goal and does
--    the same.
--
-- Call rate:
--  * step() runs for each walking NPC every brain pass (every 15 frames, about 4 times
--    a second at 60 FPS, 2 at 30 FPS). That is fast enough to open a door one tile
--    ahead before a walking body (about 1 tile a second) reaches it. Cost per pass: up
--    to 6 square lookups and 6 door lookups per walking NPC. Idle NPCs cost nothing.
--  * progress() runs once a second (every 4th pass) for stuck checks.
--  * Windows (Bootstrap 2): IsoWindow:ToggleWindow(chr) opens a window for any
--    character and clears its lock; only a perma-locked, destroyed or barricaded window
--    stays shut, and a zombie opening one sets off no house alarm. Each update a moving
--    zombie checks the tile ahead (IsoZombie.tryThump) and climbs an open or smashed
--    window itself, in PathFindState too. So windows are handled like doors: walk to the
--    near side, open it, walk on. A perma-locked window is smashed (Joe's call), unless
--    it is invincible.
--  * Low fences: a moving zombie that bumps a hoppable fence climbs it by itself
--    (IsoMovingObject.checkHitHoppable). Nothing to do here but walk.
--  * Stairs: for a goal on another floor, walk to the stairs on this floor first (going
--    up) or to the landing at the top of the stairs (going down), then on to the goal.
--    ProjectSurvivors does the same. findStairsVia() runs on a walk order or when stuck:
--    (2r+1)^2 squares, r = 15: 961.
--  * findDoorRoute() runs only when a spawn or test command asks for it.
--  * findWayThrough() runs only when a walk is stuck (at most once per 3 s per NPC).
--  * planHop() (v0.1.14, route map step 2) runs when a walk is stuck, when a survivor
--    has just stepped through a planned door or window, and (v0.1.45) once on every
--    walk order. Never on a timer.
--  * v0.1.45, planning before the first step. Joe's test: a survivor sent into the
--    next room walked to the wall nearest the goal, stood there, and only then went
--    round by the open door they could see all along. The game's route for a zombie
--    body goes through anything a zombie can bang on (windows, shut doors), so the
--    "route" led to a window and stopped; the room-and-door plan only ran after that.
--    Now a walk order whose goal is in another place than the body (another room, or
--    inside against outside) is planned first. Same place: two to six calls and no
--    plan. A building not mapped yet is mapped then (a few rooms per pass, once per
--    session); the survivor waits for it, at most Walk.PLAN_WAIT_MS, except when
--    fleeing: then they set off at once and turn for the door when the map is ready.
--    While waiting, step() asks once per brain pass (~4/s) whether the map is built:
--    a few lookups, for about half a second per new building.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Move = require "HumanNature/HN_Move"
local RouteMap = require "HumanNature/HN_RouteMap"
local Sense = require "HumanNature/HN_Sense"
local Know = require "HumanNature/HN_Know"
local Outside = require "HumanNature/HN_Outside"
local Body = require "HumanNature/HN_Body"

local Walk = {}
HN.Walk = Walk

Walk.ARRIVE_D2 = 1.0      -- within 1 tile of the goal tile center = arrived
-- Stuck = (a) not moving at all for 3 s, or (b) no step of 1 tile closer to the goal
-- in 20 s. v0.1.4 counted under 0.25 tiles a second as stuck, but bodies walk at
-- zombie speed (about 0.2-0.4 tiles a second in the test) and two gave up 2 tiles
-- short while still walking.
Walk.STUCK_MOVE_D2 = 0.0025 -- moved less than 0.05 tiles in a second = not moving
Walk.STUCK_SECONDS = 3    -- 3 progress checks without moving = stuck
Walk.ORDER_GRACE_MS = 100  -- a walk order is not judged "the game gave up" in the very pass that gave it
Walk.PROGRESS_STEP = 1.0  -- tiles closer to the goal that count as progress
Walk.NO_PROGRESS_MS = 20000
Walk.MAX_RETRIES = 3      -- re-path this many times, then give up
-- v0.1.9 test: a long walk looped for minutes (out a door, back in, out again): every
-- new leg reset the retries, and the same door kept looking useful. A walk now tries at
-- most Walk.MAX_PICKS other ways through in all, and never the same one twice.
Walk.MAX_PICKS = 5
-- v0.1.10 test (strip mall, store to store): "never the same one twice" shut the open
-- door, so the only ways left were windows to smash, and the survivor smashed one with
-- an open door 4-6 tiles away. A way through already used now costs more instead of
-- being shut: Walk.COST_REUSE more for each earlier use, and Walk.COST_BACK more for the
-- one just crossed (going straight back is the back-and-forth). Walk.MAX_PICKS still
-- ends a walk that keeps failing.
Walk.COST_REUSE = 8
Walk.COST_BACK = 20
-- The game gave up when the body stands idle (not moving, not climbing) and the leg's
-- target is still more than 1.5 tiles away. That is a sure failure, so it counts as
-- stuck after 1 still second instead of 3 (v0.1.9 test: "decision making is slow").
Walk.FAIL_D = 1.5
Walk.PLAN_WAIT_MS = 3000  -- longest wait for a building's map before just walking

-- Returns door object and whether it is open, or nil when obj is not a door.
local function asDoor(obj)
    if obj == nil then return nil, false end
    if instanceof(obj, "IsoDoor") then return obj, obj:IsOpen() end
    if instanceof(obj, "IsoThumpable") and obj:isDoor() then return obj, obj:IsOpen() end
    return nil, false
end

-- Worth trying at all: not barricaded, obstructed or destroyed.
local function canTry(door)
    if door:isBarricaded() or door:isObstructed() or door:isDestroyed() then return false end
    return true
end

-- For choosing a route through the door between squares a and b.
-- (v0.1.79, Joe: "why did she plan the west way when she didn't know the door was
-- locked yet?") Until now this read the lock from the game, so a locked door was struck
-- from a plan before anyone had touched it. A lock can't be seen. Now only what can be
-- seen counts here (boards, something in the way, a broken door); whether it opens is
-- found out at the door, and remembered (below).
local function routeDoor(door, a, b)
    return canTry(door)
end
Walk.routeDoor = routeDoor

-- For the debug commands and the in-game door check only (findDoorRoute): they need a
-- door that will open, so here the lock is read. Never used to plan a survivor's walk.
local function opensNow(door, a, b)
    if not canTry(door) then return false end
    local locked = door:isLocked() or door:isLockedByKey()
    if not locked and instanceof(door, "IsoThumpable") and door:isLockedByPadlock() then locked = true end
    if not locked then return true end
    if door:getProperties() ~= nil and door:getProperties():has("forceLocked") then return false end
    return a:getRoom() ~= nil and b:getRoom() ~= nil
end

-- Closed door between two squares, or nil.
local function closedDoorBetween(a, b)
    if a == nil or b == nil then return nil end
    local door, open = asDoor(a:getDoorTo(b))
    if door ~= nil and not open then return door end
    return nil
end

-- Closed, unbroken window between two squares, or nil. An open or smashed window is
-- climbable as it is.
local function closedWindowBetween(a, b)
    if a == nil or b == nil then return nil end
    local w = a:getWindowTo(b)
    if w == nil or w:IsOpen() or w:isDestroyed() then return nil end
    return w
end

-- A window a survivor can open. Barricaded windows are never used (plan).
local function routeWindow(w)
    return not w:isBarricaded() and not w:isDestroyed() and not w:isPermaLocked()
end

-- A window locked for good that could be smashed. Joe (Dec 17): smashing isn't banned,
-- it has a weight that grows with the zombies around, so a survivor only smashes when
-- no cheaper way through is near. Later this weight is where "is the loot behind it
-- worth the zombies it will bring" gets decided.
local function smashable(w)
    return not w:isBarricaded() and not w:isDestroyed() and w:isPermaLocked() and not w:isInvincible()
end
Walk.smashable = smashable

-- Route costs in extra tiles (pathfinding plan, "Route costs"; starting values to tune).
Walk.COST_OPEN_DOOR = 0       -- open door: the game walks through it
Walk.COST_DOOR = 2            -- closed, unlocked door
Walk.COST_OPEN_WINDOW = 6     -- open or smashed window: a slower climb
Walk.COST_GLASS = 6           -- extra for a smashed window with glass still in the frame
                              -- (Joe, Dec 17: cuts; removing the glass comes later as an action)
Walk.COST_WINDOW = 8          -- closed window: open it, then climb
Walk.COST_SMASH = 30          -- window locked for good: loud, draws zombies
Walk.COST_PER_ZOMBIE = 3      -- added to a smash for each zombie ...
Walk.ZOMBIE_RADIUS = 6        -- ... within this many tiles of the window

-- The weight of smashing the window on the edge at (x, y, z): the cost and the zombie
-- count. Reads the shared zombie scan (HN_Flee), never the world.
-- (v0.1.110) This is the baseline, one ordinary careful person, and the one place a
-- trait changes it later (Joe: "it depends on the person"): somebody bold breaks in
-- sooner, somebody careful keeps looking for a door. rec: whose trouble it is (not
-- read yet).
function Walk.smashCost(x, y, z, rec)
    -- (HN_Flee requires this file, so it is looked up here, at call time, not at load)
    local Flee = require "HumanNature/HN_Flee"
    local n = Flee.countNear(x + 0.5, y + 0.5, z, Walk.ZOMBIE_RADIUS)
    return Walk.COST_SMASH + Walk.COST_PER_ZOMBIE * n, n
end
-- (v0.3.10, seen in game: on her way to stand watch, somebody smashed a window of their own house) A
-- window of the house they live in, or of your base when they are of yours, is not broken: they wait, or
-- go another way. Running for their life they do not ask. Hook: Walk.oursHook(rec, building id).
Walk.oursHook = nil
function Walk.ours(rec, x, y, z)
    if rec == nil or HN.RT == nil or HN.RT.walk == nil or HN.RT.walk[rec.id] ~= nil and HN.RT.walk[rec.id].fleeing then return false end
    if rec.home == nil and Walk.oursHook == nil then return false end
    local cell = getCell()
    for i = 0, 2 do
        local sq = cell:getGridSquare(x - (i == 1 and 1 or 0), y - (i == 2 and 1 or 0), z)
        local b = sq ~= nil and sq:getBuilding() or nil
        local def = b ~= nil and b:getDef() or nil
        local id = def ~= nil and def:getIDString() or nil
        if id ~= nil and (rec.home ~= nil and rec.home.b == id or Walk.oursHook ~= nil and Walk.oursHook(rec, id) == true) then return true end
    end
    return false
end
Walk.routeWindow = routeWindow

-- Closed door or window between a and b, with its kind ("door" / "window").
local function closedCrossing(a, b)
    local d = closedDoorBetween(a, b)
    if d ~= nil then return d, "door" end
    local w = closedWindowBetween(a, b)
    if w ~= nil then return w, "window" end
    return nil, nil
end

-- Per-NPC walk state lives in memory only (not saved). The goal is saved in the record.
function Walk.newState()
    return { lastX = 0, lastY = 0, still = 0, retries = 0, doorsOpened = 0, bad = nil,
             windowsOpened = 0, windowsSmashed = 0, bestD = nil, bestAt = 0, climbing = nil }
end

-- Walks to the via point when there is one, else to the goal.
local function issuePath(body, rec, st)
    if rec.goalX == nil and rec.viaX == nil then return end -- nothing to walk to
    if st ~= nil then Move.leg(st) end
    if st ~= nil and st.detour ~= nil then
        -- walking round a fence: to the gap first (see "Fences" above Walk.step)
        local d = st.detour
        if d.n == 1 then body:pathToLocation(d.ax, d.ay, d.z) else body:pathToLocation(d.bx, d.by, d.z) end
    elseif rec.viaX ~= nil then
        body:pathToLocation(rec.viaX, rec.viaY, rec.viaZ or rec.goalZ)
    else
        body:pathToLocation(rec.goalX, rec.goalY, rec.goalZ)
    end
    body:setVariable("bPathfind", true)
    body:setMoving(false)
end

-- Record-only part of an order: usable before the body exists (spawn while the world
-- is still settling). viaX/viaY/viaZ are optional; viaZ defaults to the goal floor.
function Walk.setGoal(rec, x, y, z, viaX, viaY, viaZ)
    rec.goalX = math.floor(x)
    rec.goalY = math.floor(y)
    rec.goalZ = math.floor(z)
    rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
    if viaX ~= nil then
        rec.viaX = math.floor(viaX)
        rec.viaY = math.floor(viaY)
        rec.viaZ = math.floor(viaZ or z)
    end
end

-- Fresh progress tracking (new walk, rebuilt body, or a new leg).
local function resetProgress(st)
    st.orderAt = HN.now() -- a new order: see ORDER_GRACE_MS
    st.still = 0
    st.retries = 0
    st.bestD = nil
    st.bestAt = HN.now()
end

local cancelSmash -- defined with the window smash code below
local roundVia -- defined with the round-a-building code, above Walk.planHop
local crossingOpen -- defined above the stuck info

-- Goal on another floor and no via point yet: head for the stairs first.
-- (v0.2.69, Joe's log: a survivor in a motel office, sent upstairs, stood at a shut
-- window until she gave up, nine rooms in a row. The stairs were outside, round the
-- corner from the office door.) The stairs were handed over as the next stop and that
-- was all: the walk to them was never planned over rooms and doors, so it was left to
-- the game's route for a zombie body, which goes through anything a zombie can bang
-- on. Now the stairs found for this floor are kept for the walk (st.stairs: x, y, z,
-- and done once she stands at them), and Walk.planHop plans the way to them as it
-- plans the way to any goal: by the doors she knows, round the building outside.
-- Call rate: as before (a walk order to another floor, or stuck with no stop set);
-- the search for stairs is now made once per floor of a walk, not again when stuck.
local function addStairsVia(body, rec, st)
    local z = math.floor(body:getZ())
    if rec.viaX ~= nil or rec.goalZ == z then return end
    local s = st ~= nil and st.stairs or nil
    if s ~= nil and s.z == z and not s.done then
        rec.viaX, rec.viaY, rec.viaZ = s.x, s.y, z
        return
    end
    local vx, vy = Walk.findStairsVia(body, rec.goalX, rec.goalY, rec.goalZ, 15)
    if vx ~= nil then
        rec.viaX, rec.viaY, rec.viaZ = vx, vy, z
        if st ~= nil then st.stairs = { x = vx, y = vy, z = z } end
        HN.log(Store.fullName(rec) .. " heads for the stairs at " .. vx .. "," .. vy .. " first")
    else
        if st ~= nil then st.stairs = nil end
        HN.log(Store.fullName(rec) .. " found no stairs to floor " .. rec.goalZ .. " within 15 tiles")
    end
end

-- Is the next stop the stairs themselves (and not a door on the way to them)?
local function stairsNext(rec, st)
    local s = st.stairs
    return s ~= nil and rec.viaX == s.x and rec.viaY == s.y and rec.viaZ == s.z
end

-- why: what the order is for, for the movement log ("send here", "flee", ...).
-- Plan over rooms and doors before the first step (see the header). hold: stand and
-- wait while a building's map is being built. Returns true when the walk is waiting
-- and no walk order should be given yet.
local function planFirst(body, rec, st, hold)
    st.planWait = nil
    -- (the caller's own way through is left alone; the way to the stairs is planned)
    if rec.viaX ~= nil and not stairsNext(rec, st) then return false end
    if HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true) ~= "wait" then return false end
    st.planWait = HN.now()
    st.planHold = hold
    return hold
end

-- (v0.1.114) Walk.wakeHook (set by the goals): someone asleep who is given any walk
-- (fleeing, stepping aside, an order) gets up off the bed first. One compare otherwise.
Walk.wakeHook = nil
Walk.keepBad = nil
-- (v0.1.120) Walk.downHook (set by HN_Bump): someone lying where they fell keeps the
-- walk for when they are up. One compare otherwise.
Walk.downHook = nil
-- (v0.2.3) Walk.swingHook (set by HN_Fight): someone in the middle of a shove keeps
-- the walk for when the shove is done. One compare otherwise.
Walk.swingHook = nil
Walk.rideHook = nil -- (v0.3.42, set by HN_Ride) fn(rec) -> true: they sit in a car, and walk nowhere
function Walk.go(body, rec, st, x, y, z, viaX, viaY, why)
    if Walk.rideHook ~= nil and Walk.rideHook(rec) == true then return end
    st.turn = nil -- (v0.3.2: waiting at a door, HN_Turns: that was for the old walk)
    if st.pwait ~= nil then st.pwaitTurn = true end -- (waiting for a friend: stood still again, HN_Pace)
    if st.swinging and Walk.swingHook ~= nil and HN.tryOnce("walk.swing", Walk.swingHook, body, rec, st, x, y, z, viaX, viaY, why) == true then return end
    if st.down ~= nil and Walk.downHook ~= nil and HN.tryOnce("walk.down", Walk.downHook, body, rec, st, x, y, z, viaX, viaY) == true then return end
    if (st.asleep or (st.goal ~= nil and st.goal.lying ~= nil)) and Walk.wakeHook ~= nil then -- (v0.2.102: or lying down awake, ill)
        HN.tryOnce("walk.wake", Walk.wakeHook, body, rec, st) end
    cancelSmash(body, st)
    Walk.setGoal(rec, x, y, z, viaX, viaY)
    Move.order(rec, st, x, y, z, why)
    resetProgress(st)
    st.bad = Walk.keepBad -- (v0.2.104: nil but for a walk that goes on from the next square)
    st.cross = nil
    st.picks = 0
    st.used = nil
    st.lastCross = nil
    st.planned = nil
    st.farLeg = nil
    st.mapWait = nil
    st.detour, st.fenceAt, st.fpx, st.fpy = nil, nil, nil, nil
    st.again = nil
    st.round, st.noRound = nil, nil
    st.from, st.replanning, st.leaving, st.leavingFrom = nil, nil, nil, nil
    st.nearX, st.nearY = nil, nil
    st.lapX, st.lapY = nil, nil
    st.lap, st.lapN, st.lapTo, st.noExplore, st.explore, st.lookM, st.lookI, st.anyWay, st.leavingL = nil, nil, nil, nil, nil, nil, nil, nil, nil
    st.out, st.outNo, st.lapGo = nil, nil, nil
    st.lastX = body:getX()
    st.lastY = body:getY()
    st.stairs = nil
    HN.tryOnce("walk.stairsVia", addStairsVia, body, rec, st)
    if planFirst(body, rec, st, why ~= "flee") then return end
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

-- Re-issue the saved goal (after a body is rebuilt).
function Walk.resume(body, rec, st)
    cancelSmash(body, st)
    if rec.goalX == nil then return end
    resetProgress(st)
    st.lastX = body:getX()
    st.lastY = body:getY()
    if planFirst(body, rec, st, true) then return end
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

local function stop(rec)
    rec.goalX = nil
    rec.goalY = nil
    rec.goalZ = nil
    rec.viaX = nil
    rec.viaY = nil
    rec.viaZ = nil
end

-- (v0.2.97) The walk is called off and they stand where they are.
function Walk.halt(body, rec)
    stop(rec)
    if body:getCurrentSquare() ~= nil then body:setVariable("bPathfind", false) end
end

-- Door sound, as vanilla plays it ("WoodDoor" + "Open" and so on), from the body.
local function doorSound(door, body, what)
    body:getEmitter():playSoundImpl(door:getSoundPrefix() .. (what or "Open"), door)
end

-- (v0.1.77) A locked door tried and found locked: the rattle a player makes (42.23
-- IsoDoor.TriggerLockedDoor: the door's own "Locked" sound from the character, and the
-- door's hit shake). Only the sound zombies can't hear as a noise, as for a player.
-- Runs once per locked door per walk (the door is then marked bad for the walk).
local function rattle(door, body)
    doorSound(door, body, "Locked")
    if RenderEffectType ~= nil and RenderEffectType.Hit_Door ~= nil then
        door:setRenderEffect(RenderEffectType.Hit_Door, true)
    end
end

-- (v0.1.77) The player's rule for a locked door (42.23 IsoDoor.canBeOpenFromInside):
-- standing indoors, in the room on either side of the door, it unlocks, unless the door
-- is marked forceLocked. Vanilla gives this to players only; survivors follow the
-- player's rules (Joe's call, 2026-12-18). Two room lookups, only at a locked door.
-- Standing indoors, in the room on either side of the door.
local function roomSide(door, body)
    local here = body:getCurrentSquare()
    local room = here ~= nil and here:getRoom() or nil
    if room == nil then return false end
    local sq = door:getSquare()
    if sq == nil then return false end
    if sq:getRoom() == room then return true end
    -- (v0.1.82, Joe's log: a survivor inside a shop could not unlock its front door)
    -- The game's rule compares the room with the square the door stands on and the
    -- square across its edge (getOppositeSquare). Until now this asked
    -- getOtherSideOfDoor(body), which for someone indoors is the far side from them:
    -- the street. A front door stands on the outside square, so neither square was
    -- their room and the door stayed locked. The square across the edge is worked out
    -- here: a door sits on the north or west edge of its square.
    local ox, oy = sq:getX(), sq:getY()
    if door:isNorth() then oy = oy - 1 else ox = ox - 1 end
    local other = getCell():getGridSquare(ox, oy, sq:getZ())
    return other ~= nil and other:getRoom() == room
end

local function fromInside(door, body)
    if door:getProperties() ~= nil and door:getProperties():has("forceLocked") then return false end
    return roomSide(door, body)
end
Walk.fromInside = fromInside

-- Opens a closed door for a body. Returns true when it opened, or false and a reason.
-- 42.23 jar: IsoDoor.ToggleDoor ends by calling isLocalPlayer() on the character cast
-- to IsoPlayer, so for a zombie body it opens the door and then throws (v0.2.1 test:
-- one logged NullPointerException per door). So for an IsoDoor we make the same checks
-- vanilla makes for a non-player, flip it with ToggleDoorSilent (what Bandits Week One
-- uses), then do the parts ToggleDoorSilent skips: neighbor recalc, pathfinder update
-- (setSquareChanged), the redraw and the sound. IsoThumpable.ToggleDoor (player-built
-- doors) has no such call and is used as is.
-- (v0.1.77, Joe's test: survivors stood at double doors and gates) Double doors and most
-- gates are four pieces: IsoDoor.toggleDoubleDoor(door, true) is the call ToggleDoor
-- itself makes for them, after IsoDoor.isDoubleDoorObstructed; it takes no character,
-- so nothing throws, and it moves every piece and tells the pathfinder. Garage doors
-- stay shut: the game's check for a car in the way is not open to Lua.
-- Locked: indoors a survivor unlocks it as a player does (fromInside), otherwise they
-- rattle it and it stays shut.
local function openDoor(door, body)
    if not canTry(door) then return false, "barricaded or blocked" end
    if instanceof(door, "IsoThumpable") then
        door:ToggleDoor(body)
        if door:IsOpen() then return true end
        return false, "locked"
    end
    if IsoDoor.getGarageDoorIndex(door) ~= -1 then return false, "a garage door (not handled yet)" end
    local locked = (door:isLocked() or door:isLockedByKey()) and not door:isHoppable()
    if locked then
        if not fromInside(door, body) then
            HN.tryOnce("walk.rattle", rattle, door, body)
            return false, "locked"
        end
        door:setLocked(false)
        door:setLockedByKey(false)
    end
    if IsoDoor.getDoubleDoorIndex(door) ~= -1 then
        if IsoDoor.isDoubleDoorObstructed(door) then return false, "something is in the way of the double door" end
        IsoDoor.toggleDoubleDoor(door, true)
        if not door:IsOpen() then return false, "stuck" end
        HN.tryOnce("walk.doorSound", doorSound, door, body)
        return true
    end
    door:ToggleDoorSilent()
    if not door:IsOpen() then return false, "stuck" end
    local sq = door:getSquare()
    sq:RecalcAllWithNeighbours(true)
    sq:setSquareChanged()
    door:invalidateRenderChunkLevel(256)
    HN.tryOnce("walk.doorSound", doorSound, door, body)
    return true
end

-- (v0.1.93, flee-plan.md stage 3) Shutting a door behind them: openDoor the other way
-- round, with the game's checks for a non-player (something in the doorway: it stays
-- open) and the "Close" sound. Garage doors are not shut. Returns true when it shut.
-- Runs once per hiding (a handful of game calls).
local function closeDoor(door, body)
    if door == nil or not door:IsOpen() then return door ~= nil end
    if door:isObstructed() or door:isDestroyed() then return false end
    if instanceof(door, "IsoThumpable") then
        door:ToggleDoor(body)
        return not door:IsOpen()
    end
    if IsoDoor.getGarageDoorIndex(door) ~= -1 then return false end
    if IsoDoor.getDoubleDoorIndex(door) ~= -1 then
        if IsoDoor.isDoubleDoorObstructed(door) then return false end
        IsoDoor.toggleDoubleDoor(door, true)
        if door:IsOpen() then return false end
        HN.tryOnce("walk.doorSound", doorSound, door, body, "Close")
        return true
    end
    door:ToggleDoorSilent()
    if door:IsOpen() then return false end
    local sq = door:getSquare()
    sq:RecalcAllWithNeighbours(true)
    sq:setSquareChanged()
    door:invalidateRenderChunkLevel(256)
    HN.tryOnce("walk.doorSound", doorSound, door, body, "Close")
    return true
end
Walk.closeDoor = closeDoor

-- (v0.1.94, Joe's hide test: "he didn't shut the door behind him") The open door
-- between indoors and outdoors nearest (x, y), within r tiles, or nil: the door they
-- really came in by. (The planned one was locked; they used the one beside it, and
-- the planned one, already shut, was "shut" again.) At most (2r+1)^2 squares, 4
-- edges each; once per hiding.
function Walk.openDoorOut(x, y, z, r)
    local cell = getCell()
    local cx, cy = math.floor(x), math.floor(y)
    local best, bestD2, bx, by = nil, nil, nil, nil
    for dx = -r, r do
        for dy = -r, r do
            local sq = cell:getGridSquare(cx + dx, cy + dy, z)
            if sq ~= nil and sq:getRoom() ~= nil then
                for k = 1, 4 do
                    local nx, ny = cx + dx, cy + dy
                    if k == 1 then nx = nx - 1 elseif k == 2 then nx = nx + 1 elseif k == 3 then ny = ny - 1 else ny = ny + 1 end
                    local nb = cell:getGridSquare(nx, ny, z)
                    if nb ~= nil and nb:getRoom() == nil then
                        local door = asDoor(sq:getDoorTo(nb))
                        if door ~= nil and door:IsOpen() then
                            local d2 = dx * dx + dy * dy
                            if best == nil or d2 < bestD2 then best, bestD2, bx, by = door, d2, cx + dx, cy + dy end
                        end
                    end
                end
            end
        end
    end
    return best, bx, by
end

-- (v0.1.93, Joe: "lock it from inside without a key, that's vanilla right?") Yes: the
-- game's own lock action (ISLockDoor, 42.23) lets a player with no key lock a door
-- while standing on a square that isn't outdoors, unless the door has a custom lock
-- (mod data CustomLock). It sets "locked by key" on the door and on every piece of a
-- double door, and plays the door's "Lock" sound. The same here. Returns true when
-- locked. Once per hiding.
local function lockDoor(door, body)
    if door == nil or door:IsOpen() then return false end
    if door:isLockedByKey() then return true end
    local here = body:getCurrentSquare()
    if here == nil or here:has(IsoFlagType.exterior) then return false end
    local md = door:getModData()
    if md ~= nil and md.CustomLock then return false end
    door:setLockedByKey(true)
    if instanceof(door, "IsoDoor") and IsoDoor.getDoubleDoorIndex(door) ~= -1 then
        for i = 1, 4 do
            local part = IsoDoor.getDoubleDoorObject(door, i)
            if part ~= nil and part ~= door then part:setLockedByKey(true) end
        end
    end
    HN.tryOnce("walk.doorSound", doorSound, door, body, "Lock")
    return true
end
Walk.lockDoor = lockDoor
Walk.asDoor = asDoor

local function windowProblem(w)
    if w:isBarricaded() then return "barricaded" end
    if w:isPermaLocked() then return "locked for good and can't be broken" end
    if w:isDestroyed() then return "broken" end
    return "stuck"
end

-- Smashing a window that is locked for good (Joe's call), with the player's own swing.
-- 42.23: a player's smash runs SmashWindowState, which zombie bodies don't have, and
-- the player's default smash rule is Bob_WindowSmash at speed 0.8 with its hit at 35%.
-- So the body stops (bPathfind off, not moving: the zombie action group then goes to
-- idle), faces the window and sets HNSmash; our rules idle/HN_HumanSmashWindow.xml and
-- pathfind/HN_HumanSmashWindowWalk.xml play Bob_WindowSmash while HNSmash is true. The
-- rule's SetVariable events set HNSmashHit at the hit and clear HNSmash at the end
-- (vanilla handles SetVariable for any character and any name). At the hit:
-- IsoWindow.smashWindow() (smash sound, a noise zombies hear at radius 10-20, house
-- alarm, pathfinder update) and addBrokenGlass(body), the same two calls the vanilla
-- tutorial makes. When the swing ends the walk goes on through the broken window.
-- If the hit never comes (rule not loaded) the window breaks after 3 s anyway and the
-- log says the animation did not play; if the end never comes, the walk goes on 2.5 s
-- after the hit.
-- Call rate: updateSmash() runs on brain passes (~4/s) only while a survivor is
-- smashing (about 2 s per window): two animation-variable reads.
Walk.SMASH_HIT_TIMEOUT_MS = 3000
Walk.SMASH_END_TIMEOUT_MS = 2500 -- after the hit: the rest of the swing

local function startSmash(w, body, rec, st, x, y)
    if w:isInvincible() then return false end
    st.smash = { w = w, x = x, y = y, t = HN.now(), hit = false }
    body:setVariable("bPathfind", false)
    body:setMoving(false)
    body:faceLocation(x + 0.5, y + 0.5)
    body:setVariable("HNSmashHit", false)
    body:setVariable("HNSmash", true)
    HN.dlog(Store.fullName(rec) .. " starts smashing the window at " .. x .. "," .. y)
    return true
end

-- Drops a smash in progress (new walk order or rebuilt body). Declared above Walk.go.
function cancelSmash(body, st)
    if st.smash == nil then return end
    st.smash = nil
    if body ~= nil then
        body:setVariable("HNSmash", false)
        body:setVariable("HNSmashHit", false)
    end
end
Walk.cancelSmash = cancelSmash

local function updateSmash(body, rec, st)
    local sm = st.smash
    local now = HN.now()
    if not sm.hit then
        local signal = body:getVariableBoolean("HNSmashHit")
        if not signal and now - sm.t < Walk.SMASH_HIT_TIMEOUT_MS then return end
        sm.hit = true
        sm.hitAt = now
        sm.w:smashWindow()
        sm.w:addBrokenGlass(body)
        if sm.w:isDestroyed() then
            st.windowsSmashed = st.windowsSmashed + 1
            local note = ""
            if not signal then note = "; the smash animation did not play" end
            HN.log(Store.fullName(rec) .. " smashed a window at " .. sm.x .. "," .. sm.y .. " (it was locked for good" .. note .. ")")
        else
            if st.bad == nil then st.bad = {} end
            st.bad[sm.w] = true
            HN.log(Store.fullName(rec) .. " can't open the window at " .. sm.x .. "," .. sm.y .. ": it did not break")
        end
        return
    end
    -- let the swing finish, then walk on
    if body:getVariableBoolean("HNSmash") and now - sm.hitAt < Walk.SMASH_END_TIMEOUT_MS then return end
    cancelSmash(body, st)
    if rec.goalX ~= nil then
        resetProgress(st)
        issuePath(body, rec, st)
    end
end

-- A door or window that would not open is not tried again on this walk (no rattling it
-- 4 times a second). Each one is logged once per walk with the reason. adjacent: the
-- body stands right next to it (a window is smashed only from there).
-- allowSmash: this window is the way chosen, so a window locked for good is smashed.
-- Passing by, such a window is left alone and not marked, so it can still be chosen.
-- nx, ny: the square on the near side (x, y is the far side), to remember a door by.
local function tryOpen(obj, kind, body, rec, st, x, y, adjacent, allowSmash, nx, ny)
    if st.smash ~= nil then return false end
    if nx ~= nil and adjacent then
        -- (v0.1.84) standing at it: if it leads outside it is a way they know now
        local c0, z0 = getCell(), math.floor(body:getZ())
        local s1, s2 = c0:getGridSquare(nx, ny, z0), c0:getGridSquare(x, y, z0)
        if s1 ~= nil and s2 ~= nil and (s1:getRoom() == nil) ~= (s2:getRoom() == nil) then Know.learnWay(rec, nx, ny, x, y, z0) end
    end
    if st.bad ~= nil and st.bad[obj] then return false end
    local why
    if kind == "window" then
        if smashable(obj) then
            if allowSmash and adjacent then
                startSmash(obj, body, rec, st, x, y)
                return false
            end
            -- (v0.1.80) A window locked for good looks like any other window, so the
            -- first time a survivor stands at one they try it, find it won't open, and
            -- remember that (Walk.remember, a game hour). It is not marked bad for this
            -- walk: once they know, it can still be chosen for a smash, the last resort.
            if adjacent and nx ~= nil and Know.knownShut(rec, nx, ny, x, y, math.floor(body:getZ())) == 0 then
                Know.remember(rec, nx, ny, x, y, math.floor(body:getZ()), true)
                HN.log(Store.fullName(rec) .. " tries the window at " .. x .. "," .. y .. ": it won't open")
            end
            return false
        end
        if routeWindow(obj) then
            obj:ToggleWindow(body)
            if obj:IsOpen() then
                st.windowsOpened = st.windowsOpened + 1
                HN.log(Store.fullName(rec) .. " opened a window at " .. x .. "," .. y)
                return true
            end
        end
        why = windowProblem(obj)
        if nx ~= nil then Know.remember(rec, nx, ny, x, y, math.floor(body:getZ()), true) end
    else
        local ok
        ok, why = openDoor(obj, body)
        if ok then
            st.doorsOpened = st.doorsOpened + 1
            st.lastOpened = obj -- (v0.1.98) they found it shut: "leave as found" shuts it again
            HN.log(Store.fullName(rec) .. " opened a door at " .. x .. "," .. y)
            if nx ~= nil and rec.shut ~= nil then Know.forget(rec, nx, ny, x, y, math.floor(body:getZ())) end
            return true
        end
        -- (v0.1.79) remembered for a game hour. Locked, tried from where a survivor
        -- can't unlock it: only "not from out here". Anything else: not at all.
        if nx ~= nil then
            local forGood = true
            if why == "locked" then
                if instanceof(obj, "IsoThumpable") then
                    local here = body:getCurrentSquare()
                    forGood = here ~= nil and here:getRoom() ~= nil
                else
                    -- (v0.1.81) locked even from the room side, where it should
                    -- unlock: it won't open at all. (Until now this asked fromInside,
                    -- which says no for such a door, so it was filed as "not from out
                    -- here" and tried again from inside on every walk.)
                    forGood = roomSide(obj, body)
                end
            end
            Know.remember(rec, nx, ny, x, y, math.floor(body:getZ()), forGood)
        end
    end
    if st.bad == nil then st.bad = {} end
    st.bad[obj] = true
    HN.log(Store.fullName(rec) .. " can't open the " .. kind .. " at " .. x .. "," .. y .. ": " .. tostring(why))
    return false
end

-- A door or window that lets a body through now: open, or a smashed window.
function crossingOpen(obj, kind)
    if kind == "door" then return obj:IsOpen() end
    return (obj:IsOpen() or obj:isDestroyed()) and not obj:isBarricaded()
end

-- State name and tiles to goal, for stuck lines (only logged when stuck).
local function stuckInfo(body, rec)
    local state = HN.tryOnce("walk.stateName", function() return body:getCurrentStateName() end)
    local d = math.floor(math.sqrt(HN.dist2(body:getX(), body:getY(), rec.goalX + 0.5, rec.goalY + 0.5)) + 0.5)
    return "at " .. math.floor(body:getX()) .. "," .. math.floor(body:getY()) .. ", state " .. tostring(state) .. ", " .. d .. " tiles from the goal"
end

local function sign(v)
    if v > 0 then return 1 end
    if v < 0 then return -1 end
    return 0
end

-- Open a closed door or window the body is about to walk through: any of the 4 neighbors that
-- is closer to the goal, plus one more tile straight ahead on the main axis.
local function openDoorsAhead(body, rec, st)
    local cur = body:getCurrentSquare()
    if cur == nil then return end
    local cell = getCell()
    local cx, cy, cz = cur:getX(), cur:getY(), cur:getZ()
    local gx, gy = rec.goalX, rec.goalY
    -- (v0.2.69) a goal on another floor: "ahead" is toward the next stop on this one
    -- (a door, a corner, the stairs), not toward the spot under the goal: out of the
    -- office and on her way round it, she opened the door she had just shut behind her
    if rec.goalZ ~= cz and rec.viaX ~= nil and (rec.viaZ or cz) == cz then gx, gy = rec.viaX, rec.viaY end
    local here = HN.dist2(cx, cy, gx, gy)
    -- 4 neighbors
    local nb = cell:getGridSquare(cx + 1, cy, cz)
    if nb ~= nil and HN.dist2(cx + 1, cy, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx + 1, cy, true, nil, cx, cy) end
    end
    nb = cell:getGridSquare(cx - 1, cy, cz)
    if nb ~= nil and HN.dist2(cx - 1, cy, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx - 1, cy, true, nil, cx, cy) end
    end
    nb = cell:getGridSquare(cx, cy + 1, cz)
    if nb ~= nil and HN.dist2(cx, cy + 1, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx, cy + 1, true, nil, cx, cy) end
    end
    nb = cell:getGridSquare(cx, cy - 1, cz)
    if nb ~= nil and HN.dist2(cx, cy - 1, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx, cy - 1, true, nil, cx, cy) end
    end
    -- one tile further on the main axis
    local ax, ay = gx - cx, gy - cy
    local sx, sy = 0, 0
    if math.abs(ax) >= math.abs(ay) then sx = sign(ax) else sy = sign(ay) end
    if sx ~= 0 or sy ~= 0 then
        local a = cell:getGridSquare(cx + sx, cy + sy, cz)
        local b = cell:getGridSquare(cx + sx * 2, cy + sy * 2, cz)
        local d, k = closedCrossing(a, b)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx + sx * 2, cy + sy * 2, false, nil, cx + sx, cy + sy) end
    end
end

-- (v0.1.87) On a walk round a building or round to look, the way may lead through a
-- garden gate (Outside.find counts a shut gate as a door to open). Open one that is
-- right in front of the body, toward (tx, ty): a shut door with open ground on both
-- sides, on one of the 4 squares next to it that is nearer the stop. Doors of the
-- building itself are left alone: walking along a wall is no reason to open them.
-- Call rate: brain passes (~4/s) for a survivor on such a leg: 4 squares, and a door
-- lookup for those of them that are nearer the stop and outside.
local GX, GY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
local function openGateAhead(body, rec, st, tx, ty)
    local cur = body:getCurrentSquare()
    if cur == nil or cur:getRoom() ~= nil then return end
    local cell = getCell()
    local cx, cy, cz = cur:getX(), cur:getY(), cur:getZ()
    local here = HN.dist2(cx, cy, tx, ty)
    for d = 1, 4 do
        local nx, ny = cx + GX[d], cy + GY[d]
        if HN.dist2(nx, ny, tx, ty) < here then
            local nb = cell:getGridSquare(nx, ny, cz)
            if nb ~= nil and nb:getRoom() == nil then
                local door = closedDoorBetween(cur, nb)
                if door ~= nil then tryOpen(door, "door", body, rec, st, nx, ny, true, nil, cx, cy) end
            end
        end
    end
end

-- Climb states, and the variable that holds how the climb is going.
local CLIMBS = { ClimbOverFenceState = "ClimbFenceOutcome", ClimbThroughWindowState = "ClimbWindowOutcome" }

-- Fences: climb, or walk round (v0.1.48; pathfinding plan, "The fence worth-it check").
-- Joe's test: a survivor hopped a low fence when walking round its end was 3 tiles
-- further. The game walks a zombie body over any low fence in its way and there is no
-- setting for that, so the choice is made here, a tile or two before the fence:
--  * A hop costs Walk.COST_FENCE (4) tiles of walking. Walking round costs the extra
--    tiles it adds, counted double while fleeing (plan: danger and hurry flip it).
--    The cheaper one wins; a tie goes to walking round (quieter).
--  * The way round is looked for along the fence line, Walk.FENCE_LOOK (8) tiles each
--    way: the first spot with no fence, no wall, no window and no shut door. Extra
--    tiles are straight lines: body to the gap, through it, on to where the walk was
--    heading, less the straight line there.
--  * Walking round is two short walks: to the near side of the gap, then through it.
--    Then the walk goes on as before. If it gets stuck on the way, the detour is
--    dropped and the fence is climbed after all.
-- Call rate: fenceCheck() runs on brain passes (~4/s) for a walking survivor: one time
-- read, three position reads and at most 3 squares looked at (the two tiles ahead the
-- way they are moving, and the tile beside). It must be this often: a walker covers a
-- tile in a second or less, and the choice has to be made before the fence is
-- touched. The look along the fence (up to 16 squares, about 5 calls each) runs only
-- when a fence is found ahead, and then not again for Walk.FENCE_AGAIN_MS.
Walk.COST_FENCE = 4
Walk.FENCE_LOOK = 8
Walk.FENCE_AGAIN_MS = 3000
Walk.DETOUR_D2 = 0.36     -- within 0.6 tiles of a detour point = there

-- A low fence on the edge between (x, y) and (x + dx, y + dy). A fence sits on a
-- square's north edge (HoppableN) or west edge (HoppableW).
local function fenceOn(cell, x, y, z, dx, dy)
    local fx, fy, flag = x, y, IsoFlagType.HoppableW
    if dx > 0 then fx = x + 1 elseif dy > 0 then fy = y + 1 end
    if dy ~= 0 then flag = IsoFlagType.HoppableN end
    local sq = cell:getGridSquare(fx, fy, z)
    return sq ~= nil and sq:has(flag)
end

-- Along the fence line from the crossing at (ex, ey) -> (ex + dx, ey + dy): the way
-- round that adds the fewest tiles. Returns extra tiles, near x, y, far x, y; or nil.
local function wayRound(cell, ex, ey, z, dx, dy, bx, by, tx, ty)
    local lx, ly = 0, 1
    if dx == 0 then lx, ly = 1, 0 end
    local direct = math.sqrt(HN.dist2(bx, by, tx, ty))
    local best, nx, ny = nil, nil, nil
    for s = 1, -1, -2 do
        local prev = cell:getGridSquare(ex, ey, z)
        for k = 1, Walk.FENCE_LOOK do
            local px, py = ex + lx * s * k, ey + ly * s * k
            local a = cell:getGridSquare(px, py, z)
            -- can't walk along the fence any further this way
            if a == nil or prev == nil or prev:isWallTo(a) or not a:isFree(false) then break end
            if not fenceOn(cell, px, py, z, dx, dy) then
                local b = cell:getGridSquare(px + dx, py + dy, z)
                if b ~= nil and b:isFree(false) and not a:isWallTo(b) and a:getWindowTo(b) == nil then
                    local door, open = asDoor(a:getDoorTo(b))
                    if door == nil or open then
                        local extra = math.sqrt(HN.dist2(bx, by, px + 0.5, py + 0.5)) + 1
                            + math.sqrt(HN.dist2(px + dx + 0.5, py + dy + 0.5, tx, ty)) - direct
                        if best == nil or extra < best then best, nx, ny = extra, px, py end
                    end
                end
                break -- the fence ends here, gap or not
            end
            prev = a
        end
    end
    if best == nil then return nil end
    return best, nx, ny, nx + dx, ny + dy
end

local function fenceCheck(body, rec, st)
    local now = HN.now()
    if st.fenceAt ~= nil and now < st.fenceAt then return end
    local x, y = body:getX(), body:getY()
    local mx, my = x - (st.fpx or x), y - (st.fpy or y)
    st.fpx, st.fpy = x, y
    if mx * mx + my * my < 0.0004 then return end -- not moving (or the first pass)
    local cx, cy, z = math.floor(x), math.floor(y), math.floor(body:getZ())
    local sx, sy = sign(mx), sign(my)
    local cell = getCell()
    local ex, ey, dx, dy = nil, nil, nil, nil
    if math.abs(mx) >= math.abs(my) then
        if fenceOn(cell, cx, cy, z, sx, 0) then ex, ey, dx, dy = cx, cy, sx, 0
        elseif fenceOn(cell, cx + sx, cy, z, sx, 0) then ex, ey, dx, dy = cx + sx, cy, sx, 0
        elseif sy ~= 0 and fenceOn(cell, cx, cy, z, 0, sy) then ex, ey, dx, dy = cx, cy, 0, sy end
    else
        if fenceOn(cell, cx, cy, z, 0, sy) then ex, ey, dx, dy = cx, cy, 0, sy
        elseif fenceOn(cell, cx, cy + sy, z, 0, sy) then ex, ey, dx, dy = cx, cy + sy, 0, sy
        elseif sx ~= 0 and fenceOn(cell, cx, cy, z, sx, 0) then ex, ey, dx, dy = cx, cy, sx, 0 end
    end
    if ex == nil then return end
    st.fenceAt = now + Walk.FENCE_AGAIN_MS
    -- where this leg is heading
    local tx, ty = rec.goalX + 0.5, rec.goalY + 0.5
    if rec.viaX ~= nil then tx, ty = rec.viaX + 0.5, rec.viaY + 0.5 end
    local extra, ax, ay, bx, by = wayRound(cell, ex, ey, z, dx, dy, x, y, tx, ty)
    if extra == nil then
        HN.dlog(Store.fullName(rec) .. " climbs the fence at " .. (ex + dx) .. "," .. (ey + dy) .. " (no way round within " .. Walk.FENCE_LOOK .. " tiles)")
        return
    end
    local walk = extra
    if st.fleeing then walk = extra * 2 end
    if walk > Walk.COST_FENCE then
        HN.dlog(Store.fullName(rec) .. " climbs the fence at " .. (ex + dx) .. "," .. (ey + dy) .. " (walking round is " ..
            math.floor(extra + 0.5) .. " tiles further)")
        return
    end
    st.detour = { ax = ax, ay = ay, bx = bx, by = by, z = z, n = 1 }
    HN.log(Store.fullName(rec) .. " walks round the fence by " .. ax .. "," .. ay .. " (" .. math.floor(extra + 0.5) ..
        " tiles further; a climb counts as " .. Walk.COST_FENCE .. ")")
    issuePath(body, rec, st)
end

-- Every brain pass, for an NPC with a goal. Returns "arrived", "walking" or nil.
-- (v0.1.98) Doors behind them. Joe, Dec 19: "we need to add logic on when NPCs close
-- doors when not being chased, and if we can't make the door shut faster, logic on
-- when they close the door". Faster: this runs in the walk step (every brain pass,
-- about 4 a second), not on the once-a-second watchdog, so a door is shut the moment
-- they are through it, while still beside it. The rules (all four Joe's picks):
--  * leave as found: a door they had to open, they shut behind them; one already
--    open, they leave open
--  * going into a building by an outside door: shut it, found open or not
--  * fleeing: shut every door they go through
--  * never in someone's face: not when a person is right behind them, about to come
--    through (Walk.someoneBehind, set by HN_Runtime: you, or another survivor)
--  * and never a garage door or one with something in the doorway (closeDoor's checks)
-- How it sees a crossing: the square they stand on is remembered each pass; when it
-- changes, the edges between the old square and the new one are asked for a door (up
-- to 4 getDoorTo calls, and only on a pass where they moved to another square).
Walk.BEHIND_R = 4               -- someone this close to the door on the near side: leave it open
Walk.someoneBehind = nil        -- HN_Runtime: fn(body, rec, st, nx, ny, z) -> true when a person is there
Walk.lastShut = nil             -- (for the tests) the last door shut behind someone
Walk.wantedHook = nil           -- (v0.3.2, HN_Turns) fn(door, rec, x, y, z) -> somebody waits their turn at this door, or is about to come in by it
-- (v0.3.2) fn(body, rec, st) -> true: they stand where they are on their walk for now, and go on
-- with it after (somebody else's turn at a door, waiting for a friend). Asked with every step of a
-- walk; HN_Pace sets it.
Walk.holdHook = nil

local function doorBetween(cell, ax, ay, bx, by, z)
    local a = cell:getGridSquare(ax, ay, z)
    local b = cell:getGridSquare(bx, by, z)
    if a == nil or b == nil then return nil end
    local door = asDoor(a:getDoorTo(b))
    if door ~= nil and door:IsOpen() then return door, a, b end
    return nil
end

-- The open door crossed between two squares up to 2 apart, and the squares on its two
-- sides (near, far), or nil. Along x then y, and along y then x.
local function crossedDoor(cell, x0, y0, x1, y1, z)
    local paths = { { x0, y0, x1, y0, x1, y1 }, { x0, y0, x0, y1, x1, y1 } }
    for p = 1, 2 do
        local q = paths[p]
        local cx, cy = q[1], q[2]
        for leg = 0, 1 do
            local tx, ty = q[3 + leg * 2], q[4 + leg * 2]
            while cx ~= tx or cy ~= ty do
                local nx, ny = cx, cy
                if nx < tx then nx = nx + 1 elseif nx > tx then nx = nx - 1
                elseif ny < ty then ny = ny + 1 elseif ny > ty then ny = ny - 1 end
                local door, a, b = doorBetween(cell, cx, cy, nx, ny, z)
                if door ~= nil then return door, a, b end
                cx, cy = nx, ny
            end
        end
    end
    return nil
end

local function doorWatch(body, rec, st)
    local sq = body:getCurrentSquare()
    if sq == nil then return end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local px, py, pz = st.dwX, st.dwY, st.dwZ
    st.dwX, st.dwY, st.dwZ = x, y, z
    if px == nil or pz ~= z or (px == x and py == y) then return end
    if math.abs(px - x) > 2 or math.abs(py - y) > 2 then return end
    local door, near, far = crossedDoor(getCell(), px, py, x, y, z)
    if door == nil then return end
    if instanceof(door, "IsoDoor") and IsoDoor.getGarageDoorIndex(door) ~= -1 then return end
    local goingIn = near:getRoom() == nil and far:getRoom() ~= nil
    local why = nil
    if st.fleeing then why = "fleeing"
    elseif st.away ~= nil then why = "getting away from someone" -- (v0.2.66: HN_Defend)
    elseif st.part ~= nil and st.part.k == "back" then -- (T6: HN_Back: the last of them, and not in your face)
        if HN.tryOnce("back.behind", HN.Back.behind, st.part.plan, rec.id, near, far) ~= true then why = "backing off" end
    elseif goingIn then why = "going inside"
    elseif st.lastOpened == door then why = "as they found it" end
    if why == nil then return end
    -- (v0.3.2: or somebody is waiting for them to come out)
    if (Walk.wantedHook ~= nil and HN.tryOnce("walk.wanted", Walk.wantedHook, door, rec, far:getX(), far:getY(), z) == true)
        or Walk.someoneBehind ~= nil and HN.tryOnce("walk.behind", Walk.someoneBehind, body, rec, st, near:getX(), near:getY(), z) == true then
        -- (v0.3.2: whoever comes through last leaves it as it was found)
        if why == "as they found it" then
            if Walk.handOn ~= nil then HN.tryOnce("walk.handOn", Walk.handOn, door, rec, near:getX(), near:getY(), z) end
            st.lastOpened = nil
        end
        HN.dlog(Store.fullName(rec) .. " leaves the door at " .. far:getX() .. "," .. far:getY() .. " open: someone is right behind them")
        return
    end
    if closeDoor(door, body) and not door:IsOpen() then
        if st.lastOpened == door then st.lastOpened = nil end
        Walk.lastShut = door
        st.shutDoor, st.shutAt, st.shutX, st.shutY = door, HN.now(), far:getX(), far:getY()
        local line = Store.fullName(rec) .. " shuts the door at " .. far:getX() .. "," .. far:getY() .. " behind them (" .. why .. ")"
        if st.fleeing or st.away ~= nil then HN.log(line) else HN.dlog(line) end
    end
end
Walk.doorWatch = doorWatch

-- (v0.3.2, the Walk-together test) They were about to step through an open door and somebody
-- shut it before they were through: nothing opened it again, two stalls later the door counted as
-- one that can't be used, and they walked round the building. True when it was opened again.
-- Only while stepping through (farLeg): one door lookup a brain pass.
function Walk.reopen(body, rec, st)
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    if math.abs(rec.viaX - x) + math.abs(rec.viaY - y) ~= 1 or z ~= (rec.viaZ or z) then return false end
    local obj, kind = closedCrossing(getCell():getGridSquare(x, y, z), getCell():getGridSquare(rec.viaX, rec.viaY, z))
    if obj == nil or kind ~= "door" then return false end
    tryOpen(obj, kind, body, rec, st, rec.viaX, rec.viaY, true, nil, x, y)
    return crossingOpen(obj, kind) == true
end

function Walk.step(body, rec, st)
    HN.tryOnce("walk.doorWatch", doorWatch, body, rec, st)
    if st.smash ~= nil then
        HN.tryOnce("walk.smash", updateSmash, body, rec, st)
        return "walking"
    end
    if rec.goalX == nil then return nil end
    if Walk.holdHook ~= nil and CLIMBS[body:getCurrentStateName()] == nil then
        local hold = HN.tryOnce("walk.hold", Walk.holdHook, body, rec, st) == true
        if hold then
            if st.held == nil then st.held = HN.now() end
            return "walking"
        elseif st.held ~= nil then
            st.held = nil
            local tried = st.retries -- (how often they were stuck still counts, or a walk with no way through never ends)
            resetProgress(st)
            st.retries = tried
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        end
    end
    if st.planWait ~= nil then
        -- a building's map was being built when the order came: plan as soon as it is
        local p = HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true)
        if p == "wait" and HN.now() - st.planWait < Walk.PLAN_WAIT_MS then
            if st.planHold then return "walking" end
        else
            local held = st.planHold
            st.planWait, st.planHold = nil, nil
            if p == true or held then
                resetProgress(st)
                HN.tryOnce("walk.path", issuePath, body, rec, st)
            end
        end
    end
    if st.detour ~= nil then
        -- walking round a fence: near side of the gap, then through it, then on
        local d = st.detour
        local tx, ty = d.ax, d.ay
        if d.n == 2 then tx, ty = d.bx, d.by end
        local at = HN.dist2(body:getX(), body:getY(), tx + 0.5, ty + 0.5) <= Walk.DETOUR_D2
        -- (a building's corner counts only when standing on its square: from a step
        -- short of it the line to the next corner still clips the building)
        if d.round then at = math.floor(body:getX()) == tx and math.floor(body:getY()) == ty end
        if at then
            if d.n == 1 then d.n = 2 else st.detour = nil end
            st.fenceAt = HN.now() + Walk.FENCE_AGAIN_MS
            -- round a building: the next corner, or on to the door
            if d.round then HN.tryOnce("walk.roundVia", roundVia, body, rec, st) end
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        elseif d.round then
            HN.tryOnce("walk.gate", openGateAhead, body, rec, st, tx, ty)
        end
        return "walking"
    end
    HN.tryOnce("walk.fence", fenceCheck, body, rec, st)
    if st.detour ~= nil then return "walking" end
    if rec.viaX ~= nil then
        -- First leg: walking to the near side of a door.
        local there = HN.dist2(body:getX(), body:getY(), rec.viaX + 0.5, rec.viaY + 0.5) <= Walk.ARRIVE_D2
        if there and st.farLeg then
            -- Stepping through: "within a tile" is true before the body has crossed
            -- (v0.1.13 log: the far side "reached" a second before the window climb
            -- began). The next stop is planned from the far side, so wait until the
            -- body stands on that square and any climb is over.
            there = math.floor(body:getX()) == rec.viaX and math.floor(body:getY()) == rec.viaY
                and CLIMBS[body:getCurrentStateName()] == nil
        end
        if there and math.floor(body:getZ()) == (rec.viaZ or rec.goalZ) then
            HN.dlog(Store.fullName(rec) .. " reached the way through at " .. rec.viaX .. "," .. rec.viaY)
            if stairsNext(rec, st) then st.stairs.done = true end -- (at the stairs: on to the goal)
            st.nearX, st.nearY = nil, nil
            local vx, vy, vz = rec.viaX, rec.viaY, rec.viaZ or rec.goalZ
            rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
            local cross = st.cross
            if st.farLeg and st.leaving ~= nil then
                -- stepped through a planned door or window: remember which place it
                -- was left from, for the loop check in planHop (v0.1.82)
                if st.from == nil then st.from = {} end
                st.from[st.leaving] = st.leavingFrom
                -- (v0.1.84) and a way to the outside that was used is a way known
                local ll = st.leavingL
                if ll ~= nil and (ll.a == "out" or ll.b == "out") then Know.learnWay(rec, ll.ax, ll.ay, ll.bx, ll.by, ll.z) end
                st.leaving, st.leavingFrom, st.leavingL = nil, nil, nil
            end
            st.cross = nil
            st.farLeg = nil
            if cross ~= nil and (cross.x ~= vx or cross.y ~= vy) then
                local cell = getCell()
                local obj, kind = closedCrossing(cell:getGridSquare(vx, vy, vz), cell:getGridSquare(cross.x, cross.y, vz))
                if obj ~= nil then HN.tryOnce("walk.cross", tryOpen, obj, kind, body, rec, st, cross.x, cross.y, true, cross.smash, vx, vy) end
                -- Through to the far side first: from there the game's next route can't
                -- turn back toward a barricade (v0.1.7 test: zombie routes go through
                -- anything a zombie can bang on, so it kept picking the barricade).
                if obj == nil or st.smash ~= nil or crossingOpen(obj, kind) then
                    rec.viaX, rec.viaY, rec.viaZ = cross.x, cross.y, vz
                    st.farLeg = true
                else
                    -- (v0.1.79) it didn't open: turn to another way here and now, not
                    -- after walking on and getting stuck. Trying a handle is not a
                    -- failed walk, so it doesn't count against Walk.MAX_PICKS; each
                    -- door is tried once, so this can't go round in circles.
                    st.picks = (st.picks or 0) - 1
                    HN.tryOnce("walk.wayThrough", Walk.pickWayThrough, body, rec, st)
                end
            elseif st.planned then
                -- through a planned stop: on to the next one (or the goal, when this
                -- is the goal's room)
                HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true)
            end
            if st.smash == nil then HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st) end
            resetProgress(st) -- second leg starts with a clean slate
            if st.smash == nil then HN.tryOnce("walk.path", issuePath, body, rec, st) end
        elseif st.farLeg and not st.round and HN.tryOnce("walk.reopen", Walk.reopen, body, rec, st) then
            -- (v0.3.2) shut again in front of them: opened again, and on
            resetProgress(st)
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        elseif st.round or st.explore then
            HN.tryOnce("walk.gate", openGateAhead, body, rec, st, rec.viaX, rec.viaY)
        end
        return "walking"
    end
    local d2 = HN.dist2(body:getX(), body:getY(), rec.goalX + 0.5, rec.goalY + 0.5)
    if d2 <= Walk.ARRIVE_D2 and math.floor(body:getZ()) == rec.goalZ then
        HN.log(Store.fullName(rec) .. " arrived at " .. rec.goalX .. "," .. rec.goalY ..
            " (doors opened: " .. st.doorsOpened .. ", windows opened: " .. st.windowsOpened ..
            ", windows smashed: " .. st.windowsSmashed .. ")")
        Move.event(rec, st, "arrived")
        stop(rec)
        return "arrived"
    end
    HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st)
    return "walking"
end

-- Once a second: if the body has not moved for STUCK_SECONDS, open any door next to
-- it and re-path; give up after MAX_RETRIES.
-- (CLIMBS, the climb states, is declared above Walk.step.)

-- A climb is slow and the body barely moves, so it is not "stuck" (v0.2.1 test: stuck
-- retries fired mid-climb and each one sent a new walk order into the climb). The
-- climb's outcome is logged once per climb in debug: "obstacle" (furniture on the far
-- side) or "fall" (no floor) explain a window the body could not get through.
local function climbing(body, rec, st)
    local state = body:getCurrentStateName()
    local var = CLIMBS[state]
    if var == nil then
        st.climbing = nil
        return false
    end
    if st.climbing ~= state then
        st.climbing = state
        HN.dlog(Store.fullName(rec) .. " is climbing (" .. state .. ", outcome " ..
            tostring(body:getVariableString(var)) .. ")")
        -- (v0.1.74) the effort grunt: HN_Voice sets this hook
        if Walk.onClimb ~= nil then HN.tryOnce("walk.onClimb", Walk.onClimb, body, rec, st, state) end
    end
    return true
end

function Walk.progress(body, rec, st)
    if rec.goalX == nil then return end
    if st.planWait ~= nil and st.planHold then
        -- standing while the building's map is built: not stuck
        st.still = 0
        st.bestAt = HN.now()
        st.lastX, st.lastY = body:getX(), body:getY()
        return
    end
    if st.held ~= nil or st.smash ~= nil or HN.tryOnce("walk.climbing", climbing, body, rec, st) then -- (held, v0.3.2: standing on purpose)
        st.still = 0
        st.bestAt = HN.now()
        st.lastX, st.lastY = body:getX(), body:getY()
        return
    end
    -- (Walk.glance is written further down the file, so it is reached through the table)
    if st.lookM ~= nil and HN.tryOnce("walk.glance", Walk.glance, body, rec, st) then
        -- saw a way in while walking round to look: the new plan starts now
        resetProgress(st)
        st.lastX, st.lastY = body:getX(), body:getY()
        HN.tryOnce("walk.path", issuePath, body, rec, st)
        return
    end
    local x, y = body:getX(), body:getY()
    if HN.dist2(x, y, st.lastX, st.lastY) < Walk.STUCK_MOVE_D2 then
        st.still = st.still + 1
    else
        st.still = 0
    end
    st.lastX = x
    st.lastY = y
    -- distance to the current leg's target (via point or goal)
    local tx, ty = rec.goalX, rec.goalY
    if rec.viaX ~= nil then tx, ty = rec.viaX, rec.viaY end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    local now = HN.now()
    if st.bestD == nil or d <= st.bestD - Walk.PROGRESS_STEP then
        st.bestD = d
        st.bestAt = now
    end
    local noProgress = (now - st.bestAt) >= Walk.NO_PROGRESS_MS
    -- v0.1.30 (Joe's log): a walk order given in this same pass (fleeing does that) was
    -- judged at once: the body had not set off yet, so it read as "standing idle far
    -- from the goal" = stuck, and the survivor went looking for a door before taking a
    -- step. A fresh order now gets ORDER_GRACE_MS before that question is asked.
    local gameGaveUp = st.still >= 1 and d > Walk.FAIL_D and now - (st.orderAt or 0) >= Walk.ORDER_GRACE_MS
        and body:getCurrentStateName() == "ZombieIdleState"
    if st.still < Walk.STUCK_SECONDS and not noProgress and not gameGaveUp then return end
    if gameGaveUp then HN.tryOnce("move.noRoute", Move.noRoute, body, rec, st) end
    st.still = 0
    st.bestD = d
    st.bestAt = now
    st.retries = st.retries + 1
    if st.retries > Walk.MAX_RETRIES then
        HN.log(Store.fullName(rec) .. " gave up walking to " .. rec.goalX .. "," .. rec.goalY ..
            " (stuck at " .. math.floor(x) .. "," .. math.floor(y) .. ", " .. stuckInfo(body, rec) .. ")")
        Move.event(rec, st, "gave up")
        stop(rec)
        return
    end
    HN.log(Store.fullName(rec) .. " is stuck, retry " .. st.retries .. " (" .. stuckInfo(body, rec) .. ")")
    Move.event(rec, st, "stuck")
    -- (v0.1.116) standing on a square nobody can stand on (furniture): no route can
    -- start there. Step onto the nearest free square, then go on.
    local here = body:getCurrentSquare()
    if here ~= nil and not Body.isStandable(here) then
        local f = Body.freeNear(math.floor(x), math.floor(y), math.floor(body:getZ()), 2)
        if f ~= nil then
            body:setX(f:getX() + 0.5); body:setY(f:getY() + 0.5)
            body:setLastX(f:getX() + 0.5); body:setLastY(f:getY() + 0.5)
            HN.log(Store.fullName(rec) .. " steps off the blocked square at " .. here:getX() .. "," .. here:getY() .. " onto " .. f:getX() .. "," .. f:getY())
            -- (v0.2.104, the first Day test: a survivor under a window that won't open stepped off
            -- the dresser below it and climbed back onto it for as long as anyone looked) It is
            -- the same walk still: what they have learned on it and how often they have been
            -- stuck are kept, and the way through that led them onto it is not picked again.
            local vx, vy = rec.viaX, rec.viaY
            local bad, retries, cross = st.bad, st.retries, st.cross
            if stairsNext(rec, st) or cross ~= nil then vx, vy = nil, nil end -- (found and planned afresh)
            if cross ~= nil and cross.obj ~= nil and retries > 1 then
                bad = bad or {}
                bad[cross.obj] = true
            end
            Walk.keepBad = bad -- (read by Walk.go before it plans)
            Walk.go(body, rec, st, rec.goalX, rec.goalY, rec.goalZ, vx, vy, "off a blocked square")
            Walk.keepBad = nil
            if rec.goalX ~= nil then st.bad, st.retries = st.bad or bad, retries end
            return
        end
    end
    if st.detour ~= nil and st.detour.round then
        -- stuck on the way to a building's corner: no more corners on this walk
        st.noRound = true
        HN.log(Store.fullName(rec) .. " can't get round the building that way; walking straight")
    end
    st.detour = nil -- stuck walking round a fence: climb it after all
    -- v0.1.49 (Joe's log): a survivor hopped a fence on the way to a door, stood a
    -- moment afterward, and that one stall was read as "the door can't be reached": the
    -- door was struck off and she climbed in by a window. Another time the stall came
    -- a second after the order, before the game had a route, and the same door worked
    -- when asked again. So the first stall on the way to a door or window only repeats
    -- the walk order; the way through is given up on at the second stall. Costs one
    -- more second in the real "can't reach" case, and no extra work: it rides on this
    -- stuck event.
    -- (v0.2.69) on the goal's floor, or on the way to the stairs kept for this floor:
    -- the stuck walk is planned again over rooms and doors
    local bz = math.floor(body:getZ())
    local plannable = rec.goalZ == bz or (st.stairs ~= nil and st.stairs.z == bz and not st.stairs.done)
    if rec.viaX ~= nil and st.cross ~= nil and st.again ~= st.cross.obj and plannable then
        st.again = st.cross.obj
        st.retries = st.retries - 1
        HN.log(Store.fullName(rec) .. " stalled on the way to the " .. st.cross.kind .. " at " .. st.cross.x .. "," .. st.cross.y .. "; trying once more")
        HN.tryOnce("walk.path", issuePath, body, rec, st)
        return
    end
    HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st)
    if not plannable then
        if rec.viaX == nil then HN.tryOnce("walk.stairsVia", addStairsVia, body, rec, st) end
    else
        if rec.viaX ~= nil then
            if st.cross ~= nil then
                -- the way through we picked can't be reached: never pick it again on this walk
                if st.bad == nil then st.bad = {} end
                st.bad[st.cross.obj] = true
                HN.log(Store.fullName(rec) .. " can't reach the " .. st.cross.kind .. " at " .. st.cross.x .. "," .. st.cross.y .. "; looking for another way")
            end
            if st.explore then
                -- stuck walking round to look: no more looking round on this walk
                st.explore, st.noExplore = nil, true
                HN.log(Store.fullName(rec) .. " can't get round the building to look")
            end
            if st.round then
                -- stuck on the way round a building: the plain walk for the rest of this order
                st.round, st.noRound = nil, true
                HN.log(Store.fullName(rec) .. " can't get round the building that way; walking straight")
            end
            rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
            st.cross = nil
            st.farLeg = nil
        end
        if rec.viaX == nil then HN.tryOnce("walk.wayThrough", Walk.pickWayThrough, body, rec, st) end
    end
    if rec.goalX == nil then return end -- the walk gave up (too many ways through tried)
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

-- Find the nearest closed, openable door within radius of (x, y, z) and a goal tile on
-- its far side. Returns goalX, goalY, doorX, doorY or nil. Runs on command only:
-- (2r+1)^2 squares, 2 door lookups each (r = 8: 289 squares).
function Walk.findDoorRoute(x, y, z, radius)
    local cell = getCell()
    if cell == nil then return nil end
    local best, bestD2 = nil, nil
    local bA, bB, bdx, bdy
    for oy = -radius, radius do
        for ox = -radius, radius do
            local sx, sy = x + ox, y + oy
            local a = cell:getGridSquare(sx, sy, z)
            if a ~= nil then
                -- east neighbor, then south neighbor (each door pair checked once)
                for k = 1, 2 do
                    local dx, dy = 1, 0
                    if k == 2 then dx, dy = 0, 1 end
                    local b = cell:getGridSquare(sx + dx, sy + dy, z)
                    local door = closedDoorBetween(a, b)
                    if door ~= nil and opensNow(door, a, b) then
                        local d2 = HN.dist2(sx, sy, x, y)
                        if bestD2 == nil or d2 < bestD2 then
                            best, bestD2 = door, d2
                            bA, bB, bdx, bdy = a, b, dx, dy
                        end
                    end
                end
            end
        end
    end
    if best == nil then return nil end
    -- The NPC is on the side closer to (x, y); the goal is on the other side.
    local nearA = HN.dist2(bA:getX(), bA:getY(), x, y) <= HN.dist2(bB:getX(), bB:getY(), x, y)
    local far, dirX, dirY
    if nearA then far, dirX, dirY = bB, bdx, bdy else far, dirX, dirY = bA, -bdx, -bdy end
    local gx, gy = far:getX(), far:getY()
    -- one tile past the doorway if that tile is open floor, so the walk goes fully through
    local past = cell:getGridSquare(gx + dirX, gy + dirY, z)
    if past ~= nil and past:isFree(false) and past:TreatAsSolidFloor() then
        gx, gy = gx + dirX, gy + dirY
    end
    local near = bA
    if not nearA then near = bB end
    return gx, gy, far:getX(), far:getY(), near:getX(), near:getY()
end

-- Another way through (pathfinding plan, Dec 17: no route search in Lua; the game finds
-- routes, we pick waypoints). v0.1.4/v0.1.5 had a Lua grid search; the plan replaced it.
-- When a walk is stuck, look within Walk.WAY_RADIUS (6, the Bootstrap number) for a
-- door or window (open ones too: v0.1.7's test showed a survivor stuck at a barricade
-- with an open door and a smashed window a few tiles away, because zombie routes take
-- the barricade and only closed ways were looked at) whose far side gets the survivor closer to the
-- goal, and walk to its near side first. Inside or outside decides the near side: the
-- side that matches where the survivor stands (in a room or not); if both sides match,
-- the side closer to the survivor. Score: walk to the near side, plus straight line
-- from the far side to the goal, plus the crossing's cost (Walk.COST_*): a door wins
-- unless a window is more than 6 tiles closer (plan: doors before windows), and a
-- window locked for good is smashed only when its weight (30, plus 3 for each zombie
-- within 6 tiles) still beats every other way. One that can't be reached is marked
-- and never picked again on that walk (see Walk.progress).
-- Call rate: only on a stuck event (at most once per 3 s per survivor): (2r+1)^2 = 169
-- squares, 2 edge checks each. Nothing on a timer.
Walk.WAY_RADIUS = 6

local function inside(sq)
    return sq ~= nil and sq:getRoom() ~= nil
end

-- seen: optional list; when given (debug), every door and window looked at is added
-- with its score or the reason it was skipped, at most 10.
function Walk.findWayThrough(body, rec, st, radius, seen)
    local cell = getCell()
    local bsq = body:getCurrentSquare()
    local bx, by = math.floor(body:getX()), math.floor(body:getY())
    local z = math.floor(body:getZ())
    local gx, gy = rec.goalX, rec.goalY
    local bodyIn = inside(bsq)
    local goalSq = cell:getGridSquare(gx, gy, z)
    local here = HN.dist2(bx, by, gx, gy)
    local best, bnx, bny, bfx, bfy, bkind, bobj, bcost, bzeds, bopen = nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    local sbest, s1, s2, s3, s4, s5, s6, s7, s8 = nil, nil, nil, nil, nil, nil, nil, nil, nil
    for oy = -radius, radius do
        for ox = -radius, radius do
            local sx, sy = bx + ox, by + oy
            local a = cell:getGridSquare(sx, sy, z)
            if a ~= nil then
                for k = 1, 2 do
                    local dx, dy = 1, 0
                    if k == 2 then dx, dy = 0, 1 end
                    local b = cell:getGridSquare(sx + dx, sy + dy, z)
                    local obj, kind = asDoor(a:getDoorTo(b)), "door"
                    if obj == nil then obj, kind = a:getWindowTo(b), "window" end
                    local ok, cost, zeds, open = false, 0, nil, false
                    local why = nil
                    local skip = obj ~= nil and st.bad ~= nil and st.bad[obj]
                    if skip then
                        why = "tried already"
                        if kind == "window" and obj:isBarricaded() then why = "barricaded" end
                    end
                    if obj ~= nil and not skip then
                        if kind == "door" and obj:IsOpen() then
                            ok, cost, open = true, Walk.COST_OPEN_DOOR, true
                            if rec.shut ~= nil then Know.forget(rec, sx, sy, sx + dx, sy + dy, z) end
                        elseif kind == "door" then
                            ok, cost = routeDoor(obj, a, b), Walk.COST_DOOR
                            if not ok then why = "blocked" end
                            if ok then
                                -- (v0.1.79) only what they found out themselves
                                local known = Know.knownShut(rec, sx, sy, sx + dx, sy + dy, z)
                                if known == 2 or (known == 1 and not bodyIn) then ok, why = false, "found locked earlier" end
                            end
                        elseif obj:isBarricaded() then
                            ok, why = false, "barricaded"
                        elseif obj:IsOpen() or obj:isDestroyed() then
                            ok, cost, open = true, Walk.COST_OPEN_WINDOW, true
                            if obj:isDestroyed() and not obj:isGlassRemoved() then cost = cost + Walk.COST_GLASS end
                        elseif Know.knownShut(rec, sx, sy, sx + dx, sy + dy, z) == 0 or routeWindow(obj) then
                            -- (v0.1.80) a shut window is taken to open until this
                            -- survivor has tried it; "locked for good" can't be seen
                            ok, cost = true, Walk.COST_WINDOW
                        elseif smashable(obj) then
                            if Walk.ours(rec, sx + dx, sy + dy, z) then why = "their own window" else
                                ok = true
                                cost, zeds = Walk.smashCost(sx, sy, z)
                            end
                        end
                    end
                    if not ok and obj ~= nil and seen ~= nil and #seen < 10 then
                        seen[#seen + 1] = kind .. " at " .. (sx + dx) .. "," .. (sy + dy) .. " (" .. tostring(why or "no use") .. ")"
                    end
                    if ok then
                        local near, far = a, b
                        local aIn, bIn = inside(a), inside(b)
                        if aIn ~= bIn then
                            if bIn == bodyIn then near, far = b, a end
                        elseif HN.dist2(b:getX(), b:getY(), bx, by) < HN.dist2(a:getX(), a:getY(), bx, by) then
                            near, far = b, a
                        end
                        local fx, fy = far:getX(), far:getY()
                        local helps = HN.dist2(fx, fy, gx, gy) < here
                            or (goalSq ~= nil and inside(goalSq) ~= bodyIn and inside(far) == inside(goalSq))
                        if not helps then why = "leads away from the goal" end
                        -- (v0.1.86, Joe's log: standing outside a house, he set off
                        -- for a door between two rooms inside it, twice) A way through
                        -- starts where they stand: outside, or in their own room.
                        if helps and near:getRoom() ~= bsq:getRoom() then helps, why = false, "can't be got to from here" end
                        -- (v0.1.82) something solid on either side: no way through
                        if helps and not (near:isFree(false) and far:isFree(false)) then helps, why = false, "something in the way" end
                        if helps then
                            local nx, ny = near:getX(), near:getY()
                            local score = math.sqrt(HN.dist2(bx, by, nx, ny)) + math.sqrt(HN.dist2(fx, fy, gx, gy)) + cost
                            local uses = st.used ~= nil and st.used[obj] or 0
                            if uses > 0 then score = score + Walk.COST_REUSE * uses end
                            if obj == st.lastCross then score = score + Walk.COST_BACK end
                            if seen ~= nil and #seen < 12 then
                                local note = ""
                                if zeds ~= nil then note = ", smash" end
                                if uses > 0 then note = note .. ", used " .. uses .. "x" end
                                seen[#seen + 1] = kind .. " " .. fx .. "," .. fy .. " (score " .. math.floor(score + 0.5) .. note .. ")"
                            end
                            -- Smashing is the last resort (plan): a smash is kept apart and
                            -- only taken when there is no other way through at all.
                            if zeds ~= nil then
                                if sbest == nil or score < sbest then
                                    sbest, s1, s2, s3, s4, s5, s6, s7, s8 = score, nx, ny, fx, fy, kind, obj, cost, zeds
                                end
                            elseif best == nil or score < best then
                                best, bnx, bny, bfx, bfy, bkind, bobj, bcost, bzeds, bopen = score, nx, ny, fx, fy, kind, obj, cost, zeds, open
                            end
                        end
                    end
                end
            end
        end
    end
    if best == nil and sbest ~= nil then return s1, s2, s3, s4, s5, s6, s7, s8, false end
    return bnx, bny, bfx, bfy, bkind, bobj, bcost, bzeds, bopen
end

-- Route map step 2 (v0.1.14). Joe's v0.1.13 test: a survivor shut in a bathroom whose
-- door was locked went round and round and gave up. The look-around below only counts a
-- door or window whose far side is closer to the goal, so the broken window she had
-- climbed in by (which leads away from the goal, outside) was never looked at: "they
-- refuse to see outside". The plan below works on rooms instead: this room, the places
-- its doors and windows lead to (the outside is a place too), and so on to the goal's
-- room. Out a window, along the wall and back in by another is just a chain of 2.
--
-- What one door or window costs right now, in extra tiles, or nil when it can't be used.
-- The object is read fresh from its two squares (the one kept in the map may be from a
-- part of the world that was unloaded and loaded again). Leaves what it found on the
-- link (live, liveKind, smash, open) for planHop.

-- What a survivor knows about doors and windows lives in HN_Know.lua (v0.1.85). These
-- names are kept so nothing that used them has to change.
Walk.remember, Walk.forget, Walk.knownShut = Know.remember, Know.forget, Know.knownShut
Walk.learnWay, Walk.knowsWay, Walk.lookOut = Know.learnWay, Know.knowsWay, Know.lookOut
Walk.LOOK_HURRY = 3       -- while fleeing, every tile of walking round to look counts this many times

local function linkCost(l, st, allowSmash)
    -- (v0.1.84) a way between a room and the outside must be one this survivor knows
    if (l.a == "out" or l.b == "out") and st.rec ~= nil and not st.anyWay and not Know.knowsWay(st.rec, l) then return nil end
    if l.kind == "opening" then
        -- no door in it: nothing to read, the link itself stands in for the object
        if st.bad ~= nil and st.bad[l] then return nil end
        -- (v0.1.76) a wall put in since the map was made: 3 game calls
        local c0 = getCell()
        local a0, b0 = c0:getGridSquare(l.ax, l.ay, l.z), c0:getGridSquare(l.bx, l.by, l.z)
        if a0 == nil or b0 == nil or a0:isWallTo(b0) then return nil end
        l.live, l.liveKind, l.smash, l.open = l, "opening", false, true
        local c = Walk.COST_OPEN_DOOR
        local n = st.used ~= nil and st.used[l] or 0
        if n > 0 then c = c + Walk.COST_REUSE * n end
        if l == st.lastCross then c = c + Walk.COST_BACK end
        return c
    end
    local cell = getCell()
    local a, b = cell:getGridSquare(l.ax, l.ay, l.z), cell:getGridSquare(l.bx, l.by, l.z)
    if a == nil or b == nil then return nil end
    -- (v0.1.82, Joe's test: she stood half a minute trying to reach a window with a
    -- box in front of it) Something solid on either side (a crate, a counter under a
    -- window) can be seen, and nobody can stand there to open it or climb through:
    -- not a way through. Two calls per link, answered from the game's own cache.
    if not a:isFree(false) or not b:isFree(false) then return nil end
    local obj, kind = asDoor(a:getDoorTo(b)), "door"
    if obj == nil then obj, kind = a:getWindowTo(b), "window" end
    if obj == nil then return nil end
    if st.bad ~= nil and st.bad[obj] then return nil end
    local cost
    l.live, l.liveKind, l.smash, l.open = obj, kind, false, false
    l.shutOut = false
    if kind == "door" then
        if obj:IsOpen() then
            cost, l.open = Walk.COST_OPEN_DOOR, true
            -- (v0.1.81) it stands open: whatever they remembered about it is out of date
            if st.rec ~= nil and st.rec.shut ~= nil then Know.forget(st.rec, l.ax, l.ay, l.bx, l.by, l.z) end
        elseif routeDoor(obj, a, b) then
            -- (v0.1.79) a shut door is taken to open, unless this survivor found
            -- otherwise within the last game hour. shutOut: not from the outside, but
            -- still from the room side (RouteMap.plan and stepCost read it).
            local known = Know.knownShut(st.rec, l.ax, l.ay, l.bx, l.by, l.z)
            if known == 2 then return nil end
            if known == 1 then l.shutOut = true end
            cost = Walk.COST_DOOR
        else
            return nil
        end
    elseif obj:isBarricaded() then
        return nil
    elseif obj:IsOpen() or obj:isDestroyed() then
        cost, l.open = Walk.COST_OPEN_WINDOW, true
        if obj:isDestroyed() and not obj:isGlassRemoved() then cost = cost + Walk.COST_GLASS end
    elseif Know.knownShut(st.rec, l.ax, l.ay, l.bx, l.by, l.z) == 0 or routeWindow(obj) then
        -- (v0.1.80) a shut window is taken to open until this survivor has tried it:
        -- a window locked for good looks like any other. Smashing is only ever
        -- planned for one they have found won't open.
        cost = Walk.COST_WINDOW
    elseif smashable(obj) then
        if not allowSmash or Walk.ours(st.rec, math.max(l.ax, l.bx), math.max(l.ay, l.by), l.z) then return nil end
        cost = Walk.smashCost(l.ax, l.ay, l.z, st.rec)
        l.smash = true
    else
        return nil
    end
    local uses = st.used ~= nil and st.used[obj] or 0
    if uses > 0 then cost = cost + Walk.COST_REUSE * uses end
    if obj == st.lastCross then cost = cost + Walk.COST_BACK end
    return cost
end

-- Plans the way from the survivor's room to the goal's room and sets the first stop as
-- the via point. queue: ask for a missing building map to be built (only when stuck).
-- Returns true (a stop is set), "wait" (a map is still being built) or false (same
-- room, no buildings, another floor, or no chain: the look-around takes over).
Walk.linkCost = linkCost -- (v0.1.76) for the tests: what a link costs right now, nil = can't be used
Walk.plans = 0 -- full plans made this session (v0.1.75: for the tests and the probe)

-- (v0.1.76) Are the maps the survivor stands between now the ones the plan was made
-- on? A map dropped because its building changed, or built again for its age, is a
-- different table, so an old plan is never followed on a new map.
-- (v0.1.79) One step of a kept plan as it is now: the link's cost, or nil when it can't
-- be used, also when it is a door this survivor found locked from the side the step
-- comes from.
local function stepCost(s, st, smash)
    local c = linkCost(s.l, st, smash)
    if c ~= nil and s.l.shutOut then
        local near = s.l.a
        if s.side == 1 then near = s.l.b end
        if near == "out" then return nil end
    end
    return c
end

local function sameMaps(p, m1, m2)
    if m1 ~= nil and m1 ~= p.m1 and m1 ~= p.m2 then return false end
    if m2 ~= nil and m2 ~= p.m1 and m2 ~= p.m2 then return false end
    return true
end

-- Round a building, not through it (v0.1.78). Joe's log: a survivor sent to a spot
-- outside, on the far side of the house she was in, left by the west door as planned.
-- From there the game's own route led straight back through the house to a locked
-- door facing the goal (a zombie body's route goes through any door a zombie could
-- bang on). She stood at it, planned her way out by the west door again, and went
-- round and round. The room-and-door plan only knows "outside" as one place, so once
-- outside it left the rest to the game.
-- Now, when the survivor and the goal are both outside and a building stands on the
-- straight line between them, the walk goes by the building's corners:
--  * The building is its outline box (BuildingDef getX/getY/getX2/getY2), and the
--    corner spots are one tile out from the box's four corners (up to three, if the
--    first is not open ground).
--  * The shortest way from the survivor to the goal over those corners that never
--    crosses the box is found (4 corners: a handful of sums), and its first corner
--    becomes the next stop. On reaching it the same question is asked again from
--    there, so nothing is kept between stops.
--  * Standing inside the box (a yard in the notch of an L-shaped house), no corner in
--    reach, or stuck on the way to one: back to the plain walk for the rest of this
--    order (st.noRound).
-- (That was v0.1.78 to v0.1.85. The corners of the box are no longer used for this:
-- see v0.1.86 just below.)
-- (v0.1.86, Joe's log: "the npc's are so dumb and slow still") The corners of the
-- outline box only work for a plain box of a house, seen from outside the box. A
-- survivor in the nook of an odd-shaped house stood inside the box, the corners were
-- given up on, and he was back to standing at a locked door and setting off for doors
-- inside the house. The way round is now worked out square by square over open ground
-- (HN_Outside.lua), whatever the shape:
--  * Is the straight walk open? (Outside.line) Only a wall, a room or a shut door on
--    it starts a search; a tree or a low fence is left to the game and the fence
--    check, as before.
--  * The search looks inside a box round the two ends and the building that was hit,
--    plus Outside.MARGIN tiles. A low fence may be hopped for Walk.COST_FENCE tiles
--    (half that while fleeing: walking counts double then, as at the fence check).
--  * The stops it finds are kept for this walk (st.out). On reaching one, the next is
--    handed out with no new search. Anywhere else, or for another place, a new search.
--  * No way round, or stuck on the way to a stop: back to the plain walk (st.noRound
--    on a stuck walk, as before).
-- Call rate: where planHop runs (a walk order, a planned stop reached, a stuck walk),
-- only with both ends outside: one line check, and a search only when that meets a
-- wall. See HN_Outside.lua for what a search costs. Nothing on a timer.
Walk.ROUND_MIN = 3      -- a walk shorter than this is left alone

local hitsBox = RouteMap.hitsBox

local function openGround(cell, x, y, z)
    local sq = cell:getGridSquare(x, y, z)
    return sq ~= nil and sq:getRoom() == nil and sq:isFree(false)
end

-- The first stop on the way round to square (gx, gy), or nil when the straight walk is
-- open or there is no way round. Returns the stop's x, y and the floor; a fourth value
-- of true (after three nils) says a way was looked for and there is none.
local function roundCorner(body, rec, st, gx, gy)
    if st.noRound then return nil end
    local z = math.floor(body:getZ())
    local sx, sy = math.floor(body:getX()), math.floor(body:getY())
    local o = st.out
    if o ~= nil and o.gx == gx and o.gy == gy and o.z == z and o.pts[o.i * 2 - 1] == sx and o.pts[o.i * 2] == sy then
        -- standing on the stop this walk was heading for: the next one, no new search
        o.i = o.i + 1
        if o.i >= o.n then
            st.out = nil -- (the last stop is the place itself: straight there)
            return nil
        end
        return o.pts[o.i * 2 - 1], o.pts[o.i * 2], z
    end
    st.out = nil
    local dx, dy = gx - sx, gy - sy
    if dx * dx + dy * dy < Walk.ROUND_MIN * Walk.ROUND_MIN then return nil end
    if math.abs(dx) > Outside.MAX_SPAN or math.abs(dy) > Outside.MAX_SPAN then return nil end
    -- (asked for this same walk already and there was no way: not looked for again)
    local no = st.outNo
    if no ~= nil and no.gx == gx and no.gy == gy and no.sx == sx and no.sy == sy then return nil, nil, nil, true end
    -- (under its own guard: a fault in here must not switch off all planning)
    local kind, hx, hy = HN.tryOnce("walk.outside", Outside.line, z, sx, sy, gx, gy)
    if kind == nil or kind < 2 then return nil end
    -- the ground to look over: both ends, and all of the building that was hit
    local x0, y0, x2, y2 = math.min(sx, gx), math.min(sy, gy), math.max(sx, gx) + 1, math.max(sy, gy) + 1
    local hsq = nil
    if hx ~= nil then hsq = getCell():getGridSquare(hx, hy, z) end
    local b = hsq ~= nil and hsq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil then
        local bx0, by0, bx2, by2 = def:getX(), def:getY(), def:getX2(), def:getY2()
        -- (the game's own box also takes in a building's outdoor areas; the box round
        -- the rooms is tighter, when the building is mapped)
        local m = RouteMap.maps[def:getIDString()]
        if m ~= nil and m.built and m.bx0 ~= nil then bx0, by0, bx2, by2 = m.bx0, m.by0, m.bx2, m.by2 end
        if bx0 < x0 then x0 = bx0 end
        if by0 < y0 then y0 = by0 end
        if bx2 > x2 then x2 = bx2 end
        if by2 > y2 then y2 = by2 end
    end
    x0, y0, x2, y2 = x0 - Outside.MARGIN, y0 - Outside.MARGIN, x2 + Outside.MARGIN, y2 + Outside.MARGIN
    local fence = Walk.COST_FENCE
    if st.fleeing then fence = fence / 2 end
    local t0 = getTimestampMs()
    local pts, n = HN.tryOnce("walk.outside", Outside.find, z, sx, sy, gx, gy, x0, y0, x2, y2, fence, Walk.COST_DOOR)
    local looked, asked = Outside.looked, Outside.asked
    if pts == nil and Outside.why == "walled in" then
        -- (v0.1.87, Joe's log: a fenced yard beside the house, its gate more than 3
        -- tiles out, read as "walled in") once more over a wider piece of ground
        local w = Outside.MARGIN_WIDE - Outside.MARGIN
        pts, n = HN.tryOnce("walk.outside", Outside.find, z, sx, sy, gx, gy, x0 - w, y0 - w, x2 + w, y2 + w, fence, Walk.COST_DOOR)
        looked, asked = looked + Outside.looked, asked + Outside.asked
    end
    local ms = getTimestampMs() - t0
    if pts == nil then
        st.outNo = { gx = gx, gy = gy, sx = sx, sy = sy }
        HN.dlog(Store.fullName(rec) .. " finds no way round outside to " .. gx .. "," .. gy .. " (" .. tostring(Outside.why) ..
            "; " .. looked .. " squares looked at, " .. (looked - asked) .. " of them known, " .. ms .. " ms)")
        return nil, nil, nil, true
    end
    if n < 2 then return nil end
    st.out = { gx = gx, gy = gy, z = z, pts = pts, n = n, i = 1 }
    HN.dlog(Store.fullName(rec) .. " works out the way round to " .. gx .. "," .. gy .. ": " .. (n - 1) .. " corner(s), " ..
        looked .. " squares looked at, " .. (looked - asked) .. " of them known, " .. ms .. " ms")
    return pts[1], pts[2], z
end

-- Both ends outside and the goal itself is the target: the corner becomes the next stop.
function Walk.planRound(body, rec, st, tx, ty)
    local cx, cy, z = roundCorner(body, rec, st, tx or rec.goalX, ty or rec.goalY)
    if cx == nil then return false end
    rec.viaX, rec.viaY, rec.viaZ = cx, cy, z
    st.cross = nil
    st.farLeg = true   -- "there" means standing on the corner square, not within a tile
    st.planned = true  -- so the next stop is asked for on reaching it
    st.round = true
    st.leaving, st.leavingFrom = nil, nil
    st.nearX, st.nearY = nil, nil
    HN.log(Store.fullName(rec) .. " goes round the building by " .. cx .. "," .. cy)
    return true
end

-- (v0.1.83, Joe's log) Sent back into the shop, she found the front door locked and
-- planned for the back door. The game's route to the back door ran straight through the
-- locked front door (a zombie body's route goes through any door a zombie could bang
-- on), so she stood there, the back door was written off as out of reach, and she broke
-- a window. Going round a building only covered a goal that is outside; the walk to
-- the outside of a door on the far side is the same problem.
-- Now, when she stands outside and the door or window she is heading for is reached
-- from outside, the same corners are used. Here they ride on the detour that fences
-- use (st.detour): a stop on the way that leaves the plan as it is, so nothing is
-- planned again at each corner. On reaching a corner the question is asked again from
-- there. Stuck on the way to a corner: no more corners on this walk (Walk.progress).
-- Call rate: when a stop is planned and at each corner reached, only standing outside
-- with an outside stop: the same line of squares and 4 corners as planRound.
function roundVia(body, rec, st)
    if st.nearX == nil or st.noRound or st.detour ~= nil then return false end
    local bsq = body:getCurrentSquare()
    if bsq == nil or bsq:getBuilding() ~= nil then return false end
    local z = math.floor(body:getZ())
    local nsq = getCell():getGridSquare(st.nearX, st.nearY, z)
    if nsq == nil or nsq:getBuilding() ~= nil then return false end
    local cx, cy = roundCorner(body, rec, st, st.nearX, st.nearY)
    if cx == nil then return false end
    -- one point (n = 2 reads bx, by), reached only when standing on that square
    st.detour = { ax = cx, ay = cy, bx = cx, by = cy, z = z, n = 2, round = true }
    HN.log(Store.fullName(rec) .. " goes round the building by " .. cx .. "," .. cy)
    return true
end

-- Knowing no way into the building: the next corner to walk to and look from, set as
-- the next stop. smashExtra: what the cheapest known smash adds, or nil when there is
-- none; looking round is skipped when it would cost more than that.
local function exploreNext(body, rec, st, m, smashExtra)
    if st.noExplore or m.bx0 == nil then return false end
    local x0, y0, x2, y2 = m.bx0, m.by0, m.bx2, m.by2
    local bx, by, z = body:getX(), body:getY(), math.floor(body:getZ())
    local function setOff(wx, wy)
        rec.viaX, rec.viaY, rec.viaZ = wx, wy, z
        st.cross = nil
        st.farLeg = true   -- "there" means standing on that square
        st.planned = true  -- so the plan is made again on reaching it
        st.explore = true
        st.leaving, st.leavingFrom, st.leavingL = nil, nil, nil
        st.nearX, st.nearY = nil, nil
    end
    -- (v0.1.86) Still on the way to the corner picked last time: a stop on the way
    -- round to it was reached (an odd-shaped house), so on to the next stop.
    -- (v0.1.87, Joe's log: five tiles short of a corner she saw something she could
    -- not use, picked afresh, and turned round for the corner at the other end) The
    -- corner is kept until she stands on it, whatever she sees on the way.
    local go = st.lapGo
    if go ~= nil and go.m == m and not (go.x == math.floor(bx) and go.y == math.floor(by)) then
        local wx, wy, _, noWay = roundCorner(body, rec, st, go.x, go.y)
        if not noWay then
            if wx == nil then wx, wy = go.x, go.y end
            setOff(wx, wy)
            return true
        end
        -- (no way to it from here after all: another corner, below)
    end
    st.lapGo = nil
    -- (v0.1.86) Standing inside the box round the rooms (the nook of an L-shaped
    -- house) used to mean no looking round at all. Now any corner may be picked from
    -- there, and the walk to it is worked out over open ground.
    local inBox = bx >= x0 and bx < x2 and by >= y0 and by < y2
    local cost = (x2 - x0) + (y2 - y0) -- half the way round: where a door is found on average
    if st.fleeing then cost = cost * Walk.LOOK_HURRY end
    if smashExtra ~= nil and cost > smashExtra then
        HN.dlog(Store.fullName(rec) .. " doesn't walk round looking for a door (" .. math.floor(cost + 0.5) ..
            " tiles of walking against " .. math.floor(smashExtra + 0.5) .. " for breaking in)")
        return false
    end
    local cell = getCell()
    local e = 0.05
    local sqx, sqy = math.floor(bx), math.floor(by)
    if st.lap == nil then st.lap = {} end
    -- The first corner is the nearest. After that, the one furthest from where the
    -- looking began, so they keep on round the back and don't turn back past the
    -- side they have already seen.
    local first = st.lapX == nil
    if first then st.lapX, st.lapY = bx, by end
    -- (v0.1.87, Joe's log: the corner she picked lay behind a fenced yard; she set
    -- off for it anyway by the game's route, through a gate and away from the house)
    -- A corner there is no way to over open ground is crossed off, and the next
    -- best one is taken: at most four tries, one for each corner.
    for _ = 1, 4 do
        if (st.lapN or 0) >= 4 then return false end
        local best, bc, cx, cy = nil, nil, nil, nil
        local best2, bc2, cx2, cy2 = nil, nil, nil, nil -- (a corner with the house in the straight line to it)
        for c = 1, 4 do
            local sx, sy = -1, -1
            if c == 2 or c == 3 then sx = 1 end
            if c >= 3 then sy = 1 end
            local px, py = x0 - 1, y0 - 1
            if sx > 0 then px = x2 end
            if sy > 0 then py = y2 end
            local ok = false
            for out = 0, 2 do
                if openGround(cell, px + sx * out, py + sy * out, z) then
                    px, py, ok = px + sx * out, py + sy * out, true
                    break
                end
            end
            if ok and px == sqx and py == sqy and not st.lap[c] then
                st.lap[c] = true -- standing on it: looked from here already
                st.lapN = (st.lapN or 0) + 1
            end
            if ok and not st.lap[c] then
                local d2
                if first then d2 = -HN.dist2(bx, by, px + 0.5, py + 0.5)
                else d2 = HN.dist2(st.lapX, st.lapY, px + 0.5, py + 0.5) end
                if inBox or not hitsBox(bx, by, px + 0.5, py + 0.5, x0 + e, y0 + e, x2 - e, y2 - e) then
                    if best == nil or d2 > best then best, bc, cx, cy = d2, c, px, py end
                elseif best2 == nil or d2 > best2 then
                    best2, bc2, cx2, cy2 = d2, c, px, py
                end
            end
        end
        -- (v0.1.87) none left along a side she stands on: one on the far side of the
        -- house then, walked to round the house
        if bc == nil then bc, cx, cy = bc2, cx2, cy2 end
        if bc == nil then return false end
        st.lap[bc] = true
        st.lapN = (st.lapN or 0) + 1
        st.lapTo = bc
        -- the first stop on the way to that corner, when a wall stands in the straight line
        local wx, wy, _, noWay = roundCorner(body, rec, st, cx, cy)
        if not noWay then
            if wx == nil then wx, wy = cx, cy end
            st.lapGo = { x = cx, y = cy, m = m }
            setOff(wx, wy)
            HN.log(Store.fullName(rec) .. " knows no way in and walks round the building to look, by " .. cx .. "," .. cy)
            return true
        end
        HN.dlog(Store.fullName(rec) .. " can't walk to the corner at " .. cx .. "," .. cy .. " to look from it")
    end
    return false
end

-- Once a second while walking (Walk.progress), only while st.lookM is set: what of that
-- building can be seen from here, in view? Seeing a way in while walking round to
-- look means the plan is made again there and then.
local function glance(body, rec, st)
    local bsq = body:getCurrentSquare()
    if bsq == nil or bsq:getBuilding() ~= nil then return end
    local learned, more = Know.lookOut(body, rec, st, st.lookM, true, Know.LOOK_GLANCE)
    if not more then st.lookM = nil end
    -- (v0.1.87, Joe's log: on her way round to break a window she walked past an open
    -- door) Seeing a new way in also counts while on the way to break in, or to a way
    -- she was only guessing at: the plan is made afresh with what she knows now.
    local p = st.route
    local lastResort = p ~= nil and (p.smash or p.any) and st.smash == nil
    if learned > 0 and rec.goalX ~= nil and (st.explore or lastResort) then
        -- (the corner she was heading for stays hers: exploreNext goes on to it if
        -- what she saw is no use)
        if lastResort then st.route = nil end
        rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
        st.farLeg = nil
        st.detour = nil
        st.cross = nil
        Walk.planHop(body, rec, st, true)
        return true
    end
end

Walk.glance = glance

-- (v0.1.110, Joe's test: a grocery store, the front door locked and the two windows
-- beside it fixed shut. With no zombies anywhere near he set off on a walk right round
-- the store, three sides of it, before he found the back door. Joe: "realistically,
-- he'd probably break the window")
-- What breaking in costs from where they stand: the walk to that window (round the
-- building if need be) and the smash itself. Until now this was the whole smash plan
-- less the straight line to the goal, which also counted the doors and the walking
-- inside the building; any way in has those, so breaking in read about ten tiles
-- dearer than it is and the long walk won. Against it stands the walk round to look,
-- taken as half the way round the rooms (exploreNext). So at a house (about 20 tiles
-- half way round) they still try the back before they break anything, and at a store
-- (35 here) they break the window they stand at. Zombies near the window make
-- breaking it dearer (the noise); being chased makes the walk dearer.
-- steps: the smash plan just made (RouteMap.plan), whose links still say which one is
-- the smash. Call rate: where a plan finds no way in without breaking something; one
-- pass over that plan's few stops, a handful of sums.
local function breakInCost(steps, sx, sy, m, rec)
    if steps == nil then return nil end
    for i = 1, #steps do
        local l = steps[i].l
        if l.smash then
            local walk = 0
            if i == 1 then
                local nx, ny = l.ax, l.ay
                if steps[i].side == 1 then nx, ny = l.bx, l.by end
                if m ~= nil and m.bx0 ~= nil then
                    walk = RouteMap.roundBox(sx, sy, nx, ny, m.bx0, m.by0, m.bx2, m.by2)
                else
                    walk = math.sqrt(HN.dist2(sx, sy, nx, ny))
                end
            end
            return walk + Walk.smashCost(l.ax, l.ay, l.z, rec)
        end
    end
    return nil
end

local function planOnFloor(body, rec, st, queue)
    if rec.goalX == nil then return false end
    st.rec = rec -- (whose memory of doors the plan reads; this session only)
    st.explore = nil
    local bsq = body:getCurrentSquare()
    local z = math.floor(body:getZ())
    if bsq == nil then return false end
    -- (v0.2.69) where this plan leads: the goal, or, with the goal on another floor,
    -- the stairs kept for this floor (addStairsVia)
    local tx, ty = rec.goalX, rec.goalY
    if rec.goalZ ~= z then
        local s = st.stairs
        if s == nil or s.z ~= z or s.done then return false end
        tx, ty = s.x, s.y
    end
    local gsq = getCell():getGridSquare(tx, ty, z)
    if gsq == nil then return false end
    local m1, w1 = RouteMap.mapFor(bsq, false)
    local m2, w2 = RouteMap.mapFor(gsq, false)
    if m1 == nil and m2 == nil and not w1 and not w2 then
        -- open ground at both ends: is a building in the way? (v0.1.78, above)
        st.round = nil
        return HN.tryOnce("walk.round", Walk.planRound, body, rec, st, tx, ty) == true
    end
    st.round = nil
    -- same place: a walk inside one room asks for no map
    local startRoom, goalRoom = RouteMap.roomOf(bsq), RouteMap.roomOf(gsq)
    if startRoom == goalRoom then return false end
    if w1 or w2 then
        if queue then RouteMap.mapFor(bsq, true); RouteMap.mapFor(gsq, true) end
        return "wait"
    end
    -- (v0.1.84) what they know of the ways in and out, before any plan: the room
    -- they stand in, or, from outside, a look at the building they are heading into
    if startRoom ~= "out" then
        if m1 ~= nil then Know.learnRoom(rec, st, m1, startRoom) end
    elseif m2 ~= nil then
        st.roomSeen = nil
        Know.lookOut(body, rec, st, m2, false, Know.LOOK_TURN)
        st.lookM = m2 -- and they keep an eye on it as they walk (glance)
    end
    local bx, by = math.floor(body:getX()), math.floor(body:getY())
    -- (v0.1.75) the plan made for this walk: at each stop, only the next door or
    -- window on it is checked (one link: a few game calls), not every link in the
    -- building again. Anything else (a new goal, the next link now shut, locked or
    -- marked bad, or the survivor not where the plan expects): plan again.
    -- (v0.1.76) and every stop still ahead on it is checked too, so a barricade or a
    -- wall put in further on is seen at the next door, not only on reaching it; a
    -- building whose map was dropped as changed (HN_RouteMap) means a fresh plan.
    local l, side, hops, text, steps
    local p = st.route
    if p ~= nil and p.gx == tx and p.gy == ty and p.z == z and p.i <= #p.steps
            and sameMaps(p, m1, m2) then
        local s = p.steps[p.i]
        local near = s.l.a
        if s.side == 1 then near = s.l.b end
        local ahead = near == startRoom
        st.anyWay = p.any or nil -- (a plan made "going looking" stays usable as it was made)
        for j = p.i, #p.steps do
            if not ahead then break end
            if stepCost(p.steps[j], st, p.smash) == nil then
                ahead = false
                HN.log(Store.fullName(rec) .. " finds the " .. p.steps[j].l.kind .. " at " .. p.steps[j].l.ax .. "," .. p.steps[j].l.ay ..
                    " on their way can't be used now, and plans again")
            end
        end
        if ahead and stepCost(s, st, p.smash) ~= nil then
            l, side, hops = s.l, s.side, #p.steps - p.i + 1
            p.i = p.i + 1
            local stops = " stops"
            if hops == 1 then stops = " stop" end
            text = nil
            HN.log(Store.fullName(rec) .. " keeps to the plan: " .. l.kind .. " " .. l.ax .. "," .. l.ay .. " (" .. hops .. stops .. " left)")
        end
        st.anyWay = nil
    end
    if l == nil then
        Walk.plans = Walk.plans + 1
        -- smashing is the last resort (plan): only when there is no chain without one
        local smash, any = false, false
        local function plan(allowSmash)
            return RouteMap.plan(m1, m2, startRoom, goalRoom, bx, by, tx, ty, z, linkCost, st, allowSmash)
        end
        -- (v0.1.84) In order: 1 the ways they know, nothing broken. 2 standing
        -- outside: walk round the building to look, if that is less trouble than
        -- breaking in. 3 indoors: go looking through the building. 4 break a window
        -- they know won't open. 5 and 6: any way at all, then any way with a smash
        -- (what a look round could not show them; stands in for searching further).
        l, side, hops, text, steps = plan(false)
        if l == nil then
            local sl, _, _, _, ssteps = plan(true)
            if startRoom == "out" and m2 ~= nil then
                local smashExtra = nil
                if sl ~= nil then smashExtra = breakInCost(ssteps, bx, by, m2, rec) end
                if exploreNext(body, rec, st, m2, smashExtra) then
                    st.route = nil
                    return true
                end
            end
            if startRoom ~= "out" then
                st.anyWay = true
                l, side, hops, text, steps = plan(false)
                st.anyWay = nil
                any = l ~= nil
            end
            if l == nil and sl ~= nil then
                smash = true
                l, side, hops, text, steps = plan(true) -- (again: the runs between reset what a link says)
            end
            if l == nil then
                st.anyWay = true
                l, side, hops, text, steps = plan(false)
                if l == nil then
                    smash = true
                    l, side, hops, text, steps = plan(true)
                end
                st.anyWay = nil
                any = l ~= nil
            end
        end
        if l == nil then
            st.route = nil
            return false
        end
        st.route = { steps = steps, i = 2, gx = tx, gy = ty, z = z, smash = smash, m1 = m1, m2 = m2, any = any }
    end
    local nx, ny, fx, fy = l.ax, l.ay, l.bx, l.by
    if side == 1 then nx, ny, fx, fy = l.bx, l.by, l.ax, l.ay end
    local obj = l.live
    -- (v0.1.82, Joe's log: out by the back door, led back in by the game's route,
    -- stuck, out by the back door again, over and over) Leaving this same place by
    -- this same door or window a second time on one walk means the first time led
    -- back here. It is struck off for this walk and the plan is made again without
    -- it: another door, a window, or as the last resort a smash. One table lookup.
    if st.from ~= nil and st.from[obj] == startRoom and not st.replanning then
        if st.bad == nil then st.bad = {} end
        st.bad[obj] = true
        st.route = nil
        HN.log(Store.fullName(rec) .. " has been through the " .. tostring(l.liveKind) .. " at " .. l.ax .. "," .. l.ay ..
            " already and ended up back here; looking for another way")
        st.replanning = true
        local again = Walk.planHop(body, rec, st, queue)
        st.replanning = nil
        return again
    end
    -- (written into st.from only once she has stepped through: Walk.step)
    st.leaving, st.leavingFrom, st.leavingL = obj, startRoom, l
    rec.viaX, rec.viaY, rec.viaZ = nx, ny, z
    st.cross = { x = fx, y = fy, kind = l.liveKind, obj = obj, smash = l.smash, open = l.open }
    st.farLeg = nil
    if l.open and l.liveKind ~= "window" then
        -- an open door or an opening: nothing to do at the near side, so no stop there.
        -- Straight to the far side; the game's own route to that square is the doorway.
        rec.viaX, rec.viaY = fx, fy
        st.farLeg = true
    end
    if st.used == nil then st.used = {} end
    st.used[obj] = (st.used[obj] or 0) + 1
    st.lastCross = obj
    st.planned = true
    st.nearX, st.nearY = nx, ny -- (the side it is reached from: roundVia)
    if text ~= nil then
        local stops = " stops: "
        if hops == 1 then stops = " stop: " end
        HN.log(Store.fullName(rec) .. " plans a way with " .. hops .. stops .. text)
    end
    HN.tryOnce("walk.roundVia", roundVia, body, rec, st)
    return true
end

-- (v0.2.69) The plan for this floor, and what is left when there is none to make on
-- the way to another floor: no door between her and the stairs (the same room, open
-- ground all the way, or no way known), so the stairs are the next stop, as they
-- always were. Standing at them, they are done with, and the walk goes on to the goal.
function Walk.planHop(body, rec, st, queue)
    local r = planOnFloor(body, rec, st, queue)
    local s = st.stairs
    if r == false and s ~= nil and not s.done and rec.goalX ~= nil and rec.viaX == nil then
        local z = math.floor(body:getZ())
        if s.z == z and rec.goalZ ~= z then
            if HN.dist2(body:getX(), body:getY(), s.x + 0.5, s.y + 0.5) <= Walk.ARRIVE_D2 then
                s.done = true
            else
                rec.viaX, rec.viaY, rec.viaZ = s.x, s.y, z
                st.cross, st.farLeg = nil, nil
            end
        end
    end
    return r
end

-- Stuck: walk to the near side of another way through first. Returns true if found.
function Walk.pickWayThrough(body, rec, st)
    st.picks = (st.picks or 0) + 1
    if st.picks > Walk.MAX_PICKS then
        HN.log(Store.fullName(rec) .. " gave up walking to " .. rec.goalX .. "," .. rec.goalY ..
            " (tried " .. Walk.MAX_PICKS .. " ways through)")
        Move.event(rec, st, "gave up")
        stop(rec)
        return false
    end
    -- rooms and doors first (route map); the look-around below is the fallback
    local planned = Walk.planHop(body, rec, st, true)
    if planned == "wait" then
        -- the building's map is being built (a few rooms per pass): this stuck event
        -- doesn't count, the next one plans
        st.picks = st.picks - 1
        if st.retries > 0 then st.retries = st.retries - 1 end
        if not st.mapWait then
            st.mapWait = true
            HN.dlog(Store.fullName(rec) .. " is working out the building's rooms and doors")
        end
        return false
    end
    if planned then return true end
    -- (v0.2.69) on the way to the stairs with no plan to make: the look-around below
    -- weighs doors by the goal, which is on another floor, so it is not asked
    if rec.goalZ ~= math.floor(body:getZ()) then return false end
    local seen = nil
    if HN.debug then seen = {} end
    local nx, ny, fx, fy, kind, obj, cost, zeds, open = Walk.findWayThrough(body, rec, st, Walk.WAY_RADIUS, seen)
    if seen ~= nil then
        if #seen == 0 then seen[1] = "no doors or windows" end
        HN.log(Store.fullName(rec) .. " looked within " .. Walk.WAY_RADIUS .. " tiles: " .. table.concat(seen, ", "))
    end
    if nx == nil then
        HN.log(Store.fullName(rec) .. " finds no other door or window within " .. Walk.WAY_RADIUS .. " tiles")
        return false
    end
    rec.viaX, rec.viaY, rec.viaZ = nx, ny, math.floor(body:getZ())
    st.nearX, st.nearY = nil, nil
    st.cross = { x = fx, y = fy, kind = kind, obj = obj, smash = (zeds ~= nil), open = open }
    if st.used == nil then st.used = {} end
    st.used[obj] = (st.used[obj] or 0) + 1 -- costs more next time on this walk
    st.lastCross = obj                      -- going straight back costs most
    local note = ""
    if zeds ~= nil then note = " to smash it (weight " .. cost .. ", " .. zeds .. " zombies near)" end
    local what = kind
    if open then
        what = "open " .. kind
        if kind == "window" and obj:isDestroyed() then
            what = "broken window"
            if not obj:isGlassRemoved() then what = "broken window (glass still in it)" end
        end
    end
    HN.log(Store.fullName(rec) .. " heads for the " .. what .. " at " .. fx .. "," .. fy .. " first" .. note)
    return true
end

-- A "send here" order. The game finds the route; a stuck walk then plans over the
-- room-and-door map, or looks for another way through (above).
function Walk.goPlanned(body, rec, st, x, y, z)
    -- (v0.1.45: every walk order plans before the first step, see Walk.go)
    Walk.go(body, rec, st, x, y, z, nil, nil, "send here")
end

-- For later programs (plan: hostile survivors breaking into a base): smash this window
-- with the swing animation. Not used by ordinary walking.
function Walk.smashWindow(body, rec, st, w, x, y)
    return startSmash(w, body, rec, st, x, y)
end

-- Stairs via point for a goal on another floor (see header). Returns x, y on the
-- body's floor, or nil.
function Walk.findStairsVia(body, gx, gy, gz, radius)
    local cell = getCell()
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    if gz == bz then return nil end
    local bestD, vx, vy = nil, nil, nil
    local function consider(x, y)
        local d = math.sqrt(HN.dist2(bx, by, x, y)) + math.sqrt(HN.dist2(x, y, gx, gy))
        if bestD == nil or d < bestD then bestD, vx, vy = d, x, y end
    end
    for oy = -radius, radius do
        for ox = -radius, radius do
            local x, y = bx + ox, by + oy
            if gz > bz then
                local sq = cell:getGridSquare(x, y, bz)
                if sq ~= nil and sq:HasStairs() then consider(x, y) end
            else
                local top = cell:getGridSquare(x, y, bz - 1)
                if top ~= nil and top:HasStairTop() then
                    local u = cell:getGridSquare(x, y, bz)
                    for k = 1, 4 do
                        local dx, dy = 0, 0
                        if k == 1 then dx = 1 elseif k == 2 then dx = -1 elseif k == 3 then dy = 1 else dy = -1 end
                        local l = cell:getGridSquare(x + dx, y + dy, bz)
                        if l ~= nil and l:canStand() and not (u ~= nil and (u:isWallTo(l) or u:isWindowTo(l))) then
                            consider(x + dx, y + dy)
                        end
                    end
                end
            end
        end
    end
    return vx, vy
end

-- Debug routes (on command only). Nearest low fence or window edge within radius of
-- (x, y, z). Returns goalX, goalY, crossX, crossY, nearX, nearY, or nil.
-- A low fence sits on a square's north edge (HoppableN) or west edge (HoppableW).
function Walk.findEdgeRoute(kind, x, y, z, radius)
    local cell = getCell()
    local bestD2, ax, ay, bx2, by2 = nil, nil, nil, nil, nil
    local function consider(px, py, qx, qy)
        local d2 = HN.dist2(px + 0.5, py + 0.5, x + 0.5, y + 0.5)
        local e2 = HN.dist2(qx + 0.5, qy + 0.5, x + 0.5, y + 0.5)
        if e2 < d2 then d2 = e2 end
        if bestD2 == nil or d2 < bestD2 then bestD2, ax, ay, bx2, by2 = d2, px, py, qx, qy end
    end
    for oy = -radius, radius do
        for ox = -radius, radius do
            local sx, sy = x + ox, y + oy
            local sq = cell:getGridSquare(sx, sy, z)
            if sq ~= nil then
                if kind == "fence" then
                    if sq:has(IsoFlagType.HoppableN) then consider(sx, sy - 1, sx, sy) end
                    if sq:has(IsoFlagType.HoppableW) then consider(sx - 1, sy, sx, sy) end
                else
                    for k = 1, 2 do
                        local dx, dy = 1, 0
                        if k == 2 then dx, dy = 0, 1 end
                        local nb = cell:getGridSquare(sx + dx, sy + dy, z)
                        local w = nb ~= nil and sq:getWindowTo(nb) or nil
                        if w ~= nil and not w:isBarricaded() and (not w:isPermaLocked() or not w:isInvincible()) then
                            consider(sx, sy, sx + dx, sy + dy)
                        end
                    end
                end
            end
        end
    end
    if bestD2 == nil then return nil end
    -- near side = closer to (x, y); goal one tile past the far side if that is floor
    local nx, ny, fx, fy = ax, ay, bx2, by2
    if HN.dist2(bx2, by2, x, y) < HN.dist2(ax, ay, x, y) then nx, ny, fx, fy = bx2, by2, ax, ay end
    local gx, gy = fx + (fx - nx), fy + (fy - ny)
    local past = cell:getGridSquare(gx, gy, z)
    if past == nil or not past:isFree(false) or not past:TreatAsSolidFloor() then gx, gy = fx, fy end
    return gx, gy, fx, fy, nx, ny
end

-- Debug route: a standing spot on the next floor up (or down if there are no stairs up)
-- near the nearest stairs. Returns goalX, goalY, goalZ, stairsX, stairsY, or nil.
function Walk.findStairsGoal(x, y, z, radius)
    local cell = getCell()
    for pass = 1, 2 do
        local up = (pass == 1)
        local sz = z
        if not up then sz = z - 1 end
        local bestD2, sx, sy = nil, nil, nil
        if sz >= 0 then
            for oy = -radius, radius do
                for ox = -radius, radius do
                    local sq = cell:getGridSquare(x + ox, y + oy, sz)
                    if sq ~= nil and sq:HasStairs() then
                        local d2 = ox * ox + oy * oy
                        if bestD2 == nil or d2 < bestD2 then bestD2, sx, sy = d2, x + ox, y + oy end
                    end
                end
            end
        end
        if sx ~= nil then
            local gz = z + 1
            if not up then gz = z - 1 end
            for r = 1, 3 do
                for oy = -r, r do
                    for ox = -r, r do
                        local g = cell:getGridSquare(sx + ox, sy + oy, gz)
                        if g ~= nil and g:canStand() and not g:HasStairs() and not g:HasStairsBelow() then
                            return sx + ox, sy + oy, gz, sx, sy
                        end
                    end
                end
            end
        end
    end
    return nil
end

return Walk
