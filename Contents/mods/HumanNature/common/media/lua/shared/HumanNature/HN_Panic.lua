-- Human Nature: panic (v0.1.69, needs-progression-plan.md stage 7). One number per
-- survivor, 0 to 100, moved by the game's own sum for a player, with the Panic
-- moodle at the game's four levels (Nervous 6, Alarmed 30, Frightened 65,
-- Terrified 80). The trait moves the panic, and the panic moves what they do: no
-- rule per trait.
--
-- The game's sum, read from the 42.23 jar (BodyDamage.UpdatePanicState,
-- IncreasePanic, ReducePanic; IsoGameCharacter.updateInternal):
--   * Each time the number of zombies a player sees goes up, panic goes up 7 for
--     each new one (panicIncreaseValue), x2 Cowardly, x0.3 Brave. Desensitized:
--     panic is always 0.
--   * Any other moment it falls by 0.06 x getThirtyFPSMultiplier() a frame, which is
--     1.8 a second at normal speed, plus as much again for each month survived
--     (at most 5 months: up to 10.8 a second).
--   * Agoraphobic, not in a room: up 0.5 a frame, 15 a second. Claustrophobic in a
--     room under 70 tiles: up 0.6 x (1 - size / 70) a frame.
--   * Left out until survivors have them: bleeding (Hemophobic), cars, pills.
-- For a survivor, "the zombies a player sees" is the zombies they know of within 10
-- tiles (the list HN_Flee already keeps: no new looking), and "months survived"
-- counts from the day they appeared, as it does for a new player.
--
-- What panic changes (HN_Flee reads Panic.scared): from Alarmed up they leave
-- sooner (Flee.PANIC_LEAVE x the distance), run and sprint sooner (Flee.PANIC_PACE x
-- the distances), and take twice as long to feel safe. Calm or Nervous: as before.
-- These three numbers are ours, not the game's (a player decides for themselves).
--
-- Not saved: it changes in seconds and is 0 again by the time anyone loads.
--
-- Call rate: inside Flee.update, once per watchdog pass (about once a second) per
-- survivor with a body. Plain math on a count Flee already made. The world clock
-- (for months survived) is read at most once a minute of the mod's game-speed clock
-- (a real minute at normal speed) per survivor, and only
-- while they have some panic; Agoraphobic and Claustrophobic survivors cost 2 game
-- calls more (their square, and whether it is in a room or how big the room is).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Moods = require "HumanNature/HN_Moods"

local Panic = {}
HN.Panic = Panic

Panic.UP = 7               -- per newly known zombie (panicIncreaseValue)
Panic.DOWN = 0.06 * 30     -- a second (panicReductionValue x 30 frames)
Panic.MONTHS_MAX = 5
Panic.AGORA = 0.5 * 30     -- a second, Agoraphobic and not in a room
Panic.CLAUSTRO = 0.6 * 30  -- a second, x (1 - room size / 70), Claustrophobic in a room
Panic.CLAUSTRO_SIZE = 70
Panic.MAX_GAP_S = 15       -- a longer gap between updates counts as this (an update can
                           -- cover 12 game seconds at x40 on a 20 fps PC; a pause is
                           -- no gap: HN.now stands still in it)
Panic.quiet = false        -- the self-test's scratch copies tell no one
Panic.SCARED = 2           -- from this moodle level up (Alarmed) they act scared
Panic.MONTHS_MS = 60000    -- months survived is read again after this long

-- The multiplier on new zombies: x2 Cowardly, x0.3 Brave (both multiply, as in the
-- game), then their nerve (v0.1.73, Joe's call 2026-12-19: two people with the same
-- traits still react differently). Nerve is the hidden 0 to 100 number rolled at
-- birth, most people near 50: x(1.5 - nerve / 100), so nerve 50 is the game's own
-- sum, 0 panics half as much again, 100 half as much. Ours, not the game's: a player
-- has no such number. Desensitized is handled apart: no panic at all.
function Panic.mult(rec)
    local m = 1
    if Traits.has(rec, "base:cowardly") then m = m * 2 end
    if Traits.has(rec, "base:brave") then m = m * 0.3 end
    return m * Panic.nerveMult(rec)
end

function Panic.nerveMult(rec)
    return 1.5 - Traits.personality(rec, "nerve") / 100
end

