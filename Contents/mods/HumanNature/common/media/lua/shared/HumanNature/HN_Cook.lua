-- HN_Cook.lua (weather-food-plan.md F1): cooking.
--
-- Raw meat, fish and eggs were nothing to a survivor until they starved. Now they are food for
-- anybody who can cook them, and they really do: the thing goes into a real stove or onto a real
-- fire, the game cooks it at its own pace, and it comes off again before it burns.
--
-- The game's rules (42.23: Food.update, getHungerChange, IsoStove, IsoFireplace):
--  * Food cooks in anything hotter than 1.6: an oven that is on and has power, a lit fireplace,
--    wood stove, barbecue or campfire. It takes its own minutes (an egg 4, a steak 20 and
--    more), and burns when it is left in much longer. Frozen food has to thaw first.
--  * Cooked, it fills a third more (x 1.3). Burnt, a third of what it did.
--  * Raw meat and eggs make ill (HN_Ill). Cooked they do not.
--  * 10 Cooking XP for each thing cooked.
--
-- What they do:
--  * Going through a house for food they take what is ready to eat first. When there is
--    only raw food and they can cook it, they take that. Stocking up, raw food is weighed
--    like any other (HN_Pack), if there is a way to cook it.
--  * With raw food on them they look for a stove, the kitchen first, or a fire (HN_Fire).
--    They put it on, stay by it and look at it every two game minutes. Hungry they do it at
--    once; not hungry, when there is nothing better to do, before it goes off.
--  * A fright takes them away from it: they come back for it when it is over. If they never do, the
--    oven is switched off half a game hour after the food was done (ours: no house should burn
--    down because somebody we drive did not come back).
--  * Starving, with raw food and no way to cook it, they eat it as it is (HN_Ill says when).
--  * Far away: at home, while the power is on, what is raw is cooked before it is eaten.
--
-- Where it lives: on the thing they carry (HN_Carry's entry): rw = minutes it wants to cook, dg = true
-- (bad for you raw), ck = true (cooked). rec.pot = { x, y, z, sx, sy, b, at, on } something of theirs is on
-- the stove there (on: they switched it on). What is theirs in it carries their id (its ModData), so it is
-- found again after a save, or when you come back. Cook.pots: the same by place, for this session, so that
-- the oven of somebody who died goes off too. Whoever finds food of somebody else's in an oven leaves
-- the oven as it is: on if it is on, off if it is off.
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes): a pass over
-- what they carry. Looking for a stove: as for a bed, only while they do. At the stove: once in
-- two game minutes, about 4 game calls for each thing on it. Stoves somebody was called away from: once a
-- game minute one compare for each survivor, and a look at the stove only where there is one.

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
Cook.MORE = 1.3          -- cooked food fills this much more
Cook.XP = 10
Cook.LOOK_MIN = 2        -- a look at it every so many game minutes
Cook.PUT_MS = 1500
Cook.LONGEST = 120       -- game minutes at the stove, at most
Cook.SAFE_MIN = 3        -- game minutes after it is done that an oven stays on with nobody at it
Cook.LEFT_MIN = 30       -- done and nobody came: the oven goes off after this
Cook.AT_ONCE = 4         -- things on it at a time
Cook.IDLE = 17           -- cooking with no hunger: before stocking up, after everything else
Cook.OVER = 6            -- hungry: this much over eating (what is ready to eat is eaten first: HN_Pack has it on them)
Cook.WHAT = "raw food to cook"
Cook.pots = {}           -- "x,y,z" -> { pot = rec.pot, id }

local function name(rec) return Store.fullName(rec) end

---------------------------------------------------------------------------
-- What is raw, what is cooked
---------------------------------------------------------------------------

-- Raw food worth cooking: it would fill them, and is not frozen, rotten, burnt or no food at all.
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
    if e.rw ~= nil then -- raw: only for somebody who would sooner be ill (HN_Ill)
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

-- The raw things they carry that have not gone off, the first to go off first.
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

---------------------------------------------------------------------------
-- What it cooks on
---------------------------------------------------------------------------

function Cook.container(obj) return obj:getContainer() end
function Cook.key(p) return p.x .. "," .. p.y .. "," .. p.z end
function Cook.holds(pot, obj)
    return pot ~= nil and math.floor(obj:getX()) == pot.x and math.floor(obj:getY()) == pot.y and math.floor(obj:getZ()) == pot.z and obj:getContainer() ~= nil
        and (instanceof(obj, "IsoStove") or Fire.isHearth(obj))
