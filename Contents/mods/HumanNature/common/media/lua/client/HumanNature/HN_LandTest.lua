-- HN_LandTest.lua (land-and-graves-plan.md): one-press tests for clearing the land and burying the
-- dead (test window, Routes page). Debug tool: a player never runs this. By day, stand in a house with
-- grass round it; God mode and Invisible on.
--
-- Clearing test: two people with bats live in this house; three zombies are put out on the land. PASS: they
--   go out by themselves, kill them, and come back without being called.
-- Burying test: two people who are close, one with a shovel. The other dies outside. PASS: a real grave, the
--   body in it, filled in, and the bat beside it.
-- Fire test: ONLY IN A WORLD YOU CAN LOSE (it lights a real fire). Two people, one with petrol and a lighter, one
--   with two buckets of water; four dead zombies on the land. PASS: piled on one square, watch at their post
--   before it is lit, a spark beside it put out by the watch, everything out, no survivor hurt.
--   NOT RUN: no house, no day, no ground.
--
-- Call rate: on command only; a look once a second for at most LandTest.MOST_S seconds.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Bury"
require "HumanNature/HN_Pyre"

local HN = HumanNature
local RT, Store, Carry, Body, Places, Cull, Bury, Pyre = HN.RT, HN.Store, HN.Carry, HN.Body, HN.Places, HN.Cull, HN.Bury, HN.Pyre

local LT = {}
HN.LandTest = LT
LT.MOST_S = 420
if HN.Auto ~= nil then for _, k in ipairs({ "landClear", "landBury", "landFire" }) do HN.Auto.LONG[k] = LT.MOST_S + 20 end end
local busy = RT.testBusy
RT.testBusy = function() return LT.running ~= nil or busy() end -- (the self-running tests wait for it)

local function finish(c, text)
    for i = 1, #c.zeds do
        local z = c.zeds[i]
        HN.tryOnce("landtest.zeds", function() if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end)
    end
    Bury.CALM, Pyre.FRESH = c.calm, c.fresh
    HN.tryOnce("landtest.fire", Pyre.out, c.b, "the test is over")
    RT.dropPeople(c.made)
    LT.running = nil
    HN.Weather.ON = c.weather
    RT.say(c.player, c.title .. " " .. text)
end
-- look(c) once a second: words when it is over.
local function scene(c, look)
    c.start = HN.now()
    local function again()
        for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(r, k, 0) end end end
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
    local c = { player = player, title = title, made = {}, zeds = {}, x = x, y = y, z = z, b = b, calm = Bury.CALM, fresh = Pyre.FRESH, weather = HN.Weather.ON }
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
    HN.Weather.ON = false -- (or they go in out of the cold half way)
    return c
end

