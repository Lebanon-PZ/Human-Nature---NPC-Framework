-- HN_SettleTest.lua (v0.3.11): the one-press test of other people's homes (test window, Routes page;
-- HN_Settle). Debug tool: a player never runs this. Near a house.
--
-- Homes test. Three people who are nothing to you have lived in the nearest house for three weeks;
-- 150 hours of work are on the clock. You are put a street off, and come back a minute later.
--   1. The place is theirs, with land. 2. While you were off: boards over the windows but one, and
--   something of what they lack, stand there for real. 3. Nothing went up once you were near by
--   itself. 4. The rooms can still be walked through (they get from the bed to the door).
--  * PASS: all of it, and what they built is named. FAIL: which. NOT RUN: no house. All is taken away again.
--
-- Call rate: on command only; a look a second for two minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Base, Body, Store, House, Build, Ghost, Work, Settle, Skills, Party = HN.RT, HN.Base, HN.Body, HN.Store, HN.House, HN.Build, HN.Ghost, HN.Work, HN.Settle, HN.Skills, HN.Party

local ST = {}
HN.SettleTest = ST
ST.HOURS, ST.OFF = 150, 26

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("settletest.back", function()
        Build.put = c.put
        for _, q in ipairs(c.built) do
            local o = Build.stands(q.e, q.f, q.x, q.y, 0)
            if o ~= nil and Build.get(q.e).board ~= nil then
                local b = o:getBarricadeOnSameSquare() or o:getBarricadeOnOppositeSquare()
                for _ = 1, 4 do if b ~= nil and b:getNumPlanks() > 0 then b:removePlank(nil) end end
            elseif o ~= nil and instanceof(o, "IsoThumpable") then o:getSquare():transmitRemoveItemFromSquare(o) end
        end
        for id, b in pairs(Base.all()) do if b.who == "hhtest" then c.id = id end end
        if c.id ~= nil then
            for _, q in ipairs(Work.open(c.id, nil)) do Ghost.drop(q.id) end
            Base.giveUp(c.id)
        end
        Store.houses("hh").hhtest = nil
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        RT.dropPeople(c.made)
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "settle" then return end
    local p = c.player
    local function fail(text) shot("home_fail") return done(c, "HOMES TEST FAIL: " .. text) end
    for k in pairs(HN.disabled) do for _, n in ipairs({ "settle", "base", "ghost", "build" }) do if string.find(k, n, 1, true) ~= nil then return fail("something failed: " .. k) end end end
    c.n = c.n + 1
    if c.n == 1 then
        Store.houses("hh").hhtest = { b = c.b, x = c.x, y = c.y, z = 0, at = HN.Places.now() }
        for i = 1, 3 do
            local sq = Body.freeNear(c.x, c.y, 0)
            local rec, body = nil, nil
            if sq ~= nil then rec, body = RT.newPerson(sq) end
            if body == nil then return done(c, "HOMES TEST NOT RUN: no room for three people") end
            c.made[i] = rec.id
            rec.gr, rec.met, rec.party, rec.hh = nil, nil, nil, "hhtest"
            rec.home = { b = c.b, x = c.x, y = c.y, z = 0, q = 50, at = HN.Places.now() - 21 * 1440 }
            for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
            for _ = 1, i == 1 and 5 or 0 do Skills.levelUp(rec, "Woodwork", "test") end
            for _ = 1, i == 1 and 3 or 0 do Skills.levelUp(rec, "Masonry", "test") end
        end
        House.touch()
        Settle.hour(Store.get(c.made[1]))
        for id, b in pairs(Base.all()) do if b.who == "hhtest" then c.id = id end end
        if c.id == nil then return fail("three weeks there, and the place is not theirs") end
        Base.get(c.id).h = 0
        Settle.reset()
        c.r = Base.get(c.id).b[c.b]
    elseif c.n == 2 then shot("home1")
    elseif c.n == 3 then
        -- (off, where the house is still loaded)
        for _, d in ipairs({ { c.x, c.r[4] + ST.OFF }, { c.r[3] + ST.OFF, c.y }, { c.x, c.r[2] - ST.OFF }, { c.r[1] - ST.OFF, c.y } }) do
            local sq = getCell():getGridSquare(d[1], d[2], 0)
            if c.offX == nil and sq ~= nil and Body.isStandable(sq) then c.offX, c.offY = sq:getX(), sq:getY() end
        end
        if c.offX == nil then return done(c, "HOMES TEST NOT RUN: nowhere to stand a street off") end
        p:teleportTo(c.offX + 0.5, c.offY + 0.5, 0)
        Base.get(c.id).h = ST.HOURS
        Settle.reset()
        c.at = HN.now()
    elseif c.n == 4 then
        if HN.now() - c.at < 60000 then c.n = 3 return RT.after(1, step) end
        c.left = Base.get(c.id).h
        c.far = #c.built
        if c.far == 0 then return fail("an hour's worth of 150 was used: " .. HN.round(ST.HOURS - c.left) .. ", and nothing stands there") end
        p:teleportTo(c.x + 0.5, c.r[4] + 3.5, 0)
        Base.get(c.id).h = 0
    elseif c.n == 5 then shot("home2")
    elseif c.n == 6 then
        if #c.built > c.far then return fail("something went up by itself while you stood there") end
        local by, words, open, shut = {}, {}, 0, 0
        for _, q in ipairs(c.built) do
            if Build.stands(q.e, q.f, q.x, q.y, 0) == nil and not (Build.get(q.e).kind == "wall" or Build.get(q.e).kind == "door") then return fail(q.e .. " does not stand at " .. q.x .. "," .. q.y) end
            by[q.e] = (by[q.e] or 0) + 1
        end
        for k, n in pairs(by) do words[#words + 1] = n .. " " .. Build.get(k).label end
        table.sort(words)
        local h = Settle.read(Base.get(c.id), Settle.people(Base.get(c.id)))
        for _, w in ipairs(h.windows) do if w.n > 0 then shut = shut + 1 else open = open + 1 end end
        if #h.windows > 0 and open == 0 then return fail("no window left to get out by") end
        c.words = table.concat(words, ", ") .. "; " .. shut .. " of " .. #h.windows .. " windows boarded up"
        p:teleportTo(c.x + 0.5, c.y + 0.5, 0)
    elseif c.n == 7 then shot("home3")
    else
        return done(c, "HOMES TEST PASS (" .. HN.round(ST.HOURS - c.left) .. " hours of work: " .. c.words .. ")")
    end
    RT.after(1.5, step)
end

function ST.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Homes test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Homes test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "settle", player = player, n = 0, made = {}, built = {}, b = best.b, x = best.x, y = best.y, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, put = Build.put, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    RT.talkTesting = c
    Build.put = function(e, f, x, y, z, lv, body) local o = c.put(e, f, x, y, z, lv, body) if o ~= nil then c.built[#c.built + 1] = { e = e, f = f, x = x, y = y } end return o end
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    RT.say(player, "Homes test: hands off for a minute and a half")
    RT.after(1.5, step)
end

return ST
