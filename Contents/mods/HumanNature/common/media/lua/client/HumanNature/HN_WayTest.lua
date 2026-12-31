require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "TimedActions/WalkToTimedAction"

local HN = HumanNature
local RT, Store, Party, Body = HN.RT, HN.Store, HN.Party, HN.Body
local PT = HN.PeopleTest

local WT = {}
HN.WayTest = WT
WT.LONG = 9
WT.HELD = 1

local function one(v) return HN.round(v * 10) / 10 end
local function done(c, text)
    HN.Stance.ON, HN.Sound.on, HN.Form.ON = c.stanceOn, c.soundOn, true
    if HN.WalkUp ~= nil then HN.WalkUp.ON = c.walkUp end
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text)
end
local function walk(c, to)
    ISTimedActionQueue.clear(c.player)
    ISTimedActionQueue.add(ISWalkToTimedAction:new(c.player, to))
    c.to, c.legAt, c.x, c.y, c.stood = to, HN.now(), nil, nil, 0
end
local function row(c)
    for i = 1, #c.made do
        local b, r = RT.bodies[c.made[i]], Store.get(c.made[i])
        if b ~= nil then
            HN.Walk.halt(b, r)
            RT.walkState(r.id).pasideAt = nil
            b:setX(c.row[i][1] + 0.5) b:setY(c.row[i][2] + 0.5) b:setLastX(c.row[i][1] + 0.5) b:setLastY(c.row[i][2] + 0.5)
        end
    end
