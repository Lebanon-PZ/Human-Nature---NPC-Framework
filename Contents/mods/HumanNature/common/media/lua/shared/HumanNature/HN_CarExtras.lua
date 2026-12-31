local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Ride = require "HumanNature/HN_Ride"
local Drive = require "HumanNature/HN_Drive"
local Cars = require "HumanNature/HN_Cars"
local Car = require "HumanNature/HN_Car"
local Wheels = require "HumanNature/HN_Wheels"
local Radio = require "HumanNature/HN_Radio"
local Thread = require "HumanNature/HN_Thread"
local Order = require "HumanNature/HN_Order"

local X = {}
HN.CarExtras = X

X.ON = true
X.BEEP, X.BLAST = 0.5, 1.6
X.MOVE_MS, X.AGAIN_MS = 3000, 7000
X.CARE = 68
X.CROWD = 0.5
X.NERVE = 40
X.CALL = 70
X.CLIMATE_MS = 20000
X.WARM = { { -5, 25 }, { 5, 15 }, { 12, 8 } }
X.COOL = { { 36, -25 }, { 32, -15 }, { 28, -8 } }
X.HITCH_S = 2.1
X.TRAILER_R = 14
X.TOW_TOP = 0.75
X.TOW_KG = 80
X.count = { horn = 0, called = 0, heat = 0, window = 0, hitched = 0, unhitched = 0 }
X.last = nil

local floor, abs = math.floor, math.abs
local function did(what, id) X.last = { what = what, id = id } end
local function dead(v) return v == nil or v:isRemovedFromWorld() end

function X.horn(v, seconds)
    if not X.ON or dead(v) or v:getBatteryCharge() <= 0 or not v:hasHorn() or v:isHornSounding() then return false end
    v:onHornStart()
    HN.RT.after(seconds or X.BEEP, function() if not dead(v) then v:onHornStop() end end)
    X.count.horn = X.count.horn + 1
    did("horn")
    return true
end
function X.move(c, now)
    if not X.ON or c.waitAt == nil or now - c.waitAt < X.MOVE_MS or c.hornAt ~= nil and now - c.hornAt < X.AGAIN_MS then return end
    c.hornAt = now
    local rec = Store.get(c.id)
    if rec == nil or Traits.personality(rec, "caution") > X.CARE then return end
    X.horn(c.v, X.BEEP)
end
local crashed = Ride.crashed
Ride.crashed = function(v, f)
    HN.tryOnce("carextras.crash", function()
        local id = Ride.takenBy(v, 0, nil)
        local rec = id ~= nil and Store.get(id) or nil
        if rec ~= nil and Traits.personality(rec, "nerve") < X.NERVE then X.horn(v, X.BLAST) end
    end)
    return crashed(v, f)
end
Order.REACH.horn = X.CALL
local sounding = false
local function yours(player, v)
    local on = v:isHornSounding() == true
    if on == sounding then return end
    sounding = on
    if not on then return end
    X.count.called = X.count.called + 1
    HN.tryOnce("carextras.call", Order.give, HN.Grudge.key(player), player, "with", "horn", player:getForwardDirectionX(), player:getForwardDirectionY())
end

function X.lightbar(v, lights, siren)
    if not X.ON or dead(v) or not v:hasLightbar() then return false end
    local p = v:getPartById("lightbar")
    if p ~= nil and p:getCondition() == 0 then lights, siren = 0, 0 end
    v:setLightbarLightsMode(lights)
    v:setLightbarSirenMode(siren)
    if siren > 0 then v:setSirenStartTime(getGameTime():getWorldAgeHours()) end
    did(lights > 0 and "lights" or "dark")
    return p == nil or p:getCondition() > 0
end

function X.knob(air)
    for i = 1, #X.WARM do if air < X.WARM[i][1] then return X.WARM[i][2] end end
    for i = 1, #X.COOL do if air > X.COOL[i][1] then return X.COOL[i][2] end end
    return 0
