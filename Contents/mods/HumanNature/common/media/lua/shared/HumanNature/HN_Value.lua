local HN = require "HumanNature/HN_Core"
local Pack = require "HumanNature/HN_Pack"

local Value = {}
HN.Value = Value

Value.ODD = 0.02
Value.WEAPON = 1.4
Value.GUN = { 3.5, 1.5, 0.04 }
Value.ROUND = { 0.06, 1 }
Value.MAG = { 0.4, 0.02 }
Value.BAG = { 0.3, 0.14 }
Value.CLOTHES = { 0.06, 0.9, 1.5, 0.5, 0.5 }
Value.BOOK, Value.RECIPE = 0.9, 0.4
Value.RAW = 0.5
Value.TINS = 6
Value.TOOL = { ToolWeapon = 0.6, GardeningWeapon = 0.5 }
Value.PETROL, Value.LIQUID = 0.25, 0.15
Value.KEEP_DAYS = 14
Value.KEEP_LEAST = 0.55
Value.WORN = 0.25
Value.RARE = { at = 250, pow = 0.16, least = 0.75, most = 1.7 }

Value.SORT = {
    Tool = 0.9, ToolWeapon = 0.5, Material = 0.12, MaterialWeapon = 0.12, Gardening = 0.3, GardeningWeapon = 0.3, VehicleMaintenance = 0.5, Electronics = 0.25,
    Camping = 0.6, FirstAid = 0.5, Bandage = 0.3, FireSource = 0.35, LightSource = 0.8, Fishing = 0.4, Trapping = 0.5, Cooking = 0.15, WaterContainer = 0.2, Water = 0.2,
    Communications = 1.1, WeaponPart = 1, Explosives = 1.5, Security = 0.2, Cartography = 0.2, RecipeResource = 0.3, Household = 0.06, Sports = 0.05, Container = 0.05,
    Food = 0.05, Furniture = 0.1, Literature = 0.05, SkillBook = 0.9, Animal = 0.8, AnimalPart = 0.1, Junk = 0.02, Memento = 0.02,
}
Value.HAND = {
    ["Base.Antibiotics"] = 3, ["Base.Pills"] = 0.8, ["Base.PillsBeta"] = 0.5, ["Base.PillsAntiDep"] = 0.4, ["Base.PillsSleepingTablets"] = 0.3, ["Base.PillsVitamins"] = 0.3,
    ["Base.SutureNeedle"] = 0.8, ["Base.Disinfectant"] = 0.9, ["Base.AlcoholWipes"] = 0.8, ["Base.CottonBalls"] = 0.1,
    ["Base.Generator"] = 14, ["Base.CigarettePack"] = 0.6, ["Base.CigaretteCarton"] = 5, ["Base.Coffee2"] = 0.4, ["Base.Battery"] = 0.35, ["Base.CarBattery1"] = 1.2, ["Base.CarBattery2"] = 1.2, ["Base.CarBattery3"] = 1.2,
    ["Base.BlowTorch"] = 1.4, ["Base.PropaneTank"] = 1.5, ["Base.WeldingMask"] = 0.8, ["Base.DuctTape"] = 0.7, ["Base.Woodglue"] = 0.6, ["Base.Rope"] = 0.4, ["Base.SheetRope"] = 0.2,
    ["Base.Nails"] = 0.012, ["Base.Screws"] = 0.01, ["Base.EngineParts"] = 0.4, ["Base.TinOpener"] = 0.5, ["Base.Money"] = 0.002, ["Base.RippedSheets"] = 0.05,
}
Value.DARK = { ["Base.Battery"] = 0.8, ["Base.Generator"] = 0.8, ["Base.LightBulb"] = 0 }

Value.GONE = { Ammo = 1, Medical = 1, CannedFood = 0.7, RangedWeapon = 0.25, Mechanics = 0.3, SurvivalGears = 0.35, Tool = 0.2, Food = 0.1, Weapon = 0.1, Material = 0.1 }
Value.GONE_DAYS = 130
Value.BACK = 0.4
Value.OFF_DAYS = 12
Value.POWER, Value.MAINS = 0.6, 0.6
Value.COLD_FOOD, Value.COLD_CLOTHES, Value.WARM_CLOTHES = 0.45, 1.6, 0.35
Value.LEAST, Value.MOST = 0.4, 3
Value.reads = 0

local infos, rarity, day = {}, nil, nil

function Value.reset() infos, rarity, day = {}, nil, nil Value.reads = 0 end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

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
function Value.rare(t)
    local all, R = Value.tables(), Value.RARE
    local short = string.gsub(t, "^Base%.", "")
    local n = (all[t] or 0) + (short ~= t and all[short] or 0)
    if n <= 0 then return 1 end
    return clamp((R.at / n) ^ R.pow, R.least, R.most)
end

local function weapon(item, i)
    local crit = item:getCriticalChance() / 100 * math.max(0, item:getCriticalDamageMultiplier() - 1)
    local hit = (item:getMinDamage() + item:getMaxDamage()) / 2
    i.life = item:getConditionMax() * math.max(1, item:getConditionLowerChance())
    return Value.WEAPON * (hit * (1 + 0.5 * crit)) ^ 0.6 * clamp(item:getMaxRange() / 1.2, 0.5, 1.5) * clamp((i.life / 200) ^ 0.2, 0.5, 1.2)
