local HN = require "HumanNature/HN_Core"

local Lane = {}
HN.Lane = Lane

Lane.OFF = 12
Lane.NEARBY = 1
Lane.EDGE, Lane.EDGE2 = 2, 0.8
Lane.ARCS = { 8, 6.5, 5.2 }
Lane.PULL_ROOM = 1.4
Lane.OUT = 6
Lane.WIDE, Lane.WIDE_ROOM = { 14, 11 }, 1.9
Lane.ARC_ROOM = 1.4
Lane.BUSH = 8
Lane.WOODS, Lane.DEEP = 9, 0.6
Lane.SLOW = 25
Lane.BESIDE = 30
Lane.GAP_LEAST, Lane.GAP_MOST = 1.7, 3.3
Lane.SQUEEZE = 60
Lane.CUT = {}
Lane.PAD = 45
Lane.MOST = 14000
Lane.BUDGET_MS = 2
Lane.STEP = 80
Lane.GREED = 1.4
Lane.ROAD = "street"
Lane.SNAP_MID = 20
Lane.JOG = 0.8
Lane.SNAP = 12
Lane.count = { plans = 0, none = 0 }

local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min

local function ground(job, x, y)
    local k = x * 100000 + y
    local gr = job.gr
    if gr == nil then gr = {} job.gr = gr end
    local g = gr[k]
    if g == nil then
        local kind, w, n, slow, road = HN.Solid.at(x, y, job.z)
        g = (kind == "post" and 1 or kind ~= nil and 2 or 0) + (w and 4 or 0) + (n and 8 or 0) + (slow and 16 or 0) + (road and 32 or 0)
        if kind == "block" and getCell():getGridSquare(x, y, job.z) == nil then g = g + 64 end
        gr[k] = g
    end
    return g
end
local WEST, NORTH = {}, {}
for g = 0, 127 do
    local r = g - floor(g / 16) * 16
    WEST[g], NORTH[g] = (r - floor(r / 8) * 8) >= 4, r >= 8
end
local function open(job, x, y)
    local g = ground(job, x, y)
    return g >= 32 and g < 64 and g - floor(g / 4) * 4 == 0
end
local function kind(job, x, y)
    local k = x * 100000 + y
    local c = job.cell[k]
    if c ~= nil then return c ~= false and c or nil end
    local out = false
    if job.half ~= nil then
        local g = ground(job, x, y)
        if g - floor(g / 4) * 4 == 0 and not (job.bad ~= nil and job.bad[k]) then
            local sq = getCell():getGridSquare(x, y, job.z)
            local o = sq ~= nil and sq:getVehicleContainer() or nil
            if sq ~= nil and (o == nil or o == job.v or HN.Drive.inWay(x, y, job.z, job.v, job.bad) == nil) then
                out = g >= 32 and 1 or job.off or Lane.OFF
                if g >= 32 then
                    if not (open(job, x + 1, y) and open(job, x - 1, y) and open(job, x, y + 1) and open(job, x, y - 1)) then out = 1 + Lane.EDGE
                    elseif not (open(job, x + 2, y) and open(job, x - 2, y) and open(job, x, y + 2) and open(job, x, y - 2)) then out = 1 + Lane.EDGE2 end
                end
                if g - floor(g / 32) * 32 >= 16 then out = Lane.BUSH end
            end
        end
        job.cell[k] = out
        return out ~= false and out or nil
    end
    local sq = getCell():getGridSquare(x, y, job.z)
    if sq ~= nil and HN.Drive.inWay(x, y, job.z, job.v, job.bad) == nil then
        local f = sq:getFloor()
        local name = f ~= nil and f:getSpriteName() or nil
        local road = name ~= nil and string.find(name, Lane.ROAD, 1, true) ~= nil
        out = road and 1 or job.off or Lane.OFF
        if road then
            if not (open(job, x + 1, y) and open(job, x - 1, y) and open(job, x, y + 1) and open(job, x, y - 1)) then out = 1 + Lane.EDGE
            elseif not (open(job, x + 2, y) and open(job, x - 2, y) and open(job, x, y + 2) and open(job, x, y - 2)) then out = 1 + Lane.EDGE2 end
        end
        local g = ground(job, x, y)
        if g - floor(g / 32) * 32 >= 16 then out = Lane.SLOW end
        local key = name ~= nil and (string.match(name, "^(.-)_%d+$") or name) or "none"
        job.seen[key] = (job.seen[key] or 0) + 1
    end
    job.cell[k] = out
    return out ~= false and out or nil
end
local function wall(job, ax, ay, bx, by)
    if ax ~= bx and ay ~= by then
        return wall(job, ax, ay, bx, ay) or wall(job, bx, ay, bx, by) or wall(job, ax, ay, ax, by) or wall(job, ax, by, bx, by)
    end
    if ax ~= bx then return WEST[ground(job, max(ax, bx), ay)] elseif ay ~= by then return NORTH[ground(job, ax, max(ay, by))] end
    return false
end

local function push(h, f, k)
    local n = #h + 1
    h[n] = { f, k }
    while n > 1 do
        local p = floor(n / 2)
        if h[p][1] <= h[n][1] then break end
        h[p], h[n] = h[n], h[p]
        n = p
    end
