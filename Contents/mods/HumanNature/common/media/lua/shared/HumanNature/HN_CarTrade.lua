local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Thread = require "HumanNature/HN_Thread"
local Trade = require "HumanNature/HN_Trade"
local Give = require "HumanNature/HN_Give"
local Wheels = require "HumanNature/HN_Wheels"
local Cars = require "HumanNature/HN_Cars"
local Worth = require "HumanNature/HN_CarWorth"
local Keys = require "HumanNature/HN_CarKeys"
require "HumanNature/HN_CarTheft"
local Fuel = require "HumanNature/HN_Fuel"

local CT = {}
HN.CarTrade = CT

CT.ON = true
CT.NEAR = 60
CT.BOOT = 12
CT.BASE = { least = 4, room = 0.05, speed = 0.06, seat = 0.8, sound = 0.07, armour = 1.5, petrol = 0.25 }
CT.NEED, CT.ANOTHER = 1.5, 0.4
CT.LEND = 22
CT.LEND_NEED = 10
CT.DAY, CT.LATE = 1440, 2880
CT.BACK = 25
CT.DRAW = 4
CT.ENVY = { 1.1, 2 }
CT.count = { sold = 0, bought = 0, lent = 0, back = 0, late = 0 }
CT.last = nil

local floor, max, min = math.floor, math.max, math.min
local function name(rec) return Store.fullName(rec) end
local function did(what, id) CT.last = { what = what, id = id } end

function CT.find(kid, x, y, r)
    if kid == nil then return nil end
    local l = Cars.snapshot(HN.now())
    for i = 1, #l do
        local v = l[i].v
        if not v:isRemovedFromWorld() and v:getKeyId() == kid and (x == nil or HN.dist2(v:getX(), v:getY(), x, y) <= (r or CT.NEAR) ^ 2) then return v end
    end
    return nil
end
function CT.owner(v)
    local id = Wheels.claimed[v:getSqlId()]
    local rec = id ~= nil and Store.get(id) or nil
    return rec ~= nil and rec.carId == v:getSqlId() and rec or nil
end
function CT.forSale(rec, e)
    if not CT.ON or e.kid == nil or rec.lent ~= nil or rec.ride ~= nil then return false end
    local h = Cars.holder(rec)
    if h == nil or h.carId == nil then return false end
    local v = CT.find(e.kid, rec.x, rec.y)
    return v ~= nil and v:getSqlId() == h.carId and not HN.Drive.playerAboard(v)
end
function CT.label(rec, e)
    if not CT.ON or e.kid == nil then return nil end
    local v = CT.find(e.kid, rec.x, rec.y)
    if v == nil then return nil end
    return getText("IGUI_HN_car_key", HN.CarInfo ~= nil and HN.CarInfo.name(tostring(v:getScriptName())) or tostring(e.d))
end

function CT.price(k, litres)
    local B = CT.BASE
    return B.least + (k.b or 0) * B.room + max(0, (k.t or 80) - 60) * B.speed + (k.s or 4) * B.seat + (k.c or 60) * B.sound + (k.a or 0) * B.armour + (litres or 0) * B.petrol
end
function CT.value(book, e)
    if not CT.ON or e.kid == nil then return nil end
    local list = book.list or {}
    local at = list[1]
    local v = CT.find(e.kid, at ~= nil and at.x or nil, at ~= nil and at.y or nil)
    if v == nil then return nil end
    local others = 0
    for i = 1, #list do
        local r = list[i]
        if r.car ~= nil or r.carId ~= nil and r.carId ~= v:getSqlId() then others = others + 1 end
    end
    local tank = v:getPartById("GasTank")
    return CT.price(Worth.facts(v, true), tank ~= nil and tank:getContainerContentAmount() or 0) * (others > 0 and CT.ANOTHER or CT.NEED)
end

