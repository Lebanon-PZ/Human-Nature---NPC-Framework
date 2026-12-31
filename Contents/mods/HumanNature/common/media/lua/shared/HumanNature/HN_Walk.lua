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

Walk.ARRIVE_D2 = 1.0
Walk.STUCK_MOVE_D2 = 0.0025
Walk.STUCK_SECONDS = 3
Walk.ORDER_GRACE_MS = 100
Walk.PROGRESS_STEP = 1.0
Walk.NO_PROGRESS_MS = 20000
Walk.MAX_RETRIES = 3
Walk.MAX_PICKS = 5
Walk.COST_REUSE = 8
Walk.COST_BACK = 20
Walk.FAIL_D = 1.5
Walk.PLAN_WAIT_MS = 3000

local function asDoor(obj)
    if obj == nil then return nil, false end
    if instanceof(obj, "IsoDoor") then return obj, obj:IsOpen() end
    if instanceof(obj, "IsoThumpable") and obj:isDoor() then return obj, obj:IsOpen() end
    return nil, false
end

local function canTry(door)
    if door:isBarricaded() or door:isObstructed() or door:isDestroyed() then return false end
    return true
end

local function routeDoor(door, a, b)
    return canTry(door)
end
Walk.routeDoor = routeDoor

local function opensNow(door, a, b)
    if not canTry(door) then return false end
    local locked = door:isLocked() or door:isLockedByKey()
    if not locked and instanceof(door, "IsoThumpable") and door:isLockedByPadlock() then locked = true end
    if not locked then return true end
    if door:getProperties() ~= nil and door:getProperties():has("forceLocked") then return false end
    return a:getRoom() ~= nil and b:getRoom() ~= nil
end

local function closedDoorBetween(a, b)
    if a == nil or b == nil then return nil end
    local door, open = asDoor(a:getDoorTo(b))
    if door ~= nil and not open then return door end
    return nil
end

local function closedWindowBetween(a, b)
    if a == nil or b == nil then return nil end
    local w = a:getWindowTo(b)
    if w == nil or w:IsOpen() or w:isDestroyed() then return nil end
    return w
end

local function routeWindow(w)
    return not w:isBarricaded() and not w:isDestroyed() and not w:isPermaLocked()
end

local function smashable(w)
    return not w:isBarricaded() and not w:isDestroyed() and w:isPermaLocked() and not w:isInvincible()
end
Walk.smashable = smashable

Walk.COST_OPEN_DOOR = 0
Walk.COST_DOOR = 2
Walk.COST_OPEN_WINDOW = 6
Walk.COST_GLASS = 6
Walk.COST_WINDOW = 8
Walk.COST_SMASH = 30
Walk.COST_PER_ZOMBIE = 3
Walk.ZOMBIE_RADIUS = 6

function Walk.smashCost(x, y, z, rec)
    local Flee = require "HumanNature/HN_Flee"
    local n = Flee.countNear(x + 0.5, y + 0.5, z, Walk.ZOMBIE_RADIUS)
    return Walk.COST_SMASH + Walk.COST_PER_ZOMBIE * n, n
end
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

local function closedCrossing(a, b)
    local d = closedDoorBetween(a, b)
    if d ~= nil then return d, "door" end
    local w = closedWindowBetween(a, b)
    if w ~= nil then return w, "window" end
    return nil, nil
end

function Walk.newState()
    return { lastX = 0, lastY = 0, still = 0, retries = 0, doorsOpened = 0, bad = nil,
             windowsOpened = 0, windowsSmashed = 0, bestD = nil, bestAt = 0, climbing = nil }
end

local function issuePath(body, rec, st)
    if rec.goalX == nil and rec.viaX == nil then return end
    if st ~= nil then Move.leg(st) end
    if st ~= nil and st.detour ~= nil then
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

local function resetProgress(st)
    st.orderAt = HN.now()
    st.still = 0
    st.retries = 0
    st.bestD = nil
    st.bestAt = HN.now()
end

local cancelSmash
local roundVia
local crossingOpen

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

local function stairsNext(rec, st)
    local s = st.stairs
    return s ~= nil and rec.viaX == s.x and rec.viaY == s.y and rec.viaZ == s.z
end

local function planFirst(body, rec, st, hold)
    st.planWait = nil
    if rec.viaX ~= nil and not stairsNext(rec, st) then return false end
    st.mayWait = true
    local p = HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true)
    st.mayWait = nil
    if p ~= "wait" then return false end
    st.planWait = HN.now()
    st.planHold = hold
    return hold
end

