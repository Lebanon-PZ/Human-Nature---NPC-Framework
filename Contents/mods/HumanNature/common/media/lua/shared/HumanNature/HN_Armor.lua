local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Mood = require "HumanNature/HN_Mood"
local Places = require "HumanNature/HN_Places"
local Stock = require "HumanNature/HN_Stock"
local Weather = require "HumanNature/HN_Weather"
local Dress = require "HumanNature/HN_Dress"
local Outfit = require "HumanNature/HN_Outfit"
local Sched = require "HumanNature/HN_Sched"

local Armor = {}
HN.Armor = Armor

Armor.ON = true
Armor.PART = { 1, 1, 1, 1, 1, 1, 1.2, 1.2, 2, 2, 0.6, 0.6, 0.6, 0.6, 0.6, 0.25, 0.25 }
Armor.KIND = { 0.45, 0.25, 0.3 }
Armor.MIND = { 0.7, 1.3 }
Armor.DAWN = { 0.4, 21 }
Armor.BOTHER = { 16, 30, 0.2 }
Armor.KG = 0.25
Armor.SLOW = 12
Armor.LEAST = 1.5
Armor.PAIR = 3
Armor.SHY = { sportshoulderpad = 2 }
Armor.OFF = 1
Armor.AIR = 0.05
Armor.WARM = { 24, 0.95, 1.4 }
Armor.EVENING = 4
Armor.ON_TOP = { "calf", "knee", "thigh", "gaiter", "forearm", "elbow", "shoulderpad", "cuirass", "torsoextra", "hands", "jacket", "gorget", "hat", "leftarm", "rightarm" }
Armor.NOT = { "jacket_down", "sweaterhat", "jackethat", "mask" }
Stock.PULL.armor, Stock.WORDS.armor, Stock.ENOUGH.armor = 0.2, "something to protect them", 14
Stock.KINDS[#Stock.KINDS + 1] = "armor"
Moods.LINES.Uncomfortable = { 20, 40, 60, 80 }
Moods.EN.Uncomfortable = { "A Little Uncomfortable", "Uncomfortable", "Very Uncomfortable", "Extremely Uncomfortable" }
Armor.UP, Armor.DOWN = 0.015, 0.6
Armor.STRESS = 0.00000013 * 120 * 100 * 0.5
Armor.CORPSE, Armor.FLOOR, Armor.EACH = 0.3, 0.5, 0.1
Armor.moreHook = nil
Armor.PLAIN = { "forearm", "elbow", "hands", "knee", "calf", "shoulderpad", "gorget" }
Armor.GEAR = {
    { { "Base.Gloves_LeatherGloves" }, 6 }, { { "Base.Jacket_Leather" }, 5 }, { { "Base.Jacket_LeatherBrown" }, 3 },
    { { "Base.VambraceMagazine_Left", "Base.VambraceMagazine_Right" }, 6 }, { { "Base.ElbowPad_Left", "Base.ElbowPad_Right" }, 3 },
    { { "Base.Kneepad_Left_Workman", "Base.Kneepad_Right_Workman" }, 4 }, { { "Base.Shoulderpads_FootballOnTop" }, 1 }, { { "Base.Hat_HardHat" }, 3 }, { { "Base.Hat_BaseballHelmet" }, 2 },
    { { "Base.Hat_CrashHelmet" }, 2 }, { { "Base.Vest_BulletCivilian" }, 1 }, { { "Base.Vest_CatcherVest" }, 1 }, { { "Base.Gloves_IceHockeyGloves" }, 1 },
}
Armor.EVERY = 40
Armor.MOST = 4

local min, max, floor, exp = math.min, math.max, math.floor, math.exp
local N = #Armor.PART
local TOTAL = 0
for i = 1, N do TOTAL = TOTAL + Armor.PART[i] end
local INDEX = {}
for i = 1, Health.N do INDEX[Health.PARTS[i].id] = i end

local kinds = {}
function Armor.kind(t)
    if t == nil then return false end
    local k = kinds[t]
    if k ~= nil then return k end
    k = false
    local item = instanceItem(t)
    if item ~= nil and instanceof(item, "Clothing") then
        k = { on = {}, b = item:getBiteDefense(), s = item:getScratchDefense(), g = item:getBulletDefense(), neck = min(1, item:getNeckProtectionModifier()),
            d = item:getDiscomfortModifier(), r = item:getRunSpeedModifier(), kg = item:getActualWeight(), wear = false }
        local parts = item:getCoveredParts()
        for i = 0, (parts ~= nil and parts:size() or 0) - 1 do
            local n = INDEX[tostring(parts:get(i))]
            if n ~= nil then k.on[#k.on + 1] = n end
        end
        local s = Dress.spot(t)
        if s and k.b + k.s + k.g > 0 then
            for i = 1, #Armor.ON_TOP do if string.find(s.n, Armor.ON_TOP[i], 1, true) ~= nil then k.wear = true end end
            for i = 1, #Armor.NOT do if string.find(s.n, Armor.NOT[i], 1, true) ~= nil then k.wear = false end end
        end
    elseif item ~= nil and item:IsInventoryContainer() then
        k = { on = {}, b = 0, s = 0, g = 0, neck = 1, d = item:getDiscomfortModifier(), r = 1, kg = 0, wear = false }
    end
    kinds[t] = k
    return k
end

function Armor.on(rec)
    local list = Dress.worn(rec)
    if list ~= nil then return list end
    list = {}
    for _, t in ipairs(rec.wb or {}) do if rec.bare == nil or not rec.bare[t] then list[#list + 1] = t end end
    for _, e in ipairs(rec.wear or {}) do list[#list + 1] = e.t end
    return list
end

local bite, claw, shot = {}, {}, {}
function Armor.guard(list)
    for i = 1, N do bite[i], claw[i], shot[i] = 0, 0, 0 end
    for _, t in ipairs(list) do
        local k = Armor.kind(t)
        for n = 1, k and #k.on or 0 do
            local i = k.on[n]
            local x = i == INDEX.Neck and k.neck or 1
            bite[i], claw[i], shot[i] = bite[i] + k.b * x, claw[i] + k.s * x, shot[i] + k.g * x
        end
    end
    local b, s, g = 0, 0, 0
    for i = 1, N do
        local w = Armor.PART[i]
        b, s, g = b + w * min(100, bite[i]), s + w * min(100, claw[i]), g + w * min(100, shot[i])
    end
    b, s, g = b / TOTAL, s / TOTAL, g / TOTAL
    return Armor.KIND[1] * b + Armor.KIND[2] * s + Armor.KIND[3] * g, b, s, g
end
function Armor.clothes(rec, list)
    if Traits.has(rec, "base:desensitized") then return 0 end
    local d = 0
    for _, t in ipairs(list) do local k = Armor.kind(t) if k then d = d + k.d end end
    return max(0, d)
end

function Armor.mind(rec)
    local D = Armor.DAWN
    return (Armor.MIND[1] + (Armor.MIND[2] - Armor.MIND[1]) * Traits.personality(rec, "caution") / 100) * (D[1] + (1 - D[1]) * min(1, Outfit.days() / D[2]))
end
function Armor.net(rec, list)
    local d, B = Armor.clothes(rec, list), Armor.BOTHER
    local cost, run = B[1] * d + B[2] * max(0, d - B[3]), 1
    for _, t in ipairs(list) do
        local k = Armor.kind(t)
        if k and k.wear then
            if k.shy == nil then
                k.shy = 0
                for w, v in pairs(Armor.SHY) do if string.find(Dress.spot(t).n, w, 1, true) then k.shy = v end end
            end
            cost, run = cost + Armor.KG * k.kg + k.shy, run * k.r
        end
    end
    return (Armor.guard(list)) * Armor.mind(rec) - cost - Armor.SLOW * max(0, 1 - run)
end

local twins = {}
function Armor.twin(t)
    if twins[t] == nil then
        local a, n = string.gsub(t, "_Left", "_Right")
        if n == 0 then a, n = string.gsub(t, "_Right", "_Left") end
        if n == 0 then a, n = string.gsub(t .. "_", "_L_", "_R_") if n == 0 then a, n = string.gsub(t .. "_", "_R_", "_L_") end a = string.sub(a, 1, -2) end
        twins[t] = n > 0 and a or false
    end
    return twins[t] or nil
end

local bags = {}
function Armor.strapped(rec, s)
    local bag = Carry.bag(rec)
    if bag == nil or not s then return false end
    if bags[bag.t] == nil then
        local item = instanceItem(bag.t)
        bags[bag.t] = item ~= nil and item:canBeEquipped() or false
    end
    local loc, g = bags[bag.t], BodyLocations.getGroup("Human")
    return loc ~= false and (g:isExclusive(loc, s.loc) == true or g:isExclusive(s.loc, loc) == true)
end

local function warmth(list)
    local g = {}
    for _, t in ipairs(list) do local k = Weather.garment(t) if k then g[#g + 1] = k end end
    return Weather.together(g).i
end
function Armor.worth(rec, t, list, cooling)
    local k = Armor.kind(t)
    if not Armor.ON or not k or not k.wear then return 0 end
    list = list or Armor.on(rec)
    local s, keep, off = Dress.spot(t), {}, {}
    for i = 1, #list do
        if Dress.clash(s, Dress.spot(list[i])) then off[#off + 1] = list[i] else keep[#keep + 1] = list[i] end
    end
    if Dress.bares(t, off, keep) or Armor.strapped(rec, s) then return 0 end
    keep[#keep + 1] = t
    local v = Armor.net(rec, keep) - Armor.net(rec, list)
    local least, twin = Armor.LEAST, Armor.twin(t)
    for i = 1, twin ~= nil and #off == 0 and #list or 0 do if list[i] == twin then least = -Armor.PAIR end end
    if v < least then return 0 end
    v = max(0.1, v)
    if Weather.ON then
        local was, now, need = warmth(list), warmth(keep), Dress.need(rec, min(Weather.outside(), Outfit.air() - Armor.EVENING))
        if now < was and now < need - Dress.LEAST / 2 then return 0 end
        if now > was + Armor.AIR and (cooling or now > max(need + Dress.TOO_MUCH, Armor.WARM[Weather.outside() >= Armor.WARM[1] and 2 or 3])) then return 0 end
    end
    return v, off
end

Dress.keepHook = function(rec, e)
    local k = Armor.ON and Armor.kind(e.t) or false
    if not k or not k.wear then return false end
    local list, rest, gone = Armor.on(rec), {}, false
    for i = 1, #list do if list[i] == e.t and not gone then gone = true else rest[#rest + 1] = list[i] end end
    return Armor.net(rec, list) - Armor.net(rec, rest) >= Armor.LEAST / 2
end
Dress.worthHook = function(rec, t) return Armor.worth(rec, t) end
Dress.chooseHook = function(rec, cooling)
    if not Armor.ON then return nil end
    local list = Armor.on(rec)
    local best = Carry.best(rec, function(e)
        if not e.gm then return nil end
        local v = Armor.worth(rec, e.t, list, cooling)
        return v > 0 and v or nil
    end)
    if best ~= nil then return "on", best end
    local worst, most, now = nil, Armor.OFF, nil
    for _, e in ipairs(rec.wear or {}) do
        local k = Armor.kind(e.t)
        if k and k.wear and Armor.strapped(rec, Dress.spot(e.t)) then return "off", e end
        if k and k.wear and k.d > 0 then
            now = now or Armor.net(rec, list)
            local rest, gone = {}, false
            for i = 1, #list do if list[i] == e.t and not gone then gone = true else rest[#rest + 1] = list[i] end end
            local v = Armor.net(rec, rest) - now
            local twin = Armor.twin(e.t)
            for i = 1, twin ~= nil and #rest or 0 do if rest[i] == twin then v = v - Armor.PAIR - 1 break end end
            if v > most and (not Weather.ON or warmth(rest) >= Dress.need(rec) - Dress.LEAST / 2) then worst, most = e, v end
        end
    end
    if worst ~= nil then return "off", worst end
    return nil
end

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Armor.ON or not Dress.ON or not instanceof(item, "Clothing") then return false end
    local t = item:getFullType()
    local v = Armor.worth(rec, t)
    if v <= 0 then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    local s = Dress.spot(t)
    return Carry.best(rec, function(e) if e.gm and Dress.clash(s, Dress.spot(e.t)) and Armor.worth(rec, e.t) >= v then return 1 end return nil end) == nil
end
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.gm and Armor.ON then return e, max(v, min(94, 40 + 5 * Armor.worth(rec, e.t))) end
    return e, v
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Armor.ON and Outfit.days() >= 3 then h.armor = (Armor.guard(Armor.on(rec))) / Armor.mind(rec) end
    return h
end

local function dice(rec, what, i) return Dice.for01(rec, "armor." .. what, i) end
function Armor.gear(rec, list)
    if not Armor.ON then return 0 end
    local n = min(Armor.MOST, floor(Outfit.days() / Armor.EVERY * Armor.mind(rec) * (0.4 + 1.2 * dice(rec, "luck", 0)) + dice(rec, "many", 0) * 0.5))
    local got, all = 0, 0
    for i = 1, #Armor.GEAR do all = all + Armor.GEAR[i][2] end
    for i = 1, n * 3 do
        if got >= n then break end
        local r, set = dice(rec, "which", i) * all, Armor.GEAR[#Armor.GEAR][1]
        for k = 1, #Armor.GEAR do
            r = r - Armor.GEAR[k][2]
            if r < 0 then set = Armor.GEAR[k][1] break end
        end
        local any = false
        for _, t in ipairs(set) do
            local v, off = Armor.worth(rec, t, list)
            if v > 0 and Outfit.add(rec, t) then
                any = true
                for _, o in ipairs(off) do
                    rec.bare = rec.bare or {}
                    rec.bare[o] = true
                    for k = #list, 1, -1 do if list[k] == o then table.remove(list, k) end end
                end
                list[#list + 1] = t
            end
        end
        if any then got = got + 1 end
    end
    if got > 0 then HN.dlog(Store.fullName(rec) .. " has found " .. got .. " things to protect them") end
    return got
end
Outfit.gearHook = function(body, rec, list)
    for _, e in ipairs(rec.wear or {}) do list[#list + 1] = e.t end
    for i = #list - #(rec.wear or {}), 1, -1 do
        for _, e in ipairs(rec.wear or {}) do
            if Dress.clash(Dress.spot(list[i]), Dress.spot(e.t)) then table.remove(list, i) break end
        end
    end
    Armor.gear(rec, list)
end

Armor.HEARD = 10
function Armor.say(body, rec, st, word)
    local p, T = getSpecificPlayer(0), HN.Talk
    if p == nil or T == nil or st.asleep or (T.held ~= nil and T.held[rec.id]) or HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) > Armor.HEARD * Armor.HEARD then return end
    HN.tryOnce("armor.say", T.say, rec.id, body, T.wording(word, T.manner(rec, st)))
end
local putOn, takeOff = Dress.putOn, Dress.takeOff
Dress.putOn = function(body, rec, st, e)
    local warm = Dress.gain(rec, e.t) > 0
    local ok = putOn(body, rec, st, e)
    if ok and not warm and Armor.ON then Armor.say(body, rec, st, "armoron") end
    return ok
end
Dress.takeOff = function(body, rec, st, e)
    local why = Armor.ON and Armor.level(rec) >= 1 and (Armor.kind(e.t) or {}).wear
    local ok = takeOff(body, rec, st, e)
    if ok and why then Armor.say(body, rec, st, "armoroff") end
    return ok
end

function Armor.paper(rec)
    for _ = 1, 4 do
        local what, e = Dress.chooseHook(rec, false)
        if what ~= "on" then return end
        if rec.wb == nil then
            local n, plain = Dress.spot(e.t).n, false
            for _, w in ipairs(Armor.PLAIN) do if string.find(n, w, 1, true) ~= nil then plain = true end end
            if not plain then return end
        end
        local _, off = Armor.worth(rec, e.t)
        if not Carry.drop(rec, e) then return end
        rec.wear = rec.wear or {}
        for _, o in ipairs(off or {}) do
            local x = nil
            for i = #rec.wear, 1, -1 do if rec.wear[i].t == o then x = table.remove(rec.wear, i) break end end
            if x == nil then
                rec.bare = rec.bare or {}
                rec.bare[o] = true
                local item = instanceItem(o)
                x = item ~= nil and Carry.read(item) or nil
            end
            if x ~= nil and Carry.fits(rec, x) then Carry.put(rec, x) end
        end
        rec.wear[#rec.wear + 1] = e
        HN.log(Store.fullName(rec) .. " (far away) wears the " .. tostring(e.d) .. " from now on")
    end
end

local dress = HN.Look.dress
HN.Look.dress = function(body, rec, isNew)
    local ok = dress(body, rec, isNew)
    if ok and rec.id ~= nil and Armor.ON then
        HN.tryOnce("armor.first", function()
            local left, wb, iv = {}, {}, body:getItemVisuals()
            for _, e in ipairs(rec.wear or {}) do left[e.t] = (left[e.t] or 0) + 1 end
            for i = 0, iv:size() - 1 do
                local t = iv:get(i):getItemType()
                local g = t ~= nil and Weather.garment(t) or false
                if g and #g.on > 0 then if (left[t] or 0) > 0 then left[t] = left[t] - 1 else wb[#wb + 1] = t end end
            end
            rec.wb = wb
        end)
    end
    return ok
end

Armor.rollHook = nil
function Armor.stops(rec, kind)
    if not Armor.ON or rec.wear == nil and rec.wb == nil then return false end
    local _, b, s, g = Armor.guard(Armor.on(rec))
    local v = kind == "bi" and b or kind == "bt" and g or s
    return (Armor.rollHook ~= nil and Armor.rollHook() or ZombRand(10000) / 10000) * 100 < v
end

function Armor.sum(rec, st)
    local list = Armor.on(rec)
    local d
    if st ~= nil and st.armOf == list and st.armD ~= nil then d = st.armD
    else
        d = Armor.clothes(rec, list)
        if st ~= nil then st.armOf, st.armD = list, d end
    end
    local bag = Carry.bag(rec)
    local k = bag ~= nil and not Traits.has(rec, "base:desensitized") and Armor.kind(bag.t) or nil
    if k then d = d + k.d end
    if Weather.ON then d = d + Armor.EACH * (Weather.coldLevel(rec) + Weather.hotLevel(rec) + Weather.wetLevel(rec)) end
    local g = st ~= nil and st.goal or nil
    if st ~= nil and st.asleep and g ~= nil and g.floor then d = d + Armor.FLOOR end
    if HN.Bury ~= nil and HN.Bury.drag ~= nil and HN.Bury.drag[rec.id] ~= nil then d = d + Armor.CORPSE end
    if Armor.moreHook ~= nil then d = Armor.moreHook(rec, d) or d end
    if st ~= nil and HN.Panic ~= nil and Moods.level("Panic", st.panic) >= 2 then d = min(d, (Moods.LINES.Uncomfortable[1] - 1) / 100) end
    return d
end
function Armor.level(rec) return rec.dis ~= nil and Moods.level("Uncomfortable", rec.dis) or 0 end

function Armor.pass(rec, st, mins)
    if not Armor.ON or mins <= 0 then return end
    local d, was = Armor.sum(rec, st), rec.dis or 0
    local to, v = 100 * min(1, d), was
    v = v + (to - v) * (1 - exp(-(to > v and Armor.UP or Armor.DOWN) * mins))
    if math.abs(to - v) < 0.5 then v = to end
    local old = Moods.level("Uncomfortable", was)
    rec.dis = v > 0 and HN.round(v * 10) / 10 or nil
    local new = Armor.level(rec)
    if new >= 1 then Mood.strain(rec, Armor.STRESS * v * (d > 1 and 3 + 9 * min(1, d - 1) or 3) * mins) end
    if new ~= old then
        HN.dlog(Store.fullName(rec) .. (new > 0 and " is " .. Moods.name("Uncomfortable", new) or " is comfortable again"))
        Moods.tell(rec, "Uncomfortable", new, old)
        local body = HN.RT.bodies[rec.id]
        if new > old and new >= 2 and body ~= nil and st ~= nil and (st.armD or 0) >= 0.2 then Armor.say(body, rec, st, "armorrubs") end
    end
end
local person = Weather.person
Weather.person = function(rec, body, now)
    person(rec, body, now)
    if not Armor.ON or Store.get(rec.id) == nil then return end
    local st = HN.RT.walkState(rec.id)
    local mins = st.disAt ~= nil and min(60, max(0, now - st.disAt)) or 1
    st.disAt = now
    HN.tryOnce("armor.pass", Armor.pass, rec, st, mins)
end
Sched:onClock("hour", "armor.hour", function(id)
    if not Armor.ON or HN.RT.bodies[id] ~= nil then return end
    local rec = Store.get(id)
    if rec == nil then return end
    if Dress.ON then HN.tryOnce("armor.paper", Armor.paper, rec) end
    if rec.dis ~= nil or rec.wear ~= nil then HN.tryOnce("armor.pass", Armor.pass, rec, nil, 60) end
end, true)

local runPace = Health.runPace
Health.runPace = function(rec)
    local v = runPace(rec)
    if Armor.ON then for _, e in ipairs(rec.wear or {}) do local k = Armor.kind(e.t) if k and k.wear then v = v * k.r end end end
    return v
end

local describe = Weather.describe
Weather.describe = function(rec)
    local s = describe(rec)
    if s == nil or not Armor.ON then return s end
    local _, b, c, g = Armor.guard(Armor.on(rec))
    local lv = Armor.level(rec)
    return s .. "; clothes stop " .. HN.round(b) .. " bites, " .. HN.round(c) .. " scratches and " .. HN.round(g) .. " bullets in 100" .. (lv > 0 and "; " .. Moods.name("Uncomfortable", lv) or "")
end

return Armor
