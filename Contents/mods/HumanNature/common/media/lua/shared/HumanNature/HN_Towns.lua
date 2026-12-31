local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Thread = require "HumanNature/HN_Thread"

local Towns = {}
HN.Towns = Towns

Towns.SQ = 128
Towns.DENSE = 8
Towns.LEAST = 12
Towns.NAME_R = 400
Towns.APART = 500
Towns.COUNTRY = 0.25
Towns.POINTS = 8
Towns.SAMPLE = 12
Towns.LOOKS = 40
Towns.NATURE = { loner = 0.5, caution = 0.2, trust = -0.15, ambition = -0.25 }
Towns.SURE = 6
Towns.LAND = 30
Towns.JOBS = { "farm", "ranch", "lumber", "forest", "ranger", "fisher", "arborist", "treetrim", "hunter", "trapper" }

Towns.done = false
Towns.list = {}
Towns.country = nil
Towns.countryN = 0
Towns.count = { homes = 0, passes = 0, worstMs = 0 }

local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min
local sq = {}
local at = 0
local function key(gx, gy) return (gx + 5000) * 10000 + gy + 5000 end
local function square(x, y) return floor(x / Towns.SQ), floor(y / Towns.SQ) end

function Towns.reset()
    Towns.done, Towns.list, Towns.country, Towns.countryN = false, {}, nil, 0
    Towns.count = { homes = 0, passes = 0, worstMs = 0 }
    sq, at = {}, 0
end

