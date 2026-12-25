-- HN_World.lua (living-world-plan.md): the living world, joined up.
--
-- The pieces: HN_Roads (the map on paper), HN_Travel (going somewhere for a reason), HN_Happen
-- (the dead, a fall), HN_Trace (what is left behind), HN_News (what people know). This file is
-- where they meet the rest of the mod, and nothing else:
--   each game hour   World.hour(rec), from HN_Paper.onHour, for a survivor without a body: where
--                    they are on a trip to a house, travel, what the hour holds for them, a night
--                    in the open, the evening's talk at home
--   a house gone through (HN_Paper.back)   World.searched: empty-handed, or a lot to find
--   two meet far away (HN_FarFolk.meet)     World.met: each saw the other; who gets on, swaps news
--   two talk near you (HN_Chat.begin)       the same
--   somebody dies (HN_Runtime, RT.die)      World.died: who was there knows; far away, a trace
--   who knows of a death at once (HN_Folk.hears): only those who were there. The rest when the
--                    news reaches them (Joe, 2026-12-19: they know only what they could have seen)
-- The four that are not HN_Paper's are listened to by taking the function's place and calling the
-- old one first (each is called through its table, so this works; KAHLUA-LUA51.md 6).
--
-- Jobs (HN_Sched): "travel.work" four times a game second (a route, a bit at a time; one compare
-- when none is wanted), "travel.second" once a game second (travellers near you; one compare when
-- there are none), "trace.step" every 5 game seconds (one compare when there are no traces),
-- "world.day" once a game day (cold places forgotten: one pass over the hot ones).
-- World.hour: once a game hour per survivor without a body: a dozen compares, two game calls for
-- the map's zombie number, one for "are they in a building" when they are neither at home nor on
-- a trip.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Paper = require "HumanNature/HN_Paper"
local Goals = require "HumanNature/HN_Goals"
local Folk = require "HumanNature/HN_Folk"
local Far = require "HumanNature/HN_FarFolk"
local Chat = require "HumanNature/HN_Chat"
local Roads = require "HumanNature/HN_Roads"
local News = require "HumanNature/HN_News"
local Happen = require "HumanNature/HN_Happen"
local Trace = require "HumanNature/HN_Trace"
local Travel = require "HumanNature/HN_Travel"

local World = {}
HN.World = World

World.ON = true
World.WITNESS = 40       -- tiles: who is this near a death knows of it
World.RICH = 6           -- things taken from one house, from which it is "plenty to find there"
World.TALK_R = 30        -- tiles: the evening's talk is with those this near
World.count = { hours = 0, deaths = 0 }

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function loaded(x, y) return getCell():getGridSquare(floor(x), floor(y), 0) ~= nil end
local function away(id) return RT.bodies[id] == nil end

---------------------------------------------------------------------------
-- Each hour
---------------------------------------------------------------------------

local function indoors(rec)
    local w = getWorld ~= nil and getWorld() or nil
    local g = w ~= nil and w:getMetaGrid() or nil
    return g ~= nil and g:getBuildingAt(rec.x, rec.y) ~= nil
end
-- How exposed they are this hour (HN_Happen.EXPOSE).
function World.where(rec, hour)
    if rec.pp ~= nil then return rec.pp.b ~= nil and "house" or "road" end
    local asleep = Needs.asleep(rec)
    if rec.home ~= nil and Paper.atHome(rec) then return asleep and "home" or "inside" end
    local tv = rec.tv
    if tv ~= nil and tv.st == "go" and not asleep and not Paper.isNight(hour) then return "road" end
    return HN.tryOnce("world.indoors", indoors, rec) and "inside" or "rough"
end

-- (W6) On a trip to a house they are where the clock says: on the way there, in it, on the way
-- back. Never put on ground the game has loaded.
function World.onTheWay(rec, now)
    local p = rec.pp
    if p == nil or p.b == nil or p.fx == nil or p.from == nil or p.til == nil then return end
    local leg = p.til - p.to
    local x, y = p.x, p.y
    if now < p.from and leg > 0 then
        local f = math.max(0, 1 - (p.from - now) / leg)
        x, y = p.fx + (p.x - p.fx) * f, p.fy + (p.y - p.fy) * f
    elseif now > p.to and leg > 0 and rec.home ~= nil and rec.tv == nil then
        local f = math.min(1, (now - p.to) / leg)
        x, y = p.x + (rec.home.x - p.x) * f, p.y + (rec.home.y - p.y) * f
    end
    if not loaded(x, y) then Store.setPos(rec, x, y, 0) end
end

-- What somebody who is with them sees of it.
local function company(rec, fn)
    local seen = {}
    local function one(id)
        local o = Store.get(id)
        if o ~= nil and id ~= rec.id and not seen[id] and away(id) and o.x ~= nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= World.TALK_R * World.TALK_R then
            seen[id] = true
            fn(o)
        end
    end
    if rec.party ~= nil and rec.party.lost == nil then one(rec.party.w) end
    local l = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    for i = 1, l ~= nil and #l or 0 do one(l[i]) end
    if rec.hh ~= nil and HN.House ~= nil then
        local m = HN.House.members(rec.hh)
        for i = 1, #m do one(m[i]) end
    end
end

function World.befell(rec, what, n, now)
    if what == "away" or what == "ran" then return end
    rec.tvA = floor(now) -- (set upon: it weighs on staying, HN_Travel)
    if what == "hurt" or what == "caught" then
        company(rec, function(o) News.note(o, "hurt", rec.x, rec.y, { who = rec.id, wn = name(rec) }) end)
    end
end

-- The evening: those who live or travel together tell each other the day's news.
function World.evening(rec)
    company(rec, function(o) News.swap(rec, o) end)
