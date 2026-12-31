local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"
local Chase = require "HumanNature/HN_Chase"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Learn = require "HumanNature/HN_Learn"
local Needs = require "HumanNature/HN_Needs"
local Panic = require "HumanNature/HN_Panic"
local Breath = require "HumanNature/HN_Breath"
local Voice = require "HumanNature/HN_Voice"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Goals = require "HumanNature/HN_Goals"
local Pressure = require "HumanNature/HN_Pressure"
local Gun = require "HumanNature/HN_Gun"
local Health = require "HumanNature/HN_Health"
local Living = require "HumanNature/HN_Living"

local Checks = {}
HN.Checks = Checks

Checks.NEAR_MIN, Checks.NEAR_MAX = 8, 15
Checks.SPAWN_MIN, Checks.SPAWN_MAX = 9, 12
Checks.START_S = 2
Checks.POLL_S = 2
Checks.TIMED_WAIT_S = 20
Checks.WALK_S = 40
Checks.ARRIVED = 1.5
Checks.NOISE_BEHIND = 12
Checks.NOISE_ZOMBIES = 2
Checks.STALE_MS = 300000

Checks.STAGES = { "game data", "who they are self-test", "sight self-test", "zombie self-test", "hearing self-test",
                  "learning self-test", "ears and eyes self-test", "needs self-test", "panic self-test", "breath self-test", "voice self-test", "scheduler self-test", "goals self-test",
                  "pressure self-test", "combat self-test", "health self-test", "living self-test", "chase test", "noise test",
                  "walking and doors" }

Checks.run = nil

local function out(line) HN.log(line) end

local function add(r, word, stage, text)
    if r.res[stage] ~= nil then return end
    r.res[stage] = { word = word, text = text }
end

function Checks.verdict(line)
    if line == nil then return "ERROR", "the test itself broke (see the error above)" end
    local n, m = string.match(line, "(%d+) of (%d+) OK")
    if n ~= nil then
        if n == m then return "PASS", line end
        return "FAIL", line
    end
    if string.find(line, "not run", 1, true) ~= nil then return "NOT RUN", line end
    return "FAIL", line
end

local function alive(r)
    return RT.bodies[r.id] == r.body and Body.isAlive(r.body)
end

local function face(r, x, y, away)
    local bx, by = r.body:getX(), r.body:getY()
    if away then x, y = 2 * bx - x, 2 * by - y end
    if not pcall(function() r.body:faceLocationF(x, y) end) then out("all checks: could not turn " .. r.name) end
end

local function removeMade(r)
    local n = 0
    for i = #r.made, 1, -1 do
        local z = r.made[i]
        r.made[i] = nil
        local ok = pcall(function()
            if not z:isDead() and z:getCurrentSquare() ~= nil then
                z:removeFromWorld()
                z:removeFromSquare()
                n = n + 1
            end
        end)
        if not ok then out("all checks: a test zombie could not be removed") end
    end
    if n > 0 then out("all checks: removed " .. n .. " test zombie(s)") end
end

