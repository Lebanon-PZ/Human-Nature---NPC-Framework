-- The real things of the game, read out of its own script files, on top of the made-up world of
-- tests/test_bootstrap1.lua: so prices are checked on what a player would really hold. Reads the game's
-- folder, writes nothing. PZ_GAME says where the game is. Returns a table, or nil when there is no game here.
local GI = {}
GI.ROOT = os.getenv("PZ_GAME") or "C:/Steam/steamapps/common/ProjectZomboid"
local DIR = GI.ROOT .. "/media/scripts/generated/items/"
local FILES = { "clothing", "container", "drainable", "food", "literature", "normal", "weapon", "weaponpart", "radio", "map", "key", "alarmclock", "alarmclockclothing" }
local CLASS = { clothing = "Clothing", container = "InventoryContainer", drainable = "DrainableComboItem", food = "Food", literature = "Literature", weapon = "HandWeapon", radio = "Radio" }
local f0 = io.open(DIR .. "food.txt", "rb")
if f0 == nil then return nil end
f0:close()

local function num(v, d) return tonumber(v) or d end
GI.raw = {} -- full type -> what the script says
local names = {}
do
    local f = io.open(GI.ROOT .. "/media/lua/shared/Translate/EN/ItemName.json", "rb")
    if f ~= nil then
        for k, v in string.gmatch(f:read("*a"), '"(Base%.[%w_]+)"%s*:%s*"([^"]*)"') do names[k] = v end
        f:close()
    end
end
local function lootType(d) -- (ItemPickerJava.getLootType, read in the jar)
    local c = d.DisplayCategory
    if d.name == "Generator" then return "Generator" end
    if c == "Memento" then return "Memento" end
    if d.Medical == "true" or c == "FirstAid" then return "Medical" end
    if d.MechanicsItem == "true" or c == "VehicleMaintenance" then return "Mechanics" end
    if c == "Material" then return "Material" end
    if c == "Gardening" then return "Farming" end
    if c == "Tool" then return "Tool" end
    if c == "Cooking" then return "Cookware" end
    if d.SurvivalGear == "true" or c == "Camping" then return "SurvivalGears" end
    if d.kind == "food" or c == "Food" then return (d.kind ~= "food" or d.DaysFresh == nil) and "CannedFood" or "Food" end
    if c == "Ammo" then return "Ammo" end
    if d.kind == "weapon" and d.Ranged ~= "true" then return "Weapon" end
    if d.kind == "weapon" or d.kind == "weaponpart" then return "RangedWeapon" end
    if d.kind == "container" or c == "Bag" then return "Container" end
    if c == "SkillBook" then return "SkillBook" end
    if d.kind == "literature" then return "Literature" end
    if d.kind == "clothing" then return "Clothing" end
    return "Other"
end
for _, kind in ipairs(FILES) do
    local f = io.open(DIR .. kind .. ".txt", "rb")
    if f ~= nil then
        local s = string.gsub(f:read("*a"), "\r", "")
        f:close()
        for name, body in string.gmatch(s, "\n%s*item%s+([%w_]+)%s*(%b{})") do
            local d = { name = name, kind = kind }
            for k, v in string.gmatch(body, "([%w_]+)%s*=%s*([^,\n]*)") do if d[k] == nil then d[k] = (string.gsub(v, "%s+$", "")) end end
            GI.raw["Base." .. name] = d
        end
    end
end
local AMMO = { ["base:bullets_9mm"] = "Base.Bullets9mm", ["base:bullets_45"] = "Base.Bullets45", ["base:bullets_44"] = "Base.Bullets44", ["base:bullets_38"] = "Base.Bullets38", ["base:bullets_357"] = "Base.Bullets357",
    ["base:shotgun_shells"] = "Base.ShotgunShells", ["base:bullets_308"] = "Base.308Bullets", ["base:bullets_223"] = "Base.223Bullets", ["base:bullets_556"] = "Base.556Bullets", ["base:bullets_3030"] = "Base.3030Bullets" }

