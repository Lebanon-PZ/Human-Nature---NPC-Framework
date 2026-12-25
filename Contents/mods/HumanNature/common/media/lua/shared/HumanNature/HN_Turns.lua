-- HN_Turns.lua (v0.3.2, tactics-plan.md stage T1): one at a time through a door.
--
-- A doorway has room for one, and our people are solid: two who go for it together jam in it.
-- So they do what people do. Whoever gets there first has it, and says so just by being there: a
-- claim on that doorway which runs out by itself unless it is renewed (nothing to tidy up when
-- somebody falls or runs). The next one stops a step or two short and goes when it is free. One
-- who would be standing in the way of somebody coming out steps to the side of the door first.
-- Somebody idling in the doorway is waited for only so long as it takes them to step out of it.
--
--   * This is for everybody, together or strangers: it is manners, not tactics.
--   * They go by what they can see or hear: somebody on the far side of a shut door is not known
--     about (both reach for it, it opens, and then one gives way).
--   * You are never asked to wait. In the doorway, or walking at it from the other side, you
--     have it.
--   * Nobody queues for their life: running from the dead or from a person, they go.
--   * Nobody waits for ever: Turns.MOST_MS, then they go anyway, and do not wait at that door
--     again for a while.
--   * Wide openings (garage doors, double doors) have room for all.
--
-- For the session only: claims[doorway] = { id, at }; st.turn = the wait in hand.
-- All numbers are Joe's to change. Hook: Turns.yields (fn(rec, st, who) -> false: does not wait).
--
-- Call rate: Turns.step with the walk's own step, four times a second, only for somebody who is
-- walking. Where everybody stands is read once for all of them (three reads each) and compared;
-- the squares ahead are looked at (four at most) only with somebody within Turns.NEAR tiles.
-- One person alone: one compare.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Meet = require "HumanNature/HN_Meet"
local Goals = require "HumanNature/HN_Goals"

local Turns = {}
HN.Turns = Turns

Turns.ON = true
Turns.NEAR = 5         -- somebody this near: worth looking for a door
Turns.IN = 0.75        -- this near the middle of the doorway: in it
Turns.CLAIM_MS = 1000  -- not renewed for so long: free again
Turns.MOST_MS = 7000
Turns.REST_MS = 6000
Turns.MOUTH = 1.6      -- this near the doorway they are in the way of who comes out
Turns.YOU = 2.4        -- you, this near it and walking at it
Turns.PEOPLE_MS = 200  -- where everybody stands: read again after this
Turns.yields = nil
Turns.count = { waits = 0, aside = 0, late = 0 } -- since the session began

local claims = {}
Turns.claims = claims
local snap = { at = nil, n = 0, id = {}, x = {}, y = {}, z = {} }

local function people(now)
    if snap.at ~= nil and now >= snap.at and now - snap.at < Turns.PEOPLE_MS then return snap end
    local n = 0
    for id, b in pairs(HN.RT.bodies) do
        n = n + 1
        snap.id[n], snap.x[n], snap.y[n], snap.z[n] = id, b:getX(), b:getY(), math.floor(b:getZ())
    end
    snap.at, snap.n = now, n
    return snap
end

Turns.people = people -- (v0.3.12: HN_Pass)

-- Is this wait still going on? On fast-forward the looks are further apart (HN.watchGap), and a
-- wait must not count as over because of that, or it starts again with every look and never ends.
function Turns.fresh(w, now) return now - w.seen <= math.max(1500, 3 * (HN.watchGap or 0)) end
local function claimed(c, now)
    local gap = HN.watchGap or 0
    return now - c.at <= (gap > 1500 and gap * 1.5 or Turns.CLAIM_MS)
end

-- The doorway between two squares next to each other, or nil: { key, x, y (its middle), ax, ay
-- (the near square), bx, by (the far one), z, door }.
local function between(cell, ax, ay, bx, by, z)
    local a, b = cell:getGridSquare(ax, ay, z), cell:getGridSquare(bx, by, z)
    if a == nil or b == nil then return nil end
    local door = a:getDoorTo(b)
    if door == nil then return nil end
    if IsoDoor.getGarageDoorIndex(door) ~= -1 or IsoDoor.getDoubleDoorIndex(door) ~= -1 then return nil end
    return { key = math.min(ax, bx) .. "," .. math.min(ay, by) .. "," .. z .. (ax ~= bx and "w" or "n"),
        x = (ax + bx + 1) / 2, y = (ay + by + 1) / 2, ax = ax, ay = ay, bx = bx, by = by, z = z, door = door }
end

-- The doorway they are about to walk through: the next two squares the way they are heading.
function Turns.ahead(body)
    local cell = getCell()
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local fx, fy = body:getForwardDirectionX(), body:getForwardDirectionY()
    if fx == 0 and fy == 0 then return nil end
    local sx, sy = fx >= 0 and 1 or -1, fy >= 0 and 1 or -1
    local alongX = math.abs(fx) >= math.abs(fy)
    local mx, my = alongX and sx or 0, alongX and 0 or sy
    local d = between(cell, x, y, x + mx, y + my, z) or between(cell, x + mx, y + my, x + mx * 2, y + my * 2, z)
    if d == nil and math.min(math.abs(fx), math.abs(fy)) > 0.4 then -- (coming at it from the side)
        d = between(cell, x, y, x + sx - mx, y + sy - my, z)
    end
    return d
