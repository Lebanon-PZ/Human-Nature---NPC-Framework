local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Health = require "HumanNature/HN_Health"
local Weather = require "HumanNature/HN_Weather"
local Look = require "HumanNature/HN_Look"
local Dress = require "HumanNature/HN_Dress"
local Sched = require "HumanNature/HN_Sched"

local Outfit = {}
HN.Outfit = Outfit

Outfit.ON = true
Outfit.JOB = 0.3
Outfit.JOB_LESS = { constructionworker = 0.4, engineer = 0.4, electrician = 0.4, carpenter = 0.5, burgerflipper = 0.4, chef = 0.5 }
Outfit.MATCH = 0.35
Outfit.ROAD = { 45, 150, 0.5 }
Outfit.COLD, Outfit.HOT = 12, 20
Outfit.FROST = 5
Outfit.THICK = 0.5
Outfit.DIRT = { 0.06, 0.75, 40 }
Outfit.HOLES = { 5, 80 }
Outfit.HOUSE = { 0.7, 0.5 }
Outfit.SKIN = 0.55
Outfit.AGAIN = 0.1

local VEST = { "Base.Vest_HighViz", "Base.Hat_HardHat" }
Outfit.JOBS = {
    burgerflipper = { { "Cook_Spiffos" }, { "Waiter_Spiffo" }, { "Cook_Jays" }, { "Waiter_Jays" } },
    chef = { { "Chef" }, { "Cook_Generic" }, { "Waiter_Restaurant" }, { "Waiter_Diner" } },
    securityguard = { { "Security", "m" }, { "MallSecurity", "m" }, { "AmbulanceDriver", "f" } },
    policeofficer = { { "Police" }, { "Police" }, { "Sheriff_Deputy" }, { "PoliceState" } },
    fireofficer = { { "Fireman" } },
    parkranger = { { "Ranger" } },
    nurse = { { "Nurse" }, { "Nurse" }, { "AmbulanceDriver" } },
    doctor = { { "Doctor" }, { "Doctor" }, { "Nurse" }, { "Pharmacist" } },
    constructionworker = { { "ConstructionWorker", "m" }, { "ConstructionWorker", "m" }, { "Foreman", "m" }, { "Generic04", "f", VEST } },
    carpenter = { { "McCoys", "m" }, { "Generic03", "f", { "Base.Apron_Leather" } } },
    lumberjack = { { "McCoys", "m" }, { "Woodcut", "m" }, { "Generic03", "f" } },
    repairman = { { "Mechanic", "m" }, { "Sanitation" } },
    mechanics = { { "Mechanic", "m" }, { "Mechanic", "m" }, { "Gas2Go" }, { "Fossoil" }, { "Sanitation", "f" } },
    electrician = { { "Mechanic", "m" }, { "Generic04", nil, VEST } },
    engineer = { { "Foreman", "m" }, { "OfficeWorker", "m" }, { "OfficeWorkerSkirt", "f" }, { "Generic04", "f", VEST } },
    metalworker = { { "MetalWorker", "m" }, { "Sanitation", "f" } },
    smither = { { "Generic03", nil, { "Base.Apron_Leather" } } },
    farmer = { { "Farmer" } },
    rancher = { { "Farmer" }, { "Trader" }, { "YoungCowpoke" } },
    fisherman = { { "Fisherman", "m" }, { "Camper" } },
    fitnessinstructor = { { "FitnessInstructor" } },
    tailor = { { "Classy" }, { "OfficeWorker", "m" }, { "OfficeWorkerSkirt", "f" } },
    burglar = { { "Thug", "m" }, { "Grunge" } },
    veteran = { { "Veteran", "m" }, { "Hunter", "m" }, { "Generic03", "f", { "Base.Jacket_ArmyCamoGreen" } } },
}
Outfit.EVERYDAY = {
    { "Generic01" }, { "Generic01" }, { "Generic02" }, { "Generic02" }, { "Generic03" }, { "Generic03" }, { "Generic04" }, { "Generic04" }, { "Generic05" }, { "Generic05" },
    { "Generic_Skirt", "f" }, { "Generic_Skirt", "f" }, { "Young" }, { "Student" }, { "Teacher" }, { "Classy" }, { "Tourist" }, { "Golfer" }, { "Redneck" }, { "Retiree" }, { "Hobbyist" },
    { "Cyclist" }, { "SportsFan" }, { "BaseballFan_KY" }, { "Camper" }, { "Backpacker" }, { "Grunge" }, { "Trucker" }, { "Evacuee" }, { "OfficeWorker", "m" }, { "OfficeWorkerSkirt", "f" },
    { "Postal" }, { "Farmer" }, { "Hunter", "m" }, { "Bowling" }, { "Biker" }, { "Rocker" },
}
Outfit.ROADS = { { "Survivalist" }, { "Survivalist03" }, { "Evacuee" }, { "Hobbo" }, { "Backpacker" }, { "Camper" }, { "Hunter", "m" } }