end

-- One game hour for one survivor without a body (HN_Paper.onHour, after their paper hour).
function World.hour(rec)
    if not World.ON or rec == nil or rec.x == nil or not away(rec.id) then return end
    World.count.hours = World.count.hours + 1
    local now, hour = Needs.now(), HN.hourOfDay()
    World.onTheWay(rec, now)
    HN.tryOnce("travel.hour", Travel.hour, rec, now, hour)
    if Store.get(rec.id) == nil then return end
    local where = World.where(rec, hour)
    if Needs.asleep(rec) then
        if not rec.tvS then
            rec.tvS = true
            if where == "rough" then HN.tryOnce("trace.camp", Trace.camp, rec, now) end
        end
    else
        rec.tvS = nil
    end
    local what, n = HN.tryOnce("happen.hour", Happen.hour, rec, where, now)
    if what ~= nil and Store.get(rec.id) ~= nil then World.befell(rec, what, n, now) end
    if Store.get(rec.id) ~= nil and floor(hour) == 20 then HN.tryOnce("world.evening", World.evening, rec) end
end

---------------------------------------------------------------------------
-- Things the rest of the mod tells us
---------------------------------------------------------------------------

-- A house gone through on paper (HN_Paper.back): n things taken; looted: somebody was there before.
function World.searched(rec, p, n, looted)
    if not World.ON or p == nil or p.x == nil or p.own then return end -- (own: their own house, at the world's start: HN_Spawn)
    if n == 0 then
        rec.tvE = (rec.tvE or 0) + 1
        if looted then News.note(rec, "bare", p.x, p.y) end
    elseif n >= World.RICH then
        rec.tvE = nil
        if not looted then News.note(rec, "food", p.x, p.y) end
    elseif n >= 3 then
        rec.tvE = nil
    end
end

-- Two have met, far away or near you.
function World.met(a, b, how)
    if not World.ON or a == nil or b == nil or a.x == nil or b.x == nil then return end
    News.alive(a, b.id)
    News.alive(b, a.id)
    News.note(a, "seen", b.x, b.y, { who = b.id, wn = name(b) })
    News.note(b, "seen", a.x, a.y, { who = a.id, wn = name(a) })
    if how == "well" then News.swap(a, b) end
end

-- Somebody dies. body: theirs, when it happens on loaded ground.
function World.died(rec, why, body)
    if not World.ON or rec == nil or rec.x == nil then return end
    World.count.deaths = World.count.deaths + 1
    local x, y = rec.x, rec.y
    if body ~= nil then x, y = floor(body:getX()), floor(body:getY()) end
    Travel.stop(rec)
    local who = name(rec)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and r.x ~= nil and HN.dist2(r.x, r.y, x, y) <= World.WITNESS * World.WITNESS then
            News.note(r, "dead", x, y, { who = rec.id, wn = who, c = why, near = true })
        end
    end
    -- far away the game keeps nothing: we do (with a body the game makes the corpse itself)
    if body == nil then HN.tryOnce("trace.died", Trace.died, rec, x, y, Places.now()) end
end

---------------------------------------------------------------------------
-- Joined up, once, as the file loads
---------------------------------------------------------------------------

local function listen(mod, key, flag, wrap)
    if mod == nil or mod[flag] then return end
    mod[flag] = true
    mod[key] = wrap(mod[key])
end
function World.install()
    Folk.hears = function(r, rec, body)
        if not World.ON then return true end
        local x, y = rec.x, rec.y
        if body ~= nil then x, y = body:getX(), body:getY() end
        return r.x ~= nil and x ~= nil and HN.dist2(r.x, r.y, x, y) <= World.WITNESS * World.WITNESS
    end
    listen(Far, "meet", "__world", function(old)
        return function(a, b)
            local how = old(a, b)
            HN.tryOnce("world.met", World.met, a, b, how)
            return how
        end
    end)
    listen(Chat, "begin", "__world", function(old)
        return function(a, b, ...)
            local topic = old(a, b, ...)
            if topic ~= nil then HN.tryOnce("world.talked", World.met, Store.get(a), Store.get(b), "well") end
            return topic
        end
    end)
    listen(RT, "die", "__world", function(old)
        return function(rec, why)
            if rec ~= nil then HN.tryOnce("world.died", World.died, rec, why, RT.bodies[rec.id]) end
            return old(rec, why)
        end
    end)
    Travel.addGoal()
end
World.install()

local function on() return World.ON and RT.active and getSpecificPlayer(0) ~= nil end
Sched:add({ name = "travel.work", every = 250, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS,
    fn = function() if on() then Roads.boundsStep() Travel.work() end end, why = "a traveller's route, a bit at a time; one compare when none is wanted (and, once a session, how big the map is)" })
Sched:add({ name = "travel.second", every = 1000, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS,
    fn = function() if on() then Travel.second() end end, why = "travellers whose way is near you walk it by the clock; one compare when there are none" })
Sched:add({ name = "trace.step", every = 5000, clock = "game", perNpc = false, minRealMs = 1000,
    fn = function() if on() then Trace.step() end end, why = "what happened far away is made real out of your sight; one compare when nothing waits" })
Sched:add({ name = "needs.rest", every = 250, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS,
    fn = function() Needs.rest() end, why = "with over 300 people, the rest of the once-a-minute look at everybody's needs, 300 at a time; one compare otherwise" })
Sched:onClock("day", "world.day", function() if Store.ready() then Happen.tidy(Places.now()) end end, false)

-- A world starts: the map may be another one, and nobody is known to be near you yet.
Events.OnGameStart.Add(function()
    Roads.reset()
    HN.tryOnce("travel.reset", Travel.reset)
end)

return World
