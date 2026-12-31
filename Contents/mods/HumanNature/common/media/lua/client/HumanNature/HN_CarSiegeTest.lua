require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body = HN.RT, HN.Store, HN.Body

local Test = {}
HN.CarSiegeTest = Test
Test.CAR = "Base.CarNormal"
Test.DEAD = 5
Test.MOST_S = 110
Test.DIED = nil

local function open(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and sq:isOutside() and not sq:isVehicleIntersecting() and not sq:HasTree()
end
local function place(px, py, z)
    for r = 9, 30 do
        for ox = -r, r do
            for oy = -r, r do
                if math.max(math.abs(ox), math.abs(oy)) == r then
                    local ok = true
                    for dx = -6, 6 do for dy = -6, 6 do if ok and not open(px + ox + dx, py + oy + dy, z) then ok = false end end end
                    if ok then return px + ox, py + oy end
                end
            end
        end
    end
    return nil
end

local function clear(c)
    HN.Drive.BLIND = nil
    for _, z in ipairs(c.zeds or {}) do if z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
    c.zeds = {}
    if c.v ~= nil and not c.v:isRemovedFromWorld() then
        if c.player:getVehicle() ~= nil then c.v:setRegulator(false) c.v:exit(c.player) end
        HN.Drive.stop(c.v, "stopped")
        for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil and r.ride ~= nil then HN.Ride.alight(r.id, "the test is over") end end
        c.v:permanentlyRemove()
    end
    c.v = nil
    local left = {}
    for i = 1, #c.made do if Store.get(c.made[i]) ~= nil then left[#left + 1] = c.made[i] end end
    if c.stay ~= nil then HN.Ride.stayHook, c.stay = c.stay[1], nil end
    RT.dropPeople(left)
    c.made = {}
end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("siegetest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        clear(c)
        if c.px ~= nil then c.player:teleportTo(c.px, c.py, c.z) end
    end)
    RT.say(c.player, text .. (#c.words > 0 and " (" .. table.concat(c.words, "; ") .. ")" or ""))
end

local function newCar(script, x, y, z, dir, fuel)
    local v = addVehicleDebug(script, IsoDirections[dir], nil, getCell():getGridSquare(x, y, z))
    if v == nil then return nil end
    v:repair()
    v:setEngineFeature(100, 40, v:getEnginePower())
    v:setAlarmed(false)
    v:setHotwired(true)
    for i = 0, v:getPartCount() - 1 do
        local d = v:getPartByIndex(i):getDoor()
        if d ~= nil then d:setLocked(false) end
    end
    local tank = v:getPartById("GasTank")
    if tank ~= nil then tank:setContainerContentAmount(fuel) end
    return v
end
local function person(c, x, y, z)
    local sq = Body.findFreeSquare(x, y, z, 0, 5)
    if sq == nil then return nil end
    local rec, body = RT.newPerson(sq)
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.hh = nil, nil, nil, nil, nil, nil
    for k, v in pairs({ trust = 50, kindness = 50, caution = 50, loner = 45, nerve = 50, temper = 50 }) do rec.pe[k] = v end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    rec.tvD = math.floor(HN.Places.now() / 1440)
    return rec, body
end
local function hurt(rec)
    local n = 0
    for _, p in pairs(rec.hp or {}) do if type(p) == "table" then for k in pairs(p) do if k == "sc" or k == "cu" or k == "bi" or k == "dw" then n = n + 1 end end end end
    return n
end

local crowd
local function board(c, fuel)
    clear(c)
    local v = newCar(Test.CAR, c.x, c.y, c.z, "S", fuel)
    if v == nil then return false end
    c.v = v
    for seat = 0, 1 do
        local dx, dy = HN.Ride.doorSpot(v, seat)
        local rec, body = person(c, math.floor(dx), math.floor(dy), c.z)
        if rec == nil then return false end
        HN.Ride.board(body, rec, RT.walkState(rec.id), v, seat)
        if seat == 1 then rec.party = { w = c.made[1], at = HN.now(), why = "love" } HN.Party.touch() end
    end
    local stay, a0, b0 = HN.Ride.stayHook, c.made[1], c.made[2]
    c.stay = { stay }
    HN.Ride.stayHook = function(r, v1) return r.id == a0 or r.id == b0 or stay ~= nil and stay(r, v1) end
    c.a, c.b = c.made[1], c.made[2]
    for i = 1, Test.DEAD do
        local a = i * 6.283 / Test.DEAD
        local sq = Body.findFreeSquare(math.floor(v:getX() + math.cos(a) * 7), math.floor(v:getY() + math.sin(a) * 7), c.z, 0, 3)
        if sq ~= nil then
            local z = createZombie(sq:getX() + 0.5, sq:getY() + 0.5, c.z, nil, 0, IsoDirections.S)
            if z ~= nil then z:faceLocationF(v:getX(), v:getY()) c.zeds[#c.zeds + 1] = z end
        end
    end
    c.at, c.bites0, c.away0, c.out0 = HN.now(), HN.CarSiege.count.bites, HN.CarSiege.count.away, HN.CarSiege.count.out
    c.saw, c.glass, c.x0, c.y0 = nil, nil, v:getX(), v:getY()
    return #c.zeds >= 3
end
crowd = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carcrowd" then return end
    local S, now, v = HN.CarSiege, HN.now(), c.v
    if v == nil or v:isRemovedFromWorld() then return done(c, "CAR IN A CROWD TEST FAIL: the car went away at " .. c.n) end
    local s = HN.round((now - c.at) / 100) / 10
    local on = 0
    for _, z in ipairs(c.zeds) do local t = z:getTarget() if t ~= nil and HN.Ride.hidden[t] ~= nil then on = on + 1 end end
    if c.saw == nil and on > 0 then c.saw = s c.words[#c.words + 1] = c.n .. ": " .. on .. " of the dead after them in the car after " .. s .. " s" end
    if c.glass == nil then
        for seat = 0, 1 do
            local w = v:getPassengerDoor(seat):getChildWindow()
            if w ~= nil and (w:getInventoryItem() == nil or w:getWindow():isDestroyed()) then c.glass = s c.words[#c.words + 1] = "a window broken after " .. s .. " s" break end
        end
    end
    if c.logAt == nil or now - c.logAt > 3000 then
        c.logAt = now
        local states = {}
        for i, z in ipairs(c.zeds) do states[i] = tostring(z:getCurrentStateName()) .. (z:getTarget() ~= nil and "+" or "") .. " " .. HN.round(math.sqrt(HN.dist2(z:getX(), z:getY(), v:getX(), v:getY())) * 10) / 10 end
        HN.log("CROWD " .. c.n .. " " .. s .. "s: " .. table.concat(states, ", "))
    end
    if c.n == "empty" then
        local a, b = Store.get(c.a), Store.get(c.b)
        local bites, out = S.count.bites - c.bites0, S.count.out - c.out0
        if bites > 0 and not c.bitten then c.bitten = true c.words[#c.words + 1] = "bites through the window after " .. s .. " s" end
        if c.glass ~= nil and (out > 0 or (a == nil or b == nil)) then
            c.words[#c.words + 1] = (out > 0 and "out of the car and away" or "one of them dead") .. " after " .. s .. " s"
            c.n = "full"
            if not board(c, 30) then return done(c, "CAR IN A CROWD TEST NOT RUN: no room for the second half") end
        elseif s > Test.MOST_S then
            if c.saw == nil then return done(c, "CAR IN A CROWD TEST FAIL: none of the dead went after the people in the car in " .. Test.MOST_S .. " s") end
            if c.glass == nil then return done(c, "CAR IN A CROWD TEST FAIL: the dead did not break a window in " .. Test.MOST_S .. " s") end
            return done(c, "CAR IN A CROWD TEST FAIL: a broken window, and nobody bitten and nobody out in " .. Test.MOST_S .. " s")
        end
    else
        local d = math.sqrt(HN.dist2(v:getX(), v:getY(), c.x0, c.y0))
        if S.count.away > c.away0 and d > 12 then
            c.words[#c.words + 1] = "with petrol: driven off after " .. s .. " s"
            return done(c, "CAR IN A CROWD TEST PASS: the dead get at people in a car, and they do something about it")
        elseif s > 60 then return done(c, "CAR IN A CROWD TEST FAIL: with petrol in the tank they did not drive off in 60 s (" .. (S.count.away - c.away0) .. " starts, " .. HN.round(d) .. " tiles)") end
    end
    RT.after(0.25, crowd)
end
function Test.crowd(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car in a crowd: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local x, y = place(px, py, z)
    if x == nil then return RT.say(player, "CAR IN A CROWD TEST NOT RUN: no open ground near you") end
    local c = { kind0 = "carcrowd", player = player, x = x, y = y, z = z, made = {}, zeds = {}, words = {}, n = "empty", walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.carcrowd = Test.MOST_S + 90 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    if not board(c, 0) then return done(c, "CAR IN A CROWD TEST NOT RUN: no car, or no room for them") end
    RT.say(player, "Car in a crowd: hands off, two minutes or so")
    crowd()
end

local run
local function setUp(c)
    clear(c)
    local b = c.run
    local v = newCar(Test.CAR, b[1] + b[3][1] * 3, b[2] + b[3][2] * 3, c.z, b[3][3], 30)
    if v == nil then return false end
    c.v = v
    local rec, body = person(c, b[1] + b[3][1] * 28, b[2] + b[3][2] * 28, c.z)
    if rec == nil then return false end
    c.victim = rec.id
    rec.hp = nil
    RT.standBy(rec.id)
    c.at, c.t = HN.now(), nil
    return true
end
run = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "runover" then return end
    local now, v, b = HN.now(), c.v, c.run
    if v == nil or v:isRemovedFromWorld() then return done(c, "RUN OVER TEST FAIL: the car went away") end
    local rec, body = Store.get(c.victim), RT.bodies[c.victim]
    if now - c.at > 40000 then return done(c, "RUN OVER TEST FAIL: " .. c.n .. ": nobody was hit in 40 s (the car went " .. HN.round(math.sqrt(HN.dist2(v:getX(), v:getY(), b[1] + b[3][1] * 3, b[2] + b[3][2] * 3))) .. " tiles, " .. HN.round(math.abs(v:getCurrentSpeedKmHour())) .. " km/h now)") end
    if c.t == nil then
        if now - c.at < 1500 then return RT.after(0.1, run) end
        if body == nil then return done(c, "RUN OVER TEST NOT RUN: whoever should stand in the street is gone") end
        if c.n == "you" then
            if not v:enter(0, c.player) then return done(c, "RUN OVER TEST NOT RUN: you could not be sat in the car") end
            HN.CarPowerTest.nose(v, b[3])
            v:tryStartEngine(true)
        else
            local dx, dy = HN.Ride.doorSpot(v, 0)
            local r2, b2 = person(c, math.floor(dx), math.floor(dy), c.z)
            if r2 == nil then return done(c, "RUN OVER TEST NOT RUN: no room for a driver") end
            c.driver = r2.id
            HN.Drive.BLIND = true
            local d, why = HN.Drive.take(b2, r2, RT.walkState(r2.id), v, { v:getX(), v:getY(), b[1] + b[3][1] * 40 + 0.5, b[2] + b[3][2] * 40 + 0.5 }, 45)
            if d == nil then return done(c, "RUN OVER TEST FAIL: ours could not take the wheel: " .. tostring(why)) end
            d.boarding = nil
        end
        c.t, c.run0 = now, HN.CarSiege.count.run
    end
    if body ~= nil and c.hit == nil then
        c.f3 = c.f3 or Vector3f.new()
        v:getForwardVector(c.f3)
        local fx, fy = c.f3:x(), c.f3:z()
        local l = math.max(0.001, math.sqrt(fx * fx + fy * fy))
        local far = 25 - math.sqrt(HN.dist2(v:getX(), v:getY(), b[1] + b[3][1] * 3, b[2] + b[3][2] * 3))
        if far > 3 then
            local x, y = v:getX() + fx / l * far, v:getY() + fy / l * far
            body:setX(x) body:setY(y) body:setLastX(x) body:setLastY(y)
        end
    end
    if c.n == "you" and v:isEngineRunning() and not v:isRegulator() then v:setRegulatorSpeed(45) v:setRegulator(true) end
    if HN.CarSiege.count.run > c.run0 then
        if c.hit == nil then c.hit = now c.kmh = math.abs(v:getCurrentSpeedKmHour()) end
        if now - c.hit < 1200 then return RT.after(0.1, run) end
        local st = RT.walkState(c.victim)
        local g = nil
        if rec ~= nil then
            if c.n == "you" then g = HN.Grudge.level ~= nil and HN.tryOnce("siegetest.g", HN.Grudge.level, rec, HN.Grudge.key(c.player), HN.Grudge.now()) or nil end
        end
        local n = rec ~= nil and hurt(rec) or nil
        local health = rec ~= nil and HN.Health.overall(rec) or 0
        c.words[#c.words + 1] = c.n .. ": hit at " .. HN.round(c.kmh) .. " km/h, " .. (rec == nil and "killed" or "health " .. HN.round(health) .. ", " .. n .. " wound(s), " .. (st.down ~= nil and "on the ground" or "on their feet")) .. (g ~= nil and ", grudge " .. HN.round(g) or "")
        if rec ~= nil and health >= 99 then return done(c, "RUN OVER TEST FAIL: hit by a car and not hurt") end
        if rec ~= nil and st.down == nil then return done(c, "RUN OVER TEST FAIL: hit by a car and still on their feet") end
        if c.n == "you" then
            c.n, c.hit = "ours", nil
            if not setUp(c) then return done(c, "RUN OVER TEST NOT RUN: no room for the second half") end
        else return done(c, "RUN OVER TEST PASS: a car hurts whoever it hits") end
    end
    RT.after(0.05, run)
end
function Test.over(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Run over: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local b = HN.CarPowerTest.straight(px, py, z)
    if b == nil or b[4] < 42 then return RT.say(player, "RUN OVER TEST NOT RUN: no straight street of 42 tiles near you") end
    local c = { kind0 = "runover", player = player, px = px, py = py, z = z, run = b, made = {}, zeds = {}, words = {}, n = "you", walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.runover = 120 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    if not setUp(c) then return done(c, "RUN OVER TEST NOT RUN: no car, or nobody to stand there") end
    run()
end

return Test
