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

Wheels.ON = true
Wheels.RATIO = 11
Wheels.IN_TOWN = 0.65
Wheels.LINE, Wheels.GREY = 20, 8
Wheels.KEEP = 0.35
Wheels.FAR = 0.06
Wheels.FAR_MOST = 700
Wheels.LOAD = 20
Wheels.HURT = 0.35
Wheels.TIRED = 7
Wheels.FOLK = 6
Wheels.FLEE = 30
Wheels.FUEL = 45
Wheels.SHORT = 1.6
Wheels.FLEE_FUEL = 0.3
Wheels.DEAD = 25
Wheels.CAUTION = 0.3
Wheels.HOP = 60
Wheels.HOP_COST = 30
Wheels.BOOT = 14
Wheels.HURRY = 10
Wheels.QUIET = 22
Wheels.HEARD = 10
Wheels.EARS_MOST = 12
Wheels.FLEE_NOISE = 0.2
Wheels.LOUD = 80
Wheels.SLOW_KMH = 20
Wheels.SHORT_LEAST = 0.15
Wheels.SHORT_MOST = 120
Wheels.WALK_SHARE = 0.7
Wheels.SHORT_LEFT = 0.35
Wheels.KIND = {
    raid = { quiet = 1, haul = 0.6 }, scout = { quiet = 0.8 }, patrol = { quiet = 0.5 },
    scavenge = { quiet = 0.25, haul = 1 }, food = { quiet = 0.25, haul = 1 }, supply = { quiet = 0.25, haul = 1 },
    trade = { haul = 0.8 }, route = { haul = 1 }, visit = {}, find = {}, people = { quiet = 0.1 }, ally = {},
    home = {}, roam = {}, danger = { hurry = 1 }, fuel = { haul = 0.4 },
}
Wheels.more = nil
Wheels.count = { drove = 0, dry = 0 }

function Wheels.tank(d)
    for i = 1, #d.parts do
        local e = d.parts[i]
        if e.id == "GasTank" then return e.a or 0, e.cap or 40, e end
    end
    return 0, 40, nil
end

function Wheels.paper(rec, tiles)
    local d = rec.car
    if not Wheels.ON or d == nil or tiles <= 0 then return tiles, false end
    local fuel, cap, e = Wheels.tank(d)
    local Drive = HN.Drive
    local per = Drive ~= nil and Drive.perTile() or 0.0005
    if e == nil or fuel <= 0 then
        Car.leave(d, rec.x, rec.y, rec.z or 0)
        rec.car = nil
        Wheels.count.dry = Wheels.count.dry + 1
        HN.log(Store.fullName(rec) .. " (far away) leaves the car at " .. rec.x .. "," .. rec.y .. ": the tank is dry")
        return tiles, false
    end
    local W = HN.CarWorth
    local pace = W ~= nil and math.max(0.7, math.min(1.2, (W.paper(d).t or 90) / 90)) or 1
    if Drive ~= nil and Drive.pace ~= nil then pace = pace * math.max(0.7, math.min(1.3, (Drive.pace(rec, rec.tv ~= nil and rec.tv.why or nil)) / Drive.KMH)) end
    if HN.Roads ~= nil then
        local _, town = HN.Roads.kind(rec.x, rec.y)
        if town == true then pace = pace * Wheels.IN_TOWN end
    end
    local go = math.min(tiles * Wheels.RATIO * pace, fuel / per)
    e.a = math.max(0, fuel - go * per)
    Wheels.count.drove = Wheels.count.drove + 1
    return go, true
end

