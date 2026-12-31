local HN = require "HumanNature/HN_Core"

local Roads = {}
HN.Roads = Roads

Roads.SQ = 16
Roads.CELL = 256
Roads.COST = { road = 1, town = 3, open = 6, water = 20 }
Roads.PAD = 32
Roads.GREED = 1.5
Roads.MOST = 12000
Roads.STEP = 300
Roads.LOADS = 2
Roads.EVERY = 4
Roads.KINDS = { Nav = "road", TownZone = "town", TrailerPark = "town", WaterFlow = "water", WaterZone = "water" }
Roads.POP = { 4, 3, 2, 1, 0.35, 0 }
Roads.FULL = 32
Roads.TOP = 2
Roads.count = { cells = 0, routes = 0, straight = 0 }

local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt
local SQ, CELL, PER = Roads.SQ, Roads.CELL, Roads.CELL / Roads.SQ
local cells = {}

local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end

local function markRect(c, x0, y0, x, y, w, h, kind)
    local ax, ay = max(x, x0), max(y, y0)
    local bx, by = min(x + w - 1, x0 + CELL - 1), min(y + h - 1, y0 + CELL - 1)
    if ax > bx or ay > by then return end
    for sy = floor((ay - y0) / SQ), floor((by - y0) / SQ) do
        for sx = floor((ax - x0) / SQ), floor((bx - x0) / SQ) do
            local i = sy * PER + sx
            c[kind][i], c.has[kind] = true, true
            if kind == "road" and c.px[i] == nil then
                local qx, qy = x0 + sx * SQ, y0 + sy * SQ
                c.px[i] = floor((max(ax, qx) + min(bx, qx + SQ - 1)) / 2)
                c.py[i] = floor((max(ay, qy) + min(by, qy + SQ - 1)) / 2)
            end
        end
    end
end
local function markTile(c, x0, y0, x, y, kind)
    local sx, sy = floor((x - x0) / SQ), floor((y - y0) / SQ)
    if sx < 0 or sx >= PER or sy < 0 or sy >= PER then return end
    local i = sy * PER + sx
    c[kind][i], c.has[kind] = true, true
    if kind == "road" and c.px[i] == nil then c.px[i], c.py[i] = floor(x), floor(y) end
end
local function markLine(c, x0, y0, pts, kind, fat)
    local lx, ly = nil, nil
    for p = 0, pts:size() - 2, 2 do
        local x, y = pts:get(p), pts:get(p + 1)
        if lx ~= nil then
            local steps = max(1, math.ceil(sqrt(HN.dist2(lx, ly, x, y)) / 8))
            for s = 0, steps do
                local tx, ty = lx + (x - lx) * s / steps, ly + (y - ly) * s / steps
                markTile(c, x0, y0, tx, ty, kind)
                if fat then
                    markTile(c, x0, y0, tx + SQ, ty, kind)
                    markTile(c, x0, y0, tx - SQ, ty, kind)
                    markTile(c, x0, y0, tx, ty + SQ, kind)
                    markTile(c, x0, y0, tx, ty - SQ, kind)
                end
            end
        end
        lx, ly = x, y
    end
end
local function markShape(c, x0, y0, zn, kind)
    local x, y, w, h = zn:getX(), zn:getY(), zn:getWidth(), zn:getHeight()
    if w <= SQ * 3 and h <= SQ * 3 then return markRect(c, x0, y0, x, y, w, h, kind) end
    local ax, ay = max(x, x0), max(y, y0)
    local bx, by = min(x + w - 1, x0 + CELL - 1), min(y + h - 1, y0 + CELL - 1)
    for sy = floor((ay - y0) / SQ), floor((by - y0) / SQ) do
        for sx = floor((ax - x0) / SQ), floor((bx - x0) / SQ) do
            local mx, my = x0 + sx * SQ + SQ / 2, y0 + sy * SQ + SQ / 2
            if zn:contains(mx, my, 0) then markTile(c, x0, y0, mx, my, kind) end
        end
    end
end

local function read(c, cx, cy)
    local g = grid()
    if g == nil then return end
    local x0, y0 = cx * CELL, cy * CELL
    local list = g:getZonesIntersecting(x0, y0, 0, CELL, CELL)
    for i = 0, list:size() - 1 do
        local zn = list:get(i)
        local kind = Roads.KINDS[tostring(zn:getType())]
        if kind ~= nil then
            if zn:isRectangle() then markRect(c, x0, y0, zn:getX(), zn:getY(), zn:getWidth(), zn:getHeight(), kind)
            elseif zn:isPolyline() then markLine(c, x0, y0, zn:getPointsToLua(), kind, kind == "water")
            else markShape(c, x0, y0, zn, kind) end
        end
    end