Walk.wakeHook = nil
Walk.keepBad = nil
Walk.downHook = nil
Walk.swingHook = nil
Walk.flinchHook = nil
Walk.rideHook = nil
function Walk.go(body, rec, st, x, y, z, viaX, viaY, why)
    if Walk.rideHook ~= nil and Walk.rideHook(rec) == true then return end
    st.turn = nil
    if st.pwait ~= nil then st.pwaitTurn = true end
    if st.swinging and Walk.swingHook ~= nil and HN.tryOnce("walk.swing", Walk.swingHook, body, rec, st, x, y, z, viaX, viaY, why) == true then return end
    if st.down ~= nil and Walk.downHook ~= nil and HN.tryOnce("walk.down", Walk.downHook, body, rec, st, x, y, z, viaX, viaY) == true then return end
    if (st.asleep or (st.goal ~= nil and st.goal.lying ~= nil)) and Walk.wakeHook ~= nil then
        HN.tryOnce("walk.wake", Walk.wakeHook, body, rec, st) end
    cancelSmash(body, st)
    st.arriveD2 = nil
    if st.flinch ~= nil and Walk.flinchHook ~= nil and HN.tryOnce("walk.flinch", Walk.flinchHook, body, rec, st, x, y, z, viaX, viaY, why) == true then return end
    Walk.setGoal(rec, x, y, z, viaX, viaY)
    Move.order(rec, st, x, y, z, why)
    resetProgress(st)
    st.bad = Walk.keepBad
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
    if st.outJob ~= nil then st.outJob.dead, st.outJob = true, nil end
    st.viaWait = nil
    st.lastX = body:getX()
    st.lastY = body:getY()
    st.stairs = nil
    HN.tryOnce("walk.stairsVia", addStairsVia, body, rec, st)
    if planFirst(body, rec, st, why ~= "flee") then return end
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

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

function Walk.halt(body, rec)
    stop(rec)
    if body:getCurrentSquare() ~= nil then body:setVariable("bPathfind", false) end
end

local function doorSound(door, body, what)
    body:getEmitter():playSoundImpl(door:getSoundPrefix() .. (what or "Open"), door)
end

local function rattle(door, body)
    doorSound(door, body, "Locked")
    if RenderEffectType ~= nil and RenderEffectType.Hit_Door ~= nil then
        door:setRenderEffect(RenderEffectType.Hit_Door, true)
    end
end

local function roomSide(door, body)
    local here = body:getCurrentSquare()
    local room = here ~= nil and here:getRoom() or nil
    if room == nil then return false end
    local sq = door:getSquare()
    if sq == nil then return false end
    if sq:getRoom() == room then return true end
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

Walk.SMASH_HIT_TIMEOUT_MS = 3000
Walk.SMASH_END_TIMEOUT_MS = 2500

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
    if body:getVariableBoolean("HNSmash") and now - sm.hitAt < Walk.SMASH_END_TIMEOUT_MS then return end
    cancelSmash(body, st)
    if rec.goalX ~= nil then
        resetProgress(st)
        issuePath(body, rec, st)
    end
end

local function tryOpen(obj, kind, body, rec, st, x, y, adjacent, allowSmash, nx, ny)
    if st.smash ~= nil then return false end
    if nx ~= nil and adjacent then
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
            st.lastOpened = obj
            HN.log(Store.fullName(rec) .. " opened a door at " .. x .. "," .. y)
            if nx ~= nil and rec.shut ~= nil then Know.forget(rec, nx, ny, x, y, math.floor(body:getZ())) end
            return true
        end
        if nx ~= nil then
            local forGood = true
            if why == "locked" then
                if instanceof(obj, "IsoThumpable") then
                    local here = body:getCurrentSquare()
                    forGood = here ~= nil and here:getRoom() ~= nil
                else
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

function crossingOpen(obj, kind)
    if kind == "door" then return obj:IsOpen() end
    return (obj:IsOpen() or obj:isDestroyed()) and not obj:isBarricaded()
end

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

local function openDoorsAhead(body, rec, st)
    local cur = body:getCurrentSquare()
    if cur == nil then return end
    local cell = getCell()
    local cx, cy, cz = cur:getX(), cur:getY(), cur:getZ()
    local gx, gy = rec.goalX, rec.goalY
    if rec.goalZ ~= cz and rec.viaX ~= nil and (rec.viaZ or cz) == cz then gx, gy = rec.viaX, rec.viaY end
    local here = HN.dist2(cx, cy, gx, gy)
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

local CLIMBS = { ClimbOverFenceState = "ClimbFenceOutcome", ClimbThroughWindowState = "ClimbWindowOutcome" }

Walk.COST_FENCE = 4
Walk.overHook = nil
Walk.FENCE_LOOK = 8
Walk.FENCE_AGAIN_MS = 3000
Walk.fenceHook = nil
local function fenceCost(rec, st)
    if Walk.fenceHook ~= nil and rec ~= nil and not st.fleeing then
        local c, l = HN.tryOnce("walk.fenceHook", Walk.fenceHook, rec, st)
        if c ~= nil then return c, l or Walk.FENCE_LOOK end
    end
    return Walk.COST_FENCE, Walk.FENCE_LOOK
end
Walk.DETOUR_D2 = 0.36

