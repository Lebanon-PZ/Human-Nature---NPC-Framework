local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Base = require "HumanNature/HN_Base"
local Fight = require "HumanNature/HN_Fight"
local Boil = require "HumanNature/HN_Boil"

local Gen = {}
HN.Gen = Gen

Gen.ON = true
Gen.LEVEL = 3
Gen.RANGE = 18
Gen.LOW = 2.5
Gen.POUR = 0.3
Gen.PLENTY = 8
Gen.EVENING = { 16, 21 }
Gen.BED = 23
Gen.FIX = 60
Gen.BAD = 25
Gen.SCRAP = 5
Gen.SCORE = { fix = 19, fuel = 22, plug = 21, start = 24, stop = 24, fetch = 16, set = 45 }
Gen.TICKS = { switch = 30, plug = 300, fix = 150, fuel = 70, litre = 50, take = 100 }
Gen.FAR = 80
Gen.HOURS = 45
Gen.LUCK = 35
Gen.AGAIN = 7 * 1440
Gen.CLAIM_MS = 90000
Gen.TYPES = { ["Base.Generator"] = true, ["Base.Generator_Old"] = true, ["Base.Generator_Yellow"] = true, ["Base.Generator_Blue"] = true }

local seen, mine, by = {}, {}, {}
local function name(rec) return Store.fullName(rec) end
local function keyOf(p) return p.x .. "," .. p.y .. "," .. p.z end
local function isGen(o) return instanceof(o, "IsoGenerator") end

function Gen.knows(rec)
    return (Skills.level(rec, "Electricity") or 0) >= Gen.LEVEL or HN.CarJobs.knows(rec, "Generator")
end
function Gen.grid() return Boil.power() end
function Gen.yours(rec)
    local h = HN.House.of(rec)
    for k in pairs(h ~= nil and h.you or {}) do return not (HN.Lead ~= nil and HN.Lead.theirs(k)) end
    return false
end
function Gen.home(rec, nowMin)
    if rec.home == nil then return nil end
    Boil.know(rec, nowMin or Places.now())
    for _, p in ipairs(rec.places or {}) do
        if p.k == "gen" and p.b == rec.home.b then
            local sq = getCell():getGridSquare(p.x, p.y, p.z)
            local o = sq ~= nil and sq:getGenerator() or nil
            if o ~= nil then seen[keyOf(p)] = { f = o:getFuel(), c = o:getCondition(), on = o:isConnected() } end
            return p, o
        end
    end
    return nil
end
local function petrol(rec)
    local l, best = 0, nil
    Carry.best(rec, function(e)
        if e.ft == HN.Fuel.PETROL and (e.fl or 0) > 0 then
            l = l + e.fl
            if e.fl >= Gen.POUR and (best == nil or e.fl > best.fl) then best = e end
        end
        return nil
    end)
    return l, best
end
Gen.petrol = petrol
local function scrap(rec) return Carry.count(rec, "Base.ElectronicsScrap") end

function Gen.low(rec)
    if not Gen.ON or rec.home == nil or Gen.grid() then return false end
    local p = Gen.home(rec)
    local s = p ~= nil and seen[keyOf(p)] or nil
    return s ~= nil and s.f < Gen.LOW and s.c >= Gen.BAD and (s.on or Gen.knows(rec))
end
function Gen.thirsty(rec) return Gen.low(rec) and (petrol(rec)) < Gen.POUR end

function Gen.hours(all, hour)
    if all >= Gen.PLENTY then return hour >= 6 and hour < Gen.BED - 1 end
    return hour >= Gen.EVENING[1] and hour < Gen.EVENING[2]