local function names()
    local out = {}
    local function add(name, x, y)
        if type(x) ~= "number" or type(y) ~= "number" or x == 0 and y == 0 then return end
        for i = 1, #out do if HN.dist2(x, y, out[i].x, out[i].y) < Towns.APART * Towns.APART then return end end
        out[#out + 1] = { name = name, x = x, y = y }
    end
    local known = HN.Air ~= nil and HN.Air.TOWNS or {}
    for i = 1, #known do add(known[i][1], known[i][2], known[i][3]) end
    HN.tryOnce("towns.files", function()
        local dirs = getMapDirectoryTable ~= nil and getMapDirectoryTable() or {}
        for _, dir in pairs(dirs) do
            local info = getMapInfo(dir)
            if info ~= nil then add(tostring(info.title or dir), info.zoomX, info.zoomY) end
        end
    end)
    return out
end

local function sort()
    local built = {}
    for _, s in pairs(sq) do
        local n = 0
        for dx = -1, 1 do for dy = -1, 1 do
            local o = sq[key(s.gx + dx, s.gy + dy)]
            if o ~= nil then n = n + o.n end
        end end
        if n >= Towns.DENSE then s.built = true built[#built + 1] = s end
    end
    table.sort(built, function(a, b) if a.gx ~= b.gx then return a.gx < b.gx end return a.gy < b.gy end)
    local marks, list = names(), {}
    for i = 1, #built do
        if built[i].place == nil then
            local place, n = { built[i] }, 0
            built[i].place = true
            local k = 1
            while k <= #place do
                local s = place[k]
                n = n + s.n
                for dx = -1, 1 do for dy = -1, 1 do
                    local o = sq[key(s.gx + dx, s.gy + dy)]
                    if o ~= nil and o.built and o.place == nil then o.place = true place[#place + 1] = o end
                end end
                k = k + 1
            end
            if n >= Towns.LEAST then
                local here = {}
                for m = 1, #marks do
                    local best = nil
                    for j = 1, #place do
                        local d = HN.dist2((place[j].gx + 0.5) * Towns.SQ, (place[j].gy + 0.5) * Towns.SQ, marks[m].x, marks[m].y)
                        if best == nil or d < best then best = d end
                    end
                    if best <= Towns.NAME_R * Towns.NAME_R then here[#here + 1] = { name = marks[m].name, x = marks[m].x, y = marks[m].y, n = 0, defs = {} } end
                end
                if #here == 0 then here[1] = { name = "a place with no name", x = (place[1].gx + 0.5) * Towns.SQ, y = (place[1].gy + 0.5) * Towns.SQ, n = 0, defs = {} } end
                for j = 1, #place do
                    local s, t, best = place[j], nil, nil
                    for m = 1, #here do
                        local d = HN.dist2((s.gx + 0.5) * Towns.SQ, (s.gy + 0.5) * Towns.SQ, here[m].x, here[m].y)
                        if best == nil or d < best then t, best = here[m], d end
                    end
                    s.t = t
                    t.n = t.n + s.n
                    for q = 1, #s.defs do t.defs[#t.defs + 1] = s.defs[q] end
                end
                for m = 1, #here do if here[m].n > 0 then list[#list + 1] = here[m] end end
            end
        end
    end
    Towns.list, Towns.country = list, {}
    for _, s in pairs(sq) do
        if s.t == nil then for q = 1, #s.defs do Towns.country[#Towns.country + 1] = s.defs[q] end end
        s.defs, s.built, s.place = nil, nil, nil
    end
    Towns.countryN = #Towns.country
    for i = 1, #list do
        local t, sum, n = list[i], 0, 0
        local d = max(1, floor(#t.defs / Towns.SAMPLE))
        for q = 1, #t.defs, d do sum, n = sum + min(1, HN.Roads.dead(t.defs[q]:getX(), t.defs[q]:getY())), n + 1 end
        t.w = sqrt(t.n) * (1 - HN.Spawn.DEAD * sum / n)
    end
end

function Towns.step(ms)
    if Towns.done then return true end
    local g = HN.Spawn.grid()
    if g == nil then return false end
    local t0 = getTimestampMs()
    local list = g:getBuildings()
    local n = list:size()
    Towns.count.passes = Towns.count.passes + 1
    while at < n do
        for _ = 1, min(Towns.LOOKS, n - at) do
            local def = list:get(at)
            at = at + 1
            if def ~= nil and def:isResidential() and not def:isUserDefined() then
                local gx, gy = square((def:getX() + def:getX2()) / 2, (def:getY() + def:getY2()) / 2)
                local k = key(gx, gy)
                local s = sq[k]
                if s == nil then s = { gx = gx, gy = gy, n = 0, defs = {} } sq[k] = s end
                s.n = s.n + 1
                s.defs[s.n] = def
                Towns.count.homes = Towns.count.homes + 1
            end
        end
        if getTimestampMs() - t0 >= ms then break end
    end
    if at >= n then
        sort()
        Towns.done = true
        HN.log("the map has " .. #Towns.list .. " towns, and " .. Towns.countryN .. " homes out of town (" .. Towns.count.homes .. " homes in all)")
    end
    Towns.count.worstMs = max(Towns.count.worstMs, getTimestampMs() - t0)
    return Towns.done
end
function Towns.drop()
    Towns.country = nil
    for i = 1, #Towns.list do Towns.list[i].defs = nil end
end

function Towns.at(x, y)
    local gx, gy = square(x, y)
    local s = sq[key(gx, gy)]
    return s ~= nil and s.t or nil
end

function Towns.tally()
    local c = { country = 0 }
    for _, r in pairs(Store.records()) do
        local h = r.home or r
        if h.x ~= nil then
            local t = Towns.at(h.x, h.y) or "country"
            c[t] = (c[t] or 0) + 1
        end
    end
    return c
end
function Towns.want(t, n)
    local all = 0
    for i = 1, #Towns.list do all = all + Towns.list[i].w end
    if all <= 0 then return 0 end
    return n * (1 - Towns.COUNTRY) * t.w / all
end
function Towns.draw(c, n, r)
    local all, list = 0, Towns.list
    local short = {}
    for i = 1, #list do
        short[i] = max(0, Towns.want(list[i], n) - (c[list[i]] or 0))
        all = all + short[i]
    end
    if all <= 0 then return nil end
    r = r * all
    for i = 1, #list do
        r = r - short[i]
        if r < 0 then return list[i] end
    end
    return list[#list]
end
function Towns.outChance(rec, c, want, made)
    if want <= made then return 0 end
    local p = max(0, want * Towns.COUNTRY - c.country) / (want - made)
    return min(1, p * Towns.lean(rec))
end

local function sum(rec)
    local v = 0
    for k, w in pairs(Towns.NATURE) do v = v + (Traits.personality(rec, k) - 50) * w end
    local job = string.lower(tostring(rec.prof or ""))
    for i = 1, #Towns.JOBS do if string.find(job, Towns.JOBS[i], 1, true) ~= nil then v = v + Towns.LAND break end end
    return v
end
function Towns.leaning(rec)
    local ids = HN.House ~= nil and rec.hh ~= nil and HN.House.members(rec.hh) or nil
    if ids == nil or #ids < 2 then return sum(rec) end
    local v, n = 0, 0
    for i = 1, #ids do
        local r = type(ids[i]) == "table" and ids[i] or Store.get(ids[i])
        if r ~= nil then v, n = v + sum(r), n + 1 end
    end
    return n > 0 and v / n or sum(rec)
end
function Towns.lean(rec) return 2 ^ max(-2, min(2, Towns.leaning(rec) / 20)) end
function Towns.points(rec, x, y)
    if not Towns.done or #Towns.list == 0 then return 0 end
    local v = max(-1, min(1, Towns.leaning(rec) / 40)) * Towns.POINTS
    return max(0, Towns.at(x, y) == nil and v or -v)
end

local function chose(out) return function(c)
    local h = c.rec.home
    if h == nil or not Towns.done or #Towns.list == 0 then return false end
    return (Towns.at(h.x, h.y) == nil) == out and Towns.leaning(c.rec) * (out and 1 or -1) >= Towns.SURE
end end
Thread.facts["they.country"] = chose(true)
Thread.facts["they.town"] = chose(false)
local function wrong(k) return function(c)
    local M = HN.Moving
    local all = M ~= nil and M.people(c.rec) or nil
    if all == nil then return false end
    local _, why = M.wrong(c.rec, all)
    return why == k
end end
Thread.facts["house.crowded"] = wrong("crowd")
Thread.facts["house.dry"] = wrong("dry")
Thread.facts["house.leaving"] = function(c) return c.rec.mv ~= nil end

return Towns