local function fenceOn(cell, x, y, z, dx, dy)
    local fx, fy, flag = x, y, IsoFlagType.HoppableW
    if dx > 0 then fx = x + 1 elseif dy > 0 then fy = y + 1 end
    if dy ~= 0 then flag = IsoFlagType.HoppableN end
    local sq = cell:getGridSquare(fx, fy, z)
    return sq ~= nil and sq:has(flag)
end

local function wayRound(cell, ex, ey, z, dx, dy, bx, by, tx, ty, look)
    local lx, ly = 0, 1
    if dx == 0 then lx, ly = 1, 0 end
    local direct = math.sqrt(HN.dist2(bx, by, tx, ty))
    local best, nx, ny = nil, nil, nil
    for s = 1, -1, -2 do
        local prev = cell:getGridSquare(ex, ey, z)
        for k = 1, look or Walk.FENCE_LOOK do
            local px, py = ex + lx * s * k, ey + ly * s * k
            local a = cell:getGridSquare(px, py, z)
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
                break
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
    if mx * mx + my * my < 0.0004 then return end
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
    local tx, ty = rec.goalX + 0.5, rec.goalY + 0.5
    if rec.viaX ~= nil then tx, ty = rec.viaX + 0.5, rec.viaY + 0.5 end
    local cost, far = fenceCost(rec, st)
    local extra, ax, ay, bx, by = wayRound(cell, ex, ey, z, dx, dy, x, y, tx, ty, far)
    if extra == nil then
        HN.dlog(Store.fullName(rec) .. " climbs the fence at " .. (ex + dx) .. "," .. (ey + dy) .. " (no way round within " .. far .. " tiles)")
        return
    end
    local walk = extra
    if st.fleeing then walk = extra * 2 end
    if walk > cost then
        HN.dlog(Store.fullName(rec) .. " climbs the fence at " .. (ex + dx) .. "," .. (ey + dy) .. " (walking round is " ..
            math.floor(extra + 0.5) .. " tiles further)")
        return
    end
    st.detour = { ax = ax, ay = ay, bx = bx, by = by, z = z, n = 1 }
    HN.log(Store.fullName(rec) .. " walks round the fence by " .. ax .. "," .. ay .. " (" .. math.floor(extra + 0.5) ..
        " tiles further; a climb counts as " .. cost .. ")")
    issuePath(body, rec, st)
end

Walk.BEHIND_R = 4
Walk.someoneBehind = nil
Walk.lastShut = nil
Walk.wantedHook = nil
Walk.holdHook = nil

local function doorBetween(cell, ax, ay, bx, by, z)
    local a = cell:getGridSquare(ax, ay, z)
    local b = cell:getGridSquare(bx, by, z)
    if a == nil or b == nil then return nil end
    local door = asDoor(a:getDoorTo(b))
    if door ~= nil and door:IsOpen() then return door, a, b end
    return nil
