local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Grey = require "HumanNature/HN_Grey"
local Bond = require "HumanNature/HN_Bond"
local Paper = require "HumanNature/HN_Paper"
local Roads = require "HumanNature/HN_Roads"
local News = require "HumanNature/HN_News"
local Happen = require "HumanNature/HN_Happen"

local Travel = {}
HN.Travel = Travel

local DAY = 1440
Travel.ON = true
Travel.LINE = 25
Travel.GREY = 10
Travel.SHARE = 0.85
Travel.TIRE = 0.006
Travel.FLEE_H = 10
Travel.BUILT = 48
Travel.FAR = { 280, 620 }
Travel.REST = DAY
Travel.STAY = { 8 * 60, 30 * 60 }
Travel.NEAR = 150
Travel.NEAR_OUT = 210
Travel.SCORE = 40
Travel.AHEAD = 30
Travel.REACHED = 6
Travel.HOMING = 260
Travel.KNOWN = 160
Travel.FOUND = 120
Travel.HOLD = { home = 20, pack = 15, hurt = 0.6, ill = 10, folk = 10 }
Travel.PUSH = { food = 40, empty = 30, bare = 10, thick = 25, struck = 20, find = 25, fond = 40, roam = 15, roamDay = 4, roamMost = 45 }
Travel.NOT = { gohome = true }
Travel.reasonHook, Travel.holdHook = nil, nil
Travel.count = { weighed = 0, left = 0, there = 0, home = 0, moved = 0, near = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function pe(rec, k) return Traits.personality(rec, k) end
local function name(rec) return Store.fullName(rec) .. " (far away)" end
local function state(rec) return HN.RT.walkState(rec.id) end
local function dist(ax, ay, bx, by) return sqrt(HN.dist2(ax, ay, bx, by)) end
local WHY = { food = "for food", danger = "to get away from the dead", find = "to look for somebody", roam = "to find somewhere better", home = "home" }
Travel.thereBy = {}
Travel.WHY = WHY

function Travel.perMinute()
    local m = Paper.walkMinutes(100)
    return m > 0 and 100 / m or 3.5
end
function Travel.pace(rec)
    local v = Health.walkPace(rec) * max(0.4, 1 - math.abs(Health.walkInjury(rec)) / 3)
    local lim = Carry.limit(rec)
    local r = lim > 0 and Carry.load(rec) / lim or 0
    if r > 0.75 then v = v * max(0.6, 1 - (r - 0.75) * 0.8) end
    local f = Needs.level(rec, "fatigue")
    if f >= 3 then v = v * 0.7 elseif f >= 2 then v = v * 0.85 end
    return v
end

function Travel.free(rec)
    if rec.held ~= nil or rec.gave ~= nil then return false end
    if rec.party ~= nil then return false end
    if HN.House ~= nil then
        local h = HN.House.of(rec)
        if h ~= nil and h.you ~= nil then return false end
    end
    return true
end

function Travel.hold(rec, st, now)
    local H = Travel.HOLD
    local v = 0
    if rec.home ~= nil then v = v + H.home * (0.5 + pe(rec, "caution") / 100) end
    if HN.Stock ~= nil then v = v + H.pack * (1 - HN.Stock.short(rec)) end
    if rec.hp ~= nil then v = v + H.hurt * (100 - Health.overall(rec, now)) end
    if HN.Ill ~= nil then v = v + H.ill * HN.Ill.level(rec, now) end
    if rec.hh ~= nil then v = v + H.folk end
    if Travel.holdHook ~= nil then v = HN.tryOnce("travel.holdHook", Travel.holdHook, rec, v) or v end
    return v
end

local function look(rec, x, y, far, food, ax, ay, now, built)
    local best, bx, by = nil, nil, nil
    local n = (rec.tvN or 0) + 1
    for d = 0, 7 do
        local a = d * math.pi / 4
        local tx, ty = floor(x + math.cos(a) * far), floor(y + math.sin(a) * far)
        if Roads.inMap(tx, ty) then
            local road, town, water = Roads.kind(tx, ty)
            local rx, ry = Roads.nearRoad(tx, ty, 3)
            local s = Dice.for01(rec, "travel.way" .. d, n) * 20
            if rx ~= nil then s = s + 30 end
            if town then s = s + (food and 40 or 15) end
            if water and rx == nil then s = s - 60 end
            if ax ~= nil and (ax ~= x or ay ~= y) then
                local d = dist(x, y, ax, ay)
                s = s + 45 * (math.cos(a) * (x - ax) + math.sin(a) * (y - ay)) / d
            end
            local l = rec.news
            for i = 1, l ~= nil and #l or 0 do
                local p = l[i]
                if (p.k == "thick" or p.k == "bare") and not p.f and HN.dist2(p.x, p.y, tx, ty) <= far * far / 4 then
                    s = s - (p.k == "thick" and 20 * (p.n or 1) or food and 25 or 5) * News.belief(p, now)
                end
            end
            for i = 1, rec.tvB ~= nil and #rec.tvB or 0, 2 do
                if HN.dist2(rec.tvB[i], rec.tvB[i + 1], tx, ty) <= far * far / 4 then s = s - 25 end
            end
            if (best == nil or s > best) and (rx ~= nil or town or not food or (built and not water and Roads.built(tx, ty, Travel.BUILT))) then best, bx, by = s, rx or tx, ry or ty end
        end
    end
    return bx, by
end

function Travel.ahead(rec, x, y, far, food, ax, ay, now)
    local bx, by = look(rec, x, y, far, food, ax, ay, now)
    if bx == nil and food then bx, by = look(rec, x, y, far, food, ax, ay, now, true) end
    if bx == nil and food then bx, by = look(rec, x, y, far * 2, food, ax, ay, now, true) end
    return bx, by
end

local function farFor(rec)
    local t = max(0, min(1, (pe(rec, "ambition") + pe(rec, "nerve")) / 200))
    return Travel.FAR[1] + (Travel.FAR[2] - Travel.FAR[1]) * t
end

function Travel.reasons(rec, st, now, add)
    local P = Travel.PUSH
    local x, y = rec.x, rec.y
    local hx, hy = x, y
    if rec.home ~= nil then hx, hy = rec.home.x, rec.home.y end
    local want = HN.Stock ~= nil and HN.Stock.short(rec) or 0
    local push = P.food * want + P.empty * (1 - 0.5 ^ (rec.tvE or 0))
    if News.best(rec, "bare", now, function(p) return HN.dist2(p.x, p.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN end) ~= nil then push = push + P.bare end
    local told = News.best(rec, "food", now, function(p) return HN.dist2(p.x, p.y, x, y) > Travel.KNOWN * Travel.KNOWN end)
    if told ~= nil then add("food", push + 8 * News.belief(told, now), told.x, told.y, { o = told.o, back = rec.home ~= nil })
    else add("food", push, nil, nil, { back = rec.home ~= nil, food = true }) end
    local thick, tb = News.best(rec, "thick", now, function(p) return HN.dist2(p.x, p.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN end)
    local danger = thick ~= nil and P.thick * (thick.n or 1) * tb or 0
    if rec.tvA ~= nil and now - rec.tvA < 2 * DAY then danger = danger + P.struck * (1 - (now - rec.tvA) / (2 * DAY)) end
    local fx, fy = thick ~= nil and thick.x or hx, thick ~= nil and thick.y or hy
    for who in pairs(rec.gr or {}) do
        local o = Store.get(who)
        if o ~= nil and o.x ~= nil and HN.dist2(o.x, o.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN then
            local f = Bond.fear(rec, who)
            if f > 0 then danger, fx, fy = danger + min(30, f), o.x, o.y end
        end
    end
    if danger > 0 then add("danger", danger * (0.7 + pe(rec, "caution") / 166), nil, nil, { ax = fx, ay = fy }) end
    for who in pairs(rec.gr or {}) do
        local o = Store.get(who)
        if o ~= nil and Bond.friend(rec, who) and not (HN.Party ~= nil and HN.Party.kin(rec, who)) then
            local p = News.best(rec, "seen", now, function(q) return q.who == who end) or News.best(rec, "lives", now, function(q) return q.who == who end)
            if p ~= nil and HN.dist2(p.x, p.y, x, y) > Travel.KNOWN * Travel.KNOWN and News.best(rec, "dead", now, function(q) return q.who == who end) == nil then
                add("find", (P.find + min(P.fond, Bond.love(rec, who) * 2)) * News.belief(p, now), p.x, p.y, { who = who, o = p.o, back = rec.home ~= nil })
            end
        end
    end
    if rec.home == nil then
        rec.tvH = rec.tvH or now
        local days = (now - rec.tvH) / DAY
        add("roam", min(P.roamMost, P.roam + P.roamDay * days) + (pe(rec, "ambition") - 50) * 0.3 - (pe(rec, "caution") - 50) * 0.2, nil, nil, {})
    else
        rec.tvH = nil
    end
    if Travel.reasonHook ~= nil then HN.tryOnce("travel.reasonHook", Travel.reasonHook, rec, st, now, add) end
end

function Travel.weigh(rec, st, now)
    Travel.count.weighed = Travel.count.weighed + 1
    local best, bw, bx, by, bm = nil, nil, nil, nil, nil
    Travel.reasons(rec, st, now, function(why, push, x, y, more)
        if push > 0 and (best == nil or push > best) then best, bw, bx, by, bm = push, why, x, y, more or {} end
    end)
    if best == nil then return nil end
    local hold = Travel.hold(rec, st, now)
    if not Grey.over(rec, st, "travel", best - hold - Travel.LINE, Travel.GREY, HN.now()) then return nil end
    if bx == nil then
        bx, by = Travel.ahead(rec, rec.x, rec.y, farFor(rec), bm.food, bm.ax, bm.ay, now)
        if bx == nil then return nil end
    end
    return bw, bx, by, bm
end

local jobs, jobN = {}, 0
local near, nearN = {}, 0

local function stopNear(id)
    if near[id] ~= nil then near[id], nearN = nil, nearN - 1 end
end
local function plan(rec, tv)
    if jobs[rec.id] == nil then jobN = jobN + 1 end
    if tv.via ~= nil then
        local pts = { rec.x, rec.y }
        for i = 1, #tv.via do pts[i + 2] = tv.via[i] end
        pts[#pts + 1], pts[#pts + 2] = tv.x, tv.y
        jobs[rec.id] = Roads.tour(pts)
        return
    end
    jobs[rec.id] = Roads.plan(rec.x, rec.y, tv.x, tv.y)
end

function Travel.stop(rec)
    if jobs[rec.id] ~= nil then jobs[rec.id], jobN = nil, jobN - 1 end
    stopNear(rec.id)
    rec.tv = nil
end

function Travel.start(rec, why, x, y, more, now)
    now = now or Places.now()
    more = more or {}
    local old = rec.tv
    if old ~= nil and more.mis == nil and old.mis ~= nil and old.why == why and old.st == "plan" then more.mis, more.via, more.path = old.mis, old.via, old.path end
    rec.tv = { why = why, x = floor(x), y = floor(y), at = now, st = "plan", back = more.back or nil, who = more.who, o = more.o }
    rec.tvN = (rec.tvN or 0) + 1
    rec.tv.via, rec.tv.mis = more.via, more.mis
    if more.path ~= nil then
        if jobs[rec.id] ~= nil then jobs[rec.id], jobN = nil, jobN - 1 end
        rec.tv.path, rec.tv.i, rec.tv.st, rec.tv.len = more.path, 2, "go", more.len
    else
        plan(rec, rec.tv)
    end
    Travel.count.left = Travel.count.left + 1
    HN.log(name(rec) .. " sets out " .. (WHY[why] or why) .. ": " .. HN.round(dist(rec.x, rec.y, x, y)) .. " tiles " .. News.way(rec.x, rec.y, x, y))
    return rec.tv
end

local function goHome(rec, tv, now)
    local t = Travel.start(rec, "home", rec.home.x, rec.home.y, nil, now)
    if tv.car and t ~= nil then t.car, t.from = true, tv.kind or tv.why end
    return t
end

function Travel.moveOut(rec, why, now)
    local House, Party = HN.House, HN.Party
    local came = {}
    if House ~= nil and rec.hh ~= nil then
        local l = House.members(rec.hh)
        for i = 1, #l do
            local o = Store.get(l[i])
            if o ~= nil and o.id ~= rec.id and HN.RT.bodies[o.id] == nil and o.party == nil and Party ~= nil then
                local ok, what = Party.would(o, state(o), rec.id)
                if ok then came[#came + 1] = { o = o, why = what } end
            end
        end
        for i = 1, #came do
            House.leave(came[i].o, why, true)
            Party.join(came[i].o, rec.id, came[i].why)
            came[i].o.home = nil
        end
        House.leave(rec, why, true)
    end
    local old = rec.home
    rec.home = nil
    if old ~= nil and HN.Larder ~= nil then HN.tryOnce("travel.larder", HN.Larder.move, rec, old) end
    Travel.count.moved = Travel.count.moved + 1
    return came, old
end

function Travel.think(rec, st, now)
    local why, x, y, more = Travel.weigh(rec, st, now)
    if why == nil then return nil end
    local old, came = nil, nil
    if why == "danger" or (why == "roam" and rec.home ~= nil) then came, old = Travel.moveOut(rec, why == "danger" and "the place got too dangerous" or "moving on", now) end
    local tv = Travel.start(rec, why, x, y, more, now)
    if old ~= nil then
        News.note(rec, "left", old.x, old.y, { who = rec.id, wn = Store.fullName(rec), c = why == "danger" and "the dead" or "nothing left there", tx = x, ty = y })
        if HN.Trace ~= nil then HN.tryOnce("travel.trace", HN.Trace.left, rec, old, x, y, #came, now, why) end
    end
    return tv
end

function Travel.work()
    if jobN == 0 then return end
    for id, j in pairs(jobs) do
        local rec = Store.get(id)
        local tv = rec ~= nil and rec.tv or nil
        if tv == nil or tv.st ~= "plan" then
            jobs[id], jobN = nil, jobN - 1
        elseif (j.car ~= nil and HN.Streets or Roads).work(j.car or j) then
            if j.car == nil and HN.Wheels ~= nil and HN.Wheels.streetJob ~= nil then
                j.car = HN.tryOnce("travel.streets", HN.Wheels.streetJob, rec, tv)
                if j.car ~= nil then return end
            end
            jobs[id], jobN = nil, jobN - 1
            tv.path, tv.i, tv.st, tv.len = j.path, 2, "go", floor(j.len)
            if j.car ~= nil and j.car.path ~= nil then tv.path, tv.len = HN.Wheels.stops(j.car.path, rec.x, rec.y, tv.x, tv.y), floor(j.car.len) end
            if rec.car ~= nil and HN.RT.bodies[id] == nil then Travel.byRoad(rec, tv) end
        end
        return
    end
end

function Travel.byRoad(rec, tv)
    if HN.Wheels == nil or not HN.Wheels.ON or tv.st ~= "go" or (HN.Wheels.tank(rec.car)) <= 0 then return false end
    tv.road = true
    if near[rec.id] == nil then nearN = nearN + 1 end
    near[rec.id] = HN.worldMinutes()
    return true
end

function Travel.move(rec, tv, tiles)
    local path = tv.path
    local x, y = rec.x, rec.y
    while tiles > 0 do
        local tx, ty = path[tv.i * 2 - 1], path[tv.i * 2]
        if tx == nil then break end
        local d = dist(x, y, tx, ty)
        if d <= tiles then
            x, y, tiles = tx, ty, tiles - d
            tv.i = tv.i + 1
        else
            x, y = x + (tx - x) * tiles / d, y + (ty - y) * tiles / d
            tiles = 0
        end
    end
    Store.setPos(rec, x, y, 0)
    return path[tv.i * 2] == nil
end

function Travel.nearest(rec, tv, tiles, px, py)
    local best = HN.dist2(rec.x, rec.y, px, py)
    local x, y, i = rec.x, rec.y, tv.i
    while tiles > 0 do
        local tx, ty = tv.path[i * 2 - 1], tv.path[i * 2]
        if tx == nil then break end
        local d = dist(x, y, tx, ty)
        local part = min(1, d > 0 and tiles / d or 1)
        local ex, ey = x + (tx - x) * part, y + (ty - y) * part
        local len2 = HN.dist2(x, y, ex, ey)
        local t = len2 > 0 and max(0, min(1, ((px - x) * (ex - x) + (py - y) * (ey - y)) / len2)) or 0
        best = min(best, HN.dist2(x + (ex - x) * t, y + (ey - y) * t, px, py))
        tiles, x, y, i = tiles - d, tx, ty, i + 1
    end
    return sqrt(best)
end

local function youAt()
    local p = getSpecificPlayer ~= nil and getSpecificPlayer(0) or nil
    if p == nil then return nil end
    return p:getX(), p:getY()
end
function Travel.homing(rec)
    local tv, h = rec.tv, rec.home
    return tv ~= nil and h ~= nil and tv.st ~= "stay" and HN.dist2(tv.x, tv.y, h.x, h.y) <= 100 and HN.dist2(rec.x, rec.y, h.x, h.y) <= Travel.HOMING * Travel.HOMING
end
local function walksNow(rec, tv, now, hour)
    if Needs.asleep(rec) or rec.pp ~= nil then return false end
    if Paper.isNight(hour) and not (tv.why == "danger" and now - tv.at < Travel.FLEE_H * 60) and not Travel.homing(rec) then return false end
    return true
end

function Travel.there(rec, tv, now)
    Travel.count.there = Travel.count.there + 1
    stopNear(rec.id)
    rec.tvB = rec.tvB or {}
    rec.tvB[#rec.tvB + 1], rec.tvB[#rec.tvB + 2] = tv.x, tv.y
    while #rec.tvB > 8 do table.remove(rec.tvB, 1) end
    rec.tvNo = now + Travel.REST
    local why = tv.why
    HN.log(name(rec) .. " gets where they were going (" .. (WHY[why] or why) .. ")")
    if why == "home" then
        Travel.count.home = Travel.count.home + 1
        rec.tv = nil
        local h = rec.home
        if h ~= nil and getCell():getGridSquare(h.x, h.y, 0) == nil then
            Store.setPos(rec, h.x, h.y, h.z)
            HN.tryOnce("travel.putAway", Paper.putAway, rec, now)
        end
        return
    end
    if why == "food" then
        local told = nil
        for i = 1, rec.news ~= nil and #rec.news or 0 do if rec.news[i].o == tv.o then told = rec.news[i] end end
        local h = HN.tryOnce("travel.look", Paper.house, rec, "supplies")
        if h == nil then
            if told ~= nil then News.wrong(rec, told) end
            News.note(rec, "bare", rec.x, rec.y)
        end
        rec.tvE = nil
        if rec.gNo ~= nil then rec.gNo.stock = nil end
        local stay = Travel.STAY[1] + (Travel.STAY[2] - Travel.STAY[1]) * Dice.next01(rec, "travel.stay")
        rec.tv = { why = "food", st = "stay", til = now + (h ~= nil and stay or 60), x = tv.x, y = tv.y, at = tv.at, back = tv.back }
        return
    end
    local fn = Travel.thereBy[why]
    if fn ~= nil then
        local ok = HN.tryOnce("travel.there." .. why, fn, rec, tv, now)
        if ok == true then return end
    end
    if why == "find" then
        local o = tv.who ~= nil and Store.get(tv.who) or nil
        if o ~= nil and o.x ~= nil and HN.RT.bodies[o.id] == nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= Travel.FOUND * Travel.FOUND then
            HN.log(name(rec) .. " finds " .. Store.fullName(o))
            if HN.FarFolk ~= nil then HN.tryOnce("travel.meet", HN.FarFolk.meet, rec, o) end
        else
            for i = 1, rec.news ~= nil and #rec.news or 0 do if rec.news[i].o == tv.o then rec.news[i].f = true end end
            HN.log(name(rec) .. " does not find who they were looking for")
        end
    end
    rec.tv = nil
    if tv.back and rec.home ~= nil then goHome(rec, tv, now) end
end

function Travel.leave(rec, tv, now)
    rec.tv = nil
    if tv.back and rec.home ~= nil then goHome(rec, tv, now) end
end

function Travel.over(rec)
    local tv = rec.tv
    if tv ~= nil and (rec.party ~= nil or tv.why ~= "home" and not Travel.free(rec) or rec.home ~= nil and (tv.why == "roam" or tv.why == "danger")) then Travel.stop(rec) end
end

function Travel.hour(rec, now, hour)
    if not Travel.ON or rec.x == nil then return end
    Travel.over(rec)
    local tv = rec.tv
    if tv == nil then
        local h = rec.home
        if h ~= nil and rec.party == nil and rec.pp == nil and rec.come == nil and not Needs.asleep(rec) and HN.dist2(rec.x, rec.y, h.x, h.y) > 200 * 200 then
            Travel.start(rec, "home", h.x, h.y, nil, now)
            return
        end
        if rec.tvD ~= floor(now / DAY) and hour >= 6 + floor(Dice.for01(rec, "travel.hour", 1) * 10) and not Needs.asleep(rec) and rec.pp == nil
                and (rec.tvNo == nil or now >= rec.tvNo) and Travel.free(rec) then
            rec.tvD = floor(now / DAY)
            Travel.think(rec, state(rec), now)
        end
        return
    end
    if tv.st == "plan" then
        if jobs[rec.id] == nil then plan(rec, tv) end
        return
    end
    if tv.st == "stay" then
        if now >= tv.til and not Needs.asleep(rec) and rec.pp == nil then Travel.leave(rec, tv, now) end
        return
    end
    if tv.near or tv.road or not walksNow(rec, tv, now, hour) then return end
    if rec.car ~= nil and Travel.byRoad(rec, tv) then return end
    local dr = rec.car == nil and rec.mis ~= nil and HN.CarTrips ~= nil and HN.tryOnce("travel.with", HN.CarTrips.with, rec) or nil
    if dr ~= nil and dr.tv.road then return end
    local tiles = 60 * Travel.perMinute() * Travel.SHARE * Travel.pace(rec)
    local px, py = youAt()
    if px ~= nil and Travel.nearest(rec, tv, tiles, px, py) <= Travel.NEAR then
        tv.near = true
        if near[rec.id] == nil then nearN = nearN + 1 end
        near[rec.id] = HN.worldMinutes()
        Travel.count.near = Travel.count.near + 1
        return
    end
    local drove = false
    local far = rec.car == nil and rec.mis ~= nil and HN.CarTrips ~= nil and HN.tryOnce("travel.along", HN.CarTrips.along, rec, tiles) or nil
    if far ~= nil then tiles, drove = far, true end
    if rec.car ~= nil and HN.Wheels ~= nil then tiles, drove = HN.Wheels.paper(rec, tiles) end
    local done = Travel.move(rec, tv, tiles)
    if not drove then Needs.set(rec, "fatigue", min(1, Needs.value(rec, "fatigue", now) + Travel.TIRE), now) end
    HN.tryOnce("travel.walked", Happen.walked, rec, now, Paper.isNight(hour))
    if done and rec.tv == tv then Travel.there(rec, tv, now) end
end

function Travel.second()
    if nearN == 0 then return end
    local wnow = HN.worldMinutes()
    local hour, px, py = HN.hourOfDay(), youAt()
    for id, last in pairs(near) do
        local rec = Store.get(id)
        local tv = rec ~= nil and rec.tv or nil
        if tv == nil or tv.st ~= "go" or not (tv.near or tv.road) then
            if tv ~= nil then tv.near, tv.road = nil, nil end
            stopNear(id)
        else
            near[id] = wnow
            if HN.RT.bodies[id] == nil and walksNow(rec, tv, Places.now(), hour) and wnow > last then
                local tiles = (wnow - last) * Travel.perMinute() * Travel.SHARE
                local drove = false
                if rec.car ~= nil and HN.Wheels ~= nil then tiles, drove = HN.Wheels.paper(rec, tiles) end
                if not drove then
                    tiles = tiles * Travel.pace(rec)
                    if tv.road then tv.road = nil if not tv.near then tv.near = true end end
                end
                local done = Travel.move(rec, tv, tiles)
                if drove and HN.RoadMap ~= nil then HN.tryOnce("roadmap.went", HN.RoadMap.went, rec, rec.x, rec.y) end
                if drove and rec.mis ~= nil and HN.CarTrips ~= nil then HN.tryOnce("travel.bring", HN.CarTrips.bring, rec, done) end
                local l = HN.Party ~= nil and HN.Party.of(id) or nil
                for i = 1, l ~= nil and #l or 0 do
                    local o = Store.get(l[i])
                    if o ~= nil and HN.RT.bodies[o.id] == nil and o.pp == nil and o.party ~= nil and o.party.lost == nil and o.party.stay == nil then Store.setPos(o, rec.x, rec.y, rec.z) end
                end
                if done then
                    Travel.there(rec, tv, Places.now())
                elseif not tv.road and (px == nil or HN.dist2(rec.x, rec.y, px, py) > Travel.NEAR_OUT * Travel.NEAR_OUT
                        and Travel.nearest(rec, tv, 60 * Travel.perMinute() * Travel.SHARE * Travel.pace(rec), px, py) > Travel.NEAR) then
                    tv.near = nil
                    stopNear(id)
                end
            end
        end
    end
end

function Travel.reset()
    for k in pairs(jobs) do jobs[k] = nil end
    for k in pairs(near) do near[k] = nil end
    jobN, nearN = 0, 0
    for _, rec in pairs(Store.ready() and Store.records() or {}) do
        if rec.tv ~= nil then rec.tv.near, rec.tv.road = nil, nil end
    end
end

function Travel.arrive(rec, x, y)
    return Travel.start(rec, "roam", x, y, nil, Places.now())
end

function Travel.goScore(rec, st, nowMin, x, y)
    Travel.over(rec)
    local tv = rec.tv
    if tv ~= nil and tv.st == "stay" and nowMin >= tv.til then
        Travel.leave(rec, tv, nowMin)
        tv = rec.tv
    end
    if not Travel.ON or tv == nil or rec.come ~= nil or tv.st ~= "go" or (st ~= nil and st.asleep) then return 0 end
    if Paper.isNight(HN.hourOfDay()) and not (tv.why == "danger" and nowMin - tv.at < Travel.FLEE_H * 60) and not Travel.homing(rec) then return 0 end
    return Travel.SCORE
end

function Travel.aim(x, y, tv)
    local left, i = Travel.AHEAD, tv.i
    local cx, cy = x, y
    while left > 0 do
        local tx, ty = tv.path[i * 2 - 1], tv.path[i * 2]
        if tx == nil then break end
        local d = dist(cx, cy, tx, ty)
        if d <= left then cx, cy, left, i = tx, ty, left - d, i + 1
        else cx, cy, left = cx + (tx - cx) * left / d, cy + (ty - cy) * left / d, 0 end
    end
    for _ = 1, 8 do
        if getCell():getGridSquare(floor(cx), floor(cy), 0) ~= nil then return floor(cx), floor(cy) end
        cx, cy = cx + (x - cx) * 0.2, cy + (y - cy) * 0.2
    end
    return nil
end

function Travel.walk(body, rec, st, g, now)
    local tv = rec.tv
    if tv == nil or tv.st ~= "go" then return "is no longer on the road" end
    if HN.Wheels ~= nil then
        local car = HN.tryOnce("wheels.travel", HN.Wheels.travel, body, rec, st, g, now)
        if car == true then return nil elseif car ~= nil then return car end
    end
    local x, y = body:getX(), body:getY()
    local path = tv.path
    while path[tv.i * 2] ~= nil do
        local sx, sy, nx, ny = path[tv.i * 2 - 1], path[tv.i * 2], path[tv.i * 2 + 1], path[tv.i * 2 + 2]
        if HN.dist2(x, y, sx, sy) <= Travel.REACHED * Travel.REACHED or (nx ~= nil and HN.dist2(x, y, nx, ny) < HN.dist2(sx, sy, nx, ny)) then tv.i = tv.i + 1 else break end
    end
    if tv.path[tv.i * 2] == nil then
        Travel.there(rec, tv, Places.now())
        return "has got where they were going"
    end
    if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 4000) then
        g.goAt = now
        local tx, ty = Travel.aim(x, y, tv)
        if tx ~= nil and HN.Goals ~= nil then HN.Goals.go(body, rec, st, g, tx, ty, 0) end
    end
    return nil
end

Travel.FENCE, Travel.FENCE_LOOK, Travel.LAST = 40, 24, 30
function Travel.fence(rec, st)
    local tv = rec.tv
    if tv == nil or tv.st ~= "go" or tv.path == nil or st.goal == nil or st.goal.name ~= "travel" or tv.why == "danger" then return nil end
    if HN.dist2(rec.x, rec.y, tv.x, tv.y) <= Travel.LAST * Travel.LAST then return nil end
    return Travel.FENCE, Travel.FENCE_LOOK
end
HN.Walk.fenceHook = Travel.fence

function Travel.addGoal()
    local Goals = HN.Goals
    if Goals == nil or Travel.goalAdded then return end
    Travel.goalAdded = true
    Goals.add({
        name = "travel", kind = "road", word = "the road", keep = 5,
        score = Travel.goScore,
        own = Travel.walk,
        setOut = function(rec) return "walks on " .. (WHY[rec.tv ~= nil and rec.tv.why or "roam"] or "") end,
    })
    local may = Goals.mayHook
    Goals.mayHook = function(rec, st, goal)
        if may ~= nil and may(rec, st, goal) == false then return false end
        if rec.tv ~= nil and rec.tv.st == "go" and Travel.NOT[goal.name] then return false end
        return true
    end
end

return Travel
