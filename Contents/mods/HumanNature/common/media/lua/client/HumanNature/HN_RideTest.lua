require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Ride, Party, Grudge = HN.RT, HN.Store, HN.Body, HN.Ride, HN.Party, HN.Grudge

local Test = {}
HN.RideTest = Test
Test.NEAR = 25
Test.IN_S = 45
Test.OUT_S = 12
Test.ROLL_S = 5
Test.KMH = 12

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

local vec, mid = nil, nil
local function push()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "ride" or not c.pushing or c.v:isRemovedFromWorld() then return end
    local v = c.v
    v:getForwardVector(vec)
    local F = v:getMass() * (math.abs(v:getCurrentSpeedKmHour()) < Test.KMH and 4 or 0)
    vec:set(vec:x() * F, 0, vec:z() * F)
    v:addImpulse(vec, mid)
end

local function done(c, text)
    RT.talkTesting = nil
    Events.OnTick.Remove(push)
    HN.tryOnce("ridetest.back", function()
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        local p, v = c.player, c.v
        if v ~= nil and not v:isRemovedFromWorld() then
            v:setRegulator(false)
            if p:getVehicle() == v then
                v:exit(p)
                v:setCharacterPosition(p, 0, "outside")
            end
        end
        for i = 1, #c.made do
            if Store.get(c.made[i]) ~= nil and Store.get(c.made[i]).ride ~= nil then Ride.alight(c.made[i], "the test is over") end
        end
        RT.dropPeople(c.made)
        Party.touch()
        if c.madeCar and v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
    end)
    RT.say(c.player, text)
end

local function nearCar(x, y)
    local best, bd = nil, Test.NEAR * Test.NEAR
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it:next()
        local d = HN.dist2(x, y, v:getX(), v:getY())
        if d < bd and not v:isBurntOrSmashed() and v:getMaxPassengers() >= 3 and v:isSeatInstalled(1) and v:isSeatInstalled(2) then best, bd = v, d end
    end
    return best
end

local function lot(x, y, z)
    for r = 6, 16 do
        for ox = -r, r do
            for oy = -r, r do
                if math.max(math.abs(ox), math.abs(oy)) == r then
                    local ok = true
                    for ax = -3, 3 do
                        for ay = -3, 16 do
                            local sq = getCell():getGridSquare(x + ox + ax, y + oy + ay, z)
                            if sq == nil or not Body.isStandable(sq) or not sq:isOutside() or sq:isVehicleIntersecting() then ok = false break end
                        end
                        if not ok then break end
                    end
                    if ok then return getCell():getGridSquare(x + ox, y + oy, z) end
                end
            end
        end
    end
    return nil
end

Test.nearCar, Test.lot = nearCar, lot

