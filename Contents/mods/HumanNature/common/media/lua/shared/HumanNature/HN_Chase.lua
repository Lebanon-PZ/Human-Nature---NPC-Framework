local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"

local Chase = {}
HN.Chase = Chase

Chase.SIGHT = 20
Chase.SIGHT_MIN = 10
Chase.SIGHT_MAX = 20
Chase.EAGLE = 1.75
Chase.POOR = 0.35
Chase.DARK_CUT = 5
Chase.RAIN_CUT = 2.5
Chase.FOG_CUT = 7
Chase.WORLD_MS = 10000
Chase.NEAR = 3
Chase.MEMORY = { 1250, 800, 500, 25 }
Chase.MEMORY_PER_S = 48
Chase.LOSE_DIST = 80
Chase.PER_SURVIVOR = 20
Chase.MAX = 80
Chase.NOTICE_MS = 2000
Chase.POINT_MS = 2000
Chase.PACE_MIN_MS = 1000
Chase.PACE_MAX_MS = 5000
Chase.PACE_MOVING = 0.1
Chase.PER_NOTICE = 5
Chase.NOTICE_NEAR_MS = 1000
Chase.NEARER = 1
Chase.PER_PASS = 20
Chase.PUSH_MOVE = 0.3
Chase.PUSH_DIST = 2
Chase.REACH = 1
Chase.TOUCH = 0.75
Chase.LAST = 1.5
Chase.EATING = 0.5
Chase.INACTIVE_CHANCE = 25
Chase.TICKS_PER_S = 48
Chase.BESIDE = 0.5 / 1.1
Chase.NEAR_X3 = 5 / 1.1
Chase.SNEAK_SHARE = { [0] = 0.95, 0.9, 0.8, 0.75, 0.7, 0.65, 0.6, 0.55, 0.5, 0.45, 0.4 }
local SLACK = 100

Chase.TEST_DIST = 8
Chase.TEST_POINT_MS = 2000
Chase.TEST_MS = 12000
Chase.TEST_PUSH_MS = 4000
Chase.TEST_PUSH_MOVE = 0.5
Chase.TEST_PASS = 1.5
Chase.test = nil

function Chase.point(zombie, x, y, z, push)
    zombie:pathToSound(math.floor(x), math.floor(y), math.floor(z))
    if push == "keep" then
        zombie:setVariable("bPathfind", true)
        zombie:setMoving(true)
    elseif push then
        zombie:setVariable("bPathfind", true)
        zombie:setMoving(false)
    end
end

function Chase.close(zombie, x, y, z, moving)
    zombie:getPathFindBehavior2():pathToLocationF(x, y, z)
    zombie:setVariable("bPathfind", true)
    zombie:setMoving(moving == true)
end

Chase.steerId = nil

function Chase.testStart(body, rec, now, say)
    if Chase.test ~= nil then
        say("Chase test is already running")
        return false
    end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    local tx, ty = math.floor(x + fx * Chase.TEST_DIST), math.floor(y + fy * Chase.TEST_DIST)
    local sq = getCell():getGridSquare(tx, ty, z)
    if sq == nil or not sq:isFree(false) then
        say("Chase test not run: no free ground " .. Chase.TEST_DIST .. " tiles in front of " .. Store.fullName(rec))
        return false
    end
    local zombie = createZombie(tx + 0.5, ty + 0.5, z, nil, 0, IsoDirections.S)
    if zombie == nil then
        say("Chase test not run: the game made no zombie")
        return false
    end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    Chase.test = { zombie = zombie, body = body, name = Store.fullName(rec), say = say,
                   startAt = now, pointAt = now, startD = d, points = 0, sx = x, sy = y, sz = z,
                   zx = tx + 0.5, zy = ty + 0.5, push = false }
    HN.log("chase test: zombie made at " .. tx .. "," .. ty .. ", " .. HN.round(d) .. " tiles from " .. Chase.test.name)
    say("Chase test running: 12 seconds. Stay out of the zombie's sight")
    return true
