local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Travel = require "HumanNature/HN_Travel"

local Lift = {}
HN.Lift = Lift

Lift.ON = true
Lift.R = 12
Lift.LEAST = 150
Lift.THERE = 60
Lift.ASTRAY = 350
Lift.DAY = 1440
Lift.WHY = { danger = true, food = true, find = true, roam = true, home = true, fuel = true }
Lift.count = { asked = 0, taken = 0, there = 0, astray = 0 }

local function sqrtDist(ax, ay, bx, by) return math.sqrt(HN.dist2(ax, ay, bx, by)) end

function Lift.way(rec, who)
    local tv = rec.tv
    if not Lift.ON or tv == nil or tv.st ~= "go" or not Lift.WHY[tv.why] or tv.mis ~= nil or tv.car or tv.byCar or rec.party ~= nil or Party.of(rec.id) ~= nil or rec.ride ~= nil or rec.held ~= nil then return nil end
    if rec.carId ~= nil or sqrtDist(rec.x, rec.y, tv.x, tv.y) < Lift.LEAST then return nil end
    local st = HN.RT.walkState(rec.id)
    if st.fleeing or st.asleep or HN.Defend.isHostile(rec, st) or Bond.trust(rec, who) < 0 or HN.Grudge.level(rec, who) > HN.Grudge.goodLevel(rec, who) then return nil end
    return tv
end
local function wheels(player)
    if player:getVehicle() ~= nil then return true end
    return HN.CarOrders ~= nil and HN.CarOrders.car(player, "carfuel") ~= nil
end

function Lift.take(rec, who)
    local tv = Lift.way(rec, who)
    if tv == nil then return false end
    rec.lift = { x = tv.x, y = tv.y, why = tv.why, back = tv.back, o = tv.o, kind = tv.kind, who = who, at = HN.Places.now(), d = sqrtDist(rec.x, rec.y, tv.x, tv.y) }
    Travel.stop(rec)
    Party.join(rec, who, "need")
    Lift.any = true
    Lift.count.taken = Lift.count.taken + 1
    if HN.proof ~= nil then HN.proof("given a lift", rec, "to " .. math.floor(tv.x) .. "," .. math.floor(tv.y)) end
    return true
end

local function out(rec, body, thought, good)
    local l = rec.lift
    rec.lift = nil
    if body ~= nil then Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end
    if good then Bond.deed(rec, l.who, "word", "you", nil, nil, { v = 10, words = "gave them a lift" }) end
    if rec.ride ~= nil then HN.Ride.alight(rec.id, "that is as far as they go") end
    if rec.party ~= nil and rec.party.w == l.who then Party.leave(rec, "the lift is over", true) end
    if l.why ~= "home" or rec.home ~= nil then
        local tv = Travel.start(rec, l.why, l.x, l.y, { back = l.back, o = l.o }, HN.Places.now())
        if tv ~= nil then tv.kind = l.kind end
    end
end

function Lift.ride(rec, body, player)
    local l = rec.lift
    if rec.party == nil or rec.party.w ~= l.who then rec.lift = nil return end
    local x, y = rec.x, rec.y
    if body ~= nil then x, y = body:getX(), body:getY() end
    local d = sqrtDist(x, y, l.x, l.y)
    local stands = rec.ride == nil or HN.Ride.stands(HN.Ride.cars[rec.id])
    if d <= Lift.THERE then
        if not l.said and body ~= nil and not stands then
            l.said = true
            Talk.say(rec.id, body, Talk.wording("ride.liftnear", Talk.manner(rec, HN.RT.walkState(rec.id))))
        end
        if stands then
            Lift.count.there = Lift.count.there + 1
            out(rec, body, "ride.liftthere", true)
        end
    elseif (d > l.d + Lift.ASTRAY or HN.Places.now() - l.at > Lift.DAY) and stands then
        Lift.count.astray = Lift.count.astray + 1
        out(rec, body, "ride.liftastray", false)
    end
end

function Lift.step(now)
    local player = getSpecificPlayer(0)
    if not Lift.ON or player == nil then return end
    if Lift.any ~= false then
        local any = false
        for _, id in ipairs(Party.of(HN.Grudge.key(player)) or {}) do
            local rec = Store.get(id)
            if rec ~= nil and rec.lift ~= nil then
                any = true
                HN.tryOnce("lift.ride", Lift.ride, rec, HN.RT.bodies[id], player)
            end
        end
        Lift.any = any
    end
    if Lift.askAt ~= nil and now - Lift.askAt < 5000 and now >= Lift.askAt then return end
    Lift.askAt = now
    local who = HN.Grudge.key(player)
    for id, body in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.tv ~= nil and not rec.tv.lift and HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) <= Lift.R * Lift.R then
            local st = HN.RT.walkState(id)
            if st.seesPlayer and Lift.way(rec, who) ~= nil then
                if not wheels(player) then return end
                rec.tv.lift = true
                Lift.count.asked = Lift.count.asked + 1
                Talk.say(id, body, Talk.wording("ride.liftask", Talk.manner(rec, st)))
                HN.log(Store.fullName(rec) .. " asks you for a lift")
                return
            end
        end
    end
end
function Lift.reset() Lift.any, Lift.askAt = nil, nil end

Thread.facts["lift.wants"] = function(c) return c.rec.tv ~= nil and c.rec.tv.lift == true and Lift.way(c.rec, c.who) ~= nil and wheels(c.player) end
Thread.facts["lift.on"] = function(c) return c.rec.lift ~= nil end
Thread.slots["liftto"] = function(c) local t = c.rec.lift or c.rec.tv return t ~= nil and HN.Where.spot(t.x, t.y) or nil end
Thread.effects["lift"] = function(c) Lift.take(c.rec, c.who) end

return Lift