function Wheels.weigh(rec, o)
    local p = {}
    local short = math.min(o.short or 0, o.tiles or 0)
    p.far = math.min((o.tiles or 0) - short, Wheels.FAR_MOST) * Wheels.FAR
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
    local tiles = o.tiles or 0
    p.hop = (o.hop ~= false and tiles < Wheels.HOP) and (1 - tiles / Wheels.HOP) * Wheels.HOP_COST or 0
    p.boot = (o.haul or 0) * Wheels.BOOT
    p.hurry = (o.hurry or 0) * Wheels.HURRY
    p.noise = ((o.quiet or 0) * Wheels.QUIET + math.min(1, (o.ears or 0) / Wheels.EARS_MOST) * Wheels.HEARD) * (0.5 + Traits.personality(rec, "caution") / 100)
    if short > 0 then p.noise = p.noise * Wheels.SHORT_LEFT end
    if o.why == "danger" then p.noise = p.noise * Wheels.FLEE_NOISE else p.noise = p.noise * (1 - 0.5 * (o.hurry or 0)) end
    local v = p.far + p.load + p.hurt + p.tired + p.folk + p.flee + p.boot + p.hurry - p.fuel - p.dead - p.caution - p.hop - p.noise
    if Wheels.more ~= nil then v = v + (HN.tryOnce("wheels.more", Wheels.more, rec, o) or 0) end
    return v, p
end

function Wheels.would(rec, st, o, now)
    if not Wheels.ON then return false end
    local v = Wheels.weigh(rec, o)
    return Grey.over(rec, st, "wheels.take", v - Wheels.LINE, Wheels.GREY, now or HN.now())
end

function Wheels.earshot(loud, kmh)
    local R = HN.Drive ~= nil and HN.Drive.RPM or { 900, 30, 260, 4500 }
    local rpm = math.min(R[4], R[1] + R[2] * (kmh or 0))
    return math.max(8, math.floor((loud or Wheels.LOUD) * rpm / 2500))
end

function Wheels.asks(kind, o)
    local k = Wheels.KIND[kind] or {}
    o = o or {}
    local quiet = (k.quiet or 0) + math.min(0.5, (o.foes or 0) * 0.25) + (o.deadAt or 0) * 0.5 + (o.secret or 0) * 0.5
    return math.min(1, quiet), k.haul or 0, k.hurry or 0
end

function Wheels.short(rec, o)
    local quiet = o.quiet or 0
    if o.why == "danger" or quiet < Wheels.SHORT_LEAST then return 0 end
    local s = math.min(Wheels.SHORT_MOST, Wheels.earshot(o.loud, Wheels.SLOW_KMH) * quiet * (0.5 + Traits.personality(rec, "caution") / 100))
    if s >= (o.tiles or 0) * Wheels.WALK_SHARE then return o.tiles or 0 end
    return math.floor(s)
end

function Wheels.forMission(rec, kind, tx, ty, party, o)
    o = o or {}
    local st = HN.RT ~= nil and HN.RT.walkState(rec.id) or {}
    local fx, fy = o.fx or rec.x, o.fy or rec.y
    local tiles = o.tiles or math.sqrt(HN.dist2(fx, fy, tx, ty)) * 1.3
    local quiet, haul, hurry = Wheels.asks(kind, o)
    local w = { tiles = tiles, why = kind, frac = o.frac or 0.5, need = o.need or tiles * 2 * (HN.Drive ~= nil and HN.Drive.perTile() or 0.0005) / (o.cap or 45),
        folk = o.folk or party or 0, dead = o.dead or 0, quiet = quiet, haul = haul, hurry = hurry, ears = o.ears or 0, loud = o.loud }
    local short = Wheels.short(rec, w)
    local out = { short = short, walk = short >= tiles and tiles > 0 or nil }
    if not out.walk then w.short = short end
    out.v, out.p = Wheels.weigh(rec, w)
    out.car = not out.walk and Wheels.would(rec, st, w, o.now)
    if not out.car then out.short = 0 end
    return out
end

Wheels.OWN = 40
Wheels.BACK = 120
Wheels.BACK_SHARE = 0.3
Wheels.AGAIN_MS = 45000
Wheels.TRIES = 2
Wheels.SEES = 25
Wheels.LOOK_MS = 5000
Wheels.CLOSE = 20
Wheels.claimed = {}

local function each(fn)
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        if fn(it["next"](it)) == true then return end
    end
end

function Wheels.own(rec, x, y)
    if rec.carId == nil then return nil end
    local found = nil
    each(function(v)
        if v:getSqlId() == rec.carId and HN.dist2(v:getX(), v:getY(), x, y) <= Wheels.OWN * Wheels.OWN then found = v return true end
    end)
    return found
