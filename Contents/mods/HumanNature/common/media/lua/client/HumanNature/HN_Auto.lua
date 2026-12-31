require "HumanNature/HN_Core"
require "HumanNature/HN_AutoOrder"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TestWindow"
require "HumanNature/HN_Reload"

local HN = HumanNature
local RT = HN.RT
local Order = HN.AutoOrder

local Auto = {}
HN.Auto = Auto

Auto.CMD, Auto.OUT, Auto.STATE = Order.CMD, "HumanNature_auto_out.txt", Order.STATE
Auto.START_S = 10
Auto.STEP_S = 0.5
Auto.QUIET_S = 3
Auto.SILENT_S = 30
Auto.TIMEOUT_S = 320
Auto.LONG = { day = 6000, cartrip = 480, driver = 900, getout = 400, carown = 900 }
Auto.DO_S = 1.5
Auto.KEEP = 12

Auto.RANK = { ["PASS"] = 1, ["NOT DONE"] = 2, ["NOT PROVEN"] = 3, ["NOT RUN"] = 4, ["FAIL"] = 5 }

Auto.run = nil
Auto.cur = nil
Auto.armed = false
Auto.upAt = nil

Auto.parse, Auto.pending = Order.parse, Order.pending

function Auto.verdict(line)
    if string.find(line, "FAIL", 1, true) ~= nil then return "FAIL" end
    if string.find(line, "NOT RUN", 1, true) ~= nil then return "NOT RUN" end
    if string.find(line, "NOT PROVEN", 1, true) ~= nil then return "NOT PROVEN" end
    if string.find(line, "NOT DONE", 1, true) ~= nil then return "NOT DONE" end
    if string.find(line, "PASS", 1, true) ~= nil then return "PASS" end
    local n, m = string.match(line, "(%d+) of (%d+) OK")
    if n ~= nil then
        if n == m then return "PASS" end
        return "FAIL"
    end
    if string.find(line, "a test is already running", 1, true) ~= nil then return "NOT RUN" end
    return nil
end

local function put(name, text)
    local w = getModStorage():writer(name)
    w:write(text)
    w:close()
end

function Auto.say(text)
    local w = getModStorage():appender(Auto.OUT)
    w:write(text .. "\n")
    w:close()
end

local function errorCount()
    local n = 0
    pcall(function() n = getLuaDebuggerErrorCount() end)
    return n
end

local function onLog(msg)
    local c = Auto.cur
    if c == nil or c.kind ~= "test" then return end
    local v = Auto.verdict(msg)
    if v == nil then return end
    c.lastAt = HN.now()
    if c.verdict == nil or Auto.RANK[v] > Auto.RANK[c.verdict] then c.verdict = v end
    if #c.lines < Auto.KEEP then c.lines[#c.lines + 1] = msg end
end

local function windowFor(player)
    local Win = HN.TestWindow
    if Win ~= nil and Win.instance ~= nil then return Win.instance end
    return { chr = player, stopPick = function() end, setStatus = function() end }
end

