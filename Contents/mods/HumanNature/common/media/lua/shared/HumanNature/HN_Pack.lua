local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Meal = require "HumanNature/HN_Meal"

local Pack = {}
HN.Pack = Pack

Pack.FOOD = 9
Pack.FOOD_DAY = 0.6
Pack.WATER = 5
Pack.WATER_DAY = 1
Pack.LOADED = 3
Pack.CARE = { 0.6, 1.4 }
Pack.OPENER = 1.5
Pack.GREY = 0.3
Pack.TAP_R = 12
Pack.BADLY = 3
Pack.LOOK = 40
Pack.TICKS_S = 48
Pack.OPEN_TICKS = { 100, 80 }
Pack.ROT = { 1.7, 1.4, 1, 0.7, 0.4 }
Pack.STALE = 1.3
Pack.ROTTEN = 2.2

Pack.CANS = {
    ["Base.TinnedBeans"] = "Base.OpenBeans", ["Base.CannedBolognese"] = "Base.CannedBologneseOpen",
    ["Base.CannedCarrots2"] = "Base.CannedCarrotsOpen", ["Base.CannedChili"] = "Base.CannedChiliOpen",
    ["Base.CannedCorn"] = "Base.CannedCornOpen", ["Base.CannedFruitCocktail"] = "Base.CannedFruitCocktailOpen",
    ["Base.CannedFruitBeverage"] = "Base.CannedFruitBeverageOpen", ["Base.CannedMilk"] = "Base.CannedMilkOpen",
    ["Base.CannedMushroomSoup"] = "Base.CannedMushroomSoupOpen", ["Base.CannedPeaches"] = "Base.CannedPeachesOpen",
    ["Base.CannedPeas"] = "Base.CannedPeasOpen", ["Base.CannedPineapple"] = "Base.CannedPineappleOpen",
    ["Base.CannedPotato2"] = "Base.CannedPotatoOpen", ["Base.TinnedSoup"] = "Base.TinnedSoupOpen",
    ["Base.CannedTomato2"] = "Base.CannedTomatoOpen", ["Base.TunaTin"] = "Base.TunaTinOpen",
    ["Base.CannedCornedBeef"] = "Base.CannedCornedBeefOpen", ["Base.CannedSardines"] = "Base.CannedSardinesOpen",
}
Pack.EASY = { ["Base.CannedCornedBeef"] = true, ["Base.CannedSardines"] = true }

Pack.BOTTLES = { "bottle", "canteen", "flask", "waterbag" }
Pack.CLOSED = { "bottle", "canteen", "flask", "waterbag", "canpop", "canbeer", "cantin", "carton", "jar", "jerrycan" }
Pack.NOT_BOTTLES = { "bleach", "clean", "cologne", "perfume", "dispenser", "hotwater", "hairdye", "feeding" }

local function has(name, words)
    for i = 1, #words do if string.find(name, words[i], 1, true) ~= nil then return true end end
    return false
end
local function name(rec) return Store.fullName(rec) end

local function readFood(item, e)
    e.at = math.floor(Needs.now())
    if Places.goodFood(item) then
        e.ok = true
        e.th = item:getThirstChange()
        e.bd = Places.bad(item)
        if e.bd <= 0 then e.bd = nil end
        e.of, e.om = item:getOffAge(), item:getOffAgeMax()
        local s = item:getCustomEatSound()
        if type(s) == "string" and s ~= "" then e.es = s end
    elseif Pack.CANS[e.t] ~= nil then
        e.cn = Pack.CANS[e.t]
        if Pack.EASY[e.t] then e.ez = true end
    end
end

local function readDrink(item, fc, e)
    e.fc = fc:getCapacity()
    local kind = string.lower(tostring(fc:getContainerName()))
    if has(kind, Pack.BOTTLES) and not has(kind, Pack.NOT_BOTTLES) then e.bt = true end
    if e.bt then
        local f = item:getFillFromTapSound()
        if type(f) == "string" and f ~= "" then e.fs = f end
    end
    if fc:isEmpty() then return end
    if not has(kind, Pack.CLOSED) then e.sl = true end
    e.fl = fc:getAmount()
    e.ft = tostring(fc:getPrimaryFluid():getFluidTypeString())
    if fc:isMixture() or fc:isTainted() or fc:isPoisonous() then return end
    local p = fc:getProperties()
    local th = p:getThirstChange()
    if th < 0 and p:getAlcohol() <= 0 and e.fl > 0 then
        e.fp = -th / e.fl
        local s = fc:getCustomDrinkSound()
        if type(s) == "string" and s ~= "" then e.ds = s end
    end