end

local function openNow(d)
    local _, open = Walk.asDoor(d.door)
    return open == true
end

-- Who has the doorway, or nil: it is free. An id, or "you". md: how far they are from it.
function Turns.whose(d, body, rec, st, now, md)
    if md <= Turns.IN then return nil end -- (in it themselves: on they go)
    local s = people(now)
    local open = openNow(d)
    local side = (d.bx - d.ax) * (body:getX() - d.x) + (d.by - d.ay) * (body:getY() - d.y) -- (below 0: the near side)
    local c = claims[d.key]
    for i = 1, s.n do
        local id = s.id[i]
        if id ~= rec.id and s.z[i] == d.z then
            local od2 = HN.dist2(s.x[i], s.y[i], d.x, d.y)
            local theirs = (d.bx - d.ax) * (s.x[i] - d.x) + (d.by - d.ay) * (s.y[i] - d.y)
            -- (through a shut door nobody knows of anybody)
            local known = open or theirs * side > 0 or Meet.sees(st, id, now)
            if known and od2 <= Turns.IN * Turns.IN and od2 < md * md then return id end
            if known and c ~= nil and c.id == id and claimed(c, now) and od2 <= 9 then return id end
        end
    end
    local p = getSpecificPlayer(0)
    if p ~= nil and open and not p:isDead() and math.floor(p:getZ()) == d.z and (st.seesPlayer == true or HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) <= 9) then
        local dx, dy = d.x - p:getX(), d.y - p:getY()
        local od = math.sqrt(dx * dx + dy * dy)
        if od <= Turns.IN and od < md then return "you" end
        local theirs = -((d.bx - d.ax) * dx + (d.by - d.ay) * dy)
        if od <= Turns.YOU and theirs * side < 0 and p:isPlayerMoving() == true and dx * p:getForwardDirectionX() + dy * p:getForwardDirectionY() > od * 0.7 then return "you" end
    end
    return nil
end

-- A square beside the door on their own side of it, out of the way of who comes through.
local function besideDoor(d, body)
    local cell, from = getCell(), body:getCurrentSquare()
    if from == nil then return nil end
    local ox, oy = d.ax - d.bx, d.ay - d.by -- (away from the door)
    local best, bestD = nil, nil
    for along = 0, 1 do
        for side = -1, 1, 2 do
            local x, y = d.ax + ox * along + oy * side, d.ay + oy * along + ox * side
            local sq = cell:getGridSquare(x, y, d.z)
            if sq ~= nil and Body.isStandable(sq) and HN.Tend.open(from, sq) then
                local r = HN.dist2(x + 0.5, y + 0.5, body:getX(), body:getY())
                if bestD == nil or r < bestD then best, bestD = sq, r end
            end
        end
    end
    return best
end

local NX, NY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
local function byDoor(cell, sq)
    for k = 1, 4 do
        local o = cell:getGridSquare(sq:getX() + NX[k], sq:getY() + NY[k], sq:getZ())
        if o ~= nil and sq:getDoorTo(o) ~= nil then return true end
    end
    return false
end

-- Are they at a door here and now? (HN_Pace: no place to stop and wait for a friend)
function Turns.atDoor(body)
    local sq = body:getCurrentSquare()
    return sq ~= nil and byDoor(getCell(), sq)
end

function Turns.nearDoor(x, y, z)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
    return sq ~= nil and byDoor(getCell(), sq)
end

-- Somebody standing about in the doorway is in the way: they step out of it.
local function makeRoom(id, rec, now)
    local o, ost, b = Store.get(id), HN.RT.walk[id], HN.RT.bodies[id]
    if o == nil or ost == nil or b == nil or o.goalX ~= nil or Goals.busy(ost) or ost.asleep or ost.fight ~= nil then return end
    local g = ost.goal
    if g ~= nil and (g.useAt ~= nil or g.lying ~= nil) or ost.roomAt ~= nil and now - ost.roomAt < 3000 then return end
    local x, y, z = math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ())
    local w = HN.RT.bodies[rec.id]
    local best, bestS = nil, nil
    for ox = -2, 2 do
        for oy = -2, 2 do
            local sq = (ox ~= 0 or oy ~= 0) and getCell():getGridSquare(x + ox, y + oy, z) or nil
            if sq ~= nil and Body.isStandable(sq) and HN.Tend.open(b:getCurrentSquare(), sq) then
                local s = math.min(4, HN.dist2(x + ox + 0.5, y + oy + 0.5, w:getX(), w:getY())) - math.sqrt(ox * ox + oy * oy) * 0.5 - (byDoor(getCell(), sq) and 6 or 0)
                if bestS == nil or s > bestS then best, bestS = sq, s end
            end
        end
    end
    if best == nil then return end
    ost.roomAt = now
    Walk.go(b, o, ost, best:getX(), best:getY(), z, nil, nil, "out of the doorway")
end

