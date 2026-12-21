-- Human Nature: what a survivor knows about doors and windows (v0.1.85).
--
-- Split out of HN_Walk.lua, where it had grown up piece by piece (v0.1.79 to v0.1.84).
-- Walking decides where to go; this file answers one kind of question for it: "what
-- does this survivor know about that door or window?" Nothing here moves anybody.
--
-- Two small tables in each survivor's own save record, both door edge -> game hour:
--  * rec.shut: doors and windows that didn't open when tried (a game day)
--  * rec.ways: ways between a room and the outside that they have seen or used
-- A door edge is one number made from its place (edgeKey), so no strings are built:
-- these are asked for every shut door and every outside way in a plan.
--
-- Call rate: everything here runs only when HN_Walk asks: when a plan is made, when a
-- door or window is tried or stepped through, and for the walking glance (lookOut with
-- the cone: once a second for one walking survivor outside a building they don't
-- fully know, at most Know.LOOK_GLANCE line checks). Nothing runs by itself.

local HN = require "HumanNature/HN_Core"
local Sense = require "HumanNature/HN_Sense"
local Places = require "HumanNature/HN_Places"

local Know = {}
HN.Know = Know

-- What a survivor remembers about doors that didn't open (route-map proposal, step 3;
-- Joe, Dec 17: each survivor's own memory, kept in their own record, checked again
-- after 1 game hour).
--  * rec.shut: a plain table in the save record, door edge (a number) -> the game hour
--    it was tried. Two kinds per door: "didn't open from out here" (a locked outside
--    door: from the room side a survivor can still unlock it, as a player can) and
--    "won't open at all" (marked locked for good, a garage door, something in the way).
--  * The door is named by the square that carries it on its north or west edge, as a
--    number (no strings made: this is asked for every shut door in a plan).
--  * Written when a door fails to open; old entries are dropped then too, so the table
--    stays a handful of doors. Read when a plan weighs a shut door: one table lookup
--    for a survivor who remembers nothing, one clock read more for one who does.
-- (v0.1.81, Joe: "whatever is most realistic in real life") Nobody forgets a locked
-- door in an hour, so it is a day now (it was 1). And seeing is believing: a door they
-- remember as locked that now stands open, or that they have just opened themselves,
-- is forgotten on the spot (Know.forget), so they use it again the same day.
Know.SHUT_HOURS = 24

local function edgeKey(ax, ay, bx, by, z)
    local x, y, dir = ax, ay, 0
    if bx ~= ax then
        if bx > ax then x = bx end
    else
        dir = 1
        if by > ay then y = by end
    end
    return ((((z + 32) * 20000 + x) * 20000 + y) * 2 + dir) * 2
end

local oldKeys = {}
function Know.remember(rec, ax, ay, bx, by, z, forGood)
    local now = getGameTime():getWorldAgeHours()
    local m = rec.shut
    if m == nil then
        m = {}
        rec.shut = m
    else
        local n = 0
        for k, t in pairs(m) do
            if now - t >= Know.SHUT_HOURS then n = n + 1; oldKeys[n] = k end
        end
        for i = 1, n do m[oldKeys[i]] = nil; oldKeys[i] = nil end
    end
    local k = edgeKey(ax, ay, bx, by, z)
    if forGood then k = k + 1 end
    m[k] = now
end

function Know.forget(rec, ax, ay, bx, by, z)
    local m = rec ~= nil and rec.shut or nil
    if m == nil then return end
    local k = edgeKey(ax, ay, bx, by, z)
    m[k], m[k + 1] = nil, nil
end

-- 0: nothing remembered. 1: didn't open from outside. 2: won't open at all.
function Know.knownShut(rec, ax, ay, bx, by, z)
    local m = rec ~= nil and rec.shut or nil
    if m == nil then return 0 end
    local k = edgeKey(ax, ay, bx, by, z)
    local t1, t0 = m[k + 1], m[k]
    if t1 == nil and t0 == nil then return 0 end
    local now = getGameTime():getWorldAgeHours()
    if t1 ~= nil and now - t1 < Know.SHUT_HOURS then return 2 end
    if t0 ~= nil and now - t0 < Know.SHUT_HOURS then return 1 end
    return 0
end

