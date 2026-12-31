require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"
require "HumanNature/HN_TestWindow"

local HN = HumanNature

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
