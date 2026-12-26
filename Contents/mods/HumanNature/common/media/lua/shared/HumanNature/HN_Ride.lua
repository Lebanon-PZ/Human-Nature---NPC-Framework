-- HN_Ride.lua (v0.3.42, driving-plan.md D1): riding along in a car.
--
-- Joe, 2026-12-25: "Also, driving. We need driving." "Try real, and if we can't smooth it out, we
-- fake it." This is the first stage: whoever is with you gets into the car you are in, rides, and
-- gets out again. Nobody takes the wheel yet (D2).
--
-- What the game allows (javap, 42.23; the study is in driving-plan.md section 2):
--  * BaseVehicle.enter / enterRSync put any character in the car's own seat list, and the car then
--    carries and hides them. But a hard crash (BaseVehicle.crash -> damagePlayers ->
--    addRandomDamageFromCrash) reads getBodyDamage() of everybody in that list, and a zombie body
--    has none (IsoGameCharacter.<init> leaves it null for anything that is not a player): the game
--    throws inside its own vehicle update. God mode is the only thing that is skipped there, and it
--    only sticks for a player or in debug mode (Role.hasCapability). So our people are NOT put in
--    the game's seat list. A seat is a number we keep.
--  * IsoGameCharacter.render returns at once when IsoObject.getDoRender() is false (setDoRender is
--    a plain field write). The game draws nobody who sits in a car, the player neither
--    (isSeatedInVehicle and no "showPassenger" in any vanilla car script): a hidden body in the
--    car looks exactly as a seated player does.
--  * IsoGameCharacter.testCollideWithVehicles returns false for a character whose getVehicle() is
--    not nil: a body with the car set as its vehicle is not run over by it. setVehicle is a plain
--    field write. Nothing clears it when a zombie object is used again: Body.release does (below).
--  * Doors: BaseVehicle.getPassengerDoor(seat) -> VehiclePart; VehiclePart.getDoor() -> VehicleDoor
--    (isOpen, setOpen, isLocked, setLocked); BaseVehicle.playPartAnim(part, "Open"|"Close"),
--    playPartSound(part, player or nil, "Open"|"Close") (what the game's own door actions call).
--    Outside the door: getAreaCenter(getPassengerArea(seat)) -> Vector2 (nil without that area).
--  * IsoGridSquare.getMovingObjects() (a list: isEmpty), isBlockedTo(square), isVehicleIntersecting().
--  * Seats: getMaxPassengers(), isSeatInstalled(seat), isSeatOccupied(seat) (a character, or things
--    lying on it), getCharacter(seat), isEnterBlocked(chr, seat), isExitBlocked(seat).
--  * Speed: getCurrentSpeedKmHour() (signed). Gone: isRemovedFromWorld(). Which car: getSqlId().
--  * A crash that hurts a player fires the Lua event OnPlayerGetDamage(player, "CARCRASHDAMAGE",
--    strength). The game's own sum for a wound from it is Ride.crash, below.
--
-- How it goes:
--   Party.follow (the goal "company", once a second) asks Ride.step first. With the one they follow
--   in a car: a seat is picked (Ride.pick), they walk to the spot outside its door, and at the door,
--   with the car standing, Ride.board. From then rec.ride = { seat, car = the car's number in the
--   save } says they ride (saved), Ride.cars[id] is the car (this session), and the body is hidden
--   and belongs to the car. Ride.carry moves the body along. Ride.watch looks once a second whether
--   to get out (Ride.alight): the one they follow is out, they are with nobody any more, the car is
--   gone, or their seat was taken and no other is free. Only from a car that stands.
--   While they ride their thinking on foot rests: Chase.holdHook (no fleeing, no noise of steps,
--   no zombie notices them), no goals (HN_Runtime jobGoals), and no walk is taken (Walk.go).
--   A body the game takes away while they ride: they ride on without one (their place follows the
--   car), and the next body built is hidden in the car at once (Ride.resume, from RT.buildBody).
--   The same after a save and a load. Ride.BODY = false is the fake: no body at all while riding.
--
-- Hooks: Ride.would(rec, st, car) -> false: they will not get in. Ride.hurtMore(rec, d) -> the
-- strength of a crash wound for them. Ride.changed(rec, what): "in", "out", "noroom", "crash".
-- All numbers are Joe's to change.
--
-- Call rate: Ride.step once a second for somebody whose companion is in a car: about ten reads of
-- the car, a walk order only when the door has moved a tile. Ride.carry four times a second (with
-- the talk step): one empty-table look with nobody riding; for each rider two reads of the car and
-- at most five calls to move the body, only when the car has moved. Ride.watch once a second: one
-- empty-table look, or for each rider a handful of reads. A crash: on the game's event only.
-- Nothing every frame: a body nobody sees does not need to be in the right place every frame.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Goals = require "HumanNature/HN_Goals"
local Chase = require "HumanNature/HN_Chase"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"

local Ride = {}
HN.Ride = Ride

Ride.ON = true
Ride.BODY = true        -- the body stays, hidden in the car. false: no body while they ride (the fake)
Ride.SLOW = 2           -- km/h: under this the car stands, for getting in and out (the game's own "stopped" is 0.8)
Ride.DOOR = 1.8         -- tiles from the middle of the tile outside the door: at the door (a walk of a goal ends 1.6 from it)
Ride.CLAIM_MS = 3000    -- a seat somebody is walking to is theirs for this long after their last look
Ride.COME = 30          -- tiles: further off than this they do not make for the car
Ride.JOG = 5            -- further from the door than this they hurry: you are waiting
Ride.MOVED = 0.3        -- tiles the car has moved before the body is moved along
Ride.SHUT_S = 0.7       -- the door stays open this long
Ride.TRIES = 3          -- walks to a door that came to nothing: that door is no way in for them
Ride.FOUND = 12         -- after a load: the car of the save, within so many tiles of where they are, is theirs again
Ride.would, Ride.hurtMore, Ride.changed = nil, nil, nil
Ride.last = nil         -- the last thing that happened, for tests: { id, what, seat, at }
Ride.count = { ["in"] = 0, out = 0, noroom = 0, crash = 0, moved = 0 }

Ride.on = {}            -- id -> true: they ride (with or without a body)
Ride.cars = {}          -- id -> the car, this session
Ride.hidden = {}        -- body -> id: a body in a car, not drawn
Ride.to = {}            -- id -> { v, seat, x, y, z, tries, bad = { [seat] = true } }: on their way to a door

-- Does anybody ride? (Kahlua has no next(): one step into pairs.)
local function anyone()
    for _ in pairs(Ride.on) do return true end
    return false
end

local function did(rec, what, seat)
    Ride.last = { id = rec.id, what = what, seat = seat, at = HN.now() }
    Ride.count[what] = (Ride.count[what] or 0) + 1
    if Ride.changed ~= nil then HN.tryOnce("ride.changed", Ride.changed, rec, what) end
end

---------------------------------------------------------------------------
-- The car
---------------------------------------------------------------------------

-- The car somebody who is followed sits in: a player's, or a survivor's who rides. Or nil.
function Ride.carOf(front, fr)
    if fr ~= nil then return fr.ride ~= nil and Ride.cars[fr.id] or nil end
    if front == nil then return nil end
    return front:getVehicle()
end

function Ride.stands(v) return math.abs(v:getCurrentSpeedKmHour()) <= Ride.SLOW end

-- Is this seat somebody's of ours, riding or on their way (other than `but`)?
function Ride.takenBy(v, seat, but)
    for id in pairs(Ride.on) do
        local r = Store.get(id)
        if id ~= but and r ~= nil and r.ride ~= nil and r.ride.seat == seat and Ride.cars[id] == v then return id end
    end
    local now = HN.now()
    for id, t in pairs(Ride.to) do
        if id ~= but and t.v == v and t.seat == seat and now - t.at <= Ride.CLAIM_MS then return id end
    end
    return nil
end

-- Can this seat be sat in: fitted, nobody and nothing on it, not the wheel (the wheel is taken by
-- HN_Drive.take, for somebody who drives).
function Ride.seatFree(v, seat, but)
    if seat < 1 or seat >= v:getMaxPassengers() then return false end
    if not v:isSeatInstalled(seat) or v:isSeatOccupied(seat) then return false end
    return Ride.takenBy(v, seat, but) == nil
end

-- The spot outside a seat's door: x, y, or nil when the car has no such place.
function Ride.doorSpot(v, seat)
    local area = v:getPassengerArea(seat)
    if area == nil then return nil end
    local c = v:getAreaCenter(area)
    if c == nil then return nil end
    return c:getX(), c:getY()
end

local function blocked(v, body, seat) return v:isEnterBlocked(body, seat) end

-- A seat for them: the free one whose door is nearest. Returns seat, x, y or nil.
-- body: nil for somebody without one (then the first free seat). bad: seats whose door they could not reach.
function Ride.pick(v, id, body, bad)
    local best, bx, by, bd = nil, nil, nil, nil
    for seat = 1, v:getMaxPassengers() - 1 do
        if (bad == nil or not bad[seat]) and Ride.seatFree(v, seat, id) then
            local x, y = Ride.doorSpot(v, seat)
            if body == nil then return seat, x, y end
            if x ~= nil and HN.tryOnce("ride.blocked", blocked, v, body, seat) ~= true then
                local d = HN.dist2(body:getX(), body:getY(), x, y)
                if bd == nil or d < bd then best, bx, by, bd = seat, x, y, d end
            end
        end
    end
    return best, bx, by
end

-- The door of a seat opens, and shuts again after a moment. A locked one is unlocked from inside.
local function door(v, seat)
    local part = v:getPassengerDoor(seat)
    if part == nil then return end
    local d = part:getDoor()
    if d == nil then return end
    if d:isLocked() then d:setLocked(false) end
    v:playPartAnim(part, "Open")
    v:playPartSound(part, nil, "Open")
    d:setOpen(true)
    HN.RT.after(Ride.SHUT_S, function()
        if v:isRemovedFromWorld() then return end
        v:playPartAnim(part, "Close")
        v:playPartSound(part, nil, "Close")
        d:setOpen(false)
    end)
end

---------------------------------------------------------------------------
-- The body in the car
---------------------------------------------------------------------------

local function put(body, x, y, z)
    body:setX(x) body:setY(y)
    body:setLastX(x) body:setLastY(y)
    if z ~= nil and math.floor(body:getZ()) ~= math.floor(z) then body:setZ(z) end
end

-- Hidden, and the car's: not drawn, not run over by it.
function Ride.hide(body, id, v)
    Ride.hidden[body] = id
    body:setDoRender(false)
    body:setVehicle(v)
    put(body, v:getX(), v:getY(), v:getZ())
end

-- A body is itself again (also for one the game takes back: Body.release, below).
function Ride.show(body)
    Ride.hidden[body] = nil
    body:setDoRender(true)
    body:setVehicle(nil)
end

-- Every body let go of is drawn again and belongs to no car, whoever gets it next.
local release = Body.release
Body.release = function(body)
    if Ride.hidden[body] ~= nil then HN.tryOnce("ride.show", Ride.show, body) end
    release(body)
end

-- Thinking on foot rests while they sit in a car.
local holds = Chase.holdHook
Chase.holdHook = function(body)
    if Ride.hidden[body] ~= nil then return true end
    return holds ~= nil and holds(body) == true
end
-- Nobody walks anywhere from inside a car (HN_Walk asks).
Walk.rideHook = function(rec) return rec.ride ~= nil end

---------------------------------------------------------------------------
-- Getting in
---------------------------------------------------------------------------

function Ride.board(body, rec, st, v, seat)
    local id = rec.id
    Ride.to[id] = nil
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    if st.goal ~= nil then st.goal.keep = nil end
    HN.tryOnce("ride.door", door, v, seat)
    rec.ride = { seat = seat, car = v:getSqlId() }
    Ride.on[id], Ride.cars[id] = true, v
    if Ride.BODY then
        Ride.hide(body, id, v)
    else
        HN.RT.parkBody(id, rec)
        Store.setPos(rec, v:getX(), v:getY(), v:getZ())
    end
    did(rec, "in", seat)
    HN.log(Store.fullName(rec) .. " gets into the car (seat " .. seat .. ")")
end

-- With the goal "company", once a second, before anything else of following. True: the car has
-- them (on their way to it, or at its door), and with it the words when they are in and the goal is
-- over; false: nothing to do with a car, follow as ever.
function Ride.step(body, rec, st, g, front, fr, now)
    local id = rec.id
    if not Ride.ON or rec.ride ~= nil then return rec.ride ~= nil end
    local v = Ride.carOf(front, fr)
    local t = Ride.to[id]
    if v == nil or v:isRemovedFromWorld() then
        Ride.to[id] = nil
        st.rideNo = nil
        return false
    end
    if st.rideNo == v then return false end -- (no room in this one: said, and settled)
    if Ride.would ~= nil and HN.tryOnce("ride.would", Ride.would, rec, st, v) == false then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local vz = math.floor(v:getZ())
    if z ~= vz or HN.dist2(x, y, v:getX(), v:getY()) > Ride.COME * Ride.COME then
        Ride.to[id] = nil
        return false
    end
    if t == nil or t.v ~= v then
        t = { v = v, tries = 0, bad = {} }
        Ride.to[id] = t
    end
    t.at = now
    -- their seat, kept while it is free; another when it is not
    if t.seat == nil or not Ride.seatFree(v, t.seat, id) then
        t.seat = nil
        local seat = Ride.pick(v, id, body, t.bad)
        if seat == nil then
            Ride.to[id] = nil
            st.rideNo = v
            Talk.say(id, body, Talk.wording("noroom", Talk.manner(rec, st)))
            did(rec, "noroom")
            HN.log(Store.fullName(rec) .. " finds no seat in the car")
            return false
        end
        t.seat, t.tries, t.gx = seat, 0, nil
    end
    local dx, dy = Ride.doorSpot(v, t.seat)
    local tx, ty = dx ~= nil and math.floor(dx) or nil, dx ~= nil and math.floor(dy) or nil
    if dx == nil or not Body.isStandable(getCell():getGridSquare(tx, ty, vz)) then -- (no ground outside that door)
        t.bad[t.seat], t.seat = true, nil
        return true
    end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    local stands = Ride.stands(v)
    -- at the door: on the tile outside it or the one next to that, and no wall between
    local ds, bs = getCell():getGridSquare(tx, ty, vz), body:getCurrentSquare()
    local beside = bs ~= nil and math.abs(bs:getX() - tx) <= 1 and math.abs(bs:getY() - ty) <= 1 and (bs:getX() == tx and bs:getY() == ty or not bs:isBlockedTo(ds))
    if d <= Ride.DOOR and beside then
        if not stands then return true end -- (nobody gets into a car that rolls)
        Ride.board(body, rec, st, v, t.seat)
        return true, "gets into the car"
    end
    if not stands then -- (it drives off without them: after it on foot, as ever)
        Ride.to[id] = nil
        return false
    end
    if d <= Goals.ARRIVE + 0.3 then
        -- (too near for a walk to begin, and not at the door: round a corner, or a wall between. The
        -- last step, to the very square.)
        g.keep = nil
        if t.stepAt == nil or now - t.stepAt >= 2500 then
            t.stepAt, t.tries = now, t.tries + 1
            if t.tries > Ride.TRIES then t.bad[t.seat], t.seat = true, nil
            else HN.Way.stepTo(body, rec, ds) end
        end
        return true
    end
    g.keep = nil
    Party.setPace(body, st, g, d > Ride.JOG and 1 or 0)
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    if t.gx ~= tx or t.gy ~= ty then
        t.gx, t.gy, t.goAt = tx, ty, now
        Goals.go(body, rec, st, g, tx, ty, vz)
    elseif ended and now - t.goAt >= 2500 then
        -- (that walk came to nothing: again, and after Ride.TRIES another door)
        t.tries = t.tries + 1
        if t.tries >= Ride.TRIES then
            t.bad[t.seat], t.seat = true, nil
        else
            t.goAt = now
            Goals.go(body, rec, st, g, tx, ty, vz)
        end
    end
    return true
end

-- Does the car want them: the goal "company" keeps its score while they have a seat to get to.
function Ride.calls(rec, st, front, fr)
    if not Ride.ON or rec.ride ~= nil then return false end
    local v = Ride.carOf(front, fr)
    return v ~= nil and st.rideNo ~= v
end

---------------------------------------------------------------------------
-- Getting out
---------------------------------------------------------------------------

local function ground(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and not sq:isVehicleIntersecting() and sq:getMovingObjects():isEmpty()
end

-- Where they stand when they are out: outside their door, or another door of the car, or the
-- nearest ground that is free, with nobody on it, and not under a car. x, y (tile centres), or nil.
function Ride.outSpot(v, seat, cx, cy, z)
    if v ~= nil then -- (their own door; then across the car and out by another)
        for k = 0, v:getMaxPassengers() - 1 do
            local s = k == 0 and seat or k == seat and 0 or k
            if v:isExitBlocked(s) ~= true then
                local x, y = Ride.doorSpot(v, s)
                if x ~= nil and ground(math.floor(x), math.floor(y), z) then return math.floor(x) + 0.5, math.floor(y) + 0.5 end
            end
        end
    end
    cx, cy = math.floor(cx), math.floor(cy)
    for r = 1, 6 do
        local bx, by, bd = nil, nil, nil
        for ox = -r, r do
            for oy = -r, r do
                if (math.abs(ox) == r or math.abs(oy) == r) and ground(cx + ox, cy + oy, z) then
                    local d = ox * ox + oy * oy
                    if bd == nil or d < bd then bx, by, bd = cx + ox + 0.5, cy + oy + 0.5, d end
                end
            end
        end
        if bx ~= nil then return bx, by end
    end
    return nil
end

-- Out of the car. why: for the console. Returns false when there is nowhere to stand yet.
function Ride.alight(id, why)
    local rec = Store.get(id)
    if rec == nil or rec.ride == nil then
        Ride.on[id], Ride.cars[id] = nil, nil
        return true
    end
    local v, seat = Ride.cars[id], rec.ride.seat
    local gone = v == nil or v:isRemovedFromWorld()
    local body = HN.RT.bodies[id]
    local cx, cy, cz = rec.x + 0.5, rec.y + 0.5, rec.z
    if not gone then cx, cy, cz = v:getX(), v:getY(), math.floor(v:getZ()) end
    local x, y = Ride.outSpot(not gone and v or nil, seat, cx, cy, cz)
    if x == nil then return false end
    if not gone then HN.tryOnce("ride.door", door, v, seat) end
    rec.ride = nil
    Ride.on[id], Ride.cars[id] = nil, nil
    if body ~= nil then
        Ride.show(body)
        put(body, x, y, cz)
    end
    Store.setPos(rec, x, y, cz)
    if body ~= nil then HN.tryOnce("left.out", HN.Left.out, HN.RT.outfitKey(rec.outfitId), x, y) end -- (a car goes further than HN_Left looks for them)
    Goals.news(id)
    did(rec, "out", seat)
    HN.log(Store.fullName(rec) .. " gets out of the car: " .. why)
    return true
end

---------------------------------------------------------------------------
-- While they ride
---------------------------------------------------------------------------

-- Four times a second: the bodies come along with their cars.
function Ride.carry()
    if not anyone() then return end
    for id in pairs(Ride.on) do
        local v, body = Ride.cars[id], HN.RT.bodies[id]
        if v ~= nil and body ~= nil and Ride.hidden[body] ~= nil then
            local x, y = v:getX(), v:getY()
            if HN.dist2(x, y, body:getX(), body:getY()) > Ride.MOVED * Ride.MOVED then
                put(body, x, y, v:getZ())
                Ride.count.moved = Ride.count.moved + 1
            end
        end
    end
end

-- Once a second: is it time to get out?
function Ride.watch(now)
    if not anyone() then return end
    Ride.from = Ride.from or now
    local out = nil
    for id in pairs(Ride.on) do
        local rec = Store.get(id)
        local v = Ride.cars[id]
        local why = nil
        if rec == nil or rec.ride == nil then why = "gone"
        elseif v == nil then
            -- (after a load: the car is found when their body is built, Ride.resume. No body in sight of
            -- anybody: the car you sit in, if it is that one; else, a moment after the start, they are out.)
            local p = getSpecificPlayer(0)
            local c = p ~= nil and p:getVehicle() or nil
            if c ~= nil and c:getSqlId() == rec.ride.car then
                Ride.cars[id] = c
                Store.setPos(rec, c:getX(), c:getY(), c:getZ())
            elseif p ~= nil and HN.RT.bodies[id] == nil and now - Ride.from > 10000 then
                rec.ride, Ride.on[id] = nil, nil
            end
        elseif v:isRemovedFromWorld() then why = "the car is gone"
        elseif rec.ride.drv then
            -- (v0.3.43: at the wheel, HN_Drive: out when the drive is over)
            if HN.RT.bodies[id] == nil then Store.setPos(rec, v:getX(), v:getY(), v:getZ()) end
            if HN.Drive == nil or HN.Drive.driving(id) == nil then why = "the drive is over" end
            if why ~= nil and not Ride.stands(v) then why = nil end
        else
            local seat = rec.ride.seat
            if HN.RT.bodies[id] == nil then Store.setPos(rec, v:getX(), v:getY(), v:getZ()) end
            -- somebody else sits in their seat now (you moved over), or something was put on it
            if v:getCharacter(seat) ~= nil or v:isSeatOccupied(seat) then
                local other = Ride.pick(v, id, nil, nil)
                if other ~= nil then
                    rec.ride.seat = other
                    HN.log(Store.fullName(rec) .. " moves over to seat " .. other)
                else why = "no seat left for them" end
            end
            local p = rec.party
            if why == nil then
                if p == nil then why = "they are with nobody now"
                else
                    local front, fr = Party.front(p.w)
                    if Ride.carOf(front, fr) ~= v then why = "the one they are with is out" end
                end
            end
            if why ~= nil and not Ride.stands(v) then why = nil end -- (not from a car that rolls)
        end
        if why ~= nil then
            out = out or {}
            out[#out + 1] = { id, why }
        end
    end
    for i = 1, out ~= nil and #out or 0 do HN.tryOnce("ride.alight", Ride.alight, out[i][1], out[i][2]) end
end

-- A body has been built for somebody who rides (after a save, a load, or the game took the old
-- one): into the car with it at once, before it is ever drawn. The car is the one of the save,
-- if it stands near where they are. No such car: they are simply out.
function Ride.resume(rec, body)
    if rec.ride == nil then return end
    local id = rec.id
    Ride.on[id] = true
    local v = Ride.cars[id]
    if v ~= nil and v:isRemovedFromWorld() then v = nil end
    if v == nil then
        -- (their place is the body's, which may be a quarter second of driving behind the car)
        local it = getCell():getVehicles():iterator()
        while it:hasNext() do
            local c = it["next"](it) -- (the iterator's own; written so, because the desk check for Kahlua's missing next() reads every "next(")
            if c:getSqlId() == rec.ride.car and HN.dist2(c:getX(), c:getY(), rec.x + 0.5, rec.y + 0.5) <= Ride.FOUND * Ride.FOUND then v = c break end
        end
    end
    if v == nil or not Ride.BODY then
        rec.ride = nil
        Ride.on[id], Ride.cars[id] = nil, nil
        HN.log(Store.fullName(rec) .. " is out of the car: it is not where they are")
        return
    end
    Ride.cars[id] = v
    Ride.hide(body, id, v)
end

-- Asked for everybody without a body when one would be built (HN_Runtime, once a second): true for
-- somebody who rides without one (the fake). It is also how a rider out of a save is known again
-- without a walk over everybody of its own.
function Ride.noBody(rec)
    if rec.ride == nil then return false end
    Ride.on[rec.id] = true
    return not Ride.BODY
end

---------------------------------------------------------------------------
-- A crash
---------------------------------------------------------------------------

-- What a crash of this strength does to somebody in the car: the game's own sum for a player
-- (BaseVehicle.addRandomDamageFromCrash, 42.23). One hit, one or two over 40, two or three over 70;
-- each on any part, as hard as the crash (15 less at the least, never under 5), by the world's
-- injury setting and the car's own protection, x 0.9. Over 40 one in twelve is a deep wound; over
-- 30 one in twelve is a scratch from the glass, and one in five of those is deep. (The game also
-- breaks a bone, one in ten over 50: we have no broken bones yet.) r: the dice, for tests.
-- Returns how many parts were hit.
function Ride.crash(rec, f, protect, r)
    r = r or ZombRand
    local n = 1
    if f > 40 then n = 1 + r(2) end
    if f > 70 then n = 2 + r(2) end
    local now = Health.now()
    for _ = 1, n do
        local i = Health.hitPart(r)
        local d = math.max(f - 15 + 15 * r(10000) / 10000, 5) * Health.severity() * (protect or 1) * 0.9
        if Ride.hurtMore ~= nil then d = HN.tryOnce("ride.hurtMore", Ride.hurtMore, rec, d) or d end
        Health.setPartHealth(rec, i, Health.partHealth(rec, i) - d)
        if f > 40 and r(12) == 0 then Health.wound(rec, i, "dw", now, r, "a car crash") end
        if f > 30 and r(12) == 0 then
            Health.wound(rec, i, r(5) == 0 and "dw" or "sc", now, r, "glass in a car crash")
        end
    end
    did(rec, "crash")
    return n
end

-- The game hurts a player in a crash: everybody of ours in that car is in the same crash.
local crashAt, crashCar = nil, nil
function Ride.onCrash(player, kind, f)
    if kind ~= "CARCRASHDAMAGE" or player == nil or not anyone() then return end
    local v = player:getVehicle()
    if v == nil then return end
    local now = HN.now()
    if crashCar == v and crashAt ~= nil and now - crashAt < 500 then return end -- (once a crash, however many players sit in it)
    crashAt, crashCar = now, v
    Ride.crashed(v, f)
end
-- Everybody of ours in this car is in a crash of this strength. (Also from HN_Drive, when no
-- player is aboard and the game says nothing.) Not with the world's crash damage switched off.
function Ride.crashed(v, f)
    if SandboxVars ~= nil and SandboxVars.PlayerDamageFromCrash == false then return end
    local protect = v:getScript():getPlayerDamageProtection()
    local ids = {} -- (first who, then the hurt: somebody may die of it, and is taken off the list they are read from)
    for id in pairs(Ride.on) do
        if Ride.cars[id] == v then ids[#ids + 1] = id end
    end
    for i = 1, #ids do
        local rec = Store.get(ids[i])
        if rec ~= nil then
            local name = Store.fullName(rec)
            local n = Ride.crash(rec, f, protect)
            HN.log(name .. " is hurt in the crash (" .. n .. " place(s), strength " .. HN.round(f) .. ")")
        end
    end
end
if Events ~= nil and Events.OnPlayerGetDamage ~= nil then
    Events.OnPlayerGetDamage.Add(function(player, kind, f) HN.tryOnce("ride.crash", Ride.onCrash, player, kind, f) end)
end

---------------------------------------------------------------------------

-- Somebody is gone from the world.
local remove = Store.remove
Store.remove = function(id)
    Ride.on[id], Ride.cars[id], Ride.to[id] = nil, nil, nil
    remove(id)
end

function Ride.describe(rec)
    if rec.ride == nil then return nil end
    return "Rides in a car (seat " .. rec.ride.seat .. ")"
end

function Ride.reset()
    for k in pairs(Ride.on) do Ride.on[k] = nil end
    for k in pairs(Ride.cars) do Ride.cars[k] = nil end
    for k in pairs(Ride.hidden) do Ride.hidden[k] = nil end
    for k in pairs(Ride.to) do Ride.to[k] = nil end
end

return Ride