end
function X.heater(v, air)
    local h = v:getPartById("Heater")
    if h == nil or h:getItemType() ~= nil and h:getInventoryItem() == nil then return nil end
    local d, set = h:getModData(), X.knob(air)
    if (d.active == true and (tonumber(d.temperature) or 0) or 0) == set then return set end
    d.active, d.temperature = set ~= 0, set
    v:transmitPartModData(h)
    X.count.heat = X.count.heat + 1
    did("heater")
    return set
end
function X.windows(v, air, rain, near)
    local want = nil
    if near or rain > 0.05 or air < 12 then want = false elseif air > 27 then want = true end
    if want == nil then return 0 end
    local n = 0
    for id in pairs(Ride.on) do
        local rec = Store.get(id)
        if rec ~= nil and rec.ride ~= nil and Ride.cars[id] == v then
            local p = v:getPassengerDoor(rec.ride.seat)
            local w = p ~= nil and p:getInventoryItem() ~= nil and p:findWindow() or nil
            if w ~= nil and w:isOpenable() and not w:isDestroyed() and w:isOpen() ~= want then
                w:setOpen(want)
                local wp = w:getPart()
                v:playPartSound(wp, nil, want and "Open" or "Close")
                v:transmitPartWindow(wp)
                n = n + 1
            end
        end
    end
    X.count.window = X.count.window + n
    if n > 0 then did(want and "down" or "up") end
    return n
end
local function climate(c, now)
    if c.airAt ~= nil and now - c.airAt < X.CLIMATE_MS then return end
    c.airAt = now
    local cm = getClimateManager()
    local air, rain = cm:getTemperature(), cm:getRainIntensity()
    HN.tryOnce("carextras.heater", X.heater, c.v, air)
    local under = HN.CarGuns ~= nil and HN.CarGuns.underFire(c.v, now) ~= nil
    if not under then
        local near = HN.CarSiege.near(c.v)
        HN.tryOnce("carextras.windows", X.windows, c.v, air, rain, near)
    end
end

local sets = {}
function X.set(rec, own)
    if not X.ON or rec.ride == nil then return nil end
    local v = Ride.cars[rec.id]
    if dead(v) or v:getBatteryCharge() <= 0 then return nil end
    local p = v:getPartById("Radio")
    local d = p ~= nil and p:getInventoryItem() ~= nil and p:getDeviceData() or nil
    if d == nil or not d:getIsTwoWay() then return nil end
    local r = d:getTransmitRange()
    if own ~= nil and own.r >= r then return nil end
    local s = sets[rec.id]
    if s == nil or s.v ~= v then
        s = { v = v, rd = { r = r, lo = d:getMinChannelRange(), hi = d:getMaxChannelRange(), u = 0, p = 1, at = 0, ch = d:getChannel(), on = true } }
        sets[rec.id] = s
    end
    return s.rd
end
local set = Radio.set
Radio.set = function(rec)
    local rd, e = set(rec)
    if rec ~= nil and rec.ride ~= nil then
        local mine = HN.tryOnce("carextras.radio", X.set, rec, rd)
        if mine ~= nil then return mine, nil end
    end
    return rd, e
end

local function isTrailer(v) return string.find(tostring(v:getScriptName()), "Trailer", 1, true) ~= nil end
X.isTrailer = isTrailer
function X.towing(v)
    if dead(v) or v.getVehicleTowing == nil then return nil end
    return v:getVehicleTowing()
