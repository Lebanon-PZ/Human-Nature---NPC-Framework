require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Body, Carry, Skills = HN.RT, HN.Store, HN.Body, HN.Carry, HN.Skills

local Test = {}
HN.CarJobsTest = Test
Test.STEP_S = 75
Test.MOST_S = 300
Test.ROOM = 4
Test.CAR = "Base.CarNormal"

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("carjobstest.back", function()
        HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = c.walkUp, c.chatOn, c.stanceOn
        HN.Meal.seen = c.seenWas
        if c.id ~= nil then HN.CarJobs.stop(c.id, "the test is over") end
        RT.dropPeople(c.made)
        if c.v ~= nil and not c.v:isRemovedFromWorld() then c.v:permanentlyRemove() end
    end)
    RT.say(c.player, text)
end
local function fail(c, text)
    return done(c, "CAR JOBS TEST FAIL: step " .. c.i .. " (" .. tostring(c.name) .. "): " .. text .. (#c.words > 0 and " (so far: " .. table.concat(c.words, "; ") .. ")" or ""))
end

local function open(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and sq:isOutside() and not sq:isVehicleIntersecting() and not sq:HasTree()
end
local function place(px, py, z)
    for r = 6, 22 do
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

local function tenth(v) return tostring(math.floor(v * 10 + 0.5) / 10) end
local function give(rec, t, set)
    local item = instanceItem(t)
    if item == nil then return nil end
    if set ~= nil then set(item) end
    local e = Carry.read(item)
    Carry.put(rec, e)
    return e
end
local function inBox(part, t)
    local n, items = 0, part:getItemContainer():getItems()
    for i = 0, items:size() - 1 do if items:get(i):getFullType() == t then n = n + 1 end end
    return n
end
local function carries(rec, test) return (Carry.best(rec, function(e) if test(e) then return 1 end return nil end)) end

local HAMMER, CAN = "Base.Hammer", "Base.PetrolCan"
local STEPS = {}
local function step(name, go, after) STEPS[#STEPS + 1] = { name = name, go = go, after = after } end
local function job(c, what, part, args)
    local ok, why, more = HN.CarJobs.start(c.body(), c.rec(), c.st(), c.v, what, part, args)
    if not ok then return nil, "could not begin (" .. tostring(why) .. (more ~= nil and ", " .. tostring(more) or "") .. ")" end
    return "job"
end
local function refused(c, what, part, want)
    local ok, why = HN.CarJobs.can(c.rec(), c.v, what, part)
    if ok then return nil, "it was allowed" end
    if why ~= want then return nil, "refused for another reason: " .. tostring(why) .. ", not " .. want end
    return true
end
local function ended(how, l) if how ~= "done" then return "the job ended: " .. tostring(how) end return nil end

step("boot in", function(c)
    local boot = HN.Car.boot(c.v)
    if boot == nil then return nil, "the test's car has no boot" end
    c.boot = boot:getId()
    boot:getItemContainer():removeAllItems()
    c.hammer = give(c.rec(), HAMMER)
    if c.hammer == nil then return nil, "no hammer could be made" end
    return job(c, "put", c.boot, { e = c.hammer })
end, function(c, how)
    local n, mine = inBox(c.v:getPartById(c.boot), HAMMER), Carry.count(c.rec(), HAMMER)
    if how ~= "done" or n ~= 1 or mine ~= 0 then return "the boot holds " .. n .. " hammer(s), they carry " .. mine .. " (" .. tostring(how) .. ")" end
    local lid = c.v:getPartById("TrunkDoor") or c.v:getPartById("DoorRear")
    if lid ~= nil and lid:getDoor() ~= nil and lid:getDoor():isOpen() then return "the boot lid was left open" end
end)
step("boot out", function(c) return job(c, "take", c.boot, { t = HAMMER }) end, function(c, how)
    local n, mine = inBox(c.v:getPartById(c.boot), HAMMER), Carry.count(c.rec(), HAMMER)
    if how ~= "done" or n ~= 0 or mine ~= 1 then return "the boot holds " .. n .. " hammer(s), they carry " .. mine .. " (" .. tostring(how) .. ")" end
end)
step("glove box", function(c)
    local box = c.v:getPartById("GloveBox")
    if box == nil or box:getItemContainer() == nil then return nil, "the test's car has no glove box" end
    box:getItemContainer():removeAllItems()
    local e = carries(c.rec(), function(x) return x.t == HAMMER end)
    return job(c, "put", "GloveBox", { e = e })
end, function(c, how)
    local n = inBox(c.v:getPartById("GloveBox"), HAMMER)
    if how ~= "done" or n ~= 1 or Carry.count(c.rec(), HAMMER) ~= 0 then return "the glove box holds " .. n .. " hammer(s) (" .. tostring(how) .. ")" end
end)
step("no petrol", function(c)
    c.v:getPartById("GasTank"):setContainerContentAmount(5)
    return refused(c, "fuel", nil, "fuel")
end)
step("fuel", function(c)
    c.can = give(c.rec(), CAN, function(item)
        local fc = item:getFluidContainer()
        fc:Empty()
        fc:addFluid(FluidType.FromNameLower("petrol"), 6)
    end)
    if c.can == nil then return nil, "no petrol can could be made" end
    if c.can.ft ~= HN.CarJobs.PETROL or math.abs((c.can.fl or 0) - 6) > 0.01 then return nil, "a can with 6 litres of petrol is read as " .. tostring(c.can.fl) .. " of " .. tostring(c.can.ft) end
    return job(c, "fuel")
end, function(c, how)
    local tank = c.v:getPartById("GasTank"):getContainerContentAmount()
    if how ~= "done" or math.abs(tank - 11) > 0.05 or (c.can.fl or 0) > 0.05 then return "the tank holds " .. tenth(tank) .. " (11 meant), the can " .. tenth(c.can.fl or 0) .. " (" .. tostring(how) .. ")" end
end)
step("no hose", function(c) return refused(c, "siphon", nil, "hose") end)
step("siphon", function(c)
    if give(c.rec(), "Base.RubberHose") == nil then return nil, "no hose could be made" end
    c.tank0 = c.v:getPartById("GasTank"):getContainerContentAmount()
    return job(c, "siphon")
end, function(c, how)
    local tank, got = c.v:getPartById("GasTank"):getContainerContentAmount(), c.can.fl or 0
    if how ~= "done" or got < 0.5 or math.abs((c.tank0 - tank) - got) > 0.05 then return "the tank lost " .. tenth(c.tank0 - tank) .. ", the can holds " .. tenth(got) .. " (" .. tostring(how) .. ")" end
    Carry.drop(c.rec(), c.can)
end)
step("no tools", function(c)
    c.tyre = c.v:getPartById("TireFrontLeft")
    if c.tyre == nil or c.tyre:getInventoryItem() == nil then return nil, "the test's car has no front left tyre" end
    return refused(c, "uninstall", c.tyre, "tools")
end)
step("tyre off", function(c)
    give(c.rec(), "Base.Jack") give(c.rec(), "Base.LugWrench")
    for _ = 1, 3 do Skills.levelUp(c.rec(), "Mechanics", "the car jobs test") end
    c.psi0 = c.tyre:getContainerContentAmount()
    return job(c, "uninstall", c.tyre)
end, function(c, how)
    local e = HN.CarJobs.spare(c.rec(), c.tyre)
    if how ~= "done" or c.tyre:getInventoryItem() ~= nil or e == nil then return "the wheel " .. (c.tyre:getInventoryItem() ~= nil and "still has its tyre" or "is bare") .. ", they carry " .. (e ~= nil and "a tyre" or "no tyre") .. " (" .. tostring(how) .. ")" end
end)
step("tyre on", function(c) return job(c, "install", c.tyre) end, function(c, how)
    local psi = c.tyre:getContainerContentAmount()
    if how ~= "done" or c.tyre:getInventoryItem() == nil or HN.CarJobs.spare(c.rec(), c.tyre) ~= nil then return "the wheel " .. (c.tyre:getInventoryItem() ~= nil and "has a tyre" or "is bare") .. " (" .. tostring(how) .. ")" end
    if math.abs(psi - c.psi0) > 0.5 then return "the tyre had " .. tenth(c.psi0) .. " psi and has " .. tenth(psi) .. " now" end
end)
step("air", function(c)
    give(c.rec(), "Base.TirePump")
    local cap = c.tyre:getContainerCapacity()
    c.tyre:setContainerContentAmount(cap - 4, true, true)
    return job(c, "inflate", c.tyre)
end, function(c, how)
    local psi, cap = c.tyre:getContainerContentAmount(), c.tyre:getContainerCapacity()
    if how ~= "done" or math.abs(psi - cap) > 0.3 then return "the tyre has " .. tenth(psi) .. " psi of " .. cap .. " (" .. tostring(how) .. ")" end
end)
step("battery out", function(c)
    c.bat = c.v:getPartById("Battery")
    if c.bat == nil or c.bat:getInventoryItem() == nil then return nil, "the test's car has no battery" end
    give(c.rec(), "Base.Screwdriver")
    return job(c, "uninstall", c.bat)
end, function(c, how)
    if how ~= "done" or c.bat:getInventoryItem() ~= nil or HN.CarJobs.spare(c.rec(), c.bat) == nil then return "the battery is " .. (c.bat:getInventoryItem() ~= nil and "still in" or "out") .. " (" .. tostring(how) .. ")" end
end)
step("battery in", function(c) return job(c, "install", c.bat) end, function(c, how)
    if how ~= "done" or c.bat:getInventoryItem() == nil then return "the battery is not in (" .. tostring(how) .. ")" end
    local hood = c.v:getPartById("EngineDoor")
    if hood ~= nil and hood:getDoor() ~= nil and hood:getDoor():isOpen() then return "the bonnet was left open" end
end)
step("no skill", function(c)
    c.engine = c.v:getPartById("Engine")
    if c.engine == nil then return nil, "the test's car has no engine" end
    c.engine:setCondition(50)
    give(c.rec(), "Base.Wrench")
    for _ = 1, 3 do give(c.rec(), HN.CarJobs.ENGINE_PART) end
    local need = c.v:getScript():getEngineRepairLevel()
    c.need = need
    if need <= 0 then return true end
    local rec = c.rec()
    local sk = rec.sk
    rec.sk = {}
    Skills.forget(rec.id)
    local ok, why = refused(c, "repair", nil, "skill")
    rec.sk = sk
    Skills.forget(rec.id)
    return ok, why
end)
step("engine", function(c)
    local guard = 0
    while (Skills.level(c.rec(), "Mechanics") or 0) < c.need and guard < 10 do Skills.levelUp(c.rec(), "Mechanics", "the car jobs test") guard = guard + 1 end
    c.parts0 = HN.CarJobs.count(c.rec(), HN.CarJobs.ENGINE_PART)
    return job(c, "repair")
end, function(c, how)
    local cond, left = c.engine:getCondition(), HN.CarJobs.count(c.rec(), HN.CarJobs.ENGINE_PART)
    if how ~= "done" or cond <= 50 or left >= c.parts0 then return "the engine is at " .. cond .. " (50 before), " .. left .. " of " .. c.parts0 .. " spare parts left (" .. tostring(how) .. ")" end
end)
step("bonnet", function(c)
    local hood = c.v:getPartById("EngineDoor")
    local item = hood ~= nil and hood:getInventoryItem() or nil
    if item == nil then c.skipped[#c.skipped + 1] = "the bonnet (the car has none)" return true end
    local fixes = FixingManager.getFixes(item)
    if fixes:isEmpty() then c.skipped[#c.skipped + 1] = "the bonnet (the game names no fix for it)" return true end
    item:setCondition(40)
    hood:setCondition(40)
    local f = fixes:get(0)
    local x, g = f:getFixers():get(0), f:getGlobalItem()
    for _ = 1, x:getNumberOfUse() do give(c.rec(), x:getFixerName()) end
    if g ~= nil then
        local guard = 0
        while HN.CarJobs.uses(c.rec(), g:getFixerName()) < g:getNumberOfUse() and guard < 20 do
            if give(c.rec(), g:getFixerName()) == nil then return nil, "the game's fix names a thing that cannot be made: " .. tostring(g:getFixerName()) end
            guard = guard + 1
        end
    end
    c.hood, c.fixer, c.uses0 = hood, x:getFixerName(), HN.CarJobs.uses(c.rec(), x:getFixerName())
    return job(c, "fix", hood)
end, function(c, how)
    if c.hood == nil then return nil end
    local cond, left = c.hood:getCondition(), HN.CarJobs.uses(c.rec(), c.fixer)
    if left >= c.uses0 then return "the things for the fix were not used up (" .. left .. " of " .. c.uses0 .. ", " .. tostring(how) .. ")" end
    if how == "done" and cond <= 40 then return "mended, yet the bonnet is at " .. cond .. " (40 before)" end
    if how == "missed" and cond ~= 39 then return "a miss should cost 1: the bonnet is at " .. cond .. " (40 before)" end
    if how ~= "done" and how ~= "missed" then return "the job ended: " .. tostring(how) end
    c.fixHow = how
end)
step("pump", function(c)
    local pump = HN.CarJobs.pumpBy(c.v)
    if pump == nil or not HN.CarJobs.powered(pump) then c.skipped[#c.skipped + 1] = "the pump (none with power beside the car)" return true end
    local tank = c.v:getPartById("GasTank")
    tank:setContainerContentAmount(math.max(0, tank:getContainerCapacity() - 5))
    c.pump, c.units0, c.tank0 = pump, pump:getPipedFuelAmount(), tank:getContainerContentAmount()
    return job(c, "pump")
end, function(c, how)
    if c.pump == nil then return nil end
    local tank = c.v:getPartById("GasTank")
    if how ~= "done" or tank:getContainerContentAmount() <= c.tank0 or c.pump:getPipedFuelAmount() >= c.units0 then
        return "the tank went from " .. tenth(c.tank0) .. " to " .. tenth(tank:getContainerContentAmount()) .. ", the pump from " .. c.units0 .. " to " .. c.pump:getPipedFuelAmount() .. " (" .. tostring(how) .. ")" end
end)
step("moves", function(c)
    local seen, played = {}, {}
    for _, m in ipairs(HN.Meal.seen or {}) do
        if m.id == c.id then
            local move = m.move
            if string.sub(tostring(move), 1, 4) == "loot" then move = "loot" end
            seen[move] = true
            if m.played then played[move] = true end
        end
    end
    local want, missing = { "loot", "refuel", "gasfill", "cartire", "carmid" }, {}
    for _, m in ipairs(want) do
        if not seen[m] then missing[#missing + 1] = m .. " (never begun)" elseif not played[m] then missing[#missing + 1] = m .. " (begun, but its clip never played)" end
    end
    if #missing > 0 then return nil, "moves not seen on their body: " .. table.concat(missing, ", ") end
    return true
end)

local function run()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "carjobs" then return end
    local now = HN.now()
    if c.v:isRemovedFromWorld() then return fail(c, "the car went away") end
    local rec, body = c.rec(), c.body()
    if rec == nil or body == nil then return fail(c, "the person is gone") end
    if now - c.t0 > Test.MOST_S * 1000 then return fail(c, "not done in " .. Test.MOST_S .. " s") end
    local s = STEPS[c.i]
    local j = HN.CarJobs.on[c.id]
    if c.busy then
        if j ~= nil then
            if now - c.logAt >= 1000 then
                c.logAt = now
                HN.log("CARJOBS " .. c.i .. " " .. s.name .. ": " .. tostring(j.job) .. ", " .. tostring(j.n) .. ", " .. tenth(math.sqrt(HN.dist2(body:getX(), body:getY(), j.tx + 0.5, j.ty + 0.5))) .. " tiles from the place, " .. HN.round((now - c.at) / 1000) .. " s")
            end
            if not c.pic and j.n == "work" then c.pic = true shot("carjobs" .. c.i) end
            if now - c.at > Test.STEP_S * 1000 then return fail(c, "still at it after " .. Test.STEP_S .. " s (" .. tostring(j.n) .. ")") end
            return RT.after(0.25, run)
        end
        c.busy, c.pic = false, false
        local l = HN.CarJobs.last[c.id] or {}
        local bad = nil
        if s.after ~= nil then bad = s.after(c, l.why, l) else bad = ended(l.why, l) end
        if bad ~= nil then return fail(c, bad) end
        c.words[#c.words + 1] = s.name .. " in " .. tenth((now - c.at) / 1000) .. " s"
        c.i = c.i + 1
        return RT.after(0.25, run)
    end
    if s == nil then
        local left = #c.skipped > 0 and "; left out: " .. table.concat(c.skipped, ", ") or ""
        return done(c, "CAR JOBS TEST PASS: " .. (#STEPS - #c.skipped) .. " steps on a real car (" .. table.concat(c.words, "; ") .. ")" .. (c.fixHow == "missed" and "; the fix missed, as it may" or "") .. left)
    end
    c.name, c.at, c.skips = s.name, now, #c.skipped
    local ok, a, b = pcall(s.go, c)
    if not ok then return fail(c, "an error: " .. tostring(a)) end
    if a == "job" then c.busy = true
    elseif a == true then
        if #c.skipped == c.skips then c.words[#c.words + 1] = s.name end
        c.i = c.i + 1
    else return fail(c, tostring(b)) end
    RT.after(0.25, run)
end

function Test.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Car jobs test: a test is already running") end
    if HN.CarJobs == nil then return RT.say(player, "CAR JOBS TEST FAIL: the car jobs are not loaded") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local x, y = place(px, py, z)
    if x == nil then return RT.say(player, "Car jobs test NOT RUN: no open ground near you for a car with room to walk round it") end
    local v = addVehicleDebug(Test.CAR, IsoDirections.S, nil, getCell():getGridSquare(x, y, z))
    if v == nil then return RT.say(player, "Car jobs test NOT RUN: the game would not make a car") end
    HN.tryOnce("carjobstest.fit", function()
        v:repair()
        for i = 0, v:getPartCount() - 1 do
            local d = v:getPartByIndex(i):getDoor()
            if d ~= nil then d:setLocked(false) end
        end
        v:setAlarmed(false)
    end)
    local c = { kind0 = "carjobs", player = player, v = v, made = {}, words = {}, skipped = {}, i = 1, logAt = 0, busy = false,
        walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, seenWas = HN.Meal.seen }
    c.rec = function() return Store.get(c.id) end
    c.body = function() return RT.bodies[c.id] end
    c.st = function() return RT.walkState(c.id) end
    RT.talkTesting = c
    if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.carjobs = Test.MOST_S + 60 end
    HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, false, false
    HN.Meal.seen = {}
    RT.say(player, "Car jobs test: hands off, about three minutes. Somebody works on a car the test made")
    c.t0, c.at = HN.now(), HN.now()
    RT.after(1.5, function()
        if v:isRemovedFromWorld() then return done(c, "Car jobs test NOT RUN: the car went away") end
        local sq = Body.findFreeSquare(math.floor(v:getX()), math.floor(v:getY()), z, 3, 5)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if rec == nil or body == nil then return done(c, "Car jobs test NOT RUN: no room for somebody near the car") end
        c.id = rec.id
        c.made[1] = rec.id
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv = nil, nil, nil, nil, nil, nil
        Carry.touch(rec)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        HN.log("CARJOBS: the car stands at " .. math.floor(v:getX()) .. "," .. math.floor(v:getY()) .. "; you are at " .. px .. "," .. py)
        c.t0, c.at = HN.now(), HN.now()
        run()
    end)
end

return Test