function Auto.begin(step, now, player)
    local c = { name = step, at = now, lastAt = now, lines = {}, errs0 = errorCount() }
    local key, arg = string.match(step, "^(%a+):(.+)$")
    if key == "wait" then
        c.kind, c.till = "wait", now + (tonumber(arg) or 1) * 1000
    elseif key == "invisible" or key == "god" then
        local on = arg == "on"
        if key == "invisible" then player:setInvisible(on) else player:setGodMod(on) end
        c.kind, c.verdict = "set", "SET"
    elseif key == "hour" then
        getGameTime():setTimeOfDay(tonumber(arg) or 12)
        c.kind, c.verdict = "set", "SET"
    elseif key == "shot" then
        getCore():TakeFullScreenshot("HN_" .. string.gsub(arg, "[^%w]", "") .. ".png")
        c.kind, c.verdict = "set", "SET"
    elseif key == "speed" then
        local n = tonumber(arg) or 1
        UIManager.getSpeedControls():SetCurrentGameSpeed(n)
        getGameTime():setMultiplier(({ 1, 5, 20, 40 })[n] or 1)
        c.kind, c.verdict = "set", "SET"
    elseif key == "place" then
        local made = RT.spawnInSight(player, tonumber(arg) or 5)
        RT.testPick = made ~= nil and made.id or nil
        c.kind, c.verdict = "set", made ~= nil and "SET" or "NO OPEN GROUND"
    elseif step == "clock" then
        local h = getGameTime():getTimeOfDay()
        c.kind, c.verdict = "set", "it is " .. math.floor(h) .. ":" .. string.sub("0" .. math.floor((h - math.floor(h)) * 60), -2) .. ", speed " .. tostring(UIManager.getSpeedControls():getCurrentGameSpeed())
    elseif string.find(step, "^go:%d+,%d+$") ~= nil then
        local gx, gy = string.match(step, "^go:(%d+),(%d+)$")
        player:teleportTo(tonumber(gx) + 0.5, tonumber(gy) + 0.5, 0)
        c.kind, c.verdict = "set", "SET"
    elseif step == "kitchen" then
        local all, px, py, best, bd = ArrayList.new(), player:getX(), player:getY(), nil, nil
        getWorld():getMetaGrid():getBuildingsIntersecting(math.floor(px) - 400, math.floor(py) - 400, 801, 801, all)
        for i = 0, all:size() - 1 do
            local def = all:get(i)
            local rds, k, b = def:getRooms(), nil, false
            for r = 0, rds:size() - 1 do
                local rd = rds:get(r)
                local name = tostring(rd:getName())
                if name == "kitchen" and rd:getZ() == 0 then k = rd elseif name == "bedroom" then b = true end
            end
            if k ~= nil and b then
                local x, y = k:getX() + math.floor(k:getW() / 2), k:getY() + math.floor(k:getH() / 2)
                local d = HN.dist2(px, py, x, y)
                if bd == nil or d < bd then best, bd = { x, y }, d end
            end
        end
        if best ~= nil then player:teleportTo(best[1] + 0.5, best[2] + 0.5, 0) end
        c.kind, c.verdict = "set", best ~= nil and "SET " .. best[1] .. "," .. best[2] or "NONE NEAR"
    elseif step == "zeds" then
        local list, n = getCell():getZombieList(), 0
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and not z:isDead() then
                n = n + 1
                local d = math.sqrt(HN.dist2(z:getX(), z:getY(), player:getX(), player:getY()))
                HN.dlog("zeds: " .. math.floor(z:getX()) .. "," .. math.floor(z:getY()) .. " (" .. math.floor(d) .. " off), clothes " .. tostring(RT.outfitKey(z:getPersistentOutfitID())) .. (HN.Body.isNpcBody(z) and ", OURS" or "") .. (HN.Left.found ~= nil and HN.Left.found[RT.outfitKey(z:getPersistentOutfitID()) or 0] ~= nil and ", LEFT" or ""))
            end
        end
        c.kind, c.verdict = "set", "THERE ARE " .. n
    elseif step == "clear" then
        local list, n = getCell():getZombieList(), 0
        for i = list:size() - 1, 0, -1 do
            local z = list:get(i)
            if z ~= nil and not z:isDead() and not HN.Body.isNpcBody(z) then
                HN.dlog("clear: a zombie at " .. math.floor(z:getX()) .. "," .. math.floor(z:getY()) .. ", clothes " .. tostring(RT.outfitKey(z:getPersistentOutfitID())) .. " (" .. tostring(z:getOutfitName()) .. ")")
                z:removeFromWorld()
                z:removeFromSquare()
                n = n + 1
            end
        end
        c.kind, c.verdict = "set", "TOOK AWAY " .. n
    elseif step == "heal" then
        player:getBodyDamage():RestoreToFullHealth()
        c.kind, c.verdict = "set", "SET"
    elseif step == "face" then
        local id = RT.nearestRecordWithBody(player:getX(), player:getY())
        local body = id ~= nil and RT.bodies[id] or nil
        c.kind, c.verdict = "set", "NO SURVIVOR"
        if body ~= nil then
            body:faceLocationF(player:getX(), player:getY())
            c.verdict = "SET"
        end
    elseif step == "armourfit" then
        HN.CarArmourTest.FIT = true
        c.kind, c.verdict = "set", "SET"
    elseif key == "evencar" then
        HN.Drive.OWN = arg ~= "1"
        c.kind, c.verdict = "set", "SET"
    elseif key == "jobscar" then
        HN.CarJobsTest.CAR = arg ~= "" and arg or "Base.CarNormal"
        c.kind, c.verdict = "set", "SET"
    elseif step == "openroad" then
        local ok, said = pcall(HN.DriveTest.openRoad, player)
        c.kind, c.verdict = "set", ok and tostring(said) or "ERROR " .. tostring(said)
    elseif key == "tick" then
        local n = tonumber(arg) or 1
        HN.Drive.EVERY = n > 1 and n or nil
        c.kind, c.verdict = "set", "SET"
    elseif key == "feat" then
        HN.CarFeatTest.ONLY = arg
        c.kind, c.verdict = "set", "SET"
    elseif key == "truck" then
        HN.CarFeatTest.TRUCK = arg
        c.kind, c.verdict = "set", "SET"
    elseif key == "trailer" then
        HN.CarFeatTest.TRAILER = arg
        c.kind, c.verdict = "set", "SET"
    elseif key == "driveto" then
        local x, y = string.match(arg, "^(%d+),(%d+)$")
        HN.ChauffeurTest.DEST = x ~= nil and { x = tonumber(x), y = tonumber(y) } or nil
        c.kind, c.verdict = "set", "SET"
    elseif key == "far" then
        HN.DriveTest.FAR = tonumber(arg)
        if HN.DriveTest.FAR ~= nil and HN.DriveTest.FAR < 50 then HN.DriveTest.FAR = nil end
        c.kind, c.verdict = "set", "SET"
    elseif key == "prop" or key == "survey" then
        local ok, said = pcall(key == "prop" and HN.DriveTest.prop or HN.DriveTest.survey, player, arg)
        c.kind, c.verdict = "set", ok and tostring(said) or "ERROR " .. tostring(said)
    elseif key == "course" then
        c.kind = "test"
        Auto.cur = c
        local ok, said = pcall(HN.DriveTest.course, player, arg)
        if not ok then
            c.kind, c.verdict = "set", "ERROR"
            c.lines[#c.lines + 1] = tostring(said)
        end
    elseif step == "quit" or step == "reload" then
        c.kind = "leave"
    else
        local id, kind = step, "test"
        if key == "do" then id, kind = arg, "do" end
        local fn = HN.TestWindow ~= nil and HN.TestWindow.ACTIONS[id] or nil
        if fn == nil then
            c.kind, c.verdict = "set", "NO SUCH BUTTON"
        else
            c.kind = kind
            Auto.cur = c
            local ok, said = pcall(fn, windowFor(player), player)
            if not ok then
                c.kind, c.verdict = "set", "ERROR"
                c.lines[#c.lines + 1] = tostring(said)
            elseif said ~= nil then
                c.said = tostring(said)
                local v = Auto.verdict(c.said)
                if v ~= nil and kind == "test" then
                    if c.verdict == nil or Auto.RANK[v] > Auto.RANK[c.verdict] then c.verdict = v end
                    if #c.lines < Auto.KEEP then c.lines[#c.lines + 1] = c.said end
                end
            end
        end
    end
    return c
end

function Auto.over(c, now)
    if c.kind == "set" then return true end
    if c.kind == "wait" then
        if now < c.till then return false end
        c.verdict = "WAITED"
        return true
    end
    if c.kind == "do" then
        if now - c.at < Auto.DO_S * 1000 then return false end
        c.verdict = "DONE"
        return true
    end
    local busy = RT.testBusy() or (HN.Checks ~= nil and HN.Checks.run ~= nil)
    if not busy and c.verdict ~= nil and now - c.lastAt >= Auto.QUIET_S * 1000 then return true end
    local most = Auto.LONG[c.name] or Auto.TIMEOUT_S
    if now - c.at >= most * 1000 then
        c.verdict = c.verdict or "NO ANSWER"
        if busy then c.lines[#c.lines + 1] = "(still running after " .. most .. " s)" end
        return true
    end
    if not busy and c.verdict == nil and now - c.at >= Auto.SILENT_S * 1000 then
        c.verdict = "NO ANSWER"
        return true
    end
    return false
end

function Auto.record(run, c, now)
    local errs = errorCount() - c.errs0
    local secs = math.floor((now - c.at) / 100 + 0.5) / 10
    local line = "STEP " .. run.i .. "/" .. #run.steps .. " | " .. c.name .. " | " .. tostring(c.verdict) .. " | " .. secs .. " s | errors +" .. errs
    for i = 1, #c.lines do line = line .. "\n    " .. c.lines[i] end
    if #c.lines == 0 and c.said ~= nil then line = line .. "\n    (" .. c.said .. ")" end
    Auto.say(line)
    local t = run.tally
    if c.kind == "test" then
        if c.verdict == "PASS" then t.pass = t.pass + 1 elseif c.verdict == "FAIL" or c.verdict == "ERROR" then t.fail = t.fail + 1 else t.other = t.other + 1 end
    elseif c.verdict == "ERROR" or c.verdict == "NO SUCH BUTTON" then
        t.fail = t.fail + 1
    end
    t.errs = t.errs + errs
end

local function finish(run, text)
    Auto.say(text)
    put(Auto.STATE, run.id .. " " .. (#run.steps + 1))
    Auto.run, Auto.cur = nil, nil
    HN.logHook = nil
    RT.testPick = nil
    UIManager.setShowLuaDebuggerOnError(true)
end

function Auto.tick()
    local run = Auto.run
    if run == nil then return end
    local player = getSpecificPlayer(0)
    if not RT.active or player == nil then
        finish(run, "DONE " .. run.id .. ": NOT RUN, Human Nature is not running in this world")
        return
    end
    local now = HN.now()
    local c = Auto.cur
    if c == nil then
        if run.i > #run.steps then
            local t = run.tally
            finish(run, "DONE " .. run.id .. ": " .. t.pass .. " passed, " .. t.fail .. " failed, " .. t.other .. " without a clear answer, " .. t.errs .. " Lua errors (since the last reload)")
            return
        end
        c = Auto.begin(run.steps[run.i], now, player)
        Auto.cur = c
        if c.kind == "leave" then
            put(Auto.STATE, run.id .. " " .. (run.i + 1))
            Auto.say("STEP " .. run.i .. "/" .. #run.steps .. " | " .. c.name .. " | LEAVING")
            Auto.run, Auto.cur = nil, nil
            HN.logHook = nil
            if c.name == "quit" then
                HN.Reload.leave("exit")
                setGameSpeed(1)
                pauseSoundAndMusic()
                setShowPausedMessage(true)
                getCore():quit()
            else
                Auto.say("    " .. tostring(HN.Reload.now()))
            end
            return
        end
    end
    if Auto.over(c, now) then
        Auto.record(run, c, now)
        run.i = run.i + 1
        put(Auto.STATE, run.id .. " " .. run.i)
        Auto.cur = nil
    end
    RT.after(Auto.STEP_S, Auto.tick)
end

function Auto.check()
    if Auto.run ~= nil then return end
    local id, steps, at = Auto.pending()
    if id == nil then return end
    UIManager.setShowLuaDebuggerOnError(false)
    Auto.run = { id = id, steps = steps, i = at, tally = { pass = 0, fail = 0, other = 0, errs = 0 } }
    Auto.cur = nil
    HN.logHook = onLog
    Auto.say("RUN " .. id .. ": " .. #steps .. " steps, from step " .. at .. ", Human Nature v" .. tostring(HN.VERSION))
    Auto.tick()
end

function Auto.minute()
    if Auto.upAt == nil or HN.now() - Auto.upAt < Auto.START_S * 1000 then return end
    HN.tryOnce("auto.check", Auto.check)
end

function Auto.onStart()
    Auto.run, Auto.cur = nil, nil
    if not isDebugEnabled() or isClient() then return end
    if not getModStorage():exists(Auto.CMD) then return end
    Auto.upAt = HN.now()
    Auto.say("WORLD UP")
    if not Auto.armed then
        Auto.armed = true
        Events.EveryOneMinute.Add(Auto.minute)
    end
    HN.log("self-running tests: watching for an order (" .. Auto.CMD .. ")")
end

Events.OnGameStart.Add(function() HN.tryOnce("auto.start", Auto.onStart) end)

return Auto
