-- HN_Farm.lua (weather-food-plan.md F3): a few beds by the house.
--
-- A survivor with a home and some seeds plants them, waters them and eats what comes up. It is all
-- the game's own farming (SFarmingSystem): their beds are real beds on the map, they grow, dry out, get
-- pests and die at the game's pace, by its seasons, and anybody can see them, trample them or
-- help themselves.
--
--  * Digging: where the game would let you (ISFarmingMenu.canDigHereSquare), outside, within Farm.R tiles of
--    home and not in front of a door. 110 ticks (ISPlowAction); with bare hands one time in ten a
--    scratch.
--  * Sowing: what the game grows from that seed, in a month it is sown in. 40 ticks. A packet is opened
--    when it is needed (five seeds, as many as go back into one).
--  * Water: a use is the game's 10 in 100 of what a bed holds, out of a bottle or can they carry,
--    the game's litres a use; when it is dry, down to what the plant needs. Rain does it too.
--  * Harvest: when it is ripe, as many as the game gives for the plant's health and their
--    skill, and seeds when it has gone to seed. It is theirs then like any food: into the larder with it.
--  * How many beds (no number says so): each one more is worth less to them (Farm.worth), more
--    to a careful person or one who knows farming.
--  * Only their own beds (rec.beds). Yours are yours.
--  * Far away, at home by day, they go on seeing to them: on paper (HN_Paper), once a game hour, on
--    the very same plants, which the game keeps growing where nothing is loaded.
--
-- Where it lives: rec.beds = { { x, y, z }, ... }; on the thing they carry (HN_Carry's entry): sd = what the
-- game grows from it, sn = seeds in it, dt = what it is for digging (a trowel, a shovel). Seeds are counted in the entry, so a
-- packet opened is a packet with fewer in it.
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes), only for those
-- with a home, by day: one look at each of their beds (a table each). Looking for a spot to dig: at
-- most Farm.R squares round, once for each bed. At it: one step a game second.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Home = require "HumanNature/HN_Home"
local Paper = require "HumanNature/HN_Paper"
local Weather = require "HumanNature/HN_Weather"
local Fire = require "HumanNature/HN_Fire"
local Forage = require "HumanNature/HN_Forage"

local Farm = {}
HN.Farm = Farm

Farm.ON = true
Farm.R = 10               -- beds this near home
Farm.NEAR = 40            -- they see to them when they are this near
Farm.SCORE = { harvest = 21, water = 19, sow = 17, dig = 15 } -- all under Peckish (30)
Farm.SEEDS = 5            -- in a packet
Farm.TICKS = { dig = 110, sow = 40, water = 60, harvest = 60 }
Farm.MOVE = { dig = "dig", sow = "lootlow", water = "water", harvest = "lootlow" }
Farm.WORTH = 5            -- the first bed, against the trouble of digging it (1)
Farm.FADE = 4             -- beds that take that down to a third
Farm.GLASS = 0.2          -- worth of a packet of seeds to somebody with no home yet
Farm.REST_MIN = 60
Farm.MORNING = 30         -- things done in one go, at most: a guard, not a rule (they run out of things first)

local function name(rec) return Store.fullName(rec) end
local function sys() return SFarmingSystem ~= nil and SFarmingSystem.instance or nil end
local function props(t) return farming_vegetableconf ~= nil and farming_vegetableconf.props[t] or nil end
local function month() return getGameTime():getMonth() + 1 end
local function has(list, v) for i = 1, list ~= nil and #list or 0 do if list[i] == v then return true end end return false end
local function seasons() return getSandboxOptions():getOptionByName("PlantGrowingSeasons"):getValue() == true end

---------------------------------------------------------------------------
-- Seeds and tools
---------------------------------------------------------------------------

