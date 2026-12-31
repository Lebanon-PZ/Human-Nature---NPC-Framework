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
Dress.FINE = 15
Dress.DEGREE = 0.12
Dress.CARE = { 0.7, 1.3 }
Dress.LEAST = 0.06
Dress.TOO_MUCH = 0.5
Dress.OVER = { "jacket", "sweater", "hat", "scarf", "hands" }
Dress.NOT = { "fullhat", "jacket_down" }
Dress.MS = 50 / 48 * 1000
Dress.COOLS = 0.05
Dress.COOL_MIN = 60
Dress.THINK_MS = 60000
Stock.PULL.warm, Stock.WORDS.warm, Stock.ENOUGH.warm = 0.7, "warm clothes", 0.5
Stock.KINDS[#Stock.KINDS + 1] = "warm"

local function name(rec) return Store.fullName(rec) end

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
function Dress.clash(a, b)
    if not a or not b then return false end
    if a.n == b.n then return true end
    local g = group()
    return g:isExclusive(a.loc, b.loc) == true or g:isExclusive(b.loc, a.loc) == true
end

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

local function legs(t)
    local g = Weather.garment(t)
    for _, p in ipairs(g and g.on or {}) do if p == "UpperLeg_L" then return true end end
    return false
end
Dress.legs = legs
function Dress.bares(t, off, keep)
    local gone = false
    for i = 1, #off do if legs(off[i]) then gone = true end end
    if not gone or legs(t) then return false end
    for i = 1, #keep do if legs(keep[i]) then return false end end
    return true
end

function Dress.need(rec, air)
    air = air or Weather.outside()
    if air >= Dress.FINE then return 0 end
    local c = Dress.CARE[1] + (Dress.CARE[2] - Dress.CARE[1]) * Traits.personality(rec, "caution") / 100
    return Weather.BARE.i + math.max(0, Dress.FINE - air) * Dress.DEGREE * c
end

function Dress.gain(rec, t)
    local s = Dress.spot(t)
    if not s or not s.over then return 0 end
    local worn = Dress.worn(rec)
    if worn == nil then return 0 end
    local keep, off, stay = {}, {}, {}
    for i = 1, #worn do
        if Dress.clash(s, Dress.spot(worn[i])) then off[#off + 1] = worn[i] else keep[#keep + 1] = Weather.garment(worn[i]) stay[#stay + 1] = worn[i] end
    end
    if Dress.bares(t, off, stay) then return 0 end
    local need, now = Dress.need(rec), (rec.clo or Weather.BARE).i
    if now >= need then return 0 end
    keep[#keep + 1] = Weather.garment(t)
    return math.min(need, Weather.together(keep).i) - now, off
end

local shownOn = {}
Dress.shownOn = shownOn
function Dress.show(body, rec)
    local mine = shownOn[rec.id]
    if mine ~= nil and mine.body ~= body then mine = nil end
    if (rec.wear == nil or #rec.wear == 0) and rec.bare == nil and mine == nil then return false end
    local iv, all, left = body:getItemVisuals(), {}, {}
    for _, t in ipairs(mine ~= nil and mine.types or {}) do left[t] = (left[t] or 0) + 1 end
    for i = iv:size() - 1, 0, -1 do
        local v = iv:get(i)
        local t = v:getItemType()
        if t ~= nil and (left[t] or 0) > 0 then left[t] = left[t] - 1
        elseif t == nil or rec.bare == nil or not rec.bare[t] then table.insert(all, 1, { v = v, t = t }) end
    end
    for k = rec.wear ~= nil and #rec.wear or 0, 1, -1 do
        local e, off, stay = rec.wear[k], {}, {}
        for i = 1, #all do
            local t = all[i].t
            if t ~= nil and Dress.spot(t) then if Dress.clash(Dress.spot(t), Dress.spot(e.t)) then off[#off + 1] = t else stay[#stay + 1] = t end end
        end
        for i = 1, #rec.wear do if i ~= k then stay[#stay + 1] = rec.wear[i].t end end
        if Dress.bares(e.t, off, stay) then
            table.remove(rec.wear, k)
            Carry.put(rec, e)
        end
    end
    for i = #all, 1, -1 do
        local s = all[i].t ~= nil and Dress.spot(all[i].t) or false
        for _, e in ipairs(s and rec.wear or {}) do
            if Dress.clash(s, Dress.spot(e.t)) then
                rec.bare = rec.bare or {}
                rec.bare[all[i].t] = true
                table.remove(all, i)
                break
            end
        end
    end
    local types, of = {}, {}
    for _, e in ipairs(rec.wear or {}) do
        local item = instanceItem(e.t)
        local v = item ~= nil and item:getVisual() or nil
        if v ~= nil then
            Bag.paint(v, e.vi)
            all[#all + 1] = { v = v, t = e.t }
            types[#types + 1] = e.t
            of[#of + 1] = { v = v, e = e }
        end
    end
    local g = group()
    for i = 1, #all do
        local s = all[i].t ~= nil and Dress.spot(all[i].t) or false
        all[i].n, all[i].k = i, s and g:indexOf(s.loc) or 1000
    end
    table.sort(all, function(a, b) if a.k ~= b.k then return a.k < b.k end return a.n < b.n end)
    iv:clear()
    for i = 1, #all do iv:add(all[i].v) end
    shownOn[rec.id] = { body = body, types = types, of = of }
    body:resetModelNextFrame()
    local st = HN.RT.walkState(rec.id)
    st.worn, st.wxNew = nil, true
    if Dress.shownHook ~= nil then HN.tryOnce("dress.shownHook", Dress.shownHook, body, rec) end
    return true
end
Dress.firstHook, Dress.shownHook, Dress.worthHook, Dress.chooseHook, Dress.keepHook = nil, nil, nil, nil, nil
local lookDress = Look.dress
Look.dress = function(body, rec, isNew)
    local ok = lookDress(body, rec, isNew)
    if rec.id == nil then return ok end
    shownOn[rec.id] = nil
    if ok then
        if Dress.firstHook ~= nil then HN.tryOnce("dress.firstHook", Dress.firstHook, body, rec) end
        if HN.tryOnce("dress.show", Dress.show, body, rec) == false and Dress.shownHook ~= nil then HN.tryOnce("dress.shownHook", Dress.shownHook, body, rec) end
    end
    return ok
end

local readHook = Carry.readHook
Carry.readHook = function(item, e)
    if instanceof(item, "Clothing") then
        e.gm = true
        e.vi = Bag.look(item:getVisual())
        return
    end
    return readHook(item, e)
end

local load = Carry.load
Carry.load = function(rec)
    local v = load(rec)
    for i = 1, rec.wear ~= nil and #rec.wear or 0 do v = v + (rec.wear[i].w or 0) * Carry.WORN end
    return v
end

local function drop(body, e) Bag.leave(body, { e }) end
local function away(body, rec, x, e)
    local a, b = Weather.garment(x.t), Weather.garment(e.t)
    if a and b and a.i > b.i and Carry.fits(rec, x) then Carry.put(rec, x) return true end
    drop(body, x)
    return false
end

function Dress.putOn(body, rec, st, e)
    local gain, off = Dress.gain(rec, e.t)
    if gain <= 0 and Dress.worthHook ~= nil then gain, off = Dress.worthHook(rec, e.t) end
    if gain <= 0 or not Carry.drop(rec, e) then return false end
    rec.wear = rec.wear or {}
    local gone, kept = nil, false
    for _, t in ipairs(off) do
        local ours = nil
        for i = 1, #rec.wear do if rec.wear[i].t == t then ours = i break end end
        if ours ~= nil then
            local x = table.remove(rec.wear, ours)
            gone = x.d
            kept = away(body, rec, x, e)
        else
            rec.bare = rec.bare or {}
            rec.bare[t] = true
            local item = instanceItem(t)
            if item ~= nil then
                gone = item:getDisplayName()
                kept = away(body, rec, Carry.read(item), e)
            end
        end
    end
    rec.wear[#rec.wear + 1] = e
    Dress.show(body, rec)
    Weather.look(body, rec)
    HN.log(name(rec) .. " puts on the " .. tostring(e.d) .. (gone ~= nil and (kept and " and packs the " or " and leaves the ") .. tostring(gone) or ""))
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

function Dress.without(rec, t)
    local list, gone = {}, false
    for _, w in ipairs(Dress.worn(rec) or {}) do
        if w == t and not gone then gone = true else list[#list + 1] = Weather.garment(w) end
    end
    return Weather.together(list).i
end

function Dress.choose(rec)
    local hot = Weather.hotLevel(rec) >= 1
    if hot then rec.warmTill = Places.now() + Dress.COOL_MIN end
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
        local most, all = 0, Dress.without(rec, nil)
        for _, e in ipairs(rec.wear) do
            local k, s = Weather.garment(e.t), Dress.spot(e.t)
            if k and s and s.over and (hot or Dress.keepHook == nil or not Dress.keepHook(rec, e)) then
                local v = all - Dress.without(rec, e.t)
                if v > Dress.COOLS and v > most then warm, most = e, v end
            end
        end
        if warm ~= nil and (hot or Dress.without(rec, warm.t) >= Dress.need(rec) - Dress.LEAST / 2) then return "off", warm end
    end
    if Dress.chooseHook ~= nil then return Dress.chooseHook(rec, cooling) end
    return nil
end

local function stop(st)
    if st.dress == nil then return end
    st.dress = nil
    Meal.stop(st)
end
Dress.stop = stop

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
    Meal.start(body, rec, st, { move = (string.find(n, "hat", 1, true) and not string.find(n, "jacket", 1, true) and not string.find(n, "sweater", 1, true) or string.find(n, "scarf", 1, true) or string.find(n, "gorget", 1, true)) and "wearhead" or "wear", keep = true }, now)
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

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Dress.ON or not instanceof(item, "Clothing") then return false end
    local t = item:getFullType()
    local s = Dress.spot(t)
    if not s or not s.over then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    if Carry.best(rec, function(e) if e.gm and Dress.clash(s, Dress.spot(e.t)) and Dress.gain(rec, e.t) >= Dress.LEAST then return 1 end return nil end) ~= nil then return false end
    return Dress.gain(rec, t) >= Dress.LEAST
end
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.gm then return e, 90 * math.min(1, 0.3 + Dress.gain(rec, e.t)) end
    return e, v
end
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
