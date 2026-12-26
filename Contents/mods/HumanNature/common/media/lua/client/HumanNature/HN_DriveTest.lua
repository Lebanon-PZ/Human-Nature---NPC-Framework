-- HN_DriveTest.lua (v0.3.43): the one-press test of one of ours driving a car (test window, Cars
-- page; HN_Drive, driving-plan.md D2). Debug tool: a player never runs this.
--
-- Drive test. Stand near a wide open place. The TEST makes a car there and takes it away again
-- afterwards (the mod itself never makes a car: this is the debug tool's own doing, so the test can
-- run anywhere, with a car whose state is known). The way is an L: Test.LEG1 tiles straight, a
-- corner, Test.LEG2 tiles more.
--   1. Somebody is made near the car, and a second one who is with them. The car has no key in it
--      and the first has no hands for the wires: it must not go for them (Drive.goes). Then the
--      test hotwires it. The first walks to the driver's door and gets in at the wheel.
--   2. They wait until the one who is with them is in, and drive off. Somebody else stands in the
--      way on the first leg: the car must stop short of them, and never come nearer than Test.NEAR
--      tiles (from its middle).
--   3. The one in the way is taken away: the car must go on by itself, round the corner, and stand
--      at the end of the way.
--   4. Both get out, and there is less in the tank than before.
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
-- Car test (Test.car). The same car after it has been out of the world (HN_Car). The TEST makes a
-- car and marks it: fuel to an odd amount, a tyre off, a door locked, a window broken, the engine
-- worn, two hammers in the boot, hotwired. It is written down and taken out of the world, set down
-- again a few tiles on, and written down again: the two must say the same, part for part.
--  * PASS: the same. FAIL: what differs. NOT RUN: no open ground.
--
-- Trip test (Test.trip). The whole round of a trip by car (HN_Wheels). Stand near a road, by day.
-- The TEST makes a car on it, and two people: one who has that car and sets out on a trip far down
-- the road, and one who is with them. You stay where you are.
--   1. Out: they must get in (the second waited for), drive off down the road, and at the edge of
--      the loaded ground go on, on paper: no car there any more, nobody's body, the car written
--      down with its driver.
--   2. Back: the driver is turned round, to the spot the car first stood on. They must come
--      driving back in: a car in the world again (the same make, less in its tank), and at the end
--      the driver out of it, on their feet.
--  * PASS: both. NOT PROVEN: out worked, back did not get there in time (how far). FAIL: which,
--    with what was seen. NOT RUN: no road near you that leads far enough.
--
-- Call rate: on command only; a look four times a second for seven minutes at most.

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
                -- (no key in it, no hands for the wires: not theirs to start)
                c.keyTried = true
                v:setKeysInIgnition(false)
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
    -- the one who is with the driver gets in before the car leaves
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
    v:setHotwired(true)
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

---------------------------------------------------------------------------
-- Car test
---------------------------------------------------------------------------

local function differs(a, b, out, where)
    if type(a) ~= type(b) then out[#out + 1] = where .. ": " .. tostring(a) .. " / " .. tostring(b) return end
    if type(a) == "table" then
        for k, v in pairs(a) do differs(v, b[k], out, where .. "." .. tostring(k)) end
        for k, v in pairs(b) do if a[k] == nil then out[#out + 1] = where .. "." .. tostring(k) .. ": nil / " .. tostring(v) end end
    elseif type(a) == "number" then
        if math.abs(a - b) > 0.01 then out[#out + 1] = where .. ": " .. a .. " / " .. b end
    elseif a ~= b then out[#out + 1] = where .. ": " .. tostring(a) .. " / " .. tostring(b) end
end
-- (the parts by name, and what lies in each as a list one can compare)
local function byName(d)
    local out = { s = d.s, skin = d.skin, hot = d.hot, key = d.key, keyId = d.keyId, rust = d.rust, parts = {} }
    for i = 1, #d.parts do
        local e = d.parts[i]
        local q = { c = e.c, t = e.t, u = e.u, a = e.a, dl = e.dl, wd = e.wd, wo = e.wo, bc = e.bc, it = {} }
        for k = 1, e.it ~= nil and #e.it or 0, 2 do q.it[e.it[k]] = e.it[k + 1] end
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

---------------------------------------------------------------------------
-- Trip test
---------------------------------------------------------------------------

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
            -- turned round: back to where the car first stood
            HN.Travel.stop(rec)
            HN.Travel.start(rec, "roam", c.x0, c.y0)
            c.n, c.at, c.nudged = "back", now, nil
        elseif now - c.at > Test.TRIP_OUT_S * 1000 then
            return done(c, "TRIP TEST FAIL: not out of the loaded ground on paper within " .. Test.TRIP_OUT_S .. " s (driver at " .. rec.x .. "," .. rec.y .. (body ~= nil and ", has a body" or ", no body") .. (rec.ride ~= nil and ", in the car" or ", not in a car") .. (rec.tv ~= nil and ", trip " .. rec.tv.st or ", no trip") .. "; " .. table.concat(c.words, "; ") .. ")")
        end
    elseif c.n == "back" then
        -- (on paper they move once a game hour, and it is that hour's look that sees you are near and
        -- lets them come on by the second. The test does not wait for the hour to strike.)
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

function Test.trip(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Trip test: a test is already running") end
    if HN.Travel == nil or HN.Wheels == nil then return RT.say(player, "Trip test NOT RUN: far-away travel is not loaded") end
    local Roads = HN.Roads
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sx, sy = Roads.nearRoad(px, py, 2)
    if sx == nil then return RT.say(player, "Trip test NOT RUN: no road near you") end
    -- a place far down the road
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
    HN.Wheels.ON = true -- (the test tries what is switched off as it ships)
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
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Party.testing = false, false, false, true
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
        -- (a driver with no hands for the wires)
        if HN.Skills ~= nil then HN.tryOnce("drivetest.noskill", function() rec.prof = "none" end) end
        -- somebody who is with the driver
        local fsq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local fol = fsq ~= nil and person(c, fsq, true) or nil
        if fol == nil then return done(c, "DRIVE TEST NOT RUN: no room for the one who is with the driver") end
        c.fid = fol.id
        HN.Party.join(fol, rec.id, "love")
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
