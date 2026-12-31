local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Bag = require "HumanNature/HN_Bag"
local Stock = require "HumanNature/HN_Stock"
local Treat = require "HumanNature/HN_Treat"
local Fight = require "HumanNature/HN_Fight"
local Goals = require "HumanNature/HN_Goals"
local Bond = require "HumanNature/HN_Bond"

local Give = {}
HN.Give = Give

Give.MOST = 11
Give.GOT = 10
Give.FOOD_SOME, Give.DRINK_SOME = 0.15, 0.15
Give.USE = 0.06
Give.PROUD, Give.PROUD_BY = 60, 0.6
Give.LINE, Give.GREY = 10, 5
Give.KIND, Give.PLAIN, Give.OWN = 0.5, 30, 40
Give.LEAST = 0.05
Give.worthHook = nil
Give.last = nil

Give.SHORT = {
    food = function(rec, h, less)
        return 0.1 + 0.25 * Needs.level(rec, "hunger") + 0.4 * math.exp(-math.max(0, h.food + (h.larder or 0) - (less or 0)) / Pack.FOOD_DAY)
    end,
    water = function(rec, h, less)
        return 0.1 + 0.25 * Needs.level(rec, "thirst") + 0.4 * math.exp(-math.max(0, h.water - (less or 0)) / Pack.WATER_DAY)
    end,
    care = function(rec, h, less)
        local v = 0.4 * math.exp(-math.max(0, h.bandages - (less or 0)))
        if Health.wantsBandage(rec) ~= nil then v = v + 0.7 end
        return v
    end,
}
function Give.short(rec, kind, less)
    local fn = Give.SHORT[kind]
    if fn == nil then return 0 end
    return math.min(1, math.max(0, fn(rec, Stock.have(rec), less)))
end

function Give.worth(rec, st, e, item)
    if Give.worthHook ~= nil then
        local n, k = HN.tryOnce("give.worthHook", Give.worthHook, rec, st, e, item)
        if n ~= nil then return n, k end
    end
    local now = Needs.now()
    local op = Pack.opener(rec)
    local f = Pack.fill(e, now, op)
    if f == nil and e.cn ~= nil then
        local s = Pack.inCan(e.cn)
        f = s and s.fill * 0.5 or nil
    end
    if f ~= nil then
        f = f - Pack.bad(e) * 0.5
        if f <= 0 then return 0, "food" end
        return Give.short(rec, "food") * math.min(1, f / Give.FOOD_SOME), "food"
    end
    if e.ok ~= nil then return 0, "food" end
    if e.fp ~= nil and (e.fl or 0) > 0 then return Give.short(rec, "water") * math.min(1, e.fl * e.fp / Give.DRINK_SOME), "water" end
    if e.bp ~= nil and e.bp > 1 and string.find(e.t, "Dirty", 1, true) == nil then return Give.short(rec, "care"), "care" end
    if Treat.isTool(e) then
        local k = Treat.kit(rec)
        local lacks = (e.ms and k.suture == nil) or (e.mn and k.needle == nil) or (e.mt and k.thread == nil) or (e.mb and k.pull == nil) or (e.ma ~= nil and k.alcohol == nil) or (e.mp and k.splint == nil)
        if not lacks then return 0, "care" end
        return rec.hp ~= nil and 0.7 or 0.25, "care"
    end
    if e.op == 1 and op ~= 1 then return 0.3, "food" end
    if e.cap ~= nil and e.wear then return Bag.wants(rec, st, e) and 0.4 or 0, nil end
    if item ~= nil and Carry.wants(rec, st, item) == true then
        local h = Fight.held[rec.id]
        return ((e.wd ~= nil or e.g) and (h == nil or h.item == nil)) and 0.9 or 0.35, "safety"
    end
    return 0, nil
end

function Give.offer(rec, st, e, item)
    local need, kind = Give.worth(rec, st, e, item)
    if need < Give.USE then return false, "nouse", need, kind end
    if not Carry.fits(rec, e) then return false, "heavy", need, kind end
    local proud = Traits.personality(rec, "pride") - Give.PROUD
    if proud > 0 and need < Give.USE + proud * Give.PROUD_BY / 100 then return false, "proud", need, kind end
    return true, nil, need, kind
end

Give.WORDS = { food = "gave them food", water = "gave them something to drink", care = "gave them something to treat a wound with", safety = "gave them something to defend themselves with" }

