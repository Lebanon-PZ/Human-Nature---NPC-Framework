local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Health = require "HumanNature/HN_Health"
require "HumanNature/HN_Car"
require "HumanNature/HN_Drive"
require "HumanNature/HN_Ride"

local Keys = {}
HN.CarKeys = Keys

Keys.ON = true
Keys.OVER_MS = 1500
Keys.GLASS_MS = 1200
Keys.GLASS_R = 12
Keys.NEAR = 40
Keys.WORTH = { need = 40, noise = 22, caution = 0.25, kind = 0.1, grey = 5 }
Keys.count = { smashed = 0, alarm = 0, locked = 0, took = 0 }
Keys.last = nil

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function did(rec, what) Keys.last = { id = rec ~= nil and rec.id or nil, what = what } end

local function find(list, kid, depth)
    for i = 1, list ~= nil and #list or 0 do
        local e = list[i]
        if e.kid == kid then return e end
        if e.n ~= nil and e.worn and depth < 3 then
            local x = find(e.n, kid, depth + 1)
            if x ~= nil then return x end
        end
    end
    return nil
end
function Keys.carried(rec, kid)
    if kid == nil or kid <= 0 then return nil end
    return find(rec.inv, kid, 1)
end

function Keys.yours(rec, kid)
    if kid == nil or kid <= 0 or rec.party == nil or rec.party.lost ~= nil then return nil end
    local p = getSpecificPlayer(0)
    if p == nil or rec.party.w ~= HN.Grudge.key(p) or rec.x == nil or HN.dist2(p:getX(), p:getY(), rec.x, rec.y) > Keys.NEAR * Keys.NEAR then return nil end
    return p:getInventory():haveThisKeyId(kid)
end

function Keys.has(rec, v)
    local kid = v:getKeyId()
    if Keys.carried(rec, kid) ~= nil then return true end
    if Keys.yours(rec, kid) ~= nil then return true, "you" end
    if rec.hh == nil or HN.Cars == nil then return false end
    local l = HN.Cars.mates(rec)
    for i = 2, #l do
        local o = l[i]
        if o.x ~= nil and rec.x ~= nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= Keys.NEAR * Keys.NEAR and Keys.carried(o, kid) ~= nil then return true, o end
    end
    return false
end

function Keys.give(from, to, kid)
    local e = Keys.carried(from, kid)
    if e == nil or from == to then return false end
    if not Carry.drop(from, e) then return false end
    Carry.put(to, e)
    return true
end

function Keys.own(rec, e)
    if e.kid == nil then return false end
    if rec.carKid == e.kid and (rec.carId ~= nil or rec.car ~= nil) then return true end
    return rec.car ~= nil and rec.car.keyId == e.kid
end

local function pocket(rec, v, item)
    item = item or v:getCurrentKey() or v:createVehicleKey()
    if item == nil then return false end
    local e = Carry.read(item)
    e.kid = v:getKeyId()
    Carry.put(rec, e)
    return true
end

function Keys.turn(rec, v)
    if v:isKeysInIgnition() then return true end
    local ok, who = Keys.has(rec, v)
    if ok ~= true then return false end
    if who == "you" then
        local item = Keys.yours(rec, v:getKeyId())
        local c = item:getContainer()
        c:Remove(item)
        if HN.Car.ignition(v, true, item) == true then return true end
        c:AddItem(item)
        return false
    end
    local from = who or rec
    local e = Keys.carried(from, v:getKeyId())
    if e == nil or not Carry.drop(from, e) then return false end
    if HN.Car.ignition(v, true, Carry.make(e)) ~= true then
        Carry.put(rec, e)
        return false
    end
    return true
end

local function inside(rec, v)
    if HN.Drive.playerAboard(v) then return true end
    for id in pairs(HN.Ride.on) do if id ~= rec.id and HN.Ride.cars[id] == v then return true end end
    return false
end

function Keys.leave(rec, v)
    if not Keys.ON or rec.carId == nil or rec.carId ~= v:getSqlId() or v:isRemovedFromWorld() then return false end
    if inside(rec, v) then return false end
    if v:isKeysInIgnition() then
        local item = HN.Car.ignition(v, false)
        if item == nil or not pocket(rec, v, item) then return false end
        Keys.count.took = Keys.count.took + 1
    end
    rec.carKid = v:getKeyId()
    if Keys.carried(rec, v:getKeyId()) == nil then return false end
    HN.RT.after(HN.Ride.SHUT_S + 0.2, function() if not v:isRemovedFromWorld() and not inside(rec, v) then Keys.lock(rec, v) end end)
    return true
end
function Keys.lock(rec, v)
    local any = nil
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        local d = p:getDoor()
        if d ~= nil and p:getId() ~= "EngineDoor" and p:getInventoryItem() ~= nil and not d:isLockBroken() and not d:isOpen() and not d:isLocked() then
            d:setLocked(true)
            any = p
        end
    end
    if any ~= nil then
        v:playPartSound(any, nil, "Lock")
        Keys.count.locked = Keys.count.locked + 1
        did(rec, "locked")
    end
    return true
end

local function through(part)
    local wp = part ~= nil and part:getChildWindow() or nil
    if wp == nil then return false end
    if wp:getInventoryItem() == nil then return true end
    local w = wp:getWindow()
    return w ~= nil and (w:isOpen() or w:isDestroyed())
end
local function free(v, seat)
    local p = v:getPassengerDoor(seat)
    local d = p ~= nil and p:getDoor() or nil
    if d == nil or p:getInventoryItem() == nil then return true, p end
    return not d:isLocked(), p