end

Carry.readHook = function(item, e)
    if instanceof(item, "Food") then
        readFood(item, e)
        if (e.h or 0) <= -Places.MEAL then e.vs = Pack.vessel(item) end
        return
    end
    local fc = item:getFluidContainer()
    if fc ~= nil then return readDrink(item, fc, e) end
    if item:hasTag(ItemTag.CAN_OPENER) then e.op = 1 elseif item:hasTag(ItemTag.SHARP_KNIFE) then e.op = 2 end
end
Carry.makeHook = function(item, e)
    if e.pt then HN.tryOnce("pack.thirst", function() item:setThirstChange(e.th or 0) end) end
    if e.at ~= nil and e.a ~= nil then item:setAge(Pack.age(e, Needs.now())) end
    if e.fc ~= nil then
        local fc = item:getFluidContainer()
        if fc ~= nil then
            fc:Empty()
            if (e.fl or 0) > 0 and e.ft ~= nil then fc:addFluid(FluidType.FromNameLower(string.lower(e.ft)), e.fl) end
        end
    end
end

local function less(item, get, set, want)
    set(item, want)
    local got = get(item)
    if got ~= 0 and math.abs(got - want) > 0.0001 then set(item, want * want / got) end
end
function Pack.cut(item, p)
    less(item, function(i) return i:getHungChange() end, function(i, v) i:setHungChange(v) end, item:getHungChange() * (1 - p))
    HN.tryOnce("pack.thirst", function()
        local th = item:getThirstChange()
        if type(th) == "number" and th ~= 0 then less(item, function(i) return i:getThirstChange() end, function(i, v) i:setThirstChange(v) end, th * (1 - p)) end
    end)
end
function Pack.vessel(item)
    local r = HN.tryOnce("pack.vessel", function() return item:getReplaceOnUse() end)
    if type(r) ~= "string" or r == "" then return nil end
    return string.find(r, ".", 1, true) ~= nil and r or string.match(item:getFullType(), "^[^%.]+") .. "." .. r
end

function Pack.rotSpeed()
    local v = SandboxVars and SandboxVars.FoodRotSpeed
    return type(v) == "number" and Pack.ROT[v] or 1
end
function Pack.age(e, now)
    if e.a == nil then return nil end
    local gone = now - (e.at or now)
    if gone < 0 then gone = 0 end
    return e.a + gone / 1440 * Pack.rotSpeed()
end
function Pack.daysLeft(e, now)
    if e.cn ~= nil or e.om == nil or e.om >= Places.KEEPS then return nil end
    return (e.om - Pack.age(e, now)) / Pack.rotSpeed()
end
function Pack.rotten(e, now)
    local d = Pack.daysLeft(e, now)
    return e.ok == true and d ~= nil and d <= 0
end

local opened = {}
function Pack.inCan(t)
    local s = opened[t]
    if s ~= nil then return s end
    s = false
    local item = instanceItem(t)
    if item ~= nil and item:getHungChange() < 0 then
        s = { fill = -item:getHungChange(), th = item:getThirstChange(), d = item:getDisplayName(), bad = Places.bad(item) }
        local es = item:getCustomEatSound()
        if type(es) == "string" and es ~= "" then s.es = es end
    end
    opened[t] = s
    return s
end

function Pack.opener(rec)
    local e = Carry.best(rec, function(x) if x.op ~= nil then return 3 - x.op end return nil end)
    return e ~= nil and e.op or nil
end

Places.canHook = function(item, rec)
    local t = Pack.CANS[item:getFullType()]
    if t == nil or (not Pack.EASY[item:getFullType()] and Pack.opener(rec) == nil) then return nil end
    local s = Pack.inCan(t)
    return s and s.fill or nil
end

