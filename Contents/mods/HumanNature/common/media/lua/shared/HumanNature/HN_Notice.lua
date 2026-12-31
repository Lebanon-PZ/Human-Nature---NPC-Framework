local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Paper = require "HumanNature/HN_Paper"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Defend = require "HumanNature/HN_Defend"
local Sound = require "HumanNature/HN_Sound"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Come = require "HumanNature/HN_Come"

local Notice = {}
HN.Notice = Notice

Notice.ON = true
Notice.LOUD = 40
Notice.SIGHT = 45
Notice.NIGHT = 10
Notice.INDOORS = 0.4
Notice.AGAIN = 60
Notice.BASE = -3
Notice.LONELY = 0.08
Notice.TRUST, Notice.KIND, Notice.CAUTION, Notice.LONER = 0.3, 0.15, 0.3, 0.25
Notice.NEED = 6
Notice.SHOTS, Notice.NERVE = 4, 0.2
Notice.GREY = 6
Notice.ROB_R = 400
Notice.ARMED = 5
Notice.TAKES = 10
Notice.CALL_CAUTION = 60
Notice.TALK = 120
Notice.wantHook, Notice.luckHook = nil, nil
Notice.count = { heard = 0, saw = 0, look = 0, rob = 0, came = 0 }
Notice.last = nil

local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min
local function pe(rec, k) return Traits.personality(rec, k) end
local function luck()
    if Notice.luckHook ~= nil then return Notice.luckHook() end
    return (ZombRand(2001) / 1000 - 1) * Notice.GREY
end
local function name(rec) return Store.fullName(rec) end
local function did(rec, what, how, text)
    Notice.last = { id = rec.id, what = what, how = how }
    HN.log(name(rec) .. " " .. text)
end

function Notice.harms(rec, who)
    return Defend.hostile(rec) and not Party.kin(rec, who) and Bond.trust(rec, who) < Notice.TAKES
end

function Notice.want(rec, who, x, y, how)
    local v, why
    if Notice.harms(rec, who) then
        why = "rob"
        if HN.dist2(rec.x, rec.y, x, y) > Notice.ROB_R * Notice.ROB_R then return -100, why end
        v = (pe(rec, "nerve") - 50) * 0.3 + (pe(rec, "ambition") - 50) * 0.15 + Needs.level(rec, "hunger") * 8 + 6 - Come.cost(rec, x, y)
        if how == "shots" then v = v - Notice.ARMED end
    else
        why = "look"
        local known = Grudge.goodLevel(rec, who) - Grudge.level(rec, who)
        v = Notice.BASE + known + (pe(rec, "trust") - 50) * Notice.TRUST + (pe(rec, "kindness") - 50) * Notice.KIND
            - (pe(rec, "caution") - 50) * Notice.CAUTION - (pe(rec, "loner") - 50) * Notice.LONER
            + max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst")) * Notice.NEED - Come.cost(rec, x, y)
        if HN.Mood ~= nil then v = v + HN.Mood.lonely(rec) * Notice.LONELY end
        if how == "shots" then v = v - Notice.SHOTS + (pe(rec, "nerve") - 50) * Notice.NERVE end
    end
    if Notice.wantHook ~= nil then
        local w = HN.tryOnce("notice.want", Notice.wantHook, rec, who, how, v)
        if w ~= nil then v = w end
    end
    return v, why
end

function Notice.consider(rec, who, x, y, how)
    if rec.come ~= nil or rec.held ~= nil or rec.ride ~= nil or rec.party ~= nil or Needs.asleep(rec) or Party.kin(rec, who) then return false end
    if rec.pp ~= nil and rec.pp.trip ~= nil then return false end
    local v, why = Notice.want(rec, who, x, y, how)
    if v + luck() <= 0 then
        did(rec, "stays", how, "(far away) keeps away from it")
        return false
    end
    if not Come.start(rec, x, y, 0, who, why) then return false end
    Notice.count[why] = Notice.count[why] + 1
    Notice.last = { id = rec.id, what = why, how = how }
    if HN.proof ~= nil then HN.proof(why == "rob" and "comes to rob you" or "comes to look", rec, how == "shots" and "heard shots" or "saw you") end
    return true
end

function Notice.learn(rec, who, x, y, how, now)
    now = now or Places.now()
    local k = rec.sawYou
    if k ~= nil and k.w == who and now - k.at < Notice.AGAIN then
        k.x, k.y, k.at = floor(x), floor(y), now
        return false
    end
    rec.sawYou = { x = floor(x), y = floor(y), at = now, how = how, w = who }
    Notice.count[how == "shots" and "heard" or "saw"] = Notice.count[how == "shots" and "heard" or "saw"] + 1
    did(rec, "learns", how, "(far away) " .. (how == "shots" and "hears shots" or "sees somebody") .. ", " .. HN.round(sqrt(HN.dist2(rec.x, rec.y, x, y))) .. " tiles off")
    if HN.proof ~= nil then HN.proof("noticed you", rec, how == "shots" and "heard shots" or "saw you") end
    Notice.consider(rec, who, x, y, how)
    return true
end

