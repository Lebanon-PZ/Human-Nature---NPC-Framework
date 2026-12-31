local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
require "HumanNature/HN_Runtime"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Meet = require "HumanNature/HN_Meet"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Give = require "HumanNature/HN_Give"
local Tend = require "HumanNature/HN_Tend"
local Mood = require "HumanNature/HN_Mood"
local Folk = require "HumanNature/HN_Folk"
local Thread = require "HumanNature/HN_Thread"
local Missed = require "HumanNature/HN_Missed"
local Bury = require "HumanNature/HN_Bury"

local Comfort = {}
HN.Comfort = Comfort

Comfort.ON = true
Comfort.WAIT_LEAST, Comfort.WAIT_MS = 6000, 45000
Comfort.R = 40
Comfort.WITH_R = 10
Comfort.GRIEF = 12
Comfort.DAYS = 5
Comfort.AGAIN = 3 * 1440
Comfort.FRIEND = 8
Comfort.NEED = 0.3
Comfort.EASE, Comfort.EASE_GRAVE = 0.7, 0.85
Comfort.LOOK_MS, Comfort.NONE_MS = 10000, 120000
Comfort.count = { gifts = 0, funerals = 0, yours = 0 }

local floor = math.floor
local function ease(rec, by) if rec.grief ~= nil then rec.grief.v = Mood.grieving(rec) * by rec.grief.at = Places.now() end end

function Bury.invited(rec, e)
    if not Comfort.ON or rec.held ~= nil then return false end
    if not (e.hh ~= nil and e.hh == rec.hh or e.grp ~= nil and e.grp == rec.grp) then return false end
    return Bond.trust(rec, e.id) > Bury.HATED
end
function Bury.waitHook(rec, e, g, now)
    if not Comfort.ON then return false end
    if g.waitAt == nil then g.waitAt = now end
    if now - g.waitAt >= Comfort.WAIT_MS then return false end
    local coming, any, at = false, false, e.g or rec
    for id, b in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walk[id]
        if id ~= rec.id and r ~= nil and st ~= nil and not st.asleep and (Bury.cares(r, e) or Bury.invited(r, e)) and HN.dist2(b:getX(), b:getY(), at.x, at.y) <= Comfort.R * Comfort.R then
            any = true
            if st.goal ~= nil and st.goal.name == "mourn" and not st.goal.stood then coming = true end
        end
    end
    return any and (coming or now - g.waitAt < Comfort.WAIT_LEAST)
end
local eased = Bury.eased
Bury.eased = function(rec)
    eased(rec)
    if not Comfort.ON then return end
    ease(rec, Comfort.EASE_GRAVE)
    local body, p = HN.RT.bodies[rec.id], getSpecificPlayer(0)
    if body == nil or p == nil or p:isDead() or HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > Comfort.WITH_R * Comfort.WITH_R then return end
    Grudge.deed(rec, Grudge.key(p), "time", nil, { v = 4, words = "stood with them at a grave" })
end

local function grieves(rec)
    local g = rec.grief
    return g ~= nil and Places.now() - (g.first or g.at) <= Comfort.DAYS * 1440 and Mood.grieving(rec) >= Comfort.GRIEF
end
Comfort.grieves = grieves
local grief = Mood.grief
Mood.grief = function(rec, name)
    grief(rec, name)
    if rec.grief ~= nil then rec.grief.first = Places.now() end