end

function Chase.holds(body)
    if Chase.test ~= nil and HN.disabled["chase.test"] then Chase.test = nil end
    return (Chase.test ~= nil and Chase.test.body == body) or Sound.holds(body)
        or (Chase.holdHook ~= nil and Chase.holdHook(body) == true)
end
Chase.seatHook = nil
Chase.SEAT = 12
Chase.holdHook = nil

local function testEnd(t, verdict)
    t.say(verdict)
    Chase.test = nil
    HN.tryOnce("chase.testRemove", function()
        t.zombie:removeFromWorld()
        t.zombie:removeFromSquare()
    end)
end

function Chase.testStep(now)
    local t = Chase.test
    if t == nil then return end
    local zombie, body = t.zombie, t.body
    if zombie:isDead() or zombie:getCurrentSquare() == nil then
        Chase.test = nil
        t.say("CHASE TEST not finished: the test zombie died or was removed")
        return
    end
    if body:getCurrentSquare() == nil then
        testEnd(t, "CHASE TEST not finished: the survivor's body went away")
        return
    end
    local d = math.sqrt(HN.dist2(t.sx, t.sy, zombie:getX(), zombie:getY()))
    if now - t.startAt >= Chase.TEST_MS then
        local closer = t.startD - d
        local tenths = math.floor(closer * 10 + 0.5)
        local sign = ""
        if tenths < 0 then sign, tenths = "-", -tenths end
        local how = sign .. math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10)
        local target = zombie:getTarget()
        local detail = " (from " .. HN.round(t.startD) .. " to " .. HN.round(d) .. " tiles off, pointed " .. t.points ..
            " times, it was in " .. tostring(zombie:getCurrentStateName()) .. ", going for a player: " ..
            tostring(target ~= nil and instanceof(target, "IsoPlayer")) .. ")"
        local way = ", plain pointing was enough"
        if t.push then way = ", it needed the route-finder push" end
        detail = string.sub(detail, 1, -2) .. way .. ")"
        if closer >= Chase.TEST_PASS then
            testEnd(t, "CHASE TEST OK: the zombie walked " .. how .. " tiles toward " .. t.name .. detail)
        else
            testEnd(t, "CHASE TEST FAIL: the zombie walked only " .. how .. " tiles toward " .. t.name .. detail)
        end
        return
    end
    if not t.push and now - t.startAt >= Chase.TEST_PUSH_MS and t.startD - d < Chase.TEST_PUSH_MOVE then
        t.push = true
        t.pointAt = now
        HN.log("chase test: the zombie has not moved after plain pointing; trying the route-finder push")
    end
    if now >= t.pointAt then
        t.pointAt = now + Chase.TEST_POINT_MS
        t.points = t.points + 1
        Chase.point(zombie, t.sx, t.sy, t.sz, t.push)
        HN.log("chase test: pointed the zombie at " .. t.name .. ", " .. HN.round(d) .. " tiles off, zombie in " ..
            tostring(zombie:getCurrentStateName()))
    end
end

local cZ, cId, cName = {}, {}, {}
local cAt, cSeen = {}, {}
local cKind, cMem = {}, {}
local cLX, cLY, cLZ = {}, {}, {}
local cX, cY = {}, {}
local cSat = {}
local cLook = {}
local cT, cPace = {}, {}
local slotOf = {}
local total = 0
local budget = 0
local turn = 0
local lastUpdate = nil
local clock = 0
local nI, nD = {}, {}

function Chase.total() return total end
function Chase.isChasing(zombie) return slotOf[zombie] ~= nil end
function Chase.pace(zombie)
    local s = slotOf[zombie]
    if s == nil then return nil end
    return cPace[s]
end

function Chase.chasing(zombie)
    local s = slotOf[zombie]
    if s == nil then return nil end
    return cId[s]
end

function Chase.count(id)
    local n = 0
    for s = 1, Chase.MAX do
        if cZ[s] ~= nil and cId[s] == id then n = n + 1 end
    end
    return n
