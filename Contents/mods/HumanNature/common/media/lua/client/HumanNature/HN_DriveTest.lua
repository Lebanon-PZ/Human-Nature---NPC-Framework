require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Ride, Drive, Walk = HN.RT, HN.Store, HN.Body, HN.Ride, HN.Drive, HN.Walk

local Test = {}
HN.DriveTest = Test
Test.LEG1, Test.LEG2 = 22, 12
Test.CUT = 4
Test.WAY = 12
Test.NEAR = 2.7
Test.OFF = 2.2
Test.END = 2.6
Test.MOST_S = 90

local function shot(name) end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("drivetest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Party.testing = c.walkUp, c.chatOn, c.stanceOn, false
        if c.wheelsOn ~= nil then HN.Wheels.ON = c.wheelsOn end
        local v = c.v
        if v ~= nil then Drive.stop(v, "stopped") end
        if c.rides and v ~= nil and c.player:getVehicle() == v then
            v:exit(c.player)
            v:setCharacterPosition(c.player, 1, "outside")
        end
        if c.home ~= nil then c.player:teleportTo(c.home[1], c.home[2], c.home[3]) end
        for i = 1, #c.made do
            local r = Store.get(c.made[i])
            if r ~= nil and r.ride ~= nil then Ride.alight(c.made[i], "the test is over") end
        end
        for i = 1, #c.made do
            local r = Store.get(c.made[i])
            if r ~= nil then
                if r.tv ~= nil and HN.Travel ~= nil then HN.Travel.stop(r) end
                if r.carId ~= nil then HN.Wheels.claimed[r.carId] = nil end
                r.car, r.carId = nil, nil
            end
        end
        RT.dropPeople(c.made)
        if v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
    end)
    if c.course then text = text .. Test.propsOver() end
    if c.trace ~= nil then
        HN.tryOnce("drivetest.trace", function()
            local w = getModStorage():appender("HumanNature_trace.txt")
            w:write("# " .. table.concat(c.path, " ") .. "\r\n" .. table.concat(c.trace, "\r\n") .. "\r\n")
            w:close()
        end)
    end
    RT.say(c.player, text)