end

function Keys.worth(rec, o)
    local W = Keys.WORTH
    return (o.need or 0) * W.need - (o.dead or 0) * W.noise - Traits.personality(rec, "caution") * W.caution
        - Traits.personality(rec, "kindness") * W.kind * (o.yours and 2 or 1)
end
function Keys.would(rec, st, v, now)
    local need = 0.6
    if st ~= nil and st.fleeing then need = 1
    elseif rec.carId ~= nil and rec.carId == v:getSqlId() then need = 0.9 end
    local dead = HN.Roads ~= nil and HN.tryOnce("carkeys.dead", HN.Roads.dead, v:getX(), v:getY()) or 0
    return Grey.over(rec, st, "carkeys.smash", Keys.worth(rec, { need = need, dead = dead, yours = v:getModData().hnYours == true }), Keys.WORTH.grey, now or HN.now())
end

function Keys.way(rec, v, seat, st, now)
    local ok, part = free(v, seat)
    if ok then return "open" end
    if SandboxVars ~= nil and SandboxVars.VehicleEasyUse == true then return "key" end
    if v:isKeyIsOnDoor() then return "door" end
    if inside(rec, v) then return "inside" end
    if Keys.has(rec, v) == true then return "key" end
    if through(part) then return "hand" end
    for s = 0, v:getMaxPassengers() - 1 do
        if s ~= seat then
            local f, p = free(v, s)
            if p ~= nil and (f or through(p)) then return "over" end
        end
    end
    local wp = part:getChildWindow()
    local w = wp ~= nil and wp:getWindow() or nil
    if w ~= nil and w:isHittable() and Keys.would(rec, st or HN.RT.walkState(rec.id), v, now) then return "smash" end
    return nil
end

function Keys.opened(rec, v, key)
    if v:isPreviouslyEntered() then return false end
    v:setPreviouslyEntered(true)
    if not v:isAlarmed() or v:isKeysInIgnition() or key or Keys.carried(rec, v:getKeyId()) ~= nil then return false end
    v:triggerAlarm()
    Keys.count.alarm = Keys.count.alarm + 1
    HN.log(name(rec) .. " sets off the alarm of a car")
    if HN.proof ~= nil then HN.proof("car alarm set off", rec, "") end
    did(rec, "alarm")
    return true
end

function Keys.smash(body, rec, st, v, seat, now)
    local wp = v:getPassengerDoor(seat):getChildWindow()
    local h = HN.Fight ~= nil and HN.Fight.held ~= nil and HN.Fight.held[rec.id] or nil
    local armed = h ~= nil and h.e ~= nil
    wp:getWindow():hit(body)
    local x, y, z = floor(body:getX()), floor(body:getY()), floor(body:getZ())
    HN.tryOnce("carkeys.sound", function()
        getWorldSoundManager():addSound(body, x, y, z, Keys.GLASS_R, Keys.GLASS_R)
    end)
    if not armed then
        Health.wound(rec, 2, "sc", Health.now(), nil, "the glass of a car window")
        HN.tryOnce("carkeys.voice", function() HN.Voice.say(body, rec, "PainFromGlassCut") end)
    end
    Keys.count.smashed = Keys.count.smashed + 1
    HN.log(name(rec) .. " smashes a window of a car")
    if HN.proof ~= nil then HN.proof("car window smashed", rec, armed and "" or "with bare hands: a scratch") end
    did(rec, "smashed")
end

function Keys.enter(body, rec, st, v, seat, now)
    if not Keys.ON then return "in" end
    if st.carIn ~= nil then
        local same = st.carIn == v
        st.carIn = nil
        if same then return "in" end
    end
    if st.carDoor ~= nil and st.carDoor.v == v and now < st.carDoor.till and now >= st.carDoor.at then return "busy" end
    local was = st.carDoor
    st.carDoor = nil
    local how = Keys.way(rec, v, seat, st, now)
    if how == nil then did(rec, "shut") return nil end
    if how == "smash" then
        Keys.smash(body, rec, st, v, seat, now)
        st.carDoor = { v = v, at = now, till = now + Keys.GLASS_MS }
        return "busy"
    end
    if how == "over" and (was == nil or was.v ~= v) then
        st.carDoor = { v = v, at = now, till = now + Keys.OVER_MS }
        return "busy"
    end
    if how == "door" then
        pocket(rec, v)
        v:setKeyIsOnDoor(false)
        v:setCurrentKey(nil)
    end
    local part = v:getPassengerDoor(seat)
    local d = part ~= nil and part:getDoor() or nil
    if d ~= nil and d:isLocked() then
        d:setLocked(false)
        v:playPartSound(part, nil, "Unlock")
    end
    if how ~= "inside" then Keys.opened(rec, v, how == "key" or how == "door") end
    return "in"
end

HN.Drive.hasKey = function(rec, v) return (Keys.has(rec, v)) end
HN.Drive.wayIn = function(rec, v) return not Keys.ON or Keys.way(rec, v, 0) ~= nil end
HN.Drive.enter = Keys.enter
HN.Drive.turnKey = Keys.turn
HN.Ride.leftHook = function(rec, v, seat, drove) if drove then Keys.leave(rec, v) end end

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if rec.cars == nil or item == nil or string.find(item:getFullType(), "Key", 1, true) == nil then return false end
    local kid = item:getKeyId()
    if kid == nil or kid <= 0 then return false end
    for i = 1, #rec.cars do
        if rec.cars[i].kid == kid then
            rec.cars[i].no, rec.cars[i].l = nil, nil
            return true
        end
    end
    return false
end

return Keys