end

local sightR = { Chase.SIGHT, Chase.SIGHT, Chase.SIGHT_MIN }
local sightEat = { Chase.SIGHT_MIN, Chase.SIGHT_MIN, Chase.SIGHT_MIN }
Chase.inactive = false
local sightFar, sightSure = Chase.SIGHT, Chase.SIGHT
local sightRandom = false
local worldAt = nil
Chase.sightSetting = 2
Chase.memorySetting = 2

local function clampSight(v)
    if v < Chase.SIGHT_MIN then return Chase.SIGHT_MIN end
    if v > Chase.SIGHT_MAX then return Chase.SIGHT_MAX end
    return v
end

function Chase.world(now)
    if worldAt ~= nil and now < worldAt then return end
    worldAt = now + Chase.WORLD_MS
    local setting = 2
    local lore = SandboxVars.ZombieLore
    if lore ~= nil and type(lore.Sight) == "number" then setting = lore.Sight end
    Chase.sightSetting = setting
    Chase.memorySetting = 2
    if lore ~= nil and type(lore.Memory) == "number" then Chase.memorySetting = lore.Memory end
    local cm = getClimateManager()
    local light, ambient = cm:getDayLightStrength(), cm:getAmbient()
    if ambient < light then light = ambient end
    local cut = (1 - light) * Chase.DARK_CUT
    local wet = cm:getRainIntensity() * Chase.RAIN_CUT + cm:getFogIntensity() * Chase.FOG_CUT
    if wet > cut then cut = wet end
    local base = Chase.SIGHT - cut
    sightR[1] = clampSight(base * Chase.EAGLE)
    sightR[2] = clampSight(base)
    sightR[3] = clampSight(base * Chase.POOR)
    sightEat[1] = clampSight(base * Chase.EAGLE * Chase.EATING)
    sightEat[2] = clampSight(base * Chase.EATING)
    sightEat[3] = clampSight(base * Chase.POOR * Chase.EATING)
    Chase.inactive = getGameTime():isZombieInactivityPhase() == true
    sightRandom = setting == 4 or setting == 5
    if setting == 1 then sightFar, sightSure = sightR[1], sightR[1]
    elseif setting == 3 then sightFar, sightSure = sightR[3], sightR[3]
    elseif setting == 4 then sightFar, sightSure = sightR[1], sightR[3]
    elseif setting == 5 then sightFar, sightSure = sightR[2], sightR[3]
    else sightFar, sightSure = sightR[2], sightR[2] end
end

function Chase.sightRange(kind, eating)
    if eating then return sightEat[kind] end
    return sightR[kind]
end

function Chase.spotTick(dot, dist, light, kind, sneakLevel, running, traitMod, inactive, eating)
    local c = 100 * light
    if dist > Chase.BESIDE then
        if dot < -0.4 then return 0
        elseif dot < -0.2 then c = c / 8
        elseif dot < 0 then c = c / 4
        elseif dot < 0.2 then c = c / 2
        elseif dot <= 0.4 then c = c * 2
        elseif dot <= 0.6 then c = c * 8
        elseif dot <= 0.8 then c = c * 16
        else c = c * 32 end
    end
    c = c * 0.8
    if dist < Chase.NEAR_X3 and (running or sneakLevel == nil) then c = c * 3 end
    if sneakLevel ~= nil then
        local lv = math.floor(sneakLevel)
        if lv < 0 then lv = 0 elseif lv > 10 then lv = 10 end
        c = c * Chase.SNEAK_SHARE[lv] * 1.2
    end
    if kind == 1 then c = c * 2.5 elseif kind == 3 then c = c * 0.45 end
    if inactive then c = c * 0.25 end
    c = c * (traitMod or 1)
    if eating then c = c * 0.5 end
    c = math.floor(c) / 400
    if c < 0 then return 0 end
    if c > 1 then return 1 end
    return c
end

