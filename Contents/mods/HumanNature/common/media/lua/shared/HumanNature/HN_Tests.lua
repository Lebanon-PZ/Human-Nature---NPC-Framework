-- Human Nature: the one Week 1 test still open. It prints a clear result line:
--   [HumanNature] TEST B RESULT: ...
-- Console: HumanNature.testB()
--
-- v0.1.108: Test A (spawning with Zombie Count None, passed in v0.1.1) and Test C
-- (who moves a body in multiplayer; its reading of the code is kept in
-- REFERENCE-NOTES.md, and MP gets a real test when survivors run there) are gone.
-- Test B stays: whether our bodies take zombie places is still unanswered.
--
-- Call rate: on command only. Tests that wait use real-time timers checked by the
-- brain pass while the test runs (RT.after). Test bodies are temporary: never saved as
-- people, removed when the test ends, and removed at OnSave if a test is still running.

local HN = require "HumanNature/HN_Core"
local Look = require "HumanNature/HN_Look"
local Body = require "HumanNature/HN_Body"
local RT = require "HumanNature/HN_Runtime"

local Tests = {}
HN.Tests = Tests

local temp = {}      -- list of temporary test bodies
local running = {}   -- test letter -> true while it waits

local function line(letter, text)
    HN.log("TEST " .. letter .. ": " .. text)
end

local function result(letter, text)
    HN.log("TEST " .. letter .. " RESULT: " .. text)
end

local function makeTempBody(x, y, z)
    local body, why = Body.create(x, y, z)
    if body == nil then return nil, why end
    local rec = {}
    Look.newLook(rec)
    Look.dress(body, rec, true)
    temp[#temp + 1] = body
    RT.tempBodies[body] = true
    return body
end

local function clearTemp()
    for i = #temp, 1, -1 do
        RT.tempBodies[temp[i]] = nil
        Body.remove(temp[i])
        temp[i] = nil
    end
end

local function isTemp(z)
    for i = 1, #temp do
        if temp[i] == z then return true end
    end
    return false
end

local function isMine(z)
    for _, b in pairs(RT.bodies) do
        if b == z then return true end
    end
    return isTemp(z)
end

-- Live zombies in the loaded area that are not Human Nature bodies. Test use only:
-- one pass over the cell's zombie list.
local function countRealZombies()
    local list = getCell():getZombieList()
    local n = 0
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and not z:isDead() and not isMine(z) then n = n + 1 end
    end
    return n
end

local function needSP(letter)
    if not HN.isSinglePlayer() then
        result(letter, "INCONCLUSIVE - Bootstrap 1 spawns bodies in single player only (this is " .. HN.modeName() .. ")")
        return false
    end
    if not RT.active then
        result(letter, "INCONCLUSIVE - Human Nature is not running in this world (check the Survivors on sandbox setting)")
        return false
    end
    if RT.settling() then
        result(letter, "NOT RUN - Spawn Selector is clearing zombies near your new spawn; run it again in " ..
            RT.settleLeft() .. " s")
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- TEST B: do NPC bodies count toward the zombie population cap?
---------------------------------------------------------------------------
local B_BODIES = 10
local B_WAIT = 30 -- seconds per round

function Tests.testB(player)
    player = player or getSpecificPlayer(0)
    if running.B then line("B", "already running"); return end
    HN.log("TEST B (do NPC bodies count toward the zombie cap?) ---- start")
    line("B", "code (42.23): every body made by createZombie is registered with the population manager " ..
        "(ZombiePopulationManager.registerZombie) and reported with all real zombies every update (updateRealZombies). " ..
        "The native code that decides how many zombies a cell gets can't be read, so this test measures.")
    line("B", "TEST WORLD ONLY: it tells the population manager to refill your cell now (zpopSpawnTimeToZero), twice.")
    if not needSP("B") or player == nil then return end

    local size = getCellSizeInSquares()
    local cx = math.floor(player:getX() / size)
    local cy = math.floor(player:getY() / size)
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local n0 = countRealZombies()
    line("B", "round 1 of 2: refill without NPC bodies, " .. B_WAIT .. " seconds. Zombies loaded now: " .. n0)
    running.B = true
    HN.tryOnce("testB.zpop", function() zpopSpawnTimeToZero(cx, cy) end)

    RT.after(B_WAIT, function()
        if not running.B then return end -- a save stopped the test
        local a = countRealZombies()
        local made = 0
        for _ = 1, B_BODIES do
            local sq = Body.findFreeSquare(x, y, z, 3, 8)
            if sq ~= nil and makeTempBody(sq:getX(), sq:getY(), sq:getZ()) ~= nil then made = made + 1 end
        end
        line("B", "round 2 of 2: " .. made .. " NPC bodies placed, refill again, " .. B_WAIT .. " seconds. Zombies loaded now: " .. a)
        HN.tryOnce("testB.zpop", function() zpopSpawnTimeToZero(cx, cy) end)

        RT.after(B_WAIT, function()
            if not running.B then return end -- a save stopped the test
            running.B = false
            local b = countRealZombies()
            clearTemp()
            local growA = a - n0
            local growB = b - a
            line("B", "zombies loaded (not counting NPC bodies): start " .. n0 .. ", after round 1 " .. a ..
                " (+" .. growA .. "), after round 2 " .. b .. " (+" .. growB .. ") with " .. made .. " bodies out")
            if made == 0 then
                result("B", "INCONCLUSIVE - no NPC bodies could be placed")
            elseif growA < 3 then
                result("B", "INCONCLUSIVE - the cell did not refill even without bodies (it may be full already, " ..
                    "or Zombie Count is low). UNCONFIRMED. Try again after clearing the area, or with a higher Zombie Count.")
            elseif growB <= growA - math.floor(made / 2) then
                result("B", "LIKELY YES - fewer zombies came in while NPC bodies were out. UNCONFIRMED: " ..
                    "a hint, not proof; run it 2-3 times.")
            else
                result("B", "LIKELY NO - about as many zombies came in with NPC bodies out. UNCONFIRMED: " ..
                    "a hint, not proof; run it 2-3 times.")
            end
        end)
    end)
end

local function onSave()
    if #temp > 0 then
        HN.log("save: removed " .. #temp .. " test bodies (a test was still running)")
        clearTemp()
    end
    if running.B then HN.log("save: a running test was stopped; run it again after the save") end
    running.B = false
end
Events.OnSave.Add(onSave)

HN.testB = function() Tests.testB(getSpecificPlayer(0)) end

return Tests
