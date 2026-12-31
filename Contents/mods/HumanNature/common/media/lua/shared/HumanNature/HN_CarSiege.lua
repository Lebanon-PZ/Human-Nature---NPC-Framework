local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Health = require "HumanNature/HN_Health"
local Chase = require "HumanNature/HN_Chase"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Ride = require "HumanNature/HN_Ride"
local Drive = require "HumanNature/HN_Drive"

local Siege = {}
HN.CarSiege = Siege

Siege.ON = true
Siege.STEP_MS = 500
Siege.NEAR = 6
Siege.TARGET = 12
Siege.SLOW = 6
Siege.BITE_MS = 2300
Siege.ALARM_MS = 1500
Siege.AWAY = 90
Siege.LEFT = 50
Siege.ASK_MS = 6000
Siege.RUN_KMH = 8
Siege.AGAIN_MS = 3000
Siege.count = { bites = 0, away = 0, out = 0, run = 0, crushed = 0, wheel = 0 }
Siege.last = nil

local floor, sqrt, abs, max, min = math.floor, math.sqrt, math.abs, math.max, math.min
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function did(what, id, more) Siege.last = { what = what, id = id, more = more } end

local bitAt = {}
local state = {}
local hitAt = {}

Chase.seatHook = function(body)
    if not Siege.ON then return nil end
    local id = Ride.hidden[body]
    if id == nil then return nil end
    local v, rec = Ride.cars[id], Store.get(id)
    if v == nil or rec == nil or rec.ride == nil then return nil end
    local x, y = Ride.doorSpot(v, rec.ride.seat)
    return x or v:getX(), y or v:getY()
end

function Siege.exposed(v, seat)
    local p = v:getPassengerDoor(seat)
    if p == nil or p:getDoor() == nil then return false end
    if p:getInventoryItem() == nil or p:getDoor():isOpen() then return true end
    local w = p:findWindow()
    return w ~= nil and not w:isHittable()
end

