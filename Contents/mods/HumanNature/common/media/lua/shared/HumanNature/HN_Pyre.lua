local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Meal = require "HumanNature/HN_Meal"
local Talk = require "HumanNature/HN_Talk"
local Fire = require "HumanNature/HN_Fire"
local Happen = require "HumanNature/HN_Happen"
local Cull = require "HumanNature/HN_Cull"
local Bury = require "HumanNature/HN_Bury"

local Pyre = {}
HN.Pyre = Pyre

Pyre.ON = true
Pyre.R = 22
Pyre.SCAN = 170
Pyre.SCAN_MIN = 120
Pyre.CLEAR, Pyre.WIDE = 4, 6
Pyre.FROM, Pyre.TO = 9, 28
Pyre.LOOK = 500
Pyre.FRESH = 3
Pyre.HANDS, Pyre.TRIPS = 2, 6
Pyre.MOST, Pyre.LEAST = 12, 3
Pyre.FIRES = 3
Pyre.BAD = 3
Pyre.SCORE = { pile = 15, burn = 29, ready = 28, watch = 93, away = 95 }
Pyre.DAY = { 7, 18 }
Pyre.HP = 60
Pyre.PETROL = 0.1
Pyre.LITRE = 1
Pyre.WATER = 1.5
Pyre.TICKS = { pour = 110, douse = 50 }
Pyre.POST = 4.5
Pyre.CALL, Pyre.LOST = 3, 9
Pyre.REACH = 30
Pyre.LONGEST_MS = 120000
Pyre.LONGEST = 6
Pyre.NEAR = 33
Pyre.LEAVE = 45
Pyre.REST_MIN = 120
Pyre.seen, Pyre.watch, Pyre.lost, Pyre.finding = {}, {}, {}, {}
Pyre.count = { piled = 0, lit = 0, doused = 0, out = 0, lost = 0, paper = 0 }
Stock.PULL.petrol, Stock.WORDS.petrol, Stock.ENOUGH.petrol = 0.3, "petrol", 1
Stock.KINDS[#Stock.KINDS + 1] = "petrol"

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function all() return Store.houses("pyres") end
local function day() local h = HN.hourOfDay() return h >= Pyre.DAY[1] and h < Pyre.DAY[2] end
local function rest(rec, what, min) rec.gNo = rec.gNo or {} rec.gNo[what] = Places.now() + min end
local function resting(rec, what, nowMin) return rec.gNo ~= nil and rec.gNo[what] ~= nil and nowMin < rec.gNo[what] end
local function square(x, y) return getCell():getGridSquare(x, y, 0) end
local function say(rec, body, st, key) if not Goals.urgent(st) then Talk.say(rec.id, body, Talk.wording("land." .. key, Talk.manner(rec, st))) end end
local function burning(sq) return sq ~= nil and sq:has(IsoFlagType.burning) == true end

local function fit(rec, st)
    return rec.home ~= nil and not rec.home.far and st ~= nil and not st.asleep and (rec.party == nil or rec.party.lost ~= nil) and Health.overall(rec) >= Pyre.HP and not HN.Form.bad(rec)
        and Needs.level(rec, "hunger") <= 1 and Needs.level(rec, "thirst") <= 1 and Needs.level(rec, "fatigue") <= 2 and Cull.out[rec.home.b] == nil
end

local function natural(sq, by)
    local f = sq:getFloor()
    local t = f ~= nil and f:getTextureName() or nil
    if t == nil then return false end
    local n = tonumber((string.match(t, "^blends_natural_01_(%d+)$")))
    if n ~= nil then return n < 64 and HN.mod(n, 16) < 8 end
    n = tonumber((string.match(t, "^fencing_burnt_01_(%d+)$")))
    return n ~= nil and n >= 24 and n <= 31 and (by or sq:has(IsoFlagType.burntOut) == true)
end
function Pyre.why(sq, by)
    if not sq:isOutside() then return "indoors" end
    if sq:HasTree() then return "tree" end
    if not sq:isFree(false) then return "not free" end
    if sq:getSpecialObjects():size() > 0 or sq:getGenerator() ~= nil then return "something built" end
    if sq:getWorldObjects():size() > 0 then return "things lying there" end
    local l = sq:getObjects()
    for i = 0, l:size() - 1 do if (l:get(i):getContainerCount() or 0) > 0 then return "a container" end end
    if SFarmingSystem ~= nil and SFarmingSystem.instance:getLuaObjectAt(sq:getX(), sq:getY(), 0) ~= nil then return "crops" end
    if not natural(sq, by) then return "floor" end
    if sq:has(IsoFlagType.vegitation) then return "plants" end
    return nil
end
local RING = { floor = 3, plants = 2 }
Pyre.looked = 0
function Pyre.safe(x, y, wide, known)
    local clear, far = Pyre.CLEAR + (wide or 0), Pyre.WIDE + (wide or 0)
    for dx = -far, far do
        for dy = -far, far do
            local sq, k = nil, (x + dx) * 100000 + y + dy
            local c = known ~= nil and known[k] or nil
            if c == nil then
                sq = square(x + dx, y + dy)
                Pyre.looked = Pyre.looked + 1
                if sq == nil then return false, "not all of it is loaded" end
                c = (sq:isInARoom() or not sq:isOutside()) and 1 or sq:isVehicleIntersecting() and 2 or 0
                if known ~= nil then known[k] = c end
            end
            if c == 1 then return false, "a building is too near", x + dx, y + dy, far end
            if c == 2 then return false, "a car is too near", x + dx, y + dy, far end
            local m = math.max(math.abs(dx), math.abs(dy))
            local what, by = nil, m <= (wide or 0)
            if m <= clear then
                if known ~= nil and not by then what = known[-k] end
                if what == nil then
                    sq = sq or square(x + dx, y + dy)
                    what = Pyre.why(sq, by) or false
                    if known ~= nil and not by then known[-k] = what end
                end
                if what == false then what = nil end
            end
            local r = what ~= nil and (RING[what] or Pyre.CLEAR) + (wide or 0) or -1
            if m <= r then
                local f = what == "floor" and (sq or square(x + dx, y + dy)):getFloor() or nil
                return false, "something near it could catch (" .. what .. (f ~= nil and " " .. tostring(f:getTextureName()) or "") .. " at " .. (x + dx) .. "," .. (y + dy) .. ")", x + dx, y + dy, r
            end
        end
    end
    for _, g in ipairs(Bury.graves()) do if math.abs(g.x - x) <= far and math.abs(g.y - y) <= far then return false, "a grave is too near" end end
    return true
end
function Pyre.dump(rec)
    if HN.Zone == nil or HN.Base == nil or HN.Watch == nil or HN.Watch.base == nil or HN.Base.parts == nil then return nil end
    local id, base = HN.Watch.base(rec)
    return id ~= nil and base ~= nil and base.parts ~= nil and HN.Base.parts(base, "dump")[1] or nil
end
local function spared(d)
    if not d:isZombie() then return true end
    local md = d:hasModData() and d:getModData() or nil
    return md ~= nil and (md.HNDead ~= nil or md.HNYou ~= nil) or Bury.keeps(d)
end
local function sparedNear(x, y)
    for dx = -3, 3 do
        for dy = -3, 3 do
            local sq = square(x + dx, y + dy)
            local l = sq ~= nil and sq:getDeadBodys() or nil
            for i = 0, l ~= nil and l:size() - 1 or -1 do if spared(l:get(i)) then return x + dx, y + dy end end
        end
    end
    return nil
end
function Pyre.others(x, y, b, r)
    for k, q in pairs(all()) do if k ~= b and q.x ~= nil and math.abs(q.x - x) <= r and math.abs(q.y - y) <= r then return true end end
    return false
end
function Pyre.alight(x, y)
    for _, q in pairs(all()) do if q.lit ~= nil and math.abs(q.x - x) <= 3 and math.abs(q.y - y) <= 3 then return true end end
    return false
end
local STEPS = {}
for dx = -Pyre.TO, Pyre.TO do
    for dy = -Pyre.TO, Pyre.TO do
        local r = dx * dx + dy * dy
        if r >= Pyre.FROM * Pyre.FROM and r <= Pyre.TO * Pyre.TO then STEPS[#STEPS + 1] = { dx, dy, r } end
    end
end
table.sort(STEPS, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
function Pyre.place(rec)
    local b, t = rec.home.b, all()
    if t[b] ~= nil and t[b].lit ~= nil then return t[b] end
    local d = HN.tryOnce("pyre.dump", Pyre.dump, rec)
    if d ~= nil and d.z == 0 then
        if t[b] == nil or t[b].x ~= d.x or t[b].y ~= d.y then t[b] = { x = d.x, y = d.y, dump = true } end
        return t[b]
    end
    local p = t[b]
    if p ~= nil and p.x ~= nil and not p.dump then
        if (p.n or 0) > 0 or p.lit ~= nil or p.seen ~= nil and Places.now() - p.seen < Pyre.SCAN_MIN or square(p.x, p.y) == nil then return p end
        p.seen = Places.now()
        if Pyre.safe(p.x, p.y) then return p end
        t[b], p = nil, nil
    end
    if p ~= nil and p.no ~= nil and Places.now() < p.no then return nil end
    if Pyre.finding[b] == nil then Pyre.finding[b] = { x = rec.home.x, y = rec.home.y, i = 0, no = {}, known = {} } end
    return nil, "looking"
end
function Pyre.search(b)
    local f, t = Pyre.finding[b], all()
    local upTo, asked, from = Pyre.looked + Pyre.LOOK, 0, getTimestampMs()
    while Pyre.looked < upTo and asked < Pyre.LOOK and getTimestampMs() - from < 1 do
        f.i, asked = f.i + 1, asked + 1
        local o = STEPS[f.i]
        if o == nil then
            Pyre.finding[b] = nil
            t[b] = { no = Places.now() + 1440 }
            return
        end
        local x, y = f.x + o[1], f.y + o[2]
        if not f.no[x * 100000 + y] and not Pyre.others(x, y, b, Pyre.WIDE) then
            local ok, _, wx, wy, r = Pyre.safe(x, y, nil, f.known)
            if ok then
                wx, wy = sparedNear(x, y)
                Pyre.looked = Pyre.looked + 49
                ok, r = wx == nil, 3
            end
            if ok then
                Pyre.finding[b] = nil
                t[b] = { x = x, y = y, n = 0 }
                return
            end
            if wx ~= nil then for ax = wx - r, wx + r do for ay = wy - r, wy + r do f.no[ax * 100000 + ay] = true end end end
        end
    end
end

function Pyre.risen(z) if z:isReanimatedPlayer() then z:getModData().HNYou = true end end
Events.OnZombieDead.Add(function(z) HN.tryOnce("pyre.you", Pyre.risen, z) end)
function Pyre.takes(d)
    if d:isAnimal() or spared(d) then return false end
    if getGameTime():getWorldAgeHours() - d:getDeathTime() < Pyre.FRESH then return false end
    for _, q in pairs(Bury.drag) do if q.dead == d then return false end end
    local you = getSpecificPlayer(0)
    return not (you ~= nil and you:isDraggingCorpse() and HN.dist2(you:getX(), you:getY(), d:getX(), d:getY()) <= 9)
end
local function bodyOn(sq, b)
    local l = sq ~= nil and sq:getDeadBodys() or nil
    if l == nil or l:size() == 0 or burning(sq) or Pyre.others(sq:getX(), sq:getY(), b, 1) then return nil end
    for i = 0, l:size() - 1 do if Pyre.takes(l:get(i)) then return l:get(i) end end
    return nil
end
function Pyre.pile(p)
    local n, ok, sqs = 0, true, {}
    local r = p.dump and 1 or 0
    for dx = -r, r do
        for dy = -r, r do
            local sq = square(p.x + dx, p.y + dy)
            local l = sq ~= nil and sq:getDeadBodys() or nil
            local here = l ~= nil and l:size() or 0
            for i = 0, here - 1 do
                local d = l:get(i)
                if not d:isAnimal() and spared(d) then ok = false end
            end
            if here > 0 then n = n + here sqs[#sqs + 1] = { p.x + dx, p.y + dy, here } end
        end
    end
    table.sort(sqs, function(a, b) return a[3] > b[3] end)
    while #sqs > Pyre.FIRES do table.remove(sqs) end
    return n, ok, sqs
end
function Pyre.scan(rec)
    local b, h, w = rec.home.b, rec.home, Pyre.R * 2 + 1
    local s = Pyre.seen[b]
    if s == nil then s = { list = {}, i = 0 } Pyre.seen[b] = s end
    if s.i == 0 then
        if s.at ~= nil and Places.now() - s.at < Pyre.SCAN_MIN then return false end
        s.new = {}
    end
    local p = all()[b]
    for _ = 1, Pyre.SCAN do
        local x, y = h.x - Pyre.R + HN.mod(s.i, w), h.y - Pyre.R + floor(s.i / w)
        if not (p ~= nil and p.x == x and p.y == y) and bodyOn(square(x, y), b) ~= nil then s.new[#s.new + 1] = { x = x, y = y } end
        s.i = s.i + 1
        if s.i >= w * w then
            s.list, s.new, s.i, s.at = s.new, nil, 0, Places.now()
            if p ~= nil and p.dump and p.lit == nil then
                local d = HN.tryOnce("pyre.dump", Pyre.dump, rec)
                if d == nil or d.x ~= p.x or d.y ~= p.y then all()[b], p = nil, nil end
            end
            if p ~= nil and p.x ~= nil and p.lit == nil and square(p.x, p.y) ~= nil then p.n = Pyre.pile(p) end
            if #s.list > 0 then for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and r.home ~= nil and r.home.b == b then Goals.news(id) end end end
            return true
        end
    end
    return true
end

local function hands(b, not_)
    local n = 0
    for id in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walk[id]
        if id ~= not_ and r ~= nil and r.home ~= nil and r.home.b == b and st ~= nil and st.goal ~= nil and st.goal.name == "pile" then n = n + 1 end
    end
    return n
end
Goals.add({
    name = "pile", word = "the dead", keep = 5, restMin = Pyre.REST_MIN,
    score = function(rec, st, nowMin, x, y)
        if not Pyre.ON or not fit(rec, st) or not day() or resting(rec, "pile", nowMin) then return 0 end
        local s, p = Pyre.seen[rec.home.b], all()[rec.home.b]
        local g = st.goal
        local busy = Bury.drag[rec.id] ~= nil or g ~= nil and g.name == "pile" and g.q ~= nil
        if s == nil or #s.list == 0 and not busy or Pyre.finding[rec.home.b] ~= nil or p ~= nil and (p.lit ~= nil or p.dump or (p.n or 0) >= Pyre.MOST or p.no ~= nil and nowMin < p.no) or HN.dist2(x, y, rec.home.x, rec.home.y) > 1600 then return 0 end
        if hands(rec.home.b, rec.id) >= Pyre.HANDS then return 0 end
        return math.max(0, Pyre.SCORE.pile + math.min(4, #s.list) - HN.Weather.putOff(rec, st) / 2)
    end,
    setOut = function() return "clears away the dead zombies" end,
    own = function(body, rec, st, g, now)
        g.who = rec.id
        local function over(text, min)
            Bury.drag[rec.id] = nil
            rest(rec, "pile", min or 60)
            for _, m in ipairs(Cull.household(rec.home.b)) do if m.rec.id ~= rec.id then Goals.news(m.rec.id) end end
            return name(rec) .. " " .. text
        end
        local b, s = rec.home.b, Pyre.seen[rec.home.b]
        local p, why = Pyre.place(rec)
        if why == "looking" then return over("thinks about where to pile the dead", 1) end
        if p == nil then return over("finds no safe place to pile the dead", 720) end
        if p.dump then return over("leaves the dead to whoever sees to the dump") end
        if p.lit ~= nil then return over("keeps clear of the fire") end
        if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.SAFE_R) then return over("leaves the dead lying: a zombie is about", 30) end
        if not day() then return over("leaves the rest for tomorrow") end
        local d = Bury.drag[rec.id]
        if d ~= nil then
            if g.sx == nil then g.sx, g.sy = Places.standBeside(p.x, p.y, 0, body:getX(), body:getY()) end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == false then return over("can't get to the pile", 240) end
            if there == nil then return nil end
            local sq = square(p.x, p.y)
            if d.dead:getSquare() ~= nil and sq ~= nil then Bury.move(d.dead, sq, p.x + 0.5, p.y + 0.5) end
            Bury.drag[rec.id], g.sx = nil, nil
            p.n = Pyre.pile(p)
            g.trips = (g.trips or 0) + 1
            Pyre.count.piled = Pyre.count.piled + 1
            HN.log(name(rec) .. " puts a body on the pile (" .. p.n .. " there)")
            if g.trips >= Pyre.TRIPS or p.n >= Pyre.MOST then return over("has carried enough for now") end
            return nil
        end
        if g.q == nil then
            local best = nil
            for i = 1, s ~= nil and #s.list or 0 do
                local v = HN.dist2(body:getX(), body:getY(), s.list[i].x, s.list[i].y)
                if best == nil or v < best then best, g.q, g.qi = v, s.list[i], i end
            end
            if g.q == nil then return over("has cleared away the dead", 30) end
            table.remove(s.list, g.qi)
        end
        local dead = bodyOn(square(g.q.x, g.q.y), b)
        if dead == nil then g.q = nil return nil end
        local sx, sy = Places.standBeside(g.q.x, g.q.y, 0, body:getX(), body:getY())
        local there = false
        if sx ~= nil then there = Cull.to(body, rec, st, g, sx, sy, 0, 1.7) end
        if there == nil then return nil end
        if there == false then g.q = nil return nil end
        Bury.drag[rec.id] = { body = body, dead = dead, e = { x = g.q.x, y = g.q.y, z = 0 }, at = now }
        g.q = nil
        return nil
    end,
    ownStop = function(g) if g.who ~= nil then Bury.drag[g.who] = nil end g.sx = nil end,
})

local readHook = Carry.readHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if Pyre.ON and e.t == "Base.Extinguisher" then e.ex = item:getCurrentUses() end
end
local function wet(e) return (e.ft == "Water" or e.ft == "TaintedWater") and (e.fl or 0) > 0 end
function Pyre.water(rec)
    local l, ex = 0, 0
    Carry.best(rec, function(e) if wet(e) then l = l + e.fl elseif (e.ex or 0) > 0 then ex = ex + e.ex end return nil end)
    return l + ex + 0.0001
end
local function shows(rec) return Carry.best(rec, function(e) if (e.ex or 0) > 0 then return 100 end return wet(e) and e.fl or nil end) end
function Pyre.spend(rec)
    local x = Carry.best(rec, function(e) return (e.ex or 0) > 0 and 1 or nil end)
    if x ~= nil then x.ex = x.ex - 1 x.u = x.ex Carry.touch(rec) return true end
    if Pyre.water(rec) < 1 then return false end
    local left = Pyre.LITRE
    for _ = 1, 12 do
        local e = left > 0.001 and Carry.best(rec, function(q) return wet(q) and q.fl or nil end) or nil
        if e == nil then break end
        local n = math.min(left, e.fl)
        e.fl, left = e.fl - n, left - n
        if e.fl < 0.005 then e.fl, e.ft, e.fp = nil, nil, nil end
    end
    Carry.touch(rec)
    return true
end
function Pyre.petrol(rec) return Carry.best(rec, function(e) return e.ft == "Petrol" and (e.fl or 0) >= Pyre.PETROL and e.fl or nil end) end

local function lightFor(rec)
    local l = Fire.means(rec).light
    if l ~= nil then return l, rec end
    for _, m in ipairs(Cull.household(rec.home.b)) do
        l = Fire.means(m.rec).light
        if l ~= nil then return l, m.rec end
    end
    return nil
end
local function inReach(p)
    local you = getSpecificPlayer(0)
    return you == nil or HN.dist2(you:getX(), you:getY(), p.x, p.y) <= Pyre.NEAR * Pyre.NEAR
end
function Pyre.pick(b, lighter, no)
    local best, bestV = nil, nil
    for _, m in ipairs(Cull.household(b)) do
        local w = Pyre.water(m.rec)
        if w >= Pyre.WATER and not (no ~= nil and no[m.rec.id]) and fit(m.rec, m.st) and not Goals.urgent(m.st) and HN.dist2(m.body:getX(), m.body:getY(), m.rec.home.x, m.rec.home.y) <= 1600 then
            local v = math.min(w, 6) - (m.rec.id == lighter and 100 or 0)
            if bestV == nil or v > bestV then best, bestV = m.rec, v end
        end
    end
    return best
end

function Pyre.ready(rec, p)
    local n, ok, sqs = Pyre.pile(p)
    p.n = n
    if n < Pyre.LEAST then return nil, "too few" end
    if not ok then return nil, "somebody lies there who is not to be burnt" end
    local w = p.dump and 1 or 0
    local good, why = Pyre.safe(p.x, p.y, w)
    if not good then return nil, why, true end
    for dx = -3 - w, 3 + w do
        for dy = -3 - w, 3 + w do
            if math.max(math.abs(dx), math.abs(dy)) > w then
                local sq = square(p.x + dx, p.y + dy)
                if sq ~= nil and sq:getDeadBodys():size() > 0 then return nil, "a body lies beside it", true, true end
            end
        end
    end
    return sqs
end
local function near(p, but, r)
    local you = getSpecificPlayer(0)
    if you ~= nil and HN.dist2(you:getX(), you:getY(), p.x + 0.5, p.y + 0.5) <= r * r then return true end
    for id, b in pairs(HN.RT.bodies) do if id ~= but and HN.dist2(b:getX(), b:getY(), p.x + 0.5, p.y + 0.5) <= r * r then return true end end
    return false
end
function Pyre.light(p, sqs)
    local any = false
    for i = 1, #sqs do
        local sq = square(sqs[i][1], sqs[i][2])
        if sq ~= nil then
            IsoFireManager.StartFire(getCell(), sq, true, 100, 700)
            any = any or burning(sq)
        end
    end
    if not any then return false end
    p.lit = { at = Places.now(), sq = sqs }
    p.litMs, p.stuck = HN.now(), nil
    Pyre.count.lit = Pyre.count.lit + 1
    return true
end

function Pyre.wait(rec, st, nowMin, x, y)
    if not Pyre.ON or not fit(rec, st) then return "not fit for it" end
    if not day() then return "it is dark" end
    if resting(rec, "burn", nowMin) then return "tried a while ago" end
    local b = rec.home.b
    local p, s, w = all()[b], Pyre.seen[b], Pyre.watch[b]
    if p == nil or p.x == nil then return "no pile" end
    if Pyre.alight(p.x, p.y) then return "it burns" end
    if HN.dist2(x, y, rec.home.x, rec.home.y) > 1600 then return "too far from home" end
    if w ~= nil and w.lighter ~= rec.id then return "somebody else is at it" end
    if not p.dump and (p.n or 0) < Pyre.LEAST then return "too few on it" end
    if not p.dump and (p.n or 0) < Pyre.MOST and s ~= nil and #s.list > 0 then return "more to fetch" end
    if hands(b) > 0 then return "somebody still carries" end
    if Pyre.petrol(rec) == nil then return "no petrol" end
    if not inReach(p) then return "you are too far off" end
    if lightFor(rec) == nil then return "no light" end
    return nil
end
Pyre.STUCK = { { "water", "water" }, { "not to be burnt", "spared" }, { "too near", "place" }, { "catch", "place" } }
function Pyre.waits(base)
    for b in pairs(base.b) do
        local p, k = all()[b], nil
        if p ~= nil and p.x ~= nil and p.lit == nil and (p.n or 0) >= Pyre.LEAST then
            for _, m in ipairs(Cull.household(b)) do
                local why = Pyre.wait(m.rec, m.st, Places.now(), m.body:getX(), m.body:getY())
                if why == nil or why == "somebody else is at it" then return nil end
                if why == "no light" then k = "light" elseif why == "tried a while ago" and p.stuck ~= nil and k == nil then
                    for i = 1, #Pyre.STUCK do if k == nil and string.find(p.stuck, Pyre.STUCK[i][1], 1, true) and string.find(p.stuck, "stands too near", 1, true) == nil then k = Pyre.STUCK[i][2] end end
                end
            end
            if k ~= nil then return k, p end
        end
    end
    return nil
end
Goals.add({
    name = "burn", word = "the pile", keep = 10, restMin = Pyre.REST_MIN,
    score = function(rec, st, nowMin, x, y) return Pyre.wait(rec, st, nowMin, x, y) == nil and Pyre.SCORE.burn or 0 end,
    setOut = function() return "goes to burn the pile" end,
    own = function(body, rec, st, g, now)
        local b = rec.home.b
        local p = all()[b]
        local function over(text, min)
            if Pyre.watch[b] ~= nil and (p == nil or p.lit == nil) then Goals.news(Pyre.watch[b].id) Pyre.watch[b] = nil end
            rest(rec, "burn", min or Pyre.REST_MIN)
            if p ~= nil then p.stuck = string.find(text, "does not light the pile", 1, true) ~= nil and text or nil end
            HN.log(name(rec) .. " " .. text)
            return name(rec) .. " " .. text
        end
        if p == nil or Pyre.alight(p.x, p.y) then return over("leaves the pile") end
        local w = Pyre.watch[b]
        if w == nil then
            local sqs, why, bad, fetch = Pyre.ready(rec, p)
            if sqs == nil then
                if fetch and Pyre.seen[b] ~= nil then Pyre.seen[b].at = nil end
                p.bad = bad and (p.bad or 0) + 1 or p.bad
                if (p.bad or 0) >= Pyre.BAD and not p.dump then all()[b] = nil end
                return over("does not light the pile: " .. why, fetch and 45 or 360)
            end
            p.bad = nil
            local who = Pyre.pick(b, rec.id)
            if who == nil then return over("does not light the pile: nobody has water enough to stand by", 30) end
            w = { id = who.id, lighter = rec.id, since = now }
            Pyre.watch[b] = w
            Goals.news(who.id)
            HN.log(name(rec) .. " will burn the pile; " .. (who.id == rec.id and "and watches it as well" or name(who) .. " stands by with water"))
        end
        if w.id ~= rec.id and not w.ready then
            if now - w.since > 90000 then return over("does not light the pile: nobody came to stand by", 30) end
        end
        if g.till == nil then
            if g.sx == nil then g.sx, g.sy = Places.standBeside(p.x, p.y, 0, body:getX(), body:getY()) end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == false then return over("can't get to the pile") end
            if there == nil or w.id ~= rec.id and not w.ready then return nil end
            local sqs, why = Pyre.ready(rec, p)
            if sqs == nil then return over("does not light the pile: " .. why, 360) end
            if near(p, rec.id, 3) then
                g.nearAt = g.nearAt or now
                if now - g.nearAt > 60000 then return over("does not light the pile: somebody stands too near", 60) end
                return nil
            end
            g.nearAt = nil
            local can = Pyre.petrol(rec)
            if can == nil then return over("has no petrol left") end
            body:faceLocationF(p.x + 0.5, p.y + 0.5)
            g.till = now + Pyre.TICKS.pour / 48 * 1000
            if Meal.start(body, rec, st, { move = "water", tool = instanceItem(can.t) }, now) then g.mealOf = st end
            return nil
        end
        if now < g.till then return nil end
        g.till = nil
        Goals.stopUse(g)
        local sqs, why = Pyre.ready(rec, p)
        local guard, gst = Store.get(w.id), HN.RT.walk[w.id]
        if sqs == nil then return over("does not light the pile: " .. why, 360) end
        if guard == nil or gst == nil or Goals.urgent(gst) or w.id ~= rec.id and (not w.ready or gst.asleep or HN.dist2(guard.x, guard.y, p.x, p.y) > 64) or Pyre.water(guard) < Pyre.WATER then return over("does not light the pile: nobody stands by any more", 60) end
        if near(p, rec.id, 3) then return nil end
        if not inReach(p) then return over("does not light the pile: you are going off", 60) end
        local can, light, whose = Pyre.petrol(rec), lightFor(rec)
        if can == nil or light == nil then return over("has nothing left to light it with") end
        can.fl = can.fl - Pyre.PETROL
        if can.fl < 0.005 then can.fl, can.ft, can.fp = nil, nil, nil end
        Fire.strike(whose, light)
        if not Pyre.light(p, sqs) then return over("can't get it to burn", 1440) end
        rest(rec, "burn", Pyre.REST_MIN)
        Goals.news(w.id)
        return name(rec) .. " sets fire to the pile (" .. (p.n or 0) .. " on it)"
    end,
    ownStop = function(g) g.till, g.sx = nil, nil end,
})

function Pyre.look(p)
    local mine, inn, out = {}, 0, {}
    for _, s in ipairs(p.lit ~= nil and p.lit.sq or {}) do mine[s[1] .. "," .. s[2]] = true end
    local r, last, far = p.lit ~= nil and p.lit.r or 5, -1, 0
    while last < r do
        for dx = -r, r do
            for dy = -r, r do
                local x, y, m = p.x + dx, p.y + dy, math.max(math.abs(dx), math.abs(dy))
                if m > last and burning(square(x, y)) then
                    far = math.max(far, m)
                    if mine[x .. "," .. y] then inn = inn + 1 else out[#out + 1] = { x = x, y = y } end
                end
            end
        end
        last, r = r, math.max(r, math.min(Pyre.REACH, far + 3))
    end
    if p.lit ~= nil and r > 5 then p.lit.r = r end
    return inn, out
end
function Pyre.out(b, why)
    local p = all()[b]
    if p == nil or p.lit == nil then return end
    local n, out = Pyre.look(p)
    for i = 1, #out do square(out[i].x, out[i].y):stopFire() end
    for _, s in ipairs(p.lit.sq) do local sq = square(s[1], s[2]) if burning(sq) then sq:stopFire() end end
    n = n + #out
    Pyre.over(b)
    Pyre.count.out = Pyre.count.out + 1
    HN.log("the fire by the pile at " .. p.x .. "," .. p.y .. " is put out: " .. why .. " (" .. n .. " squares)")
end
function Pyre.over(b)
    local p, w = all()[b], Pyre.watch[b]
    if p ~= nil then p.lit, p.litMs, p.n = nil, nil, HN.tryOnce("pyre.pile", Pyre.pile, p) or 0 end
    Pyre.watch[b] = nil
    if w ~= nil then Goals.news(w.id) if w.help ~= nil then Goals.news(w.help) end end
end

function Pyre.post(p, body, other)
    local cm = getClimateManager()
    local a = HN.tryOnce("pyre.wind", function() return cm:getWindAngleRadians() end) or 0
    for _, turn in ipairs(other and { 0.9, -0.9, 1.8, -1.8, 3.1 } or { 0, 0.6, -0.6, 1.4, -1.4, 2.4, 3.1 }) do
        local x, y = floor(p.x + 0.5 - math.cos(a + turn) * Pyre.POST), floor(p.y + 0.5 - math.sin(a + turn) * Pyre.POST)
        local sq = square(x, y)
        if sq ~= nil and HN.Body.isStandable(sq) and not burning(sq) then return x, y end
    end
    return nil
end
local function mine(rec)
    if rec.home == nil then return nil end
    local w = Pyre.watch[rec.home.b]
    if w ~= nil and (w.id == rec.id or w.help == rec.id) then return w, all()[rec.home.b] end
    return nil
end
Goals.add({
    name = "firewatch", word = "the fire", keep = 5,
    score = function(rec, st)
        if not Pyre.ON or st == nil then return 0 end
        local w, p = mine(rec)
        if w == nil or p == nil then return 0 end
        if p.lit ~= nil then return Pyre.SCORE.watch end
        return w.id == rec.id and w.lighter ~= rec.id and Pyre.SCORE.ready or 0
    end,
    setOut = function() return "stands by the fire with water" end,
    own = function(body, rec, st, g, now)
        local w, p = mine(rec)
        if w == nil or p == nil then return name(rec) .. " leaves the pile" end
        g.wb, g.wid = rec.home.b, rec.id
        local out = {}
        if p.lit ~= nil then
            local inn
            inn, out = Pyre.look(p)
            if inn == 0 and #out == 0 and now - (p.litMs or 0) > 3000 then
                Pyre.over(rec.home.b)
                rest(rec, "pile", 30)
                return name(rec) .. " has seen the fire out"
            end
            if #out >= Pyre.LOST then
                Pyre.lost[rec.home.b] = { x = p.x, y = p.y, till = now + 60000 }
                Pyre.count.lost = Pyre.count.lost + 1
                say(rec, body, st, "firelost")
                for _, m in ipairs(Cull.household(rec.home.b)) do Goals.news(m.rec.id) end
                return name(rec) .. " gives it up: the fire is out of hand"
            end
            if #out >= Pyre.CALL and w.help == nil then
                local h = Pyre.pick(rec.home.b, nil, { [rec.id] = true })
                w.help = h ~= nil and h.id or false
                if h ~= nil then say(rec, body, st, "firehelp") Goals.news(h.id) end
            end
        end
        if g.till ~= nil then
            if now < g.till then return nil end
            g.till = nil
            Goals.stopUse(g)
            local sq = g.at ~= nil and square(g.at.x, g.at.y) or nil
            if burning(sq) and Pyre.spend(rec) then
                sq:stopFire()
                Pyre.count.doused = Pyre.count.doused + 1
                HN.log(name(rec) .. " puts out " .. g.at.x .. "," .. g.at.y)
            end
            g.at, g.sx, g.shown = nil, nil, nil
            return nil
        end
        if #out > 0 and Pyre.water(rec) >= 1 then
            if g.at == nil or not burning(square(g.at.x, g.at.y)) then
                local best = nil
                for i = 1, #out do
                    local v = HN.dist2(body:getX(), body:getY(), out[i].x, out[i].y)
                    if best == nil or v < best then best, g.at = v, out[i] end
                end
                g.sx = nil
            end
            if g.sx == nil then
                local bestV = nil
                for dx = -1, 1 do
                    for dy = -1, 1 do
                        local sq = square(g.at.x + dx, g.at.y + dy)
                        if (dx ~= 0 or dy ~= 0) and sq ~= nil and HN.Body.isStandable(sq) and not burning(sq) and not (math.abs(g.at.x + dx - p.x) <= 1 and math.abs(g.at.y + dy - p.y) <= 1) then
                            local v = HN.dist2(body:getX(), body:getY(), g.at.x + dx, g.at.y + dy)
                            if bestV == nil or v < bestV then bestV, g.sx, g.sy = v, g.at.x + dx, g.at.y + dy end
                        end
                    end
                end
            end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == nil then return nil end
            if there == false then g.at, g.sx = nil, nil return nil end
            body:faceLocationF(g.at.x + 0.5, g.at.y + 0.5)
            local e = shows(rec)
            g.till = now + Pyre.TICKS.douse / 48 * 1000
            if Meal.start(body, rec, st, { move = "water", tool = e ~= nil and instanceItem(e.t) or nil }, now) then g.mealOf = st end
            return nil
        end
        if g.px == nil then g.px, g.py = Pyre.post(p, body, w.help == rec.id) end
        if g.px == nil then
            if p.lit == nil then Pyre.watch[rec.home.b] = nil return name(rec) .. " finds nowhere to stand by" end
            return nil
        end
        local there = Cull.to(body, rec, st, g, g.px, g.py, 0, 1.7)
        if there == false then g.px = nil end
        if not there then return nil end
        body:faceLocationF(p.x + 0.5, p.y + 0.5)
        if not g.shown then
            local e = shows(rec)
            if e == nil or Pyre.water(rec) < Pyre.WATER and p.lit == nil then Pyre.watch[rec.home.b] = nil return name(rec) .. " has no water to stand by with" end
            g.shown = true
            if Meal.start(body, rec, st, { move = "watch", tool = instanceItem(e.t) }, now) then g.mealOf = st end
            if not w.ready and w.id == rec.id then w.ready = true say(rec, body, st, "firewatch") Goals.news(w.lighter) end
        end
        return nil
    end,
    ownStop = function(g)
        g.till, g.shown = nil, nil
        local w = g.wb ~= nil and Pyre.watch[g.wb] or nil
        if w ~= nil and w.id == g.wid and all()[g.wb] ~= nil and all()[g.wb].lit == nil then w.ready = nil end
    end,
})

Goals.add({
    name = "fromfire", word = "the fire",
    score = function(rec, st)
        if rec.home == nil or st == nil then return 0 end
        local l, body = Pyre.lost[rec.home.b], HN.RT.bodies[rec.id]
        if l == nil or body == nil or HN.now() > l.till then return 0 end
        return HN.dist2(body:getX(), body:getY(), l.x, l.y) <= 400 and Pyre.SCORE.away or 0
    end,
    setOut = function() return "gets away from the fire" end,
    own = function(body, rec, st, g, now)
        local l = Pyre.lost[rec.home.b]
        if l == nil or now > l.till then return name(rec) .. " has got away from the fire" end
        if g.ax == nil then
            local dx, dy = body:getX() - l.x, body:getY() - l.y
            local d = math.max(0.5, math.sqrt(dx * dx + dy * dy))
            local f = HN.Body.freeNear(floor(l.x + dx / d * 24), floor(l.y + dy / d * 24), 0)
            if f == nil then return name(rec) .. " can't get further from the fire" end
            g.ax, g.ay = f:getX(), f:getY()
        end
        if Cull.to(body, rec, st, g, g.ax, g.ay, 0, 2.5) ~= nil then return name(rec) .. " has got away from the fire" end
        return nil
    end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if (goal.name == "pile" or goal.name == "burn") and rec.party ~= nil and rec.party.lost == nil then return false end
    if may ~= nil then return may(rec, st, goal) end
end

function Pyre.tend(b, p, now)
    if square(p.x, p.y) == nil then return end
    local you = getSpecificPlayer(0)
    if you ~= nil and HN.dist2(you:getX(), you:getY(), p.x, p.y) > Pyre.LEAVE * Pyre.LEAVE then return Pyre.out(b, "you have gone too far off") end
    if p.litMs == nil or p.session ~= Pyre.session or now < p.litMs then p.litMs, p.session = now, Pyre.session end
    if Pyre.lost[b] == nil and (now - p.litMs > Pyre.LONGEST_MS or Places.now() - p.lit.at > Pyre.LONGEST * 60) then return Pyre.out(b, "it has burnt long enough") end
    local w = Pyre.watch[b]
    local r, body, st = w ~= nil and Store.get(w.id) or nil, w ~= nil and HN.RT.bodies[w.id] or nil, w ~= nil and HN.RT.walk[w.id] or nil
    local gone = r == nil or body == nil or st == nil or st.fleeing or st.asleep or st.down ~= nil or Health.overall(r) < Pyre.HP / 2 or Pyre.water(r) < 1
    if gone and Pyre.lost[b] == nil then
        if w == nil then w = { ready = true } Pyre.watch[b] = w end
        local other = Pyre.pick(b, nil, w.id ~= nil and { [w.id] = true } or nil)
        if other ~= nil then
            HN.log(name(other) .. " takes over the watch at the fire")
            w.id, w.lighter, w.help = other.id, other.id, nil
            Goals.news(other.id)
        end
    end
    local inn, out = Pyre.look(p)
    if inn == 0 and #out == 0 and now - p.litMs > 3000 then return Pyre.over(b) end
    for id, bd in pairs(HN.RT.bodies) do
        if HN.dist2(bd:getX(), bd:getY(), p.x + 0.5, p.y + 0.5) <= 36 then
            if bd:isOnFire() then bd:StopBurning() end
            local q, qst = Store.get(id), HN.RT.walk[id]
            local here = bd:getCurrentSquare()
            if q ~= nil and qst ~= nil and here ~= nil and q.goalX == nil and not Goals.urgent(qst) and (burning(here) or HN.dist2(bd:getX(), bd:getY(), p.x + 0.5, p.y + 0.5) < 4) then
                local x, y = Pyre.post(p, bd, true)
                if x ~= nil then HN.Walk.go(bd, q, qst, x, y, 0, nil, nil, "away from the fire") end
            end
        end
    end
end
function Pyre.step(now)
    if not Pyre.ON or not Store.ready() then return end
    local lit = {}
    for b, p in pairs(all()) do if p.lit ~= nil then lit[#lit + 1] = b end end
    for i = 1, #lit do HN.tryOnce("pyre.tend", Pyre.tend, lit[i], all()[lit[i]], now) end
    for b, l in pairs(Pyre.lost) do if now > l.till then Pyre.lost[b] = nil break end end
    for b, w in pairs(Pyre.watch) do
        local p, st = all()[b], HN.RT.walk[w.lighter or ""]
        if p == nil or p.lit == nil and (st == nil or now - (w.since or now) > 150000) then Pyre.watch[b] = nil break end
    end
    if not day() then return end
    for id in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and not r.home.far and (r.party == nil or r.party.lost ~= nil) and r.x ~= nil and HN.dist2(r.x, r.y, r.home.x, r.home.y) <= 900 and Pyre.scan(r) then return end
    end
end
function Pyre.reset()
    Pyre.seen, Pyre.watch, Pyre.lost, Pyre.finding = {}, {}, {}, {}
    Pyre.session = getTimestampMs()
end

function Pyre.due(rec)
    if rec.home == nil then return false end
    local p, s = all()[rec.home.b], Pyre.seen[rec.home.b]
    return p ~= nil and (p.n or 0) >= Pyre.LEAST or s ~= nil and #s.list >= Pyre.LEAST
end
local function wantsPetrol(rec) return Pyre.due(rec) and Pyre.petrol(rec) == nil end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Pyre.ON or instanceof(item, "Food") or instanceof(item, "Clothing") then return false end
    if item:getFullType() == "Base.Extinguisher" then return rec.home ~= nil and all()[rec.home.b] ~= nil and (all()[rec.home.b].n or 0) >= Pyre.LEAST and Pyre.water(rec) < Pyre.WATER and item:getCurrentUses() > 0 end
    local fc = item:getFluidContainer()
    if fc == nil or fc:isEmpty() or fc:getAmount() < Pyre.PETROL or tostring(fc:getPrimaryFluid():getFluidTypeString()) ~= "Petrol" or not wantsPetrol(rec) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    return not (sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil)
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Pyre.ON and wantsPetrol(rec) then h.petrol = 0 end
    return h
end
local paper = Cull.paper
Cull.paper = function(id)
    local n = paper(id)
    if n ~= nil and Pyre.ON then
        local rec = Store.get(id)
        if rec ~= nil and Fire.means(rec).light ~= nil then
            Happen.warm(rec.home.x, rec.home.y, -math.min(Happen.heat(rec.home.x, rec.home.y, Health.now()), 0.05 * n), Health.now())
            Pyre.count.paper = Pyre.count.paper + 1
            HN.log(name(rec) .. " (far away) burns the bodies")
        end
    end
    return n
end

Sched:add({ name = "pyre.step", every = 1000, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS, fn = function(now) Pyre.step(now) end, why = "bodies near home, a few squares at a time; a fire of theirs while one burns" })
Sched:add({ name = "pyre.find", every = 100, clock = "real", perNpc = false, fn = function() for b in pairs(Pyre.finding) do Pyre.search(b) break end end, why = "a safe place to pile the dead, looked for a little at a time; nothing while nobody looks for one" })
Events.OnGameStart.Add(function() Pyre.reset() end)

for _, k in ipairs({ "pile", "burn" }) do
    local goal = Goals.byName[k]
    local score = goal.score
    goal.score = function(rec, st, nowMin, x, y)
        local s = score(rec, st, nowMin, x, y)
        if s <= 0 or HN.Zone == nil or rec.ranks == nil and rec.job == nil or rec.party ~= nil then return s end
        local n = HN.Zone.rank(rec, "clear")
        return n == 0 and 0 or s * HN.Zone.RANK[n]
    end
end

return Pyre
