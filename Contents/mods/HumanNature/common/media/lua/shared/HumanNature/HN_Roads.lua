-- HN_Roads.lua (living-world-plan.md W1): the map on paper.
--
-- People far away walk real roads (HN_Travel). The game knows every road of the map without
-- loading any of it: the zones of its map files, which it keeps for the whole map from the start
-- (IsoMetaGrid). A road is a zone of type "Nav" (5,800 of them in the game's own map; map mods
-- bring their own). A town is "TownZone" or "TrailerPark". Water is "WaterFlow" or "WaterZone".
-- How thick the dead are is a number of the map for every chunk of 8 tiles (IsoMetaChunk).
--
-- Here the map is cut into squares of Roads.SQ tiles (16). For each: is there road in it, is it
-- town, is it water, and for a road square one spot that is on the road. A map cell (256 tiles)
-- is read the first time somebody needs it and kept for the session; nothing is saved.
--
--   Roads.kind(x, y)             -> road, town, water (three booleans) for the square of a tile
--   Roads.dead(x, y)             -> how thick the dead are there by the game's map, 0 to 1 (more
--                                   with a high zombie setting, 0 with none)
--   Roads.nearRoad(x, y, r)      -> a tile on a road within r squares, or nil
--   Roads.inMap(x, y)            -> is the tile on the map
--   Roads.bounds()               -> the built map in tiles (x0, y0, x1, y1): the box round its buildings
--   Roads.plan(ax, ay, bx, by)   -> a route being worked out
--   Roads.work(job, n)           -> a bit more of it; true when done: job.path = { x, y, x, y, ... }
--                                   (tiles, from a to b), job.len (tiles), job.road (0 to 1: how
--                                   much of it is road), job.straight (no way found: a straight line)
--   Roads.route(ax, ay, bx, by)  -> the same in one go (tests, and short ways)
--
-- The route is the cheapest way over the squares (A*): a road square costs 1, a town square
-- without road 1.6, open country 2.5, water 14 (Roads.COST). So people keep to roads, cut across
-- country when the road goes the wrong way, and use a bridge sooner than swim. It may leave the
-- straight line by Roads.PAD squares either side. Nothing found within Roads.MOST squares: a
-- straight line.
--
-- Game calls (javap, 42.23, all open to Lua): IsoWorld.getMetaGrid; IsoMetaGrid.getZonesIntersecting
-- (x, y, z, w, h), getChunkDataFromTile(x, y), getBuildings; BuildingDef.getX, getY; Zone.getType, getX, getY, getWidth, getHeight,
-- isRectangle, isPolyline, getPointsToLua, contains(x, y, z); IsoMetaChunk.getUnadjustedZombieIntensity.
--
-- Call rate: nothing by itself. A map cell: read once a session, one game call and a pass over its
-- zones (three calls each, more for a road). A route: once a trip, at most Roads.LOADS cells read
-- or Roads.STEP squares looked at each time Roads.work is called (HN_Travel: four times a second
-- while a route is wanted, else never). Roads.kind: two table reads. Roads.dead: two game calls.

local HN = require "HumanNature/HN_Core"

local Roads = {}
HN.Roads = Roads

Roads.SQ = 16
Roads.CELL = 256
Roads.COST = { road = 1, town = 1.6, open = 2.5, water = 14 }
Roads.PAD = 20           -- squares either side of the straight line that a route may use
Roads.GREED = 1.5        -- how hard the search pulls toward the end: over 1 it looks at far fewer squares, for a way a little longer
Roads.MOST = 6000        -- squares looked at for one route, at most
Roads.STEP = 300         -- ... each time Roads.work is called
Roads.LOADS = 2          -- map cells read each time
Roads.EVERY = 4          -- a stop on a straight road every so many squares
Roads.KINDS = { Nav = "road", TownZone = "town", TrailerPark = "town", WaterFlow = "water", WaterZone = "water" }
Roads.POP = { 4, 3, 2, 1, 0.35, 0 } -- the world's zombie setting (IsoMetaChunk.getZombieIntensity's own numbers)
Roads.count = { cells = 0, routes = 0, straight = 0 }

