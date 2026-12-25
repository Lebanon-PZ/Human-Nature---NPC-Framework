-- HN_BuildTest.lua (v0.3.10): the one-press test of ghosts and of building them (test window, Routes
-- page; HN_Build, HN_Ghost, HN_Work, HN_BaseMode). Debug tool: a player never runs this. Near a house.
--
-- Build test. The nearest house is your base, one person lives there who knows carpentry. Planks,
-- nails and a hammer lie on the ground. The base mode is opened (a picture). A piece of wall, a
-- floor, a crate and a door frame are planned beside the house (a picture).
--   1. The game's list is read, over 80 things, none failed. 2. The wall is planned as frame and wall.
--   3. Within three minutes all of it stands, built by them, the ghosts are gone, planks are used up.
--   4. The wall is in the way, the crate can hold something. (a picture)
--   5. "Build it myself": with logs and rags in your pockets you put up a log wall.
--  * PASS: all of it. FAIL: which. NOT RUN: no house or no room for it. All is taken away again.
--
-- Call rate: on command only; a look a second for four minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Base, BU, Places, Body, Store, Party, House, Build, Ghost, Work, Carry, Skills = HN.RT, HN.Base, HN.BaseMode, HN.Places, HN.Body, HN.Store, HN.Party, HN.House, HN.Build, HN.Ghost, HN.Work, HN.Carry, HN.Skills

local BT = {}
HN.BuildTest = BT
BT.MOST_S = 240
BT.WANT = { { "WoodenWallLvl1", "n" }, { "WoodFloorLvl1", nil }, { "Wood_Crate_Lvl1", nil }, { "WoodDoorFrameLvl1", "w" } }

-- Every one of this type on the ground of the base. take: and they are taken away.
local function lying(c, t, take)
    local n, a = 0, c.area
    for x = a[1], a[3] do for y = a[2], a[4] do
        local sq = getCell():getGridSquare(x, y, 0)
        local w = sq ~= nil and sq:getWorldObjects() or nil
        for i = w ~= nil and w:size() - 1 or -1, 0, -1 do
            local o = w:get(i)
            if o:getItem() ~= nil and o:getItem():getFullType() == t then
                n = n + 1
                if take then sq:transmitRemoveItemFromSquare(o) o:removeFromWorld() o:removeFromSquare() end
            end
        end
    end end
    return n
