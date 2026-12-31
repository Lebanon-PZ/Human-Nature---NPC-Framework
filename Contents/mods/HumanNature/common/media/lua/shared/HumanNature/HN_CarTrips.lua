local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Ride = require "HumanNature/HN_Ride"
local Drive = require "HumanNature/HN_Drive"
local Wheels = require "HumanNature/HN_Wheels"
local Cars = require "HumanNature/HN_Cars"
local Car = require "HumanNature/HN_Car"
local Worth = require "HumanNature/HN_CarWorth"
local Theft = require "HumanNature/HN_CarTheft"
local Group = require "HumanNature/HN_Group"
local Envoy = require "HumanNature/HN_Envoy"
local Visit = require "HumanNature/HN_Visit"
local Raid = require "HumanNature/HN_Raid"
local Mission = require "HumanNature/HN_Mission"

local CT = {}
HN.CarTrips = CT

CT.ON = true
CT.NEAR = 30
CT.FAR = 2500
CT.KEEP = 0.85
CT.SHARE = 0.8
CT.BAGS = 9
CT.SHORT = 45
CT.HOME = 90
CT.LATE_MS = 180000
CT.YOURS = 35
CT.CREW = { goods = 0.35, dead = 2.2, care = 0.02, most = 5, least = 5 }
CT.count = { crew = 0, errand = 0, visit = 0, home = 0, stole = 0, spoiled = 0 }
CT.last = nil

local floor, sqrt, min, max = math.floor, math.sqrt, math.min, math.max
local function name(rec) return Store.fullName(rec) end
local function did(what, id, more) CT.last = { what = what, id = id, more = more } end