-- Ways in and out that a survivor knows (v0.1.84). Joe: "technically she might not
-- know there's a back door." Until now a plan could use every door and window of a
-- building the moment its map was read, seen or not. Now a door, window or opening
-- between a room and the outside can be planned through only by a survivor who knows
-- it. Doors between two rooms are left as they were: inside, a survivor is taken to
-- find the next door as they go.
--  * rec.ways: a plain table in the save record, door edge (the number from edgeKey)
--    -> the game hour it was learned. At most Know.WAYS_MAX; past that the oldest
--    quarter is dropped. Each survivor's own, saved with them.
--  * Learned by: standing in the room it belongs to (learnRoom: on entering a room,
--    its ways out); trying it or stepping through it; and seeing it from outside
--    (lookOut): as far as they see a zombie in this light, at most Know.SEE_WAY tiles
--    (v0.1.87; the light and weather figures HN_Sense already reads), with a clear
--    line to the square in front of it.
--  * Two kinds of look. Turning to look (a plan is being made and they stand
--    outside): every side, up to Know.LOOK_TURN line checks. A glance while walking
--    (Walk.progress, once a second, only outside and only while the building they
--    are dealing with still has ways they don't know): the view cone that sight of
--    zombies and players uses (Flee.inFront: full range in front, half at the edge,
--    nothing behind), up to Know.LOOK_GLANCE line checks.
--  * Knowing no way in, they walk round the building by its corners and look from
--    each (exploreNext), unless a window they know won't open is the cheaper trouble:
--    the walk is counted as half the way round the rooms' box, double while fleeing
--    (Joe: "should I walk around to try to find a door or should I smash the
--    window? especially if they are being chased"), against what the smash adds.
-- Call rate: nothing new on a timer except the glance, and that is 1 square read, 2
-- facing reads and at most 4 line checks a second for one walking survivor, switched
-- off as soon as they know every way into that building.
Know.WAYS_MAX = 200
-- (v0.1.87, Joe's log: at night a survivor walked past an open shop door 14 tiles off
-- and never saw it) The distance was 20 tiles times the light figure, which at night
-- came to about 7 tiles, while the same survivor spots a zombie at 24 in that light.
-- A doorway is no harder to see than a person, so it now uses the same sum as their
-- sight of zombies and people (HN_Sense: 70 tiles by day, 10 on a moonless night, more
-- by moonlight, less in fog and rain), capped at Know.SEE_WAY.
Know.SEE_WAY = 30
Know.SEE_MIN = 4
Know.LOOK_TURN = 12
Know.LOOK_GLANCE = 4

local function linkKey(l)
    local k = l.ek
    if k == nil then
        k = edgeKey(l.ax, l.ay, l.bx, l.by, l.z)
        l.ek = k -- (a fact about the door, not about who is asking)
    end
    return k
end

local function learnKey(rec, k)
    local w = rec.ways
    if w == nil then
        w = {}
        rec.ways, rec.waysN = w, 0
    end
    if w[k] ~= nil then return false end
    w[k] = getGameTime():getWorldAgeHours()
    rec.waysN = (rec.waysN or 0) + 1
    if rec.waysN > Know.WAYS_MAX then
        -- too many: let go of the oldest quarter
        local lo, hi = nil, nil
        for _, t in pairs(w) do
            if lo == nil or t < lo then lo = t end
            if hi == nil or t > hi then hi = t end
        end
        local cut, n = lo + (hi - lo) / 4, 0
        for key, t in pairs(w) do
            if t <= cut and key ~= k and n < Know.WAYS_MAX / 4 then n = n + 1; oldKeys[n] = key end
        end
        for i = 1, n do w[oldKeys[i]] = nil; oldKeys[i] = nil end
        rec.waysN = rec.waysN - n
    end
    return true
end

function Know.learnWay(rec, ax, ay, bx, by, z)
    return learnKey(rec, edgeKey(ax, ay, bx, by, z))
end

function Know.knowsWay(rec, l)
    local w = rec.ways
    return w ~= nil and w[linkKey(l)] ~= nil
end

-- Standing in a room: its ways to the outside are known. Asked once per room entered.
local function learnRoom(rec, st, m, room)
    if st.roomSeen == room then return end
    st.roomSeen = room
    local list = m.byRoom[room]
    if list == nil then return end
    for i = 1, #list do
        local l = list[i]
        if l.a == "out" or l.b == "out" then learnKey(rec, linkKey(l)) end
    end
end

local function lineOpen(x0, y0, z, x1, y1)
    return tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z, x1, y1, z, false)) ~= "Blocked"
end

-- Looking at a building from outside: which of its ways in can be seen from here?
-- cone: only what is in view (a glance); otherwise every side (turning to look).
-- Returns how many were learned, and whether some are still unknown.
local function lookOut(body, rec, st, m, cone, budget)
    local list = m.byRoom["out"]
    local n = list ~= nil and #list or 0
    if n == 0 then return 0, false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local range = Sense.RANGE * (Sense.light or 1) * (Sense.weather or 1)
    if range > Know.SEE_WAY then range = Know.SEE_WAY end
    if range < Know.SEE_MIN then range = Know.SEE_MIN end
    local fx, fy, Flee = nil, nil, nil
    if cone then
        Flee = require "HumanNature/HN_Flee" -- (HN_Flee requires this file: looked up at call time)
        fx, fy = body:getDotWithForwardDirection(x + 1, y), body:getDotWithForwardDirection(x, y + 1)
    end
    local i, checks, learned, unknown = st.lookI or 0, 0, 0, 0
    if i >= n then i = 0 end
    for _ = 1, n do
        i = HN.mod(i, n) + 1
        local l = list[i]
        if l.z == z and not Know.knowsWay(rec, l) then
            unknown = unknown + 1
            local ox, oy = l.ax, l.ay
            if l.a ~= "out" then ox, oy = l.bx, l.by end
            local dx, dy = ox + 0.5 - x, oy + 0.5 - y
            local r = range
            local view = 2
            if cone then
                view = Flee.inFront(dx, dy, fx, fy, Sense.eyeExtra)
                if view == 1 then r = r * Sense.SIDE end
            end
            if view > 0 and dx * dx + dy * dy <= r * r then
                if checks >= budget then
                    st.lookI = i - 1 -- start here next time
                    return learned, true
                end
                checks = checks + 1
                if lineOpen(x, y, z, ox, oy) then
                    learnKey(rec, linkKey(l))
                    learned = learned + 1
                    unknown = unknown - 1
                end
            end
        end
    end
    st.lookI = i
    return learned, unknown > 0
