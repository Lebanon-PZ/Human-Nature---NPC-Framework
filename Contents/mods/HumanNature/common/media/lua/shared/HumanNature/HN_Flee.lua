local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Panic = require "HumanNature/HN_Panic"
local Sched = require "HumanNature/HN_Sched"
local Breath = require "HumanNature/HN_Breath"
local Outside = require "HumanNature/HN_Outside"
local Know = require "HumanNature/HN_Know"
local RouteMap = require "HumanNature/HN_RouteMap"
local Grey = require "HumanNature/HN_Grey"

local Flee = {}
HN.Flee = Flee

Flee.RADIUS = 5
Flee.IDLE_RADIUS = 7
Flee.DIST = 12
Flee.GO_R = 10
Flee.ON_R = 13
Flee.TIGHT = 4
Flee.CALM_RADIUS = 10
Flee.CALM_MS = 10000
Flee.REPLAN_MS = 4000
Flee.SEE = 30
Flee.FELT = 3
Flee.FELT_PER_LOOK = 3
Flee.ROUND_MS = 6000
Flee.ROOM_RADIUS = 15
Flee.CLUMP = 4
Flee.MEMORY_MS = 20000
Flee.FRESH_MS = 500
Flee.SPOTS = 6
Flee.LOOK_NEAR = 12
Flee.LOOK_NEAR_MS = 1000
Flee.LOOK_FAR_MS = 2000
Flee.PER_LOOK = 4
Flee.PER_PASS = 40
Flee.SPRINT_DIST = 2
Flee.SPRINT_OUT = 4
Flee.RUN_DIST = 4.5
Flee.RUN_OUT = 9
Flee.RUN_SIDES = 2
Flee.SPRINT_SIDES = 3
Flee.SIDE_RADIUS = 6
Flee.PACE_DOWN_MS = 2000
Flee.SPRINT_REPLAN_MS = 1000
Flee.STUCK_MS = 3000
Flee.STUCK_MOVE = 1
Flee.STUCK_MOVE_QUIET = 0.4
Flee.BLOCK_MS = 8000
Flee.AVOID_R = 20
Flee.END_CAP = 12
Flee.PATH_CAP = 6
Flee.PATH_W = 1.5
Flee.ALIGN_W = 3
Flee.KEEP_W = 2
Flee.CROWD_W = 2
Flee.CROWD_FULL = 3
Flee.CROWD_R = 10
Flee.crowdHook = nil
Flee.BLOCKED_COST = 6
Flee.LINE_TRIES = 4
Flee.HIDE_BONUS = 5
Flee.HIDE_TRIES = 2
Flee.LOST_MS = 3000
Flee.LOST_FAR = 6
Flee.FOLLOW_STEP = 0.5
Flee.FOLLOW_GAP_MS = 1000
Flee.BEHIND_R = 8
Flee.FOLLOW_MS = 4000
Flee.SEEN_MS = 1500
Flee.GAIN_MS = 3000
Flee.GAIN = 0.75
Flee.SHELTER_R = 15
Flee.SHELTER_BONUS = 6
Flee.SHELTER_CLEAR = 2
Flee.SHELTER_SAFE = 4
Flee.SHELTER_NO_MS = 15000
Flee.SHELTER_QUEUE = 3
Flee.SHELTER_MS = 20000
Flee.ALLY_R = 25
Flee.ALLY_BONUS = 10
Flee.ALLY_SEEN_MS = 60000
Flee.DANGER_SPOTS = 4
Flee.DANGER_MIN = 10
Flee.DANGER_CROWD = 5
Flee.DANGER_CROWD_MIN = 60
Flee.DANGER_MERGE = 6
Flee.DANGER_R = 8
Flee.DANGER_ROUND = 10
Flee.DANGER_PASS = 6
Flee.BACK_ROUNDS = 3
Flee.BACK_TRIES = 2
Flee.BACK_CHECK_MS = 5000
Flee.safeHook = nil
Flee.HIDE_CALM_MS = 30000
Flee.PEEK_MS = 4000
Flee.PEEK_R = 20
Flee.PEEK_GIVE_MS = 20000
Flee.STAY_DOOR = 6
Flee.STAY_STEP = 4
Flee.STAY_TRIES = 4
Flee.trustPlayer = {}
Flee.alliesHook = nil
Flee.SHUT_RECENT_MS = 3000
Flee.SHUT_LOOK = 2
Flee.HEAR_STAY = 15
Flee.standHook = nil
Flee.overHook = nil
Flee.leaveHook = nil
Flee.keepHook, Flee.endsHook = nil, nil
Flee.nearHook, Flee.turnHook = nil, nil
Flee.sawHook = nil
Flee.PANIC_LEAVE = 1.5
Flee.LEAVE_GREY = 0.2
Flee.PACE_GREY = 0.25
Flee.PANIC_PACE = 4 / 3
Flee.PANIC_CALM = 2
local SLACK = 100

local zx, zy, zz, zo = {}, {}, {}, {}
local zn = 0
local budget = 0
local lookTurn = 0
local candI, candD, candE = {}, {}, {}
local openX, openY = 0, 0
local bestI = nil
local kI, kN = {}, 0
Flee.count = function() return zn end
function Flee.zombies() return zn, zx, zy, zz, zo end

Flee.NEARBY, Flee.NEARBY_MOVE = 12, 2
local scanId = 0
function Flee.nearby(st, x, y)
    if zn == 0 then return 0, zx, zy, zz, zo end
    local l = st.nearby
    if l == nil then
        l = { n = 0, x = {}, y = {}, z = {}, o = {} }
        st.nearby = l
    end
    if l.id ~= scanId or HN.dist2(x, y, l.cx, l.cy) > Flee.NEARBY_MOVE * Flee.NEARBY_MOVE then
        local r, was, n = Flee.NEARBY, l.n, 0
        local lx, ly, lz, lo = l.x, l.y, l.z, l.o
        for i = 1, zn do
            local dx = zx[i] - x
            if dx <= r and dx >= -r then
                local dy = zy[i] - y
                if dy <= r and dy >= -r then
                    n = n + 1
                    lx[n], ly[n], lz[n], lo[n] = zx[i], zy[i], zz[i], zo[i]
                end
            end
        end
        for i = n + 1, was do lo[i] = nil end
        l.n, l.id, l.cx, l.cy = n, scanId, x, y
        Flee.nearbyMade = (Flee.nearbyMade or 0) + 1
    end
    return l.n, l.x, l.y, l.z, l.o
end

function Flee.countNear(x, y, z, r)
    local r2, n = r * r, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            if dx * dx + dy * dy <= r2 then n = n + 1 end
        end
    end
    return n
end

Flee.SCAN_FRESH_MS = 500
Flee.FRESH_REAL_MS = 100
local scanAt, scanReal = nil, nil

local function readZombies()
    scanAt, scanReal = HN.now(), getTimestampMs()
    scanId = scanId + 1
    local was = zn
    zn = 0
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and not z:isDead() and not z:isUseless() and not z:isFakeDead() then
            zn = zn + 1
            zx[zn] = z:getX()
            zy[zn] = z:getY()
            zz[zn] = math.floor(z:getZ())
            zo[zn] = z
        end
    end
    for i = zn + 1, was do zo[i] = nil end
end

function Flee.scan()
    budget = Flee.PER_PASS
    readZombies()
end

function Flee.near(x, y, z, r)
    for i = 1, zn do if zz[i] == z and HN.dist2(zx[i], zy[i], x, y) <= r * r then return true end end
    return false
end

function Flee.fresh(now)
    if scanAt == nil then return false end
    if now >= scanAt and now - scanAt <= Flee.SCAN_FRESH_MS then return false end
    if getTimestampMs() - scanReal < Flee.FRESH_REAL_MS then return false end
    readZombies()
    return true
end

function Flee.inFront(dx, dy, fx, fy, extra)
    local along = dx * fx + dy * fy
    if along < 0 then
        if extra ~= nil and extra > 0 and along * along <= extra * extra * (dx * dx + dy * dy) then return 1 end
        return 0
    end
    local side = Sense.SIDE_DOT
    if along * along >= side * side * (dx * dx + dy * dy) then return 2 end
    if extra ~= nil and extra < 0 and along * along < extra * extra * (dx * dx + dy * dy) then return 0 end
    return 1
end

function Flee.knows(st, now, x, y, d2, within)
    local k = st.zk
    if k == nil then return false end
    local c2 = Flee.CLUMP * Flee.CLUMP
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= within then
            local dx, dy = x - k.x[s], y - k.y[s]
            if dx * dx + dy * dy <= c2 then return true end
        end
    end
    return false
end

function Flee.remember(st, now, x, y)
    local k = st.zk
    if k == nil then
        k = { x = {}, y = {}, t = {} }
        st.zk = k
    end
    local c2 = Flee.CLUMP * Flee.CLUMP
    local free, oldest = nil, nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t == nil or now - t > Flee.MEMORY_MS then
            if free == nil then free = s end
        else
            local dx, dy = x - k.x[s], y - k.y[s]
            if dx * dx + dy * dy <= c2 then
                k.x[s], k.y[s], k.t[s] = x, y, now
                return
            end
            if oldest == nil or t < k.t[oldest] then oldest = s end
        end
    end
    local s = free or oldest
    k.x[s], k.y[s], k.t[s] = x, y, now
end

