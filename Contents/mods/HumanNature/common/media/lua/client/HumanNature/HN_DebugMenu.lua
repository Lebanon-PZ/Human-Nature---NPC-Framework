-- Human Nature: right-click debug menu. Shown only when the Debug tools sandbox
-- setting is on, or the game runs in debug mode.
--
-- v0.1.26: the long list moved to the floating test window (HN_TestWindow.lua, key K).
-- The right-click menu keeps only what needs the clicked tile, and a way to open the
-- window.
--
-- Call rate: OnFillWorldObjectContextMenu fires once per right-click. With debug off
-- it returns after one boolean check.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"
require "HumanNature/HN_TestWindow"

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

local function onWalk(playerObj, sq) HN.RT.walkTo(sq:getX(), sq:getY(), sq:getZ(), playerObj) end
local function onZombieHere(playerObj, sq) HN.RT.zombieHere(sq:getX(), sq:getY(), sq:getZ(), playerObj) end
local function onTestWindow(playerObj) HN.TestWindow.toggle(playerObj) end

local function onFill(playerNum, context, worldobjects, test)
    if not HN.debug then return end
    if test then return end
    local playerObj = getSpecificPlayer(playerNum)
    if playerObj == nil then return end
    local parent = context:addOption("Human Nature (debug)", nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(parent, sub)
    sub:addOption("Open the test window (key " .. HN.TestWindow.keyName() .. ")", playerObj, onTestWindow)
    if HN.isSinglePlayer() then
        local sq = clickedSquare(worldobjects)
        if sq ~= nil then
            sub:addOption("Send nearest survivor here", playerObj, onWalk, sq)
            sub:addOption("Make a zombie here", playerObj, onZombieHere, sq)
        end
    end
end

Events.OnFillWorldObjectContextMenu.Add(onFill)
