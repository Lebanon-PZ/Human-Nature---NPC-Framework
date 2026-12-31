local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Grey = require "HumanNature/HN_Grey"
local Dice = require "HumanNature/HN_Dice"
local Fuel = require "HumanNature/HN_Fuel"
local Wheels = require "HumanNature/HN_Wheels"
local Cars = require "HumanNature/HN_Cars"
require "HumanNature/HN_CarJobs"
require "HumanNature/HN_News"
require "HumanNature/HN_Travel"
require "HumanNature/HN_Paper"

local Petrol = {}
HN.Petrol = Petrol

Petrol.ON = true
Petrol.ROOMS = { "gasstore", "fossoil", "gasstorage" }
Petrol.SCAN = 16
Petrol.NEAR = 45
Petrol.LOOK = 30
Petrol.FAR = 900
Petrol.TRIP = 250
Petrol.SCORE = { 6, 26 }
Petrol.GEN = 0.45
Petrol.LEAST = 0.12
Petrol.REST_MIN = 180
Petrol.PAPER = { town = 0.45, road = 0.3, wild = 0.05, dark = 0.2, siphon = 0.12 }
Petrol.HOME = 0.12
Petrol.count = { seen = 0, poured = 0, pumped = 0, siphoned = 0, trips = 0, paper = 0 }
Petrol.last = nil

local floor, sqrt, min, max = math.floor, math.sqrt, math.min, math.max
local function name(rec) return Store.fullName(rec) end
local function did(what, id, more) Petrol.last = { what = what, id = id, more = more } end

local stations = {}
Petrol.stations = stations

local function isStation(def)
    for i = 1, #Petrol.ROOMS do if def:containsRoom(Petrol.ROOMS[i]) then return true end end
    return false
end
Petrol.isStation = isStation

local function pumpOn(sq)
    local list = sq:getObjects()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        local sp = o:getSprite()
        if sp ~= nil and sp:getProperties():has("fuelAmount") then return o end
    end
    return nil
end
function Petrol.pump(p)
    local sq = getCell():getGridSquare(p.x, p.y, 0)
    return sq ~= nil and pumpOn(sq) or nil
end