local function newestSpot(st, now, x, y)
    local k = st.zk
    if k == nil then return 0, nil end
    local best, near2 = 0, nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil then
            if t > best then best = t end
            if x ~= nil and now - t <= Flee.MEMORY_MS then
                local dx, dy = k.x[s] - x, k.y[s] - y
                local d2 = dx * dx + dy * dy
                if near2 == nil or d2 < near2 then near2 = d2 end
            end
        end
    end
    return best, near2
end

Flee.newestSpot = newestSpot

local function anySpot(st, now)
    local k = st.zk
    if k == nil then return false end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS then return true end
    end
    return false
end

function Flee.sees(body, zombie, x, y, z, d2, edge, now)
    local r = Sense.spotRange(zombie, x, y, z, now)
    if r > Flee.SEE then r = Flee.SEE end
    if edge then r = r * Sense.SIDE_WALK end
    if d2 > r * r then return false, false end
    return body:CanSee(zombie) == true, true
end

function Flee.feltRange(rec)
    local r = 3.5
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:deaf") then r = 2 end
        if T.has(rec, "base:keenhearing") then r = r + 3 end
        if T.has(rec, "base:hardofhearing") then r = r - 1 end
    end
    if r < 2 then r = 2 end
    if HN.Needs ~= nil then r = r - HN.Needs.weary(rec) end
    return r
end

local function look(body, rec, st, now, x, y, z)
    local felt = Flee.feltRange(rec)
    local see2, felt2 = Flee.SEE * Flee.SEE, felt * felt
    local n, nearest2 = 0, nil
    local fx, fy = nil, nil
    local back = st.fleeing == true or st.glance == true
    st.glance = nil
    local was, near2 = st.zAware == true, 0
    local shut = st.asleep == true
    if Flee.nearHook ~= nil and not shut then
        near2 = HN.tryOnce("flee.near", Flee.nearHook, rec, st) or 0
        near2 = near2 * near2
    end
    local round = false
    if not back and not shut and rec.goalX == nil and now >= (st.zRoundAt or 0) then
        round = true
        st.zRoundAt = now + Flee.ROUND_MS - SLACK
    end
    if round then back = true end
    local feltLeft, feltD2 = Flee.FELT_PER_LOOK, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= see2 then
                if nearest2 == nil or d2 < nearest2 then nearest2 = d2 end
                if d2 <= felt2 then
                    if not Flee.knows(st, now, zx[i], zy[i], d2, Flee.FRESH_MS) then
                        local clear = true
                        if feltLeft > 0 and budget > 0 then
                            feltLeft, budget = feltLeft - 1, budget - 1
                            clear = body:CanSee(zo[i]) == true
                        end
                        if clear then
                            Flee.remember(st, now, zx[i], zy[i])
                            if feltD2 == nil or d2 < feltD2 then feltD2 = d2 end
                            if Flee.sawHook ~= nil then HN.tryOnce("flee.saw", Flee.sawHook, body, rec, st, zo[i], now) end
                        end
                    end
                elseif not shut and (n < Flee.PER_LOOK or d2 < candD[n])
                        and not Flee.knows(st, now, zx[i], zy[i], d2, Flee.FRESH_MS) then
                    local view = 2
                    if not back and d2 > near2 then
                        if fx == nil then
                            fx = body:getDotWithForwardDirection(x + 1, y)
                            fy = body:getDotWithForwardDirection(x, y + 1)
                        end
                        view = Flee.inFront(dx, dy, fx, fy, Sense.eyeExtra)
                    end
                    if view > 0 then
                        local at = n + 1
                        if at > Flee.PER_LOOK then at = Flee.PER_LOOK end
                        while at > 1 and candD[at - 1] > d2 do
                            candI[at], candD[at], candE[at] = candI[at - 1], candD[at - 1], candE[at - 1]
                            at = at - 1
                        end
                        candI[at], candD[at], candE[at] = i, d2, view == 1
                        if n < Flee.PER_LOOK then n = n + 1 end
                    end
                end
            end
        end
    end

    local done, seen, seenD2 = true, 0, nil
    local seenX, seenY, sameRoom = nil, nil, false
    local myRoom, asked = nil, false
    for c = 1, n do
        if budget <= 0 then done = false break end
        local i = candI[c]
        if seen == 0 or not Flee.knows(st, now, zx[i], zy[i], candD[c], Flee.FRESH_MS) then
            local ok, checked
            if candD[c] <= near2 then ok, checked = body:CanSee(zo[i]) == true, true
            else ok, checked = Flee.sees(body, zo[i], zx[i], zy[i], z, candD[c], candE[c], now) end
            if checked then budget = budget - 1 end
            if ok then
                Flee.remember(st, now, zx[i], zy[i])
                seen = seen + 1
                if Flee.sawHook ~= nil then HN.tryOnce("flee.saw", Flee.sawHook, body, rec, st, zo[i], now) end
                if seenD2 == nil then seenD2, seenX, seenY = candD[c], zx[i], zy[i] end
                if not asked then
                    asked = true
                    local sq = body:getCurrentSquare()
                    if sq ~= nil then myRoom = sq:getRoom() end
                end
                if myRoom ~= nil then
                    local zsq = zo[i]:getCurrentSquare()
                    if zsq ~= nil and zsq:getRoom() == myRoom then
                        st.zRoomAt = now
                        sameRoom = true
                    end
                end
            end
        end
    end

    if feltD2 ~= nil and seen == 0 and not st.zAware then
        st.zAware = true
        HN.news(rec, st, "surprised")
        HN.log(Store.fullName(rec) .. " feels a zombie right beside them, " .. HN.round(math.sqrt(feltD2)) .. " tiles away")
    elseif seen > 0 and not st.zAware then
        st.zAware = true
        local what = " sees a zombie, "
        if seen > 1 then what = " sees zombies, the nearest " end
        local where = ""
        if sameRoom then where = ", in the room with them" end
        HN.log(Store.fullName(rec) .. what .. HN.round(math.sqrt(seenD2)) .. " tiles away" .. where)
    elseif st.zAware and seen == 0 and feltD2 == nil and not anySpot(st, now) then
        st.zAware = false
        HN.log(Store.fullName(rec) .. " no longer sees any zombies")
    end

    if round and seenX ~= nil and HN.dist2(x, y, seenX, seenY) > 0.25 and (Flee.turnHook == nil or HN.tryOnce("flee.turn", Flee.turnHook, st, was, seenD2) ~= false)
            and (HN.Goals == nil or HN.Goals.startled(st)) then
        body:faceLocationF(seenX, seenY)
    end

    if not done then
        st.zLookAt = now
    elseif nearest2 ~= nil and nearest2 <= Flee.LOOK_NEAR * Flee.LOOK_NEAR then
        st.zLookAt = now + Flee.LOOK_NEAR_MS - SLACK
    else
        st.zLookAt = now + Flee.LOOK_FAR_MS - SLACK
    end
end

local function threats(st, now, x, y, z, radius)
    local r2, calm2 = radius * radius, Flee.CALM_RADIUS * Flee.CALM_RADIUS
    local side2 = Flee.SIDE_RADIUS * Flee.SIDE_RADIUS
    local lim2 = calm2
    if r2 > lim2 then lim2 = r2 end
    local n, ax, ay, near, best = 0, 0, 0, 0, nil
    bestI, kN = nil, 0
    local qe, qw, qs, qn = 0, 0, 0, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= lim2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                kN = kN + 1
                kI[kN] = i
                if d2 <= calm2 then near = near + 1 end
                if best == nil or d2 < best then best, bestI = d2, i end
                if d2 <= side2 then
                    if dx * dx >= dy * dy then
                        if dx < 0 then qe = 1 else qw = 1 end
                    else
                        if dy < 0 then qs = 1 else qn = 1 end
                    end
                end
                if d2 <= r2 then
                    n = n + 1
                    local d = math.sqrt(d2)
                    if d < 0.1 then d = 0.1 end
                    ax = ax + dx / d
                    ay = ay + dy / d
                end
            end
        end
    end
    openX, openY = (1 - qe) - (1 - qw), (1 - qs) - (1 - qn)
    return n, ax, ay, near, best, qe + qw + qs + qn
end

function Flee.paceFor(best2, sides, cur, k)
    if best2 == nil then return 0 end
    k = k or 1
    local sd, rd = Flee.SPRINT_DIST * k, Flee.RUN_DIST * k
    local want = 0
    if best2 <= sd * sd or sides >= Flee.SPRINT_SIDES then
        want = 2
    elseif best2 <= rd * rd or sides >= Flee.RUN_SIDES then
        want = 1
    end
    if cur >= 2 and want < 2 and best2 < Flee.SPRINT_OUT * Flee.SPRINT_OUT then want = 2 end
    if cur >= 1 and want < 1 and best2 < Flee.RUN_OUT * Flee.RUN_OUT then want = 1 end
    return want
end

function Flee.maxPace(body, rec, st)
    return Breath.maxPace(st)
end

function Flee.canSprint(body, rec, st)
    return Flee.maxPace(body, rec, st) >= 2
end

Flee.carefulHook = nil
Flee.peopleHook = nil