function Pack.fill(e, now, op, bad)
    if e.cn ~= nil then
        if op == nil and not e.ez then return nil end
        local s = Pack.inCan(e.cn)
        return s and s.fill or nil
    end
    local rotten = Pack.rotten(e, now)
    if not e.ok or (rotten and not bad) then return nil end
    local f = -(e.h or 0)
    if rotten then f = f / Pack.ROTTEN elseif e.of ~= nil and e.of < Places.KEEPS and Pack.age(e, now) >= e.of then f = f / Pack.STALE end
    if f <= 0 then return nil end
    return f
end

function Pack.bad(e)
    if e.cn ~= nil then
        local s = Pack.inCan(e.cn)
        return s and s.bad or 0
    end
    return e.bd or 0
end

function Pack.stock(rec, now)
    local op = Pack.opener(rec)
    local food, water = 0, 0
    Carry.best(rec, function(x)
        food = food + (Pack.fill(x, now, op) or 0)
        if x.bt then water = water + x.fc elseif x.fp ~= nil then water = water + (x.fl or 0) end
        return nil
    end)
    return food, water, op
end

function Pack.tidy(rec, now)
    while true do
        local e = Carry.best(rec, function(x) if Pack.rotten(x, now) then return 1 end return nil end)
        if e == nil or not Carry.drop(rec, e) then return end
        HN.log(name(rec) .. " throws away " .. tostring(e.d) .. ": it has gone rotten")
    end
end

function Pack.part(rec, e, f)
    if e.cn ~= nil or e.rw ~= nil or (e.po or 0) > 0 or Pack.rotten(e, Needs.now()) then return 1 end
    return Places.part(f, Needs.value(rec, "hunger", Needs.now()))
end

function Pack.food(rec, bad)
    local now = Needs.now()
    local op = Pack.opener(rec)
    local hunger = Needs.value(rec, "hunger", now)
    return (Carry.best(rec, function(x)
        local f = Pack.fill(x, now, op, bad)
        if f == nil then return nil end
        local s = -math.abs(f * Pack.part(rec, x, f) - hunger) - Pack.bad(x)
        if Pack.daysLeft(x, now) == nil then s = s - 0.05 end
        return s
    end))
end

function Pack.drink(rec, st, nowMin, x, y)
    if Needs.level(rec, "thirst") < Pack.BADLY and x ~= nil then
        local p = Places.known(rec, "water", nowMin, x, y)
        if p ~= nil and HN.dist2(x, y, p.x, p.y) <= Pack.TAP_R * Pack.TAP_R then return nil end
    end
    return (Carry.best(rec, function(e)
        if e.fp == nil or (e.fl or 0) <= 0 then return nil end
        return -e.fl
    end))
end

local function holds(rec, e)
    return Carry.best(rec, function(x) if x == e then return 1 end return nil end) ~= nil
end

local LOOP_MS = 232 / Pack.TICKS_S * 1000
function Pack.openMs(op) return (Pack.OPEN_TICKS[op or 1] or 100) / Pack.TICKS_S * 1000 end
function Pack.eatMs(rec, e)
    local op = Pack.opener(rec)
    local f = Pack.fill(e, Needs.now(), op, true) or 0
    f = f * Pack.part(rec, e, f) * 100
    local ms = LOOP_MS * (f >= 80 and 3 or (f >= 30 and 2 or 1))
    if e.cn ~= nil and not e.ez then ms = ms + Pack.openMs(op) end
    return ms
end
function Pack.eatShow(rec, e)
    if e.cn == nil then return Meal.food(Carry.make(e)) end
    local open = Meal.food(instanceItem(e.cn))
    if e.ez then return open end
    local t, op = Carry.best(rec, function(x) if x.op ~= nil then return 3 - x.op end return nil end), 1
    if t ~= nil then op = t.op end
    return Meal.can(instanceItem(e.t), t ~= nil and instanceItem(t.t) or nil, op, Pack.openMs(op), open)
end
function Pack.eatSound(e)
    if e.cn ~= nil then
        local s = Pack.inCan(e.cn)
        return s and s.es or "Eating"
    end
    return e.es or "Eating"
