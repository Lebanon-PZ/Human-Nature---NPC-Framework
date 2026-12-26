-- HN_CopyTest.lua (v0.3.48): the one-press test of copying a building (test window, Routes page; HN_Copy,
-- HN_Points, HN_BaseCopy). Debug tool: a player never runs this. Near a house, with open ground about.
--
-- Copy test. The nearest house is your base, three people live there who know carpentry. On open ground a cabin
-- is put up: walls, a door, a crate, a staircase, a floor above.
--   1. A click on it reads every thing of it, once (pictures).  2. Points and a join are put on it, it is kept:
--   the file is there and says the same.  3. It is placed beside it, turned: a plan for everything.
--   4. They build it, upstairs too, from what lies there (picture).  5. Read again, it is the same building.
--   6. Its points are marks of the base now. 7. A second one jumps onto the first where they join (picture).
--   8. Somebody with nothing to do goes and sits or stands there (picture).
--  * PASS: all of it. FAIL: which. NOT RUN: no house or no open ground. All is taken away again.
--
-- Call rate: on command only; a look a second for ten minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseCopy"
require "HumanNature/HN_BaseTest"
require "HumanNature/HN_Auto"

local HN = HumanNature
local RT, Base, BU, Body, Store, Party, House, Build, Ghost, Work, Skills, Copy, Module, Points, U = HN.RT, HN.Base, HN.BaseMode, HN.Body, HN.Store, HN.Party, HN.House, HN.Build, HN.Ghost, HN.Work, HN.Skills, HN.Copy, HN.Module, HN.Points, HN.BaseCopy

local CT = {}
HN.CopyTest = CT
CT.MOST_S = 900
if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.copy = 1300 end
CT.W, CT.H = 16, 9           -- of open ground

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function wipe(x1, y1, x2, y2)
    for z = 2, 0, -1 do for x = x1, x2 do for y = y1, y2 do
        local sq = getCell():getGridSquare(x, y, z)
        local l = sq ~= nil and sq:getObjects() or nil
        for i = l ~= nil and l:size() - 1 or -1, 0, -1 do
            local o = l:get(i)
            if instanceof(o, "IsoThumpable") or z > 0 then sq:transmitRemoveItemFromSquare(o) end
        end
        local w = sq ~= nil and sq:getWorldObjects() or nil
        for i = w ~= nil and w:size() - 1 or -1, 0, -1 do local o = w:get(i) sq:transmitRemoveItemFromSquare(o) o:removeFromWorld() o:removeFromSquare() end
        if sq ~= nil and z == 0 and sq:getFloor() == nil then sq:addFloor("blends_natural_01_21") end
        if sq ~= nil then sq:RecalcAllWithNeighbours(true) end
    end end end