-- Is it somebody else's turn? True while they wait. Called with every step of a walk (Walk.holdHook).
function Turns.step(body, rec, st, now)
    local w = st.turn
    if w ~= nil and not Turns.fresh(w, now) then st.turn, w = nil, nil end -- (that walk is long over)
    if not Turns.ON or Goals.urgent(st) or st.part ~= nil and st.part.plan ~= nil or st.smash ~= nil or st.swinging then
        st.turn = nil
        return false
    end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if w == nil then
        local s, near = people(now), false
        for i = 1, s.n do
            if s.id[i] ~= rec.id and s.z[i] == z and HN.dist2(x, y, s.x[i], s.y[i]) <= Turns.NEAR * Turns.NEAR then near = true break end
        end
        if not near then
            local p = getSpecificPlayer(0)
            near = p ~= nil and math.floor(p:getZ()) == z and HN.dist2(x, y, p:getX(), p:getY()) <= Turns.NEAR * Turns.NEAR
        end
        if not near then return false end
    end
    local d = w ~= nil and w.d or Turns.ahead(body)
    if d == nil then return false end
    local md = math.sqrt(HN.dist2(x, y, d.x, d.y))
    local who = Turns.whose(d, body, rec, st, now, md)
    if who ~= nil and Turns.yields ~= nil and HN.tryOnce("turns.yields", Turns.yields, rec, st, who) == false then who = nil end
    if who ~= nil and st.turnNo ~= nil and st.turnNo.key == d.key and now < st.turnNo.till then who = nil end
    if who == nil then
        claims[d.key] = claims[d.key] or {}
        claims[d.key].id, claims[d.key].at = rec.id, now
        st.turn = nil
        return false
    end
    if w == nil then
        w = { d = d, since = now, who = who }
        st.turn = w
        Turns.count.waits = Turns.count.waits + 1
        HN.dlog(Store.fullName(rec) .. " waits at the door at " .. d.bx .. "," .. d.by .. ": " .. (who == "you" and "you" or Store.fullName(Store.get(who))) .. " first")
        if who ~= "you" then HN.tryOnce("turns.room", makeRoom, who, rec, now) end
        if md <= Turns.MOUTH then
            local sq = besideDoor(d, body)
            if sq ~= nil then
                w.ax, w.ay = sq:getX() + 0.5, sq:getY() + 0.5
                Turns.count.aside = Turns.count.aside + 1
                body:pathToLocation(sq:getX(), sq:getY(), z)
                body:setVariable("bPathfind", true)
                body:setMoving(false)
            end
        end
    elseif now - w.since > Turns.MOST_MS then
        st.turnNo = { key = d.key, till = now + Turns.REST_MS }
        Turns.count.late = Turns.count.late + 1
        st.turn = nil
        return false
    end
    w.seen = now
    -- stepping aside still, or there: stand and watch the door
    if w.ax ~= nil and HN.dist2(x, y, w.ax, w.ay) > 0.2 and now - w.since < 2500 then return true, true end
    if not w.faced then
        w.faced = true
        body:setVariable("bPathfind", false)
        if w.ax ~= nil then body:faceLocationF(d.x, d.y) end
    end
    return true
end

-- Does somebody wait their turn at this door, or walk straight at it from close by? (x, y: the
-- square on the side they have come out on) Nobody shuts a door in somebody's face.
Turns.FACE_R = 3
Walk.wantedHook = function(door, rec, x, y, z)
    for id, b in pairs(HN.RT.bodies) do
        local o = id ~= rec.id and Store.get(id) or nil
        if x ~= nil and o ~= nil and o.goalX ~= nil and math.floor(b:getZ()) == z then
            local dx, dy = x + 0.5 - b:getX(), y + 0.5 - b:getY()
            local d = math.sqrt(dx * dx + dy * dy)
            if d <= Turns.FACE_R and (d < 0.7 or dx * b:getForwardDirectionX() + dy * b:getForwardDirectionY() > d * 0.7) then return true end
        end
    end
    for id, st in pairs(HN.RT.walk) do
        if id ~= rec.id and st.turn ~= nil and st.turn.d.door == door and Turns.fresh(st.turn, HN.now()) then return true end
    end
    return false
end
-- The door was found shut and is left open for whoever comes next: they leave it as it was found.
Walk.handOn = function(door, rec, nx, ny, z)
    local best, bestD = nil, 25
    for id, b in pairs(HN.RT.bodies) do
        if id ~= rec.id and math.floor(b:getZ()) == z then
            local o = Store.get(id)
            local d = HN.dist2(b:getX(), b:getY(), nx + 0.5, ny + 0.5)
            if o ~= nil and o.goalX ~= nil and d < bestD and (HN.Party.kin(o, rec.id) or HN.RT.walkState(id).turn ~= nil) then best, bestD = id, d end
        end
    end
    if best ~= nil then HN.RT.walkState(best).lastOpened = door end
    return best
end

function Turns.reset()
    for k in pairs(claims) do claims[k] = nil end
    snap.at, snap.n = nil, 0
    Turns.count.waits, Turns.count.aside, Turns.count.late = 0, 0, 0
end

return Turns
