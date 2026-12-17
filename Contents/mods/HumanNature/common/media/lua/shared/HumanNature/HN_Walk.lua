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
--  * planRoute() runs on a "send here" order and when a walk is stuck (at most once per
--    3 s per NPC); see the route planner below.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Move = require "HumanNature/HN_Move"

local Walk = {}
HN.Walk = Walk

Walk.ARRIVE_D2 = 1.0      -- within 1 tile of the goal tile center = arrived
-- Stuck = (a) not moving at all for 3 s, or (b) no step of 1 tile closer to the goal
-- in 20 s. v0.1.4 counted under 0.25 tiles a second as stuck, but bodies walk at
-- zombie speed (about 0.2-0.4 tiles a second in the test) and two gave up 2 tiles
-- short while still walking.
Walk.STUCK_MOVE_D2 = 0.0025 -- moved less than 0.05 tiles in a second = not moving
Walk.STUCK_SECONDS = 3    -- 3 progress checks without moving = stuck
Walk.PROGRESS_STEP = 1.0  -- tiles closer to the goal that count as progress
Walk.NO_PROGRESS_MS = 20000
Walk.MAX_RETRIES = 3      -- re-path this many times, then give up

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
local function routeDoor(door, a, b)
    if not canTry(door) then return false end
    local locked = door:isLocked() or door:isLockedByKey()
    if not locked and instanceof(door, "IsoThumpable") and door:isLockedByPadlock() then locked = true end
    if not locked then return true end
    return a:getRoom() ~= nil and b:getRoom() ~= nil
end
Walk.routeDoor = routeDoor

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

-- A window that can be opened, or smashed when it is locked for good (Joe's call,
-- 2026-12-16: survivors smash those, as a player has to).
local function routeWindow(w)
    if w:isBarricaded() or w:isDestroyed() then return false end
    return not w:isPermaLocked() or not w:isInvincible()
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
    if st ~= nil then Move.leg(st) end
    local r = st ~= nil and st.route or nil
    if r ~= nil and r.pts[r.k] ~= nil then
        local p = r.pts[r.k]
        body:pathToLocation(p.x, p.y, r.z)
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
    st.still = 0
    st.retries = 0
    st.bestD = nil
    st.bestAt = getTimestampMs()
end

local cancelSmash -- defined with the window smash code below

-- Goal on another floor and no via point yet: head for the stairs first.
local function addStairsVia(body, rec)
    if rec.viaX ~= nil or rec.goalZ == math.floor(body:getZ()) then return end
    local vx, vy = Walk.findStairsVia(body, rec.goalX, rec.goalY, rec.goalZ, 15)
    if vx ~= nil then
        rec.viaX, rec.viaY, rec.viaZ = vx, vy, math.floor(body:getZ())
        HN.log(Store.fullName(rec) .. " heads for the stairs at " .. vx .. "," .. vy .. " first")
    else
        HN.log(Store.fullName(rec) .. " found no stairs to floor " .. rec.goalZ .. " within 15 tiles")
    end
end

-- why: what the order is for, for the movement log ("send here", "flee", ...).
function Walk.go(body, rec, st, x, y, z, viaX, viaY, why)
    cancelSmash(body, st)
    Walk.setGoal(rec, x, y, z, viaX, viaY)
    Move.order(rec, st, x, y, z, why)
    resetProgress(st)
    st.bad = nil
    st.cross = nil
    st.route = nil
    st.blocked = nil
    st.lastX = body:getX()
    st.lastY = body:getY()
    HN.tryOnce("walk.stairsVia", addStairsVia, body, rec)
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

-- Re-issue the saved goal (after a body is rebuilt).
function Walk.resume(body, rec, st)
    cancelSmash(body, st)
    st.route = nil
    if rec.goalX == nil then return end
    resetProgress(st)
    st.lastX = body:getX()
    st.lastY = body:getY()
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

-- Door sound, as vanilla plays it ("WoodDoor" + "Open" and so on), from the body.
local function doorSound(door, body)
    body:getEmitter():playSoundImpl(door:getSoundPrefix() .. "Open", door)
end

