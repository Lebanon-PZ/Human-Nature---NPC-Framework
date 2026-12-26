-- HN_Wheels.lua (v0.3.45, driving-plan.md D3): a trip by car, and whether to take the car at all.
--
-- Joe, 2026-12-25: "Cars are also risky. Groups weigh when they drive them based on need and
-- wealth."
--
-- On paper (somebody far away with a car: rec.car, written down by HN_Car). One rule: whoever has a
-- car on paper has it parked where they are. A trip (HN_Travel) then covers Wheels.RATIO times the
-- ground an hour that walking does (what they drive over what they walk), does not tire the legs,
-- and empties the tank by the same sum as real driving (HN_Drive.TANK_TILES). Dry on the way: the
-- car is left where it stands (HN_Car.leave: it is there for whoever comes by), and they walk on.
--
-- Drive or walk (Wheels.weigh, one sum; Wheels.would asks it with their own line, HN_Grey):
--   for      how far it is; how much they carry; how hurt and how tired they are; how many go; a
--            trip that cannot wait (getting away)
--   against  the fuel they would be left without: under Wheels.KEEP of a tank after the trip it
--            counts, more the less is left, and a tank that cannot make the trip counts most (a
--            poor group keeps its last tank for a day it is needed; one that is getting away does
--            not); the dead along the way (the engine draws them); a cautious nature
-- Nothing in it is a fixed yes or no.
--
-- Hooks: Wheels.more(rec, o) -> points. All numbers are Joe's to change.
--
-- Call rate: Wheels.paper once a game hour for somebody on the road with a car (a few sums), and
-- once a game second while their way is near you. Wheels.weigh when a trip begins. Nothing else.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Grey = require "HumanNature/HN_Grey"
local Car = require "HumanNature/HN_Car"
require "HumanNature/HN_Drive"

local Wheels = {}
HN.Wheels = Wheels

-- OFF as it ships (2026-12-25): with it off nobody takes a car for a trip of their own and no trip
-- on paper is made by car; riding along in a player's car (HN_Ride) and the driving itself
-- (HN_Drive, the tests) are untouched. It stays off until the whole round has passed in the game:
-- out over the edge of the loaded ground worked there; coming back in driving, and keeping to a
-- real road at speed, have not been seen to work yet (driving-plan.md, "Where it stands").
Wheels.ON = false
Wheels.RATIO = 5          -- a car on paper: so many times the ground an hour that walking covers
Wheels.LINE, Wheels.GREY = 20, 8 -- the sum over this: they drive; give or take, by the person and the day
Wheels.KEEP = 0.35        -- of a tank: less than this left after the trip, and the fuel counts against going by car
Wheels.FAR = 0.06         -- for each tile of the way ...
Wheels.FAR_MOST = 700     -- ... up to so many
Wheels.LOAD = 20          -- carrying all they can
Wheels.HURT = 0.35        -- for each point of health lost
Wheels.TIRED = 7          -- for each step of tiredness
Wheels.FOLK = 6           -- for each one who goes along
Wheels.FLEE = 30          -- getting away
Wheels.FUEL = 45          -- against: left with nothing in the tank; less by how much is left under Wheels.KEEP
Wheels.SHORT = 1.6        -- ... times this when the tank cannot make the trip at all
Wheels.FLEE_FUEL = 0.3    -- ... and only this much of it when they are getting away
Wheels.DEAD = 25          -- against: the dead as thick as can be along the way
Wheels.CAUTION = 0.3      -- against: for each point of caution over 50
Wheels.more = nil
Wheels.count = { drove = 0, dry = 0 }

-- The tank of a car that is written down: what is in it, and what it holds.
function Wheels.tank(d)
    for i = 1, #d.parts do
        local e = d.parts[i]
        if e.id == "GasTank" then return e.a or 0, e.cap or 40, e end
    end
    return 0, 40, nil
end