end
local function boxed(t, w, recipe)
    local inner = string.match(t, "^(.*)Carton$")
    local try = inner ~= nil and { inner .. "Box", inner } or nil
    if try == nil then
        inner = string.match(t, "^(.*)Box$")
        if inner == nil then return nil end
        inner = string.gsub(inner, "_$", "")
        try = { inner, inner .. "2", inner .. "Bullets", inner .. "Shells" }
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
        local tool = Value.TOOL[i.dc] or 0
        i.tool = tool > 0 and tool * Value.rare(t) or nil
        if item:isRanged() then
            i.role, v = "gun", Value.GUN[1] + Value.GUN[2] * item:getMaxDamage() + Value.GUN[3] * math.max(0, item:getMaxAmmo())
        else i.role, v = "arms", weapon(item, i) + tool end
        if i.dc == "Explosives" then i.role, v = "stuff", Value.SORT.Explosives end
        if i.dc == "MaterialWeapon" then i.role, v = "stuff", Value.SORT.MaterialWeapon * math.max(1, w / 2) end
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
        local C, size = Value.CLOTHES, clamp(w / 1.5, 0.3, 1)
        i.role = "clothes"
        i.warm = C[2] * item:getInsulation() * size
        v = C[1] + (C[3] * item:getBiteDefense() + C[4] * item:getScratchDefense() + C[5] * item:getBulletDefense()) / 100 * size
    elseif i.lt == "Ammo" then
        if item:getMaxAmmo() > 0 then
            i.role, v = "mag", Value.MAG[1] + Value.MAG[2] * item:getMaxAmmo()
            local at = item:getAmmoType()
            if at ~= nil then i.at = tostring(at:getItemKey()) end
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
        i.role = one.role == "round" and "round" or "box"
    elseif i.dc == "WeaponCrafted" then v = v * 0.6
    elseif i.role ~= "food" then v = v * Value.rare(t) end
    if i.dc == "FirstAid" and i.role == "food" then i.role = "med" end
    i.role = i.role or "stuff"
    i.v = v
end

function Value.of(t)
    local i = infos[t]
    if i ~= nil then return i end
    i = { v = Value.ODD, role = "stuff", lt = "Other", dc = "" }
    infos[t] = i
    Value.reads = Value.reads + 1
    local n = { v = Value.ODD }
    local ok, err = pcall(read, t, n)
    if ok and n.role ~= nil and n.v - n.v == 0 then for k, x in pairs(n) do i[k] = x end
    elseif not ok then HN.log("no price for " .. tostring(t) .. ": it counts as next to nothing (" .. tostring(err) .. ")") end
    if HN.Trade ~= nil and HN.Trade.base[t] ~= nil then i.v = HN.Trade.base[t] end
    return i
end

function Value.state(e, i)
    local v, left = 1, 1
    if e.c ~= nil and i.cmax ~= nil then v = Value.WORN + (1 - Value.WORN) * clamp(e.c / i.cmax, 0, 1) end
    if e.wd == nil and i.role == "arms" then v = v * 0.2 end
    if e.u ~= nil and i.uses ~= nil and i.uses > 0 then left = clamp(e.u / i.uses, 0, 1) end
    return v, left
end
function Value.keeps(e, now)
    local d = Pack.daysLeft(e, now)
    if d == nil then return 1 end
    return Value.KEEP_LEAST + (1 - Value.KEEP_LEAST) * clamp(d / Value.KEEP_DAYS, 0, 1)
end

local function ramp(days) return clamp(days / Value.OFF_DAYS, 0, 1) end

function Value.coldness(month, dayOf, mean)
    local at = (month + dayOf / 30.5) / 12
    local v = clamp(0.5 + 0.62 * math.cos(2 * math.pi * (at - 0.98)), 0, 1)
    if mean == nil then return v end
    return 0.5 * v + 0.5 * clamp((14 - mean) / 14, 0, 1)
end

function Value.world()
    local gt = getGameTime()
    local age = gt:getWorldAgeDaysSinceBegin() + (HN.shift or 0) / 1440
    local d = math.floor(age)
    if day ~= nil and day.day == d then return day end
    local w = { day = d, cold = 0, power = 0, mains = 0, by = {}, gone = {} }
    day = w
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
function Value.today(t, i, w)
    w = w or Value.world()
    local why = { gone = w.gone[i.lt] or 1 }
    local v = w.by[i.lt] or 1
    if i.role == "food" then why.season = 1 + Value.COLD_FOOD * w.cold end
    local dark = Value.DARK[t] or (i.dc == "LightSource" or i.dc == "FireSource") and Value.POWER or nil
    if dark ~= nil then why.power = 1 + dark * w.power end
    if i.dc == "WaterContainer" or i.dc == "Water" then why.mains = 1 + Value.MAINS * w.mains end
    if i.warm ~= nil and i.v + i.warm > 0 then
        local x = Value.WARM_CLOTHES + (Value.COLD_CLOTHES - Value.WARM_CLOTHES) * w.cold
        why.season = (i.v + i.warm * x) / i.v
        why.shift = i.warm >= 0.15 and x or 1
    end
    v = v * (why.season or 1) * (why.power or 1) * (why.mains or 1)
    if i.warm == nil then v = clamp(v, Value.LEAST, Value.MOST) end
    return v, why
end

function Value.describe()
    local w = Value.world()
    local function r(v) return tostring(math.floor(v * 100 + 0.5) / 100) end
    return "Prices, day " .. w.day .. ": cold " .. r(w.cold) .. ", power missed " .. r(w.power) .. ", water missed " .. r(w.mains) .. "; rounds x" .. r(w.by.Ammo) .. ", medicine x" .. r(w.by.Medical) .. ", tins x" .. r(w.by.CannedFood) .. ", tools x" .. r(w.by.Tool)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function()
        Value.reset()
        HN.tryOnce("value.tables", Value.tables)
    end)
end

return Value
