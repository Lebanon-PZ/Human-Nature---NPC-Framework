-- HN_Lane.lua (v0.3.46, driving-plan.md D3): a way for a car that keeps to the road.
--
-- HN_Roads knows the roads of the whole map, a stop every few squares of 16 tiles. Between two
-- stops its line can cut a corner over a pavement, through a lamp post or a fence: fine for
-- somebody on paper, not for a car. Seen in the game: the first drive down a real road ended
-- against a lamp post, the second stood in front of a wall. Here the way is worked out over the
-- ground itself, tile by tile, where the game has it loaded:
--   * a tile of road (its floor is one of the game's street tiles) costs 1, any other ground
--     Lane.OFF: so the way keeps to the road, and leaves it only where the road does not lead;
--   * a tile with something in the way (HN_Drive.inWay: a wall, a thing, a tree, a lamp post,
--     another car) is no way, nor is a step through a wall or a fence between two tiles;
--   * a tile right beside something in the way costs Lane.BESIDE more: a car is two tiles wide.
-- The cheapest way (A*), then pulled straight: from each point, the furthest point that can be
-- driven to in a straight line over the same kind of ground, so the driver gets a few long legs and
-- not a stair of single steps.
--
-- Lane.plan(v, x0, y0, x1, y1, z) -> a job; Lane.work(job, n) looks at n more tiles and says true
-- when it is done: job.path = { x, y, x, y, ... } (tile middles, from start to end), or job.path =
-- nil when there is no way. job.seen counts the kinds of floor it met, for the log.
--
-- Game calls (javap, 42.23): IsoGridSquare.getFloor() -> IsoObject, IsoObject.getSpriteName(),
-- IsoGridSquare.isBlockedTo(square), isHoppableTo(square).
--
-- Call rate: nothing by itself. A plan: once for each stretch of a drive (HN_Drive: about every
-- hundred tiles driven), worked on Lane.STEP tiles at a time, four times a second, by the car that
-- wants it; at most Lane.MOST tiles for one plan. Each tile looked at: two or three square reads,
-- once (kept for the plan).

local HN = require "HumanNature/HN_Core"

local Lane = {}
HN.Lane = Lane

Lane.OFF = 5              -- what a tile that is not road costs
Lane.BESIDE = 3           -- more for a tile right beside something in the way
Lane.PAD = 30             -- tiles round the straight line from start to end that the way may use
Lane.MOST = 9000          -- tiles looked at for one plan, at most
Lane.STEP = 80            -- ... each time Lane.work is called by a car (seen in the game: 350 at a time made a frame of 0.7 s)
Lane.GREED = 1.4          -- how hard the search pulls toward the end: over 1 it looks at far fewer tiles, for a way a little longer
Lane.ROAD = "street"      -- a floor whose name has this in it is road
Lane.count = { plans = 0, none = 0 }

local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min

-- What a tile is for a car: nil no way, else its cost (and it is kept for the plan).
local function kind(job, x, y)
    local k = x * 100000 + y
    local c = job.cell[k]
    if c ~= nil then return c ~= false and c or nil end
    local sq = getCell():getGridSquare(x, y, job.z)
    local out = false
    if sq ~= nil and HN.Drive.inWay(sq, job.v, nil) == nil then
        local f = sq:getFloor()
        local name = f ~= nil and f:getSpriteName() or nil
        local road = name ~= nil and string.find(name, Lane.ROAD, 1, true) ~= nil
        out = road and 1 or Lane.OFF
        local key = name ~= nil and (string.match(name, "^(.-)_%d+$") or name) or "none"
        job.seen[key] = (job.seen[key] or 0) + 1
    end
    job.cell[k] = out
    return out ~= false and out or nil
end
local function wall(job, ax, ay, bx, by)
    local cell = getCell()
    local a, b = cell:getGridSquare(ax, ay, job.z), cell:getGridSquare(bx, by, job.z)
    return a == nil or b == nil or a:isBlockedTo(b) or a:isHoppableTo(b)
end

-- A small heap of { cost so far + guess, tile } by the first.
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

function Lane.plan(v, x0, y0, x1, y1, z)
    x0, y0, x1, y1 = floor(x0), floor(y0), floor(x1), floor(y1)
    local job = { v = v, z = z or 0, x0 = x0, y0 = y0, x1 = x1, y1 = y1, cell = {}, seen = {}, g = {}, from = {}, open = {}, closed = {}, n = 0,
        minX = min(x0, x1) - Lane.PAD, maxX = max(x0, x1) + Lane.PAD, minY = min(y0, y1) - Lane.PAD, maxY = max(y0, y1) + Lane.PAD }
    local k = x0 * 100000 + y0
    job.g[k] = 0
    job.cell[k] = 1 -- (where the car stands is ground, whatever stands on it: the car itself)
    push(job.open, 0, k)
    Lane.count.plans = Lane.count.plans + 1
    return job
end

-- Can a car go straight from tile a to tile b: every tile on the line a way, none dearer than
-- `most`, no wall crossed?
local function straight(job, ax, ay, bx, by, most)
    local d = max(abs(bx - ax), abs(by - ay))
    local px, py = ax, ay
    local wide = abs(bx - ax) >= abs(by - ay)
    for i = 1, d do
        local fx, fy = ax + (bx - ax) * i / d, ay + (by - ay) * i / d
        local x, y = floor(fx + 0.5), floor(fy + 0.5)
        local c = kind(job, x, y)
        if c == nil or c > most or wall(job, px, py, x, y) then return false end
        -- (the line runs between two rows of tiles as often as along one: both rows must be a way)
        if wide then
            if kind(job, x, floor(fy + 0.05)) == nil or kind(job, x, floor(fy + 0.95)) == nil then return false end
        elseif kind(job, floor(fx + 0.05), y) == nil or kind(job, floor(fx + 0.95), y) == nil then return false end
        -- (two tiles wide: the tiles either side must be a way too)
        if x ~= px and y ~= py and (kind(job, x, py) == nil or kind(job, px, y) == nil) then return false end
        px, py = x, y
    end
    return true
end

local function finish(job, k)
    local pts = {}
    while k ~= nil do
        pts[#pts + 1] = k
        k = job.from[k]
    end
    -- from the start on: the furthest point that can be driven to in a straight line over ground no dearer
    local path, i = {}, #pts
    local function xy(kk) return floor(kk / 100000), kk - floor(kk / 100000) * 100000 end
    local x, y = xy(pts[i])
    path[1], path[2] = x + 0.5, y + 0.5
    while i > 1 do
        local best = i - 1
        local dear = 1
        for j = i - 1, max(1, i - 40), -1 do
            local jx, jy = xy(pts[j])
            dear = max(dear, job.cell[pts[j]] or 1)
            if straight(job, x, y, jx, jy, dear) then best = j end
        end
        i = best
        x, y = xy(pts[i])
        path[#path + 1], path[#path + 2] = x + 0.5, y + 0.5
    end
    job.path = path
end

-- A bit more of a plan: n tiles. True when it is done (job.path, or none).
function Lane.work(job, n)
    if job.done then return true end
    local goal = job.x1 * 100000 + job.y1
    for _ = 1, n or Lane.STEP do
        if #job.open == 0 or job.n >= Lane.MOST then
            job.done = true
            Lane.count.none = Lane.count.none + 1
            return true
        end
        local top = pop(job.open)
        local k = top[2]
        if not job.closed[k] then
            job.closed[k] = true
            job.n = job.n + 1
            local x = floor(k / 100000)
            local y = k - x * 100000
            if k == goal or (abs(x - job.x1) <= 1 and abs(y - job.y1) <= 1 and kind(job, job.x1, job.y1) == nil) then
                job.done = true
                finish(job, k)
                return true
            end
            local g = job.g[k]
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local nx, ny = x + dx, y + dy
                    if (dx ~= 0 or dy ~= 0) and nx >= job.minX and nx <= job.maxX and ny >= job.minY and ny <= job.maxY then
                        local nk = nx * 100000 + ny
                        local c = not job.closed[nk] and kind(job, nx, ny) or nil
                        -- (a slanting step needs both tiles beside it too: a car does not squeeze between two corners)
                        if c ~= nil and (dx == 0 or dy == 0 or (kind(job, nx, y) ~= nil and kind(job, x, ny) ~= nil)) and not wall(job, x, y, nx, ny) then
                            local beside = kind(job, nx + 1, ny) == nil or kind(job, nx - 1, ny) == nil or kind(job, nx, ny + 1) == nil or kind(job, nx, ny - 1) == nil
                            local ng = g + (c + (beside and Lane.BESIDE or 0)) * ((dx ~= 0 and dy ~= 0) and 1.41 or 1)
                            if job.g[nk] == nil or ng < job.g[nk] then
                                job.g[nk] = ng
                                job.from[nk] = k
                                local hx, hy = abs(nx - job.x1), abs(ny - job.y1)
                                push(job.open, ng + (max(hx, hy) + 0.41 * min(hx, hy)) * Lane.GREED, nk)
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

-- The kinds of floor a plan met, the commonest first, for the log: "blends_street_01 812, ...".
function Lane.seen(job)
    local l = {}
    for k, n in pairs(job.seen) do l[#l + 1] = { k, n } end
    table.sort(l, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, min(#l, 5) do out[i] = l[i][1] .. " " .. l[i][2] end
    return table.concat(out, ", ")
end

return Lane
