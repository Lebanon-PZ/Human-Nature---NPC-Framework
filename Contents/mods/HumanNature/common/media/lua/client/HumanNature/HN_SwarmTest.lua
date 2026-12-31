require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local ST = {}
HN.SwarmTest = ST
ST.S, ST.PEOPLE, ST.ZOMBIES = 50, 10, 20
local busy = RT.testBusy
RT.testBusy = function() return ST.on ~= nil or busy() end

local function jobs()
    local out = {}
    for _, j in ipairs(HN.Sched ~= nil and HN.Sched.order or {}) do out[j.name] = j.ms end
    return out
end

function ST.run(player)
    player = player or getSpecificPlayer(0)
    if busy() or ST.on ~= nil then return RT.say(player, "SWARM TEST NOT RUN: a test is still going") end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local c = { ids = {}, zeds = {}, n = {}, door = {}, again = 0, looks = 0, crept = 0, onYou = 0, onThem = 0, nearer = 0, nearerYou = 0, errs = getLuaDebuggerErrorCount() }
    ST.on = c
    RT.inPlay = true
    for _ = 1, ST.PEOPLE do
        local sq = HN.Body.findFreeSquare(px, py, pz, 3, 10)
        local rec = sq ~= nil and RT.newPerson(sq) or nil
        if rec ~= nil then c.ids[#c.ids + 1] = rec.id end
    end
    for _ = 1, ST.ZOMBIES do
        local sq = HN.Body.findFreeSquare(px, py, pz, 12, 18)
        if sq ~= nil then c.zeds[#c.zeds + 1] = createZombie(sq:getX() + 0.5, sq:getY() + 0.5, pz, nil, 0, IsoDirections.S) end
    end
    local COUNT = { "gives up on the door", "is cornered", "goes quiet", "shoulders past", " trips", "into a wall", "is stuck", "a zombie notices", " dies" }
    for i = 1, #COUNT do c.n[i] = 0 end
    HN.countHook = function(msg)
        for i = 1, #COUNT do if string.find(msg, COUNT[i], 1, true) ~= nil then c.n[i] = c.n[i] + 1 end end
        if string.find(msg, COUNT[1], 1, true) ~= nil then
            local k = string.match(msg, "^(.- the door at %d+,%d+)") or msg
            if c.door[k] ~= nil and HN.now() - c.door[k] < 10000 then c.again = c.again + 1 end
            c.door[k] = HN.now()
        end
    end
    c.mark, c.jobs, c.at = RT.stressMark(), jobs(), getTimestampMs()
    RT.say(player, "Swarm test: " .. #c.ids .. " people, " .. #c.zeds .. " zombies, " .. ST.S .. " seconds")
    local function finish()
        local work = RT.stressRead(c.mark)
        local ms, after, top = getTimestampMs() - c.at, jobs(), {}
        for k, v in pairs(after) do top[#top + 1] = { k = k, v = (v - (c.jobs[k] or 0)) / ms * 1000 } end
        table.sort(top, function(a, b) return a.v > b.v end)
        ST.on, HN.countHook, RT.inPlay = nil, nil, nil
        for _, z in ipairs(c.zeds) do if z:getCurrentSquare() ~= nil then z:removeFromWorld() z:removeFromSquare() end end
        RT.dropPeople(c.ids)
        local words, dear = {}, {}
        for i = 1, #COUNT do words[i] = COUNT[i] .. " " .. c.n[i] end
        for i = 1, math.min(10, #top) do dear[i] = top[i].k .. " " .. HN.round(top[i].v * 10) / 10 end
        HN.log("SWARM TEST: " .. table.concat(words, ", ") .. "; the same door again " .. c.again)
        HN.log("SWARM TEST: ms a second by job: " .. table.concat(dear, ", "))
        HN.log("SWARM TEST: " .. work)
        local errs = getLuaDebuggerErrorCount() - c.errs
        local why = nil
        if errs > 0 then why = errs .. " Lua error(s)"
        elseif c.onThem == 0 then why = "no zombie ever went after one of them"
        elseif c.nearer > 20 and c.nearerYou * 2 > c.nearer then why = "zombies with one of them much nearer stay on you"
        elseif c.crept * 20 > c.looks then why = "they creep with a zombie at their heels"
        elseif c.again > 0 then why = "the same door given up twice running" end
        RT.say(player, "SWARM TEST " .. (why ~= nil and "FAIL: " .. why or "PASS") .. " (after them " .. c.onThem .. " looks, after you " .. c.onYou .. "; one of them much nearer: " .. c.nearer .. ", and still on you " .. c.nearerYou ..
            "; crept while chased " .. c.crept .. " of " .. c.looks .. "; same door again " .. c.again .. ")")
    end
    local function look()
        for _, z in ipairs(c.zeds) do
            if not z:isDead() and z:getCurrentSquare() ~= nil then
                local x, y, t = z:getX(), z:getY(), z:getTarget()
                local who = HN.Chase.chasing(z)
                if who ~= nil then c.onThem = c.onThem + 1 elseif t == player then c.onYou = c.onYou + 1 end
                local near, nb = nil, nil
                for _, id in ipairs(c.ids) do
                    local b = RT.bodies[id]
                    if b ~= nil and HN.Body.isAlive(b) and math.floor(b:getZ()) == math.floor(z:getZ()) then
                        local d = math.sqrt(HN.dist2(x, y, b:getX(), b:getY()))
                        if near == nil or d < near then near, nb = d, b end
                    end
                end
                if near ~= nil and near < 6 and math.sqrt(HN.dist2(x, y, player:getX(), player:getY())) > near + 4 and nb:CanSee(z) then
                    c.nearer = c.nearer + 1
                    if t == player then c.nearerYou = c.nearerYou + 1 end
                end
                if who ~= nil and RT.bodies[who] ~= nil and HN.dist2(x, y, RT.bodies[who]:getX(), RT.bodies[who]:getY()) < 64 then
                    c.looks = c.looks + 1
                    if RT.walkState(who).quiet then c.crept = c.crept + 1 end
                end
            end
        end
        if getTimestampMs() - c.at > ST.S * 1000 then return finish() end
        if not c.shot and getTimestampMs() - c.at > 12000 and HN.Auto ~= nil and HN.Auto.run ~= nil then
            c.shot = true
            getCore():TakeFullScreenshot("HN_swarm.png")
        end
        RT.after(1, look)
    end
    RT.after(2, look)
end

return ST
