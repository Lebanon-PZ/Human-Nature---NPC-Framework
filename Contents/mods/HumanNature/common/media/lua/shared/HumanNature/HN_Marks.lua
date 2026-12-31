local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local News = require "HumanNature/HN_News"

local Marks = {}
HN.Marks = Marks

Marks.MOST = 120
Marks.SAME = 40
Marks.GONE = 0.08
Marks.FAINT = 0.55
Marks.JOIN = 38
Marks.STICK = 1.3
Marks.SIZE = { 24, 44 }
Marks.ZOOM = { 0.25, 4 }
Marks.LIST = 6
Marks.WENT = 10 * 1440
Marks.KINDS = { food = true, bare = true, thick = true, lives = true, seen = true, dead = true, went = true, place = true }
Marks.PLACE = { 8 * 1440, 16 * 1440 }
Marks.PLACE_SAME = 12
Marks.CHECK = 0.5
Marks.READ = {
    boarded = 1, broken = 1, dead = 1,
    looted = 2, busy = 2, still = 2, back = 2,
}
Marks.PROOF = { boarded = "boarded", broken = "smashed", back = "back" }
Marks.BAD = { thick = true }
Marks.rev = 0

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

local function mine(key)
    local all = Store.houses("marks")
    if all[key] == nil then all[key] = { n = 0, l = {} } end
    return all[key]
end
function Marks.of(key) return mine(key).l end
local function touched() Marks.rev = Marks.rev + 1 end
Marks.touch = touched

function Marks.belief(m, now)
    if m.k == "went" then return 0.5 ^ (max(0, now - m.at) / Marks.WENT) end
    if m.k == "place" then return 0.5 ^ (max(0, now - m.at) / Marks.PLACE[m.lk == 2 and 2 or 1]) end
    return News.belief({ k = m.k, at = m.at, sure = m.sure }, now)
end
function Marks.stale(m, now) return not m.goal and not m.f and m.k ~= "went" and m.k ~= "dead" and Marks.belief(m, now) < Marks.CHECK end
local function reads(p)
    if p.rd == nil then return nil end
    local out = {}
    for i = 1, #p.rd do
        local r = Marks.READ[p.rd[i]]
        if r ~= nil and #out < 3 and r <= (p.lk == 2 and 2 or 1) and (Marks.PROOF[p.rd[i]] == nil or p[Marks.PROOF[p.rd[i]]] == true) then out[#out + 1] = p.rd[i] end
    end
    return out[1] ~= nil and out or nil
end
function Marks.ink(m, now)
    if m.goal then return 1 end
    if m.f then return Marks.FAINT end
    return max(Marks.FAINT, min(1, 0.25 + Marks.belief(m, now)))
end

function Marks.tidy(key, now)
    local l, n = Marks.of(key), 0
    for i = #l, 1, -1 do
        if Marks.belief(l[i], now) < Marks.GONE then table.remove(l, i) n = n + 1 end
    end
    while #l > Marks.MOST do
        local w = 1
        for i = 2, #l do if l[i].at < l[w].at then w = i end end
        table.remove(l, w)
        n = n + 1
    end
    if n > 0 then touched() end
    return n
end

local AGAINST = { food = "bare", bare = "food", thick = "went", went = "thick" }
function Marks.add(key, p, by, now)
    if p == nil or p.f or p.x == nil or not Marks.KINDS[p.k] then return nil end
    now = now or Places.now()
    local all = mine(key)
    local near = p.k == "place" and Marks.PLACE_SAME or Marks.SAME
    local l, at, S2 = all.l, floor(p.lk == 2 and p.rat or p.at or now), near * near
    for i = #l, 1, -1 do
        local m = l[i]
        if HN.dist2(m.x, m.y, p.x, p.y) <= S2 then
            if m.k == p.k and (p.k ~= "dead" or m.wn == p.wn) then
                if m.lk == 2 and p.lk == 1 and not m.f and not Marks.stale(m, now) then return nil end
                if m.at > at and not (p.lk == 2 and m.lk == 1) or m.at == at and not m.f and m.by == nil and (m.lk or 0) >= (p.lk or 0) then return nil end
                table.remove(l, i)
            elseif m.k == AGAINST[p.k] and not m.f and (p.k ~= "went" or by == nil) then
                if m.at > at then return nil end
                if m.k == "went" then table.remove(l, i) else m.f = true end
            end
        end
    end
    all.n = all.n + 1
    local m = { id = all.n, k = p.k, x = floor(p.x), y = floor(p.y), at = at, by = by, n = p.n, wn = p.wn, sure = p.sure, lk = p.lk, rd = reads(p), nv = p.nv and true or nil }
    l[#l + 1] = m
    if #l > Marks.MOST then Marks.tidy(key, now) end
    touched()
    return m
end
function Marks.get(key, id)
    local l = Marks.of(key)
    for i = 1, #l do if l[i].id == id then return l[i], i end end
    return nil
end
function Marks.cross(key, id)
    local m = Marks.get(key, id)
    if m == nil then return false end
    m.f = not m.f and true or nil
    touched()
    return true
end
function Marks.rub(key, id)
    local m, i = Marks.get(key, id)
    if m == nil then return false end
    table.remove(Marks.of(key), i)
    touched()
    return true
end

function Marks.size(scale)
    local Z, S = Marks.ZOOM, Marks.SIZE
    local t = (math.log(max(scale, 0.0001)) - math.log(Z[1])) / (math.log(Z[2]) - math.log(Z[1]))
    return S[1] + (S[2] - S[1]) * max(0, min(1, t))
end

local function join(a, b)
    local n = a.n + b.n
    a.sx, a.sy = (a.sx * a.n + b.sx * b.n) / n, (a.sy * a.n + b.sy * b.n) / n
    for i = 1, b.n do a[a.n + i] = b[i] end
    a.n = n
end
function Marks.clump(l, was)
    local out, now, J = {}, {}, Marks.JOIN
    local function near(c, sx, sy, id)
        local lim = was ~= nil and was[id] ~= nil and was[id] == was[c[1].id] and J * Marks.STICK or J
        local dx, dy = c.sx - sx, c.sy - sy
        local d = dx * dx + dy * dy
        return d <= lim * lim and d or nil
    end
    for i = 1, #l do
        local m, best, bd = l[i], nil, nil
        for j = 1, #out do
            local d = near(out[j], m.sx, m.sy, m.id)
            if d ~= nil and (bd == nil or d < bd) then best, bd = out[j], d end
        end
        if best ~= nil then join(best, { n = 1, m, sx = m.sx, sy = m.sy }) else out[#out + 1] = { n = 1, m, sx = m.sx, sy = m.sy } end
    end
    local again, turns = true, 0
    while again and turns < 6 do
        again, turns = false, turns + 1
        for i = #out, 2, -1 do
            for j = 1, i - 1 do
                if near(out[j], out[i].sx, out[i].sy, out[i][1].id) ~= nil then
                    join(out[j], out[i])
                    table.remove(out, i)
                    again = true
                    break
                end
            end
        end
    end
    for i = 1, #out do
        local c = out[i]
        c.bad = false
        for j = 1, c.n do
            now[c[j].id] = i
            if Marks.BAD[c[j].k] and not c[j].f then c.bad = true end
        end
    end
    return out, now
end

return Marks