local pend = nil
local function listen(x, y, z, radius, volume, source)
    if radius < Notice.LOUD or source == nil or not Notice.ON or not instanceof(source, "IsoPlayer") then return end
    if pend == nil then pend = { x = x, y = y, r = radius, who = Grudge.key(source) }
    elseif radius > pend.r then pend.x, pend.y, pend.r = x, y, radius end
end
Events.OnWorldSound.Add(function(x, y, z, radius, volume, source) HN.tryOnce("notice.listen", listen, x, y, z, radius, volume, source) end)

function Notice.minute()
    local p = pend
    if p == nil then return end
    pend = nil
    if not HN.RT.active or not Store.ready() then return end
    local reach = p.r * Sound.EARS
    local r2, now = reach * reach, Places.now()
    for id, rec in pairs(Store.records()) do
        if not rec.dead and rec.x ~= nil and HN.RT.bodies[id] == nil and not Needs.asleep(rec) and HN.dist2(rec.x, rec.y, p.x, p.y) <= r2 then
            Notice.learn(rec, p.who, p.x, p.y, "shots", now)
        end
    end
end
function Notice.pending() return pend end

function Notice.sight(player)
    local s = Goals.isNight() and Notice.NIGHT or Notice.SIGHT
    if not player:isOutside() then s = s * Notice.INDOORS end
    return s
end
function Notice.near(ax, ay, bx, by, px, py)
    local dx, dy = bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    local t = 0
    if l2 > 0 then t = max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / l2)) end
    return sqrt(HN.dist2(ax + dx * t, ay + dy * t, px, py))
end
function Notice.hour(id)
    if not Notice.ON then return end
    local rec = Store.get(id)
    if rec == nil or rec.dead or HN.RT.bodies[id] ~= nil then return end
    local pp = rec.pp
    if pp == nil or pp.fx == nil or pp.x == nil or pp.nt then return end
    pp.nt = true
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() then return end
    if Notice.near(pp.fx, pp.fy, pp.x, pp.y, p:getX(), p:getY()) > Notice.sight(p) then return end
    Notice.learn(rec, Grudge.key(p), p:getX(), p:getY(), "saw")
end
local onHour = Paper.onHour
Paper.onHour = function(id)
    onHour(id)
    HN.tryOnce("notice.hour", Notice.hour, id)
end

local function callOut(rec)
    local body, st = HN.RT.bodies[rec.id], HN.RT.walkState(rec.id)
    if body == nil or st == nil or pe(rec, "caution") >= Notice.CALL_CAUTION or Goals.zombieNear(st, HN.now(), body:getX(), body:getY(), 15) then return false end
    Talk.say(rec.id, body, Talk.wording("day.anybody", Talk.manner(rec, st)))
    if HN.Voice ~= nil then HN.tryOnce("notice.voice", HN.Voice.say, body, rec, "ShoutHey") end
    HN.tryOnce("notice.callNoise", Sound.make, body, rec, st, "call", HN.now(), floor(body:getX()), floor(body:getY()), floor(body:getZ()), false)
    return true
end

local there = Come.there
Come.there = function(rec)
    local c = rec.come
    if c == nil or c.why ~= "look" then return there(rec) end
    local p = getSpecificPlayer(0)
    local reach = Come.THERE + 8
    if p == nil or p:isDead() or HN.dist2(p:getX(), p:getY(), rec.x, rec.y) > reach * reach then
        if c.wait == nil then
            c.wait = Places.now()
            did(rec, "nobody", nil, "is where they " .. (rec.sawYou ~= nil and rec.sawYou.how == "shots" and "heard the shots" or "saw somebody") .. ", and sees nobody")
            HN.tryOnce("notice.callOut", callOut, rec)
            return
        end
        if Places.now() - c.wait < Come.WAIT then return end
        Come.stop(rec, "nobody there")
        return
    end
    local how = rec.sawYou ~= nil and rec.sawYou.how or "saw"
    local body = HN.RT.bodies[rec.id]
    Come.stop(rec)
    rec.cameLook = { at = Places.now(), how = how }
    Notice.count.came = Notice.count.came + 1
    did(rec, "came", how, "has come to look, and finds you")
    if HN.proof ~= nil then HN.proof("came to look", rec, how == "shots" and "heard shots" or "saw you") end
    if HN.Visit ~= nil and HN.Visit.learnFrom ~= nil then HN.tryOnce("notice.home", HN.Visit.learnFrom, rec, p:getX(), p:getY()) end
    if body ~= nil then Talk.say(rec.id, body, Talk.wording(how == "shots" and "day.heardshots" or "day.sawyou", Talk.manner(rec, HN.RT.walkState(rec.id)))) end
    Goals.news(rec.id)
end

Thread.facts["they.came.look"] = function(c)
    local k = c.rec.cameLook
    return k ~= nil and Places.now() - k.at <= Notice.TALK
end
Thread.facts["they.heard.shots"] = function(c)
    local k = c.rec.cameLook
    return k ~= nil and k.how == "shots"
end

function Notice.reset()
    pend, Notice.last = nil, nil
    for k in pairs(Notice.count) do Notice.count[k] = 0 end
end
Events.OnGameStart.Add(function() HN.tryOnce("notice.reset", Notice.reset) end)
HN.Sched:add({ name = "notice.minute", every = 60000, clock = "game", perNpc = false, fn = Notice.minute, minRealMs = 1000, why = "somebody far away who heard your shots" })

return Notice
