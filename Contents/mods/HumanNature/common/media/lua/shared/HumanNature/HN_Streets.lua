local HN = require "HumanNature/HN_Core"

local St = {}
HN.Streets = St

St.ON = true
St.SQ = 64
St.JOIN = 5
St.GAP = 30
St.FAR = 260
St.WIDE, St.NARROW = 0.8, 1.3
St.LANE = 0.2
St.ARCS = { 90, 60, 42, 30, 22, 16, 13, 10.5, 8.5, 7, 5.6 }
St.SHORT = 10
St.STEP = 400

local floor, sqrt, min, max, abs = math.floor, math.sqrt, math.min, math.max, math.abs

local X, Y, adj = {}, {}, {}
local seg, cells = {}, {}
local raw = {}

function St.reset() X, Y, adj, seg, cells, raw = {}, {}, {}, {}, {}, {} St.points = 0 end
St.reset()
function St.add(width, pts)
    if #pts >= 4 then raw[#raw + 1] = { max(3, width or 8), pts } end
end

local function point(x, y)
    local n = #X + 1
    X[n], Y[n], adj[n] = x, y, {}
    return n
end
local function join(a, b, w)
    if a == b then return end
    local l = sqrt((X[a] - X[b]) ^ 2 + (Y[a] - Y[b]) ^ 2)
    local p, q = adj[a], adj[b]
    p[#p + 1], p[#p + 2], p[#p + 3] = b, l, w
    q[#q + 1], q[#q + 2], q[#q + 3] = a, l, w
end
local function each(x0, y0, x1, y1, fn)
    local SQ = St.SQ
    for cx = floor(min(x0, x1) / SQ), floor(max(x0, x1) / SQ) do
        for cy = floor(min(y0, y1) / SQ), floor(max(y0, y1) / SQ) do fn(cx * 100000 + cy) end
    end
end
local function on(s, x, y)
    local dx, dy = s[3] - s[1], s[4] - s[2]
    local l = dx * dx + dy * dy
    local t = l > 0 and max(0, min(1, ((x - s[1]) * dx + (y - s[2]) * dy) / l)) or 0
    return t, (x - s[1] - dx * t) ^ 2 + (y - s[2] - dy * t) ^ 2
end

function St.build()
    X, Y, adj, seg, cells = {}, {}, {}, {}, {}
    local ends = {}
    for i = 1, #raw do
        local w, p = raw[i][1], raw[i][2]
        local last = point(p[1], p[2])
        ends[#ends + 1] = { last, i }
        for k = 3, #p, 2 do
            local n = point(p[k], p[k + 1])
            local s = { X[last], Y[last], X[n], Y[n], w, i, on = { { 0, last }, { 1, n } } }
            seg[#seg + 1] = s
            local id = #seg
            each(s[1], s[2], s[3], s[4], function(c) cells[c] = cells[c] or {} cells[c][#cells[c] + 1] = id end)
            last = n
        end
        ends[#ends + 1] = { last, i }
    end
    local done = {}
    for _, l in pairs(cells) do
        for a = 1, #l do
            for b = a + 1, #l do
                local s, q = seg[l[a]], seg[l[b]]
                if s[6] ~= q[6] then
                    local k = min(l[a], l[b]) * 1000000 + max(l[a], l[b])
                    if not done[k] then
                        done[k] = true
                        local rx, ry, ux, uy = s[3] - s[1], s[4] - s[2], q[3] - q[1], q[4] - q[2]
                        local d = rx * uy - ry * ux
                        if abs(d) > 1e-6 then
                            local t = ((q[1] - s[1]) * uy - (q[2] - s[2]) * ux) / d
                            local u = ((q[1] - s[1]) * ry - (q[2] - s[2]) * rx) / d
                            if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
                                local n = point(s[1] + rx * t, s[2] + ry * t)
                                s.on[#s.on + 1], q.on[#q.on + 1] = { t, n }, { u, n }
                            end
                        end
                    end
                end
            end
        end
    end
    for i = 1, #ends do
        local n, street = ends[i][1], ends[i][2]
        local x, y = X[n], Y[n]
        local r = 16
        local best, bt, bd = {}, {}, {}
        each(x - r, y - r, x + r, y + r, function(c)
            local l = cells[c]
            for k = 1, l ~= nil and #l or 0 do
                local s = seg[l[k]]
                if s[6] ~= street then
                    local t, d = on(s, x, y)
                    local reach = s[5] / 2 + St.JOIN
                    if d <= reach * reach and (bd[s[6]] == nil or d < bd[s[6]]) then best[s[6]], bt[s[6]], bd[s[6]] = s, t, d end
                end
            end
        end)
        for k, s in pairs(best) do
            local m = point(s[1] + (s[3] - s[1]) * bt[k], s[2] + (s[4] - s[2]) * bt[k])
            s.on[#s.on + 1] = { bt[k], m }
            join(n, m, min(8, s[5]))
        end
    end
    for i = 1, #seg do
        local s = seg[i]
        table.sort(s.on, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
        for k = 2, #s.on do join(s.on[k - 1][2], s.on[k][2], s[5]) end
    end
    raw = {}
    St.bridge(ends)
    St.points = #X
    return #X, #seg
end

function St.bridge(ends)
    local part, parts = {}, 0
    for i = 1, #X do
        if part[i] == nil then
            parts = parts + 1
            local todo = { i }
            part[i] = parts
            while #todo > 0 do
                local a = todo[#todo]
                todo[#todo] = nil
                for k = 1, #adj[a], 3 do
                    local b = adj[a][k]
                    if part[b] == nil then part[b] = parts todo[#todo + 1] = b end
                end
            end
        end
    end
    local up = {}
    for i = 1, parts do up[i] = i end
    local function top(i) while up[i] ~= i do i = up[i] end return i end
    local found = {}
    for i = 1, #ends do
        local n = ends[i][1]
        local x, y, r = X[n], Y[n], St.GAP + 10
        each(x - r, y - r, x + r, y + r, function(c)
            local l = cells[c]
            for k = 1, l ~= nil and #l or 0 do
                local s = seg[l[k]]
                if part[s.on[1][2]] ~= part[n] then
                    local t, d = on(s, x, y)
                    d = sqrt(d) - s[5] / 2
                    if d <= St.GAP then found[#found + 1] = { d, n, s, t, #found } end
                end
            end
        end)
    end
    table.sort(found, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[5] < b[5] end)
    St.bridges = 0
    for i = 1, #found do
        local n, s, t = found[i][2], found[i][3], found[i][4]
        local a, b = top(part[n]), top(part[s.on[1][2]])
        if a ~= b then
            up[a] = b
            St.bridges = St.bridges + 1
            local m = point(s[1] + (s[3] - s[1]) * t, s[2] + (s[4] - s[2]) * t)
            local before, after = nil, nil
            for k = 1, #s.on do if s.on[k][1] <= t then before = k elseif after == nil then after = k end end
            if before ~= nil then join(s.on[before][2], m, s[5]) end
            if after ~= nil then join(m, s.on[after][2], s[5]) end
            table.insert(s.on, after or #s.on + 1, { t, m })
            join(n, m, 4)
        end
    end
end

function St.near(x, y, r)
    r = r or St.FAR
    local best, bt, bd = nil, nil, r * r
    for _, look in ipairs({ min(r, 40), r }) do
        each(x - look, y - look, x + look, y + look, function(c)
            local l = cells[c]
            for k = 1, l ~= nil and #l or 0 do
                local t, d = on(seg[l[k]], x, y)
                if d < bd then best, bt, bd = seg[l[k]], t, d end
            end
        end)
        if best ~= nil and bd <= look * look then break end
    end
    if best == nil then return nil end
    return best[1] + (best[3] - best[1]) * bt, best[2] + (best[4] - best[2]) * bt, sqrt(bd), best, bt
end

local function cost(l, w) return l * (w >= 12 and St.WIDE or w <= 6 and St.NARROW or 1) end
local function push(h, f, n)
    local i = #h + 1
    h[i] = { f, n }
    while i > 1 do
        local p = floor(i / 2)
        if h[p][1] <= h[i][1] then break end
        h[p], h[i] = h[i], h[p]
        i = p
    end
end
local function pop(h)
    local top, last = h[1], h[#h]
    h[#h] = nil
    if #h > 0 then
        h[1] = last
        local i = 1
        while true do
            local l, m = i * 2, i
            if h[l] ~= nil and h[l][1] < h[m][1] then m = l end
            if h[l + 1] ~= nil and h[l + 1][1] < h[m][1] then m = l + 1 end
            if m == i then break end
            h[m], h[i] = h[i], h[m]
            i = m
        end
    end
    return top[2]
end
local function beside(s, t)
    local l = sqrt((s[3] - s[1]) ^ 2 + (s[4] - s[2]) ^ 2)
    local a, b = nil, nil
    for k = 1, #s.on do
        local o = s.on[k]
        if o[1] <= t then a = o elseif b == nil then b = o end
    end
    local out = {}
    if a ~= nil then out[1] = { a[2], (t - a[1]) * l } end
    if b ~= nil then out[#out + 1] = { b[2], (b[1] - t) * l } end
    return out
end

function St.plan(ax, ay, bx, by)
    local j = { ax = ax, ay = ay, bx = bx, by = by, n = 0 }
    if not St.ON or #X == 0 then j.done = true return j end
    local sx, sy, sd, s, st = St.near(ax, ay)
    local ex, ey, ed, e, et = St.near(bx, by)
    if sx == nil or ex == nil then j.done = true return j end
    j.sx, j.sy, j.sd, j.ex, j.ey, j.sw, j.ew = sx, sy, sd, ex, ey, s[5], e[5]
    j.g, j.from, j.shut, j.open, j.goal = {}, {}, {}, {}, {}
    local function first(n, l)
        local g = cost(l, s[5])
        if j.g[n] == nil or g < j.g[n] then
            j.g[n], j.from[n] = g, 0
            push(j.open, g + sqrt((X[n] - ex) ^ 2 + (Y[n] - ey) ^ 2) * St.WIDE, n)
        end
    end
    for _, q in ipairs(beside(s, st)) do first(q[1], q[2]) end
    for _, q in ipairs(beside(e, et)) do j.goal[q[1]] = cost(q[2], e[5]) end
    if s == e then
        local same = true
        for k = 1, #s.on do local t = s.on[k][1] if t > min(st, et) and t < max(st, et) then same = false end end
        if same then j.direct, j.best = true, cost(sqrt((ex - sx) ^ 2 + (ey - sy) ^ 2), s[5]) end
    end
    return j
end

local shape
function St.work(j, n)
    if j.done then return true end
    for _ = 1, n or St.STEP do
        if #j.open == 0 then break end
        local top = j.open[1][1]
        if j.best ~= nil and top >= j.best then break end
        local a = pop(j.open)
        if not j.shut[a] then
            j.shut[a] = true
            j.n = j.n + 1
            if j.goal[a] ~= nil and (j.best == nil or j.g[a] + j.goal[a] < j.best) then j.best, j.last, j.direct = j.g[a] + j.goal[a], a, nil end
            local l = adj[a]
            for k = 1, #l, 3 do
                local b = l[k]
                if not j.shut[b] then
                    local g = j.g[a] + cost(l[k + 1], l[k + 2])
                    if j.g[b] == nil or g < j.g[b] then
                        j.g[b], j.from[b] = g, a
                        push(j.open, g + sqrt((X[b] - j.ex) ^ 2 + (Y[b] - j.ey) ^ 2) * St.WIDE, b)
                    end
                end
            end
        end
    end
    if #j.open > 0 and not (j.best ~= nil and j.open[1][1] >= j.best) then return false end
    j.done = true
    if j.best == nil then return true end
    local mid = { { j.ex, j.ey, j.ew } }
    local a, b = j.last, nil
    if j.direct then a = 0 end
    while a ~= nil and a ~= 0 do
        local w = j.ew
        if b ~= nil then for k = 1, #adj[a], 3 do if adj[a][k] == b then w = adj[a][k + 2] end end end
        table.insert(mid, 1, { X[a], Y[a], w })
        b, a = a, j.from[a]
    end
    table.insert(mid, 1, { j.sx, j.sy, j.sw })
    HN.tryOnce("streets.shape", shape, j, mid)
    return true
end

shape = function(j, mid)
    local p = {}
    for i = 1, #mid do
        local q = p[#p]
        if q == nil or (mid[i][1] - q[1]) ^ 2 + (mid[i][2] - q[2]) ^ 2 > 0.25 then p[#p + 1] = mid[i] else q[3] = mid[i][3] end
    end
    local i = 2
    while i < #p do
        local a, b, c = p[i - 1], p[i], p[i + 1]
        local ux, uy, wx, wy = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
        local lu, lw = sqrt(ux * ux + uy * uy), sqrt(wx * wx + wy * wy)
        if (ux * wx + uy * wy) / (lu * lw) > 0.99995 and a[3] == b[3] then table.remove(p, i) else i = i + 1 end
    end
    i = 2
    while i <= #p - 2 do
        local a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        local gone = false
        if (c[1] - b[1]) ^ 2 + (c[2] - b[2]) ^ 2 < St.SHORT * St.SHORT then
            local rx, ry, ux, uy = b[1] - a[1], b[2] - a[2], d[1] - c[1], d[2] - c[2]
            local x = rx * uy - ry * ux
            local mx, my = (b[1] + c[1]) / 2, (b[2] + c[2]) / 2
            if abs(x) > 0.2 * sqrt((rx * rx + ry * ry) * (ux * ux + uy * uy)) then
                local t = ((c[1] - a[1]) * uy - (c[2] - a[2]) * ux) / x
                local px, py = a[1] + rx * t, a[2] + ry * t
                local fx, fy, gx, gy = px - a[1], py - a[2], d[1] - px, d[2] - py
                if (px - mx) ^ 2 + (py - my) ^ 2 < (St.SHORT * 1.6) ^ 2 and fx * rx + fy * ry > 0 and gx * ux + gy * uy > 0
                    and fx * gx + fy * gy > -0.4 * sqrt((fx * fx + fy * fy) * (gx * gx + gy * gy)) then mx, my = px, py end
            end
            p[i] = { mx, my, c[3] }
            table.remove(p, i + 1)
            gone = true
        end
        if not gone then i = i + 1 end
    end
    if #p > 2 and (p[2][1] - p[1][1]) ^ 2 + (p[2][2] - p[1][2]) ^ 2 < 9 then table.remove(p, 1) end
    if #p < 2 then return end
    local dir, off = {}, {}
    for k = 1, #p - 1 do
        local dx, dy = p[k + 1][1] - p[k][1], p[k + 1][2] - p[k][2]
        local l = sqrt(dx * dx + dy * dy)
        dir[k], off[k] = { dx / l, dy / l, l }, p[k][3] * St.LANE
    end
    local q = { { p[1][1] - dir[1][2] * off[1], p[1][2] + dir[1][1] * off[1] } }
    for k = 2, #p - 1 do
        local a, b = dir[k - 1], dir[k]
        local cross, dot = a[1] * b[2] - a[2] * b[1], a[1] * b[1] + a[2] * b[2]
        local x, y = p[k][1], p[k][2]
        if abs(cross) < 0.05 or dot < -0.9 then
            local o = (off[k - 1] + off[k]) / 2
            q[k] = { x - (a[2] + b[2]) / 2 * o, y + (a[1] + b[1]) / 2 * o }
        else
            local x1, y1, x2, y2 = x - a[2] * off[k - 1], y + a[1] * off[k - 1], x - b[2] * off[k], y + b[1] * off[k]
            local t = ((x2 - x1) * b[2] - (y2 - y1) * b[1]) / cross
            q[k] = { x1 + a[1] * t, y1 + a[2] * t }
        end
        q[k][3], q[k][4] = p[k - 1][3], p[k][3]
    end
    local n = #p
    q[n] = { p[n][1] - dir[n - 1][2] * off[n - 1], p[n][2] + dir[n - 1][1] * off[n - 1] }
    local out, len = { q[1][1], q[1][2] }, 0
    local used = 0
    local function nextNeeds(k, l)
        if k + 1 > n - 1 then return l * 0.05 end
        local a, b, c = q[k], q[k + 1], q[k + 2]
        local x1, y1, x2, y2 = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
        local m = sqrt((x1 * x1 + y1 * y1) * (x2 * x2 + y2 * y2))
        if m < 0.01 then return l * 0.5 end
        return min(l * 0.5, St.ARCS[#St.ARCS] * math.tan(math.acos(max(-1, min(1, (x1 * x2 + y1 * y2) / m))) / 2))
    end
    for k = 2, n - 1 do
        local ax, ay, bx, by, cx, cy = q[k - 1][1], q[k - 1][2], q[k][1], q[k][2], q[k + 1][1], q[k + 1][2]
        local l1, l2 = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2), sqrt((cx - bx) ^ 2 + (cy - by) ^ 2)
        local took = 0
        if l1 > 0.5 and l2 > 0.5 then
            local ux, uy, wx, wy = (bx - ax) / l1, (by - ay) / l1, (cx - bx) / l2, (cy - by) / l2
            local dot, cross = ux * wx + uy * wy, ux * wy - uy * wx
            local turn = math.acos(max(-1, min(1, dot)))
            if turn > 0.12 and turn < 2.8 then
                local side = cross > 0 and 1 or -1
                local w = min(q[k][3], q[k][4])
                local room = (side > 0 and w * (0.5 - St.LANE) or w * (0.5 + St.LANE)) * 1.3
                local after = nextNeeds(k, l2)
                for _, R in ipairs(St.ARCS) do
                    local t = R * math.tan(turn / 2)
                    local cut = R * (1 / math.cos(turn / 2) - 1)
                    if t <= l1 - used - 0.3 and t <= l2 - after and (cut <= room or R == St.ARCS[#St.ARCS]) then
                        local sx, sy = bx - ux * t, by - uy * t
                        local ox, oy = sx - uy * side * R, sy + ux * side * R
                        local a0, steps = math.atan2(sy - oy, sx - ox), max(2, math.ceil(turn * R / 2))
                        for m = 0, steps do
                            local a = a0 + side * turn * m / steps
                            out[#out + 1], out[#out + 2] = ox + math.cos(a) * R, oy + math.sin(a) * R
                        end
                        took = t
                        break
                    end
                end
            end
        end
        if took == 0 then out[#out + 1], out[#out + 2] = bx, by end
        used = took
    end
    out[#out + 1], out[#out + 2] = q[n][1], q[n][2]
    for k = 3, #out, 2 do len = len + sqrt((out[k] - out[k - 2]) ^ 2 + (out[k + 1] - out[k - 1]) ^ 2) end
    j.path, j.len, j.road, j.mid = out, len, 1, p
end

St.ONTO = 9
function St.from(j, x, y)
    local p = j.path
    local off = j.sd > j.sw / 2 + 1
    local out, i, left = { x, y }, 1, off and 0 or St.ONTO
    while i < #p / 2 do
        local l = sqrt((p[i * 2 + 1] - p[i * 2 - 1]) ^ 2 + (p[i * 2 + 2] - p[i * 2]) ^ 2)
        if l > left then
            local k = l > 0 and left / l or 0
            out[3], out[4] = p[i * 2 - 1] + (p[i * 2 + 1] - p[i * 2 - 1]) * k, p[i * 2] + (p[i * 2 + 2] - p[i * 2]) * k
            break
        end
        left, i = left - l, i + 1
    end
    for k = i + 1, #p / 2 do out[#out + 1], out[#out + 2] = p[k * 2 - 1], p[k * 2] end
    return out, off
end

return St
