require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Carry, Skills = HN.RT, HN.Store, HN.Body, HN.Carry, HN.Skills

local Test = {}
HN.CarKeysTest = Test
Test.CAR = "Base.CarNormal"
Test.ROOM = 7
Test.MOST_S = 100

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
                    for dx = -4, 4 do for dy = -Test.ROOM, Test.ROOM do if ok and not open(px + ox + dx, py + oy + dy, z) then ok = false end end end
                    if ok then return px + ox, py + oy end
                end
            end
        end
    end
    return nil
end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("carkeystest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        HN.CarKeys.would = c.would
        local rec = c.id ~= nil and Store.get(c.id) or nil
        if c.v ~= nil and not c.v:isRemovedFromWorld() then HN.Drive.stop(c.v, "stopped") end
        if rec ~= nil and rec.ride ~= nil then HN.Ride.alight(c.id, "the test is over") end
        if rec ~= nil and rec.carId ~= nil then HN.Wheels.claimed[rec.carId] = nil end
        RT.dropPeople(c.made)
        if c.v ~= nil and not c.v:isRemovedFromWorld() then c.v:permanentlyRemove() end
    end)
    RT.say(c.player, text .. (#c.words > 0 and " (" .. table.concat(c.words, "; ") .. ")" or ""))
end
local function fail(c, why) return done(c, "LOCKED CAR TEST FAIL: " .. why) end

local function doors(v, locked)
    for i = 0, v:getPartCount() - 1 do
        local d = v:getPartByIndex(i):getDoor()
        if d ~= nil then d:setLocked(locked) end
    end
end
local function newCar(c, alarm)
    if c.v ~= nil and not c.v:isRemovedFromWorld() then c.v:permanentlyRemove() end
    local v = addVehicleDebug(Test.CAR, IsoDirections.S, nil, getCell():getGridSquare(c.x, c.y, c.z))
    if v == nil then return nil end
    v:repair()
    v:setEngineFeature(80, 60, v:getEnginePower())
    v:setHotwired(false) v:setKeyIsOnDoor(false)
    if v:isKeysInIgnition() and HN.Car.ignition(v, false) == nil then c.words[#c.words + 1] = "the key the game put in would not come out" end
    v:setAlarmed(alarm) v:setPreviouslyEntered(false)
    doors(v, true)
    c.v = v
    return v
end
local function stand(c)
    local body = RT.bodies[c.id]
    local dx, dy = HN.Ride.doorSpot(c.v, 0)
    if body == nil or dx == nil then return false end
    body:setX(dx) body:setY(dy) body:setLastX(dx) body:setLastY(dy)
    Store.setPos(Store.get(c.id), math.floor(dx), math.floor(dy), c.z)
    return true
end

local step
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carkeys" then return end
    local K, Drive, now, v = HN.CarKeys, HN.Drive, HN.now(), c.v
    local rec, body, st = Store.get(c.id), RT.bodies[c.id], RT.walkState(c.id)
    if rec == nil or (body == nil and rec.ride == nil) then return fail(c, "whoever it is about is gone") end
    if v:isRemovedFromWorld() then return fail(c, "the car went away") end
    if now - c.t0 > Test.MOST_S * 1000 then return fail(c, "not done in " .. Test.MOST_S .. " s, at " .. c.n) end
    local ok, why = pcall(function()
        if c.n == "shut" then
            stand(c)
            K.would = function() return false end
            local goes, how = Drive.goes(v, rec)
            if goes or how ~= "locked" then return "a locked car, no key, no window broken: it would go (" .. tostring(how) .. ")" end
            if K.enter(body, rec, st, v, 0, now) ~= nil then return "they got in without a key" end
            K.would = function() return true end
            if K.enter(body, rec, st, v, 0, now) ~= "busy" then return "they do not smash the window" end
            local w = v:getPassengerDoor(0):getChildWindow()
            if w:getInventoryItem() ~= nil and not w:getWindow():isDestroyed() then return "the window is still whole" end
            if v:isAlarmActive() ~= true and v:isAlarmSounding() ~= true then return "no alarm went off" end
            c.words[#c.words + 1] = "no key: shut; the window smashed, the alarm went off"
            c.n, c.at = "glass", now
        elseif c.n == "glass" and now - c.at > K.GLASS_MS + 200 then
            if K.enter(body, rec, st, v, 0, now) ~= "in" then return "the window is broken and they do not get in" end
            if v:getPassengerDoor(0):getDoor():isLocked() then return "the door is still locked" end
            K.would = c.would
            v = newCar(c, true)
            if v == nil then return "the game would not make the second car" end
            c.n, c.at = "second", now
        elseif c.n == "second" and now - c.at > 1200 then
            stand(c)
            Carry.put(rec, Carry.read(v:createVehicleKey()))
            if K.carried(rec, v:getKeyId()) == nil then return "a key in their pocket that is not known as this car's" end
            rec.carId, rec.carAt, rec.carS = v:getSqlId(), { x = c.x, y = c.y }, Test.CAR
            HN.Wheels.claimed[rec.carId] = rec.id
            local d, how = Drive.take(body, rec, st, v, { v:getX(), v:getY(), v:getX(), v:getY() + 5 }, 15)
            if d == nil then return "with the key in their pocket they do not get in: " .. tostring(how) end
            if v:isAlarmed() ~= true or v:isAlarmActive() == true then return "the alarm went off for somebody with the key" end
            if not v:isKeysInIgnition() or K.carried(rec, v:getKeyId()) ~= nil then return "the key is not in the ignition" end
            c.n, c.at = "start", now
        elseif c.n == "start" and v:isEngineRunning() then
            c.words[#c.words + 1] = "in by the key, started after " .. HN.round((now - c.at) / 100) / 10 .. " s"
            c.n, c.at = "way", now
        elseif c.n == "start" and Drive.of(v) == nil then return "the engine did not start (" .. tostring(Drive.last ~= nil and Drive.last.why) .. ")"
        elseif c.n == "way" and rec.ride == nil and body ~= nil and c.outAt == nil then c.outAt = now
        elseif c.n == "way" and rec.ride == nil and body ~= nil and now - c.outAt > 1500 then
            if v:isKeysInIgnition() then return "out of the car, and the key left in it" end
            if K.carried(rec, v:getKeyId()) == nil then return "the key is gone" end
            if not v:getPassengerDoor(0):getDoor():isLocked() or not v:getPassengerDoor(1):getDoor():isLocked() then return "the doors are not locked" end
            c.words[#c.words + 1] = "out: the key in the pocket, the doors locked"
            Carry.drop(rec, K.carried(rec, v:getKeyId()))
            doors(v, false)
            local guard = 0
            while not Drive.canHotwire(rec) and guard < 20 do
                Skills.levelUp(rec, "Electricity", "the test") Skills.levelUp(rec, "Mechanics", "the test")
                guard = guard + 1
            end
            c.n, c.at = "wires", now
        elseif c.n == "wires" and now - c.at > 1500 and Drive.of(v) == nil then
            stand(c)
            local d, how = Drive.take(body, rec, st, v, { v:getX(), v:getY(), v:getX(), v:getY() - 5 }, 15)
            if d == nil then return "with hands for the wires they do not get in: " .. tostring(how) end
            if v:isHotwired() then return "it is hotwired before they have done anything" end
            c.n, c.at = "twist", now
        elseif c.n == "twist" and (v:isHotwired() or v:isHotwiredBroken()) then
            c.words[#c.words + 1] = (v:isHotwired() and "hotwired" or "the ignition spoilt") .. " after " .. HN.round((now - c.at) / 100) / 10 .. " s"
            c.over = true
        end
        return nil
    end)
    if not ok then return fail(c, "at " .. c.n .. ": " .. tostring(why)) end
    if why ~= nil then return fail(c, why) end
    if c.over then return done(c, "LOCKED CAR TEST PASS: locks, keys, alarm and wires as for a player") end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Locked car test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local x, y = place(px, py, z)
    if x == nil then return RT.say(player, "LOCKED CAR TEST NOT RUN: no open ground near you for a car with room to drive a few tiles") end
    local c = { kind0 = "carkeys", player = player, x = x, y = y, z = z, made = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, would = HN.CarKeys.would, n = "shut" }
    RT.talkTesting = c
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.carkeys = Test.MOST_S + 30 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    if newCar(c, true) == nil then return done(c, "LOCKED CAR TEST NOT RUN: the game would not make a car") end
    RT.say(player, "Locked car test: hands off, about a minute")
    RT.after(1.5, function()
        local sq = Body.findFreeSquare(x, y, z, 3, 6)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if rec == nil or body == nil then return done(c, "LOCKED CAR TEST NOT RUN: no room for somebody near the car") end
        c.id, c.made[1] = rec.id, rec.id
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv, rec.hh = nil, nil, nil, nil, nil, nil, nil
        Carry.touch(rec)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        rec.tvD = math.floor(HN.Places.now() / 1440)
        RT.standBy(rec.id)
        c.t0 = HN.now()
        step()
    end)
end

return Test