function CT.toThem(rec, kid)
    local v = CT.find(kid, rec.x, rec.y)
    if v == nil then return false end
    local o = CT.owner(v)
    if o ~= nil and o ~= rec then return false end
    if v:getModData().hnYours == true and HN.Feud.together(rec, HN.Grudge.key(getSpecificPlayer(0))) then return false end
    local to = nil
    local l = Cars.mates(rec)
    for i = 1, #l do if to == nil and l[i].carId == nil and l[i].car == nil then to = l[i] end end
    if to == nil then return false end
    v:getModData().hnYours = nil
    HN.CarTheft.mine(v, false)
    if to ~= rec then Keys.give(rec, to, kid) end
    Cars.claim(to, v, "a swap")
    to.carKid = kid
    CT.count.bought = CT.count.bought + 1
    did("theirs", to.id)
    return true
end
function CT.toYou(rec, kid)
    local v = CT.find(kid, rec.x, rec.y)
    if v == nil then return false end
    local o = CT.owner(v)
    if o == nil or o ~= rec and not (o.hh ~= nil and o.hh == rec.hh) then return false end
    Wheels.claimed[o.carId] = nil
    o.carId, o.carAt, o.carNeed, o.carKid = nil, nil, nil, nil
    v:getModData().hnYours = true
    HN.CarTheft.mine(v)
    CT.count.sold = CT.count.sold + 1
    did("yours", o.id)
    HN.log(name(o) .. " has sold you their car")
    if HN.proof ~= nil then HN.proof("sold you a car", o, tostring(v:getScriptName())) end
    return true
end
local seal = Trade.seal
Trade.seal = function(id, player, yours, theirs)
    local verdict, r = seal(id, player, yours, theirs)
    if verdict ~= nil and CT.ON then
        local rec = Store.get(id)
        for i = 1, #theirs do if theirs[i].kid ~= nil then HN.tryOnce("cartrade.you", CT.toYou, rec, theirs[i].kid) end end
        for i = 1, #yours do if yours[i].e.kid ~= nil then HN.tryOnce("cartrade.them", CT.toThem, rec, yours[i].e.kid) end end
    end
    return verdict, r
end
local worth = Give.worthHook
Give.worthHook = function(rec, st, e, item)
    if CT.ON and e.kid ~= nil and rec.lent == nil and Cars.holder(rec) == nil then
        local v = CT.find(e.kid, rec.x, rec.y)
        if v ~= nil and v:getModData().hnYours == true then return 0.9, "safety" end
    end
    if worth ~= nil then return worth(rec, st, e, item) end
    return nil
end
local fromYou = Give.fromYou
Give.fromYou = function(id, player, item)
    local e = CT.ON and Carry.read(item) or nil
    local kid = e ~= nil and e.kid or nil
    local ok, why, need = fromYou(id, player, item)
    if ok and kid ~= nil then HN.tryOnce("cartrade.gift", CT.toThem, Store.get(id), kid) end
    return ok, why, need
end