end
function Gen.job(rec, o, k)
    local on, fuel, cond = o:isActivated(), o:getFuel(), o:getCondition()
    local have, can = petrol(rec)
    local knows, hour, yours = Gen.knows(rec), HN.hourOfDay(), Gen.yours(rec)
    if hour >= Gen.BED or hour < 6 then return nil end
    local fix = knows and cond < Gen.FIX and scrap(rec) > 0
    local pour = can ~= nil and fuel < Gen.LOW and (o:isConnected() or knows) and (cond >= Gen.BAD or fix)
    if fuel <= 0 and o:isConnected() then mine[k] = true end
    if on then
        if fix or pour then return "stop", true end
        if not yours and not Gen.hours(fuel + have, hour) then return "stop" end
        return nil
    end
    if fix then return "fix" end
    if pour then return "fuel", can end
    if not o:isConnected() then return knows and cond >= Gen.BAD and fuel > 0 and "plug" or nil end
    if fuel <= 0 or cond < Gen.BAD then return nil end
    if yours then return mine[k] and "start" or nil end
    return Gen.hours(fuel + have, hour) and "start" or nil
end
local function ms(ticks) return ticks / Pack.TICKS_S * 1000 end
local function takes(rec, job, o, can)
    local T = Gen.TICKS
    if job == "fix" then return ms(T.fix - 3 * (Skills.level(rec, "Electricity") or 0)), "GeneratorRepair" end
    if job == "fuel" then return ms(T.fuel + T.litre * can.fl), "GeneratorAddFuel" end
    if job == "plug" then return ms(T.plug), "GeneratorConnect" end
    return ms(T.switch), nil
end
local function doJob(rec, st, o, job, more, k)
    if job == "fix" then
        local e = Carry.remove(rec, "Base.ElectronicsScrap")
        if e == nil then return nil end
        o:setCondition(math.min(100, math.floor(o:getCondition() + 4 + (Skills.level(rec, "Electricity") or 0) / 2)))
        Skills.gain(rec, "Electricity", 5, "a generator")
        return "mends the generator"
    elseif job == "fuel" then
        local l = math.min(more.fl or 0, o:getMaxFuel() - o:getFuel())
        if l <= 0 then return nil end
        o:setFuel(o:getFuel() + l)
        more.fl = more.fl - l
        if more.fl <= 0.005 then more.fl, more.ft, more.fp = nil, nil, nil end
        Carry.touch(rec)
        Carry.mood(rec, st)
        return "pours " .. HN.round(l * 10) / 10 .. " litres of petrol into the generator"
    elseif job == "plug" then
        o:setConnected(true)
        mine[k] = true
        return "connects the generator"
    elseif job == "start" then
        if o:getCondition() <= 50 and ZombRand(2) == 0 then
            o:failToStart()
            return "tries to start the generator, and it does not catch"
        end
        o:setActivated(true)
        mine[k] = nil
        if HN.proof ~= nil then HN.proof("generator", rec, "running at " .. k) end
        return "starts the generator"
    end
    o:setActivated(false)
    if more == true then mine[k] = true end
    return "switches the generator off"
end

Places.ROOMS.gen, Places.TEST.gen = {}, isGen
Goals.add({
    name = "gen", close = true, knownOnly = true, kind = "gen", word = "generator", forWord = "the generator", restMin = 60,
    why = function() return "the power is off" end,
    score = function(rec, st, nowMin)
        if not Gen.ON or st == nil or st.asleep or rec.home == nil or rec.party ~= nil or rec.gen ~= nil or Gen.grid() then return 0 end
        if rec.gNo ~= nil and rec.gNo.gen ~= nil and nowMin < rec.gNo.gen then return 0 end
        local p, o = Gen.home(rec, nowMin)
        if o == nil or p.no ~= nil and nowMin < p.no then return 0 end
        local k = keyOf(p)
        local w = by[k]
        if w ~= nil and w.id ~= rec.id and HN.now() - w.at < Gen.CLAIM_MS then return 0 end
        local job = Gen.job(rec, o, k)
        return job ~= nil and Gen.SCORE[job] or 0
    end,
    prepare = function(body, rec, st, g, o)
        local k = keyOf(g.place)
        g.gj, g.gm = Gen.job(rec, o, k)
        if g.gj == nil then g.useFor = 100 return false end
        by[k] = { id = rec.id, at = HN.now() }
        local snd
        g.useFor, snd = takes(rec, g.gj, o, g.gm)
        return snd or false
    end,
    show = function(rec, o, g)
        if g.gj == "fuel" then return { move = "refuel", tool = Carry.make(g.gm) } end
        return g.gj ~= nil and { move = "lootlow", keep = true } or nil
    end,
    use = function(body, rec, st, g, o, nowMin)
        local k = keyOf(g.place)
        local text = g.gj ~= nil and doJob(rec, st, o, g.gj, g.gm, k) or nil
        if text ~= nil then
            o:sync()
            seen[k] = { f = o:getFuel(), c = o:getCondition(), on = o:isConnected() }
            HN.log(name(rec) .. " " .. text)
        end
        Goals.stopUse(g)
        by[k] = nil
        if text ~= nil and Gen.job(rec, o, k) ~= nil then
            Goals.news(rec.id)
        end
        rec.gNo = rec.gNo or {}
        rec.gNo.gen = nil
        return name(rec) .. " is done at the generator"
    end,
})