function Petrol.pumps(def, day)
    local id = def:getIDString()
    local s = stations[id]
    if s ~= nil and s.day == day then return s end
    s = { x = floor((def:getX() + def:getX2()) / 2), y = floor((def:getY() + def:getY2()) / 2), day = day, pumps = {} }
    stations[id] = s
    local cell, gaps = getCell(), false
    for x = def:getX() - Petrol.SCAN, def:getX2() + Petrol.SCAN do
        for y = def:getY() - Petrol.SCAN, def:getY2() + Petrol.SCAN do
            local sq = cell:getGridSquare(x, y, 0)
            if sq == nil then gaps = true
            elseif pumpOn(sq) ~= nil then s.pumps[#s.pumps + 1] = { x = x, y = y } end
        end
    end
    if gaps then s.day = nil end
    return s
end
function Petrol.gives(p)
    local o = Petrol.pump(p)
    if o ~= nil and o:getPipedFuelAmount() > 0 and HN.CarJobs.powered(o) then return o end
    return nil
end

function Petrol.look(rec, x, y, nowMin)
    local grid = getWorld():getMetaGrid()
    for i = 0, 7 do
        local a = i * math.pi / 4
        local def = grid:getBuildingAt(floor(x + math.cos(a) * 14), floor(y + math.sin(a) * 14))
        if def ~= nil and isStation(def) then
            local s = Petrol.pumps(def, floor(nowMin / 1440))
            if #s.pumps > 0 then
                local has = false
                for k = 1, #s.pumps do local o = Petrol.pump(s.pumps[k]) if o ~= nil and o:getPipedFuelAmount() > 0 then has = true end end
                Fuel.station(rec, s.x, s.y, has)
                Petrol.count.seen = Petrol.count.seen + 1
                did("station", rec.id, has)
                return s
            end
        end
    end
    return nil
end

local function car(rec, x, y, r)
    local v = Wheels.carFor(rec, x, y, r or Petrol.NEAR)
    if v == nil then return nil end
    local t = v:getPartById("GasTank")
    if t == nil then return nil end
    return v, t:getContainerContentAmount(), t:getContainerCapacity()
end
function Petrol.pull(rec, x, y, now)
    local h = Cars.holder(rec)
    if not Petrol.ON then return 0 end
    local gen = HN.Gen ~= nil and HN.Gen.thirsty(rec) and Petrol.GEN or 0
    if h == nil then return gen end
    local have = Fuel.held(rec)
    if h.car ~= nil then have = have + (Wheels.tank(h.car))
    else
        local v, l = car(rec, x, y, 60)
        if v ~= nil then have = have + l else have = have + 15 end
    end
    local p = Fuel.reserve(rec, { trip = Petrol.TRIP, cars = 1, perTile = max(0.004, HN.Drive.perTile() * 4), have = have, dry = Fuel.dryShare(rec, now) })
    return max(p, gen)
end

local roomCan = HN.CarJobs.roomCan
function Petrol.vessel(rec)
    local e = roomCan(rec)
    if e ~= nil then return e end
    local st = HN.RT.walkState(rec.id)
    local best = Carry.best(rec, function(x) local r = Fuel.takes(x) if r >= 0.3 then return r end return nil end)
    if best == nil then return nil end
    local spare, water = -1, 0
    Carry.best(rec, function(x)
        if x.fc ~= nil and x.fc >= 0.3 and x.ft ~= Fuel.PETROL and not HN.CarJobs.tagged(x.t, HN.CarJobs.TAG.petrol) then
            spare = spare + 1
            if x.ft == "Water" then water = water + (x.fl or 0) end
        end
        return nil
    end)
    local what = Fuel.forWhat(rec, st, { thirst = HN.Needs.level(rec, "thirst") or 0, water = water / 2, waterWay = HN.Places.known(rec, "water", HN.Places.now(), rec.x, rec.y) ~= nil, stranded = 0.6, chance = true, spare = spare }, HN.now())
    return what == "petrol" and best or nil
end
HN.CarJobs.roomCan = Petrol.vessel

function Petrol.wants(rec, st, item)
    if not Petrol.ON or item == nil or Cars.holder(rec) == nil and not (HN.Gen ~= nil and HN.Gen.thirsty(rec)) then return false end
    local t = item:getFullType()
    if string.find(t, "Petrol", 1, true) == nil and string.find(t, "JerryCan", 1, true) == nil and not HN.CarJobs.tagged(t, HN.CarJobs.TAG.petrol) and not HN.CarJobs.tagged(t, HN.CarJobs.TAG.hose) then return false end
    if HN.CarJobs.tagged(t, HN.CarJobs.TAG.hose) then return HN.CarJobs.hasTag(rec, HN.CarJobs.TAG.hose) == nil end
    if roomCan(rec) ~= nil and Fuel.held(rec) == 0 then return false end
    return Petrol.pull(rec, rec.x, rec.y, HN.Places.now()) >= Petrol.LEAST
end
Carry.wantHooks[#Carry.wantHooks + 1] = Petrol.wants

function Petrol.plan(rec, x, y, nowMin)
    local CJ = HN.CarJobs
    local v, l, cap = car(rec, x, y)
    if CJ.fullCan(rec) ~= nil and v ~= nil and l < cap - 1 then return { how = "pour", v = v } end
    local best, bd = nil, nil
    for _, s in pairs(stations) do
        for i = 1, #s.pumps do
            local p = s.pumps[i]
            local d = HN.dist2(p.x, p.y, x, y)
            if d <= Petrol.NEAR * Petrol.NEAR and (bd == nil or d < bd) then
                local o = Petrol.gives(p)
                if o ~= nil then best, bd = o, d end
            end
        end
    end
    if best ~= nil then
        if v ~= nil and l < cap - 1 and CJ.pumpBy(v) ~= nil then return { how = "tank", v = v } end
        if CJ.roomCan(rec) ~= nil then return { how = "can", pump = best } end
    end
    if CJ.hasTag(rec, CJ.TAG.hose) ~= nil and CJ.roomCan(rec) ~= nil and rec.cars ~= nil then
        local look = nil
        for i = 1, #rec.cars do
            local e = rec.cars[i]
            if not e.l and e.id ~= nil and Wheels.claimed[e.id] == nil and look == nil and HN.dist2(e.x, e.y, x, y) <= Petrol.LOOK * Petrol.LOOK then
                local o = Cars.find(e.id)
                if o ~= nil and Cars.may(rec, o) then look = { how = "look", v = o, e = e } end
            end
            if (e.f or 0) > 0.03 and e.id ~= nil and Wheels.claimed[e.id] == nil and HN.dist2(e.x, e.y, x, y) <= Petrol.NEAR * Petrol.NEAR then
                local o = Cars.find(e.id)
                if o ~= nil and Cars.may(rec, o) then return { how = "siphon", v = o, e = e } end
            end
        end
        if look ~= nil then return look end
    end
    if rec.home ~= nil and rec.tv == nil and HN.News ~= nil and HN.Travel ~= nil and (CJ.roomCan(rec) ~= nil or v ~= nil and l > 0.5) then
        local n = HN.News.best(rec, "fuel", nowMin, function(p) local d = HN.dist2(p.x, p.y, x, y) return d > Petrol.NEAR * Petrol.NEAR and d <= Petrol.FAR * Petrol.FAR end)
        if n ~= nil then return { how = "trip", x = n.x, y = n.y, o = n.o } end
    end
    return nil
end

function Petrol.score(rec, st, nowMin, x, y)
    if not Petrol.ON or not Wheels.ON or st == nil or st.asleep or rec.ride ~= nil or rec.held ~= nil or rec.party ~= nil then return 0 end
    if rec.gNo ~= nil and rec.gNo.petrol ~= nil and nowMin < rec.gNo.petrol then return 0 end
    if Cars.holder(rec) == nil and not (HN.Gen ~= nil and HN.Gen.thirsty(rec)) then return 0 end
    local p = Petrol.pull(rec, x, y, nowMin)
    if HN.CarJobs.fullCan(rec) ~= nil then p = max(p, 0.3) end
    if p < Petrol.LEAST then return 0 end
    local plan = Petrol.plan(rec, x, y, nowMin)
    if plan == nil then return 0 end
    if plan.how == "trip" and (HN.Paper.isNight(HN.hourOfDay()) or not HN.Travel.free(rec)) then return 0 end
    return min(28, Petrol.SCORE[1] + Petrol.SCORE[2] * p)
end

local WORDS = { pour = "fills the tank from a can", tank = "fills up at the pump", can = "fills a can at the pump", siphon = "takes petrol out of a car nobody has" }
function Petrol.step(body, rec, st, g, now)
    local CJ, nowMin = HN.CarJobs, HN.Places.now()
    if g.how ~= nil then
        if CJ.on[rec.id] ~= nil then return nil end
        local l = CJ.last ~= nil and CJ.last[rec.id] or nil
        if l ~= nil and l.why ~= "done" then
            rec.gNo = rec.gNo or {}
            rec.gNo.petrol = nowMin + Petrol.REST_MIN
            return "gets no petrol (" .. tostring(l.why) .. ")"
        end
        local k = g.how == "pour" and "poured" or g.how == "siphon" and "siphoned" or "pumped"
        Petrol.count[k] = Petrol.count[k] + 1
        if HN.proof ~= nil then HN.proof("petrol", rec, WORDS[g.how]) end
        did(g.how, rec.id)
        g.how = nil
    end
    local plan = Petrol.plan(rec, body:getX(), body:getY(), nowMin)
    if plan == nil or (g.n or 0) >= 6 then
        rec.gNo = rec.gNo or {}
        rec.gNo.petrol = nowMin + (g.n ~= nil and 60 or Petrol.REST_MIN)
        return g.n ~= nil and "has seen to the petrol" or "knows of no petrol to be had"
    end
    if plan.how == "look" then
        local v = plan.v
        if HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()) <= Cars.NEAR * Cars.NEAR then
            Cars.judge(rec, plan.e, v, nowMin)
            return nil
        end
        if rec.goalX == nil then
            g.looks = (g.looks or 0) + 1
            local sq = g.looks <= 3 and HN.Body.findFreeSquare(floor(v:getX()), floor(v:getY()), floor(v:getZ()), 1, 3) or nil
            if sq == nil then plan.e.l, plan.e.f = true, 0 return nil end
            HN.Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ())
        end
        return nil
    end
    g.n = (g.n or 0) + 1
    if plan.how == "trip" then
        local tv = HN.Travel.start(rec, "fuel", plan.x, plan.y, { back = true, o = plan.o }, nowMin)
        local _, off = Cars.at(rec, body:getX(), body:getY())
        tv.car, tv.kind = off ~= nil and off <= Wheels.BACK or nil, "fuel"
        Petrol.count.trips = Petrol.count.trips + 1
        did("trip", rec.id)
        HN.tryOnce("petrol.say", HN.Talk.say, rec.id, body, "We're low on petrol. I'm going to fill up.")
        return "sets out for petrol"
    end
    local steps = nil
    if plan.how == "pour" then
        steps = { { "fuel", "GasTank", nil } }
        local e, boot = CJ.fullCan(rec), HN.Car.boot(plan.v)
        local _, l, cap = car(rec, body:getX(), body:getY())
        if boot ~= nil and e ~= nil and l ~= nil and (e.fl or 0) > cap - l + 1 then steps[2] = { "put", boot, { e = e } } end
    elseif plan.how == "tank" then steps = { { "pump", "GasTank", nil } }
    elseif plan.how == "siphon" then
        steps = { { "siphon", "GasTank", nil } }
        plan.e.f = 0
    end
    local ok, why
    if plan.how == "can" then ok, why = CJ.start(body, rec, st, nil, "fillcan", nil, { pump = plan.pump })
    else ok, why = CJ.queue(body, rec, st, plan.v, steps, nil) end
    if ok ~= true then
        rec.gNo = rec.gNo or {}
        rec.gNo.petrol = nowMin + Petrol.REST_MIN
        return "cannot get at the petrol (" .. tostring(why) .. ")"
    end
    g.how = plan.how
    HN.log(name(rec) .. " " .. WORDS[plan.how])
    return nil