-- A stretch of somebody's trip on paper: `tiles` is what they would walk. Returns what they cover,
-- and true when they drove it.
function Wheels.paper(rec, tiles)
    local d = rec.car
    if not Wheels.ON or d == nil or tiles <= 0 then return tiles, false end
    local fuel, cap, e = Wheels.tank(d)
    local Drive = HN.Drive
    local per = cap / (Drive ~= nil and Drive.TANK_TILES or 3000)
    if e == nil or fuel <= 0 then
        -- dry: the car stays where it stands, for whoever comes by
        Car.leave(d, rec.x, rec.y, rec.z or 0)
        rec.car = nil
        Wheels.count.dry = Wheels.count.dry + 1
        HN.log(Store.fullName(rec) .. " (far away) leaves the car at " .. rec.x .. "," .. rec.y .. ": the tank is dry")
        return tiles, false
    end
    local go = math.min(tiles * Wheels.RATIO, fuel / per)
    e.a = math.max(0, fuel - go * per)
    Wheels.count.drove = Wheels.count.drove + 1
    return go, true
end

-- The sum: o = { tiles = how far, why = the trip's reason, frac = how full the tank is (0 to 1),
-- need = how much of a tank the trip takes, folk = how many go along, dead = how thick the dead
-- are on the way (0 to 1) }. Returns the sum, and its parts { far, load, hurt, tired, folk, flee,
-- fuel, dead, caution }.
function Wheels.weigh(rec, o)
    local p = {}
    p.far = math.min(o.tiles or 0, Wheels.FAR_MOST) * Wheels.FAR
    local lim = Carry.limit(rec)
    p.load = (lim > 0 and math.min(1, Carry.load(rec) / lim) or 0) * Wheels.LOAD
    p.hurt = (100 - Health.overall(rec)) * Wheels.HURT
    p.tired = Needs.level(rec, "fatigue") * Wheels.TIRED
    p.folk = (o.folk or 0) * Wheels.FOLK
    p.flee = o.why == "danger" and Wheels.FLEE or 0
    local left = (o.frac or 0) - (o.need or 0)
    p.fuel = 0
    if left < 0 then p.fuel = Wheels.FUEL * Wheels.SHORT
    elseif left < Wheels.KEEP then p.fuel = Wheels.FUEL * (1 - left / Wheels.KEEP) end
    if o.why == "danger" then p.fuel = p.fuel * Wheels.FLEE_FUEL end
    p.dead = (o.dead or 0) * Wheels.DEAD
    p.caution = math.max(0, Traits.personality(rec, "caution") - 50) * Wheels.CAUTION
    local v = p.far + p.load + p.hurt + p.tired + p.folk + p.flee - p.fuel - p.dead - p.caution
    if Wheels.more ~= nil then v = v + (HN.tryOnce("wheels.more", Wheels.more, rec, o) or 0) end
    return v, p
end

-- Do they take the car for this trip?
function Wheels.would(rec, st, o, now)
    if not Wheels.ON then return false end
    local v = Wheels.weigh(rec, o)
    return Grey.over(rec, st, "wheels.take", v - Wheels.LINE, Wheels.GREY, now or HN.now())
end