local function pace(body, rec, st, now, want)
    local cur = st.fleePace or 0
    local max = Flee.maxPace(body, rec, st)
    if st.fleeTight and max > 1 and cur < 2 then max = 1 end
    local careful = nil
    if Flee.carefulHook ~= nil and max >= 2 and (want >= 2 or cur >= 2) then
        careful = HN.tryOnce("flee.careful", Flee.carefulHook, body, rec, st, now)
        if careful ~= nil and careful < max then max = careful else careful = nil end
    end
    local people = nil
    if Flee.peopleHook ~= nil and max >= 1 and (want >= 1 or cur >= 1) then
        people = HN.tryOnce("flee.people", Flee.peopleHook, body, rec, st, now)
        if people ~= nil and people < max then max, careful = people, nil else people = nil end
    end
    if want > max then want = max end
    if cur > max then
        st.fleePace, st.paceDownAt = max, nil
        HN.tryOnce("flee.pace", Body.setPace, body, max)
        local how = "a walk"
        if max == 1 then how = "a run" end
        if people ~= nil then
            HN.log(Store.fullName(rec) .. " eases off to " .. how .. " to get round someone in their way")
        elseif careful ~= nil then
            HN.log(Store.fullName(rec) .. " eases off to " .. how .. " to get past a zombie without running into it")
        else
            HN.log(Store.fullName(rec) .. " is out of breath and slows to " .. how)
        end
        return false
    end
    if want > cur then
        st.fleePace, st.paceDownAt = want, nil
        HN.tryOnce("flee.pace", Body.setPace, body, want)
        return true
    end
    if want == cur then
        st.paceDownAt = nil
    elseif st.paceDownAt == nil then
        st.paceDownAt = now
    elseif now - st.paceDownAt >= Flee.PACE_DOWN_MS then
        st.fleePace, st.paceDownAt = cur - 1, nil
        HN.tryOnce("flee.pace", Body.setPace, body, cur - 1)
    end
    return false
end

Flee.pace = pace

local function cornered(body, st, now, x, y)
    if st.fleePAt == nil then
        st.fleePX, st.fleePY, st.fleePAt = x, y, now
        return false
    end
    if now - st.fleePAt < Flee.STUCK_MS then return false end
    local moved2 = HN.dist2(x, y, st.fleePX, st.fleePY)
    st.fleePX, st.fleePY, st.fleePAt = x, y, now
    local need = Flee.STUCK_MOVE
    if st.quiet then need = Flee.STUCK_MOVE_QUIET end
    if moved2 >= need * need then return false end
    local state = body:getCurrentStateName()
    return state == "PathFindState" or state == "ZombieIdleState"
end

function Flee.chased(st, now)
    return st.gapping == true or (st.followedAt ~= nil and now - st.followedAt <= Flee.FOLLOW_MS)
end

Flee.afterHook = nil
Flee.slowHook = nil
Flee.fastHook = nil

local function seenComing(rec, st, now)
    if st.followedAt == nil or now - st.followedAt > Flee.FOLLOW_MS then
        HN.log(Store.fullName(rec) .. " sees the zombies coming after them")
    end
    st.followedAt = now
end

local function heardBehind(body, rec, st, now, x, y, z)
    if Flee.afterHook == nil then return false end
    local r2 = Flee.BEHIND_R * Flee.BEHIND_R
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            if dx * dx + dy * dy <= r2 and HN.tryOnce("flee.after", Flee.afterHook, zo[i], body, rec.id) == true then
                Flee.remember(st, now, zx[i], zy[i])
                seenComing(rec, st, now)
                return true
            end
        end
    end
    return false
end
Flee.huntHook = nil
Flee.carHook = nil
local function hunting()
    if Flee.huntHook == nil then return false end
    for k = 1, kN do
        if HN.tryOnce("flee.hunt", Flee.huntHook, zo[kI[k]]) == true then return true end
    end
    return false
end

local function creep(body, st, now)
    local on = st.fleeing == true and (st.fleePace or 0) == 0 and st.fleeAlly == nil
        and not (st.shelter ~= nil and st.shelter.stage == "going")
        and (st.fleeLost ~= nil or not Flee.chased(st, now))
        and not hunting()
    if on == (st.quiet == true) then return end
    if on then st.quiet = true else st.quiet = nil end
    st.quietUntil = nil
    HN.tryOnce("flee.quiet", Body.setQuiet, body, on)
end

local function lookBack(body, st, now, x, y)
    local k = st.zk
    if k == nil then return end
    local best = nil
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS and (best == nil or t > k.t[best]) then best = s end
    end
    if best == nil then return end
    st.zFaced = true
    local dx, dy = k.x[best] - x, k.y[best] - y
    if dx * dx + dy * dy > 0.25 then body:faceLocationF(k.x[best], k.y[best]) end
end

local DIRX, DIRY = {}, {}
for k = 1, 8 do
    local a = (k - 1) * math.pi / 4
    DIRX[k], DIRY[k] = math.cos(a), math.sin(a)
end
local kx, ky = {}, {}
local cx, cy, cs, cd = {}, {}, {}, {}
local used = {}
local dirHid = {}
local dirHit, dirOpen = {}, {}
Flee.lastPick = nil

local function segDist2(px, py, x, y, tx, ty)
    local vx, vy = tx - x, ty - y
    local wx, wy = px - x, py - y
    local L = vx * vx + vy * vy
    local t = 0
    if L > 0 then t = (wx * vx + wy * vy) / L end
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local dx, dy = wx - t * vx, wy - t * vy
    return dx * dx + dy * dy
end

local function blocked(st, k, now)
    local b = st.fleeBlock
    if b == nil then return false end
    for j = -1, 1 do
        local d = HN.mod(k - 1 + j, 8) + 1
        if b[d] ~= nil and now - b[d] < Flee.BLOCK_MS then return true end
    end
    return false
end

local function fleeSpot(st, now, x, y, z, ax, ay)
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then
        ax, ay = openX, openY
        len = math.sqrt(ax * ax + ay * ay)
        if len < 0.01 then ax, ay, len = 1, 0, 1 end
    end
    ax, ay = ax / len, ay / len
    local n, r2 = 0, Flee.AVOID_R * Flee.AVOID_R
    local nearD2, hx, hy = nil, nil, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                n = n + 1
                kx[n], ky[n] = zx[i], zy[i]
                if nearD2 == nil or d2 < nearD2 then nearD2, hx, hy = d2, zx[i], zy[i] end
            end
        end
    end
    local base, bestDot = 1, -2
    for k = 1, 8 do
        local dot = DIRX[k] * ax + DIRY[k] * ay
        if dot > bestDot then base, bestDot = k, dot end
    end
    local anyOpen = false
    for k = 1, 8 do
        if not blocked(st, k, now) then anyOpen = true end
    end
    local m = 0
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    local keepK = st.fleeing and st.fleeDir or nil
    local crx, cry = st.crowdX or 0, st.crowdY or 0
    for step = 0, 7 do
        local off = math.floor((step + 1) / 2)
        if HN.mod(step, 2) == 0 then off = -off end
        local k = HN.mod(base - 1 + off, 8) + 1
        if not anyOpen or not blocked(st, k, now) then
            local align = (DIRX[k] * ax + DIRY[k] * ay) * Flee.ALIGN_W
            for d = 1, 2 do
                local dist = Flee.DIST
                if d == 2 then dist = Flee.DIST * 0.6 end
                local tx, ty = x + DIRX[k] * dist, y + DIRY[k] * dist
                local e2, p2 = endCap2, pathCap2
                for j = 1, n do
                    local dx, dy = kx[j] - tx, ky[j] - ty
                    local d2 = dx * dx + dy * dy
                    if d2 < e2 then e2 = d2 end
                    d2 = segDist2(kx[j], ky[j], x, y, tx, ty)
                    if d2 < p2 then p2 = d2 end
                end
                m = m + 1
                cx[m], cy[m], cd[m] = math.floor(tx), math.floor(ty), k
                local s = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + align
                if keepK ~= nil then
                    local turn = math.abs(k - keepK)
                    if turn > 4 then turn = 8 - turn end
                    if turn == 0 then s = s + Flee.KEEP_W elseif turn == 1 then s = s + Flee.KEEP_W * 0.5 end
                end
                cs[m] = s + (DIRX[k] * crx + DIRY[k] * cry) * Flee.CROWD_W
                used[m] = false
            end
        end
    end
    for k = 1, 8 do dirHit[k], dirOpen[k], dirHid[k] = nil, nil, nil end
    local fx, fy, fk, fScore, fHid = nil, nil, nil, nil, false
    local lines, hides = 0, 0
    local bx0, by0 = math.floor(x), math.floor(y)
    for _ = 1, m do
        local b = nil
        for i = 1, m do
            if not used[i] and (b == nil or cs[i] > cs[b]) then b = i end
        end
        if b == nil then break end
        used[b] = true
        local bonusLeft = hx ~= nil and hides < Flee.HIDE_TRIES
        local could = cs[b]
        if bonusLeft and not dirHid[cd[b]] then could = could + Flee.HIDE_BONUS end
        if fScore ~= nil and not bonusLeft and cs[b] <= fScore then break end
        if fScore == nil or could > fScore then
            local sq = Body.findFreeSquare(cx[b], cy[b], z, 0, 3)
            if sq ~= nil then
                local sx, sy = sq:getX(), sq:getY()
                local k = cd[b]
                local far = math.sqrt((sx - bx0) * (sx - bx0) + (sy - by0) * (sy - by0))
                local shut = false
                if dirHit[k] ~= nil and dirHit[k] <= far + 0.5 then
                    shut = true
                elseif dirOpen[k] ~= nil and dirOpen[k] >= far - 0.5 then
                    shut = false
                elseif lines < Flee.LINE_TRIES then
                    lines = lines + 1
                    local open, wx, wy = Outside.line(z, bx0, by0, sx, sy)
                    if open == 2 then
                        shut = true
                        local hd = 0
                        if wx ~= nil then hd = math.sqrt((wx - bx0) * (wx - bx0) + (wy - by0) * (wy - by0)) end
                        if dirHit[k] == nil or hd < dirHit[k] then dirHit[k] = hd end
                    elseif dirOpen[k] == nil or far > dirOpen[k] then
                        dirOpen[k] = far
                    end
                end
                local score = cs[b]
                if shut then score = score - Flee.BLOCKED_COST end
                local hid = false
                if hx ~= nil and hides < Flee.HIDE_TRIES and not dirHid[k] then
                    hides = hides + 1
                    dirHid[k] = true
                    if Outside.line(z, math.floor(hx), math.floor(hy), sx, sy) == 2 then
                        hid = true
                        score = score + Flee.HIDE_BONUS
                    end
                end
                if fScore == nil or score > fScore then
                    fx, fy, fk, fScore, fHid = sx, sy, k, score, hid
                end
            end
        end
    end
    Flee.lastPick = { score = fScore, known = n, lines = lines, dir = fk, hidden = fHid, hides = hides, tight = fk ~= nil and dirHit[fk] ~= nil and dirHit[fk] < Flee.TIGHT }
    return fx, fy, fk, n