local function pad(word) return word .. string.rep(" ", 9 - #word) end

local function finish(r, why)
    pcall(removeMade, r)
    local pass, fail, other = 0, 0, 0
    for i = 1, #Checks.STAGES do
        local stage = Checks.STAGES[i]
        if r.res[stage] == nil then add(r, "NOT RUN", stage, why or "not reached") end
        local w = r.res[stage].word
        if w == "PASS" then pass = pass + 1
        elseif w == "FAIL" or w == "ERROR" then fail = fail + 1
        else other = other + 1 end
    end
    local sum = pass .. " passed, " .. fail .. " failed, " .. other .. " not run"
    out("==== RUN ALL CHECKS: " .. sum .. " (" .. r.name .. ", Human Nature " .. HN.VERSION .. ") ====")
    for i = 1, #Checks.STAGES do
        local stage = Checks.STAGES[i]
        out(pad(r.res[stage].word) .. stage .. ": " .. r.res[stage].text)
    end
    out("==== END OF CHECKS ====")
    Checks.run = nil
    RT.say(r.player, "All checks: " .. sum .. " (the list is in the console)")
end

local function safeFinish(r, why)
    local ok, err = pcall(finish, r, why)
    if not ok then
        Checks.run = nil
        out("all checks: the list could not be printed (" .. tostring(err) .. ")")
    end
end

local function later(r, secs, fn)
    RT.after(secs, function()
        if Checks.run ~= r then return end
        if not alive(r) then
            safeFinish(r, "the survivor's body went away")
            return
        end
        local ok, err = pcall(fn, r)
        if not ok then
            add(r, "ERROR", r.stage or "game data", tostring(err))
            safeFinish(r, "an earlier check broke")
        end
    end)
end

local function selfTest(r, stage, tryId, fn, ...)
    r.stage = stage
    if HN.disabled[tryId] then
        add(r, "ERROR", stage, "switched off this session after an earlier error (see the console)")
        return
    end
    local lines = HN.tryOnce(tryId, fn, ...)
    if lines == nil then
        add(r, "ERROR", stage, "the test itself broke (see the error above)")
        return
    end
    for i = 1, #lines do out(lines[i]) end
    local word, text = Checks.verdict(lines[#lines])
    add(r, word, stage, text)
end

local walkStart, noiseStart

local function waitFor(r, prefix, stage)
    local t = r.said
    if t ~= nil and string.find(t, prefix, 1, true) == 1 then
        if string.find(t, prefix .. " OK", 1, true) == 1 then
            if string.find(t, "going for a player: true", 1, true) ~= nil then
                add(r, "NOT SURE", stage, t .. " (the zombie was after you, not only the survivor: stand further back)")
            else
                add(r, "PASS", stage, t)
            end
        elseif string.find(t, prefix .. " FAIL", 1, true) == 1 then
            add(r, "FAIL", stage, t)
        else
            add(r, "NOT RUN", stage, t)
        end
        return true
    end
    r.waited = r.waited + Checks.POLL_S
    if r.waited >= Checks.TIMED_WAIT_S then
        add(r, "NOT RUN", stage, "no answer after " .. Checks.TIMED_WAIT_S .. " s (was the game paused?)")
        return true
    end
    return false
end

local function noiseWait(r)
    if waitFor(r, "NOISE TEST", "noise test") then
        removeMade(r)
        later(r, 1, walkStart)
    else
        later(r, Checks.POLL_S, noiseWait)
    end
end

local function noiseGo(r)
    r.stage = "noise test"
    HN.tryOnce("flee.scan", Flee.scan)
    r.said, r.waited = nil, 0
    local function say(text) out(text); r.said = text end
    local started = HN.tryOnce("sound.testStart", Sound.testStart, r.body, r.rec, HN.now(), say, Chase.isChasing)
    if started ~= true then
        add(r, "NOT RUN", "noise test", r.said or "it could not start (see the console)")
        removeMade(r)
        later(r, 1, walkStart)
        return
    end
    later(r, Checks.POLL_S, noiseWait)
end

noiseStart = function(r)
    r.stage = "noise test"
    if Sound.test ~= nil or HN.disabled["sound.test"] or HN.disabled["sound.testStart"] then
        add(r, "NOT RUN", "noise test", "another noise test is running, or it is off after an error")
        later(r, 1, walkStart)
        return
    end
    local p = r.player
    local bx, by, bz = r.body:getX(), r.body:getY(), math.floor(r.body:getZ())
    local ax, ay = bx - p:getX(), by - p:getY()
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.1 then ax, ay, len = 0, 1, 1 end
    local cx = math.floor(bx + ax / len * Checks.NOISE_BEHIND)
    local cy = math.floor(by + ay / len * Checks.NOISE_BEHIND)
    for _ = 1, Checks.NOISE_ZOMBIES do
        local sq = Body.findFreeSquare(cx, cy, bz, 0, 3)
        if sq ~= nil then
            local ok, z = pcall(createZombie, sq:getX() + 0.5, sq:getY() + 0.5, bz, nil, 0, IsoDirections.S)
            if ok and z ~= nil then r.made[#r.made + 1] = z end
        end
    end
    out("all checks: made " .. #r.made .. " zombie(s) about " .. Checks.NOISE_BEHIND .. " tiles behind " ..
        r.name .. " for the noise test")
    later(r, 1, noiseGo)
end

local function chaseWait(r)
    if waitFor(r, "CHASE TEST", "chase test") then
        later(r, 1, noiseStart)
    else
        later(r, Checks.POLL_S, chaseWait)
    end
end

local function chaseStart(r)
    r.stage = "chase test"
    if Chase.test ~= nil or HN.disabled["chase.test"] or HN.disabled["chase.testStart"] then
        add(r, "NOT RUN", "chase test", "another chase test is running, or it is off after an error")
        later(r, 1, noiseStart)
        return
    end
    face(r, r.player:getX(), r.player:getY(), true)
    r.said, r.waited = nil, 0
    local function say(text) out(text); r.said = text end
    local started = HN.tryOnce("chase.testStart", Chase.testStart, r.body, r.rec, HN.now(), say)
    if started ~= true then
        add(r, "NOT RUN", "chase test", r.said or "it could not start (see the console)")
        later(r, 1, noiseStart)
        return
    end
    later(r, Checks.POLL_S, chaseWait)
end

function Checks.doorAfter(door, opened)
    if door == nil or opened <= 0 then return nil end
    if door:IsOpen() then return "open" end
    return "shut"
end

local function walkWait(r)
    local rec, body = r.rec, r.body
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), r.gx + 0.5, r.gy + 0.5))
    local there = d <= Checks.ARRIVED and math.floor(body:getZ()) == r.gz
    local doors = (r.st.doorsOpened or 0) - r.doors0
    local how = r.how .. " (doors opened: " .. doors .. ")"
    if rec.goalX == nil then
        local after = Checks.doorAfter(r.door, doors)
        local leftOpen = after == "open"
        if there and leftOpen then
            add(r, "FAIL", "walking and doors", r.name .. " arrived " .. how .. " but left the door open behind them" ..
                " (were you standing right behind them? then that is on purpose)")
        elseif there then
            local shut = ""
            if after == "shut" then shut = ", and shut the door behind them" end
            add(r, "PASS", "walking and doors", r.name .. " arrived " .. how .. shut)
        else
            add(r, "FAIL", "walking and doors", r.name .. " stopped " .. HN.round(d) .. " tiles short " .. how)
        end
        finish(r)
        return
    end
    if rec.goalX ~= r.gx or rec.goalY ~= r.gy then
        add(r, "NOT RUN", "walking and doors", "something else gave " .. r.name ..
            " a new goal on the way (a zombie or a noise?) " .. how)
        finish(r)
        return
    end
    r.waited = r.waited + Checks.POLL_S
    if r.waited >= Checks.WALK_S then
        add(r, "FAIL", "walking and doors", r.name .. " still walking after " .. Checks.WALK_S .. " s, " ..
            HN.round(d) .. " tiles from the goal " .. how)
        finish(r)
        return
    end
    later(r, Checks.POLL_S, walkWait)
end

walkStart = function(r)
    r.stage = "walking and doors"
    local rec, body = r.rec, r.body
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local gx, gy, dx, dy, nx, ny = Walk.findDoorRoute(x, y, z, 8)
    if gx ~= nil then
        r.how = "through the door at " .. dx .. "," .. dy .. " to " .. gx .. "," .. gy
    else
        local g = Body.findFreeSquare(x, y, z, 4, 6)
        if g == nil then
            add(r, "NOT RUN", "walking and doors", "no closed door within 8 tiles and no open ground 4 to 6 tiles away")
            finish(r)
            return
        end
        gx, gy, nx, ny = g:getX(), g:getY(), nil, nil
        r.how = "to " .. gx .. "," .. gy .. " (no closed door within 8 tiles: stand by a house to test doors)"
    end
    r.door = nil
    if gx ~= nil and nx ~= nil then
        local cell = getCell()
        local a, b = cell:getGridSquare(nx, ny, z), cell:getGridSquare(dx, dy, z)
        if a ~= nil and b ~= nil then r.door = Walk.asDoor(a:getDoorTo(b)) end
    end
    r.st = RT.walkState(r.id)
    r.doors0 = r.st.doorsOpened or 0
    r.gx, r.gy, r.gz, r.waited = gx, gy, z, 0
    Sound.newOrder(body, r.st)
    Walk.go(body, rec, r.st, gx, gy, z, nil, nil, "all checks")
    out("all checks: " .. r.name .. " walks " .. r.how)
    later(r, Checks.POLL_S, walkWait)
end

local function quick(r)
    local rec, body, st, p = r.rec, r.body, RT.walkState(r.id), r.player
    r.stage = "game data"
    local missing = {}
    if not Skills.ready or #Skills.list == 0 then missing[#missing + 1] = "the skill list" end
    if not Traits.ready or #Traits.list == 0 then missing[#missing + 1] = "the trait list" end
    if #Traits.profs == 0 then missing[#missing + 1] = "the job list" end
    if rec.prof == nil then missing[#missing + 1] = r.name .. "'s job" end
    if #missing == 0 then
        add(r, "PASS", "game data", #Skills.list .. " skills, " .. #Traits.list .. " traits, " .. #Traits.profs ..
            " jobs read; " .. r.name .. ": " .. Traits.profName(rec) .. ", " .. Traits.traitNames(rec))
    else
        add(r, "FAIL", "game data", "missing: " .. table.concat(missing, ", "))
    end
    selfTest(r, "who they are self-test", "traits.selfTest", Traits.selfTest, body, rec, st)
    face(r, p:getX(), p:getY())
    selfTest(r, "sight self-test", "sense.selfTest", Sense.selfTest, body, rec, st, p)
    face(r, p:getX(), p:getY())
    selfTest(r, "zombie self-test", "flee.selfTest", Flee.selfTest, body, rec, st)
    selfTest(r, "hearing self-test", "sound.selfTest", Sound.selfTest, body, rec, st)
    selfTest(r, "learning self-test", "learn.selfTest", Learn.selfTest, body, rec, st)
    selfTest(r, "ears and eyes self-test", "rt.senseTest", RT.senseSelfTest, body, rec, st)
    selfTest(r, "needs self-test", "needs.selfTest", Needs.selfTest, body, rec, st)
    selfTest(r, "panic self-test", "panic.selfTest", Panic.selfTest, body, rec, st, Flee)
    selfTest(r, "breath self-test", "breath.selfTest", Breath.selfTest, body, rec, st)
    selfTest(r, "voice self-test", "voice.selfTest", Voice.selfTest, body, rec, st)
    selfTest(r, "scheduler self-test", "sched.selfTest", Sched.selfTest)
    selfTest(r, "goals self-test", "goals.selfTest", Goals.selfTest, body, rec, st)
    selfTest(r, "pressure self-test", "pressure.selfTest", Pressure.selfTest, body, rec, st)
    selfTest(r, "combat self-test", "gun.selfTest", Gun.selfTest, body, rec, st)
    selfTest(r, "health self-test", "health.selfTest", Health.selfTest, body, rec, st)
    selfTest(r, "living self-test", "living.selfTest", Living.selfTest, body, rec, st)
    later(r, 1, chaseStart)
end

function Checks.pickSurvivor(player)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    local lo, hi = Checks.NEAR_MIN * Checks.NEAR_MIN, Checks.NEAR_MAX * Checks.NEAR_MAX
    local best, bestD2 = nil, nil
    for id, body in pairs(RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.goalX == nil and Body.isAlive(body) and math.floor(body:getZ()) == pz then
            local d2 = HN.dist2(body:getX(), body:getY(), px, py)
            if d2 >= lo and d2 <= hi and (bestD2 == nil or d2 < bestD2) then best, bestD2 = id, d2 end
        end
    end
    if best ~= nil then return best, false end
    if RT.settling() then
        return nil, "the Spawn Selector is still clearing zombies near your spawn; press again in " .. RT.settleLeft() .. " s"
    end
    local num = player:getPlayerNum()
    for _ = 1, 4 do
        local sq = Body.findFreeSquare(math.floor(px), math.floor(py), pz, Checks.SPAWN_MIN, Checks.SPAWN_MAX)
        if sq ~= nil and sq:isCouldSee(num) then
            local rec, body = RT.newPerson(sq)
            if body == nil then return nil, "the game could not make a body (see the console)" end
            HN.log("all checks: spawned " .. Store.fullName(rec) .. " at " .. rec.x .. "," .. rec.y .. "," .. rec.z)
            return rec.id, true
        end
    end
    return nil, "no open ground 9 to 12 tiles away that you can see; stand somewhere more open"
end

function Checks.start(player)
    player = player or getSpecificPlayer(0)
    if player == nil then return nil end
    if not RT.active then
        RT.say(player, "All checks not run: Human Nature is not running in this world (single player, Survivors on)")
        return "All checks not run (see the console)"
    end
    if Checks.run ~= nil and getTimestampMs() - (Checks.run.startMs or 0) > Checks.STALE_MS then
        out("all checks: the last run stopped without finishing; starting again")
        pcall(removeMade, Checks.run)
        Checks.run = nil
    end
    if Checks.run ~= nil then
        RT.say(player, "All checks are already running")
        return "All checks are already running"
    end
    local id, why = Checks.pickSurvivor(player)
    if id == nil then
        RT.say(player, "All checks not run: " .. why)
        return "All checks not run (see the console)"
    end
    local rec = Store.get(id)
    local r = { player = player, id = id, rec = rec, body = RT.bodies[id], name = Store.fullName(rec),
                res = {}, made = {}, waited = 0, startMs = getTimestampMs() }
    Checks.run = r
    out("==== RUN ALL CHECKS: start, on " .. r.name .. " (" .. HN.round(math.sqrt(HN.dist2(r.body:getX(), r.body:getY(),
        player:getX(), player:getY()))) .. " tiles from you), Human Nature " .. HN.VERSION .. " ====")
    RT.say(player, "All checks running on " .. r.name .. ": about a minute. Stand still and watch")
    later(r, Checks.START_S, quick)
    return "All checks running: about a minute, the list goes to the console"
end

HN.checkAll = function() return Checks.start(getSpecificPlayer(0)) end

return Checks