end
local pairs2 = {}
function X.coupling(v, o)
    if v:canAttachTrailer(o, "trailer", "trailer") == true then return "trailer", "trailer" end
    local key = tostring(v:getScriptName()) .. "+" .. tostring(o:getScriptName())
    local l = pairs2[key]
    if l == nil then
        l = {}
        pairs2[key] = l
        HN.tryOnce("carextras.coupling", function()
            local a, b = v:getScript(), o:getScript()
            if a == nil or b == nil then return end
            for i = 0, a:getAttachmentCount() - 1 do
                local p = a:getAttachment(i)
                for k = 0, b:getAttachmentCount() - 1 do
                    local q = b:getAttachment(k)
                    local on = p:getCanAttach()
                    if on ~= nil and on:contains(q:getId()) then l[#l + 1] = { p:getId(), q:getId() } end
                end
            end
        end)
    end
    for i = 1, #l do if v:canAttachTrailer(o, l[i][1], l[i][2]) == true then return l[i][1], l[i][2] end end
    return nil
end
function X.gap(car1, trailer)
    return HN.tryOnce("carextras.gap", function()
        local sm = getScriptManager()
        local a, b = sm:getVehicle(car1), sm:getVehicle(trailer)
        if a == nil or b == nil then return nil end
        local p, q = a:getAttachmentById("trailer"), b:getAttachmentById("trailer")
        for i = 0, (p == nil or q == nil) and a:getAttachmentCount() - 1 or -1 do
            local on = a:getAttachment(i):getCanAttach()
            for k = 0, b:getAttachmentCount() - 1 do
                if on ~= nil and on:contains(b:getAttachment(k):getId()) then p, q = a:getAttachment(i), b:getAttachment(k) end
            end
        end
        if p == nil or q == nil then return nil end
        return abs(p:getOffset():z()) + abs(q:getOffset():z())
    end)
end
function X.trailer(v, may)
    if dead(v) or isTrailer(v) or X.towing(v) ~= nil then return nil end
    local l = Cars.snapshot(HN.now())
    for i = 1, #l do
        local o = l[i].v
        if o ~= v and not o:isRemovedFromWorld() and HN.dist2(o:getX(), o:getY(), v:getX(), v:getY()) <= X.TRAILER_R * X.TRAILER_R and isTrailer(o)
            and (may == nil or may(o)) and X.coupling(v, o) ~= nil then return o end
    end
    return nil
end
function X.pulls(o)
    local l = Cars.snapshot(HN.now())
    for i = 1, #l do
        local v = l[i].v
        if v ~= o and not v:isRemovedFromWorld() and not isTrailer(v) and HN.dist2(o:getX(), o:getY(), v:getX(), v:getY()) <= X.TRAILER_R * X.TRAILER_R
            and X.coupling(v, o) ~= nil then return v end
    end
    return nil
end
function X.hitch(v, o)
    if dead(v) or dead(o) or X.towing(v) ~= nil then return false end
    local a, b = X.coupling(v, o)
    if a == nil then return false end
    v:beginAttachingTrailer()
    v:addPointConstraint(getSpecificPlayer(0), o, a, b)
    HN.RT.after(X.HITCH_S, function() if not dead(v) then v:stopAttachingTrailer() end end)
    X.count.hitched = X.count.hitched + 1
    did("hitched")
    return true
end
function X.unhitch(v)
    if X.towing(v) == nil then return false end
    v:breakConstraint(true, false)
    X.count.unhitched = X.count.unhitched + 1
    did("unhitched")
    return true
end
function X.before(body, rec, st, v, tv, now)
    if not X.ON or tv == nil then return false end
    if st.hitchFor == tv then return st.hitchTill ~= nil and now < st.hitchTill end
    st.hitchFor, st.hitchTill = tv, nil
    local _, haul = Wheels.asks(tv.kind or tv.why, {})
    if (haul or 0) < 0.8 then return false end
    local o = X.trailer(v, function(q) return q:getModData().hnYours ~= true end)
    if o == nil or not X.hitch(v, o) then return false end
    HN.tryOnce("carextras.face", function() body:faceLocationF(o:getX(), o:getY()) end)
    HN.log(Store.fullName(rec) .. " hitches a trailer to the car")
    if HN.proof ~= nil then HN.proof("hitched a trailer", rec, tostring(o:getScriptName())) end
    st.hitchTill = now + X.HITCH_S * 1000 + 400
    return true
end
local atDoor = Cars.atDoor
Cars.atDoor = function(body, rec, st, v, tv, now)
    if HN.tryOnce("carextras.before", X.before, body, rec, st, v, tv, now) == true then return true end
    return atDoor(body, rec, st, v, tv, now)
end
local car = Drive.car
Drive.car = function(c)
    car(c)
    local o = X.ON and X.towing(c.v) or nil
    c.tow, c.drag = o, nil
    if o ~= nil and c.pull ~= nil then
        local m = math.max(300, c.v:getMass())
        c.drag = 1 + o:getMass() / m
        c.pull = math.max(Drive.PULL[1], c.pull / c.drag)
        c.top = c.top * X.TOW_TOP
        c.half = math.max((Drive.size(c.v)), (Drive.size(o)))
    end
end
X.ROUND_FROM = 3.6
X.ROUND_ASK = 24
X.ROUND_SHARP = 1.95
local function wrap(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end
function X.sharp(p, h, long)
    local step, reach = 3, math.max(9, long * 1.8)
    local heads, x, y, left = { h }, p[1], p[2], step
    local wide = math.ceil(reach / step)
    for i = 2, #p / 2 do
        local bx, by = p[i * 2 - 1], p[i * 2]
        local dx, dy = bx - x, by - y
        local l = math.sqrt(dx * dx + dy * dy)
        while l >= left and l > 0.001 do
            x, y = x + dx / l * left, y + dy / l * left
            l, left = l - left, step
            heads[#heads + 1] = math.atan2(dy, dx)
            for k = math.max(1, #heads - wide), #heads - 1 do
                if abs(wrap(heads[#heads] - heads[k])) > X.ROUND_SHARP then return true, floor(x), floor(y) end
            end
        end
        left = left - l
        x, y = bx, by
    end
    return false
end
function X.round(v, o, path)
    local long = Drive.towSize(v, o)
    if long < X.ROUND_FROM or HN.Streets == nil then return nil end
    local x, y, h = v:getX(), v:getY(), Car.heading(v)
    local at, ax, ay = X.sharp(path, h, long)
    if not at then return nil end
    HN.log("the way there doubles back at " .. ax .. "," .. ay .. ", too sharp for a trailer that long")
    local where = {}
    local ex, ey = path[#path - 1], path[#path]
    if path.park ~= nil and path.park.at then ex, ey = path.park.x, path.park.y end
    local best, asked = nil, 0
    for _, r in ipairs({ 45, 90, 160, 260, 420 }) do
        for _, turn in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
            if asked < X.ROUND_ASK then
                local vx, vy = HN.Streets.near(x + math.cos(h + turn) * r, y + math.sin(h + turn) * r, 30)
                if vx ~= nil then
                    asked = asked + 1
                    local q = Cars.streets(x, y, ex, ey, { vx, vy })
                    if q ~= nil and (best == nil or (q.len or 1e9) < best.len) then
                        local no, nx, ny = X.sharp(q, h, long)
                        if not no then best = q best.len = q.len or 1e9 elseif #where < 8 then where[#where + 1] = nx .. "," .. ny end
                    end
                end
            end
        end
        if best ~= nil then break end
    end
    if best ~= nil then
        best.park = path.park
        HN.log("no turning round here with a trailer that long: on, and round (" .. HN.round(best.len) .. " tiles, " .. HN.round(path.len or 0) .. " the other way; " .. asked .. " ways looked at)")
    else HN.log("no way found round for a trailer that long (" .. asked .. " looked at; they double back at " .. table.concat(where, " ") .. ")") end
    return best
end
do
    local start = Drive.start
    Drive.start = function(id, v, path, kmh, how, why, opt)
        local o = X.ON and path ~= nil and path.exact and X.towing(v) or nil
        local p = o ~= nil and HN.tryOnce("carextras.round", X.round, v, o, path) or nil
        if p ~= nil then
            path = p
            if opt ~= nil and opt.onto ~= nil then opt.onto = p.onto end
        end
        return start(id, v, path, kmh, how, why, opt)
    end
end
local take, put = Car.take, Car.put
Car.take = function(v)
    local o = X.ON and X.towing(v) or nil
    if o == nil then return take(v) end
    v:breakConstraint(true, false)
    local d = take(v)
    d.tow = take(o)
    return d
end
function X.behind(v, d, z, hd)
    local x, y = v:getX(), v:getY()
    local at = X.gap(tostring(v:getScriptName()), tostring(d.tow.s)) or 4.9
    for _, far in ipairs({ at + 0.3, at + 1, at + 2.5, at + 5 }) do
        local tx, ty = x - math.cos(hd) * far, y - math.sin(hd) * far
        local sq = getCell():getGridSquare(floor(tx), floor(ty), z)
        if sq ~= nil and not sq:isVehicleIntersecting() and sq:isOutside() then
            local o = put(d.tow, tx, ty, z, hd)
            if o ~= nil then return o end
        end
    end
    return nil
end
Car.put = function(d, x, y, z, hd)
    local v = put(d, x, y, z, hd)
    if v ~= nil and d.tow ~= nil then
        local o = HN.tryOnce("carextras.behind", X.behind, v, d, z or 0, hd or d.hd or 0)
        if o == nil then HN.log("no room for the trailer behind " .. tostring(d.s) .. ": it was left on the way")
        else
            HN.RT.after(1, function() if not dead(v) and not dead(o) and X.coupling(v, o) ~= nil then X.hitch(v, o) end end)
        end
        d.tow = nil
    end
    return v
end

local over = Drive.over
Drive.over = function(c, why)
    if X.ON and not dead(c.v) then
        HN.tryOnce("carextras.over", function()
            if c.bar then X.lightbar(c.v, 0, 0) end
            if (why == "blocked" or why == "stuck") and X.unhitch(c.v) then HN.log("they leave the trailer behind to get through") end
            if why == "there" and c.visit ~= nil and HN.Visit ~= nil then
                local w = HN.Visit.all()[c.visit]
                if w ~= nil and w.leg == "in" and HN.Visit.POLITE[w.k] and (HN.Roads == nil or HN.Roads.dead(w.x, w.y) < X.CROWD) then X.horn(c.v, X.BEEP) end
            end
        end)
    end
    if over ~= nil then over(c, why) end
end
function X.step(now)
    if not X.ON then return end
    for i = 1, #Drive.on do
        local c = Drive.on[i]
        if not dead(c.v) then
            HN.tryOnce("carextras.climate", climate, c, now)
            if c.visit ~= nil and c.bar == nil then
                local w = HN.Visit ~= nil and HN.Visit.all()[c.visit] or nil
                c.bar = w ~= nil and w.d ~= nil and w.d.trib == true and X.lightbar(c.v, 1, 0) or false
            end
        end
    end
    local p = getSpecificPlayer(0)
    local v = p ~= nil and p:getVehicle() or nil
    if v ~= nil and v:getDriver() == p then yours(p, v) else sounding = false end
end
function X.reset() sounding = false for k in pairs(sets) do sets[k] = nil end end

local function yourCar(c) return c.player ~= nil and c.player:getVehicle() or nil end
local function mine(c) return c.rec.party ~= nil and c.rec.party.w == c.who and c.rec.party.lost == nil end
local function meant(c)
    if c.towV == nil then
        local has = c.player ~= nil and c.player:getVehicle() == nil and mine(c) and c.rec.ride == nil and (Cars.holder(c.rec) ~= nil or HN.CarTheft.mineNear(c.player:getX(), c.player:getY(), 20))
        c.towV = has and HN.CarOrders.car(c.player, "carpark") or false
    end
    local v = c.towV
    if v and isTrailer(v) then v = v:getVehicleTowedBy() or X.pulls(v) or false end
    return v or nil
end
Thread.facts["siren.has"] = function(c) local v = yourCar(c) return v ~= nil and v:hasLightbar() == true end
Thread.facts["siren.on"] = function(c) local v = yourCar(c) return v ~= nil and v:hasLightbar() == true and v:isSirening() == true end
Thread.effects["siren"] = function(c, word)
    local v = yourCar(c)
    if v ~= nil then X.lightbar(v, word == "on" and 1 or 0, word == "on" and 1 or 0) end
end
Thread.facts["trailer.can"] = function(c) local v = meant(c) return v ~= nil and X.trailer(v) ~= nil end
Thread.facts["trailer.on"] = function(c) local v = meant(c) return v ~= nil and X.towing(v) ~= nil end
Thread.effects["hitch"] = function(c, word)
    local v = meant(c)
    if v == nil then return end
    if word == "off" then X.unhitch(v) return end
    local o = X.trailer(v)
    if o ~= nil then X.hitch(v, o) end
end

return X