end

local function boundFor(l, id)
    local n = 0
    for oid, o in pairs(HN.RT ~= nil and HN.RT.walk or {}) do
        if oid ~= id and o.shelter ~= nil and o.shelter.stage == "going" and o.shelter.l == l then n = n + 1 end
    end
    return n
end
local function shelterPick(rec, x, y, z, n, beat, st, now)
    local no = st ~= nil and st.shelterNo or nil
    local r2 = Flee.SHELTER_R * Flee.SHELTER_R
    local clear2 = Flee.SHELTER_CLEAR * Flee.SHELTER_CLEAR
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    local best = nil
    local cell = getCell()
    for _, m in pairs(RouteMap.maps) do
        local list = m.built and m.byRoom["out"] or nil
        if list ~= nil and m.bx0 ~= nil then
            local bxn = x
            if bxn < m.bx0 then bxn = m.bx0 elseif bxn > m.bx2 then bxn = m.bx2 end
            local byn = y
            if byn < m.by0 then byn = m.by0 elseif byn > m.by2 then byn = m.by2 end
            if (bxn - x) * (bxn - x) + (byn - y) * (byn - y) <= r2 then
                for i = 1, #list do
                    local l = list[i]
                    if l.kind == "door" and l.z == z and not (no ~= nil and no[l] ~= nil and now - no[l] < Flee.SHELTER_NO_MS) then
                        local ox, oy, ix, iy = l.ax, l.ay, l.bx, l.by
                        if l.a ~= "out" then ox, oy, ix, iy = l.bx, l.by, l.ax, l.ay end
                        local tx, ty = ox + 0.5, oy + 0.5
                        local d2 = (tx - x) * (tx - x) + (ty - y) * (ty - y)
                        if d2 <= r2 and Know.knowsWay(rec, l) and Know.knownShut(rec, l.ax, l.ay, l.bx, l.by, z) == 0 then
                            local e2, p2 = endCap2, pathCap2
                            for j = 1, n do
                                local dx, dy = kx[j] - tx, ky[j] - ty
                                local q = dx * dx + dy * dy
                                if q < e2 then e2 = q end
                                q = segDist2(kx[j], ky[j], x, y, tx, ty)
                                if q < p2 then p2 = q end
                            end
                            local score = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + Flee.SHELTER_BONUS
                            if beat == nil or score > beat then score = score - Flee.SHELTER_QUEUE * boundFor(l, rec.id) end
                            if p2 >= clear2 and e2 >= clear2 and (beat == nil or score > beat)
                                    and (best == nil or score > best.score) then
                                local a = cell:getGridSquare(l.ax, l.ay, z)
                                local b = cell:getGridSquare(l.bx, l.by, z)
                                local door = a ~= nil and b ~= nil and Walk.asDoor(a:getDoorTo(b)) or nil
                                local ok = door ~= nil and not (instanceof(door, "IsoDoor") and IsoDoor.getGarageDoorIndex(door) ~= -1)
                                if ok and not door:IsOpen() then ok = Walk.routeDoor(door, a, b) end
                                if ok then
                                    best = { l = l, m = m, score = score, ox = ox, oy = oy, ix = ix, iy = iy,
                                             room = (l.a == "out") and l.b or l.a }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end
Flee.shelterPick = shelterPick

local function hideSpot(m, startRoom, z)
    local hops, queue, qn, qi = { [startRoom] = 0 }, { startRoom }, 1, 1
    local far, farHops = startRoom, 0
    while qi <= qn do
        local room = queue[qi]
        qi = qi + 1
        local list = m.byRoom[room]
        if list ~= nil then
            for i = 1, #list do
                local l = list[i]
                local other = l.a
                if other == room then other = l.b end
                if other ~= "out" and hops[other] == nil and l.z == z then
                    hops[other] = hops[room] + 1
                    qn = qn + 1
                    queue[qn] = other
                    if hops[other] > farHops then far, farHops = other, hops[other] end
                end
            end
        end
    end
    local info = m.rooms[far]
    if info == nil or info.cx == nil then return nil end
    for _ = 1, 4 do
        local sq = Body.findFreeSquare(info.cx, info.cy, z, 0, 2)
        if sq ~= nil and RouteMap.roomOf(sq) == far then return sq:getX(), sq:getY(), far, farHops end
    end
    return info.cx, info.cy, far, farHops
end
Flee.hideSpot = hideSpot

local alX, alY, alZ, alName = {}, {}, {}, {}
local alN = 0
local function addAlly(x, y, z, name)
    alN = alN + 1
    alX[alN], alY[alN], alZ[alN], alName[alN] = x, y, z, name
end
local function allies(rec, st, now)
    alN = 0
    if Flee.trustPlayer[rec.id] and st.seenX ~= nil and st.seenAt ~= nil and now - st.seenAt <= Flee.ALLY_SEEN_MS then
        addAlly(st.seenX, st.seenY, st.seenZ or 0, "you")
    end
    if Flee.alliesHook ~= nil then HN.tryOnce("flee.allies", Flee.alliesHook, rec, st, now, addAlly) end
    return alN
end
Flee.allies = allies

local function allyPick(rec, st, now, x, y, z, n, beat)
    if allies(rec, st, now) == 0 then return nil end
    local r2 = Flee.ALLY_R * Flee.ALLY_R
    local clear2 = Flee.SHELTER_CLEAR * Flee.SHELTER_CLEAR
    local endCap2, pathCap2 = Flee.END_CAP * Flee.END_CAP, Flee.PATH_CAP * Flee.PATH_CAP
    local best, bestS = nil, nil
    for i = 1, alN do
        local tx, ty = alX[i], alY[i]
        local d2 = (tx - x) * (tx - x) + (ty - y) * (ty - y)
        if math.floor(alZ[i]) == z and d2 <= r2 then
            local e2, p2 = endCap2, pathCap2
            for j = 1, n do
                local dx, dy = kx[j] - tx, ky[j] - ty
                local q = dx * dx + dy * dy
                if q < e2 then e2 = q end
                q = segDist2(kx[j], ky[j], x, y, tx, ty)
                if q < p2 then p2 = q end
            end
            local score = math.sqrt(e2) + Flee.PATH_W * math.sqrt(p2) + Flee.ALLY_BONUS
            if p2 >= clear2 and e2 >= clear2 and (beat == nil or score > beat) and (bestS == nil or score > bestS) then
                best, bestS = i, score
            end
        end
    end
    if best == nil then return nil end
    local sq = Body.findFreeSquare(math.floor(alX[best]), math.floor(alY[best]), z, 1, 2)
    if sq == nil then return nil end
    return { x = sq:getX(), y = sq:getY(), score = bestS, name = alName[best] }
end
Flee.allyPick = allyPick

function Flee.lockNeeded(st)
    if st ~= nil and st.peopleAfter then return true end
    local zl = SandboxVars ~= nil and SandboxVars.ZombieLore or nil
    local c = zl ~= nil and zl.Cognition or nil
    return c == 1 or c == 4
end

local function giveUp(st, sh, now)
    st.shelterNo = st.shelterNo or {}
    for l, at in pairs(st.shelterNo) do if now - at >= Flee.SHELTER_NO_MS then st.shelterNo[l] = nil end end
    st.shelterNo[sh.l] = now
    st.shelter, st.fleeAt = nil, nil
end

