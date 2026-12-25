-- HN_ScoutTest.lua (v0.3.8): the one-press test of a scouting trip (test window, Routes page;
-- HN_Scout). Debug tool: a player never runs this. God mode on for it, Invisible off or on.
--
-- Scout test. Two friends with bats. Three zombies are put out where the trip leads (on foot, after
-- nobody); every second time none are. You say "scout ahead", the way that has the most ground.
--   1. One goes, the other stays.
--   2. They get out to within ten tiles of where they were sent, or say why not.
--   3. They come back to you by themselves (you walk a little way off meanwhile), not lost.
--   4. They tell; with the zombies they walked by in it.
--  * PASS: all four. FAIL: which. NOT RUN: no ground for a trip here.
--
-- Call rate: on command only; a look every half second for at most five minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body, Scout, Carry, Order = HN.RT, HN.Store, HN.Party, HN.Body, HN.Scout, HN.Carry, HN.Order
local PT = HN.PeopleTest

local ST = {}
HN.ScoutTest = ST
ST.MOST_S = 330
ST.n = 0

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
    HN.tryOnce("scouttest.back", function()
        ISTimedActionQueue.clear(c.player)
        for i = 1, #c.zeds do local z = c.zeds[i] if not z:isDead() and z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        c.player:setGodMod(c.god)
        c.player:teleportTo(c.x0, c.y0, c.z)
    end)
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "scout" then return end
    local now, p = HN.now(), c.player
    local function fail(text) shot("scout_fail") return done(c, "SCOUT TEST FAIL: " .. text) end
    local function again() RT.after(0.5, step) end
    if now - c.start > ST.MOST_S * 1000 then return fail("still at step " .. c.n .. ", " .. HN.round(c.far) .. " tiles out at most") end
    for i = 1, 2 do if RT.bodies[c.made[i]] == nil then return fail(Store.get(c.made[i]) == nil and "one of them died" or "one of them left the ground the game has loaded") end end
    if c.n == 0 then
        if now - c.start < 4000 then return again() end
        for k = -1, ST.n - 2 * math.floor(ST.n / 2) == 1 and 1 or -2 do
            local sq = Body.findFreeSquare(math.floor(c.tx - c.dx * 8 - c.dy * k * 3), math.floor(c.ty - c.dy * 8 + c.dx * k * 3), 0, 0, 3)
            if sq ~= nil then c.zeds[#c.zeds + 1] = createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) end
        end
        p:faceLocationF(p:getX() + c.dx * 5, p:getY() + c.dy * 5)
        Order.give(HN.Grudge.key(p), p, "ahead", "word", c.dx, c.dy)
        c.gave = now
    elseif c.n == 1 then
        local who, n = nil, 0
        for i = 1, 2 do if Scout.away(RT.walkState(c.made[i])) then who, n = c.made[i], n + 1 end end
        if n > 1 then return fail("both went") end
        if who == nil then
            if now - c.gave > 9000 and not c.twice then c.twice = true Order.give(HN.Grudge.key(p), p, "ahead", "shout", c.dx, c.dy) end
            if now - c.gave > 20000 then return fail("nobody went: " .. tostring((Order.last[c.made[1]] or {}).what) .. " " .. tostring((Order.last[c.made[1]] or {}).why)) end
            return again()
        end
        c.who, c.at = who, now
        c.trip = RT.walkState(who).ord.trip
    elseif c.n == 2 then
        local b, st = RT.bodies[c.who], RT.walkState(c.who)
        local d = math.sqrt(HN.dist2(b:getX(), b:getY(), c.trip.hx, c.trip.hy))
        c.far = math.max(c.far, d)
        if d > 20 and not c.moved then -- (you go a little way off, to one side)
            c.moved = true
            local sq = Body.findFreeSquare(math.floor(c.trip.hx - c.dy * 12), math.floor(c.trip.hy + c.dx * 12), 0, 0, 3)
            if sq ~= nil then ISTimedActionQueue.clear(p) ISTimedActionQueue.add(ISWalkToTimedAction:new(p, sq)) end
        end
        if st.ord ~= nil and st.ord.phase == "look" and not c.pic then c.pic = now HN.log("scout test: looking round, " .. HN.round(d) .. " tiles out") end
        if Store.get(c.who).party == nil or Store.get(c.who).party.lost ~= nil then return fail("they lost you on the way back (" .. HN.round(c.far) .. " tiles out at most)") end
        if Scout.away(st) or st.scout ~= nil and st.scout.lines == nil then return again() end
        if c.trip.told == nil then return fail("back, and nothing told (" .. tostring(c.trip.why) .. ", " .. HN.round(c.far) .. " tiles out at most)") end
        c.tells = now
        shot("scout1")
    elseif c.n == 3 then
        if RT.walkState(c.who).scout ~= nil and now - c.tells < 20000 then return again() end
        local n, mine = 0, 0
        for z in pairs(c.trip.seen) do n = n + 1 for i = 1, #c.zeds do if c.zeds[i] == z then mine = mine + 1 end end end
        c.did[#c.did + 1] = HN.round(c.far) .. " of " .. c.trip.far .. " tiles out, back and telling after " .. HN.round((c.tells - c.at) / 1000) .. " s; " .. (c.trip.why ~= nil and "turned back: " .. c.trip.why .. "; " or "") .. n .. " zombies seen, " .. mine .. " of the " .. #c.zeds .. " put there; " .. (c.trip.kinds ~= nil and #c.trip.kinds or 0) .. " kinds of buildings"
        if c.trip.why == nil and c.far < c.trip.far - 10 then return fail("they turned round too soon, and did not say why") end
        if c.trip.why == nil and mine == 0 and #c.zeds > 0 then return fail("they walked by three zombies and told of none") end
        return done(c, "SCOUT TEST PASS")
    end
    c.n = c.n + 1
    again()
end

function ST.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Scout test: a test is already running") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local best = nil
    for _, w in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
        local t = Scout.plan("nobody", x + 0.5, y + 0.5, z, w[1], w[2], 1)
        if t ~= nil and (best == nil or t.far > best.far) then best = t end
    end
    if best == nil then return RT.say(player, "Scout test NOT RUN: no ground for a trip here") end
    local c = { kind0 = "scout", player = player, made = {}, did = {}, zeds = {}, n = 0, far = 0, start = HN.now(), x0 = player:getX(), y0 = player:getY(), z = z,
        dx = best.dx, dy = best.dy, tx = best.spots[1][1], ty = best.spots[1][2], god = player:isGodMod(), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    local who = HN.Grudge.key(player)
    for i = 1, 2 do
        local sq = Body.findFreeSquare(x, y, z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) Party.testing = false return RT.say(player, "Scout test NOT RUN: no room for two people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 60, kindness = 55, caution = 45, loner = 45, nerve = 75, temper = 50, pride = 40, honesty = 50, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        Carry.touch(rec)
        Carry.put(rec, Carry.read(instanceItem("Base.BaseballBat")))
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        for _ = 1, 3 do HN.Grudge.deed(rec, who, "saved") end
        Party.join(rec, who, "love")
    end
    player:setGodMod(true)
    ST.n = ST.n + 1
    RT.talkTesting = c
    RT.say(player, "Scout test: hands off the keys; one of them goes to look ahead. Up to five minutes")
    RT.after(0.5, step)
end

return ST
