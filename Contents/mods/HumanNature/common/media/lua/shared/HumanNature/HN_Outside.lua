-- Human Nature: a walking route over open ground, round whatever stands in the way
-- (v0.1.86).
--
-- Why this file exists. A survivor is a zombie body, and the game's route for a
-- zombie goes through anything a zombie could bang on: shut doors, locked doors,
-- windows. So "walk to the far side of this house" comes back from the game as "walk
-- at the nearest door of the house and stand there". Since v0.1.78 that was answered
-- with the four corners of the building's outline box, which only works for a plain
-- box of a house seen from outside the box. Joe's log, v0.1.85: a survivor stood in
-- the nook of an odd-shaped house, inside that box, and everything fell back to the
-- old behaviour: he stood at a locked door, then set off for doors inside the house
-- that he could not get to.
--
-- Read from the 42.23 jar first, looking for a switch in the game itself:
--  * A route request for a zombie is always made with "can bang on things" on
--    (PathFindRequest.init sets canThump = true for any IsoZombie; nothing reads it
--    from the zombie), so there is no setting that keeps a body's route off doors.
--  * Every character has a list of "edges I know are blocked" that Lua can write
--    (getMapKnowledge():setKnownBlockedDoor and friends). The old Java route finder
--    reads it. The one the game runs by default (PathfindNative, PZPathFind64.dll)
--    is never handed it: its request has the list but nothing fills it. So that is
--    no use to us either.
-- Hence our own search. It only chooses the stops; each straight piece between two
-- stops is still walked by the game's route finder, which is good at open ground.
--
-- Now the way is worked out here, square by square, for any shape:
--  * Outside.line: is the straight walk between two squares open? 0 = yes, 1 = only
--    something small in the way (a tree, a low fence, a bin: left to the game),
--    2 = a wall, a room or a shut door (the game's route can't be trusted).
--  * Outside.find: the shortest walk between two squares that stays on open ground
--    (no room, nothing solid, no wall crossed; a low fence may be hopped at a price,
--    and from v0.1.87 a shut garden gate opened at a price). It comes back as a short list of stops, each in a straight open
--    line from the one before: the corners to walk by.
--
-- Call rate: nothing here runs by itself. HN_Walk asks when a walk is planned with
-- both ends outside (an order, a planned stop reached, a stuck walk): one line check
-- (a few game calls per square on the line), and only when that says 2, one search.
-- A search looks at each square at most once (5 game calls) and each edge between two
-- squares once (1 or 2 calls), inside a box round the building plus Outside.MARGIN
-- tiles, and gives up after Outside.MAX_SQUARES squares. A house is a few hundred
-- squares: a few milliseconds, once per walk. The stops are kept for the walk, so
-- reaching a corner costs nothing.
-- (v0.3.44) What the game said about a square and its edges is kept for Outside.KEEP_MS of game time and shared:
-- with twenty people running round one house each of them asked it all again, up to 37 ms in one
-- go. Only answers are kept, never a square itself (the game uses those again for other places). A door
-- that is opened or shut meanwhile is noticed that much later; the walk copes, as with a door shut just after a look.

local HN = require "HumanNature/HN_Core"

local Outside = {}
HN.Outside = Outside

