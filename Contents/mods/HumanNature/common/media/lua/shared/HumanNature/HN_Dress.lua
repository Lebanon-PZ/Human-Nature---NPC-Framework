-- HN_Dress.lua (weather-food-plan.md W2): dressing for the weather.
--
-- Survivors came in the clothes the game gave them and never changed. Now, when it is colder
-- than their clothes are good for, warm things are among what they look for (HN_Stock), and
-- they put them on. Too warm, they take them off again.
--
--  * How warm they want to be (Dress.need): by the air outside, from the same sums as
--    HN_Weather. At 15 degrees a shirt and jeans will do; each degree under it asks for 0.12
--    more. A cautious person wants more on, a careless one less (Traits, 0.7 to 1.3).
--  * What a thing is worth to them (Dress.gain): what it adds to all they have on
--    (Weather.together), and no more than is missing. So a second pair of gloves is worth
--    nothing, and a coat a lot.
--  * Only what goes over other things: jackets, jumpers, hats, scarves, gloves. Nobody
--    undresses in a stranger's kitchen to put on long johns, and nobody walks about in a crash
--    helmet to keep warm.
--  * What can not be worn together is the game's own list (BodyLocations, isExclusive). A
--    thinner jacket comes off for a thicker one and is left on the floor.
--  * Putting it on takes a second (ISWearClothing: 50 ticks), standing still, with a player's move.
--  * Too hot (HN_Weather), what they put on comes off again and into their bag, or stays behind.
--
-- Where it lives: rec.wear = { entry, ... } what they put on over their first clothes, and
-- rec.bare = { type = true } what of those they took off. Shown the way the bag on their back is
-- (HN_Bag): as pictures in what the body is dressed in, in the game's own order. When they die the
-- game makes real things of them on the corpse, as of all their clothes. What they wear weighs 0.3 of
-- itself, as for a player.
--
-- Call rate: once a game second for a survivor with a body: two compares, unless what
-- they carry has changed or a minute has gone by; then one pass over what they carry. A garment is
-- read once a session for each kind. Dressing: about 6 calls for each thing worn, when it changes and
-- when a body is built.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Bag = require "HumanNature/HN_Bag"
local Meal = require "HumanNature/HN_Meal"
local Look = require "HumanNature/HN_Look"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Weather = require "HumanNature/HN_Weather"

local Dress = {}
HN.Dress = Dress

