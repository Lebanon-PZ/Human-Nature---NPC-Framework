require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Ride, Drive, Party, Grudge = HN.RT, HN.Store, HN.Ride, HN.Drive, HN.Party, HN.Grudge

local Test = {}
HN.ChauffeurTest = Test
Test.FAR = { 112, 96, 144 }
Test.WHEEL_S = 50
Test.GO_S = 12
Test.END = 25
Test.SWAP_S = 6
Test.OUT_S = 12

local function done(c, text)
    RT.talkTesting = nil
    if c.trace ~= nil then
        HN.tryOnce("chauffeurtest.trace", function()
            local w = getModStorage():appender("HumanNature_trace.txt")
            w:write("# driver " .. tostring(c.ex) .. " " .. tostring(c.ey) .. "\r\n" .. table.concat(c.trace, "\r\n") .. "\r\n")
            w:close()
        end)
    end
    HN.tryOnce("chauffeurtest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        local v, Ch = c.v, HN.Chauffeur
        if v ~= nil then Drive.stop(v, "stopped") end
        Ch.unmark(c.player, "Test place")
        Ch.reset()
        if v ~= nil and c.player:getVehicle() == v then
            v:exit(c.player)
            v:setCharacterPosition(c.player, 1, "outside")
        end
        if c.home ~= nil then c.player:teleportTo(c.home[1], c.home[2], c.home[3]) end
        for i = 1, #c.made do
            if Store.get(c.made[i]) ~= nil and Store.get(c.made[i]).ride ~= nil then Ride.alight(c.made[i], "the test is over") end
        end
        RT.dropPeople(c.made)
        Party.touch()
        if v ~= nil and not v:isRemovedFromWorld() then v:permanentlyRemove() end
    end)
    RT.say(c.player, text .. (#c.words > 0 and " (" .. table.concat(c.words, "; ") .. ")" or ""))
end
local function fail(c, text) return done(c, "DRIVER TEST FAIL: " .. text) end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "driver" then return end
    local now, v, p, Ch = HN.now(), c.v, c.player, HN.Chauffeur
    if v:isRemovedFromWorld() then return fail(c, "the car went away") end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil then return fail(c, "the driver is gone") end
    if c.n == "wheel" then
        if rec.ride == nil or rec.ride.seat ~= 0 then
            if now - c.at > Test.WHEEL_S * 1000 then
                return fail(c, "not at the wheel within " .. Test.WHEEL_S .. " s (" .. (rec.ride ~= nil and "in seat " .. tostring(rec.ride.seat) or body == nil and "no body" or (HN.round(math.sqrt(HN.dist2(body:getX(), body:getY(), v:getX(), v:getY())) * 10) / 10 .. " tiles from the car")) .. ")")
            end
            return RT.after(0.25, step)
        end
        if c.wheelAt == nil then c.wheelAt = now end
        if now - c.wheelAt < 3000 then return RT.after(0.25, step) end
        if Drive.driving(c.id) ~= nil then return fail(c, "they drove off without being asked") end
        if body ~= nil and body:getDoRender() ~= false then return fail(c, "the one at the wheel is still drawn") end
        c.words[#c.words + 1] = "at the wheel after " .. HN.round((c.wheelAt - c.at) / 1000) .. " s"
        local ok, why = Ch.mark(p, "Test place", c.ex, c.ey)
        if not ok then return fail(c, "the place could not be marked (" .. tostring(why) .. ")") end
        local l = Ch.places(p)
        if l[1] == nil or l[1].name ~= "Test place" or l[1].kind ~= "mark" then return fail(c, "your marked place is not offered first (" .. tostring(l[1] ~= nil and l[1].name) .. ")") end
        local towns, lastD = 0, nil
        for i = 2, #l do
            if l[i].kind == "town" then
                towns = towns + 1
                if lastD ~= nil and l[i].d < lastD then return fail(c, "the towns are not offered nearest first") end
                lastD = l[i].d
            end
        end
        if towns < 1 then return fail(c, "no town is offered, not even the one you stand in") end
        c.words[#c.words + 1] = "your place first, then " .. towns .. " towns"
        local Talk = HN.Talk
        local why2 = Talk.begin(c.id, p)
        if why2 ~= nil then return fail(c, "they would not talk to you in the car (" .. tostring(why2) .. ")") end
        if not Talk.bring(c.id, "ride.where") then Talk.finish(c.id, "closed") return fail(c, "\"Take me somewhere\" could not be said") end
        local view, at = Talk.view(c.id), nil
        for k, pk in ipairs(view ~= nil and view.picks or {}) do if pk.args ~= nil and pk.args[1] == "Test place" then at = at or k end end
        if at ~= 1 then Talk.finish(c.id, "closed") return fail(c, "in the talk your marked place is pick " .. tostring(at) .. " of " .. tostring(view ~= nil and view.picks ~= nil and #view.picks) .. ", not the first") end
        Talk.choose(c.id, at)
        local said = Talk.view(c.id)
        c.words[#c.words + 1] = "asked in the talk (" .. tostring(#view.picks) .. " things to say; they answered " .. tostring(said ~= nil and said.line) .. ")"
        Talk.finish(c.id, "closed")
        if Ch.jobs[c.id] == nil and Drive.driving(c.id) == nil then return fail(c, "picking the place in the talk did not make them set out (" .. tostring(Ch.said[c.id] ~= nil and Ch.said[c.id].why) .. ")") end
        c.n, c.at = "go", now
    elseif c.n == "go" then
        local d = Drive.driving(c.id)
        if d == nil and c.setOut == nil then
            if Ch.last ~= nil and Ch.last.what == "noway" then return fail(c, "no way: " .. tostring(Ch.last.more)) end
            if now - c.at > Test.GO_S * 1000 then return fail(c, "they had not set out " .. Test.GO_S .. " s after being asked") end
            return RT.after(0.25, step)
        end
        if c.setOut == nil then
            c.setOut = now
            local k = Drive.count
            c.k0 = { k.looks or 0, k.lookMs or 0, k.backs or 0, k.tickMs or 0, k.ticks or 0 }
            k.lookWorst, k.tickWorst = 0, 0
            HN.tryOnce("chauffeurtest.tank0", function() c.tank0 = v:getPartById("GasTank"):getContainerContentAmount() end)
            c.words[#c.words + 1] = "set out after " .. HN.round((now - c.at) / 100) / 10 .. " s"
        end
        if d ~= nil then
            c.top = math.max(c.top or 0, math.abs(v:getCurrentSpeedKmHour()))
            c.trace = c.trace or {}
            c.trace[#c.trace + 1] = string.format("%.2f %.2f %.3f %.1f %s %.1f", v:getX(), v:getY(), d.h or 0, v:getCurrentSpeedKmHour(), tostring(d.shift or 0), d.far or 0)
            if now - c.setOut > (90 + c.len * 0.6) * 1000 then return fail(c, "still driving after " .. HN.round((now - c.setOut) / 1000) .. " s, " .. HN.round(math.sqrt(HN.dist2(v:getX(), v:getY(), c.ex, c.ey))) .. " tiles from the place") end
            return RT.after(0.25, step)
        end
        local last = Drive.last
        local off = math.sqrt(HN.dist2(v:getX(), v:getY(), c.ex, c.ey))
        if last ~= nil and last.id == c.id and last.why ~= "there" and Ch.cant[c.id] ~= nil then
            if rec.ride == nil or rec.ride.seat ~= 0 then return fail(c, "they could not get through (" .. tostring(last.why) .. ") and left the wheel") end
            if HN.ChauffeurUI ~= nil and HN.ChauffeurUI.car ~= v then return fail(c, "they could not get through (" .. tostring(last.why) .. ") and no mark shows over the car") end
            c.cantWhy, c.cantOff = last.why, off
            local ok, why = Ch.swap(p)
            if not ok then return fail(c, "they could not get through and would not give you the wheel (" .. tostring(why) .. ")") end
            c.n, c.at = "takeover", now
            return RT.after(0.25, step)
        end
        if last == nil or last.id ~= c.id or last.why ~= "there" then return fail(c, "the drive ended on the way (" .. tostring(last ~= nil and last.why) .. "), " .. HN.round(off) .. " tiles from the place") end
        if off > Test.END then return fail(c, "they stopped " .. HN.round(off) .. " tiles from the place") end
        if c.thereAt == nil then c.thereAt = now end
        if now - c.thereAt < 4000 then return RT.after(0.25, step) end
        if rec.ride == nil then return fail(c, "the driver got out when you were there") end
        if rec.ride.seat ~= 0 then return fail(c, "the driver left the wheel when you were there (seat " .. tostring(rec.ride.seat) .. ")") end
        HN.tryOnce("chauffeurtest.tank", function() local t = v:getPartById("GasTank") c.words[#c.words + 1] = "the tank went from " .. HN.round(c.tank0 * 100) / 100 .. " to " .. HN.round(t:getContainerContentAmount() * 100) / 100 .. " of " .. tostring(t:getContainerCapacity()) end)
        c.words[#c.words + 1] = "there in " .. HN.round((c.thereAt - c.setOut) / 1000) .. " s, " .. HN.round(off) .. " tiles from the place, " .. HN.round(c.top or 0) .. " km/h at most" .. HN.DriveTest.cost(c)
        Ch.over({ id = c.id, v = v, forYou = true }, "blocked")
        if Ch.cant[c.id] == nil then return fail(c, "told they could not get through, nobody waits for you") end
        if HN.ChauffeurUI ~= nil and HN.ChauffeurUI.car ~= v then return fail(c, "they could not get through and no mark shows over the car") end
        local ok, why = Ch.swap(p)
        if not ok then return fail(c, "they would not give you the wheel (" .. tostring(why) .. ")") end
        c.n, c.at = "swap1", now
    elseif c.n == "takeover" then
        if v:getSeat(p) ~= 0 or Ch.cant[c.id] ~= nil or (HN.ChauffeurUI ~= nil and HN.ChauffeurUI.car ~= nil) then
            if now - c.at > Test.SWAP_S * 1000 then return fail(c, "after they could not get through: you are in seat " .. tostring(v:getSeat(p)) .. ", still waiting " .. tostring(Ch.cant[c.id] ~= nil) .. ", the mark still up " .. tostring(HN.ChauffeurUI ~= nil and HN.ChauffeurUI.car ~= nil)) end
            return RT.after(0.25, step)
        end
        return done(c, "DRIVER TEST NOT PROVEN: they could not get through (" .. tostring(c.cantWhy) .. ") " .. HN.round(c.cantOff) .. " tiles from the place, at " .. HN.round(v:getX()) .. "," .. HN.round(v:getY()) .. ": they stopped, said so, the mark showed, and you have the wheel")
    elseif c.n == "swap1" then
        if v:getSeat(p) ~= 0 or rec.ride == nil or rec.ride.seat == 0 then
            if now - c.at > Test.SWAP_S * 1000 then return fail(c, "after \"I'll drive\": you are in seat " .. tostring(v:getSeat(p)) .. ", they in seat " .. tostring(rec.ride ~= nil and rec.ride.seat)) end
            return RT.after(0.25, step)
        end
        if rec.ride.seat == v:getSeat(p) then return fail(c, "you and they are in one seat") end
        if Ch.cant[c.id] ~= nil or (HN.ChauffeurUI ~= nil and HN.ChauffeurUI.car ~= nil) then return fail(c, "you have the wheel and the mark is still up") end
        if c.s1 == nil then c.s1 = now end
        if now - c.s1 < 2500 then return RT.after(0.25, step) end
        if rec.ride == nil or rec.ride.seat == 0 then return fail(c, "they did not keep their seat after giving you the wheel") end
        local ok, why = Ch.swap(p)
        if not ok then return fail(c, "they would not take the wheel back (" .. tostring(why) .. ")") end
        c.n, c.at = "swap2", now
    elseif c.n == "swap2" then
        if v:getSeat(p) == 0 or rec.ride == nil or rec.ride.seat ~= 0 then
            if now - c.at > Test.SWAP_S * 1000 then return fail(c, "after \"You drive\": you are in seat " .. tostring(v:getSeat(p)) .. ", they in seat " .. tostring(rec.ride ~= nil and rec.ride.seat)) end
            return RT.after(0.25, step)
        end
        c.words[#c.words + 1] = "the mark showed and went; the wheel changed hands both ways"
        v:exit(p)
        v:setCharacterPosition(p, v:getSeat(p) >= 0 and v:getSeat(p) or 1, "outside")
        c.n, c.at = "out", now
    elseif c.n == "out" then
        if rec.ride ~= nil then
            if now - c.at > Test.OUT_S * 1000 then return fail(c, "they did not get out within " .. Test.OUT_S .. " s of your getting out") end
            return RT.after(0.25, step)
        end
        return done(c, "DRIVER TEST PASS: one of yours took the wheel, drove you where you said, and gave the wheel up and took it back")
    end
    RT.after(0.25, step)
end

Test.CALL_S, Test.OFF_S, Test.ROAD_S = 25, 8, 90
local function outStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "driver" then return end
    local now, v, p, Ch = HN.now(), c.v, c.player, HN.Chauffeur
    local function bad(t) Ch.home = c.homeFn return done(c, "GET OUT TEST FAIL: " .. t) end
    if v:isRemovedFromWorld() then return bad("the car went away") end
    local rec = Store.get(c.id)
    if rec == nil then return bad("the driver is gone") end
    local d = Drive.driving(c.id)
    local secs = (now - c.at) / 1000
    if c.n == "say" then
        HN.Wheel.say(p, "carout", 10)
        if Ch.wanted[p] == nil then return bad("said on the wheel, and nothing came of it") end
        c.n, c.at = "come", now
    elseif c.n == "come" then
        if rec.ride == nil or rec.ride.seat ~= 0 then
            if secs > Test.CALL_S then return bad("called to the car, they were not at its wheel within " .. Test.CALL_S .. " s (" .. (rec.ride ~= nil and "in seat " .. rec.ride.seat or "not in it") .. ")") end
            return RT.after(0.25, outStep)
        end
        if c.inAt == nil then c.inAt = now c.words[#c.words + 1] = "at the wheel " .. HN.round(secs) .. " s after the call, before you" end
        if now - c.inAt < 3000 then return RT.after(0.25, outStep) end
        if d ~= nil then return bad("they drove off without you") end
        if not v:enter(1, p) then return bad("you could not be put in the car") end
        v:setCharacterPosition(p, 1, "inside")
        c.n, c.at, c.x0, c.y0 = "off", now, v:getX(), v:getY()
    elseif c.n == "off" then
        if d == nil and c.d == nil then
            if secs > Test.OFF_S then return bad("you are in, and " .. Test.OFF_S .. " s later they had not set out") end
            return RT.after(0.25, outStep)
        end
        if c.d == nil then
            c.d = d
            c.words[#c.words + 1] = "off " .. HN.round(secs * 10) / 10 .. " s after you got in"
        end
        c.top = math.max(c.top or 0, math.abs(v:getCurrentSpeedKmHour()))
        if d ~= nil and secs < Test.ROAD_S then return RT.after(0.25, outStep) end
        local gone = math.sqrt(HN.dist2(v:getX(), v:getY(), c.x0, c.y0))
        if gone < 70 then return bad("they stopped only " .. HN.round(gone) .. " tiles from where it began (" .. tostring(Drive.last ~= nil and Drive.last.why) .. ")") end
        c.words[#c.words + 1] = HN.round(gone) .. " tiles away in " .. HN.round(secs) .. " s, " .. HN.round(c.top) .. " km/h at most"
        if d ~= nil then Drive.stop(v, "stopped") end
        c.homeFn = Ch.home
        local spot = { name = "Test base", x = c.x0, y = c.y0, kind = "base" }
        Ch.home = function() return spot end
        HN.Wheel.say(p, "carhome", 0)
        if Ch.jobs[c.id] == nil and Drive.driving(c.id) == nil then return bad("\"Back to base\" did not make them set out (" .. tostring(Ch.said[c.id] ~= nil and Ch.said[c.id].why) .. ")") end
        c.n, c.at, c.d = "home", now, nil
    elseif c.n == "home" then
        if d ~= nil then c.d = d end
        if (d ~= nil or c.d == nil) and secs < Test.ROAD_S then return RT.after(0.25, outStep) end
        Ch.home = c.homeFn
        local off = math.sqrt(HN.dist2(v:getX(), v:getY(), c.x0, c.y0))
        if off > 40 then return bad("back to base: they stopped " .. HN.round(off) .. " tiles from it (" .. tostring(Drive.last ~= nil and Drive.last.why) .. ")") end
        c.words[#c.words + 1] = "back to base in " .. HN.round(secs) .. " s, " .. HN.round(off) .. " tiles from its door"
        return done(c, "GET OUT TEST PASS: called to the car, away with no place named, and home again")
    end
    RT.after(0.25, outStep)
end
function Test.out(player)
    Test.OUT = true
    Test.run(player)
    Test.OUT = nil
end

function Test.run(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Driver test: a test is already running") end
    if player:getVehicle() ~= nil then return RT.say(player, "Driver test NOT RUN: get out of the car first") end
    local Roads, Ch = HN.Roads, HN.Chauffeur
    if Ch == nil or not Ch.ON then return RT.say(player, "DRIVER TEST NOT RUN: being driven is switched off (Chauffeur.ON)") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sx, sy = Roads.nearRoad(px, py, 2)
    if sx == nil then return RT.say(player, "Driver test NOT RUN: no road near you") end
    local job = nil
    if Test.DEST ~= nil then
        local cx, cy = HN.Lane.nearest(nil, sx, sy, z, 14, nil)
        if cx == nil then cx, cy = HN.Lane.nearest(nil, px, py, z, 14, nil) end
        if cx == nil then return RT.say(player, "Driver test NOT RUN: no street near you") end
        local d = math.sqrt(HN.dist2(cx, cy, Test.DEST.x, Test.DEST.y))
        job = { path = { math.floor(cx), math.floor(cy), Test.DEST.x, Test.DEST.y }, len = d * 1.6 }
        Test.DEST = nil
    end
    for _, far in ipairs(job == nil and Test.FAR or {}) do
        for k = 0, 7 do
            local a = k * math.pi / 4
            local ex, ey = Roads.nearRoad(sx + math.cos(a) * far, sy + math.sin(a) * far, 1)
            if ex ~= nil and job == nil then
                local j = Roads.route(sx, sy, ex, ey)
                if j ~= nil and j.path ~= nil and not j.straight and (j.road or 0) >= 0.85 and j.len >= 70 and j.len <= 220 then job = j end
            end
        end
    end
    if job == nil then return RT.say(player, "Driver test NOT RUN: no road from here that leads a hundred tiles on") end
    local x1, y1 = job.path[1], job.path[2]
    local dx, dy = job.path[3] - x1, job.path[4] - y1
    local w = math.abs(dx) >= math.abs(dy) and (dx >= 0 and "E" or "W") or (dy >= 0 and "S" or "N")
    local sq = getCell():getGridSquare(x1, y1, z)
    if sq == nil or sq:isVehicleIntersecting() then return RT.say(player, "Driver test NOT RUN: no room for a car on the road at " .. x1 .. "," .. y1) end
    local v = addVehicleDebug("Base.CarNormal", IsoDirections[w], nil, sq)
    if v == nil then return RT.say(player, "Driver test NOT RUN: the game would not make a car") end
    HN.tryOnce("chauffeurtest.fit", function()
        v:repair()
        local tank = v:getPartById("GasTank")
        if tank ~= nil then tank:setContainerContentAmount(tank:getContainerCapacity()) end
        for s = 0, v:getMaxPassengers() - 1 do
            local part = v:getPassengerDoor(s)
            local d = part ~= nil and part:getDoor() or nil
            if d ~= nil then d:setLocked(false) end
        end
    end)
    v:setHotwired(true)
    local n = #job.path
    local c = { kind0 = "driver", player = player, v = v, made = {}, words = {}, n = "wheel", at = HN.now(), len = job.len, ex = job.path[n - 1], ey = job.path[n],
        home = { player:getX(), player:getY(), z }, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    local spot = nil
    for r = 3, 8 do
        for ox = -r, r do
            for oy = -r, r do
                local q = getCell():getGridSquare(x1 + ox, y1 + oy, z)
                if spot == nil and math.max(math.abs(ox), math.abs(oy)) == r and q ~= nil and HN.Body.isStandable(q) and q:isOutside() and not q:isVehicleIntersecting() then spot = q end
            end
        end
    end
    if spot == nil then return done(c, "DRIVER TEST NOT RUN: no room for somebody beside the car") end
    local rec, body = RT.newPerson(spot)
    if body == nil then return done(c, "DRIVER TEST NOT RUN: nobody could be made") end
    c.made[1], c.id = rec.id, rec.id
    for k, val in pairs({ trust = 50, kindness = 55, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 50, ambition = 50 }) do rec.pe[k] = val end
    rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo = nil, nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    Party.join(rec, Grudge.key(player), "love")
    if Test.OUT then
        for r = 2, 5 do
            for ox = -r, r do for oy = -r, r do
                local q = getCell():getGridSquare(x1 + ox, y1 + oy, z)
                if c.n ~= "say" and math.max(math.abs(ox), math.abs(oy)) == r and q ~= nil and q ~= spot and HN.Body.isStandable(q) and not q:isVehicleIntersecting() then
                    player:teleportTo(x1 + ox, y1 + oy, z)
                    c.n = "say"
                end
            end end
        end
        RT.say(player, "Get out test: hands off, about two minutes")
        return RT.after(3, outStep)
    end
    if not v:enter(1, player) then return done(c, "DRIVER TEST NOT RUN: you could not be put in the car") end
    v:setCharacterPosition(player, 1, "inside")
    HN.log("DRIVER: the car at " .. x1 .. "," .. y1 .. " facing " .. w .. ", the place at " .. c.ex .. "," .. c.ey .. " (" .. HN.round(job.len) .. " tiles by road)")
    RT.say(player, "Driver test: hands off, about two minutes")
    RT.after(0.5, step)
end

return Test