-- How fast panic falls, a second: 1.8, plus 1.8 for each month survived (at most 5).
function Panic.calmRate(months)
    if months > Panic.MONTHS_MAX then months = Panic.MONTHS_MAX end
    return Panic.DOWN * (1 + months)
end

local function monthsOf(rec)
    if rec.born == nil then return 0 end
    local h = getGameTime():getWorldAgeHours() - rec.born
    if h < 0 then return 0 end
    return math.floor(h / 24 / 30)
end

-- How much the place they stand in adds, a second (Agoraphobic, Claustrophobic).
-- 0 and no game calls for everyone else.
function Panic.placeRate(body, rec)
    local agora, claustro = Traits.has(rec, "base:agoraphobic"), Traits.has(rec, "base:claustrophobic")
    if not agora and not claustro then return 0 end
    local sq = body:getCurrentSquare()
    if sq == nil then return 0 end
    local add = 0
    if agora and not sq:isInARoom() then add = add + Panic.AGORA end
    if claustro and sq:isInARoom() then
        local size = sq:getRoomSize()
        if size > 0 and size < Panic.CLAUSTRO_SIZE then add = add + Panic.CLAUSTRO * (1 - size / Panic.CLAUSTRO_SIZE) end
    end
    return add
end

function Panic.reset(st)
    st.panic, st.panicAt, st.panicN, st.panicLv = 0, nil, 0, 0
end

function Panic.level(st) return st.panicLv or 0 end
function Panic.scared(st) return (st.panicLv or 0) >= Panic.SCARED end

-- (v0.2.91) Adrenaline Junkie: badly frightened, they walk faster (the game's own
-- calculateBaseSpeed: from level 3, a twentieth for each level and one more, on a pace
-- of 0.8). 0 for everyone else.
function Panic.rush(rec, st)
    local lv = Panic.level(st)
    if lv < 3 or not Traits.has(rec, "base:adrenalinejunkie") then return 0 end
    return (lv + 1) / 20
end

-- Once per Flee pass. known = zombies they know of within 10 tiles now.
function Panic.update(body, rec, st, now, known)
    local p = st.panic or 0
    local dt = 0
    if st.panicAt ~= nil then dt = (now - st.panicAt) / 1000 end
    if dt < 0 then dt = 0 elseif dt > Panic.MAX_GAP_S then dt = Panic.MAX_GAP_S end
    st.panicAt = now
    local old = st.panicN or 0
    st.panicN = known
    if Traits.has(rec, "base:desensitized") then
        p = 0
    else
        if known > old then
            p = p + Panic.UP * (known - old) * Panic.mult(rec)
        elseif p > 0 then
            if st.panicMonthsAt == nil or now - st.panicMonthsAt >= Panic.MONTHS_MS then
                st.panicMonths, st.panicMonthsAt = monthsOf(rec), now
            end
            p = p - Panic.calmRate(st.panicMonths or 0) * dt
        end
        p = p + Panic.placeRate(body, rec) * dt
    end
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    st.panic = p
    Panic.setLevel(rec, st)
end

-- Work out the moodle level; a console line (debug) and the listeners when it changes.
function Panic.setLevel(rec, st)
    local lv = Moods.level("Panic", st.panic or 0)
    local old = st.panicLv or 0
    if lv == old then return end
    st.panicLv = lv
    if Panic.quiet then return end
    if lv > old then
        HN.dlog(Store.fullName(rec) .. " is " .. Moods.name("Panic", lv) .. " (panic " .. HN.round(st.panic) .. ")")
    elseif lv == 0 then
        HN.dlog(Store.fullName(rec) .. " calms down")
    end
    Moods.tell(rec, "Panic", lv, old)
end