end

if HN.Goals ~= nil then
    HN.Goals.add({ name = "petrol", kind = "car", word = "petrol", keep = 4, score = Petrol.score, own = Petrol.step,
        setOut = function(rec) return "sees about petrol for the car" end })
end

if HN.Travel ~= nil then
    HN.Travel.WHY.fuel = "for petrol"
    HN.Travel.thereBy.fuel = function(rec, tv, now)
        local body, til = HN.RT.bodies[rec.id], 60
        if body ~= nil then
            Petrol.look(rec, tv.x, tv.y, now)
            if rec.gNo ~= nil then rec.gNo.petrol = nil end
        else
            til = 20
            if Petrol.fill(rec, 0.8, now) <= 0 then
                Fuel.station(rec, tv.x, tv.y, false)
                rec.gNo = rec.gNo or {}
                rec.gNo.petrol = now + Petrol.REST_MIN
            end
        end
        rec.tv = { why = "fuel", st = "stay", til = now + til, x = tv.x, y = tv.y, at = tv.at, back = tv.back, car = tv.car, kind = "fuel" }
        return true
    end
end

local function lit(c)
    local off = HN.Value ~= nil and HN.Value.world ~= nil and (HN.Value.world().power or 0) or 0
    return c * (1 - (1 - Petrol.PAPER.dark) * min(1, off))
