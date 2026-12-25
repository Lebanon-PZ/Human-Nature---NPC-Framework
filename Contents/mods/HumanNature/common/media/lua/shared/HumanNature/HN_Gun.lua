-- HN_Gun.lua (v0.2.70, combat-plan.md piece 15, stage 10: guns).
--
-- The game's shooting code cannot be called from Lua (combat-facts.md G0), so a
-- survivor's shot is worked out here, by the game's own sums on the survivor's own
-- numbers, and then handed to the game's own hit, which a body is proven to make.
--
-- What is here:
--  * The hit roll (Gun.chance): the game's formula for a player's shot. The gun's hit
--    chance (95 at most), plus its per-level modifier x their Aiming, plus the better of
--    the "sightless" and "sighted" terms for distance and for how long they have aimed,
--    less the penalties: moving, panic, tiredness, being out of breath, the dark at the
--    target, hurt arms; a player target who is moving; inside 3.5 tiles the point-blank
--    rule. Between 5 and 100. One roll a shot: ZombRand(100) <= chance, as the game.
--    Not in it: wind, rain and fog (the weather terms), stress, drink, headgear.
--  * The critical roll (Gun.critChance), the same way: between 10 and 90.
--  * Aiming time (Gun.delay): it starts at the gun's aiming time when the gun comes up,
--    falls about 37 a second (x 1 + 0.05 a level of Aiming), and each shot puts back a
--    quarter of the recoil plus a twentieth of the aiming time. The game counts it down
--    per update; "37 a second" is that at normal speed, measured on our clock.
--  * The line of fire (Gun.line): the game's own line test between the two squares;
--    "Blocked" and "ClearThroughClosedDoor" stop it. A closed window on the way is broken.
--    Friends: another survivor or a player within Gun.FRIEND_R of the line, between the
--    two, and they hold fire.
--  * The shot (Gun.fire, Gun.onShot): the firing move on the swing engine (HN_Fight);
--    when it goes: the gun's own bang from them, a flash of light, the noise zombies
--    hear (the gun's radius and volume, halved indoors, through HN_Sound so our own
--    listeners know whose it was), the round spent, the roll, and on a hit the game's
--    own Hit on the target with the critical flag set for the call.
--    Damage: a roll between the gun's least and most. The game then takes x0.3 for a
--    wielder with no skill levels (a body has none) where a player gets
--    x(0.3 + 0.1 a level): that is put right here, as it is for melee.
--  * Rounds, the chamber, racking, jams, wear (Gun.spend, Gun.rack, Gun.jamChance,
--    Gun.unjamChance): the game's rules from vanilla Lua and HandWeapon, written out,
--    because the game's own calls for them want a player.
--  * Traits (v0.2.90), by the game's own figures: Eagle Eyed sees x1.2 as far over the
--    sights (HandWeapon.getMaxSightRange); Dextrous settles on a target in x0.8 of the
--    time and All Thumbs in x1.2 (resetAimingDelay), and clears a jam 2 in 100 more or
--    less often (checkUnJam); Marksman +20 to hit, +10 critical, and settles faster
--    (calculateHitChanceData, calculateCritChance, updateAimingDelay). Short Sighted
--    waits for gear: a player who picks it starts with glasses on, which cancel it.
--    Each is a short trait loop, once a shot or once a weighing.
--  * Learning (v0.2.90): a shot that hits teaches Aiming, loading teaches Reloading
--    (HN_Learn has the figures), told as each happens.
--  * Reloading (Gun.reloadStep): from their pockets, with the game's timings divided by
--    the game's reload speed (0.8 + 0.1 a level of Reloading - 0.05 a level of panic).
--    Magazine guns: eject, fill an empty magazine round by round if no loaded one is
--    carried, insert. Others: round by round. Then rack if the chamber is empty.
--  * When to use it (v0.2.71, stage U4: Gun.weigh, Gun.think; the choice rebuilt in
--    v0.2.79, Joe's call 2026-12-24: "build it" to "decide when they first see the group
--    coming; weigh shooting from range, fighting quiet and leaving together; price the
--    noise by the zombies they know of nearby; make each round dearer as the stock runs
--    low"). Joe's assumed answer 4 still holds: a shot is heard by zombies exactly as
--    far as yours is, and survivors know it.
--    Three things they can do, each with a cost in the unit HN_Pressure uses (zombies):
--      the quiet weapon: what is on them (every one after them that they know of, out
--              to as far as the gun reaches or Gun.LOOK_R, whichever is nearer; being
--              hurt, hemmed in, in the dark: HN_Pressure's own sum) less what the weapon
--              in the other hand carries (a fifth of it when out of breath). Under 0 is
--              0: it will do, and costs nothing. A bolder person than most shrugs off a
--              little more by hand, a timid one a little less (Gun.NERVE of how far
--              their nerve is from an ordinary person's).
--      the gun: what is on them that the gun cannot carry, plus its noise, plus the
--              rounds. It carries: rounds ready (those in their pockets count half) x
--              the chance to hit at the nearest one's distance / the hits they reckon
--              one takes. So a poor shot waits until they are nearer, and a good one
--              starts far off.
--              Noise: what they cannot know (Gun.NOISE for each 100 tiles it is heard;
--              half indoors, as it is heard half as far), plus Gun.HEARD for every
--              zombie they know of that is not after them yet and would hear it, and
--              for each of a crowd they can hear. Half of all that when it is already
--              loud (the harm is done).
--              Rounds: Gun.ROUND x ln((stock + 1) / (stock left after this + 1)), on
--              the rounds they reckon this lot will take. A dozen out of sixty is next
--              to nothing; the last three cost more than a zombie.
--      leaving: what they need this fight for (HN_Pressure's "need": their nerve and
--              every reason of the moment: no way out, hurt legs, food beyond them).
--    The gun comes up when it is the cheapest of the three, by their own line
--    (HN_Grey), and goes away when it no longer is, when nothing has been after them
--    for Gun.CALM_MS, or when it is out of rounds. Nothing is capped: every number
--    above is a price, and each is one line to change (the hooks for traits).
--    With the gun up, HN_Pressure counts what the gun carries (noise, rounds and all)
--    in "is this fight worth it", so someone who would have left may stand and shoot.
--    Shooting: standing still, at the nearest one after them that they know of, in
--    range and in sight; someone walking somewhere stops to shoot (not someone
--    getting away); they wait for their aim while the shot would be much better for
--    it (Gun.PATIENCE) unless it is close (Gun.HURRY_R).
--  * A person who has turned on you (v0.2.72, stage U5: Gun.atPerson, from HN_Defend's
--    fight). With a gun and rounds for it they draw it on you and shoot from where they
--    stand, by the same roll, when they see you, you are in range and the line is clear
--    (a wall, a shut door, or a friend within Gun.FRIEND_R of it: they hold fire and
--    move for a clear line instead). Right on top of them: a shove, as before. Out of
--    rounds with nothing to load: the gun goes away and the fight goes on by hand.
--    Your wound is the game's own for a bullet (a random part; clothes may stop it; a
--    lodged bullet): read off you before and after, so the console can name it.
--    In the choice to fight or get away, a gun with rounds counts as a strong weapon,
--    theirs or yours (Defend.GUN_WD).
--
-- Where a gun's state lives: on the real item while it is in their hand (Fight.held),
-- and on its pocket entry (HN_Carry: e.g = a gun, e.am rounds in it, e.ch a round
-- chambered, e.jm jammed, e.cl a magazine in it), which Gun.sync writes after every
-- change, so it is saved with them.
--
-- Call rates: Gun.think rides the fight job, four times a second per survivor: for
-- someone with no gun one table read and a compare; with a gun and no zombie about,
-- two more compares. The weighing (Gun.weigh) at most once a second, only for a gun
-- carrier with zombies about: HN_Pressure's look over the shared zombie list (plain
-- math, a few game calls per zombie they know of within 8 tiles), one more pass of
-- our own over the same list for those further off (two game calls for each one they
-- know of within Gun.LOOK_R), HN_Pressure's "need" (which it keeps for 2 s: a look at
-- the ways out), and one sum. With
-- the gun up and ready: one pass over the shared list for a target, four times a second.
-- Gun.chance and the line test once per shot (the window walk only when
-- the line says a window). Gun.reloadStep rides on the fight job, four times a second,
-- and is one nil check for anyone not reloading. Nothing per frame of its own: the
-- firing move is timed by HN_Fight's swing engine like any swing.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Panic = require "HumanNature/HN_Panic"
local Needs = require "HumanNature/HN_Needs"
local Sound = require "HumanNature/HN_Sound"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Grey = require "HumanNature/HN_Grey"
local Pressure = require "HumanNature/HN_Pressure"
local Health = require "HumanNature/HN_Health"
local Defend = require "HumanNature/HN_Defend"
local Traits = require "HumanNature/HN_Traits"
local Learn = require "HumanNature/HN_Learn"

local Gun = {}
HN.Gun = Gun

