-- Human Nature: movement log (pathfinding Stage 0). It records every move order and
-- what became of it: the game found a route (and how long), the route failed, the
-- walk ended short, arrived, got stuck, gave up. Nothing here steers a body; it only
-- watches, so later pathfinding work can be measured before and after.
--
-- What Lua can see of the game's pathfinder (42.23 jar, checked 2026-12-17):
--  * IsoZombie:pathToLocation(x, y, z) starts a walk. The work runs in PathFindState,
--    which calls PathFindBehavior2.update() each frame.
--  * body:getPathFindBehavior2() is exposed to Lua (LuaManager setExposed), with
--    getTargetX/Y/Z(), getPathLength(), hasStartedMoving(), isMovingUsingPathFind(),
--    isGoalLocation(), getIsCancelled(), cancel().
--  * When a route is found, PathFindBehavior2.Succeeded() moves the target to the
--    route's last point, so getTargetX/Y then show where the route really ends (the
--    nearest reachable spot when the goal itself can't be reached).
--  * When the walk ends, PathFindState sets bPathfind and bMoving to false either way:
--    on success the body ends at the target; on failure the target stays the asked-for
--    spot and the body is still far from it. So "ended near the target" = route walked,
--    "ended far from it" = no route.
--  * The found/failed flag itself (getFinder().progress) is a Java field on a class
--    Lua can't see, so it isn't used.
--  * Zombie path requests set canThump: routes may go through doors, windows and
--    barricades (see HN_Walk route following).
--
-- Switch: on with Human Nature's debug setting (or debug mode); the console command
-- HumanNature.moveLog(true / false) flips it for this session. Off = no work at all.
-- Call rate: order() once per walk order; check() at most every 2 s per survivor that
-- has a goal (from the 1-per-second watchdog); standing survivors cost nothing. Each
-- check reads the state name, position and a few pathfinder getters.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Move = {}
HN.Move = Move

Move.on = false
Move.CHECK_MS = 2000
Move.NEAR = 1.5 -- tiles: the walk ended at its target

local function say(msg)
    if Move.on then print(HN.TAG .. " [move] " .. msg) end
end
Move.say = say

-- A new walk order. why: "send here", "flee", "spawn", "test", ...
function Move.order(rec, st, x, y, z, why)
    if not Move.on then return end
    local now = getTimestampMs()
    st.move = { why = why or "walk", gx = x, gy = y, gz = z, t = now, nextAt = now + Move.CHECK_MS,
                walked = 0, stuck = 0, routes = 0, fails = 0, phase = "asked", lx = nil, ly = nil }
    say(Store.fullName(rec) .. ": " .. (why or "walk") .. " order to " .. math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z))
end

local function summary(rec, m, how, now)
    say(Store.fullName(rec) .. ": " .. m.why .. " to " .. math.floor(m.gx) .. "," .. math.floor(m.gy) .. " " .. how ..
        " after " .. math.floor((now - m.t) / 1000 + 0.5) .. " s, " .. math.floor(m.walked + 0.5) .. " tiles walked, " ..
        m.routes .. " routes, " .. m.fails .. " failed, " .. m.stuck .. " stuck")
end

-- Walk events reported by HN_Walk.
function Move.event(rec, st, what)
    local m = st.move
    if not Move.on or m == nil then return end
    local now = getTimestampMs()
    if what == "stuck" then
        m.stuck = m.stuck + 1
    elseif what == "arrived" or what == "gave up" then
        summary(rec, m, what, now)
        st.move = nil
    end
end

-- At most every 2 s per survivor with a goal (called from the watchdog).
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
        m.phase = "idle"
        if HN.dist2(x, y, tx, ty) <= Move.NEAR * Move.NEAR then
            say(Store.fullName(rec) .. ": the game's walk ended at its target " .. math.floor(tx) .. "," .. math.floor(ty))
        else
            m.fails = m.fails + 1
            say(Store.fullName(rec) .. ": the game found no route to " .. math.floor(tx) .. "," .. math.floor(ty) ..
                " (standing " .. math.floor(math.sqrt(HN.dist2(x, y, tx, ty)) + 0.5) .. " tiles away)")
        end
    elseif state ~= "ZombieIdleState" and state ~= "PathFindState" then
        m.phase = state -- climbing, smashing and so on: not a route result
    end
end

-- New walk leg (route following hands the game a new stop): the next route found or
-- failed is a new one.
function Move.leg(st)
    local m = st.move
    if m ~= nil then m.phase = "asked" end
end

-- Console probe: what the pathfinder shows for every survivor body right now.
function Move.probe(bodies)
    local n = 0
    for id, body in pairs(bodies) do
        n = n + 1
        local rec = Store.get(id)
        local name = rec and Store.fullName(rec) or tostring(id)
        local ok, err = pcall(function()
            local pf = body:getPathFindBehavior2()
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