end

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
    elseif st.away ~= nil then why = "getting away from someone"
    elseif st.part ~= nil and st.part.k == "back" then
        if HN.tryOnce("back.behind", HN.Back.behind, st.part.plan, rec.id, near, far) ~= true then why = "backing off" end
    elseif goingIn then why = "going inside"
    elseif st.lastOpened == door then why = "as they found it" end
    if why == nil then return end
    if (Walk.wantedHook ~= nil and HN.tryOnce("walk.wanted", Walk.wantedHook, door, rec, far:getX(), far:getY(), z) == true)
        or Walk.someoneBehind ~= nil and HN.tryOnce("walk.behind", Walk.someoneBehind, body, rec, st, near:getX(), near:getY(), z) == true then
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
            local tried = st.retries
            resetProgress(st)
            st.retries = tried
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        end
    end
    if st.planWait ~= nil then
        st.mayWait = HN.now() - st.planWait < Walk.PLAN_WAIT_MS or nil
        local p = HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true)
        st.mayWait = nil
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
    if st.viaWait then
        st.mayWait, st.viaWait = true, nil
        local found = HN.tryOnce("walk.roundVia", roundVia, body, rec, st)
        st.mayWait = nil
        if found == true then
            resetProgress(st)
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        end
    end
    if st.detour ~= nil then
        local d = st.detour
        local tx, ty = d.ax, d.ay
        if d.n == 2 then tx, ty = d.bx, d.by end
        local at = HN.dist2(body:getX(), body:getY(), tx + 0.5, ty + 0.5) <= Walk.DETOUR_D2
        if d.round then at = math.floor(body:getX()) == tx and math.floor(body:getY()) == ty end
        if at then
            if d.n == 1 then d.n = 2 else st.detour = nil end
            st.fenceAt = HN.now() + Walk.FENCE_AGAIN_MS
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
        local there = HN.dist2(body:getX(), body:getY(), rec.viaX + 0.5, rec.viaY + 0.5) <= Walk.ARRIVE_D2
        if there and st.farLeg then
            there = math.floor(body:getX()) == rec.viaX and math.floor(body:getY()) == rec.viaY
                and CLIMBS[body:getCurrentStateName()] == nil
        end
        if there and math.floor(body:getZ()) == (rec.viaZ or rec.goalZ) then
            HN.dlog(Store.fullName(rec) .. " reached the way through at " .. rec.viaX .. "," .. rec.viaY)
            if stairsNext(rec, st) then st.stairs.done = true end
            st.nearX, st.nearY = nil, nil
            local vx, vy, vz = rec.viaX, rec.viaY, rec.viaZ or rec.goalZ
            rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
            local cross = st.cross
            if st.farLeg and st.leaving ~= nil then
                if st.from == nil then st.from = {} end
                st.from[st.leaving] = st.leavingFrom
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
                if obj == nil or st.smash ~= nil or crossingOpen(obj, kind) then
                    rec.viaX, rec.viaY, rec.viaZ = cross.x, cross.y, vz
                    st.farLeg = true
                else
                    st.picks = (st.picks or 0) - 1
                    HN.tryOnce("walk.wayThrough", Walk.pickWayThrough, body, rec, st)
                end
            elseif st.planned then
                if Walk.planOn(body, rec, st) then return "walking" end
            end
            if st.smash == nil then HN.tryOnce("walk.doors", openDoorsAhead, body, rec, st) end
            resetProgress(st)
            if st.smash == nil then HN.tryOnce("walk.path", issuePath, body, rec, st) end
        elseif st.farLeg and not st.round and HN.tryOnce("walk.reopen", Walk.reopen, body, rec, st) then
            resetProgress(st)
            HN.tryOnce("walk.path", issuePath, body, rec, st)
        elseif st.round or st.explore then
            HN.tryOnce("walk.gate", openGateAhead, body, rec, st, rec.viaX, rec.viaY)
        end
        return "walking"
    end
    local d2 = HN.dist2(body:getX(), body:getY(), rec.goalX + 0.5, rec.goalY + 0.5)
    if d2 <= (st.arriveD2 or Walk.ARRIVE_D2) and math.floor(body:getZ()) == rec.goalZ then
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
        if Walk.onClimb ~= nil then HN.tryOnce("walk.onClimb", Walk.onClimb, body, rec, st, state) end
    end
    return true
end

function Walk.progress(body, rec, st)
    if rec.goalX == nil then return end
    if st.planWait ~= nil and st.planHold then
        st.still = 0
        st.bestAt = HN.now()
        st.lastX, st.lastY = body:getX(), body:getY()
        return
    end
    if st.held ~= nil or st.smash ~= nil or HN.tryOnce("walk.climbing", climbing, body, rec, st) then
        st.still = 0
        st.bestAt = HN.now()
        st.lastX, st.lastY = body:getX(), body:getY()
        return
    end
    if st.lookM ~= nil and HN.tryOnce("walk.glance", Walk.glance, body, rec, st) then
        if st.planWait ~= nil and st.planHold then return end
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
    local tx, ty = rec.goalX, rec.goalY
    if rec.viaX ~= nil then tx, ty = rec.viaX, rec.viaY end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    local now = HN.now()
    if st.bestD == nil or d <= st.bestD - Walk.PROGRESS_STEP then
        st.bestD = d
        st.bestAt = now
    end
    local noProgress = (now - st.bestAt) >= Walk.NO_PROGRESS_MS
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
    if Walk.overHook ~= nil and HN.tryOnce("walk.over", Walk.overHook, body, rec, st) == true then return end
    HN.log(Store.fullName(rec) .. " is stuck, retry " .. st.retries .. " (" .. stuckInfo(body, rec) .. ")")
    Move.event(rec, st, "stuck")
    local here = body:getCurrentSquare()
    if here ~= nil and not Body.isStandable(here) then
        local f = Body.freeNear(math.floor(x), math.floor(y), math.floor(body:getZ()), 2)
        if f ~= nil then
            body:setX(f:getX() + 0.5); body:setY(f:getY() + 0.5)
            body:setLastX(f:getX() + 0.5); body:setLastY(f:getY() + 0.5)
            HN.log(Store.fullName(rec) .. " steps off the blocked square at " .. here:getX() .. "," .. here:getY() .. " onto " .. f:getX() .. "," .. f:getY())
            local vx, vy = rec.viaX, rec.viaY
            local bad, retries, cross = st.bad, st.retries, st.cross
            if stairsNext(rec, st) or cross ~= nil then vx, vy = nil, nil end
            if cross ~= nil and cross.obj ~= nil and retries > 1 then
                bad = bad or {}
                bad[cross.obj] = true
            end
            Walk.keepBad = bad
            Walk.go(body, rec, st, rec.goalX, rec.goalY, rec.goalZ, vx, vy, "off a blocked square")
            Walk.keepBad = nil
            if rec.goalX ~= nil then st.bad, st.retries = st.bad or bad, retries end
            return
        end
    end
    if st.detour ~= nil and st.detour.round then
        st.noRound = true
        HN.log(Store.fullName(rec) .. " can't get round the building that way; walking straight")
    end
    st.detour = nil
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
                if st.bad == nil then st.bad = {} end
                st.bad[st.cross.obj] = true
                HN.log(Store.fullName(rec) .. " can't reach the " .. st.cross.kind .. " at " .. st.cross.x .. "," .. st.cross.y .. "; looking for another way")
            end
            if st.explore then
                st.explore, st.noExplore = nil, true
                HN.log(Store.fullName(rec) .. " can't get round the building to look")
            end
            if st.round then
                st.round, st.noRound = nil, true
                HN.log(Store.fullName(rec) .. " can't get round the building that way; walking straight")
            end
            rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
            st.cross = nil
            st.farLeg = nil
        end
        if rec.viaX == nil then HN.tryOnce("walk.wayThrough", Walk.pickWayThrough, body, rec, st) end
    end
    if rec.goalX == nil then return end
    HN.tryOnce("walk.path", issuePath, body, rec, st)
