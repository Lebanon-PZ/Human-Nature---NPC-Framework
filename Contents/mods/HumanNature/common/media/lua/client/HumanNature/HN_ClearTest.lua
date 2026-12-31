require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Clear"

local HN = HumanNature
local RT, Clear, Body = HN.RT, HN.Clear, HN.Body

local CT = {}
HN.ClearTest = CT
CT.R = 62
CT.ZEDS = 12
CT.PUT = 8
CT.BODIES = 4
CT.REACH = 9
CT.WAIT_MS = 45000

local floor = math.floor
local WAY = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }

local function bodiesAt(cx, cy, r)
    local n, cell = 0, getCell()
    for x = cx - r, cx + r do
        for y = cy - r, cy + r do
            local sq = cell:getGridSquare(x, y, 0)
            local l = sq ~= nil and sq:getDeadBodys() or nil
            if l ~= nil then n = n + l:size() end
        end
    end
    return n
end
CT.bodiesAt = bodiesAt
local function standing(cx, cy, r)
    local zl, n = getCell():getZombieList(), 0
    for i = 0, zl:size() - 1 do
        local z = zl:get(i)
        if z ~= nil and not z:isDead() and not Body.isNpcBody(z) and HN.dist2(z:getX(), z:getY(), cx, cy) <= r * r then n = n + 1 end
    end
    return n
end
local function failed()
    local l = {}
    for id in pairs(HN.disabled) do if string.sub(id, 1, 6) == "clear." then l[#l + 1] = id end end
    table.sort(l)
    return table.concat(l, ", ")
end

local function finish(player, word, text)
    local t = CT.t
    CT.t, RT.talkTesting = nil, nil
    if t ~= nil then
        for i = 1, #t.zeds do
            local z = t.zeds[i]
            if not z:isDead() and z:getCurrentSquare() ~= nil and HN.dist2(z:getX(), z:getY(), t.cx, t.cy) <= 30 * 30 then
                HN.tryOnce("cleartest.remove", function()
                    z:removeFromWorld()
                    z:removeFromSquare()
                end)
            end
        end
        if t.c ~= nil then Clear.forget(t.c) end
    end
    return RT.say(player, "CLEARED TEST " .. word .. ": " .. text)
end

local function look(player)
    local t = CT.t
    if t == nil then return end
    local gone, laid = Clear.count.gone - t.gone0, Clear.count.laid - t.laid0
    local late = getTimestampMs() - t.at > CT.WAIT_MS
    local bodies = CT.bodiesAt(t.cx, t.cy, CT.REACH + 6) - t.bodies0
    if not late and (t.c.owed >= 1 or bodies < laid) then return RT.after(3, function() look(player) end) end
    local left = standing(t.cx, t.cy, CT.REACH + 6)
    local said = gone + laid .. " of " .. CT.ZEDS .. " zombies taken from cleared ground " .. CT.R .. " tiles " .. t.way .. " of you (" .. bodies .. " lie dead there, " .. gone .. " gone), " .. left .. " still stand"
    local broke = failed()
    if broke ~= "" then return finish(player, "FAIL", "the game refused a call (" .. broke .. "); " .. said) end
    if gone + laid ~= CT.PUT then return finish(player, "FAIL", "it should be " .. CT.PUT .. "; " .. said) end
    if laid ~= CT.BODIES or bodies < CT.BODIES then return finish(player, "FAIL", "it should leave " .. CT.BODIES .. " bodies; " .. said) end
    if left ~= t.stood0 - CT.PUT then return finish(player, "FAIL", "it should leave " .. t.stood0 - CT.PUT .. " standing; " .. said) end
    return finish(player, "PASS", said .. ". Walk " .. t.way .. " to see the bodies")
end

function CT.run(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() or CT.t ~= nil then return RT.say(player, "Cleared test: a test is already running") end
    local px, py = floor(player:getX()), floor(player:getY())
    local cx, cy, way
    for d = 0, 7 do
        local a = d * math.pi / 4
        local sq = Body.freeNear(floor(px + math.cos(a) * CT.R), floor(py + math.sin(a) * CT.R), 0, 3)
        if sq ~= nil then
            cx, cy, way = sq:getX(), sq:getY(), WAY[d + 1]
            break
        end
    end
    if cx == nil then return RT.say(player, "CLEARED TEST NOT RUN: no open ground " .. CT.R .. " tiles from you is loaded") end
    if Clear.near(cx, cy, HN.worldMinutes()) ~= nil then return RT.say(player, "CLEARED TEST NOT RUN: somebody has cleared the ground " .. way .. " of you already; try somewhere else") end
    local t = { cx = cx, cy = cy, way = way, zeds = {}, at = getTimestampMs(), gone0 = Clear.count.gone, laid0 = Clear.count.laid }
    t.bodies0 = CT.bodiesAt(cx, cy, CT.REACH + 6)
    for i = 1, CT.ZEDS do
        local a, r = i * 2 * math.pi / CT.ZEDS, 2 + HN.mod(i, 3) * 2
        local sq = Body.freeNear(floor(cx + math.cos(a) * r), floor(cy + math.sin(a) * r), 0, 2)
        local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
        if z ~= nil then t.zeds[#t.zeds + 1] = z end
    end
    CT.t, RT.talkTesting = t, "cleared"
    if #t.zeds < CT.ZEDS then return finish(player, "NOT RUN", "no room for " .. CT.ZEDS .. " zombies " .. way .. " of you") end
    t.stood0 = standing(cx, cy, CT.REACH + 6)
    local hook = Clear.densityHook
    Clear.densityHook = function() return CT.PUT / (math.pi * CT.REACH * CT.REACH) end
    local c = Clear.won(nil, cx, cy, CT.PUT, HN.worldMinutes())
    Clear.densityHook = hook
    if c == nil then return finish(player, "FAIL", "no clearing could be made") end
    c.bod, c.who = CT.BODIES, "the Cleared test"
    t.c = c
    HN.log("Cleared test: " .. CT.ZEDS .. " zombies at " .. cx .. "," .. cy .. ", " .. CT.R .. " tiles " .. way .. " of you, on ground cleared of " .. CT.PUT)
    RT.after(3, function() look(player) end)
    return true
end

return CT