function LT.clear(player)
    local c = begin(player, "CLEARING TEST", 2)
    if c == nil then return end
    c.at = "nobody finished what they went out for"
    local out, killed, gone = Cull.count.out, Cull.count.killed, {}
    RT.say(c.player, "Clearing test: hands off the keys, up to seven minutes")
    RT.after(6, function() -- (both have taken their bat in hand by then)
    for i = 1, 3 do
        local sq = outside(c.x, c.y, 12, 18)
        local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
        if z ~= nil then c.zeds[#c.zeds + 1] = z c.sx, c.sy = sq:getX(), sq:getY() end
    end
    if #c.zeds < 3 or Store.get(c.made[1]) == nil then return finish(c, "NOT RUN: no open ground round this house") end
    Cull.out[c.b], Cull.land[c.b] = nil, { n = 3, x = c.sx, y = c.sy, at = Places.now(), nAt = Places.now(), who = { [c.made[1]] = true, [c.made[2]] = true } }
    HN.Goals.news(c.made[1]) HN.Goals.news(c.made[2])
    scene(c, function()
        local left = 0
        -- (once dead, always dead: the game uses the same object again for another zombie)
        for i = 1, #c.zeds do if c.zeds[i]:isDead() then gone[i] = true end if not gone[i] then left = left + 1 end end
        left = math.min(left, math.max(0, 3 - (Cull.count.killed - killed)))
        if Cull.count.out > out then c.at = "they went out, but " .. left .. " of 3 still stand" end
        for i = 1, 2 do if Store.get(c.made[i]) == nil then return "FAIL: one of them died; " .. left .. " of 3 still stand" end end
        if Cull.count.out > out and left == 0 and Cull.out[c.b] == nil then return "PASS: all three are dead and they are done (" .. math.floor((HN.now() - c.start) / 1000) .. " s)" end
        return nil
    end)
    end)
end

function LT.bury(player)
    local c = begin(player, "BURYING TEST", 2)
    if c == nil then return end
    local a, d = Store.get(c.made[1]), Store.get(c.made[2])
    local sq = outside(c.x, c.y, 9, 16)
    if sq == nil then return finish(c, "NOT RUN: no open ground round this house") end
    Bury.CALM = 8 -- (game minutes: the body is on the ground by then)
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

local function full(type, fluid, l)
    local it = instanceItem(type)
    local fc = it ~= nil and it:getFluidContainer() or nil
    if fc == nil then return nil end
    fc:Empty()
    fc:addFluid(fluid, math.min(l, fc:getCapacity()))
    return Carry.read(it)
end
function LT.pyre(player)
    local c = begin(player, "FIRE TEST", 2)
    if c == nil then return end
    local a, w = Store.get(c.made[1]), Store.get(c.made[2])
    local can, pail = full("Base.PetrolCan", FluidType.Petrol, 2), full("Base.Bucket", FluidType.Water, 5)
    if can == nil or pail == nil or can.ft ~= "Petrol" or pail.ft ~= "Water" then return finish(c, "FAIL: no petrol can or bucket to give them (" .. tostring(can and can.ft) .. ", " .. tostring(pail and pail.ft) .. ")") end
    Carry.put(a, can) Carry.put(a, Carry.read(instanceItem("Base.Lighter")))
    Carry.put(w, pail) Carry.put(w, full("Base.Bucket", FluidType.Water, 5))
    if Pyre.petrol(a) == nil or HN.Fire.means(a).light == nil or Pyre.water(w) < 2 then return finish(c, "FAIL: petrol, light or water is not known for what it is") end
    Pyre.FRESH = 0
    Store.houses("pyres")[c.b], Pyre.seen[c.b], Pyre.watch[c.b], Pyre.lost[c.b] = nil, nil, nil, nil
    local n = 0
    for _ = 1, 6 do
        local sq = outside(c.x, c.y, 12, 18)
        local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
        if z ~= nil then z:Kill(nil) n = n + 1 end -- (createRandomDeadBody makes a dead PERSON: those they leave lying)
    end
    c.zeds = {}
    if n < 4 then return finish(c, "NOT RUN: no open ground round this house") end
    c.at = "the bodies were never seen"
    RT.say(c.player, "Fire test: hands off the keys, up to seven minutes")
    local lit, spark, sparked, shots = Pyre.count.lit, nil, false, 0
    local doused = Pyre.count.doused
    scene(c, function()
        for i = 1, 2 do if Store.get(c.made[i]) == nil then return "FAIL: one of them died; " .. c.at end end
        local p, s, wt = Store.houses("pyres")[c.b], Pyre.seen[c.b], Pyre.watch[c.b]
        if s ~= nil and s.at ~= nil and #s.list > 0 and c.at == "the bodies were never seen" then c.at = "the bodies were seen, nobody carried one" end
        for i = 1, 2 do
            local r = Store.get(c.made[i])
            local why = Pyre.wait(r, RT.walkState(r.id), Places.now(), r.x, r.y) or "free to burn it"
            if c["w" .. i] ~= why then
                c["w" .. i] = why
                HN.log("fire test: " .. Store.fullName(r) .. ": " .. why .. " (pile " .. tostring(p ~= nil and p.n) .. ", list " .. tostring(s ~= nil and #s.list) .. ", health " .. math.floor(HN.Health.overall(r)) .. ", limp " .. tostring(HN.Health.walkInjury(r)) .. ", water " .. math.floor(Pyre.water(r) * 10) / 10 .. ")")
            end
        end
        if p == nil then return nil end
        if p.x ~= nil and p.lit == nil then
            local _, why = Pyre.safe(p.x, p.y)
            if c.safe ~= (why or "safe") then c.safe = why or "safe" HN.log("fire test: the place " .. p.x .. "," .. p.y .. ": " .. c.safe) end
        end
        if p.x == nil then
            local n, floors, all = {}, {}, 0
            for dx = -24, 24 do
                for dy = -24, 24 do
                    local s2 = getCell():getGridSquare(c.x + dx, c.y + dy, 0)
                    if s2 ~= nil then
                        all = all + 1
                        local why = Pyre.why(s2) or "good"
                        n[why] = (n[why] or 0) + 1
                        local f = s2:getFloor()
                        local t = f ~= nil and tostring(f:getTextureName()) or "none"
                        if why == "floor" then floors[t] = (floors[t] or 0) + 1 end
                    end
                end
            end
            local l = {}
            for k, v in pairs(n) do l[#l + 1] = k .. " " .. v end
            for k, v in pairs(floors) do if v >= 25 then l[#l + 1] = k .. " " .. v end end
            HN.log("fire test: of " .. all .. " squares: " .. table.concat(l, ", "))
            return "NOT RUN: no safe place for a fire round this house"
        end
        if (p.n or 0) > 0 and p.lit == nil and Pyre.count.lit == lit then c.at = p.n .. " on the pile, never lit" end
        if p.lit ~= nil then
            c.at = "it was lit, but it did not end well"
            if wt == nil or not wt.ready then return "FAIL: lit with nobody standing by" end
            if shots < 2 and HN.Auto ~= nil and HN.Auto.run ~= nil then shots = shots + 1 getCore():TakeFullScreenshot("HN_pyre" .. shots .. ".png") end
            if not sparked then -- (a spark, two squares off)
                sparked = true
                if HN.Auto ~= nil and HN.Auto.run ~= nil then c.player:teleportTo(p.x + 7.5, p.y + 7.5, 0) end -- (for the pictures)
                spark = getCell():getGridSquare(p.x + 2, p.y, 0)
                if spark ~= nil then IsoFireManager.StartFire(getCell(), spark, true, 40, 400) end
            end
            return nil
        end
        if Pyre.count.lit > lit then
            local inn, out = Pyre.look({ x = p.x, y = p.y })
            if inn + #out > 0 then return "FAIL: " .. #out .. " squares still burn" end
            for i = 1, 2 do local r = Store.get(c.made[i]) if HN.Health.overall(r) < 95 then return "FAIL: " .. Store.fullName(r) .. " was hurt" end end
            return "PASS: piled, burnt and seen out (" .. math.floor((HN.now() - c.start) / 1000) .. " s); put out beside it: " .. (Pyre.count.doused - doused) .. ", still on the pile: " .. (p.n or 0)
        end
        return nil
    end)
end

return LT
