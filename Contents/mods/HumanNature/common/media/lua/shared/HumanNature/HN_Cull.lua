-- HN_Cull.lua (land-and-graves-plan.md): they keep the land round their home clear of the dead.
--
-- Joe (2026-12-25): "NPCs should also clear zombies". Until now they fought what came at them, or went for
-- a zombie because you asked. Now those who live somewhere go out for the ones they have seen about.
--
--  * What they know (Cull.notice): zombies somebody who lives there has seen within Cull.R tiles
--    of home, how many at once at the most, and where. Whoever of the household is near is told. Nobody
--    knows of what nobody saw, and after a day it is old news.
--  * Who can (Cull.fit): something to hit with in their hands, sound, rested, not hungry or ill.
--    Who wants to (Cull.will): nerve for it, caution against it, the weather, and a blur (HN_Grey).
--  * How many they dare (Cull.force): what each can carry in a fight (HN_Pressure), and somewhat more, for
--    out there they meet them one by one (Cull.SPREAD); never so many near them at once (Cull.ATONCE). One is enough: they go alone. Else they ask the others at home, the best
--    first, until it is enough. Not enough with all of them: nobody goes.
--  * Out there: first where they were seen, then round the house. Each takes the nearest that no
--    other of them has. The fight is the one they have always had: the zombie is given to them the way
--    HN_Stand gives a friend's (st.part), and the way out of it stays theirs.
--  * By hand. Guns stay down (they would call more).
--  * They leave off when it gets dark, when one of them is hurt or worn out, when more turn up than
--    they came for, or when the round is done and nothing is left.
--  * Far away (Cull.paper): once a day, by the living world's numbers (HN_Happen): how thick the dead are
--    there, against what the household can stand up to. Done, their home is half as dangerous for a day.
--
-- Where it lives: session: Cull.land (home -> { n, x, y, z, at, who }), Cull.out (home -> the outing). Saved:
-- rec.culled = the game minute their land was last cleared far away, rec.gNo.cull a rest.
--
-- Call rate: Cull.step once a game second: nothing for people away from home; every five seconds, for those
-- near it, a distance for each zombie the shared scan has (HN_Flee). On an outing: one look at the zombie
-- each has. The score when the picker thinks (on news, every 10 game minutes): a few compares until
-- something was seen. Far away: once a game hour one compare, once a day a dozen sums a household.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Goals = require "HumanNature/HN_Goals"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Pressure = require "HumanNature/HN_Pressure"
local House = require "HumanNature/HN_House"
local Paper = require "HumanNature/HN_Paper"
local Talk = require "HumanNature/HN_Talk"
local Order = require "HumanNature/HN_Order"
local Ask = require "HumanNature/HN_Ask"
local Happen = require "HumanNature/HN_Happen"

local Cull = {}
HN.Cull = Cull

Cull.ON = true
Cull.R = 25                -- tiles round home that are their land
Cull.TELL_R = 22           -- the others are told this near
Cull.LOOK_MS = 5000
Cull.OLD = 1440            -- game minutes: what was seen longer ago than this is old news
Cull.SCORE = { 13, 2, 23 } -- the first, each more, at most: all under Peckish (30)
Cull.CALLED = 27           -- asked along by somebody of the house
Cull.DAY = { 7, 19 }
Cull.HP, Cull.HP_OUT = 75, 60 -- to set out; to go on
Cull.SPREAD = 1.4          -- times what they can carry in a fight: so many they go out for ...
Cull.ATONCE = 1.2          -- ... and so many near them at one time, before they turn back
Cull.WILL = { 5, 0.3, 0.2 } -- an ordinary person; each point of nerve; each of caution against it
Cull.GREY = 5
Cull.SEE = 18              -- one further off than this they leave till they are nearer
Cull.EACH_MS = 40000       -- so long after one of them at the most
Cull.ROUND = 12            -- tiles from home: the four corners of the round
Cull.LAST_MS = 480000      -- an outing at the most
Cull.REST_MIN = 180
Cull.SAFER = 0.5           -- far away: what is left of the danger at home, for a day
Cull.land, Cull.out = {}, {}
Cull.skip = {}             -- zombie -> game minute until which nobody goes for it (they could not get at it)
Cull.count = { out = 0, killed = 0, clear = 0, many = 0, paper = 0 }

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function rest(rec, min) rec.gNo = rec.gNo or {} rec.gNo.cull = Places.now() + min end
local function say(rec, body, st, key) if not Goals.urgent(st) then Talk.say(rec.id, body, Talk.wording(key, Talk.manner(rec, st))) end end
local function roll() return ZombRand(10000) / 10000 end

