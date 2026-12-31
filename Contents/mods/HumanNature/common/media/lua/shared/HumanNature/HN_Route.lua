local HN = require "HumanNature/HN_Core"
local Paper = require "HumanNature/HN_Paper"
local Roads = require "HumanNature/HN_Roads"
local Travel = require "HumanNature/HN_Travel"
local Errand = require "HumanNature/HN_Errand"

local Route = {}
HN.Route = Route

Route.PAD = { scavenge = 1.35, scout = 1.1, search = 1.1, own = 1.1 }
Route.WORK = 100
Route.AFOOT = 1
Route.ROUND = 5.7
Route.SPARE = 60
Route.MOST = 60

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local cur = nil

function Route.want(ax, ay, bx, by)
    ax, ay, bx, by = floor(ax), floor(ay), floor(bx), floor(by)
    if cur ~= nil and cur.bx == bx and cur.by == by and HN.dist2(cur.ax, cur.ay, ax, ay) <= 400 then return cur end
    cur = { ax = ax, ay = ay, bx = bx, by = by, job = Roads.plan(ax, ay, bx, by) }
    return cur
end
function Route.step()
    local w = cur
    if w == nil or w.done then return true end
    if not Roads.work(w.job, Route.WORK) then return false end
    w.path, w.len, w.road, w.straight, w.done, w.job = w.job.path, w.job.len, w.job.road, w.job.straight, true, nil
    return true
end
function Route.forget() cur = nil end

function Route.speed(rec) return max(0.1, Travel.perMinute() * Travel.SHARE * (rec ~= nil and Travel.pace(rec) or Route.AFOOT)) end

local function walks(hour) return not Paper.isNight(hour) end
function Route.walked(now, mins, hour)
    local n, t = 0, 0
    while t < mins do
        local h = HN.mod(hour + t / 60, 24)
        local step = min(mins - t, (floor(h + 1e-6) + 1 - h) * 60)
        if step < 0.01 then step = 0.01 end
        if walks(h + 1e-6) then n = n + step end
        t = t + step
    end
    return n
end
function Route.takes(mins, hour)
    local n, t = 0, 0
    while n < mins and t < 60 * 1440 do
        local h = HN.mod(hour + t / 60, 24)
        local step = max(0.01, (floor(h + 1e-6) + 1 - h) * 60)
        if walks(h + 1e-6) then
            if n + step >= mins then return t + mins - n end
            n = n + step
        end
        t = t + step
    end
    return t
end

function Route.along(path, tiles)
    local x, y = path[1], path[2]
    for i = 3, #path, 2 do
        local d = sqrt(HN.dist2(x, y, path[i], path[i + 1]))
        if d >= tiles then
            local t = d > 0 and tiles / d or 0
            return x + (path[i] - x) * t, y + (path[i + 1] - y) * t, (i - 1) / 2
        end
        tiles, x, y = tiles - d, path[i], path[i + 1]
    end
    return x, y, floor(#path / 2)
end

local function theirs(way, rec, kind, gone, now)
    local anHour = 60 * Route.speed(rec)
    local pad = kind == "scavenge" and way.len / anHour * Errand.SIDE * Errand.STOP or 0
    local out = Errand.way(rec, way.len, now, false, 1)
    local r = { mins = out + pad, eta = now + out + pad, len = way.len, look = 0 }
    if gone == nil then r.there = true return r end
    r.back = now + gone
    local home = Errand.way(rec, way.len, now + r.mins, true, 1)
    r.stay = floor(gone - r.mins - home - Errand.spare(home))
    r.there = r.stay > 0
    if r.there then r.leave = r.eta + r.stay return r end
    r.stay = nil
    local lo, hi, at = 0, way.len, 0
    for _ = 1, 10 do
        local d = (lo + hi) / 2
        local a = Errand.way(rec, d, now, false, 1)
        local b = Errand.way(rec, d, now + a, true, 1)
        if a + b + Errand.spare(b) <= gone then lo, at = d, a else hi = d end
    end
    r.tx, r.ty, r.ti = Route.along(way.path, lo)
    r.turn = now + at
    return r
end
function Route.sum(way, rec, kind, gone, now, hour, r9)
    if way == nil or not way.done then return nil end
    if rec ~= nil then return theirs(way, rec, kind, gone, now) end
    hour = hour or HN.hourOfDay()
    local v = Route.speed(rec) / (Route.PAD[kind] or 1.1)
    local need = way.len / v
    local r = { mins = Route.takes(need, hour), len = way.len }
    r.eta = now + r.mins
    if gone == nil then r.there = true return r end
    local half = Route.walked(now, max(60, gone - Route.SPARE), hour) / 2
    r.back = now + gone
    r.there = need <= half
    if r.there then
        local home = Route.takes(need, HN.mod(hour + r.mins / 60, 24))
        r.stay = max(0, gone - r.mins - home - Route.SPARE)
        r.look = (r9 or 0) * Route.ROUND / v
        r.leave = r.eta + r.stay
    else
        r.tx, r.ty, r.ti = Route.along(way.path, half * v)
        r.turn = now + Route.takes(half, hour)
    end
    return r
end

function Route.keep(path)
    local n = floor(#path / 2)
    local every, out = max(1, math.ceil(n / Route.MOST)), {}
    for i = 1, n, every do out[#out + 1], out[#out + 2] = floor(path[i * 2 - 1]), floor(path[i * 2]) end
    if out[#out - 1] ~= floor(path[n * 2 - 1]) or out[#out] ~= floor(path[n * 2]) then out[#out + 1], out[#out + 2] = floor(path[n * 2 - 1]), floor(path[n * 2]) end
    return out
end

return Route