Outside.MARGIN = 3        -- tiles of open ground looked at beyond the building's box
Outside.MARGIN_WIDE = 10  -- and on a second try, when the first found the place walled in (v0.1.87)
Outside.MAX_SPAN = 80     -- a walk or a building wider than this is left to the game
Outside.MAX_SQUARES = 1500 -- squares looked at in one search before giving up (about 30 squares a millisecond, Joe's log)
Outside.KEEP_MS = 5000    -- game ms the answers about the ground are kept
Outside.asked = 0         -- squares the game was asked about by the last search (the rest was known)
Outside.searches = 0      -- searches run this session (for the tests and the log)
Outside.looked = 0        -- squares looked at by the last search
Outside.why = ""          -- why the last search found nothing

local SQRT2 = 1.4142

-- One search's notes (made fresh for each line check or search)
local CELL, Z, OX, OY, W, H = nil, 0, 0, 0, 0, 0
local open, hard, gone, sqs, keys = {}, {}, {}, {}, {}
local FENCE = false   -- what hopping a low fence adds, or false: fences are walls
local GATE = false    -- what opening a shut gate adds, or false: a shut gate is not crossed
local looked, asked = 0, 0
local kind = 0        -- why the last step was refused: 1 something small, 2 a wall or a room
local hitX, hitY = nil, nil

-- What is known of the ground, by floor, for everybody. By square (y * 100000 + x):
--   sq: 1 a room, 2 something solid on it, 3 open.   n, w: its north and west edge: 0 open, 1 a low fence, 2 a shut
--   door with a square on both sides (a garden gate), 3 a wall.   steps: where one can go from here, for Outside.find:
--   eight numbers in the order of DX, DY: the edge that is crossed, or 9: no way there.
local known, knownAt = {}, nil
local G = nil         -- this floor's
function Outside.forget() known, knownAt, G = {}, nil, nil end

local function begin(z, x0, y0, x2, y2, fence, gate)
    CELL, Z, OX, OY, W, H = getCell(), z, x0, y0, x2 - x0, y2 - y0
    open, hard, gone, sqs, keys = {}, {}, {}, {}, {}
    FENCE = fence or false
    GATE = gate or false
    looked, asked = 0, 0
    local now = HN.now()
    if knownAt == nil or now - knownAt >= Outside.KEEP_MS or now < knownAt then known, knownAt = {}, now end
    G = known[z]
    if G == nil then G = { sq = {}, n = {}, w = {}, steps = {} } known[z] = G end
end

-- The square itself, when the game has to be asked.
local function square(i)
    local sq = sqs[i]
    if sq == nil then
        sq = CELL:getGridSquare(OX + HN.mod(i - 1, W), OY + math.floor((i - 1) / W), Z)
        sqs[i] = sq
    end
    return sq
end

-- Can square i at (x, y) be walked on? Open ground only: loaded, not in a room,
-- nothing solid on it. (Above the ground floor it also needs a floor.)
local function sqAt(i, x, y)
    local o = open[i]
    if o == nil then
        looked = looked + 1
        local k = y * 100000 + x
        keys[i] = k
        local c = G.sq[k]
        if c == nil then
            asked = asked + 1
            local sq = CELL:getGridSquare(x, y, Z)
            sqs[i] = sq
            if sq == nil then gone[i] = true c = 1 -- (not loaded: not kept)
            else
                if sq:getRoom() ~= nil then c = 1
                elseif sq:isFree(false) and (Z == 0 or sq:TreatAsSolidFloor()) then c = 3
                else c = 2 end
                G.sq[k] = c
            end
        end
        o = c == 3
        if c == 1 then hard[i] = true end
        open[i] = o
    end
    return o
end

-- The north edge of open square i (between it and the square above), and its west
-- edge: 0 open, 1 a low fence to hop, 2 a shut gate, 3 a wall.
local function edgeN(i)
    local k = keys[i]
    local c = G.n[k]
    if c == nil then
        local a, b = square(i), square(i - W)
        if a:has(IsoFlagType.HoppableN) then c = 1
        elseif not a:isBlockedTo(b) then c = 0
        elseif a:getDoorTo(b) ~= nil then c = 2 else c = 3 end
        G.n[k] = c
    end
    return c
end

local function edgeW(i)
    local k = keys[i]
    local c = G.w[k]
    if c == nil then
        local a, b = square(i), square(i - 1)
        if a:has(IsoFlagType.HoppableW) then c = 1
        elseif not a:isBlockedTo(b) then c = 0
        elseif a:getDoorTo(b) ~= nil then c = 2 else c = 3 end
        G.w[k] = c
    end
    return c
end

-- One step straight from open square i at (x, y). Returns what it adds (0, or a fence
-- hop), or nil when it can't be made; then "kind" says why (1 or 2).
local function orth(i, x, y, dx, dy)
    local nx, ny = x + dx, y + dy
    if nx < OX or ny < OY or nx >= OX + W or ny >= OY + H then
        kind, hitX, hitY = 2, nil, nil
        return nil
    end
    local j = i + dx + dy * W
    if not sqAt(j, nx, ny) then
        if hard[j] then kind, hitX, hitY = 2, nx, ny else kind = 1 end
        return nil
    end
    local c
    if dy < 0 then c = edgeN(i) elseif dy > 0 then c = edgeN(j) elseif dx < 0 then c = edgeW(i) else c = edgeW(j) end
    if c == 0 then return 0 end
    local e = false
    if c == 1 then e = FENCE elseif c == 2 then e = GATE end
    if e == false then
        -- a low fence that may not be hopped is something small; a wall is not
        -- (so is a shut door with open ground on both sides: a garden gate. The game
        -- walks up to it and the survivor opens it, as on any plain walk)
        if c ~= 3 then kind = 1 else kind, hitX, hitY = 2, nx, ny end
        return nil
    end
    return e
end

-- One step corner to corner: only when both ways round that corner are open, with no
-- fence (a body can't cut a wall's corner, and a fence is hopped square on).
local function diag(i, x, y, dx, dy)
    local worst = 0
    local a = orth(i, x, y, dx, 0)
    if a == nil then if kind > worst then worst = kind end elseif a > 0 then worst = 1 end
    local b = orth(i, x, y, 0, dy)
    if b == nil then if kind > worst then worst = kind end elseif b > 0 then if worst < 1 then worst = 1 end end
    if a ~= nil then
        local c = orth(i + dx, x + dx, y, 0, dy)
        if c == nil then if kind > worst then worst = kind end elseif c > 0 then if worst < 1 then worst = 1 end end
    end
    if b ~= nil then
        local c = orth(i + dy * W, x, y + dy, dx, 0)
        if c == nil then if kind > worst then worst = kind end elseif c > 0 then if worst < 1 then worst = 1 end end
    end
    kind = worst
    return worst == 0
end

-- The straight walk from the middle of (ax, ay) to the middle of (bx, by), square by
-- square. 0 = open all the way, 1 = something small in the way, 2 = a wall or a room.
-- scan: carry on past something small, to see whether a wall comes after it (without
-- it the answer is 1 at the first small thing).
local function lineKind(ax, ay, bx, by, scan)
    local dx, dy = bx - ax, by - ay
    local nx, ny = math.abs(dx), math.abs(dy)
    local sx, sy = 0, 0
    if dx > 0 then sx = 1 elseif dx < 0 then sx = -1 end
    if dy > 0 then sy = 1 elseif dy < 0 then sy = -1 end
    local x, y, ix, iy = ax, ay, 0, 0
    local i = (y - OY) * W + (x - OX) + 1
    local worst = 0
    while ix < nx or iy < ny do
        -- which side of the square does the line leave by? (1+2ix)/nx against (1+2iy)/ny
        local t = (1 + 2 * ix) * ny - (1 + 2 * iy) * nx
        local mx, my = sx, sy
        if t < 0 then my = 0 elseif t > 0 then mx = 0 end
        local k = 0
        if mx ~= 0 and my ~= 0 then
            if not diag(i, x, y, mx, my) then k = kind end
        else
            local e = orth(i, x, y, mx, my)
            if e == nil then k = kind elseif e > 0 then k = 1 end
        end
        if k == 2 then return 2 end
        local j = i + mx + my * W
        if k == 1 then
            if not scan then return 1 end
            worst = 1
            sqAt(j, x + mx, y + my)
            if hard[j] then
                hitX, hitY = x + mx, y + my
                if gone[j] then hitX, hitY = nil, nil end
                return 2
            end
        end
        x, y, i = x + mx, y + my, j
        if mx ~= 0 then ix = ix + 1 end
        if my ~= 0 then iy = iy + 1 end
    end
    return worst
end

-- Is the straight walk from (ax, ay) to (bx, by) on floor z open? Returns 0, 1 or 2
-- (see the header), and for 2 the square where the wall or room was met (nil, nil at
-- a place that is not loaded).
function Outside.line(z, ax, ay, bx, by)
    local x0, y0, x2, y2 = math.min(ax, bx), math.min(ay, by), math.max(ax, bx) + 1, math.max(ay, by) + 1
    begin(z, x0, y0, x2, y2, false)
    local i = (ay - OY) * W + (ax - OX) + 1
    sqAt(i, ax, ay)
    if gone[i] then return 2, nil, nil end
    open[i] = true -- (where they stand counts as open, whatever is on it)
    hitX, hitY = nil, nil
    local k = lineKind(ax, ay, bx, by, true)
    if k == 2 then return 2, hitX, hitY end
    return k, nil, nil
end

-- A small heap: the square with the shortest guessed total comes out first.
local hk, hv, hn = {}, {}, 0

local function push(v, k)
    hn = hn + 1
    local c = hn
    while c > 1 do
        local p = math.floor(c / 2)
        if hk[p] <= k then break end
        hk[c], hv[c] = hk[p], hv[p]
        c = p
    end
    hk[c], hv[c] = k, v
end

local function pop()
    local top = hv[1]
    local k, v = hk[hn], hv[hn]
    hk[hn], hv[hn] = nil, nil
    hn = hn - 1
    if hn > 0 then
        local c = 1
        while true do
            local l = c * 2
            if l > hn then break end
            if l < hn and hk[l + 1] < hk[l] then l = l + 1 end
            if hk[l] >= k then break end
            hk[c], hv[c] = hk[l], hv[l]
            c = l
        end
        hk[c], hv[c] = k, v
    end
    return top
end

local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DY = { 0, 0, 1, -1, 1, -1, 1, -1 }

-- The same questions as sqAt and edgeN / edgeW, by place alone (k = y * 100000 + x) and not only inside the box of one
-- search: for the steps, which everybody shares. START: where this search begins counts as open.
local START, missed = nil, false
local byK = {}
local function sqK(k, x, y)
    local sq = byK[k]
    if sq == nil then sq = CELL:getGridSquare(x, y, Z) byK[k] = sq end
    return sq
end
local function openK(k, x, y)
    if k == START then return true end
    local c = G.sq[k]
    if c == nil then
        asked = asked + 1
        local sq = sqK(k, x, y)
        if sq == nil then missed = true return false end
        if sq:getRoom() ~= nil then c = 1
        elseif sq:isFree(false) and (Z == 0 or sq:TreatAsSolidFloor()) then c = 3
        else c = 2 end
        G.sq[k] = c
    end
    return c == 3
end
local function north(k, x, y) -- between (x, y) and (x, y - 1)
    local c = G.n[k]
    if c == nil then
        local a, b = sqK(k, x, y), sqK(k - 100000, x, y - 1)
        if a:has(IsoFlagType.HoppableN) then c = 1
        elseif not a:isBlockedTo(b) then c = 0
        elseif a:getDoorTo(b) ~= nil then c = 2 else c = 3 end
        G.n[k] = c
    end
    return c
end
local function west(k, x, y) -- between (x, y) and (x - 1, y)
    local c = G.w[k]
    if c == nil then
        local a, b = sqK(k, x, y), sqK(k - 1, x - 1, y)
        if a:has(IsoFlagType.HoppableW) then c = 1
        elseif not a:isBlockedTo(b) then c = 0
        elseif a:getDoorTo(b) ~= nil then c = 2 else c = 3 end
        G.w[k] = c
    end
    return c
end
-- Where one can go from (x, y). A step corner to corner only when both ways round that corner are open, with
-- no fence.
local function stepsFrom(k, x, y)
    missed = false
    local t = { 9, 9, 9, 9, 9, 9, 9, 9 }
    if openK(k + 1, x + 1, y) then t[1] = west(k + 1, x + 1, y) end
    if openK(k - 1, x - 1, y) then t[2] = west(k, x, y) end
    if openK(k + 100000, x, y + 1) then t[3] = north(k + 100000, x, y + 1) end
    if openK(k - 100000, x, y - 1) then t[4] = north(k, x, y) end
    if t[1] == 0 then
        if t[3] == 0 and openK(k + 100001, x + 1, y + 1) and north(k + 100001, x + 1, y + 1) == 0 and west(k + 100001, x + 1, y + 1) == 0 then t[5] = 0 end
        if t[4] == 0 and openK(k - 99999, x + 1, y - 1) and north(k + 1, x + 1, y) == 0 and west(k - 99999, x + 1, y - 1) == 0 then t[6] = 0 end
    end
    if t[2] == 0 then
        if t[3] == 0 and openK(k + 99999, x - 1, y + 1) and north(k + 99999, x - 1, y + 1) == 0 and west(k + 100000, x, y + 1) == 0 then t[7] = 0 end
        if t[4] == 0 and openK(k - 100001, x - 1, y - 1) and north(k - 1, x - 1, y) == 0 and west(k - 100000, x, y - 1) == 0 then t[8] = 0 end
    end
    for d = 1, 4 do if t[d] == 3 then t[d] = 9 end end
    return t
end

-- The shortest walk over open ground from (sx, sy) to (gx, gy) on floor z, looking
-- only inside the box x0..x2-1, y0..y2-1. fence: what hopping a low fence adds in
-- tiles (nil: fences are not crossed). gate: what opening a shut garden gate adds
-- (nil: not crossed); the squares on both sides of one come back as stops, so the
-- walker stands at it and opens it. Returns the stops as a flat list
-- { x1, y1, x2, y2, ... } and how many there are; the last stop is (gx, gy) itself.
-- nil when there is no way (Outside.why says why).
function Outside.find(z, sx, sy, gx, gy, x0, y0, x2, y2, fence, gate)
    Outside.searches = Outside.searches + 1
    Outside.looked, Outside.asked, Outside.why = 0, 0, ""
    if x2 - x0 > Outside.MAX_SPAN or y2 - y0 > Outside.MAX_SPAN then
        Outside.why = "too far"
        return nil
    end
    begin(z, x0, y0, x2, y2, fence, gate)
    local si = (sy - OY) * W + (sx - OX) + 1
    local gi = (gy - OY) * W + (gx - OX) + 1
    sqAt(si, sx, sy)
    if gone[si] then
        Outside.why = "not loaded"
        return nil
    end
    open[si] = true
    if not sqAt(gi, gx, gy) then
        Outside.looked, Outside.asked, Outside.why = looked, asked, "nowhere to stand there"
        return nil
    end
    local g, par, done = {}, {}, {}
    hk, hv, hn = {}, {}, 0
    g[si] = 0
    push(si, 0)
    byK = {}
    local sk = sy * 100000 + sx
    -- (a start that is not open ground itself: what lies round it is worked out for this search alone)
    local odd = G.sq[sk] ~= 3
    START = sk
    local steps, floor, abs = G.steps, math.floor, math.abs
    local add = { [0] = 0, FENCE, GATE }
    local x9, y9 = OX + W, OY + H
    while hn > 0 do
        local i = pop()
        if not done[i] then
            done[i] = true
            if i == gi then break end
            if looked > Outside.MAX_SQUARES then
                Outside.looked, Outside.asked, Outside.why = looked, asked, "too much ground to look over"
                return nil
            end
            local row = floor((i - 1) / W)
            local x, y = OX + i - 1 - row * W, OY + row
            local k = y * 100000 + x
            local t = steps[k]
            if t == nil or odd and abs(x - sx) <= 1 and abs(y - sy) <= 1 then
                t = stepsFrom(k, x, y)
                if not missed and not (odd and abs(x - sx) <= 1 and abs(y - sy) <= 1) then steps[k] = t end
            end
            local gHere = g[i]
            -- the four straight steps, then the four corner steps
            for d = 1, 8 do
                local c = t[d]
                if c ~= 9 then
                    local extra = add[c]
                    if extra then
                        local nx, ny = x + DX[d], y + DY[d]
                        if nx >= OX and ny >= OY and nx < x9 and ny < y9 then
                            local j = i + DX[d] + DY[d] * W
                            if not done[j] then
                                local ng = gHere + (d <= 4 and 1 + extra or SQRT2)
                                local old = g[j]
                                if old == nil or ng < old then
                                    if old == nil then looked = looked + 1 end
                                    g[j] = ng
                                    par[j] = i
                                    local ax, ay = gx - nx, gy - ny
                                    if ax < 0 then ax = -ax end
                                    if ay < 0 then ay = -ay end
                                    if ay > ax then ax, ay = ay, ax end
                                    push(j, ng + ax + (SQRT2 - 1) * ay)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    Outside.looked, Outside.asked = looked, asked
    if not done[gi] then
        Outside.why = "walled in"
        return nil
    end
    -- the squares walked over, start to goal
    local back, m = {}, 0
    local i = gi
    while i ~= nil do
        m = m + 1
        back[m] = i
        i = par[i]
    end
    -- Only the corners are kept: from each stop, on along the squares walked over for
    -- as long as the next one can still be walked to in a straight open line.
    local pts, n = {}, 0
    local a = m
    while a > 1 do
        local ax, ay = OX + HN.mod(back[a] - 1, W), OY + math.floor((back[a] - 1) / W)
        local b = a - 1
        while b > 1 do
            local c = back[b - 1]
            if lineKind(ax, ay, OX + HN.mod(c - 1, W), OY + math.floor((c - 1) / W), false) ~= 0 then break end
            b = b - 1
        end
        n = n + 1
        pts[n * 2 - 1] = OX + HN.mod(back[b] - 1, W)
        pts[n * 2] = OY + math.floor((back[b] - 1) / W)
        a = b
    end
    return pts, n
end

return Outside
