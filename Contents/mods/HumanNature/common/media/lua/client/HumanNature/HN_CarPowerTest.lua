require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body = HN.RT, HN.Store, HN.Body

local Test = {}
HN.CarPowerTest = Test
Test.CARS = { { "Base.CarNormal" }, { "Base.VanSeats" }, { "Base.SportsCar" }, { "Base.CarNormal", 900 }, { "Base.PickUpTruck" }, { "Base.StepVan" } }
Test.MARKS = { 10, 20, 30, 40, 50, 60, 70, 80 }
Test.LEAST = 42
Test.RUN_S = 14
Test.WITHIN = 0.35

local DIRS = { { 1, 0, "E" }, { -1, 0, "W" }, { 0, 1, "S" }, { 0, -1, "N" } }

local function free(x, y, z)
    local kind, w, n, _, road = HN.Solid.at(x, y, z)
    if kind ~= nil or w or n or not road then return false end
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and sq:getVehicleContainer() == nil
end
local function straight(px, py, z)
    local best = nil
    for x = px - 60, px + 60, 3 do
        for y = py - 60, py + 60, 3 do
            if free(x, y, z) then
                for _, d in ipairs(DIRS) do
                    if not free(x - d[1] * 3, y - d[2] * 3, z) or best == nil then
                        local n = 0
                        while n < 90 do
                            local ax, ay = x + d[1] * n, y + d[2] * n
                            if not (free(ax, ay, z) and free(ax + d[2], ay + d[1], z) and free(ax - d[2], ay - d[1], z)) then break end
                            n = n + 1
                        end
                        if best == nil or n > best[4] then best = { x, y, d, n } end
                    end
                end
            end
        end
    end
    return best
end

Test.straight = straight
function Test.nose(v, d)
    HN.tryOnce("carpower.nose", function()
        local f = Vector3f.new()
        v:getForwardVector(f)
        local off = math.deg(math.atan2(d[2], d[1]) - math.atan2(f:z(), f:x()))
        if off > 180 then off = off - 360 elseif off < -180 then off = off + 360 end
        local ax, ay, az = v:getAngleX(), v:getAngleY(), v:getAngleZ()
        local function left()
            v:getForwardVector(f)
            local o = math.abs(math.deg(math.atan2(d[2], d[1]) - math.atan2(f:z(), f:x())))
            return math.min(o, math.abs(360 - o))
        end
        v:setAngles(ax, ay - off, az)
        if left() > math.abs(off) then v:setAngles(ax, ay + off, az) end
        v:getForwardVector(f)
        HN.log("POWER nose was " .. HN.round(off * 10) / 10 .. " degrees off, now " .. HN.round(math.deg(math.atan2(d[2], d[1]) - math.atan2(f:z(), f:x())) * 10) / 10)
    end)
end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("carpower.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        if c.v ~= nil and not c.v:isRemovedFromWorld() then
            if c.player:getVehicle() ~= nil then c.v:exit(c.player) end
            HN.Drive.stop(c.v, "stopped")
            for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil and r.ride ~= nil then HN.Ride.alight(r.id, "the test is over") end end
            c.v:permanentlyRemove()
        end
        RT.dropPeople(c.made)
        c.player:teleportTo(c.px, c.py, c.z)
    end)
    RT.say(c.player, text)
end

local step
local function setUp(c)
    local car = Test.CARS[c.i]
    local b = c.run
    local v = addVehicleDebug(car[1], IsoDirections[b[3][3]], nil, getCell():getGridSquare(b[1] + b[3][1] * 3, b[2] + b[3][2] * 3, c.z))
    if v == nil then return nil end
    v:repair()
    v:setEngineFeature(100, 40, v:getScript():getEngineForce())
    for i = 0, v:getPartCount() - 1 do
        local d = v:getPartByIndex(i):getDoor()
        if d ~= nil then d:setLocked(false) end
    end
    local tank = v:getPartById("GasTank")
    if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity()) end
    v:setAlarmed(false)
    v:setHotwired(true)
    if car[2] ~= nil then
        local _, box = HN.Car.boot(v)
        if box ~= nil then box:setCapacity(2000) for _ = 1, math.floor(car[2] / 20) do local it = instanceItem("Base.SheetMetal") it:setActualWeight(20) it:setCustomWeight(true) box:AddItem(it) end end
        v:updateTotalMass()
    end
    c.v, c.at, c.t0, c.marks, c.top = v, HN.now(), nil, {}, 0
    return v
end
local function describe(m)
    local out = {}
    for i = 1, #Test.MARKS do if m.marks[Test.MARKS[i]] ~= nil then out[#out + 1] = Test.MARKS[i] .. " in " .. HN.round(m.marks[Test.MARKS[i]] * 10) / 10 end end
    return table.concat(out, ", ") .. "; top " .. HN.round(m.top)
