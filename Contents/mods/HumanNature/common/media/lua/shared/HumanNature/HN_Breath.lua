-- Human Nature: breath (v0.1.70, needs-progression-plan.md stage 6; Joe's call
-- 2026-12-19: survivors run out of breath like a player, Fitness decides how long).
-- One number per survivor with a body, 1 (fresh) down to 0, the game's Endurance,
-- with the Endurance moodle at the game's four levels: Out of Breath under 0.75,
-- High Exertion under 0.5, Excessive Exertion under 0.25, Exhausted under 0.1.
--
-- The game's sum, read from the 42.23 jar (IsoPlayer.updateEndurance, getPacingMod,
-- IsoGameCharacter.getRecoveryMod, ZomboidGlobals and defines.lua). Per frame, times
-- GameTime.getMultiplier() (48 a second at x1, more at fast-forward):
--   * running: 0.0000520, sprinting: 0.0004550, times the build (1.4; Overweight 2.9;
--     Athletic 0.8) x 2.3 x the Fitness pace (Fitness 0: 0.9, 1: 0.8, 2: 0.75 ..
--     5: 0.6 .. 10: 0.43) x 0.5 x the lungs (0.7; Asthmatic 1). With Fitness 5 a
--     sprint from fresh to High Exertion takes about 34 s; Fitness 0, 23 s; 10, 47 s.
--   * standing still: back up 0.000031 x the world's Endurance Regen setting x the
--     Fitness recovery (Fitness 0: 0.7 .. 3: 1 .. 5: 1.2 .. 10: 1.6; Obese x0.4,
--     Overweight x0.7, Very Underweight x0.7, Emaciated x0.3) x (1 - tiredness x 0.85).
--     With Fitness 5, from half to fresh takes about 4.7 minutes.
--   * walking: back up a quarter as fast, x (1 - tiredness), while under High
--     Exertion; from High Exertion on, walking still costs 0.000052 / 7 a frame (60
--     frames a second).
--   * Left out: carrying (Heavy Load), body heat, sitting, food (lipids), sneaking
--     while running.
-- What the game does with it: a player gets slower (x0.95, 0.9, 0.8, 0.6 by level).
-- A survivor's body moves by its animation, and its speed can't be set the same way,
-- so the stand-in is the pace they can keep up (Breath.maxPace): from High Exertion
-- no sprint ("can barely jog"), from Excessive Exertion a walk ("can barely walk").
--
-- Not saved: a survivor with no body has caught their breath when they get one back.
--
-- Call rate: from the footstep check survivors already have, every 2 s per survivor
-- with a body (Sound.steps, through Sound.stepHook): plain math on the pace that
-- check already found. Tiredness (one game clock read) at most once a minute of the
-- mod's game-speed clock (a real minute at normal speed) per survivor. A console line only when the moodle changes.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Moods = require "HumanNature/HN_Moods"
local Needs = require "HumanNature/HN_Needs"

local Breath = {}
HN.Breath = Breath

Breath.RUN = 0.0000520
Breath.SPRINT = 0.0004550
Breath.REST = 0.0000930 / 3
Breath.PER_S = 48          -- getMultiplier() over one second at x1 (0.8 x 60)
Breath.FRAMES = 60         -- frames a second, for the one sum the game doesn't scale
Breath.PACING = { [0] = 0.9, 0.8, 0.75, 0.7, 0.65, 0.6, 0.57, 0.53, 0.49, 0.46, 0.43 }
Breath.RECOVERY = { [0] = 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.55, 1.6 }
Breath.REGEN = { 1.8, 1.3, 1.0, 0.7, 0.4 } -- SandboxVars.EndRegen 1 to 5
Breath.LINES = { 0.75, 0.5, 0.25, 0.1 }    -- MoodleStat ENDURANCE: under these
Breath.GAP_CAP_S = 15      -- a longer gap between two checks counts as this. A check
                           -- can cover 12 game seconds at x40 on a 20 fps PC; a pause
                           -- is no gap (HN.now stands still in it).
Breath.FATIGUE_MS = 60000  -- tiredness read again after this long

-- 0 to 4: how many of the Endurance lines breath has fallen under.
function Breath.level(v)
    local lv = 0
    for i = 1, #Breath.LINES do
        if v < Breath.LINES[i] then lv = i end
    end
    return lv
end

function Breath.name(lv) return Moods.name("Endurance", lv) end
Moods.EN.Endurance = { "Out of Breath", "High Exertion", "Excessive Exertion", "Exhausted" }

function Breath.get(st) return st.breath or 1 end

-- The fastest pace they can keep up now: 2 sprint, 1 run, 0 walk.
function Breath.maxPace(st)
    local lv = st.breathLv or 0
    if lv >= 3 then return 0 end
    if lv >= 2 then return 1 end
    return 2
