-- HN_Forage.lua (weather-food-plan.md F2): food from outside: foraging, and fishing with a rod.
--
-- When the cupboards near them are empty, or they are short of food on a fair day, survivors look
-- for it out of doors: in the woods and fields by the game's own foraging, or at the water, if they
-- have a rod and something for the hook.
--
-- Foraging, by the game's rules (forageSystem):
--  * What the ground is (a forest, farmland, a town: its foraging zones), how much is left there
--    and what there is to find by month, weather and hour are all the game's. They take from
--    the same ground as you: what they find, you do not.
--  * What needs more skill than they have they walk past (the definition's "skill"). XP is the game's.
--  * Wild food is smaller than from a shop, by the game's sum. Berries and mushrooms can be poisonous,
--    the likelier the less they know of it. A Herbalist knows, and leaves those. Others leave berries and
--    mushrooms alone unless they are careless, or starving (HN_Ill).
--  * How fast (ours: a player walks about and looks, they stop at a spot and search it): Forage.SPOT game
--    minutes a spot, and a find there by skill, Forage.ODDS.
-- Fishing (Fishing.Utils, Fish):
--  * The chance of a bite is the game's: 0.8 x temperature x weather x hour x how many fish there are;
--    which fish by the bait, the water and their skill, and its size by the game's own function. (The
--    game's getFishByLure is not called: it sets the speed of your game back to normal.)
--  * One try takes Forage.CAST game minutes. The bait is gone half the time.
-- Fish and eggs are raw: cooking them is HN_Cook's.
--
-- Not built: traps. The game lets a trap catch something only while you are more than 80 tiles away,
-- and there our survivors have no body to set or empty one.
--
-- Where it lives: on the thing they carry (HN_Carry's entry): fr = true (a rod), po = poison nobody can
-- see. Session: st.goal, and Forage.none (id -> when they last found no ground worth it).
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes). Choosing ground: at
-- most 13 zone lookups, once in setting out. Finding water: a ring of squares a game second,
-- only with a rod. A search: one look a game second at the clock, and one roll a spot.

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
Forage.CALM = 15           -- short of food, not hungry: under stocking up (HN_Stock) when there are houses
Forage.SPOT = 12           -- game minutes at one spot
Forage.CAST = 10           -- ... and for one try with the rod
Forage.ODDS = { 0.35, 0.05 } -- a find at a spot: with no skill, and for each level
Forage.KNOWS = 0.1         -- ... and for those who know the woods
Forage.WOODS = { "base:herbalist", "base:outdoorsman", "base:hiker", "base:formerscout", "base:wildernessknowledge", "base:hunter" }
Forage.STEP = 9            -- tiles from spot to spot
Forage.REACH = 45          -- ground further than this is not looked at
Forage.PATIENCE = 4        -- so many spots with nothing in a row, and they give up here
Forage.REST_MIN = 180
Forage.WARY = 40           -- caution from which nobody eats wild berries who does not know them
Forage.GOOD = { DeepForest = 3, Forest = 3, PHForest = 3, PRForest = 3, PHMixForest = 3, FarmMixForest = 3, Vegitation = 2, FarmLand = 2, Farm = 2 } -- (others, a town: 1)
Forage.DOUBT = { Berries = true, Mushrooms = true }
Forage.none = {}

local function name(rec) return Store.fullName(rec) end
local function rnd() return ZombRand(10000) / 10000 end

---------------------------------------------------------------------------
-- On the things
---------------------------------------------------------------------------

local readHook, makeHook = Carry.readHook, Carry.makeHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if Forage.ON and item:hasTag(ItemTag.FISHING_ROD) then e.fr = true end
end
Carry.makeHook = function(item, e) -- (poisonous berries stay poisonous when somebody else gets them)
    if makeHook ~= nil then makeHook(item, e) end
    if (e.po or 0) > 0 and instanceof(item, "Food") then item:setPoisonPower(math.floor(e.po)) end
end
local spare = Fire.spare
Fire.spare = function(e) return not e.fr and spare(e) end
-- The poison that was in it (Forage.poison) does its work when it is eaten.
local eat = Pack.eat
Pack.eat = function(rec, e)
    local text = eat(rec, e)
    if text ~= nil and (e.po or 0) > 0 then Ill.poison(rec, e.po, Needs.now()) end
    return text
end

---------------------------------------------------------------------------
-- Foraging
---------------------------------------------------------------------------

-- The foraging ground at a spot, if there is anything left there: the game's own table, or nil.
function Forage.ground(x, y)
    if forageSystem == nil or forageSystem.getForageZoneAt == nil then return nil end
    local z = forageSystem.getForageZoneAt(math.floor(x), math.floor(y))
    if not z or (z.itemsLeft or 0) < 1 then return nil end
    return z
end

-- The best ground near: here, then in eight directions near and far.
function Forage.find(x, y)
    local best, bestV = nil, 0
    local function try(px, py, d)
        local z = Forage.ground(px, py)
        if z == nil then return end
        local v = (Forage.GOOD[z.name] or 1) * 10 - d / 6
        if v > bestV then best, bestV = { x = px, y = py, zone = z.name }, v end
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

-- Would they eat this wild thing? kind = its category.
function Forage.trusts(rec, kind)
    if not Forage.DOUBT[kind] or Traits.has(rec, "base:herbalist") then return true end
    return Traits.personality(rec, "caution") < Forage.WARY or Ill.dares(rec, "hunger")
end

-- The poison in a wild thing they picked (doPoisonItemSpawn): 0 mostly.
function Forage.poison(rec, def, level)
    if (def.poisonChance or 0) <= 0 or (def.poisonPowerMax or 0) <= 0 then return 0 end
    if ZombRand(100) >= def.poisonChance + (10 - level) * 3 then return 0 end
    if Traits.has(rec, "base:herbalist") then return nil end -- (they see it, and leave it)
    return def.poisonPowerMin + rnd() * (def.poisonPowerMax - def.poisonPowerMin) + 1
end

-- One spot searched. Returns the names of what they took ({} = nothing).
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

---------------------------------------------------------------------------
-- Fishing
---------------------------------------------------------------------------

local baits = nil
function Forage.isBait(t)
    if Fishing == nil or Fishing.fishes == nil then return false end
    if baits == nil then
        baits = {}
        for _, f in ipairs(Fishing.fishes) do for k in pairs(f.lure or {}) do baits[k] = true end end
    end
    return baits[t] == true
end
-- A rod and something for the hook: { rod, bait }, or nil.
function Forage.gear(rec)
    if Fishing == nil or FishSchoolManager == nil then return nil end
    local rod = Carry.best(rec, function(e) return e.fr and 1 or nil end)
    if rod == nil then return nil end
    local bait = Carry.best(rec, function(e) if Forage.isBait(e.t) then return (e.h or 0) - (e.w or 0) end return nil end) -- (what they would miss least)
    return bait ~= nil and { rod = rod, bait = bait } or nil
end

-- The chance of a bite here and now.
function Forage.bite(body, x, y)
    local U = Fishing.Utils
    return 0.8 * U.getTemperatureParams(body).coeff * U.getWeatherParams().coeff * U.getTimeParams().coeff * U.getFishNumParams(x, y).coeff
end
-- Which fish it is, by the bait, the water and what they can land; nil: none for this bait.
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
-- One try with the rod. Returns the name of the fish, or nil.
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

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

function Forage.day() return not Goals.isNight() end
function Forage.score(rec, st, nowMin, x, y)
    if not Forage.ON or st == nil or st.asleep or not Forage.day() then return 0 end
    if forageSystem == nil and Forage.gear(rec) == nil then return 0 end
    if rec.gNo ~= nil and rec.gNo.forage ~= nil and nowMin < rec.gNo.forage then return 0 end
    local hungry = Needs.level(rec, "hunger")
    local s
    if hungry > 0 then
        -- the cupboards first: only when that search has come to nothing, and nothing is on them
        if rec.gNo == nil or rec.gNo.eat == nil or nowMin >= rec.gNo.eat or Pack.food(rec) ~= nil then return 0 end
        s = Goals.SCORES.eat[hungry]
    else
        local food = Pack.stock(rec, Needs.now())
        s = Forage.CALM * math.exp(-food / Pack.FOOD_DAY)
        if rec.gNo == nil or rec.gNo.stock == nil or nowMin >= rec.gNo.stock then s = s * 0.6 end -- (there may be houses yet)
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
-- Walk there; true once they are, nil on the way, false when they can not get there.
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
    for _ = 1, 8 do
        local x, y = g.ground.x + ZombRand(Forage.STEP * 2 + 1) - Forage.STEP, g.ground.y + ZombRand(Forage.STEP * 2 + 1) - Forage.STEP
        local sq = getCell():getGridSquare(x, y, z)
        if sq ~= nil and sq:isOutside() and HN.Body.isStandable(sq) and Forage.ground(x, y) ~= nil then return x, y end
    end
    return nil
end

function Forage.own(body, rec, st, g, now)
    g.found, g.dry = g.found or {}, g.dry or 0
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), 0 -- (outside is the ground floor, wherever they are now)
    if Goals.zombieNear(st, now, x, y, Goals.SAFE_R) then return over(rec, g, "leaves off looking for food outside: a zombie is about") end
    if not Forage.day() then return over(rec, g, "leaves off looking for food outside: it is getting dark") end
    -- at the water, with a rod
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
    if g.till ~= nil then -- at it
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
    g.till = now + (g.water ~= nil and Forage.CAST or Forage.SPOT) * Goals.minuteMs()
    if g.water ~= nil then
        HN.tryOnce("forage.face", function() body:faceLocationF(g.water.x + 0.5, g.water.y + 0.5) end)
    elseif Meal.start(body, rec, st, { move = "forage", keep = true }, now) then
        g.mealOf = st
    end
    return nil
end

Goals.add({
    name = "forage", word = "food outside", restMin = Forage.REST_MIN,
    score = Forage.score,
    setOut = function() return "looks for food outside" end,
    own = Forage.own,
    ownStop = function(g) g.till = nil end, -- (broken off: that spot is begun again)
})
-- Somebody who goes with others does not wander off to pick berries.
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "forage" and rec.party ~= nil and rec.party.lost == nil then return false end
    if may ~= nil then return may(rec, st, goal) end
end

-- A rod is worth having (one), to somebody short of food at home or on them.
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Forage.ON or not item:hasTag(ItemTag.FISHING_ROD) then return false end
    if Carry.best(rec, function(e) return e.fr and 1 or nil end) ~= nil then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    return 5 * Pack.care(rec) > Pack.cost(rec, item:getActualWeight())
end

return Forage