end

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
    local nearA = HN.dist2(bA:getX(), bA:getY(), x, y) <= HN.dist2(bB:getX(), bB:getY(), x, y)
    local far, dirX, dirY
    if nearA then far, dirX, dirY = bB, bdx, bdy else far, dirX, dirY = bA, -bdx, -bdy end
    local gx, gy = far:getX(), far:getY()
    local past = cell:getGridSquare(gx + dirX, gy + dirY, z)
    if past ~= nil and past:isFree(false) and past:TreatAsSolidFloor() then
        gx, gy = gx + dirX, gy + dirY
    end
    local near = bA
    if not nearA then near = bB end
    return gx, gy, far:getX(), far:getY(), near:getX(), near:getY()
end

Walk.WAY_RADIUS = 6

local function inside(sq)
    return sq ~= nil and sq:getRoom() ~= nil
end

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
                                local known = Know.knownShut(rec, sx, sy, sx + dx, sy + dy, z)
                                if known == 2 or (known == 1 and not bodyIn) then ok, why = false, "found locked earlier" end
                            end
                        elseif obj:isBarricaded() then
                            ok, why = false, "barricaded"
                        elseif obj:IsOpen() or obj:isDestroyed() then
                            ok, cost, open = true, Walk.COST_OPEN_WINDOW, true
                            if obj:isDestroyed() and not obj:isGlassRemoved() then cost = cost + Walk.COST_GLASS end
                        elseif Know.knownShut(rec, sx, sy, sx + dx, sy + dy, z) == 0 or routeWindow(obj) then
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
                        if helps and near:getRoom() ~= bsq:getRoom() then helps, why = false, "can't be got to from here" end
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

Walk.remember, Walk.forget, Walk.knownShut = Know.remember, Know.forget, Know.knownShut
Walk.learnWay, Walk.knowsWay, Walk.lookOut = Know.learnWay, Know.knowsWay, Know.lookOut
Walk.LOOK_HURRY = 3

local function linkCost(l, st, allowSmash)
    if (l.a == "out" or l.b == "out") and st.rec ~= nil and not st.anyWay and not Know.knowsWay(st.rec, l) then return nil end
    if l.kind == "opening" then
        if st.bad ~= nil and st.bad[l] then return nil end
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
            if st.rec ~= nil and st.rec.shut ~= nil then Know.forget(st.rec, l.ax, l.ay, l.bx, l.by, l.z) end
        elseif routeDoor(obj, a, b) then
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

Walk.linkCost = linkCost
Walk.plans = 0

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

Walk.ROUND_MIN = 3

local hitsBox = RouteMap.hitsBox

local function openGround(cell, x, y, z)
    local sq = cell:getGridSquare(x, y, z)
    return sq ~= nil and sq:getRoom() == nil and sq:isFree(false)
end

Walk.WAY_AT_ONCE = 45
Walk.WAY_BITE = 30
Walk.ways = {}
function Walk.wayStep(w, left)
    if w.over then return true end
    local t0 = getTimestampMs()
    while true do
        if w.q == nil then
            local m = w.wide and Outside.MARGIN_WIDE - Outside.MARGIN or 0
            w.q = HN.tryOnce("walk.outside", Outside.start, w.z, w.sx, w.sy, w.gx, w.gy, w.x0 - m, w.y0 - m, w.x2 + m, w.y2 + m, w.fence, Walk.COST_DOOR)
            if w.q == nil then w.over, w.why = true, Outside.why break end
        end
        local done = HN.tryOnce("walk.outside", Outside.more, w.q, left)
        if done == nil then w.over, w.why = true, "it failed" break end
        if not done then break end
        w.looked, w.asked = (w.looked or 0) + w.q.looked, (w.asked or 0) + w.q.asked
        if w.q.pts ~= nil or w.q.why ~= "walled in" or w.wide then
            w.over, w.pts, w.n, w.why = true, w.q.pts, w.q.n, w.q.why
            break
        end
        w.q, w.wide = nil, true
        if left < 1000000 then break end
    end
    w.ms, w.bites = w.ms + getTimestampMs() - t0, (w.bites or 0) + 1
    if not w.over then return false end
    w.q = nil
    local looked, asked = w.looked or 0, w.asked or 0
    Outside.looked, Outside.asked, Outside.why = looked, asked, w.why or ""
    local cost = looked .. " squares looked at, " .. (looked - asked) .. " of them known, " .. w.ms .. " ms" .. (w.bites > 1 and " in " .. w.bites .. " bites" or "")
    if w.pts == nil then
        HN.dlog(w.name .. " finds no way round outside to " .. w.gx .. "," .. w.gy .. " (" .. tostring(w.why) .. "; " .. cost .. ")")
    elseif w.n >= 2 then
        HN.dlog(w.name .. " works out the way round to " .. w.gx .. "," .. w.gy .. ": " .. (w.n - 1) .. " corner(s), " .. cost)
    end
    return true