local FOREVER = 1000000000
function GI.install()
    for t, d in pairs(GI.raw) do
        local x = { class = CLASS[d.kind] or "InventoryItem", name = names[t] or d.name, w = num(d.Weight, 1), cmax = num(d.ConditionMax, 0), raw0 = d }
        if d.kind == "food" then
            x.hung, x.thirst, x.unhappy = num(d.HungerChange, 0) / 100, num(d.ThirstChange, 0) / 100, num(d.UnhappyChange, 0)
            x.off, x.rot, x.can = num(d.DaysFresh, FOREVER), num(d.DaysTotallyRotten, FOREVER), d.CantEat == "true"
            x.raw = d.DangerousUncooked == "true"
        elseif d.kind == "weapon" then
            x.minD, x.maxD, x.range, x.crit, x.critMul, x.lower = num(d.MinDamage, 0), num(d.MaxDamage, 0), num(d.MaxRange, 1), num(d.CriticalChance, 0), num(d.CritDmgMultiplier, 2), num(d.ConditionLowerChanceOneIn, 10)
            x.ranged, x.two, x.maxAmmo, x.ammoKey, x.mag = d.Ranged == "true", d.TwoHandWeapon == "true", num(d.MaxAmmo, 0), AMMO[d.AmmoType or ""], d.MagazineType
            if x.cmax == 0 then x.cmax = 10 end
        elseif d.kind == "container" then x.cap, x.wr, x.wear = num(d.Capacity, 0), num(d.WeightReduction, 0), d.CanBeEquipped ~= nil
        elseif d.kind == "drainable" then x.uses = math.floor(1 / num(d.UseDelta, 0.1) + 0.5) end
        if d.MaxAmmo ~= nil and d.kind ~= "weapon" then x.maxAmmo, x.ammoKey = num(d.MaxAmmo, 0), AMMO[d.AmmoType or ""] end
        if d.CanBandage == "true" then x.bp, x.al = num(d.BandagePower, 0), d.Alcoholic == "true" end
        if string.find(d.Tags or "", "canopener", 1, true) then x.tag = "CAN_OPENER" elseif string.find(d.Tags or "", "sharpknife", 1, true) then x.tag = "SHARP_KNIFE" end
        if d.ContainerName ~= nil then
            local fl = string.match(d.fluid or "", "^([%w]+)")
            x.fluid = { cap = num(d.Capacity, 1), kind = d.ContainerName, l = fl ~= nil and num(d.Capacity, 1) or 0, type = fl, per = fl == "Water" and -0.5 or 0, alcohol = fl == "RubbingAlcohol" and 1 or 0 }
        end
        itemDefs[t] = x
    end
    local make = instanceItem
    instanceItem = function(t)
        local it = make(t)
        local x = itemDefs[t]
        if it == nil or x == nil or x.raw0 == nil then return it end
        local d, m = x.raw0, rawget(it, "__methods")
        m.getDisplayCategory = function() return d.DisplayCategory end
        m.getScriptItem = function() return ScriptManager.instance:getItem(t) end
        m.getAmmoType = m.getAmmoType or function() if x.ammoKey == nil then return nil end return { getItemKey = function() return x.ammoKey end } end
        if x.class == "Food" then
            m.isIsCookable, m.getMinutesToCook = function() return d.IsCookable == "true" end, function() return num(d.MinutesToCook, 60) end
            m.getProteins, m.getCarbohydrates = function() return num(d.Proteins, 0) end, function() return num(d.Carbohydrates, 0) end
        elseif x.class == "Clothing" then
            m.getInsulation, m.getBiteDefense = function() return num(d.Insulation, 0) end, function() return num(d.BiteDefense, 0) end
            m.getScratchDefense, m.getBulletDefense = function() return num(d.ScratchDefense, 0) end, function() return num(d.BulletDefense, 0) end
        elseif x.class == "Literature" then
            m.getSkillTrained, m.getLvlSkillTrained, m.getNumLevelsTrained = function() return d.SkillTrained end, function() return num(d.LvlSkillTrained, -1) end, function() return num(d.NumLevelsTrained, 1) end
        end
        return it
    end
    ScriptManager = { instance = { getItem = function(_, t)
        local x = itemDefs[t]
        if x == nil then return nil end
        local d = x.raw0 or { kind = "normal" }
        return { getDoubleClickRecipe = function() return d.DoubleClickRecipe end, getLootType = function() return lootType(d) end, isCantEat = function() return x.can == true end, getDisplayCategory = function() return d.DisplayCategory end, isItemType = function() return false end, getDisplayName = function() return x.name end }
    end } }
    -- the loot tables, as the game has them
    if GI.loot == nil then
        local req = require
        require = function() end
        for _, n in ipairs({ "Distribution_BinJunk", "Distribution_ClosetJunk", "Distribution_CounterJunk", "Distribution_DeskJunk", "Distribution_ShelfJunk", "Distribution_SideTableJunk", "Distribution_BagsAndContainers", "ProceduralDistributions" }) do pcall(dofile, GI.ROOT .. "/media/lua/server/Items/" .. n .. ".lua") end
        require = req
        GI.loot = ProceduralDistributions
    end
    ProceduralDistributions = GI.loot
end

-- What day it is, and what the settings are. day: days since it began; the start is 9 July.
GI.sand = { water = 14, power = 14, looted = 50, lootedDays = 90, less = 0, lessDays = 3650, set = 0.6 }
function GI.date(day) -- (month from 0, day of it from 0)
    local len = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    local m, d = 6, 8 + math.floor(day)
    while d >= len[m + 1] do d = d - len[m + 1] m = math.fmod(m + 1, 12) end
    return m, d
end
function GI.world()
    local gt0 = getGameTime
    local function age() return worldHours / 24 end
    getGameTime = function()
        local g = gt0()
        local m = rawget(g, "__methods")
        m.getWorldAgeDaysSinceBegin = age
        m.getMonth, m.getDay = function() return (GI.date(age())) end, function() return select(2, GI.date(age())) end
        return g
    end
    local S = GI.sand
    getSandboxOptions = function() return H_java("SandboxOptions", {
        getWaterShutModifier = function() return S.water end, getElecShutModifier = function() return S.power end,
        getCurrentLootedChance = function() return math.max(1, math.floor(S.looted * math.min(1, age() / S.lootedDays))) end,
        getCurrentLootMultiplier = function() return 1 - S.less / 100 * math.min(1, age() / S.lessDays) end,
    }) end
    ItemPickerJava = { getLootModifierFromType = function() return S.set end }
    local cm0 = getClimateManager
    getClimateManager = function()
        local c = cm0()
        rawget(c, "__methods").getSeason = function() return { getDayMeanTemperature = function()
            local m, d = GI.date(age())
            return 11 - 14 * math.cos(2 * math.pi * ((m + d / 30.5) / 12 - 0.05)) -- (Kentucky, near enough)
        end } end
        return c
    end
end
return GI