end
-- The stove at a place, nil when it is gone or not loaded. Second answer: is the ground loaded?
function Cook.at(pot)
    local sq = getCell():getGridSquare(pot.x, pot.y, pot.z)
    if sq == nil then return nil, false end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do if Cook.holds(pot, objs:get(i)) then return objs:get(i), true end end
    return nil, true
end
-- Whose is this thing on the stove? A survivor's id, or nil.
function Cook.whose(item) return item:hasModData() and item:getModData().HNCook or nil end
-- Is there food in it that is not theirs and could still cook or burn?
function Cook.others(obj, rec)
    local c = obj:getContainer()
    local list = c ~= nil and c:getItems() or nil
    for i = 0, (list ~= nil and list:size() or 0) - 1 do
        local x = list:get(i)
        if instanceof(x, "Food") and x:isIsCookable() and not x:isBurnt() and (rec == nil or Cook.whose(x) ~= rec.id) then return true end
    end
    return false
end
-- An oven that works, or a fire that burns or that they could light.
function Cook.isStove(obj, rec)
    if rec ~= nil and Cook.holds(rec.pot, obj) then return true end -- (theirs is on it: whatever has become of the power or the fire)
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

-- Is there any hope of cooking? The power is on, a stove they know, or the makings of a fire.
function Cook.hope(rec, nowMin, x, y)
    if not Cook.ON then return false end
    if x ~= nil and Places.known(rec, "stove", nowMin, x, y) ~= nil then return true end
    return getWorld():isHydroPowerOn() == true or Fire.can(Fire.means(rec))
end

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

function Cook.score(rec, st, nowMin, x, y)
    if not Cook.ON or st == nil or st.asleep then return 0 end
    local hungry = Needs.level(rec, "hunger")
    if rec.pot ~= nil and rec.pot.no == nil then return math.max(40, (Goals.SCORES.eat[hungry] or 0) + Cook.OVER) end -- (theirs is on the stove)
    if rec.gNo ~= nil and rec.gNo.cook ~= nil and nowMin < rec.gNo.cook then return 0 end
    if #Cook.raws(rec) == 0 or not Cook.hope(rec, nowMin, x, y) then return 0 end
    if hungry == 0 then return Cook.IDLE end
    if Pack.food(rec) ~= nil then return Cook.IDLE end -- (something ready to eat on them: that first)
    return Goals.SCORES.eat[hungry] + Cook.OVER + Goals.KNOWN
end

-- The oven goes off, if they were the one to switch it on. With somebody else's food in it, it stays
-- on: it is theirs to switch off now.
local function off(p)
    if not p.on or not instanceof(p.obj, "IsoStove") or not p.obj:Activated() then return end
    if Cook.others(p.obj, { id = p.id }) then
        for id, r in pairs(Store.records()) do if id ~= p.id and Cook.holds(r.pot, p.obj) then r.pot.on = true end end
        return
    end
    p.obj:Toggle()
    p.obj:PlayToggleSound()
