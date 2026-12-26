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
-- thing, another car, a person), has it arrived, is it stuck (pushing and not moving: then it stops
-- pushing; nothing is ground along a wall).
--
-- The driver is a rider in seat 0 (HN_Ride: rec.ride.drv). Nobody at the game's wheel, so a player
-- who gets in at the wheel takes over: the drive ends, and ours moves over.
--
-- Not here yet: backing up and going round what is in the way (it waits, then gives up); fuel (a
-- push burns none: our own sum, D3); wounds from a crash with no player in the car; more players.
--
-- Hooks: Drive.over(c, why) when a drive ends ("there", "blocked", "stuck", "taken", "gone",
-- "stopped"). Drive.speed(c, kmh) -> kmh: how fast this driver goes (traits, a road's own limit).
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

local Drive = {}
HN.Drive = Drive

Drive.ON = true
Drive.KMH = 25            -- how fast they drive when nothing says slower
Drive.AHEAD = 4.5         -- tiles along the path they steer for
Drive.NOSE = 1.5          -- where the sideways push is put: so far ahead of the car's middle
Drive.STEER, Drive.DAMP = 14, 2.5 -- the sideways push for each radian the nose is off, less this for each radian a second it turns already
Drive.SIDE_MOST = 9       -- m/s2: the sideways push at most
Drive.TURN_SLOW = 2.2     -- how much a turn slows them: the speed is divided by 1 + this x the radians off
Drive.GAS, Drive.HOLD = 1.6, 1.0 -- the push for each m/s short, and for each m/s short a second long
Drive.SLOWS = 4           -- the push against the roll for each m/s too fast
Drive.NEAR_MS, Drive.HOLD_MOST = 1.2, 3 -- ... the second only within this of the speed meant, and never more than this (m/s2)
Drive.PUSH_MOST, Drive.BRAKE_MOST = 5, 6 -- m/s2: speeding up, and slowing, at most
Drive.EASE = 2.2          -- m/s2: how hard they mean to slow for the end of the way and for what is in it
Drive.THERE = 1.6         -- tiles from the end of the path: there
Drive.GAP = 3.6           -- tiles kept between the car's middle and what is in the way
Drive.SEES = 12           -- tiles of the path looked over for what is in the way, at most
Drive.WAIT_S = 25         -- something in the way for so long: they give up
Drive.STUCK_S = 4         -- pushing and not moving for so long: stuck
Drive.over, Drive.speed = nil, nil
Drive.count = { start = 0, there = 0, blocked = 0, stuck = 0, pushes = 0 }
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

local function angle(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end

-- What the driver does this moment: the push along the nose and the push to one side at the nose,
-- both in m/s2. Plain sums, no game calls: x, y where the car is, fx, fy its nose (length 1), v its
-- speed along the nose in m/s, dt the seconds since the last frame.
function Drive.think(c, x, y, fx, fy, v, dt)
    local leg, t = onPath(c, x, y)
    c.leg = leg
    local tx, ty, left = along(c, leg, t, Drive.AHEAD)
    c.left = left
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
    local want = c.kmh / 3.6 / (1 + Drive.TURN_SLOW * math.abs(off))
    local ease = math.sqrt(2 * Drive.EASE * math.max(0, left - 0.4))
    if ease < want then want = ease end
    if c.gap ~= nil then -- (something in the way, so far ahead of the car's middle)
        local g = math.sqrt(2 * Drive.EASE * math.max(0, c.gap - Drive.GAP))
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
function Drive.ahead(c, x, y, z, kmh)
    local leg, t = onPath(c, x, y)
    local cell = getCell()
    local far = math.min(Drive.SEES, 6 + kmh * kmh / 3.6 / 3.6 / (2 * Drive.EASE))
    local last = { nil, nil, nil }
    local px, py = x, y
    for d = 2, far do
        local tx, ty = along(c, leg, t, d)
        local dx, dy = tx - px, ty - py
        local n = math.sqrt(dx * dx + dy * dy)
        if n < 0.3 then break end -- (the end of the path)
        dx, dy = dx / n, dy / n
        for s = -1, 1 do
            local sq = cell:getGridSquare(math.floor(tx - dy * s), math.floor(ty + dx * s), z)
            local what = Drive.inWay(sq, c.v, last[s + 2])
            if what ~= nil then return d, what end
            last[s + 2] = sq
        end
        px, py = tx, ty
    end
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
            local d, what = Drive.ahead(c, x, y, math.floor(v:getZ()), math.abs(kmh))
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
            elseif c.waitAt ~= nil and now - c.waitAt > Drive.WAIT_S * 1000 then finish(c, "blocked")
            else
                -- pushing and not moving: against something they did not see
                if c.a ~= nil and c.a > 1.5 and math.abs(kmh) < 1.5 and not c.standing then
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

-- Can this car be driven by one of ours now: nobody at the wheel, a seat there, not a wreck.
function Drive.can(v)
    if v == nil or v:isRemovedFromWorld() or v:isBurntOrSmashed() then return false end
    if not v:isSeatInstalled(0) or v:getCharacter(0) ~= nil then return false end
    return Ride.takenBy(v, 0, nil) == nil and Drive.of(v) == nil
end

-- They get in at the wheel (they stand at the driver's door: the caller walked them there) and
-- drive along path = { x, y, x, y, ... } (tiles; the first point is about where the car is).
-- kmh: how fast, or nil. Returns the drive, or nil and why not. When the drive is over they get
-- out, once the car stands (HN_Ride).
function Drive.take(body, rec, st, v, path, kmh)
    if not Drive.ON then return nil, "off" end
    if not Drive.can(v) or rec.ride ~= nil then return nil, "the wheel is not free" end
    if #path < 4 then return nil, "no way" end
    Ride.board(body, rec, st, v, 0)
    rec.ride.drv = true
    return Drive.start(rec.id, v, path, kmh)
end

function Drive.start(id, v, path, kmh)
    local rec = Store.get(id)
    if not Drive.ON or rec == nil or rec.ride == nil or rec.ride.seat ~= 0 or Ride.cars[id] ~= v then return nil, "nobody at the wheel" end
    if Drive.of(v) ~= nil then return nil, "driven already" end
    if #path < 4 then return nil, "no way" end
    if f3 == nil then f3, push, at = Vector3f.new(), Vector3f.new(), Vector3f.new() end
    kmh = kmh or Drive.KMH
    local c = { v = v, id = id, path = path, legs = #path / 2 - 1, leg = 1, i = 0, kmh = kmh, mass = v:getMass(), brake = v:getBrakingForce(), from = HN.now() }
    if Drive.speed ~= nil then c.kmh = HN.tryOnce("drive.speed", Drive.speed, c, kmh) or kmh end
    HN.tryOnce("drive.on", function()
        v:engineDoStartingSuccess()
        v:engineDoRunning()
        v:setPhysicsActive(true)
        if HN.Goals ~= nil and HN.Goals.isNight() then c.lit = true v:setHeadlightsOn(true) end
    end)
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
