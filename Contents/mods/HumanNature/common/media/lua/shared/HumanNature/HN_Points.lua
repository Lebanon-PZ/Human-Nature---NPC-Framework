-- HN_Points.lua (v0.3.48, bases-plan.md B13): the places a module says people go to.
--
-- (Joe, 2026-12-25: "Points you put down along with the build, saved with the module, so survivors know where
-- to stand, sit, guard, cook, store their stuff and farm. Each point has a kind.") A module that is placed
-- brings its points along. When it stands (nothing of it is a plan any more), they become marks of the base
-- like those you set by hand (HN_Base parts), so there is one kind of mark and one way to take it away:
--   guard   a guard post that looks the way the point looks          (HN_Watch)
--   store   the cupboard or crate there: what it was for, or the first kind of thing the base has no store for
--   farm    a garden: beds are dug there                             (HN_Farm)
--   cook    the stove or fire there is where they cook               (Points.like, HN_Cook)
--   stand   somebody with nothing to do stands there for a while     (the goal "spot")
--   sit     the same, sitting: in the chair that is there, else on the ground
-- There is no limit on how many a module brings.
--
-- Saved: base.mods = { { k = module, t = the way it was turned, x, y, z, g = its set of plans, pts = its points,
-- until they are given out } }. A mark has f = "N": the way they look. All numbers are Joe's to change.
--
-- Call rate: one compare a second; when a plan is gone, a pass over the modules still being built. The goal's
-- score when somebody thinks anyway; without such marks a look at an empty list.
--
-- Game calls: those of HN_Places and HN_Goals; AnimSets idle/HN_HumanSitGround.xml (the player's own way to sit).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Ghost = require "HumanNature/HN_Ghost"
local Build = require "HumanNature/HN_Build"
local Work = require "HumanNature/HN_Work"
local Module = require "HumanNature/HN_Module"
local Copy = require "HumanNature/HN_Copy"
local Walk = require "HumanNature/HN_Walk"

local Points = {}
HN.Points = Points

Points.SCORE = 5             -- over doing nothing, under everything there is to do
Points.DAY = { 6, 23 }
Points.STAY_S = { 60, 180 }  -- seconds at one of them
Points.REST_MIN = { 15, 60 } -- game minutes till the next one
Points.COOK_R = 2            -- a stove this near to a cooking place
Points.SIT_VAR = "HNSitGround"
Points.LACKS = { false, "tools", "mats", "meds", "clothes", "arms", "ammo" } -- (false: food)
Points.DIR = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }
Points.who = {}              -- "x y z" -> whose it is just now
local function key(p) return p.x .. " " .. p.y .. " " .. p.z end

-- A module was placed: remember it, and its points.
function Points.placed(id, m, t, x, y, z, g)
    local base, p = Base.get(id), m.faces[t]
    if base == nil or p == nil then return end
    local pts = {}
    for i = 1, #p.stand do
        local q = p.stand[i]
        if m.mine then pts[#pts + 1] = { a = q[3], x = x + q[1], y = y + q[2], z = z + (q.z or 0), f = q.face, s = q.object } end
    end
    base.mods = base.mods or {}
    base.mods[#base.mods + 1] = { k = m.key, t = t, x = x, y = y, z = z, g = g, pts = #pts > 0 and pts or nil }
end

local function add(base, p) base.parts = base.parts or {} base.parts[#base.parts + 1] = p end
local PART = { guard = "post", stand = "stand", sit = "sit", cook = "cook" }
-- Its points become marks. How many.
function Points.give(id, base, mod)
    local n, g = 0, 1
    for i = 1, base.parts ~= nil and #base.parts or 0 do if (base.parts[i].g or 0) >= g then g = base.parts[i].g + 1 end end
    for i = 1, #mod.pts do
        local q = mod.pts[i]
        if q.a == "store" then
            local sq = getCell():getGridSquare(q.x, q.y, q.z)
            if Base.partAt(base, "store", q.x, q.y, q.z) == nil and sq ~= nil and Places.onSquare(sq, "larder", nil) ~= nil then
                local s = q.s
                if s == nil then for k = 1, #Points.LACKS do local v = Points.LACKS[k] or nil if s == nil and #Base.parts(base, "store", v) == 0 then s = v or "food" end end end
                if s == "food" then s = nil elseif s == nil then s = "mats" end
                if s ~= nil or #Base.parts(base, "store") == 0 then add(base, { k = "store", s = s, x = q.x, y = q.y, z = q.z }) n = n + 1 end
            end
        elseif q.a == "farm" then
            add(base, { k = "garden", g = g, x = q.x, y = q.y, x2 = q.x, y2 = q.y, z = q.z })
            n = n + 1
        elseif PART[q.a] ~= nil and Base.partAt(base, PART[q.a], q.x, q.y, q.z) == nil then
            add(base, { k = PART[q.a], x = q.x, y = q.y, z = q.z, f = q.f })
            n = n + 1
        end
    end
    mod.pts = nil
    HN.log("it stands: " .. mod.k .. ", " .. n .. " places marked in " .. tostring(base.n))
    Base.touch(id)
    return n
end
-- Anything of it there?
local function stands(mod)
    local m = Module.find(mod.k)
    local p = m ~= nil and m.faces[mod.t] or nil
    if p == nil then return nil end
    for i = 1, #p.steps do
        local s = p.steps[i]
        local sq = getCell():getGridSquare(mod.x + s.x, mod.y + s.y, mod.z + s.z)
        if Build.stands(s.thing.id, s.f, mod.x + s.x, mod.y + s.y, mod.z + s.z) ~= nil then return true end
        if sq == nil and s.z == 0 then return nil end -- (nobody is there to see: later)
    end
    return false
end
local seen = nil
function Points.step()
    if seen == Ghost.n then return end
    seen = Ghost.n
    for id, base in pairs(Base.all()) do
        for i = base.mods ~= nil and #base.mods or 0, 1, -1 do
            local mod = base.mods[i]
            if mod.pts ~= nil and not Ghost.set(mod.g) then
                local s = stands(mod)
                if s then Points.give(id, base, mod) elseif s == false then table.remove(base.mods, i) end -- (its plans were taken away, nothing was built)
            end
        end
    end
end
local step = Work.step
Work.step = function(now)
    step(now)
    HN.tryOnce("points.step", Points.step)
end

-- Cooking: a stove by a cooking place comes before any other they know.
Places.likeHook = function(rec, k, p, d2)
    if k ~= "stove" or rec.home == nil then return nil end
    local _, base = Watch.base(rec)
    local l = base ~= nil and base.parts ~= nil and Base.parts(base, "cook") or nil
    for i = 1, l ~= nil and #l or 0 do
        if l[i].z == p.z and HN.dist2(l[i].x, l[i].y, p.x, p.y) <= Points.COOK_R * Points.COOK_R then return d2 / 1000000 end
    end
    return nil
end

---------------------------------------------------------------------------
-- Nothing to do: somewhere to stand or to sit
---------------------------------------------------------------------------

local function chair(p)
    local sq = getCell():getGridSquare(p.x, p.y, p.z)
    local o = sq ~= nil and Places.onSquare(sq, "bed") or nil
    return o ~= nil and Places.restRank(o) == 1 and o or nil
end
Points.chair = chair
local function pick(rec, base, x, y)
    local best, bestD = nil, nil
    for i = 1, #base.parts do
        local p = base.parts[i]
        if (p.k == "stand" or p.k == "sit") and (Points.who[key(p)] == nil or Points.who[key(p)] == rec.id) and rec.spotWas ~= key(p) then
            local d = HN.dist2(x, y, p.x, p.y) + math.abs(p.z - math.floor(rec.z or 0)) * 100
            if bestD == nil or d < bestD then best, bestD = p, d end
        end
    end
    return best
end
Points.pick = pick
function Points.score(rec, st, nowMin, x, y)
    if rec.home == nil or rec.party ~= nil or st == nil or st.asleep or Store.houseCount("base") == 0 then return 0 end
    if rec.gNo ~= nil and rec.gNo.spot ~= nil and nowMin < rec.gNo.spot then return 0 end
    local h = HN.hourOfDay()
    if h < Points.DAY[1] or h >= Points.DAY[2] then return 0 end
    local _, base = Watch.base(rec)
    if base == nil or base.parts == nil or pick(rec, base, x, y) == nil then return 0 end
    return Points.SCORE
end
local function up(g)
    if g.at ~= nil and Points.who[key(g.at)] == g.who then Points.who[key(g.at)] = nil end
    local b = g.sat
    g.sat = nil
    if b ~= nil and HN.RT.bodies[g.who] == b then
        b:setVariable(Points.SIT_VAR, false)
        b:setVariable(Goals.SIT_VAR, false)
        if g.fromX ~= nil then Goals.place(b, g.fromX, g.fromY) end
    end
    g.fromX, g.there = nil, nil
end
function Points.own(body, rec, st, g, now)
    local _, base = Watch.base(rec)
    if base == nil or base.parts == nil then up(g) return "has no place to be" end
    g.who = rec.id
    if g.at == nil then g.at = pick(rec, base, body:getX(), body:getY()) end
    local p = g.at
    local still = false
    for i = 1, #base.parts do if base.parts[i] == p then still = true end end
    if p == nil or not still then up(g) return "finds no place to be" end
    Points.who[key(p)] = rec.id
    local seat = p.k == "sit" and chair(p) or nil
    if g.there == nil then
        local tx, ty = p.x, p.y
        if seat ~= nil then tx, ty = Places.standBeside(p.x, p.y, p.z, body:getX(), body:getY()) end
        local how = tx == nil and "no" or Work.to(body, rec, st, g, tx, ty, p.z, 0.8, now)
        if how == "way" then return nil end
        if how == "no" then
            rec.spotWas, rec.gNo = key(p), rec.gNo or {}
            rec.gNo.spot = Places.now() + Points.REST_MIN[1]
            up(g)
            return "can't get to where they wanted to be"
        end
        g.there = now
        g.till = now + ZombRand(Points.STAY_S[1], Points.STAY_S[2]) * 1000
        local d = Points.DIR[p.f or "S"]
        if p.k == "sit" then
            g.sat = body
            if seat ~= nil then
                g.fromX, g.fromY = body:getX(), body:getY()
                Goals.place(body, p.x + 0.5, p.y + 0.5)
                local ax, ay = Goals.facing(seat)
                d = { ax, ay }
            end
            body:faceLocationF(body:getX() + d[1] * 3, body:getY() + d[2] * 3)
            body:setVariable(seat ~= nil and Goals.SIT_VAR or Points.SIT_VAR, true)
            HN.log(Store.fullName(rec) .. " sits down for a while")
        else
            if p.f ~= nil then body:faceLocationF(body:getX() + d[1] * 3, body:getY() + d[2] * 3) end
            HN.log(Store.fullName(rec) .. " stands about for a while")
        end
        return nil
    end
    if now < g.till then return nil end
    rec.spotWas, rec.gNo = key(p), rec.gNo or {}
    rec.gNo.spot = Places.now() + ZombRand(Points.REST_MIN[1], Points.REST_MIN[2])
    up(g)
    return "has been about long enough"
end
Goals.add({
    name = "spot", kind = "spot", word = "somewhere to be", keep = 1,
    score = Points.score, own = Points.own, ownStop = up,
    setOut = function() return "has nothing to do, and goes to stand or sit somewhere" end,
})

return Points
