-- Human Nature: Week 1 tests. Each prints a clear result line to the console:
--   [HumanNature] TEST A RESULT: ...
-- Console: HumanNature.testA(), HumanNature.testB(), HumanNature.testC()
--
-- Call rate: on command only. Tests that wait use real-time timers checked by the
-- brain pass while the test runs (RT.after). Test bodies are temporary: never saved as
-- people, removed when the test ends, and removed at OnSave if a test is still running.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Look = require "HumanNature/HN_Look"
local Body = require "HumanNature/HN_Body"
local RT = require "HumanNature/HN_Runtime"

local Tests = {}
HN.Tests = Tests

local temp = {}      -- list of temporary test bodies
local running = {}   -- test letter -> true while it waits

local ZOMBIE_COUNT = { "Insane", "Very High", "High", "Normal", "Low", "None" }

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
        result(letter, "NOT RUN - the world loaded less than " .. RT.SETTLE_SECONDS ..
            " s ago and the game drops new bodies then; run it again in " .. RT.settleLeft() .. " s")
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- TEST A: does the spawn work with zombies set to None?
---------------------------------------------------------------------------
function Tests.testA(player)
    player = player or getSpecificPlayer(0)
    if running.A then line("A", "already running"); return end
    HN.log("TEST A (spawn with Zombie Count = None) ---- start")
    local zc = SandboxVars and SandboxVars.Zombies
    local zcName = "unknown"
    if type(zc) == "number" and ZOMBIE_COUNT[zc] ~= nil then zcName = ZOMBIE_COUNT[zc] end
    local mult = "unknown"
    if SandboxVars and SandboxVars.ZombieConfig and SandboxVars.ZombieConfig.PopulationMultiplier ~= nil then
        mult = tostring(SandboxVars.ZombieConfig.PopulationMultiplier)
    end
    local debugMode = (isDebugEnabled ~= nil and isDebugEnabled())
    line("A", "this world: Zombie Count = " .. zcName .. ", population multiplier = " .. mult ..
        ", game in debug mode = " .. tostring(debugMode))
    line("A", "code (42.23): addZombiesInOutfit refuses to spawn when Zombie Count is None unless the game runs in debug mode. " ..
        "Human Nature uses createZombie, which has no such check.")
    if not needSP("A") or player == nil then return end

    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sq = Body.findFreeSquare(x, y, z, 2, 4)
    if sq == nil then result("A", "INCONCLUSIVE - no free spot 2-4 tiles away; move to open ground"); return end

    -- Route 1: Human Nature's route.
    local body, why = makeTempBody(sq:getX(), sq:getY(), sq:getZ())
    if body ~= nil then
        line("A", "Human Nature route (createZombie): body made at " .. sq:getX() .. "," .. sq:getY())
    else
        line("A", "Human Nature route (createZombie): FAILED - " .. tostring(why))
    end

    if body == nil then
        clearTemp()
        result("A", "FAIL - Human Nature could not spawn a body here (" .. tostring(why) .. ")")
        return
    end

    -- Bodies made in the first ~40 s after a world loads were lost in v0.1.0 tests
    -- even with zombies on. Say how long after loading this test ran.
    local loadedFor = RT.sessionSeconds()
    running.A = true
    line("A", "made " .. loadedFor .. " s after the world loaded; checking the body every second for 10 seconds...")
    local seconds = 0
    local function check()
        if not running.A then return end -- a save already removed the test body
        seconds = seconds + 1
        local alive = Body.isAlive(body)
        local quiet = alive and body:isUseless() and body:getTarget() == nil
        if alive and quiet and seconds < 10 then
            RT.after(1, check)
            return
        end
        running.A = false
        local outcome
        if alive and quiet then
            outcome = "PASS - body spawned, stayed 10 seconds and stayed quiet"
        elseif alive then
            outcome = "FAIL - body stayed but picked a target after " .. seconds .. " s"
        else
            outcome = "FAIL - the game removed the body within " .. seconds .. " s (" .. RT.describeLoss(body, nil) .. ")"
        end
        clearTemp()
        -- Vanilla route, for comparison, only now so it can't disturb the body above.
        -- Removed at once: it is a normal hostile zombie.
        local n2 = 0
        local sq2 = Body.findFreeSquare(x, y, z, 3, 5)
        if sq2 ~= nil then
            local list = HN.tryOnce("testA.vanilla", function()
                return addZombiesInOutfit(sq2:getX(), sq2:getY(), sq2:getZ(), 1, "Generic01", 50)
            end)
            if list ~= nil then
                n2 = list:size()
                for i = 0, n2 - 1 do
                    local vz = list:get(i)
                    vz:setUseless(true)
                    Body.remove(vz)
                end
            end
        end
        line("A", "vanilla route (addZombiesInOutfit): made " .. n2 .. " (removed right away)")
        if not (alive and quiet) and loadedFor < 60 then
            outcome = outcome .. ". The test ran only " .. loadedFor ..
                " s after loading; wait a minute after loading and run it again"
        end
        if zc == 6 then
            result("A", outcome .. " (Zombie Count is None)")
        else
            result("A", "INCONCLUSIVE - this world's Zombie Count is " .. zcName ..
                ", not None. Here: " .. outcome .. ". Make a world with Zombie Count = None and run again.")
        end
    end
    RT.after(1, check)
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

