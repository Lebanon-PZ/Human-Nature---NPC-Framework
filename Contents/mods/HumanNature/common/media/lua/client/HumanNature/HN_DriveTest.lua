-- HN_DriveTest.lua (v0.3.43): the one-press test of one of ours driving a car (test window, Routes
-- page; HN_Drive, driving-plan.md D2). Debug tool: a player never runs this.
--
-- Drive test. Stand near a wide open place. The TEST makes a car there and takes it away again
-- afterwards (the mod itself never makes a car: this is the debug tool's own doing, so the test can
-- run anywhere, with a car whose state is known). The way is an L: Test.LEG1 tiles straight, a
-- corner, Test.LEG2 tiles more.
--   1. Somebody is made near the car, walks to the driver's door and gets in at the wheel.
--   2. They drive off. Somebody else stands in the way on the first leg: the car must stop short of
--      them, and never come nearer than Test.NEAR tiles (from its middle).
--   3. The one in the way is taken away: the car must go on by itself, round the corner, and stand
--      at the end of the way.
--   4. The driver gets out.
--  * PASS: all of it, never further than Test.OFF tiles from the line. FAIL: which, with the
--    numbers. NOT RUN: no open place for the L near you.
-- Each second it writes a line: where the car is, how fast, how far off the line, what it does.
--
-- Road test (Test.road). Stand near a road. The TEST makes a car on it; somebody gets in at the
-- wheel, you are put in the seat beside them, and they drive you about a hundred tiles down the
-- road, by the mod's own map of the roads (HN_Roads). Then everybody gets out, the car is taken
-- away and you are put back where you stood.
--  * PASS: they got there. NOT PROVEN: the drive ended on the way (a wreck across the road is the
--    world's doing, not a fault): how far they got, and why. FAIL: an error, or off the road.
--    NOT RUN: no road near you, or none that leads anywhere.
--
-- Call rate: on command only; a look ten times a second for a minute and a half at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Ride, Drive, Walk = HN.RT, HN.Store, HN.Body, HN.Ride, HN.Drive, HN.Walk

local Test = {}
HN.DriveTest = Test
Test.LEG1, Test.LEG2 = 22, 12
Test.CUT = 4             -- the corner is cut so far before and after it
Test.WAY = 12            -- the one in the way stands so far along the first leg
Test.NEAR = 2.7          -- never nearer to them than this
Test.OFF = 2.2           -- never further off the line than this
Test.END = 2.6           -- stands within this of the end
Test.MOST_S = 90

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("drivetest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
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
        RT.dropPeople(c.made)
        if v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
    end)
    RT.say(c.player, text)
end
local function fail(c, text) return done(c, "DRIVE TEST FAIL: " .. text .. (#c.words > 0 and " (so far: " .. table.concat(c.words, "; ") .. ")" or "")) end

-- Open ground for a car to drive over: free, outside, no tree, under no car, and no fence or wall
-- to the next square either way.
local function open(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil or not Body.isStandable(sq) or not sq:isOutside() or sq:isVehicleIntersecting() or sq:HasTree() then return false end
    local a, b = cell:getGridSquare(x + 1, y, z), cell:getGridSquare(x, y + 1, z)
    return a ~= nil and b ~= nil and not sq:isBlockedTo(a) and not sq:isHoppableTo(a) and not sq:isBlockedTo(b) and not sq:isHoppableTo(b)
end
-- Every square within `wide` tiles of the line a..b is open.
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
-- An L of open ground near (px, py): where it begins, which way, and which way it turns.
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
                            -- (you stand clear of it)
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

local function person(c, sq)
    local rec, body = RT.newPerson(sq)
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.hp, rec.home, rec.gr, rec.met, rec.party = nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    RT.standBy(rec.id)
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
            local drive, why = Drive.take(body, rec, RT.walkState(c.id), v, c.path, nil)
            if drive == nil then return fail(c, "could not take the wheel: " .. tostring(why)) end
            c.words[#c.words + 1] = "at the wheel after " .. HN.round((now - c.t0) / 100) / 10 .. " s"
            c.n, c.at = "way", now
        elseif now - c.at > 30000 then return fail(c, "the driver was still " .. HN.round(off * 10) / 10 .. " tiles from the door after 30 s")
        elseif rec.goalX == nil and now - (c.goAt or 0) > 2500 then
            c.goAt = now
            if off > 2.2 then Walk.go(body, rec, RT.walkState(c.id), tx, ty, math.floor(v:getZ()), nil, nil, "drive test")
            else HN.Way.stepTo(body, rec, getCell():getGridSquare(tx, ty, math.floor(v:getZ()))) end
        end
        return RT.after(0.1, step)
    end
    -- under way
    if d ~= nil then
        local _, _, d2 = Drive.onPath(d, x, y)
        c.off = math.max(c.off, math.sqrt(d2))
        c.top = math.max(c.top, math.abs(kmh))
        if now - c.logAt >= 1000 then
            c.logAt = now
            HN.log("DRIVE " .. c.n .. ": at " .. HN.round(x * 10) / 10 .. "," .. HN.round(y * 10) / 10 .. ", " .. HN.round(kmh * 10) / 10 .. " km/h (means " .. HN.round((d.want or 0) * 36) / 10 .. "), " .. HN.round(math.sqrt(d2) * 10) / 10 .. " off the line, nose " .. HN.round(math.deg(d.off or 0)) .. " degrees off, push " .. HN.round((d.a or 0) * 10) / 10 .. ", " .. HN.round(d.left or 0) .. " tiles to go" .. (d.gap ~= nil and ", " .. d.what .. " " .. HN.round(d.gap * 10) / 10 .. " ahead" or "") .. (d.standing and ", stands" or ""))
        end
    end
    if c.n == "way" then
        -- the one in the way
        local ob = RT.bodies[c.wid]
        if ob == nil then return fail(c, "the one in the way went away") end
        local gap = math.sqrt(HN.dist2(x, y, ob:getX(), ob:getY()))
        c.nearest = math.min(c.nearest, gap)
        if gap < Test.NEAR then return fail(c, "the car came within " .. HN.round(gap * 10) / 10 .. " tiles of somebody standing in its way") end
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
        if rec.ride == nil and body ~= nil and body:getDoRender() == true then
            c.words[#c.words + 1] = "the driver got out"
            return done(c, "DRIVE TEST PASS: " .. table.concat(c.words, "; "))
        end
        if now - c.at > 10000 then return fail(c, "the driver did not get out within 10 s of arriving") end
    end
    RT.after(0.1, step)
end

---------------------------------------------------------------------------
-- Road test
---------------------------------------------------------------------------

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
            -- you first, in the seat beside the wheel; then they take the wheel and drive off
            if not v:enter(1, c.player) then return done(c, "ROAD TEST NOT RUN: you could not be put in the car") end
            v:setCharacterPosition(c.player, 1, "inside")
            c.rides = true
            local drive, why = Drive.take(body, rec, RT.walkState(c.id), v, c.path, nil)
            if drive == nil then return done(c, "ROAD TEST FAIL: could not take the wheel: " .. tostring(why)) end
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
        c.left = d.left
        if now - c.logAt >= 1000 then
            c.logAt = now
            HN.log("ROAD: at " .. HN.round(x * 10) / 10 .. "," .. HN.round(y * 10) / 10 .. ", " .. HN.round(kmh * 10) / 10 .. " km/h (means " .. HN.round((d.want or 0) * 36) / 10 .. "), " .. HN.round(math.sqrt(d2) * 10) / 10 .. " off the line, nose " .. HN.round(math.deg(d.off or 0)) .. " degrees off, push " .. HN.round((d.a or 0) * 10) / 10 .. ", " .. HN.round(d.left or 0) .. " tiles to go" .. (d.gap ~= nil and ", " .. d.what .. " " .. HN.round(d.gap * 10) / 10 .. " ahead" or "") .. (d.standing and ", stands" or ""))
        end
        if c.pics < 3 and gone > c.len * (c.pics + 1) / 4 then c.pics = c.pics + 1 shot("road" .. c.pics) end
        if now - c.at > Test.MOST_S * 1000 then
            return done(c, "ROAD TEST NOT PROVEN: still driving after " .. Test.MOST_S .. " s, " .. HN.round(d.left or 0) .. " of " .. HN.round(c.len) .. " tiles to go")
        end
        return RT.after(0.1, roadStep)
    end
    local why = Drive.last ~= nil and Drive.last.id == c.id and Drive.last.why or "?"
    local numbers = HN.round(gone) .. " tiles from where they set out, in " .. HN.round((now - c.at) / 1000) .. " s; " .. HN.round(c.top) .. " km/h at most, " .. HN.round(c.off * 10) / 10 .. " tiles off the line at the worst"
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
    -- a spot on a road about a hundred tiles off, and the way there by road
    local job = nil
    for _, far in ipairs({ 112, 96, 144 }) do
        for k = 0, 7 do
            local a = k * math.pi / 4
            local ex, ey = Roads.nearRoad(sx + math.cos(a) * far, sy + math.sin(a) * far, 1)
            if ex ~= nil and job == nil then
                local j = Roads.route(sx, sy, ex, ey)
                if j ~= nil and j.path ~= nil and not j.straight and (j.road or 0) >= 0.85 and j.len >= 70 and j.len <= 220 then job = j end
            end
        end
    end
    if job == nil then return RT.say(player, "Road test NOT RUN: no road from here that leads a hundred tiles on") end
    local path = {}
    for i = 1, #job.path do path[i] = job.path[i] + 0.5 end
    -- the car: on the first stop, its nose the way the road leads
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
    local c = { kind0 = "road", player = player, v = v, path = path, len = job.len, made = {}, words = {}, off = 0, top = 0, logAt = 0, pics = 0, n = "door",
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
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    RT.say(player, "Drive test: hands off, about a minute. Somebody drives a car the test made, heading " .. w[3])
    HN.log("DRIVE: the way is " .. table.concat(path, ", ") .. "; you are at " .. px .. "," .. py)
    c.t0, c.at = HN.now(), HN.now()
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "DRIVE TEST NOT RUN: the car went away") end
        -- the driver, a few steps from the car; and somebody standing in the way
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local rec = sq ~= nil and person(c, sq) or nil
        if rec == nil then return done(c, "DRIVE TEST NOT RUN: no room for the driver near the car") end
        c.id = rec.id
        local wx, wy = path[1] + w[1] * Test.WAY, path[2] + w[2] * Test.WAY
        local wsq = getCell():getGridSquare(math.floor(wx), math.floor(wy), z)
        local other = wsq ~= nil and person(c, wsq) or nil
        if other == nil then return done(c, "DRIVE TEST NOT RUN: no room for the one in the way") end
        c.wid = other.id
        c.t0, c.at = HN.now(), HN.now()
        step()
    end)
end

return Test
