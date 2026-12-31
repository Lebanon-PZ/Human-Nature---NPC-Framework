local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Grey = require "HumanNature/HN_Grey"
local Fight = require "HumanNature/HN_Fight"
local Gun = require "HumanNature/HN_Gun"
local Ride = require "HumanNature/HN_Ride"
local Drive = require "HumanNature/HN_Drive"
local Siege = require "HumanNature/HN_CarSiege"

local Guns = {}
HN.CarGuns = Guns

Guns.ON = true
Guns.DOOR = 0.4
Guns.DOOR_STOPS = 0.8
Guns.GLASS_STOPS = 0.3
Guns.PANEL = 6
Guns.TYRE = 0.35
Guns.STEP_MS = 500
Guns.REACH = 14
Guns.UNDER_MS = 12000
Guns.SPEED = 90
Guns.LEAST = 0.35
Guns.count = { car = 0, glass = 0, through = 0, shots = 0, away = 0, tyres = 0, fled = 0 }
Guns.last = nil

local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min
local function name(rec) return Store.fullName(rec) end
local function did(what, id, more) Guns.last = { what = what, id = id, more = more } end

function Guns.carOf(target)
    if target == nil then return nil end
    local id = Ride.hidden[target]
    if id ~= nil then
        local rec = Store.get(id)
        return Ride.cars[id], rec ~= nil and rec.ride ~= nil and rec.ride.seat or 0
    end
    if not instanceof(target, "IsoPlayer") then return nil end
    local v = target.getVehicle ~= nil and target:getVehicle() or nil
    if v == nil then return nil end
    return v, max(0, v:getSeat(target))
end

function Guns.side(v, seat, x, y)
    local best, bd = seat, nil
    local row = floor(seat / 2) * 2
    for s = row, row + 1 do
        if s < v:getMaxPassengers() then
            local dx, dy = Ride.doorSpot(v, s)
            if dx ~= nil then
                local d = HN.dist2(dx, dy, x, y)
                if bd == nil or d < bd then best, bd = s, d end
            end
        end
    end
    return best
end

function Guns.meets(v, seat, x, y, r)
    r = r or function() return ZombRand(1000) / 1000 end
    local s = Guns.side(v, seat, x, y)
    local part = v:getPassengerDoor(s)
    if part == nil or part:getInventoryItem() == nil then return true end
    if r() < Guns.DOOR then
        part:setCondition(max(0, part:getCondition() - 1 - floor(r() * Guns.PANEL * 2)))
        if r() < Guns.DOOR_STOPS then
            Guns.count.car = Guns.count.car + 1
            return false, "the door"
        end
        return true
    end
    local w = part:findWindow()
    if w ~= nil and w:isHittable() then
        w:damage(100)
        Guns.count.glass = Guns.count.glass + 1
        if r() < Guns.GLASS_STOPS then return false, "the glass" end
    end
    Guns.count.through = Guns.count.through + 1
    return true
end

local stops = Gun.stopHook
Gun.stopHook = function(body, target)
    if Guns.ON then
        local v, seat = Guns.carOf(target)
        if v ~= nil then
            Guns.under(v, body)
            local rec = Store.get(HN.RT.idOf(body) or "")
            if rec ~= nil and Guns.aimAt(rec, v) == "tyre" then
                if ZombRand(1000) < Guns.TYRE * 1000 then Guns.tyre(v, body:getX(), body:getY()) end
                return "they shoot at the tyres"
            end
            local ok, what = Guns.meets(v, seat, body:getX(), body:getY())
            if not ok then return "it hits " .. what .. " of the car" end
            return nil
        end
    end
    if stops ~= nil then return stops(body, target) end
    return nil
end

local under = {}

function Guns.under(v, by)
    under[v] = { at = HN.now(), x = by:getX(), y = by:getY(), by = by }
end
function Guns.underFire(v, now)
    local u = under[v]
    if u == nil or now - u.at > Guns.UNDER_MS or now < u.at then return nil end
    return u
end

local fired = Gun.firedHook
Gun.firedHook = function(body, rec, target, hit)
    if fired ~= nil then fired(body, rec, target, hit) end
    if Guns.ON and not hit then
        local v = Guns.carOf(target)
        if v ~= nil then Guns.under(v, body) end
    end
