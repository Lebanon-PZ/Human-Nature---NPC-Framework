-- HN_Value.lua (prices-plan.md): what a thing is, and what the world does to its price.
--
-- Joe, 2026-12-24: "items will be weighted so trades are more fair". Who it is worth that to, and how
-- much they want it just now, is HN_Price. The unit there and here: what keeps one person for a day is 1.
--
-- The thing itself (Value.of, by its type). Out of the game's own numbers, so things from mods have one too:
--   weapon   damage, with its crits, x reach x how long it lasts. A butter knife 0.2, a bat 1.6, a katana 8
--   gun      its damage and how many rounds it takes: 5 to 8. The rounds in it count for themselves
--   rounds   about 0.1 each. A box or a carton: what it weighs says how many are in it
--   food     what it fills, in days (0.6 of a stomach a day); less what does not keep (Value.keeps)
--   clothes  what they keep off (bites, scratches), and warmth, which the season moves
--   bag      what it takes x how much lighter it makes it
--   book     one that teaches a skill or a recipe; others next to nothing
--   the rest by its sort (Value.SORT, the game's display category), and Value.HAND, a short list for what
--            no number says
-- How rare (Value.rare): the chances of it in all the game's loot tables put together. It moves things by a
-- quarter down and seven tenths up at most, and not food.
-- Its state (Value.state): worn, partly used.
--
-- The world (Value.world), a small table made once a game day:
--   what the settings leave of its sort of loot, and how much less there is by now (the game's own
--   "diminished loot" and "houses looted already")
--   what nobody makes any more (Value.GONE): rounds, medicine, tins; over months, less if loot comes back
--   power off: lights, batteries, petrol, a generator. Water off: water, and things to keep it in
--   the cold season, felt from October, at its worst at New Year, over in April: food, and warm clothes;
--   half by the calendar and half by how warm the days are, so a mod's endless winter counts
-- Everything in it moves over days or weeks, never in one jump, and no thing by more than three times.
--
-- All numbers are Joe's to change.
-- Call rate: a type once a session (one thing made, 10 to 20 game calls), when its price is first asked. The
-- loot tables: once a session, one pass of some 60,000 entries when the world starts. The world: once a
-- game day, about 25 game calls. Nothing on a timer.
-- Game calls (javap, 42.23): Item.getLootType, getDoubleClickRecipe; InventoryItem.getAmmoType, AmmoType.getItemKey, getScriptItem, getDisplayCategory, getActualWeight,
-- getConditionMax, getMaxAmmo, getCurrentUses; ScriptManager.getItem; HandWeapon.getMinDamage, getMaxDamage, getMaxRange,
-- getCriticalChance, getCriticalDamageMultiplier, getConditionLowerChance, isRanged; Food.getHungChange, getProteins,
-- getCarbohydrates; Clothing.getInsulation, getBiteDefense, getScratchDefense, getBulletDefense; Literature
-- .getSkillTrained, getLvlSkillTrained, getNumLevelsTrained; SandboxOptions.getCurrentLootMultiplier,
-- getCurrentLootedChance, getWaterShutModifier, getElecShutModifier; ItemPickerJava.getLootModifierFromType;
-- GameTime.getWorldAgeDaysSinceBegin, getMonth, getDay; ClimateManager.getSeason, ErosionSeason.getDayMeanTemperature.

local HN = require "HumanNature/HN_Core"
local Pack = require "HumanNature/HN_Pack"

local Value = {}
HN.Value = Value

Value.ODD = 0.02                 -- odds and ends
Value.WEAPON = 1.4               -- a melee weapon: x (damage with crits) ^ 0.6 x reach x how long it lasts
Value.GUN = { 3.5, 1.5, 0.04 }   -- a gun, its damage, each round it takes
Value.ROUND = { 0.06, 1 }        -- a round, and by its weight
Value.MAG = { 0.4, 0.02 }        -- a magazine, and each round it takes
Value.BAG = { 0.3, 0.14 }        -- a bag to wear, and each kilo it takes off you
Value.CLOTHES = { 0.06, 0.9, 1.5, 0.5, 0.5 } -- clothes; warmth; bites, scratches and bullets kept off (in 100)
Value.BOOK, Value.RECIPE = 0.9, 0.4
Value.RAW = 0.5                  -- what is not eaten as it is (rice, flour): this share of what it fills
Value.TINS = 6                   -- tins in a box of them (the game's packing recipe)
Value.TOOL = { ToolWeapon = 0.6, GardeningWeapon = 0.5 } -- what hits and is a tool as well: the tool of it
Value.PETROL, Value.LIQUID = 0.25, 0.15 -- a litre
Value.KEEP_DAYS = 14             -- food that keeps this long counts in full ...
Value.KEEP_LEAST = 0.55          -- ... what is gone tomorrow only this much
Value.WORN = 0.25                -- broken down altogether it is still worth this share
Value.RARE = { at = 250, pow = 0.16, least = 0.75, most = 1.7 }

-- By sort (the game's display category). One: what a thing of it is worth when nothing else is known.
Value.SORT = {
    Tool = 0.9, ToolWeapon = 0.5, Material = 0.12, MaterialWeapon = 0.12, Gardening = 0.3, GardeningWeapon = 0.3, VehicleMaintenance = 0.5, Electronics = 0.25,
    Camping = 0.6, FirstAid = 0.5, Bandage = 0.3, FireSource = 0.35, LightSource = 0.8, Fishing = 0.4, Trapping = 0.5, Cooking = 0.15, WaterContainer = 0.2, Water = 0.2,
    Communications = 1.1, WeaponPart = 1, Explosives = 1.5, Security = 0.2, Cartography = 0.2, RecipeResource = 0.3, Household = 0.06, Sports = 0.05, Container = 0.05,
    Food = 0.05, Furniture = 0.1, Literature = 0.05, SkillBook = 0.9, Animal = 0.8, AnimalPart = 0.1, Junk = 0.02, Memento = 0.02,
}
-- By hand: what the game's numbers do not say. (A name that is not in the game does no harm.)
Value.HAND = {
    ["Base.Antibiotics"] = 3, ["Base.Pills"] = 0.8, ["Base.PillsBeta"] = 0.5, ["Base.PillsAntiDep"] = 0.4, ["Base.PillsSleepingTablets"] = 0.3, ["Base.PillsVitamins"] = 0.3,
    ["Base.SutureNeedle"] = 0.8, ["Base.Disinfectant"] = 0.9, ["Base.AlcoholWipes"] = 0.8, ["Base.CottonBalls"] = 0.1,
    ["Base.Generator"] = 14, ["Base.CigarettePack"] = 0.6, ["Base.CigaretteCarton"] = 5, ["Base.Coffee2"] = 0.4, ["Base.Battery"] = 0.35, ["Base.CarBattery1"] = 1.2, ["Base.CarBattery2"] = 1.2, ["Base.CarBattery3"] = 1.2,
    ["Base.BlowTorch"] = 1.4, ["Base.PropaneTank"] = 1.5, ["Base.WeldingMask"] = 0.8, ["Base.DuctTape"] = 0.7, ["Base.Woodglue"] = 0.6, ["Base.Rope"] = 0.4, ["Base.SheetRope"] = 0.2,
    ["Base.Nails"] = 0.012, ["Base.Screws"] = 0.01, ["Base.EngineParts"] = 0.4, ["Base.TinOpener"] = 0.5, ["Base.Money"] = 0.002, ["Base.RippedSheets"] = 0.05,
}
-- What lights, and what goes with it, once the power is off.
Value.DARK = { ["Base.Battery"] = 0.8, ["Base.Generator"] = 0.8, ["Base.LightBulb"] = 0 }

-- What nobody makes any more: how much dearer in the end, by the game's loot types.
Value.GONE = { Ammo = 1, Medical = 1, CannedFood = 0.7, RangedWeapon = 0.25, Mechanics = 0.3, SurvivalGears = 0.35, Tool = 0.2, Food = 0.1, Weapon = 0.1, Material = 0.1 }
Value.GONE_DAYS = 130            -- ... two thirds of the way after this long
Value.BACK = 0.4                 -- ... this share of it where loot comes back
Value.OFF_DAYS = 12              -- power or water off: felt in full after so long
Value.POWER, Value.MAINS = 0.6, 0.6
Value.COLD_FOOD, Value.COLD_CLOTHES, Value.WARM_CLOTHES = 0.45, 1.6, 0.35 -- food and warm clothes in the cold; what is left of warmth's worth in high summer
Value.LEAST, Value.MOST = 0.4, 3
Value.reads = 0                  -- types read this session (for tests)

local infos, rarity, day = {}, nil, nil

function Value.reset() infos, rarity, day = {}, nil, nil Value.reads = 0 end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

---------------------------------------------------------------------------
-- How rare is it?
---------------------------------------------------------------------------

-- All chances of each thing in the game's loot tables, put together: { [name without module, or full] = n }.
function Value.tables()
    if rarity ~= nil then return rarity end
    rarity = {}
    if ProceduralDistributions == nil or type(ProceduralDistributions.list) ~= "table" then return rarity end
    local function add(part, rolls)
        if type(part) ~= "table" or type(part.items) ~= "table" then return end
        local list = part.items
        rolls = type(part.rolls) == "number" and part.rolls or rolls
        for i = 1, #list - 1, 2 do
            local t, n = list[i], list[i + 1]
            if type(t) == "string" and type(n) == "number" then rarity[t] = (rarity[t] or 0) + n * rolls end
        end
    end
    for _, l in pairs(ProceduralDistributions.list) do
        if type(l) == "table" then
            add(l, 1)
            add(l.junk, 1)
        end
    end
    return rarity
end
-- x its worth. In no table: 1 (it is found in other ways, or comes out of another thing).
function Value.rare(t)
    local all, R = Value.tables(), Value.RARE
    local short = string.gsub(t, "^Base%.", "")
    local n = (all[t] or 0) + (short ~= t and all[short] or 0)
    if n <= 0 then return 1 end
    return clamp((R.at / n) ^ R.pow, R.least, R.most)
end

---------------------------------------------------------------------------
-- What is it?
---------------------------------------------------------------------------

local function weapon(item, i)
    local crit = item:getCriticalChance() / 100 * math.max(0, item:getCriticalDamageMultiplier() - 1)
    local hit = (item:getMinDamage() + item:getMaxDamage()) / 2
    i.life = item:getConditionMax() * math.max(1, item:getConditionLowerChance())
    return Value.WEAPON * (hit * (1 + 0.5 * crit)) ^ 0.6 * clamp(item:getMaxRange() / 1.2, 0.5, 1.5) * clamp((i.life / 200) ^ 0.2, 0.5, 1.2)
end
-- A box or a carton: the loose thing in it, and how many. The game's recipe for opening it often ends in the
-- number; else the weight says it.
local function boxed(t, w, recipe)
    local inner = string.match(t, "^(.*)Carton$")
    local try = inner ~= nil and { inner .. "Box", inner } or nil
    if try == nil then
        inner = string.match(t, "^(.*)Box$")
        if inner == nil then return nil end
        inner = string.gsub(inner, "_$", "")
        try = { inner, inner .. "2", inner .. "Bullets", inner .. "Shells" } -- ("CannedCarrots2" comes in a "CannedCarrots_Box")
    end
    for _, x in ipairs(try) do
        local known = ScriptManager == nil or ScriptManager.instance:getItem(x) ~= nil
        local one = known and instanceItem(x) or nil
        if one ~= nil and one:getActualWeight() > 0 then
            local n = tonumber(string.match(tostring(recipe or ""), "(%d+)$")) or math.floor(w / one:getActualWeight() + 0.5)
            if Pack.CANS[x] ~= nil then n = Value.TINS end
            if n >= 2 and n <= 1000 then return x, n end
        end
    end
    return nil
end

local function read(t, i)
    local item = instanceItem(t)
    if item == nil then return end
    local s = item:getScriptItem()
    i.dc = tostring(item:getDisplayCategory() or "")
    i.lt = tostring(s:getLootType() or "Other")
    local w = item:getActualWeight()
    local cmax = item:getConditionMax()
    if cmax ~= nil and cmax > 0 then i.cmax = cmax end
    if instanceof(item, "DrainableComboItem") then i.uses = item:getCurrentUses() end
    local v = Value.SORT[i.dc] or Value.ODD
    if instanceof(item, "HandWeapon") then
        local tool = Value.TOOL[i.dc] or 0 -- (it is good for more than hitting)
        i.tool = tool > 0 and tool * Value.rare(t) or nil
        if item:isRanged() then
            i.role, v = "gun", Value.GUN[1] + Value.GUN[2] * item:getMaxDamage() + Value.GUN[3] * math.max(0, item:getMaxAmmo())
        else i.role, v = "arms", weapon(item, i) + tool end
        if i.dc == "Explosives" then i.role, v = "stuff", Value.SORT.Explosives end -- (a pipe bomb hits for nothing, to the game)
        if i.dc == "MaterialWeapon" then i.role, v = "stuff", Value.SORT.MaterialWeapon * math.max(1, w / 2) end -- (a plank is a plank)
    elseif instanceof(item, "Food") then
        i.role = "food"
        i.meat = item:getProteins() > item:getCarbohydrates()
        i.raw = math.max(0, -item:getHungChange()) / Pack.FOOD_DAY * Value.RAW
        local can = Pack.CANS[t] ~= nil and Pack.inCan(Pack.CANS[t]) or nil
        v = can and can.fill / Pack.FOOD_DAY or math.max(v, i.raw)
    elseif instanceof(item, "InventoryContainer") then
        local wear = item:canBeEquipped() ~= nil
        i.role = wear and "bag" or "stuff"
        v = (wear and Value.BAG[1] or 0.05) + item:getCapacity() * item:getWeightReduction() / 100 * Value.BAG[2] * (wear and 1 or 0.35)
    elseif instanceof(item, "Clothing") then
        local C, size = Value.CLOTHES, clamp(w / 1.5, 0.3, 1) -- (a hat keeps less of you warm than a coat)
        i.role = "clothes"
        i.warm = C[2] * item:getInsulation() * size
        v = C[1] + (C[3] * item:getBiteDefense() + C[4] * item:getScratchDefense() + C[5] * item:getBulletDefense()) / 100 * size
    elseif i.lt == "Ammo" then
        if item:getMaxAmmo() > 0 then
            i.role, v = "mag", Value.MAG[1] + Value.MAG[2] * item:getMaxAmmo()
            local at = item:getAmmoType()
            if at ~= nil then i.at = tostring(at:getItemKey()) end -- (what goes in it)
        else i.role, v = "round", Value.ROUND[1] + Value.ROUND[2] * math.min(w, 0.15) end
    elseif i.dc == "SkillBook" and instanceof(item, "Literature") then
        i.role = "book"
        i.skill, i.from, i.to = tostring(item:getSkillTrained() or ""), item:getLvlSkillTrained(), item:getLvlSkillTrained() + item:getNumLevelsTrained() - 1
    elseif i.dc == "Literature" then i.role = "paper"
    elseif i.dc == "Material" then i.role, v = "stuff", v * clamp(w, 0.05, 4)
    elseif i.dc == "FirstAid" or i.lt == "Medical" then i.role = "med"
    elseif i.dc == "Tool" then i.role = "tool"
    elseif i.dc == "LightSource" or i.dc == "Communications" then i.role = "tool" end
    if Value.HAND[t] ~= nil then v = Value.HAND[t] end
    local x, n = boxed(t, w, s:getDoubleClickRecipe())
    if x ~= nil then
        i.box, i.boxN = x, n
        local one = Value.of(x)
        v = one.v * n
        i.lt = one.lt
        if one.box ~= nil then i.box, i.boxN = one.box, one.boxN * n end
        i.role = one.role == "round" and "round" or "box" -- (HN_Price takes it apart: so many loose ones)
    elseif i.dc == "WeaponCrafted" then v = v * 0.6 -- (anybody with a knife can make one)
    elseif i.role ~= "food" then v = v * Value.rare(t) end
    if i.dc == "FirstAid" and i.role == "food" then i.role = "med" end -- (antibiotics are "food" to the game)
    i.role = i.role or "stuff"
    i.v = v
end

-- { v = what it is worth in itself (tool = the part of that which is not hitting), role, lt = the game's loot type, dc, cmax, uses, at = the round a magazine takes, warm, meat, raw, box, boxN, skill, from, to }
function Value.of(t)
    local i = infos[t]
    if i ~= nil then return i end
    i = { v = Value.ODD, role = "stuff", lt = "Other", dc = "" }
    infos[t] = i -- (first: a box that names itself would ask for ever)
    Value.reads = Value.reads + 1
    local n = { v = Value.ODD }
    local ok, err = pcall(read, t, n) -- (one odd thing out of a mod must not take the others with it)
    if ok and n.role ~= nil and n.v - n.v == 0 then for k, x in pairs(n) do i[k] = x end
    elseif not ok then HN.log("no price for " .. tostring(t) .. ": it counts as next to nothing (" .. tostring(err) .. ")") end
    if HN.Trade ~= nil and HN.Trade.base[t] ~= nil then i.v = HN.Trade.base[t] end -- (what an add-on says it is worth)
    return i
end

---------------------------------------------------------------------------
-- What state is it in?
---------------------------------------------------------------------------

-- Two shares: how worn it is, and how much of it is used up.
function Value.state(e, i)
    local v, left = 1, 1
    if e.c ~= nil and i.cmax ~= nil then v = Value.WORN + (1 - Value.WORN) * clamp(e.c / i.cmax, 0, 1) end
    if e.wd == nil and i.role == "arms" then v = v * 0.2 end -- (HN_Carry gives a broken weapon no damage)
    if e.u ~= nil and i.uses ~= nil and i.uses > 0 then left = clamp(e.u / i.uses, 0, 1) end
    return v, left
end
-- How much of food counts, by how long it will still keep.
function Value.keeps(e, now)
    local d = Pack.daysLeft(e, now)
    if d == nil then return 1 end
    return Value.KEEP_LEAST + (1 - Value.KEEP_LEAST) * clamp(d / Value.KEEP_DAYS, 0, 1)
end

---------------------------------------------------------------------------
-- What has the world done to it?
---------------------------------------------------------------------------

local function ramp(days) return clamp(days / Value.OFF_DAYS, 0, 1) end

-- How cold a time of the year it is, 0 to 1, and felt somewhat before it comes.
function Value.coldness(month, dayOf, mean)
    local at = (month + dayOf / 30.5) / 12
    local v = clamp(0.5 + 0.62 * math.cos(2 * math.pi * (at - 0.98)), 0, 1)
    if mean == nil then return v end
    return 0.5 * v + 0.5 * clamp((14 - mean) / 14, 0, 1)
end

-- { day, cold, power, mains (0 to 1: how much they are missed), by = { [loot type] = x its price }, gone = { [loot type] = that part of it which is what has run out } }
function Value.world()
    local gt = getGameTime()
    local age = gt:getWorldAgeDaysSinceBegin() + (HN.shift or 0) / 1440
    local d = math.floor(age)
    if day ~= nil and day.day == d then return day end
    local w = { day = d, cold = 0, power = 0, mains = 0, by = {}, gone = {} }
    day = w -- (whatever fails below: not asked again today)
    -- (each of these on its own: what cannot be read stays as it is in an ordinary world)
    local mean = nil
    pcall(function() mean = getClimateManager():getSeason():getDayMeanTemperature() end)
    pcall(function() w.cold = Value.coldness(gt:getMonth(), gt:getDay(), type(mean) == "number" and mean or nil) end)
    pcall(function() w.power = ramp(age - getSandboxOptions():getElecShutModifier()) end)
    pcall(function() w.mains = ramp(age - getSandboxOptions():getWaterShutModifier()) end)
    local left = 1
    pcall(function() left = clamp(getSandboxOptions():getCurrentLootMultiplier(), 0.1, 1) end)
    pcall(function() left = left * (1 - clamp(getSandboxOptions():getCurrentLootedChance(), 0, 90) / 100 * 0.5) end)
    local back = SandboxVars ~= nil and type(SandboxVars.HoursForLootRespawn) == "number" and SandboxVars.HoursForLootRespawn > 0
    local gone = 1 - math.exp(-math.max(0, age) / Value.GONE_DAYS)
    for _, lt in ipairs({ "Ammo", "Medical", "CannedFood", "Food", "RangedWeapon", "Weapon", "Mechanics", "SurvivalGears", "Tool", "Material", "Farming", "Clothing", "Container", "Literature", "SkillBook", "RecipeResource", "Cookware", "Other", "Generator", "Media", "Memento", "Key" }) do
        local set = nil
        pcall(function() set = ItemPickerJava.getLootModifierFromType(lt) end)
        local few = type(set) == "number" and clamp((0.6 / math.max(set, 0.02)) ^ 0.25, 0.65, 1.7) or 1
        w.gone[lt] = (1 + (Value.GONE[lt] or 0) * gone * (back and Value.BACK or 1)) * left ^ -0.4
        w.by[lt] = few * w.gone[lt]
    end
    return w
end
-- x its price today; and the parts of that which can be told: { gone, season, power, mains }.
function Value.today(t, i, w)
    w = w or Value.world()
    local why = { gone = w.gone[i.lt] or 1 }
    local v = w.by[i.lt] or 1
    if i.role == "food" then why.season = 1 + Value.COLD_FOOD * w.cold end
    local dark = Value.DARK[t] or (i.dc == "LightSource" or i.dc == "FireSource") and Value.POWER or nil
    if dark ~= nil then why.power = 1 + dark * w.power end
    if i.dc == "WaterContainer" or i.dc == "Water" then why.mains = 1 + Value.MAINS * w.mains end
    if i.warm ~= nil and i.v + i.warm > 0 then
        -- (only the warmth of it is a matter of the season)
        local x = Value.WARM_CLOTHES + (Value.COLD_CLOTHES - Value.WARM_CLOTHES) * w.cold
        why.season = (i.v + i.warm * x) / i.v
        why.shift = i.warm >= 0.15 and x or 1 -- (for telling: warmth itself, dearer or cheaper than in between)
    end
    v = v * (why.season or 1) * (why.power or 1) * (why.mains or 1)
    if i.warm == nil then v = clamp(v, Value.LEAST, Value.MOST) end
    return v, why
end

-- For the console: what the world is like, for prices.
function Value.describe()
    local w = Value.world()
    local function r(v) return tostring(math.floor(v * 100 + 0.5) / 100) end
    return "Prices, day " .. w.day .. ": cold " .. r(w.cold) .. ", power missed " .. r(w.power) .. ", water missed " .. r(w.mains) .. "; rounds x" .. r(w.by.Ammo) .. ", medicine x" .. r(w.by.Medical) .. ", tins x" .. r(w.by.CannedFood) .. ", tools x" .. r(w.by.Tool)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() -- (while the world loads: nobody sees it take a moment)
        Value.reset()
        HN.tryOnce("value.tables", Value.tables)
    end)
end

return Value