-- Opens a closed door for a body. Returns true when it opened, or false and a reason.
-- 42.23 jar: IsoDoor.ToggleDoor ends by calling isLocalPlayer() on the character cast
-- to IsoPlayer, so for a zombie body it opens the door and then throws (v0.2.1 test:
-- one logged NullPointerException per door). So for an IsoDoor we make the same checks
-- vanilla makes for a non-player, flip it with ToggleDoorSilent (what Bandits Week One
-- uses), then do the parts ToggleDoorSilent skips: neighbor recalc, pathfinder update
-- (setSquareChanged), the redraw and the sound. Double and garage doors have several
-- pieces that ToggleDoorSilent would not move together, so bodies leave them shut for
-- now. IsoThumpable.ToggleDoor (player-built doors) has no such call and is used as is.
local function openDoor(door, body)
    if not canTry(door) then return false, "barricaded or blocked" end
    if instanceof(door, "IsoThumpable") then
        door:ToggleDoor(body)
        if door:IsOpen() then return true end
        return false, "locked"
    end
    if IsoDoor.getDoubleDoorIndex(door) ~= -1 then return false, "a double door (not handled yet)" end
    if IsoDoor.getGarageDoorIndex(door) ~= -1 then return false, "a garage door (not handled yet)" end
    -- Vanilla, non-player: a locked door stays shut unless it is a hoppable (half) door.
    if (door:isLocked() or door:isLockedByKey()) and not door:isHoppable() then return false, "locked" end
    door:ToggleDoorSilent()
    if not door:IsOpen() then return false, "stuck" end
    local sq = door:getSquare()
    sq:RecalcAllWithNeighbours(true)
    sq:setSquareChanged()
    door:invalidateRenderChunkLevel(256)
    HN.tryOnce("walk.doorSound", doorSound, door, body)
    return true
end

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
    st.smash = { w = w, x = x, y = y, t = getTimestampMs(), hit = false }
    body:setVariable("bPathfind", false)
    body:setMoving(false)
    body:faceLocation(x + 0.5, y + 0.5)
    body:setVariable("HNSmashHit", false)
    body:setVariable("HNSmash", true)
    HN.dlog(Store.fullName(rec) .. " starts smashing the window at " .. x .. "," .. y)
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
    local now = getTimestampMs()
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
local function tryOpen(obj, kind, body, rec, st, x, y, adjacent)
    if st.smash ~= nil then return false end
    if st.bad ~= nil and st.bad[obj] then return false end
    local why
    if kind == "window" then
        if routeWindow(obj) and obj:isPermaLocked() then
            if adjacent then startSmash(obj, body, rec, st, x, y) end
            return false
        elseif routeWindow(obj) then
            obj:ToggleWindow(body)
            if obj:IsOpen() then
                st.windowsOpened = st.windowsOpened + 1
                HN.log(Store.fullName(rec) .. " opened a window at " .. x .. "," .. y)
                return true
            end
        end
        why = windowProblem(obj)
    else
        local ok
        ok, why = openDoor(obj, body)
        if ok then
            st.doorsOpened = st.doorsOpened + 1
            HN.log(Store.fullName(rec) .. " opened a door at " .. x .. "," .. y)
            return true
        end
    end
    if st.bad == nil then st.bad = {} end
    st.bad[obj] = true
    HN.log(Store.fullName(rec) .. " can't open the " .. kind .. " at " .. x .. "," .. y .. ": " .. tostring(why))
    return false
end