end
local function lately(rec, who) return rec.comf ~= nil and rec.comf[who] ~= nil and Places.now() - rec.comf[who] < Comfort.AGAIN end
local function mark(rec, who)
    rec.comf = rec.comf or {}
    local old = {}
    for k, at in pairs(rec.comf) do if Places.now() - at >= Comfort.AGAIN then old[#old + 1] = k end end
    for i = 1, #old do rec.comf[old[i]] = nil end
    rec.comf[who] = Places.now()
end
local function near(rec, id) return Party.kin(rec, id) or Bond.trust(rec, id) >= Comfort.FRIEND end

function Comfort.look(body, rec, st, now)
    if st.ppl == nil or st.comfAt ~= nil and now < st.comfAt then return nil end
    st.comfAt = now + Comfort.LOOK_MS
    if Goals.busy(st) or st.asleep or st.fleeing or st.feud ~= nil or st.meal ~= nil or st.down ~= nil or rec.held ~= nil then return nil end
    for id, e in pairs(st.ppl) do
        local o, ost = Store.get(id), HN.RT.walk[id]
        if o ~= nil and ost ~= nil and HN.RT.bodies[id] ~= nil and now - e.at <= Meet.FORGET_MS and e.z == floor(body:getZ()) and grieves(o) and not lately(rec, id) and near(rec, id)
            and not (ost.asleep or ost.talk ~= nil or ost.tended ~= nil or Goals.urgent(ost)) then
            local thing = Give.would(rec, st, id, "food", Comfort.NEED)
            if thing ~= nil and Carry.fits(o, thing) then
                if st.goal ~= nil then st.goal.paused = true Goals.stopUse(st.goal) if rec.goalX ~= nil then HN.Walk.halt(body, rec) end end
                mark(rec, id)
                ost.comfort = thing
                st.help = { id = id, kind = "give", e = thing, at = now }
                HN.log(Store.fullName(rec) .. " brings " .. Store.fullName(o) .. ", who is grieving, " .. tostring(thing.d))
                return id
            end
            st.comfAt = now + Comfort.NONE_MS
            return nil
        end
    end
    return nil
end
local look = Tend.look
Tend.look = function(body, rec, st, now)
    local best = look(body, rec, st, now)
    if best ~= nil or not Comfort.ON then return best end
    return HN.tryOnce("comfort.look", Comfort.look, body, rec, st, now)
end
local worth = Give.worthHook
Give.worthHook = function(rec, st, e, item)
    local need, kind = nil, nil
    if worth ~= nil then need, kind = worth(rec, st, e, item) end
    if st ~= nil and st.comfort ~= nil and st.comfort == e then return math.max(need or 0, Comfort.NEED), kind or "food" end
    return need, kind
end
local take = Give.take
Give.take = function(body, rec, st, e, need, kind, who, whom)
    take(body, rec, st, e, need, kind, who, whom)
    if st == nil or st.comfort == nil or st.comfort ~= e then return end
    st.comfort = nil
    ease(rec, Comfort.EASE)
    Mood.spoke(rec)
    Comfort.count.gifts = Comfort.count.gifts + 1
    local o = Store.get(who)
    if o ~= nil then Missed.say(o, "council.sorryhere", {}) end
end

function Comfort.hour(id)
    local rec = Store.get(id)
    if not Comfort.ON or rec == nil or rec.grief == nil or rec.hh == nil or HN.RT.bodies[id] ~= nil or not grieves(rec) then return nil end
    for _, oid in ipairs(House.members(rec.hh)) do
        local o = oid ~= id and HN.RT.bodies[oid] == nil and Store.get(oid) or nil
        if o ~= nil and o.x ~= nil and rec.x ~= nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= Comfort.R * Comfort.R and not lately(o, id) and near(o, id) then
            local e = Give.would(o, { ppl = {} }, id, "food", Comfort.NEED)
            if e ~= nil and Carry.fits(rec, e) and Carry.drop(o, e) then
                mark(o, id)
                Carry.put(rec, e)
                Bond.deed(rec, oid, "gift", Store.fullName(o), nil, nil, { words = "was there when they lost somebody" })
                ease(rec, Comfort.EASE)
                Comfort.count.gifts = Comfort.count.gifts + 1
                HN.log(Store.fullName(o) .. " (far away) looks after " .. Store.fullName(rec) .. ", who is grieving")
                return oid
            end
        end
    end
    return nil
end
HN.Sched:onClock("hour", "comfort.hour", function(id) HN.tryOnce("comfort.hour", Comfort.hour, id) end, true)

local died = Folk.died
Folk.died = function(rec, body)
    local p = Comfort.ON and body ~= nil and getSpecificPlayer(0) or nil
    if p ~= nil and not p:isDead() and Party.kin(rec, Grudge.key(p)) then
        Store.houses("yourloss")[Grudge.key(p)] = { f = tostring(rec.first), at = Places.now(), by = {} }
    end
    return died(rec, body)
end
local function loss(c)
    local l = Store.houses("yourloss")[c.who]
    if l == nil or c.min - l.at < 30 or c.min - l.at > Comfort.DAYS * 1440 or l.by[c.id] then return nil end
    return l
end
Thread.facts["you.lost"] = function(c) return Comfort.ON and loss(c) ~= nil and near(c.rec, c.who) and Bond.love(c.rec, c.who) > 0 end
Thread.facts["comfort.has"] = function(c) return Give.would(c.rec, c.st, c.who, "food", Comfort.NEED) ~= nil end
Thread.slots["yourlost"] = function(c) local l = Store.houses("yourloss")[c.who] return l ~= nil and l.f or nil end
Thread.effects["comfort"] = function(c, word)
    local l = Store.houses("yourloss")[c.who]
    if word == "came" and l ~= nil then l.by[c.id] = true Comfort.count.yours = Comfort.count.yours + 1
    elseif word == "take" then
        local e = Give.would(c.rec, c.st, c.who, "food", Comfort.NEED)
        local item = e ~= nil and Carry.make(e) or nil
        if item ~= nil and Carry.drop(c.rec, e) then c.player:getInventory():AddItem(item) HN.log(Store.fullName(c.rec) .. " gives you " .. tostring(e.d)) end
        Bond.deed(c.rec, c.who, "word", "you")
    end
end

do
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["council.yourloss"] == nil then Thread.load(true) end
end

return Comfort
