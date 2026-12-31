local HN = require "HumanNature/HN_Core"
local Traits = require "HumanNature/HN_Traits"

local Worth = {}
HN.CarWorth = Worth

Worth.UNIT = { boot = 0.1, speed = 0.1, quiet = 0.125, sound = 0.1, rough = 4, armour = 1.5, spare = 0.7 }
Worth.SEAT = 7
Worth.JOB = {
    own = { boot = 0.7, speed = 0.5, quiet = 0.5, sound = 0.8, rough = 0.5, armour = 0.6, spare = 1, seat = 1 },
    supply = { boot = 1.3, speed = 0.2, quiet = 0.5, sound = 0.6, rough = 0.3, armour = 0.3, spare = 0, seat = 0.8 },
    scout = { boot = 0, speed = 0.7, quiet = 1.4, sound = 0.6, rough = 0.8, armour = 0.3, spare = 0, seat = 1 },
    raid = { boot = 0.6, speed = 0.4, quiet = 0.6, sound = 0.6, rough = 0.5, armour = 1.4, spare = 0, seat = 1.3 },
    trade = { boot = 1.2, speed = 0.2, quiet = 0.3, sound = 0.7, rough = 0.2, armour = 0.6, spare = 0, seat = 1 },
    danger = { boot = 0, speed = 1.2, quiet = 0, sound = 1.2, rough = 0.6, armour = 0.3, spare = 0, seat = 1.5 },
}
Worth.LIKE = { scavenge = "supply", food = "supply", route = "trade", patrol = "scout", visit = "own", home = "own" }
Worth.GAIN = 9
Worth.LOYAL = 0.06
Worth.KIND = {
    { "Sport", 2, 40, 120, 0.8 }, { "Luxury", 5, 55, 110, 0.8 }, { "SmallCar", 4, 35, 85, 0.8 }, { "StationWagon", 5, 90, 85, 0.8 }, { "StepVan", 2, 200, 60, 0.8 },
    { "PickUpVan", 2, 130, 65, 1.1 }, { "PickUp", 2, 110, 65, 1.1 }, { "Van", 6, 130, 60, 0.8 }, { "SUV", 5, 80, 80, 1.1 }, { "OffRoad", 4, 45, 80, 1.4 }, { "Car", 4, 50, 90, 0.8 },
}

local max, min, abs = math.max, math.min, math.abs

function Worth.byName(script)
    local s = tostring(script or "Car")
    for i = 1, #Worth.KIND do
        local q = Worth.KIND[i]
        if string.find(s, q[1], 1, true) ~= nil then return { s = q[2], b = q[3], t = q[4], r = q[5], a = 0 } end
    end
    return { s = 4, b = 50, t = 80, r = 0.8, a = 0 }
end

function Worth.facts(v, close)
    local k = Worth.byName(v:getScriptName())
    HN.tryOnce("carworth.facts", function()
        k.s, k.t = v:getMaxPassengers(), HN.round(v:getMaxSpeed())
        local p, box = HN.Car.boot(v)
        k.b = p ~= nil and p:getContainerCapacity() or (box ~= nil and box:getCapacity()) or 0
        k.r = HN.round(v:getOffroadEfficiency() * 10) / 10
        local CA = HN.CarArmour
        if CA ~= nil and CA.fitted ~= nil then k.a = CA.fitted(v) end
        if close then
            k.l = v:getEngineLoudness()
            local e = v:getPartById("Engine")
            k.c = e ~= nil and e:getCondition() or 0
        end
    end)
    return k
end
function Worth.paper(d)
    local k = d.k or Worth.byName(d.s)
    if d.eng ~= nil then k.l = d.eng[2] end
    for i = 1, d.parts ~= nil and #d.parts or 0 do if d.parts[i].id == "Engine" then k.c = d.parts[i].c end end
    return k
end

function Worth.sum(rec, k, job, folk)
    local J, U = Worth.JOB[job] or Worth.JOB[Worth.LIKE[job] or "own"], Worth.UNIT
    k = k or Worth.byName(nil)
    local care, nerve = 50, 50
    if rec ~= nil then care, nerve = Traits.personality(rec, "caution"), Traits.personality(rec, "nerve") end
    local v = (k.b or 0) * U.boot * J.boot
        + ((k.t or 80) - 60) * U.speed * J.speed * (0.5 + nerve / 100)
        + (80 - (k.l or 60)) * U.quiet * J.quiet * (0.5 + care / 100)
        + ((k.c or 60) - 50) * U.sound * J.sound
        + ((k.r or 0.8) - 0.8) * U.rough * J.rough
        + (k.a or 0) * U.armour * J.armour * (0.5 + care / 100)
    local seats = k.s or 4
    folk = folk or 1
    v = v + min(3, max(0, seats - folk)) * U.spare * J.spare - max(0, folk - seats) * Worth.SEAT * J.seat
    return v
end

function Worth.better(rec, new, old, folk, add)
    if add then return min(max(0, folk - (old.s or 4)), new.s or 4) * Worth.SEAT - Worth.GAIN * 0.5 end
    return Worth.sum(rec, new, "own", folk) - Worth.sum(rec, old, "own", folk) - Worth.GAIN - (Traits.personality(rec, "loyalty") - 50) * Worth.LOYAL
end

function Worth.words(k)
    local out = {}
    if (k.t or 0) >= 110 then out[#out + 1] = "fast" elseif (k.t or 80) <= 65 then out[#out + 1] = "slow" end
    if (k.b or 0) >= 100 then out[#out + 1] = "carries a lot" elseif (k.b or 50) <= 35 then out[#out + 1] = "carries little" end
    if (k.l or 60) <= 35 then out[#out + 1] = "quiet" elseif (k.l or 60) >= 85 then out[#out + 1] = "loud" end
    if (k.a or 0) >= 2 then out[#out + 1] = "armoured" end
    return table.concat(out, ", ")
end

return Worth