---------------------------------------------------------------------------
-- Walking there (also for HN_Bury)
---------------------------------------------------------------------------

-- True once they are within r tiles of the middle of (x, y), nil on the way, false when they can't get there.
function Cull.to(body, rec, st, g, x, y, z, r)
    r = math.max(r, Goals.ARRIVE + 0.1) -- (nearer than that no walk is given)
    if g.legX ~= x or g.legY ~= y or g.legZ ~= z then
        g.legX, g.legY, g.legZ, g.tries = x, y, z, 0
        Goals.go(body, rec, st, g, x, y, z)
        return nil
    end
    if rec.goalX ~= nil then g.paused = false return nil end
    if floor(body:getZ()) == z and HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) <= r * r then return true end
    g.tries = g.tries + 1
    if g.paused or g.tries <= 2 then
        g.paused = false
        Goals.go(body, rec, st, g, x, y, z)
        return nil
    end
    g.legX = nil
    return false
end

---------------------------------------------------------------------------
-- What they know, who can, who wants to
---------------------------------------------------------------------------

local function atHome(rec, x, y, r) local h = rec.home return h ~= nil and not h.far and HN.dist2(x, y, h.x, h.y) <= r * r end

-- Everybody who lives in that building and has a body: { rec, body, st }.
function Cull.household(b)
    local out = {}
    for id, body in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.home.b == b and body:getCurrentSquare() ~= nil then out[#out + 1] = { rec = r, body = body, st = HN.RT.walkState(id) } end
    end
    table.sort(out, function(p, q) return p.rec.id < q.rec.id end)
    return out
end

-- The ones this person knows of on their land just now: how many, and the nearest home.
function Cull.see(rec, st, body, now)
    local h, n, zx, zy, zz, zo = rec.home, Flee.zombies()
    local x, y, count, bx, by, bd = body:getX(), body:getY(), 0, nil, nil, nil
    for i = 1, n or 0 do
        local d = HN.dist2(zx[i], zy[i], h.x, h.y)
        if zz[i] == 0 and d <= Cull.R * Cull.R and not zo[i]:isDead() and Cull.skip[zo[i]] == nil and Flee.knows(st, now, zx[i], zy[i], HN.dist2(x, y, zx[i], zy[i]), Flee.MEMORY_MS) then
            count = count + 1
            if bd == nil or d < bd then bx, by, bd = zx[i], zy[i], d end
        end
    end
    return count, bx, by
end
function Cull.notice(rec, st, body, now)
    local n, x, y = Cull.see(rec, st, body, now)
    if n == 0 then return end
    local b, min = rec.home.b, Places.now()
    local l = Cull.land[b]
    if l == nil or min - l.at > Cull.OLD then l = { n = 0, who = {} } Cull.land[b] = l end
    if n >= l.n or min - l.nAt > 60 then l.n, l.x, l.y, l.nAt = n, floor(x), floor(y), min end
    l.at = min
    for _, p in ipairs(Cull.household(b)) do
        local id = p.rec.id
        if not l.who[id] and (id == rec.id or not p.st.asleep and HN.dist2(p.body:getX(), p.body:getY(), body:getX(), body:getY()) <= Cull.TELL_R * Cull.TELL_R) then
            l.who[id] = true
            Goals.news(id)
        end
    end
end

-- Up to it? low: once they are out there.
function Cull.fit(rec, st, body, low)
    local h = Fight.weapon(rec.id, body)
    if h == nil or h.gun or st.asleep or st.down ~= nil then return false end
    if Health.overall(rec) < (low and Cull.HP_OUT or Cull.HP) or HN.Form.bad(rec) or (st.prBand or 0) >= 2 then return false end
    if low then return true end
    return (st.breathLv or 0) < 1 and Needs.level(rec, "fatigue") <= 1 and Needs.level(rec, "hunger") <= 1 and Needs.level(rec, "thirst") <= 1 and HN.Ill.level(rec) == 0
        and HN.Weather.coldLevel(rec) < 2
end
function Cull.will(rec, st, now)
    local v = Cull.WILL[1] + (pe(rec, "nerve") - 50) * Cull.WILL[2] - (pe(rec, "caution") - 50) * Cull.WILL[3] - HN.Weather.putOff(rec, st) / 2
    return Grey.over(rec, st, "cull", v, Cull.GREY, now)
end
-- How many of the dead they would go out for.
function Cull.force(rec, body) return Pressure.carries(rec, body) * Health.overall(rec) / 100 end

local function day() local h = HN.hourOfDay() return h >= Cull.DAY[1] and h < Cull.DAY[2] end
-- (goes with somebody, or leads others: HN_Stand has their fights)
local function away(rec) return rec.party ~= nil and rec.party.lost == nil or #(HN.Party.of(rec.id) or {}) > 0 end

function Cull.score(rec, st, nowMin, x, y)
    if not Cull.ON or st == nil or rec.home == nil then return 0 end
    local o = Cull.out[rec.home.b]
    if o ~= nil then return o.ids[rec.id] and Cull.CALLED or 0 end
    local l = Cull.land[rec.home.b]
    if l == nil or not l.who[rec.id] or l.till ~= nil and nowMin < l.till or nowMin - l.at > Cull.OLD or not day() or away(rec) or not atHome(rec, x, y, Cull.R + 15) then return 0 end
    if rec.gNo ~= nil and rec.gNo.cull ~= nil and nowMin < rec.gNo.cull then return 0 end
    local body = HN.RT.bodies[rec.id]
    if body == nil or not Cull.fit(rec, st, body) or not Cull.will(rec, st, HN.now()) then return 0 end
    return math.min(Cull.SCORE[3], Cull.SCORE[1] + Cull.SCORE[2] * l.n)
end

---------------------------------------------------------------------------
-- An outing
---------------------------------------------------------------------------

-- Who goes: { ids, list }, or nil when they are not enough.
function Cull.gather(rec, body, st, n, now)
    local ids, list, sum = { [rec.id] = true }, { rec.id }, Cull.force(rec, body)
    n = n / Cull.SPREAD
    if sum >= n then return ids, list end
    local more = {}
    for _, p in ipairs(Cull.household(rec.home.b)) do
        if p.rec.id ~= rec.id and not away(p.rec) and not Goals.urgent(p.st) and atHome(p.rec, p.body:getX(), p.body:getY(), Cull.R + 15) and Cull.fit(p.rec, p.st, p.body) and Cull.will(p.rec, p.st, now) then
            more[#more + 1] = { id = p.rec.id, f = Cull.force(p.rec, p.body) }
        end
    end
    table.sort(more, function(a, b) if a.f ~= b.f then return a.f > b.f end return a.id < b.id end)
    for i = 1, #more do
        if sum >= n then break end
        ids[more[i].id], list[#list + 1], sum = true, more[i].id, sum + more[i].f
    end
    if sum < n then return nil end
    return ids, list
end

local function members(o)
    local out = {}
    for i = 1, #o.list do
        local r, b = Store.get(o.list[i]), HN.RT.bodies[o.list[i]]
        if r ~= nil and b ~= nil and not o.left[r.id] then out[#out + 1] = { rec = r, body = b, st = HN.RT.walkState(r.id) } end
    end
    return out
end
-- It is over, for all of them. why: the words for the console; clear: nothing is left out there.
function Cull.finish(b, why, clear)
    local o = Cull.out[b]
    if o == nil then return end
    Cull.out[b] = nil
    for i = 1, #o.list do
        local r, st = Store.get(o.list[i]), HN.RT.walk[o.list[i]]
        if st ~= nil and st.part ~= nil and st.part.cull then st.part = nil end
        local body = HN.RT.bodies[o.list[i]]
        if r ~= nil then
            if body ~= nil and st ~= nil and st.goal ~= nil and st.goal.name == "cull" and r.goalX ~= nil and not Goals.urgent(st) then HN.Walk.halt(body, r) end
            rest(r, clear and Cull.REST_MIN / 3 or Cull.REST_MIN)
            Goals.news(r.id)
        end
    end
    if clear then Cull.land[b] = nil Cull.count.clear = Cull.count.clear + 1
    elseif Cull.land[b] ~= nil then Cull.land[b].till = Places.now() + Cull.REST_MIN end -- (nor do the others go out after them one by one)
    HN.log("the round " .. (o.name or "") .. " led is over: " .. why .. " (" .. o.killed .. " killed)")
end

-- The nearest one they know of that is theirs to take; how many they know of near them.
function Cull.target(rec, body, st, o, now)
    local h, n, zx, zy, zz, zo = rec.home, Flee.zombies()
    local x, y = body:getX(), body:getY()
    local best, bestD, near = nil, nil, 0
    for i = 1, n or 0 do
        local q, d = zo[i], HN.dist2(x, y, zx[i], zy[i])
        if zz[i] == 0 and d <= Cull.SEE * Cull.SEE and not q:isDead() and q:getCurrentSquare() ~= nil and Flee.knows(st, now, zx[i], zy[i], d, Flee.MEMORY_MS) then
            if d <= 144 then near = near + 1 end
            local has = Cull.skip[q] ~= nil and "nobody" or o.claim[q]
            if HN.dist2(zx[i], zy[i], h.x, h.y) <= (Cull.R + 6) * (Cull.R + 6) and (has == nil or has == rec.id) and (bestD == nil or d < bestD) then best, bestD = q, d end
        end
    end
    return best, near
end

local CORNER = { { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } }
local function points(rec, l)
    local out, h = { { x = l.x, y = l.y } }, rec.home
    for i = 1, 4 do
        local f = HN.Body.freeNear(h.x + CORNER[i][1] * Cull.ROUND, h.y + CORNER[i][2] * Cull.ROUND, 0)
        if f ~= nil and f:isOutside() then out[#out + 1] = { x = f:getX(), y = f:getY() } end
    end
    return out
end

function Cull.own(body, rec, st, g, now)
    local b = rec.home ~= nil and rec.home.b or nil
    local o = b ~= nil and Cull.out[b] or nil
    if o == nil then
        if g.out ~= nil then return name(rec) .. " comes back from the round" end
        local l = b ~= nil and Cull.land[b] or nil
        if l == nil then return name(rec) .. " leaves it" end
        local ids, list = Cull.gather(rec, body, st, l.n, now)
        if ids == nil then
            Cull.count.many = Cull.count.many + 1
            rest(rec, Cull.REST_MIN)
            l.till = Places.now() + Cull.REST_MIN
            say(rec, body, st, "cullmany")
            HN.log(name(rec) .. " stays in: " .. l.n .. " of the dead about, too many for those who are here")
            return name(rec) .. " stays in: " .. l.n .. " of the dead about, too many for those who are here"
        end
        o = { ids = ids, list = list, left = {}, claim = {}, at = now, i = 1, killed = 0, lead = rec.id, name = name(rec), n = l.n, points = points(rec, l) }
        Cull.out[b] = o
        Cull.count.out = Cull.count.out + 1
        for i = 1, #list do if list[i] ~= rec.id then Goals.news(list[i]) end end
        say(rec, body, st, #list > 1 and "cullus" or "cullgo")
        HN.log(name(rec) .. " goes out for the dead near home (" .. l.n .. " seen, " .. #list .. " go)")
    end
    g.out, o.left[rec.id] = true, nil
    if not day() then Cull.finish(b, "it is getting dark") return name(rec) .. " comes in for the night" end
    if now - o.at > Cull.LAST_MS then Cull.finish(b, "they have been at it long enough") return name(rec) .. " comes back from the round" end
    if not Cull.fit(rec, st, body, true) then Cull.finish(b, name(rec) .. " has had enough") return name(rec) .. " can't go on, and comes back" end
    local z, near = Cull.target(rec, body, st, o, now)
    local force, mates = 0, members(o)
    for i = 1, #mates do force = force + Cull.force(mates[i].rec, mates[i].body) end
    if near > force * Cull.ATONCE then Cull.finish(b, "more of them than they came for") return name(rec) .. " turns back: too many" end
    if z ~= nil then
        o.claim[z] = rec.id
        st.part = { k = "mates", z = z, seen = now, at = now, cull = true }
        Ask.on[rec.id] = st.part
        o.quiet = nil
        return nil
    end
    if (st.breathLv or 0) >= 1 then -- (they get their breath back before they go on)
        if rec.goalX ~= nil then HN.Walk.halt(body, rec) g.paused = true end
        return nil
    end
    if o.lead ~= rec.id then
        local lead = HN.RT.bodies[o.lead]
        if lead == nil or o.left[o.lead] then o.lead = rec.id return nil end
        local lx, ly = floor(lead:getX()), floor(lead:getY())
        if HN.dist2(body:getX(), body:getY(), lx + 0.5, ly + 0.5) > 25 then
            if rec.goalX == nil or HN.dist2(rec.goalX, rec.goalY, lx, ly) > 16 then Goals.go(body, rec, st, g, lx, ly, floor(lead:getZ())) end
        end
        return nil
    end
    local p = o.points[o.i]
    if p == nil then
        for i = 1, #mates do if mates[i].st.part ~= nil then return nil end end -- (one of them is at it yet)
        if o.left0 then Cull.finish(b, "all but one they could not get at", true) return name(rec) .. " has been round" end
        say(rec, body, st, "culldone")
        Cull.finish(b, "the land is clear", true)
        return name(rec) .. " has been round: nothing left"
    end
    if #mates > 1 and rec.goalX == nil and o.waitFor ~= o.i then -- (they set out together: until the others are near, ten seconds at most)
        o.waitAt = o.waitAt or now
        for i = 1, #mates do if HN.dist2(mates[i].body:getX(), mates[i].body:getY(), body:getX(), body:getY()) > 64 and now - o.waitAt < 10000 then return nil end end
        o.waitFor, o.waitAt = o.i, nil
    end
    if Cull.to(body, rec, st, g, p.x, p.y, 0, 2.5) ~= nil then o.i = o.i + 1 end
    return nil
end

Goals.add({
    name = "cull", word = "the dead round the house", keep = 6, restMin = Cull.REST_MIN,
    score = Cull.score,
    setOut = function() return "goes out for the dead near home" end,
    own = Cull.own,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if goal.name == "cull" and away(rec) then return false end
    if may ~= nil then return may(rec, st, goal) end
end

-- By hand, while they are at it.
function Cull.at(rec) local o = rec.home ~= nil and Cull.out[rec.home.b] or nil return o ~= nil and o.ids[rec.id] == true and not o.left[rec.id] and o or nil end
local guns = Order.guns
Order.guns = function(rec, st) if Cull.at(rec) ~= nil then return "no" end return guns(rec, st) end
-- They came for these: seeing them is no reason to run, as long as they are no more than that.
local leave = Flee.leaveHook
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    local o = Cull.at(rec)
    if o ~= nil and (st.part == nil or st.part.cull) and not st.fleeing and not st.stand and Cull.fit(rec, st, body, true) then
        local _, near = Cull.target(rec, body, st, o, now)
        local force = 0
        for _, m in ipairs(members(o)) do force = force + Cull.force(m.rec, m.body) end
        if near <= force * Cull.ATONCE then return Fight.STAND_RADIUS end
    end
    return leave(body, rec, st, now, radius, standing)
end

-- Once a game second (HN_Runtime).
function Cull.step(now)
    if not Cull.ON then return end
    local houses = {}
    for b in pairs(Cull.out) do houses[#houses + 1] = b end
    for h = 1, #houses do
        local b, o = houses[h], Cull.out[houses[h]]
        local any = false
        for i = 1, #o.list do
            local id = o.list[i]
            local r, body, st = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
            if r == nil or body == nil or st == nil then o.left[id] = true
            else
                local p = st.part
                if p ~= nil and p.cull then
                    local z = p.z
                    if z:isDead() or z:getCurrentSquare() == nil then HN.Stand.release(id, st)
                    elseif now - p.at > Cull.EACH_MS or floor(z:getZ()) ~= 0 then
                        Cull.skip[z], o.left0 = Places.now() + Cull.OLD, true -- (they can't get at it)
                        HN.Stand.release(id, st)
                    else p.seen = now end
                elseif st.fleeing then o.broken = r end
                -- (somebody who has something more pressing: the others go on)
                if st.goal ~= nil and st.goal.name ~= "cull" and st.part == nil and now - o.at > 20000 then o.left[id] = true end
                if not o.left[id] then any = true end
            end
        end
        for z in pairs(o.claim) do
            if z:isDead() then o.killed, Cull.count.killed, o.dead = o.killed + 1, Cull.count.killed + 1, z break end
        end
        if o.dead ~= nil then o.claim[o.dead], o.dead = nil, nil end
        if o.broken ~= nil then Cull.finish(b, name(o.broken) .. " had to run") elseif not any or now - o.at > Cull.LAST_MS + 60000 then Cull.finish(b, "nobody is out there any more") end
    end
    if Cull.skipAt == nil or now - Cull.skipAt > 60000 or now < Cull.skipAt then
        Cull.skipAt = now
        local keep, min = {}, Places.now()
        for z, t in pairs(Cull.skip) do if min < t and not z:isDead() and z:getCurrentSquare() ~= nil then keep[z] = t end end
        Cull.skip = keep
    end
    for id, body in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walk[id]
        if r ~= nil and st ~= nil and r.home ~= nil and not st.asleep and (st.cullAt == nil or now >= st.cullAt) and body:getCurrentSquare() ~= nil then
            st.cullAt = now + Cull.LOOK_MS
            if atHome(r, body:getX(), body:getY(), Cull.R + 15) then HN.tryOnce("cull.notice", Cull.notice, r, st, body, now) end
        end
    end
end
function Cull.reset() Cull.land, Cull.out, Cull.skip = {}, {}, {} end

---------------------------------------------------------------------------
-- Far away: once a day, at ten in the morning
---------------------------------------------------------------------------

local function armed(rec) return HN.Carry.best(rec, function(e) return e.wd end) ~= nil end
function Cull.paper(id)
    if not Cull.ON or not Happen.ON or HN.RT.bodies[id] ~= nil or floor(HN.hourOfDay()) ~= 10 then return nil end
    local rec = Store.get(id)
    if rec == nil or rec.home == nil or not Paper.atHome(rec) then return nil end
    -- one of the household does it for all
    local list = {}
    for _, oid in ipairs(rec.hh ~= nil and House.members(rec.hh) or { id }) do
        local r = Store.get(oid)
        if r ~= nil and HN.RT.bodies[oid] == nil and r.pp == nil and (oid == id or Paper.atHome(r)) and not Needs.asleep(r) and Health.overall(r) >= Cull.HP and HN.Ill.level(r) == 0 then list[#list + 1] = r end
    end
    if list[1] ~= rec then return nil end
    local now, thick = Needs.now(), Happen.thick(rec.home.x, rec.home.y, Health.now())
    if thick <= 0.05 then return nil end
    local r0 = roll()
    local n, might, go = 1 + floor(math.min(2, thick) * Happen.CROWD * r0 * r0), 0, {}
    for i = 1, #list do
        if armed(list[i]) and Cull.WILL[1] + (pe(list[i], "nerve") - 50) * Cull.WILL[2] - (pe(list[i], "caution") - 50) * Cull.WILL[3] > 0 then
            go[#go + 1], might = list[i], might + Happen.might(list[i])
        end
    end
    if #go == 0 or n * Happen.EACH > might * 0.7 then return nil end
    Cull.count.paper = Cull.count.paper + 1
    local who = go[1 + floor(roll() * #go)]
    if roll() < 0.25 * n * Happen.EACH / might then
        local kind = Fight.biteWound(who, 1, 2, nil, function() return roll() * 100 end)
        if kind ~= nil then
            Health.wound(who, Health.hitPart(function(k) return floor(roll() * k) end), kind, now, nil, "the dead")
            Health.zombieWound(who, kind, now)
        end
    end
    for i = 1, #go do if HN.Moment ~= nil then HN.Moment.note(go[i], "killed") end end
    for i = 1, #list do list[i].culled = floor(now) end
    HN.log(name(rec) .. " (far away) " .. (#go > 1 and "and " .. #go - 1 .. " more clear" or "clears") .. " " .. n .. " of the dead from round the house")
    return n
end
local risky = Happen.riskHook
Happen.riskHook = function(rec, x, y, risk)
    if risky ~= nil then risk = risky(rec, x, y, risk) or risk end
    if rec.culled ~= nil and rec.home ~= nil and Needs.now() - rec.culled < 1440 and HN.dist2(x, y, rec.home.x, rec.home.y) <= Cull.R * Cull.R then return risk * Cull.SAFER end
    return risk
end

Sched:add({ name = "cull.step", every = 1000, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS, fn = function(now) Cull.step(now) end, why = "zombies seen near home, and those out after them" })
Sched:onClock("hour", "cull.hour", function(id) HN.tryOnce("cull.paper", Cull.paper, id) end, true)
Events.OnGameStart.Add(function() Cull.reset() end)

return Cull
