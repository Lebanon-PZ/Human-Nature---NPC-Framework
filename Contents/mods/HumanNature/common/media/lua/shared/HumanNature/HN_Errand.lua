local HN = require "HumanNature/HN_Core"
local Needs = require "HumanNature/HN_Needs"
local Dice = require "HumanNature/HN_Dice"
local Paper = require "HumanNature/HN_Paper"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local News = require "HumanNature/HN_News"
local Travel = require "HumanNature/HN_Travel"
local Stock = require "HumanNature/HN_Stock"
local Mission = require "HumanNature/HN_Mission"

local Errand = {}
HN.Errand = Errand

Errand.ROADS = 1.35
Errand.SPARE = 90
Errand.MEAL = 150
Errand.UP = 7.5
Errand.R = 120
Errand.LEAST = 180
Errand.SIDE = 0.35
Errand.SIDE_R = 60
Errand.SIDE_MIN = 120
Errand.SIDE_BAG = 0.6
Errand.FULL = 0.9
Errand.AGAIN = 180
Errand.READS = 25
Errand.STOP = 100
Errand.FEAR = 40
Errand.NERVE, Errand.WARY = 0.4, 0.3
Errand.HURT, Errand.THICK, Errand.CALM = 3, 14, 0.6
Errand.WANT = {
    food = { rooms = { "kitchen", "pantry", "grocery", "gigamart", "restaurant", "diner", "conveniencestore", "cornerstore", "gasstore", "bakery" }, kind = "food" },
    water = { rooms = { "kitchen", "grocery", "gigamart", "conveniencestore", "cornerstore", "gasstore" }, kind = "water" },
    meds = { rooms = { "pharmacy", "medical", "hospital", "dentist", "bathroom" }, kind = "care", best = 4 },
    arms = { rooms = { "gunstore", "gunstorage", "armysurplus", "police", "army" }, kind = "arms", words = { "Bullets", "Shells", "Clip", "AmmoBox" } },
    tools = { rooms = { "toolstore", "garage", "shed", "mechanic", "carsupply", "gardenstore", "warehouse", "farmstorage" },
        words = { "Hammer", "Saw", "Screwdriver", "Crowbar", "Wrench", "Axe", "Shovel", "Nails", "Screws", "DuctTape", "BlowTorch", "WeldingMask", "Pliers" } },
    mats = { rooms = { "garage", "shed", "toolstore", "warehouse", "storageunit", "storage", "factory", "gardenstore" },
        words = { "Plank", "Nails", "Screws", "Log", "Rope", "SheetMetal", "SmallSheetMetal", "MetalPipe", "MetalBar", "Hinge", "Doorknob", "Wire", "Glue", "DuctTape", "Tarp", "Sheet" } },
    clothes = { rooms = { "bedroom", "closet", "clothing", "clothes", "laundry", "sporting", "armysurplus" }, class = "Clothing" },
}
Errand.WANT.care = Errand.WANT.meds
Mission.LIMITS = true

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function dist(ax, ay, bx, by) return sqrt(HN.dist2(ax, ay, bx, by)) end
local function here(rec) return HN.RT.bodies[rec.id] ~= nil end

function Errand.way(rec, tiles, from, home, ratio)
    local anHour = 60 * max(0.1, Travel.perMinute() * Travel.SHARE * Travel.pace(rec))
    local left, t = tiles * (ratio or Errand.ROADS), 0
    local hour0 = HN.hourOfDay() + (from - Places.now()) / 60
    for _ = 1, 400 do
        if left <= 0 then break end
        local h = hour0 + t / 60
        h = h - floor(h / 24) * 24
        if (Paper.isNight(h) or h < Errand.UP) and not (home and left <= Travel.HOMING * Errand.ROADS) then
            t = t + 60
        else
            t = t + 60 * min(1, left / anHour)
            left = left - anHour
        end
    end
    return t
end
function Errand.spare(back) return Errand.SPARE + (back > 240 and Errand.MEAL or 0) end
function Errand.reach(rec, gone, now)
    now = now or Places.now()
    local lo, hi = 0, 6000
    for _ = 1, 8 do
        local d = (lo + hi) / 2
        local out = Errand.way(rec, d, now)
        local back = Errand.way(rec, d, now + out, true)
        if out + back + Errand.spare(back) <= gone then lo = d else hi = d end
    end
    return floor(lo)
