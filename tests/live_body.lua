-- The body of tests/test_live.lua (see there): the living world stress test itself, tried on the made-up big map. It asks
-- whether the test runs to its end, reads what it should, puts everything back, and says FAIL when something is
-- wrong; what the world costs is for the game to say.
HN.TestWindow = { ROWS = { { tab = "World" }, { "x", "x" } }, ACTIONS = {} }
package.loaded["HumanNature/HN_TestWindow"] = true
dofile(LUA .. "/client/HumanNature/HN_LiveTest.lua")
H.expect(#HN.TestWindow.ROWS == 6 and HN.TestWindow.ROWS[2][2] == "live300" and HN.TestWindow.ROWS[3][2] == "live450" and HN.TestWindow.ROWS[5][2] == "live1500", "four buttons on the World page")
local S, Sp, P, LT = HN.Store, HN.Spawn, HN.Paper, HN.LiveTest
SandboxVars.Zombies = 4
local seed = 20261225
local function rnd()
    seed = seed * 16807
    seed = seed - math.floor(seed / 2147483647) * 2147483647
    return seed / 2147483647
end
ZombRand = function(n) return math.floor(rnd() * (n or 1)) end
Sp.rollHook = rnd
if HN.Happen ~= nil then HN.Happen.rollHook = rnd end
local mult, uncapped, saves, errs = 1, false, 0, 0
local gt = getGameTime
getGameTime = function()
    local g = gt()
    return setmetatable({ getTrueMultiplier = function() return mult end, setMultiplier = function(_, m) mult = m end }, { __index = g })
end
UIManager = setmetatable({ getSpeedControls = function() return { SetCurrentGameSpeed = function(_, k) mult = ({ 1, 5, 20, 40 })[k] end } end }, { __index = UIManager or {} })
getPerformance = function() return { isFramerateUncapped = function() return uncapped end, setFramerateUncapped = function(_, v) uncapped = v end } end
saveGame = function() saves = saves + 1 nowMs = nowMs + 300 end
getLuaDebuggerErrorCount = function() return errs end
LT.WITHOUT, LT.WITH = { 4, 4, 4, 4 }, { 10, 20, 60, 60 }
-- one-hour days, at whatever speed the game is put to
local nextHour = math.floor(worldHours) + 1
local function run(secs, each)
    for i = 1, secs * 20 do
        nowMs = nowMs + 50
        worldHours = worldHours + 0.05 * mult / 150
        fire("OnTick")
        if worldHours >= nextHour then nextHour = nextHour + 1 fire("EveryHours") if HN.mod(nextHour, 24) == 0 then fire("EveryDays") end end
        if each ~= nil and each() then return i / 20 end
    end
    return nil
end
local P0 = getSpecificPlayer(0)
if LIVE_CASE == 1 then
H.clear()
HN.TestWindow.ACTIONS.live300(nil, P0)
H.expect(HN.RT.testBusy() == true and uncapped == true, "pressed: a test is running, the limit on the frame rate is lifted")
H.expect(HN.Stance == nil or HN.RT.inPlay == true, "and people take notice as in play")
run(8)
HN.TestWindow.ACTIONS.live900(nil, P0)
H.expect(H.logged("Living world 900: a test is already running"), "a second one is refused")
local n0 = S.count()
H.expect(n0 == 0, "nobody is there for the first readings (" .. n0 .. ")")
local took = run(900, function() return LT.run == nil end)
H.expect(took ~= nil, "it comes to its end by itself (" .. tostring(took) .. " s)")
H.expect(saves == 2 and mult == 1 and uncapped == false and HN.countHook == nil and HN.RT.testBusy() == false, "two saves; speed, frame limit and all the rest are put back")
local said = nil
for _, l in ipairs(H.log) do if string.find(l, "LIVING WORLD 300 PASS", 1, true) or string.find(l, "LIVING WORLD 300 FAIL", 1, true) then said = l end end
io.write((said or "NOTHING SAID") .. "\n")
for _, l in ipairs(H.log) do if string.find(l, "LIVING WORLD 300: ", 1, true) then io.write("  " .. string.sub(l, 1, 420) .. "\n") end end
H.expect(said ~= nil and string.find(said, "PASS", 1, true) ~= nil, "300 people: PASS")
H.expect(S.count() > 250, "they stay (" .. S.count() .. ")")
end
-- something breaks: it says so (a fresh world each: this map has not the houses for two of them)
local function broken(what, with, set)
    LT.WITHOUT, LT.WITH = { 1, 1, 1, 1 }, with
    H.clear()
    LT.go(P0, 300)
    local done = false
    run(900, function() if not done and LT.run ~= nil and LT.run.p0 ~= nil then done = true set() end return LT.run == nil end)
    local l0 = nil
    for _, l in ipairs(H.log) do if string.find(l, "LIVING WORLD 300 FAIL", 1, true) then l0 = l end end
    H.expect(l0 ~= nil and string.find(l0, what, 1, true) ~= nil, "it says so: " .. what .. " (" .. string.sub(tostring(l0), 1, 200) .. ")")
end
if LIVE_CASE == 2 then broken("3 Lua error(s)", { 2, 2, 2, 2 }, function() errs = errs + 3 end) end
if LIVE_CASE == 3 then broken("they hardly ate or drank", { 5, 10, 30, 60 }, function() HN.Sched.jobs["paper.hour"].fn = function() end end) end
if LIVE_CASE == 4 then broken("left out", { 5, 5, 60, 60 }, function() HN.Sched.listeners.hour[1].fn = function() nowMs = nowMs + 100 end end) end
H.done()
