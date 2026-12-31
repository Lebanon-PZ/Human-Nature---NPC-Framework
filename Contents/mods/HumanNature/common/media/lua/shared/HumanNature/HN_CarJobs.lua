local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Meal = require "HumanNature/HN_Meal"
local Walk = require "HumanNature/HN_Walk"

local CarJobs = {}
HN.CarJobs = CarJobs

CarJobs.ON = true
CarJobs.TICKS_S = Pack.TICKS_S or 48
CarJobs.POUR, CarJobs.DRAW = 25, 50
CarJobs.PUMP_L = 8
CarJobs.WORN = 0.3
CarJobs.ENGINE_TICKS, CarJobs.FIX_TICKS, CarJobs.PSI_TICKS = 300, 60, 100
CarJobs.PART_TICKS = 50
CarJobs.OVER_PSI = 5
CarJobs.ARRIVE = 1.3
CarJobs.WALK_S = 40
CarJobs.AGAIN_MS = 2500
CarJobs.DOOR_MS = 400
CarJobs.SLOW = 1
CarJobs.MOST = 50
CarJobs.DAY_H = 24
CarJobs.LOOK_MS = 5000
CarJobs.FAR = 0.02
CarJobs.MINUTE = 1.5
CarJobs.DEAD = 1
CarJobs.HURRY = 3
CarJobs.RISK = 4
CarJobs.GREY = 2
CarJobs.FLAT, CarJobs.FLAT_GREY = 0.6, 0.2
CarJobs.MOVE = { put = "loot", take = "loot", fuel = "refuel", siphon = "gasfill", fillcan = "gasfill", pump = "fill", inflate = "cartire" }
CarJobs.SOUND = { fuel = "VehicleAddFuelFromCanister", siphon = "CanisterAddFuelSiphon", pump = "VehicleAddFuelFromGasPump", fillcan = "CanisterAddFuelFromGasPump" }
CarJobs.PETROL = "Petrol"
CarJobs.TAG = { hose = "base:siphongas", petrol = "base:petrol", wrench = "base:wrench" }
CarJobs.ENGINE_PART, CarJobs.TIRE_PUMP = "Base.EngineParts", "Base.TirePump"
CarJobs.over, CarJobs.more = nil, nil
CarJobs.on = {}
CarJobs.due = {}
CarJobs.last = {}
local count = 0

function CarJobs.ms(ticks) return ticks / CarJobs.TICKS_S * 1000 end