function Chase.roll(p, seconds)
    if p <= 0 then return false end
    if p >= 1 then return true end
    local P = 1 - (1 - p) ^ (Chase.TICKS_PER_S * seconds)
    return ZombRand(10000) < P * 10000
end

local facts = { light = 1, sneak = nil, running = false, traitMod = 1 }
local function survivorFacts(body, rec, st)
    facts.light = HN.tryOnce("chase.light", function()
        local sq = body:getCurrentSquare()
        if sq == nil then return 1 end
        return sq:getLightLevel(0)
    end) or 1
    if facts.light > 1 then facts.light = 1 end
    facts.running = st ~= nil and (st.fleePace or 0) >= 1
    facts.sneak = nil
    if st ~= nil and st.quiet and not facts.running then
        facts.sneak = 0
        if HN.Skills ~= nil and rec ~= nil then facts.sneak = HN.Skills.level(rec, "Sneak") end
    end
    facts.traitMod = 1
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:inconspicuous") then facts.traitMod = 0.8 end
        if T.has(rec, "base:conspicuous") then facts.traitMod = 1.2 end
    end
    return facts
end

local function spots(zombie, zx, zy, bx, by, kind, eating, f, seconds)
    local dx, dy = bx - zx, by - zy
    local dist = math.sqrt(dx * dx + dy * dy)
    local dot = 1
    if dist > Chase.BESIDE then
        local fx = zombie:getDotWithForwardDirection(zx + 1, zy)
        local fy = zombie:getDotWithForwardDirection(zx, zy + 1)
        dot = (dx * fx + dy * fy) / dist
    end
    local p = Chase.spotTick(dot, dist, f.light, kind, f.sneak, f.running, f.traitMod, Chase.inactive, eating)
    return Chase.roll(p, seconds)
end

function Chase.sightOf(zombie)
    local s = Chase.sightSetting
    if s == 4 then return HN.mod(zombie:getID(), 3) + 1 end
    if s == 5 then return HN.mod(zombie:getID(), 2) + 2 end
    if s == 1 or s == 3 then return s end
    return 2
end

function Chase.memoryOf(zombie)
    local s = Chase.memorySetting
    if s == 5 then return HN.mod(math.floor(zombie:getID() / 3), 4) + 1 end
    if s == 6 then return HN.mod(math.floor(zombie:getID() / 3), 3) + 2 end
    if s == 1 or s == 3 or s == 4 then return s end
    return 2
end

function Chase.memoryMs(kind)
    return Chase.MEMORY[kind] * 1000 / Chase.MEMORY_PER_S
end

function Chase.stealth(body, rec, st)
    return 1
end

local function drop(s, why)
    HN.log("a zombie loses " .. cName[s] .. " (" .. why .. ")")
    slotOf[cZ[s]] = nil
    cZ[s], cId[s], cName[s] = nil, nil, nil
    total = total - 1
end

local function add(zombie, rec, now, d2, x, y, z, kind)
    for s = 1, Chase.MAX do
        if cZ[s] == nil then
            cZ[s], cId[s], cName[s] = zombie, rec.id, Store.fullName(rec)
            cAt[s], cSeen[s], cX[s], cY[s] = now, clock, nil, nil
            cT[s], cPace[s] = nil, nil
            cLook[s], cSat[s] = now, nil
            cKind[s], cMem[s] = kind or Chase.sightOf(zombie), Chase.memoryMs(Chase.memoryOf(zombie))
            cLX[s], cLY[s], cLZ[s] = x, y, z
            slotOf[zombie] = s
            total = total + 1
            HN.log("a zombie notices " .. cName[s] .. ", " .. HN.round(math.sqrt(d2)) .. " tiles away")
            return true
        end
    end
    return false
end

function Chase.seat(zombie, rec, now, x, y, z)
    if slotOf[zombie] ~= nil then return true end
    return add(zombie, rec, now, HN.dist2(zombie:getX(), zombie:getY(), x, y), x, y, z)