end

local function react(v, u, now)
    if u.done then return end
    local wheel, all = Siege.riders(v)
    if #all == 0 then return end
    if v:getCharacter(0) ~= nil then return end
    if Drive.of(v) == nil and Siege.leftBehind(v, all) ~= nil then
        u.done = true
        for i = 1, #all do Ride.alight(all[i].id, "shot at, and the one they are with is on foot") end
        did("out", all[1].id)
        return
    end
    wheel = wheel or Siege.wheel(v, all, now)
    if wheel == nil then return end
    local c = Drive.of(v)
    if c ~= nil then
        c.flee, c.boarding = true, nil
        u.done = true
        return
    end
    local st = HN.RT.walkState(wheel.id)
    if not Grey.over(wheel, st, "carguns.away", 60 - Traits.personality(wheel, "nerve") * 0.4 - Traits.personality(wheel, "temper") * 0.2, 8, now) then return end
    u.done = true
    if Siege.away(v, wheel, { { nil, u.x, u.y } }, now) then
        Guns.count.away = Guns.count.away + 1
        did("away", wheel.id)
    elseif not Drive.playerAboard(v) then
        for i = 1, #all do Ride.alight(all[i].id, "shot at in a car that will not go") end
        did("out", wheel.id)
    end
end

Guns.ARM = 2.6
function Guns.apart(v, seat)
    local dx, dy = Ride.doorSpot(v, seat)
    if dx == nil then return true end
    local n, zx, zy, zz, zo = HN.Flee.zombies()
    local z = floor(v:getZ())
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(zx[i], zy[i], dx, dy) <= Guns.ARM * Guns.ARM and not zo[i]:isDead() then return false end
    end
    return true
end
function Guns.may(v, rec, item)
    if item == nil or not item:isRanged() then return false, "gun" end
    local seat = rec.ride.seat
    local p = v:getPassengerDoor(seat)
    if p ~= nil and p:getInventoryItem() ~= nil then
        local w = p:findWindow()
        if w ~= nil and w:isHittable() then
            if w:isOpenable() and (rec.ride.eager or Guns.apart(v, seat)) then
                w:setOpen(true)
                return false, "opening"
            end
            return false, "window"
        end
    end
    if seat == 0 and Drive.of(v) ~= nil and (item:isRequiresEquippedBothHands() or item:isTwoHandWeapon()) then return false, "hands" end
    return true
end
function Guns.aim(kmh) return max(Guns.LEAST, 1 - (1 - Guns.LEAST) * min(1, abs(kmh) / Guns.SPEED)) end

function Guns.target(v, rec, body, now)
    local u = Guns.underFire(v, now)
    if u ~= nil and u.by ~= nil and u.by ~= body and not u.by:isDead() and u.by:getCurrentSquare() ~= nil and Guns.carOf(u.by) ~= v then return u.by end
    local n, zx, zy, zz, zo = HN.Flee.zombies()
    local x, y, z = v:getX(), v:getY(), floor(v:getZ())
    local best, bd = nil, nil
    local eager = rec.ride ~= nil and rec.ride.eager == true
    local near = eager and Guns.REACH or Siege.NEAR
    for i = 1, n or 0 do
        if zz[i] == z then
            local d = HN.dist2(zx[i], zy[i], x, y)
            if d <= near * near and (bd == nil or d < bd) and not zo[i]:isDead() and (eager or zo[i]:getTarget() ~= nil) then best, bd = zo[i], d end
        end
    end
    return best
end

Gun.flashAt = function(body)
    local id = Ride.hidden[body]
    local v = id ~= nil and Ride.cars[id] or nil
    local rec = id ~= nil and Store.get(id) or nil
    if v == nil or rec == nil or rec.ride == nil then return nil end
    local dx, dy = Ride.doorSpot(v, rec.ride.seat)
    if dx == nil then return v:getX(), v:getY() end
    return dx, dy
end

local restAt = {}