end
local function fail(c, text) return done(c, "DRIVE TEST FAIL: " .. text .. (#c.words > 0 and " (so far: " .. table.concat(c.words, "; ") .. ")" or "")) end

local function open(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil or not Body.isStandable(sq) or not sq:isOutside() or sq:isVehicleIntersecting() or sq:HasTree() then return false end
    local a, b = cell:getGridSquare(x + 1, y, z), cell:getGridSquare(x, y + 1, z)
    return a ~= nil and b ~= nil and not sq:isBlockedTo(a) and not sq:isHoppableTo(a) and not sq:isBlockedTo(b) and not sq:isHoppableTo(b)
end
local function lane(ax, ay, bx, by, z, wide)
    local dx, dy = bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    for x = math.floor(math.min(ax, bx) - wide), math.floor(math.max(ax, bx) + wide) do
        for y = math.floor(math.min(ay, by) - wide), math.floor(math.max(ay, by) + wide) do
            local t = ((x + 0.5 - ax) * dx + (y + 0.5 - ay) * dy) / l2
            if t < 0 then t = 0 elseif t > 1 then t = 1 end
            if HN.dist2(x + 0.5, y + 0.5, ax + dx * t, ay + dy * t) <= wide * wide and not open(x, y, z) then return false end
        end
    end
    return true
end
local WAYS = { { 0, 1, "S" }, { 0, -1, "N" }, { 1, 0, "E" }, { -1, 0, "W" } }
local function place(px, py, z)
    for r = 5, 26 do
        for ox = -r, r do
            for oy = -r, r do
                if math.max(math.abs(ox), math.abs(oy)) == r and open(px + ox, py + oy, z) then
                    for _, w in ipairs(WAYS) do
                        for turn = -1, 1, 2 do
                            local x0, y0 = px + ox + 0.5, py + oy + 0.5
                            local x1, y1 = x0 + w[1] * Test.LEG1, y0 + w[2] * Test.LEG1
                            local tx, ty = -w[2] * turn, w[1] * turn
                            local x2, y2 = x1 + tx * Test.LEG2, y1 + ty * Test.LEG2
                            local clear = HN.dist2(px + 0.5, py + 0.5, x0, y0) >= 16 and HN.dist2(px + 0.5, py + 0.5, x1, y1) >= 36
                            if clear and lane(x0 - w[1] * 3, y0 - w[2] * 3, x1 + w[1] * 3, y1 + w[2] * 3, z, 3) and lane(x1, y1, x2 + tx * 4, y2 + ty * 4, z, 3) then
                                return { x0, y0, x1 - w[1] * Test.CUT, y1 - w[2] * Test.CUT, x1 + tx * Test.CUT, y1 + ty * Test.CUT, x2, y2 }, w
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function person(c, sq, free)
    local rec, body = RT.newPerson(sq)
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.hp, rec.home, rec.gr, rec.met, rec.party = nil, nil, nil, nil, nil
    for k, v in pairs({ trust = 50, kindness = 55, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = v end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    if not free then RT.standBy(rec.id) end
    return rec, body
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "drive" then return end
    local now, v = HN.now(), c.v
    if v:isRemovedFromWorld() then return fail(c, "the car went away") end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil then return fail(c, "the driver is gone") end
    if now - c.t0 > Test.MOST_S * 1000 then return fail(c, "not done in " .. Test.MOST_S .. " s (" .. c.n .. ")") end
    local x, y = v:getX(), v:getY()
    local kmh = v:getCurrentSpeedKmHour()
    local d = Drive.driving(c.id)
    if c.n == "door" then
        if body == nil then return fail(c, "the driver has no body") end
        local dx, dy = Ride.doorSpot(v, 0)
        if dx == nil then return fail(c, "the car has no place outside the driver's door") end
        local tx, ty = math.floor(dx), math.floor(dy)
        local off = math.sqrt(HN.dist2(body:getX(), body:getY(), tx + 0.5, ty + 0.5))
        if off <= 1.3 then
            if not c.keyTried then
                c.keyTried = true
                HN.Car.ignition(v, false)
                local ok, how = Drive.goes(v, rec)
                if ok and how ~= "hotwire" then return fail(c, "a car with no key in it would go (" .. tostring(how) .. ")") end
                if not ok and how ~= "key" then return fail(c, "the test's car will not go, and not for want of a key: " .. tostring(how)) end
                if ok ~= Drive.canHotwire(rec) then return fail(c, "whether it goes without a key is not whether they can hotwire it") end
                c.words[#c.words + 1] = ok and "no key: they can hotwire it themselves" or "no key, no hands for the wires: it will not go for them"
                if not ok then v:setHotwired(true) end
            end
            local tank = v:getPartById("GasTank")
            c.fuel0 = tank ~= nil and tank:getContainerContentAmount() or 0
            local drive, why = Drive.take(body, rec, RT.walkState(c.id), v, c.path, nil)
            if drive == nil and why == "busy" then return RT.after(0.25, step) end
            if drive == nil then return fail(c, "could not take the wheel of a hotwired car: " .. tostring(why)) end
            c.words[#c.words + 1] = "hotwired: at the wheel after " .. HN.round((now - c.t0) / 100) / 10 .. " s"
            c.x0, c.y0 = x, y
            c.n, c.at = "way", now
        elseif now - c.at > 30000 then return fail(c, "the driver was still " .. HN.round(off * 10) / 10 .. " tiles from the door after 30 s")
        elseif rec.goalX == nil and now - (c.goAt or 0) > 2500 then
            c.goAt = now
            if off > 2.2 then Walk.go(body, rec, RT.walkState(c.id), tx, ty, math.floor(v:getZ()), nil, nil, "drive test")
            else HN.Way.stepTo(body, rec, getCell():getGridSquare(tx, ty, math.floor(v:getZ()))) end
        end
        return RT.after(0.1, step)
    end
    if d ~= nil then
        local _, _, d2 = Drive.onPath(d, x, y)
        c.off = math.max(c.off, math.sqrt(d2))
        c.top = math.max(c.top, math.abs(kmh))
        if now - c.logAt >= 1000 then
            c.logAt = now
            HN.log("DRIVE " .. c.n .. ": at " .. HN.round(x * 10) / 10 .. "," .. HN.round(y * 10) / 10 .. ", " .. HN.round(kmh * 10) / 10 .. " km/h (means " .. HN.round((d.want or 0) * 36) / 10 .. "), " .. HN.round(math.sqrt(d2) * 10) / 10 .. " off the line, nose " .. HN.round(math.deg(d.off or 0)) .. " degrees off, push " .. HN.round((d.a or 0) * 10) / 10 .. ", " .. HN.round(d.left or 0) .. " tiles to go" .. (d.gap ~= nil and ", " .. d.what .. " " .. HN.round(d.gap * 10) / 10 .. " ahead" or "") .. (d.standing and ", stands" or ""))
        end
    end
    if c.n == "way" and not c.aboard then
        local f = Store.get(c.fid)
        if f == nil then return fail(c, "the one who is with the driver is gone") end
        if f.ride ~= nil then
            if f.ride.seat == 0 then return fail(c, "the one who is with the driver sits at the wheel too") end
            c.aboard = true
            c.words[#c.words + 1] = "waited " .. HN.round((now - c.at) / 100) / 10 .. " s for the one who is with them (seat " .. f.ride.seat .. ")"
        elseif HN.dist2(x, y, c.x0, c.y0) > 4 then return fail(c, "drove off without the one who is with them")
        elseif now - c.at > (Drive.BOARD_S - 2) * 1000 then return fail(c, "the one who is with the driver did not get in within " .. (Drive.BOARD_S - 2) .. " s (" .. (RT.walkState(c.fid).goal ~= nil and RT.walkState(c.fid).goal.name or "no goal") .. ")") end
    end
    if c.n == "way" then
        local ob = RT.bodies[c.wid]
        if ob == nil then return fail(c, "the one in the way went away") end
        ob:setX(c.wx) ob:setY(c.wy) ob:setLastX(c.wx) ob:setLastY(c.wy)
        local gap = math.sqrt(HN.dist2(x, y, ob:getX(), ob:getY()))
        c.nearest = math.min(c.nearest, gap)
        if gap < Test.NEAR then return fail(c, "the car came within " .. HN.round(gap * 10) / 10 .. " tiles of somebody standing in its way") end
        if d == nil and Drive.last ~= nil and Drive.last.why == "there" then
            c.words[#c.words + 1] = "round somebody in the way, never nearer than " .. HN.round(c.nearest * 10) / 10 .. " tiles"
            RT.dropPeople({ c.wid })
            c.n, c.at = "on", now
            return RT.after(0.1, step)
        end
        if d == nil then return fail(c, "the drive ended with somebody in the way: " .. tostring(Drive.last and Drive.last.why)) end
        if math.abs(kmh) < 1 and d.gap ~= nil and now - c.at > 2000 then
            if c.stoodAt == nil then c.stoodAt = now shot("drive1") end
            if now - c.stoodAt > 1500 then
                c.words[#c.words + 1] = "stopped " .. HN.round(gap * 10) / 10 .. " tiles short of somebody in the way (" .. HN.round(c.top) .. " km/h before)"
                RT.dropPeople({ c.wid })
                c.n, c.at = "on", now
            end
        elseif now - c.at > 30000 then return fail(c, "the car did not stop for somebody in its way within 30 s (it is " .. HN.round(gap * 10) / 10 .. " tiles from them at " .. HN.round(kmh) .. " km/h)") end
    elseif c.n == "on" then
        if not c.pic and d ~= nil and d.leg >= 2 then c.pic = true shot("drive2") end
        if d == nil then
            local why = Drive.last ~= nil and Drive.last.id == c.id and Drive.last.why or "?"
            local ex, ey = c.path[#c.path - 1], c.path[#c.path]
            local e = math.sqrt(HN.dist2(x, y, ex, ey))
            if why ~= "there" then return fail(c, "the drive ended " .. HN.round(e * 10) / 10 .. " tiles from the end: " .. why) end
            if e > Test.END then return fail(c, "the car stands " .. HN.round(e * 10) / 10 .. " tiles from the end of the way") end
            if c.off > Test.OFF then return fail(c, "the car was " .. HN.round(c.off * 10) / 10 .. " tiles off its line at the worst") end
            c.words[#c.words + 1] = "went on by itself, round the corner, and stands " .. HN.round(e * 10) / 10 .. " tiles from the end after " .. HN.round((now - c.t0) / 1000) .. " s; " .. HN.round(c.top) .. " km/h at most, " .. HN.round(c.off * 10) / 10 .. " tiles off the line at the worst"
            shot("drive3")
            c.n, c.at = "out", now
        end
    elseif c.n == "out" then
        local f = Store.get(c.fid)
        if rec.ride == nil and body ~= nil and body:getDoRender() == true and f ~= nil and f.ride == nil then
            local tank = v:getPartById("GasTank")
            local fuel = tank ~= nil and tank:getContainerContentAmount() or 0
            if fuel >= c.fuel0 then return fail(c, "the tank is as full as before (" .. fuel .. ")") end
            c.words[#c.words + 1] = "both got out; the tank went from " .. HN.round(c.fuel0 * 100) / 100 .. " to " .. HN.round(fuel * 100) / 100
            return done(c, "DRIVE TEST PASS: " .. table.concat(c.words, "; "))
        end
        if now - c.at > 10000 then return fail(c, "not both out within 10 s of arriving") end
    end
    RT.after(0.1, step)
end

local function roadStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "road" then return end
    local now, v = HN.now(), c.v
    if v:isRemovedFromWorld() then return done(c, "ROAD TEST FAIL: the car went away") end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil then return done(c, "ROAD TEST FAIL: the driver is gone") end
    local x, y = v:getX(), v:getY()
    local kmh = v:getCurrentSpeedKmHour()
    if c.n == "door" then
        if body == nil then return done(c, "ROAD TEST FAIL: the driver has no body") end
        local dx, dy = Ride.doorSpot(v, 0)
        if dx == nil then return done(c, "ROAD TEST FAIL: the car has no place outside the driver's door") end
        local tx, ty = math.floor(dx), math.floor(dy)
        local off = math.sqrt(HN.dist2(body:getX(), body:getY(), tx + 0.5, ty + 0.5))
        if off <= 1.3 then
            if not v:enter(1, c.player) then return done(c, "ROAD TEST NOT RUN: you could not be put in the car") end
            v:setCharacterPosition(c.player, 1, "inside")
            c.rides = true
            local lanes = Drive.LANES
            if c.raw then Drive.LANES = false end
            local drive, why = Drive.take(body, rec, RT.walkState(c.id), v, c.path, nil)
            Drive.LANES = lanes
            if drive == nil then return done(c, "ROAD TEST FAIL: could not take the wheel: " .. tostring(why)) end
            drive.blind = c.blind
            c.n, c.at = "way", now
        elseif now - c.at > 30000 then return done(c, "ROAD TEST FAIL: the driver was still " .. HN.round(off * 10) / 10 .. " tiles from the door after 30 s")
        elseif rec.goalX == nil and now - (c.goAt or 0) > 2500 then
            c.goAt = now
            if off > 2.2 then Walk.go(body, rec, RT.walkState(c.id), tx, ty, math.floor(v:getZ()), nil, nil, "road test")
            else HN.Way.stepTo(body, rec, getCell():getGridSquare(tx, ty, math.floor(v:getZ()))) end
        end
        return RT.after(0.1, roadStep)
    end
    local d = Drive.driving(c.id)
    local gone = math.sqrt(HN.dist2(x, y, c.path[1], c.path[2]))
    if d ~= nil then
        local _, _, d2 = Drive.onPath(d, x, y)
        c.off = math.max(c.off, math.sqrt(d2))
        c.top = math.max(c.top, math.abs(kmh))
        if true then
            c.trace = c.trace or {}
            c.trace[#c.trace + 1] = string.format("%.2f %.2f %.3f %.1f %s %.1f", x, y, d.h or 0, kmh, tostring(d.shift or 0), d.far or 0)
        end
        c.left = d.left
        if now - c.logAt >= 1000 then
            c.logAt = now
            HN.log("ROAD: at " .. HN.round(x * 10) / 10 .. "," .. HN.round(y * 10) / 10 .. (d.shift ~= nil and ", line " .. d.shift or "") .. (d.back ~= nil and ", BACKING" or "") .. (d.plow ~= nil and ", through the dead" or "") .. (d.planning and ", works out a way" or "") .. ", sees " .. tostring(d.seen) .. ", " .. HN.round(kmh * 10) / 10 .. " km/h (means " .. HN.round((d.want or 0) * 36) / 10 .. "), " .. HN.round(math.sqrt(d2) * 10) / 10 .. " off the line, nose " .. HN.round(math.deg(d.off or 0)) .. " degrees off, push " .. HN.round((d.a or 0) * 10) / 10 .. ", " .. HN.round(d.left or 0) .. " tiles to go" .. (d.gap ~= nil and ", " .. d.what .. " " .. HN.round(d.gap * 10) / 10 .. " ahead" or "") .. (d.standing and ", stands" or ""))
        end
        if c.pics < 3 and gone > c.len * (c.pics + 1) / 4 then c.pics = c.pics + 1 shot("road" .. c.pics) end
        if now - c.at > (c.most or Test.MOST_S) * 1000 then
            return done(c, "ROAD TEST NOT PROVEN: still driving after " .. (c.most or Test.MOST_S) .. " s, " .. HN.round(d.left or 0) .. " of " .. HN.round(c.len) .. " tiles to go")
        end
        return RT.after(0.1, roadStep)
    end
    local why = Drive.last ~= nil and Drive.last.id == c.id and Drive.last.why or "?"
    local cnt = Drive.count
    local numbers = ((cnt.backs or 0) - (c.backs0 or 0)) .. " time(s) backed up, " .. ((cnt.plow or 0) - (c.plow0 or 0)) .. " time(s) through the dead, " .. ((cnt.crash or 0) - (c.crash0 or 0)) .. " crash(es); looking ahead cost " .. HN.round((cnt.lookMs or 0) / math.max(1, cnt.looks or 1) * 100) / 100 .. " ms a look, " .. tostring(cnt.lookWorst or 0) .. " ms at the worst (" .. tostring(cnt.looks or 0) .. " looks so far); " .. HN.round(gone) .. " tiles from where they set out, in " .. HN.round((now - c.at) / 1000) .. " s; " .. HN.round(c.top) .. " km/h at most, " .. HN.round(c.off * 10) / 10 .. " tiles off the line at the worst"
    shot("road4")
    if why == "there" then return done(c, "ROAD TEST PASS: somebody drove you down the road, " .. numbers) end
    done(c, "ROAD TEST NOT PROVEN: the drive ended on the way (" .. why .. (c.what ~= nil and ": " .. c.what or "") .. "), " .. HN.round(c.left or 0) .. " of " .. HN.round(c.len) .. " tiles short; " .. numbers)
end

function Test.road(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Road test: a test is already running") end
    if player:getVehicle() ~= nil then return RT.say(player, "Road test NOT RUN: get out of the car first") end
    local Roads = HN.Roads
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sx, sy = Roads.nearRoad(px, py, 2)
    if sx == nil then return RT.say(player, "Road test NOT RUN: no road near you") end
    local job = nil
    local F = Test.FAR
    for _, far in ipairs(F ~= nil and { F, F * 0.8, F * 1.2 } or { 112, 96, 144 }) do
        for k = 0, 7 do
            local a = k * math.pi / 4
            local ex, ey = Roads.nearRoad(sx + math.cos(a) * far, sy + math.sin(a) * far, 1)
            if ex ~= nil and job == nil then
                local j = Roads.route(sx, sy, ex, ey)
                if j ~= nil and j.path ~= nil and not j.straight and (j.road or 0) >= 0.85 and j.len >= (F ~= nil and F * 0.6 or 70) and j.len <= (F ~= nil and F * 2 or 220) then job = j end
            end
        end
    end
    if job == nil then return RT.say(player, "Road test NOT RUN: no road from here that leads a hundred tiles on") end
    local path = {}
    for i = 1, #job.path do path[i] = job.path[i] + 0.5 end
    local dx, dy = path[3] - path[1], path[4] - path[2]
    local w = math.abs(dx) >= math.abs(dy) and (dx >= 0 and "E" or "W") or (dy >= 0 and "S" or "N")
    local sq = getCell():getGridSquare(math.floor(path[1]), math.floor(path[2]), z)
    if sq == nil or not open(math.floor(path[1]), math.floor(path[2]), z) then return RT.say(player, "Road test NOT RUN: no room for a car on the road at " .. math.floor(path[1]) .. "," .. math.floor(path[2])) end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w], nil, sq)
    if v == nil then return RT.say(player, "Road test NOT RUN: the game would not make a car") end
    HN.tryOnce("drivetest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) end
    end)
    v:setHotwired(true)
    local c = { kind0 = "road", most = F ~= nil and 90 + job.len * 0.6 or nil, player = player, v = v, path = path, len = job.len, made = {}, words = {}, off = 0, top = 0, logAt = 0, pics = 0, n = "door", backs0 = HN.Drive.count.backs or 0, plow0 = HN.Drive.count.plow or 0, crash0 = HN.Drive.count.crash or 0,
        home = { player:getX(), player:getY(), z }, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    RT.say(player, "Road test: hands off, about a minute. Somebody drives you " .. HN.round(job.len) .. " tiles down the road in a car the test made")
    HN.log("ROAD: the way is " .. table.concat(path, ", ") .. " (" .. HN.round(job.len) .. " tiles, " .. HN.round((job.road or 0) * 100) .. " in 100 on road); you are at " .. px .. "," .. py)
    c.at = HN.now()
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "ROAD TEST NOT RUN: the car went away") end
        local dsq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local rec = dsq ~= nil and person(c, dsq) or nil
        if rec == nil then return done(c, "ROAD TEST NOT RUN: no room for the driver near the car") end
        c.id = rec.id
        c.at = HN.now()
        roadStep()
    end)
end

Test.props = { cars = {}, dead = {} }

function Test.prop(player, spec)
    local kind, x, y, a = string.match(spec, "^(%a+),(%d+),(%d+),?(%w*)$")
    x, y = tonumber(x), tonumber(y)
    if kind == "car" then
        local sq = getCell():getGridSquare(x, y, 0)
        local v = sq ~= nil and addVehicleDebug("Base.CarNormal", IsoDirections[a ~= "" and a or "S"], nil, sq) or nil
        if v == nil then return "NO CAR" end
        Test.props.cars[#Test.props.cars + 1] = v
        return "SET"
    elseif kind == "dead" then
        local n, made = tonumber(a) or 1, 0
        for i = 1, n do
            local sq = Body.findFreeSquare(x, y, 0, 0, 2)
            local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
            if z ~= nil then
                made = made + 1
                Test.props.dead[#Test.props.dead + 1] = z
            end
        end
        return "MADE " .. made
    end
    return "NO SUCH PROP"
end

function Test.propsOver()
    local P = Test.props
    local down, n = 0, #P.dead
    HN.tryOnce("drivetest.props", function()
        for i = 1, #P.dead do
            local z = P.dead[i]
            if z:isDead() or z:isKnockedDown() or z:isCrawling() or z:getHealth() < 0.9 then down = down + 1 end
            z:removeFromWorld()
            z:removeFromSquare()
        end
        for i = 1, #P.cars do
            if not P.cars[i]:isRemovedFromWorld() then P.cars[i]:permanentlyRemove() end
        end
    end)
    Test.props = { cars = {}, dead = {} }
    if n == 0 then return "" end
    return " Of " .. n .. " of the dead put in the way, " .. down .. " were run down."
end

function Test.openRoad(player)
    local Roads = HN.Roads
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    for r = 100, 2400, 60 do
        for k = 0, 15 do
            local a = k * math.pi / 8
            local x, y = px + math.cos(a) * r, py + math.sin(a) * r
            local rx, ry = Roads.nearRoad(x, y, 1)
            if rx ~= nil then
                local road, town = Roads.kind(rx, ry)
                local far = true
                for _, d in ipairs({ { 120, 0 }, { -120, 0 }, { 0, 120 }, { 0, -120 } }) do
                    local qx, qy = Roads.nearRoad(rx + d[1], ry + d[2], 1)
                    if qx ~= nil then
                        local _, t2 = Roads.kind(qx, qy)
                        if t2 then far = false end
                    end
                end
                if road and not town and far then
                    player:teleportTo(rx + 0.5, ry + 0.5, 0)
                    return "SET " .. rx .. "," .. ry
                end
            end
        end
    end
    return "NONE FOUND"
end

function Test.survey(player, spec)
    local more = string.find(spec, ",more", 1, true) ~= nil
    spec = string.gsub(spec, ",more", "")
    local cx, cy, r = string.match(spec, "^(%d+),(%d+),(%d+)$")
    cx, cy, r = tonumber(cx), tonumber(cy), tonumber(r) or 20
    local Solid = HN.Solid
    if r == 0 then
        local sq = getCell():getGridSquare(cx, cy, 0)
        local l = {}
        if sq ~= nil then
            local objs = sq:getObjects()
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                local pr = o:getProperties()
                l[#l + 1] = tostring(o:getSpriteName()) .. (pr ~= nil and pr:has("MoveType") and " (moves: " .. tostring(pr:get("MoveType")) .. ")" or "")
                HN.tryOnce("survey.props", function()
                    local names = pr ~= nil and pr:getPropertyNames() or nil
                    local t = {}
                    for k = 0, names ~= nil and names:size() - 1 or -1 do t[#t + 1] = tostring(names:get(k)) .. "=" .. tostring(pr:get(names:get(k))) end
                    l[#l] = l[#l] .. " [" .. tostring(o:getObjectName()) .. ": " .. table.concat(t, ", ") .. "]"
                end)
            end
            l[#l + 1] = "mesh " .. tostring(sq:has("PhysicsMesh")) .. ", shape " .. tostring(sq:has("PhysicsShape"))
            l[#l + 1] = "free " .. tostring(sq:isFree(false)) .. ", solid " .. tostring(sq:has(IsoFlagType.solid)) .. ", solidtrans " .. tostring(sq:has(IsoFlagType.solidtrans)) .. ", tree " .. tostring(sq:HasTree()) .. ", bush " .. tostring(sq:hasBush()) .. ", movable " .. tostring(sq:has(IsoObjectType.isMoveAbleObject))
        end
        HN.log("TILE " .. cx .. "," .. cy .. ": " .. table.concat(l, "; "))
        return "SET"
    end
    local w = more and getModStorage():appender("HumanNature_ground.txt") or getModStorage():writer("HumanNature_survey.txt")
    w:write("survey " .. cx .. "," .. cy .. " r " .. r .. ": top-left tile " .. (cx - r) .. "," .. (cy - r) .. "\r\n")
    for y = cy - r, cy + r do
        local row = {}
        for x = cx - r, cx + r do
            local sq = getCell():getGridSquare(x, y, 0)
            local ch = "?"
            if sq ~= nil then
                local kind, ww, wn, slow = Solid.at(x, y, 0)
                local f = sq:getFloor()
                local name = f ~= nil and f:getSpriteName() or nil
                ch = (name ~= nil and string.find(name, "street", 1, true) ~= nil) and "." or ","
                if slow then ch = "s" end
                if sq:getVehicleContainer() ~= nil then ch = "C"
                elseif kind == "block" then ch = "#"
                elseif kind == "post" then ch = "o"
                elseif ww or wn then ch = "w" end
            end
            row[#row + 1] = ch
        end
        w:write(string.format("%5d ", y) .. table.concat(row) .. "\r\n")
    end
    if more then
        local f3 = Vector3f.new()
        local it = getCell():getVehicles():iterator()
        while it:hasNext() do
            local v = it["next"](it)
            local half, nose = HN.Drive.size(v)
            v:getForwardVector(f3)
            if math.abs(v:getX() - cx) <= r and math.abs(v:getY() - cy) <= r then
                w:write("car " .. HN.round(v:getX(), 2) .. " " .. HN.round(v:getY(), 2) .. " " .. HN.round(f3:x(), 3) .. " " .. HN.round(f3:z(), 3) .. " " .. HN.round(half, 2) .. " " .. HN.round(nose, 2) .. "\r\n")
            end
        end
    end
    w:close()
    return "SET"
end

function Test.course(player, spec)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Course test: a test is already running") end
    local path = {}
    for x, y in string.gmatch(spec, "(%d+),(%d+)") do path[#path + 1], path[#path + 2] = tonumber(x) + 0.5, tonumber(y) + 0.5 end
    if #path < 4 then return RT.say(player, "COURSE TEST NOT RUN: give at least two points") end
    local z, len = 0, 0
    for i = 1, #path / 2 - 1 do len = len + math.sqrt(HN.dist2(path[i * 2 - 1], path[i * 2], path[i * 2 + 1], path[i * 2 + 2])) end
    local dx, dy = path[3] - path[1], path[4] - path[2]
    local w = math.abs(dx) >= math.abs(dy) and (dx >= 0 and "E" or "W") or (dy >= 0 and "S" or "N")
    local sq = getCell():getGridSquare(math.floor(path[1]), math.floor(path[2]), z)
    if sq == nil then return RT.say(player, "COURSE TEST NOT RUN: the ground at the first point is not loaded") end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w], nil, sq)
    if v == nil then return RT.say(player, "COURSE TEST NOT RUN: the game would not make a car") end
    HN.tryOnce("drivetest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) end
    end)
    v:setHotwired(true)
    local cnt = Drive.count
    local c = { kind0 = "road", course = true, most = 60 + len, player = player, v = v, path = path, len = len, made = {}, words = {}, off = 0, top = 0, logAt = 0, pics = 0, n = "door",
        raw = string.find(spec, "!raw", 1, true) ~= nil or nil, blind = string.find(spec, "!blind", 1, true) ~= nil or nil,
        backs0 = cnt.backs or 0, plow0 = cnt.plow or 0, crash0 = cnt.crash or 0,
        home = { player:getX(), player:getY(), z }, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    HN.log("ROAD: the course is " .. table.concat(path, ", ") .. " (" .. HN.round(len) .. " tiles)")
    c.at = HN.now()
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "ROAD TEST NOT RUN: the car went away") end
        local dsq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local rec = dsq ~= nil and person(c, dsq) or nil
        if rec == nil then return done(c, "ROAD TEST NOT RUN: no room for the driver near the car") end
        c.id = rec.id
        c.at = HN.now()
        HN.log("ROAD: the car is " .. tostring(Drive.size(v)) .. " tiles to each side, " .. tostring(select(2, Drive.size(v))) .. " to its nose")
        roadStep()
    end)
end

local function differs(a, b, out, where)
    if type(a) ~= type(b) then out[#out + 1] = where .. ": " .. tostring(a) .. " / " .. tostring(b) return end
    if type(a) == "table" then
        for k, v in pairs(a) do differs(v, b[k], out, where .. "." .. tostring(k)) end
        for k, v in pairs(b) do if a[k] == nil then out[#out + 1] = where .. "." .. tostring(k) .. ": nil / " .. tostring(v) end end
    elseif type(a) == "number" then
        if math.abs(a - b) > 0.01 then out[#out + 1] = where .. ": " .. a .. " / " .. b end
    elseif a ~= b then out[#out + 1] = where .. ": " .. tostring(a) .. " / " .. tostring(b) end
end
local function byName(d)
    local out = { eng = d.eng, al = d.al, s = d.s, skin = d.skin, hot = d.hot, key = d.key, keyId = d.keyId, rust = d.rust, parts = {} }
    for i = 1, #d.parts do
        local e = d.parts[i]
        local q = { c = e.c, t = e.t, u = e.u, a = e.a, dl = e.dl, wd = e.wd, wo = e.wo, bc = e.bc, it = {} }
        for k = 1, e.it ~= nil and #e.it or 0, 2 do q.it[e.it[k]] = e.it[k + 1] end
        for k = 1, e.full ~= nil and #e.full or 0 do local f = e.full[k] q.it[f.t .. " (its state)"] = { fl = f.fl ~= nil and HN.round(f.fl * 100) or nil, ft = f.ft, k = f.k, c = f.c, u = f.u } end
        out.parts[e.id] = q
    end
    return out
end

function Test.car(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car test: a test is already running") end
    local Car = HN.Car
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local path, w = place(px, py, z)
    if path == nil then return RT.say(player, "Car test NOT RUN: no open place near you") end
    local x, y = math.floor(path[1]), math.floor(path[2])
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w[3]], nil, getCell():getGridSquare(x, y, z))
    if v == nil then return RT.say(player, "Car test NOT RUN: the game would not make a car") end
    local marks = {}
    local ok, err = pcall(function()
        v:repair()
        local function part(id) return v:getPartById(id) end
        if part("GasTank") ~= nil then part("GasTank"):setContainerContentAmount(7.5) marks[#marks + 1] = "fuel 7.5" end
        if part("Engine") ~= nil then part("Engine"):setCondition(37) marks[#marks + 1] = "engine 37" end
        if part("TireFrontLeft") ~= nil then part("TireFrontLeft"):setInventoryItem(nil) marks[#marks + 1] = "a tyre off" end
        if part("DoorFrontRight") ~= nil and part("DoorFrontRight"):getDoor() ~= nil then part("DoorFrontRight"):getDoor():setLocked(true) marks[#marks + 1] = "a door locked" end
        local win = part("WindowRearLeft") ~= nil and part("WindowRearLeft"):getWindow() or nil
        if win ~= nil then win:damage(win:getHealth()) marks[#marks + 1] = "a window broken" end
        local boot = part("TruckBed") ~= nil and part("TruckBed"):getItemContainer() or nil
        if boot ~= nil then boot:removeAllItems() boot:AddItems("Base.Hammer", 2) marks[#marks + 1] = "two hammers in the boot" end
        if boot ~= nil then
            local can, key = instanceItem("Base.PetrolCan"), instanceItem("Base.CarKey")
            can:getFluidContainer():Empty()
            can:getFluidContainer():addFluid(FluidType.FromNameLower("petrol"), 3)
            key:setKeyId(4711)
            boot:AddItem(can) boot:AddItem(key)
            marks[#marks + 1] = "3 litres in a can and a key in the boot"
        end
        v:setEngineFeature(33, 71, 2801) v:setAlarmed(true)
        marks[#marks + 1] = "a poor quiet engine and an alarm"
        v:setHotwired(true)
    end)
    if not ok then
        v:permanentlyRemove()
        return RT.say(player, "CAR TEST FAIL: could not mark the car: " .. tostring(err))
    end
    local c = { kind0 = "car", player = player }
    RT.talkTesting = c
    RT.say(player, "Car test: a moment. A car the test made is taken out of the world and set down again")
    RT.after(1, function()
        local function over(text, car)
            RT.talkTesting = nil
            if car ~= nil and not car:isRemovedFromWorld() then car:permanentlyRemove() end
            RT.say(player, text)
        end
        local d1 = nil
        local ok1, e1 = pcall(function() d1 = Car.take(v) end)
        if not ok1 or d1 == nil then return over("CAR TEST FAIL: could not write the car down and take it away: " .. tostring(e1), v) end
        RT.after(1, function()
            if not v:isRemovedFromWorld() then return over("CAR TEST FAIL: the car is still in the world after it was taken away", v) end
            local v2 = nil
            local ok2, e2 = pcall(function() v2 = Car.put(d1, x + w[1] * 8, y + w[2] * 8, z) end)
            if not ok2 or v2 == nil then return over("CAR TEST FAIL: could not set the car down again: " .. tostring(e2)) end
            RT.after(1.5, function()
                local d2 = nil
                local ok3, e3 = pcall(function() d2 = Car.pack(v2) end)
                if not ok3 then return over("CAR TEST FAIL: could not write the second car down: " .. tostring(e3), v2) end
                local out = {}
                differs(byName(d1), byName(d2), out, "car")
                local turned = math.abs(math.deg(d1.hd - d2.hd))
                if turned > 180 then turned = 360 - turned end
                if #out > 0 then
                    local few = {}
                    for i = 1, math.min(#out, 8) do few[i] = out[i] end
                    return over("CAR TEST FAIL: " .. #out .. " thing(s) are not as they were: " .. table.concat(few, "; "), v2)
                end
                over("CAR TEST PASS: " .. #d1.parts .. " parts the same after being out of the world (" .. table.concat(marks, ", ") .. "); its nose " .. HN.round(turned) .. " degrees from where it pointed", v2)
            end)
        end)
    end)
end

Test.FAULT_CARS = { "Base.PickUpTruck", "Base.PickUpVan", "Base.CarNormal" }
function Test.faults(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car faults test: a test is already running") end
    local Car = HN.Car
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local path, w = place(px, py, z)
    if path == nil then return RT.say(player, "CAR FAULTS TEST NOT RUN: no open place near you") end
    local x, y = math.floor(path[1]), math.floor(path[2])
    local words, v = {}, nil
    RT.talkTesting = { kind0 = "carfaults", player = player }
    local nightWas = HN.Goals.isNight
    local function over(text)
        RT.talkTesting = nil
        HN.Goals.isNight = nightWas
        if v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
        RT.say(player, text .. " (" .. table.concat(words, "; ") .. ")")
    end
    local function try(what, fn)
        local ok, bad = pcall(fn)
        if ok and bad == nil then return true end
        over("CAR FAULTS TEST FAIL: " .. what .. ": " .. tostring(bad))
        return false
    end
    if not try("the boots", function()
        for i = #Test.FAULT_CARS, 1, -1 do
            local s = Test.FAULT_CARS[i]
            v = addVehicleDebug(s, IsoDirections[w[3]], nil, getCell():getGridSquare(x, y, z))
            if v == nil then return "the game would not make a " .. s end
            local p, box = Car.boot(v)
            if box == nil then return "no boot found on a " .. s end
            words[#words + 1] = s .. ": " .. tostring(p:getId()) .. ", holds " .. p:getContainerCapacity()
            if i > 1 then v:permanentlyRemove() end
        end
    end) then return end
    RT.after(1, function()
        if not try("the wheels", function()
            v:repair()
            local off0 = Car.wheels(v)
            if off0 ~= 0 then return off0 .. " wheel(s) missed on a whole car" end
            v:getPartById("TireFrontLeft"):setInventoryItem(nil)
            local off, _, types = Car.wheels(v)
            if off ~= 1 or types == nil then return "a wheel is off and " .. off .. " are missed" end
            local fits = nil
            for t in pairs(types) do if instanceItem(t) ~= nil then fits = t end end
            if fits == nil then return "no tyre the game knows is named for it" end
            words[#words + 1] = "a wheel off: wants " .. fits
            v:getPartById("TireFrontLeft"):setInventoryItem(instanceItem(fits))
            v:engineDoStartingSuccess() v:engineDoRunning()
            Car.running(v, true)
            if not v:isEngineRunning() then return "the engine would not run" end
            HN.Goals.isNight = function() return true end
        end) then return end
        local c = { v = v, id = "none" }
        if not try("the lights", function()
            HN.Drive.lights(c, HN.now())
            if v:getHeadlightsOn() ~= true then return "dark, and they are off" end
            HN.Goals.isNight = function() return false end
            HN.Drive.lights(c, HN.now() + HN.Drive.LIGHT_MS + 1)
            if v:getHeadlightsOn() == true then return "light, and they are on" end
            words[#words + 1] = "lights on by dark and off by day"
            v:shutOff()
            HN.Drive.engine(c, HN.now())
            if c.stalled == nil then return "the engine is off and it is not noticed" end
        end) then return end
        local t0 = HN.now()
        local function look()
            local shot = false
            if not try("starting it again", function()
                shot = HN.Drive.engine(c, HN.now())
                if shot then return "it did not start in " .. HN.Drive.START_S .. " s" end
            end) then return end
            if c.stalled ~= nil then return RT.after(0.25, look) end
            words[#words + 1] = "cut out, started again in " .. HN.round((HN.now() - t0) / 100) / 10 .. " s, battery " .. HN.round(v:getBatteryCharge() * 100) .. "%"
            v:setHeadlightsOn(true)
            Car.running(v, true)
            Car.reset()
            Car.step()
            RT.after(3, function()
                if not try("left running", function()
                    if v:isEngineRunning() then return "it still runs" end
                    if v:getHeadlightsOn() == true then return "its lights are still on" end
                    words[#words + 1] = "left running: switched off"
                end) then return end
                over("CAR FAULTS TEST PASS: boots, wheels, lights, a stalled engine and one left running")
            end)
        end
        look()
    end)
end

Test.TRIP_OUT_S, Test.TRIP_BACK_S = 200, 220
local function carWith(sql)
    local found = nil
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it["next"](it)
        if v:getSqlId() == sql then found = v end
    end
    return found
end
local function tripStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "trip" then return end
    local now = HN.now()
    local rec, fol = Store.get(c.id), Store.get(c.fid)
    if rec == nil or fol == nil then return done(c, "TRIP TEST FAIL: somebody is gone (" .. table.concat(c.words, "; ") .. ")") end
    local body = RT.bodies[c.id]
    if now - c.logAt >= 5000 then
        c.logAt = now
        local d = Drive.driving(c.id)
        HN.log("TRIP " .. c.n .. ": driver at " .. rec.x .. "," .. rec.y .. (body ~= nil and " (body)" or " (paper)") .. (rec.ride ~= nil and ", in a car" or "") .. (rec.car ~= nil and ", car on paper" or "") .. (rec.carId ~= nil and ", car " .. rec.carId or "")
            .. ", trip " .. (rec.tv ~= nil and (rec.tv.st .. " stop " .. tostring(rec.tv.i) .. (rec.tv.near and " near" or "")) or "none") .. (d ~= nil and ", driving, " .. HN.round(d.left or 0) .. " to go" or "") .. "; friend at " .. fol.x .. "," .. fol.y .. (RT.bodies[c.fid] ~= nil and " (body)" or " (paper)"))
    end
    if c.n == "out" then
        if rec.ride ~= nil and not c.in1 then
            c.in1 = true
            c.words[#c.words + 1] = "took their car " .. HN.round((now - c.at) / 1000) .. " s after setting out"
            shot("trip1")
        end
        if rec.car ~= nil and body == nil then
            if c.v ~= nil and not c.v:isRemovedFromWorld() then return done(c, "TRIP TEST FAIL: they are on paper with their car, and the car still stands in the world") end
            local far = math.sqrt(HN.dist2(rec.x, rec.y, c.x0, c.y0))
            c.fuel1 = HN.Wheels.tank(rec.car)
            c.words[#c.words + 1] = "drove out of the loaded ground and on, on paper, " .. HN.round(far) .. " tiles off after " .. HN.round((now - c.at) / 1000) .. " s (" .. (fol.ride == nil and RT.bodies[c.fid] == nil and "the friend with them" or "the friend left behind") .. "); tank " .. HN.round(c.fuel0 * 10) / 10 .. " to " .. HN.round(c.fuel1 * 10) / 10
            c.v = nil
            HN.Travel.stop(rec)
            HN.Travel.start(rec, "roam", c.x0, c.y0)
            c.n, c.at, c.nudged = "back", now, nil
        elseif now - c.at > Test.TRIP_OUT_S * 1000 then
            return done(c, "TRIP TEST FAIL: not out of the loaded ground on paper within " .. Test.TRIP_OUT_S .. " s (driver at " .. rec.x .. "," .. rec.y .. (body ~= nil and ", has a body" or ", no body") .. (rec.ride ~= nil and ", in the car" or ", not in a car") .. (rec.tv ~= nil and ", trip " .. rec.tv.st or ", no trip") .. "; " .. table.concat(c.words, "; ") .. ")")
        end
    elseif c.n == "back" then
        if not c.nudged and rec.tv ~= nil and rec.tv.st == "go" then
            c.nudged = true
            HN.tryOnce("triptest.hour", HN.Travel.hour, rec, HN.Places.now(), HN.hourOfDay())
        end
        local v = rec.carId ~= nil and carWith(rec.carId) or nil
        if v ~= nil and not c.in2 then
            c.in2 = true
            c.words[#c.words + 1] = "came back onto loaded ground in the car after " .. HN.round((now - c.at) / 1000) .. " s (a " .. tostring(v:getScriptName()) .. ")"
            c.v = v
            shot("trip2")
        end
        local e = math.sqrt(HN.dist2(rec.x, rec.y, c.x0, c.y0))
        if c.in2 and body ~= nil and rec.ride == nil and rec.tv == nil or c.in2 and body ~= nil and rec.ride == nil and e < 12 then
            local tank = v ~= nil and v:getPartById("GasTank") or nil
            local fuel = tank ~= nil and tank:getContainerContentAmount() or -1
            shot("trip3")
            c.words[#c.words + 1] = "and stands " .. HN.round(e) .. " tiles from where they first set out, on their feet; tank " .. HN.round(fuel * 10) / 10
            if v == nil or v:getScriptName() ~= c.script then return done(c, "TRIP TEST FAIL: the car that came back is not the one that left (" .. table.concat(c.words, "; ") .. ")") end
            if fuel >= c.fuel1 then return done(c, "TRIP TEST FAIL: the way back took no fuel (" .. table.concat(c.words, "; ") .. ")") end
            return done(c, "TRIP TEST PASS: " .. table.concat(c.words, "; "))
        end
        if now - c.at > Test.TRIP_BACK_S * 1000 then
            return done(c, "TRIP TEST NOT PROVEN: out worked, but they were not back within " .. Test.TRIP_BACK_S .. " s (driver at " .. rec.x .. "," .. rec.y .. ", " .. HN.round(e) .. " tiles off" .. (body ~= nil and ", has a body" or ", no body") .. (rec.car ~= nil and ", car on paper" or "") .. (rec.tv ~= nil and ", trip " .. rec.tv.st or ", no trip") .. "; " .. table.concat(c.words, "; ") .. ")")
        end
    end
    RT.after(0.25, tripStep)
end

function Test.cost(c)
    local k, o = Drive.count, c.k0
    if o == nil then return "" end
    local function r2(x) return HN.round(x * 100) / 100 end
    local n, f = math.max(1, (k.looks or 0) - o[1]), math.max(1, (k.ticks or 0) - o[5])
    return "; backed up " .. (k.backs or 0) - o[3] .. " times; " .. n .. " looks of " .. r2(((k.lookMs or 0) - o[2]) / n) .. " ms, " .. (k.lookWorst or 0) .. " at the worst; " .. f .. " frames of " .. r2(((k.tickMs or 0) - o[4]) / f) .. " ms, " .. (k.tickWorst or 0) .. " at the worst"
end

Test.TRAIL_S = 14
function Test.mapTrail(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Map trail test: a test is already running") end
    local MM, St = HN.MapMarks, HN.Streets
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    local sx, sy = nil, nil
    for k = 0, 7 do
        local a = k * math.pi / 4
        local qx, qy = St.near(px + math.cos(a) * 700, py + math.sin(a) * 700, 60)
        if qx ~= nil and sx == nil and HN.Cars.streets(qx, qy, px, py) ~= nil then sx, sy = math.floor(qx), math.floor(qy) end
    end
    if sx == nil then return RT.say(player, "MAP TRAIL TEST NOT RUN: no streets some 700 tiles off that lead here") end
    local rec = { id = Store.newId(), x = sx, y = sy, z = 0, born = HN.Places.now(), prof = "none", tr = {} }
    HN.Look.newLook(rec) HN.Look.newName(rec) Store.add(rec)
    rec.car = { s = "Base.CarNormal", skin = 0, parts = { { id = "GasTank", c = 100, a = 30, cap = 40 } } }
    local c = { kind0 = "maptrail", player = player, id = rec.id }
    RT.talkTesting = c
    local mine = MM.mine
    MM.mine = function(r, key) return r == rec or mine(r, key) end
    local function over(text)
        MM.mine, RT.talkTesting = mine, nil
        HN.Travel.stop(rec)
        rec.car = nil
        RT.dropPeople({ rec.id })
        if ISWorldMap_instance ~= nil and ISWorldMap_instance:isVisible() then HN.tryOnce("maptrail.shut", ISWorldMap.HideWorldMap, 0) end
        RT.say(player, text)
    end
    HN.Travel.start(rec, "home", px, py)
    MM.openMap()
    if ISWorldMap_instance ~= nil and ISWorldMap_instance.mapAPI ~= nil then
        HN.tryOnce("maptrail.look", function() local api = ISWorldMap_instance.mapAPI api:centerOn((sx + px) / 2, (sy + py) / 2) api:setZoom(15.2) end)
    end
    local x0, y0, h0 = sx, sy, HN.worldMinutes()
    if HN.Auto ~= nil and HN.Auto.run ~= nil then RT.after(Test.TRAIL_S - 2, function() getCore():TakeFullScreenshot("HN_maptrail.png") end) end
    RT.after(Test.TRAIL_S, function()
        if rec.tv == nil or rec.tv.path == nil then return over("MAP TRAIL TEST FAIL: their way was not worked out") end
        local gone, off = 0, 0
        local i = rec.tv.i or 2
        gone = math.sqrt(HN.dist2(rec.x, rec.y, x0, y0))
        local _, _, d = St.near(rec.x, rec.y, 60)
        off = d or 99
        local secs = (HN.worldMinutes() - h0) * getGameTime():getMinutesPerDay() * 60 / 1440
        local kmh = gone / math.max(1, secs) * 3.6
        local seen = 0
        for k = 1, #MM.rides do if MM.rides[k].id == rec.id then seen = 1 end end
        local words = HN.round(gone) .. " tiles in " .. HN.round(secs) .. " s, about " .. HN.round(kmh) .. " km/h as the crow flies; " .. HN.round(off) .. " tiles off a street; stop " .. i .. " of " .. #rec.tv.path / 2
        if not MM.openMap() then return over("MAP TRAIL TEST FAIL: the big map did not open (" .. words .. ")") end
        if seen == 0 then return over("MAP TRAIL TEST FAIL: they are not on the map (" .. words .. ")") end
        if HN.disabled["mapmarks.rides"] ~= nil then return over("MAP TRAIL TEST FAIL: the drawing broke") end
        if gone < 20 or kmh > 110 then return over("MAP TRAIL TEST FAIL: not a car's speed (" .. words .. ")") end
        if off > 12 then return over("MAP TRAIL TEST FAIL: not on a street (" .. words .. ")") end
        over("MAP TRAIL TEST PASS: on the map and moving: " .. words)
    end)
end

function Test.trip(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Trip test: a test is already running") end
    if HN.Travel == nil or HN.Wheels == nil then return RT.say(player, "Trip test NOT RUN: far-away travel is not loaded") end
    local Roads = HN.Roads
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sx, sy = Roads.nearRoad(px, py, 2)
    if sx == nil then return RT.say(player, "Trip test NOT RUN: no road near you") end
    local ex, ey = nil, nil
    for _, far in ipairs({ 420, 340, 520 }) do
        for k = 0, 7 do
            local a = k * math.pi / 4
            local qx, qy = Roads.nearRoad(sx + math.cos(a) * far, sy + math.sin(a) * far, 2)
            if qx ~= nil and ex == nil then
                local j = Roads.route(sx, sy, qx, qy)
                if j ~= nil and j.path ~= nil and not j.straight and (j.road or 0) >= 0.8 then ex, ey = qx, qy end
            end
        end
    end
    if ex == nil then return RT.say(player, "Trip test NOT RUN: no road from here that leads far enough") end
    if not open(sx, sy, z) then return RT.say(player, "Trip test NOT RUN: no room for a car on the road at " .. sx .. "," .. sy) end
    local dx, dy = ex - sx, ey - sy
    local w = math.abs(dx) >= math.abs(dy) and (dx >= 0 and "E" or "W") or (dy >= 0 and "S" or "N")
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w], nil, getCell():getGridSquare(sx, sy, z))
    if v == nil then return RT.say(player, "Trip test NOT RUN: the game would not make a car") end
    local fuel0 = 0
    HN.tryOnce("drivetest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) fuel0 = tank:getContainerContentAmount() end
        v:setHotwired(true)
    end)
    local wheelsOn = HN.Wheels.ON
    HN.Wheels.ON = true
    local c = { kind0 = "trip", wheelsOn = wheelsOn, player = player, v = v, made = {}, words = {}, logAt = 0, n = "out", x0 = sx, y0 = sy, fuel0 = fuel0, script = v:getScriptName(),
        walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Party.testing = false, false, false, true
    RT.say(player, "Trip test: hands off, some minutes. Two people drive off down the road in a car the test made, and come back")
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "TRIP TEST NOT RUN: the car went away") end
        local a = Body.findFreeSquare(sx, sy, z, 4, 7)
        local rec = a ~= nil and person(c, a, true) or nil
        local b = Body.findFreeSquare(sx, sy, z, 4, 7)
        local fol = b ~= nil and person(c, b, true) or nil
        if rec == nil or fol == nil then return done(c, "TRIP TEST NOT RUN: no room for the two near the car") end
        c.id, c.fid = rec.id, fol.id
        HN.Party.join(fol, rec.id, "love")
        rec.carId = v:getSqlId()
        HN.Wheels.claimed[rec.carId] = rec.id
        HN.Travel.start(rec, "roam", ex, ey)
        HN.Goals.news(rec.id)
        HN.log("TRIP: from " .. sx .. "," .. sy .. " to " .. ex .. "," .. ey .. "; you are at " .. px .. "," .. py)
        c.at = HN.now()
        tripStep()
    end)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Drive test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local path, w = place(px, py, z)
    if path == nil then return RT.say(player, "Drive test NOT RUN: no open place near you for a way of " .. Test.LEG1 .. " tiles, a corner, and " .. Test.LEG2 .. " more") end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w[3]], nil, getCell():getGridSquare(math.floor(path[1]), math.floor(path[2]), z))
    if v == nil then return RT.say(player, "Drive test NOT RUN: the game would not make a car") end
    HN.tryOnce("drivetest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) end
    end)
    local c = { kind0 = "drive", player = player, v = v, path = path, made = {}, words = {}, off = 0, top = 0, nearest = 99, logAt = 0, n = "door",
        walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    local aside = Body.findFreeSquare(math.floor(path[1] + w[2] * 7), math.floor(path[2] + w[1] * 7), z, 0, 4)
    if aside ~= nil then player:teleportTo(aside:getX() + 0.5, aside:getY() + 0.5, z) end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Party.testing = false, false, false, true
    RT.say(player, "Drive test: hands off, about a minute. Somebody drives a car the test made, heading " .. w[3])
    HN.log("DRIVE: the way is " .. table.concat(path, ", ") .. "; you are at " .. px .. "," .. py)
    c.t0, c.at = HN.now(), HN.now()
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "DRIVE TEST NOT RUN: the car went away") end
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local rec = sq ~= nil and person(c, sq) or nil
        if rec == nil then return done(c, "DRIVE TEST NOT RUN: no room for the driver near the car") end
        c.id = rec.id
        if HN.Skills ~= nil then HN.tryOnce("drivetest.noskill", function() rec.prof = "none" end) end
        local fsq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local fol = fsq ~= nil and person(c, fsq, true) or nil
        if fol == nil then return done(c, "DRIVE TEST NOT RUN: no room for the one who is with the driver") end
        c.fid = fol.id
        HN.Party.join(fol, rec.id, "love")
        local wx, wy = path[1] + w[1] * Test.WAY, path[2] + w[2] * Test.WAY
        local wsq = getCell():getGridSquare(math.floor(wx), math.floor(wy), z)
        local other = wsq ~= nil and person(c, wsq) or nil
        if other == nil then return done(c, "DRIVE TEST NOT RUN: no room for the one in the way") end
        c.wid, c.wx, c.wy = other.id, math.floor(wx) + 0.5, math.floor(wy) + 0.5
        c.t0, c.at = HN.now(), HN.now()
        step()
    end)
end

return Test