end
local function ends(m) return m.at + m.gone end
function Errand.left(m, rec, now)
    if rec.home == nil then return 0 end
    local back = Errand.way(rec, dist(rec.x, rec.y, rec.home.x, rec.home.y), now, true, m.ratio)
    return ends(m) - now - Errand.spare(back) - back
end

function Errand.route(rec, x, y, o)
    o = o or {}
    return { rec = rec, o = o, road = HN.Roads.plan(rec.x, rec.y, x, y), at = Places.now() }
end
function Errand.work(j, n)
    if j.done then return true end
    if not HN.Roads.work(j.road, n) then return false end
    local rec, o = j.rec, j.o
    j.path, j.len = j.road.path, j.road.len
    j.there = floor(Errand.way(rec, j.len, j.at, false, 1))
    local anHour = 60 * max(0.1, Travel.perMinute() * Travel.SHARE * Travel.pace(rec))
    j.pad = o.kind == "scavenge" and floor(j.len / anHour * Errand.SIDE * Errand.STOP) or 0
    j.back = floor(Errand.way(rec, j.len, j.at + j.there + j.pad + (o.stay or 0), true, 1))
    j.stay = floor(o.stay or 0)
    j.spare = Errand.spare(j.back)
    j.total = j.there + j.pad + j.stay + j.back + j.spare
    if o.gone ~= nil then
        j.time = floor(o.gone - (j.there + j.back + j.spare))
        j.ok = j.time > 0
        if not j.ok then
            local lo, hi = 0, j.len
            for _ = 1, 8 do
                local d = (lo + hi) / 2
                local out = Errand.way(rec, d, j.at, false, 1)
                local back = Errand.way(rec, d, j.at + out, true, 1)
                if out + back + Errand.spare(back) <= o.gone then lo = d else hi = d end
            end
            local p, left = j.path, lo
            for i = 3, #p, 2 do
                local d = dist(p[i - 2], p[i - 1], p[i], p[i + 1])
                if left <= d or i == #p - 1 then
                    local t = d > 0 and min(1, left / d) or 0
                    j.turn = { x = floor(p[i - 2] + (p[i] - p[i - 2]) * t), y = floor(p[i - 1] + (p[i + 1] - p[i - 1]) * t), i = (i + 1) / 2 }
                    break
                end
                left = left - d
            end
        end
    end
    j.road, j.rec, j.done = nil, nil, true
    return true
end

local start = Mission.start
Mission.start = function(kind, recs, o)
    if o == nil or o.gone == nil then return start(kind, recs, o) end
    if (o.focus or o.want) ~= nil and Errand.WANT[o.focus or o.want] == nil then return nil, "focus" end
    local p = {}
    for k, v in pairs(o) do p[k] = v end
    p.focus = o.focus or o.want
    p.gone = max(Errand.LEAST, floor(o.gone))
    p.area = max(10, floor(o.r or Errand.R))
    p.r = kind ~= "scavenge" and p.area or nil
    return start(kind, recs, p)
end
Mission.startHook = function(m, _, o, now)
    if o.gone == nil then return end
    m.gone, m.r, m.focus, m.want, m.look, m.looked, m.side = o.gone, o.area, o.focus, o.focus, o.look, 0, 0
    m.due = floor(now + o.gone)
end
local hook = Mission.startHook
Mission.startHook = function(m, recs, o, now)
    m.hp = {}
    for i = 1, #recs do m.hp[i] = recs[i].hp ~= nil and floor(HN.Health.overall(recs[i], now)) or 100 end
    hook(m, recs, o, now)
end

local function named(n, words)
    for i = 1, #words do if string.find(n, words[i], 1, true) ~= nil then return true end end
    return false
end
function Errand.is(want, e, item)
    local W = Errand.WANT[want]
    if W == nil or e == nil then return false end
    if W.class ~= nil then return item ~= nil and instanceof(item, W.class) end
    if W.kind ~= nil and HN.Commons.kind(e) == W.kind then return true end
    return W.words ~= nil and named(tostring(e.t), W.words)