end
function Walk.waySteps()
    local l = Walk.ways
    while l[1] ~= nil and (l[1].dead or l[1].over) do table.remove(l, 1) end
    if l[1] ~= nil and Walk.wayStep(l[1], Walk.WAY_BITE) then table.remove(l, 1) end
end

local function roundCorner(body, rec, st, gx, gy)
    if st.noRound then return nil end
    local z = math.floor(body:getZ())
    local sx, sy = math.floor(body:getX()), math.floor(body:getY())
    local o = st.out
    if o ~= nil and o.gx == gx and o.gy == gy and o.z == z and o.pts[o.i * 2 - 1] == sx and o.pts[o.i * 2] == sy then
        o.i = o.i + 1
        if o.i >= o.n then
            st.out = nil
            return nil
        end
        return o.pts[o.i * 2 - 1], o.pts[o.i * 2], z
    end
    st.out = nil
    local w = st.outJob
    if w ~= nil and w.gx == gx and w.gy == gy and w.z == z then
        if not w.over then
            if st.mayWait then return nil, nil, nil, nil, "wait" end
            Walk.wayStep(w, 1000000)
        end
        st.outJob = nil
        if w.pts == nil then
            st.outNo = { gx = gx, gy = gy, sx = sx, sy = sy }
            return nil, nil, nil, true
        end
        if w.n < 2 then return nil end
        if w.sx == sx and w.sy == sy or HN.tryOnce("walk.outside", Outside.line, z, sx, sy, w.pts[1], w.pts[2]) ~= 2 then
            st.out = { gx = gx, gy = gy, z = z, pts = w.pts, n = w.n, i = 1 }
            return w.pts[1], w.pts[2], z
        end
    end
    if w ~= nil then w.dead, st.outJob = true, nil end
    local dx, dy = gx - sx, gy - sy
    if dx * dx + dy * dy < Walk.ROUND_MIN * Walk.ROUND_MIN then return nil end
    if math.abs(dx) > Outside.MAX_SPAN or math.abs(dy) > Outside.MAX_SPAN then return nil end
    local no = st.outNo
    if no ~= nil and no.gx == gx and no.gy == gy and no.sx == sx and no.sy == sy then return nil, nil, nil, true end
    local kind, hx, hy = HN.tryOnce("walk.outside", Outside.line, z, sx, sy, gx, gy)
    if kind == nil or kind < 2 then return nil end
    local x0, y0, x2, y2 = math.min(sx, gx), math.min(sy, gy), math.max(sx, gx) + 1, math.max(sy, gy) + 1
    local hsq = nil
    if hx ~= nil then hsq = getCell():getGridSquare(hx, hy, z) end
    local b = hsq ~= nil and hsq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil then
        local bx0, by0, bx2, by2 = def:getX(), def:getY(), def:getX2(), def:getY2()
        local m = RouteMap.maps[def:getIDString()]
        if m ~= nil and m.built and m.bx0 ~= nil then bx0, by0, bx2, by2 = m.bx0, m.by0, m.bx2, m.by2 end
        if bx0 < x0 then x0 = bx0 end
        if by0 < y0 then y0 = by0 end
        if bx2 > x2 then x2 = bx2 end
        if by2 > y2 then y2 = by2 end
    end
    x0, y0, x2, y2 = x0 - Outside.MARGIN, y0 - Outside.MARGIN, x2 + Outside.MARGIN, y2 + Outside.MARGIN
    local fence = fenceCost(rec, st)
    if st.fleeing then fence = fence / 2 end
    w = { z = z, sx = sx, sy = sy, gx = gx, gy = gy, x0 = x0, y0 = y0, x2 = x2, y2 = y2, fence = fence, name = Store.fullName(rec), ms = 0 }
    if not Walk.wayStep(w, st.mayWait and Walk.WAY_AT_ONCE or 1000000) then
        st.outJob = w
        Walk.ways[#Walk.ways + 1] = w
        return nil, nil, nil, nil, "wait"
    end
    local pts, n = w.pts, w.n
    if pts == nil then
        st.outNo = { gx = gx, gy = gy, sx = sx, sy = sy }
        return nil, nil, nil, true
    end
    if n < 2 then return nil end
    st.out = { gx = gx, gy = gy, z = z, pts = pts, n = n, i = 1 }
    return pts[1], pts[2], z
end

function Walk.planRound(body, rec, st, tx, ty)
    local cx, cy, z, _, wait = roundCorner(body, rec, st, tx or rec.goalX, ty or rec.goalY)
    if wait ~= nil then return wait end
    if cx == nil then return false end
    rec.viaX, rec.viaY, rec.viaZ = cx, cy, z
    st.cross = nil
    st.farLeg = true
    st.planned = true
    st.round = true
    st.leaving, st.leavingFrom = nil, nil
    st.nearX, st.nearY = nil, nil
    HN.log(Store.fullName(rec) .. " goes round the building by " .. cx .. "," .. cy)
    return true
end

function roundVia(body, rec, st)
    if st.nearX == nil or st.noRound or st.detour ~= nil then return false end
    local bsq = body:getCurrentSquare()
    if bsq == nil or bsq:getBuilding() ~= nil then return false end
    local z = math.floor(body:getZ())
    local nsq = getCell():getGridSquare(st.nearX, st.nearY, z)
    if nsq == nil or nsq:getBuilding() ~= nil then return false end
    local cx, cy, _, _, wait = roundCorner(body, rec, st, st.nearX, st.nearY)
    st.viaWait = wait ~= nil or nil
    if cx == nil then return false end
    st.detour = { ax = cx, ay = cy, bx = cx, by = cy, z = z, n = 2, round = true }
    HN.log(Store.fullName(rec) .. " goes round the building by " .. cx .. "," .. cy)
    return true
end

local function exploreNext(body, rec, st, m, smashExtra)
    if st.noExplore or m.bx0 == nil then return false end
    local x0, y0, x2, y2 = m.bx0, m.by0, m.bx2, m.by2
    local bx, by, z = body:getX(), body:getY(), math.floor(body:getZ())
    local function setOff(wx, wy)
        rec.viaX, rec.viaY, rec.viaZ = wx, wy, z
        st.cross = nil
        st.farLeg = true
        st.planned = true
        st.explore = true
        st.leaving, st.leavingFrom, st.leavingL = nil, nil, nil
        st.nearX, st.nearY = nil, nil
    end
    local go = st.lapGo
    if go ~= nil and go.m == m and not (go.x == math.floor(bx) and go.y == math.floor(by)) then
        local wx, wy, _, noWay, wait = roundCorner(body, rec, st, go.x, go.y)
        if wait ~= nil then return wait end
        if not noWay then
            if wx == nil then wx, wy = go.x, go.y end
            setOff(wx, wy)
            return true
        end
    end
    st.lapGo = nil
    local inBox = bx >= x0 and bx < x2 and by >= y0 and by < y2
    local cost = (x2 - x0) + (y2 - y0)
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
    local first = st.lapX == nil
    if first then st.lapX, st.lapY = bx, by end
    for _ = 1, 4 do
        if (st.lapN or 0) >= 4 then return false end
        local best, bc, cx, cy = nil, nil, nil, nil
        local best2, bc2, cx2, cy2 = nil, nil, nil, nil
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
                st.lap[c] = true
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
        if bc == nil then bc, cx, cy = bc2, cx2, cy2 end
        if bc == nil then return false end
        st.lap[bc] = true
        st.lapN = (st.lapN or 0) + 1
        st.lapTo = bc
        local wx, wy, _, noWay, wait = roundCorner(body, rec, st, cx, cy)
        if wait ~= nil then
            st.lap[bc], st.lapN, st.lapTo = nil, st.lapN - 1, nil
            if first then st.lapX, st.lapY = nil, nil end
            return wait
        end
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

local function glance(body, rec, st)
    local bsq = body:getCurrentSquare()
    if bsq == nil or bsq:getBuilding() ~= nil then return end
    local learned, more = Know.lookOut(body, rec, st, st.lookM, true, Know.LOOK_GLANCE)
    if not more then st.lookM = nil end
    local p = st.route
    local lastResort = p ~= nil and (p.smash or p.any) and st.smash == nil
    if learned > 0 and rec.goalX ~= nil and (st.explore or lastResort) then
        if lastResort then st.route = nil end
        rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil
        st.farLeg = nil
        st.detour = nil
        st.cross = nil
        Walk.planOn(body, rec, st)
        return true
    end
end

Walk.glance = glance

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
    st.rec = rec
    st.explore = nil
    local bsq = body:getCurrentSquare()
    local z = math.floor(body:getZ())
    if bsq == nil then return false end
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
        st.round = nil
        local r = HN.tryOnce("walk.round", Walk.planRound, body, rec, st, tx, ty)
        return r == "wait" and r or r == true
    end
    st.round = nil
    local startRoom, goalRoom = RouteMap.roomOf(bsq), RouteMap.roomOf(gsq)
    if startRoom == goalRoom then return false end
    if w1 or w2 then
        if queue then RouteMap.mapFor(bsq, true); RouteMap.mapFor(gsq, true) end
        return "wait"
    end
    if startRoom ~= "out" then
        if m1 ~= nil then Know.learnRoom(rec, st, m1, startRoom) end
    elseif m2 ~= nil then
        st.roomSeen = nil
        Know.lookOut(body, rec, st, m2, false, Know.LOOK_TURN)
        st.lookM = m2
    end
    local bx, by = math.floor(body:getX()), math.floor(body:getY())
    local l, side, hops, text, steps
    local p = st.route
    if p ~= nil and p.gx == tx and p.gy == ty and p.z == z and p.i <= #p.steps
            and sameMaps(p, m1, m2) then
        local s = p.steps[p.i]
        local near = s.l.a
        if s.side == 1 then near = s.l.b end
        local ahead = near == startRoom
        st.anyWay = p.any or nil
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
        local smash, any = false, false
        local function plan(allowSmash)
            return RouteMap.plan(m1, m2, startRoom, goalRoom, bx, by, tx, ty, z, linkCost, st, allowSmash)
        end
        l, side, hops, text, steps = plan(false)
        if l == nil then
            local sl, _, _, _, ssteps = plan(true)
            if startRoom == "out" and m2 ~= nil then
                local smashExtra = nil
                if sl ~= nil then smashExtra = breakInCost(ssteps, bx, by, m2, rec) end
                local on = exploreNext(body, rec, st, m2, smashExtra)
                if on == "wait" then return on end
                if on then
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
                l, side, hops, text, steps = plan(true)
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
    st.leaving, st.leavingFrom, st.leavingL = obj, startRoom, l
    rec.viaX, rec.viaY, rec.viaZ = nx, ny, z
    st.cross = { x = fx, y = fy, kind = l.liveKind, obj = obj, smash = l.smash, open = l.open }
    st.farLeg = nil
    if l.open and l.liveKind ~= "window" then
        rec.viaX, rec.viaY = fx, fy
        st.farLeg = true
    end
    if st.used == nil then st.used = {} end
    st.used[obj] = (st.used[obj] or 0) + 1
    st.lastCross = obj
    st.planned = true
    st.nearX, st.nearY = nx, ny
    if text ~= nil then
        local stops = " stops: "
        if hops == 1 then stops = " stop: " end
        HN.log(Store.fullName(rec) .. " plans a way with " .. hops .. stops .. text)
    end
    HN.tryOnce("walk.roundVia", roundVia, body, rec, st)
    return true
end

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

function Walk.planOn(body, rec, st)
    st.mayWait = true
    local p = HN.tryOnce("walk.plan", Walk.planHop, body, rec, st, true)
    st.mayWait = nil
    if p ~= "wait" or st.outJob == nil then return false end
    st.planWait, st.planHold = HN.now(), true
    resetProgress(st)
    return true
end

function Walk.pickWayThrough(body, rec, st)
    st.picks = (st.picks or 0) + 1
    if st.picks > Walk.MAX_PICKS then
        HN.log(Store.fullName(rec) .. " gave up walking to " .. rec.goalX .. "," .. rec.goalY ..
            " (tried " .. Walk.MAX_PICKS .. " ways through)")
        Move.event(rec, st, "gave up")
        stop(rec)
        return false
    end
    local planned = Walk.planHop(body, rec, st, true)
    if planned == "wait" then
        st.picks = st.picks - 1
        if st.retries > 0 then st.retries = st.retries - 1 end
        if not st.mapWait then
            st.mapWait = true
            HN.dlog(Store.fullName(rec) .. " is working out the building's rooms and doors")
        end
        return false
    end
    if planned then return true end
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
    st.used[obj] = (st.used[obj] or 0) + 1
    st.lastCross = obj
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

function Walk.goPlanned(body, rec, st, x, y, z)
    Walk.go(body, rec, st, x, y, z, nil, nil, "send here")
end

function Walk.smashWindow(body, rec, st, w, x, y)
    return startSmash(w, body, rec, st, x, y)
end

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
    local nx, ny, fx, fy = ax, ay, bx2, by2
    if HN.dist2(bx2, by2, x, y) < HN.dist2(ax, ay, x, y) then nx, ny, fx, fy = bx2, by2, ax, ay end
    local gx, gy = fx + (fx - nx), fy + (fy - ny)
    local past = cell:getGridSquare(gx, gy, z)
    if past == nil or not past:isFree(false) or not past:TreatAsSolidFloor() then gx, gy = fx, fy end
    return gx, gy, fx, fy, nx, ny
end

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
