-- Human Nature: treating their own wounds (v0.2.9, combat-plan.md stage 6).
--
-- Joe (2026-12-20): bandaging "right after bites". A wounded survivor bandages
-- themselves with what they carry, as a player does. The bandage itself (what it does
-- to a wound, how it wears) is in HN_Health.lua; this file is the doing of it.
--
-- The game's rules for a player, read from the 42.23 files (ISApplyBandage.lua):
--  * It takes 120 - 4 x First Aid of the game's action clock (48 a second at normal
--    speed): 2.5 s unskilled, 1.67 s at First Aid 10.
--  * The bandage's life: its Bandage Power + a roll between half and all of
--    (First Aid + 1). One whose name says Dirty starts at 0.
--  * 5 First Aid XP for a bandage that is not dirty from the start.
--  * Hemophobic (v0.2.90): binding a part that bleeds adds 50 panic, as the bandage
--    goes on.
--  * The player's own move (Bob_BandageLeftArm, RightArm, Head, UpperBody, LowerBody,
--    LeftLeg, RightLeg, by the part; ISHealthPanel.getBandageType) and the sound
--    "FirstAidApplyBandage". The bandage leaves their pockets.
--
-- Baseline, one ordinary careful person (each a function, for traits later):
--  * Which wound: the worst first (bleeding, deep wound, bite, bullet, cut, burn,
--    scratch), and of two alike the part where bleeding costs most (Health.wantsBandage).
--  * Which bandage: the one with the most power; a clean one before a dirty one. A
--    dirty one is used only on a wound that bleeds, when there is nothing better.
--  * A dirty bandage over an open wound is changed when they carry a clean one.
--  * When: standing with nothing else to do. Not while running from something, down,
--    asleep, on an errand, walking somewhere, or with a zombie they know of close by
--    (Goals.zombieNear): a person gets away first and binds the wound after.
--  * A fright, a blow or an order to walk in the middle of it: they stop, nothing is
--    used up, and they start again later.
-- Not yet: disinfecting, stitching, splints, taking a bullet or glass out, wounds
-- going bad under a dirty bandage, bandaging someone else, doing it far away (on
-- paper).
-- (v0.2.10) A clean bandage they see lying about is picked up, until they carry two
-- (Treat.wants, through HN_Carry's looking for things).
--
-- Call rate: Treat.step is the "treat.step" job, every 250 ms of game time per survivor
-- with a body (the bandaging takes 1.7 to 2.5 s, so a look once a second would end it
-- up to a second late). For someone with no wound, or nothing to bandage with: one or
-- two compares. For someone hurt who is not bandaging: a look over their 17 parts and
-- what they carry, at most once every Treat.LOOK_MS. While bandaging: one clock
-- compare and one state read a look. The bandaging itself: 3 body calls at the start,
-- one at the end, table work in between.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Panic = require "HumanNature/HN_Panic"
local Traits = require "HumanNature/HN_Traits"

local Treat = {}
HN.Treat = Treat

Treat.VAR = "HNBandage"            -- which bandaging move plays ("" = none): our rules idle/HN_HumanBandage*.xml
Treat.PLAYED_VAR = "HNBandagePlayed" -- set by the rule half way through, so a test can tell the move played
Treat.TICKS = 120                  -- the game's action time for a bandage ...
Treat.TICKS_SKILL = 4              -- ... less this per level of First Aid
Treat.TICKS_PER_S = 48             -- the game's action clock, a second at normal speed
Treat.LOOK_MS = 2000               -- hurt, but nothing to do about it: look again this much later
Treat.XP = 5                       -- First Aid XP for a bandage
Treat.SOUND = "FirstAidApplyBandage"
Treat.BLOOD_PANIC = 50             -- (v0.2.90) what a bleeding wound does to someone Hemophobic
Treat.SKILL = "Doctor"             -- the game's name for First Aid
-- the player's bandaging move for each part (1 to 17, HN_Health's order)
Treat.MOVE = { "LeftArm", "RightArm", "LeftArm", "RightArm", "LeftArm", "RightArm", "UpperBody", "LowerBody",
    "Head", "Head", "LowerBody", "LeftLeg", "RightLeg", "LeftLeg", "RightLeg", "LeftLeg", "RightLeg" }

Treat.roll = function() return ZombRand(10000) / 10000 end -- tests put their own in
Treat.last = nil -- the last bandaging that ended, for tests: { id, ok, why, part, life, ms }

local function isDirty(e) return string.find(e.t, "Dirty", 1, true) ~= nil end

-- How long a bandage takes this person (game ms). The one hook for traits.
function Treat.time(rec)
    local ticks = Treat.TICKS - Treat.TICKS_SKILL * (Skills.level(rec, Treat.SKILL) or 0)
    if ticks < 1 then ticks = 1 end
    return ticks / Treat.TICKS_PER_S * 1000
end

-- The life of a new bandage (see the header).
function Treat.life(rec, e, r)
    if isDirty(e) then return 0 end
    local doc = (Skills.level(rec, Treat.SKILL) or 0) + 1
    return doc * 0.5 + doc * 0.5 * (r or Treat.roll)() + (e.bp or 0)
end

-- The thing they would bandage with: the most power, a clean one first. bleeding =
-- the wound bleeds (only then is a dirty one better than nothing). Returns the entry.
-- The hook for traits.
function Treat.pick(rec, bleeding)
    return Carry.best(rec, function(e)
        if e.bp == nil then return nil end
        if isDirty(e) then
            if not bleeding then return nil end
            return e.bp
        end
        return 100 + e.bp
    end)
end