local function housed(item)
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    return sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Gen.ON or rec.home == nil or Gen.grid() or instanceof(item, "Food") or instanceof(item, "Clothing") then return false end
    if item:getFullType() == "Base.ElectronicsScrap" then
        local p = Gen.home(rec)
        local s = p ~= nil and seen[keyOf(p)] or nil
        return s ~= nil and s.c < Gen.FIX and Gen.knows(rec) and scrap(rec) < Gen.SCRAP and not housed(item)
    end
    local fc = item:getFluidContainer()
    if fc == nil or fc:isEmpty() or fc:getAmount() < Gen.POUR or tostring(fc:getPrimaryFluid():getFluidTypeString()) ~= HN.Fuel.PETROL then return false end
    return Gen.thirsty(rec) and not housed(item)
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if h.petrol == nil and Gen.thirsty(rec) then h.petrol = 0 end
    return h
end

function Gen.inside(o)
    if isGen(o) then return not o:isActivated() and not o:isConnected() and o or nil end
    if instanceof(o, "IsoWorldInventoryObject") then return o:getItem() ~= nil and Gen.TYPES[o:getItem():getFullType()] and o or nil end
    for i = 0, (o:getContainerCount() or 0) - 1 do
        local c = o:getContainerByIndex(i)
        if c:isExplored() then
            for t in pairs(Gen.TYPES) do
                local it = c:getFirstTypeRecurse(t)
                if it ~= nil then return it, c end
            end
        end
    end
    return nil
end
Places.ROOMS.genoff, Places.TEST.genoff = {}, function(o) return Gen.inside(o) ~= nil end
function Gen.lacks(rec, nowMin)
    if not Gen.ON or rec.home == nil or rec.gen ~= nil or rec.party ~= nil or Gen.grid() or Gen.home(rec, nowMin) ~= nil then return false end
    if Boil.yard(rec.home.b) == nil or Boil.yard(rec.home.b).n == nil then return false end
    if Gen.knows(rec) then return true end
    for id in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.home.b == rec.home.b then
            if r.gen ~= nil then return false end
            if Gen.knows(r) then return true end
        end
    end
    return false
end
local function noteIt(rec, o)
    if rec == nil or rec.home == nil or not Gen.lacks(rec) or Gen.inside(o) == nil then return end
    local sq = o:getSquare()
    local _, b = Places.buildingOf(sq)
    if sq == nil or b == rec.home.b then return end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    if HN.dist2(x, y, rec.home.x, rec.home.y) > Gen.FAR * Gen.FAR or Places.leftAlone(rec, "genoff", x, y, z, Places.now()) then return end
    local sx, sy = Places.standBeside(x, y, z, rec.x or x, rec.y or y)
    if sx == nil then return end
    if Places.known(rec, "genoff", Places.now(), x, y) == nil then HN.log(name(rec) .. " has seen a generator at " .. x .. "," .. y) end
    Places.remember(rec, "genoff", x, y, z, sx, sy, b, Places.now())
end
local lookIn = Stock.lookIn
Stock.lookIn = function(rec, st, obj, first)
    local out = lookIn(rec, st, obj, first)
    if Gen.ON then HN.tryOnce("gen.note", noteIt, rec, obj) end
    return out
end
local note = Places.noteHook
Places.noteHook = function(rec, o, sq)
    if note ~= nil then note(rec, o, sq) end
    if Gen.ON and isGen(o) then noteIt(rec, o) end
