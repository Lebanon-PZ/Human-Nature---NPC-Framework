local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Order = require "HumanNature/HN_Order"
local Bond = require "HumanNature/HN_Bond"
local Come = require "HumanNature/HN_Come"
local Thread = require "HumanNature/HN_Thread"
local Ch = require "HumanNature/HN_Chauffeur"

local MeetAt = {}
HN.MeetAt = MeetAt

MeetAt.EAR = 15
MeetAt.LEAST = 25
MeetAt.YES = 6
MeetAt.count = { yes = 0, no = 0 }
Come.SCORE.meet, Come.SCORE.base = 45, 45

function MeetAt.who(player, ear)
    ear = ear or MeetAt.EAR
    local key, out = HN.Grudge.key(player), {}
    local l = Party.of(key) or {}
    local said = nil
    for i = 1, #l do
        local rec = Store.get(l[i])
        if rec ~= nil and rec.party ~= nil and not rec.dead and rec.come == nil then
            local body = HN.RT.bodies[rec.id]
            local near = body ~= nil and HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) <= ear * ear and math.floor(body:getZ()) == math.floor(player:getZ())
            if near and not HN.RT.walkState(rec.id).asleep then out[#out + 1] = { rec = rec }
            elseif not near then
                if said == nil then
                    local no, set = HN.Send.noCall()
                    said = no == nil and { by = key, x = set.x, y = set.y, z = set.z, ch = set.ch, r = set.r } or false
                end
                if said and HN.Air.hears(rec, said) ~= nil then out[#out + 1] = { rec = rec, air = said.ch } end
            end
        end
    end
    return out
end

function MeetAt.would(rec, who, x, y)
    if rec.party ~= nil and rec.party.why == "fear" then return true end
    local st = HN.RT.walkState(rec.id)
    local forIt = Bond.trust(rec, who) + Order.together(rec, who) * Order.TOGETHER + MeetAt.YES
    local cost = Come.cost(rec, x, y)
    if HN.Grey.over(rec, st, "meetat", forIt - cost, 3, HN.now()) then return true end
    return false, cost > 14 and "far" or "trust"
end

local function answer(q, thought)
    local rec, body = q.rec, HN.RT.bodies[q.rec.id]
    if q.air ~= nil then
        HN.tryOnce("meetat.air", HN.Air.speak, rec, thought, nil, { kind = "check", ch = q.air })
    elseif body ~= nil then Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end
end

function MeetAt.tell(q, player, x, y, why2)
    local rec, who = q.rec, HN.Grudge.key(player)
    local yes, why = MeetAt.would(rec, who, x, y)
    if not yes then
        MeetAt.count.no = MeetAt.count.no + 1
        answer(q, why == "far" and "ride.meetfar" or "ride.meetno")
        return false, why
    end
    local st = HN.RT.walkState(rec.id)
    if st.ord ~= nil then Order.drop(rec, st) end
    if rec.ride ~= nil then HN.tryOnce("meetat.out", HN.Ride.alight, rec.id, "they are to meet you somewhere") end
    Come.start(rec, x, y, 0, who, why2 or "meet")
    MeetAt.count.yes = MeetAt.count.yes + 1
    answer(q, why2 == "base" and "ride.baseyes" or "ride.meetyes")
    if HN.proof ~= nil then HN.proof(why2 == "base" and "back to base" or "meet me there", rec, math.floor(x) .. "," .. math.floor(y) .. (q.air ~= nil and " (radio)" or "")) end
    return true
end
function MeetAt.all(player, x, y)
    local l, n = MeetAt.who(player), 0
    for i = 1, #l do if MeetAt.tell(l[i], player, x, y) then n = n + 1 end end
    return n, #l
end

function MeetAt.base(player, ear)
    local home = Ch.home(player)
    if home == nil then return 0, 0 end
    local l, n = MeetAt.who(player, ear), 0
    for i = 1, #l do if MeetAt.tell(l[i], player, home.x, home.y, "base") then n = n + 1 end end
    return n, #l
end

function MeetAt.places(player)
    local l, out = HN.tryOnce("meetat.places", Ch.places, player) or {}, {}
    for i = 1, #l do
        if (l[i].kind == "mark" or l[i].kind == "base") and HN.dist2(l[i].x, l[i].y, player:getX(), player:getY()) > MeetAt.LEAST * MeetAt.LEAST then out[#out + 1] = l[i] end
    end
    return out
end
local said = {}
Thread.facts["meet.can"] = function(c) return c.player ~= nil and c.player:getVehicle() == nil and c.rec.party ~= nil and c.rec.party.w == c.who and c.rec.party.lost == nil and (Ch.home(c.player) ~= nil or #MeetAt.places(c.player) > 0) end
Thread.facts["meet.yes"] = function(c) return said[c.id] == "yes" end
Thread.facts["meet.far"] = function(c) return said[c.id] == "far" end
Thread.facts["meet.home"] = function(c) return Ch.home(c.player) ~= nil end
Thread.effects["meetat"] = function(c, to)
    if to == "home" then to = Ch.home(c.player) end
    if type(to) ~= "table" then said[c.id] = "trust" return end
    local yes, why = MeetAt.would(c.rec, c.who, to.x, to.y)
    said[c.id] = yes and "yes" or why
    if yes then
        Come.start(c.rec, to.x, to.y, 0, c.who, "meet")
        MeetAt.count.yes = MeetAt.count.yes + 1
    else MeetAt.count.no = MeetAt.count.no + 1 end
end
local enter = Thread.enter
Thread.enter = function(c, id, step, voice, again)
    local key, args, picks, leave = enter(c, id, step, voice, again)
    if id == "ride.meet" and key ~= nil and (step == nil or step == "" or step == "start") then
        local l, out, home = MeetAt.places(c.player), {}, Ch.home(c.player)
        for i = 1, #l do if home == nil or l[i].x ~= home.x or l[i].y ~= home.y then out[#out + 1] = { thread = id, to = "go", key = "IGUI_HN_ride_place", args = { l[i].name }, does = { { "meetat", l[i] } } } end end
        for i = 1, picks ~= nil and #picks or 0 do out[#out + 1] = picks[i] end
        picks = #out > 0 and out or nil
    end
    return key, args, picks, leave
end

return MeetAt