end
-- Everything that is done comes off; true when nothing of theirs is left on it. all: raw or not.
local function takeOff(rec, st, p, all, got)
    local c = p.c
    -- some things turn into another when they are done, dough into bread: that is theirs then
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
        if item:isBurnt() or item:isCooked() or all then
            table.remove(p.items, i)
            c:DoRemoveItem(item)
            c:setDrawDirty(true)
            if item:isBurnt() then
                got.burnt = (got.burnt or 0) + 1
            else
                local e = Carry.read(item)
                Carry.put(rec, e)
                if e.ck then
                    got[#got + 1] = tostring(e.d)
                    Skills.gain(rec, "Cooking", Cook.XP, "cooking")
                end
            end
        end
    end
    return #p.items == 0
end

-- What they have goes on.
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
    for _, r in ipairs(Cook.raws(rec)) do
        if #p.items >= Cook.AT_ONCE then break end
        local item = c:getCapacity() - c:getCapacityWeight() >= (r.e.w or 0) and Carry.make(r.e) or nil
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

-- Their pot again, from what is saved: nil when there is nothing of theirs any more.
function Cook.again(rec, obj)
    if not Cook.holds(rec.pot, obj) then return nil end
    local p = { obj = obj, c = obj:getContainer(), items = {}, was = {}, id = rec.id, got = {}, on = rec.pot.on == true, pot = rec.pot }
    local list = p.c:getItems()
    for i = 0, list:size() - 1 do
        local x = list:get(i)
        p.was[x] = true
        if instanceof(x, "Food") and Cook.whose(x) == rec.id then p.items[#p.items + 1] = x end
    end
    return p
end
local function gone(rec, pot)
    Cook.pots[Cook.key(pot)] = nil
    if rec ~= nil and rec.pot == pot then rec.pot = nil end
end

Goals.add({
    name = "cook", close = true, kind = "stove", word = "stove", forWord = "somewhere to cook", restMin = 60,
    why = function(rec) local r = Cook.raws(rec)[1] return r ~= nil and "raw " .. tostring(r.e.d) or "something on the stove" end,
    found = function(word) return "a " .. word end,
    score = Cook.score,
    reach = function(rec) return Needs.level(rec, "hunger") > 0 and Places.LOOK_R or 0 end, -- (not hungry: in this house or not at all)
    prepare = function(body, rec, st, g, obj)
        if g.pot ~= nil and g.pot.obj ~= obj then g.pot = nil end -- (another stove: the first is left, Cook.watch)
        if g.pot == nil then
            g.pot = Cook.again(rec, obj)
            g.potAt = g.pot ~= nil and rec.pot.at or nil
        end
        if g.pot == nil and (#Cook.raws(rec) == 0 or not Cook.isStove(obj, rec)) then return nil end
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
            Goals.stopUse(g) -- (the move of putting it on is over; before g.pot is set, or they would be leaving it)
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
        if #p.got == 0 then rec.gNo.cook = nowMin + 60 end
        return name(rec) .. (#p.got > 0 and " has cooked " .. table.concat(p.got, ", ") or p.got.burnt and " lets the food burn" or " gives up on cooking here")
    end,
})

-- (Called away, it stays on the stove, and rec.pot says where.) Once a game minute: half an hour after it
-- was done, or two hours after it went on, with nobody at it, the oven goes off. Also after a save, when
-- you come back to where it is, and when whoever it was is dead.
local function left(pot, id, rec, now)
    local st = rec ~= nil and HN.RT.bodies[id] ~= nil and HN.RT.walkState(id) or nil
    if st ~= nil and st.goal ~= nil and st.goal.name == "cook" and st.goal.useAt ~= nil then return end -- (they are at it)
    local obj, loaded = Cook.at(pot)
    if not loaded then return end
    if obj == nil then return gone(rec, pot) end
    local n, done = 0, true
    local list = obj:getContainer():getItems()
    for i = 0, list:size() - 1 do
        local x = list:get(i)
        if instanceof(x, "Food") and Cook.whose(x) == id then
            n = n + 1
            if not x:isCooked() and not x:isBurnt() then done = false end
        end
    end
    if done and pot.done == nil then pot.done = now elseif not done then pot.done = nil end
    if pot.done ~= nil and now - pot.done >= Cook.SAFE_MIN and pot.on then -- (done, and nobody at it: off before it burns, or worse. The food waits for them)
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
    for _, p in pairs(Cook.pots) do
        local r = Store.get(p.id)
        if r == nil or r.pot ~= p.pot then all[#all + 1] = { p.pot, p.id, r } end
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

-- Back to their own pot before anything else of the kind. (The place is the saved table itself, so
-- "could not get there" is remembered on it: then they leave it be, and Cook.watch sees to the oven.)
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

---------------------------------------------------------------------------
-- Getting it
---------------------------------------------------------------------------

-- What this raw thing is worth to them, as HN_Pack weighs food: worth and cost.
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
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.rw ~= nil then
        local w, c = Cook.worth(rec, e, Needs.now(), st ~= nil and st.haul or nil)
        return e, w - c
    end
    return e, v
end

-- Raw food in this thing that they could cook: { item, c }, the most filling.
function Cook.rawIn(obj, rec)
    if rec == nil or instanceof(obj, "IsoWorldInventoryObject") or not Cook.hope(rec, Places.now(), rec.x, rec.y) then return nil end
    if instanceof(obj, "IsoStove") then return nil end -- (somebody's dinner)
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

-- Hungry and going through a house: raw food is noted, and taken when there is nothing ready
-- to eat in it (HN_Goals: the way a chair is noted by somebody who wants a bed).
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

-- Far away, at home, with the power on: cooked before it is eaten.
local paperEat = Paper.eat
Paper.eat = function(rec, now)
    if Cook.ON and Paper.atHome(rec) and getWorld():isHydroPowerOn() == true then
        for _, r in ipairs(Cook.raws(rec)) do r.e.rw, r.e.dg, r.e.ck, r.e.ok = nil, nil, true, true Carry.touch(rec) end
    end
    return paperEat(rec, now)
end

return Cook
