-- Human Nature: health and body parts (v0.1.127, health-plan.md stage 1).
--
-- Joe (2026-12-21): "lets do health, and body parts now". Survivors get the player's
-- 17 body parts and the player's overall health, so that later they can be hurt part
-- by part, treated, and wear gear on those parts.
--
-- Read from the 42.23 jar:
--  * A zombie body (what our survivors are) has no BodyDamage: the game makes one only
--    for players and animals. So we keep our own, with the player's rules.
--  * The 17 parts (BodyPartType, in the game's order) and the weights the game gives
--    each: pain, damage, bleeding (Health.PARTS).
--  * Overall health (BodyDamage.calculateOverallHealth): 100 minus the sum over the
--    parts of (100 - part health) x the part's damage weight, never below 0.
--  * A running trip (IsoGameCharacter.fallenOnKnees): a part is picked first, a random
--    arm part (hands to upper arms), or half the time a random leg part (thighs to
--    feet). Then a 1 in (4 + Nimble) chance of an injury: if that part is scratched
--    already it gets a deep wound, otherwise a scratch. Clothing on the part can stop
--    it (gear comes later, so not yet). Scratch (BodyPart.setScratched): heals in 7 to
--    15 game hours, Fast Healer 4 to 10, Slow Healer 15 to 25. Deep wound
--    (generateDeepWound): 15 to 20, 11 to 15, 20 to 32. Both x the world's Injury
--    Severity (low x0.5, normal x1, high x1.5).
--  * A wound takes part health over time while open (BodyPart.DamageUpdate), not at
--    once. That is stage 2: today a fresh scratch leaves health at 100, as it does for
--    a player in the first moment.
--
-- Where it lives: on the survivor's saved record (rec.hp), not on the body, which is
-- thrown away when you leave and doesn't exist far away. Only hurt parts are written
-- down: rec.hp[i] = { h = part health (nil = 100), sc = scratch, dw = deep wound, ... },
-- each wound { at = the game minute it happened, t = game hours to heal, c = what did
-- it ("fall"; v0.1.128, after reading A-Life: so later they can say how they got hurt,
-- and remember who did it) }. A survivor
-- with nothing wrong has no rec.hp at all. All 17 parts can always be asked about.
--
-- Call rate: nothing on a timer, nothing per frame. A hurt (a trip): a few table
-- writes. Asking for overall health: 17 multiplications. Describing: one pass over the
-- few hurt parts. Only when someone is hurt or something asks (the test window, the
-- console).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"

local Health = {}
HN.Health = Health

-- id (the game's BodyPartType), words, pain, damage, bleeding weights
Health.PARTS = {
    { id = "Hand_L", name = "left hand", pain = 0.5, dmg = 0.1, bleed = 0.2 },
    { id = "Hand_R", name = "right hand", pain = 0.5, dmg = 0.1, bleed = 0.2 },
    { id = "ForeArm_L", name = "left forearm", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "ForeArm_R", name = "right forearm", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "UpperArm_L", name = "left upper arm", pain = 0.6, dmg = 0.3, bleed = 0.4 },
    { id = "UpperArm_R", name = "right upper arm", pain = 0.6, dmg = 0.3, bleed = 0.4 },
    { id = "Torso_Upper", name = "upper torso", pain = 0.7, dmg = 0.35, bleed = 0.5 },
    { id = "Torso_Lower", name = "lower torso", pain = 0.78, dmg = 0.4, bleed = 0.9 },
    { id = "Head", name = "head", pain = 0.8, dmg = 0.6, bleed = 1.0 },
    { id = "Neck", name = "neck", pain = 0.8, dmg = 0.7, bleed = 1.5 },
    { id = "Groin", name = "groin", pain = 0.7, dmg = 0.4, bleed = 0.5 },
    { id = "UpperLeg_L", name = "left thigh", pain = 0.7, dmg = 0.3, bleed = 0.4 },
    { id = "UpperLeg_R", name = "right thigh", pain = 0.7, dmg = 0.3, bleed = 0.4 },
    { id = "LowerLeg_L", name = "left shin", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "LowerLeg_R", name = "right shin", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "Foot_L", name = "left foot", pain = 0.5, dmg = 0.2, bleed = 0.2 },
    { id = "Foot_R", name = "right foot", pain = 0.5, dmg = 0.2, bleed = 0.2 },
}
Health.N = #Health.PARTS

-- The wounds a part can have, in the order they are told: field, words. Stage 1 makes
-- scratches and deep wounds (falls); the rest are named so later stages and saves
-- already have a place for them.
Health.WOUNDS = {
    { "dw", "deep wound" }, { "bi", "bite" }, { "cu", "cut" }, { "sc", "scratch" },
    { "bu", "burn" }, { "fr", "fracture" }, { "gl", "glass in it" }, { "bt", "bullet in it" },
    { "bl", "bleeding" },
}
Health.ARMS = { 1, 6 }   -- a trip hurts a random arm part (hands to upper arms) ...
Health.LEGS = { 12, 17 } -- ... or, half the time, a random leg part (thighs to feet)
Health.TRIP_N = 4        -- 1 in (this + Nimble): a trip injures
Health.SEVERITY = { 0.5, 1.0, 1.5 } -- SandboxVars.InjurySeverity 1 to 3
-- game hours to heal: { plain, Fast Healer, Slow Healer }, each a { from, to }
Health.HEAL = {
    sc = { { 7, 15 }, { 4, 10 }, { 15, 25 } },
    dw = { { 15, 20 }, { 11, 15 }, { 20, 32 } },
}

local EMPTY = {}         -- what a part with nothing wrong reads as (never written to)

local function roll(n) return ZombRand(n) end
-- a float from..to (ZombRand only gives whole numbers)
local function rollFloat(from, to, r)
    return from + (to - from) * (r or roll)(10000) / 10000
end

function Health.now() return getGameTime():getWorldAgeHours() * 60 end

function Health.severity()
    local v = SandboxVars and SandboxVars.InjurySeverity
    return Health.SEVERITY[v] or 1.0
end

-- The part's state (read only: EMPTY if nothing is wrong).
function Health.part(rec, i)
    local hp = rec.hp
    return hp ~= nil and hp[i] or EMPTY
end

-- The part's own health, 0 to 100.
function Health.partHealth(rec, i)
    return Health.part(rec, i).h or 100
end

-- The game's sum (see the header).
function Health.overall(rec)
    local hp = rec.hp
    if hp == nil then return 100 end
    local lost = 0
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.h ~= nil then lost = lost + (100 - p.h) * Health.PARTS[i].dmg end
    end
    if lost > 100 then lost = 100 end
    return 100 - lost
end

-- A part's state to write to (made if need be).
local function writable(rec, i)
    rec.hp = rec.hp or {}
    local p = rec.hp[i]
    if p == nil then
        p = {}
        rec.hp[i] = p
    end
    return p
end

-- Is the table empty? (Kahlua has no next(): v0.1.127 used it, and the game said
-- "Object tried to call nil in tidy". A loop that stops at the first key.)
local function isEmpty(t)
    for _ in pairs(t) do return false end
    return true
end

-- Nothing wrong left: not written down any more.
local function tidy(rec, i)
    local p = rec.hp and rec.hp[i]
    if p == nil or not isEmpty(p) then return end
    rec.hp[i] = nil
    if isEmpty(rec.hp) then rec.hp = nil end
end

function Health.setPartHealth(rec, i, v)
    if v > 100 then v = 100 end
    if v < 0 then v = 0 end
    local p = writable(rec, i)
    if v >= 100 then p.h = nil else p.h = v end
    tidy(rec, i)
end

function Health.has(rec, i, kind) return Health.part(rec, i)[kind] ~= nil end

-- Game hours a new wound of this kind takes to heal, for this person (see the header).
function Health.healHours(rec, kind, r)
    local h = Health.HEAL[kind]
    local range = h[1]
    if Traits.has(rec, "base:fasthealer") then range = h[2]
    elseif Traits.has(rec, "base:slowhealer") then range = h[3] end
    return rollFloat(range[1], range[2], r) * Health.severity()
end

-- A new wound on part i (kind = "sc", "dw", ...): now = game minute; cause = what did
-- it, in words that follow "from" ("a fall", "being knocked down by you"), or nil.
function Health.wound(rec, i, kind, now, r, cause)
    local p = writable(rec, i)
    p[kind] = { at = math.floor(now or Health.now()), t = HN.round(Health.healHours(rec, kind, r) * 10) / 10, c = cause }
    return p[kind]
end

-- A running trip (the game's fallenOnKnees, see the header). Returns the part hurt
-- and the wound, or nil if they got away with it.
function Health.fall(rec, now, r, cause)
    r = r or roll
    local range = Health.ARMS
    local i = range[1] + r(range[2] - range[1] + 1)
    if r(2) == 0 then
        range = Health.LEGS
        i = range[1] + r(range[2] - range[1] + 1)
    end
    local nimble = Skills.level(rec, "Nimble") or 0
    if r(Health.TRIP_N + nimble) ~= 0 then return nil end
    local kind = "sc"
    if Health.has(rec, i, "sc") then kind = "dw" end
    Health.wound(rec, i, kind, now, r, cause or "a fall")
    return i, kind
end

-- Game hours until a wound heals (0 if its time is up; stage 2 makes it heal then).
local function hoursLeft(w, now)
    local left = w.t - (now - w.at) / 60
    if left < 0 then left = 0 end
    return left
end

-- One part in words: "left forearm 100: scratch from a fall (heals in 11 h)".
function Health.partText(rec, i, now)
    now = now or Health.now()
    local p = Health.part(rec, i)
    local bits = {}
    for k = 1, #Health.WOUNDS do
        local w = p[Health.WOUNDS[k][1]]
        if w ~= nil then
            local b = Health.WOUNDS[k][2]
            if type(w) == "table" and w.c ~= nil then b = b .. " from " .. w.c end
            if type(w) == "table" and w.t ~= nil then b = b .. " (heals in " .. HN.round(hoursLeft(w, now)) .. " h)" end
            bits[#bits + 1] = b
        end
    end
    local text = Health.PARTS[i].name .. " " .. HN.round(Health.partHealth(rec, i))
    if #bits > 0 then text = text .. ": " .. table.concat(bits, ", ") end
    return text
end

-- One line: "Health 100" or "Health 98; left forearm: scratch (heals in 11 h)".
function Health.describe(rec, now)
    now = now or Health.now()
    local text = "Health " .. HN.round(Health.overall(rec))
    if rec.hp == nil then return text .. ", no injuries" end
    local hurt = {}
    for i = 1, Health.N do
        if rec.hp[i] ~= nil then hurt[#hurt + 1] = Health.partText(rec, i, now) end
    end
    return text .. "; " .. table.concat(hurt, "; ")
end

-- All 17 parts, one line each (for the console).
function Health.list(rec, now)
    now = now or Health.now()
    local out = {}
    for i = 1, Health.N do out[i] = Health.partText(rec, i, now) end
    return out
end

---------------------------------------------------------------------------
-- One-click self-test (on command only). Uses scratch copies: the real survivor
-- is not changed. Returns lines; the last is the summary.
---------------------------------------------------------------------------
function Health.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "health test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "health test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "health test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function copy(trait) return { id = "healthTest", tr = { trait } } end
    local function seq(list)
        local k = 0
        return function(m) k = k + 1; local v = list[k] or 0; if v >= m then v = m - 1 end; return v end
    end
    step("the 17 parts, with the game's damage weights", function()
        local sum = 0
        for i = 1, Health.N do sum = sum + Health.PARTS[i].dmg end
        if Health.N ~= 17 or math.abs(sum - 5.05) > 0.001 then return Health.N .. " parts, weights " .. sum end
        return true
    end)
    step("unhurt: health 100, and nothing written down", function()
        local c = copy("none")
        if Health.overall(c) ~= 100 or c.hp ~= nil then return Health.overall(c) end
        return true
    end)
    step("the game's sum: neck at 50 costs 35, a hand at 50 costs 5", function()
        local c = copy("none")
        Health.setPartHealth(c, 10, 50)
        local a = Health.overall(c)
        Health.setPartHealth(c, 10, 100)
        Health.setPartHealth(c, 1, 50)
        local b = Health.overall(c)
        if math.abs(a - 65) > 0.001 or math.abs(b - 95) > 0.001 then return a .. ", " .. b end
        return true, "65 and 95"
    end)
    step("never below 0", function()
        local c = copy("none")
        for i = 1, Health.N do Health.setPartHealth(c, i, 0) end
        if Health.overall(c) ~= 0 then return Health.overall(c) end
        return true
    end)
    step("a trip: a scratch on an arm part, then a deep wound on the same part", function()
        local c = copy("none")
        local i, k = Health.fall(c, 0, seq({ 2, 1, 0, 0 }))
        local j, k2 = Health.fall(c, 0, seq({ 2, 1, 0, 0 }))
        if i ~= 3 or k ~= "sc" or j ~= 3 or k2 ~= "dw" then return tostring(i) .. tostring(k) .. tostring(j) .. tostring(k2) end
        return true, Health.describe(c, 0)
    end)
    step("a trip: half the time a leg part; most trips hurt nothing", function()
        local c = copy("none")
        local i = Health.fall(c, 0, seq({ 0, 0, 3, 0 }))
        local none = Health.fall(c, 0, seq({ 0, 1, 1 }))
        if i ~= 15 or none ~= nil then return tostring(i) .. ", " .. tostring(none) end
        return true
    end)
    step("healing times: scratch 7 to 15 h, Fast Healer 4 to 10, Slow Healer 15 to 25 (x Injury Severity)", function()
        local s = Health.severity()
        local lo = Health.healHours(copy("none"), "sc", function() return 0 end) / s
        local fast = Health.healHours(copy("base:fasthealer"), "sc", function() return 0 end) / s
        local slow = Health.healHours(copy("base:slowhealer"), "sc", function(m) return m end) / s
        if math.abs(lo - 7) > 0.01 or math.abs(fast - 4) > 0.01 or math.abs(slow - 25) > 0.01 then return lo .. ", " .. fast .. ", " .. slow end
        return true, "Injury Severity x" .. s
    end)
    step(Store.fullName(rec) .. "'s own health can be read", function()
        return true, Health.describe(rec)
    end)
    lines[#lines + 1] = "HEALTH TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Health