end

Goals.add({
    name = "genfetch", close = true, knownOnly = true, kind = "genoff", word = "generator", forWord = "a generator", restMin = 240,
    why = function() return "there is no power at home" end,
    score = function(rec, st, nowMin, x, y)
        if st == nil or st.asleep or Goals.isNight() or rec.gNo ~= nil and rec.gNo.genfetch ~= nil and nowMin < rec.gNo.genfetch then return 0 end
        if Places.known(rec, "genoff", nowMin, x, y) == nil or not Gen.lacks(rec, nowMin) then return 0 end
        return Gen.SCORE.fetch
    end,
    prepare = function(body, rec, st, g) g.useFor = ms(Gen.TICKS.take) return false end,
    show = function() return { move = "lootlow", keep = true } end,
    use = function(body, rec, st, g, o)
        local it, c = Gen.inside(o)
        if it == nil then return nil end
        local e = nil
        if isGen(it) then
            e = { t = it:getGeneratorItemType(), c = it:getCondition(), f = it:getFuel() }
            it:remove()
        else
            local item = c ~= nil and it or it:getItem()
            e = { t = item:getFullType(), c = item:getCondition(), f = item:hasModData() and item:getModData().fuel or 0 }
            if c ~= nil then
                c:DoRemoveItem(item)
                c:setDrawDirty(true)
            else
                local sq = it:getSquare()
                sq:transmitRemoveItemFromSquare(it)
                it:removeFromWorld()
                it:removeFromSquare()
            end
        end
        Places.forget(rec, g.place)
        local real = instanceItem(e.t)
        e.w = real ~= nil and real:getActualWeight() or nil
        rec.gen = e
        Carry.mood(rec, st)
        Goals.stopUse(g)
        Gen.hold(rec, body)
        Goals.news(rec.id)
        return name(rec) .. " picks up a generator to carry home"
    end,
})

function Gen.hold(rec, body)
    local item = instanceItem(rec.gen.t)
    if item == nil or body:getCurrentSquare() == nil then return end
    body:setPrimaryHandItem(item)
    body:setSecondaryHandItem(item)
end
local showHeld = Fight.showHeld
Fight.showHeld = function(body, id)
    local rec = Store.get(id)
    if rec ~= nil and rec.gen ~= nil then return Gen.hold(rec, body) end
    return showHeld(body, id)
end

function Gen.put(e, sq, on)
    local item = instanceItem(e.t)
    if item == nil or sq == nil then return nil end
    item:setCondition(e.c)
    if (e.f or 0) > 0 then item:getModData().fuel = e.f end
    local o = IsoGenerator.new(item, getCell(), sq)
    if o ~= nil and on then o:setConnected(true) end
    return o
end
function Gen.spot(rec)
    local h, best, bd = rec.home, nil, nil
    local cell = getCell()
    local _, base = Base.house(h.b, nil)
    local areas = base ~= nil and base.areas or nil
    if areas == nil then
        local def = Places.buildingOf(cell:getGridSquare(h.x, h.y, h.z or 0))
        if def == nil then return nil end
        areas = { Base.round(def) }
    end
    for i = 1, #areas do
        local a = areas[i]
        for x = a[1], a[3] do for y = a[2], a[4] do
            local d = HN.dist2(x, y, h.x, h.y)
            if d <= Gen.RANGE * Gen.RANGE and (bd == nil or d < bd) then
                local sq = cell:getGridSquare(x, y, 0)
                if sq ~= nil and sq:isOutside() and sq:getRoom() == nil and sq:getObjects():size() <= 1 and HN.Body.isStandable(sq) then
                    local ok = Places.standBeside(x, y, 0, h.x, h.y) ~= nil
                    for _, s in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                        local n = ok and cell:getGridSquare(x + s[1], y + s[2], 0) or nil
                        if n ~= nil and sq:getDoorTo(n) ~= nil then ok = false end
                    end
                    if ok then best, bd = sq, d end
                end
            end
        end end
    end
    return best