end

function Wheels.carFor(rec, x, y, far)
    local h = rec
    if rec.carId == nil and HN.Cars ~= nil then h = HN.Cars.holder(rec) end
    if h == nil or h.carId == nil or (h ~= rec and h.ride ~= nil) then return nil end
    local r, found = far or Wheels.OWN, nil
    if h.carAt ~= nil and HN.dist2(h.carAt.x, h.carAt.y, x, y) > (r + 15) * (r + 15) then return nil end
    each(function(v)
        if v:getSqlId() == h.carId and HN.dist2(v:getX(), v:getY(), x, y) <= r * r then found = v return true end
    end)
    return found, h
end

function Wheels.kindOf(rec, tv)
    local M = HN.Mission
    if tv.mis ~= nil and M ~= nil and M.get ~= nil then
        local m = M.get(tv.mis)
        if m ~= nil and m.k ~= nil then return m.k end
    end
    return tv.kind or tv.why
end

function Wheels.foes(rec, x, y, r)
    local n, Bond = 0, HN.Bond
    if Bond == nil then return 0 end
    for who in pairs(rec.gr or {}) do
        local o = Store.get(who)
        if o ~= nil and o.x ~= nil and HN.dist2(o.x, o.y, x, y) <= r * r and Bond.fear(rec, who) > 0 then n = n + 1 end
    end
    return n
end

function Wheels.tripO(rec, st, v, len, tv, now)
    local tank = v:getPartById("GasTank")
    local frac = tank ~= nil and tank:getContainerContentAmount() / math.max(1, tank:getContainerCapacity()) or 0
    local folk = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    local dead = HN.Roads ~= nil and HN.tryOnce("wheels.dead", HN.Roads.dead, tv.x, tv.y) or 0
    local loud = v:getEngineLoudness()
    local ear = Wheels.earshot(loud, Wheels.SLOW_KMH)
    local kind = Wheels.kindOf(rec, tv)
    local foes = Wheels.foes(rec, tv.x, tv.y, ear)
    local here = HN.Cars ~= nil and HN.Cars.deadNear(st, now, v:getX(), v:getY(), ear) or 0
    local quiet, haul, hurry = Wheels.asks(kind, { deadAt = dead, foes = foes, secret = kind == "home" and math.min(1, here / 6) or 0 })
    if tv.why == "home" and tv.car and tv.from ~= nil then haul = math.max(haul, (Wheels.KIND[tv.from] or {}).haul or 0) end
    local ears = foes + (HN.Cars ~= nil and HN.Cars.deadNear(st, now, tv.x, tv.y, ear) or 0)
    return { tiles = len, why = tv.why, kind = kind, frac = frac, need = len * HN.Drive.perTile() / math.max(1, tank ~= nil and tank:getContainerCapacity() or 45) * (tv.back and 2 or 1), folk = folk ~= nil and #folk or 0,
        dead = dead, quiet = quiet, haul = haul, hurry = hurry, ears = ears, loud = loud }
end