end

function Roads.cell(cx, cy)
    local k = cx * 4096 + cy
    local c = cells[k]
    if c ~= nil then return c end
    c = { road = {}, town = {}, water = {}, has = {}, px = {}, py = {} }
    cells[k] = c
    Roads.count.cells = Roads.count.cells + 1
    HN.tryOnce("roads.read", read, c, cx, cy)
    return c
end
function Roads.known(cx, cy) return cells[cx * 4096 + cy] ~= nil end
local box = nil
function Roads.reset()
    for k in pairs(cells) do cells[k] = nil end
    box = nil
end

local function at(gx, gy)
    local cx, cy = floor(gx / PER), floor(gy / PER)
    return Roads.cell(cx, cy), (gy - cy * PER) * PER + (gx - cx * PER)
end
function Roads.kind(x, y)
    local c, i = at(floor(x / SQ), floor(y / SQ))
    return c.road[i] == true, c.town[i] == true, c.water[i] == true
end

function Roads.nearRoad(x, y, r)
    local gx, gy = floor(x / SQ), floor(y / SQ)
    for ring = 0, r or 3 do
        for dy = -ring, ring do
            for dx = -ring, ring do
                if (abs(dx) == ring or abs(dy) == ring) and gx + dx >= 0 and gy + dy >= 0 then
                    local c, i = at(gx + dx, gy + dy)
                    if c.road[i] then return c.px[i], c.py[i] end
                end
            end
        end
    end
    return nil
end

local function built(x, y, r)
    local g = grid()
    if g == nil then return false end
    local list = ArrayList.new()
    local x0, y0 = max(0, floor(x) - r), max(0, floor(y) - r)
    g:getBuildingsIntersecting(x0, y0, floor(x) + r + 1 - x0, floor(y) + r + 1 - y0, list)
    return list:size() > 0
end
function Roads.built(x, y, r) return HN.tryOnce("roads.built", built, x, y, r) == true end

Roads.RIM = 64
local function boundsStep(n)
    local g = grid()
    if g == nil then return false end
    local list = g:getBuildings()
    local size = list:size()
    box = box or { i = 0 }
    for _ = 1, n do
        if box.i >= size then
            box.done = true
            return true
        end
        local d = list:get(box.i)
        local x, y = d:getX(), d:getY()
        if box.x0 == nil then box.x0, box.y0, box.x1, box.y1 = x, y, x, y end
        if x < box.x0 then box.x0 = x end
        if x > box.x1 then box.x1 = x end
        if y < box.y0 then box.y0 = y end
        if y > box.y1 then box.y1 = y end
        box.i = box.i + 1
    end
    return false
end
function Roads.boundsStep(n)
    if box ~= nil and box.done then return true end
    local done = HN.tryOnce("roads.bounds", boundsStep, n or 600)
    if done == nil then
        box = box or {}
        box.done = true
        return true
    end
    return done
end
function Roads.bounds()
    if box == nil or not box.done or box.x0 == nil then return nil end
    return max(0, box.x0 - Roads.RIM), max(0, box.y0 - Roads.RIM), box.x1 + Roads.RIM, box.y1 + Roads.RIM
end

function Roads.inMap(x, y)
    if x < 0 or y < 0 then return false end
    local x0, y0, x1, y1 = Roads.bounds()
    if x0 == nil then return true end
    return x >= x0 and x <= x1 and y >= y0 and y <= y1
end

local function dead(x, y)
    local g = grid()
    local ch = g ~= nil and g:getChunkDataFromTile(floor(x), floor(y)) or nil
    if ch == nil then return 0 end
    return ch:getUnadjustedZombieIntensity()
end
local function pop()
    local set = SandboxVars ~= nil and SandboxVars.Zombies or nil
    return Roads.POP[set or 4] or 1
