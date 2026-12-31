local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Move = {}
HN.Move = Move

Move.on = false
Move.detail = false
Move.CHECK_MS = 2000
Move.NEAR = 1.5
Move.MINUTE_MS = 60000
Move.SLOW_MS = 15

Move.stats = { requests = 0, checks = 0, timeMs = 0, slowest = 0, stuck = 0, giveUps = 0, arrived = 0 }
Move.minuteAt = nil

local function say(msg)
    if Move.on and Move.detail then print(HN.TAG .. " [move] " .. msg) end
end
Move.say = say

function Move.set(v)
    Move.on = (v ~= false)
    Move.detail = (v == "detail")
end

local function oneDecimal(v)
    local tenths = math.floor(v * 10 + 0.5)
    return math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10)
end

function Move.timed(rec, ms)
    local s = Move.stats
    s.checks = s.checks + 1
    s.timeMs = s.timeMs + ms
    if ms > s.slowest then s.slowest = ms end
    if Move.on and ms > Move.SLOW_MS then
        print(HN.TAG .. " [move] slow check: " .. Store.fullName(rec) .. "'s movement check took " .. ms .. " ms")
    end
end

function Move.minute(now)
    if Move.minuteAt == nil then Move.minuteAt = now return end
    if now - Move.minuteAt < Move.MINUTE_MS then return end
    Move.minuteAt = now
    local s = Move.stats
    if Move.on then
        local avg = "0.0"
        if s.checks > 0 then avg = oneDecimal(s.timeMs / s.checks) end
        print(HN.TAG .. " move: " .. s.requests .. " route requests, " .. s.checks .. " checks, avg " .. avg ..
            " ms, slowest " .. s.slowest .. " ms, " .. s.stuck .. " stuck, " .. s.giveUps .. " gave up, " ..
            s.arrived .. " arrived (last minute)")
    end
    s.requests, s.checks, s.timeMs, s.slowest, s.stuck, s.giveUps, s.arrived = 0, 0, 0, 0, 0, 0, 0
end

function Move.order(rec, st, x, y, z, why)
    if not Move.on then return end
    local now = HN.now()
    st.move = { why = why or "walk", gx = x, gy = y, gz = z, t = now, nextAt = now + Move.CHECK_MS,
                walked = 0, stuck = 0, routes = 0, fails = 0, phase = "asked", lx = nil, ly = nil }
    say(Store.fullName(rec) .. ": " .. (why or "walk") .. " order to " .. math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z))
end

local function summary(rec, m, how, now)
    say(Store.fullName(rec) .. ": " .. m.why .. " to " .. math.floor(m.gx) .. "," .. math.floor(m.gy) .. " " .. how ..
        " after " .. math.floor((now - m.t) / 1000 + 0.5) .. " s, " .. math.floor(m.walked + 0.5) .. " tiles walked, " ..
        m.routes .. " routes, " .. m.fails .. " failed, " .. m.stuck .. " stuck")
end

function Move.event(rec, st, what)
    local s = Move.stats
    if what == "stuck" then s.stuck = s.stuck + 1
    elseif what == "gave up" then s.giveUps = s.giveUps + 1
    elseif what == "arrived" then s.arrived = s.arrived + 1 end
    local m = st.move
    if not Move.on or m == nil then return end
    local now = HN.now()
    if what == "stuck" then
        m.stuck = m.stuck + 1
    elseif what == "arrived" or what == "gave up" then
        summary(rec, m, what, now)
        st.move = nil
    end
end

function Move.check(body, rec, st, now)
    local m = st.move
    if not Move.on or m == nil or now < m.nextAt then return end
    m.nextAt = now + Move.CHECK_MS
    local x, y = body:getX(), body:getY()
    if m.lx ~= nil then m.walked = m.walked + math.sqrt(HN.dist2(x, y, m.lx, m.ly)) end
    m.lx, m.ly = x, y
    local state = body:getCurrentStateName()
    local pf = body:getPathFindBehavior2()
    local tx, ty = pf:getTargetX(), pf:getTargetY()
    if state == "PathFindState" then
        if m.phase ~= "walking" and pf:hasStartedMoving() then
            m.phase = "walking"
            m.routes = m.routes + 1
            local endNote = ""
            if HN.dist2(tx, ty, m.gx + 0.5, m.gy + 0.5) > 2.25 then
                endNote = "; it ends at " .. math.floor(tx) .. "," .. math.floor(ty) .. ", short of the goal"
            end
            say(Store.fullName(rec) .. ": route found, " .. math.floor(pf:getPathLength() + 0.5) .. " tiles to walk" .. endNote)
        end
        return
    end
    if state == "ZombieIdleState" and m.phase ~= "idle" then
        if HN.dist2(x, y, tx, ty) <= Move.NEAR * Move.NEAR then
            m.phase = "idle"
            say(Store.fullName(rec) .. ": the game's walk ended at its target " .. math.floor(tx) .. "," .. math.floor(ty))
        else
            Move.noRoute(body, rec, st)
        end
    elseif state ~= "ZombieIdleState" and state ~= "PathFindState" then
        m.phase = state
    end
end

function Move.noRoute(body, rec, st)
    local m = st.move
    if not Move.on or m == nil or m.phase == "idle" then return end
    m.phase = "idle"
    m.fails = m.fails + 1
    local pf = body:getPathFindBehavior2()
    local tx, ty = pf:getTargetX(), pf:getTargetY()
    say(Store.fullName(rec) .. ": the game found no route to " .. math.floor(tx) .. "," .. math.floor(ty) ..
        " (standing " .. math.floor(math.sqrt(HN.dist2(body:getX(), body:getY(), tx, ty)) + 0.5) .. " tiles away)")
end

function Move.leg(st)
    Move.stats.requests = Move.stats.requests + 1
    local m = st.move
    if m ~= nil then m.phase = "asked" end
end

function Move.probe(bodies)
    local n = 0
    for id, body in pairs(bodies) do
        n = n + 1
        local rec = Store.get(id)
        local name = rec and Store.fullName(rec) or tostring(id)
        local ok, err = pcall(function()
            local pf = body:getPathFindBehavior2()
            if pf:isGoalNone() then
                print(HN.TAG .. " [probe] " .. name .. ": at " .. math.floor(body:getX()) .. "," .. math.floor(body:getY()) ..
                    ", state " .. tostring(body:getCurrentStateName()) .. ", no walk order yet")
                return
            end
            print(HN.TAG .. " [probe] " .. name .. ": at " .. math.floor(body:getX()) .. "," .. math.floor(body:getY()) ..
                ", state " .. tostring(body:getCurrentStateName()) ..
                ", target " .. math.floor(pf:getTargetX()) .. "," .. math.floor(pf:getTargetY()) ..
                ", path length " .. math.floor(pf:getPathLength() + 0.5) ..
                ", moving by path " .. tostring(pf:isMovingUsingPathFind()) ..
                ", started " .. tostring(pf:hasStartedMoving()) ..
                ", cancelled " .. tostring(pf:getIsCancelled()) ..
                ", bPathfind " .. tostring(body:getVariableBoolean("bPathfind")) ..
                ", bMoving " .. tostring(body:getVariableBoolean("bMoving")))
        end)
        if not ok then print(HN.TAG .. " [probe] " .. name .. ": probe failed: " .. tostring(err)) end
    end
    if n == 0 then print(HN.TAG .. " [probe] no survivor bodies are out") end
end

return Move
