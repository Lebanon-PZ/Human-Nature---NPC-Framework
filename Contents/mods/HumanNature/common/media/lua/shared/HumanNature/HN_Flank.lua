local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local RouteMap = require "HumanNature/HN_RouteMap"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Meet = require "HumanNature/HN_Meet"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"

local Flank = {}
HN.Flank = Flank

Flank.ON = true
Flank.OUT, Flank.AHEAD = 13, 4
Flank.DEAD = 7
Flank.BEHIND = 24
Flank.LOOK_MS, Flank.GLANCE_MS = 5000, 2000
Flank.NOWAY_MS = 20000
Flank.NEAR, Flank.FAR = 10, 19
Flank.BACK, Flank.ON_AHEAD = -1, 9
Flank.PASSED = -2
Flank.LATE = -7
Flank.LEASH = 27
Flank.WALL = 5
Flank.ROAD, Flank.CORNER, Flank.WINDOW = 6, 4, 5.5
Flank.ROAD_W = 4
Flank.OFF, Flank.OFF_ALONG = 0.35, 0.4
Flank.WAY = 0.12
Flank.HOUSE = 1.5
Flank.APART = 5
Flank.AT = 1.4
Flank.BLIND_MS = 12000
Flank.AGAIN_MS = 4000
Flank.TRY_MS, Flank.TRIES = 2500, 4
Flank.BAD_MS = 60000
Flank.count = { posts = 0, open = 0, road = 0, corner = 0, window = 0 }

function Flank.place(w, id)
    local g = Form.ON and Form.groups[w] or nil
    if not Flank.ON or g == nil or g.kind ~= "flank" or g.places == nil then return nil end
    local k = g.slot[id]
    if k == nil or g.places[k] == nil or not g.places[k].flank then return nil end
    return k, g
end

function Flank.street(sq)
    local f = sq ~= nil and sq:getFloor() or nil
    local n = f ~= nil and f:getSpriteName() or nil
    return n ~= nil and string.sub(n, 1, 12) == "blends_stree"
end

local function road(cell, x, y, sx, sy, far)
    local run, most, last = 0, 0, nil
    for k = 1, far do
        if Flank.street(cell:getGridSquare(math.floor(x + sx * k), math.floor(y + sy * k), 0)) then
            run = run + 1
            if run > most then most, last = run, k end
        else run = 0 end
    end
    return most, last
end

local function sides(g, x, y, now)
    local cell = getCell()
    local onRoad = Flank.street(cell:getGridSquare(math.floor(x), math.floor(y), 0)) and Flank.street(cell:getGridSquare(math.floor(x + g.hx * 6), math.floor(y + g.hy * 6), 0))
    local same = g.sides ~= nil and g.sidesAt == g.at and g.onRoad == onRoad
    if same and g.sidesTo == g.toKept and g.sx * g.hx + g.sy * g.hy > 0.7 then return g.sides end
    local to = g.toKept or 1
    local rx, ry = -g.hy, g.hx
    local back = same and g.sx * g.hx + g.sy * g.hy < -0.3
    g.sidesTo, g.sidesAt, g.sx, g.sy = g.toKept, g.at, g.hx, g.hy
    if back then g.sides = { -g.sides[1], -g.sides[2] } return g.sides end
    if onRoad then
        g.sides, g.onRoad = { to, -to }, true
        return g.sides
    end
    g.onRoad = false
    local r, l = road(cell, x, y, rx, ry, 9), road(cell, x, y, -rx, -ry, 9)
    if r >= Flank.ROAD_W and l < Flank.ROAD_W then to = 1 elseif l >= Flank.ROAD_W and r < Flank.ROAD_W then to = -1 end
    g.sides = { to, to }
    return g.sides
end

local AROUND = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function wayIn(sq)
    local m = RouteMap.mapFor(sq, true)
    local out = m ~= nil and m.byRoom["out"] or {}
    for i = 1, #out do
        local l = out[i]
        if l.z == 0 then
            if l.kind == "opening" then return true end
            if l.kind == "door" and l.obj ~= nil and (l.obj:IsOpen() or not l.obj:isLocked() and not l.obj:isLockedByKey()) and not l.obj:isBarricaded() then return true end
        end
    end
    return false
end