local function split(s, sep)
    local out = {}
    if s == nil then return out end
    for w in string.gmatch(tostring(s), "[^" .. sep .. "]+") do
        w = string.gsub(w, "^%s*(.-)%s*$", "%1")
        if w ~= "" then out[#out + 1] = w end
    end
    return out
end
CarJobs.split = split

function CarJobs.skills(s)
    local out = {}
    for _, w in ipairs(split(s, ";")) do
        local c = string.find(w, ":", 1, true)
        if c ~= nil then out[#out + 1] = { string.sub(w, 1, c - 1), tonumber(string.sub(w, c + 1)) or 0 } end
    end
    return out
end

function CarJobs.chances(skills, level)
    local success, failure = 100, 0
    for _, s in ipairs(CarJobs.skills(skills)) do
        local lv = level(s[1]) or 0
        if lv < s[2] then
            success = success - (20 + (s[2] - lv) * 15)
            failure = failure + (20 + (s[2] - lv) * 15)
        end
    end
    return math.min(math.max(success, 0), 100), math.min(math.max(failure, 0), 100)
end

function CarJobs.partTicks(time, mech)
    local t = tonumber(time) or CarJobs.PART_TICKS
    return math.max(1, t - (mech or 0) * (t / 15))
end

function CarJobs.partXp(skills, third)
    local lo, hi = 1, 1
    for _, s in ipairs(CarJobs.skills(skills)) do
        if string.find(s[1], "Mechanics", 1, true) ~= nil then
            if s[2] >= 6 then lo, hi = 3, 7 elseif s[2] >= 4 then lo, hi = 3, 5 elseif s[2] >= 2 then lo, hi = 2, 4
            elseif third() then lo, hi = 2, 2 end
            lo, hi = lo * 2, hi * 2
        end
    end
    return lo, hi
end

function CarJobs.pour(tank, cap, can)
    local take = math.max(0, math.min(cap - tank, can))
    return take, take * CarJobs.POUR
end
function CarJobs.draw(tank, canFree, carryFree)
    local take = math.max(0, math.min(canFree, carryFree / CarJobs.WORN, tank))
    return take, take * CarJobs.DRAW
end
function CarJobs.pump(tank, cap, units, perCan)
    local each = (perCan or 10) / CarJobs.PUMP_L
    local take = math.max(0, math.min(cap - tank, units * each))
    return take, take * CarJobs.DRAW, math.ceil(units - take / each)
end
function CarJobs.pumpCan(units, canFree, carryFree)
    local take = math.floor(math.max(0, math.min(units, canFree, carryFree / CarJobs.WORN)) + 0.0001)
    return take, take * CarJobs.DRAW, units - take
end

function CarJobs.engine(cond, mech, need, parts)
    local each = math.min(5, 1 + (mech - need) / 2)
    local done = 0
    for _ = 1, parts do
        cond = math.floor(cond + each)
        done = done + 1
        if cond >= 100 then cond = 100 break end
    end
    return cond, done, each
end

function CarJobs.fixFail(skills, level, before)
    local c = 3
    for _, s in ipairs(skills) do
        local lv = level(s[1]) or 0
        if lv < s[2] then c = c + (s[2] - lv) * 30 else c = c - (lv - s[2]) * 5 end
    end
    c = c + (before + 1) * 2
    return math.min(100, math.max(0, c))
end
function CarJobs.fixGain(skills, level, before, which, factor)
    local base = 10
    if which == 1 then base = 50 elseif which == 2 then base = 20 end
    local p = base * (1 / (before + 1))
    for _, s in ipairs(skills) do
        local lv = level(s[1]) or 0
        if lv > s[2] then p = p + math.min((lv - s[2]) * 5, 25) else p = p - (s[2] - lv) * 15 end
    end
    p = p * (factor or 1)
    return math.min(100, math.max(0, p))
end
function CarJobs.fixAdd(cond, max, gain)
    local add = math.floor((max - cond) * gain / 100 + 0.5)
    if add == 0 then add = 1 end
    return add
end

function CarJobs.psi(amount, cap)
    local to = cap + CarJobs.OVER_PSI
    if math.floor(amount * 100 + 0.5) / 100 < cap then to = cap end
    return to, math.max(0, math.ceil(to - amount)) * CarJobs.PSI_TICKS
end

function CarJobs.weigh(rec, o)
    local min = (o.sec or 0) / 60
    if o.why == "flee" then min = min * CarJobs.HURRY end
    local v = (o.tiles or 0) * CarJobs.FAR - min * CarJobs.MINUTE - (o.dead or 0) * CarJobs.DEAD - (o.risk or 0) * CarJobs.RISK
    if CarJobs.more ~= nil then v = v + (HN.tryOnce("carjobs.more", CarJobs.more, rec, o) or 0) end
    return v
end
function CarJobs.worth(rec, st, o, now)
    local x = CarJobs.weigh(rec, o)
    return Grey.over(rec, st, "carjobs.mend", x, CarJobs.GREY, now), x
end

local function sound(e) return e.c == nil or e.c > 0 end
local function carried(rec, test) return (Carry.best(rec, function(e) if test(e) then return 1 end return nil end)) end

local tags = {}
function CarJobs.tagged(fullType, tag)
    local k = fullType .. "|" .. tag
    local v = tags[k]
    if v == nil then
        local ok, r = pcall(function()
            local s, t = getItem(fullType), ItemTag.get(ResourceLocation.of(tag))
            return s ~= nil and t ~= nil and s:hasTag(t) == true
        end)
        v = ok and r == true
        tags[k] = v
    end
    return v
end

function CarJobs.has(rec, fullType) return carried(rec, function(e) return e.t == fullType and sound(e) end) end
function CarJobs.hasTag(rec, tag) return carried(rec, function(e) return sound(e) and CarJobs.tagged(e.t, tag) end) end
function CarJobs.count(rec, fullType)
    local n = 0
    Carry.best(rec, function(e) if e.t == fullType then n = n + 1 end return nil end)
    return n
end
function CarJobs.uses(rec, fullType)
    local n = 0
    Carry.best(rec, function(e) if e.t == fullType then n = n + (e.u or 1) end return nil end)
    return n
end
function CarJobs.spend(rec, fullType, n)
    while n > 0 do
        local e = carried(rec, function(x) return x.t == fullType and (x.u == nil or x.u > 0) end)
        if e == nil then return false end
        if e.u ~= nil then
            local k = math.min(e.u, n)
            e.u, n = e.u - k, n - k
            if e.u <= 0 then Carry.drop(rec, e) end
        else
            Carry.drop(rec, e)
            n = n - 1
        end
    end
    Carry.touch(rec)
    return true
end

function CarJobs.fullCan(rec)
    return (Carry.best(rec, function(e) if e.fc ~= nil and e.ft == CarJobs.PETROL and (e.fl or 0) > 0 then return e.fl end return nil end))
end
function CarJobs.roomCan(rec)
    local e = Carry.best(rec, function(x) if x.fc ~= nil and x.ft == CarJobs.PETROL and (x.fl or 0) > 0 and x.fl < x.fc then return x.fl end return nil end)
    if e ~= nil then return e end
    return carried(rec, function(x) return x.fc ~= nil and (x.fl or 0) <= 0 and CarJobs.tagged(x.t, CarJobs.TAG.petrol) end)
end
local function setFuel(rec, e, litres)
    if litres <= 0.0001 then e.fl, e.ft, e.fp = nil, nil, nil else e.fl, e.ft, e.fp = litres, CarJobs.PETROL, nil end
    Carry.touch(rec)
end
local function carryRoom(rec) return math.max(0, Carry.limit(rec) - Carry.load(rec)) end
local function holds(rec, e, heavy)
    if Carry.fits(rec, e) then return true end
    return heavy == true and Carry.load(rec) + (e.w or 0) + Carry.inside(e) <= math.max(Carry.limit(rec), CarJobs.MOST)
end

function CarJobs.tools(rec, items)
    if items == nil then return true, nil end
    local hand = nil
    for _, it in pairs(items) do
        local e = nil
        if it.type ~= nil then e = CarJobs.has(rec, it.type) end
        if e == nil and it.tags ~= nil then
            for _, tag in ipairs(split(it.tags, ";")) do
                e = CarJobs.hasTag(rec, tag)
                if e ~= nil then break end
            end
        end
        if e == nil then return false, tostring(it.type or it.tags) end
        if it.equip == "primary" or it.equip == "both" or hand == nil then hand = e end
    end
    return true, hand
end

local grants = nil
local function granted()
    if grants ~= nil then return grants end
    grants = {}
    HN.tryOnce("carjobs.grants", function()
        for _, all in ipairs({ CharacterProfessionDefinition.getProfessions(), CharacterTraitDefinition.getTraits() }) do
            for i = 0, all:size() - 1 do
                local def = all:get(i)
                local list, g = def:getGrantedRecipes(), {}
                for k = 0, list:size() - 1 do g[tostring(list:get(k))] = true end
                grants[Traits.short(tostring(def:getType()))] = g
            end
        end
    end)
    return grants
end
function CarJobs.knows(rec, recipe)
    if rec.rcp ~= nil and rec.rcp[recipe] then return true end
    local g = granted()
    local p = rec.prof ~= nil and g[Traits.short(rec.prof)] or nil
    if p ~= nil and p[recipe] then return true end
    for i = 1, rec.tr ~= nil and #rec.tr or 0 do
        local t = g[Traits.short(rec.tr[i])]
        if t ~= nil and t[recipe] then return true end
    end
    return false
end

local function level(rec) return function(name) return Skills.level(rec, name) or 0 end end

local function partOf(v, part)
    if type(part) == "string" then return v:getPartById(part) end
    return part
end
local function fitted(part) return part:getInventoryItem() ~= nil end
local function letIn(rec, v)
    local p = rec.party ~= nil and rec.party.lost == nil and getSpecificPlayer(0) or nil
    return p ~= nil and p:getVehicle() == v and rec.party.w == HN.Grudge.key(p)
end
local function hasKey(rec, v) return letIn(rec, v) or HN.Drive ~= nil and HN.Drive.hasKey ~= nil and HN.tryOnce("drive.hasKey", HN.Drive.hasKey, rec, v) == true end

local function keyMissing(rec, v, part)
    local sp = part:getScriptPart()
    if sp == nil or not sp:isMechanicRequireKey() then return false end
    if SandboxVars ~= nil and SandboxVars.VehicleEasyUse == true then return false end
    if VehicleUtils ~= nil and VehicleUtils.CheckForUnlockedDoorsWindows(v) then return false end
    return not hasKey(rec, v)
end

local function doorFor(v, job, part, tbl)
    local d = nil
    local id = part:getId()
    if job == "put" or job == "take" then
        if id == "GloveBox" then d = v:getPartById("DoorFrontRight")
        elseif part:getContainerSeatNumber() >= 0 then d = v:getPassengerDoor(part:getContainerSeatNumber())
        else d = v:getPartById("TrunkDoor") or v:getPartById("DoorRear") end
    elseif job == "install" or job == "uninstall" then
        local it = part:getTable("install")
        if it ~= nil and it.door ~= nil then d = v:getPartById(it.door) end
    elseif job == "repair" then d = v:getPartById("EngineDoor") end
    if d == nil or d:getDoor() == nil or not fitted(d) then return nil end
    return d
end

function CarJobs.pumpBy(v)
    local tank = v:getPartById("GasTank")
    local at = tank ~= nil and v:getAreaCenter(tank:getArea()) or nil
    if at == nil then return nil end
    local cell, x, y, z = getCell(), math.floor(at:getX()), math.floor(at:getY()), math.floor(v:getZ())
    for dy = -2, 2 do
        for dx = -2, 2 do
            local sq = cell:getGridSquare(x + dx, y + dy, z)
            local list = sq ~= nil and sq:getObjects() or nil
            for i = 0, list ~= nil and list:size() - 1 or -1 do
                local o = list:get(i)
                if o:getPipedFuelAmount() > 0 then return o end
            end
        end
    end
    return nil
end
function CarJobs.beside(sq, body)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local best, bx, by = nil, nil, nil
    for dx = -1, 1 do
        for dy = -1, 1 do
            local o = (dx ~= 0 or dy ~= 0) and getCell():getGridSquare(x + dx, y + dy, z) or nil
            if o ~= nil and HN.Body.isStandable(o) and not o:isVehicleIntersecting() then
                local d = HN.dist2(body:getX(), body:getY(), x + dx + 0.5, y + dy + 0.5) + (dx ~= 0 and dy ~= 0 and 1 or 0)
                if best == nil or d < best then best, bx, by = d, x + dx, y + dy end
            end
        end
    end
    if best == nil then return nil end
    return bx, by, z
end
function CarJobs.powered(obj)
    local sq = obj:getSquare()
    if sq == nil then return false end
    return (SandboxVars ~= nil and SandboxVars.AllowExteriorGenerator and sq:haveElectricity()) or sq:hasGridPower()
end

function CarJobs.fixWay(rec, item)
    local list = FixingManager.getFixes(item)
    local lacks = nil
    for i = 0, list:size() - 1 do
        local f = list:get(i)
        local g = f:getGlobalItem()
        local gOk = g == nil or CarJobs.uses(rec, g:getFixerName()) >= g:getNumberOfUse()
        if not gOk then lacks = lacks or g:getFixerName() end
        local fixers = f:getFixers()
        for k = 0, fixers:size() - 1 do
            local x = fixers:get(k)
            if gOk and CarJobs.uses(rec, x:getFixerName()) >= x:getNumberOfUse() then
                local skills, sl = {}, x:getFixerSkills()
                for s = 0, sl ~= nil and sl:size() - 1 or -1 do skills[#skills + 1] = { sl:get(s):getSkillName(), sl:get(s):getSkillLevel() } end
                return { fixing = f, fixer = x, global = g, which = k + 1, skills = skills, factor = f:getConditionModifier() }
            end
            if gOk then lacks = lacks or x:getFixerName() end
        end
    end
    return nil, lacks
end

local function itemTypeOf(part, t)
    local types = part:getItemType()
    for i = 0, types ~= nil and types:size() - 1 or -1 do
        if types:get(i) == t then return true end
    end
    return false
end
function CarJobs.spare(rec, part, charged)
    return (Carry.best(rec, function(e)
        if not sound(e) or not itemTypeOf(part, e.t) then return nil end
        if charged and (e.u or 0) <= 0 then return nil end
        return e.c or 100
    end))
end

local function tableRules(rec, v, part, tbl)
    if tbl.professions ~= nil and tbl.professions ~= "" then
        local ok = false
        for _, p in ipairs(split(tbl.professions, ";")) do
            if rec.prof ~= nil and Traits.short(rec.prof) == Traits.short(p) then ok = true end
        end
        if not ok then return false, "job" end
    end
    for _, r in ipairs(split(tbl.recipes, ";")) do
        if not CarJobs.knows(rec, r) then return false, "recipe" end
    end
    for _, t in ipairs(split(tbl.traits, ";")) do
        local has = false
        for i = 1, rec.tr ~= nil and #rec.tr or 0 do if Traits.short(rec.tr[i]) == Traits.short(t) then has = true end end
        if not has then return false, "trait" end
    end
    local ok, what = CarJobs.tools(rec, tbl.items)
    if not ok then return false, "tools", what end
    if keyMissing(rec, v, part) then return false, "key" end
    return true, nil, what
end

function CarJobs.can(rec, v, job, part, args)
    args = args or {}
    if not CarJobs.ON then return false, "off" end
    if rec.ride ~= nil and not args.sits then return false, "riding" end
    if job ~= "fillcan" then
        if v == nil or v:isRemovedFromWorld() then return false, "car" end
        if math.abs(v:getCurrentSpeedKmHour()) > CarJobs.SLOW then return false, "moving" end
    end
    if job == "fuel" or job == "siphon" or job == "pump" then part = part or "GasTank" end
    if job == "repair" then part = part or "Engine" end
    if job ~= "fillcan" then
        part = partOf(v, part)
        if part == nil then return false, "part" end
    end
    if job == "put" or job == "take" then
        local c = part:getItemContainer()
        if c == nil then return false, "part" end
        local id = part:getId()
        if id ~= "GloveBox" and part:getContainerSeatNumber() >= 0 then
            if not fitted(part) then return false, "part" end
            if v:getPassengerDoor(part:getContainerSeatNumber()) == nil and v:getPartById("DoorFrontLeft") ~= nil then return false, "reach" end
        end
        local d = doorFor(v, job, part)
        if d ~= nil and not d:getDoor():isOpen() and d:getDoor():isLocked() and not hasKey(rec, v) then return false, "locked" end
        if job == "put" then
            local e = args.e
            if e == nil then return false, "nothing" end
            if c:getCapacityWeight() + (e.w or 0) + Carry.inside(e) > c:getCapacity() then return false, "room" end
            return true
        end
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if (args.t == nil or it:getFullType() == args.t) and (args.pick == nil or args.pick(it) == true) then
                local e = Carry.read(it)
                if not holds(rec, e, args.heavy) then return false, "heavy" end
                return true, it, e
            end
        end
        return false, "nothing"
    end
    if job == "fuel" or job == "siphon" or job == "pump" then
        if not part:isContainer() or part:getContainerContentType() ~= "Gasoline" or not fitted(part) then return false, "part" end
        if v:isEngineStarted() then return false, "running" end
        local amt, cap = part:getContainerContentAmount(), part:getContainerCapacity()
        if job == "siphon" then
            if amt <= 0 then return false, "dry" end
            local e = args.e or CarJobs.roomCan(rec)
            if e == nil then return false, "can" end
            local hose = CarJobs.hasTag(rec, CarJobs.TAG.hose)
            if hose == nil then return false, "hose" end
            if carryRoom(rec) <= 0 then return false, "heavy" end
            return true, e, hose
        end
        if amt >= cap then return false, "full" end
        if job == "fuel" then
            local e = args.e or CarJobs.fullCan(rec)
            if e == nil then return false, "fuel" end
            return true, e
        end
        local p = args.pump or CarJobs.pumpBy(v)
        if p == nil then return false, "pump" end
        if not CarJobs.powered(p) then return false, "power" end
        return true, p
    end
    if job == "fillcan" then
        local p = args.pump
        if p == nil or p:getPipedFuelAmount() <= 0 then return false, "pump" end
        if not CarJobs.powered(p) then return false, "power" end
        local e = args.e or CarJobs.roomCan(rec)
        if e == nil then return false, "can" end
        if carryRoom(rec) < CarJobs.WORN then return false, "heavy" end
        return true, e, p
    end
    if job == "install" then
        local tbl = part:getTable("install")
        if tbl == nil then return false, "part" end
        if fitted(part) then return false, "fitted" end
        local e = args.e or CarJobs.spare(rec, part)
        if e == nil or not itemTypeOf(part, e.t) then return false, "spare" end
        for _, id in ipairs(split(tbl.requireInstalled, ";")) do
            local o = v:getPartById(id)
            if o == nil or not fitted(o) then return false, "first", id end
        end
        local ok, why, what = tableRules(rec, v, part, tbl)
        if not ok then return false, why, what end
        return true, e, what
    end
    if job == "uninstall" then
        local tbl = part:getTable("uninstall")
        if tbl == nil then return false, "part" end
        if not fitted(part) then return false, "bare" end
        if tbl.requireUninstalled ~= nil then
            local o = v:getPartById(tbl.requireUninstalled)
            if o ~= nil and fitted(o) then return false, "first", tbl.requireUninstalled end
        end
        if tbl.requireEmpty then
            if math.floor(part:getContainerContentAmount() * 1000 + 0.5) > 0 then return false, "full" end
            local c = part:getItemContainer()
            if c ~= nil and not c:getItems():isEmpty() then return false, "full" end
        end
        if string.find(tostring(tbl.test or ""), "Battery", 1, true) ~= nil and (v:isEngineStarted() or v:isEngineRunning()) then return false, "running" end
        local ok, why, what = tableRules(rec, v, part, tbl)
        if not ok then return false, why, what end
        return true, nil, what
    end
    if job == "repair" then
        if part:getId() ~= "Engine" then return false, "part" end
        if part:getCondition() >= 100 then return false, "sound" end
        if (Skills.level(rec, "Mechanics") or 0) < v:getScript():getEngineRepairLevel() then return false, "skill" end
        local wrench = CarJobs.hasTag(rec, CarJobs.TAG.wrench)
        if wrench == nil then return false, "tools" end
        if CarJobs.count(rec, CarJobs.ENGINE_PART) <= 0 then return false, "things" end
        if keyMissing(rec, v, part) then return false, "key" end
        return true, nil, wrench
    end
    if job == "fix" then
        local item = part:getInventoryItem()
        if item == nil then return false, "bare" end
        local sp = part:getScriptPart()
        if sp == nil or not sp:isRepairMechanic() then return false, "part" end
        if item:getCondition() >= item:getConditionMax() then return false, "sound" end
        local way, lacks = CarJobs.fixWay(rec, item)
        if way == nil then return false, "things", lacks end
        return true, way
    end
    if job == "inflate" then
        if not part:isContainer() or part:getContainerContentType() ~= "Air" or not fitted(part) then return false, "part" end
        if part:getContainerContentAmount() >= part:getContainerCapacity() + CarJobs.OVER_PSI then return false, "full" end
        local pump = CarJobs.has(rec, CarJobs.TIRE_PUMP)
        if pump == nil then return false, "tools" end
        return true, nil, pump
    end
    return false, "job"
end

local function anyone() return count > 0 end
local function note(rec, text) HN.log(Store.fullName(rec) .. " " .. text) end
function CarJobs.roll(n) return ZombRand(n) end
function CarJobs.rollIn(a, b) if b <= a then return a end return ZombRand(a, b) end
local function roll(n) return CarJobs.roll(n) end
local function rollIn(a, b) return CarJobs.rollIn(a, b) end

local function hours() return getGameTime():getWorldAgeHours() end
local function firstToday(rec, v, part, op)
    local now = hours()
    local m = rec.cjx
    if m == nil then m = {} rec.cjx = m end
    for k, at in pairs(m) do if now - at >= CarJobs.DAY_H then m[k] = nil end end
    local key = tostring(v:getSqlId()) .. ":" .. part:getId() .. ":" .. op
    if m[key] ~= nil then return false end
    m[key] = now
    return true
end
CarJobs.firstToday = firstToday
local function xp(rec, skill, n) if n > 0 then Skills.gain(rec, skill, n, "car work") end end

local function place(v, area)
    local at = area ~= nil and v:getAreaCenter(area) or nil
    if at == nil then return nil end
    return math.floor(at:getX()), math.floor(at:getY())
end

local function shut(c)
    local d = c.opened
    c.opened = nil
    if d == nil or c.v == nil or c.v:isRemovedFromWorld() then return end
    HN.tryOnce("carjobs.shut", function()
        c.v:playPartAnim(d, "Close")
        c.v:playPartSound(d, nil, "Close")
        d:getDoor():setOpen(false)
        c.v:transmitPartDoor(d)
    end)
end

local function quiet(c, body)
    local id = c.snd
    c.snd = nil
    if id ~= nil and body ~= nil then HN.tryOnce("carjobs.soundStop", function() body:getEmitter():stopOrTriggerSound(id) end) end
end

local begin

local function finish(c, why, words)
    local id = c.id
    if CarJobs.on[id] ~= c then return end
    local rec, body = Store.get(id), HN.RT.bodies[id]
    local st = HN.RT.walkState(id)
    if why ~= "done" and c.n == "work" and c.part ~= nil and c.till ~= nil and c.till > c.at then
        local share = math.min(1, math.max(0, (HN.now() - c.at) / (c.till - c.at)))
        HN.tryOnce("carjobs.part", c.part, share)
    end
    quiet(c, body)
    if c.shown then Meal.stop(st) end
    shut(c)
    CarJobs.on[id] = nil
    count = count - 1
    CarJobs.last[id] = { job = c.job, why = why, words = words, what = c.what }
    if rec ~= nil then
        if why == "done" then note(rec, words or ("is done at the car (" .. c.job .. ")"))
        else HN.dlog(Store.fullName(rec) .. " leaves the car job " .. c.job .. ": " .. tostring(why)) end
    end
    if CarJobs.over ~= nil then HN.tryOnce("carjobs.over", CarJobs.over, c, why) end
    local rest = c.rest
    if rest ~= nil and why == "done" and rec ~= nil and body ~= nil and #rest > 0 then
        local nx = table.remove(rest, 1)
        local ok, no = CarJobs.start(body, rec, st, c.v, nx[1], nx[2], nx[3])
        if ok then
            CarJobs.on[id].rest, CarJobs.on[id].after = rest, c.after
            return
        end
        why = no
    end
    if c.after ~= nil then HN.tryOnce("carjobs.after", c.after, why, c) end
end

function CarJobs.start(body, rec, st, v, job, part, args)
    args = args or {}
    if CarJobs.on[rec.id] ~= nil then return false, "busy" end
    if job == "install" and args.charged and args.e == nil then
        local bp = v ~= nil and partOf(v, part) or nil
        args = { e = bp ~= nil and CarJobs.spare(rec, bp, true) or nil }
        if args.e == nil then return false, "spare" end
    end
    local ok, why, what = CarJobs.can(rec, v, job, part, args)
    if not ok then return false, why, what end
    if job == "fuel" or job == "siphon" or job == "pump" then part = part or "GasTank" end
    if job == "repair" then part = part or "Engine" end
    local p = job ~= "fillcan" and partOf(v, part) or nil
    local tx, ty, tz = nil, nil, nil
    if job == "fillcan" then
        local sq = args.pump:getSquare()
        tx, ty, tz = CarJobs.beside(sq, body)
        v = nil
    else
        tz = math.floor(v:getZ())
        local tbl = (job == "install" or job == "uninstall") and p:getTable(job) or nil
        tx, ty = place(v, tbl ~= nil and tbl.area or p:getArea())
    end
    if tx == nil then return false, "place" end
    local now = HN.now()
    local c = { id = rec.id, v = v, job = job, p = p, fx = job == "fillcan" and args.pump:getSquare():getX() or nil, fy = job == "fillcan" and args.pump:getSquare():getY() or nil, args = args, n = "walk", at = now, t0 = now, tx = tx, ty = ty, tz = tz, goal = st.goal,
        near = job == "fillcan" and CarJobs.ARRIVE + 0.6 or CarJobs.ARRIVE }
    CarJobs.on[rec.id] = c
    count = count + 1
    return true
end

function CarJobs.queue(body, rec, st, v, steps, after)
    if #steps == 0 then return false, "nothing" end
    local rest = {}
    for i = 2, #steps do rest[#rest + 1] = steps[i] end
    local ok, why = CarJobs.start(body, rec, st, v, steps[1][1], steps[1][2], steps[1][3])
    if not ok then return false, why end
    CarJobs.on[rec.id].rest, CarJobs.on[rec.id].after = rest, after
    return true
end

function CarJobs.stop(id, why)
    local c = CarJobs.on[id]
    if c ~= nil then finish(c, why or "stopped") end
end

local function door(c, rec, now)
    local v = c.v
    local d = c.p ~= nil and doorFor(v, c.job, c.p) or nil
    if d ~= nil and not d:getDoor():isOpen() then
        local key = hasKey(rec, v)
        if d:getDoor():isLocked() then
            if d:getId() == "EngineDoor" and not keyMissing(rec, v, c.p) then d:getDoor():setLocked(false)
            elseif key then d:getDoor():setLocked(false)
            else return finish(c, "locked") end
        end
        v:playPartAnim(d, "Open")
        v:playPartSound(d, nil, "Open")
        d:getDoor():setOpen(true)
        v:transmitPartDoor(d)
        c.opened = d
        if HN.CarKeys ~= nil then HN.tryOnce("carjobs.alarm", HN.CarKeys.opened, rec, v, key) end
        c.n, c.at = "door", now
        return
    end
    c.n, c.at = "door", now - CarJobs.DOOR_MS
end

local function show(c, body, rec, st, move, right, left, now)
    local what = { move = move }
    if move == "loot" then
        what = HN.tryOnce("carjobs.loot", Meal.loot, c.p:getItemContainer()) or { move = "loot", keep = true }
    else
        what.tool = right ~= nil and Carry.make(right) or nil
        what.item = left ~= nil and Carry.make(left) or nil
    end
    c.shown = Meal.start(body, rec, st, what, now) == true
    HN.tryOnce("carjobs.face", function()
        if c.v ~= nil then body:faceLocationF(c.v:getX(), c.v:getY()) else body:faceLocationF((c.fx or c.tx) + 0.5, (c.fy or c.ty) + 0.5) end
    end)
    local s = CarJobs.SOUND[c.job]
    if s ~= nil then c.snd = HN.tryOnce("carjobs.sound", function() return body:getEmitter():playSound(s) end) end
end

local function low(part) return part:getWheelIndex() ~= -1 or string.find(part:getId(), "Brake", 1, true) ~= nil end
local function litres(x) return tostring(math.floor(x * 10 + 0.5) / 10) end

begin = function(c, body, rec, st, now)
    local v, job, p, args = c.v, c.job, c.p, c.args
    local ok, a, b = CarJobs.can(rec, v, job, p, args)
    if job == "fillcan" then b = args.pump end
    if not ok then return finish(c, a) end
    local ticks, move, right, left = 0, CarJobs.MOVE[job], nil, nil
    local mech = Skills.level(rec, "Mechanics") or 0
    if job == "put" then
        local e = args.e
        local item = Carry.make(e)
        local cont = p:getItemContainer()
        if item == nil or not cont:isItemAllowed(item) then return finish(c, "room") end
        c.ms = Pack.takeMs(rec, (e.w or 0) + Carry.inside(e))
        c.run = function()
            if not Carry.drop(rec, e) then return nil, "nothing" end
            cont:AddItem(item)
            cont:setDrawDirty(true)
            Carry.mood(rec, st)
            return "puts their " .. tostring(e.d) .. " in the car"
        end
    elseif job == "take" then
        local item, e = a, b
        local cont = p:getItemContainer()
        c.ms = Pack.takeMs(rec, (e.w or 0) + Carry.inside(e))
        c.run = function()
            if not cont:getItems():contains(item) then return nil, "nothing" end
            if not holds(rec, e, args.heavy) then return nil, "heavy" end
            cont:DoRemoveItem(item)
            cont:setDrawDirty(true)
            e.ic = item:getItemCapacity()
            if e.ic ~= nil and e.ic < 0 then e.ic = nil end
            Carry.put(rec, e)
            Carry.mood(rec, st)
            c.what = e
            return "takes a " .. tostring(e.d) .. " out of the car"
        end
    elseif job == "fuel" then
        local e = a
        local t0, e0 = p:getContainerContentAmount(), e.fl
        local take
        take, ticks = CarJobs.pour(t0, p:getContainerCapacity(), e0)
        right = e
        c.part = function(share)
            p:setContainerContentAmount(t0 + take * share)
            v:transmitPartModData(p)
            setFuel(rec, e, e0 - take * share)
        end
        c.run = function() c.part(1) return "pours " .. litres(take) .. " litres of petrol into the tank" end
    elseif job == "siphon" then
        local e = a
        local t0, e0 = p:getContainerContentAmount(), e.fl or 0
        local take
        take, ticks = CarJobs.draw(t0, e.fc - e0, carryRoom(rec))
        left, right = e, b
        c.part = function(share)
            p:setContainerContentAmount(t0 - take * share)
            v:transmitPartModData(p)
            setFuel(rec, e, e0 + take * share)
        end
        c.run = function() c.part(1) return "siphons " .. litres(take) .. " litres of petrol out of the tank" end
    elseif job == "pump" then
        local pump = a
        local t0, u0 = p:getContainerContentAmount(), pump:getPipedFuelAmount()
        local take, left0
        take, ticks, left0 = CarJobs.pump(t0, p:getContainerCapacity(), u0, Vehicles ~= nil and Vehicles.JerryCanLitres or 10)
        c.part = function(share)
            p:setContainerContentAmount(t0 + take * share)
            v:transmitPartModData(p)
            pump:setPipedFuelAmount(math.ceil(u0 + (left0 - u0) * share))
        end
        c.run = function() c.part(1) return "fills the tank at the pump, " .. litres(take) .. " litres" end
    elseif job == "fillcan" then
        local e, pump = a, b
        local e0, u0 = e.fl or 0, pump:getPipedFuelAmount()
        local take
        take, ticks = CarJobs.pumpCan(u0, e.fc - e0, carryRoom(rec))
        if take <= 0 then return finish(c, "heavy") end
        left = e
        c.part = function(share)
            local got = math.floor(take * share + 0.0001)
            pump:setPipedFuelAmount(u0 - got)
            setFuel(rec, e, e0 + got)
        end
        c.run = function() c.part(1) return "fills their " .. tostring(e.d) .. " at the pump, " .. litres(take) .. " litres" end
    elseif job == "install" then
        local e, tbl = a, p:getTable("install")
        local un = p:getTable("uninstall")
        ticks = CarJobs.partTicks(tbl.time, mech)
        move, right = low(p) and "cartire" or "carmid", b
        c.run = function()
            local item = Carry.make(e)
            if item == nil or not Carry.drop(rec, e) then return nil, "spare" end
            if e.ic ~= nil then item:setItemCapacity(e.ic) end
            local success, failure = CarJobs.chances(tbl.skills, level(rec))
            if roll(100) < success then
                p:setInventoryItem(item, mech)
                if tbl.complete ~= nil then VehicleUtils.callLua(tbl.complete, v, p) end
                v:transmitPartItem(p)
                if firstToday(rec, v, p, "1") then xp(rec, "Mechanics", rollIn(CarJobs.partXp(un ~= nil and un.skills or nil, function() return roll(3) == 0 end))) end
                return "fits a " .. tostring(e.d) .. " to the car"
            end
            if roll(100) < failure then
                e.c = math.max(0, (e.c or item:getConditionMax()) - rollIn(5, 10))
                HN.tryOnce("carjobs.snap", function() body:getEmitter():playSound("PZ_MetalSnap") end)
            end
            Carry.put(rec, e)
            xp(rec, "Mechanics", 1)
            return nil, "missed"
        end
    elseif job == "uninstall" then
        local tbl, it = p:getTable("uninstall"), p:getTable("install")
        ticks = CarJobs.partTicks(it ~= nil and it.time or tbl.time, mech)
        move, right = low(p) and "cartire" or "carmid", b
        c.run = function()
            local item = p:getInventoryItem()
            if item == nil then return nil, "bare" end
            local success = CarJobs.chances((it ~= nil and it.skills) or tbl.skills, level(rec))
            if roll(100) < success then
                local amount = p:getContainerContentAmount()
                item:setItemCapacity(amount)
                p:setInventoryItem(nil)
                if tbl.complete ~= nil then VehicleUtils.callLua(tbl.complete, v, p, item) end
                v:transmitPartItem(p)
                local e = Carry.read(item)
                e.ic = amount
                c.what = e
                if holds(rec, e, true) then Carry.put(rec, e)
                else
                    local sq = body:getCurrentSquare()
                    if sq ~= nil then sq:AddWorldInventoryItem(item, 0.5, 0.5, 0) end
                end
                Carry.mood(rec, st)
                if firstToday(rec, v, p, "0") then xp(rec, "Mechanics", rollIn(CarJobs.partXp(tbl.skills, function() return roll(3) == 0 end))) end
                return "takes the " .. tostring(e.d) .. " off the car"
            end
            p:setCondition(p:getCondition() - rollIn(5, 10))
            v:transmitPartCondition(p)
            HN.tryOnce("carjobs.snap", function() body:getEmitter():playSound("PZ_MetalSnap") end)
            xp(rec, "Mechanics", 1)
            return nil, "missed"
        end
    elseif job == "repair" then
        ticks, move, right = CarJobs.ENGINE_TICKS, "carmid", b
        c.run = function()
            local have = CarJobs.count(rec, CarJobs.ENGINE_PART)
            local cond, done = CarJobs.engine(p:getCondition(), mech, v:getScript():getEngineRepairLevel(), have)
            if done <= 0 then
                xp(rec, "Mechanics", 1)
                return nil, "things"
            end
            p:setCondition(cond)
            CarJobs.spend(rec, CarJobs.ENGINE_PART, done)
            v:transmitPartCondition(p)
            if firstToday(rec, v, p, "2") then xp(rec, "Mechanics", done) end
            return "works on the engine with " .. done .. " spare part" .. (done == 1 and "" or "s") .. ": it is at " .. math.floor(cond) .. " of 100"
        end
    elseif job == "fix" then
        local way = a
        ticks, move = CarJobs.FIX_TICKS, low(p) and "cartire" or "carmid"
        c.run = function()
            local item = p:getInventoryItem()
            if item == nil then return nil, "bare" end
            local lv, before = level(rec), item:getHaveBeenRepaired()
            local good = roll(100) >= CarJobs.fixFail(way.skills, lv, before)
            if good then
                for _, s in ipairs(way.skills) do xp(rec, s[1], rollIn(3, 6)) end
                local add = CarJobs.fixAdd(item:getCondition(), item:getConditionMax(), CarJobs.fixGain(way.skills, lv, before, way.which, way.factor))
                item:setConditionNoSound(math.min(item:getConditionMax(), item:getCondition() + add))
                item:setHaveBeenRepaired(before + 1)
            elseif item:getCondition() > 0 then
                item:setCondition(item:getCondition() - 1)
                HN.tryOnce("carjobs.snap", function() body:getEmitter():playSound("FixingItemFailed") end)
            end
            CarJobs.spend(rec, way.fixer:getFixerName(), way.fixer:getNumberOfUse())
            if way.global ~= nil then CarJobs.spend(rec, way.global:getFixerName(), way.global:getNumberOfUse()) end
            p:setCondition(item:getCondition())
            p:doInventoryItemStats(item, p:getMechanicSkillInstaller())
            v:updatePartStats()
            v:updateBulletStats()
            v:transmitPartItem(p)
            if not good then return nil, "missed" end
            return "mends a part of the car: it is at " .. p:getCondition() .. " of 100"
        end
    elseif job == "inflate" then
        local to
        to, ticks = CarJobs.psi(p:getContainerContentAmount(), p:getContainerCapacity())
        right = b
        local p0 = p:getContainerContentAmount()
        c.part = function(share)
            if not fitted(p) then return end
            p:setContainerContentAmount(p0 + (to - p0) * share, true, true)
            v:setTireInflation(p:getWheelIndex(), p:getContainerContentAmount() / p:getContainerCapacity())
            v:transmitPartModData(p)
        end
        c.run = function() c.part(1) return "pumps up a tyre" end
    end
    if c.ms == nil then c.ms = CarJobs.ms(ticks) end
    show(c, body, rec, st, move, right, left, now)
    c.n, c.at, c.till = "work", now, now + c.ms
end

local function one(c, now)
    local id, v = c.id, c.v
    local rec, body = Store.get(id), HN.RT.bodies[id]
    if rec == nil or body == nil or body:getCurrentSquare() == nil then return finish(c, "gone") end
    if v ~= nil then
        if v:isRemovedFromWorld() then return finish(c, "car") end
        if math.abs(v:getCurrentSpeedKmHour()) > CarJobs.SLOW then return finish(c, "moving") end
    end
    local st = HN.RT.walkState(id)
    if rec.ride ~= nil then return finish(c, "riding") end
    if st.goal ~= c.goal or st.down ~= nil or st.asleep then return finish(c, "called away") end
    if c.n == "walk" then
        local off = math.sqrt(HN.dist2(body:getX(), body:getY(), c.tx + 0.5, c.ty + 0.5))
        if off <= c.near then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            return door(c, rec, now)
        end
        if now - c.t0 > CarJobs.WALK_S * 1000 then return finish(c, "no way") end
        if rec.goalX == nil and now - (c.goAt or 0) > CarJobs.AGAIN_MS then
            c.goAt = now
            if off > 2.2 then Walk.go(body, rec, st, c.tx, c.ty, c.tz, nil, nil, "car job")
            else
                local sq = getCell():getGridSquare(c.tx, c.ty, c.tz)
                if sq ~= nil and HN.Way ~= nil then HN.Way.stepTo(body, rec, sq) end
            end
        end
    elseif c.n == "door" then
        if now - c.at >= CarJobs.DOOR_MS then begin(c, body, rec, st, now) end
    elseif c.n == "work" then
        if HN.dist2(body:getX(), body:getY(), c.tx + 0.5, c.ty + 0.5) > (c.near + 1.5) * (c.near + 1.5) then return finish(c, "called away") end
        if now < c.till then return end
        local words, no = c.run()
        c.part = nil
        finish(c, words ~= nil and "done" or (no or "failed"), words)
    end
end

function CarJobs.step(now)
    if not anyone() then
        for _ in pairs(CarJobs.due) do return CarJobs.dues(now) end
        return
    end
    local list = {}
    for _, c in pairs(CarJobs.on) do list[#list + 1] = c end
    for i = 1, #list do
        local c = list[i]
        if CarJobs.on[c.id] == c then
            local ok, err = pcall(one, c, now)
            if not ok then
                HN.log("a car job (" .. tostring(c.job) .. ") went wrong and was ended: " .. tostring(err))
                pcall(finish, c, "error")
                if CarJobs.on[c.id] == c then CarJobs.on[c.id] = nil count = count - 1 end
            end
        end
    end
    for _ in pairs(CarJobs.due) do return CarJobs.dues(now) end
end

local function inBoot(rec, v, test)
    local boot, c = HN.Car.boot(v)
    if c == nil then return nil end
    local d = doorFor(v, "take", boot)
    if d ~= nil and not d:getDoor():isOpen() and d:getDoor():isLocked() and not hasKey(rec, v) then return nil end
    local items = c:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local e = Carry.read(it)
        if test(e) and holds(rec, e, true) then return boot, { t = e.t, heavy = true, pick = function(x) return x == it end }, e end
    end
    return nil
end

function CarJobs.plan(rec, st, v, goes, how, now)
    local steps, ticks, risk = {}, 0, 0
    local mech = Skills.level(rec, "Mechanics") or 0
    local function fetch(test)
        local boot, args = inBoot(rec, v, test)
        if boot == nil then return false end
        steps[#steps + 1] = { "take", boot, args }
        ticks = ticks + 100
        return true
    end
    local function part(job, p, late)
        local tbl = p:getTable(job)
        if tbl == nil then return false end
        if not late then
            local ok = CarJobs.tools(rec, tbl.items)
            if not ok then return false end
        end
        local success = CarJobs.chances((p:getTable("install") or tbl).skills, level(rec))
        risk = math.max(risk, 1 - success / 100)
        ticks = ticks + CarJobs.partTicks((p:getTable("install") or tbl).time, mech)
        return true
    end
    if not goes and how == "fuel" then
        local tank = v:getPartById("GasTank")
        if tank == nil or not fitted(tank) then return nil end
        local e = CarJobs.fullCan(rec)
        if e == nil and not fetch(function(x) return x.fc ~= nil and x.ft == CarJobs.PETROL and (x.fl or 0) > 0 end) then return nil end
        steps[#steps + 1] = { "fuel", tank, nil }
        ticks = ticks + CarJobs.POUR * (e ~= nil and e.fl or 5)
    elseif not goes and how == "battery" then
        local bat = v:getPartById("Battery")
        if bat == nil then return nil end
        local e = CarJobs.spare(rec, bat, true)
        if e == nil and not fetch(function(x) return itemTypeOf(bat, x.t) and (x.u or 0) > 0 and sound(x) end) then return nil end
        if fitted(bat) then
            if not part("uninstall", bat) then return nil end
            steps[#steps + 1] = { "uninstall", bat, nil }
        end
        if not part("install", bat) then return nil end
        steps[#steps + 1] = { "install", bat, e ~= nil and { e = e } or { charged = true } }
    elseif not goes then return nil end
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        if p:getWheelIndex() ~= -1 and p:isContainer() and p:getContainerContentType() == "Air" then
            if not fitted(p) then
                local e = CarJobs.spare(rec, p)
                local got = e ~= nil or fetch(function(x) return itemTypeOf(p, x.t) and sound(x) end)
                if got and CarJobs.can(rec, v, "install", p, { e = e or { t = p:getItemType():get(0) }, sits = true }) == true and part("install", p) then
                    steps[#steps + 1] = { "install", p, e ~= nil and { e = e } or nil }
                end
            elseif CarJobs.has(rec, CarJobs.TIRE_PUMP) ~= nil then
                local share = p:getContainerContentAmount() / math.max(1, p:getContainerCapacity())
                if Grey.under(rec, st, "carjobs.flat", share - CarJobs.FLAT, CarJobs.FLAT_GREY, now) then
                    local _, t = CarJobs.psi(p:getContainerContentAmount(), p:getContainerCapacity())
                    steps[#steps + 1] = { "inflate", p, nil }
                    ticks = ticks + t
                end
            end
        end
    end
    if #steps == 0 then return nil end
    return steps, ticks / CarJobs.TICKS_S, risk
end

function CarJobs.trip(body, rec, st, g, now)
    local Wheels, Drive = HN.Wheels, HN.Drive
    if not CarJobs.ON or Wheels == nil or Drive == nil or not Wheels.ON then return nil end
    if CarJobs.on[rec.id] ~= nil then return true end
    local tv = rec.tv
    if tv == nil or tv.st ~= "go" or rec.ride ~= nil or rec.carId == nil then return nil end
    if st.cjAt ~= nil and now - st.cjAt < CarJobs.LOOK_MS then return nil end
    st.cjAt = now
    local x, y = body:getX(), body:getY()
    local v = Wheels.own(rec, x, y)
    if v == nil or (st.cjNo ~= nil and st.cjNo[v:getSqlId()]) then return nil end
    local goes, how = Drive.goes(v, rec)
    local steps, sec, risk = CarJobs.plan(rec, st, v, goes, how, now)
    if steps == nil then return nil end
    local _, len = Wheels.way(rec, x, y)
    local dead = HN.Roads ~= nil and HN.tryOnce("wheels.dead", HN.Roads.dead, tv.x, tv.y) or 0
    local yes, pts = CarJobs.worth(rec, st, { tiles = len, sec = sec, dead = dead, why = tv.why, risk = risk }, now)
    st.cjNo = st.cjNo or {}
    if not yes then
        st.cjNo[v:getSqlId()] = true
        if HN.proof ~= nil then HN.proof("car left unmended", rec, tostring(how or "a tyre") .. ", " .. math.floor(pts * 10) / 10 .. " points") end
        return nil
    end
    local id = v:getSqlId()
    local ok = CarJobs.queue(body, rec, st, v, steps, function(why)
        st.cjNo[id] = true
        if HN.proof ~= nil then HN.proof(why == "done" and "car mended" or "car not mended", rec, tostring(how or "a tyre") .. (why ~= "done" and ": " .. tostring(why) or "")) end
    end)
    if not ok then
        st.cjNo[id] = true
        return nil
    end
    note(rec, "sees to the car before the trip (" .. tostring(how or "a tyre") .. ")")
    return true
end

function CarJobs.unload(body, rec, st, v)
    local boot, c = HN.Car.boot(v)
    if c == nil or CarJobs.on[rec.id] ~= nil then return false end
    local steps, items = {}, c:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if Carry.wants(rec, st, it) then steps[#steps + 1] = { "take", boot, { pick = function(x) return x == it end } } end
    end
    if #steps == 0 then return false end
    return CarJobs.queue(body, rec, st, v, steps, function(why)
        if HN.proof ~= nil then HN.proof("boot unloaded", rec, why) end
    end) == true
end

function CarJobs.dues(now)
    for id, d in pairs(CarJobs.due) do
        local rec, body = Store.get(id), HN.RT.bodies[id]
        if rec == nil or body == nil or d.v:isRemovedFromWorld() or now - d.at > 60000 then CarJobs.due[id] = nil
        elseif rec.ride == nil and body:getCurrentSquare() ~= nil then
            CarJobs.due[id] = nil
            HN.tryOnce("carjobs.unload", CarJobs.unload, body, rec, HN.RT.walkState(id), d.v)
        end
    end
end

function CarJobs.reset()
    for id in pairs(CarJobs.on) do CarJobs.on[id] = nil end
    for id in pairs(CarJobs.due) do CarJobs.due[id] = nil end
    count = 0
end

require "HumanNature/HN_Wheels"
require "HumanNature/HN_Car"
require "HumanNature/HN_CarKeys"
if HN.Wheels ~= nil and HN.Wheels.travel ~= nil then
    local travel = HN.Wheels.travel
    HN.Wheels.travel = function(body, rec, st, g, now)
        local r = HN.tryOnce("carjobs.trip", CarJobs.trip, body, rec, st, g, now)
        if r ~= nil then return r end
        return travel(body, rec, st, g, now)
    end
end
if HN.Drive ~= nil then
    local over = HN.Drive.over
    HN.Drive.over = function(c, why)
        if over ~= nil then over(c, why) end
        if why == "there" and CarJobs.ON and HN.Wheels ~= nil and HN.Wheels.ON and c ~= nil and c.id ~= nil and c.v ~= nil then
            CarJobs.due[c.id] = { v = c.v, at = HN.now() }
        end
    end
end

if HN.Proof ~= nil then HN.Proof.expect("car mended", "boot unloaded") end
if HN.Sched ~= nil then
    HN.Sched:add({ name = "carjobs.step", every = 250, clock = "game", perNpc = false, minRealMs = 50,
        fn = function(now) CarJobs.step(now) end, why = "somebody at work on a car: one look at an empty list while nobody is" })
end

return CarJobs