end
Roads.TYPED = { { 0, 0 }, { 0.15, 0.35 }, { 0.65, 1 }, { 1.2, 2 }, { 1.6, 3 }, { 2.5, 4 } }
Roads.WORDS = { 2.5, 1.6, 1.2, 0.65, 0.15, 0 }
function Roads.crowd()
    local zc = SandboxVars ~= nil and SandboxVars.ZombieConfig or nil
    local v = zc ~= nil and tonumber(zc.PopulationMultiplier) or nil
    local set = SandboxVars ~= nil and SandboxVars.Zombies or 4
    if v == nil or math.abs(v - (Roads.WORDS[set] or v)) < 0.001 or set == 1 and math.abs(v - 1.6) < 0.001 then return pop() end
    local l = Roads.TYPED
    if v <= 0 then return 0 end
    for i = 2, #l do
        if v <= l[i][1] then return l[i - 1][2] + (l[i][2] - l[i - 1][2]) * (v - l[i - 1][1]) / (l[i][1] - l[i - 1][1]) end
    end
    return l[#l][2]
end
function Roads.dead(x, y)
    return min(Roads.TOP, (HN.tryOnce("roads.dead", dead, x, y) or 0) / Roads.FULL) * Roads.crowd()
end
function Roads.wanted(x, y)
    return 0.06 + 11.94 * (HN.tryOnce("roads.dead", dead, x, y) or 0) / 255 * 0.5 * pop()
end

local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }
local LEN = { 1, 1, 1, 1, 1.4142, 1.4142, 1.4142, 1.4142 }
local KEY = 8192

local function costOf(gx, gy, K)
    local c, i = at(gx, gy)
    K = K or Roads.COST
    if c.road[i] then return K.road end
    if c.water[i] then return K.water end
    if c.town[i] then return K.town end
    return K.open
end

local function push(j, k, f)
    local n = j.hn + 1
    j.hn = n
    local hk, hf = j.hk, j.hf
    while n > 1 do
        local p = floor(n / 2)
        if hf[p] <= f then break end
        hk[n], hf[n] = hk[p], hf[p]
        n = p
    end
    hk[n], hf[n] = k, f
end
local function pop(j)
    local n = j.hn
    if n == 0 then return nil end
    local hk, hf = j.hk, j.hf
    local top, k, f = hk[1], hk[n], hf[n]
    hk[n], hf[n] = nil, nil
    n = n - 1
    j.hn = n
    local i = 1
    while true do
        local l = i * 2
        if l > n then break end
        if l < n and hf[l + 1] < hf[l] then l = l + 1 end
        if hf[l] >= f then break end
        hk[i], hf[i] = hk[l], hf[l]
        i = l
    end
    if n > 0 then hk[i], hf[i] = k, f end
    return top
end

