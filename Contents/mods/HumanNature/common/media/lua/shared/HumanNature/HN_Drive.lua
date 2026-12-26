-- HN_Drive.lua (v0.3.43, driving-plan.md D2): one of ours drives a real car.
--
-- Joe, 2026-12-25: "The issue is getting them to drive. I want that." "Try real, and if we can't
-- smooth it out, we fake it." This is the real way: the car that stands in the world is driven
-- along a path on its own wheels, by forces. Who drives when, and where to, is D3; here is only the
-- driving: Drive.start(id, car, path) and Drive.stop(car).
--
-- What the game allows (javap, 42.23, and three runs in the game; driving-plan.md has the study):
--  * The game works pedals and wheel only for a player in its driver seat, and a mod cannot reach
--    them. With nobody in that seat BaseVehicle.update calls CarController.park() every update: no
--    engine force, and the brake at BaseVehicle.getBrakingForce(). setBrakingForce(0) lets the brake
--    off; BaseVehicle.updatePartStats() sets it again from the car's brake parts whenever the parts
--    are looked over, so it is let off again every frame while we drive, and put back when we stop.
--  * BaseVehicle.addImpulse(Vector3f force, Vector3f where) is kept until the car's next update and
--    then put on it once: the force at its middle, and a turning force of (where x force). One a
--    frame (a second one in the same frame replaces a weaker first). The world's x is the physics
--    x, the world's y is the physics z, the physics y is up. getForwardVector(Vector3f) is the nose.
--  * Measured in the game (a car of 1,110 kg): a push of 12 m/s2 x its weight took it from rest to
--    28 km/h in nine tiles; it rolls on its wheels, keeps its line, and turns as a car does when the
--    push is put to one side: a quarter turn in four seconds at 22 km/h. It stops dead with the
--    game's brake (100) on: so we slow by pushing against the roll, and the brake is only for
--    standing.
--  * The engine: engineDoStartingSuccess(), engineDoRunning() (it sounds, and the game's own
--    engine noise draws the dead: VehicleEngine.updateWorldSounds, driver or none),
--    engineDoShuttingDown(). Lights: setHeadlightsOn(bool). setPhysicsActive(true) wakes a car that
--    has gone to sleep.
--
-- How it steers. Each frame, for each car that is driven:
--   * where to: the point Drive.AHEAD tiles on along the path from where the car is on it;
--   * the turn: a sideways force at the nose (as front wheels give), as strong as the nose is off
--     that point's bearing, less what it is turning already;
--   * the speed: no faster than the path's (Drive.KMH), slower the more it has to turn, slower
--     toward the end of the path and toward whatever is in the way; the push along the nose makes
--     up the difference, forward or against the roll.
-- Four times a second (Drive.look): what is in the way on the next tiles of the path (a wall, a
-- thing, a lamp post, another car, a person; something at one edge of the way is gone by on the
-- other side), has it arrived, is it stuck (pushing and not moving: then it stops
-- pushing; nothing is ground along a wall).
--
-- The driver is a rider in seat 0 (HN_Ride: rec.ride.drv). Nobody at the game's wheel, so a player
-- who gets in at the wheel takes over: the drive ends, and ours moves over.
--
-- A car as a player has it (v0.3.44, Drive.goes): it wants fuel, a live battery, an engine that
-- works, and a way to start it: the key in it or on its door, a hotwired ignition, the world's
-- "easy use" setting, or hands that can hotwire it by the game's own rule for a player (Electrical
-- 1 and Mechanics 2, or a burglar: ISVehicleMenu), which takes Drive.HOTWIRE_S seconds and leaves
-- the car hotwired for whoever comes next. A push burns none of the game's fuel, so the tank is
-- emptied by our own sum (Drive.TANK_TILES tiles to a full tank), and a car that runs dry stands.
-- The driver waits for those who are with them to get in (Drive.BOARD_S at most). A sudden loss of
-- speed with no player aboard is a crash for everybody of ours in the car, by the sum the game
-- has for a player (HN_Ride.crash; with a player aboard the game's own event says so).
--
-- Not here yet: backing up and going round what is in the way (it waits, then gives up); a key
-- carried in a pocket; more players.
--
-- The engine is heard (v0.3.46): BaseVehicle.setEngineSpeed(rpm) each frame, higher with speed and
-- with the push, so it rises as they speed up. The front wheels are NOT turned: the angle the game
-- draws them at comes from its own wheel physics, which only its pedals-and-wheel code sets, and a
-- mod cannot reach that (CarController and its controls are not open to Lua). The car turns as if
-- they were.
--
-- Hooks: Drive.over(c, why) when a drive ends ("there", "blocked", "stuck", "dry", "edge", "taken",
-- "gone", "stopped"). Drive.hasKey(rec, car) -> true: they carry its key. Drive.speed(c, kmh) -> kmh: how fast this driver goes (traits, a road's own limit).
-- All numbers are Joe's to change.
--
-- Call rate: Drive.tick every frame, but only while a car is driven (the OnTick is put on with the
-- first car and taken off with the last): for each car about ten calls to the game and some sums.
-- A push that came less often would be a car that hops. Drive.look four times a second (with the
-- talk step): one empty-table look with no car driven; else up to Drive.SEES x 3 square reads a car.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Ride = require "HumanNature/HN_Ride"
local Lane = require "HumanNature/HN_Lane"

local Drive = {}
HN.Drive = Drive

Drive.ON = true
Drive.KMH = 72            -- how fast an ordinary driver goes on an open road (Joe, 2026-12-25: "45mph seems reasonable, and they slow down for turns")
Drive.TOWN = 0.6          -- ... times this where the map says town
Drive.CAREFUL, Drive.BOLD = 0.5, 0.2 -- ... less or more by their caution and their nerve: this much of it from one end of each to the other
Drive.FLEE, Drive.FLEE_HOT = 1.3, 1.3 -- getting away: so much faster, and so much faster into a corner than is wise
Drive.CORNER = 3.4        -- m/s: how fast they take a square corner; a gentler bend faster by as much as it is gentler
Drive.CORNER_EASE = 3     -- m/s2: how hard they slow for a corner ahead
Drive.CORNER_RUN = 12     -- tiles: bends closer together than this are one corner
Drive.AHEAD = 4.5         -- tiles along the path they steer for, at the least ...
Drive.AHEAD_S, Drive.AHEAD_MOST = 0.45, 9 -- ... and at speed, as far as they go in this many seconds, up to this many tiles
Drive.RPM = { 900, 30, 260, 4500 } -- the engine's sound: its speed standing; more for each km/h; more for each m/s2 it is pushed; at most
Drive.NOSE = 1.5          -- where the sideways push is put: so far ahead of the car's middle
Drive.STEER, Drive.DAMP = 14, 2.5 -- the sideways push for each radian the nose is off, less this for each radian a second it turns already
Drive.SIDE_MOST = 9       -- m/s2: the sideways push at most
Drive.TURN_SLOW = 2.2     -- how much a turn slows them: the speed is divided by 1 + this x the radians off
Drive.GAS, Drive.HOLD = 1.6, 1.0 -- the push for each m/s short, and for each m/s short a second long
Drive.SLOWS = 4           -- the push against the roll for each m/s too fast
Drive.NEAR_MS, Drive.HOLD_MOST = 1.2, 3 -- ... the second only within this of the speed meant, and never more than this (m/s2)
Drive.PUSH_MOST, Drive.BRAKE_MOST = 5, 8 -- m/s2: speeding up, and slowing, at most
Drive.EASE = 2.2          -- m/s2: how hard they mean to slow for the end of the way and for what is in it
Drive.THERE = 1.6         -- tiles from the end of the path: there
Drive.GAP = 3.6           -- tiles kept between the car's middle and what is in the way
Drive.HARD = 5            -- m/s2: how hard they slow for what is in the way (harder than for the end of the way)
Drive.SEES = 48           -- tiles of the path looked over for what is in the way, at most (as far as it takes to stop from their speed)
Drive.SHIFT, Drive.SHIFT_MS = 1.5, 2500 -- going by something at one edge of their way: so far to the other side, for so long after the last look that saw it
Drive.WAIT_S = 25         -- something in the way for so long: they give up
Drive.STUCK_S = 4         -- pushing and not moving for so long: stuck
Drive.TANK_TILES = 3000   -- tiles a full tank lasts
Drive.HOTWIRE_S = 12      -- seconds at the wires before the engine runs
Drive.BOARD_S = 25        -- seconds the driver waits for those who are with them to get in
Drive.EDGE = 9            -- tiles from the edge of the loaded ground: the drive ends there ("edge")
Drive.CRASH_KMH = 13      -- so much speed lost between two looks (a quarter second): a crash (slowing by itself loses 5 at most)
Drive.CRASH_F = 1.3       -- the strength of the crash for each km/h lost
Drive.LANES = true        -- the way is worked out over the ground itself, a stretch at a time (HN_Lane); false: the path as it is given
Drive.PIECE = 110         -- tiles of the way worked out at a time, at most (a long leg is cut there)
Drive.STOP_NEAR = 12      -- a stop nearer than this is taken together with the next
Drive.NEXT = 45           -- so many tiles before the end of a stretch the next one is worked out
Drive.over, Drive.speed, Drive.hasKey = nil, nil, nil
Drive.count = { start = 0, there = 0, blocked = 0, stuck = 0, dry = 0, crash = 0, pushes = 0 }
Drive.last = nil          -- the last drive that ended, for tests: { id, why, x, y }

Drive.on = {}             -- the cars that are driven: a list of { v, id, path, ... }
local hooked = false
local f3, push, at = nil, nil, nil

local function anyone() return #Drive.on > 0 end
function Drive.of(v) for i = 1, #Drive.on do if Drive.on[i].v == v then return Drive.on[i] end end return nil end
function Drive.driving(id) for i = 1, #Drive.on do if Drive.on[i].id == id then return Drive.on[i] end end return nil end

---------------------------------------------------------------------------
-- The path: { x1, y1, x2, y2, ... } in tiles, from where the car is to where it is to stand
---------------------------------------------------------------------------

-- Where on the path is (x, y): the leg (the number of its first point) and how far along it, 0 to 1.
-- Only legs from c.leg on are looked at: a path may cross itself, and a car does not go back.
local function onPath(c, x, y)
    local p, best, bestT, bestD = c.path, c.leg, 0, nil
    for i = c.leg, math.min(c.leg + 2, c.legs) do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local dx, dy = bx - ax, by - ay
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and ((x - ax) * dx + (y - ay) * dy) / l2 or 0
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local d = HN.dist2(x, y, ax + dx * t, ay + dy * t)
        if bestD == nil or d < bestD - 0.01 then best, bestT, bestD = i, t, d end
    end
    return best, bestT, bestD
end

-- The point `far` tiles on along the path from (leg, t), and how far the path still goes from (leg, t).
local function along(c, leg, t, far)
    local p = c.path
    local x, y, left = nil, nil, 0
    for i = leg, c.legs do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local dx, dy = bx - ax, by - ay
        local l = math.sqrt(dx * dx + dy * dy)
        local from = i == leg and t or 0
        local rest = l * (1 - from)
        if x == nil and far <= rest and l > 0 then
            local k = from + far / l
            x, y = ax + dx * k, ay + dy * k
        end
        far = far - rest
        left = left + rest
    end
    if x == nil then x, y = p[c.legs * 2 + 1], p[c.legs * 2 + 2] end
    return x, y, left
end
Drive.onPath, Drive.along = onPath, along

---------------------------------------------------------------------------
-- Every frame: the push
---------------------------------------------------------------------------

local ignite -- (below)
local angle
angle = function(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end

-- How fast may they go now, for the corners that lie ahead on their way? For each corner within
-- reach: how sharp it is says how fast it is taken (a square corner at Drive.CORNER, a gentler one
-- faster; times c.hot for somebody who takes them faster than is wise), and how far off it is says
-- how much faster they may still be here. Sums only.
function Drive.corners(c, leg, t, top)
    local p = c.path
    local best, s = top, 0
    for i = leg, c.legs - 1 do
        local ax, ay, bx, by, cx, cy = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2], p[i * 2 + 3], p[i * 2 + 4]
        local l = math.sqrt(HN.dist2(ax, ay, bx, by))
        s = s + l * (i == leg and (1 - t) or 1)
        local h0 = math.atan2(by - ay, bx - ax)
        local turn = math.abs(angle(math.atan2(cy - by, cx - bx) - h0))
        -- (bends that follow close on each other are one corner: a corner cut in two is still a corner)
        local run, j = 0, i + 1
        while j <= c.legs - 1 and run < Drive.CORNER_RUN do
            local l2 = math.sqrt(HN.dist2(p[j * 2 - 1], p[j * 2], p[j * 2 + 1], p[j * 2 + 2]))
            run = run + l2
            if run < Drive.CORNER_RUN then turn = math.max(turn, math.abs(angle(math.atan2(p[j * 2 + 4] - p[j * 2 + 2], p[j * 2 + 3] - p[j * 2 + 1]) - h0))) end
            j = j + 1
        end
        if turn > 0.12 then
            local vc = math.min(top, Drive.CORNER * (c.hot or 1) * (math.pi / 2) / turn)
            local here = math.sqrt(vc * vc + 2 * Drive.CORNER_EASE * math.max(0, s - 1.5))
            if here < best then best = here end
        end
        if s > 120 then break end
    end
    return best
end

-- How fast this one drives when nothing says slower, in km/h, and how hot they take a corner
-- (1: as is wise). By who they are (careful people drive slower, bold ones faster) and why they
-- drive (getting away: fast, and faster into corners than is wise: that is where the crashes are).
function Drive.pace(rec, why)
    local Traits = HN.Traits
    local care = Traits ~= nil and Traits.personality(rec, "caution") or 50
    local nerve = Traits ~= nil and Traits.personality(rec, "nerve") or 50
    local k = 1 - (care - 50) / 100 * Drive.CAREFUL + (nerve - 50) / 100 * Drive.BOLD
    local hot = 1 + math.max(0, 50 - care) / 100 * 0.3
    if why == "danger" then k, hot = k * Drive.FLEE, hot * Drive.FLEE_HOT end
    return Drive.KMH * k, hot
end

-- What the driver does this moment: the push along the nose and the push to one side at the nose,
-- both in m/s2. Plain sums, no game calls: x, y where the car is, fx, fy its nose (length 1), v its
-- speed along the nose in m/s, dt the seconds since the last frame.
function Drive.think(c, x, y, fx, fy, v, dt)
    local leg, t = onPath(c, x, y)
    c.leg = leg
    local tx, ty, left = along(c, leg, t, math.min(Drive.AHEAD_MOST, math.max(Drive.AHEAD, math.abs(v) * Drive.AHEAD_S)))
    c.left = left
    if c.shift ~= nil then -- (going by something: the point they steer for lies to one side of the line)
        local ox, oy = tx - x, ty - y
        local on = math.sqrt(ox * ox + oy * oy)
        if on > 0.5 then tx, ty = tx - oy / on * c.shift, ty + ox / on * c.shift end
    end
    -- the turn
    local off = 0
    local bx, by = tx - x, ty - y
    if bx * bx + by * by > 0.04 then off = angle(math.atan2(by, bx) - math.atan2(fy, fx)) end
    local h = math.atan2(fy, fx)
    local turning = c.h ~= nil and dt > 0 and angle(h - c.h) / dt or 0
    c.turning = c.turning ~= nil and c.turning + (turning - c.turning) * 0.3 or turning -- (eased: one frame's turn is rough)
    c.h, c.off = h, off
    local side = Drive.STEER * off - Drive.DAMP * c.turning
    if side > Drive.SIDE_MOST then side = Drive.SIDE_MOST elseif side < -Drive.SIDE_MOST then side = -Drive.SIDE_MOST end
    side = side * math.min(1, math.abs(v) / 2) -- (a car that stands does not turn on the spot)
    -- the speed
    local top = (c.kmhNow or c.kmh) / 3.6
    local want = top / (1 + Drive.TURN_SLOW * math.abs(off))
    local ease = math.sqrt(2 * Drive.EASE * math.max(0, left - 0.4))
    if ease < want then want = ease end
    -- the corners ahead: no faster now than lets them be slow enough at each
    local corner = Drive.corners(c, leg, t, top)
    if corner < want then want = corner end
    if c.gap ~= nil then -- (something in the way, so far ahead of the car's middle)
        local g = math.sqrt(2 * Drive.HARD * math.max(0, c.gap - Drive.GAP - math.abs(v) * 0.25))
        if g < want then want = g end
    end
    if c.halt then want = 0 end
    c.want = want
    local err = want - v
    -- (what it takes to hold a speed is learned only near that speed: learned on the way up to it,
    -- it carried the car past it, and past where it meant to stop)
    if math.abs(err) < Drive.NEAR_MS then c.i = c.i + err * Drive.HOLD * dt else c.i = c.i * (1 - 2 * dt) end
    if c.i > Drive.HOLD_MOST then c.i = Drive.HOLD_MOST elseif c.i < -Drive.HOLD_MOST then c.i = -Drive.HOLD_MOST end
    if want == 0 and math.abs(v) < 0.5 then c.i = 0 end
    local a = err * (err < 0 and Drive.SLOWS or Drive.GAS) + c.i -- (slowing is followed more closely than speeding up: it is what keeps them off things)
    if a > Drive.PUSH_MOST then a = Drive.PUSH_MOST elseif a < -Drive.BRAKE_MOST then a = -Drive.BRAKE_MOST end
    if v < 0.2 and a < 0 then a = 0 end -- (slowing is not backing up)
    c.a = a
    return a, side
end

function Drive.tick()
    if not anyone() then return end
    if HN.disabled["drive.look"] then -- (nobody looks ahead any more: nobody drives)
        for n = #Drive.on, 1, -1 do Drive.stop(Drive.on[n].v, "stopped") end
        return
    end
    local now = getTimestampMs()
    for n = 1, #Drive.on do
        local c = Drive.on[n]
        local v = c.v
        if not c.done and not v:isRemovedFromWorld() then
            local dt = (now - (c.at or now)) / 1000
            if dt > 0.1 then dt = 0.1 end
            c.at = now
            v:getForwardVector(f3)
            local fx, fy = f3:x(), f3:z()
            local l = math.sqrt(fx * fx + fy * fy)
            if l > 0.001 then
                fx, fy = fx / l, fy / l
                local a, side = Drive.think(c, v:getX(), v:getY(), fx, fy, v:getCurrentSpeedKmHour() / 3.6, dt)
                if c.standing then
                    -- (stands: the game's own brake holds it, and nothing is pushed)
                    if not c.braked then c.braked = true v:setBrakingForce(c.brake) end
                else
                    if c.braked then c.braked = false end
                    v:setBrakingForce(0)
                    local m = c.mass
                    -- along the nose, and sideways at the nose: (-fy, fx) is the nose turned a quarter toward +angle
                    push:set((fx * a - fy * side) * m, 0, (fy * a + fx * side) * m)
                    at:set(fx * Drive.NOSE, 0, fy * Drive.NOSE)
                    v:addImpulse(push, at)
                    Drive.count.pushes = Drive.count.pushes + 1
                end
                -- the engine is heard: higher the faster it goes and the harder it is pushed (eased, so it rises and falls)
                if not c.wires then
                    local R = Drive.RPM
                    local rpm = math.min(R[4], R[1] + math.abs(v:getCurrentSpeedKmHour()) * R[2] + math.max(0, c.standing and 0 or a) * R[3])
                    c.rpm = (c.rpm or R[1]) + (rpm - (c.rpm or R[1])) * math.min(1, dt * 4)
                    v:setEngineSpeed(c.rpm)
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Four times a second: the way ahead, and how it goes
---------------------------------------------------------------------------

-- Is this square in the way of car v? what: "wall", "car", "person", or nil.
function Drive.inWay(sq, v, prev)
    if sq == nil then return "wall" end -- (ground that is not there: not into it)
    if prev ~= nil and prev ~= sq and math.abs(prev:getX() - sq:getX()) <= 1 and math.abs(prev:getY() - sq:getY()) <= 1 and prev:isBlockedTo(sq) then return "wall" end
    if not Body.isStandable(sq) or sq:HasTree() then return "wall" end
    -- (a street lamp: a square one can stand on, and a post the game makes solid for cars. IsoChunk
    -- gives every sprite named lighting_outdoor_ a post of its own. Seen in the game: the first
    -- drive down a real road ended against one.)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local name = objs:get(i):getSpriteName()
        if name ~= nil and string.sub(name, 1, 17) == "lighting_outdoor_" then return "wall" end
    end
    local o = sq:getVehicleContainer()
    if o ~= nil and o ~= v then return "car" end
    local l = sq:getMovingObjects()
    for i = 0, l:size() - 1 do
        local m = l:get(i)
        -- (a player, or one of ours who is on foot: never over them. The dead are not waited for.)
        if instanceof(m, "IsoPlayer") or instanceof(m, "IsoZombie") and Body.isNpcBody(m) and Ride.hidden[m] == nil then return "person" end
    end
    return nil
end

-- The next tiles of the path, three abreast: how far to the first thing in the way (from the
-- car's middle, in tiles), and what it is. Nil: the way is clear as far as they look.
-- Something that stands still at one edge of their way, with room on the other side, is not
-- stopped for: they keep to the other side while they go by (c.shift: so many tiles to the side
-- of the line, toward +angle; Drive.think steers for it). People are always stopped for.
function Drive.ahead(c, x, y, z, kmh, now)
    local leg, t = onPath(c, x, y)
    local cell = getCell()
    local far = math.min(Drive.SEES, 8 + kmh / 3.6 * 0.5 + kmh * kmh / 3.6 / 3.6 / (2 * Drive.HARD))
    local last = { nil, nil, nil }
    local px, py = x, y
    local sh = c.shift or 0
    for d = 2, far do
        local tx, ty = along(c, leg, t, d)
        local dx, dy = tx - px, ty - py
        local n = math.sqrt(dx * dx + dy * dy)
        if n < 0.3 then break end -- (the end of the path)
        dx, dy = dx / n, dy / n
        for s = -1, 1 do
            local sq = cell:getGridSquare(math.floor(tx - dy * (s + sh)), math.floor(ty + dx * (s + sh)), z)
            local what = Drive.inWay(sq, c.v, last[s + 2])
            if what ~= nil then
                if what ~= "person" and what ~= "edge" and s ~= 0 and sh == 0 and now ~= nil then
                    -- (at one edge: is there room to go by on the other side?)
                    local room = true
                    for k = 0, 2 do
                        local o = cell:getGridSquare(math.floor(tx - dy * (-s * k)), math.floor(ty + dx * (-s * k)), z)
                        if Drive.inWay(o, c.v, nil) ~= nil then room = false end
                    end
                    if room then
                        c.shift, c.shiftAt = -s * Drive.SHIFT, now
                        return nil
                    end
                end
                return d, what
            end
            last[s + 2] = sq
        end
        px, py = tx, ty
    end
    if c.shift ~= nil and now ~= nil and now - c.shiftAt > Drive.SHIFT_MS then c.shift = nil end -- (past it: back onto their line)
    return nil
end

function Drive.onTick() HN.tryOnce("drive.tick", Drive.tick) end

local function finish(c, why)
    c.done = true
    local v = c.v
    local gone = v:isRemovedFromWorld()
    if not gone then
        HN.tryOnce("drive.off", function()
            v:setBrakingForce(c.brake)
            v:engineDoShuttingDown()
            if c.lit then v:setHeadlightsOn(false) end
        end)
    end
    for i = #Drive.on, 1, -1 do if Drive.on[i] == c then table.remove(Drive.on, i) end end
    if not anyone() and hooked then
        hooked = false
        Events.OnTick.Remove(Drive.onTick)
    end
    local rec = Store.get(c.id)
    -- (a player took the wheel: ours is a passenger now, and stays or goes as passengers do)
    if why == "taken" and rec ~= nil and rec.ride ~= nil then rec.ride.drv = nil end
    Drive.last = { id = c.id, why = why, x = not gone and v:getX() or nil, y = not gone and v:getY() or nil }
    Drive.count[why] = (Drive.count[why] or 0) + 1
    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " stops driving: " .. why)
    if Drive.over ~= nil then HN.tryOnce("drive.over", Drive.over, c, why) end
end

function Drive.stop(v, why)
    local c = Drive.of(v)
    if c ~= nil then finish(c, why or "stopped") end
end

function Drive.look(now)
    if not anyone() then return end
    for n = #Drive.on, 1, -1 do
        local c = Drive.on[n]
        local v = c.v
        local rec = Store.get(c.id)
        if v:isRemovedFromWorld() then finish(c, "gone")
        elseif rec == nil or rec.ride == nil or Ride.cars[c.id] ~= v then finish(c, "stopped") -- (the driver is out, or dead)
        elseif v:getCharacter(0) ~= nil then finish(c, "taken") -- (somebody of the game's sits at the wheel now: theirs)
        else
            local x, y, kmh = v:getX(), v:getY(), v:getCurrentSpeedKmHour()
            if not v:isPhysicsActive() and not c.standing then v:setPhysicsActive(true) end
            -- at the wires: then the engine runs
            if c.wires ~= nil and now >= c.wires then
                c.wires = nil
                HN.tryOnce("drive.on", ignite, c, true)
                HN.log(Store.fullName(rec) .. " has the car hotwired")
            end
            -- those who are with the driver get in first
            if c.boarding then
                c.boarding = now - c.from < Drive.BOARD_S * 1000 and Drive.awaited(c, rec) or nil
            end
            if Drive.LANES and c.coarse ~= nil then Drive.lanes(c, rec) end
            c.halt = c.wires ~= nil or c.boarding == true or c.planning == true or nil
            -- the tank
            local moved = c.lx ~= nil and math.sqrt(HN.dist2(x, y, c.lx, c.ly)) or 0
            c.lx, c.ly = x, y
            local dry = moved > 0 and HN.tryOnce("drive.burn", Drive.burn, v, moved) == true
            -- a crash: speed gone between two looks, faster than slowing takes it
            if c.kmhWas ~= nil and c.kmhWas - math.abs(kmh) > Drive.CRASH_KMH and not Drive.playerAboard(v) then
                Drive.count.crash = Drive.count.crash + 1
                HN.tryOnce("drive.crash", Ride.crashed, v, (c.kmhWas - math.abs(kmh)) * Drive.CRASH_F)
            end
            c.kmhWas = math.abs(kmh)
            -- (slower where the map says town: streets, corners, people)
            local town = false
            if HN.Roads ~= nil then
                local _, t2 = HN.Roads.kind(x, y)
                town = t2 == true
            end
            c.kmhNow = c.kmh * (town and Drive.TOWN or 1)
            local d, what = Drive.ahead(c, x, y, math.floor(v:getZ()), math.abs(kmh), now)
            c.gap, c.what = d, what
            if d ~= nil and d <= Drive.GAP + 0.5 then
                if c.waitAt == nil then
                    c.waitAt = now
                    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " stops the car: " .. what .. " in the way")
                end
            elseif d == nil then c.waitAt = nil end
            -- stands when it is meant to stand and has all but stopped
            c.standing = c.want ~= nil and c.want < 0.3 and math.abs(kmh) < 1.5
            if c.left ~= nil and c.left <= Drive.THERE and math.abs(kmh) < 1.5 then finish(c, "there")
            elseif dry then finish(c, "dry")
            -- (v0.3.45) the edge of the ground the game has loaded, and no player in the car to load more: HN_Wheels takes it from here
            elseif HN.RT.edgeDist ~= nil and HN.RT.edgeDist(x, y) < Drive.EDGE and not Drive.playerAboard(v) then finish(c, "edge")
            elseif c.waitAt ~= nil and now - c.waitAt > Drive.WAIT_S * 1000 then finish(c, "blocked")
            else
                -- pushing and not moving: against something they did not see
                if c.a ~= nil and c.a > 1.5 and math.abs(kmh) < 1.5 and not c.standing and not c.halt and not c.planning then
                    if c.stuckAt == nil then c.stuckAt = now end
                    if now - c.stuckAt > Drive.STUCK_S * 1000 then finish(c, "stuck") end
                else c.stuckAt = nil end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Taking the wheel, starting, stopping
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- The way over the ground itself, a stretch at a time (HN_Lane)
---------------------------------------------------------------------------
-- c.coarse is the way as it was given (stops far apart, HN_Roads' or a test's); c.ci the next of
-- its stops not yet covered. A stretch of about Drive.PIECE tiles from (x, y) toward those stops is
-- worked out tile by tile, in the background, and put in front of what is left of the given way.

-- Begin working out the next stretch from (x, y). False: there is none (no stop left on loaded ground).
function Drive.piece(c, x, y)
    local p, z = c.coarse, math.floor(c.v:getZ())
    local tx, ty, idx = nil, nil, nil
    local lx, ly, far = x, y, 0
    for i = c.ci, #p / 2 do
        local px, py = p[i * 2 - 1], p[i * 2]
        local l = math.sqrt(HN.dist2(lx, ly, px, py))
        if far + l > Drive.PIECE * 1.3 then
            -- (a long leg: a point on it, and that stop is still to come)
            local k = (Drive.PIECE - far) / l
            if k > 0.05 then tx, ty, idx = lx + (px - lx) * k, ly + (py - ly) * k, i - 1 end
            break
        end
        if getCell():getGridSquare(math.floor(px), math.floor(py), z) == nil then break end
        far, tx, ty, idx, lx, ly = far + l, px, py, i, px, py
        -- (stop by stop: the stops are the way; seen in the game: worked out to the far end in one go, the
        -- car cut straight across an L and never came by the stop in between. Only a stop that is
        -- very near is taken together with the next.)
        if far >= Drive.STOP_NEAR then break end
    end
    if tx == nil or getCell():getGridSquare(math.floor(tx), math.floor(ty), z) == nil then return false end
    c.lane, c.laneTo, c.laneFrom = Lane.plan(c.v, x, y, tx, ty, z), idx, { x, y }
    return true
end

-- A stretch is worked out: it goes in front of what is left of the given way.
local function splice(c, job)
    local new, p = {}, c.path
    if c.fine ~= nil then
        -- (what is left of the stretch they are on, from the leg they are on)
        for i = c.leg, c.fine + 1 do new[#new + 1], new[#new + 2] = p[i * 2 - 1], p[i * 2] end
        for i = 3, #job.path do new[#new + 1] = job.path[i] end
    else
        for i = 1, #job.path do new[i] = job.path[i] end
    end
    c.fine = #new / 2 - 1 -- (the legs that are worked out)
    local tail, lx, ly = 0, new[#new - 1], new[#new]
    for i = c.laneTo + 1, #c.coarse / 2 do
        local px, py = c.coarse[i * 2 - 1], c.coarse[i * 2]
        new[#new + 1], new[#new + 2] = px, py
        tail = tail + math.sqrt(HN.dist2(lx, ly, px, py))
        lx, ly = px, py
    end
    c.path, c.legs, c.leg, c.tail, c.ci = new, #new / 2 - 1, 1, tail, c.laneTo + 1
end

-- Four times a second, from Drive.look: the stretch being worked out, and whether the next is due.
function Drive.lanes(c, rec)
    if c.lane ~= nil then
        if Lane.work(c.lane, Lane.STEP) then
            local job = c.lane
            c.lane = nil
            if job.path ~= nil and #job.path >= 4 then
                splice(c, job)
                HN.dlog((rec ~= nil and Store.fullName(rec) or "somebody") .. " has the next stretch of the way: " .. (#job.path / 2) .. " points over " .. job.n .. " tiles (" .. Lane.seen(job) .. ")")
            else
                c.noLane = true -- (no way for a car that they can find: on by the line they were given, as far as it goes)
                HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " finds no way for the car on the ground (" .. job.n .. " tiles looked at: " .. Lane.seen(job) .. ")")
            end
            c.planning = nil
        end
    elseif not c.noLane and c.fine ~= nil and c.ci <= #c.coarse / 2 and c.left ~= nil and c.left - (c.tail or 0) < Drive.NEXT then
        local n = c.fine + 1
        if not Drive.piece(c, c.path[n * 2 - 1], c.path[n * 2]) then c.noLane = true end
    end
end

-- The engine runs (lit: with its lights, by night).
ignite = function(c)
    local v = c.v
    v:engineDoStartingSuccess()
    v:engineDoRunning()
    v:setPhysicsActive(true)
    if HN.Goals ~= nil and HN.Goals.isNight() then c.lit = true v:setHeadlightsOn(true) end
end

-- So many tiles driven: that much less in the tank. True: it is empty.
function Drive.burn(v, tiles)
    local tank = v:getPartById("GasTank")
    if tank == nil then return true end
    local left = tank:getContainerContentAmount() - tiles * tank:getContainerCapacity() / Drive.TANK_TILES
    if left < 0 then left = 0 end
    tank:setContainerContentAmount(left)
    return left <= 0
end

-- Can they hotwire a car: the game's own rule for a player.
function Drive.canHotwire(rec)
    local Skills = HN.Skills
    if rec.prof ~= nil and string.find(string.lower(tostring(rec.prof)), "burglar", 1, true) ~= nil then return true end
    return Skills ~= nil and (Skills.level(rec, "Electricity") or 0) >= 1 and (Skills.level(rec, "Mechanics") or 0) >= 2
end

-- Will this car go, for them? True and how it is started ("key", "wired", "hotwire"), or false and
-- what is wrong: "wheel" (taken, or none), "wreck", "fuel", "battery", "engine", "key".
function Drive.goes(v, rec)
    if v == nil or v:isRemovedFromWorld() or v:isBurntOrSmashed() then return false, "wreck" end
    if not Drive.can(v) then return false, "wheel" end
    local tank = v:getPartById("GasTank")
    if tank == nil or tank:getContainerContentAmount() <= 0 then return false, "fuel" end
    if v:getBatteryCharge() <= 0 then return false, "battery" end
    if not v:isEngineWorking() then return false, "engine" end
    if v:isHotwired() then return true, "wired" end
    if v:isKeysInIgnition() or v:isKeyIsOnDoor() or SandboxVars ~= nil and SandboxVars.VehicleEasyUse == true then return true, "key" end
    if Drive.hasKey ~= nil and HN.tryOnce("drive.hasKey", Drive.hasKey, rec, v) == true then return true, "key" end
    if Drive.canHotwire(rec) then return true, "hotwire" end
    return false, "key"
end

-- Does a player sit in this car (then the game itself says when it crashes)?
function Drive.playerAboard(v)
    for s = 0, v:getMaxPassengers() - 1 do
        if v:getCharacter(s) ~= nil then return true end
    end
    return false
end

-- Is the driver still waited on by somebody who is with them: near, on foot, and with a seat to get to?
function Drive.awaited(c, rec)
    local l = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    for i = 1, l ~= nil and #l or 0 do
        local o, b = Store.get(l[i]), HN.RT.bodies[l[i]]
        if o ~= nil and b ~= nil and o.ride == nil and o.party ~= nil and o.party.lost == nil and o.party.stay == nil
            and HN.RT.walkState(l[i]).rideNo ~= c.v and HN.dist2(b:getX(), b:getY(), c.v:getX(), c.v:getY()) <= Ride.COME * Ride.COME then return true end
    end
    return false
end

-- Can this car be driven by one of ours now: nobody at the wheel, a seat there, not a wreck.
function Drive.can(v)
    if v == nil or v:isRemovedFromWorld() or v:isBurntOrSmashed() then return false end
    if not v:isSeatInstalled(0) or v:getCharacter(0) ~= nil then return false end
    return Ride.takenBy(v, 0, nil) == nil and Drive.of(v) == nil
end

-- They get in at the wheel (they stand at the driver's door: the caller walked them there) and
-- drive along path = { x, y, x, y, ... } (tiles; the first point is about where the car is).
-- kmh: how fast, or nil for their own pace (Drive.pace: who they are, and why: the trip's reason).
-- Returns the drive, or nil and why not. When the drive is over they get
-- out, once the car stands (HN_Ride).
function Drive.take(body, rec, st, v, path, kmh, why)
    if not Drive.ON then return nil, "off" end
    if not Drive.can(v) or rec.ride ~= nil then return nil, "the wheel is not free" end
    if #path < 4 then return nil, "no way" end
    local ok, how = Drive.goes(v, rec)
    if not ok then return nil, how end -- (they look, and do not get into a car that will not go)
    Ride.board(body, rec, st, v, 0)
    rec.ride.drv = true
    return Drive.start(rec.id, v, path, kmh, how, why)
end

function Drive.start(id, v, path, kmh, how, why)
    local rec = Store.get(id)
    if not Drive.ON or rec == nil or rec.ride == nil or rec.ride.seat ~= 0 or Ride.cars[id] ~= v then return nil, "nobody at the wheel" end
    if Drive.of(v) ~= nil then return nil, "driven already" end
    if #path < 4 then return nil, "no way" end
    if f3 == nil then f3, push, at = Vector3f.new(), Vector3f.new(), Vector3f.new() end
    local pace, hot = Drive.pace(rec, why)
    kmh = kmh or pace
    local c = { v = v, id = id, path = path, legs = #path / 2 - 1, leg = 1, i = 0, kmh = kmh, hot = hot, mass = v:getMass(), brake = v:getBrakingForce(), from = HN.now() }
    if Drive.speed ~= nil then c.kmh = HN.tryOnce("drive.speed", Drive.speed, c, kmh) or kmh end
    if how == "hotwire" then
        -- (at the wires first: the car stands meanwhile, and is hotwired from then on for anybody)
        c.wires = HN.now() + Drive.HOTWIRE_S * 1000
        c.halt = true
        v:setHotwired(true)
    else HN.tryOnce("drive.on", ignite, c) end
    c.boarding = true
    if Drive.LANES then
        -- (the first stretch of the way is worked out before they pull away)
        c.coarse, c.ci = path, 2
        c.planning = Drive.piece(c, v:getX(), v:getY()) or nil
        if c.planning then c.halt = true end
    end
    Drive.on[#Drive.on + 1] = c
    if not hooked then
        hooked = true
        Events.OnTick.Add(Drive.onTick)
    end
    Drive.count.start = Drive.count.start + 1
    HN.log(Store.fullName(rec) .. " drives off (" .. c.legs .. " leg(s), up to " .. HN.round(c.kmh) .. " km/h)")
    return c
end

function Drive.reset()
    for i = #Drive.on, 1, -1 do Drive.on[i] = nil end
    if hooked then
        hooked = false
        Events.OnTick.Remove(Drive.onTick)
    end
end

return Drive