-- State name and tiles to goal, for stuck lines (only logged when stuck).
local function stuckInfo(body, rec)
    local state = HN.tryOnce("walk.stateName", function() return body:getCurrentStateName() end)
    local d = math.floor(math.sqrt(HN.dist2(body:getX(), body:getY(), rec.goalX + 0.5, rec.goalY + 0.5)) + 0.5)
    return "state " .. tostring(state) .. ", " .. d .. " tiles from the goal"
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
    local here = HN.dist2(cx, cy, gx, gy)
    -- 4 neighbors
    local nb = cell:getGridSquare(cx + 1, cy, cz)
    if nb ~= nil and HN.dist2(cx + 1, cy, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx + 1, cy, true) end
    end
    nb = cell:getGridSquare(cx - 1, cy, cz)
    if nb ~= nil and HN.dist2(cx - 1, cy, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx - 1, cy, true) end
    end
    nb = cell:getGridSquare(cx, cy + 1, cz)
    if nb ~= nil and HN.dist2(cx, cy + 1, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx, cy + 1, true) end
    end
    nb = cell:getGridSquare(cx, cy - 1, cz)
    if nb ~= nil and HN.dist2(cx, cy - 1, gx, gy) < here then
        local d, k = closedCrossing(cur, nb)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx, cy - 1, true) end
    end
    -- one tile further on the main axis
    local ax, ay = gx - cx, gy - cy
    local sx, sy = 0, 0
    if math.abs(ax) >= math.abs(ay) then sx = sign(ax) else sy = sign(ay) end
    if sx ~= 0 or sy ~= 0 then
        local a = cell:getGridSquare(cx + sx, cy + sy, cz)
        local b = cell:getGridSquare(cx + sx * 2, cy + sy * 2, cz)
        local d, k = closedCrossing(a, b)
        if d ~= nil then tryOpen(d, k, body, rec, st, cx + sx * 2, cy + sy * 2, false) end
    end
end

-- Every brain pass, for an NPC with a goal. Returns "arrived", "walking" or nil.
function Walk.step(body, rec, st)
    if st.smash ~= nil then
        HN.tryOnce("walk.smash", updateSmash, body, rec, st)
        return "walking"
    end
    if rec.goalX == nil then return nil end
    if st.route ~= nil then
        HN.tryOnce("walk.route", Walk.followRoute, body, rec, st)
        if st.route ~= nil or st.smash ~= nil then return "walking" end
    end
    if rec.viaX ~= nil then
        -- First leg: walking to the near side of a door.
        if HN.dist2(body:getX(), body:getY(), rec.viaX + 0.5, rec.viaY + 0.5) <= Walk.ARRIVE_D2
                and math.floor(body:getZ()) == (rec.viaZ or rec.goalZ) then
            HN.dlog(Store.fullName(rec) .. " reached the way through at " .. rec.viaX .. "," .. rec.viaY)
            local vx, vy, vz = rec.viaX, rec.viaY, rec.viaZ or rec.goalZ
            rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
            local cross = st.cross
            st.cross = nil
            if cross ~= nil then
                local cell = getCell()
                local obj, kind = closedCrossing(cell:getGridSquare(vx, vy, vz), cell:getGridSquare(cross.x, cross.y, vz))
                if obj ~= nil then HN.tryOnce("walk.cross", tryOpen, obj, kind, body, rec, st, cross.x, cross.y, true) end
            end
            if st.smash == nil then HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st) end
            resetProgress(st) -- second leg starts with a clean slate
            if st.smash == nil then HN.tryOnce("walk.path", issuePath, body, rec, st) end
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
-- Climb states, and the variable that holds how the climb is going.
local CLIMBS = { ClimbOverFenceState = "ClimbFenceOutcome", ClimbThroughWindowState = "ClimbWindowOutcome" }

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
    end
    return true
end

function Walk.progress(body, rec, st)
    if rec.goalX == nil then return end
    if st.smash ~= nil or HN.tryOnce("walk.climbing", climbing, body, rec, st) then
        st.still = 0
        st.bestAt = getTimestampMs()
        st.lastX, st.lastY = body:getX(), body:getY()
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
    local now = getTimestampMs()
    if st.bestD == nil or d <= st.bestD - Walk.PROGRESS_STEP then
        st.bestD = d
        st.bestAt = now
    end
    local noProgress = (now - st.bestAt) >= Walk.NO_PROGRESS_MS
    if st.still < Walk.STUCK_SECONDS and not noProgress then return end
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
    HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st)
    if rec.viaX == nil and rec.goalZ ~= math.floor(body:getZ()) then
        HN.tryOnce("walk.stairsVia", addStairsVia, body, rec)
    elseif rec.goalZ == math.floor(body:getZ()) then
        if st.route ~= nil then
            -- the hop we were on can't be walked: never plan through it again on this walk
            HN.tryOnce("walk.blockHop", Walk.blockHop, body, rec, st)
            st.route = nil
        end
        rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
        st.cross = nil
        HN.tryOnce("walk.plan", Walk.planFollow, body, rec, st)
    end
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
                    if door ~= nil and routeDoor(door, a, b) then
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