---------------------------------------------------------------------------
-- TEST C: who moves a zombie body in multiplayer?
---------------------------------------------------------------------------
function Tests.testC()
    HN.log("TEST C (who moves a body in multiplayer?) ---- mode: " .. HN.modeName())
    line("C", "code (42.23, NetworkZombieManager.updateAuth): the server gives every zombie an owner client. " ..
        "The owner is the player it is grabbing or targeting; otherwise the nearest player in range. " ..
        "It switches only when another player is 1.6 times closer, at most every 2 seconds. " ..
        "With no player in range there is no owner and the server runs it.")
    line("C", "code (42.23, IsoZombie): on a client, a zombie it does not own is 'remote' and skips its own AI; " ..
        "the owner client moves it and the server passes the moves on.")
    line("C", "what it means: a path order given on the server may be overridden by the owner client, " ..
        "so walking orders will probably have to reach the owner client. Needs a server test.")
    line("C", "supporting evidence (read-only study): A-Life, which runs in MP on zombie bodies, keeps each body's " ..
        "walk order on the server and has the owner client (the one where the body is not remote) carry it out.")

    if isClient() then
        local list = getCell():getZombieList()
        local total, own = 0, 0
        for i = 0, list:size() - 1 do
            local zz = list:get(i)
            if zz ~= nil and not zz:isDead() then
                total = total + 1
                if not zz:isRemoteZombie() then own = own + 1 end
            end
        end
        line("C", "this client runs " .. own .. " of the " .. total .. " zombies it has loaded; the rest are run elsewhere")
        result("C", "UNCONFIRMED - one client's view. Run it on two clients on a dedicated server, " ..
            "standing near the same zombies, and compare.")
        return
    end

    local n = 0
    for id, body in pairs(RT.bodies) do
        if Body.isAlive(body) then
            n = n + 1
            local rec = Store.get(id)
            local remote = HN.tryOnce("testC.remote", function() return body:isRemoteZombie() end)
            local hasOwner = HN.tryOnce("testC.owner", function() return body:getOwner() ~= nil end)
            line("C", tostring(rec and Store.fullName(rec)) .. ": online id " .. tostring(body:getOnlineID()) ..
                ", remote " .. tostring(remote) .. ", has network owner " .. tostring(hasOwner))
        end
    end
    if isServer() then
        result("C", "UNCONFIRMED - server side view only. Bootstrap 1 does not run NPCs in MP yet.")
    else
        if n == 0 then line("C", "no Human Nature bodies out right now") end
        result("C", "UNCONFIRMED - single player has no network owner, so this needs a dedicated server test " ..
            "(planned when NPCs run in MP)")
    end
end

local function onSave()
    if #temp > 0 then
        HN.log("save: removed " .. #temp .. " test bodies (a test was still running)")
        clearTemp()
    end
    if running.A or running.B then HN.log("save: a running test was stopped; run it again after the save") end
    running.A = false
    running.B = false
end
Events.OnSave.Add(onSave)

HN.testA = function() Tests.testA(getSpecificPlayer(0)) end
HN.testB = function() Tests.testB(getSpecificPlayer(0)) end
HN.testC = Tests.testC

return Tests
