local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Ill = require "HumanNature/HN_Ill"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Paper = require "HumanNature/HN_Paper"
local Weather = require "HumanNature/HN_Weather"
local Fire = require "HumanNature/HN_Fire"

local Cook = {}
HN.Cook = Cook

Cook.ON = true
Cook.MORE = 1.3
Cook.XP = 10
Cook.LOOK_MIN = 2
Cook.PUT_MS = 1500
Cook.LONGEST = 120
Cook.SAFE_MIN = 3
Cook.LEFT_MIN = 30
Cook.AT_ONCE = 4
Cook.IDLE = 17
Cook.OVER = 6
Cook.WHAT = "raw food to cook"
Cook.pots = {}

local function name(rec) return Store.fullName(rec) end

function Cook.isRaw(item)
    if item:getCategory() ~= "Food" or not item:isIsCookable() or item:isCooked() or item:isBurnt() then return false end
    if item:getHungChange() >= 0 or item:isRotten() or item:isFrozen() or item:isPoison() or item:isSpice() or item:isAlcoholic() then return false end
    return item:isbDangerousUncooked() == true
end

local readHook, makeHook = Carry.readHook, Carry.makeHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if not Cook.ON or not instanceof(item, "Food") then return end
    if item:isCooked() then e.ck = true end
    if Cook.isRaw(item) then
        e.rw, e.dg = item:getMinutesToCook(), true
        e.of, e.om = item:getOffAge(), item:getOffAgeMax()
        e.at = e.at or math.floor(Needs.now())
        e.th = item:getThirstChange()
    end
end
Carry.makeHook = function(item, e)
    makeHook(item, e)
    if e.ck then item:setCooked(true) end
end
local fill = Pack.fill
Pack.fill = function(e, now, op, bad)
    if e.rw ~= nil then
        if not bad or e.h == nil or e.h >= 0 then return nil end
        return -e.h
    end
    local f = fill(e, now, op, bad)
    if f ~= nil and e.ck and not Pack.rotten(e, now) then f = f * Cook.MORE end
    return f
end
local eat = Pack.eat
Pack.eat = function(rec, e)
    local raw, h = e.rw ~= nil, e.h
    local text = eat(rec, e)
    if text ~= nil and raw then
        Ill.eat(rec, { hung = h, age = 0, of = 1, om = 2, raw = true }, Needs.now())
        text = string.gsub(text, " eats ", " eats raw ", 1)
    end
    return text
end

