local HN = require "HumanNature/HN_Core"
local Sense = require "HumanNature/HN_Sense"
local Places = require "HumanNature/HN_Places"

local Know = {}
HN.Know = Know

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

Know.WAYS_MAX = 200
Know.SEE_WAY = 30
Know.SEE_MIN = 4
Know.LOOK_TURN = 12
Know.LOOK_GLANCE = 4

local function linkKey(l)
    local k = l.ek
    if k == nil then
        k = edgeKey(l.ax, l.ay, l.bx, l.by, l.z)
        l.ek = k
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
        Flee = require "HumanNature/HN_Flee"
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
                    st.lookI = i - 1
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
        Flee = require "HumanNature/HN_Flee"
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
                        st.seeI = i - 1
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
