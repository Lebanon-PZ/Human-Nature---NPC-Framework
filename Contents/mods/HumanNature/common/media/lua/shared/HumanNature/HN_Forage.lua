local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Ill = require "HumanNature/HN_Ill"
local Grey = require "HumanNature/HN_Grey"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Weather = require "HumanNature/HN_Weather"
local Fire = require "HumanNature/HN_Fire"
local Cook = require "HumanNature/HN_Cook"

local Forage = {}
HN.Forage = Forage

Forage.ON = true
Forage.CALM = 15
Forage.SPOT = 12
Forage.CAST = 10
Forage.ODDS = { 0.35, 0.05 }
Forage.KNOWS = 0.1
Forage.WOODS = { "base:herbalist", "base:outdoorsman", "base:hiker", "base:formerscout", "base:wildernessknowledge", "base:hunter" }
Forage.STEP = 9
Forage.TRIES = 16
Forage.TELL = 10
Forage.REACH = 45
Forage.PATIENCE = 4
Forage.REST_MIN = 180
Forage.WARY = 40
Forage.GOOD = { DeepForest = 3, Forest = 3, PHForest = 3, PRForest = 3, PHMixForest = 3, FarmMixForest = 3, Vegitation = 2, FarmLand = 2, Farm = 2 }
Forage.DOUBT = { Berries = true, Mushrooms = true }
Forage.none = {}

local function name(rec) return Store.fullName(rec) end
local function rnd() return ZombRand(10000) / 10000 end

local readHook, makeHook = Carry.readHook, Carry.makeHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if Forage.ON and item:hasTag(ItemTag.FISHING_ROD) then e.fr = true end
end
Carry.makeHook = function(item, e)
    if makeHook ~= nil then makeHook(item, e) end
    if (e.po or 0) > 0 and instanceof(item, "Food") then item:setPoisonPower(math.floor(e.po)) end
end
local spare = Fire.spare
Fire.spare = function(e) return not e.fr and spare(e) end
local eat = Pack.eat
Pack.eat = function(rec, e)
    local text = eat(rec, e)
    if text ~= nil and (e.po or 0) > 0 then Ill.poison(rec, e.po, Needs.now()) end
    return text
end

function Forage.ground(x, y)
    if forageSystem == nil or forageSystem.getForageZoneAt == nil then return nil end
    local z = forageSystem.getForageZoneAt(math.floor(x), math.floor(y))
    if not z or (z.itemsLeft or 0) < 1 then return nil end
    return z
end

local ROUND = { { 0, 0 }, { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 }, { 7, 7 }, { -7, 7 }, { 7, -7 }, { -7, -7 }, { 9, 0 }, { -9, 0 }, { 0, 9 }, { 0, -9 } }
local function soft(sq) return sq ~= nil and sq:isOutside() and sq:hasNaturalFloor() and HN.Body.isStandable(sq) end
function Forage.grass(x, y)
    local cell = getCell()
    for i = 1, #ROUND do
        local px, py = math.floor(x) + ROUND[i][1], math.floor(y) + ROUND[i][2]
        if soft(cell:getGridSquare(px, py, 0)) then return px, py end
    end
    return nil
end

function Forage.find(x, y)
    local best, bestV = nil, 0
    local function try(px, py, d)
        local z = Forage.ground(px, py)
        if z == nil then return end
        local v = (Forage.GOOD[z.name] or 1) * 10 - d / 6
        if v <= bestV then return end
        local gx, gy = Forage.grass(px, py)
        if gx ~= nil and Forage.ground(gx, gy) ~= nil then best, bestV = { x = gx, y = gy, zone = z.name }, v end
    end
    try(x, y, 0)
    for _, r in ipairs({ 18, Forage.REACH }) do
        for i = 0, (r == 18 and 7 or 3) do
            local a = i * (r == 18 and math.pi / 4 or math.pi / 2)
            try(math.floor(x + r * math.cos(a) + 0.5), math.floor(y + r * math.sin(a) + 0.5), r)
        end
    end
    return best
end

function Forage.odds(rec)
    local v = Forage.ODDS[1] + Forage.ODDS[2] * (Skills.level(rec, "PlantScavenging") or 0)
    for i = 1, #Forage.WOODS do if Traits.has(rec, Forage.WOODS[i]) then v = v + Forage.KNOWS break end end
    return math.min(0.9, v)