function Give.take(body, rec, st, e, need, kind, who, whom)
    if not (e.cap ~= nil and e.wear and Carry.bagHook ~= nil and body ~= nil and Carry.bagHook(body, rec, st, e)) then Carry.put(rec, e) end
    Carry.mood(rec, st)
    local words = Give.WORDS[kind] or "gave them something they could use"
    if need >= 0.6 then words = words .. " when they badly needed it" end
    Bond.deed(rec, who, "gift", whom, body, st, { v = 1 + Give.MOST * need, need = kind or "none", needV = Give.GOT * need, words = words })
    Goals.news(rec.id)
    HN.log(Store.fullName(rec) .. " takes " .. tostring(e.d) .. " from " .. whom .. (need >= 0.6 and ", and badly needed it" or ""))
end

function Give.fromYou(id, player, item)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    local from = item:getContainer()
    if body == nil or rec == nil or from == nil then return false, "gone" end
    local e = Carry.read(item)
    local ok, why, need, kind = Give.offer(rec, st, e, item)
    Give.last = { id = id, from = "you", kind = kind, need = need, d = e.d, why = why }
    if not ok then
        HN.log(Store.fullName(rec) .. " will not take " .. tostring(e.d) .. " (" .. why .. ")")
        return false, why, need
    end
    player:removeFromHands(item)
    from:Remove(item)
    if st.talk ~= nil and st.talk.robs == "on" then
        st.talk.robs = "off"
        Carry.put(rec, e)
        Goals.news(rec.id)
        HN.log(Store.fullName(rec) .. " takes " .. tostring(e.d) .. " off you")
        return true, nil, need
    end
    if HN.Word ~= nil then HN.Word.turn(rec, HN.Grudge.key(player), e.d, 1 + Give.MOST * need) end
    Give.take(body, rec, st, e, need, kind, HN.Grudge.key(player), "you")
    if HN.Word ~= nil then HN.Word.brought(rec, HN.Grudge.key(player), kind, body, st) end
    return true, nil, need
end

function Give.spare(rec, kind)
    local now = Needs.now()
    if kind == "food" then
        local op = Pack.opener(rec)
        local e, s = Carry.best(rec, function(x)
            local f = Pack.fill(x, now, op)
            if f == nil or f < Give.LEAST then return nil end
            return -f + (Pack.daysLeft(x, now) ~= nil and 0.05 or 0) - Pack.bad(x) * 0.5
        end)
        if e == nil then return nil end
        return e, Give.short(rec, "food", Pack.fill(e, now, op)), s
    elseif kind == "water" then
        local e = Carry.best(rec, function(x)
            if x.fp == nil or (x.fl or 0) <= 0.05 or x.sl then return nil end
            return -x.fl
        end)
        if e == nil then return nil end
        return e, Give.short(rec, "water", e.fl * e.fp * 2)
    elseif kind == "care" then
        local e = Treat.pick(rec, false)
        if e == nil then return nil end
        return e, Give.short(rec, "care", 1)
    end
    return nil
end

function Give.would(rec, st, who, kind, need)
    local e, after = Give.spare(rec, kind)
    if e == nil then return nil, "none" end
    local like = Bond.trust(rec, who) + (Traits.personality(rec, "kindness") - 50) * Give.KIND
    local v = like + need * Give.PLAIN - after * Give.OWN
    if Grey.over(rec, st, "give.away", v - Give.LINE, Give.GREY, HN.now()) then return e end
    if like + need * Give.PLAIN > Give.LINE + Give.GREY and after > 0.3 then return nil, "short" end
    return nil, "dontknow"
end

function Give.yourNeed(player, kind)
    local lv = 0
    if kind == "food" then lv = player:getMoodles():getMoodleLevel(MoodleType.HUNGRY)
    elseif kind == "water" then lv = player:getMoodles():getMoodleLevel(MoodleType.THIRST)
    elseif HN.Tend.youHurt(player) then return 0.8 end
    return math.min(1, lv * 0.35)
end

function Give.toYou(id, player, kind)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil then return nil, "gone" end
    local e, why = Give.would(rec, st, HN.Grudge.key(player), kind, Give.yourNeed(player, kind))
    Give.last = { id = id, to = "you", kind = kind, why = why, d = e ~= nil and e.d or nil }
    if e == nil then return nil, why end
    local item = Carry.make(e)
    if item == nil or not Carry.drop(rec, e) then return nil, "none" end
    player:getInventory():AddItem(item)
    if HN.Word ~= nil then HN.Word.turn(rec, HN.Grudge.key(player), e.d, 6, true) end
    HN.log(Store.fullName(rec) .. " gives you " .. tostring(e.d))
    return e
end

return Give