end
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carpower" then return end
    local now, v, b = HN.now(), c.v, c.run
    if v ~= nil and v:isRemovedFromWorld() then return done(c, "CAR POWER TEST FAIL: the car went away") end
    if v == nil then
        if setUp(c) == nil then return done(c, "CAR POWER TEST NOT RUN: the game would not make " .. tostring(Test.CARS[c.i][1])) end
        return RT.after(1.2, step)
    end
    if c.n == "seat" then
        if c.who == "you" then
            if not v:enter(0, c.player) then return done(c, "CAR POWER TEST NOT RUN: you could not be sat in the car") end
            v:tryStartEngine(true)
        else
            local dx, dy = HN.Ride.doorSpot(v, 0)
            local rec, body = RT.newPerson(getCell():getGridSquare(math.floor(dx), math.floor(dy), c.z))
            if body == nil then return done(c, "CAR POWER TEST NOT RUN: no room for a driver") end
            c.made[#c.made + 1] = rec.id
            RT.standBy(rec.id)
            local ex, ey = b[1] + b[3][1] * (b[4] - 4) + 0.5, b[2] + b[3][2] * (b[4] - 4) + 0.5
            local d, why = HN.Drive.take(body, rec, RT.walkState(rec.id), v, { v:getX(), v:getY(), ex, ey }, v:getMaxSpeed(), "danger")
            if d == nil then return done(c, "CAR POWER TEST FAIL: ours could not take the wheel: " .. tostring(why)) end
            c.id = rec.id
        end
        c.x0, c.y0, c.n, c.at = v:getX(), v:getY(), "start", now
        if c.who == "you" then
            Test.nose(v, b[3])
        end
    elseif c.n == "start" then
        if v:isEngineRunning() then
            if c.who == "you" then v:setRegulatorSpeed(v:getMaxSpeed()) v:setRegulator(true) end
            c.n, c.at = "go", now
        elseif now - c.at > 20000 then return done(c, "CAR POWER TEST FAIL: the engine did not start") end
    elseif c.n == "go" then
        local kmh = math.abs(v:getCurrentSpeedKmHour())
        local d = math.sqrt(HN.dist2(v:getX(), v:getY(), c.x0, c.y0))
        if c.t0 == nil and kmh > 1 then c.t0 = now end
        if kmh > c.top then c.top = kmh end
        if c.t0 ~= nil and (c.traceAt == nil or now - c.traceAt >= 100) then
            c.traceAt = now
            local d2 = c.who == "ours" and HN.Drive.of(v) or nil
            c.trace = c.trace or {}
            c.trace[#c.trace + 1] = HN.round((now - c.t0) / 100) / 10 .. ":" .. HN.round(kmh * 10) / 10 .. (d2 ~= nil and "/" .. HN.round((d2.aOut or 0) * 100) / 100 or "")
        end
        for i = 1, #Test.MARKS do
            local m = Test.MARKS[i]
            if kmh >= m and c.marks[m] == nil and c.t0 ~= nil then c.marks[m] = (now - c.t0) / 1000 end
        end
        if d >= (b[4] - 7) * 0.62 or now - c.at > Test.RUN_S * 1000 then
            local r = { marks = c.marks, top = c.top }
            local car = Test.CARS[c.i]
            HN.log("PULL " .. car[1] .. (car[2] ~= nil and "+" or "") .. " " .. c.who .. " " .. table.concat(c.trace or {}, " "))
            c.trace, c.traceAt = nil, nil
            HN.log("POWER " .. car[1] .. (car[2] ~= nil and " +" .. car[2] .. " kg" or "") .. ", " .. c.who .. ": " .. describe(r) .. " km/h; power " .. v:getEnginePower() .. ", mass " .. HN.round(v:getMass()) .. ", max " .. HN.round(v:getMaxSpeed())
                .. ", off road " .. tostring(v:getOffroadEfficiency()) .. ", " .. HN.round(d) .. " tiles in " .. HN.round((now - (c.t0 or now)) / 100) / 10 .. " s")
            if c.who == "you" then
                v:setRegulator(false)
                v:exit(c.player)
                c.yours = r
            else
                HN.Drive.stop(v, "stopped")
                HN.Ride.alight(c.id, "the test is over")
                RT.dropPeople(c.made)
                c.made = {}
                local worst = 0
                for i = 1, #Test.MARKS do
                    local m = Test.MARKS[i]
                    local y, o = c.yours.marks[m], r.marks[m]
                    if y ~= nil and o ~= nil and m >= 20 then worst = math.max(worst, math.abs(o - y) / math.max(1, y)) end
                end
                c.words[#c.words + 1] = car[1] .. (car[2] ~= nil and " loaded" or "") .. ": " .. HN.round(worst * 100) .. "% off, top " .. HN.round(c.yours.top) .. " / " .. HN.round(r.top)
                if worst > Test.WITHIN then c.bad = true end
            end
            v:permanentlyRemove()
            c.v, c.n = nil, "seat"
            if c.who == "you" then c.who = "ours" else c.who, c.i = "you", c.i + 1 end
            if Test.CARS[c.i] == nil then return done(c, "CAR POWER TEST " .. (c.bad and "FAIL" or "PASS") .. ": ours against yours (" .. table.concat(c.words, "; ") .. ")") end
            if c.ticking then return end
            return RT.after(1, step)
        end
    end
    if c.n == "go" then
        if not c.ticking then
            c.ticking = true
            local tick = nil
            tick = function()
                if RT.talkTesting ~= c or c.n ~= "go" then
                    c.ticking = nil
                    Events.OnTick.Remove(tick)
                    if RT.talkTesting == c then RT.after(0.25, step) end
                    return
                end
                HN.tryOnce("carpower.tick", step)
            end
            Events.OnTick.Add(tick)
        end
        return
    end
    RT.after(0.05, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car power test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local b = straight(px, py, z)
    if b == nil or b[4] < Test.LEAST then return RT.say(player, "CAR POWER TEST NOT RUN: the longest straight street near you is " .. tostring(b ~= nil and b[4] or 0) .. " tiles; it wants " .. Test.LEAST) end
    HN.log("POWER: a straight street of " .. b[4] .. " tiles from " .. b[1] .. "," .. b[2] .. " to the " .. b[3][3])
    RT.talkTesting = { kind0 = "carpower", player = player, px = px, py = py, z = z, run = b, i = 1, who = "you", n = "seat", made = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.carpower = 240 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    step()
end

return Test