end
local would = Stock.would
Stock.would = function(rec, st, item)
    local e, v = would(rec, st, item)
    local m = rec.mis ~= nil and Mission.of(rec) or nil
    if m == nil or m.focus == nil then return e, v end
    if e ~= nil then
        if Errand.is(m.focus, e, item) then v = v + 100 end
        return e, v
    end
    local x = Carry.read(item)
    if x.cap ~= nil or not Errand.is(m.focus, x, item) or not Carry.fits(rec, x) then return nil end
    if instanceof(item, "Food") and (HN.Pack.rotten(x, Needs.now()) or Places.riskyFood(item)) then return nil end
    return x, 100
end
local function rooms(f, want)
    local W = Errand.WANT[want]
    for i = 1, f.rooms ~= nil and #f.rooms or 0 do if named(f.rooms[i], W.rooms) then return true end end
    return false
end
function Errand.house(m, rec, x, y, r)
    local function near(f) return HN.dist2(f.cx, f.cy, x, y) <= r * r end
    if m.focus ~= nil then
        local h, d = Paper.house(rec, "supplies", { reads = Errand.READS, ok = function(f) return near(f) and rooms(f, m.focus) end })
        if h then return h, d end
    end
    return Paper.house(rec, "supplies", { reads = Errand.READS, ok = near })
end

local function laden(rec)
    local l = Carry.limit(rec)
    return l > 0 and Carry.load(rec) / l or 1
end
local function each(m, fn)
    local l = Mission.people(m)
    for i = 1, #l do if not fn(l[i]) then return false end end
    return true
end
local function into(m, rec, h, d, now)
    HN.log(Paper.goTo(rec, "supplies", h, d, now))
    m.looked = m.looked + 1
end

local function aside(m, rec, now, left)
    if m.k ~= "scavenge" or m.look == false or laden(rec) >= Errand.SIDE_BAG or Dice.next01(rec, "errand.side") >= Errand.SIDE then return end
    local on = Errand.way(rec, dist(rec.x, rec.y, m.x, m.y), now, false, m.ratio)
    local back = Errand.way(rec, dist(m.x, m.y, rec.home.x, rec.home.y), now + on, true, m.ratio)
    local spare = ends(m) - now - Errand.spare(back) - on - back
    if spare < Errand.SIDE_MIN and spare > 0 or left < Errand.SIDE_MIN then return end
    local h, d = Errand.house(m, rec, rec.x, rec.y, Errand.SIDE_R)
    if h then
        into(m, rec, h, d, now)
        m.side = m.side + 1
    end
end
local function about(m, rec, now, left)
    if m.k == "scavenge" then
        if each(m, function(r) return laden(r) >= Errand.FULL end) then m.early = "full" Mission.recall(m, now, "full") return end
        if laden(rec) >= Errand.FULL then return end
        if left < Errand.SIDE_MIN then Mission.recall(m, now, "time") return end
        local h, d = Errand.house(m, rec, m.x, m.y, m.r)
        if h then
            into(m, rec, h, d, now)
        elseif h == nil and each(m, function(r) return r.pp == nil end) then
            News.note(rec, "bare", m.x, m.y)
            Mission.recall(m, now, "bare")
        end
        return
    end
    if m.k ~= "scout" or left < Errand.AGAIN or not each(m, function(r) return r.tv ~= nil and r.tv.st == "stay" and r.pp == nil and not Needs.asleep(r) end) then return end
    m.n = (m.n or 0) + 1
    local via = Mission.ring(m.x, m.y, m.r * (m.n - floor(m.n / 2) * 2 == 1 and 0.5 or 0.9), m.n * 0.6)
    each(m, function(r) if not here(r) then Mission.go(m, r, m.x, m.y, via, nil, now) end return true end)
end

function Errand.nerve(rec)
    return max(12, Errand.FEAR + (HN.Traits.personality(rec, "nerve") - 50) * Errand.NERVE - (HN.Traits.personality(rec, "caution") - 50) * Errand.WARY)
