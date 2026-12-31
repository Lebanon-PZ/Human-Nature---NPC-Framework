local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Dice = require "HumanNature/HN_Dice"
local Carry = require "HumanNature/HN_Carry"
local Car = require "HumanNature/HN_Car"
local Wheels = require "HumanNature/HN_Wheels"
local Worth = require "HumanNature/HN_CarWorth"
require "HumanNature/HN_Ride"
require "HumanNature/HN_Sound"
require "HumanNature/HN_Flee"
require "HumanNature/HN_Goals"
require "HumanNature/HN_Paper"
require "HumanNature/HN_Larder"

local Cars = {}
HN.Cars = Cars

Cars.ON = true
Cars.LINE, Cars.GREY = 16, 5
Cars.FAR = 0.08
Cars.FAR_MOST = 300
Cars.FAR_EMPTY = 150
Cars.FOLK = 4
Cars.SHORT = 12
Cars.HOME = 9
Cars.ERRAND = 8
Cars.OUT = 8
Cars.NOISE = 8
Cars.CAUTION = 0.12
Cars.SCORE, Cars.MOST = 14, 26
Cars.REST_MIN = 90
Cars.NO_MIN = 1440
Cars.LOOK_MS = 6000
Cars.EYE_MS = 45000
Cars.SNAP_MS = 5000
Cars.KNOWN = 6
Cars.NEAR = 4
Cars.GET_S = 150
Cars.TRIES = 3
Cars.GOOD, Cars.MAYBE, Cars.TANK, Cars.WALK = 30, 12, 10, 0.12
Cars.HOME_NEAR = 14
Cars.PARK_R = 12
Cars.PARK_DOOR = 3
Cars.PARK_ROOM = 2
Cars.LAWN = 6
Cars.FLEE_REACH = 35
Cars.FLEE_GAIN = 0.6
Cars.FLEE_DOOR = 3
Cars.FLEE_FAR = 180
Cars.FLEE_S = 25
Cars.FLEE_EACH = 2
Cars.FLEE_FEW, Cars.FLEE_FEW_COST = 5, 5
Cars.FLEE_WALK = 0.4
Cars.RUN = { 150, 350 }
Cars.RUN_LEAST = 0.25
Cars.RUN_SCORE = { 8, 24 }
Cars.RUN_FROM, Cars.RUN_TO = 7, 15
Cars.RUN_STAY = { 120, 240 }
Cars.RUN_REST = 240
Cars.BOOT_R = 80
Cars.BOOT_SCORE = { 11, 12 }
Cars.BOOT_FULL = 0.6
Cars.BOOT_KG = 40
Cars.BOOT_FAR = 0.1
Cars.ABOUT = { town = 4, road = 1.5, wild = 0.3 }
Cars.GOES_KEY, Cars.GOES_WIRE = 0.06, 0.25
Cars.WHEEL = 5
Cars.TYRE = 60
Cars.TAKEN = 0.8
Cars.CLAIM_R = 80
Cars.CLAIM_TRIES = 12
Cars.SETTLE_MS = 5000
Cars.SCRIPTS = { "Base.CarNormal", "Base.SmallCar", "Base.CarStationWagon", "Base.PickUpVan", "Base.PickUpTruck", "Base.SUV" }
Cars.ENGINE_MS = 60000
Cars.HIDE = { base = 0, caution = 0.3, alone = 6, near = 10, hurt = 0.15 }
Cars.LOOK = { base = 0, alone = 5, short = 12, kind = 0.12, nerve = 0.1 }
Cars.WAIT = { base = -8, temper = 0.2, unkind = 0.25, short = 8 }
Cars.ENGINE_GREY = 4
Cars.LOOK_FAR = 30
Cars.ENGINE_QUIET_MS = 40000
Cars.more = nil
Cars.changed = nil
Cars.count = { claimed = 0, parked = 0, given = 0, paper = 0, settled = 0, fell = 0, heard = 0, fled = 0, runs = 0, boot = 0 }
Cars.last = nil

local floor, sqrt, min, max = math.floor, math.sqrt, math.min, math.max
local function did(rec, what, more)
    Cars.last = { id = rec ~= nil and rec.id or nil, what = what, more = more }
    if Cars.changed ~= nil then HN.tryOnce("cars.changed", Cars.changed, rec, what, more) end
end
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function minutes() return HN.Places ~= nil and HN.Places.now() or 0 end