local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt
local SQ, CELL, PER = Roads.SQ, Roads.CELL, Roads.CELL / Roads.SQ
local cells = {}

local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end

---------------------------------------------------------------------------
-- Reading a map cell
---------------------------------------------------------------------------

local function markRect(c, x0, y0, x, y, w, h, kind)
    local ax, ay = max(x, x0), max(y, y0)
    local bx, by = min(x + w - 1, x0 + CELL - 1), min(y + h - 1, y0 + CELL - 1)
    if ax > bx or ay > by then return end
    for sy = floor((ay - y0) / SQ), floor((by - y0) / SQ) do
        for sx = floor((ax - x0) / SQ), floor((bx - x0) / SQ) do
            local i = sy * PER + sx
            c[kind][i] = true
            if kind == "road" and c.px[i] == nil then -- (a spot on it: the middle of the bit of road in this square)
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
    c[kind][i] = true
    if kind == "road" and c.px[i] == nil then c.px[i], c.py[i] = floor(x), floor(y) end
end
-- A line of points (x, y, x, y, ...), walked 8 tiles at a time. fat: the squares beside it too,
-- so that nobody slips through a river between two corners.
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
-- Any other shape: small, its box; big, the squares whose middle is in it.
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

-- One map cell: { road, town, water = { [square] = true }, px, py = { [road square] = a tile on it } }.
function Roads.cell(cx, cy)
    local k = cx * 4096 + cy
    local c = cells[k]
    if c ~= nil then return c end
    c = { road = {}, town = {}, water = {}, px = {}, py = {} }
    cells[k] = c
    Roads.count.cells = Roads.count.cells + 1
    HN.tryOnce("roads.read", read, c, cx, cy) -- (a call the game does not have: open country everywhere, so straight lines)
    return c
end
function Roads.known(cx, cy) return cells[cx * 4096 + cy] ~= nil end
local box = nil -- the built map (Roads.bounds, below): { i = the next building, x0, y0, x1, y1, done }
function Roads.reset()
    for k in pairs(cells) do cells[k] = nil end
    box = nil
end

-- The square (gx, gy), counted in squares from the corner of the map: its cell and its place in it.
local function at(gx, gy)
    local cx, cy = floor(gx / PER), floor(gy / PER)
    return Roads.cell(cx, cy), (gy - cy * PER) * PER + (gx - cx * PER)
end
function Roads.kind(x, y)
    local c, i = at(floor(x / SQ), floor(y / SQ))
    return c.road[i] == true, c.town[i] == true, c.water[i] == true
end

-- A spot on a road within r squares of a tile, the nearest square first; nil: none.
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

-- The built map: the box round every building of it. The game's own bounds are no use for this:
-- in 42.23 IsoMetaGrid.getMinX to getMaxX is -250 to 250 cells whatever the map, because the
-- wilderness the game makes up round the map counts (seen in console.txt: "IsoMetaGrid.Create: X:
-- [ -250 250 ]"; the real map is cells 0 to 77). So the buildings are walked once a session, a few
-- hundred each time Roads.boundsStep is called (HN_World: four times a second until it is done),
-- two game calls each.
Roads.RIM = 64 -- tiles of ground outside the outermost buildings that still count as the map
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
-- A bit more of it. True when the box is known (or there is no map to ask, or the game has no such call).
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
-- The built map, in tiles: x0, y0, x1, y1. nil: not known (yet), or a map with nothing built on it.
function Roads.bounds()
    if box == nil or not box.done or box.x0 == nil then return nil end
    -- (never past the map's own corner: seen in game, the outermost building of the game's map stands 42 tiles from it)
    return max(0, box.x0 - Roads.RIM), max(0, box.y0 - Roads.RIM), box.x1 + Roads.RIM, box.y1 + Roads.RIM
end

-- Is this tile on the map? Not known yet: anywhere that is not off the far corner.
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
    local set = SandboxVars ~= nil and SandboxVars.Zombies or nil
    return ch:getUnadjustedZombieIntensity() / 255 * (Roads.POP[set or 4] or 1)
end
function Roads.dead(x, y)
    return HN.tryOnce("roads.dead", dead, x, y) or 0
end

---------------------------------------------------------------------------
-- A route
---------------------------------------------------------------------------

local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }
local LEN = { 1, 1, 1, 1, 1.4142, 1.4142, 1.4142, 1.4142 }
local KEY = 8192