function Guns.shoot(v, rec, now)
    local id = rec.id
    if restAt[id] ~= nil and now < restAt[id] and restAt[id] - now < 60000 then return false end
    local body, st = HN.RT.bodies[id], HN.RT.walkState(id)
    if body == nil or Gun.has(rec) == nil or st.asleep then return false end
    local target = Guns.target(v, rec, body, now)
    if target == nil or HN.dist2(target:getX(), target:getY(), v:getX(), v:getY()) > Guns.REACH * Guns.REACH then return false end
    if instanceof(target, "IsoZombie") and HN.RT.idOf(target) == nil and not rec.ride.eager then
        local n = 0
        local _, _, _, _, zo = HN.Flee.zombies()
        for i = 1, #zo do if zo[i]:getTarget() ~= nil and HN.dist2(zo[i]:getX(), zo[i]:getY(), v:getX(), v:getY()) <= Siege.NEAR * Siege.NEAR then n = n + 1 end end
        if not Grey.over(rec, st, "carguns.dead", n * 10 - 22 + (Siege.exposed(v, rec.ride.seat) and 8 or 0) - Traits.personality(rec, "caution") * 0.05, 4, now) then return false end
    end
    HN.tryOnce("carguns.hand", Gun.draw, body, rec, st)
    local h = Fight.held[id]
    if h == nil or not h.gun or h.item == nil then return false end
    local may = Guns.may(v, rec, h.item)
    if not may then return false end
    if not Gun.canFire(h.item) then
        restAt[id] = now + 1500
        HN.tryOnce("carguns.reload", Gun.reload, body, rec, st, now)
        return false
    end
    Guns.count.shots = Guns.count.shots + 1
    local lv = Skills.level(rec, "Aiming") or 0
    restAt[id] = now + 1400 - lv * 60
    Gun.onShot(id, { body = body, rec = rec, st = st, target = target, w = h }, true)
    did("shot", id)
    return true
end
Gun.seatHook = function(body)
    local id = Ride.hidden[body]
    local v = id ~= nil and Ride.cars[id] or nil
    if v == nil then return 1 end
    return Guns.aim(v:getCurrentSpeedKmHour())
end

local stepAt = nil
function Guns.step(now)
    if not Guns.ON or (stepAt ~= nil and now - stepAt < Guns.STEP_MS and now >= stepAt) then return end
    stepAt = now
    for v, u in pairs(under) do if v:isRemovedFromWorld() or now - u.at > Guns.UNDER_MS or now < u.at then under[v] = nil end end
    for id in pairs(Ride.on) do
        local v, rec = Ride.cars[id], Store.get(id)
        if v ~= nil and rec ~= nil and rec.ride ~= nil and not v:isRemovedFromWorld() then HN.tryOnce("carguns.shoot", Guns.shoot, v, rec, now) end
    end
    for v, u in pairs(under) do if not u.done then HN.tryOnce("carguns.react", react, v, u, now) end end
end

function Guns.onLine(x, y, ax, ay, reach)
    local bv, bid, bd = nil, nil, nil
    for id in pairs(Ride.on) do
        local v, rec = Ride.cars[id], Store.get(id)
        if v ~= nil and rec ~= nil and rec.ride ~= nil and not v:isRemovedFromWorld() then
            local sx, sy = Ride.doorSpot(v, rec.ride.seat)
            sx, sy = sx ~= nil and (sx + v:getX()) / 2 or v:getX(), sy ~= nil and (sy + v:getY()) / 2 or v:getY()
            local dx, dy = sx - x, sy - y
            local on, off = dx * ax + dy * ay, abs(dy * ax - dx * ay)
            if on > 1 and on < reach and off < 1.1 + on * 0.03 and (bd == nil or on + off * 4 < bd) then bv, bid, bd = v, id, on + off * 4 end
        end
    end
    return bv, bid, bd
end
function Guns.yourShot(player, weapon)
    if not Guns.ON or weapon == nil or not weapon:isRanged() then return end
    local any = false
    for _ in pairs(Ride.on) do any = true break end
    if not any then return end
    local ax, ay = player:getForwardDirectionX(), player:getForwardDirectionY()
    local own = player:getVehicle()
    local v, id, d = Guns.onLine(player:getX(), player:getY(), ax, ay, weapon:getMaxRange())
    if v == nil or v == own then return end
    Guns.under(v, player)
    local chance = max(8, min(85, weapon:getHitChance() + player:getPerkLevel(Perks.Aiming) * 5 - d * 2))
    if ZombRand(100) >= chance then return end
    local rec, body = Store.get(id), HN.RT.bodies[id]
    if rec == nil or body == nil or not Guns.meets(v, rec.ride.seat, player:getX(), player:getY()) then return end
    did("yours", id)
    HN.RT.onWeaponHit(player, body, weapon, weapon:getMinDamage())