end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "way" then return end
    local now, p = HN.now(), c.player
    local x, y = p:getX(), p:getY()
    if c.x ~= nil then
        local dt = (now - c.at) / 1000
        if math.sqrt(HN.dist2(x, y, c.x, c.y)) < 0.4 * dt and now - c.legAt > 800 then
            c.stood = c.stood + dt
            c.most = math.max(c.most, c.stood)
        else c.stood = 0 end
    end
    c.x, c.y, c.at = x, y, now
    if HN.dist2(x, y, c.to:getX() + 0.5, c.to:getY() + 0.5) <= 1 then
        c.times[#c.times + 1] = one((now - c.legAt) / 1000)
        if #c.times == 1 then
            row(c)
            walk(c, c.from)
            return RT.after(0.1, step)
        end
        local n = HN.Way.count
        local text = " (there in " .. c.times[1] .. " s, back in " .. c.times[2] .. " s; held up " .. one(c.most) .. " s at most; stepped aside " .. n.aside - c.aside0 .. " times, let you squeeze past " .. n.through - c.through0 .. ")"
        if c.most >= WT.HELD then return done(c, "OUT-OF-MY-WAY TEST FAIL: somebody held you up" .. text) end
        return done(c, "OUT-OF-MY-WAY TEST PASS" .. text)
    end
    if now - c.legAt > 18000 then
        if c.most >= WT.HELD then return done(c, "OUT-OF-MY-WAY TEST FAIL: you never got past them (stood " .. one(c.most) .. " s)") end
        return done(c, "OUT-OF-MY-WAY TEST NOT RUN: you could not be walked there")
    end
    RT.after(0.1, step)
end

function WT.way(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Out-of-my-way test: a test is already running") end
    local px, py, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local dx, dy, x, y = nil, nil, px, py
    for try = 0, 60 do
        if try > 0 then
            local sq = Body.findFreeSquare(px, py, z, 1, 25)
            if sq ~= nil and sq:getRoom() == nil then x, y = sq:getX(), sq:getY() end
        end
        for k = 1, 4 do
            local ax, ay = k == 1 and 1 or k == 2 and -1 or 0, k == 3 and 1 or k == 4 and -1 or 0
            if dx == nil and HN.Form.room(x + 0.5, y + 0.5, z, ax, ay, WT.LONG) >= WT.LONG and HN.Form.room(x + 0.5 + ax * 4, y + 0.5 + ay * 4, z, ay, ax, 2) >= 2 then dx, dy = ax, ay end
        end
        if dx ~= nil then break end
    end
    if dx == nil then return RT.say(player, "Out-of-my-way test NOT RUN: no open row of " .. WT.LONG .. " tiles near you") end
    local cell = getCell()
    if x ~= px or y ~= py then player:teleportTo(x + 0.5, y + 0.5, z) end
    local c = { kind0 = "way", player = player, made = {}, row = {}, times = {}, most = 0, start = HN.now(), from = cell:getGridSquare(x, y, z),
        stanceOn = HN.Stance.ON, soundOn = HN.Sound.on, walkUp = HN.WalkUp ~= nil and HN.WalkUp.ON, aside0 = HN.Way.count.aside, through0 = HN.Way.count.through }
    for i = 1, 3 do
        local rx, ry = x + dx * (2 + i), y + dy * (2 + i)
        local rec, body = RT.newPerson(cell:getGridSquare(rx, ry, z))
        if body == nil then RT.dropPeople(c.made) return RT.say(player, "Out-of-my-way test NOT RUN: no room for three people") end
        c.made[i], c.row[i] = rec.id, { rx, ry }
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 200000
        HN.Goals.pending[rec.id] = nil
        Party.join(rec, HN.Grudge.key(player), "love")
        rec.party.stay = { x = rx, y = ry, z = z }
        HN.Goals.pending[rec.id] = nil
        body:faceLocationF(x + 0.5, y + 0.5)
    end
    HN.Stance.ON, HN.Sound.on, HN.Form.ON = false, false, false
    if HN.WalkUp ~= nil then HN.WalkUp.ON = false end
    HN.Defend.testHostile = false
    RT.talkTesting = c
    RT.say(player, "Out-of-my-way test: hands off the keys; you are walked through three people and back")
    RT.after(1.5, function()
        if RT.talkTesting ~= c then return end
        walk(c, cell:getGridSquare(x + dx * WT.LONG, y + dy * WT.LONG, z))
        step()
    end)
end

local function openRow(player, z)
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    for try = 0, 60 do
        local sq = nil
        if try > 0 then sq = Body.findFreeSquare(px, py, z, 1, 25) end
        local x, y = sq ~= nil and sq:getX() or px, sq ~= nil and sq:getY() or py
        if try == 0 or sq ~= nil and sq:getRoom() == nil then
            for k = 1, 4 do
                local ax, ay = k == 1 and 1 or k == 2 and -1 or 0, k == 3 and 1 or k == 4 and -1 or 0
                if HN.Form.room(x + 0.5, y + 0.5, z, ax, ay, WT.LONG) >= WT.LONG and HN.Form.room(x + 0.5 + ax * 4, y + 0.5 + ay * 4, z, ay, ax, 2) >= 2 then return x, y, ax, ay end
            end
        end
    end
    return nil
end

local function solidStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "solid" then return end
    local now, p, b = HN.now(), c.player, RT.bodies[c.made[1]]
    if b == nil then return done(c, "SOLID TEST NOT RUN: they are gone") end
    local x, y = p:getX(), p:getY()
    c.near = math.min(c.near, math.sqrt(HN.dist2(x, y, b:getX(), b:getY())))
    local held, let = HN.Block.held - c.held0, HN.Way.count.through - c.through0
    local text = " (nearest " .. HN.round(c.near * 100) / 100 .. " tiles, stopped by them on " .. held .. " frames, let by " .. let .. " times, " .. one((now - c.legAt) / 1000) .. " s)"
    local mine = (x - b:getX()) * c.dx + (y - b:getY()) * c.dy
    if mine > 0.7 then
        if held > 0 then return done(c, "SOLID TEST PASS: they stopped you, and you got by" .. text) end
        if c.near < 0.4 then return done(c, "SOLID TEST FAIL: you walked through them" .. text) end
        return done(c, "SOLID TEST NOT RUN: you walked round each other" .. text)
    end
    if now - c.legAt > 18000 then
        if held > 0 then return done(c, "SOLID TEST FAIL: you never got by" .. text) end
        return done(c, "SOLID TEST NOT RUN: you never met" .. text)
    end
    if ISTimedActionQueue.isPlayerDoingAction(p) ~= true then ISTimedActionQueue.add(ISWalkToTimedAction:new(p, c.to)) end
    local rec = Store.get(c.made[1])
    if rec.goalX == nil then HN.Walk.go(b, rec, RT.walkState(rec.id), c.from:getX(), c.from:getY(), c.from:getZ(), nil, nil, "test") end
    RT.after(0.05, solidStep)
end

function WT.solid(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Solid test: a test is already running") end
    local z = math.floor(player:getZ())
    local x, y, dx, dy = openRow(player, z)
    if x == nil then return RT.say(player, "Solid test NOT RUN: no open row of " .. WT.LONG .. " tiles near you") end
    local cell = getCell()
    player:teleportTo(x + 0.5, y + 0.5, z)
    local rec, body = RT.newPerson(cell:getGridSquare(x + dx * (WT.LONG - 1), y + dy * (WT.LONG - 1), z))
    if body == nil then if rec ~= nil then RT.dropPeople({ rec.id }) end return RT.say(player, "Solid test NOT RUN: no room for somebody") end
    local c = { kind0 = "solid", player = player, made = { rec.id }, dx = dx, dy = dy, near = 99, held0 = HN.Block.held, through0 = HN.Way.count.through,
        from = cell:getGridSquare(x, y, z), stanceOn = HN.Stance.ON, soundOn = HN.Sound.on, walkUp = HN.WalkUp ~= nil and HN.WalkUp.ON }
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 200000
    HN.Goals.pending[rec.id] = nil
    HN.Stance.ON, HN.Sound.on = false, false
    if HN.WalkUp ~= nil then HN.WalkUp.ON = false end
    HN.Defend.testHostile = false
    RT.talkTesting = c
    RT.say(player, "Solid test: hands off the keys; you and somebody walk at each other")
    RT.after(1.5, function()
        if RT.talkTesting ~= c then return end
        walk(c, cell:getGridSquare(x + dx * WT.LONG, y + dy * WT.LONG, z))
        solidStep()
    end)
end

return WT