local function at(v)
    local out = {}
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = v:getX(), v:getY(), floor(v:getZ())
    for i = 1, n or 0 do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            if dx * dx + dy * dy <= Siege.NEAR * Siege.NEAR and not zo[i]:isDead() and zo[i]:getCurrentSquare() ~= nil then out[#out + 1] = { zo[i], zx[i], zy[i] } end
        end
    end
    return out
end

function Siege.bite(z, id, rec, body, n)
    local crawler = z:isCrawling()
    if crawler then return false end
    Siege.count.bites = Siege.count.bites + 1
    local _, rear = Fight.lore()
    local kind = Fight.biteWound(rec, n, 1, rear)
    if kind == nil then return false end
    local i = Fight.bitePart(n, 1, false)
    if i > 11 then i = 1 + HN.mod(i, 8) end
    if ZombRand(100) < body:getBodyPartClothingDefense(i - 1, kind == "bi", false) then return false end
    Health.wound(rec, i, kind, nil, nil, "a zombie, through a car window")
    Health.setPartHealth(rec, i, Health.partHealth(rec, i) - (ZombRand(1000) / 1000) * (10 + ZombRand(10)))
    Health.zombieWound(rec, kind, nil, function(m) return ZombRand(m) end)
    if Store.get(id) ~= nil then
        HN.log(name(rec) .. " is " .. tostring(Fight.WOUND_WORDS[kind]) .. " on the " .. Health.PARTS[i].name .. " by a zombie, through the window of the car")
        HN.tryOnce("siege.voice", function() HN.Voice.say(body, rec, Fight.PAIN_CLIP[kind]) end)
        if HN.proof ~= nil then HN.proof("bitten in a car", rec, kind) end
        did("bite", id, kind)
        Health.checkDeath(rec)
    end
    return true
end

local function riders(v)
    local wheel, all = nil, {}
    for id in pairs(Ride.on) do
        if Ride.cars[id] == v then
            local rec = Store.get(id)
            if rec ~= nil and rec.ride ~= nil then
                all[#all + 1] = rec
                if rec.ride.seat == 0 then wheel = rec end
            end
        end
    end
    return wheel, all
end
Siege.riders = riders

function Siege.wants(rec, st, n, open, now)
    return Grey.over(rec, st, "siege.away", n * 9 + (open and 30 or 0) + pe(rec, "caution") * 0.15 - pe(rec, "nerve") * 0.1 - 14, 5, now)
end

function Siege.away(v, rec, list, now, far)
    far = far or Siege.AWAY
    local ok, how = Drive.goes(v, rec, true)
    if not ok then return false, how end
    local x, y = v:getX(), v:getY()
    local ax, ay = 0, 0
    for i = 1, #list do ax, ay = ax + list[i][2], ay + list[i][3] end
    if #list > 0 then ax, ay = ax / #list, ay / #list else ax, ay = x, y end
    local tx, ty = nil, nil
    if HN.Travel ~= nil then tx, ty = HN.Travel.ahead(rec, floor(x), floor(y), far, false, ax, ay, HN.Places.now()) end
    if tx == nil then
        local dx, dy = x - ax, y - ay
        local l = max(0.5, sqrt(dx * dx + dy * dy))
        tx, ty = floor(x + dx / l * far), floor(y + dy / l * far)
    end
    rec.ride.drv = true
    local c = Drive.start(rec.id, v, HN.Cars.way(x, y, tx, ty), nil, how, "danger", { endNear = 14, snap = 22 })
    if c == nil then rec.ride.drv = nil return false, "no way" end
    c.loose = Drive.LOOSE
    c.boarding = nil
    Siege.count.away = Siege.count.away + 1
    HN.log(name(rec) .. " drives off: " .. (list[1] ~= nil and list[1][1] == nil and "somebody shoots at them" or #list .. " of the dead at the car"))
    if HN.proof ~= nil then HN.proof("drove off from the dead", rec, #list .. " at the car") end
    did("away", rec.id, #list)
    return true, c
end

function Siege.wheel(v, all, now)
    if v:getCharacter(0) ~= nil or not v:isSeatInstalled(0) then return nil end
    local best, bs = nil, nil
    for i = 1, #all do
        local s = pe(all[i], "nerve") + 50 * Drive.fit(all[i])
        if all[i].ride.seat ~= 0 and (bs == nil or s > bs) then best, bs = all[i], s end
    end
    if best == nil then return nil end
    best.ride.seat = 0
    Siege.count.wheel = Siege.count.wheel + 1
    HN.log(name(best) .. " slides over to the wheel")
    did("wheel", best.id)
    return best
end

local function say(rec, text)
    local body = HN.RT.bodies[rec.id]
    if body ~= nil and HN.Talk ~= nil then HN.tryOnce("siege.say", HN.Talk.say, rec.id, body, text) end
end

function Siege.leftBehind(v, all)
    for i = 1, #all do
        local p = all[i].party
        if p ~= nil and HN.Party ~= nil then
            local front, fr = HN.Party.front(p.w)
            if front ~= nil and (fr == nil or fr.ride == nil) and front:getVehicle() == nil and not front:isDead()
                and HN.dist2(front:getX(), front:getY(), v:getX(), v:getY()) <= Siege.LEFT * Siege.LEFT then return front, all[i] end
        end
    end
    return nil
end

local function react(v, s, list, now)
    local wheel, all = riders(v)
    if #all == 0 then return end
    local open = false
    for i = 1, #all do if Siege.exposed(v, all[i].ride.seat) then open = true end end
    local c = Drive.of(v)
    if c ~= nil then
        if c.boarding and Siege.leftBehind(v, all) == nil and Siege.wants(wheel or all[1], HN.RT.walkState((wheel or all[1]).id), #list, open, now) then c.boarding = nil end
        return
    end
    if v:getCharacter(0) ~= nil then return end
    local left, who = Siege.leftBehind(v, all)
    if left ~= nil then
        if s.called == nil then
            s.called = true
            say(who, "Get in! They're at the car!")
            HN.log(name(who) .. " waits with the car for the one they are with, " .. #list .. " of the dead at it")
            did("waits", who.id)
        end
        if open and Siege.wants(who, HN.RT.walkState(who.id), #list, open, now) then
            for i = 1, #all do
                if not all[i].ride.hold then
                    Siege.count.out = Siege.count.out + 1
                    Ride.alight(all[i].id, "the dead are in at the windows")
                end
            end
            did("out", who.id)
        end
        return
    end
    wheel = wheel or Siege.wheel(v, all, now)
    if wheel == nil then return end
    if wheel.ride.hold then return end
    local st = HN.RT.walkState(wheel.id)
    if not Siege.wants(wheel, st, #list, open, now) then return end
    if Drive.playerAboard(v) and not open and #list < 4 then
        if s.asked == nil then
            s.asked = now
            say(wheel, "They're at the car. Where to?")
            return
        elseif now - s.asked < Siege.ASK_MS then return end
    end
    local ok, why = Siege.away(v, wheel, list, now)
    if ok then
        if Drive.playerAboard(v) then say(wheel, "Hold on. We're leaving.") end
        return
    end
    if s.dead == nil then
        s.dead = true
        say(wheel, "It won't go!")
        HN.log(name(wheel) .. " cannot drive off from the dead: " .. tostring(why))
    end
    if open and not Drive.playerAboard(v) then
        for i = 1, #all do
            Siege.count.out = Siege.count.out + 1
            Ride.alight(all[i].id, "the dead are in at the windows")
        end
        did("out", wheel.id)
    end
end

Ride.stayHook = function(rec, v)
    if not Siege.ON or not Ride.stands(v) then return false end
    local s = state[v]
    return s ~= nil and s.n ~= nil and s.n > 0 and not Siege.exposed(v, rec.ride.seat)
end

local stepAt = nil
function Siege.near(v) return state[v] ~= nil end
function Siege.step(now)
    if not Siege.ON or (stepAt ~= nil and now - stepAt < Siege.STEP_MS and now >= stepAt) then return end
    stepAt = now
    local any = false
    for _ in pairs(Ride.on) do any = true break end
    if not any then
        for v in pairs(state) do state[v] = nil end
        return
    end
    local cars = {}
    for id in pairs(Ride.on) do
        local v = Ride.cars[id]
        if v ~= nil and not v:isRemovedFromWorld() then cars[v] = true end
    end
    for v in pairs(state) do if not cars[v] then state[v] = nil end end
    for v in pairs(cars) do
        local slow = abs(v:getCurrentSpeedKmHour()) <= Siege.SLOW
        local list = slow and at(v) or {}
        local on = {}
        for i = 1, #list do
            local t = list[i][1]:getTarget()
            if t ~= nil and Ride.hidden[t] ~= nil or t ~= nil and instanceof(t, "IsoPlayer") and t:getVehicle() == v then on[#on + 1] = list[i] end
        end
        local s = state[v]
        if #on == 0 then state[v] = nil
        else
            if s == nil then
                s = { at = now }
                state[v] = s
            end
            s.n = #on
            local _, all = riders(v)
            for k = 1, #all do
                local rec = all[k]
                local seat, body = rec.ride.seat, HN.RT.bodies[rec.id]
                if body ~= nil and Siege.exposed(v, seat) then
                    local area = v:getPassengerArea(seat)
                    local n = 0
                    for i = 1, #on do if v:isInArea(area, on[i][1]) then n = n + 1 end end
                    for i = 1, #on do
                        local z = on[i][1]
                        if Store.get(rec.id) ~= nil and v:isInArea(area, z) and (bitAt[z] == nil or now - bitAt[z] >= Siege.BITE_MS or now < bitAt[z])
                            and not z:isStaggerBack() and not z:isKnockedDown() then
                            bitAt[z] = now
                            HN.tryOnce("siege.bite", Siege.bite, z, rec.id, rec, body, n)
                        end
                    end
                end
            end
            if now - s.at >= Siege.ALARM_MS then HN.tryOnce("siege.react", react, v, s, on, now) end
        end
    end
end

function Siege.wounds(rec, f, r)
    r = r or ZombRand
    local now, worst, part, sum = Health.now(), nil, nil, 0
    for _ = 1, floor(2 + f * 0.07) do
        local i = Health.hitPart(r)
        local d = max(f - 15 + 15 * r(10000) / 10000, 5) * Health.severity() * 0.9
        if Traits.has(rec, "base:thickskinned") then d = d * 0.8 elseif Traits.has(rec, "base:thinskinned") then d = d * 1.2 end
        Health.setPartHealth(rec, i, Health.partHealth(rec, i) - d)
        sum = sum + d
        if f > 40 and r(12) == 0 then
            Health.wound(rec, i, "dw", now, r, "a car")
            worst, part = "dw", i
        elseif f > 10 and worst == nil and r(4) == 0 then
            Health.wound(rec, i, "sc", now, r, "a car")
            worst, part = "sc", i
        end
    end
    return worst, part or 11, sum
end

function Siege.runOver(v, id, body, kmh, by, now)
    local rec, st = Store.get(id), HN.RT.walkState(id)
    if rec == nil or (hitAt[id] ~= nil and now - hitAt[id] < Siege.AGAIN_MS and now >= hitAt[id]) then return false end
    hitAt[id] = now
    Siege.count.run = Siege.count.run + 1
    HN.log(name(rec) .. " is hit by a car at " .. HN.round(kmh) .. " km/h")
    if HN.proof ~= nil then HN.proof("hit by a car", rec, HN.round(kmh) .. " km/h") end
    local behind = HN.Bump.behind(body, v:getX(), v:getY())
    HN.tryOnce("limbs.car", HN.Limbs.carBlow, body, v, kmh)
    HN.tryOnce("siege.fall", HN.Bump.fall, body, rec, st, behind and "knockfront" or "knockback", "is knocked down by a car", "a car")
    local w, part, dmg = Siege.wounds(rec, kmh)
    HN.tryOnce("siege.sound", function() body:getEmitter():playSound("VehicleHitCharacter") end)
    local killed = Health.checkDeath(rec) == true or Store.get(id) == nil
    did("run", id, kmh)
    if by ~= nil then HN.tryOnce("siege.blame", HN.RT.struckBy, id, rec, body, by, w, dmg, Health.PARTS[part].name, true, killed, "being hit by a car") end
    return true
end

local f3 = nil
function Siege.hits(v, by, now, ours)
    local kmh = v:getCurrentSpeedKmHour()
    if abs(kmh) < Siege.RUN_KMH then return end
    if f3 == nil then f3 = Vector3f.new() end
    v:getForwardVector(f3)
    local fx, fy = f3:x(), f3:z()
    local l = sqrt(fx * fx + fy * fy)
    if l < 0.001 then return end
    fx, fy = fx / l, fy / l
    local half, nose = Drive.size(v)
    local x, y, z = v:getX(), v:getY(), floor(v:getZ())
    local reach = nose + 0.3 + abs(kmh) / 3.6 * 0.25
    local function under(px, py)
        local dx, dy = px - x, py - y
        local on, off = dx * fx + dy * fy, abs(dy * fx - dx * fy)
        if kmh < 0 then on = -on end
        return on > -nose and on < reach and off < half + 0.25
    end
    for id, body in pairs(HN.RT.bodies) do
        if Ride.hidden[body] == nil and floor(body:getZ()) == z then
            local bx, by2 = body:getX(), body:getY()
            if abs(bx - x) < 9 and abs(by2 - y) < 9 and under(bx, by2) then HN.tryOnce("siege.run", Siege.runOver, v, id, body, abs(kmh), by, now) end
        end
    end
    if ours then
        local n, zx, zy, zz, zo = Flee.zombies()
        for i = 1, n or 0 do
            if zz[i] == z and abs(zx[i] - x) < 9 and abs(zy[i] - y) < 9 then
                local o = zo[i]
                if not o:isDead() and (o:isCrawling() or o:isOnFloor()) and under(o:getX(), o:getY()) and (bitAt[o] == nil or now - bitAt[o] > 900) then
                    bitAt[o] = now
                    Siege.count.crushed = Siege.count.crushed + 1
                    HN.tryOnce("siege.crush", function()
                        o:setHealth(o:getHealth() - min(2, abs(kmh) / 3.6 / 10))
                        o:playHurtSound()
                        if o:getHealth() <= 0 then o:Kill(nil) end
                    end)
                end
            end
        end
    end
end

function Siege.yours(now)
    if not Siege.ON then return end
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        local v = p ~= nil and p:getVehicle() or nil
        if v ~= nil and v:getDriver() == p then Siege.hits(v, p, now, false) end
    end
end

function Siege.dies(rec, body)
    if rec.ride == nil then return end
    local v, seat = Ride.cars[rec.id], rec.ride.seat
    if v == nil or v:isRemovedFromWorld() then return end
    local c = Drive.of(v)
    local drove, path, leg = seat == 0 and c ~= nil and c.id == rec.id, c ~= nil and c.coarse or c ~= nil and c.path or nil, c ~= nil and c.ci or nil
    local x, y = Ride.outSpot(v, seat, v:getX(), v:getY(), floor(v:getZ()))
    if drove then
        Drive.stop(v, "stopped")
        v:setBrakingForce(0)
    end
    Ride.on[rec.id], Ride.cars[rec.id] = nil, nil
    rec.ride = nil
    if body ~= nil then
        Ride.show(body)
        if x ~= nil then body:setX(x) body:setY(y) body:setLastX(x) body:setLastY(y) end
    end
    if not drove then return end
    HN.log(name(rec) .. " dies at the wheel")
    HN.RT.after(1.2, function()
        if v:isRemovedFromWorld() then return end
        local wheel, all = riders(v)
        if wheel == nil and v:getCharacter(0) == nil then wheel = Siege.wheel(v, all, HN.now()) end
        if wheel ~= nil then
            wheel.ride.drv = nil
            say(wheel, "I've got the wheel!")
        end
    end)
end

function Siege.reset()
    stepAt = nil
    for k in pairs(bitAt) do bitAt[k] = nil end
    for k in pairs(state) do state[k] = nil end
    for k in pairs(hitAt) do hitAt[k] = nil end
end

return Siege