function CT.mates(rec)
    local out = {}
    local l = nil
    if rec.vis ~= nil then
        local v = Visit.all()[rec.vis.id]
        l = v ~= nil and v.who or nil
    elseif rec.mis ~= nil then
        local m = Mission.get(rec.mis)
        l = m ~= nil and m.who or nil
    end
    if l == nil then return out end
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil and r ~= rec and not r.dead and (rec.vis ~= nil and r.vis ~= nil and r.vis.id == rec.vis.id or rec.vis == nil and r.mis == rec.mis) then out[#out + 1] = r end
    end
    return out
end
function CT.driver(rec)
    if not CT.ON or rec.vis == nil and rec.mis == nil and rec.held == nil then return nil end
    if rec.held ~= nil then
        local h = Store.get(rec.held.guard or rec.held.who)
        if h ~= nil and h.ride ~= nil and Ride.cars[h.id] ~= nil then return h, Ride.cars[h.id] end
        return nil
    end
    local l = CT.mates(rec)
    for i = 1, #l do
        if l[i].ride ~= nil and l[i].ride.drv and Ride.cars[l[i].id] ~= nil then return l[i], Ride.cars[l[i].id] end
    end
    return nil
end

local board = Ride.board
Ride.board = function(body, rec, st, v, seat)
    local dr = nil
    if seat ~= 0 and rec.party == nil then dr = CT.driver(rec) end
    local p = rec.held ~= nil and dr == nil and getSpecificPlayer(0) or nil
    board(body, rec, st, v, seat)
    if rec.ride == nil then return end
    if dr ~= nil then
        rec.ride.crew = dr.id
        CT.count.crew = CT.count.crew + 1
    elseif p ~= nil and p:getVehicle() == v then rec.ride.crew = "you" end
    if rec.mis ~= nil then rec.trunk = floor((Cars.room(v) or Cars.BOOT_KG) * CT.SHARE / (#CT.mates(rec) + 1)) end
end
Ride.crewHook = function(rec, v)
    if rec.ride.crew == "you" then
        local p = getSpecificPlayer(0)
        return (p == nil or p:getVehicle() ~= v or rec.held == nil) and "you are out" or nil
    end
    local dr = Store.get(rec.ride.crew)
    if dr == nil or dr.ride == nil or Ride.cars[dr.id] ~= v then return "whoever drove is out" end
    return nil
end
local awaited = Drive.awaited
Drive.awaited = function(c, rec)
    if awaited(c, rec) then return true end
    if not CT.ON or rec.vis == nil and rec.mis == nil then return false end
    local l = CT.mates(rec)
    for i = 1, #l do
        local o, b = l[i], HN.RT.bodies[l[i].id]
        if b ~= nil and o.ride == nil and o.party == nil and HN.RT.walkState(o.id).rideNo ~= c.v and HN.RT.walkState(o.id).down == nil
            and HN.dist2(b:getX(), b:getY(), c.v:getX(), c.v:getY()) <= CT.NEAR * CT.NEAR then return true end
    end
    return false
end
function CT.follow(body, rec, st, g, now)
    if rec.ride ~= nil then return true end
    local dr = CT.driver(rec)
    if dr == nil then return false end
    return Ride.step(body, rec, st, g, HN.RT.bodies[dr.id], dr, now) == true
end
function CT.led(body, rec, st, g, now)
    if not CT.ON then return false end
    if rec.ride ~= nil then return true end
    local dr = CT.driver(rec)
    if dr ~= nil then return Ride.step(body, rec, st, g, HN.RT.bodies[dr.id], dr, now) == true end
    local p = getSpecificPlayer(0)
    if p == nil or rec.held.guard ~= nil or rec.held.who ~= HN.Grudge.key(p) or p:getVehicle() == nil then return false end
    return Ride.step(body, rec, st, g, p, nil, now) == true
end
local travel = Wheels.travel
Wheels.travel = function(body, rec, st, g, now)
    if CT.ON and rec.mis ~= nil and rec.ride == nil and rec.tv ~= nil and rec.tv.st == "go" and not rec.tv.parked and HN.tryOnce("cartrips.follow", CT.follow, body, rec, st, g, now) == true then return true end
    return travel(body, rec, st, g, now)
end
local over = Drive.over
Drive.over = function(c, why)
    if CT.ON and not c.v:isRemovedFromWorld() then
        HN.tryOnce("cartrips.passed", function()
            local x, y = c.v:getX(), c.v:getY()
            for id in pairs(Ride.on) do
                local r = Store.get(id)
                if r ~= nil and r.ride ~= nil and r.ride.crew == c.id and r.tv ~= nil then
                    Wheels.passed(r, x, y)
                    if why == "there" and c.trip ~= nil then r.tv.parked = true end
                end
            end
        end)
    end
    local rec = Store.get(c.id)
    if rec ~= nil and rec.vis ~= nil and c.visit ~= nil and why == "edge" then
        HN.tryOnce("cartrips.edge", CT.edge, c)
        return
    end
    if over ~= nil then over(c, why) end
end

function CT.along(rec, tiles)
    if not CT.ON or rec.mis == nil then return nil end
    local l = CT.mates(rec)
    local seats, at = 0, 1
    for i = 1, #l do
        local r = l[i]
        if r.car ~= nil and r.tv ~= nil and r.tv.st == "go" and (Wheels.tank(r.car)) > 0 and HN.dist2(r.x, r.y, rec.x, rec.y) <= 400 * 400 then
            seats = seats + (Worth.paper(r.car).s or 4)
            local t = Worth.paper(r.car).t or 90
            if seats >= #l + 1 then CT.trunk({ rec }, r.car, #l + 1) return tiles * Wheels.RATIO * max(0.7, min(1.2, t / 90)), true end
        end
    end
    return nil
end

function CT.with(rec)
    if not CT.ON or rec.mis == nil then return nil end
    local l = CT.mates(rec)
    for i = 1, #l do
        local r = l[i]
        if r.car ~= nil and r.tv ~= nil and r.tv.st == "go" and HN.RT.bodies[r.id] == nil and (Wheels.tank(r.car)) > 0 and (Worth.paper(r.car).s or 4) >= #l + 1
            and HN.dist2(r.x, r.y, rec.x, rec.y) <= 400 * 400 then return r end
    end
    return nil
end
function CT.bring(rec, done)
    if not CT.ON then return end
    local l = CT.mates(rec)
    if rec.car == nil or (Worth.paper(rec.car).s or 4) < #l + 1 then return end
    for i = 1, #l do
        local r = l[i]
        if r.car == nil and HN.RT.bodies[r.id] == nil and r.tv ~= nil and r.tv.st == "go" and r.tv.path ~= nil and rec.tv ~= nil and r.tv.x == rec.tv.x and r.tv.y == rec.tv.y
            and HN.dist2(r.x, r.y, rec.x, rec.y) <= 400 * 400 then
            Store.setPos(r, rec.x, rec.y, rec.z)
            Wheels.passed(r, rec.x, rec.y)
            CT.trunk({ r }, rec.car, #l + 1)
            if done then HN.Travel.there(r, r.tv, HN.Places.now()) end
        end
    end
end

local paper = Wheels.paper
Wheels.paper = function(rec, tiles)
    local go, drove = paper(rec, tiles)
    if drove and rec.mis ~= nil and rec.car ~= nil and CT.ON then CT.trunk({ rec }, rec.car, #CT.mates(rec) + 1) end
    return go, drove
end
Mission.onChange(function(what, m)
    if what ~= "over" or m == nil then return end
    for i = 1, #m.who do local r = Store.get(m.who[i]) if r ~= nil then r.trunk = nil end end
end)

function CT.carOf(who)
    for i = 1, #who do
        local h = Cars.holder(who[i])
        if h ~= nil and h.car ~= nil and h.ppCar ~= true and (h.tv == nil and h.pp == nil or h == who[i]) then return h.car, h, who[i] end
    end
    return nil
end
function CT.range(d)
    local a = Wheels.tank(d)
    return min(CT.FAR, a * CT.KEEP / max(0.00001, Drive.perTile()) / 2 / 1.3)
end
function CT.reach(who, base)
    if not CT.ON then return base end
    local d = CT.carOf(who)
    if d == nil or #who > (Worth.paper(d).s or 4) then return base end
    return max(base, CT.range(d))
end
local KIND = { raid = "raid", demand = "raid", trade = "trade", gift = "trade", pay = "trade" }
function CT.take(who, kind, x, y, tiles, back)
    if not CT.ON or not Wheels.ON then return nil end
    local d, h, r = CT.carOf(who)
    if d == nil or #who > (Worth.paper(d).s or 4) then return nil end
    local a, cap, e = Wheels.tank(d)
    local need = tiles * 1.3 * (back and 2 or 1) * Drive.perTile()
    if e == nil or a < need then return nil end
    local how = Wheels.forMission(r, KIND[kind] or "visit", x, y, #who - 1, { tiles = tiles, frac = a / max(1, cap), need = need / max(1, cap) })
    if not how.car then return nil end
    if h ~= r then Cars.hand(h, r) end
    CT.trunk(who, d)
    CT.count.errand = CT.count.errand + 1
    did("errand", r.id, kind)
    return r.id, Wheels.RATIO, need, e
end
function CT.trunk(who, d, n)
    local kg = d ~= nil and floor(((Worth.paper(d).b or Cars.BOOT_KG) + (d.tow ~= nil and HN.CarExtras ~= nil and HN.CarExtras.TOW_KG or 0)) * CT.SHARE / max(1, n or #who)) or nil
    for i = 1, #who do who[i].trunk = kg end
end
function CT.envoy(t, who, tiles, walk)
    local id, ratio, need, e = CT.take(who, t.k, t.x, t.y, tiles, true)
    if id == nil then return walk end
    t.car = id
    e.a = max(0, e.a - need)
    HN.log(name(Store.get(id)) .. " takes the car (" .. t.k .. ", " .. floor(tiles) .. " tiles)")
    return max(1, walk / ratio)
end
function CT.envoyOver(t)
    if t.car == nil then return end
    for i = 1, #t.who do local r = Store.get(t.who[i]) if r ~= nil then r.trunk = nil end end
end

function CT.crew(gid, n, kind, things, x, y, now)
    local size = Group.size(gid)
    if not CT.ON or size < CT.CREW.least then return n end
    local voice = Store.get(Group.voice(gid, now) or "")
    local care = voice ~= nil and HN.Traits.personality(voice, "caution") or 50
    local dead = HN.Roads ~= nil and HN.tryOnce("cartrips.dead", HN.Roads.dead, x, y) or 0
    local v = (things or 0) * CT.CREW.goods * (0.5 + dead * CT.CREW.dead) * (1 + (care - 50) * CT.CREW.care)
    local seats = nil
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and r.car ~= nil then seats = max(seats or 0, Worth.paper(r.car).s or 4) end
    end
    return max(n, min(CT.CREW.most, seats or CT.CREW.most, n + floor(v), floor(size / 2)))
end

function CT.built(rec, body, st, v)
    local w = rec.vis ~= nil and Visit.all()[rec.vis.id] or nil
    if not CT.ON or w == nil or w.leg ~= "in" or w.parked or rec.ride ~= nil then return false end
    if HN.dist2(v:getX(), v:getY(), w.x, w.y) <= 35 * 35 then w.parked = true return false end
    local path = Wheels.endAt(Cars.way(v:getX(), v:getY(), w.x, w.y), { x = w.x, y = w.y }, w.k == "raid" and CT.SHORT or 0)
    st.carIn = v
    local c, why = Drive.take(body, rec, st, v, path, nil, KIND[w.k] or "visit")
    st.carIn = nil
    if c == nil then HN.log(name(rec) .. " cannot drive up to your place: " .. tostring(why)) return false end
    c.visit, c.endNear = w.id, 14
    CT.count.visit = CT.count.visit + 1
    did("visit", rec.id, w.k)
    HN.log(name(rec) .. " drives up to your place (" .. w.k .. ")")
    if HN.proof ~= nil then HN.proof("they came by car", rec, w.k) end
    return true
end
function CT.seat(rec, body, st)
    if rec.ride ~= nil then return false end
    local dr, v = CT.driver(rec)
    if dr == nil or HN.dist2(v:getX(), v:getY(), body:getX(), body:getY()) > Wheels.PUT * Wheels.PUT then return false end
    local seat = Ride.pick(v, rec.id, nil, nil)
    if seat == nil then return false end
    Ride.board(body, rec, st, v, seat)
    return true
end
function CT.stands(w, x, y, r)
    for i = 1, #w.who do
        local q = Store.get(w.who[i])
        if q ~= nil and q.carId ~= nil and q.vis ~= nil and q.vis.id == w.id then
            local v = Cars.find(q.carId)
            if v ~= nil and HN.dist2(v:getX(), v:getY(), x, y) <= r * r then return v, q end
        end
    end
    return nil
end

function CT.visit(body, rec, st, g, w, now)
    if not CT.ON then return false end
    if rec.ride ~= nil then return true end
    if w.leg == "in" then return CT.follow(body, rec, st, g, now) end
    if w.leg ~= "out" then return false end
    local x, y = body:getX(), body:getY()
    if (w.k == "raid" and w.res == "won" or w.loot == 0.5) and not w.spoiled then HN.tryOnce("cartrips.yours", CT.yours, w, body, rec) end
    w.outAt = w.outAt or now
    if now < w.outAt then w.outAt = now end
    if CT.follow(body, rec, st, g, now) then return true end
    if now - w.outAt > CT.LATE_MS or w.onFoot then return false end
    local v, h = CT.stands(w, x, y, CT.HOME)
    if v == nil then return false end
    if h ~= rec then
        return Visit.to(body, rec, st, g, floor(v:getX()), floor(v:getY()), floor(v:getZ()), 5, now) ~= "no"
    end
    if Drive.goes(v, rec) ~= true then w.onFoot = true return false end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil then w.onFoot = true return false end
    local tx, ty = floor(dx), floor(dy)
    if HN.dist2(x, y, tx + 0.5, ty + 0.5) > Ride.DOOR * Ride.DOOR then
        return Visit.to(body, rec, st, g, tx, ty, floor(v:getZ()), 0.9, now) ~= "no"
    end
    if Drive.enter ~= nil and HN.tryOnce("cartrips.enter", Drive.enter, body, rec, st, v, 0, now) == "busy" then return true end
    local c = Drive.take(body, rec, st, v, Cars.way(v:getX(), v:getY(), w.hx, w.hy), nil, "home")
    if c == nil then w.onFoot = true return false end
    c.visit = w.id
    CT.count.home = CT.count.home + 1
    did("home", rec.id)
    return true
end
function CT.edge(c)
    local x, y = c.v:getX(), c.v:getY()
    local ids = {}
    for id in pairs(Ride.on) do if Ride.cars[id] == c.v then ids[#ids + 1] = id end end
    if Wheels.offEdge(c) ~= true then return false end
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil and r.vis ~= nil then r.vis.fx, r.vis.fy, r.vis.t = x, y, nil end
    end
    return true
end
Raid.rallyHook = function(w, x, y)
    local v = CT.ON and CT.stands(w, w.x, w.y, CT.HOME) or nil
    if v == nil then return nil end
    return floor(v:getX()) + 2, floor(v:getY()) + 1
end
Visit.bagsHook = function(w)
    if w.d ~= nil and w.d.trib then return CT.BAGS end
    return w.car ~= nil and w.car ~= false and CT.BAGS or Visit.BAGS
end

local function yoursNear(x, y)
    if not Theft.YOURS then return nil end
    local l, best, bd = Cars.snapshot(HN.now()), nil, nil
    for i = 1, #l do
        local v = l[i].v
        if not v:isRemovedFromWorld() and v:getModData().hnYours == true and not Drive.playerAboard(v) then
            local d = HN.dist2(v:getX(), v:getY(), x, y)
            if d <= CT.YOURS * CT.YOURS and (bd == nil or d < bd) then best, bd = v, d end
        end
    end
    return best
end
function CT.spoil(v)
    v:getModData().hnSpoiled = true
    local n = 0
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        if n < 2 and p:getWheelIndex() ~= -1 and p:isContainer() and p:getContainerContentType() == "Air" and p:getInventoryItem() ~= nil then
            p:setContainerContentAmount(0)
            v:setTireInflation(p:getWheelIndex(), 0)
            n = n + 1
        end
    end
    CT.count.spoiled = CT.count.spoiled + 1
    did("spoiled")
    HN.log("they let the air out of your car's tyres")
    if HN.proof ~= nil then HN.proof("your car's tyres let down", nil, tostring(v:getScriptName())) end
end
function CT.yours(w, body, rec)
    local v = yoursNear(w.x, w.y)
    if v == nil then w.spoiled = true return end
    if HN.RT.walkState(rec.id).down ~= nil then return end
    if rec.carId == nil and rec.car == nil and Theft.free(rec, v) and Drive.goes(v, rec) == true then
        w.spoiled = true
        Cars.claim(rec, v, "raid")
        CT.count.stole = CT.count.stole + 1
        did("stole", rec.id)
    elseif w.k ~= "raid" then w.spoiled = true
    elseif HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()) <= 9 then
        w.spoiled = true
        CT.spoil(v)
    end
end
local absent = Visit.absent
Visit.absent = function(w, now)
    local out = absent(w, now)
    if CT.ON and w.k == "raid" and w.res == "won" then
        Store.markHouse("carraid", w.id, { x = w.x, y = w.y, who = w.who[1], at = now })
    end
    return out
end
function CT.step(now)
    if Store.houseCount("carraid") == 0 then return end
    for id, q in pairs(Store.houses("carraid")) do
        if getCell():getGridSquare(q.x, q.y, 0) ~= nil then
            Store.markHouse("carraid", id, nil)
            local v = yoursNear(q.x, q.y)
            local d2 = v ~= nil and Car.near2(v:getX(), v:getY()) or nil
            if v ~= nil and (d2 == nil or d2 >= Car.UNSEEN * Car.UNSEEN) then
                local r = Store.get(q.who)
                if r ~= nil and Cars.holder(r) == nil and HN.RT.bodies[r.id] == nil and Drive.goes(v, r) == true then
                    Theft.took(r, v)
                    r.carS = tostring(v:getScriptName())
                    r.car = Car.take(v)
                    r.car.x, r.car.y = floor(r.x), floor(r.y)
                    CT.count.stole = CT.count.stole + 1
                    did("stole", r.id)
                else CT.spoil(v) end
            end
            return
        end
    end
end

return CT