end
local function pop(h)
    local top, n = h[1], #h
    h[1] = h[n]
    h[n] = nil
    n = n - 1
    local i = 1
    while true do
        local l, r, s = i * 2, i * 2 + 1, i
        if l <= n and h[l][1] < h[s][1] then s = l end
        if r <= n and h[r][1] < h[s][1] then s = r end
        if s == i then break end
        h[i], h[s] = h[s], h[i]
        i = s
    end
    return top
end

function Lane.snap(v, x, y, z, r, bad)
    x, y = floor(x), floor(y)
    local Solid = HN.Solid
    local function street(tx, ty)
        local kind, _, _, slow, road = Solid.at(tx, ty, z)
        return kind == nil and road and not slow and not (bad ~= nil and bad[tx * 100000 + ty])
    end
    local best, bx, by = nil, nil, nil
    for dx = -r, r do
        for dy = -r, r do
            local tx, ty = x + dx, y + dy
            if street(tx, ty) then
                local e, w, s, n = 0, 0, 0, 0
                while e < 3 and street(tx + e + 1, ty) do e = e + 1 end
                while w < 3 and street(tx - w - 1, ty) do w = w + 1 end
                while s < 3 and street(tx, ty + s + 1) do s = s + 1 end
                while n < 3 and street(tx, ty - n - 1) do n = n + 1 end
                local room = min(e, w) + min(s, n) + max(min(e, w), min(s, n))
                local score = room * 4 - sqrt(dx * dx + dy * dy)
                if best == nil or score > best then best, bx, by = score, tx, ty end
            end
        end
    end
    if best == nil or HN.Drive.inWay(bx, by, z, v, bad) ~= nil then return nil end
    return bx + 0.5, by + 0.5
end

function Lane.nearest(v, x, y, z, r, bad)
    x, y = floor(x), floor(y)
    local Solid = HN.Solid
    local function street(tx, ty)
        local kind, _, _, slow, road = Solid.at(tx, ty, z)
        return kind == nil and road and not slow and not (bad ~= nil and bad[tx * 100000 + ty])
    end
    local best, bx, by = nil, nil, nil
    for dx = -r, r do
        for dy = -r, r do
            local tx, ty = x + dx, y + dy
            if street(tx, ty) then
                local inside = (street(tx + 1, ty) and street(tx - 1, ty)) or (street(tx, ty + 1) and street(tx, ty - 1))
                local d = sqrt(dx * dx + dy * dy) + (inside and 0 or 1.5)
                if (best == nil or d < best) and HN.Drive.inWay(tx, ty, z, v, bad) == nil then best, bx, by = d, tx, ty end
            end
        end
    end
    if best == nil then return nil end
    return bx + 0.5, by + 0.5
end

function Lane.nearStreet(x, y, z, r)
    x, y = floor(x), floor(y)
    local Solid = HN.Solid
    for ring = 0, r do
        local best, bx, by = nil, nil, nil
        for dx = -ring, ring do
            for dy = -ring, ring do
                if abs(dx) == ring or abs(dy) == ring then
                    local kind, _, _, slow, road = Solid.at(x + dx, y + dy, z)
                    if kind == nil and road and not slow then
                        local d = dx * dx + dy * dy
                        if best == nil or d < best then best, bx, by = d, x + dx, y + dy end
                    end
                end
            end
        end
        if best ~= nil then return bx + 0.5, by + 0.5 end
    end
    return nil
end

function Lane.plan(v, x0, y0, x1, y1, z, bad, near, pad, off)
    pad = pad or Lane.PAD
    x0, y0, x1, y1 = floor(x0), floor(y0), floor(x1), floor(y1)
    local job = { gr = {}, off = off, v = v, bad = bad, near = near, z = z or 0, x0 = x0, y0 = y0, x1 = x1, y1 = y1, cell = {}, seen = {}, g = {}, from = {}, open = {}, closed = {}, n = 0,
        minX = min(x0, x1) - pad, maxX = max(x0, x1) + pad, minY = min(y0, y1) - pad, maxY = max(y0, y1) + pad }
    local k = x0 * 100000 + y0
    job.g[k] = 0
    job.cell[k] = 1
    push(job.open, 0, k)
    Lane.count.plans = Lane.count.plans + 1
    return job
end

function Lane.loose(job)
    local j = Lane.plan(job.v, job.x0, job.y0, job.x1, job.y1, job.z, job.bad, job.near, nil, job.off)
    j.minX, j.maxX, j.minY, j.maxY = job.minX, job.maxX, job.minY, job.maxY
    if job.strict > 1 then j.strict = job.strict - 1 end
    j.flow, j.parks, j.greed, j.plane, j.nearby, j.back, j.more = job.flow, job.parks, job.greed, job.plane, job.nearby, job.back, job.more
    j.head, j.ahead, j.road = job.head, job.ahead, job.road
    j.gr, j.ms, j.offLine, j.at = job.gr, job.ms, job.offLine, job.at
    j.half, j.blocks, j.cell = job.half, job.blocks, job.cell
    if j.plane ~= nil then j.fin = {} end
    return j
end

local function roomAt(job, px, py, r)
    local Solid = HN.Solid
    for tx = floor(px - r - 0.5), floor(px + r + 0.5) do
        for ty = floor(py - r - 0.5), floor(py + r + 0.5) do
            local dx, dy = tx + 0.5 - px, ty + 0.5 - py
            if dx * dx + dy * dy < (r + 0.4) * (r + 0.4) then
                if kind(job, tx, ty) == nil then return false end
                if dx * dx + dy * dy < r * r then
                    local _, w, n = Solid.at(tx, ty, job.z)
                    if w or n then return false end
                end
            end
        end
    end
    return true
