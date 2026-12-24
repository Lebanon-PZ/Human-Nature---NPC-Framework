-- Human Nature: health and body parts (v0.1.127, health-plan.md stage 1; v0.1.131
-- stage 2: wounds over time).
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
--    it (gear comes later, so not yet). Scratch (BodyPart.setScratched): a wound time
--    of 7 to 15, Fast Healer 4 to 10, Slow Healer 15 to 25. Deep wound
--    (generateDeepWound): 15 to 20, 11 to 15, 20 to 32. Both x the world's Injury
--    Severity (low x0.5, normal x1, high x1.5). A deep wound also bleeds
--    (generateBleeding: 0.7 to 1 x its time, plus 0.3 to 0.6 x a scratch's, x Injury
--    Severity, x the part's bleeding weight).
--
-- Stage 2 (v0.1.131), wounds over time (BodyPart.DamageUpdate, BodyDamage.Update):
--  * The game's clock for wounds is NOT game hours (v0.1.127 had that wrong). Each
--    frame every number moves by a rate x GameTime.getMultiplier(), which is about 48
--    a real second at normal speed, whatever the day length. In game time that is
--    2 x the day length in real minutes per game minute (Health.units): with 1-hour
--    days, 120 a game minute.
--  * While open, each wound takes part health per unit: scratch 0.9375, cut 1.875,
--    deep wound 3.125, bite 2.1875, burn 3.75, fracture 3.125, all x 0.0057142857
--    (x5 on the neck). (Bandages, stitches and splints change these: treatment, later.)
--  * Each wound's time goes down per unit: scratch 0.00001, cut 0.000001, deep wound
--    0.000002, bite 0.000005, burn 0.000005, fracture 0.000005, bleeding 0.00002. At 0
--    it has healed; a healed scratch or cut stops its bleeding.
--  * Bleeding takes overall health: 0.2857143 x 0.0057142857 x (its time / 10) per
--    unit, spread over all 17 parts (BodyDamage.ReduceGeneralHealth: each part loses
--    the share / 17 / its damage weight).
--  * Healing back (BodyDamage.Update, AddGeneralHealth): per unit 0.002, shared by the
--    parts under 100. Hungry or thirsty at level 2: 0.0013; at 3: 0.0008; at 4: none.
--    Asleep: 0.02 (none if starving or parched).
--
-- (v0.1.132, Joe: "just like vanilla. and depending on the injury, it affects
-- movement") Dying and moving:
--  * At 0 overall health they die, as a player does: no "down" first. The body falls
--    as a corpse and the record goes (Health.onZero, set by HN_Runtime).
--  * The limp (IsoGameCharacter.getFootInjurySpeedModifier and calculateInjurySpeed):
--    for the groin, thighs, shins and feet, each part's wound times over its weights
--    (scratch / cut / burn / deep wound: groin, thighs, shins 45 / 55 / 15 / 20; feet
--    35 / 45 / 10 / 15), counted once a scratch is over 2, a cut over 5, or any deep
--    wound or burn, plus a bite / 20. A foot with a deep wound or a bite counts 1 at
--    least. The game adds them up in two alternating groups, the sign says which side
--    limps. That is the player's "WalkInjury": the walk and run animations blend the
--    game's light and heavy limps in by it (HN_HumanWalk.xml, HN_HumanRun.xml).
--  * Speed (calculateBaseSpeed, calculateWalkSpeed): each injured part of the upper or
--    lower torso, head or neck takes 0.1 off the walk (of 0.8), and the limp takes
--    |WalkInjury| / 1.5 off the run. Scaled so an unhurt survivor walks and runs as
--    before (the animation's "WalkSpeed", 1 = full pace).
--
-- (v0.1.133, Joe: "im bashing a npc with a hammer and they dont die or take damage")
-- Weapon hits, by the game's rules for one player hitting another
-- (BodyDamage.DamageFromWeapon, called with no part, as for players):
--  * A random part of the 17. The clothing on it may stop the hit: under its defense
--    on 100 (IsoGameCharacter.getBodyPartClothingDefense, the body's own clothes).
--  * Blades and other sharp weapons: a deep wound 1 in 6, else a cut 1 in 3, else a
--    scratch. Blunt ones: a cut 1 in 4, else a scratch. Firearms: a bullet in it.
--  * And the part takes the hit at once: the weapon's damage (between its smallest and
--    largest) x 15, x4 on the head or neck, x2 on the upper torso.
--  * A cut (BodyPart.setCut): a wound time of 10 to 20 (Fast Healer 5 to 10, Slow
--    Healer 20 to 30), x Injury Severity, and it bleeds. A bullet stays in and hurts
--    (3.125 a unit) until taken out (treatment, later).
--  * Worked out from time gone by, in steps of a game minute, when asked and once a
--    game minute for the hurt (riding on the needs' minute walk). Pain and dying come next.
--
-- (v0.2.8, combat-plan.md stage 5; Joe, 2026-12-18: "a bite always infects, a scratch
-- by chance", and 2026-12-20: "die, then rise") The zombie infection, by the game's
-- rules (BodyDamage.AddRandomDamageFromZombie, Update, pickMortalityDuration;
-- IsoGameCharacter.shouldBecomeZombieAfterDeath):
--  * A zombie's bite always infects; its cut 25 times in 100; its scratch 7 in 100.
--    The world's Transmission: 2 (saliva only) and a cut or scratch never infects;
--    4 (none) and nothing does. Wounds from weapons and falls never do.
--  * How long they have is picked once, when they are infected, from the world's
--    Mortality: 1 at once; 2 up to 30 s; 3 half a minute to a minute; 4 3 to 12 hours;
--    5 2 to 3 days; 6 1 to 2 weeks; 7 never (then there is no infection to speak of).
--    Resilient x1.25, Prone to Illness x0.75.
--  * With p = the share of that time gone by, overall health can be no more than
--    (1 - p x p x p x p) x 100 (once that is 99 or less). At p = 1 they are dead.
--  * Who gets up after death: with Transmission 1 or 2 the infected; with 3 (everyone
--    is infected) everybody; with 4 nobody.
--  Kept as rec.inf = { at = the game minute they were infected, d = game hours they
--  have, c = what did it }. Worked out from the time gone by when their health is
--  asked, so it is right far away and across saves. (v0.2.102) They feel it: the Sick
--  moodle rises with it (HN_Ill). Not yet: knowing they are infected.
--  Call rate: nothing of its own. For the infected, each ask for overall health is one
--  clock read and three multiplications more; the once-a-game-minute walk that moves
--  wounds on also asks whether the infection has killed them.
--
-- (v0.2.9, combat-plan.md stage 6: bandaging) A bandage on a part, by the game's rules
-- (BodyPart.DamageUpdate; ISApplyBandage.lua):
--  * While a part is bandaged its scratch, cut, bite and burn take no health, its
--    bleeding takes none, and a deep wound or a bullet takes half (1.5625 for 3.125).
--  * Wounds heal faster under it, per unit: scratch 0.00015 (for 0.00001), cut 0.00005
--    (0.000001), deep wound 0.00002 (0.000002), bite and burn 0.0001 (0.000005),
--    bleeding 0.0002 (0.00002).
--  * The bandage wears, per unit, for each wound under it: scratch 0.00008, cut
--    0.00001, deep wound, bite and burn 0.0001, bleeding 0.0003 (0.005 over a deep
--    wound). At 0 it is dirty. A dirty one still covers the wound (the game's rules
--    above ask only "bandaged?"); what it risks is a wound going bad
--    (below).
--  * A deep wound with no bandage never closes: its time stops at 3.
--  * A new bandage's life: its Bandage Power (a bandage 4, ripped sheets 2, a plaster
--    1.5, anything dirty 0.5) + a roll between half and all of (First Aid + 1). One
--    whose name says Dirty starts at 0.
--  Kept on the part: p.ba = { l = life left, t = the item's type, d = its name, w = its
--  weight, bp = its power, al = true when soaked in alcohol }. When nothing is left
--  under it the bandage comes off by itself: a clean one goes back in their pockets
--  (Health.onBandageOff, set by HN_Treat), a dirty one is thrown away.
--  Putting one on is HN_Treat.lua. Call rate: nothing of its own; it rides the same
--  once-a-game-minute step as the wounds.
--
-- (v0.2.91, living-plan.md L2) Hunger and thirst, by the game's rule (BodyDamage.Update,
-- ReduceGeneralHealth): only the last level of each takes health, 0.0165 / 50 a unit
-- Starving and 0.0165 / 10 a unit Dying of Thirst, off overall health, spread over the 17
-- parts as bleeding is. Nothing heals back meanwhile (above). With one-hour days that is
-- 42 game hours of starving, or 8.4 of dying of thirst, from full health to none, and at
-- none they die like anyone (Joe's call 1 of living-plan.md). A line in the console as
-- their health goes under 75, 50 and 25. Eating or drinking stops it at once.
-- Call rate: nothing of its own: the same once-a-game-minute step, now also for someone
-- unhurt who is at the last level.
--
-- (v0.2.101, living-plan.md L6) Proper treatment and wounds going bad, by the game's rules
-- (BodyPart.DamageUpdate, getPain, setStitched, setHaveBullet, setWoundInfectionLevel; the
-- doing of it is HN_Treat):
--  * A wound can go bad (its own infection, nothing to do with zombies): a scratch, cut,
--    deep wound or stitches. The game rolls 1 in N a frame, N made longer by the frame rate
--    over 30, so 30 / N a real second; at normal speed that is 0.625 / N a unit
--    (Health.BAD_RATE). N = 40000, less 10000 with no bandage or 35000 with a dirty one,
--    less 20000 for a scratch, 25000 a cut, 30000 a deep wound, 24000 glass; never under
--    5000. Stitches add a roll of their own: 1 in 20000 bare, 80000 bandaged, none under a
--    bandage soaked in alcohol. Under such a bandage, while it is not dirty, nothing goes bad.
--  * How bad it is (p.wi, 0 to 10) grows 0.00001 a unit, ten times that with glass in it. It is
--    that much more pain. (It makes nobody ill: the game has no such rule, and
--    Joe settled on 2026-12-23 that neither do we.)
--  * Disinfected (p.al, 4 for a wipe): it goes down 0.0002 a unit, and takes as much off how bad
--    the wound is; while any is left nothing goes bad. A bandage with alcohol takes 0.0006.
--    An infected wound wears its bandage 0.0002 a unit more. At 0 it is clean again.
--  * Stitched (p.st = { t }): the deep wound and its bleeding are over at once. The time runs
--    up, 0.0005 a unit under a bandage, 0.0002 bare, to 50; it hurts by 35 less that, half
--    under a bandage. From Health.STITCH_DONE on the stitches can come out, which leaves a
--    scratch.
--  * A bullet taken out leaves a deep wound (17 to 23 less half of First Aid; Fast Healer 12
--    to 18, Slow Healer 22 to 28; x Injury Severity) that bleeds.
--  * A splint (p.sp = { f = its factor, t, d, w }): the fracture takes no health, heals 0.00005 x f
--    a unit for 0.000005, and hurts half.
--  * What a treatment itself hurts (p.ap) wears off 0.005 a unit: a minute or so.
--
-- (v0.2.102, living-plan.md L7) Being ill (HN_Ill): what poison and a Fever take is one more
-- loss in the same step (Health.illHook), and unlike hunger it does not stop them healing
-- meanwhile, which asleep makes up for much of it. Nauseous and Sick slow healing as hunger does.
--
-- Where it lives: on the survivor's saved record (rec.hp), not on the body, which is
-- thrown away when you leave and doesn't exist far away. Only hurt parts are written
-- down: rec.hp[i] = { h = part health (nil = 100), sc = scratch, dw = deep wound, ... },
-- each wound { at = the game minute it happened, t = the game's wound time left, c = what did
-- it ("fall"; v0.1.128, after reading A-Life: so later they can say how they got hurt,
-- and remember who did it) }. A survivor
-- with nothing wrong has no rec.hp at all. All 17 parts can always be asked about.
--
-- Call rate: nothing per frame. A hurt (a trip): a few table writes. Asking for
-- overall health: 17 multiplications. (v0.1.131) Once a game minute, survivors with
-- something wrong (rec.hp) are moved on by one step each: a pass over their few hurt
-- parts. Nobody hurt: one loop over the records that finds no rec.hp. Far away, the
-- same: the record is all there is. A long gap (a reload after days) is done in at
-- most Health.MAX_STEPS steps.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"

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
    { "bl", "bleeding" }, { "st", "stitches in it" }, -- (v0.2.101)
}
Health.ARMS = { 1, 6 }   -- a trip hurts a random arm part (hands to upper arms) ...
Health.LEGS = { 12, 17 } -- ... or, half the time, a random leg part (thighs to feet)
Health.TRIP_N = 4        -- 1 in (this + Nimble): a trip injures
Health.SEVERITY = { 0.5, 1.0, 1.5 } -- SandboxVars.InjurySeverity 1 to 3
-- the game's wound time: { plain, Fast Healer, Slow Healer }, each a { from, to }
Health.HEAL = {
    sc = { { 7, 15 }, { 4, 10 }, { 15, 25 } },
    dw = { { 15, 20 }, { 11, 15 }, { 20, 32 } },
    cu = { { 10, 20 }, { 5, 10 }, { 20, 30 } }, -- (v0.1.133)
    bi = { { 50, 80 }, { 30, 50 }, { 80, 150 } }, -- (v0.2.6: a zombie's bite, BodyPart.SetBitten)
}

-- (v0.1.131) over time, per unit of the game's wound clock (see the header)
Health.SCALER = 0.0057142857
Health.NECK = 10          -- the part whose damage is x5
Health.HURT = { sc = 0.9375, cu = 1.875, dw = 3.125, bi = 2.1875, bu = 3.75, fr = 3.125, bt = 3.125 }
Health.MEND = { sc = 0.00001, cu = 0.000001, dw = 0.000002, bi = 0.000005, bu = 0.000005, fr = 0.000005, bl = 0.00002 }
Health.BLEED = 0.2857143
-- (v0.2.9) under a bandage: what a wound still takes, how fast it heals, how it wears the bandage
Health.HURT_BANDAGED = { dw = 1.5625, bt = 1.5625 }
Health.MEND_BANDAGED = { sc = 0.00015, cu = 0.00005, dw = 0.00002, bi = 0.0001, bu = 0.0001, fr = 0.000005, bl = 0.0002 }
Health.WEAR = { sc = 0.00008, cu = 0.00001, dw = 0.0001, bi = 0.0001, bu = 0.0001, bl = 0.0003 }
Health.WEAR_BLEED_DEEP = 0.005
Health.DEEP_OPEN = 3      -- an unbandaged deep wound's time never goes under this
-- every kind of wound a bandage goes over, the worst first (which to bandage first)
Health.BANDAGE_FOR = { "bl", "dw", "bi", "bt", "cu", "bu", "sc", "st" } -- (v0.2.101: and stitches, until they can come out)
-- (v0.2.101) wounds going bad, stitches, splints (see the header)
Health.BAD_ON = true
Health.BAD_RATE = 30 / 48
Health.BAD_N, Health.BAD_LEAST = 40000, 5000
Health.BAD_BARE, Health.BAD_DIRTY = 10000, 35000
Health.BAD_LESS = { sc = 20000, cu = 25000, dw = 30000, gl = 24000, bu = 23000 }
Health.BAD_STITCH, Health.BAD_STITCH_BA = 20000, 80000
Health.BAD_GROWS, Health.BAD_GROWS_GLASS, Health.BAD_MOST = 0.00001, 0.0001, 10
Health.ALCOHOL, Health.ALCOHOL_BANDAGE, Health.BAD_WEAR = 0.0002, 0.0006, 0.0002
Health.STITCH, Health.STITCH_BA, Health.STITCH_WEAR = 0.0002, 0.0005, 0.0001
Health.STITCH_DONE, Health.STITCH_MOST, Health.STITCH_PAIN = 40, 50, 35
Health.SPLINT = 0.00005
Health.PAIN_GONE = 0.005
Health.AFTER_BULLET = { { 17, 23 }, { 12, 18 }, { 22, 28 } }
Health.roll01 = function() return ZombRand(1000000) / 1000000 end -- tests put their own in
Health.REGEN = { 0.002, 0.0013, 0.0008, 0 } -- by the worst of hunger and thirst: under 2, 2, 3, 4
Health.REGEN_ASLEEP = 0.02
Health.STARVE = 0.0165 / 50 -- (v0.2.91) overall health a unit takes at the last level of hunger ...
Health.PARCH = 0.0165 / 10  -- ... and of thirst
Health.WARN = { 75, 50, 25 } -- a console line as their health goes under each of these
Health.STEP_MIN = 1       -- game minutes a step
Health.MAX_STEPS = 600    -- a longer gap is done in this many bigger steps

local EMPTY = {}         -- what a part with nothing wrong reads as (never written to)

local function roll(n) return ZombRand(n) end
-- a float from..to (ZombRand only gives whole numbers)
local function rollFloat(from, to, r)
    return from + (to - from) * (r or roll)(10000) / 10000
end

function Health.now() return HN.worldMinutes() end

-- Units of the game's wound clock per game minute: 2 x real minutes per game day.
function Health.units()
    local mpd = getGameTime():getMinutesPerDay()
    if type(mpd) ~= "number" or mpd <= 0 then mpd = 60 end
    return 2 * mpd
end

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

-- (v0.2.8) The zombie infection (see the header).
Health.INFECT = { bi = 100, cu = 25, sc = 7 } -- chance in 100, by the wound a zombie gave
-- game hours they have, { from, to }, by the world's Mortality (1 = at once, 7 = never)
Health.MORTALITY = { [1] = { 0, 0 }, [2] = { 0, 30 / 3600 }, [3] = { 0.5 / 60, 1 / 60 }, [4] = { 3, 12 },
    [5] = { 48, 72 }, [6] = { 168, 336 } }

-- The world's settings the infection reads: Transmission (1 blood and saliva, 2 saliva
-- only, 3 everyone is infected, 4 none) and Mortality (1 to 7). Plain table reads.
function Health.lore()
    local lore = (SandboxVars or {}).ZombieLore or {}
    local tr, mo = lore.Transmission, lore.Mortality
    if tr ~= 2 and tr ~= 3 and tr ~= 4 then tr = 1 end
    if type(mo) ~= "number" or mo < 1 or mo > 7 then mo = 5 end
    return tr, mo
end

-- The chance in 100 that this wound from a zombie infects. The one hook for traits.
function Health.infectChance(rec, kind)
    local tr, mo = Health.lore()
    if tr == 4 or mo == 7 then return 0 end
    if kind ~= "bi" and tr == 2 then return 0 end
    return Health.INFECT[kind] or 0
end

-- Game hours an infection takes to kill this person, picked once. nil = never.
function Health.mortalHours(rec, r)
    local _, mo = Health.lore()
    local range = Health.MORTALITY[mo]
    if range == nil then return nil end
    local h = rollFloat(range[1], range[2], r)
    if Traits.has(rec, "base:resilient") then h = h * 1.25 end
    if Traits.has(rec, "base:pronetoillness") then h = h * 0.75 end
    return h
end

-- They are infected now (unless they already are, or the world's infection never
-- kills). Returns true when this infected them.
function Health.infect(rec, now, r, cause)
    if rec.inf ~= nil then return false end
    local h = Health.mortalHours(rec, r)
    if h == nil then return false end
    now = now or Health.now()
    rec.inf = { at = math.floor(now), d = HN.round(h * 1000) / 1000, c = cause }
    Health.checkDeath(rec) -- (Mortality "at once")
    return true
end

-- A zombie just gave them this wound: does it infect? The game's roll.
function Health.zombieWound(rec, kind, now, r)
    local chance = Health.infectChance(rec, kind)
    if chance <= 0 or rec.inf ~= nil then return false end
    if chance < 100 and not ((r or roll)(100) < chance) then return false end
    return Health.infect(rec, now, r, "a zombie")
end

-- How far along the infection is, 0 to 1. nil = not infected.
function Health.sick(rec, now)
    local inf = rec.inf
    if inf == nil then return nil end
    if inf.d <= 0 then return 1 end
    local p = ((now or Health.now()) - inf.at) / 60 / inf.d
    if p < 0 then p = 0 end
    if p > 1 then p = 1 end
    return p
end

-- Do they get up as a zombie when they die? (the game's rule, see the header)
function Health.rises(rec)
    local tr = Health.lore()
    if tr == 4 then return false end
    if tr == 3 then return true end
    return rec.inf ~= nil
end

-- The game's sum (see the header). (v0.2.8) And no more than the infection leaves.
function Health.overall(rec, now)
    local v = 100
    local hp = rec.hp
    if hp ~= nil then
        local lost = 0
        for i = 1, Health.N do
            local p = hp[i]
            if p ~= nil and p.h ~= nil then lost = lost + (100 - p.h) * Health.PARTS[i].dmg end
        end
        if lost > 100 then lost = 100 end
        v = 100 - lost
    end
    if rec.inf ~= nil then
        local p = Health.sick(rec, now)
        local cap = (1 - p * p * p * p) * 100
        if cap <= 99 and cap < v then v = cap end
    end
    return v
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

-- The game's wound time for a new wound of this kind, for this person (see the header).
function Health.healHours(rec, kind, r)
    local h = Health.HEAL[kind]
    local range = h[1]
    if Traits.has(rec, "base:fasthealer") then range = h[2]
    elseif Traits.has(rec, "base:slowhealer") then range = h[3] end
    return rollFloat(range[1], range[2], r) * Health.severity()
end

-- (v0.1.131) How long a part bleeds, from its wounds now (BodyPart.generateBleeding).
function Health.bleedTime(rec, i, r)
    local p = Health.part(rec, i)
    local t = 0
    if p.sc ~= nil then t = t + rollFloat(p.sc.t * 0.3, p.sc.t * 0.6, r) end
    if p.cu ~= nil then t = t + rollFloat(p.cu.t * 0.7, p.cu.t, r) end
    if p.bu ~= nil then t = t + rollFloat(p.bu.t * 0.3, p.bu.t * 0.6, r) end
    if p.dw ~= nil then t = t + rollFloat(p.dw.t * 0.7, p.dw.t, r) end
    if p.bt ~= nil then t = t + rollFloat(5, 10, r) end
    if p.bi ~= nil then t = t + rollFloat(7.5, 15, r) end
    return t * Health.severity() * Health.PARTS[i].bleed
end

-- A new wound on part i (kind = "sc", "dw", ...): now = game minute; cause = what did
-- it, in words that follow "from" ("a fall", "being knocked down by you"), or nil.
-- (v0.1.131) Time is moved on to now first, so the wound starts now; a deep wound
-- bleeds, as in the game.
function Health.wound(rec, i, kind, now, r, cause)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    local time = 1
    if Health.HEAL[kind] ~= nil then time = HN.round(Health.healHours(rec, kind, r) * 10) / 10 end
    p[kind] = { at = math.floor(now), t = time, c = cause }
    if kind == "dw" or kind == "cu" or kind == "bt" or kind == "bi" then -- (v0.2.6: a bite bleeds, SetBitten)
        p.bl = { at = math.floor(now), t = HN.round(Health.bleedTime(rec, i, r) * 10) / 10, c = cause }
    end
    if rec.hpAt == nil then rec.hpAt = now end
    return p[kind]
end

Health.illHook = nil -- (v0.2.102, set by HN_Ill) fn(rec, minute) -> what being ill takes a unit then, and the Sick level
Health.illTick = nil -- (v0.2.102) fn(rec, now): once a game minute, for somebody ill or infected

-- (v0.1.131) How fast this person heals back now, per unit (see the header).
-- ill (v0.2.102): their Sick level (the game slows healing for Nauseous and Sick only).
function Health.regenRate(rec, ill)
    local worst = math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"))
    if ill == 2 or ill == 3 then worst = math.max(worst, ill) end
    if Needs.asleep(rec) then
        if worst >= 4 then return 0 end
        return Health.REGEN_ASLEEP
    end
    if worst >= 4 then return Health.REGEN[4] end
    if worst >= 3 then return Health.REGEN[3] end
    if worst >= 2 then return Health.REGEN[2] end
    return Health.REGEN[1]
end

local function scaler(i)
    if i == Health.NECK then return Health.SCALER * 5 end
    return Health.SCALER
end

-- (v0.2.101) One part's infection, stitches and passing pain over u units (see the header).
function Health.badN(p)
    local ba = p.ba
    local n = Health.BAD_N
    if ba == nil then n = n - Health.BAD_BARE elseif ba.l <= 0 then n = n - Health.BAD_DIRTY end
    for kind, less in pairs(Health.BAD_LESS) do if p[kind] ~= nil then n = n - less end end
    if n < Health.BAD_LEAST then n = Health.BAD_LEAST end
    return n
end
local function goesBad(n, u) return Health.roll01() < 1 - math.exp(-Health.BAD_RATE / n * u) end
local function nurse(rec, i, p, u)
    local ba = p.ba
    if Health.BAD_ON and p.wi == nil and rec.inf == nil and (p.sc ~= nil or p.cu ~= nil or p.dw ~= nil or p.st ~= nil) then
        local soaked = ba ~= nil and ba.al == true and ba.l > 0
        if not soaked and goesBad(Health.badN(p), u) then p.wi = 0 end
        if p.wi == nil and p.st ~= nil and not (ba ~= nil and ba.al == true) and goesBad(ba ~= nil and Health.BAD_STITCH_BA or Health.BAD_STITCH, u) then p.wi = 0 end
    end
    if p.wi ~= nil then
        local was = p.wi
        if (p.al or 0) > 0 then p.wi = p.wi - Health.ALCOHOL * u
        elseif p.gl ~= nil then p.wi = p.wi + Health.BAD_GROWS_GLASS * u
        else p.wi = p.wi + Health.BAD_GROWS * u end
        if ba ~= nil and ba.l > 0 then
            if ba.al == true then p.wi = p.wi - Health.ALCOHOL_BANDAGE * u end
            ba.l = ba.l - Health.BAD_WEAR * u
        end
        if p.wi > Health.BAD_MOST then p.wi = Health.BAD_MOST end
        if p.wi <= 0 then p.wi = nil
        elseif was == 0 and Health.onBad ~= nil then HN.tryOnce("health.onBad", Health.onBad, rec, i) end
    end
    if p.al ~= nil then
        p.al = p.al - Health.ALCOHOL * u
        if p.al <= 0 then p.al = nil end
    end
    if p.st ~= nil then
        p.st.t = math.min(Health.STITCH_MOST, p.st.t + (ba ~= nil and Health.STITCH_BA or Health.STITCH) * u)
        if ba ~= nil then ba.l = ba.l - Health.STITCH_WEAR * u end
    end
    if p.ap ~= nil then
        p.ap = p.ap - Health.PAIN_GONE * u
        if p.ap <= 0 then p.ap = nil end
    end
end
-- Only what goes with a wound is left, and the wound is gone: that goes too.
local function mended(p)
    if p.wi == nil and p.al == nil and p.ap == nil and p.sp == nil then return end
    for k = 1, #Health.WOUNDS do if p[Health.WOUNDS[k][1]] ~= nil then return end end
    p.wi, p.al, p.ap, p.sp = nil, nil, nil, nil
end
Health.onBad = nil -- fn(rec, i): a wound went bad (HN_Treat says it)

-- One step of u units (see the header). drain (v0.2.91): overall health hunger and
-- thirst take in it. loss, ill (v0.2.102): what being ill takes in it, and their Sick level.
local function step(rec, u, drain, loss, ill)
    local hp = rec.hp
    local regen = Health.regenRate(rec, ill) * u
    if drain > 0 then regen = 0 end
    local hurt, bleedLoss = 0, drain + (loss or 0)
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil then
            if p.h ~= nil and p.h < 100 then hurt = hurt + 1 end
            -- (v0.2.9) a bandaged part's bleeding takes nothing
            if p.bl ~= nil and p.ba == nil then bleedLoss = bleedLoss + Health.BLEED * scaler(i) * (p.bl.t / 10) * u end
        end
    end
    local share = 0
    if hurt > 0 then share = regen / hurt end
    for i = 1, Health.N do
        local p = hp[i]
        if p == nil and bleedLoss > 0 then p = writable(rec, i) end
        if p ~= nil then
            local h = p.h or 100
            local wasHurt = h < 100
            local ba = p.ba -- (v0.2.9)
            for kind, rate in pairs(Health.HURT) do
                if p[kind] ~= nil and not (kind == "fr" and p.sp ~= nil) then
                    if ba ~= nil then rate = Health.HURT_BANDAGED[kind] or 0 end
                    h = h - rate * scaler(i) * u
                end
            end
            if bleedLoss > 0 then h = h - bleedLoss / Health.N / Health.PARTS[i].dmg end
            if wasHurt then h = h + share end
            local deep = p.dw ~= nil
            nurse(rec, i, p, u) -- (v0.2.101)
            for kind, rate in pairs(Health.MEND) do
                local w = p[kind]
                if w ~= nil then
                    if ba ~= nil then
                        rate = Health.MEND_BANDAGED[kind] or rate
                        local wear = Health.WEAR[kind] or 0
                        if kind == "bl" and deep then wear = Health.WEAR_BLEED_DEEP end
                        ba.l = ba.l - wear * u
                    end
                    if kind == "fr" and p.sp ~= nil then rate = Health.SPLINT * p.sp.f end -- (v0.2.101)
                    w.t = w.t - rate * u
                    if kind == "dw" and ba == nil and w.t < Health.DEEP_OPEN then w.t = Health.DEEP_OPEN end
                    if w.t <= 0 then
                        p[kind] = nil
                        if kind == "sc" or kind == "cu" then p.bl = nil end
                    end
                end
            end
            if ba ~= nil then
                if ba.l < 0 then ba.l = 0 end
                if not Health.open(p) then -- nothing left under it: it comes off
                    p.ba = nil
                    if Health.onBandageOff ~= nil then Health.onBandageOff(rec, i, ba) end
                end
            end
            mended(p) -- (v0.2.101)
            if h >= 100 then p.h = nil elseif h <= 0 then p.h = 0 else p.h = h end
            tidy(rec, i)
            if rec.hp == nil then return end
        end
    end
end

-- (v0.2.9) Bandages (see the header).
-- Has this part a wound a bandage goes over? Returns the worst kind, or nil.
function Health.open(p)
    for k = 1, #Health.BANDAGE_FOR do
        local kind = Health.BANDAGE_FOR[k]
        if p[kind] ~= nil and not (kind == "st" and p.st.t >= Health.STITCH_DONE) then return kind, k end
    end
    return nil
end
Health.onBandageOff = nil -- fn(rec, i, ba): a bandage came off by itself (set by HN_Treat)

-- The part that most needs a bandage now: an open wound with none on it, or with a
-- dirty one; the worst wound first, then the part where bleeding costs most.
-- dirtyToo = false: parts with a dirty bandage are left as they are.
-- Returns the part (1 to 17) and its worst wound, or nil.
function Health.wantsBandage(rec, dirtyToo)
    local hp = rec.hp
    if hp == nil then return nil end
    local best, bestRank, bestKind = nil, nil, nil
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and (p.ba == nil or (dirtyToo ~= false and p.ba.l <= 0)) then
            local kind, k = Health.open(p)
            if kind ~= nil then
                local rank = k * 10 - Health.PARTS[i].bleed
                if p.ba ~= nil then rank = rank + 100 end -- (a dirty one comes after every bare wound)
                if bestRank == nil or rank < bestRank then best, bestRank, bestKind = i, rank, kind end
            end
        end
    end
    return best, bestKind
end

-- Put a bandage on part i. e = what is known of the item (t, d, w, bp, al). Returns the
-- bandage that was on it before, or nil.
function Health.bandage(rec, i, life, e, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    local old = p.ba
    if life < 0 then life = 0 end
    p.ba = { l = HN.round(life * 1000) / 1000, t = e.t, d = e.d, w = e.w, bp = e.bp, al = e.al, at = math.floor(now) }
    if rec.hpAt == nil then rec.hpAt = now end
    return old
end

-- Take the bandage off part i. Returns it, or nil.
function Health.unbandage(rec, i)
    local p = rec.hp and rec.hp[i]
    if p == nil or p.ba == nil then return nil end
    local old = p.ba
    p.ba = nil
    tidy(rec, i)
    return old
end

-- (v0.2.101) What a treatment does to part i (see the header). pain: what it hurts for a
-- moment. Each moves their health on to now first.
local function treated(rec, i, pain, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    if pain > 0 then p.ap = (p.ap or 0) + pain end
    if rec.hpAt == nil then rec.hpAt = now end
    return p, math.floor(now)
end
-- The bullet is out. doc: their First Aid.
function Health.takeBullet(rec, i, doc, pain, now, r)
    local p, at = treated(rec, i, pain, now)
    if p.bt == nil then return false end
    local cause = p.bt.c
    p.bt = nil
    local h = Health.AFTER_BULLET
    local range = h[1]
    if Traits.has(rec, "base:fasthealer") then range = h[2] elseif Traits.has(rec, "base:slowhealer") then range = h[3] end
    local t = (rollFloat(range[1], range[2], r) - math.floor(doc / 2)) * Health.severity()
    p.dw = { at = at, t = HN.round(t * 10) / 10, c = cause }
    p.bl = { at = at, t = HN.round(Health.bleedTime(rec, i, r) * 10) / 10, c = cause }
    return true
end
function Health.takeGlass(rec, i, pain, now)
    local p = treated(rec, i, pain, now)
    if p.gl == nil then return false end
    p.gl = nil
    tidy(rec, i)
    return true
end
function Health.disinfect(rec, i, power, pain, now)
    local p = treated(rec, i, pain, now)
    p.al = (p.al or 0) + power
end
-- time: the stitches' first time (HN_Treat). bad: the needle was not clean.
function Health.stitch(rec, i, time, bad, pain, now)
    local p, at = treated(rec, i, pain, now)
    if p.dw == nil then return false end
    p.st = { at = at, t = time, c = p.dw.c }
    p.dw, p.bl = nil, nil
    if bad and Health.BAD_ON and p.wi == nil and rec.inf == nil then p.wi = 0 end
    return true
end
function Health.unstitch(rec, i, pain, now, r)
    local p, at = treated(rec, i, pain, now)
    local s = p.st
    if s == nil then return false end
    p.st = nil
    if s.t < Health.STITCH_DONE then
        p.dw = { at = at, t = rollFloat(math.min(10, s.t), math.max(10, s.t), r), c = s.c } -- (too soon: it opens)
        p.bl = { at = at, t = rollFloat(math.min(10, s.t), math.max(10, s.t), r), c = s.c }
    else
        p.sc = { at = at, t = rollFloat(math.min(2, s.t - Health.STITCH_DONE), math.max(2, s.t - Health.STITCH_DONE), r), c = s.c }
    end
    return true
end
function Health.splint(rec, i, factor, e, now)
    local p = treated(rec, i, 0, now)
    if p.fr == nil then return false end
    p.sp = { f = factor, t = e.t, d = e.d, w = e.w }
    return true
end

-- (v0.1.132) What killed them, in words that follow "dies".
function Health.causeOfDeath(rec, now)
    if rec.inf ~= nil and Health.sick(rec) >= 1 then return "of the zombie infection" end
    local hp = rec.hp or EMPTY
    -- (v0.2.91) an open wound still bleeding; else what they went without; else as before
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bl ~= nil and p.ba == nil then return "of blood loss" end
    end
    now = now or Health.now()
    if rec.il ~= nil and Health.illHook ~= nil and Health.illHook(rec, now) > 0 then return "of food poisoning" end -- (v0.2.102)
    if Needs.over(rec, "thirst", now) > 0 then return "of thirst" end
    if Needs.over(rec, "hunger", now) > 0 then return "of hunger" end
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bl ~= nil then return "of blood loss" end
    end
    return "of their wounds"
end
Health.onZero = nil -- fn(rec, cause): set by HN_Runtime (the body falls, the record goes)

-- (v0.2.91) The console says it before it happens: once each time their health goes under
-- one of Health.WARN while hunger or thirst is taking it.
local warned = {} -- record id -> the lowest line said (this session)
local function warn(rec, what)
    local v = Health.overall(rec)
    for i = #Health.WARN, 1, -1 do
        local line = Health.WARN[i]
        if v < line then
            if warned[rec.id] == nil or line < warned[rec.id] then
                warned[rec.id] = line
                HN.log(Store.fullName(rec) .. " is dying of " .. what .. ": health " .. HN.round(v) .. " of 100")
            end
            return
        end
    end
end

-- (v0.1.131) Move their health on to game minute now (see the header).
function Health.advance(rec, now)
    now = now or Health.now()
    local dry, starved = Needs.over(rec, "thirst", now), Needs.over(rec, "hunger", now) -- (v0.2.91)
    local short = dry > 0 or starved > 0
    local ill = rec.il ~= nil and Health.illHook ~= nil -- (v0.2.102)
    if not short and not ill then warned[rec.id or ""] = nil end
    if rec.hp == nil and not short and not ill then
        rec.hpAt = nil
        if rec.inf ~= nil then Health.checkDeath(rec) end -- (v0.2.8: infected, no wound left)
        return
    end
    local last = rec.hpAt
    rec.hpAt = now
    -- (v0.2.91) unhurt until now: it starts from when the last level did, a minute ago at most
    if last == nil and rec.hp == nil then last = now - math.min(Health.STEP_MIN, math.max(dry, starved, ill and Health.STEP_MIN or 0)) end
    if last == nil or now <= last then return end
    local minutes = now - last
    local steps = math.ceil(minutes / Health.STEP_MIN)
    if steps > Health.MAX_STEPS then steps = Health.MAX_STEPS end
    local units = Health.units()
    local each = minutes / steps
    local u = each * units
    if short then rec.hp = rec.hp or {} end
    local sickly = false
    for k = 1, steps do
        if rec.hp == nil and not short and not ill then break end
        local drain = 0
        local loss, lv = 0, 0
        if ill or (rec.inf ~= nil and Health.illHook ~= nil) then loss, lv = Health.illHook(rec, last + (k - 0.5) * each) end -- (v0.2.102: as they were half way through it)
        sickly = loss > 0
        if sickly then rec.hp = rec.hp or {} end
        if short then
            -- how much of this step they were at the last level: it runs up to now
            local left = (steps - k) * each -- (minutes from this step's end to now)
            rec.hp = rec.hp or {}
            drain = (math.max(0, math.min(each, dry - left)) * Health.PARCH + math.max(0, math.min(each, starved - left)) * Health.STARVE) * units
        end
        if rec.hp ~= nil then step(rec, u, drain, loss * u, lv) end
    end
    if rec.hp == nil then
        if not ill then rec.hpAt = nil end
        if rec.inf ~= nil then Health.checkDeath(rec) end
        return
    end
    if not Health.checkDeath(rec, now) and (short or sickly) and not Health.quiet then
        warn(rec, dry > 0 and "thirst" or starved > 0 and "hunger" or "food poisoning")
    end
end
Health.quiet = nil -- a test works on scratch people: no console lines

-- (v0.1.132) at 0 they die, as a player does
function Health.checkDeath(rec, now)
    if not rec.dead and (rec.hp ~= nil or rec.inf ~= nil) and Health.overall(rec) <= 0 then
        rec.dead = true
        if Health.onZero ~= nil then HN.tryOnce("health.onZero", Health.onZero, rec, Health.causeOfDeath(rec, now)) end
        return true
    end
    return false
end

-- (v0.1.133) Weapon hits (see the header). The part first (the caller then reads the
-- clothing on it), then the wound.
function Health.hitPart(r) return 1 + (r or roll)(Health.N) end
Health.WOUND_WORDS = { sc = "a scratch", cu = "a cut", dw = "a deep wound", bt = "a bullet", br = "a bruise" }

-- (v0.2.49, Joe: "a regular baseball bat shouldnt cut you. but a spiked one, or a crowbar,
-- etc can because of how it can hit you. look at the different items and assign a rule
-- for each") What a blunt weapon does to skin. The game gives every blunt weapon the
-- same roll (a cut 1 in 4, else a scratch). Ours, by what the thing is made of:
--   smooth  wood, pipe, a pan, a sledgehammer's head: a bruise. The part is hurt, the
--           skin holds.
--   slight  mostly smooth with one sharp side (a claw hammer, a pipe wrench's jaw):
--           the skin breaks 1 time in 5.
--   edged   a corner, a claw, a blade's edge, a splintered end, rough stone: about 1
--           in 3.
--   spiked  nails, spikes, wire, tines, hooks: 4 in 5.
-- When the skin breaks, the game's own roll stands (a cut 1 in 4, else a scratch).
-- The chances are a number per kind and not yes or no (Joe's notes, 2026-12-22: "don't
-- make it binary": bat 0, pipe wrench 0.2, crowbar 0.35, nailed bat 0.8).
-- Every blunt weapon in the game (190 of them, 42.23) was looked at. Most are told by a
-- word in their name, which also sorts another mod's "Something_Nails"; the rest are
-- named one by one. Anything unknown is smooth.
-- Call rate: once per blow that lands, a table look-up and a few plain string finds.
Health.SKIN_CHANCE = { smooth = 0, slight = 0.2, edged = 0.35, spiked = 0.8 }
Health.SKIN = {
    -- named one by one (the words below would get these wrong, or say nothing)
    RailroadSpikePuller = "edged", RailroadSpikePullerOld = "edged", -- a claw, not a spike
    TireIron = "edged", BoltCutters = "edged", SheetMetalSnips = "edged", File = "edged",
    FireplacePoker = "edged", MetalworkingPunch = "edged", LeafRake = "edged",
    HammerStone = "edged", BrassNameplate = "edged",
    Hammer = "slight", HammerForged = "slight", PipeWrench = "slight",
    Rake = "spiked",
}
Health.SKIN_WORDS = {
    { "nails", "spiked" }, { "spike", "spiked" }, { "barbedwire", "spiked" }, { "rakehead", "spiked" },
    { "gardenforkhead", "spiked" }, { "bolts", "spiked" }, { "morningstar", "spiked" }, { "_saw", "spiked" },
    { "hook", "spiked" },
    { "_broken", "edged" }, { "_can", "edged" }, { "scrapsheet", "edged" }, { "chisel", "edged" },
    { "crowbar", "edged" }, { "shovel", "edged" }, { "spade", "edged" }, { "gardenhoe", "edged" },
    { "mace", "edged" }, { "jawbone", "edged" }, { "_brake", "edged" }, { "_chain", "edged" },
}
-- "smooth", "slight", "edged" or "spiked", from the item's type name (no "Base.")
function Health.bluntKind(typeName)
    if typeName == nil then return "smooth" end
    local k = Health.SKIN[typeName]
    if k ~= nil then return k end
    local low = string.lower(typeName)
    for i = 1, #Health.SKIN_WORDS do
        local w = Health.SKIN_WORDS[i]
        if string.find(low, w[1], 1, true) ~= nil then return w[2] end
    end
    return "smooth"
end
-- The chance this blunt weapon breaks the skin, 0 to 1. The hook for anything later.
function Health.skinChance(typeName) return Health.SKIN_CHANCE[Health.bluntKind(typeName)] or 0 end
-- Does this blow break the skin? Rolls only when it could go either way.
function Health.breaksSkin(typeName, r)
    local c = Health.skinChance(typeName)
    if c <= 0 then return false end
    if c >= 1 then return true end
    return (r or roll)(100) < c * 100
end

-- kind = "blade", "blunt", "bruise" (a blunt blow that leaves the skin whole) or "bullet";
-- defense = the clothing on that part, 0 to 100.
-- Returns the wound given ("br" for a bruise), or nil when the clothes stopped it.
function Health.weaponWound(rec, i, kind, minD, maxD, defense, now, r, cause)
    r = r or roll
    if r(100) < (defense or 0) then return nil end
    local w = "sc"
    if kind == "blade" then
        if r(6) == 0 then w = "dw" elseif r(3) == 0 then w = "cu" end
    elseif kind == "blunt" then
        if r(4) == 0 then w = "cu" end
    elseif kind == "bruise" then
        w = "br"
    else
        w = "bt"
    end
    now = now or Health.now()
    if w ~= "br" then Health.wound(rec, i, w, now, r, cause) end
    local dmg = rollFloat(minD or 0, maxD or 0, r) * 15
    if i == 9 or i == 10 then dmg = dmg * 4 elseif i == 7 then dmg = dmg * 2 end
    Health.setPartHealth(rec, i, Health.partHealth(rec, i) - dmg)
    if rec.hp ~= nil and rec.hpAt == nil then rec.hpAt = now end
    Health.checkDeath(rec)
    return w, dmg
end

-- (v0.1.132) The limp (see the header). Wound weights for scratch, cut, burn, deep wound.
Health.LIMP = { [11] = { 45, 55, 15, 20 }, [12] = { 45, 55, 15, 20 }, [13] = { 45, 55, 15, 20 },
    [14] = { 45, 55, 15, 20 }, [15] = { 45, 55, 15, 20 }, [16] = { 35, 45, 10, 15 }, [17] = { 35, 45, 10, 15 } }
local function t(w) return w ~= nil and w.t or 0 end
function Health.partLimp(rec, i)
    local p = Health.part(rec, i)
    local m = Health.LIMP[i]
    local v = 0
    if (i == 16 or i == 17) and (t(p.bu) > 5 or p.bi ~= nil or p.dw ~= nil or p.fr ~= nil or p.gl ~= nil) then
        v = 1
        if p.ba ~= nil then v = v * 0.7 end -- (v0.2.74: a bandaged foot, the game's number)
    end
    if p.bt ~= nil then return 1 end
    if t(p.sc) > 2 or t(p.cu) > 5 or t(p.bu) > 0 or t(p.dw) > 0 or t(p.fr) > 0 or t(p.bi) > 0 then
        v = v + t(p.sc) / m[1] + t(p.cu) / m[2] + t(p.bu) / m[3] + t(p.dw) / m[4]
        v = v + t(p.bi) / 20
        -- (v0.2.74) under a bandage a part slows them half as much (the game's own rule,
        -- IsoGameCharacter.calculateInjurySpeed: left out when the limp was built)
        if p.ba ~= nil then v = v / 2 end
    end
    return v
end
function Health.walkInjury(rec)
    if rec.hp == nil then return 0 end
    local a, b = 0, 0
    local first = true
    for i = 11, 17 do
        if first then a = a + Health.partLimp(rec, i) else b = b + Health.partLimp(rec, i) end
        first = not first
    end
    if a > b then return -(a + b) end
    return a + b
end

-- (v0.2.73, combat-plan.md stage 11) Pain, and what hurt arms and legs do to a blow.
-- The game's rules for a player, read from the 42.23 jar:
--  * A part's pain (BodyPart.getPain): 1.7 for each unit of scratch time left, 2.5 of
--    cut time, 3.7 of deep-wound time; a bite 50 (30 under a bandage); a lodged bullet
--    50; glass 10; burn and fracture time as they stand; all of it / 1.5 under a
--    bandage. (Stitches and wound infection add to it in the game: not built here.)
--  * A blow's damage (CombatManager.getDamage): the pain of both hands, forearms and
--    upper arms is summed; over 10, the damage is divided by a tenth of it, by 30 at
--    most. A stomp uses both thighs, shins and feet the same way. A shot loses a tenth
--    of the arm pain from its chance to hit.
--  * Swing speed (IsoGameCharacter.getArmsInjurySpeedModifier): 1 less what the right
--    hand, forearm and upper arm take off. Each takes off: 1 with a bullet in it; else
--    its scratch, cut, burn and deep-wound times over that part's own numbers (85, 95,
--    45, 60 for a hand or forearm; 65, 75, 35, 40 for an upper arm) plus a twentieth of
--    its bite time, halved under a bandage; plus a tenth of its pain when that is over
--    20. The game then keeps the whole swing speed at 0.8 or more: here the arm share
--    is kept at Health.ARM_FLOOR, and it lengthens the pause between their blows (our
--    swing moves play at a fixed speed).
-- Call rate: asked once per blow, shot or stomp. Unhurt (no rec.hp): one compare.
Health.PAIN_SC, Health.PAIN_CU, Health.PAIN_DW = 1.7, 2.5, 3.7
Health.PAIN_BITE, Health.PAIN_BITE_BA, Health.PAIN_BULLET, Health.PAIN_GLASS = 50, 30, 50, 10
Health.PAIN_BA = 1.5
Health.PAIN_OVER, Health.PAIN_MOST = 10, 30
Health.ARM_SLOW = { [2] = { 85, 95, 45, 60 }, [4] = { 85, 95, 45, 60 }, [6] = { 65, 75, 35, 40 } }
Health.ARM_FLOOR = 0.8
function Health.partPain(rec, i)
    local p = rec.hp ~= nil and rec.hp[i] or nil
    if p == nil then return 0 end
    local v = t(p.sc) * Health.PAIN_SC + t(p.cu) * Health.PAIN_CU + t(p.dw) * Health.PAIN_DW
    if t(p.bi) > 0 then v = v + (p.ba ~= nil and Health.PAIN_BITE_BA or Health.PAIN_BITE) end
    if p.st ~= nil and p.st.t < Health.STITCH_PAIN then v = v + (Health.STITCH_PAIN - p.st.t) / (p.ba ~= nil and 2 or 1) end -- (v0.2.101)
    v = v + (p.sp ~= nil and t(p.fr) / 2 or t(p.fr)) + t(p.bu)
    if p.bt ~= nil then v = v + Health.PAIN_BULLET end
    if p.gl ~= nil then v = v + Health.PAIN_GLASS end
    if p.ba ~= nil then v = v / Health.PAIN_BA end
    return v + (p.wi or 0) + (p.ap or 0) -- (v0.2.101)
end
-- The pain of both arms (parts 1 to 6), and of both legs (parts 12 to 17).
function Health.armPain(rec)
    if rec.hp == nil then return 0 end
    local v = 0
    for i = 1, 6 do v = v + Health.partPain(rec, i) end
    return v
end
function Health.legPain(rec)
    if rec.hp == nil then return 0 end
    local v = 0
    for i = 12, 17 do v = v + Health.partPain(rec, i) end
    return v
end
-- The share of a blow's damage that is left at this much pain. The hook for traits.
function Health.painFactor(pain)
    if pain <= Health.PAIN_OVER then return 1 end
    local f = pain / 10
    if f > Health.PAIN_MOST then f = Health.PAIN_MOST end
    return 1 / f
end
-- What one part of the right arm takes off their swing speed (2, 4 or 6).
function Health.partSlow(rec, i)
    local p = rec.hp ~= nil and rec.hp[i] or nil
    local m = Health.ARM_SLOW[i]
    if p == nil or m == nil then return 0 end
    if p.bt ~= nil then return 1 end
    local v = 0
    if t(p.sc) > 2 or t(p.cu) > 5 or t(p.bu) > 0 or t(p.dw) > 0 or t(p.fr) > 0 or t(p.bi) > 0 then
        v = t(p.sc) / m[1] + t(p.cu) / m[2] + t(p.bu) / m[3] + t(p.dw) / m[4] + t(p.bi) / 20
        if p.ba ~= nil then v = v / 2 end
    end
    local pain = Health.partPain(rec, i)
    if pain > 20 then v = v + pain / 10 end
    return v
end
-- Their swing speed for hurt arms: 1 unhurt, down to Health.ARM_FLOOR. The hook for traits.
function Health.armSpeed(rec)
    if rec.hp == nil then return 1 end
    local v = 1
    for i = 2, 6, 2 do
        local s = Health.partSlow(rec, i)
        if s > 0 then v = v - s end
    end
    if v < Health.ARM_FLOOR then v = Health.ARM_FLOOR end
    return v
end

-- (v0.1.132) Walk and run pace, 0 to 1 (1 = an unhurt survivor's), see the header.
Health.TORSO = { 7, 8, 9, 10 }
Health.BASE = 0.8
local function injured(p)
    return p ~= nil and (p.sc ~= nil or p.cu ~= nil or p.dw ~= nil or p.bi ~= nil or p.bu ~= nil or p.fr ~= nil or p.bl ~= nil or p.gl ~= nil or p.bt ~= nil)
end
-- lift (v0.2.91): what a fright adds for some people (Panic.rush). It makes up for hurts;
-- it takes nobody past a full walk, which is as fast as our walk goes.
function Health.walkPace(rec, lift)
    local hp = rec.hp
    if hp == nil then return 1 end
    local v = Health.BASE + (lift or 0)
    for k = 1, #Health.TORSO do
        if injured(hp[Health.TORSO[k]]) then v = v - 0.1 end
    end
    v = v / Health.BASE
    if v < 0 then v = 0 end
    if v > 1 then v = 1 end
    return v
end
function Health.runPace(rec)
    local v = 1 - math.abs(Health.walkInjury(rec)) / 1.5
    if v < 0 then v = 0 end
    return v
end

-- (v0.1.131) Once a game minute, for everyone with something wrong: riding on the
-- needs' own once-a-game-minute walk over the survivors (Needs.minuteHook), so no
-- extra clock read and no extra walk.
Needs.minuteHook = function(rec, now)
    Health.advance(rec, now)
    if (rec.il ~= nil or rec.inf ~= nil) and Health.illTick ~= nil and Store.get(rec.id) ~= nil then HN.tryOnce("health.illTick", Health.illTick, rec, now) end -- (v0.2.102)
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

-- (v0.1.131) Game hours until a wound heals, at today's rate (no bandage).
local function hoursLeft(w, kind)
    local rate = Health.MEND[kind]
    if rate == nil then return nil end
    local left = w.t / (rate * Health.units() * 60)
    if left < 0 then left = 0 end
    return left
end

-- One part in words: "left forearm 81: scratch from a fall (heals in about 139 h)".
function Health.partText(rec, i, now)
    now = now or Health.now()
    local p = Health.part(rec, i)
    local bits = {}
    for k = 1, #Health.WOUNDS do
        local w = p[Health.WOUNDS[k][1]]
        if w ~= nil then
            local b = Health.WOUNDS[k][2]
            if type(w) == "table" and w.c ~= nil then b = b .. " from " .. w.c end
            local kind = Health.WOUNDS[k][1]
            local left = type(w) == "table" and w.t ~= nil and hoursLeft(w, kind) or nil
            if left ~= nil then
                local verb = "heals"
                if kind == "bl" then verb = "stops" end
                b = b .. " (" .. verb .. " in about " .. HN.round(left) .. " h)"
            end
            bits[#bits + 1] = b
        end
    end
    if p.wi ~= nil then bits[#bits + 1] = "gone bad (" .. HN.round(p.wi * 10) / 10 .. " of 10)" end -- (v0.2.101)
    if p.al ~= nil then bits[#bits + 1] = "disinfected" end
    if p.sp ~= nil then bits[#bits + 1] = "in a splint" end
    if p.ba ~= nil then -- (v0.2.9)
        bits[#bits + 1] = (p.ba.l <= 0 and "a dirty " or "bandaged with ") .. tostring(p.ba.d)
    end
    local text = Health.PARTS[i].name .. " " .. HN.round(Health.partHealth(rec, i))
    if #bits > 0 then text = text .. ": " .. table.concat(bits, ", ") end
    return text
end

-- One line: "Health 100" or "Health 98; left forearm 90: scratch (heals in about 139 h)".
-- (v0.1.131) Moves their health on to now first.
function Health.describe(rec, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local text = "Health " .. HN.round(Health.overall(rec, now))
    if rec.inf ~= nil then -- (v0.2.8)
        text = text .. ", infected (" .. HN.round(Health.sick(rec, now) * 100) .. " in 100 of the way)"
    end
    local how = HN.Ill ~= nil and HN.Ill.describe(rec, now) or nil -- (v0.2.102)
    if how ~= nil then text = text .. ", " .. how end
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
    Health.advance(rec, now)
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
