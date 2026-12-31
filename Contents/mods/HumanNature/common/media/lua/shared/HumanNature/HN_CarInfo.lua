local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Wheels = require "HumanNature/HN_Wheels"
local Cars = require "HumanNature/HN_Cars"

local CI = {}
HN.CarInfo = CI

CI.R = 25
CI.BY = 15
CI.YARD = 25

local names = {}
function CI.name(t)
    if t == nil then return getText("IGUI_HN_car_some") end
    if names[t] == nil then
        local n = nil
        HN.tryOnce("carinfo.name", function()
            local sc = getScriptManager():getVehicle(t)
            local k = sc ~= nil and (sc:getCarModelName() or sc:getName()) or nil
            local s = k ~= nil and getText("IGUI_VehicleName" .. k) or nil
            if s ~= nil and string.find(s, "IGUI_", 1, true) == nil then n = s end
        end)
        names[t] = n or getText("IGUI_HN_car_some")
    end
    return names[t]
end

local function share(v)
    local t = v:getPartById("GasTank")
    if t == nil or t:getContainerCapacity() <= 0 then return 0 end
    return t:getContainerContentAmount() / t:getContainerCapacity()
end

function CI.here(b, people)
    local out, seen = {}, {}
    local who = getSpecificPlayer(0)
    for i = 1, #people do
        local r = people[i]
        local n = HN.Talk.nameFor(r, who)
        if r.car ~= nil then
            local a, cap = Wheels.tank(r.car)
            out[#out + 1] = { name = CI.name(r.car.s or r.carS), who = n, tank = a / math.max(1, cap), out = HN.RT.bodies[r.id] == nil and (r.tv ~= nil or r.ppCar == true) or nil }
        elseif r.carId ~= nil and not seen[r.carId] then
            seen[r.carId] = true
            local v = Cars.find(r.carId)
            out[#out + 1] = { name = CI.name(r.carS), who = n, tank = v ~= nil and share(v) or 0, out = v == nil or r.ride ~= nil or nil }
        end
    end
    local x, y = b.x, b.y
    if x ~= nil then
        local l = Cars.snapshot(HN.now())
        for i = 1, #l do
            local v = l[i].v
            if not v:isRemovedFromWorld() and not seen[l[i].id] and v:getModData().hnYours == true and HN.dist2(v:getX(), v:getY(), x, y) <= CI.YARD * CI.YARD then
                out[#out + 1] = { name = CI.name(tostring(v:getScriptName())), tank = share(v) }
            end
        end
    end
    return out
end

function CI.seen(rec, body, now)
    local p, h = getSpecificPlayer(0), Cars.holder(rec)
    if p == nil or h == nil or h.carId == nil or HN.Group == nil then return end
    local gid = HN.Group.of(rec)
    if gid == nil or HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) > CI.R * CI.R then return end
    if rec.ride == nil and (h.carAt == nil or HN.dist2(h.carAt.x, h.carAt.y, body:getX(), body:getY()) > CI.BY * CI.BY) then return end
    if p:CanSee(body) ~= true then return end
    Store.houses("carseen")["g" .. tostring(gid)] = { s = h.carS, at = HN.Places.now() }
end
function CI.seenOf(gid)
    local e = gid ~= nil and Store.houses("carseen")["g" .. tostring(gid)] or nil
    return e ~= nil and CI.name(e.s) or nil
end

return CI
