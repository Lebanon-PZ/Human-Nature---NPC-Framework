local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Look = require "HumanNature/HN_Look"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Band = require "HumanNature/HN_Band"
local Paper = require "HumanNature/HN_Paper"
local Past = require "HumanNature/HN_Past"
local Roads = require "HumanNature/HN_Roads"
local Travel = require "HumanNature/HN_Travel"
local Towns = require "HumanNature/HN_Towns"

local Spawn = {}
HN.Spawn = Spawn

Spawn.ON = true
Spawn.PRESETS = { 0, 40, 100, 200, 300, 450 }
Spawn.CUSTOM = 7
Spawn.MOST = 450
Spawn.TEST_MOST = 1500
Spawn.LEAST = 12
Spawn.COME = { 0, 0.01, 0.025, 0.06 }
Spawn.DAY_BASE, Spawn.DAY_PER = 2, 40
Spawn.SLICE_MS = 2
Spawn.SLICE_MOST = 6
Spawn.KEEP = 80
Spawn.NEAR = 900
Spawn.NEXT = { 80, 260, 3 }
Spawn.NEAR_HOUSES = { 2, 2.4, 14 }
Spawn.TOWN = { 15, 60 }
Spawn.SIZES = { { 1, 52 }, { 2, 32 }, { 3, 11 }, { 4, 5 } }
Spawn.BANDS = { { "family", 40 }, { "friends", 25 }, { "work", 20 }, { "neighbors", 15 } }
Spawn.PAIR = 0.35
Spawn.ROOMS = 16
Spawn.DEAD = 0.7
Spawn.TRIES = 8
Spawn.MISSES = 120
Spawn.WAIT_MS = 10000
Spawn.EDGE_KEEP = 300
Spawn.EDGE_TRIES = 8
Spawn.EDGE_REACH = 1500
Spawn.EDGE_STEP = 48
Spawn.CAME_HOURS = { 8, 18 }
Spawn.FAR = { 500, 1000 }
Spawn.OUTSIDE = { "Lexington", "Frankfort", "Bowling Green", "Owensboro", "Paducah", "Cincinnati", "Dayton", "Columbus", "Indianapolis",
    "Evansville", "Nashville", "Knoxville", "Huntington", "Charleston", "St. Louis" }