end
function Pack.eat(rec, e)
    local now = Needs.now()
    local f = Pack.fill(e, now, Pack.opener(rec), true)
    local rotten = Pack.rotten(e, now)
    if f == nil then return nil end
    local th, p = e.th, Pack.part(rec, e, f)
    if p < 1 then
        if not holds(rec, e) then return nil end
        if type(th) == "number" then th, e.th = th * p, th * (1 - p) end
        f, e.h, e.pt = f * p, e.h * (1 - p), true
        Carry.touch(rec)
    else
        if not Carry.drop(rec, e) then return nil end
        local pot = e.pt and e.vs ~= nil and instanceItem(e.vs) or nil
        local left = pot ~= nil and Carry.read(pot) or nil
        if left ~= nil and Carry.fits(rec, left) then Carry.put(rec, left) end
    end
    if e.cn ~= nil then th = Pack.inCan(e.cn).th end
    local hunger = Needs.value(rec, "hunger", now)
    local after = math.max(0, hunger - f)
    Needs.set(rec, "hunger", after, now)
    if type(th) == "number" and th ~= 0 then
        Needs.set(rec, "thirst", math.max(0, Needs.value(rec, "thirst", now) + th), now)
    end
    if rotten and HN.Ill ~= nil then HN.Ill.eat(rec, { hung = e.h, age = Pack.age(e, now), of = e.of, om = e.om }, now) end
    return name(rec) .. " eats " .. (rotten and "rotten " or p < 1 and "some of " or "") .. tostring(e.d) .. " from their pockets (hunger " .. HN.round(hunger * 100) .. " to " .. HN.round(after * 100) .. ")"
end

function Pack.drinkMs(rec)
    local uses = math.ceil(Needs.value(rec, "thirst", Needs.now()) / 0.1 - 0.0001)
    local ticks = 120
    if uses >= 4 then ticks = uses * 30 end
    return ticks / Pack.TICKS_S * 1000
end
function Pack.drinkSound(e) return e.ds or "DrinkingFromBottle" end
function Pack.drinkIt(rec, e)
    if e.fp == nil or (e.fl or 0) <= 0 or not holds(rec, e) then return nil end
    local now = Needs.now()
    local thirst = Needs.value(rec, "thirst", now)
    local l = math.min(e.fl, thirst / e.fp)
    local after = math.max(0, thirst - l * e.fp)
    local left = e.fl - l
    if left > 0.005 then
        e.fl = left
    else
        left = 0
        e.fl, e.ft, e.fp = nil, nil, nil
        if not e.bt then Carry.drop(rec, e) end
    end
    Carry.touch(rec)
    Needs.set(rec, "thirst", after, now)
    return name(rec) .. " drinks from their " .. tostring(e.d) .. " (thirst " .. HN.round(thirst * 100) .. " to " .. HN.round(after * 100) ..
        ", " .. HN.round(left * 100) / 100 .. " litres left in it)"
end

function Pack.care(rec)
    return Pack.CARE[1] + (Pack.CARE[2] - Pack.CARE[1]) * Traits.personality(rec, "caution") / 100
end

function Pack.cost(rec, w)
    local limit = Carry.limit(rec)
    local r = limit > 0 and Carry.load(rec) / limit or 1
    return w * (1 + Pack.LOADED * r * r)
end

function Pack.worth(rec, e, now, haul)
    local food, water, op = Pack.stock(rec, now)
    local v, w = 0, (e.w or 0) + Carry.inside(e)
    local f = Pack.fill(e, now, op)
    if f ~= nil then
        local d = Pack.daysLeft(e, now)
        if d ~= nil then f = math.min(f, math.max(0, d * Pack.FOOD_DAY - food)) end
        v = math.max(0, f - Pack.bad(e)) * Pack.FOOD * math.exp(-food / (Pack.FOOD_DAY * (haul or 1)))
    elseif e.bt and (e.fp ~= nil or (e.fl or 0) <= 0) then
        v = e.fc * Pack.WATER * math.exp(-water / Pack.WATER_DAY)
        w = (e.w or 0) + e.fc
    elseif e.fp ~= nil and not e.sl then
        v = e.fl * e.fp * 2 * Pack.WATER * math.exp(-water / Pack.WATER_DAY)
    elseif e.op == 1 and op ~= 1 then
        v = Pack.OPENER
    end
    return v * Pack.care(rec), Pack.cost(rec, w)
end

function Pack.wants(rec, st, e, now)
    local v, c = Pack.worth(rec, e, now, st ~= nil and st.haul or nil)
    if v <= 0 or not Carry.fits(rec, e) then return false, v, c end
    return Grey.over(rec, st, "pack.take", v - c, Pack.GREY, HN.now()), v, c
end

