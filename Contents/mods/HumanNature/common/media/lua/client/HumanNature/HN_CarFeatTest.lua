require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Carry = HN.RT, HN.Store, HN.Body, HN.Carry

local Test = {}
HN.CarFeatTest = Test
Test.CAR = "Base.CarNormal"
Test.TRUCK = "Base.PickUpTruck"
Test.TRAILER = "Base.Trailer"
Test.ONLY = nil
Test.STEP_S = 60
local floor, sqrt, abs, max = math.floor, math.sqrt, math.abs, math.max

local function dist(a, x, y) return sqrt(HN.dist2(a:getX(), a:getY(), x, y)) end
local function r1(n) return HN.round(n * 10) / 10 end
local function open(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and sq:isOutside() and not sq:isVehicleIntersecting() and not sq:HasTree()
end
local function place(px, py, z, half)
    half = half or 5
    for r = 6, 34 do
        for ox = -r, r do
            for oy = -r, r do
                if max(abs(ox), abs(oy)) == r then
                    local ok = true
                    for dx = -half, half do for dy = -half, half do if ok and not open(px + ox + dx, py + oy + dy, z) then ok = false end end end
                    if ok then return px + ox, py + oy end
                end
            end
        end
    end
    return nil
end
local function car(c, script, x, y, dir, fuel)
    local sq = getCell():getGridSquare(floor(x), floor(y), c.z)
    local v = sq ~= nil and addVehicleDebug(script or Test.CAR, IsoDirections[dir or "S"], nil, sq) or nil
    if v == nil then return nil end
    c.cars[#c.cars + 1] = v
    v:repair()
    v:setAlarmed(false)
    v:setHotwired(true)
    for i = 0, v:getPartCount() - 1 do
        local d = v:getPartByIndex(i):getDoor()
        if d ~= nil then d:setLocked(false) end
    end
    local tank = v:getPartById("GasTank")
    if tank ~= nil then tank:setContainerContentAmount(fuel or 25) end
    local _, boot = HN.Car.boot(v)
    if boot ~= nil then boot:removeAllItems() end
    return v
end
local function person(c, x, y)
    local sq = Body.findFreeSquare(floor(x), floor(y), c.z, 0, 5)
    if sq == nil then return nil end
    local rec, body = RT.newPerson(sq)
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.hh, rec.cars, rec.inv = nil, nil, nil, nil, nil, nil, nil, nil
    Carry.touch(rec)
    for k, v in pairs({ trust = 60, kindness = 55, caution = 45, loner = 40, nerve = 55, temper = 45, pride = 45, honesty = 55, loyalty = 60, ambition = 50 }) do rec.pe[k] = v end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    rec.tvD = floor(HN.Places.now() / 1440)
    HN.Stock.quiet[rec.id] = getTimestampMs() + 600000
    return rec, body
end
local function friend(c, x, y)
    local rec, body = person(c, x, y)
    if rec == nil then return nil end
    HN.Party.join(rec, c.key, "love")
    return rec, body
end
local function give(rec, t, set)
    local item = instanceItem(t)
    if item == nil then return nil end
    if set ~= nil then set(item) end
    local e = Carry.read(item)
    Carry.put(rec, e)
    return e
end
local function petrol(n) return function(item)
    local fc = item:getFluidContainer()
    fc:Empty()
    if n > 0 then fc:addFluid(FluidType.FromNameLower("petrol"), n) end
end end
local function gun(rec)
    local g = instanceItem("Base.Pistol")
    g:setCurrentAmmoCount(g:getMaxAmmo()) g:setContainsClip(true) g:setRoundChambered(true)
    Carry.put(rec, Carry.read(g))
    for _ = 1, 15 do give(rec, "Base.Bullets9mm") end
end
local function key(rec, v)
    local item = v:createVehicleKey()
    if item == nil then return nil end
    local e = Carry.read(item)
    e.kid = v:getKeyId()
    Carry.put(rec, e)
    return e
end
local function tank(v) return v:getPartById("GasTank"):getContainerContentAmount() end
local function seat(c, rec, v, n)
    HN.Ride.board(RT.bodies[rec.id], rec, RT.walkState(rec.id), v, n)
    if c.sits == nil then
        c.sits = {}
        local stay = HN.Ride.stayHook
        c.was[#c.was + 1] = { HN.Ride, "stayHook", stay }
        HN.Ride.stayHook = function(r, car1) return c.sits ~= nil and c.sits[r.id] == true or stay ~= nil and stay(r, car1) end
    end
    c.sits[rec.id] = true
end
local function you(c, x, y) c.player:teleportTo(x + 0.5, y + 0.5, c.z) end
local function sit(c, v, n)
    if not v:enter(n, c.player) then return false end
    v:setCharacterPosition(c.player, n, "inside")
    return true
end
local function out(c)
    local v = c.player:getVehicle()
    if v == nil then return end
    local n = v:getSeat(c.player)
    v:setRegulator(false)
    v:exit(c.player)
    v:setCharacterPosition(c.player, n, "outside")
end
local function over(c, t, name, fn)
    c.was[#c.was + 1] = { t, name, t[name] }
    t[name] = fn
end
local function say(c, t) c.words[#c.words + 1] = t end
local function clean(c)
    for i = #c.was, 1, -1 do c.was[i][1][c.was[i][2]] = c.was[i][3] end
    c.was, c.sits = {}, nil
    HN.tryOnce("carfeat.out", out, c)
    for _, v in ipairs(c.cars) do if not v:isRemovedFromWorld() then HN.Drive.stop(v, "stopped") end end
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil and r.ride ~= nil then HN.Ride.alight(r.id, "the test is over") end end
    for _, z in ipairs(c.zeds) do if z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
    if c.vis ~= nil and HN.Visit.all()[c.vis.id] ~= nil then HN.Visit.over(c.vis, "the test is over") end
    if c.hh ~= nil then Store.houses("hh")[c.hh] = nil HN.House.touch() HN.Group.touch() end
    local left = {}
    for i = 1, #c.made do if Store.get(c.made[i]) ~= nil then left[#left + 1] = c.made[i] end end
    RT.dropPeople(left)
    for _, v in ipairs(c.cars) do
        if not v:isRemovedFromWorld() then
            if HN.CarExtras.towing(v) ~= nil then v:breakConstraint(true, false) end
            HN.CarTheft.mine(v, false)
            HN.Wheels.claimed[v:getSqlId()] = nil
            v:permanentlyRemove()
        end
    end
    local inv = c.player:getInventory()
    for _, it in ipairs(c.items) do if it:getContainer() ~= nil then it:getContainer():Remove(it) end end
    c.made, c.cars, c.zeds, c.items, c.vis, c.hh = {}, {}, {}, {}, nil, nil
end

local FEATS = {}
Test.FEATS = FEATS
local function feat(name, title, setup, steps, limit) FEATS[#FEATS + 1] = { name = name, title = title, setup = setup, steps = steps, limit = limit } end

local function told(kind, before, far)
    return function(c)
        if before ~= nil then local why = before(c) if why ~= nil then return why end end
        HN.CarOrders.last = nil
        HN.Wheel.say(c.player, kind, far or 3)
        return true
    end
end
local function obeyed(what, check, limit)
    return function(c, s)
        local l = HN.CarOrders.last
        if l == nil then
            if s > (limit or Test.STEP_S) then
                local st = RT.walkState(c.f.id)
                return what .. ": not done in " .. HN.round(s) .. " s (" .. (st.ord ~= nil and "at it" or "never took it on: " .. tostring((HN.Order.last[c.f.id] or {}).what) .. " " .. tostring((HN.Order.last[c.f.id] or {}).why)) .. ")"
            end
            return nil
        end
        if l.how ~= "cardone" then return what .. ": they gave it up (" .. tostring(l.how) .. ")" end
        local why = check(c)
        if why ~= nil then return what .. ": " .. why end
        say(c, what .. " " .. HN.round(s) .. " s")
        return true
    end
end
local function inBoot(v) local _, b = HN.Car.boot(v) return b:getItems():size() end
feat("orders", "Things to ask at a car", function(c)
    local b = HN.CarPowerTest.straight(c.px, c.py, c.z)
    if b == nil then return "no straight street near" end
    c.b = b
    c.v = car(c, nil, b[1] + b[3][1] * 6, b[2] + b[3][2] * 6, b[3][3], 5)
    if c.v == nil then return "no car" end
    c.v:getModData().hnYours = true
    you(c, floor(c.v:getX() + b[3][2] * 4), floor(c.v:getY() + b[3][1] * 4))
    c.f = friend(c, c.v:getX() + b[3][2] * 5, c.v:getY() + b[3][1] * 5)
    if c.f == nil then return "no room for a friend" end
    over(c, HN.Bond, "trust", function() return 40 end)
end, {
    function(_, s) if s > 3 then return true end end,
    told("carfuel", function(c) if give(c.f, "Base.PetrolCan", petrol(8)) == nil then return "no can could be made" end end),
    obeyed("filled in", function(c) if tank(c.v) < 10 then return "the tank holds " .. r1(tank(c.v)) end end),
    told("carload", function(c) give(c.f, "Base.TinOpener") for _ = 1, 9 do give(c.f, "Base.TinnedBeans") end end),
    obeyed("loaded in", function(c) if inBoot(c.v) == 0 then return "nothing in the boot" end end),
    told("carunload"),
    obeyed("unloaded in", function(c) if inBoot(c.v) > 0 then return inBoot(c.v) .. " things still in the boot" end end),
    told("carmend", function(c)
        give(c.f, "Base.Screwdriver")
        local p = c.v:getPartById("Battery")
        Carry.put(c.f, Carry.read(p:getInventoryItem()))
        p:setInventoryItem(nil)
        c.v:transmitPartItem(p)
    end),
    obeyed("a battery put in in", function(c) if c.v:getPartById("Battery"):getInventoryItem() == nil then return "it has none still" end end),
    told("carpark", function(c) c.x0, c.y0 = c.v:getX(), c.v:getY() end),
    obeyed("parked in", function(c) if c.v:getDriver() ~= nil or HN.Drive.of(c.v) ~= nil then return "still being driven" end end),
    told("carbring", function(c)
        local b = c.b
        local far = math.min(30, b[4] - 4)
        you(c, floor(b[1] + b[3][1] * far), floor(b[2] + b[3][2] * far))
        c.f.party.stay = nil
    end, 25),
    obeyed("brought in", function(c) local d = dist(c.v, c.player:getX(), c.player:getY()) if d > 14 then return "it stands " .. HN.round(d) .. " tiles from you" end end),
})

feat("gobase", "Back to base and meet me there", function(c)
    local hx, hy = nil, nil
    for r = 30, 45, 5 do for k = 0, 7 do
        local x, y = floor(c.px + math.cos(k * math.pi / 4) * r), floor(c.py + math.sin(k * math.pi / 4) * r)
        if open(x, y, c.z) then if hx == nil then hx, hy = x, y elseif c.mx == nil and HN.dist2(x, y, hx, hy) > 900 then c.mx, c.my = x, y end end
    end end
    if c.mx == nil then return "no open spots 30 tiles off" end
    c.hx, c.hy = hx, hy
    if HN.CarOrders.car(c.player, "carfuel") ~= nil then
        for k = 0, 23 do
            local x, y = floor(c.px + math.cos(k * 0.7854) * (8 + k)), floor(c.py + math.sin(k * 0.7854) * (8 + k))
            if open(x, y, c.z) then you(c, x, y) if HN.CarOrders.car(c.player, "carfuel") == nil then break end end
        end
        if HN.CarOrders.car(c.player, "carfuel") ~= nil then return "a car stands beside you wherever you go" end
    end
    c.f = friend(c, c.player:getX() + 2, c.player:getY())
    if c.f == nil then return "no room for a friend" end
    over(c, HN.Bond, "trust", function() return 40 end)
    over(c, HN.Chauffeur, "home", function() return { name = "Test base", x = hx, y = hy, kind = "base" } end)
end, {
    function(_, s) if s > 2 then return true end end,
    function(c)
        HN.Wheel.say(c.player, "gobase", 3)
        if c.f.come == nil or c.f.come.why ~= "base" then return "said on the wheel, and they do not go" end
        return true
    end,
    function(c, s)
        local b = RT.bodies[c.f.id]
        if c.f.come == nil then
            if c.f.party == nil then return "they are not with you any more" end
            local d = b ~= nil and dist(b, c.hx, c.hy) or sqrt(HN.dist2(c.f.x, c.f.y, c.hx, c.hy))
            if c.f.party.stay == nil or d > 12 then return "they gave it up " .. HN.round(d) .. " tiles from it" end
            say(c, "at your base after " .. HN.round(s) .. " s, waiting")
            you(c, c.hx + 4, c.hy)
            return true
        end
        if s > 100 then return "not at your base after 100 s" end
    end,
    function(c, s) if s > 3 then HN.Wheel.say(c.player, "with", 5) return true end end,
    function(c, s)
        if c.f.party ~= nil and c.f.party.stay == nil then
            say(c, "\"Come on\": with you again")
            if HN.MeetAt.all(c.player, c.mx, c.my) ~= 1 then return "told to meet you, they said no" end
            return true
        end
        if s > 8 then return "\"Come on\" did not bring them along" end
    end,
    function(c, s)
        if s > 6 and not c.gone then c.gone = true you(c, c.mx + 3, c.my) end
        if c.f.come == nil then
            if c.f.party == nil or c.f.party.lost ~= nil then return "you met, and they are not with you" end
            if not c.gone then return "they turned back at once" end
            say(c, "met you " .. HN.round(s) .. " s later")
            return true
        end
        if s > 110 then return "never came to where you wanted to meet" end
    end,
})

local function twoIn(c, fuel)
    local x, y = place(c.px, c.py, c.z, 6)
    if x == nil then return "no open ground" end
    c.x, c.y = x, y
    c.v = car(c, nil, x, y, "S", fuel)
    if c.v == nil then return "no car" end
    c.a, c.d = person(c, x + 2, y), person(c, x + 2, y + 1)
    if c.a == nil or c.d == nil then return "no room for them" end
    c.d.party = { w = c.a.id, at = HN.now(), why = "love" }
    HN.Party.touch()
    seat(c, c.a, c.v, 0)
    seat(c, c.d, c.v, 1)
end
local function hurt(rec) return HN.Health.overall(rec) < 99 end
feat("shot", "You shoot at a car", function(c)
    local why = twoIn(c, 25)
    if why ~= nil then return why end
    you(c, c.x + 6, c.y)
    c.gun = instanceItem("Base.Pistol")
    local G = HN.CarGuns
    c.g0 = { G.count.car, G.count.glass, G.count.through, G.count.away }
end, {
    function(_, s) if s > 1.5 then return true end end,
    function(c, s)
        local G = HN.CarGuns.count
        if c.x0 == nil then c.x0, c.y0 = c.v:getX(), c.v:getY() end
        local moved = dist(c.v, c.x0, c.y0)
        if moved < 3 and (c.shots or 0) < 25 then
            c.shots = (c.shots or 0) + 1
            c.player:faceLocationF(c.v:getX(), c.v:getY())
            HN.CarGuns.yourShot(c.player, c.gun)
        end
        if moved > 12 and G.away > c.g0[4] then
            local met = (G.car - c.g0[1]) + (G.glass - c.g0[2]) + (G.through - c.g0[3])
            if met == 0 then return "they drove off, and no bullet met the car (" .. c.shots .. " shots)" end
            say(c, c.shots .. " shots: " .. (G.car - c.g0[1]) .. " stopped by the door, " .. (G.glass - c.g0[2]) .. " window(s) broken, " .. (G.through - c.g0[3]) .. " went in; driven off")
            return true
        end
        if s > 45 then return "shot at " .. tostring(c.shots) .. " times and they had not driven off in 45 s (" .. (G.away - c.g0[4]) .. " starts, " .. r1(moved) .. " tiles)" end
    end,
})
feat("shootout", "Shooting out of a car", function(c)
    local why = twoIn(c, 25)
    if why ~= nil then return why end
    gun(c.d)
    you(c, c.x - 9, c.y + 3)
    c.o2 = person(c, c.x - 9, c.y)
    c.o3 = c.o2 ~= nil and person(c, c.x + 9, c.y) or nil
    if c.o3 == nil then return "no room for whoever shoots at them" end
    c.s0 = HN.CarGuns.count.shots
    c.x0, c.y0 = c.x, c.y
end, {
    function(_, s) if s > 1.5 then return true end end,
    function(c, s)
        local G = HN.CarGuns
        local a, b = RT.bodies[c.o2.id], RT.bodies[c.o3.id]
        local n = G.count.shots - c.s0
        if a ~= nil and b ~= nil and (c.at2 == nil or HN.now() - c.at2 > 3000) then
            c.at2 = HN.now()
            G.under(c.v, dist(a, c.v:getX(), c.v:getY()) < dist(b, c.v:getX(), c.v:getY()) and a or b)
        end
        local moved = max(c.gap2 or 0, dist(c.v, c.x0, c.y0))
        c.gap2 = moved
        if n >= 2 and moved > 8 then
            say(c, n .. " shots out of the car, and " .. HN.round(moved) .. " tiles away with it in " .. HN.round(s) .. " s")
            return true
        end
        if s > 40 then return "shot at: " .. n .. " shot(s) back, " .. r1(moved) .. " tiles away in 40 s (the one with the gun is " .. (c.d.ride ~= nil and "in it" or "out") .. ")" end
    end,
})

feat("flee", "Away from a person by car", function(c)
    local x, y = place(c.px, c.py, c.z, 6)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.a = person(c, x + 5, y)
    if c.a == nil then return "no room" end
    HN.Cars.claim(c.a, c.v, "the test")
    key(c.a, c.v)
    you(c, x + 10, y)
    c.n0, c.x0, c.y0 = HN.CarGuns.count.fled, x, y
end, {
    function(_, s) if s > 1.5 then return true end end,
    function(c, s)
        local st = RT.walkState(c.a.id)
        st.seesPlayer, st.seenAt, st.seenX, st.seenY, st.seenZ = true, HN.now(), c.player:getX(), c.player:getY(), c.z
        if st.away == nil and c.a.ride == nil then st.away = { who = c.key, at = HN.now(), legAt = HN.now() } end
        local moved = dist(c.v, c.x0, c.y0)
        if HN.CarGuns.count.fled > c.n0 and moved > 15 then say(c, "in the car and " .. HN.round(moved) .. " tiles off after " .. HN.round(s) .. " s") return true end
        if s > 45 then return "45 s, and the car is " .. r1(moved) .. " tiles from where it stood (" .. (c.a.ride ~= nil and "in it" or "not in it") .. ")" end
    end,
})

feat("theft", "You take their car", function(c)
    local b = HN.CarPowerTest.straight(c.px, c.py, c.z)
    if b == nil or b[4] < 30 then return "no straight street of 30 tiles" end
    c.b = b
    c.v = car(c, nil, b[1] + b[3][1] * 3, b[2] + b[3][2] * 3, b[3][3], 25)
    if c.v == nil then return "no car" end
    c.a = person(c, c.v:getX() + b[3][2] * 5, c.v:getY() + b[3][1] * 5)
    if c.a == nil then return "no room" end
    HN.Cars.claim(c.a, c.v, "the test")
    over(c, HN.CarTheft, "eyes", function(owner) return { owner } end)
end, {
    function(_, s) if s > 1 then return true end end,
    function(c)
        local l = HN.CarInfo.here({ x = c.v:getX(), y = c.v:getY() }, { c.a })
        if l[1] == nil or l[1].tank < 0.2 then return "the base screen would not show their car" end
        c.h0 = HN.Grudge.level(c.a, c.key)
        if HN.CarTheft.thing(c.player, c.v, "a hammer") ~= "seen" then return "a thing out of their boot: not minded" end
        c.h1 = HN.Grudge.level(c.a, c.key)
        if c.h1 <= c.h0 then return "a thing out of their boot: nothing held against you" end
        if not sit(c, c.v, 0) then return "you could not be sat in it" end
        HN.CarPowerTest.nose(c.v, c.b[3])
        c.v:tryStartEngine(true)
        return true
    end,
    function(c, s)
        if s < 2 then return nil end
        c.h2 = c.h2 or HN.Grudge.level(c.a, c.key)
        if c.h2 <= c.h1 then return "at their wheel: nothing held against you" end
        if c.v:isEngineRunning() and not c.v:isRegulator() then c.v:setRegulatorSpeed(30) c.v:setRegulator(true) end
        if c.v:getModData().hnYours == true then
            local h3 = HN.Grudge.level(c.a, c.key)
            if h3 <= c.h2 or c.a.carId ~= nil then return "driven off with, and they hold on to it as if it were there" end
            say(c, "held against you: " .. HN.round(c.h1 - c.h0) .. " for a thing, " .. HN.round(c.h2 - c.h1) .. " for sitting in it, " .. HN.round(h3 - c.h2) .. " for the car")
            return true
        end
        if s > 40 then return "driven off, and nobody minded (" .. (c.v:isEngineRunning() and "running" or "engine off") .. ")" end
    end,
})
feat("stolen", "Somebody takes your car", function(c)
    local x, y = place(c.px, c.py, c.z, 4)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.v:getModData().hnYours = true
    HN.CarTheft.mine(c.v)
    c.a = person(c, x + 7, y)
    if c.a == nil then return "no room" end
    c.a.pe.kindness, c.a.pe.honesty = 25, 20
    local def, id, hx, hy = nil, nil, nil, nil
    for r = 4, 45 do for k = 0, 15 do
        if def == nil then
            local sq = getCell():getGridSquare(floor(x + math.cos(k * 0.3927) * r), floor(y + math.sin(k * 0.3927) * r), 0)
            if sq ~= nil and sq:getRoom() ~= nil and Body.isStandable(sq) then def, id = HN.Places.buildingOf(sq) hx, hy = sq:getX(), sq:getY() end
        end
    end end
    if def == nil then return "no house near for them to live in" end
    c.a.home = { b = id, x = hx, y = hy, z = 0, q = 30, at = HN.Places.now() }
    HN.Stock.quiet[c.a.id] = getTimestampMs() + 200000
    HN.Cars.forget()
    you(c, x + 20, y + 3)
    HN.Goals.news(c.a.id)
end, {
    function(c, s)
        if c.a.carId ~= nil then return "with nothing against you they took your car" end
        if s < 30 then return nil end
        HN.Grudge.add(c.a, c.key, 60, nil, { k = "struck", what = "the test" })
        c.a.gNo = nil
        HN.Goals.news(c.a.id)
        return true
    end,
    function(c, s)
        if c.a.carId ~= nil then
            if c.v:getModData().hnYours == true then return "they have it, and it still counts as yours" end
            say(c, "left alone for 30 s; with a grudge taken after " .. HN.round(s) .. " s")
            return true
        end
        if s > 120 then
            local yes, sum = HN.Cars.wants(c.a, RT.walkState(c.a.id), HN.Places.now())
            return "with a grudge and 120 s they had not taken it (want one: " .. tostring(yes) .. ", " .. tostring(sum) .. "; a reason: " .. tostring(HN.CarTheft.reason(c.a)) .. "; doing: " .. tostring((RT.walkState(c.a.id).goal or {}).name) .. ")"
        end
    end,
}, 160)

local function holderOf(c, x, y, litres)
    c.v = car(c, nil, x, y, "S", litres)
    if c.v == nil then return "no car" end
    c.a = person(c, x + 3, y)
    if c.a == nil then return "no room" end
    HN.Cars.claim(c.a, c.v, "the test")
    key(c.a, c.v)
    give(c.a, "Base.PetrolCan", petrol(0))
    HN.Stock.quiet[c.a.id] = getTimestampMs() + 200000
end
local function doing(c) return tostring((RT.walkState(c.a.id).goal or {}).name) .. ", " .. tostring((HN.Petrol.last or {}).what) .. ", score " .. tostring(HN.Petrol.score(c.a, RT.walkState(c.a.id), HN.Places.now(), c.a.x, c.a.y)) .. ", pull " .. r1(HN.Petrol.pull(c.a, c.a.x, c.a.y, HN.Places.now()))
    .. ", plan " .. tostring((HN.Petrol.plan(c.a, c.a.x, c.a.y, HN.Places.now()) or {}).how) .. ", knows " .. #(c.a.cars or {}) .. " car(s)" .. (c.a.cars ~= nil and c.a.cars[1] ~= nil and " (looked " .. tostring(c.a.cars[1].l) .. ", tank " .. tostring(c.a.cars[1].f) .. ")" or "")
    .. ", not before " .. tostring(c.a.gNo ~= nil and c.a.gNo.petrol or nil) .. ", now " .. HN.round(HN.Places.now()) .. (RT.walkState(c.a.id).asleep and ", asleep" or "") end
feat("siphon", "Petrol out of a car nobody has", function(c)
    local x, y = place(c.px, c.py, c.z, 6)
    if x == nil then return "no open ground" end
    local why = holderOf(c, x, y, 1)
    if why ~= nil then return why end
    c.o = car(c, nil, x + 5, y, "S", 30)
    if c.o == nil then return "no second car" end
    give(c.a, "Base.RubberHose")
    you(c, x + 1, y - 9)
    c.s0, c.t0 = HN.Petrol.count.siphoned, tank(c.v)
end, {
    function(c, s)
        if HN.Petrol.count.siphoned > c.s0 and tank(c.v) > c.t0 + 2 then
            say(c, "after " .. HN.round(s) .. " s: " .. r1(30 - tank(c.o)) .. " litres out of the other, " .. r1(tank(c.v)) .. " in their own")
            return true
        end
        if s > 150 then return "150 s: " .. r1(tank(c.v)) .. " in theirs, " .. r1(tank(c.o)) .. " in the other (" .. doing(c) .. ")" end
    end,
}, 160)
feat("pump", "At a petrol station", function(c)
    local all, bd = getWorld():getMetaGrid():getBuildings(), nil
    local best = nil
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        local d = HN.dist2(def:getX(), def:getY(), c.px, c.py)
        if (bd == nil or d < bd) and HN.Petrol.isStation(def) then best, bd = def, d end
    end
    if best == nil then return "no station on the map" end
    c.def = best
    c.sx, c.sy = floor((best:getX() + best:getX2()) / 2), floor((best:getY() + best:getY2()) / 2)
    you(c, c.sx, best:getY2() + 3)
end, {
    function(c, s)
        if s < 9 then return nil end
        local st = HN.Petrol.pumps(c.def, 0)
        for i = 1, #st.pumps do if c.p == nil and HN.Petrol.pump(st.pumps[i]) ~= nil then c.p = st.pumps[i] end end
        if c.p == nil then return "no pump at the station at " .. c.sx .. "," .. c.sy end
        local o = HN.Petrol.pump(c.p)
        if o:getPipedFuelAmount() <= 0 then o:setPipedFuelAmount(500) end
        if not HN.CarJobs.powered(o) then return "NOT RUN: no power at the pumps" end
        local x, y = nil, nil
        for r = 2, 4 do for dx = -r, r do for dy = -r, r do
            if x == nil and max(abs(dx), abs(dy)) == r and open(c.p.x + dx, c.p.y + dy, 0) and open(c.p.x + dx + 1, c.p.y + dy + 1, 0) and open(c.p.x + dx - 1, c.p.y + dy - 1, 0) then x, y = c.p.x + dx, c.p.y + dy end
        end end end
        if x == nil then return "NOT RUN: no room for a car by the pump" end
        local why = holderOf(c, x, y, 2)
        if why ~= nil then return "NOT RUN: " .. why end
        c.s0 = HN.Petrol.count.pumped
        return true
    end,
    function(c, s)
        if HN.Petrol.count.pumped > c.s0 and tank(c.v) > 8 then
            local known = HN.News.best(c.a, "fuel", HN.Places.now(), function() return true end)
            say(c, "filled up after " .. HN.round(s) .. " s (" .. r1(tank(c.v)) .. " litres); " .. (known ~= nil and "they remember the station" or "the station is not remembered"))
            if known == nil then return "filled up, and they do not remember the station" end
            return true
        end
        if s > 150 then return "150 s at the pump at " .. c.p.x .. "," .. c.p.y .. ": " .. r1(tank(c.v)) .. " litres in the tank (" .. doing(c) .. ")" end
    end,
}, 170)

feat("trade", "A car sold, given, lent", function(c)
    local x, y = place(c.px, c.py, c.z, 5)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.a = person(c, x + 3, y)
    if c.a == nil then return "no room" end
    HN.Cars.claim(c.a, c.v, "the test")
    c.k = key(c.a, c.v)
    if c.k == nil then return "no key could be made" end
    you(c, x + 5, y)
end, {
    function(_, s) if s > 1 then return true end end,
    function(c)
        if not HN.CarTrade.forSale(c.a, c.k) then return "their car's key is not among what they would swap" end
        local worth = HN.CarTrade.value({ list = { c.a } }, c.k)
        if worth == nil or worth <= 0 then return "the car has no price" end
        local weigh = HN.Trade.weigh
        HN.Trade.weigh = function(...) local r = weigh(...) r.verdict = "fair" return r end
        local ok, verdict, why = pcall(HN.Trade.seal, c.a.id, c.player, {}, { c.k })
        HN.Trade.weigh = weigh
        if not ok or verdict == nil then return "the swap did not come off (" .. tostring(why or verdict) .. ")" end
        c.item = c.player:getInventory():haveThisKeyId(c.v:getKeyId())
        if c.item == nil then return "bought, and you have no key" end
        c.items[#c.items + 1] = c.item
        if c.v:getModData().hnYours ~= true or c.a.carId ~= nil then return "bought, and it is not yours" end
        say(c, "bought (worth " .. HN.round(worth) .. " to them)")
        local gave, no = HN.Give.fromYou(c.a.id, c.player, c.item)
        if not gave then return "they would not have it as a present (" .. tostring(no) .. ")" end
        if c.a.carId ~= c.v:getSqlId() or c.v:getModData().hnYours == true then return "given, and it is not theirs" end
        say(c, "given back")
        over(c, HN.Bond, "trust", function() return 90 end)
        c.a.tv = nil
        local lent, no2 = HN.CarTrade.lend(c.a, RT.walkState(c.a.id), c.player)
        if not lent then return "they would not lend it (" .. tostring(no2) .. ")" end
        c.item = c.player:getInventory():haveThisKeyId(c.v:getKeyId())
        if c.item == nil then return "lent, and you have no key" end
        c.items[#c.items + 1] = c.item
        c.a.lent.gone = true
        you(c, floor(c.v:getX()) + 9, floor(c.v:getY()))
        return true
    end,
    function(c, s)
        if c.a.lent == nil then
            if c.player:getInventory():haveThisKeyId(c.v:getKeyId()) ~= nil then return "brought back, and you still have the key" end
            say(c, "lent, and brought back")
            return true
        end
        if s > 20 then return "brought back, and they did not notice in 20 s" end
    end,
})

feat("extras", "Horn, siren, heater, windows", function(c)
    local x, y = place(c.px, c.py, c.z, 5)
    if x == nil then return "no open ground" end
    c.v = car(c, "Base.CarLightsPolice", x, y, "S", 25)
    if c.v == nil then return "no police car" end
    c.f = friend(c, x + 3, y)
    if c.f == nil then return "no room" end
    seat(c, c.f, c.v, 0)
    if not sit(c, c.v, 1) then return "you could not be sat in it" end
end, {
    function(c, s)
        if s < 1 then return nil end
        if not HN.CarExtras.horn(c.v, 1) then return "the horn does nothing" end
        if c.v:isHornSounding() ~= true then return "the horn makes no sound" end
        return true
    end,
    function(c, s)
        if s < 2 then return nil end
        if c.v:isHornSounding() == true then return "the horn does not stop" end
        local X, v, F = HN.CarExtras, c.v, HN.Thread.facts
        local t = { player = c.player, rec = c.f, id = c.f.id, who = c.key }
        if not F["siren.has"](t) then return "you cannot ask for the siren" end
        HN.Thread.effects["siren"](t, "on")
        if not F["siren.on"](t) then return "asked for, the siren stays off" end
        HN.Thread.effects["siren"](t, "off")
        if F["siren.on"](t) then return "the siren does not go off" end
        local h = v:getPartById("Heater")
        if X.heater(v, -10) ~= 25 or h:getModData().active ~= true then return "the heater does not come on in the cold" end
        if X.heater(v, 20) ~= 0 or h:getModData().active == true then return "the heater stays on in mild air" end
        local w = v:getPassengerDoor(0):findWindow()
        if X.windows(v, 32, 0, false) < 1 or not w:isOpen() then return "the window stays up in the heat" end
        if X.windows(v, 20, 0.6, false) < 1 or w:isOpen() then return "the window stays down in the rain" end
        X.windows(v, 32, 0, false) X.windows(v, 20, 0, true)
        if w:isOpen() then return "the window stays down with the dead at the car" end
        local rd = X.set(c.f, nil)
        say(c, "horn, siren, heater and windows; the car's own radio: " .. (rd ~= nil and "two-way, " .. HN.round(rd.r) .. " tiles" or "none that sends"))
        return true
    end,
})

local function rig(c, least, b)
    b = b or HN.CarPowerTest.straight(c.px, c.py, c.z)
    if b == nil or b[4] < least then return "no straight street of " .. least .. " tiles" end
    c.b = b
    c.gapTo = HN.CarExtras.gap(Test.TRUCK, Test.TRAILER)
    if c.gapTo == nil then return "these two do not go together: " .. Test.TRUCK .. " and " .. Test.TRAILER end
    c.nAt = math.max(7, c.gapTo + 3.2)
    c.v = car(c, Test.TRUCK, b[1] + b[3][1] * c.nAt, b[2] + b[3][2] * c.nAt, b[3][3], 60)
    c.o = car(c, Test.TRAILER, b[1] + b[3][1] * (c.nAt - c.gapTo - 0.3), b[2] + b[3][2] * (c.nAt - c.gapTo - 0.3), b[3][3], 0)
    if c.v == nil or c.o == nil then return "no car or no trailer" end
    HN.CarPowerTest.nose(c.v, b[3]) HN.CarPowerTest.nose(c.o, b[3])
    c.f = friend(c, c.v:getX() + b[3][2] * 3, c.v:getY() + b[3][1] * 3)
    if c.f == nil then return "no room" end
    you(c, floor(c.v:getX() + b[3][2] * 5), floor(c.v:getY() + b[3][1] * 5))
    c.v:getModData().hnYours = true
    HN.CarTheft.mine(c.v)
end
local hitchAsk = function(c, s)
    if s < 2 then return nil end
    local t = { player = c.player, rec = c.f, id = c.f.id, who = c.key }
    if not HN.Thread.facts["trailer.can"](t) and HN.CarExtras.coupling(c.v, c.o) ~= nil and s < 14 then return nil end
    if not HN.Thread.facts["trailer.can"](t) then
        local d = dist(c.v, c.o:getX(), c.o:getY())
        if (c.tries or 0) < 16 and HN.CarExtras.coupling(c.v, c.o) == nil then
            c.tries = (c.tries or 0) + 1
            local far = c.gapTo + 1.2 - c.tries * 0.15
            local x, y = c.v:getX() - c.b[3][1] * far, c.v:getY() - c.b[3][2] * far
            c.o:permanentlyRemove()
            c.o = car(c, Test.TRAILER, x, y, c.b[3][3], 0)
            if c.o == nil then return "the trailer could not be stood behind the car" end
            HN.CarPowerTest.nose(c.o, c.b[3])
            return nil
        end
        local m = HN.CarOrders.car(c.player, "carpark")
        return "you cannot ask them to hitch it (" .. r1(d) .. " tiles apart, the game would: " .. tostring(HN.CarExtras.coupling(c.v, c.o)) .. "; the car you mean: " .. (m ~= nil and tostring(m:getScriptName()) or "none")
            .. ", what could go behind it: " .. tostring(HN.CarExtras.trailer(c.v)) .. ", yours near: " .. tostring(HN.CarTheft.mineNear(c.player:getX(), c.player:getY(), 20)) .. ", with you: " .. tostring(c.f.party ~= nil and c.f.party.w == c.key and c.f.party.lost == nil)
            .. ", riding: " .. tostring(c.f.ride ~= nil) .. ", towing: " .. tostring(c.v:getVehicleTowing()) .. ")"
    end
    HN.Thread.effects["hitch"](t, "on")
    return true
end
local hitched = function(c, s)
    if s < 4 then return nil end
    if HN.CarExtras.towing(c.v) ~= c.o then return "asked for, and it is not hitched" end
    c.gap0 = dist(c.v, c.o:getX(), c.o:getY())
    return true
end
local function off(c, s, path)
    local d, why = HN.Drive.take(RT.bodies[c.f.id], c.f, RT.walkState(c.f.id), c.v, path, nil, "the test")
    if d == nil then
        if why == "busy" and s < 12 then return nil end
        return "nobody could take the wheel (" .. tostring(why) .. ")"
    end
    d.boarding = nil
    if not sit(c, c.v, 1) then return "you could not be sat beside them" end
    c.x0, c.y0, c.gap, c.top, c.bend, c.gone = c.v:getX(), c.v:getY(), 0, 0, 0, 0
    c.lx, c.ly = c.x0, c.y0
    c.backs0, c.crash0 = HN.Drive.count.backs or 0, HN.Drive.count.crash or 0
    c.hurt0 = 0
    for i = 0, c.o:getPartCount() - 1 do c.hurt0 = c.hurt0 + c.o:getPartByIndex(i):getCondition() end
    return true
end
local fa = nil
local function heading(v)
    fa = fa or Vector3f.new()
    v:getForwardVector(fa)
    return math.atan2(fa:z(), fa:x())
end
local function hauled(least, limit, reverse)
    return function(c, s)
        local gap = dist(c.v, c.o:getX(), c.o:getY())
        c.gap, c.top = max(c.gap, gap), max(c.top, abs(c.v:getCurrentSpeedKmHour()))
        c.gone = c.gone + dist(c.v, c.lx, c.ly)
        c.lx, c.ly = c.v:getX(), c.v:getY()
        local a = abs(math.deg(heading(c.v) - heading(c.o)))
        c.bend = max(c.bend, math.min(a, abs(360 - a)))
        local d0 = HN.Drive.of(c.v)
        if reverse and d0 ~= nil then
            c.gh = c.gh or heading(c.o)
            local t = abs(math.deg(heading(c.o) - c.gh))
            t = math.min(t, abs(360 - t))
            if c.rx == nil and t > 55 and c.gone > 12 then
                c.rx, c.ry = c.v:getX(), c.v:getY()
                HN.Drive.backUp(d0, c.f, c.rx, c.ry, HN.now(), "the test", false)
                d0.back.least = 9
            elseif c.rx ~= nil and d0.back ~= nil then
                c.rev = max(c.rev or 0, dist(c.v, c.rx, c.ry))
                c.d0 = d0
                c.revBent = max(c.revBent or 0, math.min(a, abs(360 - a)))
            end
        end
        if d0 ~= nil and d0.back ~= nil then
            local w = d0.turning or 0
            if abs(w) > 0.52 then
                if c.shook ~= nil and c.shook * w < 0 then c.shakes = (c.shakes or 0) + 1 end
                c.shook = w
            end
        end
        if c.logAt2 == nil or HN.now() - c.logAt2 > (d0 ~= nil and d0.back ~= nil and 240 or c.slow and 3000 or 700) then
            c.logAt2 = HN.now()
            HN.log("HAUL " .. r1(s) .. "s car " .. r1(c.v:getX()) .. "," .. r1(c.v:getY()) .. " trailer " .. r1(c.o:getX()) .. "," .. r1(c.o:getY()) .. ", " .. HN.round(c.v:getCurrentSpeedKmHour()) .. " km/h, bent " .. HN.round(math.min(a, abs(360 - a)))
                .. (d0 ~= nil and d0.back ~= nil and " BACK turning " .. r1((d0.turning or 0) * 57.3) .. " deg/s, " .. r1((d0.back.short or 0) * 57.3) .. " short, side push " .. r1(d0.sideOut or 0) .. " held " .. r1(d0.back.push or 0) .. " shakes " .. (c.shakes or 0) or ""))
        end
        local where = " at " .. HN.round(c.v:getX()) .. "," .. HN.round(c.v:getY()) .. ", " .. HN.round(c.gone) .. " tiles on"
        if HN.CarExtras.towing(c.v) ~= c.o then return "it came loose" .. where .. " (" .. tostring((HN.Drive.last or {}).why) .. ")" end
        if gap > c.gap0 + 3 then return "it is " .. r1(gap) .. " tiles behind (" .. r1(c.gap0) .. " when hitched)" .. where end
        if HN.Drive.of(c.v) == nil then
            local why = HN.Drive.last ~= nil and HN.Drive.last.why or "?"
            if why ~= "there" or c.gone < least then return "the drive ended" .. where .. ": " .. tostring(why) end
            if reverse and (c.rev or 0) < 5 then return "backing up round the corner they got only " .. r1(c.rev or 0) .. " tiles (bent " .. HN.round(c.revBent or 0) .. " degrees; behind: " .. tostring(c.d0 ~= nil and c.d0.behind) .. ")" end
            if reverse then say(c, "back round the corner " .. r1(c.rev) .. " tiles, bent " .. HN.round(c.revBent) .. " degrees at most; then on") end
            local hurt = c.hurt0
            for i = 0, c.o:getPartCount() - 1 do hurt = hurt - c.o:getPartByIndex(i):getCondition() end
            if not HN.CarExtras.unhitch(c.v) or HN.CarExtras.towing(c.v) ~= nil then return "there, and it cannot be unhitched" end
            say(c, HN.round(c.gone) .. " tiles in " .. HN.round(s) .. " s, " .. HN.round(c.top) .. " km/h at most, the trailer " .. r1(c.gap0) .. " to " .. r1(c.gap) .. " tiles behind, bent " .. HN.round(c.bend) .. " degrees at most, "
                .. ((HN.Drive.count.backs or 0) - c.backs0) .. " time(s) backed up, " .. ((HN.Drive.count.crash or 0) - c.crash0) .. " knock(s), " .. HN.round(hurt) .. " off its condition; unhitched")
            return true
        end
        if s > limit then return limit .. " s, and " .. HN.round(c.gone) .. " tiles on" .. where end
    end
end
feat("trailer", "A trailer down the road", function(c) return rig(c, 44) end, { hitchAsk, hitched,
    function(c, s)
        if s < 1 then return nil end
        local b = c.b
        local far = b[4] - 3
        local ex, ey = b[1] + b[3][1] * far + 0.5, b[2] + b[3][2] * far + 0.5
        while far > 30 and RT.edgeDist(ex, ey) < HN.Drive.EDGE + 3 do
            far = far - 3
            ex, ey = b[1] + b[3][1] * far + 0.5, b[2] + b[3][2] * far + 0.5
        end
        if RT.edgeDist(ex, ey) < HN.Drive.EDGE + 3 then return "NOT RUN: the street ends at the edge of the ground" end
        return off(c, s, { c.v:getX(), c.v:getY(), ex, ey })
    end, hauled(20, 60) })

local function bendWay(x, y, h0)
    local best, bs, deg = nil, nil, nil
    for r = 28, 70, 6 do for k = 0, 23 do
        local ex, ey = HN.Streets.near(x + math.cos(k * 0.2618) * r, y + math.sin(k * 0.2618) * r, 25)
        if ex ~= nil and RT.edgeDist(ex, ey) >= HN.Drive.EDGE + 5 then
            local q = HN.Cars.streets(x, y, ex, ey)
            local p = q ~= nil and q.lane or nil
            if p ~= nil and #p >= 6 then
                local turn, len, last, inside, first = 0, 0, h0, true, nil
                for i = 1, #p / 2 - 1 do
                    local dx, dy = p[i * 2 + 1] - p[i * 2 - 1], p[i * 2 + 2] - p[i * 2]
                    local l = sqrt(dx * dx + dy * dy)
                    if l > 0.4 then
                        local a = math.atan2(dy, dx)
                        local t = abs(math.deg(a - last))
                        t = math.min(t, abs(360 - t))
                        first = first or t
                        turn, last, len = turn + t, a, len + l
                    end
                    if RT.edgeDist(p[i * 2 + 1], p[i * 2 + 2]) < HN.Drive.EDGE + 3 then inside = false end
                end
                if inside and first ~= nil and first < 50 and turn >= 70 and turn <= 300 and len >= 30 and len <= 170 and (bs == nil or len + turn * 0.2 > bs) then best, bs, deg = { ex, ey }, len + turn * 0.2, turn end
            end
        end
    end end
    return best, deg
end
local bendRig = function(c)
    local b = HN.CarPowerTest.straight(c.px, c.py, c.z)
    if b == nil or b[4] < 16 then return "no straight street to begin on" end
    for _, back in ipairs({ false, true }) do
        for _, at in ipairs({ 0, 0.3, 0.6 }) do
            if c.way == nil then
                local d = back and { -b[3][1], -b[3][2], ({ N = "S", S = "N", E = "W", W = "E" })[b[3][3]] } or b[3]
                local n = floor((b[4] - 12) * at)
                local sx, sy = b[1] + d[1] * n, b[2] + d[2] * n
                if back then sx, sy = b[1] + b[3][1] * (b[4] - 1 - n), b[2] + b[3][2] * (b[4] - 1 - n) end
                c.way, c.turned = bendWay(sx + d[1] * 7, sy + d[2] * 7, math.atan2(d[2], d[1]))
                if c.way ~= nil then c.b1 = { sx, sy, d, 14 } end
            end
        end
    end
    if c.way == nil then return "no street corner about to go round" end
    HN.log("HAUL the way: to " .. r1(c.way[1]) .. "," .. r1(c.way[2]) .. ", " .. HN.round(c.turned) .. " degrees of turning")
    return rig(c, 0, c.b1)
end
local bendGo = function(c, s)
        if s < 1 then return nil end
        return off(c, s, HN.Cars.way(c.v:getX(), c.v:getY(), c.way[1], c.way[2]))
    end
feat("trailerbend", "A trailer round corners", bendRig, { hitchAsk, hitched, bendGo, hauled(25, 90) })
feat("trailerreverse", "Backwards round a corner with a trailer", bendRig, { hitchAsk, hitched, bendGo, hauled(25, 120, true) }, 130)

feat("trailerwreck", "A trailer past a wreck", function(c) return rig(c, 52) end, { hitchAsk, hitched,
    function(c, s)
        if s < 1 then return nil end
        local b = c.b
        if c.o4 == nil then
            c.o4 = car(c, "Base.CarNormal", b[1] + b[3][1] * 31, b[2] + b[3][2] * 31, b[3][2] ~= 0 and "E" or "S", 0)
            if c.o4 == nil then return "NOT RUN: no room for a wreck" end
            return nil
        end
        if s < 3 then return nil end
        local far = math.min(b[4] - 3, 62)
        local ex, ey = b[1] + b[3][1] * far, b[2] + b[3][2] * far
        while far > 46 and RT.edgeDist(ex, ey) < HN.Drive.EDGE + 4 do
            far = far - 2
            ex, ey = b[1] + b[3][1] * far, b[2] + b[3][2] * far
        end
        local q = HN.Cars.way(c.v:getX(), c.v:getY(), ex, ey)
        return off(c, s, q)
    end, hauled(30, 90) })

feat("trailerback", "Backing up with a trailer", function(c) return rig(c, 48) end, { hitchAsk, hitched,
    function(c, s)
        if s < 1 then return nil end
        local b = c.b
        if c.o4 == nil then
            local n = c.nAt + select(2, HN.Drive.size(c.v)) + 3
            c.o4 = car(c, "Base.CarNormal", b[1] + b[3][1] * n, b[2] + b[3][2] * n, b[3][2] ~= 0 and "E" or "S", 0)
            if c.o4 == nil then return "NOT RUN: no room for a wreck" end
            return nil
        end
        if s < 3 then return nil end
        local far = 44
        return off(c, s, HN.Cars.way(c.v:getX(), c.v:getY(), b[1] + b[3][1] * far, b[2] + b[3][2] * far))
    end, hauled(20, 90) })

feat("haul", "The long haul", function(c)
    local d = HN.ChauffeurTest.DEST
    if d == nil then return "say where to: driveto:x,y" end
    c.way = { d.x, d.y }
    return rig(c, 24)
end, { hitchAsk, hitched,
    function(c, s)
        if s < 1 then return nil end
        local q = HN.Cars.way(c.v:getX(), c.v:getY(), c.way[1], c.way[2])
        if q.exact == nil then return "no way there by the streets" end
        c.slow = true
        HN.log("HAUL: " .. Test.TRUCK .. " and " .. Test.TRAILER .. ", " .. HN.round(q.len or 0) .. " tiles to go")
        return off(c, s, q)
    end, hauled(100, 1500) }, 1600)
FEATS[#FEATS].alone = true

feat("lift", "Somebody on a long way", function(c)
    local x, y = place(c.px, c.py, c.z, 5)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.a = person(c, x + 4, y)
    if c.a == nil then return "no room" end
    if not sit(c, c.v, 0) then return "you could not be sat in it" end
    HN.Travel.start(c.a, "find", x + 600, y, { back = true })
end, {
    function(c, s)
        if c.a.tv == nil then return "they have no way to go" end
        if c.a.tv.st == "go" and HN.Lift.way(c.a, c.key) ~= nil then
            if not HN.Lift.take(c.a, c.key) then return "asked in, they do not come" end
            return true
        end
        if s > 20 then return "nobody who would want a lift (" .. tostring(c.a.tv.st) .. ")" end
    end,
    function(c, s)
        if c.a.ride ~= nil then
            say(c, "in after " .. HN.round(s) .. " s")
            c.a.lift.x, c.a.lift.y = floor(c.v:getX()), floor(c.v:getY())
            return true
        end
        if s > 40 then return "asked in, and not in the car after 40 s" end
    end,
    function(c, s)
        if c.a.ride == nil and c.a.lift == nil then
            if c.a.party ~= nil then return "out, and still with you" end
            say(c, "out where they wanted to be, and on their own again")
            return true
        end
        if s > 15 then return "there, and they stay in the car" end
    end,
})

feat("caller", "People who come to you by car", function(c)
    local V, St = HN.Visit, HN.Streets
    local hx, hy = nil, nil
    for k = 0, 7 do
        local a = k * math.pi / 4
        local qx, qy = St.near(c.px + math.cos(a) * 420, c.py + math.sin(a) * 420, 60)
        if qx ~= nil and hx == nil and HN.Cars.streets(qx, qy, c.px, c.py) ~= nil then hx, hy = floor(qx), floor(qy) end
    end
    if hx == nil then return "no streets some 420 tiles off that lead here" end
    c.hh = "hntestCar"
    Store.houses("hh")[c.hh] = { b = "hntestC", x = hx, y = hy, z = 0, at = HN.Places.now() }
    c.w = {}
    for i = 1, 2 do
        local rec = { id = Store.newId(), x = hx, y = hy, z = 0, born = floor(getGameTime():getWorldAgeHours()) }
        HN.Look.newLook(rec) HN.Look.newName(rec) HN.Traits.makePerson(rec) Store.add(rec)
        c.made[#c.made + 1] = rec.id
        rec.hh = c.hh
        rec.home = { b = "hntestC", x = hx, y = hy, z = 0, q = 50, at = HN.Places.now() }
        for k2, v in pairs({ trust = 55, kindness = 55, caution = 45, loner = 40, nerve = 60, temper = 45, loyalty = 60 }) do rec.pe[k2] = v end
        for _, k2 in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k2, 0) end
        c.w[i] = rec
    end
    c.w[1].car = HN.Cars.paperCar(c.w[1], hx, hy, HN.Places.now(), false, 0.2, 0.9)
    c.w[1].car.parts[1].a = 35
    over(c, HN.Wheels, "more", function() return 40 end)
    HN.House.touch() HN.Group.touch() HN.Group.sync()
    c.gid = c.w[1].grp
    if c.gid == nil then return "the two are no group" end
    V.testHome = { x = c.px, y = c.py, z = 0 }
    c.was[#c.was + 1] = { V, "testHome", nil }
    V.know(c.gid, c.key, V.testHome)
    local v, why = V.start(c.gid, "ask", c.key, { c.w[1], c.w[2] }, { kind = "food" }, HN.Group.now())
    if v == nil then return "nobody set out (" .. tostring(why) .. ")" end
    c.vis = v
    c.n0, c.h0 = HN.CarTrips.count.visit, HN.CarTrips.count.home
end, {
    function(c, s)
        if HN.CarTrips.count.visit > c.n0 then
            local v = HN.Ride.cars[c.w[1].id] or HN.Ride.cars[c.w[2].id]
            if v ~= nil then c.v = v c.cars[#c.cars + 1] = v end
            say(c, "driving up after " .. HN.round(s) .. " s")
            return true
        end
        if HN.Visit.all()[c.vis.id] == nil then return "they gave it up (" .. tostring(c.vis.res) .. ")" end
        if s > 150 then return "no car has driven up in 150 s (" .. tostring(c.vis.leg) .. ", car: " .. tostring(c.vis.car) .. ", " .. HN.round(sqrt(HN.dist2(c.w[1].x, c.w[1].y, c.px, c.py))) .. " tiles off, " .. (RT.bodies[c.w[1].id] ~= nil and "seen" or "on paper") .. ")" end
    end,
    function(c, s)
        if c.v == nil then c.v = HN.Ride.cars[c.w[1].id] or HN.Ride.cars[c.w[2].id] if c.v ~= nil then c.cars[#c.cars + 1] = c.v end end
        if c.v ~= nil and s > 3 and HN.Drive.of(c.v) == nil and c.w[1].ride == nil and c.w[2].ride == nil then
            local d = dist(c.v, c.px, c.py)
            if d > 45 then return "they left the car " .. HN.round(d) .. " tiles from your place (" .. tostring((HN.Drive.last or {}).why) .. ")" end
            say(c, "both out, the car " .. HN.round(d) .. " tiles from your door")
            c.vis.res, c.vis.leg = "said", "out"
            HN.Goals.news(c.w[1].id) HN.Goals.news(c.w[2].id)
            return true
        end
        if s > 100 then return "they are still in the car after 100 s" end
    end,
    function(c, s)
        local inN = (c.w[1].ride ~= nil and 1 or 0) + (c.w[2].ride ~= nil and 1 or 0)
        if HN.CarTrips.count.home > c.h0 and inN == 2 then say(c, "both in again and off home after " .. HN.round(s) .. " s") return true end
        if s > 90 then return "answered, and after 90 s they had not driven home (" .. inN .. " in the car, " .. (c.vis.onFoot and "on foot" or "not given up") .. ")" end
    end,
}, 160)

feat("raidcar", "What raiders do to your car", function(c)
    local x, y = place(c.px, c.py, c.z, 5)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.v:getModData().hnYours = true
    c.a = person(c, x + 2, y)
    if c.a == nil then return "no room" end
    c.a.carId = -1
    c.x, c.y = x, y
end, {
    function(c, s)
        if s < 1 then return nil end
        local w = { k = "raid", res = "won", x = c.x, y = c.y, who = { c.a.id } }
        local b = RT.bodies[c.a.id]
        local dx, dy = c.v:getX() + 2, c.v:getY()
        b:setX(dx) b:setY(dy) b:setLastX(dx) b:setLastY(dy)
        HN.CarTrips.yours(w, b, c.a)
        c.a.carId = nil
        local flat = 0
        for i = 0, c.v:getPartCount() - 1 do
            local p = c.v:getPartByIndex(i)
            if p:getWheelIndex() ~= -1 and p:getContainerContentType() == "Air" and p:getContainerContentAmount() <= 0.1 then flat = flat + 1 end
        end
        if not w.spoiled or flat < 2 then return flat .. " tyre(s) let down" end
        say(c, "two tyres let down")
        for i = 0, c.v:getPartCount() - 1 do
            local p = c.v:getPartByIndex(i)
            if p:getWheelIndex() ~= -1 and p:getContainerContentType() == "Air" then p:setContainerContentAmount(p:getContainerCapacity()) c.v:setTireInflation(p:getWheelIndex(), 1) end
        end
        over(c, HN.CarTheft, "free", function() return true end)
        w.spoiled = nil
        HN.CarTrips.yours(w, b, c.a)
        if c.a.carId ~= c.v:getSqlId() or c.v:getModData().hnYours == true then return "one without a car did not take it" end
        say(c, "or the car taken")
        return true
    end,
})

feat("prisoner", "Somebody on a rope", function(c)
    local x, y = place(c.px, c.py, c.z, 5)
    if x == nil then return "no open ground" end
    c.v = car(c, nil, x, y, "S", 25)
    if c.v == nil then return "no car" end
    c.a = person(c, x + 5, y)
    if c.a == nil then return "no room" end
    you(c, x + 6, y)
    HN.Held.take(c.a, c.key, Carry.read(instanceItem("Base.Rope")))
end, {
    function(c, s)
        if s < 2 then return nil end
        if not sit(c, c.v, 0) then return "you could not be sat in the car" end
        return true
    end,
    function(c, s)
        if c.a.held == nil then return "they are free" end
        if c.a.ride ~= nil then say(c, "in after " .. HN.round(s) .. " s") out(c) return true end
        if s > 40 then return "you sit in the car, and they are not in it after 40 s (" .. tostring((RT.walkState(c.a.id).goal or {}).name) .. ")" end
    end,
    function(c, s)
        if c.a.ride == nil then say(c, "out with you") return true end
        if s > 15 then return "you are out, and they stay in the car" end
    end,
})

local step
local function begin(c)
    c.i = c.i + 1
    local f = c.list[c.i]
    if f == nil then
        RT.talkTesting = nil
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        HN.Party.testing = c.partyTesting
        local bad = {}
        for i = 1, #c.out do if c.out[i][2] ~= "PASS" then bad[#bad + 1] = c.out[i][1] .. " " .. c.out[i][2] end end
        local fail = false
        for i = 1, #c.out do if c.out[i][2] == "FAIL" then fail = true end end
        return RT.say(c.player, "CAR FEATURES TEST " .. (#bad == 0 and "PASS" or fail and "FAIL" or "NOT PROVEN") .. ": " .. (#c.out - #bad) .. " of " .. #c.out .. " passed" .. (#bad > 0 and "; " .. table.concat(bad, ", ") or ""))
    end
    c.words, c.n = {}, 0
    for _, k in ipairs({ "v", "o", "a", "d", "f", "b", "w", "x", "y", "x0", "y0", "k", "p", "item", "gun", "gone", "tries", "shots", "mx", "my", "o2", "o3", "at2", "gap2", "stale", "o4", "way", "b1", "logAt2", "turned", "rx", "ry", "rev", "slow", "revBent", "gh", "d0", "gone", "bend", "hx", "hy", "g0", "s0", "n0", "h0", "h1", "h2" }) do c[k] = nil end
    you(c, c.px, c.py)
    c.wait = HN.now() + 2500
    c.f0 = f
    RT.after(0.25, step)
end
local function finish(c, verdict, text)
    local f = c.f0
    c.out[#c.out + 1] = { f.name, verdict }
    HN.log("CARFEAT " .. f.name .. " " .. verdict .. ": " .. f.title .. ": " .. text .. (verdict ~= "PASS" and #c.words > 0 and " (so far: " .. table.concat(c.words, "; ") .. ")" or ""))
    if verdict ~= "PASS" and HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_feat_" .. f.name .. ".png") end
    HN.tryOnce("carfeat.clean", clean, c)
    HN.disabled["carfeat.clean"] = nil
    RT.after(1.5, function() begin(c) end)
end
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carfeat" then return end
    local now, f = HN.now(), c.f0
    if c.n == 0 then
        if now < c.wait then return RT.after(0.25, step) end
        local ok, why = pcall(f.setup, c)
        if not ok then return finish(c, "FAIL", "the test itself broke: " .. tostring(why)) end
        if why ~= nil then return finish(c, "NOT RUN", why) end
        c.n, c.at = 1, HN.now()
        return RT.after(0.25, step)
    end
    if c.v ~= nil and c.v:isRemovedFromWorld() and f.name ~= "caller" then return finish(c, "FAIL", "the car went away") end
    for i = 1, #c.made do if Store.get(c.made[i]) == nil then return finish(c, "FAIL", "somebody of the test is gone") end end
    local s = (now - c.at) / 1000
    local ok, r = pcall(f.steps[c.n], c, s)
    if not ok then return finish(c, "FAIL", "the test itself broke at step " .. c.n .. ": " .. tostring(r)) end
    if type(r) == "string" then
        if string.find(r, "^NOT RUN: ") then return finish(c, "NOT RUN", string.sub(r, 10)) end
        return finish(c, "FAIL", r)
    end
    if r == true then
        c.n, c.at = c.n + 1, now
        if f.steps[c.n] == nil then return finish(c, "PASS", table.concat(c.words, "; ")) end
    elseif s > (f.limit or 120) then return finish(c, "FAIL", "step " .. c.n .. " took more than " .. (f.limit or 120) .. " s") end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car features test: a test is already running") end
    local only, list = Test.ONLY, {}
    Test.ONLY = nil
    for i = 1, #FEATS do if only == nil and not FEATS[i].alone or only ~= nil and string.find("," .. only .. ",", "," .. FEATS[i].name .. ",", 1, true) ~= nil then list[#list + 1] = FEATS[i] end end
    if #list == 0 then return RT.say(player, "CAR FEATURES TEST NOT RUN: nothing called " .. tostring(only)) end
    local c = { kind0 = "carfeat", player = player, key = HN.Grudge.key(player), px = floor(player:getX()), py = floor(player:getY()), z = floor(player:getZ()), list = list, i = 0, out = {},
        made = {}, cars = {}, zeds = {}, items = {}, was = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, partyTesting = HN.Party.testing }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Party.testing = false, false, false, true
    RT.say(player, "Car features test: hands off, " .. (#list > 3 and "about fifteen minutes" or "a few minutes"))
    begin(c)
end
if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.carfeat = 2400 end

return Test
