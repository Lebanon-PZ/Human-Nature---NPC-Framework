require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local FT = {}
HN.FeedTest = FT
FT.MOST_S = 45
local busy = RT.testBusy
RT.testBusy = function() return FT.on or busy() end

function FT.run(player)
    player = player or getSpecificPlayer(0)
    if FT.on then return RT.say(player, "FEED TEST NOT RUN: one is still going") end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local sq = HN.Body.findFreeSquare(px, py, pz, 5, 9)
    local rec = sq ~= nil and RT.newPerson(sq) or nil
    if rec == nil or RT.bodies[rec.id] == nil then return RT.say(player, "FEED TEST NOT RUN: no room") end
    FT.on = true
    local x, y = sq:getX(), sq:getY()
    local zeds = {}
    for _ = 1, 2 do
        local s = HN.Body.findFreeSquare(x, y, pz, 3, 4)
        if s ~= nil then zeds[#zeds + 1] = createZombie(s:getX() + 0.5, s:getY() + 0.5, pz, nil, 0, IsoDirections.S) end
    end
    RT.after(0.3, function() RT.die(rec, "for the feed test") end)
    local began = HN.now()
    local function finish(text)
        FT.on = nil
        for _, z in ipairs(zeds) do if z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        for dx = -2, 2 do
            for dy = -2, 2 do
                local s = getCell():getGridSquare(x + dx, y + dy, pz)
                local d = s ~= nil and s:getDeadBody() or nil
                if d ~= nil then s:removeCorpse(d, false) end
            end
        end
        RT.say(player, "FEED TEST " .. text)
    end
    local function look()
        local words = {}
        for i, z in ipairs(zeds) do
            words[i] = tostring(z:getCurrentStateName())
            if z:getEatBodyTarget() ~= nil and words[i] == "ZombieEatBodyState" then
                if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_feed.png") end
                return RT.after(1, function() finish("PASS: one is eating after " .. HN.round((HN.now() - began) / 1000) .. " s") end)
            end
        end
        if HN.now() - began > FT.MOST_S * 1000 then return finish("FAIL: nobody eats (" .. table.concat(words, ", ") .. ")") end
        RT.after(1, look)
    end
    RT.after(2, look)
end

return FT
