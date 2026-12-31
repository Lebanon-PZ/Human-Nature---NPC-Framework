require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Carry, Skills = HN.RT, HN.Store, HN.Body, HN.Carry, HN.Skills

local Test = {}
HN.CarArmourTest = Test
Test.CAR = "Base.92amgeneralM998"
Test.ROOM = 5
Test.MOST_S = 240
Test.PIECE = "Base.92amgeneralM998RearArmor"
Test.GIVE = { { "Base.Screwdriver", 1 }, { "Base.Wrench", 1 }, { "Base.SheetMetal", 4 }, { "Base.Screws", 3 }, { "Base.BlowTorch", 1 }, { "Base.WeldingMask", 1 } }

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("cararmourtest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        if c.id ~= nil and HN.CarJobs ~= nil then HN.CarJobs.stop(c.id, "the test is over") end
        local rec = c.id ~= nil and Store.get(c.id) or nil
        if rec ~= nil and rec.carId ~= nil then HN.Wheels.claimed[rec.carId] = nil end
        RT.dropPeople(c.made)
        if c.v ~= nil and not c.v:isRemovedFromWorld() then c.v:permanentlyRemove() end
    end)
    RT.say(c.player, text .. (#c.words > 0 and " (" .. table.concat(c.words, "; ") .. ")" or ""))
end

local function open(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and sq:isOutside() and not sq:isVehicleIntersecting() and not sq:HasTree()
end
local function place(px, py, z)
    for r = 7, 22 do
        for ox = -r, r do
            for oy = -r, r do
                if math.max(math.abs(ox), math.abs(oy)) == r then
                    local ok = true
                    for dx = -Test.ROOM, Test.ROOM do
                        for dy = -Test.ROOM, Test.ROOM do
                            if ok and not open(px + ox + dx, py + oy + dy, z) then ok = false end
                        end
                    end
                    if ok then return px + ox, py + oy end
                end
            end
        end
    end
    return nil
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "cararmour" then return end
    local now, v, CA = HN.now(), c.v, HN.CarArmour
    if v:isRemovedFromWorld() then return done(c, "ARMOUR TEST FAIL: the car went away") end
    local rec, body, st = Store.get(c.id), RT.bodies[c.id], RT.walkState(c.id)
    if rec == nil or body == nil then return done(c, "ARMOUR TEST FAIL: the owner is gone") end
    if CA.count.made > c.made0 and c.madeAt == nil then
        c.madeAt = now
        c.words[#c.words + 1] = "made a piece after " .. HN.round((now - c.t0) / 1000) .. " s (" .. tostring(CA.last ~= nil and CA.last.more) .. ")"
    end
    if CA.count.fitted > c.fitted0 then
        local left = #CA.places(v, now + CA.KEEP_MS + 1)
        if left >= c.places0 then return done(c, "ARMOUR TEST FAIL: they say it is fitted, and the car has as many empty armour places as before (" .. left .. ")") end
        local sheets = Carry.count(rec, "Base.SheetMetal")
        if c.fitOnly and c.madeAt ~= nil then return done(c, "ARMOUR TEST FAIL: they carried a finished piece and made another") end
        if c.madeAt ~= nil and sheets ~= 0 then return done(c, "ARMOUR TEST FAIL: a piece was made and they still carry " .. sheets .. " sheets of metal") end
        return done(c, "ARMOUR TEST PASS: left to themselves they " .. (c.madeAt ~= nil and "made a piece of armour for their car and fitted it" or "fitted the piece they carried") .. ", fitted after " .. HN.round((now - c.t0) / 1000) .. " s; " .. left .. " of " .. c.places0 .. " armour places still empty")
    end
    if CA.count.missed > c.missed0 then
        local l = HN.CarJobs.last[c.id]
        return done(c, "ARMOUR TEST NOT PROVEN: the fit missed (" .. tostring(l ~= nil and l.why) .. "): a player's chance, by their skill")
    end
    if now - c.t0 > Test.MOST_S * 1000 then
        local g = st.goal
        local how, why = CA.what(rec, v, now)
        return done(c, "ARMOUR TEST FAIL: nothing fitted in " .. Test.MOST_S .. " s; they are doing \"" .. tostring(g ~= nil and g.name) .. "\", the wish is " .. HN.round(CA.score(rec, st, 0, body:getX(), body:getY()) * 10) / 10
            .. ", what they could do: " .. tostring(how) .. " (" .. tostring(type(why) == "table" and why.id or why) .. "), " .. HN.round(math.sqrt(HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()))) .. " tiles from the car")
    end
    RT.after(0.25, step)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Armour test: a test is already running") end
    local CA, CJ = HN.CarArmour, HN.CarJobs
    if CA == nil or CJ == nil or HN.Cars == nil then return RT.say(player, "ARMOUR TEST NOT RUN: car armour, car jobs or car owning is not loaded") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local x, y = place(px, py, z)
    if x == nil then return RT.say(player, "Armour test NOT RUN: no open ground near you for a car with room to walk round it") end
    local v = nil
    HN.tryOnce("cararmourtest.car", function() v = addVehicleDebug(Test.CAR, IsoDirections.S, nil, getCell():getGridSquare(x, y, z)) end)
    if v == nil then return RT.say(player, "ARMOUR TEST NOT RUN: the game has no car \"" .. Test.CAR .. "\" (a car mod whose cars take armour has to be on: KI5's M998)") end
    local c = { kind0 = "cararmour", player = player, v = v, made = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    RT.talkTesting = c
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.cararmour = Test.MOST_S + 60 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    HN.tryOnce("cararmourtest.fit", function()
        v:repair()
        for i = 0, v:getPartCount() - 1 do
            local d = v:getPartByIndex(i):getDoor()
            if d ~= nil then d:setLocked(false) end
        end
        v:setAlarmed(false)
    end)
    RT.say(player, "Armour test: hands off, a few minutes")
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "Armour test NOT RUN: the car went away") end
        local off = 0
        HN.tryOnce("cararmourtest.strip", function()
            for i = 0, v:getPartCount() - 1 do
                local p = v:getPartByIndex(i)
                local types, item = p:getItemType(), p:getInventoryItem()
                local armour = false
                for k = 0, types ~= nil and types:size() - 1 or -1 do if CA.isPiece(types:get(k)) then armour = true end end
                if armour and item ~= nil then
                    p:setInventoryItem(nil)
                    v:transmitPartItem(p)
                    local tbl = p:getTable("uninstall")
                    if tbl ~= nil and tbl.complete ~= nil then VehicleUtils.callLua(tbl.complete, v, p, item) end
                    off = off + 1
                end
            end
        end)
        c.words[#c.words + 1] = off .. " pieces of armour taken off the test car first"
        CA.reset()
        local now = HN.now()
        local list = CA.places(v, now)
        local names, makeable = {}, 0
        for i = 1, #list do
            local can = false
            for k = 1, #list[i].types do if CA.maker(list[i].types[k]) ~= nil then can = true end end
            if can then makeable = makeable + 1 end
            names[#names + 1] = list[i].id .. (can and "" or " (no recipe)")
        end
        HN.log("ARMOUR: the car's empty armour places: " .. table.concat(names, ", "))
        if #list == 0 then return done(c, "ARMOUR TEST FAIL: the car \"" .. Test.CAR .. "\" has no empty armour place that is known as one") end
        if makeable == 0 then return done(c, "ARMOUR TEST FAIL: the game has no recipe that makes a piece for any of the " .. #list .. " armour places") end
        c.words[#c.words + 1] = #list .. " empty armour places, a recipe for " .. makeable
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 4, 7)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if rec == nil or body == nil then return done(c, "Armour test NOT RUN: no room for somebody near the car") end
        c.id, c.made[1] = rec.id, rec.id
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv, rec.hh = nil, nil, nil, nil, nil, nil, nil
        Carry.touch(rec)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        for _, id in ipairs({ "MetalWelding", "Mechanics" }) do
            local guard = 0
            while (Skills.level(rec, id) or 0) < 5 and guard < 12 do Skills.levelUp(rec, id, "the armour test") guard = guard + 1 end
        end
        rec.rcp = rec.rcp or {}
        rec.rcp["Intermediate Mechanics"] = true
        local give = Test.GIVE
        if Test.FIT then give, Test.FIT, c.fitOnly = { { "Base.Screwdriver", 1 }, { "Base.Wrench", 1 }, { Test.PIECE, 1 } }, nil, true end
        for _, gv in ipairs(give) do
            for _ = 1, gv[2] do
                local it = instanceItem(gv[1])
                if it == nil then return done(c, "ARMOUR TEST NOT RUN: the game has no item " .. gv[1]) end
                Carry.put(rec, Carry.read(it))
            end
        end
        rec.carId, rec.carAt, rec.carS = v:getSqlId(), { x = math.floor(v:getX()), y = math.floor(v:getY()) }, Test.CAR
        HN.Wheels.claimed[rec.carId] = rec.id
        rec.tvD = math.floor(HN.Places.now() / 1440)
        RT.standBy(rec.id)
        c.places0, c.made0, c.fitted0, c.missed0 = #list, CA.count.made, CA.count.fitted, CA.count.missed
        local how, why = CA.what(rec, v, now)
        HN.log("ARMOUR: " .. Store.fullName(rec) .. " has Metalworking " .. tostring(Skills.level(rec, "MetalWelding")) .. ", Mechanics " .. tostring(Skills.level(rec, "Mechanics")) .. "; what they could do: " .. tostring(how) .. " (" .. tostring(type(why) == "table" and why.id or why) .. ")")
        c.t0 = HN.now()
        step()
    end)
end

return Test