function Pack.wantsItem(rec, st, item)
    if not instanceof(item, "Food") and item:getFluidContainer() == nil and not item:hasTag(ItemTag.CAN_OPENER) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil and def:isUserDefined() then return false end
    return (Pack.wants(rec, st, Carry.read(item), Needs.now()))
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Pack.wantsItem(rec, st, item) end

function Pack.takeMs(rec, w)
    if w > 3 then w = 3 end
    local t = 50 * w
    if Traits.has(rec, "base:dextrous") then t = t * 0.5 end
    if Traits.has(rec, "base:allthumbs") then t = t * 2 end
    if HN.Mood ~= nil then t = t * HN.Mood.slow(rec) end
    return t / Pack.TICKS_S * 1000
end

function Pack.lookIn(obj)
    local out = {}
    local cs = Places.containers(obj)
    for i = 1, cs ~= nil and #cs or 0 do
        local c = cs[i]
        Places.explore(c)
        local items = c:getItems()
        local n = math.min(items:size(), Pack.LOOK)
        for j = 0, n - 1 do
            local it = items:get(j)
            if it ~= nil and (instanceof(it, "Food") or it:getFluidContainer() ~= nil or it:hasTag(ItemTag.CAN_OPENER)) then
                local e = Carry.read(it)
                if e.ok or e.cn ~= nil or e.bt or e.fp ~= nil or e.op == 1 then out[#out + 1] = { item = it, c = c, e = e } end
            end
        end
    end
    return out
end

function Pack.takeJob(rec, st, obj, x, body)
    local bag = x.e.cap ~= nil and x.e.wear and Carry.bagHook ~= nil and body ~= nil
    return { ms = Pack.takeMs(rec, (x.e.w or 0) + Carry.inside(x.e)) + (bag and HN.Bag.moveMs(rec) or 0), show = Meal.loot(x.c), run = function()
        if not x.c:contains(x.item) then return nil end
        x.c:DoRemoveItem(x.item)
        x.c:setDrawDirty(true)
        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
        if not (bag and Carry.bagHook(body, rec, st, x.e)) then Carry.put(rec, x.e) end
        Carry.mood(rec, st)
        return tostring(x.e.d)
    end }
end

function Pack.afterMeal(body, rec, st, g, obj)
    if instanceof(obj, "IsoWorldInventoryObject") then return nil end
    local now = Needs.now()
    if g.packList == nil then g.packList = Pack.lookIn(obj) end
    local best, bestV = nil, nil
    for i = 1, #g.packList do
        local x = g.packList[i]
        if not x.done then
            local want, v, c = Pack.wants(rec, st, x.e, now)
            if want and (bestV == nil or v - c > bestV) then best, bestV = x, v - c end
        end
    end
    if best == nil then return nil end
    best.done = true
    return Pack.takeJob(rec, st, obj, best)
end

function Pack.toFill(rec, obj)
    if not Places.isWater(obj) then return nil end
    local e = Carry.best(rec, function(x)
        if not x.bt or (x.ft ~= nil and x.ft ~= "Water") then return nil end
        local room = x.fc - (x.fl or 0)
        if room < 0.05 then return nil end
        return room
    end)
    if e == nil then return nil end
    local l = math.min(e.fc - (e.fl or 0), obj:getFluidAmount(), Carry.limit(rec) - Carry.load(rec))
    if l < 0.05 then return nil end
    return e, l
end

function Pack.afterDrink(body, rec, st, g, obj)
    local e, l = Pack.toFill(rec, obj)
    if e == nil then return nil end
    return { ms = (l * 100 + 30) / Pack.TICKS_S * 1000, sound = e.fs or "GetWaterFromTap", show = { move = "fill", item = Carry.make(e) }, run = function()
        if not Places.isWater(obj) or not holds(rec, e) then return nil end
        l = math.min(l, obj:getFluidAmount())
        local used = obj:useFluid(l)
        if type(used) ~= "number" then used = l end
        if used <= 0 then return nil end
        e.fl, e.ft, e.fp = math.min(e.fc, (e.fl or 0) + used), "Water", 0.5
        Carry.touch(rec)
        Carry.mood(rec, st)
        return "their " .. tostring(e.d) .. " with " .. HN.round(e.fl * 100) / 100 .. " litres of water"
    end }
end

return Pack