Dress.ON = true
Dress.FINE = 15            -- degrees at which a shirt and jeans will do ...
Dress.DEGREE = 0.12        -- ... and what each one less asks for
Dress.CARE = { 0.7, 1.3 }  -- x that, for the most careless and the most cautious
Dress.LEAST = 0.06         -- a thing that adds less than this is left where it is
Dress.TOO_MUCH = 0.5       -- this much warmer than the day asks for: something comes off
Dress.OVER = { "jacket", "sweater", "hat", "scarf", "hands" } -- (part of the game's name for the place on the body)
Dress.NOT = { "fullhat", "jacket_down" }
Dress.MS = 50 / 48 * 1000
Dress.COOL_MIN = 60        -- game minutes after being too hot before anything goes on again (unless they are cold)
Dress.THINK_MS = 60000     -- think again at least this often (game time)
Stock.PULL.warm, Stock.WORDS.warm, Stock.ENOUGH.warm = 0.7, "warm clothes", 0.5
Stock.KINDS[#Stock.KINDS + 1] = "warm"

local function name(rec) return Store.fullName(rec) end

-- Where on the body this kind of thing goes: { loc = the game's place, n = its name }, or false
-- when it is nothing to put on over the rest.
local spots = {}
function Dress.spot(t)
    local s = spots[t]
    if s ~= nil then return s end
    s = false
    if Weather.garment(t) then
        local loc = instanceItem(t):getBodyLocation()
        local n = string.lower(tostring(loc))
        local ok = false
        for i = 1, #Dress.OVER do if string.find(n, Dress.OVER[i], 1, true) ~= nil then ok = true end end
        for i = 1, #Dress.NOT do if string.find(n, Dress.NOT[i], 1, true) ~= nil then ok = false end end
        s = { loc = loc, n = n, over = ok }
    end
    spots[t] = s
    return s
end
local function group() return BodyLocations.getGroup("Human") end
-- Can these two not be worn together?
function Dress.clash(a, b)
    if not a or not b then return false end
    if a.n == b.n then return true end
    local g = group()
    return g:isExclusive(a.loc, b.loc) == true or g:isExclusive(b.loc, a.loc) == true
end

-- What they have on, by type: the pictures on their body (read when one is dressed).
function Dress.worn(rec)
    local body = HN.RT.bodies[rec.id]
    local st = body ~= nil and HN.RT.walkState(rec.id) or nil
    if st == nil then return nil end
    if st.wornOf ~= body or st.worn == nil then
        local list, iv = {}, body:getItemVisuals()
        for i = 0, (iv ~= nil and iv:size() or 0) - 1 do
            local v = iv:get(i)
            local t = v ~= nil and v:getItemType() or nil
            if t ~= nil and Weather.garment(t) then list[#list + 1] = t end
        end
        st.wornOf, st.worn = body, list
    end
    return st.worn
end

-- How warm a day like this asks them to be.
function Dress.need(rec)
    local air = Weather.outside()
    if air >= Dress.FINE then return 0 end -- (a warm day: a T-shirt and shorts will do)
    local c = Dress.CARE[1] + (Dress.CARE[2] - Dress.CARE[1]) * Traits.personality(rec, "caution") / 100
    return Weather.BARE.i + math.max(0, Dress.FINE - air) * Dress.DEGREE * c
end

-- What putting this on would add of what they miss (0: nothing, or it can not be worn). Returns
-- also the types it would take the place of.
function Dress.gain(rec, t)
    local s = Dress.spot(t)
    if not s or not s.over then return 0 end
    local worn = Dress.worn(rec)
    if worn == nil then return 0 end
    local keep, off = {}, {}
    for i = 1, #worn do
        if Dress.clash(s, Dress.spot(worn[i])) then off[#off + 1] = worn[i] else keep[#keep + 1] = Weather.garment(worn[i]) end
    end
    local need, now = Dress.need(rec), (rec.clo or Weather.BARE).i
    if now >= need then return 0 end
    keep[#keep + 1] = Weather.garment(t)
    return math.min(need, Weather.together(keep).i) - now, off
end

---------------------------------------------------------------------------
-- Seen
---------------------------------------------------------------------------

-- Everything they wear on the body, in the game's order. Called when a body is dressed and
-- when something is put on or taken off.
local shownOn = {} -- id -> { body, types = what we added to it } (this session)
Dress.shownOn = shownOn
function Dress.show(body, rec)
    local mine = shownOn[rec.id]
    if mine ~= nil and mine.body ~= body then mine = nil end
    if (rec.wear == nil or #rec.wear == 0) and rec.bare == nil and mine == nil then return false end
    local iv, all, left = body:getItemVisuals(), {}, {}
    for _, t in ipairs(mine ~= nil and mine.types or {}) do left[t] = (left[t] or 0) + 1 end
    for i = iv:size() - 1, 0, -1 do -- (ours were added last among their kind)
        local v = iv:get(i)
        local t = v:getItemType()
        if t ~= nil and (left[t] or 0) > 0 then left[t] = left[t] - 1
        elseif t == nil or rec.bare == nil or not rec.bare[t] then table.insert(all, 1, { v = v, t = t }) end
    end
    local types = {}
    for _, e in ipairs(rec.wear or {}) do
        local item = instanceItem(e.t)
        local v = item ~= nil and item:getVisual() or nil
        if v ~= nil then
            Bag.paint(v, e.vi)
            all[#all + 1] = { v = v, t = e.t }
            types[#types + 1] = e.t
        end
    end
    local g = group()
    for i = 1, #all do
        local s = all[i].t ~= nil and Dress.spot(all[i].t) or false
        all[i].n, all[i].k = i, s and g:indexOf(s.loc) or 1000 -- (a bag, a wound: on top, as they were)
    end
    table.sort(all, function(a, b) if a.k ~= b.k then return a.k < b.k end return a.n < b.n end)
    iv:clear()
    for i = 1, #all do iv:add(all[i].v) end
    shownOn[rec.id] = { body = body, types = types }
    body:resetModelNextFrame()
    local st = HN.RT.walkState(rec.id)
    st.worn, st.wxNew = nil, true
    return true
end
local lookDress = Look.dress
Look.dress = function(body, rec, isNew)
    local ok = lookDress(body, rec, isNew)
    if rec.id == nil then return ok end -- (a body dressed for a test: nobody's)
    shownOn[rec.id] = nil -- (dressed afresh: none of ours is on it)
    if ok then HN.tryOnce("dress.show", Dress.show, body, rec) end
    return ok
end

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------

-- A garment is read with its colour, so that it looks the same on them as in the cupboard.
local readHook = Carry.readHook
Carry.readHook = function(item, e)
    if instanceof(item, "Clothing") then
        e.gm = true
        e.vi = Bag.look(item:getVisual())
        return
    end
    return readHook(item, e)
end

-- What they wear weighs 0.3 of itself.
local load = Carry.load
Carry.load = function(rec)
    local v = load(rec)
    for i = 1, rec.wear ~= nil and #rec.wear or 0 do v = v + (rec.wear[i].w or 0) * Carry.WORN end
    return v
end

local function drop(body, e) Bag.leave(body, { e }) end

function Dress.putOn(body, rec, st, e)
    local gain, off = Dress.gain(rec, e.t)
    if gain <= 0 or not Carry.drop(rec, e) then return false end
    rec.wear = rec.wear or {}
    local gone = nil
    for _, t in ipairs(off) do
        local ours = nil
        for i = 1, #rec.wear do if rec.wear[i].t == t then ours = i break end end
        if ours ~= nil then
            local x = table.remove(rec.wear, ours)
            gone = x.d
            drop(body, x)
        else
            rec.bare = rec.bare or {}
            rec.bare[t] = true
            local item = instanceItem(t)
            if item ~= nil then
                gone = item:getDisplayName()
                drop(body, Carry.read(item))
            end
        end
    end
    rec.wear[#rec.wear + 1] = e
    Dress.show(body, rec)
    Weather.look(body, rec)
    HN.log(name(rec) .. " puts on the " .. tostring(e.d) .. (gone ~= nil and " and leaves the " .. tostring(gone) or ""))
    return true
end

function Dress.takeOff(body, rec, st, e)
    for i = 1, #rec.wear do
        if rec.wear[i] == e then
            table.remove(rec.wear, i)
            local keep = Carry.fits(rec, e)
            if keep then Carry.put(rec, e) else drop(body, e) end
            Dress.show(body, rec)
            Weather.look(body, rec)
            HN.log(name(rec) .. " takes off the " .. tostring(e.d) .. (keep and "" or " and leaves it"))
            return true
        end
    end
    return false
end

-- How warm the rest is with one of these off.
function Dress.without(rec, t)
    local list, gone = {}, false
    for _, w in ipairs(Dress.worn(rec) or {}) do
        if w == t and not gone then gone = true else list[#list + 1] = Weather.garment(w) end
    end
    return Weather.together(list).i
end

-- What to do about their clothes now: "on", entry; "off", entry; or nil.
function Dress.choose(rec)
    local hot = Weather.hotLevel(rec) >= 1
    if hot then rec.warmTill = Places.now() + Dress.COOL_MIN end -- (not straight on again)
    local cooling = rec.warmTill ~= nil and Places.now() < rec.warmTill and Weather.coldLevel(rec) == 0
    local best = nil
    if not cooling then best = Carry.best(rec, function(e)
        if not e.gm then return nil end
        local v = Dress.gain(rec, e.t)
        return v >= Dress.LEAST and v or nil
    end) end
    if best ~= nil then return "on", best end
    if rec.wear ~= nil and #rec.wear > 0 and (hot or (rec.clo or Weather.BARE).i > Dress.need(rec) + Dress.TOO_MUCH) then
        local warm = nil
        for _, e in ipairs(rec.wear) do
            local k = Weather.garment(e.t)
            if k and (warm == nil or k.i > Weather.garment(warm.t).i) then warm = e end
        end
        -- without it, is it still warm enough? (or it would go straight on again)
        if warm ~= nil and (hot or Dress.without(rec, warm.t) >= Dress.need(rec) - Dress.LEAST / 2) then return "off", warm end
    end
    return nil
end

local function stop(st)
    if st.dress == nil then return end
    st.dress = nil
    Meal.stop(st)
end
Dress.stop = stop

-- Once a game second, before the goals. True while they are at it.
function Dress.step(body, rec, st, now)
    local d = st.dress
    if d ~= nil then
        if Goals.busy(st) then stop(st) return false end
        if now < d.till then return true end
        stop(st)
        if d.what == "on" then Dress.putOn(body, rec, st, d.e) else Dress.takeOff(body, rec, st, d.e) end
        return false
    end
    local ver = Carry.version(rec)
    if st.dressVer == ver and st.dressAt ~= nil and now < st.dressAt then return false end
    local g = st.goal
    if rec.goalX ~= nil or st.asleep or st.meal ~= nil or Goals.busy(st) or (g ~= nil and ((g.useAt ~= nil and g.name ~= "shelter" and g.name ~= "fire") or g.lying ~= nil or g.stage == "pack")) then return false end
    st.dressVer, st.dressAt = ver, now + Dress.THINK_MS
    local what, e = Dress.choose(rec)
    if what == nil or Goals.zombieNear(st, now, body:getX(), body:getY()) then return false end
    local n = Dress.spot(e.t).n
    Meal.start(body, rec, st, { move = (string.find(n, "jacket", 1, true) or string.find(n, "sweater", 1, true) or string.find(n, "hands", 1, true)) and "wear" or "wearhead", keep = true }, now)
    st.dress = { what = what, e = e, till = now + Dress.MS }
    return true
end
local step = Goals.step
Goals.step = function(body, rec, st, now)
    if Dress.ON and Weather.ON and HN.tryOnce("dress.step", Dress.step, body, rec, st, now) == true then return end
    return step(body, rec, st, now)
end
local leaveBody = Goals.leaveBody
Goals.leaveBody = function(rec, st, had)
    if st ~= nil then st.dress, st.worn, st.dressAt = nil, nil, nil end
    return leaveBody(rec, st, had)
end

---------------------------------------------------------------------------
-- Looking for it
---------------------------------------------------------------------------

-- Is this real thing one they would put on?
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Dress.ON or not instanceof(item, "Clothing") then return false end
    local t = item:getFullType()
    local s = Dress.spot(t)
    if not s or not s.over then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end -- (a player's own house: theirs)
    -- one of a kind: not a second jacket while the first is still in their bag
    if Carry.best(rec, function(e) if e.gm and Dress.clash(s, Dress.spot(e.t)) and Dress.gain(rec, e.t) >= Dress.LEAST then return 1 end return nil end) ~= nil then return false end
    return Dress.gain(rec, t) >= Dress.LEAST
end
-- ... and how much, against the other things in a cupboard: a warm coat on a cold day like a weapon.
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.gm then return e, 90 * math.min(1, 0.3 + Dress.gain(rec, e.t)) end
    return e, v
end
-- One of the things to be short of, when it is.
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Dress.ON and Weather.ON and rec.clo ~= nil then
        local need = Dress.need(rec)
        if rec.clo.i < need - Dress.LEAST then h.warm = rec.clo.i / need end
    end
    return h
end

return Dress