function Cars.mates(rec)
    local out = { rec }
    local l = rec.hh ~= nil and HN.House ~= nil and HN.House.members(rec.hh) or nil
    for i = 1, l ~= nil and #l or 0 do
        local o = Store.get(l[i])
        if o ~= nil and o.id ~= rec.id then out[#out + 1] = o end
    end
    return out
end

function Cars.holder(rec)
    if rec.carId ~= nil or rec.car ~= nil then return rec end
    if rec.hh == nil then return nil end
    local l = Cars.mates(rec)
    for i = 2, #l do
        if l[i].carId ~= nil or l[i].car ~= nil then return l[i] end
    end
    return nil
end

function Cars.hand(from, to)
    if from == nil or to == nil or from == to then return end
    to.carId, to.car, to.carAt, to.carS = from.carId, from.car, from.carAt, from.carS
    to.carNeed, to.carK = from.carNeed, from.carK
    from.carId, from.car, from.carAt, from.carNeed = nil, nil, nil, nil
    if to.carId ~= nil then Wheels.claimed[to.carId] = to.id end
    if HN.CarKeys ~= nil then
        local v = to.carId ~= nil and Cars.find(to.carId) or nil
        local kid = v ~= nil and v:getKeyId() or (to.car ~= nil and to.car.keyId) or nil
        if kid ~= nil then HN.tryOnce("cars.key", HN.CarKeys.give, from, to, kid) end
    end
end

function Cars.want(rec, o)
    local p = {}
    p.far = min(o.far or 0, Cars.FAR_MOST) * Cars.FAR
    p.folk = min(4, max(0, (o.folk or 1) - 1)) * Cars.FOLK
    p.short = (o.short or 0) * Cars.SHORT
    p.home = o.home and Cars.HOME or 0
    p.errand = (o.errand or 0) * Cars.ERRAND
    p.out = (o.dead or 0) * Cars.OUT
    p.noise = (o.dead or 0) * Cars.NOISE * (0.5 + pe(rec, "caution") / 100)
    p.caution = max(0, pe(rec, "caution") - 50) * Cars.CAUTION
    local v = p.far + p.folk + p.short + p.home + p.errand + p.out - p.noise - p.caution
    if Cars.more ~= nil then v = v + (HN.tryOnce("cars.more", Cars.more, rec, o) or 0) end
    return v, p
end

function Cars.needs(rec, nowMin)
    local Places, Stock, News, Roads = HN.Places, HN.Stock, HN.News, HN.Roads
    local h = rec.home
    local x, y = h ~= nil and h.x or rec.x, h ~= nil and h.y or rec.y
    local far = 0
    if Places ~= nil then
        local f = Places.known(rec, "food", nowMin, x, y)
        if f ~= nil then far = sqrt(HN.dist2(x, y, f.x, f.y)) end
    end
    if rec.gNo ~= nil and rec.gNo.stock ~= nil and nowMin < rec.gNo.stock then far = max(far, Cars.FAR_EMPTY) end
    if (rec.tvE or 0) > 0 then far = max(far, Cars.FAR_EMPTY) end
    local errand = 0
    if News ~= nil and News.best(rec, "food", nowMin, function(p) return HN.dist2(p.x, p.y, x, y) > 160 * 160 end) ~= nil then errand = 1 end
    return { far = far, folk = #Cars.mates(rec), short = Stock ~= nil and Stock.short(rec) or 0, home = h ~= nil, errand = errand,
        dead = Roads ~= nil and HN.tryOnce("cars.dead", Roads.dead, x, y) or 0 }
end

function Cars.wants(rec, st, nowMin)
    local v, p = Cars.want(rec, Cars.needs(rec, nowMin))
    return Grey.over(rec, st, "cars.want", v - Cars.LINE, Cars.GREY, HN.now()), v, p
end

local snap, snapAt = {}, nil
function Cars.snapshot(now)
    if snapAt ~= nil and now - snapAt < Cars.SNAP_MS and now >= snapAt then return snap end
    snapAt = now
    local n = 0
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it["next"](it)
        n = n + 1
        local e = snap[n]
        if e == nil then
            e = {}
            snap[n] = e
        end
        e.v, e.id, e.x, e.y, e.z = v, v:getSqlId(), v:getX(), v:getY(), floor(v:getZ())
    end
    for i = #snap, n + 1, -1 do snap[i] = nil end
    return snap
end
function Cars.forget() snapAt = nil end

function Cars.find(id, now)
    if id == nil then return nil end
    local l = Cars.snapshot(now or HN.now())
    for i = 1, #l do
        if l[i].id == id and not l[i].v:isRemovedFromWorld() then return l[i].v end
    end
    return nil
end

local function entry(rec, id, x, y)
    local l = rec.cars
    for i = 1, l ~= nil and #l or 0 do
        if (id ~= nil and l[i].id == id) or (l[i].id == nil and HN.dist2(l[i].x, l[i].y, x, y) <= 36) then return l[i], i end
    end
    return nil
end

function Cars.note(rec, id, x, y, nowMin)
    local e = entry(rec, id, x, y)
    if e == nil then
        rec.cars = rec.cars or {}
        e = { id = id }
        rec.cars[#rec.cars + 1] = e
        while #rec.cars > Cars.KNOWN do
            local worst, wi = nil, nil
            for i = 1, #rec.cars - 1 do
                local c = rec.cars[i]
                local w = (c.l and not c.ok and 0 or 100000) + (c.at or 0)
                if worst == nil or w < worst then worst, wi = w, i end
            end
            table.remove(rec.cars, wi)
        end
    end
    e.id, e.x, e.y, e.at = id or e.id, floor(x), floor(y), nowMin
    return e
end

function Cars.judge(rec, e, v, nowMin)
    local ok, how = HN.Drive.goes(v, rec)
    local tank = v:getPartById("GasTank")
    e.l, e.ok, e.why = true, ok == true, how
    e.f = tank ~= nil and floor(tank:getContainerContentAmount() / max(1, tank:getContainerCapacity()) * 100) / 100 or 0
    e.x, e.y, e.at = floor(v:getX()), floor(v:getY()), nowMin
    local off, flat = Car.wheels(v)
    e.wo, e.wf = off > 0 and off or nil, flat > 0 and flat or nil
    if not e.ok then e.no = nowMin + Cars.NO_MIN end
    e.k = Worth.facts(v, true)
    e.kid = (how == "key" or how == "locked") and not e.ok and v:getKeyId() or nil
    return e.ok, how
end

function Cars.look(body, rec, st, now)
    local x, y, z = body:getX(), body:getY(), floor(body:getZ())
    local l = Cars.snapshot(now)
    local r2, near2, nowMin = Wheels.SEES * Wheels.SEES, Cars.NEAR * Cars.NEAR, nil
    for i = 1, #l do
        local c = l[i]
        local d2 = HN.dist2(c.x, c.y, x, y)
        if c.z == z and d2 <= r2 and c.id ~= rec.carId then
            local e = entry(rec, c.id, c.x, c.y)
            if e == nil or d2 <= near2 and not e.l then
                nowMin = nowMin or minutes()
                local v = c.v
                if not v:isRemovedFromWorld() and Cars.may(rec, v) and Wheels.claimed[c.id] == nil
                    and tostring(LosUtil.lineClear(getCell(), floor(x), floor(y), z, floor(c.x), floor(c.y), z, false)) ~= "Blocked" then
                    if e == nil then
                        e = Cars.note(rec, c.id, c.x, c.y, nowMin)
                        e.k = Worth.facts(v, false)
                        if v:isBurntOrSmashed() then e.l, e.ok, e.why, e.no = true, false, "wreck", nowMin + 100 * Cars.NO_MIN
                        elseif HN.Goals ~= nil then HN.Goals.news(rec.id) end
                    end
                    if d2 <= near2 and not e.l then
                        if Cars.judge(rec, e, v, nowMin) and HN.News ~= nil then HN.News.note(rec, "car", c.x, c.y) end
                    end
                end
            end
        end
    end
end

function Cars.pick(rec, x, y, nowMin, taken, job, folk, old, add)
    local best, bs = nil, nil
    local l = rec.cars
    for i = 1, l ~= nil and #l or 0 do
        local e = l[i]
        if (e.no == nil or nowMin >= e.no) and not (e.l and not e.ok) and not (taken ~= nil and e.id ~= nil and taken(e.id)) then
            local s = (e.l and e.wo == nil and Cars.GOOD or Cars.MAYBE) - ((e.wo or 0) + (e.wf or 0)) * Cars.WHEEL + (e.f or 0.3) * Cars.TANK - sqrt(HN.dist2(x, y, e.x, e.y)) * Cars.WALK
            local gain = nil
            if old ~= nil then
                gain = e.k ~= nil and Worth.better(rec, e.k, old, folk or 1, add) or -1
                if gain <= 0 then s = 0 end
            end
            if s > 0 then
                if e.k ~= nil then s = s + max(0, 12 + (gain or Worth.sum(rec, e.k, job or "own", folk or 1))) end
                if bs == nil or s > bs then best, bs = e, s end
            end
        end
    end
    return best, bs
end

function Cars.join()
    local News, Travel = HN.News, HN.Travel
    if News ~= nil and not News.carsJoined then
        News.carsJoined = true
        News.kinds.car = { stale = 3 * 1440, worth = 2, bend = "place" }
        News.kinds.engine = { stale = 720, worth = 4, bend = "place" }
        News.words.car = function(p, place) return "There is a car that still runs " .. place .. "." end
        News.words.engine = function(p, place, ago) return "Somebody was driving a car " .. place .. ", " .. ago .. (p.tx ~= nil and ". It went " .. News.way(p.x, p.y, p.tx, p.ty) or "") .. "." end
        local learnt = News.learnHook
        News.learnHook = function(rec, p)
            if learnt ~= nil then learnt(rec, p) end
            if p.k == "car" and p.by ~= nil and Cars.ON then Cars.note(rec, nil, p.x, p.y, p.at or 0) end
        end
    end
    local Stock = HN.Stock
    if Stock ~= nil and Stock.weigh ~= nil and not Stock.carsJoined then
        Stock.carsJoined = true
        local weigh = Stock.weigh
        Stock.weigh = function(rec, st, item)
            local e, v = weigh(rec, st, item)
            if e ~= nil and Cars.tyre(rec, e.t) then return e, max(v or 0, Cars.TYRE) end
            return e, v
        end
    end
    if Travel ~= nil and not Travel.carsJoined then
        Travel.carsJoined = true
        local there = Travel.there
        Travel.there = function(rec, tv, now)
            there(rec, tv, now)
            local t = rec.tv
            if tv.car and t ~= nil and t.st == "stay" then
                t.car, t.kind = true, tv.kind
                t.til = min(t.til, now + Cars.RUN_STAY[1] + (Cars.RUN_STAY[2] - Cars.RUN_STAY[1]) * Dice.next01(rec, "cars.stay"))
            end
        end
    end
    Cars.joined = News ~= nil and Travel ~= nil
end

function Cars.park(tx, ty, probe, o)
    o = o or {}
    local r, door = o.r or Cars.PARK_R, o.door or Cars.PARK_DOOR
    local cx, cy = tx, ty
    if (o.short or 0) > 0 and o.fx ~= nil then
        local dx, dy = o.fx - tx, o.fy - ty
        local d = sqrt(dx * dx + dy * dy)
        if d > 1 then cx, cy = floor(tx + dx / d * min(o.short, d)), floor(ty + dy / d * min(o.short, d)) end
    end
    local seen = {}
    local function at(x, y)
        local k = x * 65536 + y
        local v = seen[k]
        if v == nil then
            v = probe(x, y) or "no"
            seen[k] = v
        end
        return v
    end
    local best, bx, by, bk = nil, nil, nil, nil
    for ring = 0, r do
        for dy = -ring, ring do
            for dx = -ring, ring do
                if max(math.abs(dx), math.abs(dy)) == ring then
                    local x, y = cx + dx, cy + dy
                    local k = at(x, y)
                    if k ~= "no" and HN.dist2(x, y, tx, ty) >= door * door then
                        local room = true
                        local pr = o.room or Cars.PARK_ROOM
                        for ny = -pr, pr do for nx = -pr, pr do if room and at(x + nx, y + ny) == "no" then room = false end end end
                        if room then
                            local s = sqrt(HN.dist2(x, y, cx, cy)) + (k == "street" and 0 or Cars.LAWN)
                            if best == nil or s < best then best, bx, by, bk = s, x, y, k end
                        end
                    end
                end
            end
        end
        if best ~= nil and ring + 1 > best then break end
    end
    return bx, by, bk
end

function Cars.ground(x, y, z)
    local Solid = HN.Solid
    local sq = getCell():getGridSquare(x, y, z or 0)
    if sq == nil or not sq:isOutside() or sq:isVehicleIntersecting() then return "no" end
    local k, w, n, slow, road = Solid.at(x, y, z or 0)
    if k ~= nil or w or n or slow then return "no" end
    return road and "street" or "ground"
end

function Cars.parkAt(tx, ty, z, short, fx, fy)
    if getCell():getGridSquare(tx, ty, z or 0) == nil then return nil end
    local x, y, k = Cars.park(tx, ty, function(x2, y2) return Cars.ground(x2, y2, z) end, { short = short, fx = fx, fy = fy })
    if x == nil and HN.Roads ~= nil then
        local rx, ry = HN.Roads.nearRoad(tx, ty, 2)
        if rx ~= nil and getCell():getGridSquare(rx, ry, z or 0) ~= nil and Cars.ground(rx, ry, z) ~= "no" then return rx, ry, "street" end
    end
    return x, y, k
end

Cars.ST_LEAST = 60
Cars.ST_FROM, Cars.ST_END = 60, 90
Cars.ST_ROUND, Cars.ST_MORE = 3, 200
function Cars.streets(ax, ay, bx, by, via)
    local St = HN.Streets
    if St == nil then return nil end
    return HN.tryOnce("cars.streets", function()
        local out, lane, len, x, y, first = nil, nil, 0, ax, ay, nil
        local pts = {}
        for i = 1, via ~= nil and #via or 0 do pts[i] = via[i] end
        pts[#pts + 1], pts[#pts + 2] = bx, by
        for i = 1, #pts, 2 do
            local w = St.plan(x, y, pts[i], pts[i + 1])
            if w.done or w.sd > Cars.ST_FROM or i == #pts - 1 and HN.dist2(w.ex, w.ey, bx, by) > Cars.ST_END * Cars.ST_END then return nil end
            while not St.work(w) do end
            if w.path ~= nil then
                len = len + w.len
                if out == nil then
                    first, lane = w, {}
                    out = St.from(w, ax, ay)
                    for k = 1, #w.path do lane[k] = w.path[k] end
                    out.onto = select(2, St.from(w, ax, ay))
                else
                    for k = HN.dist2(out[#out - 1], out[#out], w.path[1], w.path[2]) < 4 and 3 or 1, #w.path do out[#out + 1], lane[#lane + 1] = w.path[k], w.path[k] end
                end
                x, y = w.ex, w.ey
            elseif i == #pts - 1 then return nil end
        end
        if out == nil or #out < 4 or via == nil and len > Cars.ST_ROUND * sqrt(HN.dist2(ax, ay, bx, by)) + Cars.ST_MORE then return nil end
        out.exact, out.len, out.lane = true, len, lane
        return out
    end)
end

function Cars.way(ax, ay, bx, by)
    local p = { ax, ay }
    if HN.dist2(ax, ay, bx, by) > Cars.ST_LEAST * Cars.ST_LEAST then
        local q = Cars.streets(ax, ay, bx, by)
        if q ~= nil then
            q.park = { x = bx, y = by, at = true }
            return q
        end
    end
    local j = HN.Roads ~= nil and sqrt(HN.dist2(ax, ay, bx, by)) > 40 and HN.tryOnce("cars.route", HN.Roads.route, floor(ax), floor(ay), floor(bx), floor(by)) or nil
    if j ~= nil and j.path ~= nil and not j.straight then
        for i = 3, #j.path - 2, 2 do p[#p + 1], p[#p + 2] = j.path[i] + 0.5, j.path[i + 1] + 0.5 end
    end
    p[#p + 1], p[#p + 2] = bx + 0.5, by + 0.5
    return p
end

function Cars.lookWheels(rec, v)
    local _, _, types = Car.wheels(v)
    rec.carNeed = types
end
function Cars.tyre(rec, t)
    if not Cars.ON or (rec.carNeed == nil and rec.hh == nil) then return false end
    local h = Cars.holder(rec)
    return h ~= nil and h.carNeed ~= nil and h.carNeed[t] == true
end
function Cars.wantsItem(rec, st, item)
    local t = item ~= nil and item:getFullType() or nil
    if t == nil or (rec.carNeed == nil and string.find(t, "Tire", 1, true) == nil) then return false end
    return Cars.tyre(rec, t)
end
Carry.wantHooks[#Carry.wantHooks + 1] = Cars.wantsItem

function Cars.may(rec, v)
    if HN.CarTheft ~= nil then return HN.CarTheft.free(rec, v) end
    return v:getModData().hnYours ~= true
end
function Cars.claim(rec, v, how)
    local id = v:getSqlId()
    if HN.CarTheft ~= nil then HN.tryOnce("cars.took", HN.CarTheft.took, rec, v) end
    HN.tryOnce("cars.wheels", Cars.lookWheels, rec, v)
    rec.carId, rec.car = id, nil
    Wheels.claimed[id] = rec.id
    rec.carAt = { x = floor(v:getX()), y = floor(v:getY()) }
    rec.carS = tostring(v:getScriptName())
    rec.carK = Worth.facts(v, true)
    local _, i = entry(rec, id, rec.carAt.x, rec.carAt.y)
    if i ~= nil then table.remove(rec.cars, i) end
    Cars.count.claimed = Cars.count.claimed + 1
    HN.log(name(rec) .. " has a car now (" .. rec.carS .. ", started by " .. tostring(how) .. ")")
    if HN.proof ~= nil then HN.proof("car claimed", rec, rec.carS .. ", " .. tostring(how)) end
    did(rec, "claimed", id)
end

function Cars.giveUp(rec, why, v)
    local id = rec.carId
    if id ~= nil then Wheels.claimed[id] = nil end
    local at = rec.carAt
    rec.carId, rec.carAt, rec.carNeed = nil, nil, nil
    if at ~= nil and why ~= "gone" then
        local nowMin = minutes()
        local e = Cars.note(rec, id, at.x, at.y, nowMin)
        e.l, e.ok, e.why, e.no = true, false, why, nowMin + Cars.NO_MIN
    end
    Cars.count.given = Cars.count.given + 1
    HN.log(name(rec) .. " gives the car up: " .. tostring(why))
    if HN.proof ~= nil then HN.proof("car given up", rec, tostring(why)) end
    did(rec, "given", why)
end

Cars.MISS, Cars.MOVED = 10, 12
function Cars.missing(body, rec, now)
    local h = Cars.holder(rec)
    if h == nil or h.carId == nil or h.carAt == nil or h.ride ~= nil then return false end
    local x, y, z = body:getX(), body:getY(), floor(body:getZ())
    if z ~= 0 or HN.dist2(h.carAt.x + 0.5, h.carAt.y + 0.5, x, y) > Cars.MISS * Cars.MISS then return false end
    local v = Cars.find(h.carId, now)
    if v == nil then Cars.forget() v = Cars.find(h.carId, now) end
    if v ~= nil and not v:isBurntOrSmashed() and HN.dist2(v:getX(), v:getY(), h.carAt.x + 0.5, h.carAt.y + 0.5) <= Cars.MOVED * Cars.MOVED then return false end
    if v ~= nil and HN.Drive.of(v) ~= nil then return false end
    if tostring(LosUtil.lineClear(getCell(), floor(x), floor(y), z, h.carAt.x, h.carAt.y, z, false)) == "Blocked" then return false end
    local wreck = v ~= nil and v:isBurntOrSmashed()
    Cars.giveUp(h, wreck and "wreck" or "gone")
    if HN.Talk ~= nil then HN.tryOnce("cars.say", HN.Talk.say, rec.id, body, wreck and "Look at the car. That's done for." or "The car's gone. Somebody took it.") end
    return true
end

function Cars.left(rec)
    if rec == nil or (rec.carId == nil and rec.car == nil) then return end
    local v = rec.carId ~= nil and Cars.find(rec.carId) or nil
    if v ~= nil then rec.carAt = { x = floor(v:getX()), y = floor(v:getY()) } end
    local l = Cars.mates(rec)
    for i = 2, #l do
        if l[i].carId == nil and l[i].car == nil and (rec.car == nil or HN.RT.bodies[l[i].id] == nil) then
            Cars.hand(rec, l[i])
            HN.log(name(l[i]) .. " has the car of " .. name(rec) .. " now")
            return
        end
    end
    if rec.carId ~= nil then Wheels.claimed[rec.carId] = nil
    elseif rec.car.claim == nil and rec.x ~= nil then Car.leave(rec.car, rec.car.x or rec.x, rec.car.y or rec.y, rec.z or 0) end
    rec.carId, rec.car, rec.carAt = nil, nil, nil
end
do
    local remove = Store.remove
    Store.remove = function(id)
        HN.tryOnce("cars.left", Cars.left, Store.get(id))
        return remove(id)
    end
end

local function nightNow() return HN.Paper ~= nil and HN.Paper.isNight(HN.hourOfDay()) end
local function freeToGo(rec, st)
    return st ~= nil and not st.asleep and rec.ride == nil and rec.party == nil and rec.held == nil and rec.tv == nil
end

local function taken(rec)
    return function(id) return Wheels.claimed[id] ~= nil and Wheels.claimed[id] ~= rec.id end
end
function Cars.ownKind(h)
    if h == nil then return nil end
    if h.car ~= nil then return Worth.paper(h.car) end
    return h.carK or Worth.byName(h.carS)
end
function Cars.upgrade(rec, x, y, nowMin)
    local h = Cars.holder(rec)
    local old = Cars.ownKind(h)
    if old == nil or rec.cars == nil then return nil end
    local l = Cars.mates(rec)
    local folk, seats = #l, 0
    for i = 1, folk do if l[i].carId ~= nil or l[i].car ~= nil then seats = seats + (Cars.ownKind(l[i]).s or 4) end end
    local add = rec ~= h
    if add and folk <= seats then return nil end
    if add then old = { s = seats } end
    local e = Cars.pick(rec, x, y, nowMin, taken(rec), "own", folk, old, add)
    return e, add, h
end

function Cars.getScore(rec, st, nowMin, x, y)
    if not Cars.ON or not Wheels.ON or not freeToGo(rec, st) or nightNow() then return 0 end
    if rec.gNo ~= nil and rec.gNo.getcar ~= nil and nowMin < rec.gNo.getcar then return 0 end
    if Cars.holder(rec) ~= nil then
        if rec.cars == nil or Cars.upgrade(rec, x, y, nowMin) == nil then return 0 end
        return Cars.SCORE - 3
    end
    local yes, v = Cars.wants(rec, st, nowMin)
    st.carsWant = yes
    if not yes or Cars.pick(rec, x, y, nowMin, taken(rec), "own", #Cars.mates(rec)) == nil then return 0 end
    local l = Cars.mates(rec)
    for i = 2, #l do
        local s = HN.RT.walk[l[i].id]
        if s ~= nil and s.goal ~= nil and s.goal.name == "getcar" then return 0 end
    end
    return min(Cars.MOST, Cars.SCORE + (v - Cars.LINE) * 0.5)
end

local function rest(rec, nowMin)
    rec.gNo = rec.gNo or {}
    rec.gNo.getcar = nowMin + Cars.REST_MIN
end

function Cars.getStep(body, rec, st, g, now)
    local Drive, Ride, Goals = HN.Drive, HN.Ride, HN.Goals
    local nowMin = minutes()
    local x, y = body:getX(), body:getY()
    if g.n == "home" then return "has brought a car home" end
    if Cars.holder(rec) ~= nil and not g.swap then
        local e, add, h = Cars.upgrade(rec, x, y, nowMin)
        if e == nil then return "has a car now" end
        g.swap, g.add, g.old = true, add, h
    end
    if g.n == "mend" then
        if HN.CarJobs ~= nil and HN.CarJobs.on[rec.id] ~= nil then return nil end
        g.n = "go"
    end
    if g.e == nil then
        if g.swap then g.e = Cars.upgrade(rec, x, y, nowMin) else g.e = Cars.pick(rec, x, y, nowMin, taken(rec), "own", #Cars.mates(rec)) end
        if g.e == nil or (g.looked or 0) >= Cars.TRIES then
            rest(rec, nowMin)
            return (g.looked or 0) > 0 and "finds no car that will go for them" or "knows of no car worth a look"
        end
        g.n, g.from, g.goAt = "go", now, nil
    end
    local e = g.e
    local v = Cars.find(e.id, now)
    if v == nil and e.id ~= nil and HN.dist2(x, y, e.x + 0.5, e.y + 0.5) <= 15 * 15 then
        Cars.forget()
        v = Cars.find(e.id, now)
    end
    if v == nil then
        if HN.dist2(x, y, e.x + 0.5, e.y + 0.5) <= 15 * 15 or getCell():getGridSquare(e.x, e.y, 0) == nil or now - g.from > Cars.GET_S * 1000 then
            e.no, g.e = nowMin + Cars.NO_MIN, nil
            if e.id == nil then Cars.look(body, rec, st, now) end
            return nil
        end
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
            g.goAt = now
            Goals.go(body, rec, st, g, e.x, e.y, 0)
        end
        return nil
    end
    if not Cars.may(rec, v) or taken(rec)(e.id) then
        e.no, g.e = nowMin + 100 * Cars.NO_MIN, nil
        return nil
    end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil or now - g.from > Cars.GET_S * 1000 then
        e.no, g.e = nowMin + Cars.NO_MIN, nil
        return nil
    end
    local tx, ty, vz = floor(dx), floor(dy), floor(v:getZ())
    if HN.dist2(x, y, tx + 0.5, ty + 0.5) > Ride.DOOR * Ride.DOOR then
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
            g.goAt = now
            Goals.go(body, rec, st, g, tx, ty, vz)
        end
        return nil
    end
    g.looked = (g.looked or 0) + 1
    local ok, how = Cars.judge(rec, e, v, nowMin)
    if not ok then
        local CJ = HN.CarJobs
        if CJ ~= nil and CJ.plan ~= nil and not g.mended then
            local steps = HN.tryOnce("cars.plan", CJ.plan, rec, st, v, false, how, now)
            if steps ~= nil and CJ.queue(body, rec, st, v, steps, nil) == true then
                g.n, g.mended, e.no, e.l = "mend", true, nil, nil
                return nil
            end
        end
        HN.log(name(rec) .. " looks at a car: it will not go (" .. tostring(how) .. ")")
        if HN.proof ~= nil then HN.proof("car looked at", rec, "will not go: " .. tostring(how)) end
        g.e = nil
        return nil
    end
    if Drive.enter ~= nil then
        local way = HN.tryOnce("cars.enter", Drive.enter, body, rec, st, v, 0, now)
        if way == "busy" then g.looked = g.looked - 1 return nil end
    end
    local swapped = g.swap and not g.add
    if g.swap then
        local h = Cars.holder(rec)
        if h == nil or Worth.better(rec, e.k, Cars.ownKind(h), #Cars.mates(rec), g.add) <= 0 then
            e.no, g.e = nowMin + Cars.NO_MIN, nil
            return nil
        end
        if swapped then
            if h.car ~= nil then return "keeps the car they have" end
            Cars.giveUp(h, "a better one")
        end
    end
    Cars.claim(rec, v, how)
    if HN.Talk ~= nil then HN.tryOnce("cars.say", HN.Talk.say, rec.id, body, swapped and "This is better than what we've got. We're taking it." or "This one runs. It's ours now.") end
    local h = rec.home
    if h ~= nil and HN.dist2(v:getX(), v:getY(), h.x, h.y) > Cars.HOME_NEAR * Cars.HOME_NEAR then
        local px, py = Cars.parkAt(h.x, h.y, 0, 0, v:getX(), v:getY())
        local c = px ~= nil and Drive.take(body, rec, st, v, Cars.way(v:getX(), v:getY(), px, py), nil, "home") or nil
        if c ~= nil then
            c.carHome, c.loose = true, Drive.LOOSE
            g.n = "home"
            return nil
        end
    end
    return "has found a car"
end

local over = HN.Drive ~= nil and HN.Drive.over or nil
function Cars.over(c, why)
    if over ~= nil then over(c, why) end
    local rec = Store.get(c.id)
    if rec == nil or c.v:isRemovedFromWorld() then return end
    if rec.carId ~= nil and rec.carId == c.v:getSqlId() then
        rec.carAt = { x = floor(c.v:getX()), y = floor(c.v:getY()) }
        HN.tryOnce("cars.wheels", Cars.lookWheels, rec, c.v)
        if c.carHome and why == "there" then
            Cars.count.parked = Cars.count.parked + 1
            if HN.proof ~= nil then HN.proof("car parked at home", rec, rec.carAt.x .. "," .. rec.carAt.y) end
            did(rec, "parked", rec.carAt)
        end
        if why == "wires" or (why == "engine" and HN.Drive.goes(c.v, rec, true) ~= true) then Cars.giveUp(rec, why, c.v) end
    elseif rec.carId == nil and (why == "dry" or why == "gone") then
        did(rec, "lost", why)
    end
end
if HN.Drive ~= nil then HN.Drive.over = Cars.over end

function Cars.at(rec, x, y)
    local h = Cars.holder(rec)
    if h == nil or h.carAt == nil or h.carId == nil or (h ~= rec and h.ride ~= nil) then return nil end
    return h.carAt, sqrt(HN.dist2(x, y, h.carAt.x, h.carAt.y)), h
end

function Cars.runScore(rec, st, nowMin, x, y)
    if not Cars.ON or not Wheels.ON or not freeToGo(rec, st) or HN.Travel == nil or not HN.Travel.free(rec) then return 0 end
    if rec.gNo == nil or rec.gNo.stock == nil or nowMin >= rec.gNo.stock then return 0 end
    if rec.gNo.run ~= nil and nowMin < rec.gNo.run then return 0 end
    local hour = HN.hourOfDay()
    if hour < Cars.RUN_FROM or hour >= Cars.RUN_TO then return 0 end
    local _, d = Cars.at(rec, x, y)
    if d == nil or d > Wheels.BACK then return 0 end
    local l = Cars.mates(rec)
    for i = 2, #l do
        local s = HN.RT.walk[l[i].id]
        if l[i].tv ~= nil or (s ~= nil and s.goal ~= nil and s.goal.name == "run") then return 0 end
    end
    local short = HN.Stock ~= nil and HN.Stock.short(rec) or 0
    if not Grey.over(rec, st, "cars.run", short - Cars.RUN_LEAST, 0.1, HN.now()) then return 0 end
    return min(Cars.MOST, Cars.RUN_SCORE[1] + Cars.RUN_SCORE[2] * short)
end

function Cars.runStep(body, rec, st, g, now)
    local Travel, News = HN.Travel, HN.News
    local nowMin = minutes()
    local x, y = floor(body:getX()), floor(body:getY())
    rec.gNo = rec.gNo or {}
    rec.gNo.run = nowMin + Cars.RUN_REST
    local told = News ~= nil and News.best(rec, "food", nowMin, function(p) return HN.dist2(p.x, p.y, x, y) > Cars.RUN[1] * Cars.RUN[1] end) or nil
    local tx, ty = nil, nil
    if told ~= nil then tx, ty = told.x, told.y
    else
        local far = Cars.RUN[1] + (Cars.RUN[2] - Cars.RUN[1]) * max(0, min(1, pe(rec, "nerve") / 100))
        tx, ty = Travel.ahead(rec, x, y, far, true, nil, nil, nowMin)
    end
    if tx == nil then return "knows of nowhere to drive to for supplies" end
    local dead = HN.Roads ~= nil and HN.tryOnce("cars.dead", HN.Roads.dead, tx, ty) or 0
    local how = Wheels.forMission(rec, "supply", tx, ty, 0, { fx = x, fy = y, dead = dead, deadAt = dead, now = now })
    if HN.proof ~= nil then HN.proof("supply run weighed", rec, (how.car and "by car" or "not worth the car") .. ", " .. floor(how.v) .. " points") end
    if not how.car then return "thinks better of driving out for supplies" end
    local tv = Travel.start(rec, "food", tx, ty, { back = rec.home ~= nil, o = told ~= nil and told.o or nil }, nowMin)
    tv.car, tv.kind = true, "supply"
    Cars.count.runs = Cars.count.runs + 1
    if HN.Talk ~= nil then HN.tryOnce("cars.say", HN.Talk.say, rec.id, body, "Nothing left round here. I'm taking the car out.") end
    did(rec, "run", { x = tx, y = ty })
    return "sets out for supplies with the car"
end

function Cars.room(v)
    local _, c = Car.boot(v)
    return c ~= nil and c:getCapacity() or nil
end
function Cars.bootOf(v)
    local p, c = Car.boot(v)
    return c, p
end

function Cars.load(body, rec, st, v)
    local c, part = Cars.bootOf(v)
    local Larder = HN.Larder
    if c == nil or Larder == nil then return 0 end
    local list = Larder.spare(rec, HN.Needs.now())
    local CJ = HN.CarJobs
    if CJ ~= nil and CJ.queue ~= nil and #list > 0 then
        local steps = {}
        for i = 1, #list do steps[i] = { "put", part, { e = list[i] } } end
        if CJ.queue(body, rec, st, v, steps, nil) == true then return #list, true end
    end
    local n = 0
    for i = 1, #list do
        local e = list[i]
        local w = (e.w or 0) + Carry.inside(e)
        if c:getCapacityWeight() + w <= c:getCapacity() then
            local item = Carry.make(e)
            if item ~= nil and Carry.drop(rec, e) then
                c:AddItem(item)
                n = n + 1
            end
        end
    end
    if n > 0 then
        c:setDrawDirty(true)
        v:getModData().hnBoot = true
        Carry.mood(rec, st)
        Cars.count.boot = Cars.count.boot + n
        HN.log(name(rec) .. " puts " .. n .. " thing(s) in the boot")
        if HN.proof ~= nil then HN.proof("boot loaded", rec, n .. " thing(s)") end
        did(rec, "loaded", n)
    end
    return n
end

function Cars.unload(body, rec, st, v)
    local c = Cars.bootOf(v)
    if c == nil then return 0 end
    local CJ = HN.CarJobs
    if CJ ~= nil and CJ.unload ~= nil and HN.tryOnce("cars.cjUnload", CJ.unload, body, rec, st, v) == true then return 1, true end
    local items, n = c:getItemsFromCategory("Food"), 0
    local take = {}
    for i = 0, items:size() - 1 do take[#take + 1] = items:get(i) end
    for i = 1, #take do
        local e = Carry.read(take[i])
        if e ~= nil and Carry.fits(rec, e) then
            c:DoRemoveItem(take[i])
            Carry.put(rec, e)
            n = n + 1
        end
    end
    if n < #take then st.bootLeft = true else st.bootLeft = nil v:getModData().hnBoot = nil end
    if n > 0 then
        c:setDrawDirty(true)
        Carry.touch(rec)
        HN.log(name(rec) .. " takes " .. n .. " thing(s) out of the boot")
        if HN.proof ~= nil then HN.proof("boot unloaded", rec, n .. " thing(s)") end
        did(rec, "unloaded", n)
    end
    return n
end

local function loadShare(rec)
    local lim = Carry.limit(rec)
    return lim > 0 and min(1, Carry.load(rec) / lim) or 0
end

function Cars.bootScore(rec, st, nowMin, x, y)
    if not Cars.ON or not Wheels.ON or st == nil or st.asleep or rec.ride ~= nil or HN.Larder == nil then return 0 end
    local at, d = Cars.at(rec, x, y)
    if at == nil or d > Cars.BOOT_R or d < 3 then return 0 end
    local h = rec.home
    if h ~= nil and HN.dist2(x, y, h.x, h.y) <= 4 * d * d then return 0 end
    local share = loadShare(rec)
    if share < Cars.BOOT_FULL then return 0 end
    local _, sum = HN.Larder.spare(rec, HN.Needs.now())
    if sum < HN.Larder.LEAST then return 0 end
    return max(0, Cars.BOOT_SCORE[1] + Cars.BOOT_SCORE[2] * share - Cars.BOOT_FAR * d)
end
function Cars.unbootScore(rec, st, nowMin, x, y)
    if not Cars.ON or not Wheels.ON or st == nil or st.asleep or rec.ride ~= nil or rec.home == nil or rec.tv ~= nil then return 0 end
    local at, d, h = Cars.at(rec, x, y)
    if at == nil or d > Cars.BOOT_R or not h.carBoot then return 0 end
    if HN.dist2(at.x, at.y, rec.home.x, rec.home.y) > Cars.BOOT_R * Cars.BOOT_R then return 0 end
    if loadShare(rec) >= 0.9 then return 0 end
    return max(0, Cars.BOOT_SCORE[1] + Cars.BOOT_SCORE[2] * 0.5 - Cars.BOOT_FAR * d)
end
function Cars.bootStep(body, rec, st, g, now)
    local at, _, h = Cars.at(rec, body:getX(), body:getY())
    local v = at ~= nil and Cars.find(h.carId, now) or nil
    if v == nil then
        if h ~= nil then h.carBoot = nil Cars.missing(body, rec, now) end
        return "cannot find the car"
    end
    if g.jobs then
        if HN.CarJobs ~= nil and HN.CarJobs.on[rec.id] ~= nil then return nil end
        return g.name == "boot" and "has put what they can spare in the boot" or "has been to the boot"
    end
    g.from = g.from or now
    local dx, dy = HN.Ride.doorSpot(v, 0)
    if dx == nil or now - g.from > Cars.GET_S * 1000 then return "cannot get to the car" end
    if HN.dist2(body:getX(), body:getY(), floor(dx) + 0.5, floor(dy) + 0.5) > HN.Ride.DOOR * HN.Ride.DOOR then
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
            g.goAt = now
            HN.Goals.go(body, rec, st, g, floor(dx), floor(dy), floor(v:getZ()))
        end
        return nil
    end
    if g.name == "boot" then
        local n, jobs = Cars.load(body, rec, st, v)
        if n > 0 then h.carBoot = true end
        if jobs then g.jobs = true return nil end
        return n > 0 and "has put " .. n .. " thing(s) in the boot" or "finds no room in the boot"
    end
    local n, jobs = Cars.unload(body, rec, st, v)
    if not st.bootLeft or n == 0 then h.carBoot = nil end
    if jobs then g.jobs = true return nil end
    return n > 0 and "takes " .. n .. " thing(s) in from the car" or "finds nothing to take in from the car"
end

function Cars.atDoor(body, rec, st, v, tv, now)
    if not Cars.ON or tv == nil or tv.why ~= "home" or st.doorAt == tv then return nil end
    st.doorAt = tv
    if loadShare(rec) < 0.3 then return nil end
    local n, jobs = Cars.load(body, rec, st, v)
    if n > 0 then rec.carBoot = true end
    return jobs == true and true or nil
end

function Cars.deadNear(st, now, x, y, r)
    local k, n, best = st.zk, 0, nil
    local Flee = HN.Flee
    if k == nil or Flee == nil then return 0, nil end
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS then
            local d2 = HN.dist2(x, y, k.x[s], k.y[s])
            if d2 <= r * r then n = n + 1 end
            if best == nil or d2 < best then best = d2 end
        end
    end
    return n, best ~= nil and sqrt(best) or nil
end

function Cars.fleeBy(rec, st, o, now)
    if o.car == nil or o.car > Cars.FLEE_REACH then return false end
    if o.deadCar ~= nil and o.deadCar - o.car * Cars.FLEE_GAIN < Cars.FLEE_DOOR then return false end
    local v = Wheels.weigh(rec, { tiles = Cars.FLEE_FAR, why = "danger", frac = o.frac or 0.5, need = Cars.FLEE_FAR * (HN.Drive ~= nil and HN.Drive.perTile() or 0.0005) / (o.cap or 45), folk = o.folk or 0, hop = false })
    v = v + (o.n or 0) * Cars.FLEE_EACH - (o.going and 0 or math.max(0, Cars.FLEE_FEW - (o.n or 0)) * Cars.FLEE_FEW_COST) - o.car * Cars.FLEE_WALK
    return Grey.over(rec, st, "cars.flee", v - Wheels.LINE, Wheels.GREY, now or HN.now())
end

function Cars.going(rec)
    local tv = rec.tv
    return tv ~= nil and tv.st == "go" and tv.path ~= nil and not tv.parked and tv.byCar ~= false and (tv.byCar == true or tv.car == true)
end

function Cars.fleeTo(body, rec, st, now, x, y, z)
    if not Cars.ON or not Wheels.ON or rec.ride ~= nil then return nil end
    local at, d = Cars.at(rec, x, y)
    if at == nil or d > Cars.FLEE_REACH + 5 then return nil end
    local v, h = Wheels.carFor(rec, x, y, Cars.FLEE_REACH + 5)
    local ok, how = false, "not there"
    if v ~= nil then ok, how = HN.Drive.goes(v, rec) end
    if ok ~= true then
        HN.dlog(name(rec) .. "'s car is no way out: " .. tostring(how))
        return nil
    end
    local dx, dy = HN.Ride.doorSpot(v, 0)
    if dx == nil then return nil end
    local n = Cars.deadNear(st, now, x, y, 40)
    local _, deadCar = Cars.deadNear(st, now, dx, dy, 40)
    local tank = v:getPartById("GasTank")
    local folk = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    local o = { going = Cars.going(rec), car = sqrt(HN.dist2(x, y, dx, dy)), deadCar = deadCar, n = n, folk = folk ~= nil and #folk or 0,
        frac = tank ~= nil and tank:getContainerContentAmount() / max(1, tank:getContainerCapacity()) or 0 }
    if not Cars.fleeBy(rec, st, o, now) then
        HN.dlog(name(rec) .. "'s car is no way out: its door is " .. floor(o.car) .. " tiles off, the nearest of the " .. n .. " dead they know of " .. (deadCar ~= nil and floor(deadCar) or "far") .. " tiles from it" .. (o.going and ", and they were on their way to it" or ""))
        return nil
    end
    if h ~= rec then Cars.hand(h, rec) end
    st.carFlee = st.carFlee or { at = now }
    st.carFlee.id = v:getSqlId()
    return { x = floor(dx), y = floor(dy), name = "their car" }
end

function Cars.fleeStep(body, rec, st, now)
    local f = st.carFlee
    local v = Cars.find(f.id, now)
    if v == nil or rec.ride ~= nil or now - f.at > Cars.FLEE_S * 1000 or not st.fleeing then
        st.carFlee = nil
        return
    end
    local dx, dy = HN.Ride.doorSpot(v, 0)
    if dx == nil then st.carFlee = nil return end
    local x, y = body:getX(), body:getY()
    if HN.dist2(x, y, floor(dx) + 0.5, floor(dy) + 0.5) > HN.Ride.DOOR * HN.Ride.DOOR then return end
    if HN.Drive.enter ~= nil and HN.tryOnce("cars.fleeIn", HN.Drive.enter, body, rec, st, v, 0, now) == "busy" then return end
    st.carFlee = nil
    local tv = Cars.going(rec) and rec.tv or nil
    local way = tv ~= nil and Wheels.way(rec, v:getX(), v:getY()) or nil
    if way ~= nil then
        tv.byCar = true
        way = Wheels.endAt(way, tv, tv.short)
    end
    local ax, ay, n = 0, 0, 0
    local k = st.zk
    for s = 1, k ~= nil and HN.Flee.SPOTS or 0 do
        if k.t[s] ~= nil and now - k.t[s] <= HN.Flee.MEMORY_MS then ax, ay, n = ax + k.x[s], ay + k.y[s], n + 1 end
    end
    if n > 0 then ax, ay = ax / n, ay / n else ax, ay = x, y end
    local h = rec.home
    local tx, ty = nil, nil
    if h ~= nil and HN.dist2(h.x, h.y, x, y) > 60 * 60 and HN.dist2(h.x, h.y, ax, ay) > 60 * 60 then tx, ty = h.x, h.y
    elseif HN.Travel ~= nil then tx, ty = HN.Travel.ahead(rec, floor(x), floor(y), Cars.FLEE_FAR, false, ax, ay, minutes()) end
    if tx == nil then tx, ty = floor(x + (x - ax) * 4), floor(y + (y - ay) * 4) end
    local c = HN.Drive.take(body, rec, st, v, way or Cars.way(v:getX(), v:getY(), tx, ty), nil, way ~= nil and tv.why or "danger")
    if c == nil then return end
    if way ~= nil then c.trip, c.loose = tv, HN.Drive.LOOSE end
    if HN.Walk ~= nil and rec.goalX ~= nil then HN.tryOnce("cars.halt", HN.Walk.halt, body, rec) end
    st.fleeing, st.fleeAlly, st.shelter, st.fleePace, st.paceDownAt = false, nil, nil, 0, nil
    HN.tryOnce("cars.pace", HN.Body.setPace, body, 0)
    Cars.count.fled = Cars.count.fled + 1
    HN.log(name(rec) .. " gets away from the dead by car")
    if HN.proof ~= nil then HN.proof("got away by car", rec, n .. " of the dead known") end
    did(rec, "fled", n)
end

function Cars.ours(rec, id)
    if id == nil then return false end
    local h = Cars.holder(rec)
    if h ~= nil and h.carId == id then return true end
    local Drive = HN.Drive
    for i = 1, Drive ~= nil and #Drive.on or 0 do
        local c = Drive.on[i]
        if c.v:getSqlId() == id then
            local d = Store.get(c.id)
            if d ~= nil and (d.id == rec.id or (rec.party ~= nil and rec.party.w == d.id) or (d.party ~= nil and d.party.w == rec.id) or (rec.hh ~= nil and rec.hh == d.hh)) then return true end
        end
    end
    return false
end

function Cars.onEngine(rec, st, o, now)
    local H, L, W = Cars.HIDE, Cars.LOOK, Cars.WAIT
    local near = 1 - min(1, (o.felt or 0) / max(1, o.r or 60))
    local hide = H.base + (pe(rec, "caution") - 50) * H.caution + (o.alone and H.alone or 0) + near * H.near + (o.hurt or 0) * H.hurt
    local look = L.base + (o.alone and L.alone or 0) + (o.short or 0) * L.short + (pe(rec, "kindness") - 50) * L.kind + (pe(rec, "nerve") - 50) * L.nerve
    local wait = W.base + (pe(rec, "temper") - 50) * W.temper + (50 - pe(rec, "kindness")) * W.unkind + (o.short or 0) * W.short
    local best, what = 0, "note"
    if hide > best then best, what = hide, "hide" end
    if look > best then best, what = look, "look" end
    if wait > best then best, what = wait, "wait" end
    if what == "note" or o.busy and what == "look" then return "note", hide, look, wait end
    if not Grey.over(rec, st, "cars.engine", best - Cars.ENGINE_GREY, Cars.ENGINE_GREY, now or HN.now()) then return "note", hide, look, wait end
    return what, hide, look, wait
end

function Cars.heard(body, rec, st, now, hx, hy, hz, felt, id, r)
    if not Cars.ON then return nil end
    if Cars.ours(rec, id) then return ", their own car" end
    local e = st.eng
    if e == nil or e.id ~= id or now - e.at > Cars.ENGINE_MS then
        local way = e ~= nil and e.id == id and now - e.at <= 3 * Cars.ENGINE_MS and HN.dist2(e.x, e.y, hx, hy) > 100
        st.eng = { id = id, x = hx, y = hy, at = now, px = way and e.x or nil, py = way and e.y or nil }
        e = st.eng
        if HN.News ~= nil then
            local more = nil
            if e.px ~= nil then more = { tx = hx + (hx - e.px), ty = hy + (hy - e.py) } end
            HN.News.note(rec, "engine", hx, hy, more)
        end
        Cars.count.heard = Cars.count.heard + 1
        if HN.proof ~= nil then HN.proof("engine heard", rec, "about " .. floor(felt) .. " tiles off") end
        did(rec, "heard", id)
        e.what = Cars.onEngine(rec, st, { felt = felt, r = r, alone = rec.party == nil and rec.hh == nil, short = HN.Stock ~= nil and HN.Stock.short(rec) or 0,
            hurt = 100 - HN.Health.overall(rec), busy = rec.goalX ~= nil or st.goal ~= nil }, now)
        if HN.Goals ~= nil then HN.Goals.news(rec.id) end
    end
    local x, y, z = body:getX(), body:getY(), floor(body:getZ())
    if e.what == "hide" or e.what == "wait" then
        if rec.goalX ~= nil and st.goal == nil then HN.Sound.halt(body, rec, st, x, y, z) end
        if not st.quiet then
            e.q = now + Cars.ENGINE_QUIET_MS
            HN.Sound.quiet(body, st, true)
        elseif e.q ~= nil then e.q = now + Cars.ENGINE_QUIET_MS end
        if rec.goalX == nil then HN.tryOnce("cars.face", function() body:faceLocationF(hx + 0.5, hy + 0.5) end) end
        return e.what == "hide" and " and keeps out of sight: somebody with a car" or " and lies low to watch who it is"
    elseif e.what == "look" and not e.went then
        e.went = true
        local d = sqrt(HN.dist2(x, y, hx + 0.5, hy + 0.5))
        local go = min(Cars.LOOK_FAR, d * 0.6)
        local sq = d > 6 and HN.Body.findFreeSquare(floor(x + (hx - x) / d * go), floor(y + (hy - y) / d * go), z, 0, 3) or nil
        if sq ~= nil and HN.Walk ~= nil then
            HN.Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "engine")
            return " and goes to see who is driving"
        end
    end
    return ", an engine"
end
if HN.Sound ~= nil then HN.Sound.engineHook = Cars.heard end

local someClaims = nil
function Cars.claims() return Store.houses("carClaims") end

function Cars.paperCar(rec, x, y, nowMin, wired, roll, roll2)
    local list = Cars.claims()
    local k = "k" .. floor(x) .. "_" .. floor(y)
    while list[k] ~= nil do k = k .. "b" end
    list[k] = { x = floor(x), y = floor(y), who = rec.id, at = nowMin }
    someClaims = true
    local s = Cars.SCRIPTS[1 + floor(roll * #Cars.SCRIPTS * 0.999)]
    return { s = s, claim = k, hot = wired == true, key = wired ~= true, hd = 0, wear = 0.5 + 0.4 * roll2, x = floor(x), y = floor(y),
        parts = { { id = "GasTank", c = 80, a = floor(40 * (0.15 + 0.6 * roll2)), cap = 40 } } }
end

function Cars.about(x, y)
    local Roads = HN.Roads
    local road, town = false, false
    if Roads ~= nil then road, town = Roads.kind(x, y) end
    local n = town and Cars.ABOUT.town or road and Cars.ABOUT.road or Cars.ABOUT.wild
    for _, c in pairs(Cars.claims()) do
        if HN.dist2(c.x, c.y, x, y) <= 150 * 150 then n = n * Cars.TAKEN end
    end
    return n
end
function Cars.chance(n, wired)
    return 1 - (1 - (wired and Cars.GOES_WIRE or Cars.GOES_KEY)) ^ n
end

function Cars.paperFind(rec, p, nowMin)
    if not Cars.ON or not Wheels.ON or Cars.holder(rec) ~= nil or rec.party ~= nil or p == nil or p.x == nil then return false end
    local st = HN.RT.walkState(rec.id)
    if not Cars.wants(rec, st, nowMin) then return false end
    local wired = HN.Drive.canHotwire(rec)
    if not Dice.chance(Cars.chance(Cars.about(p.x, p.y), wired), Dice.next01(rec, "cars.paper")) then return false end
    rec.car = Cars.paperCar(rec, p.x, p.y, nowMin, wired, Dice.next01(rec, "cars.make"), Dice.next01(rec, "cars.tank"))
    rec.carS = rec.car.s
    Cars.count.paper = Cars.count.paper + 1
    HN.log(name(rec) .. " (far away) finds a car that goes, at " .. p.x .. "," .. p.y)
    if HN.proof ~= nil then HN.proof("car claimed far away", rec, rec.car.s) end
    did(rec, "paper", rec.car.claim)
    return true
end

function Cars.paperTrip(rec, p, now)
    if not Cars.ON or not Wheels.ON or p.fx == nil then return false end
    local h = Cars.holder(rec)
    if h == nil or h.car == nil or (h ~= rec and (h.x == nil or HN.dist2(h.x, h.y, p.fx, p.fy) > 900 or h.pp ~= nil or h.tv ~= nil)) then return false end
    local d = sqrt(HN.dist2(p.fx, p.fy, p.x, p.y))
    local fuel, cap, e = Wheels.tank(h.car)
    local per = HN.Drive.perTile()
    if e == nil or fuel < 2 * d * per then return false end
    local dead = HN.Roads ~= nil and HN.tryOnce("cars.dead", HN.Roads.dead, p.x, p.y) or 0
    local how = Wheels.forMission(rec, p.k == "supplies" and "supply" or "visit", p.x, p.y, 0, { fx = p.fx, fy = p.fy, tiles = d, frac = fuel / cap, need = 2 * d * per / max(1, cap), dead = dead, deadAt = dead })
    if not how.car then return false end
    if h ~= rec then Cars.hand(h, rec) end
    local leg, inside = p.from - now, p.to - p.from
    local quick = leg / Wheels.RATIO
    p.from, p.to, p.til, p.car = now + quick, now + quick + inside, now + 2 * quick + inside, true
    e.a = max(0, fuel - 2 * d * per)
    rec.ppCar = true
    Wheels.count.drove = Wheels.count.drove + 1
    return true
end

function Cars.paperBoot(rec, st, items, taken, take)
    local d = rec.car
    if d == nil then return 0 end
    local left = {}
    for i = 1, #taken do left[taken[i]] = (left[taken[i]] or 0) + 1 end
    local rest = {}
    for i = 1, #items do
        local nm = tostring(items[i]:getDisplayName())
        if (left[nm] or 0) > 0 then left[nm] = left[nm] - 1 else rest[#rest + 1] = items[i] end
    end
    if #rest == 0 then return 0 end
    local mine = rec.inv
    rec.inv = {}
    Carry.touch(rec)
    HN.tryOnce("cars.paperTake", take, rec, st, rest, {})
    local got = rec.inv
    rec.inv = mine
    Carry.touch(rec)
    d.haul = d.haul or {}
    local kg, n, room = 0, 0, (Worth.paper(d).b or Cars.BOOT_KG) + (d.tow ~= nil and HN.CarExtras ~= nil and HN.CarExtras.TOW_KG or 0)
    for i = 1, #d.haul do kg = kg + (d.haul[i].w or 0) end
    for i = 1, #got do
        local w = (got[i].w or 0)
        if kg + w <= room then
            got[i].worn = nil
            d.haul[#d.haul + 1] = got[i]
            kg, n = kg + w, n + 1
        end
    end
    if n > 0 then Cars.count.boot = Cars.count.boot + n end
    return n
end

function Cars.paperHome(rec, now)
    local d, h = rec.car, rec.home
    if d == nil or d.haul == nil or h == nil then return 0 end
    h.store = h.store or {}
    local kg, n = 0, 0
    for i = 1, #h.store do kg = kg + (h.store[i].w or 0) end
    local keep = {}
    for i = 1, #d.haul do
        local w = d.haul[i].w or 0
        if kg + w <= HN.Paper.STORE_KG then
            h.store[#h.store + 1] = d.haul[i]
            kg, n = kg + w, n + 1
        else keep[#keep + 1] = d.haul[i] end
    end
    d.haul = #keep > 0 and keep or nil
    if n > 0 then HN.log(name(rec) .. " (far away) carries " .. n .. " thing(s) in from the car") end
    return n
end

function Cars.real(v, d)
    if d.claim ~= nil then
        local c = Cars.claims()[d.claim]
        if c ~= nil then c.real = true end
        d.claim = nil
        v:repair()
        for i = 0, v:getPartCount() - 1 do
            local p = v:getPartByIndex(i)
            if p:getInventoryItem() ~= nil then p:setCondition(max(35, floor(p:getCondition() * (d.wear or 0.7)))) end
        end
        local tank = v:getPartById("GasTank")
        if tank ~= nil then
            local a, cap = Wheels.tank(d)
            tank:setContainerContentAmount(min(tank:getContainerCapacity(), a * tank:getContainerCapacity() / max(1, cap)))
        end
        v:setHotwired(false)
        HN.tryOnce("cars.realKey", Car.ignition, v, d.key == true)
        v:setHotwired(d.hot == true)
    end
    if d.haul ~= nil then
        local box = Cars.bootOf(v)
        for i = 1, box ~= nil and #d.haul or 0 do
            local item = Carry.make(d.haul[i])
            if item ~= nil then box:AddItem(item) end
        end
        if box ~= nil then v:getModData().hnBoot = true end
        d.haul = nil
    end
end

function Cars.settle(now)
    if someClaims == false or not Store.ready() then return end
    if Cars.settleAt ~= nil and now - Cars.settleAt < Cars.SETTLE_MS and now >= Cars.settleAt then return end
    Cars.settleAt = now
    local list = Cars.claims()
    someClaims = false
    local due = nil
    for k, c in pairs(list) do
        someClaims = true
        if getCell():getGridSquare(c.x, c.y, 0) ~= nil then
            due = due or {}
            due[#due + 1] = k
        end
    end
    if due == nil then return end
    table.sort(due)
    local l = Cars.snapshot(now)
    local used = {}
    for i = 1, #due do
        local k = due[i]
        local c = list[k]
        local who = Store.get(c.who)
        local holds = who ~= nil and who.car ~= nil and who.car.claim == k
        if not c.real and not holds then
            list[k] = nil
        else
            local best, bd = nil, nil
            for j = 1, #l do
                local e = l[j]
                local d2 = HN.dist2(e.x, e.y, c.x, c.y)
                if d2 <= Cars.CLAIM_R * Cars.CLAIM_R and not used[e.id] and (bd == nil or d2 < bd) and Cars.free(e.v) then best, bd = e, d2 end
            end
            if best ~= nil then
                used[best.id] = true
                local d = Car.take(best.v)
                if holds then
                    local a, cap = Wheels.tank(who.car)
                    local _, cap2, e2 = Wheels.tank(d)
                    if e2 ~= nil then e2.a = min(cap2, a * cap2 / max(1, cap)) end
                    d.haul, d.x, d.y, d.hot = who.car.haul, who.car.x, who.car.y, d.hot or who.car.hot
                    who.car, who.carS = d, d.s
                end
                list[k] = nil
                Cars.forget()
                Cars.count.settled = Cars.count.settled + 1
                HN.log("a car claimed far away is taken from " .. floor(best.x) .. "," .. floor(best.y) .. ": the count is right again")
                if HN.proof ~= nil then HN.proof("claimed car taken from the world", { x = best.x, y = best.y, z = 0 }, tostring(d.s)) end
            else
                c.n = (c.n or 0) + 1
                if c.n >= Cars.CLAIM_TRIES then
                    list[k] = nil
                    Cars.count.fell = Cars.count.fell + 1
                    if holds then
                        who.car, who.carS = nil, nil
                        HN.log(name(who) .. " (far away): the car they had found gives out for good")
                        if HN.proof ~= nil then HN.proof("claimed car was not there", who, c.x .. "," .. c.y) end
                    elseif HN.proof ~= nil then HN.proof("car claim not made good", { x = c.x, y = c.y, z = 0 }, "no car left there to take") end
                end
            end
        end
    end
end

function Cars.free(v)
    if v:isRemovedFromWorld() or v:isBurntOrSmashed() or v:getModData().hnYours == true or Wheels.claimed[v:getSqlId()] ~= nil then return false end
    if HN.Drive.of(v) ~= nil or HN.Drive.playerAboard(v) then return false end
    for id in pairs(HN.Ride.on) do if HN.Ride.cars[id] == v then return false end end
    local d2 = Car.near2(v:getX(), v:getY())
    return d2 == nil or d2 >= Car.UNSEEN * Car.UNSEEN
end

function Cars.reset() someClaims, snapAt, Cars.settleAt = nil, nil, nil end

function Cars.step(body, rec, st, now)
    if not Cars.joined then Cars.join() end
    if not Cars.ON or not Wheels.ON then return end
    if st.carFlee ~= nil then return Cars.fleeStep(body, rec, st, now) end
    if st.away ~= nil and HN.CarGuns ~= nil and HN.tryOnce("cars.fleePerson", HN.CarGuns.flee, body, rec, st, now) == true then return end
    if st.eng ~= nil and st.eng.q ~= nil and now >= st.eng.q then
        st.eng.q = nil
        if not st.fleeing and not st.hAway then HN.Sound.quiet(body, st, false) end
    end
    if st.carsAt ~= nil and now - st.carsAt < Cars.LOOK_MS and now >= st.carsAt then return end
    st.carsAt = now
    if st.asleep or rec.party ~= nil then return end
    if (rec.carId ~= nil or rec.hh ~= nil) and Cars.missing(body, rec, now) then return end
    if Cars.holder(rec) == nil then
        if st.carsWant then Cars.look(body, rec, st, now) end
    elseif st.carsEye == nil or now - st.carsEye >= Cars.EYE_MS or now < st.carsEye then
        st.carsEye = now
        Cars.look(body, rec, st, now)
        if HN.CarInfo ~= nil then HN.tryOnce("carinfo.seen", HN.CarInfo.seen, rec, body, now) end
        if HN.Petrol ~= nil then HN.tryOnce("petrol.look", HN.Petrol.look, rec, body:getX(), body:getY(), minutes()) end
    end
end

function Cars.describe(rec)
    local h = Cars.holder(rec)
    if h == nil then return nil end
    local s = string.gsub(tostring(h.carS or "a car"), "^Base%.", "")
    local whose = h == rec and "Has a car" or "The household has a car"
    local where = ""
    if h.ride ~= nil then where = ", and is out in it"
    elseif h.home ~= nil and h.carAt ~= nil and HN.dist2(h.carAt.x, h.carAt.y, h.home.x, h.home.y) <= 30 * 30 then where = ", parked at home"
    elseif h.car ~= nil and h.car.haul ~= nil then where = ", with things in the boot" end
    local sort = Worth.words(Cars.ownKind(h))
    return whose .. " (" .. s .. (sort ~= "" and ": " .. sort or "") .. ")" .. where .. "."
end

if HN.Goals ~= nil then
    HN.Goals.add({ name = "getcar", kind = "car", word = "a car", keep = 6, score = Cars.getScore, own = Cars.getStep,
        setOut = function(rec) return "goes to look at a car they know of" end })
    HN.Goals.add({ name = "run", kind = "car", word = "supplies further out", keep = 4, score = Cars.runScore, own = Cars.runStep,
        setOut = function(rec) return "thinks of driving out for supplies" end })
    HN.Goals.add({ name = "boot", kind = "car", word = "the boot", keep = 4, score = Cars.bootScore, own = Cars.bootStep,
        setOut = function(rec) return "takes what they carry to the car" end })
    HN.Goals.add({ name = "unboot", kind = "car", word = "the boot", keep = 4, score = Cars.unbootScore, own = Cars.bootStep,
        setOut = function(rec) return "goes to carry in what is in the boot" end })
end
if HN.Flee ~= nil then HN.Flee.carHook = Cars.fleeTo end
Cars.join()
if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(function() HN.tryOnce("cars.join", Cars.join) end) end

if HN.Paper ~= nil then
    local Paper = HN.Paper
    local setOut, take, back, putAway = Paper.setOut, Paper.take, Paper.back, Paper.putAway
    Paper.setOut = function(rec, k, now)
        local line = setOut(rec, k, now)
        if rec.pp ~= nil and rec.pp.b ~= nil then
            if HN.tryOnce("cars.paperTrip", Cars.paperTrip, rec, rec.pp, now) == true and line ~= nil then line = line .. ", by car" end
        end
        return line
    end
    Paper.take = function(rec, st, items, took)
        local n = #took
        take(rec, st, items, took)
        if rec.ppCar and rec.car ~= nil and Cars.ON then
            local mine = {}
            for i = n + 1, #took do mine[#mine + 1] = took[i] end
            HN.tryOnce("cars.paperBoot", Cars.paperBoot, rec, st, items, mine, take)
        end
    end
    Paper.back = function(rec, p, now, hour, here)
        back(rec, p, now, hour, here)
        rec.ppCar = nil
        if not here then HN.tryOnce("cars.paperFind", Cars.paperFind, rec, p, now) end
    end
    Paper.putAway = function(rec, now)
        putAway(rec, now)
        if rec.car ~= nil and rec.car.haul ~= nil then HN.tryOnce("cars.paperHome", Cars.paperHome, rec, now) end
    end
end
do
    local put = Car.put
    Car.put = function(d, x, y, z, hd)
        local v = put(d, x, y, z, hd)
        if v ~= nil and (d.claim ~= nil or d.haul ~= nil) then HN.tryOnce("cars.real", Cars.real, v, d) end
        return v
    end
end

return Cars