function Cook.raws(rec)
    local now, list, off = Needs.now(), {}, {}
    Carry.best(rec, function(e)
        if e.rw ~= nil then
            local d = Pack.daysLeft(e, now)
            if d == nil or d > 0 then list[#list + 1] = { e = e, d = d or 1000 } else off[#off + 1] = e end
        end
        return nil
    end)
    for i = 1, #off do
        if Carry.drop(rec, off[i]) then HN.log(name(rec) .. " throws away the raw " .. tostring(off[i].d) .. ": it has gone off") end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

function Cook.dirty(item)
    if instanceof(item, "Food") then return false end
    local fc = item:getFluidContainer()
    return fc ~= nil and not fc:isEmpty() and fc:isTainted()
end
function Cook.isDone(item)
    if instanceof(item, "Food") then return item:isCooked() end
    return not Cook.dirty(item)
end
function Cook.isBurnt(item) return instanceof(item, "Food") and item:isBurnt() end
function Cook.pots2boil(rec)
    local list = {}
    Carry.best(rec, function(e) if e.bo and (e.fl or 0) > 0 and e.fp == nil then list[#list + 1] = { e = e } end return nil end)
    return list
end
function Cook.toCook(rec)
    local a, b = Cook.pots2boil(rec), Cook.raws(rec)
    if #a == 0 then return b end
    if Needs.level(rec, "thirst") < Needs.level(rec, "hunger") then a, b = b, a end
    for i = 1, #b do a[#a + 1] = b[i] end
    return a
end
Cook.waterScore = nil
Cook.boiled = nil

function Cook.container(obj) return obj:getContainer() end
function Cook.key(p) return p.x .. "," .. p.y .. "," .. p.z end
function Cook.holds(pot, obj)
    return pot ~= nil and math.floor(obj:getX()) == pot.x and math.floor(obj:getY()) == pot.y and math.floor(obj:getZ()) == pot.z and obj:getContainer() ~= nil
        and (instanceof(obj, "IsoStove") or Fire.isHearth(obj))
end
function Cook.at(pot)
    local sq = getCell():getGridSquare(pot.x, pot.y, pot.z)
    if sq == nil then return nil, false end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do if Cook.holds(pot, objs:get(i)) then return objs:get(i), true end end
    return nil, true
end
function Cook.whose(item) return item:hasModData() and item:getModData().HNCook or nil end
function Cook.others(obj, rec)
    local c = obj:getContainer()
    local list = c ~= nil and c:getItems() or nil
    for i = 0, (list ~= nil and list:size() or 0) - 1 do
        local x = list:get(i)
        if (instanceof(x, "Food") and x:isIsCookable() and not x:isBurnt() or Cook.dirty(x)) and (rec == nil or Cook.whose(x) ~= rec.id) then return true end
    end
    return false
end
function Cook.isStove(obj, rec)
    if rec ~= nil and Cook.holds(rec.pot, obj) then return true end
    if Cook.others(obj, rec) then return false end
    if instanceof(obj, "IsoStove") then
        if obj:isMicrowave() or obj:isBroken() then return false end
        local c = obj:getContainer()
        return c ~= nil and c:isPowered()
    end
    if not Fire.isHearth(obj) or obj:getContainer() == nil then return false end
    return Fire.lit(obj) or (rec ~= nil and Fire.can(Fire.means(rec)))
end
Places.ROOMS.stove = { "kitchen", "livingroom", "dining" }
Places.TEST.stove = Cook.isStove
Places.WORD.oven, Places.WORD.stove = "stove", "stove"

function Cook.hope(rec, nowMin, x, y)
    if not Cook.ON then return false end
    if x ~= nil and Places.known(rec, "stove", nowMin, x, y) ~= nil then return true end
    return getWorld():isHydroPowerOn() == true or Fire.can(Fire.means(rec))
end

function Cook.score(rec, st, nowMin, x, y)
    if not Cook.ON or st == nil or st.asleep then return 0 end
    local hungry = Needs.level(rec, "hunger")
    if rec.pot ~= nil and rec.pot.no == nil then return math.max(40, (Goals.SCORES.eat[hungry] or 0) + Cook.OVER) end
    if rec.gNo ~= nil and rec.gNo.cook ~= nil and nowMin < rec.gNo.cook then return 0 end
    if #Cook.toCook(rec) == 0 then return 0 end
    if Places.marksHook ~= nil then HN.tryOnce("cook.marks", Places.marksHook, rec, nowMin) end
    if not Cook.hope(rec, nowMin, x, y) then return 0 end
    local water = Cook.waterScore ~= nil and #Cook.pots2boil(rec) > 0 and Cook.waterScore(rec, st, nowMin, x, y) or 0
    if #Cook.raws(rec) == 0 then return water end
    if hungry == 0 then return math.max(water, Cook.IDLE) end
    if Pack.food(rec) ~= nil then return math.max(water, Cook.IDLE) end
    return math.max(water, Goals.SCORES.eat[hungry] + Cook.OVER + Goals.KNOWN)
end

local function off(p)
    if not p.on or not instanceof(p.obj, "IsoStove") or not p.obj:Activated() then return end
    if Cook.others(p.obj, { id = p.id }) then
        for id, r in pairs(Store.records()) do if id ~= p.id and Cook.holds(r.pot, p.obj) then r.pot.on = true end end
        return
    end
    p.obj:Toggle()
    p.obj:PlayToggleSound()
end
local function takeOff(rec, st, p, all, got)
    local c = p.c
    for i = #p.items, 1, -1 do
        if not c:contains(p.items[i]) then
            table.remove(p.items, i)
            local list = c:getItems()
            for j = list:size() - 1, 0, -1 do
                local x = list:get(j)
                if not p.was[x] and instanceof(x, "Food") and x:isCooked() then p.was[x] = true p.items[#p.items + 1] = x break end
            end
        end
    end
    for i = #p.items, 1, -1 do
        local item = p.items[i]
        if Cook.isBurnt(item) or Cook.isDone(item) or all then
            table.remove(p.items, i)
            c:DoRemoveItem(item)
            c:setDrawDirty(true)
            if Cook.isBurnt(item) then
                got.burnt = (got.burnt or 0) + 1
            else
                local e = Carry.read(item)
                Carry.put(rec, e)
                if e.ck then
                    got[#got + 1] = tostring(e.d)
                    Skills.gain(rec, "Cooking", Cook.XP, "cooking")
                elseif e.bo and e.fp ~= nil then
                    got.water = true
                    if Cook.boiled ~= nil then HN.tryOnce("cook.boiled", Cook.boiled, rec, e) end
                end
            end
        end
    end
    return #p.items == 0
end

local function putOn(rec, st, g, obj)
    local c = obj:getContainer()
    local p = { obj = obj, c = c, items = {}, was = {}, id = rec.id, got = {} }
    local inside = c:getItems()
    for i = 0, inside:size() - 1 do p.was[inside:get(i)] = true end
    if instanceof(obj, "IsoStove") then
        if not obj:Activated() then
            obj:Toggle()
            obj:PlayToggleSound()
            p.on = true
        end
    elseif not Fire.start(rec, obj) then
        return nil
    end
    for _, r in ipairs(Cook.toCook(rec)) do
        if #p.items >= Cook.AT_ONCE then break end
        local item = c:getCapacity() - c:getCapacityWeight() >= Carry.weight(r.e) and Carry.make(r.e) or nil
        if item ~= nil and c:isItemAllowed(item) and Carry.drop(rec, r.e) then
            item:getModData().HNCook = rec.id
            c:AddItem(item)
            c:setDrawDirty(true)
            p.items[#p.items + 1], p.was[item] = item, true
        end
    end
    if #p.items == 0 then off(p) return nil end
    return p
end

function Cook.again(rec, obj)
    if not Cook.holds(rec.pot, obj) then return nil end
    local p = { obj = obj, c = obj:getContainer(), items = {}, was = {}, id = rec.id, got = {}, on = rec.pot.on == true, pot = rec.pot }
    local list = p.c:getItems()
    for i = 0, list:size() - 1 do
        local x = list:get(i)
        p.was[x] = true
        if Cook.whose(x) == rec.id then p.items[#p.items + 1] = x end
    end
    return p
end
local function gone(rec, pot)
    Cook.pots[Cook.key(pot)] = nil
    Store.houses("pots")[Cook.key(pot)] = nil
    if rec ~= nil and rec.pot == pot then rec.pot = nil end
end

Goals.add({
    name = "cook", close = true, kind = "stove", word = "stove", forWord = "somewhere to cook", restMin = 60,
    why = function(rec) local r = Cook.raws(rec)[1] return r ~= nil and "raw " .. tostring(r.e.d) or #Cook.pots2boil(rec) > 0 and "water that is not clean" or "something on the stove" end,
    found = function(word) return "a " .. word end,
    score = Cook.score,
    reach = function(rec) return (Needs.level(rec, "hunger") > 0 or Needs.level(rec, "thirst") > 0 and #Cook.pots2boil(rec) > 0) and Places.LOOK_R or 0 end,
    prepare = function(body, rec, st, g, obj)
        if g.pot ~= nil and g.pot.obj ~= obj then g.pot = nil end
        if g.pot == nil then
            g.pot = Cook.again(rec, obj)
            g.potAt = g.pot ~= nil and rec.pot.at or nil
        end
        if g.pot == nil and (#Cook.toCook(rec) == 0 or not Cook.isStove(obj, rec)) then return nil end
        g.useFor = Cook.PUT_MS
        return false
    end,
    show = function(rec, obj) return Meal.loot(obj:getContainer()) end,
    use = function(body, rec, st, g, obj, nowMin)
        local p = g.pot
        if p == nil then
            p = putOn(rec, st, g, obj)
            if p == nil then return nil end
            local pl = g.place
            Goals.stopUse(g)
            g.pot, g.potAt = p, nowMin
            rec.pot = { k = "stove", x = pl.x, y = pl.y, z = pl.z, sx = pl.sx, sy = pl.sy, b = pl.b, at = nowMin, on = p.on == true or nil }
            p.pot = rec.pot
            Cook.pots[Cook.key(rec.pot)] = { pot = rec.pot, id = rec.id }
            HN.log(name(rec) .. " puts " .. #p.items .. " thing(s) on the " .. Places.word(obj, "stove") .. " to cook")
        end
        g.useFor = Cook.LOOK_MIN * Goals.minuteMs()
        local late = nowMin - (g.potAt or nowMin) >= Cook.LONGEST
        if not instanceof(obj, "IsoStove") and Fire.left(obj) < Fire.LOW then Fire.add(rec, obj, Fire.means(rec).fuel) end
        local cold = instanceof(obj, "IsoStove") and not obj:Activated() or not instanceof(obj, "IsoStove") and not Fire.lit(obj)
        if not takeOff(rec, st, p, late or cold, p.got) then return false end
        p.on = p.pot.on == true
        off(p)
        gone(rec, p.pot)
        g.pot = nil
        rec.gNo = rec.gNo or {}
        if #p.got == 0 and not p.got.water then rec.gNo.cook = nowMin + 60 end
        if p.got.water and #p.got == 0 then return name(rec) .. " has boiled the water" end
        return name(rec) .. (#p.got > 0 and " has cooked " .. table.concat(p.got, ", ") or p.got.burnt and " lets the food burn" or " gives up on cooking here")
    end,
})

local function left(pot, id, rec, now)
    local st = rec ~= nil and HN.RT.bodies[id] ~= nil and HN.RT.walkState(id) or nil
    if st ~= nil and st.goal ~= nil and st.goal.name == "cook" and st.goal.useAt ~= nil then return end
    local obj, loaded = Cook.at(pot)
    if not loaded then return end
    if obj == nil then return gone(rec, pot) end
    local n, done = 0, true
    local list = obj:getContainer():getItems()
    for i = 0, list:size() - 1 do
        local x = list:get(i)
        if Cook.whose(x) == id then
            n = n + 1
            if not Cook.isDone(x) and not Cook.isBurnt(x) then done = false end
        end
    end
    if done and pot.done == nil then pot.done = now elseif not done then pot.done = nil end
    if pot.done ~= nil and now - pot.done >= Cook.SAFE_MIN and pot.on then
        off({ obj = obj, on = true, id = id, pot = pot })
        pot.on = nil
    end
    if now - pot.at > Cook.LONGEST or n == 0 or (pot.done ~= nil and now - pot.done >= Cook.LEFT_MIN) then
        off({ obj = obj, on = pot.on == true, id = id, pot = pot })
        gone(rec, pot)
    end
end
function Cook.watch()
    local now, all = Places.now(), {}
    for id, r in pairs(Store.records()) do if r.pot ~= nil then all[#all + 1] = { r.pot, id, r } end end
    local kept = Store.houses("pots")
    for k, p in pairs(kept) do if Cook.pots[k] == nil then Cook.pots[k] = p end end
    for k, p in pairs(Cook.pots) do
        local r = Store.get(p.id)
        if r == nil or r.pot ~= p.pot then
            all[#all + 1] = { p.pot, p.id, r }
            kept[k] = p
        end
    end
    for i = 1, #all do HN.tryOnce("cook.left", left, all[i][1], all[i][2], all[i][3], now) end
end
local minute = Weather.minute
local watched = nil
Weather.minute = function()
    minute()
    if not Cook.ON then return end
    local m = Places.now()
    if m ~= watched then watched = m HN.tryOnce("cook.watch", Cook.watch) end
end

local known = Places.known
Places.known = function(rec, k, now, x, y)
    if k == "stove" and rec.pot ~= nil and rec.pot.no == nil then return rec.pot end
    return known(rec, k, now, x, y)
end
local forget = Places.forget
Places.forget = function(rec, p)
    if p ~= nil and p == rec.pot then gone(rec, p) return end
    return forget(rec, p)
end

function Cook.worth(rec, e, now, haul)
    local food = Pack.stock(rec, now)
    for _, r in ipairs(Cook.raws(rec)) do food = food - (r.e.h or 0) * Cook.MORE end
    local d = Pack.daysLeft(e, now)
    local f = -(e.h or 0) * Cook.MORE
    if d ~= nil and d < 0.1 then f = 0 end
    return f * Pack.FOOD * math.exp(-food / (Pack.FOOD_DAY * (haul or 1))) * Pack.care(rec), Pack.cost(rec, e.w or 0)
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Cook.ON or not instanceof(item, "Food") or not Cook.isRaw(item) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    if not Cook.hope(rec, Places.now(), rec.x, rec.y) then return false end
    local v, c = Cook.worth(rec, Carry.read(item), Needs.now(), st ~= nil and st.haul or nil)
    return v > c
end
local function cooker(obj)
    return instanceof(obj, "IsoStove") or instanceof(obj, "IsoFireplace") or instanceof(obj, "IsoBarbecue") or Fire.camp(obj) ~= nil
end
function Cook.dinner(rec, obj, item)
    local stove = instanceof(obj, "IsoStove")
    if not cooker(obj) then return false end
    local who = Cook.whose(item)
    if rec ~= nil and who == rec.id then return false end
    if not instanceof(item, "Food") then
        local r = who ~= nil and Store.get(who) or nil
        return Cook.dirty(item) or r ~= nil and r.pot ~= nil
    end
    if Cook.isRaw(item) then return true end
    if stove and obj:Activated() or not stove and Fire.lit(obj) then return true end
    local r = who ~= nil and Store.get(who) or nil
    return r ~= nil and r.pot ~= nil
end
local looksIn = nil
local lookIn = Stock.lookIn
Stock.lookIn = function(rec, st, obj, first)
    looksIn = obj
    local out = lookIn(rec, st, obj, first)
    looksIn = nil
    return out
end
local function others(rec, obj, list)
    if list == nil then return nil end
    local out = {}
    for i = 1, #list do if list[i].c == nil or not Cook.dinner(rec, obj, list[i].item) then out[#out + 1] = list[i] end end
    return out
end
local foodIn = Places.foodIn
Places.foodIn = function(obj, first, rec, bad)
    if rec == nil or not cooker(obj) then return foodIn(obj, first, rec, bad) end
    local out = others(rec, obj, foodIn(obj, false, rec, bad))
    if out == nil or #out == 0 then return nil end
    return first and { out[1] } or out
end
local packLook = Pack.lookIn
Pack.lookIn = function(obj) if cooker(obj) then return others(nil, obj, packLook(obj)) end return packLook(obj) end

local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    if looksIn ~= nil and Cook.dinner(rec, looksIn, item) then return nil end
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.rw ~= nil then
        local w, c = Cook.worth(rec, e, Needs.now(), st ~= nil and st.haul or nil)
        return e, w - c
    end
    return e, v
end

function Cook.rawIn(obj, rec)
    if rec == nil or instanceof(obj, "IsoWorldInventoryObject") or not Cook.hope(rec, Places.now(), rec.x, rec.y) then return nil end
    if instanceof(obj, "IsoStove") then return nil end
    local cs, best = Places.containers(obj), nil
    for i = 1, cs ~= nil and #cs or 0 do
        Places.explore(cs[i])
        local items = cs[i]:getItemsFromCategory("Food")
        for j = 0, math.min(items:size(), Places.FOOD_LOOK) - 1 do
            local it = items:get(j)
            if it ~= nil and Cook.isRaw(it) and (best == nil or it:getHungChange() < best.item:getHungChange()) then best = { item = it, c = cs[i] } end
        end
    end
    return best
end

local G = Goals.byName.eat
local testFood = Places.TEST.food
Places.TEST.food = function(obj, rec) return testFood(obj, rec) or (Cook.ON and Cook.rawIn(obj, rec) ~= nil) end
local rank, words, cant, prepare, show, use = G.rank, G.badWords, G.cantWait, G.prepare, G.show, G.use
local sawRaw = false
G.rank = function(obj, rec)
    local q = rank(obj, rec)
    sawRaw = q < Places.REAL_BED and Cook.ON and Cook.rawIn(obj, rec) ~= nil
    return sawRaw and 2 or q
end
G.badWords = function(word) return sawRaw and Cook.WHAT or words(word) end
G.cantWait = function(rec)
    local g = HN.RT.walkState(rec.id).goal
    if g ~= nil and g.fallback ~= nil and g.fallback.what == Cook.WHAT then return true end
    return cant(rec)
end
G.prepare = function(body, rec, st, g, obj)
    g.raw = nil
    if Places.foodIn(obj, true, rec) == nil and Cook.ON then
        g.raw = Cook.rawIn(obj, rec)
        if g.raw ~= nil then
            g.useFor = Pack.takeMs(rec, g.raw.item:getActualWeight())
            return false
        end
    end
    return prepare(body, rec, st, g, obj)
end
G.show = function(rec, obj, g)
    if g.raw ~= nil then return Meal.loot(g.raw.c) end
    return show(rec, obj, g)
end
G.use = function(body, rec, st, g, obj, nowMin)
    local r = g.raw
    if r == nil then return use(body, rec, st, g, obj, nowMin) end
    g.raw, g.useFor = nil, nil
    if not r.c:contains(r.item) then return nil end
    local e = Carry.read(r.item)
    if not Carry.fits(rec, e) then return nil end
    r.c:DoRemoveItem(r.item)
    r.c:setDrawDirty(true)
    HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
    Carry.put(rec, e)
    if g.place ~= nil then Places.forget(rec, g.place) end
    if rec.gNo ~= nil then rec.gNo.cook = nil end
    if Goals.tookHook ~= nil and g.place ~= nil then HN.tryOnce("goals.tookHook", Goals.tookHook, rec, g.place.b, tostring(e.d)) end
    return name(rec) .. " takes " .. tostring(e.d) .. " to cook"
end

local paperEat = Paper.eat
Paper.eat = function(rec, now)
    if Cook.ON and Paper.atHome(rec) and getWorld():isHydroPowerOn() == true then
        for _, r in ipairs(Cook.raws(rec)) do r.e.rw, r.e.dg, r.e.ck, r.e.ok = nil, nil, true, true Carry.touch(rec) end
    end
    return paperEat(rec, now)
end

return Cook
