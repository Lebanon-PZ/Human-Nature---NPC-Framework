local HN = require "HumanNature/HN_Core"

local Outside = {}
HN.Outside = Outside

Outside.MARGIN = 3
Outside.MARGIN_WIDE = 10
Outside.MAX_SPAN = 80
Outside.MAX_SQUARES = 1500
Outside.KEEP_MS = 5000
Outside.asked = 0
Outside.searches = 0
Outside.looked = 0
Outside.why = ""

local SQRT2 = 1.4142

local CELL, Z, OX, OY, W, H = nil, 0, 0, 0, 0, 0
local open, hard, gone, sqs, keys = {}, {}, {}, {}, {}
local FENCE = false
local GATE = false
local looked, asked = 0, 0
local kind = 0
local hitX, hitY = nil, nil

local known, knownAt = {}, nil
local G = nil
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

local function square(i)
    local sq = sqs[i]
    if sq == nil then
        sq = CELL:getGridSquare(OX + HN.mod(i - 1, W), OY + math.floor((i - 1) / W), Z)
        sqs[i] = sq
    end
    return sq
end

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
            if sq == nil then gone[i] = true c = 1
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
        if c ~= 3 then kind = 1 else kind, hitX, hitY = 2, nx, ny end
        return nil
    end
    return e
end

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

function Outside.line(z, ax, ay, bx, by)
    local x0, y0, x2, y2 = math.min(ax, bx), math.min(ay, by), math.max(ax, bx) + 1, math.max(ay, by) + 1
    begin(z, x0, y0, x2, y2, false)
    local i = (ay - OY) * W + (ax - OX) + 1
    sqAt(i, ax, ay)
    if gone[i] then return 2, nil, nil end
    open[i] = true
    hitX, hitY = nil, nil
    local k = lineKind(ax, ay, bx, by, true)
    if k == 2 then return 2, hitX, hitY end
    return k, nil, nil
end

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
local function north(k, x, y)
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
local function west(k, x, y)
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

function Outside.start(z, sx, sy, gx, gy, x0, y0, x2, y2, fence, gate)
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
    if not sqAt(gi, gx, gy) then
        Outside.looked, Outside.asked, Outside.why = looked, asked, "nowhere to stand there"
        return nil
    end
    return { z = z, sx = sx, sy = sy, gx = gx, gy = gy, x0 = x0, y0 = y0, x2 = x2, y2 = y2, fence = fence, gate = gate, si = si, gi = gi,
        g = { [si] = 0 }, par = {}, done = {}, hk = { 0 }, hv = { si }, hn = 1, looked = looked, asked = asked,
        odd = G.sq[sy * 100000 + sx] ~= 3 }
end
function Outside.more(q, left)
    if q.over then return true end
    local z, sx, sy, gx, gy, si, gi = q.z, q.sx, q.sy, q.gx, q.gy, q.si, q.gi
    begin(z, q.x0, q.y0, q.x2, q.y2, q.fence, q.gate)
    sqAt(si, sx, sy)
    open[si] = true
    byK = {}
    looked, asked = q.looked, q.asked
    hk, hv, hn = q.hk, q.hv, q.hn
    START = sy * 100000 + sx
    local function finish(why)
        q.over, q.why, q.looked, q.asked = true, why, looked, asked
        q.g, q.par, q.done, q.hk, q.hv = nil, nil, nil, nil, nil
        return true
    end
    local g, par, done, odd = q.g, q.par, q.done, q.odd
    local steps, floor, abs = G.steps, math.floor, math.abs
    local add = { [0] = 0, FENCE, GATE }
    local x9, y9 = OX + W, OY + H
    while hn > 0 do
        if left <= 0 then
            q.hk, q.hv, q.hn, q.looked, q.asked = hk, hv, hn, looked, asked
            return false
        end
        left = left - 1
        local i = pop()
        if not done[i] then
            done[i] = true
            if i == gi then break end
            if looked > Outside.MAX_SQUARES then return finish("too much ground to look over") end
            local row = floor((i - 1) / W)
            local x, y = OX + i - 1 - row * W, OY + row
            local k = y * 100000 + x
            local t = steps[k]
            if t == nil or odd and abs(x - sx) <= 1 and abs(y - sy) <= 1 then
                t = stepsFrom(k, x, y)
                if not missed and not (odd and abs(x - sx) <= 1 and abs(y - sy) <= 1) then steps[k] = t end
            end
            local gHere = g[i]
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
    if not done[gi] then return finish("walled in") end
    local back, m = {}, 0
    local i = gi
    while i ~= nil do
        m = m + 1
        back[m] = i
        i = par[i]
    end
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
    q.pts, q.n = pts, n
    return finish("")
end
function Outside.find(z, sx, sy, gx, gy, x0, y0, x2, y2, fence, gate)
    local q = Outside.start(z, sx, sy, gx, gy, x0, y0, x2, y2, fence, gate)
    if q == nil then return nil end
    Outside.more(q, 1000000)
    Outside.looked, Outside.asked, Outside.why = q.looked, q.asked, q.why
    if q.pts == nil then return nil end
    return q.pts, q.n
end

return Outside