local function finish(j, k)
    local path, len, roadN, all = { j.ax, j.ay }, 0, 0, 0
    if k ~= nil then
        local sq = {}
        while k ~= nil do
            sq[#sq + 1] = k
            k = j.from[k]
        end
        local lgx, lgy, ldx, ldy, lroad, since = nil, nil, nil, nil, nil, 0
        local kept = 0
        local function stop(gx, gy, n)
            local c, i = at(gx, gy)
            path[#path + 1] = c.px[i] or gx * SQ + SQ / 2
            path[#path + 1] = c.py[i] or gy * SQ + SQ / 2
            since, kept = 0, n
        end
        for n = #sq, 1, -1 do
            local gx = floor(sq[n] / KEY)
            local gy = sq[n] - gx * KEY
            local c, i = at(gx, gy)
            local road = c.road[i] == true
            all = all + 1
            if road then roadN = roadN + 1 end
            if n < #sq and n > 1 then
                local dx, dy = gx - lgx, gy - lgy
                since = since + 1
                if ldx ~= nil and (dx ~= ldx or dy ~= ldy) and kept ~= n + 1 then stop(lgx, lgy, n + 1) end
                if road ~= lroad or (road and since >= (j.every or Roads.EVERY)) then stop(gx, gy, n) end
                ldx, ldy = dx, dy
            end
            lgx, lgy, lroad = gx, gy, road
        end
    else
        j.straight = true
        Roads.count.straight = Roads.count.straight + 1
    end
    path[#path + 1], path[#path + 2] = j.bx, j.by
    for p = 3, #path, 2 do len = len + sqrt(HN.dist2(path[p - 2], path[p - 1], path[p], path[p + 1])) end
    j.path, j.len, j.road = path, len, all > 0 and roadN / all or 0
    j.hk, j.hf, j.g, j.from, j.shut, j.need = nil, nil, nil, nil, nil, nil
    j.done = true
    Roads.count.routes = Roads.count.routes + 1
end

local function begin(j)
    j.hk, j.hf, j.hn, j.g, j.from, j.shut, j.n = {}, {}, 0, {}, {}, {}, 0
    local k = j.sx * KEY + j.sy
    j.g[k] = 0
    push(j, k, 0)
end
local function cheapest(j)
    local K = j.cost or Roads.COST
    local town = false
    for cy = floor(j.y0 / PER), floor(j.y1 / PER) do
        for cx = floor(j.x0 / PER), floor(j.x1 / PER) do
            local has = Roads.cell(cx, cy).has
            if has.road then return K.road end
            town = town or has.town == true
        end
    end
    return town and min(K.town, K.open) or K.open
end

function Roads.plan(ax, ay, bx, by, opt)
    ax, ay, bx, by = floor(ax), floor(ay), floor(bx), floor(by)
    local j = { ax = ax, ay = ay, bx = bx, by = by, sx = floor(ax / SQ), sy = floor(ay / SQ), tx = floor(bx / SQ), ty = floor(by / SQ), need = {}, ni = 1 }
    local pad = opt ~= nil and opt.pad or Roads.PAD
    if opt ~= nil then j.cost, j.most, j.every = opt.cost, opt.most, opt.every end
    j.x0, j.x1 = max(0, min(j.sx, j.tx) - pad), max(j.sx, j.tx) + pad
    j.y0, j.y1 = max(0, min(j.sy, j.ty) - pad), max(j.sy, j.ty) + pad
    for cy = floor(j.y0 / PER), floor(j.y1 / PER) do
        for cx = floor(j.x0 / PER), floor(j.x1 / PER) do
            if not Roads.known(cx, cy) then j.need[#j.need + 1] = cx * 4096 + cy end
        end
    end
    begin(j)
    return j
end

function Roads.tour(pts)
    return { legs = pts, leg = 1, path = { floor(pts[1]), floor(pts[2]) }, len = 0, road = 0 }
end
local function workTour(j, n)
    local p = j.legs
    if j.now == nil then j.now = Roads.plan(p[j.leg * 2 - 1], p[j.leg * 2], p[j.leg * 2 + 1], p[j.leg * 2 + 2]) end
    if not Roads.work(j.now, n) then return false end
    local q = j.now.path
    for i = 3, #q do j.path[#j.path + 1] = q[i] end
    j.len, j.road, j.leg, j.now = j.len + j.now.len, j.road + j.now.road * j.now.len, j.leg + 1, nil
    if p[j.leg * 2 + 2] ~= nil then return false end
    j.road, j.legs, j.done = j.len > 0 and j.road / j.len or 0, nil, true
    return true
end
function Roads.work(j, n)
    if j.done then return true end
    if j.legs ~= nil then return workTour(j, n) end
    if j.ni <= #j.need then
        for _ = 1, Roads.LOADS do
            local k = j.need[j.ni]
            if k == nil then break end
            local cx = floor(k / 4096)
            Roads.cell(cx, k - cx * 4096)
            j.ni = j.ni + 1
        end
        return false
    end
    if j.low == nil then j.low = cheapest(j) end
    local pull = j.low == (j.cost or Roads.COST).road and j.low * Roads.GREED or j.low * 1.001
    local tx, ty, g, from, shut = j.tx, j.ty, j.g, j.from, j.shut
    for _ = 1, n or Roads.STEP do
        local k = pop(j)
        if k == nil then finish(j, nil) return true end
        if not shut[k] then
            shut[k] = true
            j.n = j.n + 1
            local gx = floor(k / KEY)
            local gy = k - gx * KEY
            if gx == tx and gy == ty then finish(j, k) return true end
            if j.n > (j.most or Roads.MOST) then
                if j.cost ~= nil or j.low >= Roads.COST.open then finish(j, nil) return true end
                j.low = Roads.COST.open
                begin(j)
                return false
            end
            local here = g[k]
            for d = 1, 8 do
                local nx, ny = gx + DX[d], gy + DY[d]
                if nx >= j.x0 and nx <= j.x1 and ny >= j.y0 and ny <= j.y1 then
                    local nk = nx * KEY + ny
                    if not shut[nk] then
                        local v = here + costOf(nx, ny, j.cost) * LEN[d]
                        if g[nk] == nil or v < g[nk] then
                            g[nk], from[nk] = v, k
                            local ex, ey = abs(nx - tx), abs(ny - ty)
                            push(j, nk, v + (max(ex, ey) + 0.4142 * min(ex, ey)) * pull)
                        end
                    end
                end
            end
        end
    end
    return false
end

function Roads.route(ax, ay, bx, by)
    local j = Roads.plan(ax, ay, bx, by)
    for _ = 1, 100000 do if Roads.work(j, 1000) then break end end
    return j
end

return Roads