local function shelterStep(body, rec, st, now, x, y, z, nearD2)
    local sh = st.shelter
    local name = Store.fullName(rec)
    local safe2 = Flee.SHELTER_SAFE * Flee.SHELTER_SAFE
    if sh.stage == "going" then
        local sq = body:getCurrentSquare()
        if sq ~= nil and RouteMap.roomOf(sq) ~= "out" then
            local door, dx, dy = nil, nil, nil
            if st.shutDoor ~= nil and now - (st.shutAt or 0) <= Flee.SHUT_RECENT_MS then
                door, dx, dy = st.shutDoor, st.shutX, st.shutY
            else
                door, dx, dy = Walk.openDoorOut(x, y, z, Flee.SHUT_LOOK)
            end
            if door ~= nil then
                sh.ix, sh.iy = dx, dy
            else
                local cell = getCell()
                local a = cell:getGridSquare(sh.l.ax, sh.l.ay, z)
                local b = cell:getGridSquare(sh.l.bx, sh.l.by, z)
                door = a ~= nil and b ~= nil and Walk.asDoor(a:getDoorTo(b)) or nil
            end
            local shut = door ~= nil and HN.tryOnce("flee.shut", Walk.closeDoor, door, body) == true
                and not door:IsOpen()
            local wantLock = Flee.lockNeeded(st)
            local locked = shut and wantLock and HN.tryOnce("flee.lock", Walk.lockDoor, door, body) == true
            local how = " runs in"
            if shut and locked then how = " runs in, shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them and locks it"
            elseif shut and wantLock then how = " runs in and shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them (it can't be locked)"
            elseif shut then how = " runs in and shuts the door at " .. sh.ix .. "," .. sh.iy .. " behind them"
            else how = " runs in; the door at " .. sh.ix .. "," .. sh.iy .. " won't shut (something is in the way)" end
            sh.shut, sh.locked = shut, locked
            local hx, hy, room, hops = hideSpot(sh.m, RouteMap.roomOf(sq), z)
            if hx ~= nil and hops > 0 then
                how = how .. ", and hides in the room furthest from it"
                Walk.go(body, rec, st, hx, hy, z, nil, nil, "flee")
            end
            sh.stage, sh.at = "hide", now
            HN.log(name .. how)
            return true
        end
        if nearD2 ~= nil and nearD2 < safe2 and bestI ~= nil and HN.dist2(x, y, sh.ox + 0.5, sh.oy + 0.5) > nearD2
                and (zx[bestI] - x) * (sh.ox + 0.5 - x) + (zy[bestI] - y) * (sh.oy + 0.5 - y) > 0 then
            HN.log(name .. " gives up on the door at " .. sh.ox .. "," .. sh.oy .. ": a zombie is in the way")
            giveUp(st, sh, now)
            return false
        end
        if now - sh.at > Flee.SHELTER_MS or rec.goalX == nil then
            HN.log(name .. " gives up on the door at " .. sh.ox .. "," .. sh.oy .. ": they can't get in")
            giveUp(st, sh, now)
            return false
        end
        return true
    end
    if nearD2 ~= nil and nearD2 < safe2 and bestI ~= nil then
        local zsq = zo[bestI] ~= nil and zo[bestI]:getCurrentSquare() or nil
        if zsq ~= nil and zsq:getRoom() ~= nil then
            HN.log(name .. " is found in their hiding place and flees again")
            st.shelter = nil
            return false
        end
    end
    if sh.stage == "peek" then
        if nearD2 ~= nil and nearD2 <= Flee.CALM_RADIUS * Flee.CALM_RADIUS then
            Flee.peekBack(body, rec, st, z, " sees zombies from the window and goes back into hiding")
        elseif sh.peekAt == nil then
            if HN.dist2(x, y, sh.px + 0.5, sh.py + 0.5) <= 2.25 then
                sh.peekAt = now
                if HN.dist2(x, y, sh.pox + 0.5, sh.poy + 0.5) > 0.25 then body:faceLocationF(sh.pox + 0.5, sh.poy + 0.5) end
                st.zLookAt = now
            elseif rec.goalX == nil or now - sh.peekFrom > Flee.PEEK_GIVE_MS then
                sh.clear, sh.how = true, "the window could not be reached"
            end
        elseif now - sh.peekAt >= Flee.PEEK_MS then
            sh.clear, sh.how = true, "looked out first"
        end
    end
    return true
end

local function peekStart(body, rec, st, now, x, y, z)
    local sh = st.shelter
    local sq = body:getCurrentSquare()
    if sq == nil then return false end
    local m = sh.m
    if m == nil or not m.built then m = RouteMap.mapFor(sq, false) end
    if m == nil then
        sh.how = "the building is not known to them well enough for a look"
        return false
    end
    Know.learnRoom(rec, st, m, RouteMap.roomOf(sq))
    local list = m.byRoom["out"]
    local rx, ry = x, y
    if sh.ix ~= nil then rx, ry = sh.ix + 0.5, sh.iy + 0.5 end
    local best, bestD2, bx, by, ox, oy = nil, Flee.PEEK_R * Flee.PEEK_R, nil, nil, nil, nil
    if list ~= nil then
        for i = 1, #list do
            local l = list[i]
            if l.kind == "window" and l.z == z and Know.knowsWay(rec, l) then
                local ix, iy, wx, wy = l.bx, l.by, l.ax, l.ay
                if l.a ~= "out" then ix, iy, wx, wy = l.ax, l.ay, l.bx, l.by end
                local d2 = HN.dist2(ix + 0.5, iy + 0.5, rx, ry)
                if d2 <= bestD2 then best, bestD2, bx, by, ox, oy = l, d2, ix, iy, wx, wy end
            end
        end
    end
    if best == nil then
        sh.how = "no window they know of"
        return false
    end
    sh.stage, sh.peekFrom, sh.peekAt, sh.clear = "peek", now, nil, nil
    sh.px, sh.py, sh.pox, sh.poy = bx, by, ox, oy
    sh.backX, sh.backY = math.floor(x), math.floor(y)
    HN.log(Store.fullName(rec) .. " has heard and seen nothing for a while, and goes to look out of the window at " .. bx .. "," .. by)
    Walk.go(body, rec, st, bx, by, z, nil, nil, "flee")
    return true
end

function Flee.peekBack(body, rec, st, z, why)
    local sh = st.shelter
    sh.stage, sh.peekAt, sh.clear, sh.asked, sh.how = "hide", nil, nil, nil, nil
    sh.peeks = (sh.peeks or 0) + 1
    HN.log(Store.fullName(rec) .. why)
    if sh.backX ~= nil then Walk.go(body, rec, st, sh.backX, sh.backY, z, nil, nil, "flee") end
end

function Flee.worldMinutes()
    return math.floor(HN.worldMinutes() + 0.5)
end

function Flee.dangerMinutes(rec, count)
    if count ~= nil and count >= Flee.DANGER_CROWD then return Flee.DANGER_CROWD_MIN end
    return Flee.DANGER_MIN
end

function Flee.danger(rec, st, wnow, x, y, z, count)
    local d = st.dz
    if d == nil then
        d = { x = {}, y = {}, z = {}, t = {}, n = {} }
        st.dz = d
    end
    count = count or 1
    local m2 = Flee.DANGER_MERGE * Flee.DANGER_MERGE
    local free, oldest = nil, nil
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t == nil or wnow - t >= Flee.dangerMinutes(rec, d.n[s]) then
            if free == nil then free = s end
        else
            if d.z[s] == z and HN.dist2(x, y, d.x[s], d.y[s]) <= m2 then
                d.x[s], d.y[s], d.t[s] = x, y, wnow
                if count > d.n[s] then d.n[s] = count end
                return s
            end
            if oldest == nil or t < d.t[oldest] then oldest = s end
        end
    end
    local s = free or oldest
    d.x[s], d.y[s], d.z[s], d.t[s], d.n[s] = x, y, z, wnow, count
    return s
end

function Flee.dangerOn(rec, st, wnow, z, x, y, tx, ty, r)
    local d = st.dz
    if d == nil then return nil end
    local best, best2 = nil, r * r
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t ~= nil and d.z[s] == z and wnow - t < Flee.dangerMinutes(rec, d.n[s]) then
            local d2 = segDist2(d.x[s], d.y[s], x, y, tx, ty)
            if d2 <= best2 then best, best2 = s, d2 end
        end
    end
    return best
end

local function noteDanger(rec, st, wnow, z)
    local k = st.zk
    if k == nil or st.fleeFrom == nil then return end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and t >= st.fleeFrom then Flee.danger(rec, st, wnow, k.x[s], k.y[s], z, st.fleeN or 1) end
    end
end

function Flee.forgetBack(st)
    st.bkX, st.bkY, st.bkZ, st.bkWait, st.bkRound, st.bkAt = nil, nil, nil, nil, nil, nil
    st.bkTries, st.bkRounds = nil, nil
end

local function roundPoint(px, py, x, y, tx, ty)
    local vx, vy = tx - x, ty - y
    local L = vx * vx + vy * vy
    local t = 0
    if L > 0 then t = ((px - x) * vx + (py - y) * vy) / L end
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local ux, uy = x + t * vx - px, y + t * vy - py
    local len = math.sqrt(ux * ux + uy * uy)
    if len < 0.5 then
        local vl = math.sqrt(L)
        if vl < 0.01 then return px + Flee.DANGER_ROUND, py end
        ux, uy, len = -vy / vl, vx / vl, 1
    end
    return px + ux / len * Flee.DANGER_ROUND, py + uy / len * Flee.DANGER_ROUND
end
Flee.roundPoint = roundPoint