end

local function fitness(rec)
    local lv = Skills.level(rec, "Fitness") or 0
    if lv < 0 then lv = 0 elseif lv > 10 then lv = 10 end
    return lv
end

-- How much a second of running (kind "run") or sprinting ("sprint") costs this
-- person. The one hook for every trait and skill that changes it.
function Breath.drain(rec, kind)
    local base = Breath.RUN
    if kind == "sprint" then base = Breath.SPRINT end
    local build = 1.4
    if Traits.has(rec, "base:overweight") then build = 2.9 end
    if Traits.has(rec, "base:athletic") then build = 0.8 end
    local lungs = 0.7
    if Traits.has(rec, "base:asthmatic") then lungs = 1 end
    return base * build * 2.3 * Breath.PACING[fitness(rec)] * 0.5 * lungs * Breath.PER_S
end

function Breath.regenMult()
    local v = SandboxVars and SandboxVars.EndRegen
    if type(v) == "number" and Breath.REGEN[v] ~= nil then return Breath.REGEN[v] end
    return 1
end

-- How much a second of standing still gives back, before tiredness.
function Breath.recovery(rec)
    local r = Breath.RECOVERY[fitness(rec)]
    if Traits.has(rec, "base:obese") then r = r * 0.4 end
    if Traits.has(rec, "base:overweight") then r = r * 0.7 end
    if Traits.has(rec, "base:very underweight") then r = r * 0.7 end
    if Traits.has(rec, "base:emaciated") then r = r * 0.3 end
    return Breath.REST * Breath.regenMult() * r * Breath.PER_S
end

local function tiredness(rec, st, now)
    if st.bFatAt == nil or now - st.bFatAt >= Breath.FATIGUE_MS then
        st.bFatAt = now
        st.bFat = 0
        if rec.nd ~= nil then st.bFat = Needs.value(rec, "fatigue", Needs.now()) end
    end
    return st.bFat or 0
end

-- The change a second for a pace: kind "sprint", "run", "walk", "sneak", or nil for
-- standing still. Plain math.
function Breath.perSecond(rec, st, kind, now)
    if kind == "run" or kind == "sprint" then return -Breath.drain(rec, kind) end
    local fat = tiredness(rec, st, now)
    if kind == nil then return Breath.recovery(rec) * (1 - fat * 0.85) end
    if (st.breathLv or 0) < 2 then return Breath.recovery(rec) / 4 * (1 - fat) end
    -- per frame and not scaled by game speed in the game: at fast-forward a game
    -- second has fewer frames (v0.1.70 review)
    return -Breath.RUN / 7 * Breath.FRAMES / (HN.speed or 1)
end

function Breath.reset(st)
    st.breath, st.breathLv, st.bAt, st.bFatAt, st.bFat = 1, 0, nil, nil, nil
end

-- Set breath and look at the moodle: a console line when it changes. Returns the level.
function Breath.set(rec, st, v)
    if v < 0 then v = 0 elseif v > 1 then v = 1 end
    st.breath = v
    local lv = Breath.level(v)
    local old = st.breathLv or 0
    if lv ~= old then
        st.breathLv = lv
        if lv > 0 then
            HN.log(Store.fullName(rec) .. " is " .. Breath.name(lv))
        else
            HN.log(Store.fullName(rec) .. " has got their breath back")
        end
        Moods.tell(rec, "Endurance", lv, old)
    end
    return lv
end

-- The footstep check's every-2-s call: what they did since the last one.
function Breath.steps(body, rec, st, kind, now)
    local dt = 0
    if st.bAt ~= nil then dt = (now - st.bAt) / 1000 end
    st.bAt = now
    if dt <= 0 then return end
    if dt > Breath.GAP_CAP_S then dt = Breath.GAP_CAP_S end
    local v = Breath.get(st)
    local d = Breath.perSecond(rec, st, kind, now)
    if d > 0 and v >= 1 then return end
    Breath.set(rec, st, v + d * dt)
end

-- Seconds of a pace from this breath down to a line (or up to fresh, d > 0).
local function secondsTo(v, d, target)
    if d == 0 then return nil end
    local s = (target - v) / d
    if s < 0 then return nil end
    return s
end

function Breath.describe(st)
    local lv = st.breathLv or 0
    local t = "breath " .. HN.round(Breath.get(st) * 100)
    if lv > 0 then t = t .. " (" .. Breath.name(lv) .. ")" end
    return t
end