end

function Forage.trusts(rec, kind)
    if not Forage.DOUBT[kind] or Traits.has(rec, "base:herbalist") then return true end
    return Traits.personality(rec, "caution") < Forage.WARY or Ill.dares(rec, "hunger")
end

function Forage.poison(rec, def, level)
    if (def.poisonChance or 0) <= 0 or (def.poisonPowerMax or 0) <= 0 then return 0 end
    if ZombRand(100) >= def.poisonChance + (10 - level) * 3 then return 0 end
    if Traits.has(rec, "base:herbalist") then return nil end
    return def.poisonPowerMin + rnd() * (def.poisonPowerMax - def.poisonPowerMin) + 1
end

function Forage.search(rec, st, x, y)
    local z = Forage.ground(x, y)
    if z == nil then return nil end
    if rnd() >= Forage.odds(rec) then return {} end
    local t, kind = forageSystem.pickRandomItemType(z.name)
    local def = t ~= nil and forageSystem.itemDefs[t] or nil
    local level = Skills.level(rec, "PlantScavenging") or 0
    if def == nil or (def.skill or 0) > level then return {} end
    local out = {}
    for _ = 1, math.max(1, (def.minCount or 1) + ZombRand(math.max(1, (def.maxCount or 1) - (def.minCount or 1) + 1))) do
        local item = instanceItem(def.type or t)
        if item == nil then break end
        local po = 0
        if instanceof(item, "Food") then
            if not Forage.trusts(rec, kind) then break end
            po = Forage.poison(rec, def, level)
            if po == nil then break end
            local size = (ZombRand(45) + 5) / 100 + (ZombRand(math.max(1, level)) + 1) * 0.05
            if item:getHungChange() * size <= -0.01 then item:setHungChange(item:getHungChange() * size) end
        end
        if Carry.wants(rec, st, item) or (instanceof(item, "Food") and Places.goodFood(item)) or Forage.isBait(item:getFullType()) then
            local e = Carry.read(item)
            if po > 0 then e.po = po end
            if Carry.fits(rec, e) then
                Carry.put(rec, e)
                out[#out + 1] = tostring(e.d)
            end
        end
    end
    if #out > 0 then
        forageSystem.takeItem(z, 1)
        Skills.gain(rec, "PlantScavenging", def.xp or 1, "foraging")
    end
    return out
end

local baits = nil
function Forage.isBait(t)
    if Fishing == nil or Fishing.fishes == nil then return false end
    if baits == nil then
        baits = {}
        for _, f in ipairs(Fishing.fishes) do for k in pairs(f.lure or {}) do baits[k] = true end end
    end
    return baits[t] == true
end
function Forage.gear(rec)
    if Fishing == nil or FishSchoolManager == nil then return nil end
    local rod = Carry.best(rec, function(e) return e.fr and 1 or nil end)
    if rod == nil then return nil end
    local bait = Carry.best(rec, function(e) if Forage.isBait(e.t) then return (e.h or 0) - (e.w or 0) end return nil end)
    return bait ~= nil and { rod = rod, bait = bait } or nil
end

function Forage.bite(body, x, y)
    local U = Fishing.Utils
    return 0.8 * U.getTemperatureParams(body).coeff * U.getWeatherParams().coeff * U.getTimeParams().coeff * U.getFishNumParams(x, y).coeff
end
function Forage.pick(level, bait, river)
    local list, sum, top = {}, 0, Fishing.Utils.skillSizeLimit[level]
    for _, f in ipairs(Fishing.fishes) do
        local w = f.lure[bait]
        if w ~= nil and w > 0 and not f.isPredator and f.maxWeight <= top and ((river and f.isRiver) or (not river and f.isLake)) then
            list[#list + 1], sum = { f = f, w = w }, sum + w
        end
    end
    local r = rnd() * sum
    for i = 1, #list do
        r = r - list[i].w
        if r <= 0 then return list[i].f end
    end
    return nil
end
function Forage.cast(body, rec, x, y)
    local g = Forage.gear(rec)
    if g == nil then return nil end
    if rnd() >= Forage.bite(body, x, y) then return nil end
    local level = math.min(10, Skills.level(rec, "Fishing") or 0)
    local f = Forage.pick(level, g.bait.t, Fishing.isRiver(x, y) == true)
    if ZombRand(2) == 0 then Carry.drop(rec, g.bait) end
    if f == nil then return nil end
    local item = Fishing.Fish.createFish(setmetatable({ x = x, y = y, fishingLvl = level }, { __index = Fishing.Fish }), f)
    if item == nil then return nil end
    FishSchoolManager.getInstance():catchFish(x, y)
    Skills.gain(rec, "Fishing", 5, "fishing")
    local e = Carry.read(item)
    if not Carry.fits(rec, e) then return nil end
    Carry.put(rec, e)
    return tostring(e.d)
end

function Forage.day() return not Goals.isNight() end
function Forage.score(rec, st, nowMin, x, y)
    if not Forage.ON or st == nil or st.asleep or not Forage.day() then return 0 end
    if forageSystem == nil and Forage.gear(rec) == nil then return 0 end
    if rec.gNo ~= nil and rec.gNo.forage ~= nil and nowMin < rec.gNo.forage then return 0 end
    local hungry = Needs.level(rec, "hunger")
    local s
    if hungry > 0 then
        if rec.gNo == nil or rec.gNo.eat == nil or nowMin >= rec.gNo.eat or Pack.food(rec) ~= nil then return 0 end
        s = Goals.SCORES.eat[hungry]
    else
        local food = Pack.stock(rec, Needs.now())
        s = Forage.CALM * math.exp(-food / Pack.FOOD_DAY)
        if rec.gNo == nil or rec.gNo.stock == nil or nowMin >= rec.gNo.stock then s = s * 0.6 end
        s = s - Weather.putOff(rec, st) - Stock.TIRED * Needs.level(rec, "fatigue") - Stock.ILL * Ill.level(rec) - Grey.line(rec, st, "forage", 3, HN.now())
    end
    return math.max(0, s)
end

local function over(rec, g, text)
    rec.gNo = rec.gNo or {}
    rec.gNo.forage = Places.now() + Forage.REST_MIN
    if #g.found > 0 then return name(rec) .. " has " .. (g.water ~= nil and "fished" or "foraged") .. ": " .. table.concat(g.found, ", ") end
    return name(rec) .. " " .. text
end
local function enough(rec)
    local food = Pack.stock(rec, Needs.now())
    for _, r in ipairs(Cook.raws(rec)) do food = food - (r.e.h or 0) end
    return food > Pack.FOOD_DAY * Pack.care(rec) or Carry.load(rec) > Carry.limit(rec) * 0.9
end
local function goTo(body, rec, st, g, x, y, z)
    if g.legX ~= x or g.legY ~= y then
        g.legX, g.legY = x, y
        return Goals.go(body, rec, st, g, x, y, z) and true or nil
    end
    if rec.goalX ~= nil then return nil end
    if HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) <= 4 then return true end
    if g.paused then g.paused = false return Goals.go(body, rec, st, g, x, y, z) and true or nil end
    return false
end
local function nextSpot(g, z)
    if not g.begun then g.begun = true return g.ground.x, g.ground.y end
    for _ = 1, Forage.TRIES do
        local x, y = g.ground.x + ZombRand(Forage.STEP * 2 + 1) - Forage.STEP, g.ground.y + ZombRand(Forage.STEP * 2 + 1) - Forage.STEP
        local sq = getCell():getGridSquare(x, y, z)
        if soft(sq) and Forage.ground(x, y) ~= nil then return x, y end
    end
    return nil
end

function Forage.tell(body, rec, st, g)
    local p = getSpecificPlayer(0)
    if p == nil or HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > Forage.TELL * Forage.TELL then return end
    g.told = HN.Talk.say(rec.id, body, HN.Talk.wording("foraging", HN.Talk.manner(rec, st)))
end

function Forage.own(body, rec, st, g, now)
    g.found, g.dry = g.found or {}, g.dry or 0
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), 0
    if Goals.zombieNear(st, now, x, y, Goals.SAFE_R) then return over(rec, g, "leaves off looking for food outside: a zombie is about") end
    if not Forage.day() then return over(rec, g, "leaves off looking for food outside: it is getting dark") end
    if g.water == nil and g.ground == nil then
        if g.look == nil and Forage.gear(rec) ~= nil then g.look = Places.lookStart(x, y, z) end
        if g.look ~= nil and g.look ~= "none" then
            local at = nil
            local r = Places.lookStep(g.look, rec, "fishing", Places.now(), function() return true end, function(sq, sx, sy) if at == nil and Places.openWater(sq) then at = { sx, sy } end end)
            if at ~= nil then
                local wx, wy, sx, sy = Places.shore(at[1], at[2], z, g.look.x, g.look.y)
                if wx ~= nil then g.water = { x = wx, y = wy, sx = sx, sy = sy } HN.log(name(rec) .. " goes fishing at " .. wx .. "," .. wy) end
            end
            if r == "none" then g.look = "none" end
            return nil
        end
        g.ground = Forage.find(x, y)
        if g.ground == nil then return over(rec, g, "finds no ground worth foraging near") end
        HN.log(name(rec) .. " goes foraging (" .. tostring(g.ground.zone) .. ")")
    end
    if g.till ~= nil then
        if now < g.till then return nil end
        g.till = nil
        Goals.stopUse(g)
        local got
        if g.water ~= nil then
            local fish = Forage.cast(body, rec, g.water.x, g.water.y)
            got = fish ~= nil and { fish } or {}
        else
            got = Forage.search(rec, st, x, y) or {}
        end
        for i = 1, #got do g.found[#g.found + 1] = got[i] end
        g.dry = #got > 0 and 0 or g.dry + 1
        if #got > 0 then HN.log(name(rec) .. (g.water ~= nil and " catches: " or " finds outside: ") .. table.concat(got, ", ")) end
        if enough(rec) then return over(rec, g, "") end
        if g.dry >= Forage.PATIENCE + (g.water ~= nil and 2 or 0) then return over(rec, g, "finds nothing to eat outside") end
        if g.water ~= nil and Forage.gear(rec) == nil then return over(rec, g, "has nothing left for the hook") end
        if g.water == nil then g.spot = nil end
    end
    if g.water == nil and g.spot == nil then
        local nx, ny = nextSpot(g, z)
        if nx == nil then return over(rec, g, "finds no way on") end
        g.spot = { sx = nx, sy = ny }
    end
    local to = g.water or g.spot
    local there = goTo(body, rec, st, g, to.sx, to.sy, z)
    if there == nil then return nil end
    if there == false then
        if g.water ~= nil then return over(rec, g, "can't get to the water") end
        g.spot, g.dry = nil, g.dry + 1
        if g.dry >= Forage.PATIENCE then return over(rec, g, "finds no way on") end
        return nil
    end
    if g.water == nil and not soft(body:getCurrentSquare()) then
        g.spot, g.short = nil, (g.short or 0) + 1
        if g.short > Forage.PATIENCE * 2 then return over(rec, g, "finds no way on") end
        return nil
    end
    g.till = now + (g.water ~= nil and Forage.CAST or Forage.SPOT) * Goals.minuteMs()
    if g.water ~= nil then
        HN.tryOnce("forage.face", function() body:faceLocationF(g.water.x + 0.5, g.water.y + 0.5) end)
    elseif Meal.start(body, rec, st, { move = "forage", keep = true }, now) then
        g.mealOf = st
        if not g.told and st.seesPlayer == true then HN.tryOnce("forage.tell", Forage.tell, body, rec, st, g) end
    end
    return nil
end

Goals.add({
    name = "forage", word = "food outside", restMin = Forage.REST_MIN,
    score = Forage.score,
    setOut = function() return "looks for food outside" end,
    own = Forage.own,
    ownStop = function(g) g.till = nil end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "forage" and rec.party ~= nil and rec.party.lost == nil then return false end
    if may ~= nil then return may(rec, st, goal) end
end

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Forage.ON or not item:hasTag(ItemTag.FISHING_ROD) then return false end
    if Carry.best(rec, function(e) return e.fr and 1 or nil end) ~= nil then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    return 5 * Pack.care(rec) > Pack.cost(rec, item:getActualWeight())
end

return Forage