local function value(cell, sq, x, y, out, along, fx, fy, sx, sy, roadAt)
    local v = -math.abs(out - Flank.OUT) * Flank.OFF - math.abs(along - Flank.AHEAD) * Flank.OFF_ALONG
    if Flank.street(sq) then return v - 3, "open" end
    local what = "open"
    if roadAt ~= nil and out > roadAt then v, what = v + Flank.ROAD, "road" end
    if sq:getRoom() ~= nil then
        for i = 1, 4 do
            local a = AROUND[i]
            local o = cell:getGridSquare(x + a[1], y + a[2], 0)
            if o ~= nil and o:getRoom() == nil and (a[1] * fx + a[2] * fy > 0.5 or a[1] * -sx + a[2] * -sy > 0.7) and sq:getWindowTo(o) ~= nil then
                return v + Flank.WINDOW - Flank.HOUSE, "window", a[1], a[2]
            end
        end
        return nil
    end
    for i = 1, 4 do
        local a = AROUND[i]
        local o = cell:getGridSquare(x + a[1], y + a[2], 0)
        if o ~= nil and o:getRoom() ~= nil and sq:isWallTo(o) and Form.room(x + 0.5, y + 0.5, 0, fx, fy, 3) >= 3 then
            local px, py = math.floor(x + 0.5 + fx * 2), math.floor(y + 0.5 + fy * 2)
            local q = cell:getGridSquare(px + a[1], py + a[2], 0)
            if q == nil or q:getRoom() == nil then return v + Flank.CORNER, "corner" end
            return v + 1, what
        end
    end
    return v, what
end
Flank.value = value

function Flank.find(body, rec, st, g, k, x, y, now)
    local cell, side = getCell(), sides(g, x, y, now)[k] * (st.postFlip and -1 or 1)
    local near = math.floor(Flank.NEAR * (g.k or 1))
    local hx, hy = g.hx, g.hy
    local sx, sy = -hy * side, hx * side
    local fx, fy = hx, hy
    if g.alert and not g.around and g.tx ~= nil then
        local dx, dy = g.tx - x, g.ty - y
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 1 then fx, fy = dx / d, dy / d end
    end
    local wide, last = road(cell, x, y, sx, sy, Flank.FAR - 2)
    local roadAt = (wide >= Flank.ROAD_W or g.onRoad) and (last or 0) or nil
    local other = nil
    for id, p in pairs(g.slot) do if p == 3 - k then other = HN.RT.walkState(id).post end end
    local bx, by, houses = body:getX(), body:getY(), {}
    local best, bestV = nil, nil
    for out = near, Flank.FAR do
        for along = Flank.BACK, Flank.ON_AHEAD do
            local px, py = math.floor(x + sx * out + hx * along), math.floor(y + sy * out + hy * along)
            local sq = cell:getGridSquare(px, py, 0)
            if sq ~= nil and Body.isStandable(sq) and not sq:HasTree() and not (other ~= nil and HN.dist2(px + 0.5, py + 0.5, other.x, other.y) < Flank.APART * Flank.APART)
                and not (st.postBad ~= nil and now < st.postBad.till and HN.dist2(px + 0.5, py + 0.5, st.postBad.x, st.postBad.y) < 36) then
                local v, what, wx, wy = value(cell, sq, px, py, out, along, fx, fy, sx, sy, roadAt)
                if v ~= nil and Goals.zombieNear(st, now, px, py, Flank.DEAD) then v = nil end
                if v ~= nil then
                    v = v - math.sqrt(HN.dist2(bx, by, px, py)) * Flank.WAY
                    if bestV == nil or v > bestV then
                        local ok = true
                        if what == "window" then
                            local _, b = Places.buildingOf(sq)
                            if b == nil then ok = false else
                                if houses[b] == nil then houses[b] = not Meet.livedIn(rec, b) and not Meet.inUse(rec, st, b, now) and wayIn(sq) end
                                ok = houses[b]
                            end
                        end
                        if ok then best, bestV = { x = px + 0.5, y = py + 0.5, what = what, wx = wx, wy = wy, at = now, tries = 0 }, v end
                    end
                end
            end
        end
    end
    return best, bestV
end