---------------------------------------------------------------------------
-- With a body: their car is a real one
---------------------------------------------------------------------------
-- One rule: whoever has a car on paper (rec.car) has it parked where they are. With a body near
-- you their car is a real car in the world, and rec.carId is its number.
--   * They lose their body out at the edge (HN_Runtime, by distance, not by a save): the car that
--     stands near them goes on paper with them (Wheels.parked), unless a player could see it go.
--   * They get a body (Wheels.built): the car is set down where it stood, or beside them. On a
--     trip they are at its wheel at once, those who are with them in its seats, and they come
--     driving down the road.
--   * On a trip with a body (Wheels.travel, asked by HN_Travel's goal once a second): to their
--     car's door, in, and the rest of the way is driven (HN_Drive). With no car of their own: one
--     they can see within Wheels.SEES tiles, that will go for them, that is nobody's (not a
--     player's: a car a player has sat in is marked; not another survivor's), and that is worth
--     taking for this trip (Wheels.would).
--   * The drive ends (Wheels.over): there: the trip is over (HN_Travel.there). At the edge of
--     the loaded ground: car and people go on, on paper (Wheels.offEdge). Dry: they leave it.
--
-- Game calls (javap, 42.23): BaseVehicle.getSqlId, getModData, getX, getY, getZ; IsoCell.getVehicles
-- (a set: iterator, hasNext, and the iterator's own next); the event OnEnterVehicle(player).
--
-- Call rate: Wheels.travel once a second for somebody on a trip with a body; a look round for a
-- car every Wheels.LOOK_MS of those (one pass over the cars of the loaded ground). Wheels.parked and
-- Wheels.built when a body goes or comes. Wheels.over when a drive ends.

Wheels.OWN = 40           -- tiles: their own car within this is at hand
Wheels.SEES = 25          -- tiles: a car within this they see
Wheels.LOOK_MS = 5000
Wheels.claimed = {}       -- a car's number -> who means to take it (this session)

local function each(fn) -- every car on loaded ground: fn(v) -> true to stop
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        if fn(it["next"](it)) == true then return end
    end
end

-- Their own car, when it stands within Wheels.OWN of (x, y): the car, or nil.
function Wheels.own(rec, x, y)
    if rec.carId == nil then return nil end
    local found = nil
    each(function(v)
        if v:getSqlId() == rec.carId and HN.dist2(v:getX(), v:getY(), x, y) <= Wheels.OWN * Wheels.OWN then found = v return true end
    end)
    return found
end

-- The rest of their trip as a way to drive from (x, y), and how long it is.
function Wheels.way(rec, x, y)
    local tv, p, len = rec.tv, { x, y }, 0
    local lx, ly = x, y
    for i = tv.i, #tv.path / 2 do
        local tx, ty = tv.path[i * 2 - 1] + 0.5, tv.path[i * 2] + 0.5
        p[#p + 1], p[#p + 2] = tx, ty
        len = len + math.sqrt(HN.dist2(lx, ly, tx, ty))
        lx, ly = tx, ty
    end
    return p, len
end

-- The stops of their trip that lie behind them now are made (as HN_Travel's own walk does it).
function Wheels.passed(rec, x, y)
    local tv = rec.tv
    if tv == nil or tv.path == nil then return end
    local path = tv.path
    while path[tv.i * 2] ~= nil do
        local sx, sy, nx, ny = path[tv.i * 2 - 1], path[tv.i * 2], path[tv.i * 2 + 1], path[tv.i * 2 + 2]
        if HN.dist2(x, y, sx, sy) <= 36 or (nx ~= nil and HN.dist2(x, y, nx, ny) < HN.dist2(sx, sy, nx, ny)) then tv.i = tv.i + 1 else break end
    end
end

-- A car they can see that is worth taking for this trip: the car, or nil.
function Wheels.find(body, rec, st, now)
    local Drive, Ride = HN.Drive, HN.Ride
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local _, len = Wheels.way(rec, x, y)
    local folk = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    local dead = HN.Roads ~= nil and HN.tryOnce("wheels.dead", HN.Roads.dead, rec.tv.x, rec.tv.y) or 0
    local best = nil
    each(function(v)
        if math.floor(v:getZ()) == z and HN.dist2(v:getX(), v:getY(), x, y) <= Wheels.SEES * Wheels.SEES
            and v:getModData().hnYours ~= true and (Wheels.claimed[v:getSqlId()] == nil or Wheels.claimed[v:getSqlId()] == rec.id)
            and Drive.goes(v, rec) == true then
            local tank = v:getPartById("GasTank")
            local frac = tank:getContainerContentAmount() / math.max(1, tank:getContainerCapacity())
            if Wheels.would(rec, st, { tiles = len, why = rec.tv.why, frac = frac, need = len / Drive.TANK_TILES, folk = folk ~= nil and #folk or 0, dead = dead }, now) then
                best = v
                return true
            end
        end
    end)
    return best
end

-- With the goal "travel", once a second, before any walking. True: the car has them (on their
-- way to it); words: they are in and drive (the goal is over); nil: on foot, as ever.
function Wheels.travel(body, rec, st, g, now)
    local tv = rec.tv
    if not Wheels.ON or tv == nil or tv.st ~= "go" or rec.ride ~= nil then return nil end
    local Drive, Ride = HN.Drive, HN.Ride
    local x, y = body:getX(), body:getY()
    local v = Wheels.own(rec, x, y)
    if v == nil and rec.carId == nil and (st.wheelsAt == nil or now - st.wheelsAt >= Wheels.LOOK_MS) then
        st.wheelsAt = now
        v = Wheels.find(body, rec, st, now)
        if v ~= nil then
            rec.carId = v:getSqlId()
            Wheels.claimed[rec.carId] = rec.id
            HN.log(Store.fullName(rec) .. " means to take a car for the way (" .. tostring(v:getScriptName()) .. ")")
        end
    end
    if v == nil then return nil end
    local ok, how = Drive.goes(v, rec)
    if not ok then
        if how ~= "wheel" then rec.carId = nil end -- (it will not go any more: they leave it)
        return nil
    end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil then rec.carId = nil return nil end
    local tx, ty, vz = math.floor(dx), math.floor(dy), math.floor(v:getZ())
    if HN.dist2(x, y, tx + 0.5, ty + 0.5) <= Ride.DOOR * Ride.DOOR then
        Wheels.passed(rec, x, y)
        local c = Drive.take(body, rec, st, v, (Wheels.way(rec, v:getX(), v:getY())), nil, rec.tv.why)
        if c ~= nil then return "drives on" end
        return nil
    end
    if rec.goalX == nil and (st.wheelsGo == nil or now - st.wheelsGo > 3000) then
        st.wheelsGo = now
        HN.Goals.go(body, rec, st, g, tx, ty, vz)
    end
    return true
end

-- Car and people go on, on paper: at the edge of the loaded ground.
function Wheels.offEdge(c)
    local v, Ride = c.v, HN.Ride
    local x, y, z = v:getX(), v:getY(), math.floor(v:getZ())
    local rec = Store.get(c.id)
    local d2 = Car.near2(x, y)
    if rec == nil or v:isRemovedFromWorld() or d2 ~= nil and d2 < Car.UNSEEN * Car.UNSEEN then return false end
    local ids = {}
    for id in pairs(Ride.on) do if Ride.cars[id] == v then ids[#ids + 1] = id end end
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil then
            r.ride = nil
            if HN.RT.bodies[ids[i]] ~= nil then HN.RT.parkBody(ids[i], r) end
            Store.setPos(r, x, y, z)
        end
        Ride.on[ids[i]], Ride.cars[ids[i]] = nil, nil
    end
    rec.car = Car.take(v)
    rec.car.x, rec.car.y = math.floor(x), math.floor(y)
    if rec.carId ~= nil then Wheels.claimed[rec.carId] = nil end
    rec.carId = nil
    HN.log(Store.fullName(rec) .. " drives on out of sight (" .. #ids .. " in the car)")
    return true
end

-- A drive is over (HN_Drive.over).
local over = HN.Drive ~= nil and HN.Drive.over or nil
function Wheels.over(c, why)
    if over ~= nil then over(c, why) end
    local rec = Store.get(c.id)
    if rec == nil then return end
    if not c.v:isRemovedFromWorld() then Wheels.passed(rec, c.v:getX(), c.v:getY()) end
    if why == "there" then
        if rec.tv ~= nil and rec.tv.st == "go" and rec.tv.path[rec.tv.i * 2] == nil and HN.Travel ~= nil then HN.Travel.there(rec, rec.tv, HN.Places ~= nil and HN.Places.now() or 0) end
    elseif why == "edge" then HN.tryOnce("wheels.offEdge", Wheels.offEdge, c)
    elseif why == "dry" or why == "gone" then
        if rec.carId ~= nil then Wheels.claimed[rec.carId] = nil end
        rec.carId = nil
    end
end
if HN.Drive ~= nil then HN.Drive.over = Wheels.over end

-- They lose their body out at the edge: their car near them goes on paper with them.
function Wheels.parked(rec, body)
    if not Wheels.ON or rec.ride ~= nil or rec.carId == nil or rec.car ~= nil then return end
    local v = Wheels.own(rec, body:getX(), body:getY())
    if v == nil then return end
    local d2 = Car.near2(v:getX(), v:getY())
    if d2 ~= nil and d2 < Car.UNSEEN * Car.UNSEEN then return end -- (a player could see it go: it stays, a real car)
    if HN.Drive.playerAboard(v) or HN.Ride.takenBy(v, 0, nil) ~= nil then return end
    for id in pairs(HN.Ride.on) do if HN.Ride.cars[id] == v then return end end
    local x, y = v:getX(), v:getY()
    rec.car = Car.take(v)
    rec.car.x, rec.car.y = math.floor(x), math.floor(y)
    Wheels.claimed[rec.carId] = nil
    rec.carId = nil
end

-- They get a body: their car stands in the world again; on a trip they are in it and driving.
function Wheels.built(rec, body)
    if not Wheels.ON then return end
    local Drive, Ride = HN.Drive, HN.Ride
    local st = HN.RT.walkState(rec.id)
    if rec.car == nil then
        -- (somebody who is with a driver that came in from far away: straight into a seat)
        local p = rec.party
        local lead = p ~= nil and p.lost == nil and Store.get(p.w) or nil
        local v = lead ~= nil and lead.ride ~= nil and lead.ride.drv and Ride.cars[lead.id] or nil
        if v ~= nil and rec.ride == nil and HN.dist2(v:getX(), v:getY(), body:getX(), body:getY()) <= 100 then
            local seat = Ride.pick(v, rec.id, nil, nil)
            if seat ~= nil then Ride.board(body, rec, st, v, seat) end
        end
        return
    end
    local d = rec.car
    local trip = rec.tv ~= nil and rec.tv.st == "go" and rec.tv.path ~= nil
    local x, y, hd = rec.x + 0.5, rec.y + 0.5, d.hd
    if trip then
        local tx, ty = rec.tv.path[rec.tv.i * 2 - 1], rec.tv.path[rec.tv.i * 2]
        if tx ~= nil then hd = math.atan2(ty + 0.5 - y, tx + 0.5 - x) end
    elseif d.x ~= nil and HN.dist2(d.x, d.y, rec.x, rec.y) <= 900 then x, y = d.x + 0.5, d.y + 0.5 end
    local v = Car.put(d, x, y, rec.z or 0, hd)
    if v == nil then return end
    rec.car = nil
    rec.carId = v:getSqlId()
    Wheels.claimed[rec.carId] = rec.id
    HN.log(Store.fullName(rec) .. "'s car stands at " .. math.floor(x) .. "," .. math.floor(y) .. " again")
    if trip and rec.ride == nil then Drive.take(body, rec, st, v, (Wheels.way(rec, v:getX(), v:getY())), nil, rec.tv.why) end
end

-- A car a player has sat in is theirs: nobody of ours takes it for a trip.
if Events ~= nil and Events.OnEnterVehicle ~= nil then
    Events.OnEnterVehicle.Add(function(player)
        HN.tryOnce("wheels.yours", function()
            local v = player ~= nil and player:getVehicle() or nil
            if v ~= nil then v:getModData().hnYours = true end
        end)
    end)
end


return Wheels