local seen = {}
function CT.boot(rec)
    if not CT.ON or rec.lent ~= nil then return {} end
    local h = Cars.holder(rec)
    if h == nil or h.carId == nil then return {} end
    local v = Cars.find(h.carId)
    if v == nil or HN.dist2(v:getX(), v:getY(), rec.x, rec.y) > CT.BOOT * CT.BOOT then return {} end
    local _, c = HN.Car.boot(v)
    local out, new = {}, {}
    local items = c ~= nil and c:getItems() or nil
    for i = 0, items ~= nil and items:size() - 1 or -1 do
        local it = items:get(i)
        local e = seen[it]
        if e == nil then e = Carry.read(it) end
        if e ~= nil then
            new[it] = e
            out[#out + 1] = e
        end
    end
    seen = new
    return out
end
function CT.drop(e)
    for it, x in pairs(seen) do
        if x == e then
            local c = it:getContainer()
            if c ~= nil then
                c:DoRemoveItem(it)
                c:setDrawDirty(true)
            end
            seen[it] = nil
            return true
        end
    end
    return false
end

function CT.lends(rec, st, who)
    local h = Cars.holder(rec)
    if h == nil or h.carId == nil or rec.lent ~= nil then return false, "nocar" end
    local v = Cars.find(h.carId)
    if v == nil or HN.dist2(v:getX(), v:getY(), rec.x, rec.y) > CT.NEAR * CT.NEAR then return false, "far" end
    if Keys.has(rec, v) ~= true then return false, "key" end
    if rec.tv ~= nil or rec.vis ~= nil or rec.mis ~= nil then return false, "need" end
    local line = CT.LEND + CT.LEND_NEED * (1 - Traits.personality(rec, "trust") / 100) - (Traits.personality(rec, "kindness") - 50) * 0.1
    if not HN.Grey.over(rec, st, "car.lend", Bond.trust(rec, who) - line, 3, HN.now()) then return false, "trust" end
    return true, nil, v, h
end
function CT.lend(rec, st, player)
    local who = Grudge.key(player)
    local ok, why, v, h = CT.lends(rec, st, who)
    if not ok then return false, why end
    local _, from = Keys.has(rec, v)
    if from == "you" then return false, "key" end
    from = from or rec
    local e = Keys.carried(from, v:getKeyId())
    if e == nil then return false, "key" end
    local item = Carry.make(e)
    if item == nil or not Carry.drop(from, e) then return false, "key" end
    player:getInventory():AddItem(item)
    rec.lent = { who = who, kid = v:getKeyId(), id = h.carId, due = HN.Places.now() + CT.DAY, x = floor(v:getX()), y = floor(v:getY()) }
    Store.markHouse("carlent", rec.id, { id = h.carId })
    CT.count.lent = CT.count.lent + 1
    did("lent", rec.id)
    HN.log(name(rec) .. " lends you the car for a day")
    if HN.proof ~= nil then HN.proof("lent you the car", rec, tostring(v:getScriptName())) end
    return true
end
function CT.isLent(v, who)
    if Store.houseCount("carlent") == 0 then return false end
    local o = CT.owner(v)
    if o == nil then return false end
    local l = Cars.mates(o)
    for i = 1, #l do if l[i].lent ~= nil and l[i].lent.id == v:getSqlId() and l[i].lent.who == who then return true end end
    return false
end

local function back(rec, v, player)
    local l = rec.lent
    rec.lent = nil
    local inv = player:getInventory()
    local item = inv:haveThisKeyId(l.kid)
    if item ~= nil then
        player:removeFromHands(item)
        item:getContainer():Remove(item)
        local e = Carry.read(item)
        e.kid = l.kid
        Carry.put(rec, e)
    end
    local h = Cars.holder(rec)
    if h ~= nil and h.carId == l.id then h.carAt = { x = floor(v:getX()), y = floor(v:getY()) } end
    CT.count.back = CT.count.back + 1
    did("back", rec.id)
    Bond.deed(rec, l.who, "word", "you", nil, nil, { v = 3, words = "brought their car back" })
    local body = HN.RT.bodies[rec.id]
    if body ~= nil then Talk.say(rec.id, body, Talk.wording("ride.lentback", Talk.manner(rec, HN.RT.walkState(rec.id)))) end
end
function CT.step(now)
    if not CT.ON or Store.houseCount("carlent") == 0 or CT.at ~= nil and now - CT.at < 5000 and now >= CT.at then return end
    CT.at = now
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local nowMin = HN.Places.now()
    for id in pairs(Store.houses("carlent")) do
        local rec = Store.get(id)
        local l = rec ~= nil and rec.lent or nil
        if l == nil then Store.markHouse("carlent", id, nil) return
        else
            local v = Cars.find(l.id)
            if v ~= nil and player:getVehicle() ~= v and HN.dist2(player:getX(), player:getY(), v:getX(), v:getY()) > 9
                and (HN.dist2(v:getX(), v:getY(), l.x, l.y) <= CT.BACK * CT.BACK or HN.RT.bodies[rec.id] ~= nil and HN.dist2(v:getX(), v:getY(), rec.x, rec.y) <= CT.BACK * CT.BACK)
                and (l.gone or nowMin > l.due) and math.abs(v:getCurrentSpeedKmHour()) < 1 then
                HN.tryOnce("cartrade.back", back, rec, v, player)
            elseif v ~= nil and not l.gone and HN.dist2(v:getX(), v:getY(), l.x, l.y) > CT.BACK * CT.BACK then l.gone = true
            elseif nowMin > l.due + CT.LATE then
                rec.lent = nil
                CT.count.late = CT.count.late + 1
                did("late", rec.id)
                Grudge.add(rec, l.who, 30, nil, { k = "struck", what = "never bringing their car back" })
                local h = Cars.holder(rec)
                if h ~= nil and h.carId == l.id then Cars.giveUp(h, "stolen") end
                if v ~= nil then v:getModData().hnYours = true end
                HN.log(name(rec) .. " will not see their car again, and knows who has it")
            end
        end
    end
end
function CT.reset() CT.at, seen = nil, {} end

function CT.yours(player, r)
    local v = player:getVehicle()
    if v ~= nil and v:getModData().hnYours == true then return v end
    if not HN.CarTheft.mineNear(player:getX(), player:getY(), r + 10) then return nil end
    local l = Cars.snapshot(HN.now())
    for i = 1, #l do
        v = l[i].v
        if not v:isRemovedFromWorld() and v:getModData().hnYours == true and HN.dist2(v:getX(), v:getY(), player:getX(), player:getY()) <= r * r then return v end
    end
    return nil
end
local more = Party.more
Party.more = function(rec, who)
    local v = more ~= nil and more(rec, who) or 0
    if CT.ON and Cars.holder(rec) == nil then
        local has = false
        if Party.isYou(who) then
            local p = getSpecificPlayer(0)
            has = p ~= nil and HN.CarTheft.mineNear(p:getX(), p:getY(), 40)
        else
            local o = Store.get(who)
            has = o ~= nil and Cars.holder(o) ~= nil
        end
        if has then v = v + CT.DRAW end
    end
    return v
end

function CT.opinion(rec, v)
    local k = Worth.facts(v, true)
    if Cars.holder(rec) == nil and (k.c or 60) >= 50 and Traits.personality(rec, "ambition") >= 50 then return "want" end
    if (k.c or 60) < 35 then return "poor" end
    if (k.t or 80) >= 110 then return "fast" end
    if (k.b or 50) >= 100 then return "big" end
    if (k.l or 60) >= 85 then return "loud" end
    return "good"
end
local function opinion(c, word)
    if c.car == nil then
        local v = c.player ~= nil and CT.yours(c.player, 15) or nil
        c.car = v ~= nil and CT.opinion(c.rec, v) or "none"
    end
    return c.car == word
end
local said = {}
Thread.facts["car.yours"] = function(c) return not opinion(c, "none") end
Thread.facts["car.want"] = function(c) return opinion(c, "want") end
Thread.facts["car.poor"] = function(c) return opinion(c, "poor") end
Thread.facts["car.fast"] = function(c) return opinion(c, "fast") end
Thread.facts["car.big"] = function(c) return opinion(c, "big") end
Thread.facts["car.loud"] = function(c) return opinion(c, "loud") end
Thread.facts["car.theirs"] = function(c) return Cars.holder(c.rec) ~= nil and c.rec.lent == nil and c.rec.ride == nil end
Thread.facts["lend.yes"] = function(c) return said[c.id] == "yes" end
Thread.facts["lend.far"] = function(c) return said[c.id] == "far" or said[c.id] == "key" or said[c.id] == "nocar" end
Thread.facts["lend.need"] = function(c) return said[c.id] == "need" end
Thread.effects["borrow"] = function(c)
    local ok, why = CT.lend(c.rec, c.st, c.player)
    said[c.id] = ok and "yes" or why
end

return CT