-- Debug: set panic (the test window's "Frighten" button).
function Panic.set(rec, st, v)
    st.panic = v
    Panic.setLevel(rec, st)
end

-- (v0.1.81) For the test window's "Show them": the hidden nerve number and what it
-- does, so "people differ" can be read off the list instead of staged with zombies.
function Panic.nerveText(rec)
    return "nerve " .. Traits.personality(rec, "nerve") .. " (panics x" .. HN.round(Panic.nerveMult(rec) * 100) / 100 .. ")"
end

function Panic.describe(st)
    local lv = Panic.level(st)
    local t = "panic " .. HN.round(st.panic or 0)
    if lv > 0 then t = t .. " (" .. Moods.name("Panic", lv) .. ")" end
    return t
end

---------------------------------------------------------------------------
-- One-click self-test (on command only), on scratch copies: the real survivor's
-- panic is not changed. Returns lines; the last is the summary. Flee is passed in
-- (HN_Flee requires this file, not the other way round).
---------------------------------------------------------------------------
function Panic.selfTest(body, rec, st, Flee)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        Panic.quiet = true
        local good, res, detail = pcall(fn)
        Panic.quiet = false
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "panic test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "panic test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "panic test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local now = HN.now()
    local function copy(trait) return { id = "panicTest", first = "Test", last = "Copy", tr = { trait } } end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    -- a stand-in body for the place checks: outdoors
    local outside = { getCurrentSquare = function() return { isInARoom = function() return false end, getRoomSize = function() return 0 end } end }
    local function after(trait, known1, known2, secs)
        local s = {}
        Panic.reset(s)
        Panic.update(outside, copy(trait), s, now, known1)
        Panic.update(outside, copy(trait), s, now + secs * 1000, known2)
        return s.panic
    end
    step("a player's sum: +7 for each zombie newly seen; Cowardly x2, Brave x0.3, Desensitized none", function()
        local a, b, c, d = after("none", 3, 3, 0), after("base:cowardly", 1, 1, 0), after("base:brave", 5, 5, 0), after("base:desensitized", 9, 9, 0)
        if not near(a, 21) or not near(b, 14) or not near(c, 10.5) or d ~= 0 then return a .. ", " .. b .. ", " .. c .. ", " .. d end
        return true
    end)
    step("it falls 1.8 a second once no new zombie shows up (faster after months survived)", function()
        local p = after("none", 5, 5, 5) -- 35, then 5 s
        local r5 = Panic.calmRate(9)
        if not near(p, 35 - 9) or not near(r5, 10.8) then return p .. ", " .. r5 end
        return true
    end)
    step("nerve: the game's sum at 50; nerve 0 panics x1.5, nerve 100 x0.5", function()
        local a, b, c = Panic.nerveMult({ pe = { nerve = 50 } }), Panic.nerveMult({ pe = { nerve = 0 } }), Panic.nerveMult({ pe = { nerve = 100 } })
        if not near(a, 1) or not near(b, 1.5) or not near(c, 0.5) then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("the moodle: Nervous 6, Alarmed 30, Frightened 65, Terrified 80", function()
        local L = Moods.level
        if L("Panic", 5.9) ~= 0 or L("Panic", 6) ~= 1 or L("Panic", 30) ~= 2 or L("Panic", 65) ~= 3 or L("Panic", 80) ~= 4 then return "lines" end
        return true, Moods.name("Panic", 2) .. ", " .. Moods.name("Panic", 4)
    end)
    step("Agoraphobic out of doors: up 15 a second", function()
        local p = after("base:agoraphobic", 0, 0, 2)
        if not near(p, 30) then return p end
        return true
    end)
    step("Alarmed and up: they leave sooner, run sooner, and take longer to feel safe", function()
        if Flee == nil then return "no zombie module" end
        local calm, scared = { panicLv = 1 }, { panicLv = 2 }
        if Panic.scared(calm) or not Panic.scared(scared) then return "scared from level 2" end
        local run2 = (Flee.RUN_DIST + 0.5) ^ 2
        local a, b = Flee.paceFor(run2, 0, 0, 1), Flee.paceFor(run2, 0, 0, Flee.PANIC_PACE)
        if a ~= 0 or b ~= 1 then return "at " .. (Flee.RUN_DIST + 0.5) .. " tiles: calm pace " .. a .. ", scared " .. b end
        return true, "leave at x" .. Flee.PANIC_LEAVE .. ", run at " .. Flee.RUN_DIST * Flee.PANIC_PACE .. " tiles not " .. Flee.RUN_DIST
    end)
    step(Store.fullName(rec) .. "'s own panic can be read", function()
        local m = Panic.mult(rec)
        local how = "x" .. HN.round(m * 100) / 100 .. " per zombie (nerve " .. Traits.personality(rec, "nerve") .. ")"
        if Traits.has(rec, "base:desensitized") then how = "never (Desensitized)" end
        return true, Panic.describe(st) .. " now; panics " .. how
    end)
    lines[#lines + 1] = "PANIC TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Panic