Gun.PB = 3.5            -- point blank, tiles (the game's)
Gun.AIM_PER_S = 37.5    -- aiming delay coming off, a second, at Aiming 0 and normal speed
Gun.MOVING = 40         -- "been moving for" while they walk (the game's runs 0 to 70)
Gun.FRIEND_R = 0.75     -- a friend this near the line of fire: they hold fire
Gun.FIRE_HIT_MS = 200   -- no "shot gone" from the move by then: it goes on the clock
Gun.FIRE_END_MS = 1500  -- the firing move never lasts longer than this
Gun.UNIT_MS = 1000 / 30 -- one unit of the game's recoil delay, in ms
Gun.TIMES = { insert = 1500, eject = 1200, fill = 500, rack = 1200, rackShotgun = 600,
    round = { shotgun = 833, revolver = 950, boltactionnomag = 590, doublebarrelshotgun = 2500, doublebarrelshotgunsawn = 2500 }, roundElse = 1000 }
Gun.out = {}            -- survivor id -> true: the gun is what they have in hand
Gun.others = nil        -- fn() -> the bodies out (id -> body), set by HN_Runtime, for friends in the line
Gun.last = nil          -- the last shot, for tests

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---------------------------------------------------------------------------
-- The gun itself
---------------------------------------------------------------------------

-- "handgun" or "rifle" (rifles and shotguns share the player's moves)
function Gun.kind(item)
    if tostring(item:getSwingAnim()) == "Handgun" then return "handgun" end
    return "rifle"
end
function Gun.reloadType(item)
    local t = nil
    pcall(function() t = item:getWeaponReloadType() end)
    return tostring(t or "handgun")
end
-- The full type of the round it takes, and of its magazine (nil for none).
function Gun.ammoType(item)
    local k = nil
    pcall(function() k = item:getAmmoType():getItemKey() end)
    return k
end
function Gun.magType(item)
    local m = nil
    pcall(function() m = item:getMagazineType() end)
    if m == nil or m == "" then return nil end
    return tostring(m)
end

-- Can it fire now? The game's rule (ISReloadWeaponAction.canShoot).
function Gun.canFire(item)
    if item:isJammed() then return false, "it is jammed" end
    if item:haveChamber() then
        if not item:isRoundChambered() then return false, "no round is chambered" end
        return true
    end
    if item:getCurrentAmmoCount() <= 0 then return false, "it is empty" end
    return true
end

-- Write the gun's state to its pocket entry (so it is saved, and survives a re-arm).
function Gun.sync(h)
    local e, item = h.e, h.item
    if e == nil or item == nil then return end
    e.am = item:getCurrentAmmoCount()
    e.ch = (item:haveChamber() and item:isRoundChambered()) or nil
    e.jm = item:isJammed() or nil
    e.cl = (Gun.magType(item) ~= nil and item:isContainsClip()) or nil
    local c, cmax = item:getCondition(), item:getConditionMax()
    if cmax ~= nil and cmax > 0 and c < cmax then e.c = c else e.c = nil end
end

-- The gun they carry with the most rounds ready, or nil.
function Gun.carried(rec)
    return Carry.best(rec, function(x)
        if x.g then return 1 + (x.am or 0) + (x.ch and 1 or 0) end
        return nil
    end)
end
-- Loose rounds of this type they carry.
function Gun.rounds(rec, ammoType)
    if ammoType == nil then return 0 end
    return Carry.count(rec, ammoType)
end

-- How long the gun takes to settle, for these hands (a = the gun's own aiming time).
function Gun.aimTime(rec, a)
    if Traits.has(rec, "base:dextrous") then return a * 0.8 end
    if Traits.has(rec, "base:allthumbs") then return a * 1.2 end
    return a
end
-- What their eyes and training add to a shot, written into inp (see Gun.terms).
function Gun.eyes(rec, inp)
    if Traits.has(rec, "base:eagleeyed") then inp.sightMul = 1.2 end
    if Traits.has(rec, "base:marksman") then inp.marksman = true end
    return inp
end
-- How their hands do with a jam: points off or on the trouble (see Gun.unjamChance).
function Gun.hands(rec)
    if Traits.has(rec, "base:dextrous") then return -2 end
    if Traits.has(rec, "base:allthumbs") then return 2 end
    return 0
end

-- The gun comes up, or goes away. The weapon in hand is HN_Fight's to set
-- (Fight.pickHook, below): this says which they want and starts the aiming time.
function Gun.draw(body, rec, st)
    if Gun.carried(rec) == nil then return nil end
    Gun.out[rec.id] = true
    Fight.forgetHeld(rec.id)
    local h = Fight.arm(body, rec)
    if h == nil or not h.gun then
        Gun.out[rec.id] = nil
        return nil
    end
    st.aimAt, st.aimFrom = HN.now(), Gun.aimTime(rec, h.item:getAimingTime())
    -- (v0.2.82) out, and held low: it comes up when there is someone to aim at (Gun.stance)
    HN.tryOnce("gun.holdPose", Body.setHold, body, h.kind)
    HN.tryOnce("gun.aimPose", Body.setAim, body, nil)
    return h
end
-- The stance (v0.2.82; Joe, 2026-12-24: "and stance animations for guns"). Until now a
-- gun that was out was always pointed, target or no target. A player holds a gun low
-- and brings it up to aim, and the game has a stance for each, for a handgun and for a
-- long gun. So: out and nobody to aim at, held low (HNHold); someone to aim at (one
-- after them in range and in sight, or you, for one who has turned on you and sees
-- you), up (HNAim); a shot brings it up too.
-- Call rate: one engine call a look (four a second) for someone whose gun is out.
function Gun.stance(body, h, up)
    if body:getCurrentSquare() == nil then return end
    Body.setAim(body, up and h.kind or nil)
end
function Gun.holster(body, rec, st)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    Gun.out[rec.id] = nil
    st.aimAt, st.aimFrom, st.gun = nil, nil, nil
    HN.tryOnce("gun.aimPose", Body.setAim, body, nil)
    HN.tryOnce("gun.holdPose", Body.setHold, body, nil)
    if st.gunWalk ~= nil then
        st.gunWalk = nil
        HN.tryOnce("gun.walkPose", Body.setGunWalk, body, nil)
    end
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
    Fight.forgetHeld(rec.id)
    return Fight.arm(body, rec)
end
Fight.pickHook = function(rec, body)
    if Gun.out[rec.id] then return Gun.carried(rec) end
    return nil
end

-- Do they want this thing off the floor? A gun when they carry none; rounds and
-- magazines that fit a gun they carry, up to Gun.KEEP_ROUNDS and Gun.KEEP_MAGS (what
-- they can carry is HN_Carry's weight limit; these two are the hooks for traits).
Gun.KEEP_ROUNDS = 60
Gun.KEEP_MAGS = 3
function Gun.wantsItem(rec, st, item)
    if instanceof(item, "HandWeapon") then
        if not item:isRanged() or item:isBroken() then return false end
        return Gun.carried(rec) == nil
    end
    local t = item:getFullType()
    local fits, isMag = false, false
    Carry.best(rec, function(x)
        if x.g then
            if x.at == t then fits = true end
            if x.mt == t then fits, isMag = true, true end
        end
        return nil
    end)
    if not fits then return false end
    if isMag then return Carry.count(rec, t) < Gun.KEEP_MAGS end
    return Carry.count(rec, t) < Gun.KEEP_ROUNDS
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Gun.wantsItem(rec, st, item) end

---------------------------------------------------------------------------
-- The game's sums (plain math: the tests run these on made-up numbers)
---------------------------------------------------------------------------

local function sightless(d, prone)
    if d > Gun.PB then return -(d - Gun.PB) * (15 + 0.7 * (d - Gun.PB)) end
    if d < Gun.PB then return (Gun.PB - d) / Gun.PB * 40 * (prone and 2 or 1) end
    return 0
end
local function sightlessDelay(D, d)
    if d < Gun.PB then return D * d / Gun.PB end
    if d > Gun.PB then return D * (1 + d - Gun.PB * 0.1) end
    return D
end
local function sighted(d, lo, hi)
    if d < lo then
        if d > Gun.PB then return -(lo - d) * (4 + 0.3 * (lo - d)) end
        return 0
    end
    if d > hi then return -(d - hi) * (4 + 0.3 * (d - hi)) end
    local mid, w = (lo + hi) / 2, 2 * (hi - lo) / 7
    if w <= 0 then return 15 end
    return 15 * math.exp(-((d - mid) * (d - mid)) / (w * w))
end
local function sightedDelay(D, d, lo, hi)
    local v
    if d > hi then
        v = D * (1 + 0.1 * (d - hi))
    else
        local mid, half = (lo + hi) / 2, (hi - lo) / 2
        local off = half > 0 and math.abs(d - mid) / half or 0
        if off > 1 then off = 1 end
        v = D * (1 - 0.25 * (1 - off))
    end
    if d < Gun.PB then v = v * d / Gun.PB end
    return v
end

-- The distance-and-aim bonus, and the sum of the penalties, from plain numbers.
-- inp: dist, delay (aiming delay left), minSight, maxSight (the gun's, before skill),
-- aiming, nimble (levels), prone (target lying), moving (0 to 70), armPain, panic,
-- tired, breath (levels 0 to 4), light (0 to 1 at the target; nil = lit), lowLight (the
-- gun's bonus), targetMove ("sprint" | "run" | "move" | nil; a player target only),
-- sightMul (their eyes over the sights; nil = 1), marksman (true, for Gun.chance and
-- Gun.critChance).
function Gun.terms(inp)
    local d = inp.dist
    local aim = inp.aiming or 0
    local lo = (inp.minSight or 2) * (1 - aim / 30)
    local hi = (inp.maxSight or 6) * (1 + aim / 30) * (inp.sightMul or 1)
    local D = inp.delay or 0
    if D < 0 then D = 0 end
    local bonus = math.max(sightless(d, inp.prone) - sightlessDelay(D, d), sighted(d, lo, hi) - sightedDelay(D, d, lo, hi))
    local pen = (inp.moving or 0) * (1 - (aim + (inp.nimble or 0)) / 40) * (d < 10 and d / 10 or (1 + 0.07 * (d - 10)))
    pen = pen + (inp.armPain or 0) * 0.1
    pen = pen + (inp.panic or 0) * (4 + 0.5 * d) + (inp.tired or 0) * 2.5 + (inp.breath or 0) * 2.5
    if inp.light ~= nil and inp.light < 0.75 then
        local dark = 50 * (1 - inp.light / 0.75) - (inp.lowLight or 0)
        if dark > 0 then pen = pen + dark end
    end
    if inp.targetMove == "sprint" then pen = pen + 25 elseif inp.targetMove == "run" then pen = pen + 15 elseif inp.targetMove == "move" then pen = pen + 5 end
    return bonus, pen
end

-- The chance in 100 that this shot hits. inp as Gun.terms, plus hit (the gun's hit
-- chance) and perkMod (its per-level modifier). The hook for traits.
function Gun.chance(inp)
    local bonus, pen = Gun.terms(inp)
    local c = math.min(inp.hit or 50, 95) + (inp.perkMod or 0) * (inp.aiming or 0) + bonus
    if inp.marksman then c = c + 20 end
    local d = inp.dist
    if d < Gun.PB then
        local f = d / Gun.PB
        if f < 0.05 then f = 0.05 end
        pen = pen * f / 5
        c = c / (f * 1.1)
    end
    return clamp(math.floor(c - pen), 5, 100)
end
-- The chance in 100 of a critical hit: crit (the gun's), critMod (its per-level one).
function Gun.critChance(inp)
    local bonus, pen = Gun.terms(inp)
    if inp.marksman then bonus = bonus + 10 end
    return clamp(math.floor((inp.crit or 0) + (inp.critMod or 0) * (inp.aiming or 0) + bonus - pen), 10, 90)
end

-- The aiming delay left now.
function Gun.delay(rec, st, now)
    if st.aimAt == nil then return 0 end
    local fast = 1 + 0.05 * (Skills.level(rec, "Aiming") or 0)
    if Traits.has(rec, "base:marksman") then fast = fast + 0.1 end
    local left = (st.aimFrom or 0) - (now - st.aimAt) / 1000 * Gun.AIM_PER_S * fast
    if left < 0 then return 0 end
    return left
end

-- A jam on a shot, and clearing one by racking: chances 0 to 1 (the game's).
function Gun.jamChance(base, cond, condMax, clumsy)
    if base == nil or base <= 0 then return 0 end
    if cond <= 0 then return 1 end
    local k = 8 * cond / condMax
    return (base + (clumsy and 0.5 or 0) + (condMax - cond) / k) * 0.01
end
-- hands: Gun.hands (nil = 0).
function Gun.unjamChance(aiming, panic, cond, condMax, hands)
    if cond <= 0 then return 0 end
    local k = 8 * cond / condMax
    local d = math.max(1, 8 - 0.5 * (aiming or 0) + 3 * (panic or 0) + (hands or 0))
    return clamp(1 - (d + (condMax - cond) / k) * 0.01, 0, 1)
end
function Gun.reloadSpeed(rec, st, racking)
    local lv = Skills.level(rec, "Reloading") or 0
    if racking then return 0.8 + 0.04 * lv end
    local s = 0.8 + 0.10 * lv - 0.05 * Panic.level(st)
    if s < 0.3 then s = 0.3 end
    return s
end

---------------------------------------------------------------------------
-- Reading the moment
---------------------------------------------------------------------------

-- Everything the roll reads, for this survivor, this gun and this target.
function Gun.read(body, rec, st, item, target, now)
    local dx, dy = target:getX() - body:getX(), target:getY() - body:getY()
    local inp = {
        dist = math.sqrt(dx * dx + dy * dy),
        delay = Gun.delay(rec, st, now),
        aiming = Skills.level(rec, "Aiming") or 0, nimble = Skills.level(rec, "Nimble") or 0,
        moving = rec.goalX ~= nil and Gun.MOVING or 0,
        armPain = Health.armPain(rec), -- (v0.2.73: a tenth of it comes off the chance)
        panic = Panic.level(st), tired = Needs.level(rec, "fatigue") or 0, breath = st.breathLv or 0,
        hit = 50, perkMod = 0, crit = 0, critMod = 0, minSight = 2, maxSight = 6, lowLight = 0,
    }
    pcall(function() inp.hit = item:getHitChance() end)
    pcall(function() inp.perkMod = item:getAimingPerkHitChanceModifier() end)
    pcall(function() inp.crit = item:getCriticalChance() end)
    pcall(function() inp.critMod = item:getAimingPerkCritModifier() end)
    pcall(function() inp.minSight = item:getMinSightRange() end)
    pcall(function() inp.maxSight = item:getMaxSightRange() end)
    pcall(function() inp.lowLight = item:getLowLightBonus() end)
    Gun.eyes(rec, inp)
    pcall(function() inp.prone = target:isOnFloor() == true end)
    pcall(function() inp.light = target:getCurrentSquare():getLightLevel(0) end)
    if instanceof(target, "IsoPlayer") then
        pcall(function()
            if target:isSprinting() then inp.targetMove = "sprint"
            elseif target:isRunning() then inp.targetMove = "run"
            elseif target:isPlayerMoving() then inp.targetMove = "move" end
        end)
    end
    return inp
end

-- How far it shoots for them (the game adds a little per two levels of Aiming).
function Gun.range(rec, item)
    local r, mod = item:getMaxRange(), 0
    pcall(function() mod = item:getAimingPerkRangeModifier() end)
    return r + mod * (Skills.level(rec, "Aiming") or 0) / 2
end

-- The line of fire from the body to the target. Returns true, or false and why.
-- A closed window on the way is broken when breakGlass is set (the shot really goes).
local function pointSeg2(px, py, ax, ay, bx, by)
    local vx, vy = bx - ax, by - ay
    local len2 = vx * vx + vy * vy
    if len2 < 0.0001 then return HN.dist2(px, py, ax, ay), 0 end
    local t = ((px - ax) * vx + (py - ay) * vy) / len2
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    return HN.dist2(px, py, ax + vx * t, ay + vy * t), t
end
function Gun.line(body, target, breakGlass)
    local x0, y0, z = body:getX(), body:getY(), math.floor(body:getZ())
    local x1, y1 = target:getX(), target:getY()
    if math.floor(target:getZ()) ~= z then return false, "they are on another floor" end
    local res = tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z, math.floor(x1), math.floor(y1), z, false))
    if res == "Blocked" then return false, "a wall is in the way" end
    if res == "ClearThroughClosedDoor" then return false, "a shut door is in the way" end
    -- friends
    local r2 = Gun.FRIEND_R * Gun.FRIEND_R
    local function inWay(o)
        if o == nil or o == body or o == target then return false end
        if math.floor(o:getZ()) ~= z then return false end
        local d2, t = pointSeg2(o:getX(), o:getY(), x0, y0, x1, y1)
        return d2 <= r2 and t > 0.02 and t < 0.98
    end
    if Gun.others ~= nil then
        for _, o in pairs(Gun.others()) do
            if inWay(o) then return false, "a friend is in the line of fire" end
        end
    end
    if not instanceof(target, "IsoPlayer") then
        local p = getSpecificPlayer(0)
        if p ~= nil and inWay(p) then return false, "you are in the line of fire" end
    end
    if breakGlass and res == "ClearThroughWindow" then HN.tryOnce("gun.glass", Gun.breakGlass, x0, y0, x1, y1, z) end
    return true
end
-- Break the closed windows a shot passes (the game does the same). Walks the squares
-- of the line; only called when the game's line test said "through a window".
function Gun.breakGlass(x0, y0, x1, y1, z)
    local cell = getCell()
    local n = math.max(math.abs(math.floor(x1) - math.floor(x0)), math.abs(math.floor(y1) - math.floor(y0)))
    local prev = cell:getGridSquare(math.floor(x0), math.floor(y0), z)
    local broke = 0
    for i = 1, n do
        local t = i / n
        local sq = cell:getGridSquare(math.floor(x0 + (x1 - x0) * t), math.floor(y0 + (y1 - y0) * t), z)
        if sq ~= nil and prev ~= nil and sq ~= prev then
            local w = prev:getWindowTo(sq)
            if w ~= nil and not w:IsOpen() and not w:isSmashed() then
                w:smashWindow()
                broke = broke + 1
            end
        end
        if sq ~= nil then prev = sq end
    end
    return broke
end

---------------------------------------------------------------------------
-- Rounds, the chamber, racking
---------------------------------------------------------------------------

-- After a shot (the game's onShoot). Returns true when the gun must be racked by hand
-- before the next shot (pump, bolt, lever).
function Gun.spend(rec, st, h, roll)
    local item = h.item
    local per = 1
    pcall(function() per = item:getAmmoPerShoot() end)
    local needRack = false
    if item:haveChamber() then
        item:setRoundChambered(false)
        item:setSpentRoundChambered(true)
        if item:isRackAfterShoot() then
            needRack = true
        else
            item:setSpentRoundChambered(false)
            if item:getCurrentAmmoCount() >= per then
                item:setRoundChambered(true)
                item:setCurrentAmmoCount(item:getCurrentAmmoCount() - per)
            end
        end
    else
        item:setCurrentAmmoCount(math.max(0, item:getCurrentAmmoCount() - per))
    end
    -- a jam? (not for guns racked by hand: theirs is checked on the rack)
    if not needRack then
        local base = 0
        pcall(function() base = item:getJamGunChance() end)
        local aim, str = Skills.level(rec, "Aiming") or 0, Skills.level(rec, "Strength") or 0
        local clumsy = Gun.reloadType(item) ~= "revolver" and ((aim < 3 and str < 5) or (aim < 5 and str < 3))
        local c = Gun.jamChance(base * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmJamMultiplier) or 1), item:getCondition(), item:getConditionMax(), clumsy)
        if c > 0 and (roll or ZombRand)(10000) < c * 10000 then
            item:setJammed(true)
            HN.log(Store.fullName(rec) .. "'s " .. tostring(h.name) .. " jams")
        end
    end
    -- wear
    local lower = 200
    pcall(function() lower = item:getConditionLowerChance() end)
    if lower > 0 and (roll or ZombRand)(lower) == 0 and item:getCondition() > 0 then
        item:setCondition(item:getCondition() - 1)
    end
    Gun.sync(h)
    return needRack
end

-- Rack it (the game's rackBullet). Returns "cleared", "still jammed", "chambered" or "empty".
function Gun.rack(rec, st, h, roll)
    local item = h.item
    local out = "empty"
    if item:haveChamber() then
        if item:isJammed() then
            local c = Gun.unjamChance(Skills.level(rec, "Aiming") or 0, Panic.level(st), item:getCondition(), item:getConditionMax(), Gun.hands(rec))
            if (roll or ZombRand)(10000) >= c * 10000 then
                Gun.sync(h)
                return "still jammed"
            end
            item:setJammed(false)
            out = "cleared"
        end
        if item:isRoundChambered() then
            -- a live round comes back out, into the pocket
            local at = Gun.ammoType(item)
            if at ~= nil then
                local r = instanceItem(at)
                if r ~= nil then Carry.put(rec, Carry.read(r)) end
            end
        end
        item:setRoundChambered(false)
        item:setSpentRoundChambered(false)
        local per = 1
        pcall(function() per = item:getAmmoPerShoot() end)
        if item:getCurrentAmmoCount() >= per then
            item:setRoundChambered(true)
            item:setCurrentAmmoCount(item:getCurrentAmmoCount() - per)
            if out ~= "cleared" then out = "chambered" end
        end
    else
        item:setJammed(false)
        out = item:getCurrentAmmoCount() > 0 and "chambered" or "empty"
    end
    Gun.sync(h)
    return out
end

---------------------------------------------------------------------------
-- The shot
---------------------------------------------------------------------------

-- Start a shot at this target (a zombie or a player) with the gun in hand.
-- Returns true, or false and why not.
function Gun.fire(body, rec, st, target)
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or h.item == nil then return false, "they hold no gun" end
    if st.gun ~= nil then return false, "they are busy with the gun" end
    local ok, why = Gun.canFire(h.item)
    if not ok then
        if st.clickAt == nil or HN.now() - st.clickAt > 1500 then
            st.clickAt = HN.now()
            HN.tryOnce("gun.click", function()
                local n = h.item:getClickSound()
                if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
            end)
        end
        return false, why
    end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()))
    if d > Gun.range(rec, h.item) then return false, "out of range" end
    local clear, block = Gun.line(body, target, false)
    if not clear then return false, block end
    body:faceLocationF(target:getX(), target:getY())
    local var = h.kind == "handgun" and "HNFireHandgun" or "HNFireRifle"
    local rest = 400
    pcall(function()
        local aim, str = Skills.level(rec, "Aiming") or 0, Skills.level(rec, "Strength") or 5
        rest = math.max(0, h.item:getRecoilDelay() * (1 - aim / 40) * (1 - (str * 2 - 10) / 40)) * Gun.UNIT_MS
    end)
    HN.tryOnce("gun.stance", Gun.stance, body, h, true) -- (v0.2.82: a shot is fired with the gun up)
    local started, why2 = Fight.startMove(body, rec, st, { target = target, shot = true, w = h, onVar = var, hitVar = Fight.SWING_HIT_VAR,
        hitMs = Gun.FIRE_HIT_MS, endMs = Gun.FIRE_END_MS, restMs = rest })
    if not started then return false, why2 end
    return true
end

-- What a shot zombie does (v0.2.76). The game reads the reaction off the one who
-- fires. The firing move sets it to "Shot", and for a player the game then picks the
-- real one: the head for a critical hit, the belly from the front or from behind,
-- chest, shoulder or leg from a side. That picking is for players only: asked of a
-- body it throws, on every shot at a zombie (seen in game 2026-12-24; our harness
-- zombie took "Shot" quietly, and now throws as the game does). So the pick is made
-- here, by the game's own rule in our own words, and the game is handed the finished
-- answer, which it plays as it plays a bat's "HeadLeft". Front and behind are within
-- Gun.FACING of straight on (about 45 degrees); the left or right of a side shot is
-- read off the zombie's facing and is our best reading of the game's sides.
-- Call rate: once per shot that hits a zombie.
Gun.FACING = 0.7
Gun.SIDE = { "ShotChest", "ShotChestStep", "ShotLeg", "ShotShoulder", "ShotShoulderStep" }
function Gun.reaction(body, target, crit)
    local dx, dy = body:getX() - target:getX(), body:getY() - target:getY()
    local dot = target:getDotWithForwardDirection(body:getX(), body:getY())
    if dot >= Gun.FACING then -- from the front: the head goes back
        if crit then return "ShotHeadBwd" end
        return ZombRand(2) == 0 and "ShotBelly" or "ShotBellyStep"
    elseif dot <= -Gun.FACING then -- from behind: the head goes forward
        if crit then return ZombRand(2) == 0 and "ShotHeadFwd" or "ShotHeadFwd02" end
        return "ShotBellyStepBehind"
    end
    if crit and ZombRand(4) == 0 then return "ShotHeadBwd" end
    local right = target:getForwardDirectionX() * dy - target:getForwardDirectionY() * dx > 0
    return Gun.SIDE[ZombRand(#Gun.SIDE) + 1] .. (right and "R" or "L")
end

-- The moment the shot goes (from HN_Fight's swing engine).
function Gun.onShot(id, s, byClock)
    local body, rec, st, target, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local now = HN.now()
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, weapon = h.name, gun = true, atPlayer = instanceof(target, "IsoPlayer") == true }
    Gun.last = last
    -- the bang, the flash, the noise
    Fight.swingSound(body, item)
    HN.tryOnce("gun.flash", function()
        local light = IsoLightSource.new(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), 0.8, 0.8, 0.6, 18, 6)
        getCell():addLamppost(light)
    end)
    local radius, volume = 100, 30
    pcall(function() radius, volume = item:getSoundRadius(), item:getSoundVolume() end)
    radius = radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local outside = true
    pcall(function() outside = body:getCurrentSquare():isOutside() == true end)
    if not outside then radius = radius * 0.5 end
    last.radius = math.floor(radius)
    HN.tryOnce("gun.noise", Sound.shot, body, rec, st, last.radius, volume)
    -- the roll, on what is true at this moment
    local inp = Gun.read(body, rec, st, item, target, now)
    last.chance, last.dist = Gun.chance(inp), inp.dist
    local gone = target:isDead() or target:getCurrentSquare() == nil
    local clear, block = true, nil
    if not gone then clear, block = Gun.line(body, target, true) end
    last.roll = ZombRand(100)
    if gone then
        last.why = "they are gone"
    elseif not clear then
        last.why = block
    elseif last.roll > last.chance then
        last.why = "a miss"
    elseif Gun.stopHook ~= nil and HN.RT.idOf ~= nil and (last.atPlayer or HN.RT.idOf(target) ~= nil) and HN.tryOnce("gun.stop", Gun.stopHook, body, target) ~= nil then
        last.why = "it hits the car they stand behind" -- (T7, HN_Cover)
    else
        local crit = ZombRand(100) < Gun.critChance(inp)
        local lo, hi = item:getMinDamage(), item:getMaxDamage()
        local dmg = lo + (hi - lo) * Fight.roll()
        -- the game takes x0.3 for a wielder with no skill; a player gets x(0.3 + 0.1 a level)
        local lv = clamp(Skills.level(rec, "Aiming") or 0, 0, 10)
        dmg = dmg * (0.3 + 0.1 * lv) / 0.3
        local del = 1
        pcall(function() if item:isRangeFalloff() then del = 2 end end)
        last.before = nil
        if not last.atPlayer then pcall(function() last.before = target:getHealth() end) end
        body:setCriticalHit(crit)
        if instanceof(target, "IsoPlayer") then
            HN.tryOnce("gun.hitpvp", function() target:setVariable("hitpvp", false) end)
            if body:getVariableString(Fight.REACTION_VAR) == "Bite" then body:setVariable(Fight.REACTION_VAR, "Shot") end
            local was = HN.tryOnce("gun.partsRead", Gun.partsRead, target) -- (v0.2.72: to name the wound)
            local ok, err = pcall(function() target:Hit(item, body, dmg, false, del) end)
            last.how = "the game's own hit"
            if not ok then
                last.err = tostring(err)
                last.how = "the wound roll alone"
                local ok2, err2 = pcall(function() target:getBodyDamage():DamageFromWeapon(item, -1) end)
                if not ok2 then last.how, last.err2 = "nothing", tostring(err2) end
            end
            if Fight.struckYouHook ~= nil then HN.tryOnce("fight.struckYou", Fight.struckYouHook, id, target) end -- (v0.2.114)
            if was ~= nil then last.wound = HN.tryOnce("gun.partsNew", Gun.partsNew, target, was) end
            pcall(function() last.reaction, last.down = tostring(target:getHitReaction()), target:isKnockedDown() == true end)
        else
            -- (v0.2.76) the finished reaction, never the firing move's "Shot": Gun.reaction says why
            last.reaction = Gun.reaction(body, target, crit)
            body:setVariable(Fight.REACTION_VAR, last.reaction)
            target:Hit(item, body, dmg, false, del)
            HN.tryOnce("chase.afterHit", HN.Chase.afterHit, target) -- (v0.2.124)
        end
        body:setCriticalHit(false)
        last.hit, last.crit, last.dmg = true, crit, dmg
        HN.tryOnce("gun.learnShot", Learn.shot, rec) -- (v0.2.90)
        if not last.atPlayer then pcall(function() last.after = target:getHealth() end) end
        pcall(function() last.dead = target:isDead() end)
    end
    if Gun.firedHook ~= nil then HN.tryOnce("gun.fired", Gun.firedHook, body, rec, target, last.hit) end -- (T7, HN_Skirmish: who felt that go by?)
    -- the round, the casing, the aiming time
    HN.tryOnce("gun.casing", function()
        if not item:isRackAfterShoot() then
            local n = item:getShellFallSound()
            if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
        end
    end)
    st.shotAt = now -- (v0.2.71: it is loud now, and they know it)
    st.needRack = Gun.spend(rec, st, h) or nil
    last.left = item:getCurrentAmmoCount() + ((item:haveChamber() and item:isRoundChambered()) and 1 or 0)
    last.jammed = item:isJammed()
    -- (v0.2.87) what the gun just did to their nerve: once per shot, on the shot
    if last.jammed then HN.news(rec, st, "jammed") elseif last.left == 0 then HN.news(rec, st, "dry") end
    local left = Gun.delay(rec, st, now)
    local rec2, at = 12, 25
    pcall(function() rec2, at = item:getRecoilDelay(), item:getAimingTime() end)
    st.aimAt, st.aimFrom = now, clamp(left + rec2 * 0.25 + at * 0.05, 0, at)
    HN.log(name .. " fires " .. tostring(h.name) .. " at " .. (instanceof(target, "IsoPlayer") and "you" or "a zombie") .. " from " ..
        HN.round(inp.dist * 10) / 10 .. " tiles: " .. (last.hit and ("a hit" .. (last.crit and ", critical" or "")) or tostring(last.why)) ..
        (last.atPlayer and last.hit and (": " .. (last.wound or "it left no wound (clothes can stop a bullet)")) or "") ..
        " (" .. last.chance .. " in 100; " .. last.left .. " left" .. (last.jammed and "; jammed" or "") .. ")")
end
Fight.onShot = Gun.onShot

-- (v0.2.72) Your body parts before a shot, and what is new on them after: to name the
-- wound the game gave. 17 parts, 4 reads each, once per round that hits a player.
function Gun.partsRead(p)
    local parts = p:getBodyDamage():getBodyParts()
    local t = {}
    for i = 0, parts:size() - 1 do
        local q = parts:get(i)
        t[i + 1] = { bu = q:haveBullet() == true, de = q:isDeepWounded() == true, bl = q:bleeding() == true, h = q:getHealth() }
    end
    return t
end
function Gun.partsNew(p, was)
    local parts = p:getBodyDamage():getBodyParts()
    local found = nil
    for i = 0, parts:size() - 1 do
        local q, a = parts:get(i), was[i + 1]
        if a ~= nil then
            local what = nil
            if q:haveBullet() == true and not a.bu then what = "a bullet lodged"
            elseif q:isDeepWounded() == true and not a.de then what = "a deep wound"
            elseif q:getHealth() < a.h - 0.01 then what = "hurt" end
            if what ~= nil then
                local part = Health.PARTS[i + 1] ~= nil and Health.PARTS[i + 1].name or ("part " .. (i + 1))
                local text = what .. " in the " .. part .. " (its health " .. HN.round(a.h) .. " to " .. HN.round(q:getHealth()) .. ")"
                found = found ~= nil and (found .. ", " .. text) or text
            end
        end
    end
    return found
end

---------------------------------------------------------------------------
-- Reloading and racking, from their pockets
---------------------------------------------------------------------------

-- (v0.2.80; Joe, 2026-12-24: "reload animation is weird. its like he has to reach into
-- his pockeet for every shell, like a shotgun".) Until now every step of a magazine
-- reload (out, each round pressed in, in) showed the one "magazine in" clip on a loop,
-- so the hand went to the pocket again and again. A player's reload is three different
-- things, and each step now has its own rule with the clip the game plays for a
-- player at that step (read from the game's AnimSets/player/actions):
--    magazine out   the "magazine in" clip played backwards, once (UnloadHandgun.xml)
--    rounds into a magazine   Bob_IdleLoadMagazine, the magazine held in the hands,
--                   one loop a round (InsertBullets.xml)
--    magazine in    Bob_Reload_Handgun_Load forwards, once (LoadHandgun.xml)
--    shells or rounds straight into the gun   the gun's own load clip, one loop each
--                   (LoadShotgun.xml, LoadRevolver.xml; a rifle with no magazine uses
--                   the shotgun's, as LoadRifleNoMag.xml does)
--    rack           the gun's own rack clip, once
-- The game ties a player's reload to the clip (an event in the clip puts the round in).
-- Ours runs on the mod's clock, so the clip is fitted to the step instead: HNGunSpeed
-- = the clip's length / the step's time. Gun.CLIP_S holds the lengths, in seconds,
-- measured from the game's own clip files (42.23: the last key time / 4800 ticks a
-- second); if an update changes a clip, only the fit is a little off.
Gun.CLIP_S = { ejecthandgun = 1.5, loadhandgun = 1.5, ejectrifle = 1.7333, loadrifle = 1.7333, fillmag = 0.5,
    loadrevolver = 0.7667, loadshotgun = 0.7, loaddbshotgun = 2.1333, loadlever = 0.7,
    rackhandgun = 1.3333, rackrevolver = 1.2, rackshotgun = 1.4, rackdouble = 1.2, racklever = 1.1333, rackrifle = 1.7667 }

-- Guns from other mods (Joe, 2026-12-24: "keep into coinsideration modded guns too, like
-- brita, guns of marz, etc"). Nothing here names a gun. Which steps a reload has comes
-- from the gun itself (does it take a magazine; does one action load it full), and so
-- do its rounds, its magazine and its sounds. Which moves show them comes from the
-- gun's reload type, the word the game's own animation rules go by:
--    handgun; revolver; shotgun; doublebarrelshotgun and its sawn-off; leveraction;
--    boltaction and boltactionnomag (which the game, and Guns of Marz, also use for
--    every rifle and carbine fed from a magazine).
-- A mod may give a gun a reload type of its own, with its own moves for the player
-- (some gun frameworks do). We cannot show those, so such a gun is placed by what it
-- is: held like a handgun, it reloads like one (like a revolver if it takes no
-- magazine); anything else, like a rifle. It always loads and fires right; only the
-- move shown is the nearest we have.
Gun.FAMILY = { handgun = "handgun", revolver = "revolver", shotgun = "shotgun", doublebarrelshotgun = "double",
    doublebarrelshotgunsawn = "double", leveraction = "lever", boltaction = "rifle", boltactionnomag = "rifle" }
function Gun.family(item)
    local f = Gun.FAMILY[Gun.reloadType(item)]
    if f ~= nil then return f end
    if Gun.kind(item) == "handgun" then return Gun.magType(item) ~= nil and "handgun" or "revolver" end
    return "rifle"
end
-- Which move shows each step, by family. Every family has every step, so a gun that
-- breaks the pattern (a shotgun fed from a magazine, a pistol loaded round by round)
-- still has a move for what it does.
Gun.POSES = {
    handgun = { eject = "ejecthandgun", insert = "loadhandgun", round = "loadrevolver", rack = "rackhandgun" },
    revolver = { eject = "ejecthandgun", insert = "loadhandgun", round = "loadrevolver", rack = "rackrevolver" },
    shotgun = { eject = "ejectrifle", insert = "loadrifle", round = "loadshotgun", rack = "rackshotgun" },
    double = { eject = "ejectrifle", insert = "loadrifle", round = "loaddbshotgun", rack = "rackdouble" },
    lever = { eject = "ejectrifle", insert = "loadrifle", round = "loadlever", rack = "racklever" },
    rifle = { eject = "ejectrifle", insert = "loadrifle", round = "loadshotgun", rack = "rackrifle" }, -- (round: as the game's LoadRifleNoMag)
}
-- The move for a step ("eject", "fill", "insert", "round" or "rack") of a gun of this family.
function Gun.pose(family, what)
    if what == "fill" then return "fillmag" end
    local p = Gun.POSES[family] or Gun.POSES.rifle
    return p[what] or p.insert
end
-- How fast its clip plays so that it fits a step of ms.
function Gun.poseSpeed(pose, ms)
    local len = Gun.CLIP_S[pose]
    if len == nil or ms <= 0 then return 1 end
    return len * 1000 / ms
end

-- Loading at a walk (v0.2.84; Joe, 2026-12-24: "do the upper body trick so they can
-- reload while walking"). A player's reload goes on at a walk and stops at a run (the
-- game's reload actions: stopOnWalk false, stopOnRun true). So does a survivor's now:
-- one walking somewhere, or getting away at a walk, loads as they go; one who breaks
-- into a run drops it and starts again when they can.
-- How it is shown. The game's own way (a rule that names the bones it drives) works
-- only in a layered state, and a mod cannot give a zombie body one: the game applies a
-- rule's bone weights only in a sub-layer (AnimationPlayer.startTrack), and sub-layers
-- come from the game's own state files, which are read from the game's folder alone.
-- What does work on any body is a clip with no movement in it for the legs. So each
-- reload move has an upper-body-only copy (HN_Upper_*, made from the game's clips by
-- tools/make_upper_clips.py), played together with the walk: two rules tied for first
-- place, the hands' rule on top (Body.setGunWalk).
-- Gun.WALK_RELOAD off: as before v0.2.84 (no loading on the move, and getting away
-- drops a reload).
Gun.WALK_RELOAD = true
-- May they load as they go? At a walk, yes; at a run or a sprint, no.
function Gun.onTheMove(body, rec)
    return rec.goalX ~= nil
end
function Gun.canLoadNow(body, rec, st)
    if not Gun.onTheMove(body, rec) then return true end
    return Gun.WALK_RELOAD and (Body.paces[body] or 0) < 1
end
-- The move shown for the step in hand: standing, the whole body's; at a walk, the hands'.
local function showStep(body, rec, st, pose)
    local walking = pose ~= nil and Gun.WALK_RELOAD and Gun.onTheMove(body, rec)
    local want = walking and pose or nil
    if st.gunWalk ~= want then
        st.gunWalk = want
        Body.setGunWalk(body, want)
    end
end

local function doing(body, st, what, ms, now)
    st.gun = { doing = what, untilAt = now + ms }
    HN.tryOnce("gun.doPose", function()
        local pose = Gun.pose(st.gunFamily, what)
        st.gun.pose = pose
        body:setVariable("HNGunSpeed", Gun.poseSpeed(pose, ms))
        body:setVariable("HNGunDo", pose)
    end)
end
local function playSound(body, name)
    if name ~= nil and name ~= "" then HN.tryOnce("gun.sound", function() body:getEmitter():playSound(name) end) end
end

-- Does it want reloading, and can they? Returns "rack", "reload" or nil, and the reason.
function Gun.wants(rec, h)
    local item = h.item
    if item:isJammed() then return "rack", "it is jammed" end
    local chamberGun = item:haveChamber()
    if chamberGun and not item:isRoundChambered() and item:getCurrentAmmoCount() > 0 then return "rack", "no round is chambered" end
    if (chamberGun and item:isRoundChambered()) or (not chamberGun and item:getCurrentAmmoCount() > 0) then return nil, "it is ready" end
    -- empty: is there anything to put in it?
    local at, mt = Gun.ammoType(item), Gun.magType(item)
    if mt ~= nil then
        local full = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
        if full ~= nil then return "reload", "a loaded magazine is carried" end
        local any = Carry.best(rec, function(x) if x.t == mt then return 1 end return nil end)
        if (any ~= nil or item:isContainsClip()) and Gun.rounds(rec, at) > 0 then return "reload", "rounds for the magazine are carried" end
        return nil, "nothing to load it with"
    end
    if Gun.rounds(rec, at) > 0 then return "reload", "rounds are carried" end
    return nil, "nothing to load it with"
end

-- Start what the gun wants. True when something was started.
function Gun.reload(body, rec, st, now)
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or st.gun ~= nil or st.swinging then return false end
    local want = Gun.wants(rec, h)
    if want == nil then return false end
    local item = h.item
    st.gunItemType = Gun.reloadType(item)
    st.gunFamily = Gun.family(item)
    if want == "rack" then
        local ms = (st.gunItemType == "shotgun" and Gun.TIMES.rackShotgun or Gun.TIMES.rack) / Gun.reloadSpeed(rec, st, true)
        doing(body, st, "rack", ms, now)
        playSound(body, item:getRackSound())
        return true
    end
    local speed = Gun.reloadSpeed(rec, st, false)
    local mt = Gun.magType(item)
    if mt ~= nil then
        if item:isContainsClip() then
            doing(body, st, "eject", Gun.TIMES.eject / speed, now)
            playSound(body, item:getEjectAmmoSound())
        else
            local full = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
            if full ~= nil then
                doing(body, st, "insert", Gun.TIMES.insert / speed, now)
                playSound(body, item:getInsertAmmoSound())
            else
                doing(body, st, "fill", Gun.TIMES.fill / speed, now)
            end
        end
    else
        doing(body, st, "round", (Gun.TIMES.round[st.gunItemType] or Gun.TIMES.roundElse) / speed, now)
        playSound(body, item:getInsertAmmoSound())
    end
    HN.dlog(Store.fullName(rec) .. " starts to " .. st.gun.doing .. " their " .. tostring(h.name))
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, st.gun.pose) -- (v0.2.84: at a walk, the hands' rule from the first moment)
    return true
end

-- One look at a reload or rack under way. Rides on the fight job; one nil check for
-- anyone not at it.
local function reloadLook(body, rec, st, now)
    local g = st.gun
    if g == nil then return end
    local h = Fight.held[rec.id]
    -- (v0.2.84) dropped: no gun in hand, down, asleep, or moving faster than a walk
    -- (before: whenever they were getting away from zombies, at any pace)
    local drop = h == nil or not h.gun or st.down ~= nil or st.asleep
    if not drop then
        if Gun.WALK_RELOAD then drop = not Gun.canLoadNow(body, rec, st) else drop = st.fleeing == true end
    end
    if drop then
        st.gun = nil
        HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
        HN.tryOnce("gun.walkPose", showStep, body, rec, st, nil)
        return
    end
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, g.pose) -- (standing or walking: it may change mid-step)
    if now < g.untilAt then return end
    local item = h.item
    local what = g.doing
    st.gun = nil
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
    local at, mt = Gun.ammoType(item), Gun.magType(item)
    if what == "rack" then
        local out = Gun.rack(rec, st, h)
        st.needRack = nil
        HN.log(Store.fullName(rec) .. " racks their " .. tostring(h.name) .. ": " .. out)
    elseif what == "eject" then
        -- the magazine comes out with whatever is in it
        local m = instanceItem(mt)
        if m ~= nil then
            local e = Carry.read(m)
            e.am = item:getCurrentAmmoCount()
            Carry.put(rec, e)
        end
        item:setCurrentAmmoCount(0)
        item:setContainsClip(false)
        Gun.sync(h)
    elseif what == "fill" then
        -- one round into an empty magazine they carry
        local mag = Carry.best(rec, function(x) if x.t == mt then return 1 + (x.am or 0) end return nil end)
        local size = 0
        pcall(function() size = item:getMaxAmmo() end)
        if mag ~= nil and (mag.am or 0) < size and Gun.rounds(rec, at) > 0 and Carry.remove(rec, at) then
            mag.am = (mag.am or 0) + 1
            Carry.touch(rec)
            HN.tryOnce("gun.learnLoad", Learn.load, rec, what) -- (v0.2.90)
        end
        Gun.keepArmed(rec, body)
    elseif what == "insert" then
        local mag = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
        if mag ~= nil then
            local n = mag.am
            Carry.drop(rec, mag)
            Gun.keepArmed(rec, body)
            h = Fight.held[rec.id]
            item = h.item
            item:setCurrentAmmoCount(n)
            item:setContainsClip(true)
            Gun.sync(h)
            HN.tryOnce("gun.learnLoad", Learn.load, rec, what)
            HN.log(Store.fullName(rec) .. " puts a magazine of " .. n .. " in their " .. tostring(h.name))
        end
    elseif what == "round" then
        local n = 1
        pcall(function() if item:isInsertAllBulletsReload() then n = item:getMaxAmmo() end end)
        local max = 0
        pcall(function() max = item:getMaxAmmo() end)
        local put = 0
        while put < n and item:getCurrentAmmoCount() < max and Gun.rounds(rec, at) > 0 do
            if not Carry.remove(rec, at) then break end
            Gun.keepArmed(rec, body)
            h = Fight.held[rec.id]
            item = h.item
            item:setCurrentAmmoCount(item:getCurrentAmmoCount() + 1)
            put = put + 1
        end
        Gun.sync(h)
        if put > 0 then HN.tryOnce("gun.learnLoad", Learn.load, rec, what) end
    end
    -- more to do?
    h = Fight.held[rec.id]
    if h ~= nil and h.gun then
        local more = false
        if what == "fill" or what == "round" then
            local it = h.item
            local max, magE = 0, nil
            pcall(function() max = it:getMaxAmmo() end)
            if what == "round" then
                more = it:getCurrentAmmoCount() < max and Gun.rounds(rec, at) > 0
            else
                magE = Carry.best(rec, function(x) if x.t == mt then return 1 + (x.am or 0) end return nil end)
                more = magE ~= nil and (magE.am or 0) < max and Gun.rounds(rec, at) > 0
            end
            if more then
                local speed = Gun.reloadSpeed(rec, st, false)
                local ms = what == "fill" and Gun.TIMES.fill or (Gun.TIMES.round[st.gunItemType] or Gun.TIMES.roundElse)
                doing(body, st, what, ms / speed, now)
                return
            end
            if what == "fill" and magE ~= nil and (magE.am or 0) > 0 then
                doing(body, st, "insert", Gun.TIMES.insert / Gun.reloadSpeed(rec, st, false), now)
                playSound(body, it:getInsertAmmoSound())
                return
            end
        end
        -- (v0.2.87) rounds went in on this run of steps: when the last step is done (often
        -- the rack) and it can fire, that is a load off their mind. A rack alone (a pump
        -- after a shot, a jam cleared) is not.
        if what ~= "rack" then st.gunLoaded = true end
        local on = Gun.reload(body, rec, st, now)
        if not on and st.gunLoaded then
            st.gunLoaded = nil
            if Gun.canFire(h.item) then HN.news(rec, st, "reloaded") end
        end
        if not on and (what == "insert" or what == "round" or what == "fill") then
            HN.log(Store.fullName(rec) .. " has reloaded their " .. tostring(h.name) .. " (" ..
                (h.item:getCurrentAmmoCount() + ((h.item:haveChamber() and h.item:isRoundChambered()) and 1 or 0)) .. " ready)")
        end
    end
end

function Gun.reloadStep(body, rec, st, now)
    if st.gun == nil then return end
    reloadLook(body, rec, st, now)
    -- (v0.2.84) whatever came of that look, the walking rules say the same: the next
    -- step's move, or nothing when it is all done
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, st.gun ~= nil and st.gun.pose or nil)
end

-- Taking a round out of the pocket changes what they carry, which makes HN_Fight look
-- at the hands again: the same gun entry is picked, but as a new item. Its state is on
-- the entry, so write it first.
function Gun.keepArmed(rec, body)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    return Fight.arm(body, rec)
end

---------------------------------------------------------------------------
-- When to use it (v0.2.71, stage U4; see the header)
---------------------------------------------------------------------------
Gun.THINK_MS = 1000   -- the choice is weighed afresh this often
Gun.CALM_MS = 6000    -- nothing after them for this long: the gun is put away
Gun.HITS_EACH = 2     -- the hits they reckon one zombie takes
Gun.SPARE = 0.5       -- a round in the pocket counts this much of one in the gun
Gun.NOISE = 1.5       -- what they cannot know: a shot heard 100 tiles off costs this, in zombies it may bring
Gun.HEARD = 0.5       -- (v0.2.79) and this for each zombie they know of that is not after them yet and would hear it
Gun.LOUD = 0.5        -- ... this share of the noise when it is already loud (the harm is done)
Gun.ROUND = 1         -- (v0.2.79) rounds: this x ln((stock + 1) / (stock left + 1))
Gun.LOOK_R = 20       -- (v0.2.79) those after them are counted this far off (never further than the gun reaches)
Gun.DRAW_MAX = 12     -- Gun.drawAt looks no further than this many
Gun.LOUD_MS = 30000   -- their own last shot counts as "already loud" this long
Gun.WINDED = 0.2      -- out of breath, the other weapon carries this share (a player's blows are down to a fifth)
Gun.NERVE = 0.4       -- (v0.2.79) this share of how far their nerve is from an ordinary person's: bolder, more by hand
Gun.DRAW_GREY = 0.75  -- "is it worth the noise": this many zombies' worth either side
Gun.EASE = 1          -- once up, it stays up until the other weapon would do by this much
Gun.AIM_AT = 6        -- the distance they reckon the chance at when there is none to measure
Gun.PATIENCE = 0.8    -- they wait for their aim until the chance is this share of what it will be ...
Gun.HURRY_R = 3       -- ... unless it is this near
Gun.net = {}          -- survivor id -> what their gun carries, noise, rounds and all (the last weighing)
Gun.choice = {}       -- survivor id -> the last weighing: { at, use, why, after, cq, cg, dist }
Gun.stopHook, Gun.firedHook = nil, nil -- (T7) fn(body, target) -> why a shot that would hit does not; fn(body, rec, target, hit): a shot has gone
Gun.holdHook = nil    -- fn(id) -> true: a one-press test works this one's gun by hand

-- Do they carry a gun at all? The pocket entry or nil. One table read and a compare
-- unless what they carry changed.
local have = {}
function Gun.has(rec)
    local c, ver = have[rec.id], Carry.version(rec)
    if c ~= nil and c.ver == ver then return c.e end
    if c == nil then
        c = {}
        have[rec.id] = c
    end
    c.ver, c.e = ver, Gun.carried(rec)
    return c.e
end
function Gun.forget(id) have[id], Gun.net[id], Gun.choice[id], Gun.out[id] = nil, nil, nil, nil end

-- A kind of gun's own numbers, read once a session from a scratch one.
local specs = {}
function Gun.spec(t)
    local s = specs[t]
    if s ~= nil then return s end
    s = { hit = 50, perkMod = 0, minSight = 2, maxSight = 6, radius = 100, range = 10, rangeMod = 0, name = tostring(t) }
    local item = instanceItem(t)
    if item ~= nil then
        pcall(function() s.hit = item:getHitChance() end)
        pcall(function() s.perkMod = item:getAimingPerkHitChanceModifier() end)
        pcall(function() s.minSight = item:getMinSightRange() end)
        pcall(function() s.maxSight = item:getMaxSightRange() end)
        pcall(function() s.radius = item:getSoundRadius() end)
        pcall(function() s.range = item:getMaxRange() end)
        pcall(function() s.rangeMod = item:getAimingPerkRangeModifier() end)
        pcall(function() s.name = item:getDisplayName() end)
    end
    specs[t] = s
    return s
end

-- Rounds ready in this gun, and those in their pockets that fit it (loaded magazines
-- and loose rounds).
function Gun.stock(rec, e)
    local ready = (e.am or 0) + (e.ch and 1 or 0)
    local spare = Gun.rounds(rec, e.at)
    if e.mt ~= nil then
        Carry.best(rec, function(x)
            if x.t == e.mt then spare = spare + (x.am or 0) end
            return nil
        end)
    end
    return ready, spare
end

-- What a gun carries, in zombies, and what its noise costs when nothing is known of
-- who would hear: plain numbers. Returns the net, what it carries, and that noise.
function Gun.worthOf(ready, spare, chance, radius, loud)
    local carry = (ready + spare * Gun.SPARE) * chance / 100 / Gun.HITS_EACH
    local noise = Gun.NOISE * radius / 100 * (loud and Gun.LOUD or 1)
    return carry - noise, carry, noise
end

-- What spending these rounds costs, in zombies: next to nothing out of plenty, dear
-- out of a few. use = the rounds they reckon it takes (no more than they have).
function Gun.roundsCost(stock, use)
    if stock <= 0 or use <= 0 then return 0 end
    if use > stock then use = stock end
    return Gun.ROUND * math.log((stock + 1) / (stock - use + 1))
end

-- The choice from plain numbers (v0.2.79; the header says what each is). The hook for
-- traits. q holds: heavy (what is on them), zombies (the part of it that is zombies),
-- quiet (what the other weapon carries now), lean, ready, spare, chance, radius, loud,
-- idle (those who would hear and are not after them yet), need, up.
-- Fills q.cq (the quiet weapon's cost), q.cg (the gun's), q.carry, q.noise, q.rounds,
-- q.spend (rounds they reckon on), q.net. Returns how far past "the gun" they are:
-- over 0, the gun is the cheapest of the three.
function Gun.choose(q)
    q.cq = math.max(0, q.heavy - q.quiet - q.lean)
    local _, carry = Gun.worthOf(q.ready, q.spare, q.chance, q.radius, q.loud)
    local stock = q.ready + q.spare
    local spend = q.zombies * Gun.HITS_EACH * 100 / math.max(q.chance, 1)
    if spend > stock then spend = stock end
    q.carry, q.spend = carry, spend
    q.rounds = Gun.roundsCost(stock, spend)
    q.noise = (Gun.NOISE * q.radius / 100 + Gun.HEARD * q.idle) * (q.loud and Gun.LOUD or 1)
    if q.asked == "yes" then q.noise = q.noise * HN.Order.GUN_LOUD end
    q.net = carry - q.noise - q.rounds
    q.cg = math.max(0, q.heavy - carry) + q.noise + q.rounds
    local past = math.min(q.cq - q.cg, q.need - q.cg)
    if q.up then past = past + Gun.EASE end
    if q.mates ~= nil then past = past - HN.Stand.quiet(q) end
    -- (no way out, and the other weapon falls short: their life comes before it)
    if q.asked == "no" then past = past - HN.Order.GUN_QUIET * (q.last and math.max(0, 1 - q.cq) or 1) end
    return past
end

-- How many plain zombies after them it takes before the gun is the cheapest, with
-- these numbers (q as for Gun.choose, with q.other = what else is on them); or nil when
-- no number up to Gun.DRAW_MAX does it. For the tests and the console.
function Gun.drawAt(q)
    local heavy0, zombies0 = q.heavy, q.zombies
    local at = nil
    for n = 1, Gun.DRAW_MAX do
        q.heavy, q.zombies = n + (q.other or 0), n
        if Gun.choose(q) > 0 then
            at = n
            break
        end
    end
    q.heavy, q.zombies = heavy0, zombies0
    return at
end

local function r1(v) return tostring(HN.round(v * 10) / 10) end

-- Their own nerve, in zombies (HN_Pressure's, without the reasons of the moment: being
-- cornered is no reason to keep the gun down). The hook for traits.
function Gun.nerve(rec)
    return Pressure.DARE * Pressure.takes(rec) - Pressure.shaken(rec) * Pressure.SHAKE_DARE
end

-- Those further off than HN_Pressure counts (Pressure.FAR), out to r tiles: one pass
-- over the shared list. Returns the weight of those after them out there, how many
-- they are, the squared distance to the nearest one after them at any distance, and how
-- many they know of within r that are not after them and stand within earshot.
-- Call rate: from Gun.weigh and Gun.inputs only (once a second at most, for a gun
-- carrier with zombies about): plain math, and two game calls for each zombie they know
-- of within r.
function Gun.look(body, rec, st, now, r, earshot)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0, 0, nil, 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2, far2, ear2 = r * r, Pressure.FAR * Pressure.FAR, earshot * earshot
    local coming, comingN, best, idle = 0, 0, nil, 0
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    if Fight.after(zom, body, rec.id) then
                        if best == nil or d2 < best then best = d2 end
                        if d2 > far2 then
                            local kind = Pressure.kind(zom, rec, st, now)
                            coming, comingN = coming + kind, comingN + 1
                        end
                    elseif d2 <= ear2 then
                        idle = idle + 1
                    end
                end
            end
        end
    end
    return coming, comingN, best, idle
end

-- Their numbers for the choice, all but the zombies after them: the other weapon, the
-- gun, the prices. dist = how far off the shot is reckoned at; idle as Gun.look gives it.
function Gun.inputs(body, rec, st, now, e, dist, idle, up)
    local q = { up = up, idle = idle or 0 }
    -- the weapon in the other hand
    local quiet, quietName = st.gunQuiet, st.gunQuietName
    if not up or quiet == nil then
        local h = Fight.weapon(rec.id, body)
        if h ~= nil and h.gun then h = nil end
        quiet = h ~= nil and Pressure.carries(rec, body) or Pressure.HANDS
        quietName = h ~= nil and tostring(h.name) or "bare hands"
    end
    q.quietFull, q.quietName = quiet, quietName
    q.winded = Pressure.winded(rec, st)
    q.quiet = q.winded and quiet * Gun.WINDED or quiet
    q.lean = Gun.NERVE * (Gun.nerve(rec) - Pressure.DARE)
    q.asked = HN.Order ~= nil and HN.Order.guns(rec, st) or nil -- (v0.3.4: "no guns", "shoot")
    -- the gun
    local spec = Gun.spec(e.t)
    q.dist = dist
    q.chance = Gun.chance(Gun.eyes(rec, { dist = dist, delay = 0, aiming = Skills.level(rec, "Aiming") or 0, hit = spec.hit, perkMod = spec.perkMod,
        minSight = spec.minSight, maxSight = spec.maxSight, panic = Panic.level(st), tired = Needs.level(rec, "fatigue") or 0, breath = st.breathLv or 0 }))
    local radius = spec.radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local outside = true
    pcall(function() outside = body:getCurrentSquare():isOutside() == true end)
    if not outside then radius = radius * 0.5 end
    q.radius = radius
    q.loud = (st.loudAt ~= nil and now - st.loudAt < Pressure.LOUD_MS) or (st.shotAt ~= nil and now - st.shotAt < Gun.LOUD_MS)
    if (st.hCrowd or 0) > 0 and st.hAt ~= nil and now - st.hAt < Pressure.LOUD_MS then q.idle = q.idle + st.hCrowd end
    q.ready, q.spare = Gun.stock(rec, e)
    q.need = Pressure.need(body, rec, st, now)
    q.last = st.prWays == 0 or HN.Form.bad(rec) == true
    q.mates = HN.Stand.hands(rec, body) -- (v0.3.7: hand weapons near by that could do it)
    return q
end

-- How far the gun's own look goes: as far as it reaches in their hands, Gun.LOOK_R at most.
function Gun.reach(rec, e)
    local spec = Gun.spec(e.t)
    local r = spec.range + spec.rangeMod * (Skills.level(rec, "Aiming") or 0) / 2
    if r > Gun.LOOK_R then r = Gun.LOOK_R end
    if r < Pressure.FAR then r = Pressure.FAR end
    return r
end

-- The words for a choice.
local function priceText(q)
    local s = "noise " .. r1(q.noise) .. " (heard to " .. math.floor(q.radius) .. " tiles"
    if q.idle > 0 then s = s .. ", " .. q.idle .. " more they know of would come" end
    if q.loud then s = s .. ", and it is loud already" end
    return s .. "), rounds " .. r1(q.rounds) .. " (about " .. math.floor(q.spend + 0.5) .. " of " .. (q.ready + q.spare) .. ")"
end

-- Weigh it now. Returns use (true or false), why in words, and the numbers (q as
-- Gun.choose fills it, with after = how many are after them, near and far).
function Gun.weigh(body, rec, st, now)
    local e = Gun.has(rec)
    if e == nil then return false, "they carry no gun" end
    local up = Gun.out[rec.id] == true
    local _, _, afterNear = Pressure.weigh(body, rec, st, now)
    local spec = Gun.spec(e.t)
    local earshot = spec.radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local coming, comingN, best, idle = Gun.look(body, rec, st, now, Gun.reach(rec, e), earshot)
    local after = afterNear + comingN
    if after == 0 then
        Gun.net[rec.id] = nil
        return false, "none of them is after them", { after = 0 }
    end
    local dist = best ~= nil and math.sqrt(best) or Gun.AIM_AT
    local q = Gun.inputs(body, rec, st, now, e, dist, idle, up)
    q.after = after
    q.zombies = Pressure.seen.full + coming
    q.heavy = q.zombies + Pressure.hurt(rec) + Pressure.around(body, rec, st, now) + Pressure.futile(rec, st)
    local past = Gun.choose(q)
    Gun.net[rec.id] = q.net
    local use = Grey.over(rec, st, "gun.draw", past, Gun.DRAW_GREY, now)
    local odds = q.chance .. " in 100 at " .. r1(dist) .. " tiles, " .. q.ready .. " round(s) ready and " .. q.spare .. " more"
    local quietWord = q.quietName .. (q.winded and " out of breath" or "")
    local why
    if use then
        why = after .. " after them: " .. quietWord .. " falls " .. r1(q.cq) .. " short; the gun costs " .. r1(q.cg) .. ": " .. priceText(q) .. " (" .. odds .. ")"
    elseif q.cq <= q.cg then
        if q.cq <= 0 then
            why = quietWord .. " will do for " .. after .. ": no call for a noise heard to " .. math.floor(q.radius) .. " tiles"
        else
            why = quietWord .. " falls " .. r1(q.cq) .. " short for " .. after .. ", and the gun would cost more (" .. r1(q.cg) .. ": " .. priceText(q) .. "; " .. odds .. ")"
        end
    else
        why = "gun or no gun, " .. after .. " are not worth staying for: the gun would cost " .. r1(q.cg) .. " against the " .. r1(q.need) .. " they need this fight (" ..
            priceText(q) .. "; " .. odds .. ")"
    end
    return use, why, q
end

-- With the gun up, HN_Pressure counts what it carries, noise and all (the last weighing).
Pressure.carryHook = function(rec, body, h) return Gun.net[rec.id] end

-- The nearest zombie on its feet that is after them, that they know of, in range and in
-- sight. One pass over the shared list.
function Gun.target(body, rec, st, now, h)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r = Gun.range(rec, h.item)
    local r2 = r * r
    local best, bestD = nil, nil
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and (bestD == nil or d2 < bestD) and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil and not zom:isOnFloor() and Fight.after(zom, body, rec.id) then
                    best, bestD = zom, d2
                end
            end
        end
    end
    if best ~= nil and body:CanSee(best) ~= true then return nil end
    return best, bestD
end

-- They stop where they are (to shoot).
local function stop(body, rec)
    if rec.goalX == nil then return end
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    body:getPathFindBehavior2():cancel()
    body:setVariable("bPathfind", false)
    body:setMoving(false)
    HN.tryOnce("gun.pace", Body.setPace, body, 0)
end

local function away(body, rec, st, why)
    local h = Fight.held[rec.id]
    local name = h ~= nil and h.gun and tostring(h.name) or "gun"
    Gun.holster(body, rec, st)
    Fight.showSwap(body, rec, st, h) -- (v0.2.81: the gun goes away and the other weapon comes out, shown)
    st.gunQuiet, st.gunQuietName, st.gunBusyAt = nil, nil, nil
    HN.log(Store.fullName(rec) .. " puts their " .. name .. " away: " .. why)
end

-- Four times a second per survivor, on the fight job (see the header for what it costs).
function Gun.think(body, rec, st, now)
    local e = Gun.has(rec)
    local up = Gun.out[rec.id] == true
    if e == nil then
        if up then Gun.holster(body, rec, st) end
        return
    end
    if st.foe ~= nil or st.feud ~= nil and st.feud.mode ~= "away" then return end -- (a fight with a person is HN_Defend's: Gun.atPerson)
    if st.warn ~= nil then return end -- (v0.2.82: warning someone off, gun pointed or not: HN_Defend's, Defend.gunThreat)
    if st.away ~= nil or st.feud ~= nil then
        if up then Gun.holster(body, rec, st) end -- (getting away from a person: both hands free)
        return
    end
    if Gun.holdHook ~= nil and Gun.holdHook(rec.id) then return end
    if st.down ~= nil or st.asleep then return end
    local n = Flee.zombies()
    if (n == nil or n == 0) and not up then return end
    -- the choice, once a second
    if st.gunAt == nil or now - st.gunAt >= Gun.THINK_MS then
        st.gunAt = now
        local use, why, r = Gun.weigh(body, rec, st, now)
        local c = Gun.choice[rec.id]
        if c == nil then
            c = {}
            Gun.choice[rec.id] = c
        end
        c.at, c.use, c.why, c.after = now, use, why, r ~= nil and r.after or 0
        c.cq, c.cg, c.dist = r ~= nil and r.cq or nil, r ~= nil and r.cg or nil, r ~= nil and r.dist or nil
        if c.after > 0 then st.gunBusyAt = now end
        if use and not up then
            st.gunQuiet, st.gunQuietName = r.quietFull, r.quietName
            local old = Fight.held[rec.id]
            local h = Gun.draw(body, rec, st)
            if h ~= nil then
                -- (v0.2.81) the bat goes away and the gun comes out, shown; the aiming time starts when it is out
                Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
                up = true
                HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. ": " .. why)
            end
        elseif up and not use then
            if c.after > 0 then
                away(body, rec, st, why)
                return
            elseif st.gunBusyAt == nil or now - st.gunBusyAt >= Gun.CALM_MS then
                away(body, rec, st, "nothing is after them any more")
                return
            end
        end
    end
    if not up then return end
    local h = Fight.held[rec.id]
    if h == nil or not h.gun then return end
    -- (v0.2.82) the one to shoot at, if any; and the stance: up for one, low for none
    -- (and low while their hands are busy loading)
    local z, d2 = nil, nil
    if st.gun == nil then z, d2 = Gun.target(body, rec, st, now, h) end
    HN.tryOnce("gun.stance", Gun.stance, body, h, z ~= nil)
    if st.gun ~= nil or st.swinging then return end
    if rec.goalX ~= nil then
        -- (v0.2.84) at a walk their hands are free to load, as a player's are
        if Gun.WALK_RELOAD and Gun.canLoadNow(body, rec, st) and Gun.wants(rec, h) ~= nil then
            Gun.reload(body, rec, st, now)
            return
        end
        -- (no shot from the walk. v0.2.79: someone walking somewhere stops to shoot when
        -- there is one to shoot at; someone getting away, making room or heading for
        -- shelter does not)
        if st.fleeing or st.gapping or st.shelter ~= nil or st.prRest ~= nil or not Gun.canFire(h.item) then return end
        if z == nil then return end
        stop(body, rec)
        HN.log(Store.fullName(rec) .. " stops to shoot")
        return
    end
    if Gun.wants(rec, h) ~= nil then
        Gun.reload(body, rec, st, now)
        return
    end
    if not Gun.canFire(h.item) then
        HN.news(rec, st, "noRounds") -- (v0.2.87)
        away(body, rec, st, "it is out of rounds")
        return
    end
    if st.fightRestAt ~= nil and now < st.fightRestAt then return end
    if z == nil then return end
    -- wait for the aim, unless it is close
    if d2 > Gun.HURRY_R * Gun.HURRY_R then
        local inp = Gun.read(body, rec, st, h.item, z, now)
        local nowC = Gun.chance(inp)
        inp.delay = 0
        if nowC < Gun.chance(inp) * Gun.PATIENCE then return end
    end
    Gun.fire(body, rec, st, z)
end

---------------------------------------------------------------------------
-- A person who has turned on you (v0.2.72, stage U5; see the header)
---------------------------------------------------------------------------

-- One look of the fight with you, for someone with a gun. f = their fight (st.foe),
-- d2 = how far off they know you to be, squared. True when this look was the gun's:
-- HN_Defend then does nothing more with it. False: HN_Defend goes on as before (comes
-- nearer, shoves, or fights by hand).
-- Call rate: HN_Defend's fight look, four times a second, only for someone who has
-- turned on you: one table read and a compare when they carry no gun. With the gun up:
-- the line test and the hit sum once per look while they wait to fire.
function Gun.atPerson(body, rec, st, player, f, d2, now)
    local sees = f.sees -- (v0.2.114: another survivor: HN_Feud says whether they see them)
    if sees == nil then sees = st.seesPlayer == true end
    local e = Gun.has(rec)
    if e == nil then return false end
    local h = Fight.held[rec.id]
    local up = Gun.out[rec.id] == true and h ~= nil and h.gun == true
    if not up then
        if f.gunDone or st.swinging then return false end
        local ready, spare = Gun.stock(rec, e)
        if ready + spare <= 0 then return false end -- (an empty gun: by hand)
        local old = h
        h = Gun.draw(body, rec, st)
        if h == nil or not h.gun then return false end
        -- (v0.2.81) shown, when they are standing still; the aiming time starts when it is out
        Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
        f.armed = true
        HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. " on you")
    end
    -- (v0.2.82) the stance: up while they see you, low while they do not or are loading
    HN.tryOnce("gun.stance", Gun.stance, body, h, sees and st.gun == nil)
    if d2 < Defend.CROWD * Defend.CROWD then return false end -- (right on top of them: a shove, HN_Defend's)
    if st.gun ~= nil then -- (reloading or racking: where they stand)
        stop(body, rec)
        return true
    end
    if Gun.wants(rec, h) ~= nil then
        stop(body, rec)
        Gun.reload(body, rec, st, now)
        return true
    end
    if not Gun.canFire(h.item) then
        f.gunDone = true
        local name = tostring(h.name)
        Gun.holster(body, rec, st)
        Fight.showSwap(body, rec, st, h) -- (v0.2.81)
        HN.news(rec, st, "noRounds") -- (v0.2.87)
        HN.log(Store.fullName(rec) .. " puts their " .. name .. " away: it is out of rounds")
        return false
    end
    if not sees then return false end -- (they go to where they last saw you, gun up)
    local far = Gun.range(rec, h.item)
    if d2 > far * far then return false end -- (they come nearer)
    local clear, why = Gun.line(body, player, false)
    if not clear then
        if why ~= f.gunBlock then
            f.gunBlock = why
            HN.log(Store.fullName(rec) .. " holds fire: " .. tostring(why))
        end
        return false -- (they move for a clear line)
    end
    f.gunBlock = nil
    stop(body, rec)
    HN.tryOnce("gun.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    if st.swinging or (st.fightRestAt ~= nil and now < st.fightRestAt) then return true end
    if d2 > Gun.HURRY_R * Gun.HURRY_R then
        local inp = Gun.read(body, rec, st, h.item, player, now)
        local nowC = Gun.chance(inp)
        inp.delay = 0
        if nowC < Gun.chance(inp) * Gun.PATIENCE then return true end
    end
    Gun.fire(body, rec, st, player)
    return true
end
Defend.gunHook = Gun.atPerson
Defend.gunArms = function(rec)
    local e = Gun.has(rec)
    if e == nil then return nil end
    local ready, spare = Gun.stock(rec, e)
    if ready + spare <= 0 then return nil end
    return Defend.GUN_WD
end
Defend.gunEnd = function(body, rec, st)
    if Gun.out[rec.id] then Gun.holster(body, rec, st) end
end
-- (v0.2.82) The threat. Joe, 2026-12-24: "players should only see an npc aim when they
-- are about to use or threatening to use the weapon". One who warns you off (hostile by
-- nature, or stepping in for someone you struck) and carries a gun with rounds for it
-- brings it out and points it at you for as long as the warning stands: that is the
-- threat. Leave, and it is lowered and put away. Stay, and the fight that follows
-- finds it already in their hand.
Defend.gunThreat = function(body, rec, st, on)
    if not on then
        if Gun.out[rec.id] and st.foe == nil and (st.feud == nil or st.feud.mode ~= "fight") then
            local h = Fight.held[rec.id]
            Gun.holster(body, rec, st)
            Fight.showSwap(body, rec, st, h)
        end
        return
    end
    if Defend.gunArms(rec) == nil then return end
    local old = Fight.held[rec.id]
    local h = old
    if not (Gun.out[rec.id] and old ~= nil and old.gun) then
        h = Gun.draw(body, rec, st)
        if h == nil or not h.gun then return end
        Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
        HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. " and points it at you")
    end
    Gun.stance(body, h, true)
end

---------------------------------------------------------------------------
-- Combat self-test (v0.2.73, combat-plan.md stage 11; on command only, and in "Run all
-- checks"). The sums of shooting, of the gun-or-quiet-weapon choice and of pain, on
-- made-up numbers and on scratch copies of the survivor: nobody is changed, nothing is
-- made in the world. Then every call this file makes on a gun is made once on a
-- scratch pistol, so a call the game does not have is named here and not in a fight.
-- Returns lines; the last is the summary.
---------------------------------------------------------------------------
Gun.TEST_GUN, Gun.TEST_BAT = "Base.Pistol", "Base.BaseballBat"
function Gun.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "combat test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "combat test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "combat test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    local function two(v) return tostring(HN.round(v * 100) / 100) end
    local function pistol(t)
        local inp = { dist = 6, delay = 0, aiming = 0, hit = 50, perkMod = 4, minSight = 2, maxSight = 6 }
        for k, v in pairs(t) do inp[k] = v end
        return Gun.chance(inp)
    end
    -- a copy of them with these wounds and no others (their skills and traits are theirs)
    local function hurt(hp)
        local c = {}
        for k, v in pairs(rec) do c[k] = v end
        c.hp = hp
        return c
    end
    step("the hit roll: a pistol at 6 tiles 50 in 100, 74 at Aiming 5, 15 at 12 tiles, 100 at arm's length", function()
        local a, b, c, d = pistol({}), pistol({ aiming = 5 }), pistol({ dist = 12 }), pistol({ dist = 1.75 })
        if a ~= 50 or b ~= 74 or c ~= 15 or d ~= 100 then return a .. ", " .. b .. ", " .. c .. ", " .. d end
        return true
    end)
    step("not yet aimed: half the chance; panic, tiredness, moving and the dark all take off", function()
        local a, b, c, d, e2 = pistol({ delay = 25 }), pistol({ panic = 2 }), pistol({ tired = 2, breath = 1 }), pistol({ moving = 40 }), pistol({ light = 0 })
        if a ~= 25 or b ~= 36 or c ~= 43 or d ~= 26 or e2 ~= 5 then return a .. ", " .. b .. ", " .. c .. ", " .. d .. ", " .. e2 end
        return true, "25, 36, 43, 26, 5"
    end)
    step("the critical roll, kept between 10 and 90", function()
        local base = { dist = 6, delay = 0, aiming = 0, crit = 20, critMod = 10, minSight = 2, maxSight = 6 }
        local a = Gun.critChance(base)
        base.aiming = 5
        local b = Gun.critChance(base)
        base.aiming, base.dist = 0, 20
        local c = Gun.critChance(base)
        if a ~= 20 or b ~= 74 or c ~= 10 then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("a jam, and clearing one by racking", function()
        local a, b, c = Gun.jamChance(1, 10, 10, false), Gun.jamChance(1, 10, 10, true), Gun.jamChance(1, 5, 10, false)
        local d, e2, f = Gun.unjamChance(0, 0, 10, 10), Gun.unjamChance(10, 0, 10, 10), Gun.unjamChance(0, 4, 10, 10)
        if not (near(a, 0.01) and near(b, 0.015) and near(c, 0.0225) and near(d, 0.92) and near(e2, 0.97) and near(f, 0.80)) then
            return two(a * 100) .. ", " .. two(b * 100) .. ", " .. two(c * 100) .. " in 100; " .. two(d) .. ", " .. two(e2) .. ", " .. two(f)
        end
        return true, "1, 1.5 and 2.25 in 100 to jam; 92, 97 and 80 in 100 to clear"
    end)
    step("what a gun carries against its noise", function()
        local net, carry, noise = Gun.worthOf(16, 0, 50, 100, false)
        if not (near(carry, 4) and near(noise, 1.5) and near(net, 2.5)) then return two(carry) .. " less " .. two(noise) end
        if not near(Gun.worthOf(16, 15, 50, 100, false), 4.375) then return "pocket rounds: " .. two(Gun.worthOf(16, 15, 50, 100, false)) end
        if Gun.worthOf(4, 0, 50, 100, false) >= 0 then return "four rounds were worth the noise" end
        if not near(Gun.worthOf(16, 0, 50, 100, true), 3.25) then return "already loud: " .. two(Gun.worthOf(16, 0, 50, 100, true)) end
        return true, "16 rounds at an even chance carry 4 zombies; a shot heard 100 tiles off costs 1.5"
    end)
    step("gun, quiet weapon or leave: the cheapest of the three", function()
        local function q(heavy, idle, ready, spare, need)
            return { heavy = heavy, zombies = heavy, quiet = 1.75, lean = 0, ready = ready, spare = spare, chance = 80, radius = 100, loud = false, idle = idle, need = need, up = false }
        end
        local one, five, town, last, hope = q(1, 0, 16, 14, 5), q(5, 0, 16, 14, 5), q(5, 6, 16, 14, 5), q(5, 0, 3, 0, 5), q(9, 6, 16, 14, 5)
        local a, b, c, d, e2 = Gun.choose(one), Gun.choose(five), Gun.choose(town), Gun.choose(last), Gun.choose(hope)
        if not (a < 0 and one.cq == 0) then return "one zombie and a bat: the gun at " .. two(a) end
        if not (b > 0 and near(five.cq, 3.25)) then return "five and a bat: " .. two(b) end
        if not (c < 0 and near(town.noise, 4.5)) then return "five, with six more in earshot: " .. two(c) .. ", noise " .. two(town.noise) end
        if not (d < 0 and near(last.rounds, math.log(4))) then return "five, three rounds left: " .. two(d) .. ", rounds " .. two(last.rounds) end
        if not (e2 < 0 and hope.cq > hope.need and hope.cg > hope.need) then return "nine in a town: " .. two(e2) end
        if not (near(Gun.roundsCost(60, 12), math.log(61 / 49)) and Gun.roundsCost(60, 12) < 0.25) then return "a dozen of sixty: " .. two(Gun.roundsCost(60, 12)) end
        return true, "bat for one; gun for five (the bat is " .. two(five.cq) .. " short, the gun costs " .. two(five.cg) .. "); not with six more in earshot (noise " ..
            two(town.noise) .. "); not on the last three rounds (" .. two(last.rounds) .. "); nine in a town: leave"
    end)
    step("pain of a part: a cut, a bandage over it, a bite, a bullet", function()
        local a = Health.partPain(hurt({ [4] = { cu = { t = 10 } } }), 4)
        local b = Health.partPain(hurt({ [4] = { cu = { t = 10 }, ba = { l = 1 } } }), 4)
        local c = Health.partPain(hurt({ [2] = { bi = { t = 60 } } }), 2)
        local d = Health.partPain(hurt({ [2] = { bi = { t = 60 }, ba = { l = 1 } } }), 2)
        local e2 = Health.partPain(hurt({ [6] = { bt = { t = 1 } } }), 6)
        if not (near(a, 25) and near(b, 25 / 1.5) and near(c, 50) and near(d, 20) and near(e2, 50)) then
            return two(a) .. ", " .. two(b) .. ", " .. two(c) .. ", " .. two(d) .. ", " .. two(e2)
        end
        return true, "25, 16.67, 50, 20, 50"
    end)
    step("arm pain over 10 divides a blow by a tenth of it, by 30 at most", function()
        if not (Health.painFactor(5) == 1 and Health.painFactor(10) == 1 and near(Health.painFactor(25), 0.4) and near(Health.painFactor(400), 1 / 30)) then
            return two(Health.painFactor(5)) .. ", " .. two(Health.painFactor(25)) .. ", " .. two(Health.painFactor(400))
        end
        local c = hurt({ [3] = { cu = { t = 10 } } })
        if not (near(Health.armPain(c), 25) and Health.legPain(c) == 0) then return "a cut left forearm: arm pain " .. two(Health.armPain(c)) end
        c = hurt({ [14] = { cu = { t = 10 } } })
        if not (near(Health.legPain(c), 25) and Health.armPain(c) == 0) then return "a cut shin: leg pain " .. two(Health.legPain(c)) end
        return true
    end)
    step("a cut right forearm: a bat blow and a shove at two fifths, a shot 2 or 3 in 100 worse", function()
        local bat = instanceItem(Gun.TEST_BAT)
        if bat == nil then return "no bat could be made" end
        local h = { item = bat, perk = "Blunt" }
        local half = function() return 0.5 end
        local well, bad = hurt(nil), hurt({ [4] = { cu = { t = 10 } } })
        local a, b = Fight.weaponDamage(well, {}, h, false, half), Fight.weaponDamage(bad, {}, h, false, half)
        local s1, s2 = Fight.shoveDamage(well, half), Fight.shoveDamage(bad, half)
        local c1, c2 = pistol({}), pistol({ armPain = Health.armPain(bad) })
        if not (near(b / a, 0.4) and near(s2 / s1, 0.4) and c1 == 50 and (c1 - c2 == 2 or c1 - c2 == 3)) then
            return "blow " .. two(b / a) .. ", shove " .. two(s2 / s1) .. ", shot " .. c1 .. " to " .. c2
        end
        return true, "a bat " .. two(a) .. " to " .. two(b) .. ", a shot " .. c1 .. " to " .. c2 .. " in 100"
    end)
    step("hurt arms swing slower (the right arm only), never under 0.8", function()
        local a = Health.armSpeed(hurt({ [2] = { sc = { t = 4 } } }))
        local b = Health.armSpeed(hurt({ [6] = { bt = { t = 1 } } }))
        local c = Health.armSpeed(hurt({ [3] = { cu = { t = 10 } } }))
        local d = Health.armSpeed(hurt(nil))
        if not (near(a, 1 - 4 / 85) and b == Health.ARM_FLOOR and c == 1 and d == 1) then return two(a) .. ", " .. two(b) .. ", " .. two(c) .. ", " .. two(d) end
        local r1, r2 = Fight.rest(hurt(nil), { w = { kind = "2handed" } }, nil), Fight.rest(hurt({ [6] = { bt = { t = 1 } } }), { w = { kind = "2handed" } }, nil)
        if not (near(r1, Fight.REST_BIG_MS) and near(r2, Fight.REST_BIG_MS / Health.ARM_FLOOR)) then return "the pause " .. two(r1) .. " to " .. two(r2) end
        return true, "a scratched right hand 0.95; a bullet in the right upper arm 0.8, so " .. HN.round(r1) .. " ms between blows becomes " .. HN.round(r2)
    end)
    step("every call made on a gun exists in this game (asked of a scratch pistol)", function()
        local g = instanceItem(Gun.TEST_GUN)
        if g == nil then return "no pistol could be made" end
        local calls = {
            { "isRanged", function() return g:isRanged() end }, { "getSwingAnim", function() return g:getSwingAnim() end },
            { "getHitChance", function() return g:getHitChance() end }, { "getAimingPerkHitChanceModifier", function() return g:getAimingPerkHitChanceModifier() end },
            { "getCriticalChance", function() return g:getCriticalChance() end }, { "getAimingPerkCritModifier", function() return g:getAimingPerkCritModifier() end },
            { "getAimingPerkRangeModifier", function() return g:getAimingPerkRangeModifier() end }, { "getMinSightRange", function() return g:getMinSightRange() end },
            { "getMaxSightRange", function() return g:getMaxSightRange() end }, { "getLowLightBonus", function() return g:getLowLightBonus() end },
            { "getMaxRange", function() return g:getMaxRange() end }, { "getMinDamage", function() return g:getMinDamage() end },
            { "getMaxDamage", function() return g:getMaxDamage() end }, { "isRangeFalloff", function() return g:isRangeFalloff() end },
            { "getAimingTime", function() return g:getAimingTime() end }, { "getRecoilDelay", function() return g:getRecoilDelay() end },
            { "getSoundRadius", function() return g:getSoundRadius() end }, { "getSoundVolume", function() return g:getSoundVolume() end },
            { "getSwingSound", function() return g:getSwingSound() end }, { "getClickSound", function() return g:getClickSound() end },
            { "getRackSound", function() return g:getRackSound() end }, { "getInsertAmmoSound", function() return g:getInsertAmmoSound() end },
            { "getEjectAmmoSound", function() return g:getEjectAmmoSound() end }, { "getShellFallSound", function() return g:getShellFallSound() end },
            { "getMaxAmmo", function() return g:getMaxAmmo() end }, { "getCurrentAmmoCount", function() return g:getCurrentAmmoCount() end },
            { "setCurrentAmmoCount", function() g:setCurrentAmmoCount(3) return g:getCurrentAmmoCount() end },
            { "haveChamber", function() return g:haveChamber() end }, { "isRoundChambered", function() return g:isRoundChambered() end },
            { "setRoundChambered", function() g:setRoundChambered(true) return g:isRoundChambered() end },
            { "setSpentRoundChambered", function() g:setSpentRoundChambered(false) return true end },
            { "isJammed", function() return g:isJammed() end }, { "setJammed", function() g:setJammed(false) return true end },
            { "getMagazineType", function() return g:getMagazineType() end }, { "isContainsClip", function() return g:isContainsClip() end },
            { "setContainsClip", function() g:setContainsClip(true) return g:isContainsClip() end },
            { "getAmmoType():getItemKey", function() return g:getAmmoType():getItemKey() end }, { "getAmmoPerShoot", function() return g:getAmmoPerShoot() end },
            { "isRackAfterShoot", function() return g:isRackAfterShoot() end }, { "getJamGunChance", function() return g:getJamGunChance() end },
            { "getWeaponReloadType", function() return g:getWeaponReloadType() end }, { "isInsertAllBulletsReload", function() return g:isInsertAllBulletsReload() end },
            { "getConditionLowerChance", function() return g:getConditionLowerChance() end }, { "getCondition", function() return g:getCondition() end },
            { "getConditionMax", function() return g:getConditionMax() end },
        }
        local missing, got = {}, {}
        for i = 1, #calls do
            local good, v = pcall(calls[i][2])
            if good then got[calls[i][1]] = v else missing[#missing + 1] = calls[i][1] end
        end
        if #missing > 0 then return "the game does not have: " .. table.concat(missing, ", ") end
        return true, #calls .. " calls; this pistol: hit chance " .. tostring(got.getHitChance) .. ", heard to " .. tostring(got.getSoundRadius) .. " tiles, takes " ..
            tostring(got["getAmmoType():getItemKey"]) .. " in " .. tostring(got.getMagazineType) .. " (" .. tostring(got.getMaxAmmo) .. "), reloads as \"" ..
            tostring(got.getWeaponReloadType) .. "\", aiming time " .. tostring(got.getAimingTime) .. ", recoil " .. tostring(got.getRecoilDelay)
    end)
    step(Store.fullName(rec) .. "'s own arms, gun and nerve can be read", function()
        local ap, lp = Health.armPain(rec), Health.legPain(rec)
        local e = Gun.has(rec)
        local gunText, drawText = "no gun", ""
        if e ~= nil then
            local ready, spare = Gun.stock(rec, e)
            gunText = tostring(e.d) .. " with " .. ready .. " round(s) ready and " .. spare .. " more"
            local q = Gun.inputs(body, rec, st, HN.now(), e, Gun.AIM_AT, 0, false)
            q.other = Pressure.hurt(rec)
            local at = Gun.drawAt(q)
            drawText = at ~= nil and (", so here and now, with " .. q.quietName .. ", the gun comes out at about " .. at .. " after them")
                or (", and here and now no number up to " .. Gun.DRAW_MAX .. " would bring the gun out")
        end
        return true, "arm pain " .. two(ap) .. ": blows at " .. two(Health.painFactor(ap)) .. " of their strength, swings at " .. two(Health.armSpeed(rec)) ..
            " of their speed; leg pain " .. two(lp) .. ": stomps at " .. two(Health.painFactor(lp)) .. "; " .. gunText .. "; nerve " .. two(Gun.nerve(rec)) ..
            " zombies' worth" .. drawText
    end)
    lines[#lines + 1] = "COMBAT TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

function Gun.reset(st)
    st.gun, st.aimAt, st.aimFrom, st.needRack, st.clickAt = nil, nil, nil, nil, nil
    st.gunAt, st.gunQuiet, st.gunQuietName, st.gunBusyAt, st.shotAt, st.gunLoaded = nil, nil, nil, nil, nil, nil
    st.gunWalk = nil -- (v0.2.84: a new body has none of the old one's switches)
end

return Gun