end
if Events ~= nil and Events.OnPlayerAttackFinished ~= nil then
    Events.OnPlayerAttackFinished.Add(function(player, weapon) HN.tryOnce("carguns.yours", Guns.yourShot, player, weapon) end)
end

function Guns.aimAt(rec, v)
    if v == nil then return "person" end
    local away = abs(v:getCurrentSpeedKmHour()) > 10
    return away and Traits.personality(rec, "kindness") * 0.5 + Traits.personality(rec, "caution") * 0.3 > 35 and "tyre" or "person"
end
function Guns.tyre(v, x, y)
    local best, bd = nil, nil
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        if p:getWheelIndex() ~= -1 and p:getContainerContentType() == "Air" and p:getInventoryItem() ~= nil and p:getContainerContentAmount() > 0 then
            local at = v:getAreaCenter(p:getArea())
            local d = at ~= nil and HN.dist2(at:getX(), at:getY(), x, y) or 1e9
            if bd == nil or d < bd then best, bd = p, d end
        end
    end
    if best == nil then return false end
    best:setContainerContentAmount(0, false, true)
    v:setTireInflation(best:getWheelIndex(), 0)
    Guns.count.tyres = Guns.count.tyres + 1
    local c = Drive.of(v)
    if c ~= nil then c.offN = nil end
    return true
end

function Guns.clear(car, foe) return car <= HN.Cars.FLEE_REACH and foe - car * 0.8 >= 2 end

function Guns.flee(body, rec, st, now)
    if not Guns.ON or st.away == nil or rec.ride ~= nil or HN.Cars == nil then return false end
    local x, y = body:getX(), body:getY()
    local at = HN.Cars.at(rec, x, y)
    if at == nil then return false end
    local v, h = HN.Wheels.carFor(rec, x, y, HN.Cars.FLEE_REACH)
    if v == nil or Drive.goes(v, rec) ~= true then return false end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil then return false end
    local who = HN.RT.bodies[st.away.who] or getSpecificPlayer(0)
    if who == nil then return false end
    local fx, fy = who:getX(), who:getY()
    local d = sqrt(HN.dist2(x, y, dx, dy))
    if d > Ride.DOOR and not Guns.clear(d, sqrt(HN.dist2(fx, fy, dx, dy))) then return false end
    if d > Ride.DOOR then
        if rec.goalX ~= floor(dx) or rec.goalY ~= floor(dy) then
            HN.tryOnce("carguns.pace", HN.Body.setPace, body, 1)
            HN.Walk.go(body, rec, st, floor(dx), floor(dy), floor(v:getZ()), nil, nil, "their car")
        end
        st.away.legAt = now + 3000
        return true
    end
    if Drive.enter ~= nil and HN.tryOnce("carguns.enter", Drive.enter, body, rec, st, v, 0, now) ~= "in" then return true end
    if h ~= nil and h ~= rec then HN.Cars.hand(h, rec) end
    local tx, ty = nil, nil
    if HN.Travel ~= nil then tx, ty = HN.Travel.ahead(rec, floor(x), floor(y), HN.Cars.FLEE_FAR, false, fx, fy, HN.Places.now()) end
    if tx == nil then tx, ty = floor(x + (x - fx) * 6), floor(y + (y - fy) * 6) end
    local c = Drive.take(body, rec, st, v, HN.Cars.way(v:getX(), v:getY(), tx, ty), nil, "danger")
    if c == nil then return false end
    c.loose = Drive.LOOSE
    st.away = nil
    Guns.count.fled = Guns.count.fled + 1
    HN.log(name(rec) .. " gets away from somebody by car")
    if HN.proof ~= nil then HN.proof("got away from a person by car", rec, "") end
    did("fled", rec.id)
    return true
end

function Guns.reset()
    stepAt = nil
    for k in pairs(under) do under[k] = nil end
    for k in pairs(restAt) do restAt[k] = nil end
end

return Guns
