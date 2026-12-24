-- HN_Pack.lua (v0.2.92, living-plan.md L3: a pack). Food and water carried.
--
-- What a survivor does with it:
--  * Hungry or thirsty, they look in their own pockets first: they stand still, eat or
--    drink (as long as it takes a player, with the thing's own sound), and only go
--    looking for a cupboard or a tap when there is nothing on them. One exception: a tap
--    they know within Pack.TAP_R tiles saves the bottle, unless they are badly thirsty.
--  * After a meal at a cupboard they go through it for food, something to carry water in
--    and a can opener, and take along what is worth its weight. After a drink at a tap
--    they fill what they carry.
--  * Seen lying about, food, bottles and openers are picked up by the same weighing (a
--    want hook, HN_Carry's looking for things). Never from a building a player made.
--
-- How much (Joe's call 3 of living-plan.md: "no number: weighed against weight"). Every
-- thing has a worth and a cost in one unit, and is taken when it is worth more:
--  * worth of food: what it fills x Pack.FOOD, less for each day's food they carry
--    already (x e^(-days)), and less for what is against it: the thirst it leaves and how
--    unpleasant it is (nobody packs coffee powder, dry pasta or a dead rat). Food that would go off before they got to it counts only
--    for the part they could eat in time.
--  * worth of something to drink from: the water it holds x Pack.WATER, less for each
--    day's water they can carry already.
--  * cost: its weight, full, x 1 when they carry nothing, x 4 when they are at their
--    limit.
--  * a cautious person (their hidden number) finds it all worth more, up to 1.4 times, a
--    careless one less, down to 0.6. The line itself is blurred (HN_Grey).
--  So an ordinary person ends up with about two days of light food, one of heavy food,
--  and two bottles; nothing says so anywhere. Never past what they can carry.
--
-- The game's rules, read from 42.23:
--  * Food ages (Food.updateAge): the days gone by x the world's food spoilage setting
--    (1.7, 1.4, 1, 0.7, 0.4). Past its "off" age it fills 1 / 1.3 of what it did
--    (getHungerChange); past its "rotten" age they throw it away. Worked out from the
--    time gone by when asked, not kept up.
--  * Water is 0.5 of thirst a litre (fluids.txt) and a kilo a litre
--    (InventoryItem.getContentsWeight). Drinking takes 120 of the game's action ticks,
--    or 30 for each tenth of thirst from the fourth on (ISDrinkFromBottle).
--  * Filling at a tap: 100 ticks a litre + 30 (ISTakeWaterAction).
--  * Taking a thing out of a cupboard: 50 ticks x its weight, 3 at most; Dextrous half,
--    All Thumbs double (ISInventoryTransferAction).
--  * A closed can needs a can opener or a sharp knife, and 100 ticks (80 with a knife);
--    two kinds open by themselves (recipes_cannedFood.txt). What the open can holds is
--    asked of the game. The empty tin is not kept.
--
-- (v0.2.102) Starving, they no longer throw rotten food away, and eat it once a search has
-- found them nothing better (HN_Ill says what comes of it).
--
-- Not yet: far away on paper (L8).
--
-- On an entry (HN_Carry), written when a thing is read:
--   food:  ok = true (good to eat as it is), th = its thirst change, bd = what is against
--          it (Places.bad), of / om = the ages it
--          goes off and rots at, at = the game minute its age was read, es = its sound
--   can:   cn = what it is once open, ez = true (opens by itself)
--   drink: fc = litres it holds, fl = litres in it, ft = of what, fp = thirst a litre,
--          bt = true (worth keeping empty, and filled again), ds, fs = the sounds of
--          drinking from it and of filling it, sl = true (it would spill: never packed)
--   op = 1 a can opener, 2 a sharp knife
--
-- Call rate: nothing on a timer. Pack.food and Pack.drink: table math over what they
-- carry, when a need goal is weighed (on news, every 10 game minutes) or started. After
-- a meal: the one cupboard is read once (about 20 game calls for each food item, bottle
-- or opener in it, Pack.LOOK things at most), then one take a game second. After a
-- drink: one fill a bottle. A thing on the floor: only when HN_Carry looks at one.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Meal = require "HumanNature/HN_Meal" -- (v0.2.94)

local Pack = {}
HN.Pack = Pack

Pack.FOOD = 9            -- the worth of a full stomach's food to someone carrying none
Pack.FOOD_DAY = 0.6      -- hunger they fill a day
Pack.WATER = 5           -- the worth of a litre to someone who can carry none
Pack.WATER_DAY = 1       -- litres they drink a day
Pack.LOADED = 3          -- at their limit a kilo costs this much more than the 1 it costs with nothing on them
Pack.CARE = { 0.6, 1.4 } -- x the worth, for the most careless and the most cautious
Pack.OPENER = 1.5        -- the worth of a first can opener
Pack.GREY = 0.3          -- how far the line is blurred
Pack.TAP_R = 12          -- a tap they know this near: they walk there and keep the bottle
Pack.BADLY = 3           -- from this thirst level they drink what they have, wherever they are
Pack.LOOK = 40           -- things looked at in one cupboard, at most
Pack.TICKS_S = 48        -- the game's action clock, a second at normal speed
Pack.OPEN_TICKS = { 100, 80 } -- opening a can: with an opener, with a knife
Pack.ROT = { 1.7, 1.4, 1, 0.7, 0.4 } -- SandboxVars.FoodRotSpeed 1 to 5
Pack.STALE = 1.3         -- food past its best fills this much less
Pack.ROTTEN = 2.2        -- (v0.2.102) ... and rotten food this much

-- closed cans, and what each is once open (the game's recipe OpenCannedFood)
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
Pack.EASY = { ["Base.CannedCornedBeef"] = true, ["Base.CannedSardines"] = true } -- no opener needed

-- Things that close and are made to be drunk from, by the game's name for the container
-- (lower case, part of it). Others (a pot, a bucket, a mug) spill or are too much.
Pack.BOTTLES = { "bottle", "canteen", "flask", "waterbag" }
Pack.CLOSED = { "bottle", "canteen", "flask", "waterbag", "canpop", "canbeer", "cantin", "carton", "jar", "jerrycan" } -- (v0.2.97) what does not spill in a pocket; a mug, a glass, a bowl or a bucket does
Pack.NOT_BOTTLES = { "bleach", "clean", "cologne", "perfume", "dispenser", "hotwater", "hairdye", "feeding" }

local function has(name, words)
    for i = 1, #words do if string.find(name, words[i], 1, true) ~= nil then return true end end
    return false
end
local function name(rec) return Store.fullName(rec) end

---------------------------------------------------------------------------
-- Reading a thing, and making it again (HN_Carry calls these)
---------------------------------------------------------------------------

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
        local s = fc:getCustomDrinkSound() -- (the container's: an item that is not food has no eating sound)
        if type(s) == "string" and s ~= "" then e.ds = s end
    end
end

Carry.readHook = function(item, e)
    if instanceof(item, "Food") then return readFood(item, e) end
    local fc = item:getFluidContainer()
    if fc ~= nil then return readDrink(item, fc, e) end
    if item:hasTag(ItemTag.CAN_OPENER) then e.op = 1 elseif item:hasTag(ItemTag.SHARP_KNIFE) then e.op = 2 end
end
Carry.makeHook = function(item, e)
    if e.at ~= nil and e.a ~= nil then item:setAge(Pack.age(e, Needs.now())) end
    if e.fc ~= nil then
        local fc = item:getFluidContainer()
        if fc ~= nil then
            fc:Empty()
            if (e.fl or 0) > 0 and e.ft ~= nil then fc:addFluid(FluidType.FromNameLower(string.lower(e.ft)), e.fl) end
        end
    end
end

---------------------------------------------------------------------------
-- What an entry is worth to eat or drink now (table math)
---------------------------------------------------------------------------

function Pack.rotSpeed()
    local v = SandboxVars and SandboxVars.FoodRotSpeed
    return type(v) == "number" and Pack.ROT[v] or 1
end
-- Its age in days now (nil: not food).
function Pack.age(e, now)
    if e.a == nil then return nil end
    local gone = now - (e.at or now)
    if gone < 0 then gone = 0 end
    return e.a + gone / 1440 * Pack.rotSpeed()
end
-- Days until it rots: nil = it never does.
function Pack.daysLeft(e, now)
    if e.cn ~= nil or e.om == nil or e.om >= Places.KEEPS then return nil end
    return (e.om - Pack.age(e, now)) / Pack.rotSpeed()
end
function Pack.rotten(e, now)
    local d = Pack.daysLeft(e, now)
    return e.ok == true and d ~= nil and d <= 0
end

-- What an open can holds: { fill, th, es, d }, read once a session from a scratch one;
-- false when the game no longer has it.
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

-- What they could open a can with: 1 an opener, 2 a sharp knife, nil neither.
function Pack.opener(rec)
    local e = Carry.best(rec, function(x) if x.op ~= nil then return 3 - x.op end return nil end)
    return e ~= nil and e.op or nil
end

-- A closed can to someone who can open it: what it holds (HN_Places asks, of a real one).
Places.canHook = function(item, rec)
    local t = Pack.CANS[item:getFullType()]
    if t == nil or (not Pack.EASY[item:getFullType()] and Pack.opener(rec) == nil) then return nil end
    local s = Pack.inCan(t)
    return s and s.fill or nil
end

-- How much of an empty stomach this fills now: nil when it can't be eaten (not food,
-- rotten, or a can and nothing to open it with). op = Pack.opener(rec). bad (v0.2.102):
-- rotten food counts too.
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

-- What is against eating it (Places.bad: the thirst it leaves, how unpleasant it is).
function Pack.bad(e)
    if e.cn ~= nil then
        local s = Pack.inCan(e.cn)
        return s and s.bad or 0
    end
    return e.bd or 0
end

-- What they carry: food (in stomachs), and litres they can carry (bottles, full or not,
-- and what is left in the rest).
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

-- Rotten food is thrown away as they go through their pockets.
function Pack.tidy(rec, now)
    while true do
        local e = Carry.best(rec, function(x) if Pack.rotten(x, now) then return 1 end return nil end)
        if e == nil or not Carry.drop(rec, e) then return end
        HN.log(name(rec) .. " throws away " .. tostring(e.d) .. ": it has gone rotten")
    end
end

-- The food to eat now: the one whose fill is nearest their hunger; the one that goes off
-- before the one that keeps. bad (v0.2.102): rotten food will do.
function Pack.food(rec, bad)
    local now = Needs.now()
    local op = Pack.opener(rec)
    local hunger = Needs.value(rec, "hunger", now)
    return (Carry.best(rec, function(x)
        local f = Pack.fill(x, now, op, bad)
        if f == nil then return nil end
        local s = -math.abs(f - hunger) - Pack.bad(x)
        if Pack.daysLeft(x, now) == nil then s = s - 0.05 end
        return s
    end))
end

-- What to drink now: the one with the least in it. nil when there is none, or a tap they
-- know is close by and it is not that bad (see the header).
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

---------------------------------------------------------------------------
-- Eating and drinking it
---------------------------------------------------------------------------

local function holds(rec, e)
    return Carry.best(rec, function(x) if x == e then return 1 end return nil end) ~= nil
end

local LOOP_MS = 232 / Pack.TICKS_S * 1000 -- one eating loop (HN_Goals: the game's 232 ticks)
function Pack.openMs(op) return (Pack.OPEN_TICKS[op or 1] or 100) / Pack.TICKS_S * 1000 end
function Pack.eatMs(rec, e)
    local op = Pack.opener(rec)
    local f = (Pack.fill(e, Needs.now(), op, true) or 0) * 100
    local ms = LOOP_MS * (f >= 80 and 3 or (f >= 30 and 2 or 1))
    if e.cn ~= nil and not e.ez then ms = ms + Pack.openMs(op) end
    return ms
end
-- (v0.2.94) How eating it looks (HN_Meal): the thing itself; a can is opened first.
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
-- Eaten: off them, hunger down by what it fills, thirst by its own. The console line, or
-- nil when it could not be.
function Pack.eat(rec, e)
    local now = Needs.now()
    local f = Pack.fill(e, now, Pack.opener(rec), true)
    local rotten = Pack.rotten(e, now)
    if f == nil or not Carry.drop(rec, e) then return nil end
    local th = e.th
    if e.cn ~= nil then th = Pack.inCan(e.cn).th end
    local hunger = Needs.value(rec, "hunger", now)
    local after = math.max(0, hunger - f)
    Needs.set(rec, "hunger", after, now)
    if type(th) == "number" and th ~= 0 then
        Needs.set(rec, "thirst", math.max(0, Needs.value(rec, "thirst", now) + th), now)
    end
    if rotten and HN.Ill ~= nil then HN.Ill.eat(rec, { hung = e.h, age = Pack.age(e, now), of = e.of, om = e.om }, now) end -- (v0.2.102)
    return name(rec) .. " eats " .. (rotten and "rotten " or "") .. tostring(e.d) .. " from their pockets (hunger " .. HN.round(hunger * 100) .. " to " .. HN.round(after * 100) .. ")"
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
        if not e.bt then Carry.drop(rec, e) end -- (a carton or a pop can: nothing to keep)
    end
    Carry.touch(rec)
    Needs.set(rec, "thirst", after, now)
    return name(rec) .. " drinks from their " .. tostring(e.d) .. " (thirst " .. HN.round(thirst * 100) .. " to " .. HN.round(after * 100) ..
        ", " .. HN.round(left * 100) / 100 .. " litres left in it)"
end

---------------------------------------------------------------------------
-- Is it worth its weight? (see the header)
---------------------------------------------------------------------------

function Pack.care(rec)
    return Pack.CARE[1] + (Pack.CARE[2] - Pack.CARE[1]) * Traits.personality(rec, "caution") / 100
end

-- What it costs to carry w kilos more.
function Pack.cost(rec, w)
    local limit = Carry.limit(rec)
    local r = limit > 0 and Carry.load(rec) / limit or 1
    return w * (1 + Pack.LOADED * r * r)
end

-- Worth and cost of taking this entry along. worth 0: no use to them.
-- haul (v0.2.100): so many days' food count as one, when it is to be taken home (HN_Larder).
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
        w = (e.w or 0) + e.fc -- (it will be full)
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

-- Seen lying about (HN_Carry's looking for things).
function Pack.wantsItem(rec, st, item)
    if not instanceof(item, "Food") and item:getFluidContainer() == nil and not item:hasTag(ItemTag.CAN_OPENER) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil and def:isUserDefined() then return false end -- (a player's own house: theirs)
    return (Pack.wants(rec, st, Carry.read(item), Needs.now()))
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Pack.wantsItem(rec, st, item) end

---------------------------------------------------------------------------
-- After a meal, after a drink (HN_Goals: the "pack" stage). Each returns the next
-- thing to do, { ms, sound, run = fn() -> words or nil }, or nil when there is no more.
---------------------------------------------------------------------------

function Pack.takeMs(rec, w)
    if w > 3 then w = 3 end
    local t = 50 * w
    if Traits.has(rec, "base:dextrous") then t = t * 0.5 end
    if Traits.has(rec, "base:allthumbs") then t = t * 2 end
    if HN.Mood ~= nil then t = t * HN.Mood.slow(rec) end -- (v0.2.121: the game's rule for an unhappy player)
    return t / Pack.TICKS_S * 1000
end

-- What is in the cupboard that could be of use: { item, c, e }. Read once.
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

-- Taking one thing out of a cupboard: x = { item, c = its container, e = its entry }.
function Pack.takeJob(rec, st, obj, x, body)
    local bag = x.e.cap ~= nil and x.e.wear and Carry.bagHook ~= nil and body ~= nil -- (v0.2.98)
    return { ms = Pack.takeMs(rec, (x.e.w or 0) + Carry.inside(x.e)) + (bag and HN.Bag.moveMs(rec) or 0), show = Meal.loot(x.c), run = function()
        if not x.c:contains(x.item) then return nil end -- (someone else took it)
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

-- The bottle to fill, and how much goes in: what fits in it, what the tap has, what they
-- can still carry.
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