-- Route planner (v0.1.4). The zombie pathfinder treats every closed door and window as
-- a wall, so a walk whose only way in or out is closed just fails (the body drops to
-- idle). Joe's test: with a barricaded window in the way, "send here" never tried the
-- next window. This finds the cheapest way on the body's floor, counting closed doors
-- and windows we can open (or smash) as passable at a higher cost, and returns the
-- first one on that way. The body walks to its near side, opens it, and walks on.
-- Step costs: open floor 1, a closed door or window 5, a window to smash 8. Blocked:
-- walls, furniture (solid or solidtrans squares), no floor, barricades, locked doors
-- (except interior ones, as routeDoor says), and anything this walk already failed at.
-- Call rate: on a "send here" order, and when a walk is stuck (at most once per 3 s per
-- survivor). Never per frame. Search box: the body and goal plus 8 tiles round, at most
-- Walk.PLAN_MAX_SIDE tiles a side (48: 2304 squares); a goal further away is left to
-- the stuck retries. One square lookup per square, up to 4 edge checks per square.
Walk.PLAN_MARGIN = 8
Walk.PLAN_MAX_SIDE = 48
Walk.COST_OPEN, Walk.COST_CROSS, Walk.COST_SMASH = 1, 5, 8

-- Cost and crossing for one step a -> b (4 neighbors), or nil when blocked.
local function edgeKey(ax, ay, bx, by)
    if ax > bx or (ax == bx and ay > by) then ax, ay, bx, by = bx, by, ax, ay end
    return ax .. "," .. ay .. ">" .. bx .. "," .. by
end

local function stepCost(a, b, st)
    if st.blocked ~= nil and st.blocked[edgeKey(a:getX(), a:getY(), b:getX(), b:getY())] then return nil end
    local door = asDoor(a:getDoorTo(b))
    if door ~= nil then
        if door:IsOpen() then return Walk.COST_OPEN end
        if st.bad ~= nil and st.bad[door] then return nil end
        if routeDoor(door, a, b) then return Walk.COST_CROSS, door, "door" end
        return nil
    end
    local w = a:getWindowTo(b)
    if w ~= nil then
        if w:isBarricaded() then return nil end
        if w:IsOpen() or w:isDestroyed() then return Walk.COST_CROSS end -- climb through
        if st.bad ~= nil and st.bad[w] then return nil end
        if not routeWindow(w) then return nil end
        if w:isPermaLocked() then return Walk.COST_SMASH, w, "window" end
        return Walk.COST_CROSS, w, "window"
    end
    if a:isHoppableTo(b) then return Walk.COST_CROSS end -- low fence: climbed by the body
    if a:isWallTo(b) then return nil end
    return Walk.COST_OPEN
end

