require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body = HN.RT, HN.Store, HN.Body

local Test = {}
HN.CarOwnTest = Test
Test.CAR = { 16, 22 }
Test.HOME = 18
Test.OWN_S = 200
Test.RUN_LEAST = 30
Test.RUN_AS = 300
Test.EDGE = 25
Test.LOOKS = 6000
Test.HOUSE_R = 20
Test.STAY_S = 170
Test.RUN_S = 520
Test.SETTLE_S = 25
Test.DEAD = 7
Test.AWAY_S = 70

local function say(c, text) HN.log("CAROWN " .. text) c.lines[#c.lines + 1] = text end

local function done(c)
    RT.talkTesting = nil
    HN.tryOnce("carowntest.back", function()
        local Cars, Wheels, Drive, Ride = HN.Cars, HN.Wheels, HN.Drive, HN.Ride
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        Cars.RUN_FROM, Cars.RUN_TO, Cars.RUN, Cars.RUN_STAY = c.runFrom, c.runTo, c.run, c.runStay
        if c.moreOn then c.moreOn, Wheels.more = nil, c.moreWas end
        for _, z in ipairs(c.zeds) do if z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        local v = c.v
        if v ~= nil and not v:isRemovedFromWorld() then Drive.stop(v, "stopped") end
        for i = 1, #c.made do
            local r = Store.get(c.made[i])
            if r ~= nil and r.ride ~= nil then Ride.alight(c.made[i], "the test is over") end
        end
        for i = 1, #c.made do
            local r = Store.get(c.made[i])
            if r ~= nil then
                if r.tv ~= nil and HN.Travel ~= nil then HN.Travel.stop(r) end
                if r.carId ~= nil then Wheels.claimed[r.carId] = nil end
                r.car, r.carId, r.carAt = nil, nil, nil
                HN.Stock.quiet[r.id] = nil
            end
        end
        if c.hh ~= nil then HN.Store.houses("hh")[c.hh] = nil HN.House.touch() end
        RT.dropPeople(c.made)
        if v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
        Cars.forget()
    end)
    local worst = "PASS"
    for _, k in ipairs({ "own", "run", "away" }) do
        local a = c.ans[k] or "NOT RUN"
        HN.log("CAROWN " .. string.upper(k) .. ": " .. a)
        if string.find(a, "^FAIL") then worst = "FAIL"
        elseif worst ~= "FAIL" and (string.find(a, "^NOT PROVEN") or string.find(a, "^NOT RUN")) then worst = "NOT PROVEN" end
    end
    RT.say(c.player, "CAR OWN TEST " .. worst .. ": own: " .. (c.ans.own or "NOT RUN") .. " | run: " .. (c.ans.run or "NOT RUN") .. " | away: " .. (c.ans.away or "NOT RUN"))
end

local function open(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil or not Body.isStandable(sq) or not sq:isOutside() or sq:isVehicleIntersecting() or sq:HasTree() then return false end
    local a, b = cell:getGridSquare(x + 1, y, z), cell:getGridSquare(x, y + 1, z)
    return a ~= nil and b ~= nil and not sq:isBlockedTo(a) and not sq:isHoppableTo(a) and not sq:isBlockedTo(b) and not sq:isHoppableTo(b)
end
local function room(x, y, z, r)
    for dx = -r, r do for dy = -r, r do if not open(x + dx, y + dy, z) then return false end end end
    return true
end

local function house(px, py)
    local cell = getCell()
    for r = 3, 45 do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local sq = cell:getGridSquare(px + dx, py + dy, 0)
                    if sq ~= nil and sq:getRoom() ~= nil and Body.isStandable(sq) then
                        local def, id = HN.Places.buildingOf(sq)
                        if def ~= nil then return px + dx, py + dy, id end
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
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.cars, rec.inv = nil, nil, nil, nil, nil, nil, nil
    HN.Carry.touch(rec)
    for k, v in pairs({ trust = 50, kindness = 55, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = v end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    HN.Stock.quiet[rec.id] = getTimestampMs() + Test.OWN_S * 1000
    rec.tvD = math.floor(HN.Places.now() / 1440)
    return rec, body
end

local function things(rec)
    local n = 0
    for _ in ipairs(rec.inv or {}) do n = n + 1 end
    return n
end
local function inBoot(v)
    local c = v ~= nil and not v:isRemovedFromWorld() and HN.Cars.bootOf(v) or nil
    return c ~= nil and c:getItems():size() or 0
end
local function holder(c)
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil and (r.carId ~= nil or r.car ~= nil) then return r end
    end
    return nil
end

local step

local function street(x, y)
    if RT.edgeDist(x, y) <= HN.Drive.EDGE + 3 then return false end
    local kind, _, _, _, road = HN.Solid.at(x, y, 0)
    return kind == nil and road == true
end

local function houseBy(px, py, r, notId)
    local cell = getCell()
    for dx = -r, r, 2 do
        for dy = -r, r, 2 do
            local sq = cell:getGridSquare(px + dx, py + dy, 0)
            if sq ~= nil and sq:getRoom() ~= nil and RT.edgeDist(px + dx, py + dy) >= RT.EDGE_BUILD + 2 then
                local def, id = HN.Places.buildingOf(sq)
                if def ~= nil and id ~= notId then return true end
            end
        end
    end
    return false
end

local NX, NY = { 3, -3, 0, 0 }, { 0, 0, 3, -3 }
local function streetOut(c, v)
    local vx, vy = math.floor(v:getX()), math.floor(v:getY())
    local sx, sy = nil, nil
    for r = 0, 12 do
        for dx = -r, r do
            for dy = -r, r do
                if sx == nil and math.max(math.abs(dx), math.abs(dy)) == r and street(vx + dx, vy + dy) then sx, sy = vx + dx, vy + dy end
            end
        end
        if sx ~= nil then break end
    end
    if sx == nil then return nil, "the car stands more than 12 tiles from any street" end
    local qx, qy, seen, head, n, looks = { sx }, { sy }, { [sx * 100000 + sy] = true }, 1, 1, 0
    local list = {}
    while head <= n and looks < Test.LOOKS do
        local x, y = qx[head], qy[head]
        head = head + 1
        local d2 = HN.dist2(x, y, c.hx, c.hy)
        if d2 >= Test.RUN_LEAST * Test.RUN_LEAST and RT.edgeDist(x, y) > Test.EDGE then list[#list + 1] = { x = x, y = y, d2 = d2 } end
        for i = 1, 4 do
            local nx, ny = x + NX[i], y + NY[i]
            local k = nx * 100000 + ny
            if not seen[k] then
                seen[k] = true
                looks = looks + 1
                if street(nx, ny) then
                    n = n + 1
                    qx[n], qy[n] = nx, ny
                end
            end
        end
    end
    if #list == 0 then return nil, "the street the car stands by leads to no tile " .. Test.RUN_LEAST .. " tiles or more from the house and more than " .. Test.EDGE .. " inside the loaded ground (" .. n .. " street tiles followed from " .. sx .. "," .. sy .. ")" end
    table.sort(list, function(a, b) return a.d2 > b.d2 end)
    local none = {}
    for i = 1, #list do
        local p, skip = list[i], false
        for j = 1, #none do
            if HN.dist2(p.x, p.y, none[j].x, none[j].y) <= 64 then skip = true end
        end
        if not skip then
            if houseBy(p.x, p.y, Test.HOUSE_R, c.hid) then return p.x, p.y, math.floor(math.sqrt(p.d2)), true, looks end
            none[#none + 1] = p
            if #none >= 40 then break end
        end
    end
    return list[1].x, list[1].y, math.floor(math.sqrt(list[1].d2)), false, looks
end

local function endRun(c)
    if c.moreOn then c.moreOn, HN.Wheels.more = nil, c.moreWas end
    HN.Cars.RUN_STAY = c.runStay
end

local function sweep(c, now)
    if c.sweptAt ~= nil and now - c.sweptAt < 10000 then return end
    c.sweptAt = now
    local list, gone = getCell():getZombieList(), {}
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if not Body.isNpcBody(z) then gone[#gone + 1] = z end
    end
    for i = 1, #gone do gone[i]:removeFromWorld() gone[i]:removeFromSquare() end
    if #gone > 0 then HN.log("CAROWN run: " .. #gone .. " of the dead taken away") end
end

local function startRun(c, now)
    local Cars, Wheels = HN.Cars, HN.Wheels
    local rec = holder(c)
    if rec == nil then c.ans.run = "NOT RUN: nobody has the car" return false end
    local v = c.v
    if v:isRemovedFromWorld() then c.ans.run = "NOT RUN: the car is gone" return false end
    local ex, ey, far, housed, looks = streetOut(c, v)
    if ex == nil then c.ans.run = "NOT RUN: " .. tostring(ey) return false end
    local nowMin = HN.Places.now()
    c.mine = {}
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then
            c.mine[r.id] = true
            r.inv = nil
            HN.Carry.touch(r)
            r.gNo = { stock = nowMin + 600 }
            r.tvD = math.floor(nowMin / 1440)
            HN.Stock.quiet[r.id] = nil
            HN.Goals.news(r.id)
        end
    end
    c.moreWas, c.moreOn = Wheels.more, true
    Wheels.more = function(who, o)
        local p = c.moreWas ~= nil and c.moreWas(who, o) or 0
        if not c.mine[who.id] or o.why == "danger" then return p end
        local tiles = o.tiles or 0
        if tiles < Test.RUN_AS then p = p + (Test.RUN_AS - tiles) * Wheels.FAR end
        if o.hop ~= false and tiles < Wheels.HOP then p = p + (1 - tiles / Wheels.HOP) * Wheels.HOP_COST end
        return p
    end
    local dead = HN.Roads ~= nil and HN.tryOnce("carowntest.dead", HN.Roads.dead, ex, ey) or 0
    local how = Wheels.forMission(rec, "supply", ex, ey, 0, { fx = rec.x, fy = rec.y, dead = dead, deadAt = dead, now = now })
    if not how.car then
        endRun(c)
        c.ans.run = "NOT RUN: a run to " .. ex .. "," .. ey .. " is not worth the car to them, even counted as " .. Test.RUN_AS .. " tiles of way (" .. HN.round(how.v) .. " points, the line is " .. Wheels.LINE
            .. "; the dead there count " .. HN.round((how.p.dead or 0) + (how.p.noise or 0)) .. " against, the tank " .. HN.round(how.p.fuel or 0) .. (how.walk and "; they would walk it for quiet" or "") .. ")"
        return false
    end
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then HN.News.note(r, "food", ex, ey) end
    end
    local stay = math.max(5, math.floor(Test.STAY_S * 1000 / HN.Goals.minuteMs() + 0.5))
    Cars.RUN_FROM, Cars.RUN_TO, Cars.RUN, Cars.RUN_STAY = 0, 24, { math.max(0, far - 30), far }, { stay, stay }
    c.run0, c.rx, c.ry, c.rid, c.runs0, c.boot0, c.far, c.housed = 0, ex, ey, rec.id, Cars.count.runs, Cars.count.boot, far, housed
    c.thereR, c.homeR = math.max(12, math.floor(far / 2)), math.max(25, math.min(40, math.floor(far / 2)))
    say(c, "run: pockets emptied; food told of at " .. ex .. "," .. ey .. ", " .. far .. " tiles from the house by the street (" .. looks .. " tiles looked at; " .. (housed and "a house by it" or "no other house within " .. Test.HOUSE_R .. " tiles of it")
        .. "); counted as " .. Test.RUN_AS .. " tiles of way the car is worth " .. HN.round(how.v) .. " points to them, the line is " .. Wheels.LINE .. "; they stay " .. stay .. " game minutes; the holder is " .. Store.fullName(rec))
    return true
end

local function calm(c)
    local nowMin = HN.Places.now()
    for i = 1, #c.made do
        local r = Store.get(c.made[i])
        if r ~= nil then
            if r.tv ~= nil and HN.Travel ~= nil then HN.Travel.stop(r) end
            r.tvD = math.floor(nowMin / 1440)
            r.gNo = r.gNo or {}
            r.gNo.run = nowMin + 600
            HN.Stock.quiet[r.id] = getTimestampMs() + (Test.SETTLE_S + Test.AWAY_S) * 1000
            local d = HN.Drive.driving(r.id)
            if d ~= nil then HN.Drive.stop(d.v, "stopped") end
        end
    end
end

local function startAway(c, now)
    local rec = holder(c)
    local body = rec ~= nil and RT.bodies[rec.id] or nil
    local v = rec ~= nil and rec.carId ~= nil and HN.Cars.find(rec.carId, now) or nil
    if body == nil or v == nil or rec.ride ~= nil then c.ans.away = "NOT RUN: nobody on their feet with the car near" return false end
    if rec.tv ~= nil and HN.Travel ~= nil then HN.Travel.stop(rec) end
    HN.Stock.quiet[rec.id] = getTimestampMs() + Test.AWAY_S * 1000
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local d = math.sqrt(HN.dist2(x, y, v:getX(), v:getY()))
    if d > HN.Cars.FLEE_REACH - 5 or d < 4 or body:getCurrentSquare():getRoom() ~= nil then
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), 0, 9, 13)
        if sq == nil then c.ans.away = "NOT RUN: no room to stand near the car" return false end
        body:setX(sq:getX() + 0.5) body:setY(sq:getY() + 0.5)
        body:setLastX(sq:getX() + 0.5) body:setLastY(sq:getY() + 0.5)
        if math.floor(body:getZ()) ~= 0 then body:setZ(0) end
        Store.setPos(rec, sq:getX(), sq:getY(), 0)
        x, y, z = sq:getX() + 0.5, sq:getY() + 0.5, 0
        d = math.sqrt(HN.dist2(x, y, v:getX(), v:getY()))
    end
    local ux, uy = (x - v:getX()) / d, (y - v:getY()) / d
    for i = 1, Test.DEAD do
        local sq = Body.findFreeSquare(math.floor(x + ux * 11 + (i - 4) * uy * 1.5), math.floor(y + uy * 11 - (i - 4) * ux * 1.5), z, 0, 3)
        if sq ~= nil then c.zeds[#c.zeds + 1] = createZombie(sq:getX() + 0.5, sq:getY() + 0.5, z, nil, 0, IsoDirections.S) end
    end
    c.aid, c.fled0, c.ad = rec.id, HN.Cars.count.fled, d
    say(c, "away: " .. #c.zeds .. " of the dead 11 tiles from " .. Store.fullName(rec) .. ", the car " .. HN.round(d) .. " tiles the other way")
    return #c.zeds > 0
end

step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carown" then return end
    local Cars, Drive = HN.Cars, HN.Drive
    local now = HN.now()
    local rec = holder(c)
    if c.v:isRemovedFromWorld() and rec ~= nil and rec.carId ~= nil then c.v = Cars.find(rec.carId, now) or c.v end
    local v = c.v
    if v:isRemovedFromWorld() and c.n ~= "run" then
        if c.n == "settle" then c.ans.away = "NOT RUN: the car is gone" else c.ans[c.n] = "FAIL: the car is gone" end
        return done(c)
    end
    local body = rec ~= nil and RT.bodies[rec.id] or nil
    if now - c.logAt >= 1000 then
        c.logAt = now
        local who = rec or Store.get(c.made[1])
        local st = who ~= nil and RT.walkState(who.id) or {}
        local d = who ~= nil and Drive.driving(who.id) or nil
        HN.log("CAROWN " .. c.n .. " " .. HN.round((now - c.at) / 1000) .. "s: " .. (who ~= nil and (Store.fullName(who) .. " at " .. tostring(who.x) .. "," .. tostring(who.y)) or "nobody")
            .. (who ~= nil and who.ride ~= nil and " in the car" or "") .. (d ~= nil and ", driving, " .. HN.round(d.left or 0) .. " to go" or "")
            .. ", goal " .. tostring(st.goal ~= nil and st.goal.name or "none") .. (who ~= nil and who.tv ~= nil and ", trip " .. tostring(who.tv.why) .. " " .. tostring(who.tv.st) or "")
            .. (st.fleeing and ", fleeing" or "") .. (rec ~= nil and ", has the car" or ", no car yet")
            .. (not v:isRemovedFromWorld() and "; car at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. ", " .. inBoot(v) .. " in the boot" or "; car not in the world")
            .. "; cars known " .. #((Store.get(c.made[1]) or {}).cars or {}) .. "/" .. #((Store.get(c.made[2]) or {}).cars or {}))
    end
    if c.n == "own" then
        if rec ~= nil and not c.claimed then
            c.claimed = HN.round((now - c.at) / 1000)
            say(c, "own: " .. Store.fullName(rec) .. " took the car as theirs after " .. c.claimed .. " s")
        end
        local at = rec ~= nil and rec.ride == nil and body ~= nil and Drive.driving(rec.id) == nil and math.sqrt(HN.dist2(v:getX(), v:getY(), c.hx, c.hy)) or nil
        if c.claimed and at ~= nil and at <= Test.HOME and math.abs(v:getCurrentSpeedKmHour()) < 1 then
            local sq = getCell():getGridSquare(math.floor(v:getX()), math.floor(v:getY()), 0)
            local outside = sq ~= nil and sq:isOutside()
            local _, _, _, _, road = HN.Solid.at(math.floor(v:getX()), math.floor(v:getY()), 0)
            local t = HN.round((now - c.at) / 1000)
            if outside then c.ans.own = "PASS: noticed, taken after " .. c.claimed .. " s, parked " .. HN.round(at) .. " tiles from the house spot after " .. t .. " s, " .. (road and "on the street" or "on open ground") .. ", driver out"
            else c.ans.own = "FAIL: the car stands indoors, " .. HN.round(at) .. " tiles from the house spot" end
        elseif now - c.at > Test.OWN_S * 1000 then
            c.ans.own = "FAIL: not parked at home in " .. Test.OWN_S .. " s (" .. (c.claimed and "taken after " .. c.claimed .. " s; the car is " .. HN.round(math.sqrt(HN.dist2(v:getX(), v:getY(), c.hx, c.hy))) .. " tiles from the house spot" or "nobody took the car; cars they know of: "
                .. #((Store.get(c.made[1]) or {}).cars or {}) .. " and " .. #((Store.get(c.made[2]) or {}).cars or {})) .. ")"
            if rec == nil then
                local a = Store.get(c.made[1])
                if a ~= nil then Cars.claim(a, v, "the test") end
            end
        end
        if c.ans.own ~= nil then
            c.n, c.at = "run", now
            if not startRun(c, now) then
                calm(c)
                c.n = "settle"
            end
        end
    elseif c.n == "run" then
        HN.tryOnce("carowntest.sweep", sweep, c, now)
        local r = Store.get(c.rid)
        local b = r ~= nil and RT.bodies[r.id] or nil
        if r == nil then c.ans.run = "FAIL: the holder is gone"
        else
            if not c.setOut and Cars.count.runs > c.runs0 then
                c.setOut = HN.round((now - c.at) / 1000)
                for i = 1, #c.made do
                    local o = Store.get(c.made[i])
                    if o ~= nil and o.tv ~= nil and o.tv.car then c.rid, r = o.id, o end
                end
                b = RT.bodies[r.id]
                say(c, "run: " .. Store.fullName(r) .. " set out for supplies with the car after " .. c.setOut .. " s")
            end
            if c.setOut and not c.drove and r.ride ~= nil then c.drove = true say(c, "run: at the wheel after " .. HN.round((now - c.at) / 1000) .. " s") end
            if c.drove and not c.there and r.ride == nil and b ~= nil and HN.dist2(b:getX(), b:getY(), c.rx, c.ry) <= c.thereR * c.thereR then
                c.there = HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.rx, c.ry)))
                say(c, "run: on their feet " .. c.there .. " tiles from the place after " .. HN.round((now - c.at) / 1000) .. " s; car " .. HN.round(math.sqrt(HN.dist2(v:getX(), v:getY(), c.rx, c.ry))) .. " tiles from it")
            end
            if c.there and not c.back and r.tv ~= nil and r.tv.why == "home" and r.ride ~= nil then c.back = true say(c, "run: driving home after " .. HN.round((now - c.at) / 1000) .. " s, " .. things(r) .. " thing(s) on them, " .. inBoot(v) .. " in the boot") end
            local home = c.back and r.ride == nil and b ~= nil and HN.dist2(b:getX(), b:getY(), c.hx, c.hy) <= c.homeR * c.homeR
            if home then
                local boot, got = Cars.count.boot - c.boot0, things(r) - c.run0
                local t = HN.round((now - c.at) / 1000)
                if boot > 0 then c.ans.run = "PASS: home by car after " .. t .. " s with " .. got .. " thing(s) on them and " .. boot .. " put in the boot on the way (" .. inBoot(v) .. " in it now)"
                elseif got > 0 then c.ans.run = "NOT PROVEN: home by car after " .. t .. " s with " .. got .. " thing(s) on them, but the boot was not used"
                elseif c.housed then c.ans.run = "FAIL: home by car after " .. t .. " s with nothing"
                else c.ans.run = "NOT PROVEN: home by car after " .. t .. " s with nothing (no other house within " .. Test.HOUSE_R .. " tiles of the place to go through)" end
            elseif now - c.at > Test.RUN_S * 1000 then
                c.ans.run = "FAIL: not home in " .. Test.RUN_S .. " s (" .. (c.setOut and "set out after " .. c.setOut .. " s" or "never set out") .. (c.drove and ", drove" or ", never at the wheel") .. (c.there and ", got there" or ", not seen there")
                    .. (c.back and ", was driving home" or "") .. "; at " .. tostring(r.x) .. "," .. tostring(r.y) .. ", trip " .. tostring(r.tv ~= nil and (r.tv.why .. " " .. r.tv.st) or "none") .. ", " .. things(r) .. " thing(s) on them)"
            end
        end
        if c.ans.run ~= nil then
            endRun(c)
            calm(c)
            c.n, c.at = "settle", now
        end
    elseif c.n == "settle" then
        local out = rec == nil or (rec.ride == nil and Drive.driving(rec.id) == nil and math.abs(v:getCurrentSpeedKmHour()) < 1)
        if out or now - c.at > Test.SETTLE_S * 1000 then
            c.n, c.at = "away", now
            if not startAway(c, now) then return done(c) end
        end
    elseif c.n == "away" then
        local r = Store.get(c.aid)
        local st = r ~= nil and RT.walkState(r.id) or nil
        if st ~= nil and (st.stand or st.finishing) then
            c.stoodAt = now
            if not c.stood then
                c.stood = HN.round((now - c.at) / 1000)
                say(c, "away: " .. Store.fullName(r) .. " stands their ground after " .. c.stood .. " s (" .. Cars.deadNear(st, now, r.x, r.y, 40) .. " of the dead known within 40 tiles)")
            end
        end
        if r == nil then c.ans.away = "FAIL: they died"
        elseif Cars.count.fled > c.fled0 and r.ride ~= nil then
            c.ans.away = "PASS: at the wheel and away " .. HN.round((now - c.at) / 1000) .. " s after the dead appeared (the car was " .. HN.round(c.ad) .. " tiles off)"
        elseif now - c.at > Test.AWAY_S * 1000 then
            local how = (st.fleeing and "fleeing on foot" or "not fleeing") .. (st.carFlee ~= nil and ", making for the car" or ", not making for the car") .. ", " .. HN.round(math.sqrt(HN.dist2(r.x, r.y, v:getX(), v:getY()))) .. " tiles from it"
            if c.stoodAt ~= nil and now - c.stoodAt <= 10000 then c.ans.away = "NOT PROVEN: they stood their ground and fought instead of leaving (from " .. c.stood .. " s on); not away by car in " .. Test.AWAY_S .. " s (" .. how .. ")"
            else c.ans.away = "FAIL: not away by car in " .. Test.AWAY_S .. " s (" .. how .. (c.stood and "; they stood their ground for a while, from " .. c.stood .. " s" or "") .. ")" end
        end
        if c.ans.away ~= nil then return done(c) end
    end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car of their own: a test is already running") end
    local Cars, Wheels = HN.Cars, HN.Wheels
    if Cars == nil or HN.Travel == nil or HN.News == nil then return RT.say(player, "CAR OWN TEST NOT RUN: the car modules are not loaded") end
    if not Wheels.ON or not Cars.ON then return RT.say(player, "CAR OWN TEST NOT RUN: driving is switched off (Wheels.ON, Cars.ON)") end
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    if HN.Paper.isNight(HN.hourOfDay()) then return RT.say(player, "CAR OWN TEST NOT RUN: it is night (nobody goes looking for a car in the dark): run it by day") end
    local hx, hy, hid = house(px, py)
    if hx == nil then return RT.say(player, "CAR OWN TEST NOT RUN: no house within 45 tiles of you") end
    local cx, cy = nil, nil
    for r = Test.CAR[1], Test.CAR[2] do
        for k = 0, 15 do
            local a = k * math.pi / 8
            local x, y = math.floor(hx + math.cos(a) * r), math.floor(hy + math.sin(a) * r)
            if cx == nil and room(x, y, 0, 2) then cx, cy = x, y end
        end
    end
    if cx == nil then return RT.say(player, "CAR OWN TEST NOT RUN: no open ground for a car " .. Test.CAR[1] .. " to " .. Test.CAR[2] .. " tiles from the house at " .. hx .. "," .. hy) end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections.S, nil, getCell():getGridSquare(cx, cy, 0))
    if v == nil then return RT.say(player, "CAR OWN TEST NOT RUN: the game would not make a car") end
    HN.tryOnce("carowntest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity() / 2) end
        v:setHotwired(true)
    end)
    local c = { kind0 = "carown", player = player, v = v, made = {}, zeds = {}, lines = {}, ans = {}, logAt = 0, n = "own", hx = hx, hy = hy,
        walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, runFrom = Cars.RUN_FROM, runTo = Cars.RUN_TO, run = Cars.RUN,
        runStay = Cars.RUN_STAY, hid = hid }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    RT.say(player, "Car of their own: hands off, some minutes. Two people of the house at " .. hx .. "," .. hy .. " find the car at " .. cx .. "," .. cy)
    HN.log("CAROWN: house spot " .. hx .. "," .. hy .. " (" .. tostring(hid) .. "), car at " .. cx .. "," .. cy .. ", you at " .. px .. "," .. py)
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then c.ans.own = "NOT RUN: the car went away" return done(c) end
        Cars.forget()
        local nowMin = HN.Places.now()
        local a = Body.findFreeSquare(cx, cy, 0, 6, 9)
        local ra = a ~= nil and person(c, a) or nil
        local b = Body.findFreeSquare(cx, cy, 0, 6, 9)
        local rb = b ~= nil and person(c, b) or nil
        if ra == nil or rb == nil then c.ans.own = "NOT RUN: no room for the two near the car" return done(c) end
        ra.home = { b = hid, x = hx, y = hy, z = 0, q = 30, at = nowMin }
        rb.home = { b = hid, x = hx, y = hy, z = 0, q = 30, at = nowMin }
        c.hh = HN.House.found(ra.home, ra)
        rb.hh, rb.hhAt, rb.hhWhy = c.hh, nowMin, "love"
        HN.House.touch()
        local yes, sum = Cars.wants(ra, RT.walkState(ra.id), nowMin)
        say(c, "own: two people of one house, 6 to 9 tiles from the car; do they want one: " .. tostring(yes) .. " (" .. HN.round(sum) .. " points, the line is " .. Cars.LINE .. ")")
        HN.Goals.news(ra.id)
        HN.Goals.news(rb.id)
        c.at = HN.now()
        step()
    end)
end

return Test
