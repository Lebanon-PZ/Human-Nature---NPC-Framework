local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Wheels = require "HumanNature/HN_Wheels"
require "HumanNature/HN_Cars"
require "HumanNature/HN_Goals"

local Reasons = {}
HN.Reasons = Reasons

Reasons.ON = true
Reasons.JOIN = { alone = 24, unsafe = 14, short = 8, loner = 0.3, knows = 10 }
Reasons.HANDS = { base = 12, each = 3, ambition = 0.2, threat = 16, knows = 10 }
Reasons.CAR_HOLD = 0.5
Reasons.KNOWN = 160
Reasons.STAY = { 120, 360 }
Reasons.BODY = { food = true, find = true, people = true }
Reasons.SCORE = 20
Reasons.ROUTE = { worth = 1, far = 0.02, dead = 15, fuel = 20, trust = 0.2, line = 10 }
Reasons.count = { people = 0, found = 0, none = 0, body = 0, drove = 0 }

local min, max, sqrt, floor = math.min, math.max, math.sqrt, math.floor
local function pe(rec, k) return Traits.personality(rec, k) end
local function size(rec) return HN.Cars ~= nil and #HN.Cars.mates(rec) or 1 end

function Reasons.people(rec, o)
    local n = max(1, o.size or 1)
    if n <= 2 then
        local J = Reasons.JOIN
        local v = J.alone / n + J.unsafe * (o.thick or 0) + J.short * (o.short or 0) - (pe(rec, "loner") - 50) * J.loner + (o.knows and J.knows or 0)
        return v, "join"
    end
    local H = Reasons.HANDS
    local v = H.base - (n - 3) * H.each + (pe(rec, "ambition") - 50) * H.ambition + min(2, o.threat or 0) * H.threat + (o.knows and H.knows or 0)
    return v, (o.threat or 0) > 0 and "friends" or "hands"
end
Reasons.WORDS = { join = "to find people to join", hands = "to find more hands", friends = "to find friends against those they fear" }

function Reasons.where(rec, now)
    local News = HN.News
    if News == nil then return nil end
    local x, y = rec.x, rec.y
    local function far(p) return HN.dist2(p.x, p.y, x, y) > Reasons.KNOWN * Reasons.KNOWN end
    local function stranger(p)
        if not far(p) or p.who == rec.id then return false end
        local o = p.who ~= nil and Store.get(p.who) or nil
        if o ~= nil and rec.hh ~= nil and o.hh == rec.hh then return false end
        return not (HN.Bond ~= nil and p.who ~= nil and HN.Bond.fear(rec, p.who) > 0)
    end
    return News.best(rec, "lives", now, stranger) or News.best(rec, "seen", now, stranger) or News.best(rec, "engine", now, far)
end

local function threat(rec)
    local h = rec.home
    return Wheels.foes(rec, h ~= nil and h.x or rec.x, h ~= nil and h.y or rec.y, Reasons.KNOWN)
end

function Reasons.add(rec, st, now, add)
    if not Reasons.ON then return end
    local News, Stock = HN.News, HN.Stock
    local h = rec.home
    local hx, hy = h ~= nil and h.x or rec.x, h ~= nil and h.y or rec.y
    local thick, tb = nil, 0
    if News ~= nil then thick, tb = News.best(rec, "thick", now, function(p) return HN.dist2(p.x, p.y, hx, hy) <= Reasons.KNOWN * Reasons.KNOWN end) end
    local p = Reasons.where(rec, now)
    local push, what = Reasons.people(rec, { size = size(rec), thick = thick ~= nil and min(1, (thick.n or 1) / 3 * (tb or 1)) or 0,
        short = Stock ~= nil and Stock.short(rec) or 0, threat = threat(rec), knows = p ~= nil })
    if push <= 0 then return end
    add("people", push, p ~= nil and p.x or nil, p ~= nil and p.y or nil, { back = h ~= nil, food = true, o = p ~= nil and p.o or nil, what = what })
end

function Reasons.hold(rec, v)
    local Cars = HN.Cars
    if not Reasons.ON or not Wheels.ON or Cars == nil or Cars.holder(rec) == nil then return v end
    return v * Reasons.CAR_HOLD
end

