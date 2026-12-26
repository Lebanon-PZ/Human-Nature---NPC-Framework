-- HN_Travel.lua (living-world-plan.md W2 and W6): people far away go somewhere, for a reason.
--
-- Until now a far survivor's only trip was a jump to a house and a jump back (HN_Paper). Now
-- somebody can leave: along a real route (HN_Roads), taking as long as the walk takes, tired by it,
-- and open to whatever the road has (HN_Happen).
--
-- WHY THEY LEAVE. Once a game day, at an hour of their own, each one who is free to (awake, on
-- paper, not with somebody they follow, not living with you) weighs what pushes them against what
-- holds them (Travel.weigh). Whoever is pushed harder than they are held, by more than
-- Travel.LINE, goes; where that line sits differs a little from person to person and day to day
-- (HN_Grey). No reason has a fixed chance, and none is drawn by lot.
--   food     they are short (HN_Stock.short) and the houses round them gave nothing lately
--            (rec.tvE: trips that came back empty). To a place they were told has plenty; else down
--            the road, sooner to a town.
--   danger   they know the dead are thick where they live: they have seen it (their own "thick"
--            news there), or were set upon lately. Away from it, for good: they give the place up,
--            and whoever lives with them and would come along comes (a camp moving on).
--   find     somebody they are fond of is not here, and they know where that one was seen or
--            lives. There.
--   roam     no home, for days: on down the road, sooner the ambitious and the bold.
--   home     the reason is over and they still have a home: back.
-- What holds: a home, a full pack, being hurt or ill, people they live with, a cautious nature.
--
-- THE TRIP. rec.tv = { why, x, y = where to, at = when they set out, st = "plan" (the route is
-- being worked out), "go" or "stay" (there, for a while: til), path = { x, y, x, y, ... }, i = the
-- stop they are making for, back = they mean to come home, who = whom they look for, o = the news
-- they go by, near = you are near their way (below) }.
-- Each game hour awake, by day, they cover what a walk covers (HN_Paper.WALK, the same as a trip
-- to a house): less with a limp, a heavy load or tired legs, and only Travel.SHARE of the hour is
-- walking. Somebody fleeing walks through the first night. They eat, drink, sleep and stop at
-- houses on the way exactly as before (HN_Paper goes on as it was). Each hour walked tires a
-- little more than an hour at home (Travel.TIRE).
--
-- AT THE END (Travel.there): for food they stay a day or so and fill their pack there, then go
-- home. Told there was plenty and there is not: the news was false (HN_News.wrong). Looking for
-- somebody: they meet if that one is there; else that trail is cold. Fled or roaming: the trip is
-- over where they are, and the paper life goes on from there (a house, perhaps a home).
--
-- ON AND OFF YOUR SCREEN (W6). A traveller is never jumped onto ground the game has loaded. When
-- an hour's walk would bring them within Travel.NEAR tiles of you, the hour's jump is not made:
-- from then on their place follows the clock, a step a second (Travel.second), so they come
-- walking in from the edge of the loaded ground and get a body where everybody does (HN_Runtime:
-- 14 tiles inside it). With a body they walk the same route on their own legs (the goal
-- "travel", below), and lose the body at the far edge; the trip goes on, on paper.
--
-- Hooks: Travel.reasonHook, fn(rec, st, now, add): add(why, push, x, y, more) puts in another
-- reason (a trade run, a war); Travel.holdHook, fn(rec, hold) -> hold. Travel.arrive(rec, x, y):
-- somebody new, on the road toward (x, y) (for spawning at the map's edge, when that is built).
--
-- All numbers are Joe's to change.
-- Call rate: per survivor without a body, once a game hour (HN_World): a few compares, and for
-- somebody on the road a few sums. The daily weighing: once a game day each: one pass over the
-- people they hold something about and their news (both a handful). A route: HN_Roads, a bit
-- four times a second while one is wanted (Travel.work), else one compare. Travel.second: once a
-- game second, one compare while nobody travels near you; a few sums for each who does.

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
-- (HN_Stock, HN_Party, HN_House, HN_FarFolk, HN_Goals, HN_Trace are asked by HN.Name)

local Travel = {}
HN.Travel = Travel

local DAY = 1440
Travel.ON = true
Travel.LINE = 25            -- pushed harder than held by this much: they go
Travel.GREY = 10            -- ... give or take, by the person and the day
Travel.SHARE = 0.7          -- of an hour on the road, what is walking
Travel.TIRE = 0.006         -- tiredness an hour's walking adds on top of the hour itself (0 to 1)
Travel.FLEE_H = 10          -- hours somebody fleeing walks on through the dark
Travel.FAR = { 280, 620 }   -- tiles down the road, from and to: the bolder and the more ambitious, the further
Travel.REST = DAY           -- after a trip: no new one before this
Travel.STAY = { 8 * 60, 30 * 60 } -- game minutes they stay where they went for food, from and to
Travel.NEAR = 150           -- tiles from you: within this their place follows the clock
Travel.NEAR_OUT = 210       -- ... and further than this it goes by the hour again
Travel.SCORE = 40           -- the goal "travel", for one with a body (a thirst or a fright comes first)
Travel.AHEAD = 30           -- tiles ahead on their way that a body is sent to at a time
Travel.REACHED = 6          -- tiles from a stop: they have made it
Travel.KNOWN = 160          -- tiles: what counts as "where they live", for news about it
Travel.FOUND = 120          -- tiles: looking for somebody, they find them within this
Travel.HOLD = { home = 20, pack = 15, hurt = 0.6, ill = 10, folk = 10 }
Travel.PUSH = { food = 40, empty = 30, bare = 10, thick = 25, struck = 20, find = 25, fond = 40, roam = 15, roamDay = 4, roamMost = 45 }
Travel.NOT = { gohome = true } -- goals a traveller with a body leaves alone
Travel.reasonHook, Travel.holdHook = nil, nil
Travel.count = { weighed = 0, left = 0, there = 0, home = 0, moved = 0, near = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function pe(rec, k) return Traits.personality(rec, k) end
local function name(rec) return Store.fullName(rec) .. " (far away)" end
local function state(rec) return HN.RT.walkState(rec.id) end
local function dist(ax, ay, bx, by) return sqrt(HN.dist2(ax, ay, bx, by)) end
local WHY = { food = "for food", danger = "to get away from the dead", find = "to look for somebody", roam = "to find somewhere better", home = "home" }

---------------------------------------------------------------------------
-- How fast
---------------------------------------------------------------------------

-- Tiles a game minute at a plain walk (the same as a trip to a house: HN_Paper.walkMinutes).
function Travel.perMinute()
    local m = Paper.walkMinutes(100)
    return m > 0 and 100 / m or 3.5
end
-- What is left of that pace for this person now: limp, load, tired legs.
function Travel.pace(rec)
    local v = Health.walkPace(rec) * max(0.4, 1 - math.abs(Health.walkInjury(rec)) / 3)
    local lim = Carry.limit(rec)
    local r = lim > 0 and Carry.load(rec) / lim or 0
    if r > 0.75 then v = v * max(0.6, 1 - (r - 0.75) * 0.8) end
    local f = Needs.level(rec, "fatigue")
    if f >= 3 then v = v * 0.7 elseif f >= 2 then v = v * 0.85 end
    return v
end

---------------------------------------------------------------------------
-- Why they leave
---------------------------------------------------------------------------

-- May they go off on their own at all?
function Travel.free(rec)
    if rec.party ~= nil then return false end -- (they go where the one they follow goes)
    if HN.House ~= nil then
        local h = HN.House.of(rec)
        if h ~= nil and h.you ~= nil then return false end -- (living with you: that is between you and them)
    end
    return true
end

-- What holds them where they are.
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

-- A spot down the road from (x, y): dist tiles off, in the best of eight directions. food: a town
-- counts for more. ax, ay: what they are getting away from. Returns x, y or nil (nowhere to go).
function Travel.ahead(rec, x, y, far, food, ax, ay, now)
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
            if ax ~= nil and (ax ~= x or ay ~= y) then -- (straight away from it is best; toward it, through it, worst)
                local d = dist(x, y, ax, ay)
                s = s + 45 * (math.cos(a) * (x - ax) + math.sin(a) * (y - ay)) / d
            end
            -- what they know of that way: the dead thick there, or nothing left; and where they have just been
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
            if (rx ~= nil or town or not food) and (best == nil or s > best) then best, bx, by = s, rx or tx, ry or ty end
        end
    end
    return bx, by
end

local function farFor(rec)
    local t = max(0, min(1, (pe(rec, "ambition") + pe(rec, "nerve")) / 200))
    return Travel.FAR[1] + (Travel.FAR[2] - Travel.FAR[1]) * t
end

-- What pushes them, each reason as add(why, push, x, y, more). x nil: down the road.
function Travel.reasons(rec, st, now, add)
    local P = Travel.PUSH
    local x, y = rec.x, rec.y
    local hx, hy = x, y
    if rec.home ~= nil then hx, hy = rec.home.x, rec.home.y end
    -- food
    local want = HN.Stock ~= nil and HN.Stock.short(rec) or 0
    local push = P.food * want + P.empty * (1 - 0.5 ^ (rec.tvE or 0))
    if News.best(rec, "bare", now, function(p) return HN.dist2(p.x, p.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN end) ~= nil then push = push + P.bare end
    local told = News.best(rec, "food", now, function(p) return HN.dist2(p.x, p.y, x, y) > Travel.KNOWN * Travel.KNOWN end)
    if told ~= nil then add("food", push + 8 * News.belief(told, now), told.x, told.y, { o = told.o, back = rec.home ~= nil })
    else add("food", push, nil, nil, { back = rec.home ~= nil, food = true }) end
    -- danger: what they have seen of the dead where they live
    local thick, tb = News.best(rec, "thick", now, function(p) return HN.dist2(p.x, p.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN end)
    local danger = thick ~= nil and P.thick * (thick.n or 1) * tb or 0
    if rec.tvA ~= nil and now - rec.tvA < 2 * DAY then danger = danger + P.struck * (1 - (now - rec.tvA) / (2 * DAY)) end
    local fx, fy = thick ~= nil and thick.x or hx, thick ~= nil and thick.y or hy
    for who in pairs(rec.gr or {}) do -- (and whom they fear, living near)
        local o = Store.get(who)
        if o ~= nil and o.x ~= nil and HN.dist2(o.x, o.y, hx, hy) <= Travel.KNOWN * Travel.KNOWN then
            local f = Bond.fear(rec, who)
            if f > 0 then danger, fx, fy = danger + min(30, f), o.x, o.y end
        end
    end
    if danger > 0 then add("danger", danger * (0.7 + pe(rec, "caution") / 166), nil, nil, { ax = fx, ay = fy }) end
    -- somebody they are fond of, somewhere else
    for who in pairs(rec.gr or {}) do
        local o = Store.get(who)
        if o ~= nil and Bond.friend(rec, who) and not (HN.Party ~= nil and HN.Party.kin(rec, who)) then
            local p = News.best(rec, "seen", now, function(q) return q.who == who end) or News.best(rec, "lives", now, function(q) return q.who == who end)
            if p ~= nil and HN.dist2(p.x, p.y, x, y) > Travel.KNOWN * Travel.KNOWN and News.best(rec, "dead", now, function(q) return q.who == who end) == nil then
                add("find", (P.find + min(P.fond, Bond.love(rec, who) * 2)) * News.belief(p, now), p.x, p.y, { who = who, o = p.o, back = rec.home ~= nil })
            end
        end
    end
    -- no home
    if rec.home == nil then
        rec.tvH = rec.tvH or now
        local days = (now - rec.tvH) / DAY
        add("roam", min(P.roamMost, P.roam + P.roamDay * days) + (pe(rec, "ambition") - 50) * 0.3 - (pe(rec, "caution") - 50) * 0.2, nil, nil, {})
    else
        rec.tvH = nil
    end
    if Travel.reasonHook ~= nil then HN.tryOnce("travel.reasonHook", Travel.reasonHook, rec, st, now, add) end
end

-- Do they go, and where? Returns why, x, y, more; or nil.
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
        if bx == nil then return nil end -- (nowhere to go that they can think of)
    end
    return bw, bx, by, bm
end

---------------------------------------------------------------------------
-- Setting out
---------------------------------------------------------------------------

local jobs, jobN = {}, 0 -- routes being worked out: id -> the job (this session only)
local near, nearN = {}, 0 -- travellers whose way is near you: id -> the world minute their place was last brought up to

local function stopNear(id)
    if near[id] ~= nil then near[id], nearN = nil, nearN - 1 end
end
local function plan(rec, tv)
    if jobs[rec.id] == nil then jobN = jobN + 1 end
    jobs[rec.id] = Roads.plan(rec.x, rec.y, tv.x, tv.y)
end

-- The end of a trip, wherever they are.
function Travel.stop(rec)
    if jobs[rec.id] ~= nil then jobs[rec.id], jobN = nil, jobN - 1 end
    stopNear(rec.id)
    rec.tv = nil
end

-- They set out. more: { back, who, o }.
function Travel.start(rec, why, x, y, more, now)
    now = now or Places.now()
    more = more or {}
    rec.tv = { why = why, x = floor(x), y = floor(y), at = now, st = "plan", back = more.back or nil, who = more.who, o = more.o }
    rec.tvN = (rec.tvN or 0) + 1
    plan(rec, rec.tv)
    Travel.count.left = Travel.count.left + 1
    HN.log(name(rec) .. " sets out " .. (WHY[why] or why) .. ": " .. HN.round(dist(rec.x, rec.y, x, y)) .. " tiles " .. News.way(rec.x, rec.y, x, y))
    return rec.tv
end

-- A household moving on: whoever lives with them and would come along, comes. The rest stay.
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

-- The daily weighing, and what comes of it.
function Travel.think(rec, st, now)
    local why, x, y, more = Travel.weigh(rec, st, now)
    if why == nil then return nil end
    local old, came = nil, nil
    if why == "danger" or (why == "roam" and rec.home ~= nil) then came, old = Travel.moveOut(rec, "the place got too dangerous", now) end
    local tv = Travel.start(rec, why, x, y, more, now)
    if old ~= nil then
        -- those who stay saw them go; and something is left behind for whoever comes by
        News.note(rec, "left", old.x, old.y, { who = rec.id, wn = Store.fullName(rec), c = "the dead", tx = x, ty = y })
        if HN.Trace ~= nil then HN.tryOnce("travel.trace", HN.Trace.left, rec, old, x, y, #came, now) end
    end
    return tv
end

---------------------------------------------------------------------------
-- On the road
---------------------------------------------------------------------------

-- The "travel.work" job: four times a game second. One compare while no route is wanted.
function Travel.work()
    if jobN == 0 then return end
    for id, j in pairs(jobs) do
        local rec = Store.get(id)
        local tv = rec ~= nil and rec.tv or nil
        if tv == nil or tv.st ~= "plan" then
            jobs[id], jobN = nil, jobN - 1
        elseif Roads.work(j) then
            jobs[id], jobN = nil, jobN - 1
            tv.path, tv.i, tv.st, tv.len = j.path, 2, "go", floor(j.len)
        end
        return
    end
end

-- tiles along their way from where they are. Returns true when they are at the end of it.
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

-- How near their next `tiles` of way come to (px, py).
function Travel.nearest(rec, tv, tiles, px, py)
    local best = HN.dist2(rec.x, rec.y, px, py)
    local x, y, i = rec.x, rec.y, tv.i
    while tiles > 0 do
        local tx, ty = tv.path[i * 2 - 1], tv.path[i * 2]
        if tx == nil then break end
        local d = dist(x, y, tx, ty)
        local part = min(1, d > 0 and tiles / d or 1)
        local ex, ey = x + (tx - x) * part, y + (ty - y) * part
        -- (the nearest point of this stretch)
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
local function walksNow(rec, tv, now, hour)
    if Needs.asleep(rec) or rec.pp ~= nil then return false end
    if Paper.isNight(hour) and not (tv.why == "danger" and now - tv.at < Travel.FLEE_H * 60) then return false end
    return true
end

-- Where they were going, they are.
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
        -- told there was plenty: is there? (one look at the houses about, as for any trip to a house)
        local told = nil
        for i = 1, rec.news ~= nil and #rec.news or 0 do if rec.news[i].o == tv.o then told = rec.news[i] end end
        local h = HN.tryOnce("travel.look", Paper.house, rec, "supplies")
        if h == nil then
            if told ~= nil then News.wrong(rec, told) end
            News.note(rec, "bare", rec.x, rec.y)
        end
        rec.tvE = nil
        if rec.gNo ~= nil then rec.gNo.stock = nil end -- (they are here to fill their pack: no waiting)
        local stay = Travel.STAY[1] + (Travel.STAY[2] - Travel.STAY[1]) * Dice.next01(rec, "travel.stay")
        rec.tv = { why = "food", st = "stay", til = now + (h ~= nil and stay or 60), x = tv.x, y = tv.y, at = tv.at, back = tv.back }
        return
    end
    if why == "find" then
        local o = tv.who ~= nil and Store.get(tv.who) or nil
        if o ~= nil and o.x ~= nil and HN.RT.bodies[o.id] == nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= Travel.FOUND * Travel.FOUND then
            HN.log(name(rec) .. " finds " .. Store.fullName(o))
            if HN.FarFolk ~= nil then HN.tryOnce("travel.meet", HN.FarFolk.meet, rec, o) end
        else
            for i = 1, rec.news ~= nil and #rec.news or 0 do if rec.news[i].o == tv.o then rec.news[i].f = true end end -- (a cold trail; nobody's fault)
            HN.log(name(rec) .. " does not find who they were looking for")
        end
    end
    rec.tv = nil
    if tv.back and rec.home ~= nil then Travel.start(rec, "home", rec.home.x, rec.home.y, nil, now) end
end

-- A trip that no longer holds: they go with somebody now, live with you, or have found a home.
function Travel.over(rec)
    local tv = rec.tv
    if tv ~= nil and (rec.party ~= nil or tv.why ~= "home" and not Travel.free(rec) or rec.home ~= nil and (tv.why == "roam" or tv.why == "danger")) then Travel.stop(rec) end
end

-- One game hour for one of them (HN_World, after the paper hour).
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
        if jobs[rec.id] == nil then plan(rec, tv) end -- (saved in the middle of it)
        return
    end
    if tv.st == "stay" then
        if now >= tv.til and not Needs.asleep(rec) and rec.pp == nil then
            rec.tv = nil
            if tv.back and rec.home ~= nil then Travel.start(rec, "home", rec.home.x, rec.home.y, nil, now) end
        end
        return
    end
    if tv.near or not walksNow(rec, tv, now, hour) then return end
    local tiles = 60 * Travel.perMinute() * Travel.SHARE * Travel.pace(rec)
    local px, py = youAt()
    if px ~= nil and Travel.nearest(rec, tv, tiles, px, py) <= Travel.NEAR then
        -- you are near their way: no jump; from now on their place follows the clock
        tv.near = true
        if near[rec.id] == nil then nearN = nearN + 1 end
        near[rec.id] = HN.worldMinutes()
        Travel.count.near = Travel.count.near + 1
        return
    end
    local drove = false
    if rec.car ~= nil and HN.Wheels ~= nil then tiles, drove = HN.Wheels.paper(rec, tiles) end -- (v0.3.45: by car: further, and the legs are spared)
    local done = Travel.move(rec, tv, tiles)
    if not drove then Needs.set(rec, "fatigue", min(1, Needs.value(rec, "fatigue", now) + Travel.TIRE), now) end
    HN.tryOnce("travel.walked", Happen.walked, rec, now, Paper.isNight(hour))
    if done and rec.tv == tv then Travel.there(rec, tv, now) end
end

-- The "travel.second" job: once a game second. Those whose way is near you move a step, by the
-- world's clock, unless they have a body (then their own legs do it: the goal below).
function Travel.second()
    if nearN == 0 then return end
    local wnow = HN.worldMinutes()
    local hour, px, py = HN.hourOfDay(), youAt()
    for id, last in pairs(near) do
        local rec = Store.get(id)
        local tv = rec ~= nil and rec.tv or nil
        if tv == nil or tv.st ~= "go" or not tv.near then
            if tv ~= nil then tv.near = nil end
            stopNear(id)
        else
            near[id] = wnow
            if HN.RT.bodies[id] == nil and walksNow(rec, tv, Places.now(), hour) and wnow > last then
                local tiles = (wnow - last) * Travel.perMinute() * Travel.SHARE * Travel.pace(rec)
                if rec.car ~= nil and HN.Wheels ~= nil then tiles = HN.Wheels.paper(rec, tiles) end -- (v0.3.45)
                local done = Travel.move(rec, tv, tiles)
                local l = HN.Party ~= nil and HN.Party.of(id) or nil
                for i = 1, l ~= nil and #l or 0 do
                    local o = Store.get(l[i])
                    if o ~= nil and HN.RT.bodies[o.id] == nil and o.pp == nil and o.party ~= nil and o.party.lost == nil and o.party.stay == nil then Store.setPos(o, rec.x, rec.y, rec.z) end
                end
                if done then
                    Travel.there(rec, tv, Places.now())
                elseif px == nil or HN.dist2(rec.x, rec.y, px, py) > Travel.NEAR_OUT * Travel.NEAR_OUT then
                    tv.near = nil -- (past you: by the hour again)
                    stopNear(id)
                end
            end
        end
    end
end

-- A world is loaded: whoever was near you when it was saved is looked at afresh.
function Travel.reset()
    for k in pairs(jobs) do jobs[k] = nil end
    for k in pairs(near) do near[k] = nil end
    jobN, nearN = 0, 0
    for _, rec in pairs(Store.ready() and Store.records() or {}) do
        if rec.tv ~= nil then rec.tv.near = nil end
    end
end

-- Somebody new, on the road toward (x, y): for whoever makes people at the map's edge.
function Travel.arrive(rec, x, y)
    return Travel.start(rec, "roam", x, y, nil, Places.now())
end

---------------------------------------------------------------------------
-- With a body: the same way, on their own legs (a goal that does its own walking, as HN_Party's)
---------------------------------------------------------------------------

function Travel.goScore(rec, st, nowMin, x, y)
    Travel.over(rec)
    local tv = rec.tv
    if tv ~= nil and tv.st == "stay" and nowMin >= tv.til then
        rec.tv = nil
        if tv.back and rec.home ~= nil then tv = Travel.start(rec, "home", rec.home.x, rec.home.y, nil, nowMin) end
    end
    if not Travel.ON or tv == nil or rec.come ~= nil or tv.st ~= "go" or (st ~= nil and st.asleep) then return 0 end
    if Paper.isNight(HN.hourOfDay()) and not (tv.why == "danger" and nowMin - tv.at < Travel.FLEE_H * 60) then return 0 end
    return Travel.SCORE
end

-- A spot on their way from (x, y), at most Travel.AHEAD tiles on, on ground the game has loaded.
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
        cx, cy = cx + (x - cx) * 0.2, cy + (y - cy) * 0.2 -- (not loaded: nearer to where they stand)
    end
    return nil
end

function Travel.walk(body, rec, st, g, now)
    local tv = rec.tv
    if tv == nil or tv.st ~= "go" then return "is no longer on the road" end
    if HN.Wheels ~= nil then -- (v0.3.45: by car, when they have one or see one worth taking)
        local car = HN.tryOnce("wheels.travel", HN.Wheels.travel, body, rec, st, g, now)
        if car == true then return nil elseif car ~= nil then return car end
    end
    local x, y = body:getX(), body:getY()
    -- a stop is made when they are at it, or already past it (nearer the one after than it is)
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

-- (HN_World calls this once the goal picker is loaded)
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