end

local function straight(job, ax, ay, bx, by, most)
    local d = max(abs(bx - ax), abs(by - ay))
    local px, py = ax, ay
    local wide = abs(bx - ax) >= abs(by - ay)
    for i = 1, d do
        local fx, fy = ax + (bx - ax) * i / d, ay + (by - ay) * i / d
        local x, y = floor(fx + 0.5), floor(fy + 0.5)
        local c = kind(job, x, y)
        if c == nil or (most ~= false and c > most) or wall(job, px, py, x, y) then return false end
        if wide then
            if kind(job, x, floor(fy + 0.05)) == nil or kind(job, x, floor(fy + 0.95)) == nil then return false end
        elseif kind(job, floor(fx + 0.05), y) == nil or kind(job, floor(fx + 0.95), y) == nil then return false end
        if x ~= px and y ~= py and (kind(job, x, py) == nil or kind(job, px, y) == nil) then return false end
        if not roomAt(job, fx + 0.5, fy + 0.5, Lane.PULL_ROOM) then return false end
        px, py = x, y
    end
    return true
end

function Lane.sidestep(job, ax, ay, bx, by, cx, cy)
    local l = sqrt((cx - ax) * (cx - ax) + (cy - ay) * (cy - ay))
    if l < 1 or (bx - ax) * (cx - bx) + (by - ay) * (cy - by) <= 0 then return false end
    if abs(-(bx - ax) * (cy - ay) + (by - ay) * (cx - ax)) / l > Lane.JOG then return false end
    return straight(job, floor(ax), floor(ay), floor(cx), floor(cy), 1 + Lane.EDGE)
end

local function unjog(job, path)
    local i = 2
    while i <= #path / 2 - 1 do
        if Lane.sidestep(job, path[i * 2 - 3], path[i * 2 - 2], path[i * 2 - 1], path[i * 2], path[i * 2 + 1], path[i * 2 + 2]) then
            table.remove(path, i * 2)
            table.remove(path, i * 2 - 1)
            if i > 2 then i = i - 1 end
        else i = i + 1 end
    end
    return path
end

local function gapSide(job, x, y, dx, dy)
    local best = nil
    for step = 1, 2 do
        for o = -1, 1 do
            local tx, ty = x + dx * step + (dy ~= 0 and o or 0), y + dy * step + (dx ~= 0 and o or 0)
            if kind(job, tx, ty) == nil then
                local post = HN.Solid.at(tx, ty, job.z) == "post"
                local mid = (dx ~= 0 and tx or ty) + 0.5
                local edge = mid - (dx + dy) * (post and 0.25 or 0.5)
                if best == nil or (dx + dy) * (edge - best) < 0 then best = edge end
            end
        end
        if best ~= nil then return best end
    end
    return nil
end
local function recentre(job, path)
    for i = 2, #path / 2 - 1 do
        local x, y = floor(path[i * 2 - 1]), floor(path[i * 2])
        local w, e = gapSide(job, x, y, -1, 0), gapSide(job, x, y, 1, 0)
        if w ~= nil and e ~= nil and e - w >= Lane.GAP_LEAST and e - w <= Lane.GAP_MOST then path[i * 2 - 1] = (w + e) / 2 end
        local n, s2 = gapSide(job, x, y, 0, -1), gapSide(job, x, y, 0, 1)
        if n ~= nil and s2 ~= nil and s2 - n >= Lane.GAP_LEAST and s2 - n <= Lane.GAP_MOST then path[i * 2] = (n + s2) / 2 end
    end
    return path
end