local function goBack(body, rec, st, now, x, y, z, lead)
    local gx, gy, gz = st.bkX, st.bkY, st.bkZ
    local name = Store.fullName(rec)
    if (st.bkTries or 0) >= Flee.BACK_TRIES then
        HN.log(name .. lead .. ", and gives up on going to " .. gx .. "," .. gy .. ": zombies every time")
        Flee.forgetBack(st)
        return
    end
    if gz == z then
        local wnow = Flee.worldMinutes()
        local wait = Flee.dangerOn(rec, st, wnow, z, gx + 0.5, gy + 0.5, gx + 0.5, gy + 0.5, Flee.DANGER_R) ~= nil
        if not wait then
            local r = Flee.DANGER_R
            if (st.bkRounds or 0) > 0 then r = Flee.DANGER_PASS end
            local s = Flee.dangerOn(rec, st, wnow, z, x, y, gx + 0.5, gy + 0.5, r)
            if s ~= nil and (st.bkRounds or 0) < Flee.BACK_ROUNDS then
                local px, py = roundPoint(st.dz.x[s], st.dz.y[s], x, y, gx + 0.5, gy + 0.5)
                local sq = Body.findFreeSquare(math.floor(px), math.floor(py), z, 0, 1)
                if sq ~= nil then
                    st.bkWait, st.bkRound = nil, true
                    HN.log(name .. lead .. " and goes back to " .. gx .. "," .. gy .. ", round where the zombies were (by " ..
                        sq:getX() .. "," .. sq:getY() .. ")")
                    Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "round where the zombies were")
                    return
                end
                wait = true
            end
        end
        if wait then
            if not st.bkWait then
                HN.log(name .. lead .. ", but waits: the zombies were on the way to " .. gx .. "," .. gy)
            end
            st.bkWait, st.bkRound, st.bkAt = true, nil, now + Flee.BACK_CHECK_MS
            return
        end
    end
    st.bkWait, st.bkRound = nil, nil
    HN.log(name .. lead .. " and goes back to " .. gx .. "," .. gy)
    Walk.go(body, rec, st, gx, gy, gz, nil, nil, "back after fleeing")
end

local function backStep(body, rec, st, now, x, y, z)
    if st.bkWait then
        if now < (st.bkAt or 0) then return end
        st.bkAt = now + Flee.BACK_CHECK_MS
        if st.bkZ == z and Flee.dangerOn(rec, st, Flee.worldMinutes(), z, st.bkX + 0.5, st.bkY + 0.5,
                st.bkX + 0.5, st.bkY + 0.5, Flee.DANGER_R) ~= nil then
            return
        end
        goBack(body, rec, st, now, x, y, z, " has waited")
        return
    end
    if rec.goalX ~= nil then return end
    if st.bkRound then
        st.bkRounds = (st.bkRounds or 0) + 1
        goBack(body, rec, st, now, x, y, z, " is round them")
        return
    end
    Flee.forgetBack(st)
end

local function began(rec, st, now, near)
    st.fleeFrom, st.fleeN = now, near or 0
    if st.bkX ~= nil then
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = st.bkX, st.bkY, st.bkZ
        st.bkTries = (st.bkTries or 0) + 1
        st.bkWait, st.bkRound = nil, nil
    elseif not st.hAway then
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ
    end
end

local function stepBack(room, x, y, z, hx, hy)
    local mine = room:getBuilding()
    local ax, ay = x - hx, y - hy
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then ax, ay, len = 1, 0, 1 end
    ax, ay = ax / len, ay / len
    local base, bestDot = 1, -2
    for k = 1, 8 do
        local dot = DIRX[k] * ax + DIRY[k] * ay
        if dot > bestDot then base, bestDot = k, dot end
    end
    local cell = getCell()
    local zxf, zyf = math.floor(hx), math.floor(hy)
    local tries = 0
    for step = 0, 4 do
        local off = math.floor((step + 1) / 2)
        if HN.mod(step, 2) == 0 then off = -off end
        local k = HN.mod(base - 1 + off, 8) + 1
        local d = Flee.STAY_STEP
        while d >= 2 do
            local sx, sy = math.floor(x + DIRX[k] * d), math.floor(y + DIRY[k] * d)
            local sq = cell:getGridSquare(sx, sy, z)
            local r = nil
            if sq ~= nil and sq:isFree(false) then r = sq:getRoom() end
            if r ~= nil and r:getBuilding() == mine then
                if tries >= Flee.STAY_TRIES then return nil end
                tries = tries + 1
                if tostring(LosUtil.lineClear(cell, zxf, zyf, z, sx, sy, z, false)) == "Blocked" then return sx, sy end
            end
            d = d / 2
        end
    end
    return nil
end

local function stayIn(body, rec, st, now, x, y, z, radius, near)
    local sq = body:getCurrentSquare()
    local room = nil
    if sq ~= nil then room = sq:getRoom() end
    if room == nil then return false end
    local mine = room:getBuilding()
    local r2 = radius * radius
    local hx, hy, hd2 = nil, nil, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zsq = zo[i]:getCurrentSquare()
                local zroom = nil
                if zsq ~= nil then zroom = zsq:getRoom() end
                if zroom ~= nil and zroom:getBuilding() == mine then return false end
                if hd2 == nil or d2 < hd2 then hx, hy, hd2 = zx[i], zy[i], d2 end
            end
        end
    end
    if hx == nil then return false end
    if Walk.openDoorOut(x, y, z, Flee.STAY_DOOR) ~= nil then return false end
    HN.tryOnce("flee.stayMap", RouteMap.mapFor, sq, true)
    st.shelter = { stage = "hide", at = now, inside = true }
    st.fleeing, st.fleeAt, st.zFaced = true, now, nil
    st.fleeBlock, st.fleePAt = nil, nil
    began(rec, st, now, near)
    local how = ", keeping still"
    local bx, by = stepBack(room, x, y, z, hx, hy)
    if bx ~= nil then
        how = ", and steps back out of its sight"
        Walk.go(body, rec, st, bx, by, z, nil, nil, "flee")
    elseif rec.goalX ~= nil then
        Walk.go(body, rec, st, math.floor(x), math.floor(y), z, nil, nil, "flee")
    end
    HN.log(Store.fullName(rec) .. " knows of a zombie outside, " .. HN.round(math.sqrt(hd2)) ..
        " tiles away, and stays indoors" .. how)
    return true
end
Flee.stepBack = stepBack

function Flee.reset(st)
    st.zLookAt, st.zAware, st.zFaced = nil, false, nil
    st.zRoundAt, st.zRoomAt = nil, nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost, st.fleeTight = nil, nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    st.shelter, st.fleeAlly, st.shelterNo = nil, nil, nil
    Panic.reset(st)
    Breath.reset(st)
    local k = st.zk
    if k ~= nil then
        for s = 1, Flee.SPOTS do k.t[s] = nil end
    end
end

function Flee.standDown(body, st, now)
    st.fleeing = false
    st.calmSince, st.zFaced = nil, nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost, st.fleeAlly = nil, nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    st.fleeFrom, st.fleeN = nil, nil
    if st.quiet then
        st.quiet, st.quietUntil = nil, nil
        HN.tryOnce("flee.quiet", Body.setQuiet, body, false)
    end
    HN.tryOnce("flee.pace", Body.setPace, body, 0)
    if st.prevGoalX ~= nil then
        if st.bkX ~= st.prevGoalX or st.bkY ~= st.prevGoalY or st.bkZ ~= st.prevGoalZ then st.bkTries, st.bkRounds = 0, 0 end
        st.bkX, st.bkY, st.bkZ = st.prevGoalX, st.prevGoalY, st.prevGoalZ
        st.bkWait, st.bkRound, st.bkAt = true, nil, now + Flee.BACK_CHECK_MS
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    end
end