-- Returns the cheapest way to (gx, gy) as a list of squares from the body's square to
-- the goal, { x, y, obj, kind } each (obj/kind: the closed door or window crossed to
-- step onto that square), or nil and a reason.
function Walk.planRoute(body, gx, gy, st)
    local cell = getCell()
    local z = math.floor(body:getZ())
    local sx, sy = math.floor(body:getX()), math.floor(body:getY())
    local x0 = math.min(sx, gx) - Walk.PLAN_MARGIN
    local y0 = math.min(sy, gy) - Walk.PLAN_MARGIN
    local w = math.max(sx, gx) + Walk.PLAN_MARGIN - x0 + 1
    local h = math.max(sy, gy) + Walk.PLAN_MARGIN - y0 + 1
    if w > Walk.PLAN_MAX_SIDE or h > Walk.PLAN_MAX_SIDE then return nil, "too far to plan" end
    local sqs, floorOk = {}, {}
    local function node(x, y)
        if x < x0 or y < y0 or x >= x0 + w or y >= y0 + h then return nil end
        local i = (y - y0) * w + (x - x0)
        local ok = floorOk[i]
        if ok == nil then
            local q = cell:getGridSquare(x, y, z)
            ok = q ~= nil and q:TreatAsSolidFloor() and not q:isSolid() and not q:isSolidTrans()
            floorOk[i] = ok
            if ok then sqs[i] = q end
        end
        if not ok then return nil end
        return i
    end
    local start = node(sx, sy)
    if start == nil then
        -- the body stands on something odd (furniture edge); start there anyway
        start = (sy - y0) * w + (sx - x0)
        local q = cell:getGridSquare(sx, sy, z)
        if q == nil then return nil, "no square under the body" end
        sqs[start], floorOk[start] = q, true
    end
    local goal = node(gx, gy)
    if goal == nil then return nil, "the goal square is blocked" end
    local dist, prev, how = { [start] = 0 }, {}, {}
    local buckets, cost, maxCost = { [0] = { start } }, 0, 0
    local DX, DY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
    while cost <= maxCost do
        local list = buckets[cost]
        if list ~= nil then
            for li = 1, #list do
                local i = list[li]
                if dist[i] == cost then
                    if i == goal then
                        -- walk back to the start, then turn it round
                        local back = {}
                        local j = goal
                        while j ~= nil do
                            back[#back + 1] = j
                            j = prev[j]
                        end
                        local path = {}
                        for n = #back, 1, -1 do
                            local q = back[n]
                            local c = how[q]
                            path[#path + 1] = { x = q % w + x0, y = math.floor(q / w) + y0,
                                obj = c and c.obj or nil, kind = c and c.kind or nil }
                        end
                        return path
                    end
                    local a = sqs[i]
                    local ax, ay = i % w + x0, math.floor(i / w) + y0
                    for k = 1, 4 do
                        local n = node(ax + DX[k], ay + DY[k])
                        if n ~= nil then
                            local c, obj, kind = stepCost(a, sqs[n], st)
                            if c ~= nil then
                                local nd = cost + c
                                if dist[n] == nil or nd < dist[n] then
                                    dist[n] = nd
                                    prev[n] = i
                                    if obj ~= nil then how[n] = { obj = obj, kind = kind } else how[n] = nil end
                                    local b = buckets[nd]
                                    if b == nil then b = {}; buckets[nd] = b end
                                    b[#b + 1] = n
                                    if nd > maxCost then maxCost = nd end
                                end
                            end
                        end
                    end
                end
            end
            buckets[cost] = nil
        end
        cost = cost + 1
    end
    return nil, "no way through within " .. Walk.PLAN_MARGIN .. " tiles of the route"
end

-- Following a planned way (v0.1.5). v0.1.4 only used the plan to pick a door or window
-- and then gave the game's pathfinder the goal. That failed in Joe's test: zombie path
-- requests may go through anything a zombie can bang on (PathFindRequest sets canThump
-- for zombies, and the low-level search lets canThump movers through thumpable edges),
-- so the game's path went straight into the barricaded window, the body walked up to
-- it and stopped. Now the body walks our way in short hops: a waypoint at every turn,
-- before and after every door or window, and at least every Walk.HOP_MAX squares, so
-- no hop is long enough for the game to cut through a barricade. At the square before
-- a closed door or window, the body opens (or smashes) it, then goes on. If a hop
-- can't be walked, that step is marked blocked and the way is planned again.
-- Call rate: followRoute() runs on brain passes (~4/s) only while a survivor follows a
-- plan: one distance check, and a path order when it reaches a waypoint.
Walk.HOP_MAX = 3
Walk.WAYPOINT_D2 = 0.5 -- within 0.7 tiles of a waypoint's center counts as reached

local function buildWaypoints(path)
    local pts = {}
    local since = 0
    for i = 2, #path do
        local p = path[i]
        local nxt = path[i + 1]
        since = since + 1
        local keep = (i == #path) or since >= Walk.HOP_MAX or p.obj ~= nil
            or (nxt ~= nil and nxt.obj ~= nil)
        if not keep and nxt ~= nil then
            local prv = path[i - 1]
            if (p.x - prv.x) ~= (nxt.x - p.x) or (p.y - prv.y) ~= (nxt.y - p.y) then keep = true end -- a turn
        end
        if keep then
            local pt = { x = p.x, y = p.y, i = i }
            if nxt ~= nil and nxt.obj ~= nil then
                pt.cross = { obj = nxt.obj, kind = nxt.kind, x = nxt.x, y = nxt.y }
            end
            pts[#pts + 1] = pt
            since = 0
        end
    end
    return pts
end

-- Plans the walk to rec's goal and starts following it. Returns true when it did.
function Walk.planFollow(body, rec, st)
    if rec.goalX == nil or rec.goalZ ~= math.floor(body:getZ()) then return false end
    local path, why = Walk.planRoute(body, rec.goalX, rec.goalY, st)
    if path == nil then
        HN.log(Store.fullName(rec) .. " finds no way to " .. rec.goalX .. "," .. rec.goalY .. " (" .. tostring(why) .. ")")
        return false
    end
    if #path < 2 then return false end
    local pts = buildWaypoints(path)
    st.route = { path = path, pts = pts, k = 1, z = math.floor(body:getZ()), gx = rec.goalX, gy = rec.goalY }
    local crossings = {}
    for i = 2, #path do
        if path[i].obj ~= nil then crossings[#crossings + 1] = path[i].kind .. " at " .. path[i].x .. "," .. path[i].y end
    end
    local via = ""
    if #crossings > 0 then via = ", through the " .. table.concat(crossings, ", then the ") end
    HN.log(Store.fullName(rec) .. " plans a way to " .. rec.goalX .. "," .. rec.goalY .. ": " ..
        (#path - 1) .. " steps, " .. #pts .. " stops" .. via)
    resetProgress(st)
    return true
end

-- Each brain pass while following a plan.
function Walk.followRoute(body, rec, st)
    local r = st.route
    if r.gx ~= rec.goalX or r.gy ~= rec.goalY then
        st.route = nil -- the goal changed under the plan
        return
    end
    local p = r.pts[r.k]
    if p == nil then
        st.route = nil
        HN.tryOnce("walk.path", issuePath, body, rec, st)
        return
    end
    local bx, by = body:getX(), body:getY()
    local d2 = HN.dist2(bx, by, p.x + 0.5, p.y + 0.5)
    local reached = d2 <= Walk.WAYPOINT_D2 or (math.floor(bx) == p.x and math.floor(by) == p.y)
    -- the game's walk can end a little short of a stop: close and standing still counts
    if not reached and d2 <= 2.25 and body:getCurrentStateName() == "ZombieIdleState" then reached = true end
    if not reached then return end
    r.k = r.k + 1
    if p.cross ~= nil then
        local cell = getCell()
        local obj, kind = closedCrossing(cell:getGridSquare(p.x, p.y, r.z), cell:getGridSquare(p.cross.x, p.cross.y, r.z))
        if obj ~= nil then
            tryOpen(obj, kind, body, rec, st, p.cross.x, p.cross.y, true)
            if st.smash ~= nil then return end -- the swing re-paths to the next stop when done
            if st.bad ~= nil and st.bad[obj] then
                -- it would not open: plan again without it
                st.route = nil
                HN.tryOnce("walk.plan", Walk.planFollow, body, rec, st)
                HN.tryOnce("walk.path", issuePath, body, rec, st)
                return
            end
        end
    end
    if r.pts[r.k] == nil then st.route = nil end
    resetProgress(st)
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

-- Stuck on a hop: mark the step the body could not take, from the nearest square on
-- the plan to the next one, so the next plan goes another way.
function Walk.blockHop(body, rec, st)
    local r = st.route
    local bx, by = math.floor(body:getX()), math.floor(body:getY())
    local best, bestD = 1, nil
    for i = 1, #r.path do
        local d = HN.dist2(bx, by, r.path[i].x, r.path[i].y)
        if bestD == nil or d < bestD then best, bestD = i, d end
    end
    local a, b = r.path[best], r.path[best + 1]
    if b == nil then return end
    if st.blocked == nil then st.blocked = {} end
    st.blocked[edgeKey(a.x, a.y, b.x, b.y)] = true
    HN.log(Store.fullName(rec) .. " can't get from " .. a.x .. "," .. a.y .. " to " .. b.x .. "," .. b.y .. "; looking for another way")
end

-- A "send here" order: plan first and follow the plan.
function Walk.goPlanned(body, rec, st, x, y, z)
    Walk.go(body, rec, st, x, y, z, nil, nil, "send here")
    if HN.tryOnce("walk.plan", Walk.planFollow, body, rec, st) then
        HN.tryOnce("walk.path", issuePath, body, rec, st)
    end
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