end
function Petrol.fill(rec, c, now, r)
    r = r or function(k) return Dice.next01(rec, k) end
    if r("petrol.pump") >= lit(c) then return 0 end
    local got = 0
    if rec.car ~= nil then
        local a, cap, e = Wheels.tank(rec.car)
        if e ~= nil then got, e.a = cap - a, cap end
    end
    local e = roomCan(rec)
    if e ~= nil then
        local l = min(Fuel.takes(e), max(0, Carry.limit(rec) - Carry.load(rec)) / Fuel.KG)
        if l > 0.3 then e.fl, e.ft, e.fp, got = (e.fl or 0) + l, Fuel.PETROL, nil, got + l Carry.touch(rec) end
    end
    if got > 0 then
        Petrol.count.paper = Petrol.count.paper + 1
        HN.log(name(rec) .. " (far away) fills up: " .. floor(got) .. " litres")
    end
    return got
end

function Petrol.paper(rec, x, y, now, r)
    local d = rec.car
    if not Petrol.ON or d == nil then return 0 end
    local a, cap, e = Wheels.tank(d)
    if e == nil or a > cap * 0.7 then return 0 end
    r = r or function(k) return Dice.next01(rec, k) end
    local road, town = false, false
    if HN.Roads ~= nil then road, town = HN.Roads.kind(x, y) end
    local Q = Petrol.PAPER
    local c = town and Q.town or road and Q.road or Q.wild
    c = lit(c)
    local got = 0
    if r("petrol.pump") < c then got = (cap - a) * (0.5 + 0.5 * r("petrol.much"))
    elseif r("petrol.hose") < Q.siphon * (town and 1.5 or 1) then got = min(cap - a, 4 + 12 * r("petrol.much")) end
    if got <= 0 then return 0 end
    e.a = min(cap, a + got)
    Petrol.count.paper = Petrol.count.paper + 1
    HN.log(name(rec) .. " (far away) fills up on the way: " .. floor(got) .. " litres")
    return got
end

function Petrol.homeWorth(rec, x, y)
    if not Petrol.ON then return 0 end
    local def = getWorld():getMetaGrid():getBuildingAt(floor(x), floor(y))
    if def == nil or not isStation(def) then return 0 end
    local s, litres = stations[def:getIDString()], 0
    for i = 1, s ~= nil and #s.pumps or 0 do local o = Petrol.pump(s.pumps[i]) if o ~= nil then litres = litres + max(0, o:getPipedFuelAmount()) end end
    local l, cars = Cars.mates(rec), 0
    for i = 1, #l do if l[i].carId ~= nil or l[i].car ~= nil then cars = cars + 1 end end
    return Fuel.stationWorth({ litres = litres, cars = cars, folk = #l, road = true, open = 0.6 }) * Petrol.HOME
end

if HN.Paper ~= nil then
    local back = HN.Paper.back
    HN.Paper.back = function(rec, p, now, hour, here)
        local drove = rec.ppCar
        back(rec, p, now, hour, here)
        if drove and rec.car ~= nil and p ~= nil and p.x ~= nil then HN.tryOnce("petrol.paper", Petrol.paper, rec, p.x, p.y, now) end
    end
end

function Petrol.reset() for k in pairs(stations) do stations[k] = nil end end

return Petrol