end
function Errand.fright(m, rec, now)
    local v, was = (m.fear or 0) * Errand.CALM, 100
    for i = 1, #m.who do if m.who[i] == rec.id and m.hp ~= nil then was = m.hp[i] or 100 end end
    local h = rec.home
    if h == nil or HN.dist2(rec.x, rec.y, h.x, h.y) > Travel.KNOWN * Travel.KNOWN then v = v + Errand.THICK * HN.Happen.thick(rec.x, rec.y, now) end
    m.fear = floor(v)
    return v + Errand.HURT * (rec.hp ~= nil and max(0, was - HN.Health.overall(rec, now)) or 0)
end
Mission.hourHook = function(m, rec, now)
    if (m.st ~= "back" or m.loop) and rec.x ~= nil and Errand.fright(m, rec, now) >= Errand.nerve(rec) then
        HN.log(HN.Store.fullName(rec) .. " has had enough, and goes home")
        m.early = Errand.nerve(rec) <= (m.fear or 0) and "danger" or "hurt"
        Mission.recall(m, now, "danger")
        return true
    end
    if m.gone == nil then return false end
    if m.st == "back" then return false end
    local tv = rec.tv
    if m.ratio == nil and m.st == "out" and tv ~= nil and tv.path ~= nil and tv.len ~= nil and rec.home ~= nil then
        local d = dist(rec.home.x, rec.home.y, m.x, m.y)
        local L, p = 0, tv.path
        for i = 3, #p, 2 do
            L = L + dist(p[i - 2], p[i - 1], p[i], p[i + 1])
            if HN.dist2(p[i], p[i + 1], m.x, m.y) <= (m.r + 40) ^ 2 then break end
        end
        m.ratio = d > 60 and max(1.05, min(3, floor(L / max(30, d - (m.k == "scavenge" and 0 or m.r)) * 100) / 100)) or Errand.ROADS
    end
    if m.st == "there" then m.reached = true end
    local left = Errand.left(m, rec, now)
    local later = Errand.left(m, rec, now + 60)
    m.soon = min(left, Errand.left(m, rec, now + 180)) <= 60 or nil
    if min(left, later) <= 0 then
        HN.log(HN.Store.fullName(rec) .. (m.reached and " has to start for home" or " will not get there in time, and turns back"))
        if not m.reached then m.short = true end
        Mission.recall(m, now, "time")
        return true
    end
    if rec.pp ~= nil or here(rec) or Needs.asleep(rec) or Paper.isNight(HN.hourOfDay()) or rec.tv == nil then return false end
    if m.st == "out" then
        if rec.tv.st == "go" and not rec.tv.near then aside(m, rec, now, left) end
    elseif rec.tv.st == "stay" then
        about(m, rec, now, left)
    end
    return false
end
function Mission.extend(m, minutes, now)
    now = now or Places.now()
    if m == nil or m.st == "back" and not m.loop or m.gone == nil then return false, "back" end
    local l = Mission.people(m)
    for i = 1, #l do
        if laden(l[i]) >= Errand.FULL then return false, "full" end
        if max(Needs.level(l[i], "hunger"), Needs.level(l[i], "thirst")) >= 2 or l[i].hp ~= nil and HN.Health.overall(l[i], now) < Mission.HP then return false, "need" end
    end
    m.gone = m.gone + max(0, floor(minutes))
    m.due = floor(ends(m))
    if m.st == "there" then
        m.til = ends(m)
        for i = 1, #l do if l[i].tv ~= nil and l[i].tv.mis == m.id and l[i].tv.st == "stay" then l[i].tv.til = m.til end end
    end
    return true
end
function Mission.reach(rec, gone) return floor(Errand.reach(rec, gone) * Errand.ROADS) end
function Mission.way(rec, x, y)
    if HN.dist2(rec.x, rec.y, x, y) > 300 * 300 then return nil end
    local j = HN.Roads.plan(rec.x, rec.y, x, y)
    for _ = 1, 6 do if HN.Roads.work(j, 200) then return floor(j.len) end end
    return nil
end

Mission.onChange(function(what, m)
    if what ~= "there" or m.gone == nil then return end
    m.reached = true
    m.til = ends(m)
end)
local consider = Paper.consider
Paper.consider = function(rec, p, now, hour)
    local m = rec.mis ~= nil and Mission.of(rec) or nil
    if m ~= nil and m.sent then return false end
    return consider(rec, p, now, hour)
end

return Errand