local function xy(kk) local x = floor(kk / 100000) return x, kk - x * 100000 end
local function finish(job, k)
    local pts = {}
    while k ~= nil do
        pts[#pts + 1] = k
        k = job.from[k]
    end
    local x, y = xy(pts[#pts])
    job.pull = { pts = pts, i = #pts, x = x, y = y, path = { x + 0.5, y + 0.5 } }
end
local function pull(job, ms, t0)
    local p = job.pull
    local pts = p.pts
    while p.i > 1 do
        if p.j == nil then p.best, p.dear, p.j = p.i - 1, 1, p.i - 1 end
        if p.j >= max(1, p.i - 40) then
            local jx, jy = xy(pts[p.j])
            p.dear = max(p.dear, job.cell[pts[p.j]] or 1)
            if straight(job, p.x, p.y, jx, jy, p.dear) then p.best = p.j end
            p.j = p.j - 1
            if getTimestampMs() - t0 >= ms then return false end
        else
            p.i, p.j = p.best, nil
            p.x, p.y = xy(pts[p.i])
            p.path[#p.path + 1], p.path[#p.path + 2] = p.x + 0.5, p.y + 0.5
        end
    end
    job.pull = nil
    local path = recentre(job, unjog(job, p.path))
    if job.flow ~= nil then
        job.fl = Lane.flowFrom(job, path)
        if job.fl ~= nil then job.path = path return true end
    end
    job.path = Lane.round(job, Lane.cut(job, path))
    return true
end

Lane.F_NEED, Lane.F_LIKE = 0.45, 1.3
Lane.F_STEPS = { { 8, 50 }, { 4.5, 40 }, { 2.6, 30 } }
Lane.F_PUSH, Lane.F_ACROSS, Lane.F_STILL, Lane.F_REST = 0.25, 0.6, 0.03, 0.004
Lane.F_FAR = 2.6
local function things(job, tx, ty)
    job.near3 = job.near3 or {}
    local k = tx * 100000 + ty
    local l = job.near3[k]
    if l ~= nil then return l end
    l = {}
    local n = 0
    local far2 = Lane.F_FAR * Lane.F_FAR
    local function put(x0, y0, x1, y1, r)
        local dx = x0 > tx + 1 and x0 - tx - 1 or x1 < tx and tx - x1 or 0
        local dy = y0 > ty + 1 and y0 - ty - 1 or y1 < ty and ty - y1 or 0
        if dx * dx + dy * dy < far2 then
            l[n + 1], l[n + 2], l[n + 3], l[n + 4], l[n + 5] = x0, y0, x1, y1, r
            n = n + 5
        end
    end
    local function shut(x, y)
        local g = ground(job, x, y)
        if g >= 64 then return 0 end
        local none = kind(job, x, y) == nil
        if not none and g - floor(g / 32) * 32 < 16 then return 0 end
        if none and g - floor(g / 4) * 4 == 1 and not (job.bad ~= nil and job.bad[x * 100000 + y]) then return 2 end
        return 1
    end
    for y = ty - 3, ty + 3 do
        local from = nil
        for x = tx - 3, tx + 4 do
            local what = x <= tx + 3 and shut(x, y) or 0
            if what == 1 and (x ~= tx or y ~= ty) and x > tx - 3 and x < tx + 3 and y > ty - 3 and y < ty + 3 and shut(x - 1, y) == 1 and shut(x + 1, y) == 1 and shut(x, y - 1) == 1 and shut(x, y + 1) == 1 then what = 3 end
            if what == 1 then from = from or x
            elseif from ~= nil then
                put(from, y, x, y + 1, 0)
                from = nil
            end
            if what == 2 then put(x + 0.5, y + 0.5, x + 0.5, y + 0.5, 0.25) end
            if x <= tx + 3 then
                local g = ground(job, x, y)
                if WEST[g] then put(x, y, x, y + 1, 0) end
                if NORTH[g] then put(x, y, x + 1, y, 0) end
            end
        end
    end
    job.near3[k] = l
    return l
end
local function clear(job, x, y)
    local l = things(job, floor(x), floor(y))
    local best, bx, by, b2 = 3, 0, 0, 9
    for i = 1, #l, 5 do
        local x0, y0, x1, y1, r = l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4]
        local dx = x < x0 and x - x0 or x > x1 and x - x1 or 0
        local dy = y < y0 and y - y0 or y > y1 and y - y1 or 0
        local d2 = dx * dx + dy * dy
        if r > 0 or d2 < b2 then
            local d = sqrt(d2)
            if d - r < best then
                best = d - r
                b2 = best > 0 and best * best or 0
                if d > 0.001 then bx, by = dx / d, dy / d else bx, by = 0, 0 end
            end
        end
    end
    return best, bx, by
end
Lane.clear = clear
local function evenly(X, Y, step)
    local len = 0
    for i = 2, #X do len = len + sqrt((X[i] - X[i - 1]) ^ 2 + (Y[i] - Y[i - 1]) ^ 2) end
    local n = max(3, floor(len / step + 0.5))
    local ox, oy, k, done = { X[1] }, { Y[1] }, 1, 0
    for i = 1, n - 1 do
        local want = len * i / n
        while true do
            local l = sqrt((X[k + 1] - X[k]) ^ 2 + (Y[k + 1] - Y[k]) ^ 2)
            if done + l >= want or k + 1 >= #X then
                local t = l > 0 and min(1, (want - done) / l) or 0
                ox[i + 1], oy[i + 1] = X[k] + (X[k + 1] - X[k]) * t, Y[k] + (Y[k + 1] - Y[k]) * t
                break
            end
            done, k = done + l, k + 1
        end
    end
    ox[n + 1], oy[n + 1] = X[#X], Y[#Y]
    return ox, oy, len / n
end
function Lane.flowFrom(job, path)
    local X, Y = {}, {}
    for i = 1, #path, 2 do X[#X + 1], Y[#Y + 1] = path[i], path[i + 1] end
    if job.flow.from ~= nil then
        local x, y, h = job.flow.from()
        if x ~= nil then
            job.flow.x, job.flow.y, job.flow.h0 = x, y, h
            while #X > 2 and (X[1] - x) * math.cos(h) + (Y[1] - y) * math.sin(h) < 3 do table.remove(X, 1) table.remove(Y, 1) end
            table.insert(X, 1, x) table.insert(Y, 1, y)
        end
    end
    X[1], Y[1] = job.flow.x or X[1], job.flow.y or Y[1]
    if job.flow.ex ~= nil and #X > 1 and HN.dist2(X[#X], Y[#Y], job.flow.ex, job.flow.ey) <= 2 then X[#X], Y[#Y] = job.flow.ex, job.flow.ey end
    local t = job.flow.tail
    if job.flow.tailFrom ~= nil then t = job.flow.tailFrom(X[#X], Y[#Y]) end
    for i = 1, t ~= nil and #t or 0, 2 do X[#X + 1], Y[#Y + 1] = t[i], t[i + 1] end
    if #X < 2 then return nil end
    local f = { X = X, Y = Y, level = 0, turn = 0, i = 2 }
    return f
end
Lane.F_LOOK = 1.2
local function along(job, ax, ay, bx, by, stop)
    local n = max(1, math.ceil(sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / Lane.F_LOOK))
    local least = 3
    for k = 1, n - 1 do
        local c = clear(job, ax + (bx - ax) * k / n, ay + (by - ay) * k / n)
        if c < least then
            least = c
            if stop ~= nil and c < stop then return c end
        end
    end
    return least
end
Lane.along = along
local function flow(job, ms, t0)
    local f, q = job.fl, job.flow
    local need, like = (q.half or 1) + Lane.F_NEED, (q.half or 1) + Lane.F_LIKE
    local count = 0
    while true do
        if f.turn <= 0 then
            f.level = f.level + 1
            local s = Lane.F_STEPS[f.level]
            if s == nil then break end
            local X, Y, step = evenly(f.X, f.Y, s[1])
            local across = false
            if Lane.F_STEPS[f.level + 1] ~= nil then
                for i = 1, #X - 1 do
                    if i > 1 and clear(job, X[i], Y[i]) < Lane.F_ACROSS or along(job, X[i], Y[i], X[i + 1], Y[i + 1], Lane.F_ACROSS) < Lane.F_ACROSS then across = true break end
                end
            end
            if across then f.extra = (f.extra or 0) + s[2]
            else
                f.X, f.Y, f.step = X, Y, step
                f.turn, f.i, f.C, f.extra, f.rest = s[2] + (f.extra or 0), 2, {}, nil, {}
            end
        end
        local X, Y, n, i = f.X, f.Y, #f.X, f.i
        if f.turn <= 0 then
        elseif i < n and f.rest[i] then f.i = i + 1
        elseif i >= n then
            f.turn, f.i = f.turn - 1, 2
            if (f.moved or 0) < Lane.F_STILL then f.turn = 0 end
            f.moved = 0
        else
            local a1x, a1y, b1x, b1y = X[i - 1], Y[i - 1], X[i + 1], Y[i + 1]
            local a2x, a2y, b2x, b2y
            if i > 2 then a2x, a2y = X[i - 2], Y[i - 2]
            elseif q.h0 ~= nil then a2x, a2y = X[1] - math.cos(q.h0) * f.step, Y[1] - math.sin(q.h0) * f.step
            else a2x, a2y = 2 * X[1] - X[2], 2 * Y[1] - Y[2] end
            if i < n - 1 then b2x, b2y = X[i + 2], Y[i + 2]
            elseif q.h1 ~= nil then b2x, b2y = X[n] + math.cos(q.h1) * f.step, Y[n] + math.sin(q.h1) * f.step
            else b2x, b2y = 2 * X[n] - X[n - 1], 2 * Y[n] - Y[n - 1] end
            local x, y = X[i], Y[i]
            local stays = true
            local dx, dy = (4 * (a1x + b1x) - a2x - b2x) / 6 - x, (4 * (a1y + b1y) - a2y - b2y) / 6 - y
            local was, wx, wy = f.C[i], nil, nil
            if was == nil then was = clear(job, x, y) end
            local c1, ux, uy = clear(job, x + dx, y + dy)
            if c1 < like then dx, dy = dx + ux * (like - c1) * Lane.F_PUSH, dy + uy * (like - c1) * Lane.F_PUSH end
            local l = sqrt(dx * dx + dy * dy)
            if l > 2 then dx, dy = dx * 2 / l, dy * 2 / l end
            if l > 0.003 then
                local ma, mb = nil, nil
                for _ = 1, 4 do
                    local nx, ny = x + dx, y + dy
                    local c = clear(job, nx, ny)
                    local ok = c >= min(need, was)
                    if ok and c < need + f.step / 2 then
                        if along(job, nx, ny, a1x, a1y, need) < need then
                            if ma == nil then ma = along(job, x, y, a1x, a1y) end
                            ok = ma < need and along(job, nx, ny, a1x, a1y, ma) >= ma
                        end
                        if ok and along(job, nx, ny, b1x, b1y, need) < need then
                            if mb == nil then mb = along(job, x, y, b1x, b1y) end
                            ok = mb < need and along(job, nx, ny, b1x, b1y, mb) >= mb
                        end
                    end
                    if ok then
                        if abs(nx - x) + abs(ny - y) > Lane.F_REST then f.rest[i - 2], f.rest[i - 1], f.rest[i + 1], f.rest[i + 2], stays = nil, nil, nil, nil, false end
                        f.moved = max(f.moved or 0, abs(nx - x), abs(ny - y))
                        X[i], Y[i], was = nx, ny, c
                        break
                    end
                    dx, dy = dx * 0.4, dy * 0.4
                end
            end
            f.C[i], f.i, f.rest[i] = was, i + 1, stays or nil
        end
        count = count + 1
        if count % 6 == 0 and getTimestampMs() - t0 >= ms then return false end
    end
    local X, Y = f.X, f.Y
    local out, tights = {}, {}
    for i = 1, #X do
        out[#out + 1], out[#out + 2] = X[i], Y[i]
        local c = clear(job, X[i], Y[i])
        if c < need - 0.03 and c > need - 0.7 then tights[#tights + 1], tights[#tights + 2] = X[i], Y[i] end
    end
    job.rough, job.path, job.tights, job.flowed = job.path, out, tights, true
    return true
end

function Lane.cut(job, path)
    local n = #path / 2
    if n < 3 then return path end
    local out = { path[1], path[2] }
    for i = 2, n - 1 do
        local ax, ay, bx, by, cx, cy = out[#out - 1], out[#out], path[i * 2 - 1], path[i * 2], path[i * 2 + 1], path[i * 2 + 2]
        local l1, l2 = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), sqrt((cx - bx) ^ 2 + (cy - by) ^ 2)
        local done = false
        if l1 > 0 and l2 > 0 then
            local dot = ((bx - ax) * (cx - bx) + (by - ay) * (cy - by)) / (l1 * l2)
            if dot < 0.75 then
                for _, q in ipairs(Lane.CUT) do
                    if not done and l1 >= q + 0.5 and l2 >= q + 0.5 then
                        local px, py = bx - (bx - ax) / l1 * q, by - (by - ay) / l1 * q
                        local qx, qy = bx + (cx - bx) / l2 * q, by + (cy - by) / l2 * q
                        if straight(job, floor(px), floor(py), floor(qx), floor(qy), false) then
                            out[#out + 1], out[#out + 2] = floor(px) + 0.5, floor(py) + 0.5
                            out[#out + 1], out[#out + 2] = floor(qx) + 0.5, floor(qy) + 0.5
                            done = true
                        end
                    end
                end
            end
        end
        if not done then out[#out + 1], out[#out + 2] = bx, by end
    end
    out[#out + 1], out[#out + 2] = path[n * 2 - 1], path[n * 2]
    return out
end

local function onStreet(job, x, y)
    local _, _, _, _, road = HN.Solid.at(floor(x), floor(y), job.z)
    return road == true
end
local function arc(job, ax, ay, bx, by, cx, cy, most1, most2)
    local l1, l2 = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), sqrt((cx - bx) ^ 2 + (cy - by) ^ 2)
    if l1 < 0.5 or l2 < 0.5 then return nil, true end
    local u1x, u1y, u2x, u2y = (bx - ax) / l1, (by - ay) / l1, (cx - bx) / l2, (cy - by) / l2
    local dot = u1x * u2x + u1y * u2y
    if dot >= 0.9 then return nil, true end
    if dot <= -0.95 then return nil end
    local turn = math.acos(dot)
    local side = (u1x * u2y - u1y * u2x) > 0 and 1 or -1
    local wide = #Lane.WIDE
    for n = 1, wide + #Lane.ARCS do
        local R = Lane.WIDE[n] or Lane.ARCS[n - wide]
        local room = n <= wide and Lane.WIDE_ROOM or Lane.ARC_ROOM
        local t = R * math.tan(turn / 2)
        if t <= (most1 or l1 - 0.2) and t <= (most2 or l2 - 0.2) then
            local p1x, p1y = bx - u1x * t, by - u1y * t
            local ox, oy = p1x - u1y * side * R, p1y + u1x * side * R
            local steps = math.max(2, math.ceil(turn * R / 1.2))
            local pts, ok = {}, true
            local a0 = math.atan2(p1y - oy, p1x - ox)
            for k = 0, steps do
                local a = a0 + side * turn * k / steps
                local px, py = ox + math.cos(a) * R, oy + math.sin(a) * R
                if not roomAt(job, px, py, room) or n <= wide and not onStreet(job, px, py) then ok = false break end
                pts[#pts + 1], pts[#pts + 2] = px, py
            end
            if ok then return pts, t end
        end
    end
    return nil
end

function Lane.round(job, path)
    local n = #path / 2
    if n < 3 then return path end
    for i = 2, n - 1 do
        local ax, ay, bx, by, cx, cy = path[i * 2 - 3], path[i * 2 - 2], path[i * 2 - 1], path[i * 2], path[i * 2 + 1], path[i * 2 + 2]
        local l1, l2 = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), sqrt((cx - bx) ^ 2 + (cy - by) ^ 2)
        local pts, gentle = arc(job, ax, ay, bx, by, cx, cy, i == 2 and l1 - 0.2 or l1 / 2, i == n - 1 and l2 - 0.2 or l2 / 2)
        if pts == nil and not gentle and l1 > 3 and l2 > 3 then
            local ox, oy = (bx - ax) / l1 - (cx - bx) / l2, (by - ay) / l1 - (cy - by) / l2
            local ol = sqrt(ox * ox + oy * oy)
            if ol > 0.01 then
                ox, oy = ox / ol, oy / ol
                for k = 1, Lane.OUT do
                    local nx, ny = bx + ox * k, by + oy * k
                    local m1, m2 = sqrt((nx - ax) ^ 2 + (ny - ay) ^ 2), sqrt((cx - nx) ^ 2 + (cy - ny) ^ 2)
                    if roomAt(job, nx, ny, Lane.PULL_ROOM) and straight(job, floor(ax), floor(ay), floor(nx), floor(ny), false) and straight(job, floor(nx), floor(ny), floor(cx), floor(cy), false)
                        and arc(job, ax, ay, nx, ny, cx, cy, i == 2 and m1 - 0.2 or m1 / 2, i == n - 1 and m2 - 0.2 or m2 / 2) ~= nil then
                        path[i * 2 - 1], path[i * 2] = nx, ny
                        break
                    end
                end
            end
        end
    end
    local out = { path[1], path[2] }
    local used = 0
    for i = 2, n - 1 do
        local ax, ay, bx, by, cx, cy = path[i * 2 - 3], path[i * 2 - 2], path[i * 2 - 1], path[i * 2], path[i * 2 + 1], path[i * 2 + 2]
        local l1, l2 = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), sqrt((cx - bx) ^ 2 + (cy - by) ^ 2)
        local pts, t = arc(job, ax, ay, bx, by, cx, cy, l1 - used - 0.2, i == n - 1 and l2 - 0.2 or l2 / 2)
        if pts ~= nil then
            for k = 1, #pts do out[#out + 1] = pts[k] end
            used = t
        else
            out[#out + 1], out[#out + 2] = bx, by
            used = 0
        end
    end
    out[#out + 1], out[#out + 2] = path[n * 2 - 1], path[n * 2]
    return out
end

function Lane.tight(job, x, y, nx, ny, wall)
        local beside = kind(job, nx + 1, ny) == nil or kind(job, nx - 1, ny) == nil or kind(job, nx, ny + 1) == nil or kind(job, nx, ny - 1) == nil
            or wall(job, nx, ny, nx + 1, ny) or wall(job, nx, ny, nx - 1, ny) or wall(job, nx, ny, nx, ny + 1) or wall(job, nx, ny, nx, ny - 1)
        local nearby = not beside and (kind(job, nx + 2, ny) == nil or kind(job, nx - 2, ny) == nil or kind(job, nx, ny + 2) == nil or kind(job, nx, ny - 2) == nil
            or kind(job, nx + 1, ny + 1) == nil or kind(job, nx - 1, ny + 1) == nil or kind(job, nx + 1, ny - 1) == nil or kind(job, nx - 1, ny - 1) == nil)
        local edge = 0
        if beside then
            local e, w, so, no = kind(job, nx + 1, ny) == nil, kind(job, nx - 1, ny) == nil, kind(job, nx, ny + 1) == nil, kind(job, nx, ny - 1) == nil
            local function shut(ax, ay, bx, by, cx, cy) return kind(job, ax, ay) == nil or kind(job, bx, by) == nil or kind(job, cx, cy) == nil end
            if (e and (shut(nx - 1, ny - 1, nx - 1, ny, nx - 1, ny + 1) or shut(nx - 2, ny - 1, nx - 2, ny, nx - 2, ny + 1)))
                or (w and (shut(nx + 1, ny - 1, nx + 1, ny, nx + 1, ny + 1) or shut(nx + 2, ny - 1, nx + 2, ny, nx + 2, ny + 1)))
                or (so and (shut(nx - 1, ny - 1, nx, ny - 1, nx + 1, ny - 1) or shut(nx - 1, ny - 2, nx, ny - 2, nx + 1, ny - 2)))
                or (no and (shut(nx - 1, ny + 1, nx, ny + 1, nx + 1, ny + 1) or shut(nx - 1, ny + 2, nx, ny + 2, nx + 1, ny + 2))) then edge = Lane.SQUEEZE end
        end
        if job.strict and (edge > 0 or beside and job.strict > 1) and max(abs(nx - job.x0), abs(ny - job.y0)) > 4 then edge = 100000 end

    return edge + (beside and Lane.BESIDE or nearby and Lane.NEARBY or 0)
end

Lane.BEHIND = 2
Lane.ROOMS = { [0] = -0.12, 0.08, 0.28, 0.5 }
Lane.ROOM_LIKE, Lane.ROOM_COST = 1.7, 3
local function room(job, x, y)
    local bx, by = floor(x / 8), floor(y / 8)
    local b = job.blocks[bx * 100000 + by]
    if b == nil then
        b = {}
        job.blocks[bx * 100000 + by] = b
        local x0, y0 = bx * 8, by * 8
        local function mark(ax, ay, cx, cy, r)
            for tx = max(x0, floor(ax - 1.9)), min(x0 + 7, floor(cx + 1.9)) do
                for ty = max(y0, floor(ay - 1.9)), min(y0 + 7, floor(cy + 1.9)) do
                    local px, py = tx + 0.5, ty + 0.5
                    local dx, dy = px - max(ax, min(cx, px)), py - max(ay, min(cy, py))
                    local d = sqrt(dx * dx + dy * dy) - r
                    local k = tx * 8 + ty
                    if b[k] == nil or d < b[k] then b[k] = d end
                end
            end
        end
        for tx = x0 - 2, x0 + 9 do
            for ty = y0 - 2, y0 + 9 do
                local g = ground(job, tx, ty)
                if WEST[g] then mark(tx, ty, tx, ty + 1, 0) end
                if NORTH[g] then mark(tx, ty, tx + 1, ty, 0) end
                if g < 64 and kind(job, tx, ty) == nil then
                    if g - floor(g / 4) * 4 == 1 and not (job.bad ~= nil and job.bad[tx * 100000 + ty]) then mark(tx + 0.5, ty + 0.5, tx + 0.5, ty + 0.5, 0.25)
                    else mark(tx, ty, tx + 1, ty + 1, 0) end
                end
            end
        end
    end
    return b[x * 8 + y]
end

function Lane.far(job, x, y)
    local r = room(job, x, y)
    return r == nil or r > 0.8
end

Lane.OFF_LINE = 0.3
local function ahead(job, x, y) local q = job.plane return (x + 0.5 - q[1]) * q[3] + (y + 0.5 - q[2]) * q[4] end
local function past(job, x, y)
    local q = job.plane
    return ahead(job, x, y) >= 0 and abs(-(x + 0.5 - q[1]) * q[4] + (y + 0.5 - q[2]) * q[3]) <= q[5]
end
local function later(job, k, x, y)
    local q = job.plane
    local f = job.g[k] + abs(-(x + 0.5 - q[1]) * q[4] + (y + 0.5 - q[2]) * q[3]) * (job.offLine or Lane.OFF_LINE)
    job.fin[k] = f
    push(job.open, f, k)
    return false
end

function Lane.work(job, n, ms)
    if job.done then return true end
    local t0 = getTimestampMs()
    local was = HN.Solid.t
    HN.Solid.t = t0
    local r = Lane.bit(job, n, ms, t0)
    HN.Solid.t = was
    job.ms = (job.ms or 0) + getTimestampMs() - t0
    return r
end
function Lane.bit(job, n, ms, t0)
    local goal = job.x1 * 100000 + job.y1
    if job.pull ~= nil then
        if not pull(job, ms or Lane.BUDGET_MS, t0) then return false end
        if job.fl == nil then job.done = true return true end
        if getTimestampMs() - t0 >= (ms or Lane.BUDGET_MS) then return false end
    end
    if job.fl ~= nil then
        job.done = HN.tryOnce("lane.flow", flow, job, ms or Lane.BUDGET_MS, t0) ~= false
        return job.done
    end
    for i = 1, n or Lane.STEP do
        if i % 3 == 0 and getTimestampMs() - t0 >= (ms or Lane.BUDGET_MS) then return false end
        if #job.open == 0 or job.n >= Lane.MOST then
            job.done = true
            Lane.count.none = Lane.count.none + 1
            return true
        end
        local top = pop(job.open)
        local k = top[2]
        if job.plane ~= nil and job.fin[k] and job.fin[k] == top[1] then job.closed[k] = nil end
        if not job.closed[k] then
            job.closed[k] = true
            job.n = job.n + 1
            local x = floor(k / 100000)
            local y = k - x * 100000
            if k == goal or (abs(x - job.x1) <= 1 and abs(y - job.y1) <= 1 and kind(job, job.x1, job.y1) == nil)
                or job.plane ~= nil and past(job, x, y) and (job.fin[k] or later(job, k, x, y))
                or (job.near ~= nil and abs(x - job.x1) <= job.near and abs(y - job.y1) <= job.near and job.cell[k] ~= nil and job.cell[k] ~= false and job.cell[k] <= 1 + Lane.EDGE2) then
                finish(job, k)
                return Lane.bit(job, n, ms, t0)
            end
            local g = job.g[k]
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local nx, ny = x + dx, y + dy
                    if (dx ~= 0 or dy ~= 0) and nx >= job.minX and nx <= job.maxX and ny >= job.minY and ny <= job.maxY then
                        local nk = nx * 100000 + ny
                        local c = not job.closed[nk] and kind(job, nx, ny) or nil
                        if c ~= nil and (dx == 0 or dy == 0 or (kind(job, nx, y) ~= nil and kind(job, x, ny) ~= nil)) and (job.half ~= nil and Lane.far(job, nx, ny) or not wall(job, x, y, nx, ny)) then
                            local more = 0
                            if job.ahead ~= nil then
                                local ox, oy = nx - job.x0, ny - job.y0
                                if ox * job.ahead[1] + oy * job.ahead[2] < -Lane.BEHIND and ox * ox + oy * oy < 400 then c = c + 100000 end
                            end
                            if job.half ~= nil then
                                local r = room(job, nx, ny)
                                if r ~= nil then
                                    if r < job.half + (Lane.ROOMS[job.strict or 0]) and max(abs(nx - job.x0), abs(ny - job.y0)) > 3 then more = 100000
                                    elseif r < Lane.ROOM_LIKE then more = (Lane.ROOM_LIKE - r) * (job.nearby or Lane.ROOM_COST) end
                                end
                            else more = Lane.tight(job, x, y, nx, ny, wall) end
                            if job.road ~= nil then
                                local q = job.road
                                local far = abs(-(nx + 0.5 - q[1]) * q[4] + (ny + 0.5 - q[2]) * q[3]) - Lane.WOODS
                                if far > 0 then more = more + far * Lane.DEEP end
                            end
                            local ng = g + (c + more) * ((dx ~= 0 and dy ~= 0) and 1.41 or 1)
                            if c + more < 100000 and (job.g[nk] == nil or ng < job.g[nk]) then
                                job.g[nk] = ng
                                job.from[nk] = k
                                local hx, hy = abs(nx - job.x1), abs(ny - job.y1)
                                if job.plane ~= nil then push(job.open, ng + max(0, -ahead(job, nx, ny)) * (job.greed or Lane.GREED), nk)
                                else push(job.open, ng + (max(hx, hy) + 0.41 * min(hx, hy)) * (job.greed or Lane.GREED), nk) end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

function Lane.seen(job)
    local l = {}
    for k, n in pairs(job.seen) do l[#l + 1] = { k, n } end
    table.sort(l, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, min(#l, 5) do out[i] = l[i][1] .. " " .. l[i][2] end
    return table.concat(out, ", ")
end

return Lane