function Wheels.endAt(path, tv, short)
    local Cars = HN.Cars
    if Cars == nil or tv.x == nil then return path end
    local n = #path
    if path.exact then
        path.park = { x = tv.x, y = tv.y, short = short or 0 }
        local cut = math.min(short or 0, (path.len or 0) - 20)
        while cut > 0 and n > 4 do
            local ax, ay, bx, by = path[n - 3], path[n - 2], path[n - 1], path[n]
            local l = math.sqrt(HN.dist2(ax, ay, bx, by))
            if l > cut then
                path[n - 1], path[n] = bx + (ax - bx) * cut / l, by + (ay - by) * cut / l
                break
            end
            path[n], path[n - 1] = nil, nil
            n, cut = n - 2, cut - l
        end
        return path
    end
    local fx, fy = path[n - 3] or path[1], path[n - 2] or path[2]
    local px, py = Cars.parkAt(tv.x, tv.y, 0, short or 0, fx, fy)
    if px == nil then return path end
    local keep = (short or 0) + 20
    while #path > 2 and HN.dist2(path[#path - 1], path[#path], tv.x, tv.y) <= keep * keep do
        path[#path], path[#path - 1] = nil, nil
    end
    path[#path + 1], path[#path + 2] = px + 0.5, py + 0.5
    tv.px, tv.py = px, py
    return path
end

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

Wheels.STOPS = 40
Wheels.TURNS = 0.35
function Wheels.stops(line, x, y, ex, ey)
    local p, lx, ly, lh = { math.floor(x), math.floor(y) }, x, y, nil
    local function add(qx, qy) p[#p + 1], p[#p + 2] = math.floor(qx), math.floor(qy) end
    for i = 1, #line, 2 do
        local qx, qy = line[i], line[i + 1]
        local d = math.sqrt(HN.dist2(lx, ly, qx, qy))
        local nx, ny = line[i + 2], line[i + 3]
        local h = nx ~= nil and math.atan2(ny - qy, nx - qx) or nil
        local turn = h ~= nil and lh ~= nil and math.abs(h - lh) or 0
        if turn > math.pi then turn = 2 * math.pi - turn end
        if d >= Wheels.STOPS or d >= 8 and (turn > Wheels.TURNS or nx == nil) then
            local n = math.ceil(d / Wheels.STOPS)
            for k = 1, n do add(lx + (qx - lx) * k / n, ly + (qy - ly) * k / n) end
            lx, ly, lh = qx, qy, h
        end
        if lh == nil then lh = h end
    end
    if HN.dist2(p[#p - 1], p[#p], ex, ey) > 4 then add(ex, ey) end
    return p
end
function Wheels.goesBy(rec, line, x, y)
    local tv = rec.tv
    local function set(r)
        local t = r.tv
        if t == nil or t.st ~= "go" or t.path == nil or t.x ~= tv.x or t.y ~= tv.y then return end
        t.path = Wheels.stops(line, x, y, t.x, t.y)
        t.i, t.li, t.key = 2, t.li ~= nil and 1 or nil, nil
    end
    local l = HN.CarTrips ~= nil and HN.CarTrips.mates(rec) or {}
    for i = 1, #l do set(l[i]) end
    set(rec)
end
local function viaLeft(tv)
    if tv.via == nil then return nil end
    local out = {}
    for i = 1, #tv.via, 2 do
        local best, bd = 0, nil
        for k = 1, #tv.path / 2 do
            local d = HN.dist2(tv.via[i], tv.via[i + 1], tv.path[k * 2 - 1], tv.path[k * 2])
            if bd == nil or d < bd then best, bd = k, d end
        end
        if best >= tv.i then out[#out + 1], out[#out + 2] = tv.via[i], tv.via[i + 1] end
    end
    return #out > 0 and out or nil
end
function Wheels.route(rec, x, y)
    local tv, Cars = rec.tv, HN.Cars
    if Cars ~= nil and Cars.streets ~= nil and tv.x ~= nil then
        local via = viaLeft(tv)
        if via ~= nil or HN.dist2(x, y, tv.x, tv.y) > Cars.ST_LEAST * Cars.ST_LEAST then
            local q = Cars.streets(x, y, tv.x, tv.y, via)
            if q ~= nil then
                HN.tryOnce("wheels.goesBy", Wheels.goesBy, rec, q.lane, x, y)
                HN.dlog("TRIP by the streets: " .. table.concat(q, " "))
                return q
            end
        end
    end
    return (Wheels.way(rec, x, y))
end
function Wheels.streetJob(rec, tv)
    local St, Cars = HN.Streets, HN.Cars
    if not Wheels.ON or St == nil or Cars == nil or Cars.ST_LEAST == nil or tv.via ~= nil or HN.dist2(rec.x, rec.y, tv.x, tv.y) <= Cars.ST_LEAST * Cars.ST_LEAST then return nil end
    local car = rec.car ~= nil
    local l = not car and HN.CarTrips ~= nil and HN.CarTrips.mates(rec) or {}
    for i = 1, #l do if l[i].car ~= nil then car = true end end
    if not car then return nil end
    local w = St.plan(rec.x, rec.y, tv.x, tv.y)
    if w.done or w.sd > Cars.ST_FROM or HN.dist2(w.ex, w.ey, tv.x, tv.y) > Cars.ST_END * Cars.ST_END then return nil end
    return w
end

function Wheels.passed(rec, x, y)
    local tv = rec.tv
    if tv == nil or tv.path == nil then return end
    local path = tv.path
    local best, bd = tv.i, nil
    for i = tv.i, #path / 2 do
        local d = HN.dist2(x, y, path[i * 2 - 1], path[i * 2])
        if bd == nil or d <= bd then best, bd = i, d end
    end
    tv.i = best
    while path[tv.i * 2] ~= nil do
        local sx, sy, nx, ny = path[tv.i * 2 - 1], path[tv.i * 2], path[tv.i * 2 + 1], path[tv.i * 2 + 2]
        if HN.dist2(x, y, sx, sy) <= 36 or (nx ~= nil and HN.dist2(x, y, nx, ny) < HN.dist2(sx, sy, nx, ny)) then tv.i = tv.i + 1 else break end
    end
end

function Wheels.rebuild()
    for k in pairs(Wheels.claimed) do Wheels.claimed[k] = nil end
    local ids, n = {}, 0
    for id, rec in pairs(Store.records()) do if rec.carId ~= nil then ids[#ids + 1] = id end end
    table.sort(ids)
    for i = 1, #ids do
        local rec = Store.get(ids[i])
        if Wheels.claimed[rec.carId] == nil then
            Wheels.claimed[rec.carId] = rec.id
            n = n + 1
        else rec.carId, rec.carAt = nil, nil end
    end
    if n > 0 then HN.log(n .. " car(s) belong to somebody") end
    return n
end

function Wheels.find(body, rec, st, now)
    local Drive, Ride = HN.Drive, HN.Ride
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local _, len = Wheels.way(rec, x, y)
    local folk = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    local dead = HN.Roads ~= nil and HN.tryOnce("wheels.dead", HN.Roads.dead, rec.tv.x, rec.tv.y) or 0
    local best, bestS = nil, nil
    each(function(v)
        if math.floor(v:getZ()) == z and HN.dist2(v:getX(), v:getY(), x, y) <= Wheels.SEES * Wheels.SEES
            and (HN.Cars == nil and v:getModData().hnYours ~= true or HN.Cars ~= nil and HN.Cars.may(rec, v)) and (Wheels.claimed[v:getSqlId()] == nil or Wheels.claimed[v:getSqlId()] == rec.id)
            and Drive.goes(v, rec) == true then
            local tank = v:getPartById("GasTank")
            local frac = tank:getContainerContentAmount() / math.max(1, tank:getContainerCapacity())
            local o = Wheels.tripO(rec, st, v, len, rec.tv, now)
            o.short = Wheels.short(rec, o)
            if o.short < len and Wheels.would(rec, st, o, now) then
                local W = HN.CarWorth
                local s = (W ~= nil and W.sum(rec, W.facts(v, false), o.kind or "own", 1 + (folk ~= nil and #folk or 0)) or 0) + frac * 6 - math.sqrt(HN.dist2(v:getX(), v:getY(), x, y)) * 0.2
                if bestS == nil or s > bestS then best, bestS = v, s end
            end
        end
    end)
    return best
end

function Wheels.travel(body, rec, st, g, now)
    local tv = rec.tv
    if not Wheels.ON or tv == nil or tv.st ~= "go" or rec.ride ~= nil then return nil end
    if tv.parked or tv.byCar == false or (st.wheelsWait ~= nil and now < st.wheelsWait) then return nil end
    local Drive, Ride, Cars, CJ = HN.Drive, HN.Ride, HN.Cars, HN.CarJobs
    if CJ ~= nil and CJ.trip ~= nil and HN.tryOnce("wheels.carjobs", CJ.trip, body, rec, st, g, now) == true then return true end
    local x, y = body:getX(), body:getY()
    local _, len = Wheels.way(rec, x, y)
    local v, h = Wheels.carFor(rec, x, y, math.max(Wheels.OWN, math.min(Wheels.BACK, len * Wheels.BACK_SHARE)))
    if v ~= nil and tv.byCar == nil then
        local o = Wheels.tripO(rec, st, v, len, tv, now)
        local short = Wheels.short(rec, o)
        o.short = short < len and short or nil
        tv.byCar = short < len and Wheels.would(rec, st, o, now)
        tv.short = tv.byCar and short > 0 and short or nil
        if HN.proof ~= nil then HN.proof(tv.byCar and "took the car" or "left the car", rec, tostring(o.kind) .. ", " .. math.floor(len) .. " tiles" .. (tv.short ~= nil and ", parks " .. tv.short .. " short" or "")) end
        if not tv.byCar then
            HN.log(Store.fullName(rec) .. " leaves the car and walks (" .. tostring(o.kind) .. ", " .. math.floor(len) .. " tiles)")
            return nil
        end
    end
    local holder = Cars ~= nil and Cars.holder(rec) or (rec.carId ~= nil and rec or nil)
    if v == nil and holder == nil and (st.wheelsAt == nil or now - st.wheelsAt >= Wheels.LOOK_MS) then
        st.wheelsAt = now
        v = Wheels.find(body, rec, st, now)
        if v ~= nil then
            h, tv.byCar = rec, true
            if Cars ~= nil then Cars.claim(rec, v, "for the way") else
                rec.carId = v:getSqlId()
                Wheels.claimed[rec.carId] = rec.id
            end
            HN.log(Store.fullName(rec) .. " means to take a car for the way (" .. tostring(v:getScriptName()) .. ")")
        end
    end
    if v == nil then return nil end
    local ok, how = Drive.goes(v, rec)
    if not ok then
        if how ~= "wheel" then
            if Cars ~= nil then Cars.giveUp(h or rec, how, v) else rec.carId = nil end
        end
        tv.byCar = nil
        return nil
    end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil then
        if Cars ~= nil then Cars.giveUp(h or rec, "no way in", v) else rec.carId = nil end
        return nil
    end
    local tx, ty, vz = math.floor(dx), math.floor(dy), math.floor(v:getZ())
    if HN.dist2(x, y, tx + 0.5, ty + 0.5) <= Ride.DOOR * Ride.DOOR then
        Wheels.passed(rec, x, y)
        if h ~= nil and h ~= rec and Cars ~= nil then Cars.hand(h, rec) end
        if Cars ~= nil and HN.tryOnce("wheels.atDoor", Cars.atDoor, body, rec, st, v, tv, now) == true then return true end
        if Drive.enter ~= nil and HN.tryOnce("wheels.enter", Drive.enter, body, rec, st, v, 0, now) == "busy" then return true end
        local path = Wheels.endAt(Wheels.route(rec, v:getX(), v:getY()), tv, tv.short)
        local c = Drive.take(body, rec, st, v, path, nil, rec.tv.why)
        if c ~= nil then
            c.loose = Drive.LOOSE
            c.trip = tv
            return "drives on"
        end
        return nil
    end
    if rec.goalX == nil and (st.wheelsGo == nil or now - st.wheelsGo > 3000) then
        st.wheelsGo = now
        HN.Goals.go(body, rec, st, g, tx, ty, vz)
    end
    return true
end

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

local over = HN.Drive ~= nil and HN.Drive.over or nil
function Wheels.over(c, why)
    if over ~= nil then over(c, why) end
    local rec = Store.get(c.id)
    if rec == nil then return end
    if not c.v:isRemovedFromWorld() then Wheels.passed(rec, c.v:getX(), c.v:getY()) end
    local tv = rec.tv
    local mine = tv ~= nil and c.trip == tv
    if mine and (why == "blocked" or why == "stuck") and tv.x ~= nil and not c.v:isRemovedFromWorld()
        and HN.dist2(c.v:getX(), c.v:getY(), tv.x, tv.y) <= (Wheels.CLOSE + (tv.short or 0)) * (Wheels.CLOSE + (tv.short or 0)) then why = "there" end
    if why == "there" then
        if mine and tv.st == "go" and tv.path ~= nil then
            if tv.path[tv.i * 2] == nil and HN.Travel ~= nil then HN.Travel.there(rec, tv, HN.Places ~= nil and HN.Places.now() or 0)
            else tv.parked = true end
        end
    elseif why == "edge" then HN.tryOnce("wheels.offEdge", Wheels.offEdge, c)
    elseif why == "dry" or why == "gone" then
        if rec.carId ~= nil then Wheels.claimed[rec.carId] = nil end
        rec.carId, rec.carAt = nil, nil
    elseif mine and tv.st == "go" then
        tv.carTries = (tv.carTries or 0) + 1
        if tv.carTries >= Wheels.TRIES then tv.byCar = false else HN.RT.walkState(rec.id).wheelsWait = HN.now() + Wheels.AGAIN_MS end
    end
end
if HN.Drive ~= nil then HN.Drive.over = Wheels.over end

function Wheels.parked(rec, body)
    if not Wheels.ON or rec.ride ~= nil or rec.carId == nil or rec.car ~= nil then return end
    local v = Wheels.own(rec, body:getX(), body:getY())
    if v == nil then return end
    local d2 = Car.near2(v:getX(), v:getY())
    if d2 ~= nil and d2 < Car.UNSEEN * Car.UNSEEN then return end
    if HN.Drive.playerAboard(v) or HN.Ride.takenBy(v, 0, nil) ~= nil then return end
    for id in pairs(HN.Ride.on) do if HN.Ride.cars[id] == v then return end end
    local x, y = v:getX(), v:getY()
    rec.car = Car.take(v)
    rec.car.x, rec.car.y = math.floor(x), math.floor(y)
    Wheels.claimed[rec.carId] = nil
    rec.carId = nil
end

Wheels.PUT = 25
function Wheels.onLane(route, x, y, z)
    local p, Cars = route.lane, HN.Cars
    if p == nil or #p < 4 then return nil end
    local done, i = 0, 1
    for _, at in ipairs({ 0, 6, 12, 18 }) do
        while i < #p / 2 do
            local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
            local l = math.sqrt(HN.dist2(ax, ay, bx, by))
            if done + l > at + 0.01 then
                local k = (at - done) / l
                local sx, sy = ax + (bx - ax) * k, ay + (by - ay) * k
                if HN.dist2(sx, sy, x, y) > Wheels.PUT * Wheels.PUT then return nil end
                local free = true
                for ox = -1, 1 do for oy = -1, 1 do if Cars.ground(math.floor(sx) + ox, math.floor(sy) + oy, z) == "no" then free = false end end end
                if free then
                    local out = { sx, sy }
                    if l * (1 - k) < 1 and i + 1 < #p / 2 then i = i + 1 end
                    for q = i + 1, #p / 2 do out[#out + 1], out[#out + 2] = p[q * 2 - 1], p[q * 2] end
                    out.exact, out.len, out.lane = true, route.len, p
                    return out
                end
                break
            end
            done, i = done + l, i + 1
        end
    end
    return nil
end

Wheels.CALL_BACK = 120
function Wheels.callLane(w, z)
    local Cars = HN.Cars
    local route = Cars.streets ~= nil and Cars.streets(w.hx, w.hy, w.x, w.y) or nil
    local p = route ~= nil and route.lane or nil
    if p == nil or #p < 4 then return nil end
    local gone, bx, by, bh = 0, nil, nil, nil
    for i = #p / 2, 2, -1 do
        local ax, ay, cx, cy = p[i * 2 - 1], p[i * 2], p[i * 2 - 3], p[i * 2 - 2]
        local l = math.sqrt(HN.dist2(ax, ay, cx, cy))
        for k = 0, l, 3 do
            if gone + k > Wheels.CALL_BACK then return bx, by, bh end
            local x, y = ax + (cx - ax) * k / math.max(0.01, l), ay + (cy - ay) * k / math.max(0.01, l)
            if HN.RT.edgeDist(x, y) < HN.Drive.EDGE + 6 then return bx, by, bh end
            local d2 = Car.near2(x, y)
            if d2 == nil or d2 >= Car.UNSEEN * Car.UNSEEN then
                local free = true
                for ox = -1, 1 do for oy = -1, 1 do if Cars.ground(math.floor(x) + ox, math.floor(y) + oy, z) == "no" then free = false end end end
                if free then bx, by, bh = x, y, math.atan2(ay - cy, ax - cx) end
            end
        end
        gone = gone + l
    end
    return bx, by, bh
end

function Wheels.built(rec, body)
    if not Wheels.ON then return end
    local Drive, Ride = HN.Drive, HN.Ride
    local st = HN.RT.walkState(rec.id)
    if rec.car == nil then
        if HN.CarTrips ~= nil and HN.tryOnce("wheels.seat", HN.CarTrips.seat, rec, body, st) == true then return end
        local p = rec.party
        local lead = p ~= nil and p.lost == nil and Store.get(p.w) or nil
        local v = lead ~= nil and lead.ride ~= nil and lead.ride.drv and Ride.cars[lead.id] or nil
        if v ~= nil and rec.ride == nil and HN.dist2(v:getX(), v:getY(), body:getX(), body:getY()) <= Wheels.PUT * Wheels.PUT then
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
    local boot = d.haul ~= nil
    local route = trip and rec.ride == nil and Wheels.route(rec, x, y) or nil
    local onLane = nil
    if route ~= nil and route.exact then
        onLane = HN.tryOnce("wheels.onLane", Wheels.onLane, route, x, y, rec.z or 0)
        if onLane ~= nil then x, y, hd = onLane[1], onLane[2], math.atan2(onLane[4] - onLane[2], onLane[3] - onLane[1]) end
    end
    local w = not trip and rec.ride == nil and rec.vis ~= nil and HN.Visit ~= nil and HN.Visit.all()[rec.vis.id] or nil
    if w ~= nil and w.leg == "in" and not w.parked and HN.Cars.way ~= nil then
        local lx, ly, lh = HN.tryOnce("wheels.callLane", Wheels.callLane, w, rec.z or 0)
        if lx ~= nil then x, y, hd = lx, ly, lh end
    end
    local v = Car.put(d, x, y, rec.z or 0, hd)
    if v == nil then return end
    if boot then rec.carBoot = true end
    rec.car = nil
    rec.carId = v:getSqlId()
    Wheels.claimed[rec.carId] = rec.id
    HN.log(Store.fullName(rec) .. "'s car stands at " .. math.floor(x) .. "," .. math.floor(y) .. " again")
    rec.carAt, rec.carS = { x = math.floor(x), y = math.floor(y) }, rec.carS or d.s
    if rec.vis ~= nil and HN.CarTrips ~= nil and HN.tryOnce("wheels.visit", HN.CarTrips.built, rec, body, st, v) == true then return end
    if trip and rec.ride == nil then
        local tv = rec.tv
        local path = onLane or route or (Wheels.way(rec, v:getX(), v:getY()))
        if tv.byCar == nil then
            local _, len = Wheels.way(rec, v:getX(), v:getY())
            local o = Wheels.tripO(rec, st, v, len, tv, HN.now())
            local short = Wheels.short(rec, o)
            tv.byCar, tv.short = true, short > 0 and short < len and short or nil
        end
        st.carIn = v
        local c = Drive.take(body, rec, st, v, Wheels.endAt(path, tv, tv.short), nil, tv.why)
        st.carIn = nil
        if c ~= nil then c.trip, c.loose = tv, Drive.LOOSE end
    end
end

if Events ~= nil and Events.OnEnterVehicle ~= nil then
    Events.OnEnterVehicle.Add(function(player)
        HN.tryOnce("wheels.yours", function()
            local v = player ~= nil and player:getVehicle() or nil
            if v ~= nil and Wheels.claimed[v:getSqlId()] == nil then v:getModData().hnYours = true end
        end)
    end)
end


return Wheels