end

function Chase.turn(zombie, rec, now, x, y, z)
    local t = zombie:getTarget()
    if t ~= nil and instanceof(t, "IsoPlayer") then return false end
    if t ~= nil then zombie:setTarget(nil) end
    local s = slotOf[zombie]
    if s ~= nil then
        cId[s], cName[s], cSeen[s], cAt[s], cLook[s] = rec.id, Store.fullName(rec), clock, now, now
        cLX[s], cLY[s], cLZ[s], cX[s], cY[s] = x, y, z, nil, nil
        return true
    end
    return add(zombie, rec, now, HN.dist2(zombie:getX(), zombie:getY(), x, y), x, y, z)
end

function Chase.free(zombie, zx, zy, d2)
    local t = zombie:getTarget()
    if t == nil then return true, nil end
    if not Chase.SWITCH or not instanceof(t, "IsoPlayer") then return false, nil end
    if zombie:getCurrentStateName() == "AttackState" then return false, nil end
    return math.sqrt(HN.dist2(zx, zy, t:getX(), t:getY())) > math.sqrt(d2) + Chase.NEARER, t
end
Chase.SWITCH = true

function Chase.notice(body, rec, st, now)
    if st.cNoticeAt == nil then
        turn = turn + 1
        st.cNoticeAt = now
        if HN.mod(turn, 2) == 1 then st.cNoticeAt = now + 1000 - SLACK end
    end
    if now < st.cNoticeAt then return end
    st.cNoticeAt = now + Chase.NOTICE_MS - SLACK
    local secs = Chase.NOTICE_MS / 1000
    if st.cLookedAt ~= nil then secs = (now - st.cLookedAt) / 1000 end
    st.cLookedAt = now
    if secs < 0.5 then secs = 0.5 elseif secs > 4 then secs = 4 end
    if total >= Chase.MAX then return end
    local room = Chase.PER_SURVIVOR - Chase.count(rec.id)
    if room <= 0 then return end
    local zn, zx, zy, zz, zo = Flee.zombies()
    if zn == 0 then return end

    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    Chase.world(now)
    local share = Chase.stealth(body, rec, st)
    local far, sure = sightFar * share, sightSure * share
    local r2, sure2 = far * far, sure * sure
    local testZombie = nil
    if Chase.test ~= nil then testZombie = Chase.test.zombie end
    local sweep = st.cSweep == true
    st.cSweep = not sweep
    local floor2 = 0
    if sweep and st.cFloor2 ~= nil then floor2 = st.cFloor2 end
    local n, want = 0, Chase.PER_NOTICE
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= r2 and d2 > floor2 and (n < want or d2 < nD[n]) and slotOf[zo[i]] == nil and zo[i] ~= testZombie then
                local inSight = true
                if sightRandom and d2 > sure2 then
                    local own = sightR[Chase.sightOf(zo[i])] * share
                    inSight = d2 <= own * own
                end
                if inSight then
                    local at = n + 1
                    if at > want then at = want end
                    while at > 1 and nD[at - 1] > d2 do
                        nI[at], nD[at] = nI[at - 1], nD[at - 1]
                        at = at - 1
                    end
                    nI[at], nD[at] = i, d2
                    if n < want then n = n + 1 end
                end
            end
        end
    end

    if n > 0 then st.cNoticeAt = now + Chase.NOTICE_NEAR_MS - SLACK end
    local eat2 = sightEat[3] * share
    eat2 = eat2 * eat2
    local f = nil
    for c = 1, n do
        if room <= 0 or total >= Chase.MAX then return end
        if budget <= 0 then
            st.cNoticeAt = now
            st.cSweep = sweep
            return
        end
        local i = nI[c]
        local zombie = zo[i]
        local free, was = Chase.free(zombie, zx[i], zy[i], nD[c])
        if free then
            local kind = Chase.sightOf(zombie)
            local eating = zombie:getEatBodyTarget() ~= nil
            local ok = true
            if eating and nD[c] > eat2 then
                local own = sightEat[kind] * share
                ok = nD[c] <= own * own
            end
            if ok then
                if f == nil then f = survivorFacts(body, rec, st) end
                ok = spots(zombie, zx[i], zy[i], x, y, kind, eating, f, secs)
            end
            if ok then
                budget = budget - 1
                if body:CanSee(zombie) == true and add(zombie, rec, now, nD[c], x, y, z, kind) then
                    room = room - 1
                    if was ~= nil then zombie:setTarget(body) end
                end
            end
        end
    end
    if n == want then
        if sweep or st.cFloor2 == nil then st.cFloor2 = nD[n] end
    elseif sweep then
        st.cFloor2 = nil
    end
