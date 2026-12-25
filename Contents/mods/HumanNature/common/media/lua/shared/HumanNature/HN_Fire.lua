-- HN_Fire.lua (weather-food-plan.md W3): lighting a fire, and sitting by it.
--
-- Under a roof is not always warm. When the power is off and it freezes, a house is hardly
-- better than the garden. Somebody Chilly or Wet with something to light and something to
-- burn makes a fire: in a fireplace or a wood stove, in a barbecue, or out in the
-- open, with no house near, a campfire.
--
--  * What burns, what catches and for how long is the game's own list (ISCampingMenu: isValidFuel,
--    isValidTinder, getFuelDurationForItem in minutes), so books, newspapers, planks and branches,
--    and whatever a mod adds. Something to light it with: a lighter, matches, or anything
--    the game tags for it. One use of it each time.
--  * Lighting takes 100 ticks (ISBBQLightFromLiterature); tinder first, then the fuel. They
--    keep the fire going while they sit there and have something to burn.
--  * The warmth is the game's: a lit fire warms the air round it by its own sum, HN_Weather asks
--    the game how warm it is where they stand. Nothing here makes anybody warm by itself.
--  * A campfire (ours: the game wants stones or a kit first): wood for an hour at least, outside, on a free
--    square beside them. The game burns it down, puts it out, and lets zombies notice it, as yours.
--  * In the cold season a light and something to burn are among the things to be short of (HN_Stock).
--    A light is worth having at any time.
--  * Never a fire with zombies known of near.
--
-- Where it lives: on the things they carry (HN_Carry's entry): lt = true (it lights a fire), fu =
-- minutes it burns, ti = true (it catches). A hearth they have seen is a known place like a tap
-- (rec.places, kind "hearth").
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes): a pass over
-- what they carry. Looking for a hearth: as for a bed, only while they do. By the fire: once in
-- 10 seconds of game time, four game calls. What a thing is good for: when it is read.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Pack = require "HumanNature/HN_Pack"
local Weather = require "HumanNature/HN_Weather"

local Fire = {}
HN.Fire = Fire

