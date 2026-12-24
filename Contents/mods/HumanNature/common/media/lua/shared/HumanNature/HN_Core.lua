-- Human Nature: core. Version, logging, the fail-once guard, settings, small math.
-- Call rate: this file runs once at load. It adds no events.
-- Checked against game 42.23.0 (projectzomboid.jar decompiled with CFR 0.152).

HumanNature = HumanNature or {}
local HN = HumanNature

HN.VERSION = "0.2.118"
HN.TAG = "[HumanNature]"

-- Settings. Read at OnGameStart (sandbox values are fixed when the world is made).
HN.enabled = true
HN.debug = false

-- Guard: an engine call that throws once is logged once and retired for the session.
-- Kahlua logs Java exceptions even inside pcall, so a call that keeps failing would
-- spam the console every pass. This stops that after the first failure.
HN.disabled = HN.disabled or {}

-- (v0.2.77) HN.logHook: the self-running tests (HN_Auto.lua) listen here while a run is
-- on, and only then. One compare with nil per log line otherwise.
function HN.log(msg)
    print(HN.TAG .. " " .. msg)
    if HN.logHook ~= nil then HN.logHook(msg) end
    if HN.countHook ~= nil then HN.countHook(msg) end -- (v0.2.104: the Day test counts what happens)
end

function HN.dlog(msg)
    if HN.debug then print(HN.TAG .. " " .. msg) end
end

-- Passes every return value of fn through on success.
local function tryFinish(id, ok, ...)
    if ok then return ... end
    HN.disabled[id] = true
    HN.log(id .. " failed, disabled for this session: " .. tostring((...)))
    return nil
end

-- The mod's clock (v0.1.55): game time, in ms. Every timer in the mod (sight,
-- memory, chasing, walking, hearing, coughs) reads HN.now(), never the real clock,
-- so on fast-forward survivors think and forget at the game's pace, and in a pause
-- nothing of theirs runs out.
--  * HN.now() = the real clock + an offset. At normal speed with no pause the offset
--    stays 0 and HN.now() is the real clock.
--  * HN.tick runs at the scheduler's pace, 4 times a second, up to 10 on fast-forward
--    (see HN_Sched). Since the last read:
--    the game was paused, or no pass ran for over PAUSE_MS (the game stops passes
--    while paused): the gap is taken off, so game time stood still.
--    Fast-forward (speed 5, 20 or 40: GameTime.getTrueMultiplier): the gap is
--    added (speed - 1) more times, so game time ran that much faster.
--  * HN.speed: the speed read at the last pass (1 = normal).
-- Call rate: HN.now is plain math (one real-clock read). HN.tick: plain math, once
-- per clock read; the two game calls it needs are made by the caller.
HN.PAUSE_MS = 3000
HN.offset, HN.lastReal, HN.speed = 0, nil, 1
HN.watchGap = 1000      -- game ms the last watchdog pass covered (set by HN_Runtime)

-- (v0.1.96, Joe's ally test: a crash, "__mul not defined", that switched fleeing off)
-- The game's Lua (Kahlua) does % the Java way: the answer takes the sign of the left
-- side, so (-1) % 8 is -1 there, where Lua 5.1 (our harness) says 7. Every % in the
-- mod goes through here: Lua 5.1's rule, the same in the game and the harness.
function HN.mod(a, b)
    return a - math.floor(a / b) * b
end

-- (v0.2.103) The world's clock, in game minutes, and the hour of the day. HN.shift: minutes a
-- test runs ahead of it (the Far test lives two days in one go); 0 in play.
HN.shift = 0
function HN.worldMinutes() return getGameTime():getWorldAgeHours() * 60 + HN.shift end
function HN.hourOfDay()
    local h = getGameTime():getTimeOfDay()
    if HN.shift == 0 then return h end
    return HN.mod(h + HN.shift / 60, 24)
end

function HN.now()
    return getTimestampMs() + HN.offset
end

function HN.tick(real, speed, paused)
    if speed == nil or speed < 1 then speed = 1 end
    if HN.lastReal ~= nil then
        local gap = real - HN.lastReal
        if paused or gap > HN.PAUSE_MS then
            HN.offset = HN.offset - gap
        elseif gap > 0 and speed > 1 then
            HN.offset = HN.offset + gap * (speed - 1)
        end
    end
    HN.lastReal, HN.speed = real, speed
end

-- A new game: game time starts as real time.
function HN.clockReset()
    HN.offset, HN.lastReal, HN.speed, HN.watchGap = 0, nil, 1, 1000
end

function HN.tryOnce(id, fn, ...)
    if HN.disabled[id] then return nil end
    return tryFinish(id, pcall(fn, ...))
end

-- Same as tryOnce, but reports success as a second value, for callers that need to
-- know the difference between "returned nil" and "failed".
function HN.try(id, fn, ...)
    if HN.disabled[id] then return nil, false end
    local ok, res = pcall(fn, ...)
    if ok then return res, true end
    HN.disabled[id] = true
    HN.log(id .. " failed, disabled for this session: " .. tostring(res))
    return nil, false
end

-- (v0.2.14) Things that happen to a survivor in a fight (bitten, a kill, knocked down)
-- are told here, once, from the one place each happens; whoever keeps score listens
-- (HN_Pressure.lua). One compare when nobody listens. Once per thing that happens.
HN.fightNews = nil -- fn(rec, st, what)
function HN.news(rec, st, what)
    if HN.fightNews ~= nil then HN.tryOnce("fight.news", HN.fightNews, rec, st, what) end
end

-- Runs once at OnGameStart. Explicit nil checks: "x and y or z" would turn a false
-- setting into the default (Kahlua doc, section 3).
function HN.readSettings()
    HN.enabled = true
    HN.debug = false
    local sv = SandboxVars and SandboxVars.HumanNature
    if sv ~= nil then
        if sv.Enabled ~= nil then HN.enabled = (sv.Enabled == true) end
        if sv.Debug ~= nil then HN.debug = (sv.Debug == true) end
    end
    if isDebugEnabled ~= nil and isDebugEnabled() then HN.debug = true end
end

-- Bootstrap 1 runs single player only. In MP the server owns NPCs (plan rule), and
-- that path is not built yet.
function HN.isSinglePlayer()
    return (not isClient()) and (not isServer())
end

function HN.modeName()
    if isServer() then return "MP server" end
    if isClient() then return "MP client" end
    return "single player"
end

function HN.round(v)
    return math.floor(v + 0.5)
end

function HN.dist2(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

return HN