end

function Chase.update(now, bodies, states)
    budget = Chase.PER_PASS
    local idle = 0
    if lastUpdate ~= nil then idle = now - lastUpdate end
    lastUpdate = now
    if total == 0 then return end
    if idle > 0 then clock = clock + idle end
    Chase.world(now)
    local reach2 = Chase.REACH * Chase.REACH
    local pushD2 = Chase.PUSH_DIST * Chase.PUSH_DIST
    local pushM2 = Chase.PUSH_MOVE * Chase.PUSH_MOVE
    for s = 1, Chase.MAX do
        local zombie = cZ[s]
        if zombie ~= nil and now >= cAt[s] then
            cAt[s] = now + Chase.POINT_MS - SLACK
            local body = bodies[cId[s]]
            if zombie:isDead() or zombie:getCurrentSquare() == nil then
                drop(s, "the zombie is gone")
            elseif body == nil or body:getCurrentSquare() == nil or (Chase.holds(body) and Chase.steerId ~= cId[s] and (Chase.seatHook == nil or Chase.seatHook(body) == nil)) then
                drop(s, "they are gone")
            elseif zombie:getTarget() ~= nil and zombie:getTarget() ~= body then
                drop(s, "it went for a player")
            else
                local zx, zy = zombie:getX(), zombie:getY()
                local bx, by = body:getX(), body:getY()
                if Chase.seatHook ~= nil then
                    local sx, sy = Chase.seatHook(body)
                    if sx ~= nil then
                        bx, by = sx, sy
                        if HN.dist2(zx, zy, sx, sy) <= Chase.SEAT * Chase.SEAT then
                            local z0 = zombie:getCurrentStateName()
                            if z0 == "ZombieIdleState" or z0 == "WalkTowardState" or z0 == "PathFindState" or z0 == "AttackVehicleState" then
                                if z0 == "ZombieIdleState" then zombie:faceLocationF(sx, sy) end
                                zombie:spotted(body, false)
                                cSat[s] = true
                            end
                        end
                    elseif cSat[s] then
                        cSat[s] = nil
                        if zombie:getTarget() == body then zombie:setTarget(nil) end
                    end
                end
                local fixed = zombie:getTarget() == body or Chase.steerId == cId[s]
                local sensed = fixed
                if fixed then
                    cSeen[s], cLook[s] = clock, now
                    cLX[s], cLY[s], cLZ[s] = bx, by, body:getZ()
                end
                local st = nil
                if states ~= nil then st = states[cId[s]] end
                local kind = cKind[s]
                local share = Chase.stealth(body, Store.get(cId[s]), st)
                local sense = sightR[kind] * share
                local gap2 = HN.dist2(zx, zy, bx, by)
                if not fixed and gap2 <= sense * sense then
                    local eating = zombie:getEatBodyTarget() ~= nil
                    local eat = sightEat[kind] * share
                    local ok = not (eating and gap2 > eat * eat)
                    if ok then
                        local secs = Chase.POINT_MS / 1000
                        if cLook[s] ~= nil then secs = (now - cLook[s]) / 1000 end
                        if secs < 0.5 then secs = 0.5 elseif secs > 4 then secs = 4 end
                        ok = spots(zombie, zx, zy, bx, by, kind, eating, survivorFacts(body, Store.get(cId[s]), st), secs)
                    end
                    cLook[s] = now
                    if ok and body:CanSee(zombie) == true then
                        sensed = true
                        cSeen[s] = clock
                        cLX[s], cLY[s], cLZ[s] = bx, by, body:getZ()
                    end
                end
                if gap2 > Chase.LOSE_DIST * Chase.LOSE_DIST then
                    drop(s, "too far")
                elseif clock - cSeen[s] >= cMem[s] then
                    drop(s, "it forgot them")
                else
                    local tx, ty = cLX[s], cLY[s]
                    local d2 = HN.dist2(zx, zy, tx, ty)
                    local state = nil
                    if sensed and gap2 > Chase.TOUCH * Chase.TOUCH and gap2 <= Chase.LAST * Chase.LAST then
                        state = zombie:getCurrentStateName()
                        cX[s] = nil
                        if state == "ZombieIdleState" or state == "WalkTowardState" or state == "PathFindState" then
                            Chase.close(zombie, bx, by, body:getZ(), state == "PathFindState")
                        end
                    elseif d2 > reach2 then
                        state = zombie:getCurrentStateName()
                        if state == "ZombieIdleState" or state == "WalkTowardState" or state == "PathFindState" then
                            local push = cX[s] ~= nil and d2 > pushD2 and HN.dist2(zx, zy, cX[s], cY[s]) < pushM2
                            local walking = state ~= "ZombieIdleState" and not push
                            if state == "ZombieIdleState" and d2 > pushD2 then push = true end
                            if cX[s] ~= nil and cT[s] ~= nil then
                                local ms = now - cT[s]
                                if ms >= Chase.PACE_MIN_MS and ms <= Chase.PACE_MAX_MS then
                                    local v = math.sqrt(HN.dist2(zx, zy, cX[s], cY[s])) * 1000 / ms
                                    if v >= Chase.PACE_MOVING and (cPace[s] == nil or v > cPace[s]) then cPace[s] = v end
                                end
                            end
                            cX[s], cY[s], cT[s] = zx, zy, now
                            if not (walking and zombie:getPathTargetX() == math.floor(tx) and zombie:getPathTargetY() == math.floor(ty)
                                    and zombie:getPathTargetZ() == math.floor(cLZ[s])) then
                                if walking and state == "PathFindState" then push = "keep" end
                                Chase.point(zombie, tx, ty, cLZ[s], push)
                            end
                        else
                            cX[s] = nil
                        end
                    else
                        cX[s] = nil
                    end
                end
            end
        end
    end