local function person(c, sq)
    local rec, body = RT.newPerson(sq)
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    for k, v in pairs({ trust = 50, kindness = 55, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    Party.join(rec, Grudge.key(c.player), "love")
    return rec
end

local function fail(c, text) return done(c, "RIDE TEST FAIL: " .. text) end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "ride" then return end
    local now, v, p = HN.now(), c.v, c.player
    if v:isRemovedFromWorld() then return fail(c, "the car went away") end
    local recs, bodies = {}, {}
    for i = 1, 2 do
        recs[i], bodies[i] = Store.get(c.ids[i]), RT.bodies[c.ids[i]]
        if recs[i] == nil then return fail(c, "somebody is gone") end
    end
    if c.n == 1 then
        local inN = 0
        for i = 1, 2 do if recs[i].ride ~= nil then inN = inN + 1 end end
        if inN == 1 and not c.pic then c.pic = true shot("ride1") end
        if inN < 2 then
            if now - c.at > Test.IN_S * 1000 then
                local where = {}
                for i = 1, 2 do
                    local b = bodies[i]
                    where[i] = recs[i].ride ~= nil and "in" or b == nil and "no body" or (HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), v:getX(), v:getY())) * 10) / 10 .. " tiles off, " .. (RT.walkState(c.ids[i]).goal ~= nil and RT.walkState(c.ids[i]).goal.name or "no goal"))
                end
                return fail(c, "only " .. inN .. " of the two got in within " .. Test.IN_S .. " s (" .. table.concat(where, "; ") .. ")")
            end
            return RT.after(0.25, step)
        end
        local a, b = recs[1].ride.seat, recs[2].ride.seat
        if a == b or a == 0 or b == 0 then return fail(c, "seats " .. a .. " and " .. b) end
        for i = 1, 2 do
            local body = bodies[i]
            if body == nil then return fail(c, "somebody in the car has no body") end
            if body:getDoRender() ~= false then return fail(c, "somebody in the car is still drawn") end
            if body:getVehicle() ~= v then return fail(c, "somebody in the car is not the car's") end
        end
        c.words[#c.words + 1] = "both in after " .. HN.round((now - c.at) / 1000) .. " s, seats " .. a .. " and " .. b .. (HN.RiderShade ~= nil and "; " .. tostring(HN.RiderShade.drawn) .. " shape(s) shown in the seats" or "")
        shot("ride2")
        c.x0, c.y0 = v:getX(), v:getY()
        HN.tryOnce("ridetest.roll", function()
            v:setHotwired(true)
            v:setEngineFeature(100, 40, v:getEnginePower())
            v:tryStartEngine(true)
            c.startAt = now
        end)
        c.n, c.at = 2, now
    elseif c.n == 2 then
        if v:isEngineRunning() and not v:isRegulator() then v:setRegulatorSpeed(Test.KMH) v:setRegulator(true) c.ranAt = now end
        if c.ranAt == nil and now - c.at < 9000 then
            if now - c.startAt > 2000 then c.startAt = now v:tryStartEngine(true) end
            return RT.after(0.1, step)
        end
        if c.ranAt ~= nil and not c.begun then c.begun, c.at = true, now end
        if not c.pushing and now - c.at > 2500 and math.abs(v:getCurrentSpeedKmHour()) < 1 then
            c.pushing = true
            vec, mid = vec or Vector3f.new(), mid or Vector3f.new()
            Events.OnTick.Add(push)
        end
        if now - c.at < Test.ROLL_S * 1000 then return RT.after(0.25, step) end
        c.pushed, c.pushing = c.pushing, false
        Events.OnTick.Remove(push)
        HN.tryOnce("ridetest.stop", function() v:setRegulator(false) v:engineDoIdle() end)
        c.n, c.at = 3, now
    elseif c.n == 3 then
        if not Ride.stands(v) and now - c.at < 15000 then return RT.after(0.25, step) end
        if c.stoodAt == nil then c.stoodAt = now end
        if now - c.stoodAt < 800 then return RT.after(0.25, step) end
        c.rolled = math.sqrt(HN.dist2(c.x0, c.y0, v:getX(), v:getY()))
        for i = 1, 2 do
            local body = bodies[i]
            if recs[i].ride == nil then return fail(c, "somebody got out while the car rolled") end
            if body == nil then return fail(c, "somebody's body went away in the car") end
            local off = math.sqrt(HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()))
            if off > 1.5 then return fail(c, "the car rolled " .. HN.round(c.rolled * 10) / 10 .. " tiles and somebody's body is " .. HN.round(off * 10) / 10 .. " tiles from it") end
            if body:getDoRender() ~= false then return fail(c, "somebody is drawn again after the car rolled") end
        end
        c.words[#c.words + 1] = "the car rolled " .. HN.round(c.rolled * 10) / 10 .. " tiles" .. (c.pushed and " (pushed)" or "") .. " and they came with it"
        shot("ride3")
        v:exit(p)
        v:setCharacterPosition(p, 0, "outside")
        c.n, c.at = 4, now
    elseif c.n == 4 then
        local outN = 0
        for i = 1, 2 do if recs[i].ride == nil then outN = outN + 1 end end
        if outN < 2 then
            if now - c.at > Test.OUT_S * 1000 then return fail(c, "only " .. outN .. " of the two got out within " .. Test.OUT_S .. " s of your getting out") end
            return RT.after(0.25, step)
        end
        if c.outAt == nil then c.outAt = now return RT.after(0.5, step) end
        for i = 1, 2 do
            local body = bodies[i]
            if body == nil then return fail(c, "somebody has no body after getting out") end
            if body:getDoRender() ~= true then return fail(c, "somebody is out and not drawn") end
            if body:getVehicle() ~= nil then return fail(c, "somebody is out and still the car's") end
            if Ride.hidden[body] ~= nil or Ride.on[c.ids[i]] ~= nil then return fail(c, "somebody is out and still counted as riding") end
            local sq = body:getCurrentSquare()
            local off = math.sqrt(HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()))
            if off > 7 then return fail(c, "somebody stands " .. HN.round(off) .. " tiles from the car after getting out") end
            if sq == nil or not Body.isStandable(sq) then return fail(c, "somebody stands where nobody can stand after getting out") end
        end
        c.words[#c.words + 1] = "both out " .. HN.round((c.outAt - c.at) / 100) / 10 .. " s after you"
        shot("ride4")
        if c.rolled < 2 then return done(c, "RIDE TEST NOT PROVEN: " .. table.concat(c.words, "; ") .. " (the car would not roll: coming along with it is not shown)") end
        return done(c, "RIDE TEST PASS: " .. table.concat(c.words, "; "))
    end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Ride test: a test is already running") end
    if player:getVehicle() ~= nil then return RT.say(player, "Ride test NOT RUN: get out of the car first") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local c = { kind0 = "ride", player = player, made = {}, words = {}, ids = {}, n = 1, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    local v = nil
    local sq = lot(x, y, z)
    local b = HN.CarPowerTest.straight(x, y, z)
    if b ~= nil and b[4] >= 18 then sq = getCell():getGridSquare(b[1] + b[3][1] * 4, b[2] + b[3][2] * 4, z) else b = nil end
    if sq ~= nil then v = addVehicleDebug("Base.CarNormal", IsoDirections[b ~= nil and b[3][3] or "S"], nil, sq) end
    if v ~= nil and b ~= nil then HN.CarPowerTest.nose(v, b[3]) end
    if v ~= nil then
        c.madeCar = true
        HN.tryOnce("ridetest.fit", function()
            v:repair()
            local tank = v:getPartById("GasTank")
            if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) end
        end)
    else
        v = nearCar(x, y)
        if v == nil then return RT.say(player, "Ride test NOT RUN: no open ground to stand a car on, and no car near you") end
    end
    c.v = v
    RT.talkTesting = c
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = true, false, false, false
    for i = 1, 2 do
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 5, 8)
        local rec = sq ~= nil and person(c, sq) or nil
        if rec == nil then return done(c, "RIDE TEST NOT RUN: no room for the two near the car") end
        c.ids[i] = rec.id
    end
    RT.say(player, "Ride test: hands off, about a minute. You are put at the wheel" .. (c.madeCar and " of a car the test made" or ""))
    RT.after(1.5, function()
        local ok = v:enter(0, player)
        if ok then v:setCharacterPosition(player, 0, "inside") end
        if not ok or player:getVehicle() ~= v then return done(c, "RIDE TEST NOT RUN: you could not be put at the wheel") end
        c.at = HN.now()
        step()
    end)
end

return Test