Fire.ON = true
Fire.MS = 100 / 48 * 1000
Fire.LOW = 15             -- minutes left in it: something more goes on
Fire.CAMP = 60            -- a campfire wants this many minutes of wood
Fire.OVER = 17            -- by a fire is this much better than only under a roof (over Goals.KEEP: they get up for it)
Fire.COLD = 10            -- degrees outside under which fuel is worth carrying
Fire.WANT = 90            -- minutes of it that are plenty
Fire.STAY_H = 8           -- game hours at one fire, at most
Fire.LIGHT = 6            -- worth of a first lighter, against its weight (HN_Pack's scale)
Stock.PULL.fire, Stock.WORDS.fire, Stock.ENOUGH.fire = 0.45, "something to make a fire with", 1
Stock.KINDS[#Stock.KINDS + 1] = "fire"

local function name(rec) return Store.fullName(rec) end

---------------------------------------------------------------------------
-- What they have for it
---------------------------------------------------------------------------

-- Reading a thing (on top of what the others ask of it).
local readHook = Carry.readHook
Carry.readHook = function(item, e)
    if ISCampingMenu ~= nil then
        local t = item:getType()
        if (item:hasTag(ItemTag.START_FIRE) or t == "Lighter" or t == "Matches") and item:getCurrentUses() > 0 then
            e.lt = true
            if e.u == nil then e.u = item:getCurrentUses() end
        elseif ISCampingMenu.isValidFuel(item) or ISCampingMenu.isValidTinder(item) then
            e.fu = math.floor(ISCampingMenu.getFuelDurationForItem(item))
            if ISCampingMenu.isValidTinder(item) then e.ti = true end
            if campingFuelType ~= nil and (campingFuelType[t] or 0) > 0 then e.wood = true end
            if e.fu < 1 then e.fu, e.ti = nil, nil end
        end
    end
    return readHook(item, e)
end

-- Would they burn this? Not a weapon, nor what they put on, eat or bind wounds with.
-- (Planks and branches count as weapons too: what is on the game's own list of firewood is wood.)
function Fire.spare(e) return e.fu ~= nil and (e.wd == nil or e.wood == true) and not e.g and not e.gm and e.bp == nil and not e.ok and e.cap == nil and e.bt == nil end

-- { light = entry, tinder = entry, fuel = entry (the biggest), min = minutes in all }
function Fire.means(rec)
    local m = { min = 0 }
    local arm = Carry.best(rec, function(e) return e.g and 1000 or e.wd end) -- (a plank may be all they have to fight with)
    Carry.best(rec, function(e)
        if e.lt and (e.u == nil or e.u > 0) and (m.light == nil or (e.u or 1) < (m.light.u or 1)) then m.light = e end
        if Fire.spare(e) and e ~= arm then
            m.min = m.min + e.fu
            if e.ti and (m.tinder == nil or e.fu < m.tinder.fu) then m.tinder = e end
            if m.fuel == nil or e.fu > m.fuel.fu then m.fuel = e end
        end
        return nil
    end)
    return m
end
function Fire.can(m) return m.light ~= nil and m.tinder ~= nil end

---------------------------------------------------------------------------
-- The thing it burns in
---------------------------------------------------------------------------

-- A fireplace, a wood stove, a barbecue with no gas; a campfire: all asked the same way.
function Fire.camp(obj)
    if SCampfireSystem == nil or SCampfireSystem.instance == nil or obj:getName() ~= "Campfire" then return nil end
    return SCampfireSystem.instance:getLuaObjectAt(math.floor(obj:getX()), math.floor(obj:getY()), math.floor(obj:getZ()))
end
function Fire.isHearth(obj)
    if instanceof(obj, "IsoFireplace") then return true end
    if instanceof(obj, "IsoBarbecue") then return not obj:isPropaneBBQ() end
    return obj:getName() == "Campfire" and Fire.camp(obj) ~= nil
end
function Fire.lit(obj)
    local c = Fire.camp(obj)
    if c ~= nil then return c.isLit == true end
    return obj:isLit()
end
function Fire.left(obj)
    local c = Fire.camp(obj)
    if c ~= nil then return c.fuelAmt or 0 end
    return obj:getFuelAmount()
end
function Fire.feed(obj, min)
    local c = Fire.camp(obj)
    if c ~= nil then c:addFuel(min) else obj:addFuel(min) end
end
function Fire.light(obj)
    local c = Fire.camp(obj)
    if c ~= nil then c:lightFire() elseif obj:hasFuel() then obj:turnOn() end
    return Fire.lit(obj)
end
Places.ROOMS.hearth = { "livingroom", "dining", "kitchen", "bedroom" }
Places.TEST.hearth = Fire.isHearth
Places.WORD.fireplace = "fireplace"

-- One use of the lighter gone; an empty one is thrown away.
local function strike(rec, e)
    if e.u ~= nil then e.u = e.u - 1 end
    if e.u ~= nil and e.u <= 0 then Carry.drop(rec, e) else Carry.touch(rec) end
end
Fire.strike = strike -- (HN_Pyre)
-- Something more on it. Returns its name.
function Fire.add(rec, obj, e)
    if e == nil or not Carry.drop(rec, e) then return nil end
    Fire.feed(obj, e.fu)
    return tostring(e.d)
end

-- Make it burn with what they carry: true when it does.
function Fire.start(rec, obj)
    if Fire.lit(obj) then return true end
    local m = Fire.means(rec)
    if not Fire.can(m) then return false end
    local with = Fire.add(rec, obj, m.tinder)
    strike(rec, m.light)
    if not Fire.light(obj) then return false end
    local more = nil
    if Fire.left(obj) < Fire.LOW * 2 then more = Fire.add(rec, obj, Fire.means(rec).fuel) end
    HN.log(name(rec) .. " lights a fire with the " .. with .. (more ~= nil and " and puts the " .. more .. " on it" or ""))
    return true
end

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

function Fire.warm(rec) return rec.wx == nil or (rec.wx.c > Weather.COLD[1] + 0.2 and rec.wx.w < 5 and rec.wx.cw < 20) end
-- How much they want to sit by a fire: as much as a roof and a bit, when it is the cold.
function Fire.want(rec, st)
    if st == nil or st.wx == nil then return 0 end
    local cold, wet = Weather.coldLevel(rec), Weather.wetLevel(rec)
    local s = math.max(Weather.SCORE.cold[cold] or 0, st.wx.air < Fire.COLD and Weather.SCORE.wet[wet] or 0)
    return s > 0 and s + Fire.OVER or 0
end
function Fire.score(rec, st, nowMin, x, y)
    if not Fire.ON or not Weather.ON or st == nil or st.asleep then return 0 end
    local s = Fire.want(rec, st)
    local g = st.goal
    if g ~= nil and g.name == "fire" and g.stage == "use" and g.till ~= nil and not Fire.warm(rec) then return math.max(s, Weather.SCORE.cold[1] + Fire.OVER) end -- (by it: until they are warm through)
    if s <= 0 then return 0 end
    if not st.wx.roof and Weather.score(rec, st, nowMin, x, y) > 0 then return 0 end -- (indoors first: that is where the hearths are)
    if rec.gNo ~= nil and rec.gNo.fire ~= nil and nowMin < rec.gNo.fire then return 0 end
    if not Fire.can(Fire.means(rec)) then return 0 end
    return s - Grey.line(rec, st, "fire", 2, HN.now())
end

Goals.add({
    name = "fire", close = true, kind = "hearth", word = "fireplace", forWord = "somewhere to make a fire", restMin = 60, safeR = Goals.SAFE_R,
    why = function() return "cold" end,
    found = function(word) return "a " .. word end,
    score = Fire.score,
    reach = function(rec, st) return st.wx ~= nil and st.wx.roof and 0 or 12 end, -- (not out into the frost to look for one)
    prepare = function(body, rec, st, g, obj)
        if Fire.lit(obj) then g.useFor = Weather.LOOK_MS return false end
        if not Fire.can(Fire.means(rec)) then return nil end
        g.useFor = Fire.MS
        return "BBQRegularLight"
    end,
    show = function(rec, obj)
        if Fire.lit(obj) then return nil end
        return { move = "lootlow", keep = true }
    end,
    use = function(body, rec, st, g, obj, nowMin)
        if not Fire.lit(obj) then
            if not Fire.start(rec, obj) then return nil end
            Goals.stopUse(g) -- (the move and the sound of lighting it are over)
        end
        g.useFor = Weather.LOOK_MS
        g.till = g.till or nowMin + Fire.STAY_H * 60
        if Fire.left(obj) < Fire.LOW then
            local what = Fire.add(rec, obj, Fire.means(rec).fuel)
            if what ~= nil then HN.log(name(rec) .. " puts the " .. what .. " on the fire") end
        end
        if nowMin >= g.till or Fire.warm(rec) then
            return name(rec) .. " has warmed up by the fire"
        end
        return false
    end,
})

---------------------------------------------------------------------------
-- Out in the open: a campfire
---------------------------------------------------------------------------

-- A free square beside them, under the sky, with nothing on it.
function Fire.spot(body)
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
        local sq = getCell():getGridSquare(x + d[1], y + d[2], z)
        if sq ~= nil and sq:isOutside() and HN.Body.isStandable(sq) and sq:getObjects():size() <= 1 and not sq:isBlockedTo(body:getCurrentSquare()) then return sq end
    end
    return nil
end
Goals.add({
    name = "camp", kind = "hearth", word = "campfire", restMin = 60, keep = 0,
    score = function(rec, st, nowMin, x, y)
        if not Fire.ON or not Weather.ON or SCampfireSystem == nil or st == nil or st.asleep or st.wx == nil or st.wx.roof or (st.wx.rain or 0) > 0 then return 0 end
        if rec.gNo == nil or rec.gNo.shelter == nil or nowMin >= rec.gNo.shelter or (rec.gNo.camp ~= nil and nowMin < rec.gNo.camp) then return 0 end -- (only once there is no house to be found)
        local m = Fire.means(rec)
        if not Fire.can(m) or m.min < Fire.CAMP then return 0 end
        return Fire.want(rec, st)
    end,
    setOut = function() return "looks for a spot for a fire" end,
    own = function(body, rec, st, g, now)
        rec.gNo.camp = Places.now() + 60
        if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.SAFE_R) then return name(rec) .. " makes no fire: a zombie is about" end
        local sq = Fire.spot(body)
        local c = sq ~= nil and SCampfireSystem.instance:addCampfire(sq) or nil
        if c == nil then return name(rec) .. " finds no spot for a fire" end
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        Places.remember(rec, "hearth", x, y, z, math.floor(body:getX()), math.floor(body:getY()), nil, Places.now())
        if rec.gNo.fire ~= nil then rec.gNo.fire = nil end
        return name(rec) .. " lays a campfire at " .. x .. "," .. y
    end,
})
-- The new campfire is a place they know: lighting it is the "fire" goal, which leaves the
-- looking for a roof alone while there is one beside them.
local shelter = Weather.score
Weather.score = function(rec, st, nowMin, x, y)
    local g = st ~= nil and st.goal or nil
    if Fire.ON and g ~= nil and g.name == "fire" and g.stage == "use" and Weather.want(rec, st) <= Fire.want(rec, st) then return 0 end
    return shelter(rec, st, nowMin, x, y)
end
Goals.byName.shelter.score = function(...) return Weather.score(...) end

local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "camp" and rec.party ~= nil and rec.party.lost == nil then return Weather.coldLevel(rec) >= 2 end
    if may ~= nil then return may(rec, st, goal) end
end

---------------------------------------------------------------------------
-- Looking for it
---------------------------------------------------------------------------

-- A light, always, one of them. Something to burn when it is cold, against its weight.
function Fire.wants(rec, st, e)
    local m = Fire.means(rec)
    if e.lt then return m.light == nil and Fire.LIGHT > Pack.cost(rec, e.w or 0) end
    if not Fire.spare(e) or Weather.outside() >= Fire.COLD or m.min >= Fire.WANT then return false end
    local v = Pack.care(rec) * (m.tinder == nil and e.ti and 3 or math.min(e.fu, 60) / 60 * 5 * math.exp(-m.min / 60))
    return v > Pack.cost(rec, e.w or 0)
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Fire.ON or ISCampingMenu == nil or instanceof(item, "Clothing") or instanceof(item, "Food") then return false end
    local t = item:getType()
    local light = item:hasTag(ItemTag.START_FIRE) or t == "Lighter" or t == "Matches"
    if not light and (Weather.outside() >= Fire.COLD or not (ISCampingMenu.isValidFuel(item) or ISCampingMenu.isValidTinder(item))) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    return Fire.wants(rec, st, Carry.read(item))
end
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and (e.lt or (Fire.spare(e) and v ~= nil and v <= 0)) then return e, e.lt and 60 or 1 end
    return e, v
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Fire.ON and Weather.ON and Weather.outside() < Fire.COLD then
        local m = Fire.means(rec)
        h.fire = (m.light ~= nil and 0.5 or 0) + math.min(1, m.min / Fire.WANT)
    end
    return h
end

return Fire