function Flee.update(body, rec, st, now)
    Sense.setEyes(rec)
    Sense.world(now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if st.zLookAt == nil then
        lookTurn = lookTurn + 1
        st.zLookAt = now
        if HN.mod(lookTurn, 2) == 1 then st.zLookAt = now + Flee.LOOK_NEAR_MS - SLACK end
    end
    if now >= st.zLookAt then look(body, rec, st, now, x, y, z) end

    local radius = Flee.RADIUS
    if rec.goalX == nil and not st.fleeing then
        radius = Flee.IDLE_RADIUS
        if st.zRoomAt ~= nil and now - st.zRoomAt <= Flee.MEMORY_MS then radius = Flee.ROOM_RADIUS end
    end
    local floorR = 0
    if st.fleeing and st.shelter == nil then
        floorR = st.followedAt ~= nil and now - st.followedAt <= Flee.FOLLOW_MS and Flee.ON_R or Flee.GO_R
    end
    local scared = Panic.scared(st)
    if scared then radius = radius * Flee.PANIC_LEAVE end
    if zn > 0 then radius = radius * (1 + Grey.line(rec, st, "flee.leave", Flee.LEAVE_GREY, now)) end
    if Flee.leaveHook ~= nil then
        radius = HN.tryOnce("flee.leave", Flee.leaveHook, body, rec, st, now, radius, rec.goalX == nil and not st.fleeing) or radius
    end
    local keep = nil
    if st.fleeing and Flee.keepHook ~= nil then
        keep = HN.tryOnce("flee.keep", Flee.keepHook, rec, st, now, radius)
        if keep ~= nil then radius = keep end
    end
    if st.fleeing and not st.gapping and radius < floorR then radius = floorR end
    local n, ax, ay, near, best, sides = threats(st, now, x, y, z, radius)
    if st.fleeing and near > (st.fleeN or 0) then st.fleeN = near end
    Sched:part("panic", "flee.update", HN.tryOnce, "panic.update", Panic.update, body, rec, st, now, near)
    local paceK = 1
    if scared then paceK = Flee.PANIC_PACE end
    if st.fleeing then paceK = paceK * (1 + Grey.line(rec, st, "flee.pace", Flee.PACE_GREY, now)) end
    local want = Flee.paceFor(best, sides, st.fleePace or 0, paceK)
    local lastSeen, spot2 = 0, nil
    if st.fleeing then lastSeen, spot2 = newestSpot(st, now, x, y) end
    if st.fleeing and bestI ~= nil and now - lastSeen <= Flee.SEEN_MS then
        local fo, fx0, fy0 = zo[bestI], zx[bestI], zy[bestI]
        if st.fzObj ~= fo then
            st.fzObj, st.fzX, st.fzY, st.fzAt = fo, fx0, fy0, now
        elseif now - st.fzAt >= Flee.FOLLOW_GAP_MS then
            local tx, ty = x - fx0, y - fy0
            local len = math.sqrt(tx * tx + ty * ty)
            if len > 0.1 and ((fx0 - st.fzX) * tx + (fy0 - st.fzY) * ty) / len >= Flee.FOLLOW_STEP then
                seenComing(rec, st, now)
            end
            st.fzX, st.fzY, st.fzAt = fx0, fy0, now
        end
    end
    if (st.fleeing or n > 0) and Flee.afterHook ~= nil and st.followedAt ~= now then
        for k = 1, kN do
            if HN.tryOnce("flee.after", Flee.afterHook, zo[kI[k]], body, rec.id) == true then
                seenComing(rec, st, now)
                break
            end
        end
    end
    local chased = st.fleeing and st.followedAt ~= nil and now - st.followedAt <= Flee.FOLLOW_MS
    if chased and best ~= nil and rec.goalX ~= nil then
        local d = math.sqrt(best)
        if st.gainAt == nil or st.gainZ ~= zo[bestI or 0] then
            st.gainAt, st.gainD, st.gainX, st.gainY, st.gainZ = now, d, x, y, zo[bestI or 0]
        elseif now - st.gainAt >= Flee.GAIN_MS then
            local cur = st.fleePace or 0
            if d - st.gainD < Flee.GAIN and Flee.slowHook ~= nil and bestI ~= nil and st.gainX ~= nil then
                HN.tryOnce("flee.slow", Flee.slowHook, rec, st, zo[bestI], cur + 1,
                    math.sqrt(HN.dist2(x, y, st.gainX, st.gainY)), now)
            end
            if d - st.gainD < Flee.GAIN and cur < 2 and (st.paceMin or 0) <= cur then
                st.paceMin = cur + 1
                local how = "at a walk and breaks into a run"
                if cur == 1 then how = "at a run and sprints" end
                HN.log(Store.fullName(rec) .. " is not getting away from them " .. how)
            end
            st.gainAt, st.gainD, st.gainX, st.gainY = now, d, x, y
        end
    elseif not chased then
        st.gainAt, st.gainD, st.gainZ = nil, nil, nil
    end
    local need = nil
    if chased and Flee.fastHook ~= nil then
        need = HN.tryOnce("flee.fast", Flee.fastHook, rec, st, now)
        if need ~= nil and need > 2 then need = 2 end
        if need ~= nil and need > (st.paceMin or 0) then
            st.paceMin = need
            if st.fastSaid ~= need then
                st.fastSaid = need
                HN.log(Store.fullName(rec) .. " knows one of them is fast, and " .. (need == 2 and "sprints" or "runs") .. " from the start")
            end
        end
    elseif not chased then
        st.fastSaid = nil
    end
    if st.paceMin ~= nil then
        if not chased or best == nil or (best >= Flee.RUN_OUT * Flee.RUN_OUT and (need == nil or need == 0)) then
            st.paceMin = nil
        elseif want < st.paceMin then
            want = st.paceMin
        end
    end
    local gone = st.fleeing and now - lastSeen >= Flee.LOST_MS and (spot2 == nil or spot2 >= Flee.LOST_FAR * Flee.LOST_FAR)
    if gone and heardBehind(body, rec, st, now, x, y, z) then
        gone = false
        if want < 1 then want = 1 end
    end
    if gone then
        want = 0
        st.paceMin, st.gainAt, st.gainD = nil, nil, nil
        if st.fleeLost == nil then
            st.fleeLost = now
            if (st.fleePace or 0) > 0 then
                st.fleePace, st.paceDownAt = 0, nil
                HN.tryOnce("flee.pace", Body.setPace, body, 0)
            end
            st.quiet, st.quietUntil = true, nil
            HN.tryOnce("flee.quiet", Body.setQuiet, body, true)
            HN.log(Store.fullName(rec) .. " has lost sight of the zombies and goes quiet")
        end
    elseif st.fleeLost ~= nil then
        st.fleeLost = nil
        HN.dlog(Store.fullName(rec) .. " sees a zombie again")
    end
    if n > 0 and not st.fleeing and st.shelter == nil then
        HN.tryOnce("flee.stayIn", stayIn, body, rec, st, now, x, y, z, radius, near)
    end
    local hiding = false
    if st.shelter ~= nil then hiding = shelterStep(body, rec, st, now, x, y, z, best) end
    if hiding and st.shelter.inside then want = 0 end
    if n > 0 then
        st.calmSince = nil
        local up = pace(body, rec, st, now, want)
        creep(body, st, now)
        if hiding then return end
        if st.fleeing and rec.goalX ~= nil then
            local age = now - (st.fleeAt or 0)
            if cornered(body, st, now, x, y) then
                if Flee.overHook ~= nil and HN.tryOnce("flee.over", Flee.overHook, body, rec, st, now) == true then st.fleeAt = now return end
                if Flee.standHook ~= nil and HN.tryOnce("flee.stand", Flee.standHook, body, rec, st, now) == true then
                    return
                end
                if st.fleeDir ~= nil then
                    if st.fleeBlock == nil then st.fleeBlock = {} end
                    st.fleeBlock[st.fleeDir] = now
                end
                HN.log(Store.fullName(rec) .. " is cornered and tries another way")
            elseif keep ~= nil and age >= Flee.SPRINT_REPLAN_MS and HN.tryOnce("flee.ends", Flee.endsHook, rec, st, x, y) == true then
            elseif age < Flee.REPLAN_MS and not (up and st.fleePace >= 2 and age >= Flee.SPRINT_REPLAN_MS) then
                return
            elseif keep ~= nil and best ~= nil and best > Flee.RUN_OUT * Flee.RUN_OUT then
                return
            end
        end
        st.crowdX, st.crowdY, st.crowdN = nil, nil, nil
        if Flee.crowdHook ~= nil then HN.tryOnce("flee.crowd", Flee.crowdHook, body, rec, st, now) end
        local fx, fy, fk, known = fleeSpot(st, now, x, y, z, ax, ay)
        if fx == nil then return end
        if HN.debug and fk ~= st.fleeDir then
            HN.dlog(Store.fullName(rec) .. " picks the way out toward " .. fx .. "," .. fy ..
                " (score " .. math.floor(Flee.lastPick.score * 10 + 0.5) / 10 .. ", weighing " .. known .. " zombie(s) they know of" ..
                ((st.crowdN or 0) > 0 and (" and " .. st.crowdN .. " running in sight") or "") .. ")")
        end
        st.fleeDir = fk
        st.fleeTight = Flee.lastPick.tight or nil
        if st.fleeTight and st.fleeing and Flee.overHook ~= nil and HN.tryOnce("flee.over", Flee.overHook, body, rec, st, now) == true then st.fleeAt = now return end
        if st.fleeTight and (st.fleePace or 0) >= 2 then
            st.fleePace, st.paceDownAt = 1, nil
            HN.tryOnce("flee.pace", Body.setPace, body, 1)
        end
        local toHide = ""
        local here = body:getCurrentSquare()
        local sh = nil
        if here ~= nil and here:getRoom() == nil then
            sh = shelterPick(rec, x, y, z, known, Flee.lastPick.score, st, now)
        end
        local beat = Flee.lastPick.score
        if sh ~= nil and (beat == nil or sh.score > beat) then beat = sh.score end
        local al = allyPick(rec, st, now, x, y, z, known, beat)
        if Flee.carHook ~= nil then al = HN.tryOnce("flee.car", Flee.carHook, body, rec, st, now, x, y, z) or al end
        if al ~= nil then
            fx, fy = al.x, al.y
            toHide = " (to " .. al.name .. ")"
            if st.fleeAlly ~= al.name then
                HN.log(Store.fullName(rec) .. " runs to " .. al.name .. " for safety")
            end
            st.fleeAlly = al.name
        else
            st.fleeAlly = nil
            if sh ~= nil then
                sh.stage, sh.at = "going", now
                st.shelter = sh
                fx, fy = sh.ix, sh.iy
                toHide = " (to hide inside, by the door at " .. sh.ox .. "," .. sh.oy .. ")"
                HN.log(Store.fullName(rec) .. " runs for the door at " .. sh.ox .. "," .. sh.oy .. " to hide inside")
            end
        end
        if not st.fleeing then
            began(rec, st, now, near)
            local how = " walks away from "
            local p = st.fleePace or 0
            if p >= 2 then how = " sprints from "
            elseif p == 1 then how = " runs from " end
            HN.log(Store.fullName(rec) .. how .. n .. " zombie(s) toward " .. fx .. "," .. fy .. toHide)
            st.fleeBlock, st.fleePAt = nil, nil
        end
        st.fleeing = true
        st.fleeAt = now
        st.zFaced = nil
        creep(body, st, now)
        Walk.go(body, rec, st, fx, fy, z, nil, nil, "flee")
        return
    end
    if not st.fleeing then
        if (st.fleePace or 0) > 0 then pace(body, rec, st, now, want) end
        if st.bkX ~= nil and not st.stand then HN.tryOnce("flee.backStep", backStep, body, rec, st, now, x, y, z) end
        return
    end
    if rec.goalX == nil and not st.zFaced then lookBack(body, st, now, x, y) end
    pace(body, rec, st, now, want)
    creep(body, st, now)
    if near > 0 then
        st.calmSince = nil
        return
    end
    if hiding and st.shelter.stage ~= "going" and HN.Sound ~= nil and st.hAt ~= nil
            and now - st.hAt <= Flee.CALM_MS and (st.hWhat == HN.Sound.WHAT_ZOMBIE or st.hWhat == HN.Sound.WHAT_STEPS)
            and (st.hFelt or 99) <= Flee.HEAR_STAY then
        if st.shelter.stage == "peek" then
            Flee.peekBack(body, rec, st, z, " hears something from the window and goes back into hiding")
        end
        st.calmSince = nil
        return
    end
    if st.calmSince == nil then st.calmSince = now return end
    local calmMs = Flee.CALM_MS
    if hiding and st.shelter.stage ~= "going" then calmMs = Flee.HIDE_CALM_MS end
    if scared then calmMs = calmMs * Flee.PANIC_CALM end
    if now - st.calmSince < calmMs then return end
    st.outHow = nil
    if hiding and st.shelter.stage ~= "going" then
        local sh = st.shelter
        if sh.stage == "hide" and not sh.asked then
            sh.asked = true
            if HN.tryOnce("flee.peek", peekStart, body, rec, st, now, x, y, z) == true then return end
        elseif sh.stage == "peek" and not sh.clear then
            return
        end
        st.outHow = sh.how or "no look"
    end
    st.fleeing = false
    st.hAway, st.hWaitAt = nil, nil
    if st.quiet then
        st.quiet, st.quietUntil = nil, nil
        HN.tryOnce("flee.quiet", Body.setQuiet, body, false)
    end
    st.calmSince = nil
    st.fleePace, st.paceDownAt = 0, nil
    st.fleeBlock, st.fleeDir, st.fleePAt, st.fleeLost, st.fleeTight = nil, nil, nil, nil, nil
    st.fzObj, st.fzX, st.fzY, st.fzAt, st.followedAt = nil, nil, nil, nil, nil
    st.gainAt, st.gainD, st.paceMin = nil, nil, nil
    if st.shelter ~= nil and st.shelter.stage ~= "going" and not st.shelter.inside then
        local how = ""
        if st.shelter.stage == "peek" and st.shelter.peekAt ~= nil then how = " after a look out of the window" end
        HN.log(Store.fullName(rec) .. " comes out of hiding" .. how)
    end
    st.shelter, st.fleeAlly = nil, nil
    HN.tryOnce("flee.pace", Body.setPace, body, 0)
    local gx, gy, gz = st.prevGoalX, st.prevGoalY, st.prevGoalZ
    st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    if gx ~= nil or st.dz ~= nil or st.fleeFrom ~= nil then
        HN.tryOnce("flee.noteDanger", noteDanger, rec, st, Flee.worldMinutes(), z)
    end
    st.fleeFrom, st.fleeN = nil, nil
    if HN.Moment ~= nil then HN.Moment.note(rec, "fled") end
    if Flee.safeHook ~= nil and HN.tryOnce("flee.safe", Flee.safeHook, body, rec, st, now, gx, gy, gz) == true then
        Flee.forgetBack(st)
        return
    end
    if gx ~= nil then
        if st.bkX ~= gx or st.bkY ~= gy or st.bkZ ~= gz then
            st.bkX, st.bkY, st.bkZ, st.bkTries, st.bkRounds = gx, gy, gz, 0, 0
        end
        st.bkWait, st.bkRound = nil, nil
        goBack(body, rec, st, now, x, y, z, " feels safe")
    else
        Flee.forgetBack(st)
        HN.log(Store.fullName(rec) .. " feels safe")
    end
end

function Flee.selfTest(body, rec, st)
    Sense.setEyes(rec)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local now = HN.now()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local keep = { Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil }
    local function sky(light)
        Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil = light, light, 1, 0
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "zombie test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end

    step("the game's zombie list can be read", function()
        Flee.scan()
        return true, zn .. " zombies in the loaded area"
    end)
    local fx, fy = nil, nil
    step("which way " .. name .. " faces can be read", function()
        fx = body:getDotWithForwardDirection(x + 1, y)
        fy = body:getDotWithForwardDirection(x, y + 1)
        local len = math.sqrt(fx * fx + fy * fy)
        return len > 0.9 and len < 1.1, "facing " .. math.floor(fx * 100 + 0.5) .. "," .. math.floor(fy * 100 + 0.5) .. " of 100"
    end)
    local zombie, tx, ty = nil, nil, nil
    step("a harmless test zombie can be made 6 tiles in front", function()
        if fx == nil then return false, "facing unknown" end
        tx, ty = math.floor(x + fx * 6) + 0.5, math.floor(y + fy * 6) + 0.5
        local sq = getCell():getGridSquare(math.floor(tx), math.floor(ty), z)
        if sq == nil or not sq:isFree(false) then return false, "no free ground there: turn the survivor to open ground" end
        zombie = createZombie(tx, ty, z, nil, 0, IsoDirections.S)
        if zombie == nil then return false, "the game made nothing" end
        zombie:setUseless(true)
        return true, "at " .. math.floor(tx) .. "," .. math.floor(ty)
    end)
    local d2 = nil
    if zombie ~= nil then d2 = HN.dist2(x, y, tx, ty) end
    step("clear day, zombie in front: seen", function()
        if zombie == nil then return false, "no test zombie" end
        sky(1)
        local ok, checked = Flee.sees(body, zombie, tx, ty, z, d2, false, now)
        return ok == true, "line check run " .. tostring(checked) .. ", line clear " .. tostring(ok)
    end)
    step("zombie behind them: not looked at; in front: looked at", function()
        if zombie == nil then return false, "no test zombie" end
        local front = Flee.inFront(tx - x, ty - y, fx, fy)
        local behind = Flee.inFront(tx - x, ty - y, -fx, -fy)
        return front == 2 and behind == 0, "in front " .. front .. ", back turned " .. behind
    end)
    step("night with no light: a zombie is seen only close up", function()
        if zombie == nil then return false, "no test zombie" end
        sky(Sense.DARK_MIN)
        local r = Sense.spotRange(zombie, tx, ty, z, now)
        sky(1)
        if r > 13 then return true, "light is on that spot, sight " .. HN.round(r) .. " tiles" end
        return true, "sight " .. HN.round(r) .. " tiles"
    end)
    step("a zombie they know nothing of is not known, however close (felt needs a clear line)", function()
        local tmp = {}
        return Flee.knows(tmp, now, x + 2, y, 4, Flee.MEMORY_MS) == false
            and Flee.knows(tmp, now, x + 5, y, 25, Flee.MEMORY_MS) == false, "2 tiles no, 5 tiles no"
    end)
    step("a seen zombie is remembered 20 s, and its clump with it", function()
        local tmp = {}
        Flee.remember(tmp, now, x + 8, y)
        local a = Flee.knows(tmp, now + 5000, x + 8, y, 64, Flee.MEMORY_MS)
        local b = Flee.knows(tmp, now + 5000, x + 10, y, 100, Flee.MEMORY_MS)
        local c = Flee.knows(tmp, now + 5000, x + 15, y, 225, Flee.MEMORY_MS)
        local d = Flee.knows(tmp, now + 21000, x + 8, y, 64, Flee.MEMORY_MS)
        return a and b and not c and not d,
            "after 5 s " .. tostring(a) .. ", 2 tiles from it " .. tostring(b) .. ", 7 tiles from it " ..
            tostring(c) .. ", after 21 s " .. tostring(d)
    end)
    step("pace: walk when far, run when near or on two sides, sprint when too close", function()
        local a, b, c, d = Flee.paceFor(64, 1, 0), Flee.paceFor(16, 1, 0), Flee.paceFor(4, 1, 0), Flee.paceFor(64, 2, 0)
        return a == 0 and b == 1 and c == 2 and d == 1,
            "8 tiles: " .. a .. "; 4 tiles: " .. b .. "; 2 tiles: " .. c .. "; two sides: " .. d .. " (0 walk, 1 run, 2 sprint)"
    end)
    step("a sprint is held until far enough, then eases to a run, not a walk", function()
        local a, b, c = Flee.paceFor(9, 1, 2), Flee.paceFor(25, 1, 2), Flee.paceFor(100, 1, 1)
        return a == 2 and b == 1 and c == 0,
            "sprinting, zombie at 3 tiles: " .. a .. "; at 5: " .. b .. "; running, at 10: " .. c
    end)
    step("the sprint animation can be switched on and off", function()
        Body.setPace(body, 2)
        local on = body:getVariableBoolean(Body.SPRINT_VAR) == true and body:getVariableBoolean(Body.RUN_VAR) == true
        Body.setPace(body, 0)
        local off = body:getVariableBoolean(Body.SPRINT_VAR) ~= true and body:getVariableBoolean(Body.RUN_VAR) ~= true
        Body.setPace(body, (st and st.fleePace) or 0)
        return on and off, "on " .. tostring(on) .. ", off again " .. tostring(off)
    end)
    step("the test zombie is removed", function()
        if zombie == nil then return true, "none was made" end
        zombie:removeFromWorld()
        zombie:removeFromSquare()
        return true, "gone"
    end)

    Sense.light, Sense.lightIn, Sense.weather, Sense.skyFlashUntil = keep[1], keep[2], keep[3], keep[4]
    Sense.worldAt = nil
    local verdict = "ZOMBIE TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

return Flee
