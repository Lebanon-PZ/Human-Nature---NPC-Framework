-- Human Nature: tests that run themselves (v0.2.77, debug only).
--
-- Joe: "whats stopping you from launching the game, opening the save yourself, running
-- the tests yourself, then closing the game or reloading the game to apply fixes".
--
-- A list of steps is left in a small file. In the world, this file presses each step's
-- button in the test window's own list (Win.ACTIONS: the very code a click runs), waits
-- for the test to answer for itself, writes the answer to a second file, and goes on.
-- Nothing here knows any test: it presses, listens to the mod's own log lines for the
-- words every test already ends on, and writes them down.
--
-- The three files, in Zomboid/mod_storage/humannature/:
--    HumanNature_auto.txt        the order: one line, a run number then the steps.
--                                "31 god:on invisible:on do:spawn wait:8 combat gun quit"
--    HumanNature_auto_out.txt    the answers, one line added per step; "DONE 31" ends it
--    HumanNature_auto_state.txt  "31 6": run 31 goes on at step 6. That is how a run
--                                carries on after "reload" (the mod's files read again)
--                                or after the game is closed and opened.
-- A step is:
--    a button's name from the test window ("gunfight")   pressed, then waited on until
--                                                        it answers (Auto.TIMEOUT_S most)
--    do:<button>        pressed, not waited on (do:spawn, do:givePistol)
--    wait:<seconds>
--    invisible:on|off   god:on|off   heal      the debug cheats the tests ask for
--    hour:<0-23>        the clock is put to this hour (GameTime.setTimeOfDay(float))
--    place:<tiles>      a new survivor that far off down open ground, facing the player
--    go:<x>,<y>         (v0.3.3) you are put on this square of the ground floor. Give the map a wait: to load
--    kitchen            (v0.3.30) you are put in the nearest house with a kitchen and a bedroom. Give the map a wait:
--    zeds               (v0.3.3) every zombie body about goes to the console: where, in what, ours or not
--    clear              (v0.3.0) every zombie about is taken away: tests about talk want peace and quiet
--    face               the nearest survivor is turned to face the player: several tests
--                       want to be seen first ("stand in front of them"). Follow it with
--                       a wait: of a few seconds, for their eyes to catch up
--    speed:<1-4>        (v0.2.101) the game's own speed buttons: 1 normal, 4 the fastest. wait: goes
--                       on counting real seconds
--    clock              (v0.2.101) what time it is in the game, and at what speed
--    do:farReal ... visit  (v0.2.103; not buttons) two people made far away; move the clock with hour:
--                       steps, then go and see one of them
--    river              (v0.2.102; not a button, it turns ground into a pond for a minute) bad water
--                       drunk from open water by someone dying of thirst
--    corpse             (v0.2.101; not a button, it kills the nearest survivor) what is on the body
--                       of someone who died with a bag on their back
--    shot:<name>        (v0.2.95) the game takes a picture of itself: Zomboid/Screenshots/HN_<name>.png.
--                       A picture taken from outside shows only the loading screen when the
--                       game is full screen. For a picture in the middle of a test, press
--                       it with do: and then wait and shot ("do:pack wait:3 shot:drink")
--    reload             save, read the mod's files again, come back, carry on
--    quit               save and close the game
-- The answer's word is the worst one heard: FAIL, NOT RUN, NOT PROVEN, NOT DONE, PASS;
-- NO ANSWER when a test said none of them. With it: how many Lua errors the game
-- counted during the step, and the lines that carried the words.
--
-- What this cannot do: the game's loading screen ends on a real mouse click ("Click to
-- start"; GameLoadingState.update reads the mouse and nothing else), so whoever starts
-- the game clicks once. tools/autotest.sh does all of it from outside: the order, the
-- game, the click, the wait, the answers.
--
-- Break on error (Joe, 2026-12-24: "in debug, when there's an error, it starts with
-- break on error and the console pops up. That's what's stopping it"). In debug mode the
-- game stops in its Lua debugger at every error, from any mod, until someone presses
-- Resume. While an order waits unfinished that is switched off as early as a mod can
-- (HN_AutoOrder.lua, a shared file: it says how and what it cannot reach), and again
-- here when an order is found with the world already up. It is switched back on when
-- the order is done. With no unfinished order the box is never touched.
--
-- Only with the game's debug mode on, in single player, and only when the order file is
-- there: a player never has one. Without it this file does one "is the file there?" as
-- the world opens and nothing after.
--
-- Call rate: with the order file there, one small file read every game minute (about
-- 2.5 s) while no run is on, to see a new order. During a run: one look every half
-- second (Auto.STEP_S), and one compare per log line. None of it per frame.
--
-- Game calls (javap, 42.23): ModStorage.exists / reader / writer / appender,
-- IsoGameCharacter.setInvisible(boolean) / setGodMod(boolean), faceLocationF (as HN_Runtime's tests),
-- BodyDamage.RestoreToFullHealth(), the global getLuaDebuggerErrorCount(),
-- UIManager.setShowLuaDebuggerOnError(boolean) (static; vanilla's DebugToolstrip calls it),
-- Core.quit() (as HN_Reload does) and Core.quitToDesktop() (HN_Reload, in the menu).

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
Auto.START_S = 10    -- after the world opens, before the first step: survivors get their bodies
Auto.STEP_S = 0.5    -- one look this often while a run is on
Auto.QUIET_S = 3     -- no new answer for this long, and nothing running: the test is over
Auto.SILENT_S = 30   -- pressed, nothing running, nothing said: not a test that answers
Auto.TIMEOUT_S = 320 -- the longest any one test is waited on
Auto.LONG = { day = 6000, cartrip = 480 } -- (v0.2.104) ... but for these (the mod's clock: on fast forward it runs as fast as the game)
Auto.DO_S = 1.5      -- after a do: step
Auto.KEEP = 12       -- answer lines kept per step

Auto.RANK = { ["PASS"] = 1, ["NOT DONE"] = 2, ["NOT PROVEN"] = 3, ["NOT RUN"] = 4, ["FAIL"] = 5 }

Auto.run = nil  -- { id, steps, i, tally }
Auto.cur = nil  -- the step in hand
Auto.armed = false
Auto.upAt = nil

Auto.parse, Auto.pending = Order.parse, Order.pending -- (read in HN_AutoOrder.lua)

-- The word a log line carries, or nil. A self-test's "7 of 8 OK" is a FAIL.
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

-- Every line the mod logs, while a test step is in hand: the ones with a word are kept.
local function onLog(msg)
    local c = Auto.cur
    if c == nil or c.kind ~= "test" then return end
    local v = Auto.verdict(msg)
    if v == nil then return end
    c.lastAt = HN.now()
    if c.verdict == nil or Auto.RANK[v] > Auto.RANK[c.verdict] then c.verdict = v end
    if #c.lines < Auto.KEEP then c.lines[#c.lines + 1] = msg end
end

-- What a button is handed as "the window" when the window is not open: the player, and
-- nothing else. A button that needs the real window fails, and its step says ERROR.
local function windowFor(player)
    local Win = HN.TestWindow
    if Win ~= nil and Win.instance ~= nil then return Win.instance end
    return { chr = player, stopPick = function() end, setStatus = function() end }
end

-- Start a step. Returns its record.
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
        -- (v0.2.85) the clock put to this hour: tests that need to be seen fail in the dark
        getGameTime():setTimeOfDay(tonumber(arg) or 12)
        c.kind, c.verdict = "set", "SET"
    elseif key == "shot" then
        getCore():TakeFullScreenshot("HN_" .. string.gsub(arg, "[^%w]", "") .. ".png")
        c.kind, c.verdict = "set", "SET"
    elseif key == "speed" then
        -- (v0.2.104: the button sets both; the call alone puts the speed back to 1)
        local n = tonumber(arg) or 1
        UIManager.getSpeedControls():SetCurrentGameSpeed(n)
        getGameTime():setMultiplier(({ 1, 5, 20, 40 })[n] or 1)
        c.kind, c.verdict = "set", "SET"
    elseif key == "place" then
        -- (v0.2.86) a new survivor this many tiles off down open ground, facing the player
        -- and the tests that follow take this one, not whoever stands nearest
        local made = RT.spawnInSight(player, tonumber(arg) or 5)
        RT.testPick = made ~= nil and made.id or nil
        c.kind, c.verdict = "set", made ~= nil and "SET" or "NO OPEN GROUND"
    elseif step == "clock" then
        local h = getGameTime():getTimeOfDay()
        c.kind, c.verdict = "set", "it is " .. math.floor(h) .. ":" .. string.sub("0" .. math.floor((h - math.floor(h)) * 60), -2) .. ", speed " .. tostring(UIManager.getSpeedControls():getCurrentGameSpeed())
    elseif string.find(step, "^go:%d+,%d+$") ~= nil then -- (v0.3.3) you are put there
        local gx, gy = string.match(step, "^go:(%d+),(%d+)$")
        player:teleportTo(tonumber(gx) + 0.5, tonumber(gy) + 0.5, 0)
        c.kind, c.verdict = "set", "SET"
    elseif step == "kitchen" then -- (v0.3.30) you are put in the nearest house with a kitchen and a bedroom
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
    elseif step == "zeds" then -- (v0.3.3) every zombie body about, ours too: what they wear, and whether they are ours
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
            Auto.cur = c -- (the button may answer before it returns)
            local ok, said = pcall(fn, windowFor(player), player)
            if not ok then
                c.kind, c.verdict = "set", "ERROR"
                c.lines[#c.lines + 1] = tostring(said)
            elseif said ~= nil then
                c.said = tostring(said)
                -- a self-test hands its last line back instead of logging it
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

-- Is the step in hand over?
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

-- One line per step, then the lines that carried the words.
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
    UIManager.setShowLuaDebuggerOnError(true) -- (the order is done: errors stop in the debugger again)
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
            -- written down first: the world is gone before anything else can be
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

-- Is there an order that is not finished? Start it, or carry it on.
function Auto.check()
    if Auto.run ~= nil then return end
    local id, steps, at = Auto.pending()
    if id == nil then return end
    UIManager.setShowLuaDebuggerOnError(false) -- (an order left while the world was already up)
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
