-- HN_LandTest.lua (land-and-graves-plan.md): one-press tests for clearing the land and burying the
-- dead (test window, Routes page). Debug tool: a player never runs this. By day, stand in a house with
-- grass round it; God mode and Invisible on.
--
-- Clearing test: two people with bats live in this house; three zombies are put out on the land. PASS: they
--   go out by themselves, kill them, and come back without being called.
-- Burying test: two people who are close, one with a shovel. The other dies outside. PASS: a real grave, the
--   body in it, filled in, and the bat beside it.
--   NOT RUN: no house, no day, no ground.
--
-- Call rate: on command only; a look once a second for at most LandTest.MOST_S seconds.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Bury"

local HN = HumanNature
local RT, Store, Carry, Body, Places, Cull, Bury = HN.RT, HN.Store, HN.Carry, HN.Body, HN.Places, HN.Cull, HN.Bury

local LT = {}
HN.LandTest = LT
LT.MOST_S = 420

local function finish(c, text)
    for i = 1, #c.zeds do
        local z = c.zeds[i]
        HN.tryOnce("landtest.zeds", function() if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end)
    end
    Bury.CALM = c.calm
    RT.dropPeople(c.made)
    LT.running = nil
    RT.say(c.player, c.title .. " " .. text)
end
-- look(c) once a second: words when it is over.
local function scene(c, look)
    c.start = HN.now()
    local function again()
        local text = look(c)
        if text ~= nil then return finish(c, text) end
        if HN.now() - c.start > LT.MOST_S * 1000 then return finish(c, "FAIL: " .. (c.at or "nothing happened")) end
        RT.after(1, again)
    end
    RT.after(1, again)
end
local function outside(cx, cy, from, to)
    for _ = 1, 40 do
        local sq = Body.findFreeSquare(cx, cy, 0, from, to)
        if sq ~= nil and sq:isOutside() then return sq end
    end
    return nil
end
-- The house you stand in, and n people who live there.
local function begin(player, title, n)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    local function no(why) RT.say(player, title .. " NOT RUN: " .. why) return nil end
    if LT.running ~= nil or RT.testBusy() then return no("a test is already running") end
    local h = HN.hourOfDay()
    if h < 8 or h > 17 then return no("it wants daylight") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local _, b = Places.buildingOf(player:getCurrentSquare())
    if b == nil then return no("stand in a house") end
    local c = { player = player, title = title, made = {}, zeds = {}, x = x, y = y, z = z, b = b, calm = Bury.CALM }
    for i = 1, n do
        local sq = Body.findFreeSquare(x, y, z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) return no("no room for people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 60, kindness = 60, caution = 30, loner = 45, nerve = 85, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.gr, rec.met, rec.party, rec.inv, rec.tr, rec.gNo, rec.gone = nil, nil, nil, nil, nil, {}, nil, nil
        rec.home = { b = b, x = sq:getX(), y = sq:getY(), z = z, q = 30, at = Places.now() }
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
    end
    LT.running = title
    return c
end

function LT.clear(player)
    local c = begin(player, "CLEARING TEST", 2)
    if c == nil then return end
    for i = 1, 3 do
        local sq = outside(c.x, c.y, 12, 18)
        local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
        if z ~= nil then c.zeds[#c.zeds + 1] = z c.sx, c.sy = sq:getX(), sq:getY() end
    end
    if #c.zeds < 3 then return finish(c, "NOT RUN: no open ground round this house") end
    Cull.out[c.b], Cull.land[c.b] = nil, { n = 3, x = c.sx, y = c.sy, at = Places.now(), who = { [c.made[1]] = true, [c.made[2]] = true } }
    HN.Goals.news(c.made[1]) HN.Goals.news(c.made[2])
    local out = Cull.count.out
    c.at = "nobody went out"
    RT.say(c.player, "Clearing test: hands off the keys, up to seven minutes")
    scene(c, function()
        local left = 0
        for i = 1, #c.zeds do if not c.zeds[i]:isDead() then left = left + 1 end end
        if Cull.count.out > out then c.at = "they went out, but " .. left .. " of 3 still stand" end
        for i = 1, 2 do if Store.get(c.made[i]) == nil then return "FAIL: one of them died; " .. left .. " of 3 still stand" end end
        if Cull.count.out > out and left == 0 and Cull.out[c.b] == nil then return "PASS: all three are dead and they are done (" .. math.floor((HN.now() - c.start) / 1000) .. " s)" end
        return nil
    end)
end

function LT.bury(player)
    local c = begin(player, "BURYING TEST", 2)
    if c == nil then return end
    local a, d = Store.get(c.made[1]), Store.get(c.made[2])
    local sq = outside(c.x, c.y, 9, 16)
    if sq == nil then return finish(c, "NOT RUN: no open ground round this house") end
    Bury.CALM = 0
    Carry.put(a, Carry.read(instanceItem("Base.Shovel")))
    local body = RT.bodies[d.id]
    body:setX(sq:getX() + 0.5) body:setY(sq:getY() + 0.5) body:setZ(0)
    body:setLastX(sq:getX() + 0.5) body:setLastY(sq:getY() + 0.5)
    local dn, did = Store.fullName(d), d.id
    c.at = "nobody came for the body"
    RT.say(c.player, "Burying test: hands off the keys, up to seven minutes")
    RT.after(3, function()
        if Store.get(did) == nil or RT.bodies[did] == nil then return end
        a.gone = { { id = did, name = dn, at = Places.now(), close = true } }
        RT.die(Store.get(did), "in a test")
        HN.Goals.news(a.id)
    end)
    local dug, held = Bury.count.dug, false
    scene(c, function()
        if Store.get(a.id) == nil then return "FAIL: the other one died" end
        if RT.bodies[a.id] == nil then return "NOT RUN: they left the ground the game has loaded" end
        if Bury.count.dug > dug then c.at = "a grave was dug, but nobody lies in it" end
        if Bury.drag[a.id] ~= nil then held = true end
        for _, g in ipairs(Bury.graves()) do
            if g.name == dn then
                local h1, h2 = Bury.squares(g)
                local g1, g2 = Bury.half(h1), Bury.half(h2)
                if g1 == nil or g2 == nil then return "FAIL: the grave is not there" end
                if g1:getModData()["corpses"] ~= 1 or not ISEmptyGraves.isGraveFilledIn(g1) or not ISEmptyGraves.isGraveFilledIn(g2) then return "FAIL: the grave is empty or open" end
                if not held then return "FAIL: the body was never carried" end
                for dx = -25, 25 do
                    for dy = -25, 25 do
                        local s = getCell():getGridSquare(c.x + dx, c.y + dy, 0)
                        local l = s ~= nil and s:getDeadBodys() or nil
                        for i = 0, l ~= nil and l:size() - 1 or -1 do
                            if l:get(i):hasModData() and l:get(i):getModData().HNDead == did then return "FAIL: their body still lies at " .. s:getX() .. "," .. s:getY() end
                        end
                    end
                end
                if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_grave.png") end
                return "PASS: " .. dn .. " lies in a grave at " .. g.x .. "," .. g.y .. " (" .. math.floor((HN.now() - c.start) / 1000) .. " s)"
            end
        end
        return nil
    end)
end

return LT
