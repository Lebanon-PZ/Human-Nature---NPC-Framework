-- Human Nature: fighting (v0.2.0, combat-plan.md stage 1, first build).
--
-- Joe (2026-12-20): "Now begins 0.2 versioning. we are starting with combat ... the aim
-- is still vanilla when possible or IRL logic".
--
-- This first build is the proof the whole plan rests on, and the engine every later
-- attack will use: a survivor shoves a zombie, and the push itself is the GAME'S OWN
-- hit, with our body as the one who hit. Nothing decides to shove yet (that is the next
-- build, once Joe has seen this one work): only the "Hit test" button starts one.
--
-- The game's rules, read from the 42.23 jar (combat-facts.md has all of it):
--  * IsoZombie.Hit(weapon, wielder, damage, ignoreDamage, modDelta) takes any
--    character as the wielder, not only a player. It pushes the zombie back, staggers
--    it or plays a hit reaction, knocks it down when the wielder's "critical hit" flag
--    is set (IsoZombie.hitConsequences: setKnockedDown(wielder.isCriticalHit() ...)),
--    takes health off unless ignoreDamage, kills at 0 and leaves the corpse. It also
--    makes a noise of 5 tiles at the wielder, and makes the wielder the zombie's target.
--  * A shove is the weapon "BareHands": reach 1.1 tiles, no damage (ignoreDamage, and
--    the push 1.5 times: IsoGameCharacter.Hit does both for a shoving player), up to 3
--    zombies with something in hand and 1 with empty hands.
--  * Knocked down by a shove (CombatManager.isCriticalHit, the shove branch): chance in
--    100 = 35 - 5 x Endurance moodle - 5 x Heavy Load - 1.3 x Panic moodle + 2 x
--    Strength, + 5 from behind. (No Heavy Load yet: survivors carry nothing.)
--  * The push (processHitDamage): damage x modDelta / 2.7 for a shove x the Strength
--    table, at most 1. The / 2.7 is only applied for a player, and Strength is read off
--    the wielder's own skill, which a zombie body doesn't have (it reads as level 0:
--    0.75). So we put both into the number we hand over (Fight.shoveDamage).
--  * Damage before that (CombatManager.getDamage, getHitDamage): BareHands 0.2 to 0.4,
--    x the Strength table, x 2 for the first one hit.
--  * The player's shove move: Bob_Shove at speed 0.8, the hit at 15% of it
--    (AnimSets/player/shove/ShoveDefault.xml), the voice clip "MeleeShove".
--  * Breath (CombatManager.processWeaponEndurance, applyMeleeEnduranceLoss): a swing
--    costs max(weight, 1) x 0.18 x Fitness share x EnduranceMod (1.7) x 0.3 x 0.04;
--    each one hit, the same with 0.28. Fitness share 0 to 10: 1, 0.95, 0.92, 0.89,
--    0.87, 0.85, 0.83, 0.81, 0.79, 0.77, 0.75. Asthmatic x 1.2.
--  * XP: +2 Strength for each one shoved (IsoGameCharacter.Hit).
--  * The game's own bite breaks on a zombie body (AttackState reads moodles and casts
--    to a player), and a zombie we hit takes our body as its target. So every body is
--    flagged "zombies don't attack this one" (HN_Body.quiet, setZombiesDontAttack):
--    IsoZombie.getShouldAttack then never lets the attack start.
--
-- How a swing goes (the same four steps the stomp and weapons will use):
--  1. Start (Fight.shove): only while the game leaves the body alone (standing or
--     walking, not down, not already swinging). They turn to the zombie, and HNShove
--     makes our rules idle/HN_HumanShove.xml and pathfind/HN_HumanShoveWalk.xml play
--     the player's move.
--  2. The moment of impact: the rule sets HNShoveHit at 15%, as the player's does. A
--     clock stands behind it (Fight.HIT_MS): no event by then, and the hit lands anyway.
--  3. Who: the zombie they started on, if it is still there, alive, on its feet, on
--     their floor and within reach (Fight.REACH).
--  4. The hit: the game's own (above), then the costs.
--  The swing ends when the rule clears HNShove, or after Fight.END_MS whatever happens.
--
-- (v0.2.0, second build; Joe's Hit test passed in game: the shove landed on the move's
-- own hit event 126 ms in, the zombie staggered, then came back at the survivor and
-- stood at 0.6 tiles without biting.) Now they shove by themselves, Fight.react:
--  * Baseline, one ordinary person with empty hands (combat-plan.md piece 6): they
--    still leave, as before. But a zombie that is after them and gets within arm's
--    reach is shoved off, as a player does to get away. That covers cornered too:
--    cornered is when the zombie reaches them.
--  * Only a zombie that is after them (the game has them as its target, or it sits in
--    our chase list for them), standing, on their floor, within Fight.START_REACH,
--    nothing between (the game's line check, asked once, right before the shove).
--    That is one they know of: a zombie that close with a clear line is felt, from
--    any side (HN_Flee's felt range is 3.5 tiles).
--  * (v0.2.3, Joe's Shove test: "ehh still didnt work". She felt the zombie and was
--    given the order to sprint in the same moment; the shove check came a quarter
--    second later and she was already out of reach.) The shove comes first: the check
--    also runs right before each look for zombies (HN_Runtime's flee job), and a walk
--    order given while a shove is in the air is kept and carried out when the shove
--    is done (Walk.swingHook), as for someone who is down.
--  * A zombie that hasn't noticed them is left alone, however close: a shove would
--    only wake it.
--  * After a shove they rest Fight.REST_MS before the next (the game's shove sets a
--    short delay at the end of the move; its unit isn't known yet, so this number is
--    ours until it is). Fight.rest is the hook for traits.
--
-- Call rate: Fight.react is the "fight.react" job, every 250 ms of game time per
-- survivor with a body, staggered with the others, and once more before each look for
-- zombies (once a second). With no zombies about: one compare. Otherwise plain math
-- over the shared zombie scan (no game calls, 3 reads of their own place) to find any
-- within 2.5 tiles, then 3 reads per such zombie, and one line check before a shove. 4 times a second because a zombie crosses its last tile in about
-- half a second: once a second would shove at where it was.
-- Fight.onTick runs every frame from the mod's one OnTick hook, and is one
-- compare (Fight.count) unless a swing is in the air. While one is (a second or so per
-- shove): a clock read and one or two animation-variable reads a frame for that
-- survivor. It has to be every frame: the moment of impact is a single frame of the
-- move, and a look 4 times a second would land the push a quarter second late. The hit
-- itself: one game call and plain math, once per shove.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Breath = require "HumanNature/HN_Breath"
local Panic = require "HumanNature/HN_Panic"
local Flee = require "HumanNature/HN_Flee"
local Voice = require "HumanNature/HN_Voice"
local Chase = require "HumanNature/HN_Chase"
local Grey = require "HumanNature/HN_Grey" -- (v0.2.39: blurred lines)
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Bump = require "HumanNature/HN_Bump"
local Carry = require "HumanNature/HN_Carry"
local Body = require "HumanNature/HN_Body"

local Fight = {}
HN.Fight = Fight

Fight.SHOVE_VAR = "HNShove"        -- true = the shove move plays (our two rule files)
Fight.SHOVE_HIT_VAR = "HNShoveHit" -- set by the rule at the moment of impact
Fight.REACH = 1.1                  -- BareHands MaxRange, tiles
Fight.REACH_SLACK = 0.3            -- the game measures to the nearest bone, we to the middle
Fight.HIT_MS = 600                 -- no hit event by then: the hit lands on the clock
Fight.END_MS = 2500                -- a swing never lasts longer than this
Fight.SHOVE_MIN, Fight.SHOVE_MAX = 0.2, 0.4 -- BareHands damage
Fight.SHOVE_MOD = 1.5              -- a shove pushes half again as hard
Fight.SHOVE_DIV = 2.7              -- ... and its damage counts for this much less in the push
Fight.BODY_STRENGTH = 0.75         -- the Strength share the game reads off a zombie body (level 0)
Fight.START_REACH = 1.2            -- a shove starts when the zombie's middle is this near
Fight.LOOK_R = 2.5                 -- zombies this near in the shared scan get their place read afresh
Fight.REST_MS = 350                -- between the end of one shove and the next
Fight.KNOCK = 35                   -- knocked down by a shove: the base chance in 100
Fight.XP_SHOVE = 2                 -- Strength XP per one shoved
Fight.STRENGTH = { [0] = 0.75, 0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.15, 1.2, 1.25 }
Fight.FITNESS = { [0] = 1, 0.95, 0.92, 0.89, 0.87, 0.85, 0.83, 0.81, 0.79, 0.77, 0.75 }
-- the states in which the game leaves a body alone, so a swing may start
Fight.FREE = { ZombieIdleState = true, WalkTowardState = true, PathFindState = true }
-- the states that show a zombie took the push
Fight.PUSHED = { StaggerBackState = true, ZombieFallDownState = true, ZombieOnGroundState = true,
                 ZombieHitReactionState = true, ZombieGetUpState = true }

-- (v0.2.10) a weapon in hand: see "A weapon in hand" further down
Fight.REACTION_VAR = "ZombieHitReaction" -- the game reads the hit zombie's reaction off the one who swings
Fight.SWING_VARS = { ["1handed"] = "HNSwing1H", ["2handed"] = "HNSwing2H", heavy = "HNSwingHeavy",
    knife = "HNSwingKnife", spear = "HNSwingSpear" } -- true = that swing plays (our rules HN_HumanSwing*.xml)
Fight.SWING_HIT_VAR = "HNSwingHit" -- set by the rule at the moment of impact (25% of the move)
Fight.SWING_HIT_MS = 700           -- no hit event by then: the blow lands on the clock
Fight.SWING_END_MS = 3000          -- a swing never lasts longer than this
Fight.REST_BIG_MS = 525            -- after a one-handed, two-handed or heavy swing (the game's 12 for a shove's 8)
Fight.SKILL_DMG = { Blunt = true, Axe = true, Spear = true } -- skills that add damage and reach
Fight.TIRED = { [0] = 1, 0.5, 0.2, 0.1, 0.05 } -- damage by Endurance moodle, and again by Tired
Fight.BODY_LEVEL = 0.3             -- the game multiplies a hit by 0.3 + 0.1 x weapon level, read off the body: 0.3
Fight.NOT_PLAYER = 1.5             -- ... by this for a target that is not a player
Fight.GLOBAL = 0.15                -- ... and all melee damage by this
Fight.KEEP = 2                     -- weapons a careful person carries at most
Fight.BETTER = 1.25                -- a second one is worth taking if its top damage is this much more
Fight.WORTH = 0.6                  -- top damage under this is not a weapon worth picking up (a fork, a pen)

-- (v0.2.17) the stomp: see "The stomp" further down
Fight.STOMP_VAR = "HNStomp"        -- true = the stomp plays (our rules HN_HumanStomp*.xml)
Fight.STOMP_HIT_VAR = "HNStompHit" -- set by the rule at the moment of impact (33% of the move)
Fight.STOMP_HIT_MS = 700           -- no hit event by then: the stomp lands on the clock
Fight.STOMP_END_MS = 2500          -- a stomp never lasts longer than this
Fight.STOMP_REST_MS = 220          -- after a stomp (the game's 5 for a shove's 8)
Fight.STOMP_MIN, Fight.STOMP_MAX = 0.7, 1.0 -- the game's roll for a stomp
Fight.STOMP_STRENGTH = 0.2         -- ... plus this for each level of Strength
Fight.STOMP_BAREFOOT = 0.5         -- ... times this with no shoes on (else the shoes' own stomp power)
Fight.STOMP_HEAD_IN = 2            -- the game's own rule for a character that is not a player: 1 in 2 lands on the head
Fight.STOMP_HEAD = 3               -- ... and a head hit on a floored zombie counts three times
Fight.STOMP_START = 1.0            -- a stomp starts when the floored zombie's middle is this near
Fight.STOMP_CLEAR = 2.5            -- no zombie on its feet this near, or they do not look at their feet
Fight.FLOORED_MS = 8000            -- how long "the one I knocked down" is remembered while it is not on the floor
Fight.FINISH_HOLD_MS = 1500        -- finishing one off holds a flight back this long after the last look
Fight.FINISH_ASK_MS = 1000         -- "may I finish it?" is asked afresh this often
Fight.FINISH_GO_MS = 1000          -- one walk order toward it this often at most
Fight.FINISH_R = 4                 -- the one they knocked down themselves is gone to from this far (a shove sends it 2 to 3 tiles)
Fight.WAY_MS = 1000                -- "is anything between us" is asked afresh this often

-- (v0.2.20) the fighting walk: see "The fighting walk" further down
Fight.BACK_GAP = 0.8               -- after a blow they step back if it is within the weapon's reach plus this
Fight.BACK_STEP = 2.5              -- the walk order is to a spot this far behind them (our walk calls it arrived within a tile of it)
Fight.BACK_ROOM = 4                -- ways on from the spot they would end on (of 8): fewer is a corner or a dead end

Fight.count = 0   -- swings in the air (the every-frame check is this one compare)
local swings = {} -- record id -> the swing: { body, rec, st, target, t, hit, ... }
Fight.swings = swings
Fight.last = nil  -- the last swing that landed or missed, for tests: { id, hit, why, knock, byClock }
Fight.roll = function() return ZombRand(10000) / 10000 end -- tests put their own in

local hands = nil
-- The game's bare-hands "weapon", made once.
function Fight.hands()
    if hands == nil then hands = instanceItem("Base.BareHands") end
    return hands
end

local function strengthShare(rec)
    return Fight.STRENGTH[Skills.level(rec, "Strength")] or 1
end

-- The damage number handed to the game for a shove: the game's own sum for a player
-- (BareHands damage x Strength x 2 for the first one hit), with the two things the
-- game leaves out for a body that isn't a player put in (see the header).
function Fight.shoveDamage(rec, r)
    local s = strengthShare(rec)
    local base = Fight.SHOVE_MIN + (Fight.SHOVE_MAX - Fight.SHOVE_MIN) * (r or Fight.roll)()
    -- (v0.2.73) arm pain weakens it, as any blow (HN_Health: the game's rule)
    return base * s * 2 * (s / Fight.BODY_STRENGTH) / Fight.SHOVE_DIV * Health.painFactor(Health.armPain(rec))
end

-- The chance in 100 that a shove knocks the zombie down. The one hook for traits.
function Fight.knockChance(rec, st, behind)
    local c = Fight.KNOCK - 5 * (st.breathLv or 0) - 1.3 * Panic.level(st) + 2 * Skills.level(rec, "Strength")
    if behind then c = c + 5 end
    return c
end

-- What a shove costs in breath: (the swing, each one hit). The one hook for traits.
function Fight.shoveBreath(rec)
    local f = (Fight.FITNESS[Skills.level(rec, "Fitness")] or 1) * 1.7 * 0.3 * 0.04
    if Traits.has(rec, "base:asthmatic") then f = f * 1.2 end
    return 0.18 * f, 0.28 * f
end

-- May a swing start? The game must be leaving the body alone.
function Fight.free(body, st, id)
    if st.down ~= nil or st.asleep or swings[id] ~= nil then return false end
    return Fight.FREE[tostring(body:getCurrentStateName())] == true
end

-- Is this zombie still one to hit, and in reach? Returns true, or false and why.
function Fight.inReach(body, z, weaponReach)
    if z == nil or z:isDead() or z:getCurrentSquare() == nil then return false, "it is gone" end
    if z:isOnFloor() then return false, "it is on the floor" end
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) then return false, "it is on another floor" end
    local reach = (weaponReach or Fight.REACH) + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > reach * reach then return false, "it is out of reach" end
    return true
end

-- Start a shove at this zombie. Returns true, or false and why not.
-- (v0.2.43) led = tiles it is expected to come nearer before the shove lands (nil: none):
-- it may be that much out of reach now. At the moment of the blow reach is what it was.
function Fight.shove(body, rec, st, z, led)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local ok, why = Fight.inReach(body, z, led ~= nil and (Fight.REACH + led) or nil)
    if not ok then return false, why end
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.REACTION_VAR, "") -- (v0.2.10: a weapon swing before this one left its own)
    body:setVariable(Fight.SHOVE_HIT_VAR, false)
    body:setVariable(Fight.SHOVE_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false,
        onVar = Fight.SHOVE_VAR, hitVar = Fight.SHOVE_HIT_VAR, hitMs = Fight.HIT_MS, endMs = Fight.END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeShove")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " shoves a zombie")
    return true
end

-- (after v0.2.39, Joe, Dec 22: "dont vary the blows; only when exhausted should it slow
-- down") The pause between blows was one fixed number however out of breath they
-- were. Now it is longer for each level out of breath (0 to 4): worn out, 1.6 times
-- the pause. Nothing else changes it: not who they are, not the moment, not being
-- sleepy. Someone with their breath rests exactly what they always did, the same as
-- everyone else. The swing itself is not slowed for being out of breath (see "Not yet"
-- further down), so this is counted once.
Fight.AXEMAN = 0.8                  -- (v0.2.90) an axe man's pause between blows with an axe
Fight.REST_BREATH = 0.15           -- the pause is this much longer for each level out of breath

-- How long they rest after a swing (game ms): the game's own delay is 8 after a shove,
-- a knife or a spear, 12 after the bigger swings and 5 after a stomp; longer when out
-- of breath (above). The one hook for traits.
-- s = the swing that ended. st = their walk state; without it the plain pause is given.
-- Call rate: once per blow, when it ends: one table read and one multiplication; no
-- game calls.
function Fight.rest(rec, s, st)
    local ms = Fight.REST_MS
    if s ~= nil and s.stomp then
        ms = Fight.STOMP_REST_MS
    else
        local kind = s ~= nil and s.w ~= nil and s.w.kind or nil
        if kind == "1handed" or kind == "2handed" or kind == "heavy" then ms = Fight.REST_BIG_MS end
        -- (v0.2.73) hurt arms swing slower (HN_Health: the game's rule): a longer pause
        ms = ms / Health.armSpeed(rec)
        -- (v0.2.90) an axe man (lumberjacks) swings an axe a quarter faster than anyone
        -- else does (IsoGameCharacter.getChopTreeSpeed, in the game's swing speed)
        if s ~= nil and s.w ~= nil and s.w.perk == "Axe" and Traits.has(rec, "base:axeman") then ms = ms * Fight.AXEMAN end
    end
    if st == nil then return ms end
    return ms * (1 + Fight.REST_BREATH * (st.breathLv or 0))
end

-- Is this zombie after this survivor? The game's own target, or our chase list.
function Fight.after(z, body, id)
    -- (v0.2.31) the list first: a table read, and the answer for nearly all of them
    return Chase.chasing(z) == id or z:getTarget() == body
end
-- (v0.3.4) HN_Ask widens Fight.after: those a friend was called to fight. This one stays as it is:
-- who may bite them, and whose death saved them.
Fight.onto = Fight.after
-- (v0.2.31) leaving, they ask this of the zombies they know of (see HN_Flee: followed)
Flee.afterHook = Fight.after

-- (v0.2.43, Joe's Runner test: "the zombie collided with the npc before either attack,
-- giving the look of a bug or glitch"; v0.2.44, Joe: "doesnt really work that well")
-- Timing the blow to one that is coming fast.
-- A blow used to start only once the zombie was already in reach. A shove lands about a
-- third of a second after it starts and a swing about a seventh (measured in Joe's
-- console: 19 and 8 frames), and a runner covers a tile in a third of a second, so it
-- was on them before the shove landed.
-- v0.2.43 started the blow early, but by the wrong clock (0.6 and 0.7 s, the fallbacks
-- for when the animation never says "hit"), at one of four looks a second, a runner's
-- tile apart: in game the shove swung at air, and the runner got round behind them.
-- Now, standing their ground:
--  * each look (4 a second) they note how fast the nearest one after them is closing:
--    its distance now against the look before. Under Fight.LEAD_MIN tiles a second (any
--    shambler) nothing changes; over Fight.LEAD_MAX is a jump in the list, not a pace.
--  * the blow should LAND with the zombie at their reach. So it must START with the
--    zombie that much further off: reach + closing speed x the time this kind of blow
--    takes to land (Fight.leadMs, kept up to date from every blow that lands by its
--    animation).
--  * if that moment has come: now. If it comes before the next look could catch it
--    (within Fight.LEAD_ARM_MS): they are "set" for it, and for that fraction of a
--    second the zombie's distance is read every frame, so the blow leaves on time.
-- At the moment of the blow reach is what it always was: one that stops short is
-- missed.
--  * nothing about its pace is assumed: it is measured from where the zombie really
--    was and is, at the looks and then, once set, from the frames.
-- Call rate: the pace is one square root per fight look while standing their ground,
-- and that look reaches Fight.LEAD_R tiles (2.5 otherwise). Being set: 4 game calls, a
-- square root and a compare a frame, for one survivor and one zombie, for at most Fight.LEAD_ARM_MS plus
-- a margin: it has to be per frame, a look every quarter second is a runner's tile.
-- SHELVED (Joe, Dec 22, after v0.2.43 failed his Runner test and before v0.2.44 was
-- tried: "shelve it for now lets move on"). Switched off: with this false nothing below
-- runs and a blow starts only with the zombie in reach, as up to v0.2.42. The code and
-- its checks stay. Do not switch it on or work on it again unless he asks.
Fight.LEAD_ON = false
Fight.LEAD_R = 4.5
Fight.LEAD_MIN = 1
Fight.LEAD_MAX = 8
Fight.LEAD_OLD_MS = 600 -- the look before must be this fresh for the two to make a pace
Fight.LEAD_ARM_MS = 300 -- the moment to start comes within this: set for it, watched each frame
Fight.LEAD_HOLD_MS = 600 -- set for no longer than this (it turned away, it stopped)
Fight.LEAD_RE_MS = 80   -- (Joe: "its because your assuming a certian speed, shouldnt") set, its pace is measured again from the frames once this much time has passed
Fight.leadMs = { shove = 320, swing = 140 } -- how long each takes to land; learned from real blows
local arms = {} -- record id -> { body, rec, st, z, d2, reach, shove, untilMs }: set for a blow
Fight.arms = arms

-- (v0.2.44) A blow landed by its own animation: that is how long this kind takes.
local function leadLearn(kind, s, byClock)
    if byClock then return end
    local ms = s.hitAt - s.t
    if ms < 50 or ms > 900 then return end
    Fight.leadMs[kind] = Fight.leadMs[kind] * 0.7 + ms * 0.3
end

local function disarm(id)
    if arms[id] ~= nil then
        arms[id] = nil
        Fight.count = Fight.count - 1
    end
end

-- Is a shove the way to meet this one (not the weapon)? Empty hands; or one to be put
-- on the floor first by someone whose shove is the likelier to do it.
local function shoveIt(rec, st, h, z, now)
    if h == nil then return true end
    return Fight.shoveFirst ~= nil and HN.tryOnce("fight.shoveFirst", Fight.shoveFirst, rec, st, z, now) == true
        and Grey.over(rec, st, "fight.floor", Fight.knockChance(rec, st, false) - Fight.critChance(rec, st, h, false), Fight.FLOOR_GREY, now)
end

-- Four times a second per survivor (see the header): shove a zombie that is after
-- them and within arm's reach. Returns true when a shove started.
function Fight.react(body, rec, st, now)
    -- (v0.2.17) done finishing one off: one compare for everyone else
    if st.finishing and not st.swinging and now >= (st.finishUntil or 0) then Fight.finishEnd(body, rec, st) end
    -- (v0.2.20) the fighting walk: their stance, and a step back that has arrived. Two
    -- compares for anyone not in a fight.
    if st.stand or st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return false end
    -- (v0.2.20) between blows someone standing their ground may step back; nobody else does anything
    local resting = st.fightRestAt ~= nil and now < st.fightRestAt
    if resting and not st.stand then return false end
    if st.swinging or st.down ~= nil or st.asleep then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, reach2 = Fight.LOOK_R * Fight.LOOK_R, Fight.START_REACH * Fight.START_REACH
    -- (v0.2.10) with a weapon in hand they hit it from the weapon's reach
    local h = Fight.weapon(rec.id, body)
    -- (v0.2.71) a gun in hand is not swung: one in arm's reach is shoved, as a player
    -- does with a gun up; the shooting is HN_Gun's (Gun.think)
    if h ~= nil and h.gun then h = nil end
    if h ~= nil then
        local wr = Fight.reach(rec, h)
        if wr * wr > reach2 then reach2 = wr * wr end
    end
    local best, bestD = nil, nil
    -- (v0.2.17) one on the floor that is theirs to finish, and is any other on its feet close by
    local floorZ, floorD, clear, mine = nil, nil, true, st.floored
    if mine ~= nil and not st.finishing and now - mine.at > Fight.FLOORED_MS then
        st.floored, mine = nil, nil -- it got up long ago: no longer "the one I knocked down"
    end
    local clear2 = Fight.STOMP_CLEAR * Fight.STOMP_CLEAR
    local nearZ, nearD = nil, nil -- (v0.2.20) the nearest one on its feet that is after them
    local nextZ, nextD, afterN = nil, nil, 0 -- (v0.2.40) the next nearest in reach; how many are after them
    -- (v0.2.43) standing their ground they watch one coming from a little further off
    local scan2 = look2
    if Fight.LEAD_ON and st.stand and Fight.LEAD_R * Fight.LEAD_R > scan2 then scan2 = Fight.LEAD_R * Fight.LEAD_R end
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= scan2 then
            local zom = zo[i]
            -- the scan can be a second old: where is it now, and is it still one to shove
            if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                local d2 = HN.dist2(x, y, zom:getX(), zom:getY())
                -- (the one they knocked down counts as down while it is still falling)
                if zom:isOnFloor() or (mine ~= nil and mine.z == zom and zom:isKnockedDown()) then
                    if d2 <= look2 and (floorD == nil or d2 < floorD) and ((mine ~= nil and mine.z == zom) or Fight.after(zom, body, rec.id)) then
                        floorZ, floorD = zom, d2
                    end
                else
                    if d2 <= clear2 then clear = false end
                    if (d2 <= reach2 or st.stand) and Fight.after(zom, body, rec.id) then
                        afterN = afterN + 1
                        if d2 <= reach2 then
                            if bestD == nil or d2 < bestD then
                                nextZ, nextD = best, bestD
                                best, bestD = zom, d2
                            elseif nextD == nil or d2 < nextD then
                                nextZ, nextD = zom, d2
                            end
                        end
                        if nearD == nil or d2 < nearD then nearZ, nearD = zom, d2 end
                    end
                end
            end
        end
    end
    -- (v0.2.43) how fast the nearest one after them is closing, tiles a second (0: not
    -- worth leading, or nothing to go by)
    local closing = 0
    if Fight.LEAD_ON and st.stand and nearZ ~= nil then
        local d = math.sqrt(nearD)
        if st.clZ == nearZ and st.clAt ~= nil and now > st.clAt and now - st.clAt <= Fight.LEAD_OLD_MS then
            local c = (st.clD - d) * 1000 / (now - st.clAt)
            if c >= Fight.LEAD_MIN and c <= Fight.LEAD_MAX then closing = c end
        end
        st.clZ, st.clD, st.clAt = nearZ, d, now
    else
        st.clZ = nil
    end
    if resting then
        -- between blows: a step back from the one that is coming, weapon up
        if nearZ ~= nil then Fight.backOff(body, rec, st, nearZ, nearD, now, h, afterN - 1) end
        return false
    end
    -- (v0.2.44) none in reach yet, but one is coming fast: the blow must leave while it is
    -- still out of reach, to land as it arrives (see the header above Fight.leadMs)
    if best == nil and closing > 0 and not st.finishing and arms[rec.id] == nil
            and Fight.free(body, st, rec.id) and body:CanSee(nearZ) == true then
        local shove = shoveIt(rec, st, h, nearZ, now)
        local reach, ms = Fight.REACH, Fight.leadMs.shove
        if not shove then reach, ms = Fight.reach(rec, h), Fight.leadMs.swing end
        local startD = reach + closing * ms / 1000
        local waitMs = (st.clD - startD) * 1000 / closing
        if waitMs <= 0 then
            local led = st.clD - reach
            if led < 0 then led = 0 end
            if shove then return Fight.shove(body, rec, st, nearZ, led) == true end
            return Fight.swing(body, rec, st, nearZ, led) == true
        elseif waitMs <= Fight.LEAD_ARM_MS then
            arms[rec.id] = { body = body, rec = rec, st = st, z = nearZ, startD = startD, reach = reach, shove = shove,
                d0 = st.clD, t0 = HN.now(), untilMs = HN.now() + Fight.LEAD_HOLD_MS }
            Fight.count = Fight.count + 1
            return false
        end
    end
    if best == nil then
        -- (v0.2.19) the one they knocked down may lie further off than the 2.5 tiles looked
        -- over above: a shove sends it back 2 to 3 tiles. Only for someone with such a
        -- zombie: 3 or 4 game calls.
        if floorZ == nil and mine ~= nil and clear then
            local zom = mine.z
            if not zom:isDead() and zom:getCurrentSquare() ~= nil and math.floor(zom:getZ()) == z
                    and (zom:isOnFloor() or zom:isKnockedDown()) then
                local d2 = HN.dist2(x, y, zom:getX(), zom:getY())
                if d2 <= Fight.FINISH_R * Fight.FINISH_R then floorZ, floorD = zom, d2 end
            end
        end
        if floorZ ~= nil and clear then return Fight.finishOff(body, rec, st, floorZ, floorD, now) end
        return false
    end
    if not Fight.free(body, st, rec.id) then return false end
    -- (v0.2.40) two in reach: not always the nearer one
    if nextZ ~= nil then best, bestD = Fight.pick(rec, st, best, bestD, nextZ, nextD) end
    if body:CanSee(best) ~= true then return false end
    st.fightSeenAt = now -- (for the Shove test: when it was first in reach)
    -- (v0.2.10) the weapon, unless the zombie is nearer than its shortest reach: then a
    -- shove, as for a player
    if h ~= nil then
        local minR = h.item:getMinRange()
        -- (v0.2.38) a fast one, in a shove's reach: on the floor first, where it is hit or
        -- stamped on, if a shove is likelier to put it there than this weapon is
        local floorIt = bestD <= Fight.START_REACH * Fight.START_REACH and shoveIt(rec, st, h, best, now)
        if bestD >= minR * minR and not floorIt then return Fight.swing(body, rec, st, best) == true end
    end
    if bestD > Fight.START_REACH * Fight.START_REACH then return false end
    return Fight.shove(body, rec, st, best) == true
end

-- (v0.2.40, grey) Which of two zombies in reach they go for. It was always the nearer by
-- however little. Now the one they hit last counts as Fight.PICK_SAME tiles nearer (they
-- finish what they started), and two that are within their own line of each other
-- (Fight.PICK_GREY tiles either way, a new moment each blow) may go either way.
-- a, b = the nearest and the next (a2, b2 their squared distances). The hook for traits.
-- Call rate: once per blow, only with two or more in reach: two square roots and one
-- seeded roll.
Fight.PICK_GREY = 0.35
Fight.PICK_SAME = 0.25
function Fight.pick(rec, st, a, a2, b, b2)
    local da, db = math.sqrt(a2), math.sqrt(b2)
    if st.lastHit == a then da = da - Fight.PICK_SAME elseif st.lastHit == b then db = db - Fight.PICK_SAME end
    st.pickN = (st.pickN or 0) + 1
    if db - da < Grey.once(rec, st, "fight.pick", Fight.PICK_GREY, st.pickN) then return b, b2 end
    return a, a2
end


-- (v0.2.24) For the Kite and Wall tests only: this zombie is hit but never knocked down.
Fight.noKnock = nil

-- (v0.2.35) Set by HN_SizeUp: fn(rec, st, zombie, lost, dead, now), told at the moment a
-- weapon blow or a stomp of theirs lands: the health it took off, and whether it killed.
Fight.onBlow = nil
-- (v0.2.38, stage Z3) Set by HN_SizeUp: fn(rec, st, zombie, now) -> true when this one is
-- fast enough that it should be put on the floor first. Then, armed, they shove it
-- instead of swinging, if a shove is the likelier of the two to put it down.
Fight.shoveFirst = nil
Fight.FLOOR_GREY = 8 -- (v0.2.39) "is a shove likelier to floor it than my weapon": chances in 100 either side
local function blowTold(rec, st, z, last, now)
    st.lastHit = nil -- (v0.2.40) the one they hit last, while it lives: see Fight.pick
    if not last.dead then st.lastHit = z end
    if Fight.onBlow == nil then return end
    local lost = last.lost
    if last.dead then lost = last.before end
    HN.tryOnce("fight.onBlow", Fight.onBlow, rec, st, z, lost, last.dead, now)
end

local landWeapon -- (v0.2.10, further down)
local landStomp  -- (v0.2.17, further down)
local landPerson -- (v0.2.48, further down)
local landShovePerson -- (v0.2.63, further down)

-- The moment of impact.
local function land(id, s, byClock)
    if s.onLand ~= nil then
        -- (v0.2.81) a move with its own middle (a weapon put away or taken out)
        s.hit = true
        s.hitAt = HN.now()
        HN.tryOnce("fight.moveLand", s.onLand, id, s, byClock)
        return
    end
    if s.shot then
        -- (v0.2.70) a shot: HN_Gun's to work out (Fight.onShot)
        s.hit = true
        s.hitAt = HN.now()
        if Fight.onShot ~= nil then HN.tryOnce("fight.onShot", Fight.onShot, id, s, byClock) end
        return
    end
    if s.personShove then return landShovePerson(id, s, byClock) end
    if s.person then return landPerson(id, s, byClock) end
    if s.stomp then return landStomp(id, s, byClock) end
    if s.w ~= nil then return landWeapon(id, s, byClock) end
    s.hit = true
    s.hitAt = HN.now()
    leadLearn("shove", s, byClock) -- (v0.2.44)
    local body, rec, st, z = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t }
    Fight.last = last
    local ok, why = Fight.inReach(body, z)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s shove meets nothing: " .. why)
        return
    end
    -- from behind: the zombie has its back to them
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local knock = Fight.roll() * 100 < Fight.knockChance(rec, st, behind) and z ~= Fight.noKnock
    body:setCriticalHit(knock)
    z:Hit(Fight.hands(), body, Fight.shoveDamage(rec), true, Fight.SHOVE_MOD)
    HN.tryOnce("chase.afterHit", Chase.afterHit, z) -- (v0.2.124)
    body:setCriticalHit(false)
    last.hit, last.knock, last.behind = true, knock, behind
    st.lastHit = z -- (v0.2.40)
    if knock then
        HN.news(rec, st, "floored") -- (v0.2.14: pressure)
        st.floored = { z = z, at = s.hitAt } -- (v0.2.17: theirs to finish)
    end
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each)
    Skills.gain(rec, "Strength", Fight.XP_SHOVE, "shoving")
    local how = knock and "and knocks it down" or "back"
    HN.log(name .. " shoves a zombie " .. how .. (behind and " (from behind)" or ""))
end

local function finish(id, s)
    swings[id] = nil
    Fight.count = Fight.count - 1
    s.st.fightRestAt = HN.now() + (s.restMs or Fight.rest(s.rec, s, s.st))
    s.st.swinging = nil
    -- a walk they were given mid-shove (a flight, an order): now
    local o = s.order
    if o ~= nil and s.body:getCurrentSquare() ~= nil then
        s.order = nil
        Walk.go(s.body, s.rec, s.st, o[1], o[2], o[3], o[4], o[5], o[6])
    end
    if s.body:getCurrentSquare() ~= nil then
        s.body:setVariable(s.onVar, false)
        s.body:setVariable(s.hitVar, false)
    end
    -- (v0.2.81) a move with something to do when it is over (the other half of a swap)
    if s.onEnd ~= nil then HN.tryOnce("fight.moveEnd", s.onEnd, id, s) end
end

-- Drop a swing in the air (the body is rebuilt or removed).
-- (v0.2.70) A timed move of someone else's making on the swing engine (HN_Gun: a
-- shot). o = { target, onVar, hitVar, hitMs, endMs, restMs, shot = true, w = held }.
-- Returns true, or false and why not.
Fight.onShot = nil -- fn(id, s, byClock): the moment the shot goes
Fight.pickHook = nil -- fn(rec, body) -> the pocket entry to have in hand, or nil for the best melee weapon
function Fight.startMove(body, rec, st, o)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if st.meal ~= nil then HN.Meal.stop(st) end -- (v0.2.94: the food goes, the weapon is back in the hand)
    body:setVariable(o.hitVar, false)
    body:setVariable(o.onVar, true)
    o.body, o.rec, o.st, o.t, o.hit = body, rec, st, HN.now(), false
    swings[rec.id] = o
    st.swinging = true
    Fight.count = Fight.count + 1
    return true
end

function Fight.cancel(id)
    disarm(id) -- (v0.2.44)
    local s = swings[id]
    if s ~= nil then
        s.cut = true -- (v0.2.81: a swap cut short does not go on to its other half)
        finish(id, s)
    end
end

function Fight.swinging(id) return swings[id] ~= nil end

-- A walk order while a shove is in the air: kept, the last one wins (see the header).
Walk.swingHook = function(body, rec, st, x, y, z, viaX, viaY, why)
    local s = swings[rec.id]
    if s == nil then st.swinging = nil return false end
    if s.swap then
        -- (v0.2.81) putting a weapon away is dropped the moment they have to go: the
        -- walk is not kept waiting for it, and what they hold is in their hand at once
        s.cut = true
        finish(rec.id, s)
        return false
    end
    s.order = { x, y, z, viaX, viaY, why }
    return true
end

---------------------------------------------------------------------------
-- A weapon in hand (v0.2.10, combat-plan.md stage 7)
---------------------------------------------------------------------------
-- Joe (2026-12-20): "only what they find". The best melee weapon they carry is in
-- their hand, and a zombie that comes at them is hit with it instead of shoved. They
-- still leave afterwards: standing to fight is the next stage.
-- The game's rules for a player, read from the 42.23 jar (combat-facts.md, section B):
--  * In hand: IsoGameCharacter.setPrimaryHandItem (and setSecondaryHandItem for a
--    two-handed weapon). The game then sets the body's "Weapon" variable itself
--    (1handed, 2handed, heavy, knife, spear), which picks the swing.
--  * The swing: the player's own move for that kind (Bob_Attack1Hand01_Hit,
--    Bob_AttackBat01_Hit, Bob_Attack2H_Heavy01_Hit, Bob_AttackKnife01_Hit,
--    Bob_AttackSpear02_Hit), the hit at 25% of it. Each sets "ZombieHitReaction" at
--    10%, which the game reads off the one who swings to pick the zombie's reaction.
--  * Reach: the weapon's MaxRange, x 1.2 at Blunt, Axe or Spear 7 and up. Nearer than
--    its MinRange is a shove.
--  * Damage (CombatManager.getDamage, getHitDamage): a roll between the weapon's
--    smallest and largest; x 1.1 at Blunt, Axe or Spear 3 to 6, x 1.2 from 7; x the
--    Strength share; x 0.8 Underweight, 0.6 Very Underweight, 0.4 Emaciated; x 2 for
--    the first one hit; less 0.1 x the Panic moodle over 1 (never under 0.1); then
--    x 0.5, 0.2, 0.1, 0.05 by the Endurance moodle, and again by Tired.
--  * Then the game's own hit (IsoZombie.Hit), which multiplies by: the range share
--    (distance / MaxRange x 2, or 1 when that is under 0.3), 1.5 for a target that is
--    not a player, 0.3 + 0.1 x weapon level, max(2, the weapon's critical multiplier)
--    on a critical hit, and 0.15. Two of the game's sums are for players only or read
--    a skill the body doesn't have, so they go into the number we hand over: the
--    weapon level (ours over the body's 0.3), and x 1.5 on a zombie facing away.
--  * Critical hit (IsoPlayer.calculateCritChance): the weapon's chance (100 with
--    AlwaysKnockdown) + 3 x weapon level - 5 x Endurance moodle - 5 x Heavy Load
--    - 1.3 x Panic moodle, - 6 with tough zombies, + 6 with fragile, kept between 10
--    and 90, + 5 from behind. A knife never (its critical hit is the jaw stab, not
--    built). A critical hit knocks the zombie down.
--  * Breath: the swing costs max(weight, 1) x 0.18 x Fitness share x the weapon's
--    EnduranceMod x 0.3 x 0.04 (x 0.8 at Blunt, Axe or Spear 8 and up; x 1.2
--    Asthmatic); each one hit the same with 0.28, x the damage's share of the
--    weapon's largest.
--  * Wear (InventoryItem.damageCheck): per hit, 1 in (the weapon's ConditionLowerChance
--    + Maintenance + half the weapon level) it loses a point. At 0 it is broken, and
--    it is bare hands again (or the next weapon they carry).
--  * XP (XpUpdate.lua): the weapon's skill + the damage x 0.9 (at most 3); Strength
--    + 1; Fitness + 1 when not out of breath; Maintenance + 2 on half the hits.
-- Baseline, one ordinary careful person (each a function, for traits later):
--  * They pick up a weapon they see when they have none, or a clearly better one
--    (top damage a quarter more), and carry two at most (Fight.wants). Things that
--    hardly hurt (top damage under 0.6: a fork, a pen) are left.
--  * In hand: the one with the most top damage (Fight.arm).
--  * One zombie per swing, the one they aimed at (the game's default too, unless the
--    world's multi-hit setting is on: not built).
-- Not yet: hitting a zombie on the floor, the jaw stab and the spear charge, the
-- swing's speed changing with skill and tiredness, hurt arms, zombies' own clothes
-- stopping some of a blow, the extra noise of a hit, guns.
-- Call rate: Fight.arm rides the "carry.step" job (once a game second per survivor):
-- two compares unless what they carry changed; then a look over their things and 2 to
-- 4 body calls. A swing: as a shove (one or two variable reads a frame while it is in
-- the air), and at the hit about 12 reads of the weapon and one game call.

local held = {} -- record id -> { body, ver, e, item, two, kind, perk, name }: what is in their hand (this session)
Fight.held = held

-- The weapon in their hand, or nil.
function Fight.weapon(id, body)
    local h = held[id]
    if h == nil or h.item == nil or (body ~= nil and h.body ~= body) then return nil end
    return h
end
function Fight.forgetHeld(id) held[id] = nil end

-- Which of the player's swings this weapon uses: the game's own answer when it gives
-- one (the "Weapon" variable it sets on the body), else from the weapon's script.
function Fight.swingKind(body, item, two)
    local v = tostring(body:getVariableString("Weapon"))
    if Fight.SWING_VARS[v] ~= nil then return v end
    local anim = tostring(item:getSwingAnim())
    if anim == "Stab" then return "knife" end
    if anim == "Heavy" then return "heavy" end
    if anim == "Spear" then return "spear" end
    if two then return "2handed" end
    return "1handed"
end

-- The game's own fishing code listens for "something was put in a hand"
-- (Fishing.Handler.onEquipPrimary, client/Fishing/FishingHandler.lua) and asks the one
-- holding it player:isLocal(), which only a player has. A survivor's body can't answer:
-- an error in the console for every weapon a survivor takes in hand. So that one
-- listener is wrapped, once: still called for a player, skipped for anyone else.
-- Other mods' listeners are theirs; this is the only one in the game's own files that
-- trips (ISRadioWindow.onEquip compares with the player first).
function Fight.guardEquip()
    if Fight.equipGuarded then return true end
    if Fishing == nil or Fishing.Handler == nil or Fishing.Handler.onEquipPrimary == nil then return false end
    local old = Fishing.Handler.onEquipPrimary
    local wrapped = function(player, item)
        if player ~= nil and instanceof(player, "IsoPlayer") then return old(player, item) end
    end
    Events.OnEquipPrimary.Remove(old)
    Events.OnEquipPrimary.Add(wrapped)
    Fishing.Handler.onEquipPrimary = wrapped
    Fight.equipGuarded = true
    HN.log("the game's fishing listener is now asked only about players (a survivor taking a weapon in hand made it log an error)")
    return true
end

-- (v0.2.15) Which stance and backwards walk goes with what is in their hand: "2h" for
-- a two-handed, heavy or spear weapon, "1h" for anything else and for empty hands.
-- (Spears and heavy weapons have clips of their own in the game: stage P2.) h = Fight.weapon().
function Fight.stance(h)
    if h ~= nil and (h.two or h.kind == "2handed" or h.kind == "heavy" or h.kind == "spear") then return "2h" end
    return "1h"
end

-- Put the best weapon they carry in their hand (or empty their hands). Once a game
-- second per survivor: two compares unless what they carry changed.
function Fight.arm(body, rec)
    local h = held[rec.id]
    local ver = Carry.version(rec)
    if h ~= nil and h.body == body and h.ver == ver then return h end
    -- (v0.2.70) HN_Gun says when the gun is what they want in hand (Fight.pickHook)
    local e = Fight.pickHook ~= nil and HN.tryOnce("fight.pick", Fight.pickHook, rec, body) or nil
    if e == nil then e = Carry.best(rec, function(x) return x.wd end) end
    if h ~= nil and h.body == body and h.e == e then
        h.ver = ver
        return h
    end
    local item = nil
    if e ~= nil then item = Carry.make(e) end
    if item == nil then e = nil end
    if not Fight.equipGuarded then HN.tryOnce("fight.guardEquip", Fight.guardEquip) end
    body:setPrimaryHandItem(item)
    local two = item ~= nil and item:isTwoHandWeapon() == true
    if two then body:setSecondaryHandItem(item) else body:setSecondaryHandItem(nil) end
    local had = h ~= nil and h.item ~= nil
    h = { body = body, ver = ver, e = e, item = item, two = two }
    held[rec.id] = h
    if item ~= nil then
        h.kind = Fight.swingKind(body, item, two)
        if item:isRanged() then
            -- (v0.2.70) a gun: no swing of its own; "handgun" or "rifle" for its moves
            h.gun = true
            h.kind = tostring(item:getSwingAnim()) == "Handgun" and "handgun" or "rifle"
        end
        local p = item:getPerk()
        if p ~= nil then h.perk = tostring(p:getId()) end
        h.name = tostring(e.d)
        HN.log(Store.fullName(rec) .. " has " .. h.name .. " in hand")
    elseif had then
        HN.log(Store.fullName(rec) .. " has empty hands")
    end
    return h
end

---------------------------------------------------------------------------
-- Putting a weapon away and taking one out (v0.2.81)
---------------------------------------------------------------------------
-- Joe (2026-12-24): "and weapon swap animations too if arent already done". Until now
-- the bat and the gun changed places in the hand between two frames.
-- What they hold is settled at once, as before (Fight.arm: every rule goes by that).
-- What is shown follows over two half-second moves, the ones the game plays for a
-- player (AnimSets/player/actions AttachItem_* and DetachItem_*): the old weapon goes
-- where it is carried (it leaves the hand half way through the move, as the game's own
-- event does for a player), then the new one comes out (in the hand half way through).
-- Where a weapon is carried is asked of the game: the weapon names its attachment
-- type ("Holster", "Rifle", "BigWeapon", "Knife" ...) and the game's own table of
-- carrying places (ISHotbarAttachDefinition) says which place takes that type and
-- which move goes with the place. So a weapon from another mod goes where its maker
-- said. One that names nothing we can place: a handgun to the holster, anything held
-- in two hands or any other gun to the back, the rest to the belt.
-- Nothing is shown on the body while it is put away (no bat on the back yet).
-- While the two moves run they cannot swing or shoot (they ride the swing engine, as a
-- shot does), which is what a player's hands are like while they change weapons. It is
-- only shown for someone standing still: anyone walking or getting away changes weapons
-- at once as before, and a walk order that comes half way through drops the rest.
-- Call rate: on a change of weapon only; two timed moves on the swing engine, which
-- looks at them once a tick while they run and not at all otherwise.
Fight.SWAP_ON = true
Fight.SWAP_MS = 500 -- each half: the game's clips for it are half a second long
Fight.SWAP_VAR, Fight.SWAP_HIT_VAR, Fight.SWAP_DO = "HNSwap", "HNSwapHit", "HNSwapDo"
Fight.PLACES = { ["back"] = "back", ["holster right"] = "holsterright", ["holster left"] = "holsterleft", ["belt left"] = "beltleft", ["belt right"] = "beltright" }
Fight.lastSwap = nil -- the last swap shown, for tests: { id, away, out }

-- attachment type -> the game's name for the move of the place that takes it (read once)
local carried = nil
local function carryPlaces()
    carried = {}
    local defs = ISHotbarAttachDefinition
    if defs == nil then return end
    for i = 1, #defs do
        local d = defs[i]
        if d ~= nil and d.attachments ~= nil and d.animset ~= nil then
            for kind in pairs(d.attachments) do
                if carried[kind] == nil then carried[kind] = d.animset end
            end
        end
    end
end
-- Where a held weapon is carried: "back", "holsterright", "holsterleft", "beltleft" or "beltright".
function Fight.place(h)
    if carried == nil then HN.tryOnce("fight.carryPlaces", carryPlaces) end
    local kind = nil
    pcall(function() kind = h.item:getAttachmentType() end)
    local p = kind ~= nil and carried ~= nil and Fight.PLACES[carried[kind]] or nil
    if p ~= nil then return p end
    if h.gun then return h.kind == "handgun" and "holsterright" or "back" end
    return h.two and "back" or "beltleft"
end

-- What the body shows in its hands (h: a held weapon, or nil for empty hands).
local function showHands(body, h)
    if body:getCurrentSquare() == nil then return end
    local item = h ~= nil and h.item or nil
    body:setPrimaryHandItem(item)
    body:setSecondaryHandItem(item ~= nil and h.two and item or nil)
end

-- (v0.2.94) What they hold is shown again (HN_Meal: the food is out of their hand).
function Fight.showHeld(body, id) showHands(body, held[id]) end

-- Show a change of weapon: old = what they held (or nil), and what they hold now is in
-- their hand already (Fight.arm). done(), if given, is called when it is over, or at
-- once when nothing is shown. Returns true when the moves were started.
function Fight.showSwap(body, rec, st, old, done)
    local id = rec.id
    local new = held[id]
    local hadOld, hasNew = old ~= nil and old.item ~= nil, new ~= nil and new.item ~= nil
    if not Fight.SWAP_ON or (not hadOld and not hasNew) or (hadOld and hasNew and old.e == new.e)
            or rec.goalX ~= nil or st.fleeing or not Fight.free(body, st, id) then
        if done ~= nil then done() end
        return false
    end
    local last = { id = id }
    Fight.lastSwap = last
    local function half(way, h, onLand, onEnd)
        local pose = way .. Fight.place(h)
        last[way] = pose
        body:setVariable(Fight.SWAP_DO, pose)
        local ok = Fight.startMove(body, rec, st, { swap = true, onVar = Fight.SWAP_VAR, hitVar = Fight.SWAP_HIT_VAR,
            hitMs = Fight.SWAP_MS / 2, endMs = Fight.SWAP_MS, restMs = 0, onLand = onLand, onEnd = onEnd })
        return ok
    end
    local function over()
        showHands(body, held[id])
        if done ~= nil then done() end
    end
    local function out()
        local now = held[id]
        if now == nil or now.item == nil then return over() end
        showHands(body, nil)
        if not half("out", now, function() showHands(body, held[id]) end, over) then over() end
    end
    if hadOld then
        showHands(body, old) -- (the one they are putting away is in the hand while they do it)
        if not half("away", old, function() showHands(body, nil) end, function(_, s) if s.cut then over() else out() end end) then over() end
    else
        out()
    end
    return true
end

-- How far this weapon reaches for them (tiles). The hook for traits.
function Fight.reach(rec, h)
    local r = h.item:getMaxRange()
    if Fight.SKILL_DMG[h.perk] and (Skills.level(rec, h.perk) or 0) >= 7 then r = r * 1.2 end
    return r
end

-- The damage number handed to the game for a blow with the weapon in hand (see above).
-- Returns it, and the damage before the two things put in for the body.
function Fight.weaponDamage(rec, st, h, behind, r)
    local item = h.item
    local lo, hi = item:getMinDamage(), item:getMaxDamage()
    local d = lo + (hi - lo) * (r or Fight.roll)()
    local lv = h.perk ~= nil and Skills.level(rec, h.perk) or 0
    if Fight.SKILL_DMG[h.perk] then
        if lv >= 7 then d = d * 1.2 elseif lv >= 3 then d = d * 1.1 end
    end
    d = d * strengthShare(rec)
    d = d * Health.painFactor(Health.armPain(rec)) -- (v0.2.73: arm pain over 10 divides it, the game's rule)
    if Traits.has(rec, "base:emaciated") then d = d * 0.4
    elseif Traits.has(rec, "base:very underweight") then d = d * 0.6
    elseif Traits.has(rec, "base:underweight") then d = d * 0.8 end
    d = d * 2
    local panic = Panic.level(st)
    if panic > 1 then d = d - 0.1 * panic end
    if d < 0.1 then d = 0.1 end
    d = d * (Fight.TIRED[st.breathLv or 0] or 1) * (Fight.TIRED[Needs.level(rec, "fatigue")] or 1)
    local base = d
    d = d * (Fight.BODY_LEVEL + 0.1 * Fight.weaponLevel(rec)) / Fight.BODY_LEVEL
    if behind then d = d * 1.5 end
    return d, base
end

-- The chance in 100 of a critical hit with the weapon in hand. The hook for traits.
function Fight.critChance(rec, st, h, behind)
    if h.kind == "knife" then return 0 end
    local c = h.item:getCriticalChance()
    if h.item:isAlwaysKnockdown() then c = 100 end
    c = c + 3 * Fight.weaponLevel(rec) - 5 * (st.breathLv or 0) - 5 * Carry.level(rec) - 1.3 * Panic.level(st)
    local tough = ((SandboxVars or {}).ZombieLore or {}).Toughness
    if tough == 1 then c = c - 6 elseif tough == 3 then c = c + 6 end
    if c < 10 then c = 10 end
    if c > 90 then c = 90 end
    if behind then c = c + 5 end
    return c
end

-- What a swing of this weapon costs in breath: (the swing, each one hit at full damage).
function Fight.swingBreath(rec, h)
    local w = h.item:getActualWeight()
    if w < 1 then w = 1 end
    local f = (Fight.FITNESS[Skills.level(rec, "Fitness")] or 1) * h.item:getEnduranceMod() * 0.3 * 0.04
    if Fight.SKILL_DMG[h.perk] and (Skills.level(rec, h.perk) or 0) >= 8 then f = f * 0.8 end
    if Traits.has(rec, "base:asthmatic") then f = f * 1.2 end
    return w * 0.18 * f, w * 0.28 * f
end

-- (v0.2.53) what they hold, for the flinch that goes with it (HN_Bump)
Bump.holdHook = function(rec, body)
    local h = Fight.weapon(rec.id, body)
    return h ~= nil and h.kind or nil
end

-- (v0.2.49, Joe: "sounds dont line up with what they are hitting me with") The weapon's
-- own sounds, the way the game plays them for a player: its swing sound from the one who
-- swings as the swing starts (IsoLivingCharacter: emitter.playSound(getSwingSound)), and
-- at the hit the swing sound cut short and the weapon's hit sound in its place
-- (CombatManager.playHitSound: stopSoundByName, playSoundImpl(getZombieHitSound)). The
-- game makes these on the attacker's side, and a zombie body is never the game's
-- attacker, so until now a survivor's weapon was silent.
-- Call rate: once as a swing starts and once as it lands. Sound only: zombies hear the
-- noise the game's own hit already makes, not this.
function Fight.swingSound(body, item)
    HN.tryOnce("fight.swingSound", function()
        local n = item:getSwingSound()
        if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
    end)
end
function Fight.hitSound(body, item)
    HN.tryOnce("fight.hitSound", function()
        local em = body:getEmitter()
        local sw = item:getSwingSound()
        if sw ~= nil and sw ~= "" then em:stopSoundByName(sw) end
        local n = item:getZombieHitSound()
        if n ~= nil and n ~= "" then em:playSoundImpl(n, nil) end
    end)
end

-- (v0.2.49) The skin under a blunt blow at a person. The game's wound roll gives every
-- blunt weapon a cut or a scratch; Health.breaksSkin says whether this one should
-- (HN_Health: smooth, slight, edged, spiked). When it should not, the game's hit still runs
-- (the hurt part, the pain, the flinch, clothes stopping it), and the cut or scratch it
-- left is taken off again: what stays is a bruise.
-- skinRead: each part's skin before the blow. skinMend: take off what was not there.
-- Call rate: once each per smooth or lucky blunt blow at a person; 17 parts.
local function isBlunt(item)
    return item:isOfWeaponCategory(WeaponCategory.BLUNT) or item:isOfWeaponCategory(WeaponCategory.SMALL_BLUNT)
end
local function skinRead(p)
    local parts = p:getBodyDamage():getBodyParts()
    local t = {}
    for i = 0, parts:size() - 1 do
        local q = parts:get(i)
        t[i + 1] = { sc = q:scratched(), cu = q:isCut(), bl = q:bleeding(), bt = q:getBleedingTime() }
    end
    return t
end
local function skinMend(p, before)
    local parts = p:getBodyDamage():getBodyParts()
    local n = 0
    for i = 0, parts:size() - 1 do
        local q, b = parts:get(i), before[i + 1]
        if b ~= nil then
            local mended = false
            if q:isCut() and not b.cu then
                q:setCut(false); q:setCutTime(0); mended = true
            end
            if q:scratched() and not b.sc then
                q:setScratched(false, false); q:setScratchTime(0); mended = true
            end
            if mended then
                -- clearing a wound stops the part's bleeding: put back what bled before
                q:setBleeding(b.bl == true)
                q:setBleedingTime(b.bt or 0)
                n = n + 1
            end
        end
    end
    return n
end

-- Start a swing of the weapon in hand at this zombie. Returns true, or false and why.
function Fight.swing(body, rec, st, z, led)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return false, "they hold no weapon" end
    if h.gun then return false, "they hold a gun" end -- (v0.2.70: a gun is fired, by HN_Gun, not swung)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local reach = Fight.reach(rec, h)
    local ok, why = Fight.inReach(body, z, reach + (led or 0)) -- (v0.2.43: see Fight.shove)
    if not ok then return false, why end
    local var = Fight.SWING_VARS[h.kind] or Fight.SWING_VARS["1handed"]
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.SWING_HIT_VAR, false)
    body:setVariable(var, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false, w = h, reach = reach,
        onVar = var, hitVar = Fight.SWING_HIT_VAR, hitMs = Fight.SWING_HIT_MS, endMs = Fight.SWING_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeAttack")
    Fight.swingSound(body, h.item) -- (v0.2.49)
    local cost = Fight.swingBreath(rec, h)
    Breath.set(rec, st, Breath.get(st) - cost)
    HN.dlog(Store.fullName(rec) .. " swings " .. h.name .. " at a zombie")
    return true
end

-- The weapon wears: the game's chance, a point of condition, and broken at 0.
-- Returns true when it wore, and true again when it broke.
function Fight.wear(rec, h)
    local n = h.item:getConditionLowerChance() + (Skills.level(rec, "Maintenance") or 0) + math.floor(Fight.weaponLevel(rec) / 2)
    if n < 1 then n = 1 end
    if math.floor(Fight.roll() * n) ~= 0 then return false, false end
    local c = h.item:getCondition() - 1
    h.item:setCondition(c)
    h.e.c = c
    if c > 0 then return true, false end
    Carry.drop(rec, h.e)
    HN.log(Store.fullName(rec) .. "'s " .. h.name .. " breaks")
    if h.body:getCurrentSquare() ~= nil then Fight.arm(h.body, rec) end
    return true, true
end

-- The moment of impact of a weapon swing.
landWeapon = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    leadLearn("swing", s, byClock) -- (v0.2.44)
    local body, rec, st, z, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = h.name }
    Fight.last = last
    local ok, why = Fight.inReach(body, z, s.reach)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s swing meets nothing: " .. why)
        return
    end
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local crit = Fight.roll() * 100 < Fight.critChance(rec, st, h, behind) and z ~= Fight.noKnock
    local dmg, base = Fight.weaponDamage(rec, st, h, behind)
    local del = math.sqrt(HN.dist2(body:getX(), body:getY(), zx, zy)) / item:getMaxRange() * 2
    if del < 0.3 then del = 1 end
    local before = z:getHealth()
    local times = HN.tryOnce("fight.hitTimes", Fight.hitTimes, z) or 1 -- (v0.2.17: the game's own count of hits, for the sum below)
    body:setCriticalHit(crit)
    z:Hit(item, body, dmg, false, del)
    HN.tryOnce("chase.afterHit", Chase.afterHit, z) -- (v0.2.124)
    body:setCriticalHit(false)
    Fight.hitSound(body, item) -- (v0.2.49)
    local mult = 1
    if crit then mult = math.max(2, item:getCriticalDamageMultiplier()) end
    last.hit, last.crit, last.behind, last.dmg, last.del = true, crit, behind, dmg, del
    last.before, last.lost = before, before - z:getHealth()
    last.expect = dmg * times * del * Fight.NOT_PLAYER * Fight.BODY_LEVEL * mult * Fight.GLOBAL
    last.dead = z:isDead() == true
    blowTold(rec, st, z, last, s.hitAt)
    if crit and not last.dead then st.floored = { z = z, at = s.hitAt } end -- (v0.2.17: theirs to finish)
    local _, each = Fight.swingBreath(rec, h)
    local share = base / item:getMaxDamage()
    if share > 1 then share = 1 end
    Breath.set(rec, st, Breath.get(st) - each * share)
    if h.perk ~= nil then Skills.gain(rec, h.perk, math.min(base * 0.9, 3), "fighting") end
    Skills.gain(rec, "Strength", 1, "fighting")
    if (st.breathLv or 0) == 0 then Skills.gain(rec, "Fitness", 1, "fighting") end
    if math.floor(Fight.roll() * 2) == 0 then Skills.gain(rec, "Maintenance", 2, "fighting") end
    HN.log(name .. " hits a zombie with " .. h.name .. (crit and " and knocks it down" or "") ..
        (behind and " (from behind)" or "") .. (last.dead and ": it is dead" or ""))
    -- (v0.2.14: pressure) a kill, or one put on the floor
    if last.dead then HN.news(rec, st, "kill") elseif crit then HN.news(rec, st, "floored") end
    local _, broke = Fight.wear(rec, h)
    last.broke = broke
    if broke then HN.news(rec, st, "weaponBroke") end
end

---------------------------------------------------------------------------
-- (v0.2.48, combat-plan.md piece 7, stage H1) A blow at a person
---------------------------------------------------------------------------
-- The proof this stage rests on: a survivor's weapon swing aimed at a player lands
-- through the game's own hit, player:Hit(weapon, body, damage, false, 1), the same call
-- a player's own swing ends in (combat-facts.md F1). The game then rolls the wound as
-- for another player's weapon (a random part; clothes may stop it; a scratch, a
-- laceration or a deep wound by the weapon), makes them flinch, and knocks them down on
-- the body's critical hit. The damage number does nothing to a player's health: the
-- wound roll is everything.
-- What the jar says must be kept to:
--  * never with "ignore damage" on: that branch gives the one who swings Strength XP,
--    and a zombie body has none (an exception);
--  * the body's hit-reaction name must not be "Bite": the player would play the bite
--    clips, whose events stagger or kill the one who "bit";
--  * the game does not say on this path whether the blow came from behind: we do.
-- If the game's hit throws all the same, the wound roll alone is used (what two other
-- mods use), with the flinch set by hand, and the console says which it was.
-- Nothing in play calls this yet: only the Hit-me test.
-- Call rate: on demand; the swing is timed by Fight.onTick like any other.
Fight.oursHook = nil      -- (v0.2.114) fn(body) -> the id when the one struck at is another survivor (HN_Runtime)
Fight.struckYouHook = nil -- (v0.2.114) fn(id, player): a survivor's blow has landed on you (HN_Feud)
Fight.shovedHook = nil    -- (v0.2.114) fn(id, body, behind, down, rec): a survivor shoves another (HN_Runtime)
Fight.lastStrike = nil -- the last blow at a person that landed or missed, for tests

-- Start a weapon swing at this person. Returns true, or false and why not.
function Fight.strike(body, rec, st, target)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return false, "they hold no weapon" end
    if h.gun then return false, "they hold a gun" end
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    if math.floor(target:getZ()) ~= math.floor(body:getZ()) then return false, "they are on another floor" end
    local reach = Fight.reach(rec, h)
    local r = reach + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()) > r * r then return false, "they are out of reach" end
    local var = Fight.SWING_VARS[h.kind] or Fight.SWING_VARS["1handed"]
    body:faceLocationF(target:getX(), target:getY())
    body:setVariable(Fight.SWING_HIT_VAR, false)
    body:setVariable(var, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = target, person = true, t = HN.now(), hit = false, w = h, reach = reach,
        onVar = var, hitVar = Fight.SWING_HIT_VAR, hitMs = Fight.SWING_HIT_MS, endMs = Fight.SWING_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeAttack")
    Fight.swingSound(body, h.item) -- (v0.2.49)
    local cost = Fight.swingBreath(rec, h)
    Breath.set(rec, st, Breath.get(st) - cost)
    HN.dlog(Store.fullName(rec) .. " swings " .. h.name .. " at a person")
    return true
end

-- The moment of impact of a swing at a person.
landPerson = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, p, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = h.name, person = true }
    Fight.lastStrike = last
    -- still there, and still in reach?
    if p:isDead() or p:getCurrentSquare() == nil then
        last.why = "they are gone"
    elseif math.floor(p:getZ()) ~= math.floor(body:getZ()) then
        last.why = "they are on another floor"
    else
        local r = s.reach + Fight.REACH_SLACK
        if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > r * r then last.why = "they are out of reach" end
    end
    if last.why ~= nil then
        HN.dlog(name .. "'s swing at a person meets nothing: " .. last.why)
        return
    end
    -- from behind: the one hit has their back to them
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local behind = Flee.inFront(body:getX() - px, body:getY() - py, fx, fy) == 0
    local crit = Fight.roll() * 100 < Fight.critChance(rec, st, h, behind)
    local dmg, base = Fight.weaponDamage(rec, st, h, behind)
    if body:getVariableString(Fight.REACTION_VAR) == "Bite" then body:setVariable(Fight.REACTION_VAR, "") end
    -- (v0.2.49) a blunt weapon: does this one break the skin? If not, read the skin now
    local skinWas = nil
    local ours = Fight.oursHook ~= nil and Fight.oursHook(p) or nil -- (v0.2.114: one of ours: HN_Runtime has the wound, from the game's own word of the hit)
    if ours == nil and HN.tryOnce("fight.blunt", isBlunt, item) == true then
        last.skin = Health.bluntKind(item:getType())
        if not Health.breaksSkin(item:getType()) then skinWas = HN.tryOnce("fight.skinRead", skinRead, p) end
    end
    p:setHitFromBehind(behind)
    -- (v0.2.50, Joe: "works, but i dont take flinches animations") A standing player only
    -- goes into the flinch when the switch "hitpvp" is false, and a switch that was
    -- never set counts as neither true nor false (CharacterVariableCondition.passes: a
    -- missing value fails the check). The game sets it false itself on a zombie's
    -- attack (BodyDamage) and true on a player's; on this path it sets nothing. So we
    -- do what the zombie's attack does.
    HN.tryOnce("fight.hitpvp", function() p:setVariable("hitpvp", false) end)
    body:setCriticalHit(crit)
    local ok, err = pcall(function() p:Hit(item, body, dmg, false, 1) end)
    body:setCriticalHit(false)
    last.how = "the game's own hit"
    if not ok then
        last.err = tostring(err)
        local ok2, err2 = pcall(function()
            p:getBodyDamage():DamageFromWeapon(item, -1)
            p:setHitReaction("HitReaction")
        end)
        last.how = "the wound roll alone"
        if not ok2 then
            last.how, last.err2 = "nothing", tostring(err2)
        end
        HN.log(name .. "'s blow at a person: the game's own hit failed (" .. last.err .. "); used " .. last.how)
    end
    last.hit = last.how ~= "nothing"
    if skinWas ~= nil then
        last.mended = HN.tryOnce("fight.skinMend", skinMend, p, skinWas)
        last.bruise = last.mended ~= nil
    end
    if last.hit then Fight.hitSound(body, item) end
    if last.hit and ours == nil and Fight.struckYouHook ~= nil then HN.tryOnce("fight.struckYou", Fight.struckYouHook, id, p) end -- (v0.2.114)
    last.crit, last.behind, last.dmg = crit, behind, dmg
    last.reaction, last.down = tostring(p:getHitReaction()), p:isKnockedDown() == true
    local _, each = Fight.swingBreath(rec, h)
    local share = base / item:getMaxDamage()
    if share > 1 then share = 1 end
    Breath.set(rec, st, Breath.get(st) - each * share)
    HN.log(name .. " hits a person with " .. h.name .. (crit and " and knocks them down" or "") .. (behind and " (from behind)" or ""))
    local _, broke = Fight.wear(rec, h)
    last.broke = broke
end

-- (v0.2.63, combat-plan.md piece 7, stage H6, second half) A shove at a person: the
-- same move as a shove at a zombie, with no wound. At the moment it lands the person is
-- staggered back (the game's own stagger on a player, proven in the Pinned test), or
-- knocked down by the game's rule for a shove on a person: 20 in 100, + 2 a level of the
-- shover's Strength, - 5 a level out of breath and of load, - 1.3 a level of panic, + 5
-- from behind. As with your shove on them (HN_Bump), Strength is theirs over yours and
-- Fitness counts at half. Fight.shovePersonChance is the hook for traits.
-- Call rate: on demand (HN_Defend's fight); the move is timed by Fight.onTick.
Fight.SHOVE_DOWN = 20
function Fight.shovePersonChance(rec, st, p, behind)
    local c = Fight.SHOVE_DOWN
        + 2 * ((Skills.level(rec, "Strength") or 5) - Bump.strengthOf(p))
        + 1 * ((Skills.level(rec, "Fitness") or 5) - Bump.fitnessOf(p))
        - 5 * (st.breathLv or 0) - 5 * Carry.level(rec) - 1.3 * Panic.level(st)
    if behind then c = c + 5 end
    if c < 0 then c = 0 end
    return c
end

-- Start a shove at this person. Returns true, or false and why not.
function Fight.shoveAt(body, rec, st, target)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    if math.floor(target:getZ()) ~= math.floor(body:getZ()) then return false, "they are on another floor" end
    local r = Fight.REACH + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()) > r * r then return false, "they are out of reach" end
    body:faceLocationF(target:getX(), target:getY())
    body:setVariable(Fight.REACTION_VAR, "")
    body:setVariable(Fight.SHOVE_HIT_VAR, false)
    body:setVariable(Fight.SHOVE_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = target, personShove = true, t = HN.now(), hit = false,
        onVar = Fight.SHOVE_VAR, hitVar = Fight.SHOVE_HIT_VAR, hitMs = Fight.HIT_MS, endMs = Fight.END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeShove")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " shoves at a person")
    return true
end

-- The moment a shove at a person lands.
landShovePerson = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, p = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = "a shove", person = true, shove = true }
    Fight.lastStrike = last
    if p:isDead() or p:getCurrentSquare() == nil then
        last.why = "they are gone"
    elseif math.floor(p:getZ()) ~= math.floor(body:getZ()) then
        last.why = "they are on another floor"
    else
        local r = Fight.REACH + Fight.REACH_SLACK
        if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > r * r then last.why = "they are out of reach" end
    end
    if last.why ~= nil then
        HN.dlog(name .. "'s shove at a person meets nothing: " .. last.why)
        return
    end
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local behind = Flee.inFront(body:getX() - px, body:getY() - py, fx, fy) == 0
    local chance = Fight.shovePersonChance(rec, st, p, behind)
    local down = Fight.roll() * 100 < chance
    local already = false
    pcall(function() already = p:isBumped() or p:isOnFloor() end)
    local ours = Fight.oursHook ~= nil and Fight.oursHook(p) or nil
    if ours ~= nil then -- (v0.2.114: another survivor)
        last.how = HN.tryOnce("fight.shovedOurs", Fight.shovedHook, ours, p, behind, down, rec, body) or "nothing"
    elseif already then
        last.how = "nothing (you were already reeling)"
    elseif down then
        local ok = pcall(function()
            p:setHitFromBehind(behind)
            p:setKnockedDown(true)
        end)
        last.how = ok and "a knock-down" or "nothing"
    else
        last.how = HN.tryOnce("fight.shovedYou", function() Bump.throwOff(p, body); return "a stagger" end) or "nothing"
    end
    last.hit = last.how == "a knock-down" or last.how == "a stagger"
    last.down, last.behind, last.chance = last.how == "a knock-down", behind, chance
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each)
    HN.log(name .. " shoves " .. (ours ~= nil and "somebody" or "you") .. " " .. (last.down and "over" or "back") .. (behind and " (from behind)" or "") .. " (" .. HN.round(chance) .. " in 100 to floor you)" ..
        (last.hit and "" or ": " .. tostring(last.how)))
end

-- Do they want this thing as a weapon? (HN_Carry's looking for things.) The hook for traits.
function Fight.wants(rec, st, item)
    if not instanceof(item, "HandWeapon") or item:isRanged() or item:isBroken() then return false end
    local top = item:getMaxDamage()
    if top < Fight.WORTH then return false end
    local best, n = nil, 0
    Carry.best(rec, function(e)
        if e.wd ~= nil then
            n = n + 1
            if best == nil or e.wd > best then best = e.wd end
        end
        return nil
    end)
    if n == 0 then return true end
    if n >= Fight.KEEP then return false end
    return top > best * Fight.BETTER
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Fight.wants(rec, st, item) end

---------------------------------------------------------------------------
-- The stomp (v0.2.17, combat-plan.md stage 2)
---------------------------------------------------------------------------
-- A zombie on the floor that is theirs to deal with is stamped on until it is dead,
-- when no other zombie on its feet is close. The first way a survivor kills with
-- empty hands. The game's rules for a player, read from the 42.23 jar:
--  * A stomp is the bare-hands "weapon" aimed at the floor. The move:
--    Bob_AttackFloorStamp at speed 1.28 (player/stomp/StompDefault.xml; a two-handed
--    weapon or a spear in hand: Bob_AttackFloorStamp_Bat; a heavy one:
--    ..._2Hheavy), the hit at 33% of it, "ZombieHitReaction=Floor" at 10%, the voice
--    clip "MeleeStomp", and a rest of 5 after it (a shove's is 8).
--  * Damage (CombatManager.getHitDamage, the stomp branch, which throws away the
--    weapon's own roll): a roll from 0.7 to 1.0, plus 0.2 x Strength level; x 0.5
--    barefoot, else x the shoes' StompPower (0.8 for slippers to 2.5 for boots);
--    then x 0.5, 0.2, 0.1, 0.05 by the Endurance moodle and again by Tired.
--  * Where it lands: for a player the game tests the foot against the zombie's head,
--    spine and legs. For a character that is not a player it has its own short rule
--    (CombatManager.calculateHitData, the isNpc branch): 1 in 2 the head, never the
--    legs, never a miss. A head hit on a floored zombie counts x 3. We use that rule.
--  * Then the game's own hit (IsoZombie.Hit), which multiplies as for a weapon: the
--    range share (distance / 1.1 x 2, or 1 under 0.3), x 1.5 for a target that is not
--    a player, x (0.3 + 0.1 x the level of the weapon IN THE HAND, so a bat-holder's
--    stomp is harder), x 0.15. And one thing more, for every melee hit on a zombie
--    (IsoGameCharacter.Hit): the zombie counts the hits it has taken, and from its
--    4th each counts x (hits - 2) x 1.5: x 3, x 4.5, x 6 ... So a floored zombie goes
--    in a handful of stomps. The game does that itself; Fight.hitTimes only reads it
--    so a test can check the sum.
--  * Breath: the swing as a shove's; the hit twice a shove's (x 2 for a stomp).
--  * XP: Strength + 1, Fitness + 1 when not out of breath. No weapon skill.
--  * A zombie body has no worn things the game can ask for (its clothes are only
--    looks until it dies), so the shoes are read off the body's looks, once per body
--    (Fight.shoes).
-- Baseline, one ordinary careful person (each a function, for traits later):
--  * Whose: a zombie on the floor that is after them, or that they knocked down
--    themselves (a shove's knock-down, a critical hit). One that has not noticed them
--    is left alone, as ever.
--  * When (combat-plan.md piece 2: "a person doesn't look at their feet with another
--    one coming"): no zombie on its feet within 2.5 tiles of them, and no more
--    zombies on their feet that they know of within 8 tiles than they would stand
--    against (Fight.standLimit: 2 armed, fewer when hurt, scared or winded, none
--    with empty hands). So someone unarmed stamps only when it is the only one about.
--  * (v0.2.19) Not one beyond a wall, fence, shut door or window (Fight.wayClear). And
--    the one they knocked down themselves is gone to from up to 4 tiles, since a shove
--    sends it 2 to 3 tiles back; any other only from within 2.5.
--  * They step up to it (an ordinary walk to where it lies), stop, and stamp while
--    it is within a tile. A flight that was under way is held back for as long as
--    they are at it (Flee.leaveHook, as for standing their ground); what they were
--    walking to is taken up again after.
--  * Armed or not, it is a stomp. Hitting a floored zombie with the weapon (the
--    game's floor swings) is not built.
-- Not yet: the extra noise of a stomp, shoes wearing out, a hurt foot, hurt legs
-- weakening it, the zombie's clothes stopping some, a floor swing with the weapon.
-- Call rate: nothing new on a timer. Inside Fight.react (4 a second per survivor, and
-- only past its first compare, with zombies about): one more game call for each
-- zombie within 2.5 tiles (is it on the floor). With one of theirs on the floor: the
-- "may I" count (plain math over the shared scan and a memory check for each zombie
-- within 8 tiles, at most once a second), and at most one walk order a second. A
-- stomp in the air: as a shove (one or two variable reads a frame, about a second).
-- The shoes: read once per body.

local shoes = {} -- record id -> { body, power, name }: read once per body (this session)
Fight.shoesOf = shoes

local function readShoes(body)
    local iv = body:getItemVisuals()
    if iv == nil then return nil end
    for i = 0, iv:size() - 1 do
        local v = iv:get(i)
        local si = v ~= nil and v:getScriptItem() or nil
        if si ~= nil and si:isBodyLocation(ItemBodyLocation.SHOES) then
            local item = v:getInventoryItem() or instanceItem(v:getItemType())
            if item ~= nil and instanceof(item, "Clothing") then return item:getStompPower(), tostring(item:getDisplayName()) end
        end
    end
    return nil
end

-- The stomp power of the shoes on this body, and their name; nil when barefoot.
-- (If the game cannot be asked, that read is switched off and shoes count as plain: 1.)
function Fight.shoes(body, id)
    local s = shoes[id]
    if s == nil or s.body ~= body then
        s = { body = body }
        s.power, s.name = HN.tryOnce("fight.shoes", readShoes, body)
        if s.power == nil and HN.disabled["fight.shoes"] then s.power, s.name = 1, "shoes" end
        shoes[id] = s
    end
    return s.power, s.name
end
function Fight.forgetShoes(id) shoes[id] = nil end

-- What the game will multiply this zombie's next melee hit by: it counts the hits it
-- has taken, and from the 4th each counts (hits - 2) x 1.5.
function Fight.hitTimes(z)
    local n = (z:getHitTime() or 0) + 1
    if n >= 4 then return (n - 2) * 1.5 end
    return 1
end

-- The damage number handed to the game for a stomp (see above). Returns it, the
-- damage before the two things put in for the body, and the shoes' power (nil barefoot).
-- The one hook for traits.
function Fight.stompDamage(rec, st, body, head, behind, r)
    local d = Fight.STOMP_MIN + (Fight.STOMP_MAX - Fight.STOMP_MIN) * (r or Fight.roll)()
    d = d + Fight.STOMP_STRENGTH * (Skills.level(rec, "Strength") or 0)
    local power = Fight.shoes(body, rec.id)
    d = d * (power or Fight.STOMP_BAREFOOT)
    d = d * Health.painFactor(Health.legPain(rec)) -- (v0.2.73: for a stomp it is the legs' pain)
    d = d * (Fight.TIRED[st.breathLv or 0] or 1) * (Fight.TIRED[Needs.level(rec, "fatigue")] or 1)
    if head then d = d * Fight.STOMP_HEAD end
    local base = d
    d = d * (Fight.BODY_LEVEL + 0.1 * Fight.weaponLevel(rec)) / Fight.BODY_LEVEL
    if behind then d = d * 1.5 end
    return d, base, power
end

-- Is this zombie still one to stamp on, and in reach? Returns true, or false and why.
function Fight.onFloor(body, z)
    if z == nil or z:isDead() or z:getCurrentSquare() == nil then return false, "it is gone" end
    if not z:isOnFloor() then return false, "it is on its feet" end
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) then return false, "it is on another floor" end
    local reach = Fight.REACH + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > reach * reach then return false, "it is out of reach" end
    return true
end

-- Stop walking where they are (to stamp), as a fall stops them.
local function halt(body, rec)
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    body:getPathFindBehavior2():cancel()
    body:setVariable("bPathfind", false)
    body:setMoving(false)
end

-- Start a stomp on this floored zombie. Returns true, or false and why not.
function Fight.stomp(body, rec, st, z)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local ok, why = Fight.onFloor(body, z)
    if not ok then return false, why end
    if rec.goalX ~= nil then HN.tryOnce("fight.halt", halt, body, rec) end
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.REACTION_VAR, "Floor") -- (the rule sets it too, at 10%, as the player's does)
    body:setVariable(Fight.STOMP_HIT_VAR, false)
    body:setVariable(Fight.STOMP_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false, stomp = true,
        onVar = Fight.STOMP_VAR, hitVar = Fight.STOMP_HIT_VAR, hitMs = Fight.STOMP_HIT_MS, endMs = Fight.STOMP_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeStomp")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " stamps at a zombie on the floor")
    return true
end

-- The moment of impact of a stomp.
landStomp = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, z = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, stomp = true }
    Fight.last = last
    local ok, why = Fight.onFloor(body, z)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s stomp meets nothing: " .. why)
        return
    end
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local head = math.floor(Fight.roll() * Fight.STOMP_HEAD_IN) == 0
    local dmg, base, power = Fight.stompDamage(rec, st, body, head, behind)
    local del = math.sqrt(HN.dist2(body:getX(), body:getY(), zx, zy)) / Fight.REACH * 2
    if del < 0.3 then del = 1 end
    local before = z:getHealth()
    local times = HN.tryOnce("fight.hitTimes", Fight.hitTimes, z) or 1
    body:setCriticalHit(false)
    z:Hit(Fight.hands(), body, dmg, false, del)
    last.hit, last.head, last.behind, last.dmg, last.del, last.times, last.shoes = true, head, behind, dmg, del, times, power
    last.before, last.lost = before, before - z:getHealth()
    last.expect = dmg * times * del * Fight.NOT_PLAYER * Fight.BODY_LEVEL * Fight.GLOBAL
    last.dead = z:isDead() == true
    blowTold(rec, st, z, last, s.hitAt)
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each * 2)
    Skills.gain(rec, "Strength", 1, "fighting")
    if (st.breathLv or 0) == 0 then Skills.gain(rec, "Fitness", 1, "fighting") end
    HN.log(name .. " stamps on a zombie" .. (head and "'s head" or "") .. (last.dead and ": it is dead" or ""))
    if last.dead then
        HN.news(rec, st, "kill") -- (pressure)
        if st.floored ~= nil and st.floored.z == z then st.floored = nil end
    end
end

-- May they stop to finish one off? No more zombies on their feet that they know of
-- within Fight.STAND_R tiles than they would stand against (none, with empty hands).
-- Asked afresh at most once a second. The one hook for traits.
function Fight.finishOk(body, rec, st, now)
    if st.finishAskAt ~= nil and now - st.finishAskAt < Fight.FINISH_ASK_MS then return st.finishAsk == true end
    local up = 0
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2 = Fight.STAND_R * Fight.STAND_R
    for i = 1, n or 0 do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil and not zom:isOnFloor()
                        and not (st.floored ~= nil and st.floored.z == zom) then
                    up = up + 1
                end
            end
        end
    end
    local may = up <= Fight.standLimit(rec, st)
    -- (v0.2.26) under pressure, only the last one; broken, none
    if (st.prBand or 0) > 0 and (up > 0 or st.prBroke) then may = false end
    st.finishAskAt, st.finishAsk, st.finishUp = now, may, up
    return st.finishAsk
end

-- Is the way from them to this zombie open, square by square: no wall, fence, shut door
-- or window on any edge between (IsoGridSquare.isBlockedTo, the game's own test between
-- neighbouring squares)? At most 5 squares.
-- (v0.2.19; Joe's Stomp test at v0.2.18: the zombie lay beyond a low fence. She went
-- round, climbed it, and it was up before she got there. One beyond a fence is not
-- theirs to finish: it cannot be stamped on across it, and by the time they are over
-- it is on its feet.)
function Fight.wayClear(body, z)
    local a, b = body:getCurrentSquare(), z:getCurrentSquare()
    if a == nil or b == nil then return false end
    local cell = getCell()
    local x, y, zf = a:getX(), a:getY(), a:getZ()
    local tx, ty = b:getX(), b:getY()
    for _ = 1, 5 do
        if x == tx and y == ty then return true end
        local nx, ny = x, y
        if tx > x then nx = x + 1 elseif tx < x then nx = x - 1 end
        if ty > y then ny = y + 1 elseif ty < y then ny = y - 1 end
        local n = cell:getGridSquare(nx, ny, zf)
        if n == nil or a:isBlockedTo(n) then return false end
        a, x, y = n, nx, ny
    end
    return x == tx and y == ty
end

-- One of theirs is on the floor (or going down) and nothing on its feet is close:
-- step up to it and stamp. From Fight.react. Returns true when a stomp started.
function Fight.finishOff(body, rec, st, z, d2, now)
    if not Fight.finishOk(body, rec, st, now) then return false end
    -- anything between them: asked afresh at most once a second for the same zombie
    if st.wayZ ~= z or st.wayAt == nil or now - st.wayAt >= Fight.WAY_MS then
        st.wayZ, st.wayAt = z, now
        st.wayOk = HN.tryOnce("fight.way", Fight.wayClear, body, z) == true
    end
    if not st.wayOk then return false end
    if not Fight.free(body, st, rec.id) then return false end
    st.finishUntil = now + Fight.FINISH_HOLD_MS
    if not st.finishing then
        st.finishing = true
        -- what they were walking to (not a flight: that is the flee code's to end)
        if rec.goalX ~= nil and not st.fleeing then st.finishBack = { rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY } end
        HN.log(Store.fullName(rec) .. " goes to finish the zombie on the floor")
    end
    if d2 <= Fight.STOMP_START * Fight.STOMP_START then
        -- (one still going down is waited for: Fight.stomp turns it down until it is on the floor)
        if body:CanSee(z) ~= true then return false end
        return Fight.stomp(body, rec, st, z) == true
    end
    if st.finishZ ~= z or st.finishGoAt == nil or now - st.finishGoAt >= Fight.FINISH_GO_MS then
        st.finishZ, st.finishGoAt = z, now
        Walk.go(body, rec, st, z:getX(), z:getY(), math.floor(z:getZ()), nil, nil, "finish")
    end
    return false
end

-- Finishing is over (it is dead, it got up, others came, or they were called away).
function Fight.finishEnd(body, rec, st)
    st.finishing, st.finishUntil, st.finishZ, st.finishGoAt, st.finishAskAt = nil, nil, nil, nil, nil
    st.wayZ, st.wayAt, st.wayOk = nil, nil, nil
    local f = st.floored
    if f ~= nil and (f.z:isDead() or f.z:getCurrentSquare() == nil or HN.now() - f.at > Fight.FLOORED_MS) then st.floored = nil end
    local b = st.finishBack
    st.finishBack = nil
    if not st.fleeing and st.down == nil then
        if b ~= nil then
            Walk.go(body, rec, st, b[1], b[2], b[3], b[4], b[5], "back from a stomp")
        elseif rec.goalX ~= nil then
            HN.tryOnce("fight.halt", halt, body, rec) -- (the walk to where it lay)
        end
    end
end

---------------------------------------------------------------------------
-- The fighting walk (v0.2.20, combat-plan.md piece 11, stage P2)
---------------------------------------------------------------------------
-- Joe (2026-12-20): "they also backpedal as players do when fighting, real players
-- typically walk backwards while in the aiming stance, swing, and keep walking back";
-- "make sure the backpedal checks behind the survivor".
-- Someone standing their ground (the rule above decides who) now does it as a player
-- does:
--  * Waiting for it, they hold the weapon up (the aiming stance, Body.setAim).
--  * They hit it when it comes within the weapon's reach, as before.
--  * Between blows (the rest after a swing), if it is still on its feet and within
--    the weapon's reach plus Fight.BACK_GAP, they step back from it, facing it, with
--    the backwards walk (Body.setBack, which also holds their facing: v0.2.16). A blow
--    may land in the middle of a step; the step goes on after.
--  * Before every step the ground behind is looked at (Fight.backSpot): straight back
--    first, then back-left and back-right. A way is open when its two squares are
--    there, free, with no wall, fence, shut door or window on the edges crossed, no
--    zombie they know of within a tile of either, and the square they would end on has
--    Fight.BACK_ROOM ways on from it (not a dead end). None open: their back is to the
--    wall, said once in the console, and they fight where they stand.
--  * What is behind them they know without turning (Joe's open call 4, the planned
--    answer: walls and furniture two steps back yes, zombies only if they know of
--    them).
-- Not yet (stage P3): pressure choosing between holding, making distance and giving
-- up; facing one of several; a sideways escape when their back is to the wall.
-- A thing to know (combat-facts.md, E): while the game works out a new route for a
-- body that is already walking, its path walker turns the body toward its old next
-- step for a few frames, aiming or not. So they are faced at the zombie again on every
-- pass while they back up.
-- Call rate: nothing on a timer of its own. Inside Fight.react (4 a second per
-- survivor): two compares for anyone not standing their ground. Standing: 2 or 3
-- variable calls only when the stance changes; while backing up, one call to face the
-- zombie each pass. A step back: at most once per blow (the rest after a swing is
-- about half a second), up to 3 ways x 2 squares, a few game calls a square, plus 8
-- square reads for the dead-end check on the way that is taken.

-- A square they could step onto from this one.
local function stepOk(cell, from, x, y, z)
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil or not sq:isFree(false) or from:isBlockedTo(sq) then return nil end
    return sq
end

-- Is a zombie they know of within a tile of this spot? Plain math over the shared scan.
-- skip = the one they are stepping away from: it is in front of them, wherever the
-- scan (up to a second old) last had it.
local function zombieAt(st, now, x, y, z, px, py, skip)
    local n, zx, zy, zz, zo = Flee.zombies()
    for i = 1, n or 0 do
        if zz[i] == z and zo[i] ~= skip and HN.dist2(x, y, zx[i], zy[i]) <= 1 then
            if Flee.knows(st, now, zx[i], zy[i], HN.dist2(px, py, zx[i], zy[i]), Flee.MEMORY_MS) then return true end
        end
    end
    return false
end

-- Where to step back to, away from (zx, zy). Returns the spot (x, y) and which way
-- ("back", "left", "right"), or nil when every way is shut. The one hook for traits.
-- (v0.2.40) step = how far (nil: Fight.BACK_STEP); rightFirst = try back-right before
-- back-left (a person's own habit).
function Fight.backSpot(body, st, zx, zy, now, skip, step, rightFirst)
    step = step or Fight.BACK_STEP
    local here = body:getCurrentSquare()
    if here == nil then return nil end
    local x, y, z = body:getX(), body:getY(), here:getZ()
    local dx, dy = x - zx, y - zy
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.05 then return nil end
    dx, dy = dx / len, dy / len
    local cell = getCell()
    local k = 0.70710678
    local ways = { { dx, dy, "back" }, { (dx - dy) * k, (dx + dy) * k, "left" }, { (dx + dy) * k, (dy - dx) * k, "right" } }
    if rightFirst then ways[2], ways[3] = ways[3], ways[2] end
    for w = 1, 3 do
        local ux, uy = ways[w][1], ways[w][2]
        local x1, y1 = math.floor(x + ux), math.floor(y + uy)
        local x2, y2 = math.floor(x + ux * 2), math.floor(y + uy * 2)
        local s1 = here
        if x1 ~= here:getX() or y1 ~= here:getY() then s1 = stepOk(cell, here, x1, y1, z) end
        local s2 = s1
        if s1 ~= nil and (x2 ~= x1 or y2 ~= y1) then s2 = stepOk(cell, s1, x2, y2, z) end
        if s1 ~= nil and s2 ~= nil and s2 ~= here
                and not zombieAt(st, now, x1 + 0.5, y1 + 0.5, z, x, y, skip) and not zombieAt(st, now, x2 + 0.5, y2 + 0.5, z, x, y, skip) then
            -- not into a corner: ways on from where they would end
            local room = 0
            for ox = -1, 1 do
                for oy = -1, 1 do
                    if (ox ~= 0 or oy ~= 0) and stepOk(cell, s2, x2 + ox, y2 + oy, z) ~= nil then room = room + 1 end
                end
            end
            if room >= Fight.BACK_ROOM then
                -- (v0.2.24) the walk order goes a little past the second square. When that
                -- is a third one and it is shut off, stop at the second: in Joe's Wall test
                -- the spot lay inside a house, and the step back became a walk in by the
                -- window.
                local x3, y3 = math.floor(x + ux * step), math.floor(y + uy * step)
                local r = step
                if (x3 ~= x2 or y3 ~= y2) and stepOk(cell, s2, x3, y3, z) == nil then r = 2 end
                if r > step then r = step end -- (a short step stays short)
                return x + ux * r, y + uy * r, ways[w][3]
            end
        end
    end
    return nil
end

-- (v0.2.40, grey) How much room they want after a blow: Fight.BACK_ONE for one zombie
-- alone, more with a second one after them, with each level out of breath, and as
-- pressure builds (all of it at an ordinary person's first line). The hook for traits.
Fight.BACK_ONE = 0.5
Fight.BACK_MORE = 0.5
Fight.BACK_BREATH = 0.25
Fight.BACK_PR = 40
Fight.BACK_GREY = 0.75   -- their own line for it, a new moment each blow
Fight.BACK_SHORT = 0.25  -- wanting it by less than this over their line: a short step
Fight.BACK_SHORT_STEP = 1.5
function Fight.roomWanted(rec, st, others)
    local w = Fight.BACK_ONE + Fight.BACK_BREATH * (st.breathLv or 0) + (st.pr or 0) / Fight.BACK_PR
    if (others or 0) > 0 then w = w + Fight.BACK_MORE end
    return w
end

-- Between blows: step back from this zombie if it is close. From Fight.react.
-- (v0.2.40) It was a step back of 2.5 tiles after every single blow, always trying the
-- left before the right. Now it is weighed, once per blow: the room they want against a
-- line of their own. One zombie, calm and fresh: most step back as before, some take a
-- short step, and a bold person now and then holds their feet and hits again. Pressed,
-- winded or with a second one coming, everybody still gives ground. Which side they
-- step to first is a habit of the person. others = how many more are after them.
-- Call rate: once per blow (st.backTried): two seeded rolls, no game calls of its own.
function Fight.backOff(body, rec, st, z, d2, now, h, others)
    if h == nil or st.backing ~= nil or st.finishing or rec.goalX ~= nil then return false end
    if st.backTried == st.fightRestAt then return false end -- one look behind per blow
    local reach = Fight.reach(rec, h) + Fight.BACK_GAP
    if d2 > reach * reach then return false end
    if not Fight.free(body, st, rec.id) then return false end
    st.backTried = st.fightRestAt
    st.backAsk = (st.backAsk or 0) + 1
    local over = Fight.roomWanted(rec, st, others) - Grey.once(rec, st, "fight.back", Fight.BACK_GREY, st.backAsk)
    if over <= 0 then
        st.backHeld = (st.backHeld or 0) + 1
        HN.dlog(Store.fullName(rec) .. " holds their feet for the next blow")
        return false
    end
    local step = nil
    if over < Fight.BACK_SHORT then step = Fight.BACK_SHORT_STEP end
    local zx, zy = z:getX(), z:getY()
    local bx, by, way = Fight.backSpot(body, st, zx, zy, now, z, step, Grey.own(rec, st, "fight.backSide") > 0)
    if bx == nil then
        if not st.walled then
            st.walled = true
            HN.log(Store.fullName(rec) .. " has their back to the wall: nowhere to step back to")
            HN.news(rec, st, "cornered") -- (v0.2.26: pressure)
        end
        return false
    end
    st.walled = nil
    st.backing = { z = z, way = way, at = now }
    st.backSteps = (st.backSteps or 0) + 1
    if way ~= "back" then st.backSide = (st.backSide or 0) + 1 end
    if step ~= nil then st.backShort = (st.backShort or 0) + 1 end
    Fight.pose(body, rec, st)
    body:faceLocationF(zx, zy)
    Walk.go(body, rec, st, bx, by, math.floor(body:getZ()), nil, nil, "backstep")
    body:faceLocationF(zx, zy)
    HN.dlog(Store.fullName(rec) .. " takes " .. (step ~= nil and "a short step " or "a step ") .. (way == "back" and "back" or ("back and to the " .. way)) .. " from a zombie, weapon up")
    return true
end

-- Their stance for the moment: weapon up while they stand their ground, the backwards
-- walk while they step back, neither otherwise. Engine calls only when it changes.
function Fight.pose(body, rec, st)
    local want, kind = nil, nil
    if st.stand and st.down == nil and not st.asleep and not st.fleeing then
        local h = Fight.weapon(rec.id, body)
        if h ~= nil then
            kind = Fight.stance(h)
            want = st.backing ~= nil and "back" or "aim"
            if h.gun and want == "aim" then
                -- (v0.2.82) a gun's stance is HN_Gun's to set (low, or up when there is
                -- someone to aim at): nothing of ours is switched on or off for it
                if st.pose ~= nil then
                    if body:getCurrentSquare() ~= nil then Body.setBack(body, nil) end
                    st.pose, st.poseBody = nil, nil
                end
                return
            end
        end
    end
    local key = want and (want .. kind) or nil
    if st.pose == key and st.poseBody == body then return end
    if body:getCurrentSquare() == nil then return end -- (a body the game has taken away: nothing to set, nothing noted)
    Body.setBack(body, want == "back" and kind or nil)
    Body.setAim(body, want == "aim" and kind or nil)
    st.pose, st.poseBody = key, body
    if key == nil then st.poseBody = nil end
end

-- Four times a second for someone in a fight (see above): a step back that has
-- arrived is ended, the stance is kept right, and while backing up they are faced at it.
function Fight.walkStep(body, rec, st, now)
    local b = st.backing
    if b ~= nil then
        local over = rec.goalX == nil or not st.stand or st.down ~= nil or st.fleeing
        if over then
            st.backing = nil
            -- (our walk calls it arrived a little short and the game walks the rest: stop here,
            -- or with the backwards walk off they would turn round for a last step)
            if st.stand and st.down == nil and not st.fleeing then
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
                body:setMoving(false)
            end
        elseif not st.swinging and not b.z:isDead() and b.z:getCurrentSquare() ~= nil then
            body:faceLocationF(b.z:getX(), b.z:getY())
        end
    end
    if not st.stand then st.walled = nil end
    Fight.pose(body, rec, st)
end

---------------------------------------------------------------------------
-- Stand or run (v0.2.12, combat-plan.md stage 8, first part)
---------------------------------------------------------------------------
-- Joe (2026-12-19): "fighting is an option: when cornered, and before running when
-- running costs more (one zombie, a weapon in hand, good health)"; the numbers are his
-- call 8 (2026-12-20, "fine as a start"). The baseline, one ordinary careful person:
--  * With a weapon in hand they stand their ground when the zombies they know of
--    within Fight.STAND_R tiles are at most 2, and at least one of them is after them.
--  * One fewer when hurt (health under half), Frightened, or badly out of breath.
--  * None (they run, as before) when Terrified, with a fresh bite, or empty-handed.
--  * A zombie that has not noticed them is left alone: they back away from it as
--    before. Avoiding still comes first.
--  Standing is not chasing: they wait where they are, turned to the nearest one, and
--  hit it when it comes within reach (Fight.react). The moment more arrive than they
--  will face, or they are hurt, scared or winded past the line, or the weapon breaks,
--  they leave by the ordinary rules.
-- How: HN_Flee asks, before each look, how far off a zombie must be for them to leave
-- (Flee.leaveHook). While they stand their ground the answer is "nearly touching", so
-- no flight starts. Nothing else in the flee code is changed.
-- Not yet: stepping back to face one at a time, shoving to make room before leaving,
-- a fight being remembered as a dangerous place. (Stamping on a floored zombie:
-- v0.2.17, above. Alarms and gunfire: v0.2.11, HN_Sound.)
-- Call rate: once a game second per survivor, inside the look for zombies they
-- already take: one table read for anyone empty-handed or with no zombies about; else
-- plain math over the shared zombie scan, a memory check for each within 8 tiles, and
-- one or two game calls for each of those (is it after them), and one call to turn.
Fight.STAND_R = 8          -- zombies they know of this near are counted
Fight.GAP_LOOK_R = 20      -- (v0.2.28) ... and this near while they make distance
Fight.STAND_MAX = 2        -- armed, they face this many
Fight.STAND_RADIUS = 0.01  -- while standing their ground, a zombie must be this near for them to leave
Fight.BITE_FRESH_MIN = 60  -- a bite this new (game minutes) and they don't stand

-- Have they a bite newer than Fight.BITE_FRESH_MIN?
function Fight.freshBite(rec)
    local hp = rec.hp
    if hp == nil then return false end
    local now = nil
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bi ~= nil then
            now = now or Health.now()
            if now - p.bi.at <= Fight.BITE_FRESH_MIN then return true end
        end
    end
    return false
end

-- How many zombies they will face now, and what cut it down. The one hook for traits.
function Fight.standLimit(rec, st)
    if Fight.weapon(rec.id) == nil then return 0, "their hands are empty" end
    local panic = Panic.level(st)
    if panic >= 4 then return 0, "they are terrified" end
    if Fight.freshBite(rec) then return 0, "they have just been bitten" end
    local lim = Fight.STAND_MAX
    if Health.overall(rec) < 50 then return lim - 1, "they are hurt" end
    if panic >= 3 then return lim - 1, "they are frightened" end
    if (st.breathLv or 0) >= 3 then return lim - 1, "they are out of breath" end
    return lim, nil
end

-- (v0.2.26) Set by HN_Pressure: fn(body, rec, st, now, after, aft2) -> do they stand,
-- how many they will take on, why not, how far to get (making distance). When it is
-- not there, or has failed, the count rule above decides.
Fight.judge = nil

-- Do they stand their ground now? Returns true or false, then how many zombies they
-- know of within reach of the rule, how many they will face, what cut that down, and
-- where the nearest one is (x, y); and, while they are only making distance, how far.
function Fight.stands(body, rec, st, now)
    if Fight.weapon(rec.id, body) == nil then return false end
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    -- (v0.2.28) making distance, or holding a gap they made: they look further. In Joe's
    -- first Gap test she ran from 5 tiles to past 8 between two looks, nobody was "within
    -- 8 tiles" any more, and she kept running as if she had given up.
    local r = Fight.STAND_R
    -- (v0.2.32) and so does someone resting 10 tiles off: or the one they are resting
    -- from would be "nobody" until it was back within 8
    if st.gapping or st.prGap or st.prRest ~= nil then r = Fight.GAP_LOOK_R end
    local r2 = r * r
    local known, after, bestD, bx, by = 0, 0, nil, nil, nil
    local aft2 = nil
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    known = known + 1
                    if bestD == nil or d2 < bestD then bestD, bx, by = d2, zx[i], zy[i] end
                    if Fight.after(zom, body, rec.id) then
                        after = after + 1
                        -- (v0.2.30) making distance, "how far off is it" is asked of the
                        -- zombie: the shared list can be a second old, and a second is a tile
                        if st.gapping then d2 = HN.dist2(x, y, zom:getX(), zom:getY()) end
                        if aft2 == nil or d2 < aft2 then aft2 = d2 end
                    end
                end
            end
        end
    end
    if known == 0 then return false, 0 end
    if Fight.judge ~= nil then
        local yes, many, no, far = HN.tryOnce("pressure.judge", Fight.judge, body, rec, st, now, after, aft2)
        if yes ~= nil then return yes, known, many, no, bx, by, far end
    end
    local limit, why = Fight.standLimit(rec, st)
    if after == 0 then return false, known, limit, "none of them is after them", bx, by end
    if known > limit then return false, known, limit, why or (known .. " are too many"), bx, by end
    return true, known, limit, nil, bx, by
end

-- HN_Flee asks this before each look (see above).
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    -- (v0.2.17) at a zombie on the floor: no flight starts while they are finishing it
    if st.finishing and now < (st.finishUntil or 0) then return Fight.STAND_RADIUS end
    if Fight.weapon(rec.id, body) == nil then
        st.stand, st.gapping = nil, nil
        if st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
        return nil
    end
    local stand, known, limit, why, bx, by, far = Fight.stands(body, rec, st, now)
    if stand then
        if st.gapping then
            -- (v0.2.26) far enough, or it has eased off: stop here and turn round
            st.gapping = nil
            if rec.goalX ~= nil and st.down == nil and st.shelter == nil then HN.tryOnce("fight.halt", halt, body, rec) end
            HN.dlog(Store.fullName(rec) .. " has made some distance and turns to face them")
        end
        if not st.stand then
            st.stand = true
            HN.log(Store.fullName(rec) .. " stands their ground, " .. Fight.weapon(rec.id).name .. " in hand (" .. known .. " zombie(s) coming" ..
                (st.prCost ~= nil and HN.Pressure ~= nil and ("; " .. HN.Pressure.worthText(st)) or "") .. ")")
        end
        -- (v0.2.22) they ran, and have stopped to fight: the flight is over
        if st.fleeing and rec.goalX == nil and st.shelter == nil and st.down == nil then Flee.standDown(body, st, now) end
        if rec.goalX == nil and not st.swinging and st.down == nil and bx ~= nil then body:faceLocationF(bx, by) end
        if st.pose == nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end -- (v0.2.20: weapon up at once)
        return Fight.STAND_RADIUS
    end
    if st.stand then
        st.stand = nil
        if (known or 0) > 0 then HN.log(Store.fullName(rec) .. " gives ground: " .. tostring(why)) end
        -- (v0.2.20) weapon down and the backwards walk off NOW: the flight that follows
        -- this look must not be walked backwards
        if st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
    end
    if far ~= nil then
        -- (v0.2.26) making distance: the ordinary way out, but only until they have it
        st.gapping = true
        return math.max(radius, far)
    end
    st.gapping = nil
    return nil
end

---------------------------------------------------------------------------
-- Zombies hurt survivors (v0.2.6, combat-plan.md stage 4)
---------------------------------------------------------------------------
-- Joe (2026-12-18): "the same as the game does to a player". The game's own bite can't
-- run against a body (it reads a player's moodles and wounds: see the top of this
-- file), so the bite is ours, with the game's rules and odds, read from the 42.23 jar
-- (combat-facts.md, section A):
--  * Reach (IsoZombie.getShouldAttack): a zombie that is after them bites from 0.72
--    tiles, a crawler from 1.3. At the moment of the bite it must still be within 1.0
--    (1.3) on their floor with nothing between (AttackState.triggerPlayerReaction).
--  * On the ground too (v0.2.22, Joe: "a zombie cant attack them while on the ground").
--    getShouldAttack lets go of a target that is on the floor, except one in
--    BumpedState, and that state is a player's whole trip: the fall, the lying and the
--    getting up. A survivor only ever goes down that way, so all of it can be bitten,
--    by the same rules. (Before, no bite started and one in the air was called off.)
--  * A bite is called off when they are in the middle of shoving that zombie
--    (AttackState.animEvent), and a zombie that has been knocked back or down bites
--    nobody.
--  * Beating it off (IsoGameCharacter.testDefense): only from the front, not a crawler,
--    with 3 or fewer on them. Chance in 100 = weapon level x 3 + Fitness x 2 +
--    Strength x 2 - 5 a zombie on them - 2 x Endurance moodle - 2 x Heavy Load - 3 x
--    Tired; - 7 with the world's strong zombies, + 7 with weak ones. A win staggers
--    the zombie and nothing lands. (Weapon level is 0 until they hold weapons.)
--  * Dragged down (BodyDamage.AddRandomDamageFromZombie): 3 on them at once (2 with
--    strong zombies, 6 with weak; never when the world's ZombiesDragDown is off) and
--    they are pulled down and killed.
--  * The roll (the same method), with n = the zombies on them (at least 1):
--      no wound up to  T = 15 + melee skill share - 10(n-1); x1.3 Thick Skinned, /1.3
--                      Thin Skinned; from behind -15, from the side -30
--      a cut over      L = 65 - 15(n-1); behind -35 (and -15 more if n > 2), side -27
--      a bite over     B = 85 - 30(n-1); behind -25 (and -15 more if n > 2), side -7
--    The behind and side numbers are for the world's Rear Vulnerability at High; at
--    Medium they are -8, -15, -12, -12, -8, -3; at Low nothing. A wound if a roll of
--    0 to 99 is over T; then a cut if a second roll is over L; a bite if a third is
--    over B (a bite wins); else a scratch. The melee skill share is -5 with no weapon
--    skill. A crawler's attack does nothing half the time.
--  * Where (the same method): 1 time in 10 any part from the hands to the groin, else
--    hands to neck; from behind the neck with a chance of 10n + 5 in 100; a head or
--    neck pick is thrown again onto hands, arms or torso unless a roll is at most 70
--    (front), 90 (behind) or 80 (side). A crawler: the legs and feet.
--  * Clothes (IsoGameCharacter.getBodyPartClothingDefense): the scratch defence of
--    what covers that part for a scratch or a cut, the bite defence for a bite; a roll
--    under it and nothing gets through. Asked of the body's own clothes.
--  * The hurt: the wound (HN_Health: a bite and a cut bleed), and the part loses
--    0 to 1 x (10 to 19) of its health.
-- What we add to make it visible: the zombie plays its own bite move (our rule
-- bumped/HN_ZombieBite.xml, started with the game's bump type; the moment of the bite
-- is marked in it, with a clock behind it as for a shove), the survivor flinches as a
-- player does when hit, and cries out with the player's own pain voice.
-- (v0.2.8) A wound a zombie gives can infect: HN_Health has the rules.
-- Left for later, each where its stage is: a zombie whose mouth
-- is covered, a helmet knocked off, holes in the clothes, panic from being bitten.
-- Call rate: Fight.bitten rides the "fight.react" job (every 250 ms of game time per
-- survivor): with no zombies about one compare; else plain math over the shared scan,
-- 3 reads per zombie within 2.5 tiles, and one line check per bite started. A bite in
-- the air: one variable read a frame for that zombie (Fight.onTick), for about a
-- second. The landing: a few dozen lines of math and 3 to 6 game calls, once.

Fight.BITE_VAR = "HNBite"          -- the bump type that plays the bite (bumped/HN_ZombieBite.xml)
Fight.BITE_LOW_VAR = "HNBiteLow"   -- (v0.2.25) the same for someone on the ground: down on its knees (bumped/HN_ZombieBiteLow.xml)
Fight.BITE_HIT_VAR = "HNBiteHit"   -- set by the rule at the moment of the bite
-- (v0.2.7) The game's 0.72 is from a zombie to a PLAYER. A survivor's body is a zombie
-- body, and the game keeps two of those a little further apart than a zombie and a
-- player: in Joe's first Bite test the lone zombie stood "0.7 tiles" off the whole 25 s
-- and never came within 0.72, while in a crowd, pressed in, they did bite. So a little
-- is added for the body: ours, to tune in play.
Fight.BODY_GAP = 0.08
Fight.BITE_REACH = 0.72 + Fight.BODY_GAP -- a standing zombie bites from here
Fight.CRAWL_REACH = 1.3            -- a crawler
Fight.BITE_LAND = 1.0              -- still this near at the moment of the bite (a crawler: CRAWL_REACH)
Fight.ON_THEM = 0.9                -- zombies this near, after them, count as "on them"
Fight.BITE_HIT_MS = 900            -- no bite event by then: it lands on the clock
Fight.BITE_END_MS = 2500           -- a bite never lasts longer than this
Fight.BITE_REST_MS = 1500          -- between the end of one bite and that zombie's next (ours: the game's is its animation loop)
Fight.BITE_LINES = 3               -- line checks spent on starting bites, per look
Fight.DRAG = { 2, 3, 6 }           -- dragged down from this many, by the world's zombie Strength (1 strong, 2 normal, 3 weak)
Fight.DEFEND_LORE = { -7, 0, 7 }   -- beating a bite off, by the same setting
Fight.MELEE_SHARE = { [0] = -5, -2, 0, 1, 2, 3, 4, 5, 5, 6, 7 } -- by weapon level
-- { from behind, from the side } by Rear Vulnerability 1 Low, 2 Medium, 3 High
Fight.REAR_T = { { 0, 0 }, { -8, -15 }, { -15, -30 } }
Fight.REAR_L = { { 0, 0 }, { -12, -12 }, { -35, -27 } }
Fight.REAR_B = { { 0, 0 }, { -8, -3 }, { -25, -7 } }
Fight.REROLL = { [2] = 70, [1] = 80, [0] = 90 } -- a head or neck pick stays up to this roll (front, side, behind)
Fight.WOUND_WORDS = { sc = "scratched", cu = "cut", bi = "bitten" }
Fight.WOUND_NEWS = { sc = "scratched", cu = "cut", bi = "bitten" } -- what HN.news is told (v0.2.14)
Fight.PAIN_CLIP = { sc = "PainFromScratch", cu = "PainFromLacerate", bi = "PainFromBite" }

local bites = {}   -- zombie -> { z, id, body, rec, st, t, hit, restAt }: in the air, then resting
Fight.bites = bites
Fight.lastBite = nil -- the last bite that ended, for tests: { id, what, part, kind, byClock, n, pos }
Fight.biteTest = nil -- record id: bites go on for this one even while a test holds them still

local function r100() return math.floor(Fight.roll() * 100) end

-- The world's settings a bite reads: zombie Strength (1 to 3), Rear Vulnerability
-- (1 to 3), drag-down on or off. Plain table reads.
function Fight.lore()
    local sv = SandboxVars or {}
    local lore = sv.ZombieLore or {}
    local s = lore.Strength
    if s ~= 1 and s ~= 3 then s = 2 end
    local rear = sv.RearVulnerability
    if rear ~= 1 and rear ~= 2 then rear = 3 end
    return s, rear, lore.ZombiesDragDown ~= false
end

-- The weapon level the game would read for them (IsoGameCharacter.getWeaponLevel): 0
-- with empty hands; an axe gives the Axe skill; any other weapon its skill less 1.
-- (v0.2.10: from the weapon in their hand.) The one hook for it.
function Fight.weaponLevel(rec)
    local h = Fight.held[rec.id]
    if h == nil or h.item == nil or h.perk == nil then return 0 end
    local lv = Skills.level(rec, h.perk) or 0
    if h.perk == "Axe" then return lv end
    if lv < 1 then return 0 end
    return lv - 1
end

-- The chance in 100 that they beat a bite off (see above). The hook for traits.
function Fight.defendChance(rec, st, n, strength)
    return Fight.weaponLevel(rec) * 3 + Skills.level(rec, "Fitness") * 2 + Skills.level(rec, "Strength") * 2
        - n * 5 - (st.breathLv or 0) * 2 - Carry.level(rec) * 2 - Needs.level(rec, "fatigue") * 3
        + (Fight.DEFEND_LORE[strength] or 0)
end

-- The game's three lines for a bite: no wound up to T, a cut over L, a bite over B.
-- pos = 2 in front of them, 1 at their side, 0 behind.
function Fight.biteLines(rec, n, pos, rear)
    if n < 1 then n = 1 end
    local t = 15 + (Fight.MELEE_SHARE[Fight.weaponLevel(rec)] or -5) - 10 * (n - 1)
    if Traits.has(rec, "base:thickskinned") then t = t * 1.3 end
    if Traits.has(rec, "base:thinskinned") then t = t / 1.3 end
    local l, b = 65 - 15 * (n - 1), 85 - 30 * (n - 1)
    if pos ~= 2 then
        local k = (pos == 0) and 1 or 2
        t = t + Fight.REAR_T[rear][k]
        l = l + Fight.REAR_L[rear][k]
        b = b + Fight.REAR_B[rear][k]
        if pos == 0 and n > 2 then l, b = l - 15, b - 15 end
    end
    return t, l, b
end

-- What a bite that got through does: nil (no wound), "sc", "cu" or "bi".
function Fight.biteWound(rec, n, pos, rear, r)
    r = r or r100
    local t, l, b = Fight.biteLines(rec, n, pos, rear)
    if not (r() > t) then return nil end
    local kind = "sc"
    if r() > l then kind = "cu" end
    if r() > b then kind = "bi" end
    return kind
end

-- Which part (1 to 17, HN_Health's order).
function Fight.bitePart(n, pos, crawler, r)
    r = r or r100
    local function pick(lo, hi) return lo + math.floor(r() * (hi - lo + 1) / 100) end
    if crawler then
        if r() < 10 then return pick(11, 17) end
        return pick(12, 17)
    end
    local i
    if r() < 10 then i = pick(1, 11) else i = pick(1, 10) end
    if pos == 0 and r() < 10 * n + 5 then i = 10 end
    if (i == 9 or i == 10) and r() > (Fight.REROLL[pos] or 70) then i = pick(1, 8) end
    return i
end

-- How many zombies are on them: after them, standing or crawling, within ON_THEM.
function Fight.onThem(body, rec)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, on2, k = Fight.LOOK_R * Fight.LOOK_R, Fight.ON_THEM * Fight.ON_THEM, 0
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then
            local zom = zo[i]
            if not zom:isDead() and zom:getCurrentSquare() ~= nil
                and HN.dist2(x, y, zom:getX(), zom:getY()) <= on2 and Fight.onto(zom, body, rec.id) then
                k = k + 1
            end
        end
    end
    return k
end

local function biteEnd(z, b, what, extra)
    b.hit = true
    b.endAt = HN.now()
    local last = { id = b.id, what = what, byClock = b.byClock, ms = b.endAt - b.t }
    if extra ~= nil then
        for k, v in pairs(extra) do last[k] = v end
    end
    Fight.lastBite = last
    return last
end

-- Set by HN_Runtime: fn(rec, why), they die of it ("dragged down by zombies").
Fight.onKilled = nil

-- The moment of the bite.
local function biteLand(z, b, byClock)
    b.byClock = byClock
    local body, rec, st = b.body, b.rec, b.st
    local name = Store.fullName(rec)
    if body:getCurrentSquare() == nil or Store.get(b.id) == nil then return biteEnd(z, b, "gone") end
    if z:isDead() or z:getCurrentSquare() == nil then return biteEnd(z, b, "gone") end
    local state = tostring(z:getCurrentStateName())
    if z:isStaggerBack() or z:isKnockedDown() or Fight.PUSHED[state] then return biteEnd(z, b, "knocked back") end
    local crawler = z:isCrawling()
    local land = crawler and Fight.CRAWL_REACH or Fight.BITE_LAND
    local bx, by = body:getX(), body:getY()
    local zx, zy = z:getX(), z:getY()
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) or HN.dist2(bx, by, zx, zy) > land * land or body:CanSee(z) ~= true then
        HN.dlog("a zombie snaps at " .. name .. " and misses")
        return biteEnd(z, b, "missed")
    end
    local s = swings[b.id]
    if s ~= nil and s.target == z then
        HN.dlog(name .. "'s shove stops a zombie's bite")
        return biteEnd(z, b, "shoved off")
    end
    local strength, rear, drag = Fight.lore()
    local n = Fight.onThem(body, rec)
    if n < 1 then n = 1 end
    local fx, fy = body:getDotWithForwardDirection(bx + 1, by), body:getDotWithForwardDirection(bx, by + 1)
    local pos = Flee.inFront(zx - bx, zy - by, fx, fy)
    local extra = { n = n, pos = pos, down = st.down ~= nil }
    if drag and n >= (Fight.DRAG[strength] or 3) then
        HN.log(name .. " is dragged down by " .. n .. " zombies")
        biteEnd(z, b, "dragged down", extra)
        if Fight.onKilled ~= nil then HN.tryOnce("fight.killed", Fight.onKilled, rec, "dragged down by zombies") end
        return
    end
    if pos == 2 and not crawler and n <= 3 and r100() < Fight.defendChance(rec, st, n, strength) then
        z:setStaggerBack(true)
        HN.log(name .. " beats a zombie off")
        HN.news(rec, st, "beatenOff") -- (v0.2.14: pressure)
        return biteEnd(z, b, "beaten off", extra)
    end
    if crawler and r100() < 50 then return biteEnd(z, b, "missed", extra) end
    local kind = Fight.biteWound(rec, n, pos, rear)
    local i = Fight.bitePart(n, pos, crawler)
    extra.part, extra.kind = i, kind
    local part = Health.PARTS[i].name
    if kind == nil then
        HN.dlog("a zombie claws at " .. name .. "'s " .. part .. " and does not break the skin")
        return biteEnd(z, b, "no wound", extra)
    end
    local defense = body:getBodyPartClothingDefense(i - 1, kind == "bi", false)
    if r100() < defense then
        HN.log("a zombie goes for " .. name .. "'s " .. part .. ", but their clothes stop it")
        return biteEnd(z, b, "clothes", extra)
    end
    Health.wound(rec, i, kind, nil, nil, "a zombie")
    local dmg = (math.floor(Fight.roll() * 1000) / 1000) * (10 + math.floor(Fight.roll() * 10))
    Health.setPartHealth(rec, i, Health.partHealth(rec, i) - dmg)
    -- (v0.2.8) the zombie infection, by the game's chances (HN_Health). Not from the Bite
    -- test's zombie: that test puts their health back afterwards.
    if Fight.biteTest ~= b.id and Health.zombieWound(rec, kind, nil, function(m) return math.floor(Fight.roll() * m) end) then
        extra.infected = true
        HN.dlog(name .. " is infected")
    end
    if Store.get(b.id) == nil then return biteEnd(z, b, "wound", extra) end -- (an infection that kills at once)
    HN.log(name .. " is " .. Fight.WOUND_WORDS[kind] .. " on the " .. part .. " by a zombie" ..
        (pos == 0 and " (from behind)" or "") .. (n > 1 and (" (" .. n .. " on them)") or ""))
    HN.tryOnce("fight.pain", Voice.say, body, rec, Fight.PAIN_CLIP[kind])
    HN.tryOnce("fight.flinch", Bump.flinch, body, rec, st, pos == 0)
    biteEnd(z, b, "wound", extra)
    HN.news(rec, st, Fight.WOUND_NEWS[kind]) -- (v0.2.14: pressure)
    if pos == 0 then HN.news(rec, st, "behind") end -- (v0.2.26)
    st.woundAt = HN.now() -- (v0.2.20: for the Kite test)
    Health.checkDeath(rec)
end

-- Four times a second per survivor, after Fight.react: zombies that are after them and
-- within biting reach start a bite. Returns how many started.
function Fight.bitten(body, rec, st, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, lines, started = Fight.LOOK_R * Fight.LOOK_R, Fight.BITE_LINES, 0
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then
            local zom = zo[i]
            local b = bites[zom]
            if b ~= nil and b.hit and now >= b.restAt then
                bites[zom] = nil
                b = nil
            end
            if b == nil and lines > 0 and not zom:isDead() and zom:getCurrentSquare() ~= nil then
                local reach = zom:isCrawling() and Fight.CRAWL_REACH or Fight.BITE_REACH
                if HN.dist2(x, y, zom:getX(), zom:getY()) <= reach * reach and Fight.onto(zom, body, rec.id)
                    and not zom:isStaggerBack() and not zom:isKnockedDown()
                    and Fight.PUSHED[tostring(zom:getCurrentStateName())] == nil then
                    lines = lines - 1
                    if body:CanSee(zom) == true then
                        zom:setVariable(Fight.BITE_HIT_VAR, false)
                        zom:setBumpType(Fight.biteMove(st, zom:isCrawling()))
                        bites[zom] = { z = zom, id = rec.id, body = body, rec = rec, st = st, t = now, hit = false, restAt = 0 }
                        Fight.count = Fight.count + 1
                        started = started + 1
                        HN.dlog("a zombie goes to bite " .. Store.fullName(rec))
                    end
                end
            end
        end
    end
    return started
end

-- (v0.2.25, Joe: "zombies play the wrong animation when attacking an npc on the ground")
-- Which bite move: down on its knees for someone lying there or only just getting up,
-- else the standing one (still falling, they are not down there yet). A crawler has its
-- own animations: as before.
function Fight.biteMove(st, crawler)
    local d = st.down
    if d ~= nil and d.phase ~= "fall" and not crawler then return Fight.BITE_LOW_VAR end
    return Fight.BITE_VAR
end

-- Bites in the air, every frame while there are any (from Fight.onTick).
local function biteTick(now)
    for z, b in pairs(bites) do
        if not b.hit then
            local gone = z:isDead() or z:getCurrentSquare() == nil
            if gone or z:getVariableBoolean(Fight.BITE_HIT_VAR) then
                biteLand(z, b, false)
            elseif now - b.t >= Fight.BITE_HIT_MS then
                biteLand(z, b, true)
            end
            if b.hit then
                Fight.count = Fight.count - 1
                b.restAt = HN.now() + Fight.BITE_REST_MS
            end
        end
    end
end

-- Forget every bite (a new game, or the tests).
function Fight.resetBites()
    for z, b in pairs(bites) do
        if not b.hit then Fight.count = Fight.count - 1 end
        bites[z] = nil
    end
end

-- Every frame, from the mod's one OnTick hook: one compare unless a swing is in the air.
function Fight.onTick()
    if Fight.count <= 0 then return end
    local now = HN.now()
    biteTick(now)
    -- (v0.2.44) set for a blow at one coming fast: has the moment come?
    for id, a in pairs(arms) do
        local body, z = a.body, a.z
        if body:getCurrentSquare() == nil or z:isDead() or z:getCurrentSquare() == nil or now > a.untilMs
                or a.st.swinging or a.st.down ~= nil or not a.st.stand then
            disarm(id)
        else
            local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
            -- No pace is taken for granted. The one from the two looks only starts them
            -- off: from then on it is measured from the frames themselves, so one that
            -- slows is waited for, one that stops is not swung at, and one that speeds
            -- up is met sooner. The time the blow takes is the learned one, read now.
            local startD, dt = a.startD, now - a.t0
            if dt >= Fight.LEAD_RE_MS then
                local c = (a.d0 - d) * 1000 / dt
                if c < 0 then c = 0 elseif c > Fight.LEAD_MAX then c = Fight.LEAD_MAX end
                startD = a.reach + c * (a.shove and Fight.leadMs.shove or Fight.leadMs.swing) / 1000
            end
            if d <= startD then
                disarm(id)
                local led = d - a.reach
                if led < 0 then led = 0 end
                if a.shove then
                    HN.tryOnce("fight.ledShove", Fight.shove, body, a.rec, a.st, z, led)
                else
                    HN.tryOnce("fight.ledSwing", Fight.swing, body, a.rec, a.st, z, led)
                end
            end
        end
    end
    for id, s in pairs(swings) do
        local body = s.body
        if body:getCurrentSquare() == nil then
            finish(id, s) -- the body went away mid-swing
        elseif not s.hit then
            if body:getVariableBoolean(s.hitVar) then
                land(id, s, false)
            elseif now - s.t >= s.hitMs then
                land(id, s, true)
            end
        elseif not body:getVariableBoolean(s.onVar) or now - s.t >= s.endMs then
            finish(id, s)
        end
    end
end

return Fight