end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("copytest.back", function()
        BU.close()
        for id in pairs(Ghost.all()) do if not c.before[id] then Ghost.drop(id) end end
        if c.id2 ~= nil then Copy.drop(c.id2) end
        HN.Stock.ON, HN.Forage.ON = c.stock, c.forage
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Work.DAY, Work.UNIT_MS = false, c.walkUp, c.chatOn, c.stanceOn, c.day, c.unit
        RT.dropPeople(c.made)
        c.player:teleportTo(c.x0, c.y0, c.z0)
        if c.x ~= nil then wipe(c.x - 1, c.y - 2, c.x + CT.W, c.y + CT.H) end
        Base.giveUp(c.id)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do for _, n in ipairs({ "base", "ghost", "work", "build", "copy", "points", "module" }) do if string.find(k, n, 1, true) ~= nil then return k end end end return nil end
local function bare(raw)
    local l = {}
    for i = 1, #raw.steps do local s = raw.steps[i] l[i] = s.e .. " " .. s.f .. " " .. math.floor(s.x) .. "," .. math.floor(s.y) .. "," .. math.floor(s.z) end
    table.sort(l)
    return l
end
local function odd(a, b) -- (what the first has and the second has not)
    local out, has = {}, {}
    for i = 1, #b do has[b[i]] = (has[b[i]] or 0) + 1 end
    for i = 1, #a do if (has[a[i]] or 0) > 0 then has[a[i]] = has[a[i]] - 1 else out[#out + 1] = a[i] end end
    return table.concat(out, "; ")
end
local function whole(j) local n = 0 while Copy.go(j) == false and n < 500 do n = n + 1 end return j.raw end

local function cabin(c)
    local n = 0
    local function put(e, f, x, y, z) if Build.put(e, f, c.x + x, c.y + y, z, 7, c.player) ~= nil then n = n + 1 else c.bad = (c.bad or "") .. e .. " " .. f .. " " .. x .. "," .. y .. "," .. z .. "; " end end
    local fl = Build.turns(Build.get("WoodFloorLvl1"))[1]
    for x = 0, 2 do put("WoodenWallLvl1", "n", x, 0, 0) if x ~= 0 then put("WoodenWallLvl1", "n", x, 4, 0) end end
    for y = 0, 3 do put("WoodenWallLvl1", "w", 0, y, 0) put("WoodenWallLvl1", "w", 3, y, 0) end
    put("WoodDoorFrameLvl1", "n", 0, 4, 0)
    put("WoodenDoorLvl1", "n", 0, 4, 0)
    put("Wood_Crate_Lvl1", "s", 0, 0, 0)
    put("Wood_Stairs", "w", 2, 1, 0)
    for y = 0, 3 do for x = 0, 1 do put("WoodFloorLvl1", fl, x, y, 1) end end
    put("WoodenWallLvl1", "n", 0, 0, 1)
    return n
end

-- Nobody goes on: what each plan that is left says, and each of them. Into the log.
local function tell(c)
    for id, q in pairs(Ghost.all()) do
        if not c.before[id] then
            local t = Build.get(q.e)
            HN.log("left: " .. id .. " " .. q.e .. " " .. q.f .. " " .. (q.x - c.x) .. "," .. (q.y - c.y) .. "," .. q.z .. " o " .. tostring(q.o) .. " low " .. tostring(Ghost.low(q.g)) .. " why " .. tostring(Work.why[id]) .. " skip " .. tostring(Work.skip[id]) .. " bad " .. tostring(Ghost.bad(q, t)) .. " ready " .. tostring(Ghost.ready(q)) .. " lost " .. tostring(Ghost.lost(q, t)) .. " held " .. tostring(Ghost.held(t, q.f, q.x, q.y, q.z)) .. " at it " .. tostring(Ghost.work[id]) .. " base " .. tostring(Work.baseOf(q.e, q.f, q.x, q.y)))
        end
    end
    for _, id in ipairs(c.made) do
        local r, b, st = Store.get(id), RT.bodies[id], RT.walkState(id)
        local q = b ~= nil and Work.choose(r, c.id, b:getX(), b:getY(), false) or nil
        HN.log("who: " .. Store.fullName(r) .. " goal " .. tostring((st.goal or {}).name) .. " build " .. tostring(b ~= nil and Work.score(r, st, HN.Places.now(), b:getX(), b:getY())) .. " with the others " .. tostring(b ~= nil and HN.Goals.byName.build.score(r, st, HN.Places.now(), b:getX(), b:getY())) .. " takes " .. tostring(q ~= nil and q.p.e) .. " base " .. tostring(HN.Watch.base(r)) .. " of " .. tostring(c.id) .. " health " .. tostring(HN.Health.overall(r)) .. " rests till " .. tostring(r.gNo ~= nil and r.gNo.build) .. " now " .. tostring(HN.Places.now()) .. " carpentry " .. tostring(Skills.level(r, "Woodwork")) .. " party " .. tostring(r.party) .. " plans " .. tostring(Store.houseCount("plan")) .. " asleep " .. tostring(st.asleep))
    end
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "copy" then return end
    local p, now = c.player, HN.now()
    local function fail(text) shot("copy_fail") return done(c, "COPY TEST FAIL: " .. text) end
    if failed() ~= nil then return fail("something failed: " .. failed()) end
    if c.n == 0 then
        c.count = cabin(c)
        if c.bad ~= nil then return fail("could not be put up: " .. c.bad) end
        p:teleportTo(c.x + 5.5, c.y + 5.5, 0)
    elseif c.n == 1 then
        BU.kind, BU.piece = "whole", "mine"
        BU.open()
        BU.go("build")
        shot("copy1")
    elseif c.n == 2 then
        U.pick()
        U.job = Copy.begin(c.x + 1, c.y + 2, nil, nil, 0)
    elseif c.n == 3 then
        if U.now == nil then return fail("a click on it read nothing") end
        local raw = U.now.raw
        if U.now.x ~= c.x or U.now.y ~= c.y or raw.w ~= 3 or raw.h ~= 4 then return fail("read as " .. raw.w .. " by " .. raw.h .. " at " .. (U.now.x - c.x) .. "," .. (U.now.y - c.y) .. ", not 3 by 4: " .. table.concat(bare(raw), "; ")) end
        c.first = bare(raw)
        HN.log("copied: " .. table.concat(c.first, "; "))
        -- (one more than was put up at most: the landing the game makes, where it is a floor one can build)
        if #raw.steps < c.count or #raw.steps > c.count + 1 or raw.left > 0 then return fail(#raw.steps .. " things read of " .. c.count .. ", " .. raw.left .. " left out") end
        -- (through the tools, as a player does it)
        local function click(x, y) local a = { c.x + x, c.y + y, c.x + x, c.y + y, 0, c.x + x, c.y + y } local why = BU.tool.check(a) if why ~= nil then return why end BU.tool.done(a) return nil end
        for _, q in ipairs({ { "guard", 1, 0, 3 }, { "store", 0, 0, 1 }, { "sit", 0, 2, 2 }, { "stand", 1, 3, 4 }, { "cook", 1, 1, 1 } }) do
            U.point(q[1])
            BU.tool.turn = q[4]
            local why = click(q[2], q[3])
            if why ~= nil then return fail("a point for " .. q[1] .. " can't be put down: " .. why) end
        end
        click(1, 1) -- (and one away again)
        if #raw.stand ~= 4 or raw.stand[1].face ~= "S" or raw.stand[3].face ~= "E" then return fail(#raw.stand .. " points, not four") end
        U.joint("path")
        local why = click(0, 0)
        if why ~= nil or raw.sockets[#raw.sockets].side ~= "N" then return fail("a join can't be set in the north: " .. tostring(why) .. " " .. tostring(raw.sockets[#raw.sockets].side)) end
        raw.job, raw.maker = "guard", "tester"
        BU.put()
        BU.fill()
    elseif c.n == 4 then shot("copy2") BU.top = 3
    elseif c.n == 5 then shot("copy3")
        local raw = U.now.raw
        c.id2 = Copy.save(raw, "Test cabin")
        HN.log("as a text:\n" .. Copy.write(raw))
        U.now, U.last = nil, c.id2
        BU.put()
        BU.top = 0
        BU.fill()
        Copy.all(true)
        local back = Copy.all()[c.id2]
        if back == nil or Copy.write(back) ~= Copy.write(raw) then return fail("the file does not say what was kept") end
        if c.id2 ~= "t3_guard_tester_test_cabin" or not HN.ModuleName.ready(back) then return fail("it is called " .. c.id2 .. ": " .. table.concat(HN.ModuleName.check(back), ", ")) end
        c.m = Module.find(c.id2)
        if c.m == nil or #c.m.turns ~= 2 then return fail("it can't be placed: " .. tostring(c.m ~= nil and #c.m.turns)) end
    elseif c.n == 6 then shot("copy4")
        BU.placeWhole(c.m)
        BU.turn(1)
        BU.padX, BU.padY = c.x + 9, c.y + 1
    elseif c.n == 7 then shot("copy5")
        local why = BU.tool ~= nil and BU.tool.check({ BU.padX, BU.padY, BU.padX, BU.padY, 0, BU.padX, BU.padY }) or nil
        if BU.tool == nil or why ~= nil then return fail("it may not stand there: " .. tostring(why)) end
        BU.tool.done({ BU.padX, BU.padY, BU.padX, BU.padY, 0, BU.padX, BU.padY })
        BU.close()
        c.plans = 0
        for id in pairs(Ghost.all()) do if not c.before[id] then c.plans = c.plans + 1 end end
        if c.plans < c.count then return fail("only " .. c.plans .. " plans for " .. c.count .. " things") end
        local one, sq = c.m.faces.w, getCell():getGridSquare(c.x + 6, c.y + 6, 0)
        for i = 1, #one.order do
            local q = one.need[one.order[i]]
            for _ = 1, q.keep and 3 or math.ceil(q.n * 2) do sq:AddWorldInventoryItem(instanceItem(q.types[1]), ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0) end
        end
        -- (the frames of the walls: two planks and two nails each)
        for _ = 1, 40 do sq:AddWorldInventoryItem(instanceItem("Base.Plank"), 0.5, 0.5, 0) sq:AddWorldInventoryItem(instanceItem("Base.Nails"), 0.5, 0.5, 0) sq:AddWorldInventoryItem(instanceItem("Base.Nails"), 0.4, 0.5, 0) end
        -- (the walls of the ground floor are put up at once: that people do those is known, and it takes minutes)
        local walls = {}
        for id, q in pairs(Ghost.all()) do if not c.before[id] and q.o == 2 then walls[#walls + 1] = { id = id, q = q } end end
        table.sort(walls, function(a, b) local s, t = #Build.get(a.q.e).prev, #Build.get(b.q.e).prev if s ~= t then return s < t end return a.id < b.id end)
        for i = 1, #walls do local q = walls[i].q Build.put(q.e, q.f, q.x, q.y, q.z, 7, p) Ghost.drop(walls[i].id) end
        c.plans = c.plans - #walls
        for _, id in ipairs(c.made) do
            local r = Store.get(id)
            for _ = 1, 8 do Skills.levelUp(r, "Woodwork", "test") end
            HN.Goals.news(id)
        end
        c.at = now
    elseif c.n == 8 then
        local left, last = 0, nil
        for id, q in pairs(Ghost.all()) do if not c.before[id] then left = left + 1 last = q.e .. " " .. q.f .. " " .. (q.x - c.x) .. "," .. (q.y - c.y) .. "," .. q.z .. " " .. tostring(Work.why[id]) end end
        if left ~= c.leftWas then c.leftWas, c.leftAt = left, now end
        if left > 0 and now - c.leftAt > 150000 then 
            -- (it is said, and the rest is put up all the same: what comes after it is to be seen too)
            tell(c)
            c.byHand = left
            local l = {}
            for id, q in pairs(Ghost.all()) do if not c.before[id] then l[#l + 1] = { id = id, q = q } end end
            table.sort(l, function(a, b) if a.q.o ~= b.q.o then return a.q.o < b.q.o end local s, t = #Build.get(a.q.e).prev, #Build.get(b.q.e).prev if s ~= t then return s < t end return a.id < b.id end)
            for i = 1, #l do local q = l[i].q Build.put(q.e, q.f, q.x, q.y, q.z, 7, p) Ghost.drop(l[i].id) end
            left = 0
            shot("copy6b")
        end
        if left < c.plans / 2 and not c.pic then c.pic = true shot("copy6") end
        for _, id in ipairs(c.made) do for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(Store.get(id), k, 0) end end -- (nobody walks off to look for water)
        if left > 0 then
            if now - c.at > CT.MOST_S * 1000 then
                local who = {}
                for i, id in ipairs(c.made) do local st = RT.walkState(id) who[i] = tostring((st.goal or {}).name) .. " " .. tostring((st.goal or {}).stage) .. ", " .. tostring((st.gLast or {}).text) end
                return fail(left .. " of " .. c.plans .. " not built, one of them: " .. tostring(last) .. "; they are at: " .. table.concat(who, "; "))
            end
            c.n = 7
        else c.took = HN.round((now - c.at) / 1000) end
    elseif c.n == 9 then shot("copy7")
        local raw = whole(Copy.begin(c.x + 10, c.y + 2, nil, nil, 0))
        if raw == nil then return fail("what they built can't be read") end
        local want = bare(Copy.other(Copy.all()[c.id2], 3))
        local got = bare(raw)
        local a, b = odd(want, got), odd(got, want)
        if a ~= "" or b ~= "" then return fail("what they built is not the same: missing " .. a .. " / more " .. b) end
        local n = {}
        for _, q in ipairs(Base.get(c.id).parts or {}) do n[q.k] = (n[q.k] or 0) + 1 end
        if n.post ~= 1 or n.store ~= 1 or n.sit ~= 1 or n.stand ~= 1 then return fail("its places: " .. tostring(n.post) .. " to guard, " .. tostring(n.store) .. " to store, " .. tostring(n.sit) .. " to sit, " .. tostring(n.stand) .. " to stand") end
        -- (turned to the left its door looks east and its other way in west: a second one goes on in the east)
        U.list = nil
        BU.kind, BU.piece, BU.tab = "whole", "mine", "build"
        BU.open()
        BU.placeWhole(c.m)
        BU.turn(1)
        BU.padX, BU.padY = c.x + 14, c.y + 2
    elseif c.n == 10 then shot("copy8")
        local t = BU.tool
        t.sum = nil
        t.spread({ 0, 0, 0, 0, 0, BU.padX, BU.padY })
        if t.to == nil or t.x ~= c.x + 13 or t.y ~= c.y + 1 then return fail("a second one does not find its place at the door of the first: " .. tostring(t.x - c.x) .. "," .. tostring(t.y - c.y) .. " " .. tostring(t.to)) end
        BU.close()
        c.at2 = now
        for _, id in ipairs(c.made) do HN.Goals.news(id) end
    elseif c.n == 11 then
        local on = nil
        for _, id in ipairs(c.made) do local st = RT.walkState(id) if st.goal ~= nil and st.goal.name == "spot" and st.goal.there ~= nil then on = st.goal end end
        if on ~= nil then c.spot = on.at.k c.shotAt = now
        elseif now - c.at2 > 120000 then
            local who = {}
            for i, id in ipairs(c.made) do local st = RT.walkState(id) who[i] = tostring((st.goal or {}).name) .. ", " .. tostring((st.gLast or {}).text) end
            return fail("nobody went to sit or stand there in two minutes: " .. table.concat(who, "; "))
        else c.n = 10 end
    elseif c.n == 12 then shot("copy9")
    else
        if c.byHand ~= nil then return fail("everything else is right (the same building, its places, the join, somebody at one of them), but nobody went on when " .. c.byHand .. " of " .. c.plans .. " were left (the log says why)") end
        return done(c, "COPY TEST PASS (" .. c.count .. " things copied, kept in a file, built again turned by three people in " .. c.took .. " s, the same building; its places are marked, a second one joins it at the door, somebody went there to " .. tostring(c.spot) .. ")")
    end
    c.n = c.n + 1
    RT.after(1.3, step)
end

-- What a test that was cut off left standing about (only when the tests run by themselves, in their own world).
local OURS = { WoodenWallLvl1 = true, WoodenWallFrame = true, WoodDoorFrameLvl1 = true, WoodenDoorLvl1 = true, Wood_Crate_Lvl1 = true, Wood_Stairs = true, WoodFloorLvl1 = true, WoodFloorLvl2 = true }
local function sweep(x, y)
    if HN.Auto == nil or HN.Auto.run == nil then return end
    local n = 0
    for z = 1, 0, -1 do for i = x - 45, x + 60 do for j = y - 45, y + 60 do
        local sq = getCell():getGridSquare(i, j, z)
        local l = sq ~= nil and sq:getObjects() or nil
        for k = l ~= nil and l:size() - 1 or -1, 0, -1 do
            local o = l:get(k)
            if instanceof(o, "IsoThumpable") and (o:isCorner() or OURS[o:getName() or ""]) or z == 1 and sq:getRoom() == nil and o:getSpriteName() == "carpentry_02_57" then
                sq:transmitRemoveItemFromSquare(o)
                n = n + 1
            end
        end
    end end end
    if n > 0 then HN.log("copy test: " .. n .. " things of an earlier one cleared away") end
end
-- Open ground, flat and free, near (x, y).
local function ground(x, y)
    for r = 0, 45, 3 do for dx = -r, r, 3 do for dy = -r, r, 3 do
        if math.max(math.abs(dx), math.abs(dy)) == r then
            local ok = true
            for i = -1, CT.W do for j = -2, CT.H do
                local sq = ok and getCell():getGridSquare(x + dx + i, y + dy + j, 0) or nil
                if ok and (sq == nil or sq:getRoom() ~= nil or not sq:isFree(false) or sq:getObjects():size() > 3 or sq:HasTree()) then ok = false end
                for z = 1, ok and 2 or 0 do -- (and nothing hangs over it: a balcony is not a part of the cabin)
                    local up = getCell():getGridSquare(x + dx + i, y + dy + j, z)
                    if up ~= nil and up:getObjects():size() > 0 then ok = false end
                end
            end if not ok then break end end
            if ok then return x + dx, y + dy end
        end
    end end end
    return nil
end

function CT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Copy test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Copy test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "copy", player = player, n = 0, made = {}, before = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, day = Work.DAY, unit = Work.UNIT_MS, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Work.DAY, Work.UNIT_MS = false, true, false, false, false, { 0, 24 }, 5
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    if HN.Auto ~= nil and HN.Auto.run ~= nil then -- (what a test that was cut off left planned: its own world)
        local old = {}
        for id, q in pairs(Ghost.all()) do if q.who == HN.Grudge.key(player) then old[#old + 1] = id end end
        for i = 1, #old do Ghost.drop(old[i]) end
        for _, id in ipairs(Base.of(HN.Grudge.key(player))) do Base.giveUp(id) end
    end
    for id in pairs(Ghost.all()) do c.before[id] = true end
    c.stock, c.forage, HN.Stock.ON, HN.Forage.ON = HN.Stock.ON, HN.Forage.ON, false, false -- (they have no food with them, and would all be off to find some)
    RT.talkTesting = c
    RT.say(player, "Copy test: hands off; a cabin is copied and built again. Up to twenty minutes")
    RT.after(1.5, function()
        local id, why = Base.here(player)
        c.id = id
        if id == nil then return done(c, "COPY TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        sweep(math.floor(best.x), math.floor(best.y))
        c.x, c.y = ground(math.floor(best.x), math.floor(best.y))
        if c.x == nil then return done(c, "COPY TEST NOT RUN: no open ground near this house") end
        local b = Base.get(id)
        b.areas[#b.areas + 1] = { c.x - 1, c.y - 2, c.x + CT.W, c.y + CT.H, k = "yard" }
        Base.touch(id)
        for _ = 1, 3 do
            local sq = Body.findFreeSquare(best.x, best.y, 0, 1, 4)
            local rec, body = nil, nil
            if sq ~= nil then rec, body = RT.newPerson(sq) end
            if body == nil then return done(c, "COPY TEST NOT RUN: no room for three more") end
            c.made[#c.made + 1] = rec.id
            rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, {}
            for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
            RT.standBy(rec.id)
            for _ = 1, 4 do HN.Grudge.deed(rec, HN.Grudge.key(player), "saved") end
            House.withYou(rec, player, House.here(rec, player), "love")
        end
        step()
    end)
end

return CT
