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
--
-- (v0.2.101, living-plan.md L6) Proper treatment, with what they carry, by the game's
-- first-aid actions (ISRemoveBullet, ISRemoveGlass, ISSplint, ISDisinfect, ISStitch,
-- ISApplyBandage; what each needs: ISHealthPanel). t = First Aid; times in action ticks;
-- pain passes in a minute or so.
--   take a bullet out   tweezers, forceps or a needle holder   250 - 6t   pain 80 - t   XP 20
--   take glass out      the same (150 - 4t, pain 30 - t), or bare hands (300 - 4t, 60 - t)   XP 15
--   splint a fracture   a splint, or a stick and ripped sheets   140 - 4t   factor (t + 1) / 2   XP 15
--   disinfect           wipes, cotton balls, or 0.15 of a litre of spirits from 40 in 100 up
--                       120 - 4t   as strong as 4 x its share of alcohol   pain 13 x that - t / 2
--   stitch a deep wound a suture needle (used up; 150 - 4t, pain 10 - t), or needle and thread
--                       (200 - 4t, pain 20 - t)   XP 15; 1 in (5 + 2.5t) the wound goes bad of it
--   stitches out        nothing, once healed   200 - 4t   pain 5 - t
--  * What for each wound (Treat.forPart), in that order, then a bandage. Each needs a bare
--    wound, so a bandage comes off for it (120 - 4t), and goes on again after.
--  * Somebody losing a lot of blood (under Treat.FAINT health) binds it first and sees to the
--    rest after. A mere scratch is not worth the disinfectant, unless it has gone bad.
--  * Hemophobic: 50 panic for a bullet, glass or stitches, as for a bleeding wound bound.
--  * They keep an eye out for one of each: something to stitch with, to disinfect with, and
--    tweezers (Treat.wants).
-- Not yet: burns (nothing burns them yet), poultices, painkillers and antibiotics (L7),
-- doing it far away (on paper).
-- (v0.2.112) On somebody else: HN_Tend. Whoever does the treating is a pair of "hands"
-- (Treat.hands): what they carry, their First Aid, what blood does to them. A survivor's own
-- are made here, yours in HN_Tend; every rule below asks the hands, not the wounded one.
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
Treat.PLAYED_VAR = "HNBandagePlayed" -- set by the rule a quarter of the way through, so a test can tell the move played (v0.2.104: half way was a hair's breadth from the end of the shortest)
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

-- (v0.2.101) the game's action time for each: ticks, less this per level of First Aid
Treat.TIMES = { bandage = { 120, 4 }, unbandage = { 120, 4 }, disinfect = { 120, 4 }, stitch = { 200, 4 }, suture = { 150, 4 }, unstitch = { 200, 4 },
    bullet = { 250, 6 }, glass = { 150, 4 }, glasshand = { 300, 4 }, splint = { 140, 4 } }
Treat.GAIN = { bullet = 20, glass = 15, splint = 15, stitch = 15 } -- First Aid XP
Treat.SOUNDS = { bandage = "FirstAidApplyBandage", unbandage = "FirstAidApplyBandage", disinfect = "FirstAidApplyAlcohol", stitch = "FirstAidApplyStitch",
    unstitch = "FirstAidApplyStitch", bullet = "FirstAidRemoveFromWound", glass = "FirstAidRemoveFromWound", splint = "FirstAidApplySplint" }
Treat.FAINT = 40          -- under this health a bleeding wound is bound first
Treat.SPIRITS = 0.15      -- litres to disinfect one wound
Treat.NO_SPLINT = { [7] = true, [8] = true, [9] = true } -- the torso and the head
Treat.STICKS = { Plank = true, TreeBranch = true, TreeBranch2 = true, WoodenStick = true, WoodenStick2 = true }

local function isDirty(e) return string.find(e.t, "Dirty", 1, true) ~= nil end

-- How long a bandage takes this person (game ms). The one hook for traits.
-- kind (v0.2.101): a key of Treat.TIMES; nil = a bandage.
function Treat.time(rec, kind)
    local t = Treat.TIMES[kind or "bandage"]
    local ticks = t[1] - t[2] * (rec.doc or Skills.level(rec, Treat.SKILL) or 0)
    if ticks < 1 then ticks = 1 end
    return ticks / Treat.TICKS_PER_S * 1000
end

-- The life of a new bandage (see the header).
function Treat.life(rec, e, r)
    if isDirty(e) then return 0 end
    local doc = (rec.doc or Skills.level(rec, Treat.SKILL) or 0) + 1
    return doc * 0.5 + doc * 0.5 * (r or Treat.roll)() + (e.bp or 0)
end

-- (v0.2.112) A survivor's hands: what the rules below ask of whoever does the treating.
--   doc: First Aid.  best(score): the best of what they carry (Carry.best).  has(e), drop(e),
--   put(e), touch(): their things.  useOne(e): one use of a thing.  sick(): blood, for somebody
--   Hemophobic.  gain(xp, why): First Aid learned.
function Treat.hands(rec, st)
    return {
        doc = Skills.level(rec, Treat.SKILL) or 0,
        best = function(score) return Carry.best(rec, score) end,
        has = function(e) return Treat.has(rec, e) end,
        drop = function(e) return Carry.drop(rec, e) end,
        put = function(e) return Carry.put(rec, e) end,
        touch = function() Carry.touch(rec) end,
        useOne = function(e) return Treat.useOne(rec, e) end,
        sick = function()
            if st ~= nil and Traits.has(rec, "base:hemophobic") then Panic.set(rec, st, math.min(100, (st.panic or 0) + Treat.BLOOD_PANIC)) end
        end,
        gain = function(xp, why) Skills.gain(rec, Treat.SKILL, xp, why) end,
    }
end
local function handsOf(x) return x.best ~= nil and x or Treat.hands(x) end

-- The thing they would bandage with: the most power, a clean one first. bleeding =
-- the wound bleeds (only then is a dirty one better than nothing). Returns the entry.
-- The hook for traits.
function Treat.pick(rec, bleeding)
    return handsOf(rec).best(function(e)
        if e.bp == nil then return nil end
        if isDirty(e) then
            if not bleeding then return nil end
            return e.bp
        end
        return 100 + e.bp
    end)
end

---------------------------------------------------------------------------
-- (v0.2.101) What they have to treat a wound with, and what it needs
---------------------------------------------------------------------------

-- What a real thing is good for, written on its entry (HN_Carry reads every thing through
-- this): mn a needle, mt thread, ms a suture needle, mb takes out bullets, mg glass, ma how
-- strong a disinfectant (4 the strongest), mw wipes, mp a splint, mk a stick for one.
function Treat.read(item, e)
    if instanceof(item, "Food") or instanceof(item, "Clothing") then return end
    local t = item:getType()
    if t == "Needle" or item:hasTag(ItemTag.SEWING_NEEDLE) then e.mn = true end
    if t == "Thread" or item:hasTag(ItemTag.THREAD) then e.mt = true end
    if t == "SutureNeedle" then e.ms = true end
    local pull = t == "Tweezers" or t == "SutureNeedleHolder"
    if pull or item:hasTag(ItemTag.REMOVE_BULLET) then e.mb = true end
    if pull or item:hasTag(ItemTag.REMOVE_GLASS) then e.mg = true end
    if t == "Splint" then e.mp = true elseif Treat.STICKS[t] then e.mk = true end
    local fc = item:getFluidContainer()
    if fc ~= nil then
        if not fc:isEmpty() then
            local a = fc:getProperties():getAlcohol() / fc:getAmount()
            if a + 0.001 >= 0.4 then e.ma = 4 * a end
        end
    elseif item:IsDrainable() and item:getAlcoholPower() == 4 then
        e.ma = 4
        if t == "AlcoholWipes" then e.mw = true end
    end
end
Carry.medHook = Treat.read
function Treat.isTool(e) return e.mn or e.mt or e.ms or e.mb or e.mg or e.ma ~= nil or e.mp or false end

local function enough(e) return e.ma ~= nil and (e.fl == nil or e.fl > Treat.SPIRITS) end

-- Everything of use on them, one pass.
function Treat.kit(rec)
    local k = {}
    handsOf(rec).best(function(x)
        if x.ms then k.suture = x end
        if x.mn then k.needle = x end
        if x.mt then k.thread = x end
        if x.mb then k.pull = x end
        if x.mg then k.pick = x end
        if x.mp then k.splint = x elseif x.mk then k.stick = x end
        if x.t == "Base.RippedSheets" then k.sheets = x end
        -- (things made for it before the whiskey)
        if enough(x) and (k.alcohol == nil or x.ma > k.alcohol.ma or (x.ma == k.alcohol.ma and x.fl == nil)) then k.alcohol = x end
        return nil
    end)
    return k
end

-- What part i needs now that they can do: { kind, e = what it uses up, tool }, or nil and
-- what is missing. weak: they are losing blood fast. by: whose hands (nil: their own).
function Treat.forPart(rec, i, k, weak, by)
    by = by or rec
    local p = rec.hp[i]
    local bare = p.ba == nil
    local open = Health.open(p)
    local function bandage()
        if open == nil or not (bare or p.ba.l <= 0) then return nil end
        local e = Treat.pick(by, p.bl ~= nil)
        -- a dirty bandage is changed only for a clean one
        if e ~= nil and not bare and isDirty(e) then e = nil end
        if e == nil then return nil, "they have nothing to bandage with" end
        return { kind = "bandage", e = e }
    end
    if weak and p.bl ~= nil then
        -- (v0.2.104: a bandage that holds stays on until they are stronger or it has stopped
        -- bleeding; it came off again for the stitching, and went on again, for ever)
        if not bare and p.ba.l > 0 then return nil end
        local b = bandage()
        if b ~= nil then return b end
    end
    local a = nil
    if p.bt ~= nil and k.pull ~= nil then a = { kind = "bullet", tool = k.pull }
    elseif p.gl ~= nil then a = { kind = "glass", tool = k.pick }
    elseif p.fr ~= nil and p.sp == nil and not Treat.NO_SPLINT[i] and (k.splint ~= nil or (k.stick ~= nil and k.sheets ~= nil)) then
        return { kind = "splint", e = k.splint or k.stick, e2 = k.splint == nil and k.sheets or nil }
    elseif k.alcohol ~= nil and p.al == nil and (p.wi ~= nil or (bare and (p.dw ~= nil or p.bi ~= nil or p.cu ~= nil))) then a = { kind = "disinfect", e = k.alcohol }
    elseif p.dw ~= nil and p.bt == nil and (k.suture ~= nil or (k.needle ~= nil and k.thread ~= nil)) then a = { kind = "stitch", e = k.suture or k.thread, tool = k.suture == nil and k.needle or nil }
    elseif p.st ~= nil and p.st.t >= Health.STITCH_DONE then a = { kind = "unstitch" } end
    if a ~= nil and not bare then
        -- the bandage comes off for it, if there will be one to put on again
        if p.ba.l <= 0 and open ~= nil and Treat.pick(by, false) == nil then a = nil else a = { kind = "unbandage", why = a.kind } end
    end
    if a ~= nil then return a end
    return bandage()
end

-- The next thing to do about their wounds: as Treat.forPart, with the part (i); or nil and why.
-- The worst wound first; a bare one before those that are bound.
function Treat.choose(rec, by)
    local hp = rec.hp
    if hp == nil then return nil end
    by = handsOf(by or rec)
    local k, best, bestRank, why = nil, nil, nil, nil
    local weak = Health.overall(rec) < Treat.FAINT
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil then
            k = k or Treat.kit(by)
            local a, w = Treat.forPart(rec, i, k, weak, by)
            if a ~= nil then
                local _, n = Health.open(p)
                local rank = (n or 20) * 10 - Health.PARTS[i].bleed + (p.ba ~= nil and 300 or 0)
                if bestRank == nil or rank < bestRank then
                    a.i = i
                    best, bestRank = a, rank
                end
            end
            why = why or w
        end
    end
    return best, why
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
    if body:getCurrentSquare() ~= nil then
        body:setVariable(Treat.VAR, "")
        if t.sound ~= nil then HN.tryOnce("treat.soundStop", function() body:getEmitter():stopOrTriggerSound(t.sound) end) end
    end
    Treat.last = { id = t.id, ok = ok, why = why, part = t.i, life = t.life, ms = HN.now() - t.at, kind = t.kind,
        played = body:getCurrentSquare() ~= nil and body:getVariableBoolean(Treat.PLAYED_VAR) == true }
    if Treat.log ~= nil then Treat.log[#Treat.log + 1] = Treat.last end -- (a test's own list)
end
Treat.log = nil

local DOING = { bandage = "to bandage their ", unbandage = "to take the bandage off their ", disinfect = "to disinfect their ", stitch = "to stitch their ", unstitch = "to take the stitches out of their ",
    bullet = "to get the bullet out of their ", glass = "to get the glass out of their ", splint = "to splint their " }

-- Start on part i: a = what Treat.forPart said (or, as before, the entry to bandage with).
function Treat.start(body, rec, st, i, a, now)
    if a.kind == nil then a = { kind = "bandage", e = a } end
    local time = a.kind
    if time == "stitch" and a.tool == nil then time = "suture" elseif time == "glass" and a.tool == nil then time = "glasshand" end
    st.treat = { id = rec.id, i = i, e = a.e, e2 = a.e2, tool = a.tool, kind = a.kind, at = now, ms = Treat.time(rec, time) }
    body:setVariable(Treat.PLAYED_VAR, false)
    body:setVariable(Treat.VAR, Treat.MOVE[i])
    local snd = Treat.SOUNDS[a.kind]
    if a.kind == "disinfect" and a.e.mw then snd = "FirstAidApplyAlcoholWipes" end
    st.treat.sound = HN.tryOnce("treat.sound", function() return body:getEmitter():playSound(snd) end)
    HN.dlog(Store.fullName(rec) .. " starts " .. DOING[a.kind] .. Health.PARTS[i].name .. (a.e ~= nil and " with " .. tostring(a.e.d) or ""))
    return true
end

-- What each does when its time is up: DO[kind](rec, st, t, p, H) -> the console line (%s: whose
-- part it is), or nil and why it could not be. rec: the wounded one. H: the hands.
local DO = {}
function DO.bandage(rec, st, t, p, H)
    if Health.open(p) == nil then return nil, "the wound closed first" end
    if not H.drop(t.e) then return nil, "the bandage is gone" end
    if p.bl ~= nil then H.sick() end
    local life = Treat.life(H, t.e)
    t.life = life
    local old = Health.bandage(rec, t.i, life, t.e)
    if life > 0 then H.gain(Treat.XP, "bandaging") end
    if st ~= nil then HN.news(rec, st, "bandaged") end -- (v0.2.14: pressure)
    return "bandages %s with " .. tostring(t.e.d) .. (old ~= nil and " (the dirty one comes off)" or "")
end
function DO.unbandage(rec, st, t, p, H)
    local ba = Health.unbandage(rec, t.i)
    if ba == nil then return nil, "it had come off" end
    if ba.l > 0 and ba.t ~= nil then H.put({ t = ba.t, d = ba.d, w = ba.w, bp = ba.bp, al = ba.al }) end
    return "takes the bandage off %s"
end
function DO.disinfect(rec, st, t, p, H)
    local e = t.e
    if not H.has(e) or not enough(e) then return nil, "there is none left" end
    if e.fl ~= nil then
        e.fl = e.fl - Treat.SPIRITS
        H.touch(e)
    else
        H.useOne(e)
    end
    Health.disinfect(rec, t.i, e.ma, math.max(0, e.ma * 13 - H.doc / 2))
    return "disinfects %s with " .. tostring(e.d)
end
function DO.stitch(rec, st, t, p, H)
    if p.dw == nil then return nil, "the wound closed first" end
    if not H.has(t.e) or (t.tool ~= nil and not H.has(t.tool)) then return nil, "the needle is gone" end
    local d = H.doc
    H.useOne(t.e)
    H.sick()
    local time = (1 + d) / 2 * (2 + 3 * Treat.roll())
    Health.stitch(rec, t.i, time, Treat.roll() * math.floor(5 + d * 2.5) < 1, math.max(0, (t.tool == nil and 10 or 20) - d))
    return "stitches %s with " .. tostring(t.e.d)
end
function DO.unstitch(rec, st, t, p, H)
    if p.st == nil then return nil, "there are none" end
    H.sick()
    local early = p.st.t < Health.STITCH_DONE
    Health.unstitch(rec, t.i, math.max(0, 5 - H.doc))
    return "takes the stitches out of %s: it has " .. (early and "opened again" or "healed")
end
function DO.bullet(rec, st, t, p, H)
    if p.bt == nil then return nil, "there is none" end
    if not H.has(t.tool) then return nil, "the " .. tostring(t.tool.d) .. " are gone" end
    H.sick()
    Health.takeBullet(rec, t.i, H.doc, 80 - H.doc)
    return "gets the bullet out of %s with " .. tostring(t.tool.d)
end
function DO.glass(rec, st, t, p, H)
    if p.gl == nil then return nil, "there is none" end
    H.sick()
    Health.takeGlass(rec, t.i, 30 - H.doc + (t.tool == nil and 30 or 0))
    return "gets the glass out of %s" .. (t.tool ~= nil and " with " .. tostring(t.tool.d) or " with their fingers")
end
function DO.splint(rec, st, t, p, H)
    if p.fr == nil then return nil, "it has healed" end
    if not H.has(t.e) or (t.e2 ~= nil and not H.has(t.e2)) then return nil, "the splint is gone" end
    H.drop(t.e)
    if t.e2 ~= nil then H.drop(t.e2) end
    Health.splint(rec, t.i, (H.doc + 1) / 2, t.e)
    return "splints %s with " .. tostring(t.e.d)
end
Treat.DO = DO

function Treat.has(rec, e) return Carry.best(rec, function(x) if x == e then return 1 end return nil end) ~= nil end
-- One use of a thing: a spool of thread or a box of wipes has several, a suture needle one.
function Treat.useOne(rec, e)
    if e.u ~= nil and e.u > 1 then
        e.u = e.u - 1
        Carry.touch(rec)
        return
    end
    Carry.drop(rec, e)
end

-- (v0.2.112) One treatment on rec's part t.i with these hands: what it does, the First Aid it
-- teaches, and the console line. Returns that, or nil and why it could not be.
function Treat.apply(rec, st, t, H, doctor, whose)
    local p = rec.hp and rec.hp[t.i]
    if p == nil then return nil, "the wound closed first" end
    local text, why = DO[t.kind](rec, st, t, p, H)
    if text == nil then return nil, why end
    local xp = Treat.GAIN[t.kind]
    if xp ~= nil then H.gain(xp, "treating a wound") end
    text = doctor .. " " .. string.gsub(text, "%%s", function() return whose .. " " .. Health.PARTS[t.i].name end, 1)
    HN.log(text)
    return text
end

-- The time is up: it is done.
local function finish(body, rec, st, now)
    local t = st.treat
    local text, why = Treat.apply(rec, st, t, Treat.hands(rec, st), Store.fullName(rec), "their")
    if text == nil then return stop(body, st, false, why) end
    stop(body, st, true, nil)
    st.treatAt = nil -- (what comes next, if anything, at the next look)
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
    if rec.hp == nil then return end
    if st.treatAt ~= nil and now < st.treatAt then return end
    st.treatAt = now + Treat.LOOK_MS
    st.treatWhy = nil
    local a, none = Treat.choose(rec)
    if a == nil then
        st.treatWhy = none
        return
    end
    local ok, why = Treat.free(body, rec, st, now)
    if not ok then
        st.treatWhy = why
        return
    end
    Treat.start(body, rec, st, a.i, a, now)
end

Health.onBad = function(rec, i) HN.log(Store.fullName(rec) .. "'s wound has gone bad: " .. Health.PARTS[i].name) end

-- A bandage that came off a healed wound: a clean one goes back in their pockets
-- (HN_Health calls this from its once-a-minute step; table work only).
Health.onBandageOff = function(rec, i, ba)
    if ba.l <= 0 or ba.t == nil then return end
    Carry.put(rec, { t = ba.t, d = ba.d, w = ba.w, bp = ba.bp, al = ba.al })
end

-- (v0.2.10) They pick up a clean bandage they see, until they carry Treat.KEEP of them
-- (HN_Carry's looking for things). The hook for traits.
Treat.KEEP = 2
-- (v0.2.101) one of each thing to treat a wound with: something to stitch with, to disinfect
-- with (made for it: a bottle of whiskey is not worth carrying for that), and tweezers.
function Treat.wantsTool(rec, item)
    if item:isCanBandage() then return false end
    local e = {}
    Treat.read(item, e)
    if not Treat.isTool(e) then return false end
    local k = Treat.kit(rec)
    if e.ms then return k.suture == nil and (k.needle == nil or k.thread == nil) end
    if e.mn and k.needle == nil and k.suture == nil then return true end
    if e.mt and k.thread == nil and k.suture == nil then return true end
    if e.mb and k.pull == nil and not instanceof(item, "HandWeapon") then return true end
    return e.ma ~= nil and e.ma >= 3.9 and k.alcohol == nil
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Treat.wantsTool(rec, item) end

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
