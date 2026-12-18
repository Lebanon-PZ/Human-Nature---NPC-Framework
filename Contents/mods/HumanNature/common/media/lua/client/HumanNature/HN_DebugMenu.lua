-- Human Nature: right-click debug menu. Shown only when the Debug tools sandbox
-- setting is on, or the game runs in debug mode.
--
-- Call rate: OnFillWorldObjectContextMenu fires once per right-click. With debug off
-- it returns after one boolean check.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"

local HN = HumanNature

-- Every entry in worldobjects is an IsoObject, which has getSquare() (same as
-- vanilla's context menus). No field-access test: on Java objects that proves nothing.
local function clickedSquare(worldobjects)
    for i = 1, #worldobjects do
        local o = worldobjects[i]
        if o ~= nil then
            local sq = o:getSquare()
            if sq ~= nil then return sq end
        end
    end
    return nil
end

local function onSpawn(playerObj) HN.RT.spawnNear(playerObj) end
local function onWalk(playerObj, sq) HN.RT.walkTo(sq:getX(), sq:getY(), sq:getZ(), playerObj) end
local function onZombieHere(playerObj, sq) HN.RT.zombieHere(sq:getX(), sq:getY(), sq:getZ(), playerObj) end
local function onList() HN.RT.list() end
local function onProbe() HN.moveProbe() end
local function onRouteMap() HN.routeMap() end
local function onMoveLog() HN.moveLog(not HN.Move.on) end
local function onMoveDetail() if HN.Move.detail then HN.moveLog(true) else HN.moveLog("detail") end end
local function onRemoveAll() HN.RT.removeAll() end
local function onTestA(playerObj) HN.Tests.testA(playerObj) end
local function onTestB(playerObj) HN.Tests.testB(playerObj) end
local function onTestC() HN.Tests.testC() end
local function onFence(playerObj) HN.RT.routeTest("fence", playerObj) end
local function onWindow(playerObj) HN.RT.routeTest("window", playerObj) end
local function onStairs(playerObj) HN.RT.routeTest("stairs", playerObj) end
local function onFlee(playerObj) HN.RT.fleeTest(playerObj) end
local function onSight(playerObj) HN.RT.sightTest(playerObj) end
local function onSightSelfTest(playerObj) HN.RT.sightSelfTest(playerObj) end
local function onZombieSelfTest(playerObj) HN.RT.zombieSelfTest(playerObj) end

local function onFill(playerNum, context, worldobjects, test)
    if not HN.debug then return end
    if test then return end
    local playerObj = getSpecificPlayer(playerNum)
    if playerObj == nil then return end
    local parent = context:addOption("Human Nature (debug)", nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(parent, sub)
    if HN.isSinglePlayer() then
        sub:addOption("Spawn a survivor near me", playerObj, onSpawn)
        local sq = clickedSquare(worldobjects)
        if sq ~= nil then
            sub:addOption("Send nearest survivor here", playerObj, onWalk, sq)
            sub:addOption("Make a zombie here", playerObj, onZombieHere, sq)
        end
        sub:addOption("Nearest survivor: over the nearest low fence", playerObj, onFence)
        sub:addOption("Nearest survivor: through the nearest window", playerObj, onWindow)
        sub:addOption("Nearest survivor: take the nearest stairs", playerObj, onStairs)
        sub:addOption("Flee test: make a zombie by the nearest survivor (test world)", playerObj, onFlee)
        sub:addOption("Sight self-test (stand 8-15 tiles in front of a survivor)", playerObj, onSightSelfTest)
        sub:addOption("Zombie self-test (nearest survivor, open ground in front of them)", playerObj, onZombieSelfTest)
        sub:addOption("Sight check: why does the nearest survivor (not) see me?", playerObj, onSight)
        sub:addOption("List survivors (console)", nil, onList)
        sub:addOption("Movement probe: what the pathfinder shows (console)", nil, onProbe)
        sub:addOption("Room-and-door map of the building I'm in (console)", nil, onRouteMap)
        sub:addOption("Movement log on/off (one line a minute)", nil, onMoveLog)
        sub:addOption("Movement log detail lines on/off", nil, onMoveDetail)
        sub:addOption("Remove all survivors", nil, onRemoveAll)
        sub:addOption("Test A: spawn with zombies None", playerObj, onTestA)
        sub:addOption("Test B: population cap (test world only)", playerObj, onTestB)
    end
    sub:addOption("Test C: who moves a body in MP", nil, onTestC)
end

Events.OnFillWorldObjectContextMenu.Add(onFill)