-- May they start now? Returns true, or false and why not (the Bandage test says it).
function Treat.free(body, rec, st, now)
    if Goals.busy(st) then return false, "they are running, hiding, down or on an errand" end
    if st.asleep or Needs.asleep(rec) then return false, "they are asleep" end
    if st.swinging then return false, "they are fighting" end
    if st.meal ~= nil then return false, "they are eating or drinking" end -- (v0.2.94: their hands are full)
    if rec.goalX ~= nil then return false, "they are walking somewhere" end
    if tostring(body:getCurrentStateName()) ~= "ZombieIdleState" then return false, "they are not standing still" end
    if Goals.zombieNear(st, now, body:getX(), body:getY()) then return false, "a zombie they know of is close" end
    return true
end

local function stop(body, st, ok, why)
    local t = st.treat
    st.treat = nil
    if body:getCurrentSquare() ~= nil then body:setVariable(Treat.VAR, "") end
    Treat.last = { id = t.id, ok = ok, why = why, part = t.i, life = t.life, ms = HN.now() - t.at,
        played = body:getCurrentSquare() ~= nil and body:getVariableBoolean(Treat.PLAYED_VAR) == true }
end

-- Start bandaging part i with entry e. Returns true.
function Treat.start(body, rec, st, i, e, now)
    st.treat = { id = rec.id, i = i, e = e, at = now, ms = Treat.time(rec) }
    body:setVariable(Treat.PLAYED_VAR, false)
    body:setVariable(Treat.VAR, Treat.MOVE[i])
    HN.tryOnce("treat.sound", function() body:getEmitter():playSound(Treat.SOUND) end)
    HN.dlog(Store.fullName(rec) .. " starts to bandage their " .. Health.PARTS[i].name .. " with " .. tostring(e.d))
    return true
end

-- The bandage goes on.
local function finish(body, rec, st, now)
    local t = st.treat
    local name, part = Store.fullName(rec), Health.PARTS[t.i].name
    local p = rec.hp and rec.hp[t.i]
    if p == nil or Health.open(p) == nil then return stop(body, st, false, "the wound closed first") end
    if not Carry.drop(rec, t.e) then return stop(body, st, false, "the bandage is gone") end
    if p.bl ~= nil and Traits.has(rec, "base:hemophobic") then
        Panic.set(rec, st, math.min(100, (st.panic or 0) + Treat.BLOOD_PANIC))
    end
    local life = Treat.life(rec, t.e)
    t.life = life
    local old = Health.bandage(rec, t.i, life, t.e)
    if life > 0 then Skills.gain(rec, Treat.SKILL, Treat.XP, "bandaging") end
    HN.log(name .. " bandages their " .. part .. " with " .. tostring(t.e.d) ..
        (old ~= nil and " (the dirty one comes off)" or ""))
    HN.news(rec, st, "bandaged") -- (v0.2.14: pressure)
    stop(body, st, true, nil)
    st.treatAt = nil -- (the next wound, if there is one, at the next look)
end

-- Four times a game second per survivor (see the header).
function Treat.step(body, rec, st, now)
    local t = st.treat
    if t ~= nil then
        local ok, why = true, nil
        if st.fleeing or st.down ~= nil or st.asleep or st.swinging or st.away ~= nil or st.foe ~= nil then ok, why = false, "a fright came first"
        elseif rec.goalX ~= nil then ok, why = false, "they were sent walking"
        elseif tostring(body:getCurrentStateName()) ~= "ZombieIdleState" then ok, why = false, "they were knocked about" end
        if not ok then
            stop(body, st, false, why)
            st.treatAt = now + Treat.LOOK_MS
            return
        end
        if now - t.at >= t.ms then finish(body, rec, st, now) end
        return
    end
    if rec.hp == nil or rec.inv == nil then return end
    if st.treatAt ~= nil and now < st.treatAt then return end
    st.treatAt = now + Treat.LOOK_MS
    st.treatWhy = nil
    local i, kind = Health.wantsBandage(rec, true)
    if i == nil then return end
    local p = rec.hp[i]
    local e = Treat.pick(rec, p.bl ~= nil)
    -- a dirty bandage is changed only for a clean one (bare wounds always come first:
    -- Health.wantsBandage, so a part with a dirty one here means no bare wound is left)
    if e ~= nil and p.ba ~= nil and isDirty(e) then e = nil end
    if e == nil then
        st.treatWhy = "they have nothing to bandage with"
        return
    end
    local ok, why = Treat.free(body, rec, st, now)
    if not ok then
        st.treatWhy = why
        return
    end
    Treat.start(body, rec, st, i, e, now)
end

-- A bandage that came off a healed wound: a clean one goes back in their pockets
-- (HN_Health calls this from its once-a-minute step; table work only).
Health.onBandageOff = function(rec, i, ba)
    if ba.l <= 0 or ba.t == nil then return end
    Carry.put(rec, { t = ba.t, d = ba.d, w = ba.w, bp = ba.bp, al = ba.al })
end

-- (v0.2.10) They pick up a clean bandage they see, until they carry Treat.KEEP of them
-- (HN_Carry's looking for things). The hook for traits.
Treat.KEEP = 2
function Treat.wants(rec, st, item)
    if not item:isCanBandage() or string.find(item:getFullType(), "Dirty", 1, true) ~= nil then return false end
    local n = 0
    Carry.best(rec, function(e)
        if e.bp ~= nil and not isDirty(e) then n = n + 1 end
        return nil
    end)
    return n < Treat.KEEP
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Treat.wants(rec, st, item) end

-- Forget a bandaging in the air (the body is rebuilt or removed).
function Treat.cancel(body, st)
    if st ~= nil and st.treat ~= nil then stop(body, st, false, "their body went away") end
end

return Treat