end
function Gen.drop(rec, body)
    local e = rec.gen
    rec.gen = nil
    local sq = body:getCurrentSquare()
    if e == nil or sq == nil then return end
    if Gen.put(e, sq, false) == nil then return end
    if not rec.dead then
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        local sx, sy = Places.standBeside(x, y, z, body:getX(), body:getY())
        Places.remember(rec, "genoff", x, y, z, sx or x, sy or y, nil, Places.now())
        Fight.showHeld(body, rec.id)
    end
    HN.log(name(rec) .. " sets the generator down")
end
Goals.add({
    name = "genset", kind = "gen", word = "generator", restMin = 60,
    why = function() return "a generator for home" end,
    score = function(rec, st) return rec.gen ~= nil and rec.home ~= nil and st ~= nil and Gen.SCORE.set or 0 end,
    setOut = function() return "carries the generator home" end,
    own = function(body, rec, st, g, now)
        if rec.gen == nil then return name(rec) .. " has nothing to set down" end
        local h = rec.home
        if g.at == nil then g.at = now end
        if h == nil or now - g.at > 600000 then Gen.drop(rec, body) return name(rec) .. " gives up on carrying it home" end
        if getCell():getGridSquare(h.x, h.y, 0) == nil then HN.Held.to(body, rec, st, g, h.x, h.y, 0, 3, now, false) return nil end
        g.spot = g.spot or Gen.spot(rec)
        if g.spot == nil then Gen.drop(rec, body) return name(rec) .. " finds no room for a generator at home" end
        local x, y = g.spot:getX(), g.spot:getY()
        if HN.Held.to(body, rec, st, g, x + 0.5, y + 0.5, 0, 1.6, now, false) ~= "there" then return nil end
        if not HN.Body.isStandable(g.spot) and math.floor(body:getX()) ~= x and math.floor(body:getY()) ~= y then g.spot = nil return nil end
        local e = rec.gen
        rec.gen = nil
        if Gen.put(e, g.spot, false) == nil then return name(rec) .. " can not set the generator down" end
        Carry.mood(rec, st)
        Fight.showHeld(body, rec.id)
        Boil.add(rec.home.b, "gen", x, y)
        for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and r.home ~= nil and r.home.b == h.b then Goals.news(id) end end
        return name(rec) .. " sets a generator down by the house"
    end,
})
function Gen.step()
    for id, body in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.gen ~= nil then
            local st = HN.RT.walkState(id)
            if Goals.urgent(st) or rec.party ~= nil or rec.held ~= nil or rec.home == nil then HN.tryOnce("gen.drop", Gen.drop, rec, body) end
        end
    end
end
local onDeath = Carry.onDeath
Carry.onDeath = function(body, rec)
    if rec.gen ~= nil then
        local was = rec.dead
        rec.dead = true
        HN.tryOnce("gen.dead", Gen.drop, rec, body)
        rec.dead = was
    end
    return onDeath(body, rec)
end

Boil.scanned = function(rec, y)
    if not Gen.ON or Gen.grid() then return end
    for i = 1, #y.spots do if y.spots[i].k == "gen" then return end end
    local _, base = Base.house(rec.home.b, nil)
    local now = Places.now()
    if base == nil or base.h == nil or base.h < Gen.HOURS or base.genAt ~= nil and now - base.genAt < Gen.AGAIN then return end
    local can = false
    for _, r in ipairs(HN.Settle.people(base)) do if Gen.knows(r) then can = true end end
    if not can then return end
    local sq = Gen.spot(rec)
    local player = getSpecificPlayer(0)
    if sq == nil or player == nil or not HN.Settle.hidden({ x = sq:getX(), y = sq:getY(), z = 0 }, player) then return end
    base.genAt = now
    if ZombRand(100) >= Gen.LUCK then return end
    if Gen.put({ t = "Base.Generator_Old", c = ZombRand(40, 90), f = ZombRand(2, 7) }, sq, true) == nil then return end
    base.h = base.h - Gen.HOURS
    Boil.add(rec.home.b, "gen", sq:getX(), sq:getY())
    HN.log(tostring(base.n) .. "'s place has a generator")
    if HN.proof ~= nil then HN.proof("generator found", rec, "for their home") end
end

function Gen.reset() seen, mine, by = {}, {}, {} end

return Gen