end
local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("buildtest.back", function()
        BU.close()
        BU.building, BU.at = false, nil
        for _, it in ipairs(c.mine) do if it ~= nil and c.player:getInventory():contains(it) then c.player:getInventory():Remove(it) end end
        for id in pairs(c.before) do c.before[id] = nil end
        for _, q in ipairs(c.plans) do Ghost.drop(q.id) end
        for _, q in ipairs(c.plans) do
            local o = Build.stands(q.e, q.f, q.x, q.y, 0)
            if o ~= nil and instanceof(o, "IsoThumpable") then
                local sq = o:getSquare()
                sq:transmitRemoveItemFromSquare(o)
                if q.floor ~= nil and sq:getFloor() == nil then sq:addFloor(q.floor) end
            end
        end
        if c.area ~= nil then for _, t in ipairs({ "Base.Plank", "Base.Nails", "Base.Hammer" }) do lying(c, t, true) end end
        for _, w in ipairs(c.items) do if w:getSquare() ~= nil and w:getSquare():getWorldObjects():contains(w) then w:getSquare():transmitRemoveItemFromSquare(w) w:removeFromWorld() w:removeFromSquare() end end
        Base.giveUp(c.id)
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Work.DAY = false, c.walkUp, c.chatOn, c.stanceOn, c.day
        RT.dropPeople(c.made)
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do for _, n in ipairs({ "base", "ghost", "work", "build" }) do if string.find(k, n, 1, true) ~= nil then return k end end end return nil end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "build" then return end
    local p, now = c.player, HN.now()
    local function fail(text) shot("build_fail") return done(c, "BUILD TEST FAIL: " .. text) end
    if failed() ~= nil then return fail("something failed: " .. failed()) end
    if c.n == 0 then
        local things, list = Build.all()
        if #list < 80 or Build.bad ~= nil then return fail("the list of what can be built: " .. #list .. " things, " .. tostring(Build.bad)) end
        c.list = #list
        BU.tab, BU.kind = "build", "box"
        BU.open()
    elseif c.n == 1 then shot("build1")
        c.whole = #HN.Module.all()
        if c.whole < 30 then return fail("only " .. c.whole .. " whole pieces") end
        for _, m in ipairs(HN.Module.all()) do if m.one.left > 0 then HN.log("whole piece " .. m.key .. ": " .. m.one.left .. " left out") end end
        BU.kind = "whole" BU.go("build")
    elseif c.n == 2 then
        shot("build1w")
    elseif c.n == 3 then
        BU.close()
        -- a free strip of the grounds, five by three
        local a = Base.get(c.id).areas[1]
        for x = a[1], a[3] - 5 do for y = a[2], a[4] - 3 do
            if c.x == nil then
                local ok = true
                for i = 0, 5 do for j = 0, 3 do
                    local sq = getCell():getGridSquare(x + i, y + j, 0)
                    if sq == nil or sq:getRoom() ~= nil or not sq:isFree(false) or HN.Form.room(x + 0.5, y + j + 0.5, 0, 1, 0, 5) < 5 then ok = false break end
                end if not ok then break end end
                if ok then c.x, c.y = x, y end
            end
        end end
        c.area = a
        lying(c, "Base.Plank", true)
        if c.x == nil then return done(c, "BUILD TEST NOT RUN: no free ground beside this house") end
        local spots = { { c.x, c.y + 1 }, { c.x + 1, c.y + 2 }, { c.x + 3, c.y + 1 }, { c.x + 5, c.y + 1 } }
        for i, w in ipairs(BT.WANT) do
            local thing = Build.get(w[1])
            if thing == nil then return fail(w[1] .. " is not in the list") end
            local f = w[2] or Build.turns(thing)[1]
            local id, why = Ghost.plan(HN.Grudge.key(p), w[1], f, spots[i][1], spots[i][2], 0)
            if id == nil then return fail(w[1] .. " can't be planned: " .. tostring(why)) end
        end
        for id, q in pairs(Ghost.all()) do if not c.before[id] then c.plans[#c.plans + 1] = { id = id, e = q.e, f = q.f, x = q.x, y = q.y, floor = getCell():getGridSquare(q.x, q.y, 0):getFloor():getSpriteName() } end end
        if #c.plans ~= 5 then return fail(#c.plans .. " plans, not five (the wall wants its frame)") end
        local sq = getCell():getGridSquare(c.x + 2, c.y, 0)
        for _, w in ipairs({ { "Base.Plank", 14 }, { "Base.Nails", 20 }, { "Base.Hammer", 1 } }) do
            for _ = 1, w[2] do c.items[#c.items + 1] = sq:AddWorldInventoryItem(instanceItem(w[1]), ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0):getWorldItem() end
        end
        p:teleportTo(c.x + 2.5, c.y + 3.5, 0)
    elseif c.n == 4 then
        BU.tab, BU.kind = "build", "wall"
        BU.open()
        BU.place(Build.get("WoodenWallLvl1"))
        BU.x1, BU.y1, BU.padX, BU.padY = c.x, c.y + 3, c.x + 4, c.y + 3
    elseif c.n == 5 then
        shot("build2")
        BU.close()
        for id in pairs(c.before) do c.before[id] = nil end
        local rec = Store.get(c.made[1])
        for _ = 1, 4 do Skills.levelUp(rec, "Woodwork", "test") end
        HN.Goals.news(rec.id)
        c.at = now
    elseif c.n == 6 then
        local left, st = 0, RT.walkState(c.made[1])
        for _, q in ipairs(c.plans) do if Ghost.get(q.id) ~= nil then left = left + 1 end end
        if st.goal ~= nil and st.goal.name == "build" and st.goal.stage == "work" and not c.pic then c.pic = true shot("build3") end
        if left > 0 then
            if now - c.at > 180000 then return fail(left .. " of 5 not built after three minutes; they are at: " .. tostring((st.goal or {}).name) .. " " .. tostring((st.goal or {}).stage) .. ", last: " .. tostring((st.gLast or {}).text)) end
            c.n = 5
        else c.took = HN.round((now - c.at) / 1000) end
    elseif c.n == 7 then
        for _, q in ipairs(c.plans) do
            if q.e ~= "WoodenWallFrame" and Build.stands(q.e, q.f, q.x, q.y, 0) == nil then return fail(q.e .. " is said to be built, and does not stand there") end
        end
        local a, b = getCell():getGridSquare(c.x, c.y + 1, 0), getCell():getGridSquare(c.x, c.y, 0)
        if not a:isBlockedTo(b) then return fail("one can walk through the wall") end
        local crate = Build.stands("Wood_Crate_Lvl1", BT.crate, c.x + 3, c.y + 1, 0) or nil
        for _, q in ipairs(c.plans) do if q.e == "Wood_Crate_Lvl1" then crate = Build.stands(q.e, q.f, q.x, q.y, 0) end end
        if crate == nil or crate:getContainer() == nil then return fail("the crate holds nothing") end
        c.planks = lying(c, "Base.Plank") + Carry.count(Store.get(c.made[1]), "Base.Plank")
        if c.planks ~= 1 then return fail(c.planks .. " planks are left of 14, not one") end
        shot("build4")
        -- 5. and you: a log wall, with what is in your pockets
        for _, w in ipairs({ { "Base.Log", 4 }, { "Base.RippedSheets", 4 } }) do for _ = 1, w[2] do c.mine[#c.mine + 1] = p:getInventory():AddItem(w[1]) end end
        for _, s in ipairs({ { c.x + 4, c.y + 3 }, { c.x + 2, c.y + 3 }, { c.x + 1, c.y + 3 } }) do
            if c.wall == nil then
                c.wall = Ghost.plan(HN.Grudge.key(p), "LogWall", "n", s[1], s[2], 0)
                if c.wall ~= nil then c.plans[#c.plans + 1] = { id = c.wall, e = "LogWall", f = "n", x = s[1], y = s[2] } end
            end
        end
        if c.wall == nil then return fail("no room for a wall of your own") end
        c.at2 = now
        BU.building, BU.at = true, nil
        BU.mine()
    elseif c.n == 8 then
        local q = c.plans[#c.plans]
        if Build.stands(q.e, q.f, q.x, q.y, 0) == nil then
            if now - c.at2 > 45000 or not BU.building and now - c.at2 > 3000 then return fail("you did not build the wall yourself: " .. tostring(BU.building) .. ", " .. tostring(BU.at)) end
            c.n = 7
        else c.took2 = HN.round((now - c.at2) / 1000) shot("build5") end
    else
        return done(c, "BUILD TEST PASS (" .. c.list .. " things in the list; a wall with its frame, a floor, a crate and a door frame built in " .. c.took .. " s by one person, 13 planks used; a log wall by yourself in " .. tostring(c.took2) .. " s)")
    end
    c.n = c.n + 1
    RT.after(1.2, step)
end

function BT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Build test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Build test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "build", player = player, n = 0, made = {}, plans = {}, items = {}, mine = {}, before = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, day = Work.DAY, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Work.DAY = false, true, false, false, false, { 0, 24 }
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    for id in pairs(Ghost.all()) do c.before[id] = true end
    RT.talkTesting = c
    RT.say(player, "Build test: hands off; one of them builds. Up to four minutes")
    RT.after(1.5, function()
        local id, why = Base.here(player)
        c.id = id
        if id == nil then return done(c, "BUILD TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        local sq = Body.findFreeSquare(best.x, best.y, 0, 1, 4)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then return done(c, "BUILD TEST NOT RUN: no room for one more") end
        c.made[1] = rec.id
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, {}
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        for _ = 1, 4 do HN.Grudge.deed(rec, HN.Grudge.key(player), "saved") end
        House.withYou(rec, player, House.here(rec, player), "love")
        step()
    end)
end

return BT