function Reasons.look(rec, tv, now)
    Reasons.count.people = Reasons.count.people + 1
    local best, bd = nil, nil
    local Travel = HN.Travel
    for id, o in pairs(Store.records()) do
        if id ~= rec.id and o.x ~= nil and not (rec.hh ~= nil and o.hh == rec.hh) and o.held == nil then
            local d2 = HN.dist2(o.x, o.y, rec.x, rec.y)
            if d2 <= Travel.FOUND * Travel.FOUND and (bd == nil or d2 < bd) then best, bd = o, d2 end
        end
    end
    if best == nil then
        Reasons.count.none = Reasons.count.none + 1
        for i = 1, rec.news ~= nil and #rec.news or 0 do if tv.o ~= nil and rec.news[i].o == tv.o then rec.news[i].f = true end end
        HN.log(Store.fullName(rec) .. " finds nobody where they went to look for people")
        if HN.proof ~= nil then HN.proof("looked for people", rec, "nobody there") end
        return nil
    end
    Reasons.count.found = Reasons.count.found + 1
    HN.log(Store.fullName(rec) .. " finds " .. Store.fullName(best) .. " where they went to look for people")
    if HN.proof ~= nil then HN.proof("looked for people", rec, "found " .. Store.fullName(best)) end
    if HN.RT.bodies[rec.id] == nil and HN.RT.bodies[best.id] == nil and HN.FarFolk ~= nil then HN.tryOnce("reasons.meet", HN.FarFolk.meet, rec, best) end
    return best
end

function Reasons.town(rec, tx, ty, o)
    o = o or {}
    local Travel = HN.Travel
    local st = HN.RT ~= nil and HN.RT.walkState(rec.id) or {}
    local now = o.nowMin or (HN.Places ~= nil and HN.Places.now() or 0)
    local why, push = o.why, o.push
    if push == nil then
        local best = nil
        if Travel ~= nil then
            Travel.reasons(rec, st, now, function(w, p2, x, y)
                if p2 > 0 and (why == nil or w == why) and (best == nil or p2 > best) and (x == nil or HN.dist2(x, y, tx, ty) <= Reasons.KNOWN * Reasons.KNOWN) then best, why = p2, w end
            end)
        end
        push = best or 0
    end
    local hold = Travel ~= nil and Travel.hold(rec, st, now) or 0
    local how = Wheels.forMission(rec, Wheels.KIND[why] ~= nil and why or "visit", tx, ty, o.party or 0, o)
    local line = Travel ~= nil and Travel.LINE or 25
    return { go = push - hold > line, why = why, push = push, hold = hold, car = how.car, short = how.short, v = how.v }
end

function Reasons.route(o)
    local R = Reasons.ROUTE
    local cost = (o.tiles or 0) * R.far * (o.car and 1 / Wheels.RATIO or 1) + (o.dead or 0) * R.dead + (o.car and (o.fuel or 0) * R.fuel or 0)
    local mine = (o.gain or 0) * R.worth - cost + (o.trust or 0) * R.trust
    local theirs = (o.gainThem or 0) * R.worth + (o.trust or 0) * R.trust
    return mine > R.line and theirs > 0, mine
end

function Reasons.score(rec, st, nowMin, x, y)
    if not Reasons.joined then Reasons.join() end
    local Travel, Cars = HN.Travel, HN.Cars
    if not Reasons.ON or not Wheels.ON or Travel == nil or Cars == nil or st == nil or st.asleep or rec.tv ~= nil or rec.party ~= nil or rec.ride ~= nil then return 0 end
    local day = floor(nowMin / 1440)
    if rec.tvD == day or (rec.tvNo ~= nil and nowMin < rec.tvNo) or not Travel.free(rec) then return 0 end
    local hour = HN.hourOfDay()
    if hour < Cars.RUN_FROM or hour >= Cars.RUN_TO then return 0 end
    local _, d = Cars.at(rec, x, y)
    if d == nil or d > Wheels.BACK then return 0 end
    return Reasons.SCORE
end
function Reasons.step(body, rec, st, g, now)
    local Travel = HN.Travel
    local nowMin = HN.Places.now()
    rec.tvD = floor(nowMin / 1440)
    local why, x, y, more = Travel.weigh(rec, st, nowMin)
    if why == nil or not Reasons.BODY[why] then return "has no reason to go anywhere far today" end
    local tv = Travel.start(rec, why, x, y, more, nowMin)
    tv.car, tv.what = true, more ~= nil and more.what or nil
    Reasons.count.body = Reasons.count.body + 1
    local words = why == "people" and Reasons.WORDS[tv.what or "join"] or Travel.WHY[why] or why
    if HN.Talk ~= nil then HN.tryOnce("reasons.say", HN.Talk.say, rec.id, body, "I'm off " .. words .. ". Back before dark.") end
    if HN.proof ~= nil then HN.proof("set out for another town", rec, words) end
    return "sets out " .. words