Spawn.KIT_FOOD = { "Base.TinnedBeans", "Base.CannedSardines", "Base.TinnedSoup", "Base.CannedCorn", "Base.CannedChili", "Base.Crisps", "Base.BeefJerky" }
Spawn.KIT_WEAPON = { "Base.BaseballBat", "Base.KitchenKnife", "Base.Hammer", "Base.Crowbar", "Base.HuntingKnife" }
Spawn.fitHook, Spawn.madeHook = nil, nil
Spawn.rollHook = nil
Spawn.count = { tries = 0, made = 0, pairs = 0, came = 0, worstMs = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function roll()
    if Spawn.rollHook ~= nil then return Spawn.rollHook() end
    return ZombRand(10000) / 10000
end
local function oneOf(list) return list[min(#list, 1 + floor(roll() * #list))] end
local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end
Spawn.grid = grid
local function loaded(x, y) return getCell():getGridSquare(floor(x), floor(y), 0) ~= nil end
local function you()
    local p = getSpecificPlayer ~= nil and getSpecificPlayer(0) or nil
    if p == nil then return nil end
    return floor(p:getX()), floor(p:getY())
end

function Spawn.state() return Store.houses("spawn") end

function Spawn.setting(key, default, n)
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    local v = sv ~= nil and sv[key] or nil
    if type(v) ~= "number" or v < 1 or v > n then return default end
    return floor(v)
end
function Spawn.startSetting() return Spawn.setting("StartPeople", 4, Spawn.CUSTOM) end
function Spawn.comeSetting() return Spawn.setting("Newcomers", 3, #Spawn.COME) end
function Spawn.want()
    local k = Spawn.startSetting()
    if k ~= Spawn.CUSTOM then return min(Spawn.MOST, Spawn.PRESETS[k]) end
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    local n = sv ~= nil and sv.StartCustom or nil
    if type(n) ~= "number" then return Spawn.PRESETS[4] end
    return max(0, min(Spawn.MOST, floor(n)))
end
function Spawn.townFor(n)
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    local k = sv ~= nil and sv.StartTown or nil
    if type(k) ~= "number" then k = Spawn.TOWN[1] end
    return floor(n * max(0, min(Spawn.TOWN[2], k)) / 100 + 0.5)
end
function Spawn.target() return max(Spawn.LEAST, Spawn.want(), HN.Custom ~= nil and HN.Custom.number(Spawn.state()) or 0) end
function Spawn.nearFor(n)
    if n <= 0 then return 0 end
    return min(Spawn.NEAR_HOUSES[3], Spawn.NEAR_HOUSES[1] + floor(sqrt(n) / Spawn.NEAR_HOUSES[2]))
end
function Spawn.nextFor(n) return min(Spawn.NEXT[3], floor(Spawn.nearFor(n) / 2)) end

function Spawn.person(x, y, z, how, as)
    local rec = { id = Store.newId() }
    Look.newLook(rec)
    if as ~= nil then as(rec) else Look.newName(rec) end
    HN.tryOnce("traits.makePerson", Traits.makePerson, rec)
    rec.x, rec.y, rec.z = floor(x), floor(y), floor(z or 0)
    rec.born = floor(getGameTime():getWorldAgeHours())
    rec.sp = how
    HN.tryOnce("needs.ensure", Needs.ensure, rec)
    Store.add(rec)
    Spawn.count.made = Spawn.count.made + 1
    if Spawn.madeHook ~= nil then HN.tryOnce("spawn.madeHook", Spawn.madeHook, rec, how) end
    return rec
end

local function draw(list)
    local all = 0
    for i = 1, #list do all = all + list[i][2] end
    local r = roll() * all
    for i = 1, #list do
        r = r - list[i][2]
        if r < 0 then return list[i][1] end
    end
    return list[#list][1]
end
function Spawn.pair(a, b, kind, now)
    Spawn.count.pairs = Spawn.count.pairs + 1
    return Band.make({ a, b }, kind, now)
end
function Spawn.kin(rec, id) return Band.kin(rec, id) end

local function give(rec, t)
    local item = instanceItem(t)
    if item == nil then return end
    local e = Carry.read(item)
    if e ~= nil and Carry.fits(rec, e) then Carry.put(rec, e) end
end
function Spawn.kit(rec)
    for _ = 1, 1 + floor(roll() * 3) do give(rec, oneOf(Spawn.KIT_FOOD)) end
    if roll() < 0.8 then give(rec, "Base.WaterBottle") end
    if roll() < 0.6 then give(rec, oneOf(Spawn.KIT_WEAPON)) end
    if roll() < 0.5 then give(rec, "Base.Bandage") end
    if roll() < 0.5 then give(rec, "Base.TinOpener") end
    Carry.touch(rec)
end

local homes = nil
local function readHomes()
    homes = {}
    for _, r in pairs(Store.records()) do
        if r.home ~= nil then homes[r.home.b] = true end
    end
end
local function taken(b)
    if homes ~= nil then return homes[b] == true end
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and r.home.b == b then return true end
    end
    return false
end
function Spawn.fit(def, px, py, keep)
    if def == nil or def:isUserDefined() or def:isHasBeenVisited() then return nil end
    local cx, cy = floor((def:getX() + def:getX2()) / 2), floor((def:getY() + def:getY2()) / 2)
    if px ~= nil and HN.dist2(cx, cy, px, py) < (keep or Spawn.KEEP) * (keep or Spawn.KEEP) then return nil end
    if loaded(cx, cy) then return nil end
    local b = def:getIDString()
    if Paper.gone()[b] ~= nil or Store.houses("real")[b] ~= nil or taken(b) then return nil end
    local h = Paper.read(def)
    if h == nil or h.bed == nil or h.n > Spawn.ROOMS or loaded(h.x, h.y) then return nil end
    if Spawn.fitHook ~= nil and HN.tryOnce("spawn.fitHook", Spawn.fitHook, h, def) == false then return nil end
    return h
end

function Spawn.buildingsIn(g, x, y, w, h)
    local out, seen, C = {}, {}, Roads.CELL
    for cy = floor(y / C), floor((y + h - 1) / C) do
        for cx = floor(x / C), floor((x + w - 1) / C) do
            local bx, by = max(x, cx * C), max(y, cy * C)
            local list = ArrayList.new()
            g:getBuildingsIntersecting(bx, by, min(x + w, (cx + 1) * C) - bx, min(y + h, (cy + 1) * C) - by, list)
            for i = 0, list:size() - 1 do
                local d = list:get(i)
                local id = d:getIDString()
                if not seen[id] then
                    seen[id] = true
                    out[#out + 1] = d
                end
            end
        end
    end
    return out
end

function Spawn.ofTown(list, sx, sy)
    local t = Towns.at(sx, sy)
    if t == nil then return list end
    local out = {}
    for i = 1, #list do
        local d = list[i]
        if Towns.at((d:getX() + d:getX2()) / 2, (d:getY() + d:getY2()) / 2) == t then out[#out + 1] = d end
    end
    return #out >= Towns.LEAST and out or list
end

local nearList = nil
local nextList = nil
function Spawn.pick(px, py, sx, sy, next, easy, from)
    local g = grid()
    if g == nil then return nil end
    local list, n = nil, 0
    if from ~= nil then
        n = #from
    elseif sx ~= nil then
        local R = Spawn.NEXT[2]
        if next and nextList == nil then nextList = Spawn.buildingsIn(g, max(0, sx - R), max(0, sy - R), R * 2, R * 2) end
        if not next and nearList == nil then nearList = Spawn.ofTown(Spawn.buildingsIn(g, max(0, sx - Spawn.NEAR), max(0, sy - Spawn.NEAR), Spawn.NEAR * 2, Spawn.NEAR * 2), sx, sy) end
        n = next and #nextList or #nearList
    else
        list = g:getBuildings()
        n = list:size()
    end
    if n == 0 then return nil end
    for _ = 1, Spawn.TRIES do
        Spawn.count.tries = Spawn.count.tries + 1
        local i = min(n - 1, floor(roll() * n))
        local def = list ~= nil and list:get(i) or (from or next and nextList or nearList)[i + 1]
        local h = Spawn.fit(def, px, py, next and Spawn.NEXT[1] or nil)
        if h ~= nil and sx ~= nil and HN.dist2(h.x, h.y, sx, sy) > (next and Spawn.NEXT[2] or Spawn.NEAR) ^ 2 then h = nil end
        if h ~= nil and (easy or roll() >= Spawn.DEAD * min(1, Roads.dead(h.x, h.y))) then return h end
    end
    return nil
end

function Spawn.settle(rec, h, now)
    local Home = HN.Home
    local s = h.bed or h
    local q = (h.bed ~= nil and Home.BED[3] or h.couch and Home.BED[2] or 0) + (h.wet and Home.WATER or 0) + (h.foody and Home.FOOD or 0) - Paper.OPEN + Towns.points(rec, s.x, s.y)
    rec.home = { b = h.b, x = s.x, y = s.y, z = s.z, q = q, at = floor(now), wet = h.wet, far = true }
    if homes ~= nil then homes[h.b] = true end
    Store.setPos(rec, s.x, s.y, s.z)
end
function Spawn.stock(rec, h, now, second)
    rec.pp = { k = "supplies", own = true, til = now, from = now, to = now, b = h.b, x = h.x, y = h.y, z = h.z, fx = rec.x, fy = rec.y, fz = rec.z,
        rooms = h.rooms, wet = h.wet, foody = h.foody, bed = h.bed, couch = h.couch, n = h.n }
    Paper.markGone(h.b, floor(now / 1440))
    local w = Paper.search(rec, rec.pp)
    if second and w ~= nil then w.looted = true end
end

local tally = nil
function Spawn.household(s, now)
    local px, py = you()
    tally = tally or Towns.tally()
    local wantNear = ((s.near or 0) < Spawn.nearFor(s.want) or (s.nearN or 0) < Spawn.townFor(s.want)) and (s.nearMiss or 0) < 5
    local next = wantNear and (s.near or 0) < Spawn.nextFor(s.want) and (s.nextMiss or 0) < 5
    local h = nil
    if wantNear then h = Spawn.pick(px, py, s.sx, s.sy, next)
    else
        local t = Towns.draw(tally, s.want, roll())
        if t ~= nil and t.defs ~= nil then h = Spawn.pick(px, py, nil, nil, nil, nil, t.defs) end
        h = h or Spawn.pick(px, py)
    end
    if h == nil and next then
        s.nextMiss = (s.nextMiss or 0) + 1
        h = Spawn.pick(px, py, s.sx, s.sy)
    end
    if h == nil then
        if wantNear then s.nearMiss = (s.nearMiss or 0) + 1 end
        return 0
    end
    local a = Spawn.person(h.x, h.y, h.z, "start")
    if not wantNear and Towns.country ~= nil and #Towns.country > 0 and roll() < Towns.outChance(a, tally, s.want, s.made) then
        h = Spawn.pick(px, py, nil, nil, nil, nil, Towns.country) or h
    end
    Spawn.settle(a, h, now)
    Spawn.stock(a, h, now, false)
    local n = HN.House ~= nil and math.min(draw(Spawn.SIZES), s.want - s.made, math.max(1, h.n)) or 1
    if n > 1 then
        local all, id = { a }, HN.House.found(a.home, a)
        for i = 2, n do
            local b = Spawn.person(h.x, h.y, h.z, "start")
            HN.House.moveIn(b, id, "love", a.id)
            b.home.wet, b.home.far = a.home.wet, a.home.far
            Store.setPos(b, a.x, a.y, a.z)
            Spawn.stock(b, h, now, true)
            all[i] = b
        end
        Band.make(all, draw(Spawn.BANDS), now)
        Spawn.count.pairs = Spawn.count.pairs + 1
    end
    s.houses = (s.houses or 0) + 1
    if wantNear then s.near, s.nearN, s.nearMiss = (s.near or 0) + 1, (s.nearN or 0) + n, nil end
    local t = Towns.at(h.x, h.y) or "country"
    tally[t] = (tally[t] or 0) + n
    HN.dlog("a household of " .. n .. " lives at " .. a.x .. "," .. a.y .. (wantNear and " (your part of the map)" or ""))
    return n
end

local seenAt = nil
local broken = false
local stocking = false
function Spawn.startStep()
    if not Spawn.ON or not RT.active or not Store.ready() then return end
    if not Towns.done and HN.tryOnce("towns.step", Towns.step, Spawn.SLICE_MS) == nil then Towns.done = true end
    local s = Spawn.state()
    if (s.done and not stocking) or broken then return end
    local t0 = getTimestampMs()
    if s.done then
        if Paper.workN == 0 then stocking = false return end
        for _ = 1, Spawn.SLICE_MOST do
            Paper.workStep()
            if Paper.workN == 0 or getTimestampMs() - t0 >= Spawn.SLICE_MS then break end
        end
        return
    end
    if HN.Auto ~= nil and HN.Auto.run ~= nil and not s.asked then return end
    local px, py = you()
    if px == nil or RT.settling() or not Towns.done then return end
    seenAt = seenAt or HN.now()
    if HN.now() - seenAt < Spawn.WAIT_MS then return end
    if s.want == nil then
        s.want, s.made, s.houses, s.near, s.sx, s.sy = Spawn.want(), 0, 0, 0, px, py
    end
    if not s.asked and s.want > Spawn.MOST then s.want = Spawn.MOST end
    local now = Places.now()
    readHomes()
    if HN.Custom ~= nil and not HN.Custom.start(s, now, t0) then
        homes = nil
        Spawn.count.worstMs = max(Spawn.count.worstMs, getTimestampMs() - t0)
        return
    end
    for _ = 1, Spawn.SLICE_MOST do
        if s.made >= s.want or (s.miss or 0) >= Spawn.MISSES then break end
        local n = HN.tryOnce("spawn.household", Spawn.household, s, now)
        if n == nil then
            broken, homes = true, nil
            HN.log("the people of this world could not be made (" .. s.made .. " of " .. s.want .. " so far); it is tried again when the world is next loaded")
            return
        elseif n == 0 then s.miss = (s.miss or 0) + 1
        else s.made, s.miss = s.made + n, 0 end
        if getTimestampMs() - t0 >= Spawn.SLICE_MS then break end
    end
    homes = nil
    Spawn.count.worstMs = max(Spawn.count.worstMs, getTimestampMs() - t0)
    Spawn.count.passes = (Spawn.count.passes or 0) + 1
    if s.made < s.want and (s.miss or 0) < Spawn.MISSES then return end
    s.done, s.day, s.miss, s.nearMiss, s.nextMiss, s.asked = true, floor(now / 1440), nil, nil, nil, nil
    tally = nil
    Towns.drop()
    nearList, nextList, homes, stocking = nil, nil, nil, true
    if HN.proof ~= nil then HN.proof("people by town", nil, Spawn.byTown()) end
    HN.log("the world has its people: " .. s.made .. " of " .. s.want .. " in " .. s.houses .. " households, " .. (s.near or 0) .. " of them in your part of the map")
    if HN.Custom ~= nil then HN.tryOnce("custom.tell", HN.Custom.tell, s) end
end

function Spawn.byTown()
    local c, l = Towns.tally(), {}
    for t, n in pairs(c) do if t ~= "country" then l[#l + 1] = { t.name, n } end end
    table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i = 1, #l do l[i] = l[i][1] .. " " .. l[i][2] end
    l[#l + 1] = "country " .. c.country
    return table.concat(l, ", ")
end

function Spawn.fill(n)
    local s = Spawn.state()
    for k in pairs(s) do s[k] = nil end
    local px, py = you()
    local most = isDebugEnabled ~= nil and isDebugEnabled() == true and Spawn.TEST_MOST or Spawn.MOST
    s.want, s.made, s.houses, s.near, s.sx, s.sy, s.asked = max(0, min(most, floor(n))), 0, 0, 0, px, py, true
    seenAt, broken, nearList, nextList, homes = HN.now() - Spawn.WAIT_MS, false, nil, nil, nil
end

local gates = {}
function Spawn.edge(px, py)
    local x0, y0, x1, y1 = Roads.bounds()
    if x0 == nil then return nil end
    local function ok(x, y) return not loaded(x, y) and (px == nil or HN.dist2(x, y, px, py) >= Spawn.EDGE_KEEP * Spawn.EDGE_KEEP) end
    if #gates >= 3 and roll() < 0.7 then
        local g = oneOf(gates)
        if ok(g[1], g[2]) then return g[1], g[2], g[3], g[4], g[5], g[6] end
    end
    local best, bestD = nil, nil
    for _ = 1, Spawn.EDGE_TRIES do
        local side, t = floor(roll() * 4), roll()
        local x, y, ix, iy
        if side == 0 then x, y, ix, iy = x0, y0 + (y1 - y0) * t, 1, 0
        elseif side == 1 then x, y, ix, iy = x1, y0 + (y1 - y0) * t, -1, 0
        elseif side == 2 then x, y, ix, iy = x0 + (x1 - x0) * t, y0, 0, 1
        else x, y, ix, iy = x0 + (x1 - x0) * t, y1, 0, -1 end
        x, y = floor(x), floor(y)
        local _, _, water = Roads.kind(x, y)
        if not water and ok(x, y) then
            local rx, ry, far = nil, nil, nil
            for d = 0, Spawn.EDGE_REACH, Spawn.EDGE_STEP do
                rx, ry = Roads.nearRoad(x + ix * d, y + iy * d, 1)
                if rx ~= nil then far = d break end
            end
            local g = { x, y, x - ix * 600, y - iy * 600, rx, ry }
            if far ~= nil and (bestD == nil or far < bestD) then best, bestD = g, far
            elseif best == nil then best = g end
        end
    end
    if best == nil then return nil end
    if bestD ~= nil and #gates < 40 then gates[#gates + 1] = best end
    return best[1], best[2], best[3], best[4], best[5], best[6]
end

function Spawn.arrive(now, as)
    local room = Spawn.MOST - Store.count() - (as == nil and HN.Custom ~= nil and HN.Custom.owed(Spawn.state()) or 0)
    if room <= 0 then return 0 end
    local px, py = you()
    local x, y, ox, oy, rx, ry = Spawn.edge(px, py)
    if x == nil then return 0 end
    local a = Spawn.person(x, y, 0, "came", as)
    if as == nil then a.from = oneOf(Spawn.OUTSIDE) end
    Spawn.kit(a)
    local n = 1
    if as == nil and room >= 2 and roll() < Spawn.PAIR and HN.Party ~= nil then
        local b = Spawn.person(x, y, 0, "came")
        local kind = draw(Spawn.BANDS)
        b.from = (kind == "family" or kind == "neighbors" or roll() < 0.6) and a.from or oneOf(Spawn.OUTSIDE)
        Spawn.kit(b)
        Spawn.pair(a, b, kind, now)
        HN.Party.join(b, a.id, "love")
        n = 2
    end
    local far = Spawn.FAR[1] + (Spawn.FAR[2] - Spawn.FAR[1]) * roll()
    local tx, ty = Travel.ahead(a, rx or x, ry or y, far, true, ox, oy, now)
    if tx == nil then
        local x0, y0, x1, y1 = Roads.bounds()
        local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        local d = max(1, sqrt(HN.dist2(x, y, mx, my)))
        tx, ty = x + (mx - x) * min(1, far / d), y + (my - y) * min(1, far / d)
    end
    Travel.arrive(a, tx, ty)
    local s = Spawn.state()
    s.came = (s.came or 0) + n
    Spawn.count.came = Spawn.count.came + n
    HN.dlog(n .. " new at the edge of the map, " .. x .. "," .. y .. (rx ~= nil and ", making for the road at " .. rx .. "," .. ry or ", no road near") .. ", from " .. tostring(a.from))
    return n
end

function Spawn.together()
    if HN.House == nil then return end
    for id, rec in pairs(Store.records()) do
        local p = rec.party
        if p ~= nil and rec.kin ~= nil and rec.kin[p.w] ~= nil and rec.hh == nil and RT.bodies[id] == nil then
            local lead = Store.get(p.w)
            if lead ~= nil and lead.home ~= nil and RT.bodies[lead.id] == nil and not loaded(lead.home.x, lead.home.y) then
                local hid = lead.hh or HN.House.found(lead.home, lead)
                HN.House.moveIn(rec, hid, "love", lead.id)
                if rec.home ~= nil then rec.home.wet, rec.home.far = lead.home.wet, lead.home.far end
                Store.setPos(rec, lead.x, lead.y, lead.z)
                return
            end
        end
    end
end

function Spawn.hour()
    if not Spawn.ON or not RT.active or not Store.ready() then return end
    local s = Spawn.state()
    if not s.done then return end
    HN.tryOnce("spawn.together", Spawn.together)
    if HN.Custom ~= nil then HN.tryOnce("custom.hour", HN.Custom.hour, s, Places.now()) end
    local rate = Spawn.COME[Spawn.comeSetting()] or 0
    if rate <= 0 then return end
    local now = Places.now()
    local day = floor(now / 1440)
    if s.day ~= day then
        s.day = day
        local target = Spawn.target()
        local gap = max(0, 1 - Store.count() / target)
        local want = rate * target * gap
        local n = floor(want)
        if roll() < want - n then n = n + 1 end
        n = min(n, Spawn.DAY_BASE + floor(target / Spawn.DAY_PER))
        s.due = nil
        if n > 0 then
            local clock = HN.hourOfDay()
            s.due = {}
            for i = 1, n do
                local at = Spawn.CAME_HOURS[1] + roll() * (Spawn.CAME_HOURS[2] - Spawn.CAME_HOURS[1])
                s.due[i] = now + floor(HN.mod(at - clock, 24) * 60)
            end
        end
    end
    if s.due ~= nil and Store.count() >= Spawn.MOST then s.due = nil end
    local due = s.due
    for i = 1, due ~= nil and #due or 0 do
        if now >= due[i] then
            local n = HN.tryOnce("spawn.arrive", Spawn.arrive, now) or 0
            if n > 0 or HN.disabled["spawn.arrive"] then
                table.remove(due, i)
                s.miss = nil
            else
                s.miss = (s.miss or 0) + 1
            end
            break
        end
    end
    if due ~= nil and #due == 0 then s.due = nil end
end

function Spawn.reset()
    seenAt, nearList, nextList, broken, homes, stocking = nil, nil, nil, false, nil, false
    tally = nil
    Towns.reset()
    for i = #gates, 1, -1 do gates[i] = nil end
end

Sched:add({ name = "spawn.start", every = 100, clock = "game", perNpc = false, minRealMs = 100,
    fn = function() Spawn.startStep() end, why = "the people of a new world, a slice of 2 ms at a time; one compare once they are made" })
Sched:onClock("hour", "spawn.hour", function() Spawn.hour() end, false)
Events.OnGameStart.Add(function() Spawn.reset() end)

return Spawn