function Flank.step(body, rec, st, g, w, front, d, creeps, now)
    local k, f = Flank.place(w, rec.id)
    local fast = front ~= nil and Party.moving(w, now) and HN.Pace.of(front, Store.get(w)) > 0
    if k == nil or front == nil or f.inside or fast or math.floor(front:getZ()) ~= 0 then
        if st.post ~= nil then st.post, g.px = nil, nil end
        if k == nil then st.postFlip, st.postFails = nil, nil end
        return false
    end
    local t = Party.trails[w]
    if d ~= nil then st.postSaw, st.postGone = now, nil
    else
        if st.postGone == nil and st.postSaw ~= nil and (t == nil or t.movedAt > st.postSaw) then st.postGone = now end
        if st.post == nil or st.postSaw == nil or st.postGone ~= nil and now - st.postGone > Flank.BLIND_MS then st.post = nil return false end
    end
    local x, y, bx, by = front:getX(), front:getY(), body:getX(), body:getY()
    if st.post ~= nil and (st.post.there == nil and HN.dist2(bx, by, x, y) > Flank.BEHIND * Flank.BEHIND) then
        st.post, st.postAt, g.px = nil, now + Flank.AGAIN_MS, nil
        return false
    end
    local p = st.post
    if p ~= nil then
        local dx, dy = p.x - x, p.y - y
        local along, out = dx * f.hx + dy * f.hy, math.abs(-dx * f.hy + dy * f.hx)
        local mate, late = nil, along < Flank.LATE
        for id, q in pairs(f.slot) do if q == 3 - k then mate = HN.RT.walkState(id).post end end
        local go = along < Flank.PASSED or out < Flank.WALL or dx * dx + dy * dy > Flank.LEASH * Flank.LEASH
        if Goals.zombieNear(st, now, p.x, p.y, Flank.DEAD - 1) then
            st.postBad, st.post, st.postOld, p, go = { x = p.x, y = p.y, till = now + Flank.BAD_MS }, nil, nil, nil, false
        end
        if go and (late or mate == nil or mate.there ~= nil or out < Flank.WALL) then st.postOld, st.post, p = p, nil, nil end
    end
    if p == nil then
        if st.postAt ~= nil and now < st.postAt then return false end
        if f.postN == now then return st.postOld ~= nil end
        f.postN = now
        p = HN.tryOnce("flank.find", Flank.find, body, rec, st, f, k, x, y, now)
        if p == nil then st.postAt, st.postOld = now + Flank.AGAIN_MS, nil return false end
        st.post, st.postOld = p, nil
        Flank.count.posts, Flank.count[p.what] = Flank.count.posts + 1, Flank.count[p.what] + 1
        HN.dlog(Store.fullName(rec) .. " takes up a post (" .. p.what .. ", " .. HN.round(math.sqrt(HN.dist2(p.x, p.y, x, y))) .. " tiles off)")
    end
    g.keep, g.ringAt, st.ease = nil, nil, nil
    local off2 = HN.dist2(bx, by, p.x, p.y)
    local sq = p.what == "window" and body:getCurrentSquare() or nil
    if (off2 <= Flank.AT * Flank.AT or p.there ~= nil and off2 <= 9) and (p.what ~= "window" or sq ~= nil and sq:getRoom() ~= nil and st.cross == nil) then
        if p.there == nil then
            p.there, st.postFlip, st.postFails = now, st.postFlip, nil
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            Party.setPace(body, st, g, 0)
        end
        if p.faceAt == nil or now >= p.faceAt then
            p.glance = p.faceAt ~= nil and not p.glance
            p.faceAt = now + (p.glance and Flank.GLANCE_MS or Flank.LOOK_MS)
            local fx, fy = p.wx or f.hx, p.wy or f.hy
            if p.glance then fx, fy = x - bx, y - by
            elseif f.alert and not f.around and f.tx ~= nil then fx, fy = f.tx - bx, f.ty - by end
            body:faceLocationF(bx + fx * 6, by + fy * 6)
        end
        return true
    end
    p.there = nil
    local far = math.sqrt(off2)
    Party.setPace(body, st, g, (creeps or not HN.Pace.runs(rec)) and 0 or far > 5 and 1 or 0)
    Body.setStride(body, st, 1)
    if p.best == nil or far < p.best - 2 then p.best, p.tries = far, 0 end
    if rec.goalX == nil or rec.goalX ~= math.floor(p.x) or rec.goalY ~= math.floor(p.y) then
        if p.goAt ~= nil and now - p.goAt < Flank.TRY_MS then return true end
        p.tries = p.tries + 1
        if p.tries > Flank.TRIES then
            st.postBad, st.post, g.px = { x = p.x, y = p.y, till = now + Flank.BAD_MS }, nil, nil
            st.postFlip, st.postFails = not st.postFlip or nil, (st.postFails or 0) + 1
            if st.postFails >= 2 then st.postAt, st.postFails = now + Flank.NOWAY_MS, nil end
            return false
        end
        p.goAt = now
        g.px = nil
        Goals.go(body, rec, st, g, math.floor(p.x), math.floor(p.y), 0)
    end
    return true
end

function Flank.reset() for k in pairs(Flank.count) do Flank.count[k] = 0 end end

return Flank