local grows = nil
-- What the game grows from this seed (its name in the game's list), or nil. Things to eat only.
function Farm.growsFrom(t)
    if farming_vegetableconf == nil then return nil end
    if grows == nil then
        grows = {}
        for k, p in pairs(farming_vegetableconf.props) do
            if p.vegetableName ~= nil and p.seedName ~= nil and not p.isFlower and not p.isHouseplant then
                local v = instanceItem(p.vegetableName)
                if v ~= nil and instanceof(v, "Food") and v:getHungChange() < 0 then
                    for _, t2 in ipairs(p.seedTypes or { p.seedName }) do grows[t2] = k end -- (a tomato's "seedName" is the tomato: the seeds are in seedTypes)
                end
            end
        end
    end
    return grows[t]
end
function Farm.forget() grows = nil end
local function seedOf(t)
    local s = string.gsub(t, "BagSeed2?$", "Seed")
    return Farm.growsFrom(s), s ~= t
end

local readHook = Carry.readHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if not Farm.ON or string.find(e.t, "Seed", 1, true) == nil then
        if Farm.ON and item:getDigType() ~= nil and item:getDigType() ~= "" then e.dt = string.lower(tostring(item:getDigType())) end
        return
    end
    local what, packet = seedOf(e.t)
    if what ~= nil and string.find(e.t, "_Empty", 1, true) == nil then e.sd, e.sn = what, packet and Farm.SEEDS or 1 end
end
local spare = Fire.spare
Fire.spare = function(e) return e.sd == nil and e.dt == nil and spare(e) end

-- Is this a month to sow it in?
function Farm.season(what)
    if not seasons() then return true end
    local p = props(what)
    return p ~= nil and has(p.sowMonth, month())
end
-- A seed to sow now, or nil.
function Farm.seed(rec)
    return Carry.best(rec, function(e) if e.sd ~= nil and (e.sn or 0) > 0 and Farm.season(e.sd) then return 1 end return nil end)
end
local function useSeed(rec, e)
    e.sn = e.sn - 1
    if e.sn <= 0 then Carry.drop(rec, e) return end
    -- (an opened packet: the rest are loose seeds, or it would be full again when it changes hands)
    local loose = string.gsub(e.t, "BagSeed2?$", "Seed")
    if loose == e.t or instanceItem(loose) == nil or not Carry.drop(rec, e) then Carry.touch(rec) return end
    for _ = 1, e.sn do Carry.put(rec, Carry.read(instanceItem(loose))) end
end
-- Water for the beds: what they carry with the most in it; litres a use.
function Farm.litres()
    local ml = ZomboidGlobals ~= nil and ZomboidGlobals.farmingFluidContainerMillilitresPerUse or nil
    return type(ml) == "number" and ml > 0 and ml / 1000 or 0.1
end
function Farm.can(rec)
    local l = Farm.litres()
    return Carry.best(rec, function(e) if e.ft == "Water" and (e.fl or 0) >= l then return e.fl end return nil end)
end

---------------------------------------------------------------------------
-- What there is to do
---------------------------------------------------------------------------

function Farm.plant(bed) return sys():getLuaObjectAt(bed.x, bed.y, bed.z) end

-- Beds that are gone (trampled, dug up) are forgotten.
function Farm.beds(rec)
    local list = rec.beds or {}
    for i = #list, 1, -1 do if Farm.plant(list[i]) == nil or (rec.home ~= nil and HN.dist2(list[i].x, list[i].y, rec.home.x, rec.home.y) > Farm.NEAR * Farm.NEAR) then table.remove(list, i) end end
    return list
end
-- What one more bed is worth to them, less the trouble of it.
function Farm.worth(rec, n)
    local v = Farm.WORTH * Pack.care(rec) * (1 + 0.1 * (Skills.level(rec, "Farming") or 0)) * (Traits.has(rec, "base:gardener") and 1.5 or 1)
    return v * math.exp(-n / Farm.FADE) - 1
end
function Farm.dry(p) return p.state == "seeded" and p:isAlive() and (p.waterLvl or 0) < math.max(p.waterNeeded or 0, 10) end

-- The most pressing thing: what, the bed (nil: a new one).
function Farm.job(rec)
    local beds = Farm.beds(rec)
    local dry, empty = nil, nil
    for i = 1, #beds do
        local p = Farm.plant(beds[i])
        if p:canHarvest() then return "harvest", beds[i] end
        if Farm.dry(p) and dry == nil then dry = beds[i] end
        if p.state == "plow" and empty == nil then empty = beds[i] end
    end
    if dry ~= nil and Farm.can(rec) ~= nil then return "water", dry end
    if Farm.seed(rec) == nil then return nil end
    if empty ~= nil then return "sow", empty end
    local n = 0
    for i = 1, #beds do if Farm.plant(beds[i]):isAlive() then n = n + 1 end end
    if Farm.worth(rec, n) > 0 then
        for i = 1, #beds do if not Farm.plant(beds[i]):isAlive() then return "dig", beds[i] end end -- (an old bed first: dug over)
        return "dig", nil
    end
    return nil
end

function Farm.score(rec, st, nowMin, x, y)
    if not Farm.ON or not Home.ON or sys() == nil or rec.home == nil or rec.home.far or st == nil or st.asleep or Goals.isNight() then return 0 end
    if rec.gNo ~= nil and rec.gNo.farm ~= nil and nowMin < rec.gNo.farm then return 0 end
    if HN.dist2(x, y, rec.home.x, rec.home.y) > Farm.NEAR * Farm.NEAR or not Home.usable(rec, st) then return 0 end
    local what = Farm.job(rec)
    if what == nil then return 0 end
    return math.max(0, Farm.SCORE[what] - Weather.putOff(rec, st) - 4 * Needs.level(rec, "fatigue") - 8 * HN.Ill.level(rec))
end

-- A spot for a new bed: the nearest to home that will do.
function Farm.spot(rec)
    local h, cell = rec.home, getCell()
    local best, bestD = nil, nil
    -- (v0.3.40) you marked a garden: there, and nowhere else
    local _, base = nil, nil
    if HN.Watch ~= nil then _, base = HN.Watch.base(rec) end
    local rooms = base ~= nil and HN.Base.parts(base, "garden") or {}
    for i = 1, #rooms do
        local a = rooms[i]
        for x = a.x, a.x2 do
            for y = a.y, a.y2 do
                local sq = cell:getGridSquare(x, y, 0)
                if sq ~= nil and sq:isOutside() and ISFarmingMenu.canDigHereSquare(sq) then
                    local d = HN.dist2(h.x, h.y, x, y)
                    if bestD == nil or d < bestD then best, bestD = { x = x, y = y, z = 0 }, d end
                end
            end
        end
    end
    if #rooms > 0 then return best end
    for r = 1, Farm.R do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local x, y = h.x + dx, h.y + dy
                    local sq = cell:getGridSquare(x, y, 0)
                    if sq ~= nil and sq:isOutside() and ISFarmingMenu.canDigHereSquare(sq) and Farm.clear(cell, x, y) then
                        local d = dx * dx + dy * dy
                        if bestD == nil or d < bestD then best, bestD = { x = x, y = y, z = 0 }, d end
                    end
                end
            end
        end
        if best ~= nil then return best end
    end
    return nil
end
-- Not right against a house: that is where doors are, and people walk.
function Farm.clear(cell, x, y)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = cell:getGridSquare(x + dx, y + dy, 0)
            if sq == nil or not sq:isOutside() then return false end
        end
    end
    return true
end

---------------------------------------------------------------------------
-- Doing it: each returns the words for the console, or nil when it came to nothing
---------------------------------------------------------------------------

local function skill(rec) return Skills.level(rec, "Farming") or 0 end
function Farm.tool(rec) return Carry.best(rec, function(e) if e.dt ~= nil then return string.find(e.dt, "trowel", 1, true) and 1 or 2 end return nil end) end

function Farm.dig(rec, bed)
    local sq = getCell():getGridSquare(bed.x, bed.y, bed.z)
    if sq == nil then return nil end
    local s, was = sys(), Farm.plant(bed)
    if was ~= nil and not was:isAlive() then s:removePlant(was) elseif not ISFarmingMenu.canDigHereSquare(sq) then return nil end
    s:removeTallGrass(sq)
    local floor = sq:getFloor()
    if floor ~= nil and floor:getProperties():has(IsoPropertyType.GRASS_FLOOR) and sq:checkHaveGrass() == true then sq:removeGrass() end
    local old = s:getLuaObjectOnSquare(sq)
    if old ~= nil then s:removePlant(old) end
    s:plow(sq)
    if Farm.plant(bed) == nil then return nil end
    rec.beds = rec.beds or {}
    local known = false
    for _, b in ipairs(rec.beds) do if b.x == bed.x and b.y == bed.y and b.z == bed.z then known = true end end
    if not known then rec.beds[#rec.beds + 1] = bed end
    if Farm.tool(rec) == nil and ZombRand(10) == 0 then Health.wound(rec, 1 + ZombRand(2), "sc", Health.now(), nil, "digging") end -- (a hand: parts 1 and 2)
    return "digs a bed at " .. bed.x .. "," .. bed.y
end
function Farm.sow(rec, bed)
    local p, e = Farm.plant(bed), Farm.seed(rec)
    if p == nil or p.state ~= "plow" or e == nil then return nil end
    p:seed(e.sd, skill(rec))
    useSeed(rec, e)
    return "sows " .. string.lower(e.sd)
end
function Farm.water(rec, bed)
    local p, n, l = Farm.plant(bed), 0, Farm.litres()
    if p == nil then return nil end
    local want = math.min(100, math.max(p.waterNeeded or 0, 10) + 15)
    while (p.waterLvl or 0) < want and n < 10 do
        local e = Farm.can(rec)
        if e == nil then break end
        p:water(nil, 1)
        e.fl = e.fl - l
        if e.fl < 0.005 then e.fl, e.ft, e.fp = nil, nil, nil end
        Carry.touch(rec)
        n = n + 1
    end
    return n > 0 and "waters a bed" or nil
end
-- What comes off it: { type, how many } each (SFarmingSystem.harvest, which wants a player).
function Farm.yield(rec, p)
    local c = props(p.typeOfSeed)
    local n = getVegetablesNumber(c.minVeg, c.maxVeg, c.minVegAutorized, c.maxVegAutorized, p, skill(rec))
    local out = {}
    if n > 0 then out[1] = { c.vegetableName, n } end
    if c.produceExtra ~= nil and n > 0 then out[#out + 1] = { c.produceExtra, n } end
    if p.hasSeed then out[#out + 1] = { c.seedName, math.max(1, math.floor(n * (c.seedPerVeg or 0.5))) } end
    p.hasVegetable, p.hasSeed = false, false
    if c.growBack then
        p.nbOfGrow, p.fertilizer = c.growBack, 0
        sys():growPlant(p, nil, true)
        local sprite = farming_vegetableconf.getSpriteName(p)
        if sprite then p:setSpriteName(sprite) end
        p:saveData()
    else
        p:harvestThis()
    end
    Skills.gain(rec, "Farming", math.max(1, math.floor((p.health or 50) / 2)), "farming")
    return out
end
-- give(entry) -> true when it could be put somewhere.
function Farm.harvest(rec, bed, give)
    local p = Farm.plant(bed)
    if p == nil or not p:canHarvest() then return nil end
    local got = {}
    for _, y in ipairs(Farm.yield(rec, p)) do
        local n, d = 0, nil
        for _ = 1, y[2] do
            local item = instanceItem(y[1])
            if item == nil then break end
            local e = Carry.read(item)
            if not give(e, item) then break end
            n, d = n + 1, e.d
        end
        if n > 0 then got[#got + 1] = n .. " " .. tostring(d) end
    end
    return "harvests " .. (#got > 0 and table.concat(got, ", ") or "nothing worth having")
end

---------------------------------------------------------------------------
-- The goal: one thing after another until there is nothing more to do
---------------------------------------------------------------------------

function Farm.own(body, rec, st, g, now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local function over(text)
        rec.gNo = rec.gNo or {}
        rec.gNo.farm = Places.now() + Farm.REST_MIN
        return name(rec) .. " " .. text
    end
    if Goals.zombieNear(st, now, x, y, Goals.SAFE_R) then return over("leaves the beds: a zombie is about") end
    if g.job == nil then
        local what, bed = Farm.job(rec)
        if what == "dig" and bed == nil then
            bed = Farm.spot(rec)
            if bed == nil then
                what = nil
                rec.gNo = rec.gNo or {}
            end
        end
        if what == nil or (g.jobs or 0) >= Farm.MORNING then return over((g.jobs or 0) > 0 and "has seen to the beds" or "finds nowhere for a bed") end
        g.job, g.bed, g.till, g.sent = what, bed, nil, nil
    end
    if g.till ~= nil then
        if now < g.till then return nil end
        g.till = nil
        Goals.stopUse(g)
        local what, bed, text = g.job, g.bed, nil
        g.job = nil
        if what == "harvest" then
            local sq = body:getCurrentSquare()
            text = Farm.harvest(rec, bed, function(e, item)
                if Carry.fits(rec, e) then Carry.put(rec, e) else sq:AddWorldInventoryItem(item, 0.5, 0.5, 0) end
                return true
            end)
        else
            text = Farm[what](rec, bed)
        end
        if text == nil then return over("leaves the beds for now") end
        HN.log(name(rec) .. " " .. text)
        g.jobs = (g.jobs or 0) + 1
        return nil
    end
    if g.sent == nil then
        local sx, sy = Farm.beside(g.bed, x, y)
        if sx == nil then g.job = nil return over("can't get to the bed") end
        g.sent = { x = sx, y = sy }
        Goals.go(body, rec, st, g, sx, sy, g.bed.z)
        return nil
    end
    if rec.goalX ~= nil then return nil end
    if z ~= g.bed.z or HN.dist2(x, y, g.sent.x + 0.5, g.sent.y + 0.5) > 4 then
        if g.paused then g.paused = false g.sent = nil return nil end
        g.job = nil
        return over("can't get to the bed")
    end
    HN.tryOnce("farm.face", function() body:faceLocationF(g.bed.x + 0.5, g.bed.y + 0.5) end)
    g.till = now + Farm.TICKS[g.job] / 48 * 1000
    local tool = g.job == "dig" and Farm.tool(rec) or nil
    local move = Farm.MOVE[g.job]
    if g.job == "dig" and (tool == nil or string.find(tool.dt, "trowel", 1, true)) then move = tool == nil and "lootlow" or "digtrowel" end
    local can = g.job == "water" and Farm.can(rec) or nil
    local held = tool or can
    local what = { move = move }
    if held ~= nil then what.tool = instanceItem(held.t) else what.keep = true end
    if Meal.start(body, rec, st, what, now) then g.mealOf = st end
    return nil
end
-- Beside the bed, not on it: a free square with no bed of theirs on it.
function Farm.beside(bed, fx, fy)
    local cell, best, bx, by = getCell(), nil, nil, nil
    for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
        local x, y = bed.x + d[1], bed.y + d[2]
        local sq = cell:getGridSquare(x, y, bed.z)
        if sq ~= nil and HN.Body.isStandable(sq) and sys():getLuaObjectAt(x, y, bed.z) == nil then
            local v = HN.dist2(x + 0.5, y + 0.5, fx, fy)
            if best == nil or v < best then best, bx, by = v, x, y end
        end
    end
    return bx, by
end

Goals.add({
    name = "farm", word = "the beds", restMin = Farm.REST_MIN, keep = 5,
    score = Farm.score,
    setOut = function() return "goes to see to the beds" end,
    own = Farm.own,
    ownStop = function(g) g.till = nil end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "farm" and rec.party ~= nil and rec.party.lost == nil then return false end
    if may ~= nil then return may(rec, st, goal) end
end

---------------------------------------------------------------------------
-- Looking for seeds
---------------------------------------------------------------------------

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Farm.ON then return false end
    local t = item:getFullType()
    if string.find(t, "Seed", 1, true) == nil or string.find(t, "_Empty", 1, true) ~= nil then return false end
    local what, packet = seedOf(t)
    if what == nil then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    local n = 0
    Carry.best(rec, function(e) n = n + (e.sn or 0) return nil end)
    local v = math.max(0, Farm.worth(rec, #(rec.beds or {}) + n)) * (rec.home ~= nil and 1 or Farm.GLASS) * (packet and 2 or 1)
    return v > Pack.cost(rec, item:getActualWeight())
end

---------------------------------------------------------------------------
-- Far away
---------------------------------------------------------------------------

function Farm.paper(id)
    if not Farm.ON or HN.RT.bodies[id] ~= nil or sys() == nil then return end
    local rec = Store.get(id)
    if rec == nil or rec.beds == nil or #rec.beds == 0 or rec.pp ~= nil or Needs.asleep(rec) or Goals.isNight() or not Paper.atHome(rec) then return end
    if HN.Ill.level(rec) > 0 then return end
    local tap = Paper.homeTap(rec) and Paper.mains()
    local beds = Farm.beds(rec)
    for i = 1, #beds do
        local p = Farm.plant(beds[i])
        local text = nil
        if p:canHarvest() then
            local kg = 0
            for _, e in ipairs(rec.home.store or {}) do kg = kg + (e.w or 0) end
            if kg < Paper.STORE_KG then text = Farm.harvest(rec, beds[i], function(e) -- (no room: it stays on the plant)
                if e.sd ~= nil then Carry.put(rec, e) return true end -- (seeds stay with them, for the next bed)
                rec.home.store = rec.home.store or {}
                rec.home.store[#rec.home.store + 1] = e
                return true
            end) end
        elseif Farm.dry(p) then
            if tap then p:water(nil, 5) text = "waters a bed" else text = Farm.water(rec, beds[i]) end
        elseif p.state == "plow" then
            text = Farm.sow(rec, beds[i])
        end
        if text ~= nil then HN.log(name(rec) .. " (far away) " .. text) end
    end
end

return Farm