end

local CLIMB, ATTACK = nil, nil
local function states()
    if CLIMB ~= nil then return true end
    if ClimbOverFenceState == nil or AttackState == nil then return false end
    CLIMB = { [ClimbOverFenceState.instance()] = true, [ClimbThroughWindowState.instance()] = true }
    ATTACK = AttackState.instance()
    return true
end
Chase.LETGO = true
Chase.climbs = 0
local function letGo(z)
    if not Chase.LETGO then return end
    local t = z:getTarget()
    if t ~= nil and instanceof(t, "IsoZombie") then z:setTarget(nil) end
end
function Chase.onState(who, state)
    if not states() or state == nil or not (CLIMB[state] or state == ATTACK) or not instanceof(who, "IsoZombie") then return end
    if CLIMB[state] then Chase.climbs = Chase.climbs + 1 end
    letGo(who)
end
function Chase.afterHit(z)
    if not instanceof(z, "IsoZombie") or not states() then return end
    local state = z:getCurrentState()
    if CLIMB[state] or state == ATTACK then letGo(z) end
end

function Chase.reset()
    Chase.test = nil
    Chase.steerId = nil
    for s = 1, Chase.MAX do cZ[s], cId[s], cName[s] = nil, nil, nil end
    slotOf = {}
    total = 0
    worldAt = nil
    lastUpdate = nil
    clock = 0
end

return Chase