end

function Reasons.visitPace(v, rec, step, left, nowMin)
    local Cars = HN.Cars
    if not Reasons.ON or not Wheels.ON or Cars == nil then return 1 end
    if v.car == nil then
        v.car = false
        local who, kind, goes = nil, v.k == "raid" and "raid" or (v.k == "trade" or v.k == "gift" or v.k == "pay") and "trade" or "visit"
        for i = 1, #(v.who or {}) do
            local r = Store.get(v.who[i])
            local h = r ~= nil and Cars.holder(r) or nil
            if h ~= nil and h.car ~= nil then who, goes = h, r break end
        end
        if who ~= nil then
            local fuel, cap = Wheels.tank(who.car)
            local how = Wheels.forMission(rec, kind, v.x, v.y, #v.who - 1, { tiles = left, frac = fuel / max(1, cap) })
            if how.car and HN.CarWorth ~= nil and #v.who > (HN.CarWorth.paper(who.car).s or 4) then how.car = false end
            if how.car then
                if who ~= goes and Cars.hand ~= nil then Cars.hand(who, goes) who = goes end
                v.car = who.id
                if HN.CarTrips ~= nil then
                    local l = {}
                    for i = 1, #v.who do l[#l + 1] = Store.get(v.who[i]) end
                    HN.CarTrips.trunk(l, who.car)
                end
                Reasons.count.drove = Reasons.count.drove + 1
                if HN.proof ~= nil then HN.proof("callers came by car", who, kind) end
            end
        end
    end
    if v.car == false then return 1 end
    local who = Store.get(v.car)
    if who == nil or who.car == nil then v.car = false return 1 end
    if rec.id == who.id then
        local fuel, cap, e = Wheels.tank(who.car)
        if e == nil or fuel <= 0 then v.car = false return 1 end
        e.a = max(0, fuel - step * Wheels.RATIO * HN.Drive.perTile())
    end
    return Wheels.RATIO
end

function Reasons.join()
  local Travel, Visit = HN.Travel, HN.Visit
  if Travel ~= nil and not Travel.reasonsJoined then
    Travel.reasonsJoined = true
    Travel.WHY = Travel.WHY or {}
    Travel.WHY.people = "to look for people"
    local reason, hold, there = Travel.reasonHook, Travel.holdHook, Travel.there
    Travel.reasonHook = function(rec, st, now, add)
        if reason ~= nil then reason(rec, st, now, add) end
        Reasons.add(rec, st, now, add)
    end
    Travel.holdHook = function(rec, v)
        if hold ~= nil then v = hold(rec, v) or v end
        return Reasons.hold(rec, v)
    end
    Travel.there = function(rec, tv, now)
        if tv.why == "people" and Reasons.ON then
            HN.tryOnce("reasons.look", Reasons.look, rec, tv, now)
            if HN.RT.bodies[rec.id] ~= nil then
                local Dice = HN.Dice
                local roll = Dice ~= nil and Dice.next01(rec, "reasons.stay") or 0.5
                HN.Travel.count.there = HN.Travel.count.there + 1
                rec.tv = { why = "people", st = "stay", til = now + Reasons.STAY[1] + (Reasons.STAY[2] - Reasons.STAY[1]) * roll, x = tv.x, y = tv.y, at = tv.at, back = tv.back, car = tv.car }
                return
            end
        end
        there(rec, tv, now)
    end
  end
  if Visit ~= nil and not Visit.reasonsJoined then
    Visit.reasonsJoined = true
    Visit.paceHook = Reasons.visitPace
  end
  Reasons.joined = Travel ~= nil and Visit ~= nil
end
Reasons.join()
if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(function() HN.tryOnce("reasons.join", Reasons.join) end) end
if HN.Goals ~= nil then
    HN.Goals.add({ name = "errand", kind = "road", word = "somewhere far", keep = 2, score = Reasons.score, own = Reasons.step,
        setOut = function(rec) return "thinks about what there is to go for" end })
end

return Reasons