---------------------------------------------------------------------------
-- One-click self-test (on command only), on scratch copies: the real survivor's
-- breath is not changed. Returns lines; the last is the summary.
---------------------------------------------------------------------------
function Breath.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "breath test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "breath test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "breath test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.0001) end
    -- scratch copies with a set Fitness level (the skills cache is per id)
    local realLevel = Skills.level
    local fit = {}
    Skills.level = function(r, id)
        if id == "Fitness" and fit[r.id] ~= nil then return fit[r.id] end
        return realLevel(r, id)
    end
    local seq = 0
    local function copy(trait, fitness)
        seq = seq + 1
        local c = { id = "breathTest" .. seq, tr = { trait } }
        fit[c.id] = fitness
        return c
    end
    local good, err = pcall(function()
        step("sprinting: from fresh to High Exertion in 23 s at Fitness 0, 34 s at 5, 47 s at 10", function()
            local a = 0.5 / Breath.drain(copy("none", 0), "sprint")
            local b = 0.5 / Breath.drain(copy("none", 5), "sprint")
            local c = 0.5 / Breath.drain(copy("none", 10), "sprint")
            if not near(a, 22.6, 0.1) or not near(b, 33.9, 0.1) or not near(c, 47.3, 0.1) then return a .. ", " .. b .. ", " .. c end
            return true
        end)
        step("running costs 8.75 times less than sprinting", function()
            local c = copy("none", 5)
            if not near(Breath.drain(c, "sprint") / Breath.drain(c, "run"), 8.75, 0.001) then return "ratio" end
            return true
        end)
        step("traits: Athletic, Overweight, Asthmatic on the cost; Obese on getting it back", function()
            local base = copy("none", 5)
            local s = Breath.drain(base, "sprint")
            local a = Breath.drain(copy("base:athletic", 5), "sprint") / s
            local o = Breath.drain(copy("base:overweight", 5), "sprint") / s
            local as = Breath.drain(copy("base:asthmatic", 5), "sprint") / s
            local ob = Breath.recovery(copy("base:obese", 5)) / Breath.recovery(base)
            if not near(a, 0.8 / 1.4) or not near(o, 2.9 / 1.4) or not near(as, 1 / 0.7) or not near(ob, 0.4) then
                return a .. ", " .. o .. ", " .. as .. ", " .. ob
            end
            return true
        end)
        step("standing still at Fitness 5: from half to fresh in 4.7 minutes (this world's setting x" .. Breath.regenMult() .. ")", function()
            local s = 0.5 / Breath.recovery(copy("none", 5)) * Breath.regenMult()
            if not near(s, 280, 0.5) then return s end
            return true
        end)
        step("the moodle: under 0.75, 0.5, 0.25, 0.1; no sprint from High Exertion, a walk from Excessive Exertion", function()
            if Breath.level(0.75) ~= 0 or Breath.level(0.74) ~= 1 or Breath.level(0.49) ~= 2 or Breath.level(0.09) ~= 4 then return "lines" end
            if Breath.maxPace({ breathLv = 1 }) ~= 2 or Breath.maxPace({ breathLv = 2 }) ~= 1 or Breath.maxPace({ breathLv = 3 }) ~= 0 then return "paces" end
            return true, Breath.name(1) .. ", " .. Breath.name(4)
        end)
        step("a scratch survivor sprinting 10 s, then standing 10 s, at Fitness 5", function()
            local c, s = copy("none", 5), {}
            Breath.reset(s)
            local realLog = HN.log
            HN.log = function() end
            local ok2, e2 = pcall(function()
                Breath.steps(nil, c, s, "sprint", 0)
                Breath.steps(nil, c, s, "sprint", 2000)
                Breath.steps(nil, c, s, "sprint", 4000)
                Breath.steps(nil, c, s, "sprint", 6000)
                Breath.steps(nil, c, s, "sprint", 8000)
                Breath.steps(nil, c, s, "sprint", 10000)
            end)
            local afterRun = s.breath
            pcall(function()
                for t = 12000, 20000, 2000 do Breath.steps(nil, c, s, nil, t) end
            end)
            HN.log = realLog
            if not ok2 then error(e2, 0) end
            local want = 1 - 10 * Breath.drain(c, "sprint")
            if not near(afterRun, want, 0.0005) or s.breath <= afterRun then return afterRun .. " then " .. s.breath end
            return true, "breath " .. HN.round(afterRun * 100) .. " after the sprint, " .. HN.round(s.breath * 100) .. " after the rest"
        end)
    end)
    Skills.level = realLevel
    if not good then lines[#lines + 1] = "breath test ERROR: " .. tostring(err) end
    step(Store.fullName(rec) .. "'s own breath can be read", function()
        local f = Skills.level(rec, "Fitness") or 0
        local secs = 0.5 / Breath.drain(rec, "sprint")
        return true, Breath.describe(st) .. " now, Fitness " .. f .. ": about " .. HN.round(secs) .. " s of sprinting from fresh before they must slow to a run"
    end)
    lines[#lines + 1] = "BREATH TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Breath