local function costOf(gx, gy)
    local c, i = at(gx, gy)
    if c.road[i] then return Roads.COST.road end
    if c.water[i] then return Roads.COST.water end
    if c.town[i] then return Roads.COST.town end
    return Roads.COST.open
end

-- (a small heap: the square with the least to go comes out first)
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
        -- from the start on; the first and the last square are where they stand and where they go
        local lgx, lgy, ldx, ldy, lroad, since = nil, nil, nil, nil, nil, 0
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
                -- a stop where the way turns, where it gets on or off a road, and every few squares of
                -- road (its spot is on the road, the middle of a square need not be)
                if dx ~= ldx or dy ~= ldy or road ~= lroad or (road and since >= Roads.EVERY) then
                    path[#path + 1] = c.px[i] or gx * SQ + SQ / 2
                    path[#path + 1] = c.py[i] or gy * SQ + SQ / 2
                    since = 0
                end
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

function Roads.plan(ax, ay, bx, by)
    ax, ay, bx, by = floor(ax), floor(ay), floor(bx), floor(by)
    local j = { ax = ax, ay = ay, bx = bx, by = by, sx = floor(ax / SQ), sy = floor(ay / SQ), tx = floor(bx / SQ), ty = floor(by / SQ),
        hk = {}, hf = {}, hn = 0, g = {}, from = {}, shut = {}, n = 0, need = {}, ni = 1 }
    j.x0, j.x1 = max(0, min(j.sx, j.tx) - Roads.PAD), max(j.sx, j.tx) + Roads.PAD
    j.y0, j.y1 = max(0, min(j.sy, j.ty) - Roads.PAD), max(j.sy, j.ty) + Roads.PAD
    for cy = floor(j.y0 / PER), floor(j.y1 / PER) do
        for cx = floor(j.x0 / PER), floor(j.x1 / PER) do
            if not Roads.known(cx, cy) then j.need[#j.need + 1] = cx * 4096 + cy end
        end
    end
    local k = j.sx * KEY + j.sy
    j.g[k] = 0
    push(j, k, 0)
    return j
end

function Roads.work(j, n)
    if j.done then return true end
    if j.ni <= #j.need then -- (the map first, a few cells at a time)
        for _ = 1, Roads.LOADS do
            local k = j.need[j.ni]
            if k == nil then break end
            local cx = floor(k / 4096)
            Roads.cell(cx, k - cx * 4096)
            j.ni = j.ni + 1
        end
        return false
    end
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
            if j.n > Roads.MOST then finish(j, nil) return true end
            local here = g[k]
            for d = 1, 8 do
                local nx, ny = gx + DX[d], gy + DY[d]
                if nx >= j.x0 and nx <= j.x1 and ny >= j.y0 and ny <= j.y1 then
                    local nk = nx * KEY + ny
                    if not shut[nk] then
                        local v = here + costOf(nx, ny) * LEN[d]
                        if g[nk] == nil or v < g[nk] then
                            g[nk], from[nk] = v, k
                            local ex, ey = abs(nx - tx), abs(ny - ty)
                            push(j, nk, v + (max(ex, ey) + 0.4142 * min(ex, ey)) * Roads.COST.road * Roads.GREED)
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