Outfit.TROUSERS = { "Base.Trousers_Denim", "Base.Trousers_JeanBaggy", "Base.Trousers_DefaultTEXTURE_TINT", "Base.Trousers_Black" }
Outfit.SHOES = { "Base.Shoes_TrainerTINT", "Base.Shoes_WorkBoots", "Base.Shoes_Black" }
Outfit.LAYERS = {
    { "Base.Jumper_RoundNeck", "Base.Jumper_PoloNeck", "Base.Jumper_VNeck", "Base.HoodieDOWN_WhiteTINT" },
    { "Base.Jacket_WhiteTINT", "Base.Jacket_Black", "Base.Jacket_Varsity", "Base.Jacket_PaddedDOWN", "Base.JacketLong_Random" },
    { "Base.Hat_Beany" },
    { "Base.Scarf_White", "Base.Scarf_StripeBlackWhite" },
    { "Base.Gloves_LeatherGloves", "Base.Gloves_LeatherGlovesBlack" },
}
local LEGS = { ["shortpants"] = true, ["shortsshort"] = true, ["skirt"] = true }

local floor, min, max, exp = math.floor, math.min, math.max, math.exp

local function dice(rec, what) return Dice.for01(rec, "outfit." .. what, 1) end
local function pick(list, r) return list[min(#list, 1 + floor(r * #list))] end

local function fitting(list, female)
    local out = {}
    for i = 1, #list do if list[i][2] == nil or list[i][2] == (female and "f" or "m") then out[#out + 1] = list[i] end end
    return out
end

Outfit.daysHook = nil
function Outfit.days()
    if Outfit.daysHook ~= nil then return Outfit.daysHook() end
    local sv = SandboxVars ~= nil and SandboxVars.TimeSinceApo or nil
    return getGameTime():getWorldAgeHours() / 24 + (type(sv) == "number" and max(0, sv - 1) * 30 or 0)
end
Outfit.airHook = nil
function Outfit.air()
    if Outfit.airHook ~= nil then return Outfit.airHook() end
    return HN.tryOnce("outfit.air", function() return getClimateManager():getSeason():getDayMeanTemperature() end) or Weather.outside()
end

local function boss(rec)
    local b = HN.Band ~= nil and HN.Band.of(rec) or nil
    if b == nil or b.k ~= "work" then return nil end
    return Store.get(b.who[1])
end

function Outfit.choose(rec)
    local w = boss(rec)
    if w ~= nil and w.prof ~= nil and dice(rec, "match") < Outfit.MATCH * (Outfit.JOB_LESS[Traits.short(w.prof)] or 1) then
        local list = Outfit.JOBS[Traits.short(w.prof)]
        local o = list ~= nil and pick(fitting(list, rec.female), Dice.roll01(tostring(rec.band) .. "|outfit")) or nil
        if o ~= nil then return o[1], o[3], "work" end
    end
    local own = rec.prof ~= nil and Outfit.JOBS[Traits.short(rec.prof)] or nil
    if own ~= nil and dice(rec, "job") < Outfit.JOB * (Outfit.JOB_LESS[Traits.short(rec.prof)] or 1) then
        local o = pick(fitting(own, rec.female), dice(rec, "which"))
        if o ~= nil then return o[1], o[3], "job" end
    end
    local R, d = Outfit.ROAD, Outfit.days()
    local road = R[3] * min(1, max(0, (d - R[1]) / (R[2] - R[1])))
    if dice(rec, "road") < road then return pick(fitting(Outfit.ROADS, rec.female), dice(rec, "which"))[1], nil, "road" end
    return pick(fitting(Outfit.EVERYDAY, rec.female), dice(rec, "which"))[1], nil, "day"
end

local newLook = Look.newLook
Look.newLook = function(rec)
    newLook(rec)
    if Outfit.ON then rec.lk = 1 end
end
local dress = Look.dress
Look.dress = function(body, rec, isNew)
    if Outfit.ON and rec.lk == 1 and rec.outfitId == nil and rec.id ~= nil then
        HN.tryOnce("outfit.choose", function()
            local why
            local plain = HN.Wardrobe ~= nil and HN.Wardrobe.begin(rec) or nil
            if plain ~= nil then rec.outfit, rec.over, why = plain, nil, "under their own"
            else rec.outfit, rec.over, why = Outfit.choose(rec) end
            HN.dlog(Store.fullName(rec) .. " (" .. tostring(rec.prof) .. ") is dressed as " .. rec.outfit .. " (" .. why .. ")")
        end)
    end
    return dress(body, rec, isNew)
end

function Outfit.add(rec, t)
    local item = instanceItem(t)
    if item == nil then return false end
    local s = Dress.spot(t)
    for _, e in ipairs(rec.wear or {}) do if s and Dress.clash(s, Dress.spot(e.t)) then return false end end
    local e = Carry.read(item)
    if e == nil then return false end
    e.old = true
    rec.wear = rec.wear or {}
    rec.wear[#rec.wear + 1] = e
    return true
end
local function off(rec, t) rec.bare = rec.bare or {} rec.bare[t] = true end

local function types(body, rec)
    local out, iv = {}, body:getItemVisuals()
    for i = 0, iv:size() - 1 do
        local t = iv:get(i):getItemType()
        if t ~= nil and Weather.garment(t) and not (rec.bare ~= nil and rec.bare[t]) then out[#out + 1] = t end
    end
    return out
end
local function place(t) local s = Dress.spot(t) return s and (string.gsub(s.n, "^.*:", "")) or "" end
local function covers(t, part)
    for _, p in ipairs(Weather.garment(t).on) do if p == part then return true end end
    return false
end

local function one(body, rec, list, r)
    local at = floor(r * #list)
    for i = 0, #list - 1 do
        local t, free = list[1 + HN.mod(at + i, #list)], true
        for _, b in ipairs(types(body, rec)) do if Dress.clash(Dress.spot(t), Dress.spot(b)) then free = false end end
        if free and Outfit.add(rec, t) then return true end
    end
    return false
end
local function decent(body, rec)
    local lost = false
    for t in pairs(rec.bare or {}) do if Dress.legs(t) then lost = true end end
    if not lost then return end
    for _, t in ipairs(types(body, rec)) do if Dress.legs(t) then return end end
    for _, e in ipairs(rec.wear or {}) do if Dress.legs(e.t) then return end end
    Outfit.add(rec, pick(Outfit.TROUSERS, dice(rec, "trousers")))
end

function Outfit.season(body, rec, first)
    local air = Outfit.air()
    if air >= Outfit.COLD and not (first and air >= Outfit.HOT) then return false end
    local on, did = types(body, rec), false
    if air >= Outfit.HOT then
        for i = 1, #on do
            local t, n = on[i], place(on[i])
            if (string.find(n, "jacket", 1, true) or string.find(n, "sweater", 1, true)) and (instanceItem(t):getInsulation() or 0) >= Outfit.THICK then
                local under = false
                for k = 1, #on do if k ~= i and not (rec.bare ~= nil and rec.bare[on[k]]) and covers(on[k], "Torso_Upper") then under = true end end
                if under then off(rec, t) did = true end
            end
        end
        return did
    end
    local bare, dressed = false, false
    for i = 1, #on do
        local t, n = on[i], place(on[i])
        if first and air < Outfit.FROST and (n == "boilersuit" or n == "torsoextra") then
            off(rec, t)
            if n == "boilersuit" then bare = true end
            did = true
        elseif LEGS[n] or n == "dress" then off(rec, t) bare = true if n == "dress" then dressed = true end end
        if string.find(t, "Sandals", 1, true) or string.find(t, "FlipFlop", 1, true) or string.find(t, "Slippers", 1, true) then
            off(rec, t)
            Outfit.add(rec, pick(Outfit.SHOES, dice(rec, "shoes")))
            did = true
        end
    end
    if bare then
        local has = false
        for _, t in ipairs(types(body, rec)) do if string.find(place(t), "pants", 1, true) and covers(t, "LowerLeg_L") then has = true end end
        for _, e in ipairs(rec.wear or {}) do if string.find(place(e.t), "pants", 1, true) then has = true end end
        if not has then Outfit.add(rec, pick(Outfit.TROUSERS, dice(rec, "trousers"))) end
        if dressed then Outfit.add(rec, pick(Outfit.LAYERS[1], dice(rec, "layer1"))) end
        did = true
    end
    if not first then return did end
    local need = Dress.need(rec, air)
    for i = 1, #Outfit.LAYERS do
        local list = {}
        local now = types(body, rec)
        for _, t in ipairs(now) do list[#list + 1] = Weather.garment(t) end
        for _, e in ipairs(rec.wear or {}) do list[#list + 1] = Weather.garment(e.t) or nil end
        if Weather.together(list).i >= need - Dress.LEAST then break end
        if one(body, rec, Outfit.LAYERS[i], dice(rec, "layer" .. i)) then did = true end
    end
    return did
end

Dress.firstHook = function(body, rec)
    if not Outfit.ON then return end
    if rec.lk == nil then return decent(body, rec) end
    local first = rec.lk == 1
    if first then
        rec.lk = 2
        for _, t in ipairs(rec.over or {}) do Outfit.add(rec, t) end
        rec.over = nil
    end
    Outfit.season(body, rec, first)
    if first and Outfit.gearHook ~= nil then HN.tryOnce("outfit.gear", Outfit.gearHook, body, rec, types(body, rec)) end
    decent(body, rec)
end

function Outfit.grime(rec)
    if rec.lk == nil then return 0, 0 end
    local d = Outfit.days() * (0.75 + 0.5 * dice(rec, "tidy"))
    if rec.home ~= nil then d = d * Outfit.HOUSE[rec.home.wet and 2 or 1] end
    local D, H = Outfit.DIRT, Outfit.HOLES
    return D[1] + D[2] * (1 - exp(-d / D[3])), floor(H[1] * (1 - exp(-d / H[2])) + dice(rec, "holes") * 0.7)
end

local cut = {}
local function pattern(t)
    local k = cut[t]
    if k ~= nil then return k end
    k = false
    local item = instanceItem(t)
    if item ~= nil and instanceof(item, "Clothing") then
        k = { holes = item:getCanHaveHoles() == true }
        local parts = item:getCoveredParts()
        for i = 0, (parts ~= nil and parts:size() or 0) - 1 do
            local p = parts:get(i)
            k[#k + 1] = { p, p:index() + 1 }
        end
    end
    cut[t] = k
    return k
end

local function row(rec)
    local x = floor(dice(rec, "row") * 233280)
    return function()
        x = HN.mod(x * 9301 + 49297, 233280)
        return x / 233280
    end
end
local WHERE = { 14, 4, 13, 8, 15, 3, 12, 7, 6, 5 }
local PART = { [1] = 1, [2] = 1, [14] = 1.15, [15] = 1.15, [16] = 1.3, [17] = 1.3 }

local function thing(rec, v)
    local on = Dress.shownOn[rec.id]
    for _, o in ipairs(on ~= nil and on.of or {}) do if o.v == v then return o.e end end
    return nil
end
function Outfit.hole(body, rec, part, first)
    local iv = body:getItemVisuals()
    for i = iv:size() - 1, 0, -1 do
        local v = iv:get(i)
        local e = thing(rec, v)
        local t = v:getItemType()
        local k = t ~= nil and pattern(t) or false
        if k and k.holes and (not first or e == nil or e.old) then
            for n = 1, #k do if k[n][2] == part then v:setHole(k[n][1]) return e or true end end
        end
    end
    return false
end

local shown = {}
function Outfit.wearOut(body, rec)
    if not Outfit.ON or rec.id == nil then return false end
    local dirt, holes = Outfit.grime(rec)
    shown[rec.id] = { body = body, d = dirt, h = holes }
    if dirt > 0 or #(Dress.shownOn[rec.id] ~= nil and Dress.shownOn[rec.id].of or {}) > 0 then
        local r, on = row(rec), {}
        for i = 1, 18 do on[i] = min(1, dirt * (0.55 + 0.9 * r()) * (PART[i] or 1)) end
        local iv = body:getItemVisuals()
        for i = 0, iv:size() - 1 do
            local v = iv:get(i)
            local t = v:getItemType()
            local k = t ~= nil and pattern(t) or false
            local e = k and thing(rec, v) or nil
            if k and dirt > 0 and (e == nil or e.old) then for n = 1, #k do v:setDirt(k[n][1], on[k[n][2]] or dirt) end end
            for part in pairs(e ~= nil and k and e.torn or {}) do for n = 1, #k do if k[n][2] == part then v:setHole(k[n][1]) end end end
        end
        local hv = body:getHumanVisual()
        for i = 0, dirt > 0 and 17 or -1 do hv:setDirt(BloodBodyPartType.FromIndex(i), on[i + 1] * Outfit.SKIN) end
        local at = floor(r() * #WHERE)
        for i = 1, holes do Outfit.hole(body, rec, WHERE[1 + HN.mod(at + i * 3, #WHERE)], true) end
    end
    for i in pairs(rec.tear or {}) do Outfit.hole(body, rec, i, true) end
    return true
end
Dress.shownHook = function(body, rec) if Outfit.wearOut(body, rec) then body:resetModelNextFrame() end end

function Outfit.hour(id)
    if not Outfit.ON then return end
    local body, rec, s = HN.RT.bodies[id], Store.get(id), shown[id]
    if body == nil then shown[id] = nil return end
    if rec == nil or rec.lk == nil or s == nil or s.body ~= body then return end
    local d, h = Outfit.grime(rec)
    if d - s.d >= Outfit.AGAIN or h > s.h then
        Outfit.wearOut(body, rec)
        body:resetModelNextFrame()
    end
end
Sched:onClock("hour", "outfit.hour", function(id) HN.tryOnce("outfit.hour", Outfit.hour, id) end, true)

local CUTS = { sc = true, cu = true, bi = true, dw = true, bt = true }
function Outfit.tear(rec, i)
    local body = HN.RT.bodies[rec.id]
    local e = body ~= nil and Outfit.hole(body, rec, i) or true
    if e == false then return end
    if e == true then
        rec.tear = rec.tear or {}
        rec.tear[i] = true
    else
        e.torn = e.torn or {}
        e.torn[i] = true
        if #pattern(e.t) == 1 then
            for k = #rec.wear, 1, -1 do if rec.wear[k] == e then table.remove(rec.wear, k) end end
            Dress.show(body, rec)
            HN.log(Store.fullName(rec) .. "'s " .. tostring(e.d) .. " is torn to pieces")
        end
    end
    if body ~= nil then body:resetModelNextFrame() end
end
local wound = Health.wound
Health.wound = function(rec, i, kind, now, r, cause)
    local a, b, c = wound(rec, i, kind, now, r, cause)
    if Outfit.ON and CUTS[kind] and type(cause) == "string" and (cause == "a zombie" or cause == "the dead" or cause == "a fight" or string.sub(cause, 1, 13) == "being hit by ") then
        HN.tryOnce("outfit.tear", Outfit.tear, rec, i)
    end
    return a, b, c
end

Events.OnGameStart.Add(function() shown = {} end)

return Outfit