end
-- Rooms they can see (v0.1.112, Joe's eat test: "his viewcone should've shown him the
-- obvious kitchen in front of him before he checked bedrooms"). A room counts as seen,
-- and so known (Places.knowRoom), when one of a few of its squares is in their view and
-- in range, with a clear line to it (open doorways and arches let the eye through,
-- walls and shut doors don't; the same line check as doors and windows above).
--  * The squares tried in each room: per rect, the one nearest them and the middle one.
--  * Range: their sight indoors (HN_Sense: 70 tiles in daylight, less in the dark),
--    capped at Know.SEE_WAY, at least Know.SEE_MIN; half at the edge of their view.
--  * cone true: only what is in front (a glance as they go; the same cone as for
--    zombies and doors). cone false: every side (turning to look round as they start
--    a search; standing survivors look all round every few seconds anyway).
-- rooms = Places.roomList entries; st.seeI keeps the place so a small budget still
-- reaches every room over a few passes. Returns the rooms newly seen (a list) or nil.
-- Call rate: only during a search for food or water: once when it starts (budget
-- Know.SEE_START line checks) and once a game second while it goes on (Know.SEE_GLANCE).
-- Table math plus at most the budget in line checks; rooms they know cost a lookup.
Know.SEE_START = 16
Know.SEE_GLANCE = 4

local function samples(room, x, y)
    local out = {}
    for i = 1, #room.rects do
        local r = room.rects[i]
        local nx = math.max(r[1], math.min(math.floor(x), r[1] + r[3] - 1))
        local ny = math.max(r[2], math.min(math.floor(y), r[2] + r[4] - 1))
        out[#out + 1] = nx
        out[#out + 1] = ny
        out[#out + 1] = r[1] + math.floor(r[3] / 2)
        out[#out + 1] = r[2] + math.floor(r[4] / 2)
    end
    return out
end

function Know.seeRooms(body, rec, st, rooms, z, cone, budget)
    local n = #rooms
    if n == 0 then return nil end
    local x, y = body:getX(), body:getY()
    local range = Sense.RANGE * (Sense.lightIn or 1)
    if range > Know.SEE_WAY then range = Know.SEE_WAY end
    if range < Know.SEE_MIN then range = Know.SEE_MIN end
    local fx, fy, Flee = nil, nil, nil
    if cone then
        Flee = require "HumanNature/HN_Flee" -- (HN_Flee requires this file: looked up at call time)
        fx, fy = body:getDotWithForwardDirection(x + 1, y), body:getDotWithForwardDirection(x, y + 1)
    end
    local nowMin = Places.now()
    local i, checks, seen = st.seeI or 0, 0, nil
    if i >= n then i = 0 end
    for _ = 1, n do
        i = HN.mod(i, n) + 1
        local room = rooms[i]
        if not Places.knowsRoom(rec, room.id) then
            local sq = samples(room, x, y)
            for j = 1, #sq, 2 do
                local sx, sy = sq[j], sq[j + 1]
                local dx, dy = sx + 0.5 - x, sy + 0.5 - y
                local r = range
                local view = 2
                if cone then
                    view = Flee.inFront(dx, dy, fx, fy, Sense.eyeExtra)
                    if view == 1 then r = r * Sense.SIDE end
                end
                if view > 0 and dx * dx + dy * dy <= r * r then
                    if checks >= budget then
                        st.seeI = i - 1 -- start here next time
                        return seen
                    end
                    checks = checks + 1
                    if lineOpen(x, y, z, sx, sy) then
                        Places.knowRoom(rec, room.id, nowMin)
                        seen = seen or {}
                        seen[#seen + 1] = room
                        break
                    end
                end
            end
        end
    end
    st.seeI = i
    return seen
end

Know.lookOut = lookOut
Know.edgeKey = edgeKey
Know.linkKey = linkKey
Know.learnKey = learnKey
Know.learnRoom = learnRoom

return Know
