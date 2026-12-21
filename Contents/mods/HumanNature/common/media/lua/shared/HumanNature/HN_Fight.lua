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
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Bump = require "HumanNature/HN_Bump"
local Carry = require "HumanNature/HN_Carry"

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
    return base * s * 2 * (s / Fight.BODY_STRENGTH) / Fight.SHOVE_DIV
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
function Fight.inReach(body, z)
    if z == nil or z:isDead() or z:getCurrentSquare() == nil then return false, "it is gone" end
    if z:isOnFloor() then return false, "it is on the floor" end
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) then return false, "it is on another floor" end
    local reach = Fight.REACH + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > reach * reach then return false, "it is out of reach" end
    return true
end

-- Start a shove at this zombie. Returns true, or false and why not.
function Fight.shove(body, rec, st, z)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local ok, why = Fight.inReach(body, z)
    if not ok then return false, why end
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.SHOVE_HIT_VAR, false)
    body:setVariable(Fight.SHOVE_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeShove")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " shoves a zombie")
    return true
end

-- How long they rest after a shove (game ms). The one hook for traits.
function Fight.rest(rec) return Fight.REST_MS end

-- Is this zombie after this survivor? The game's own target, or our chase list.
function Fight.after(z, body, id)
    return z:getTarget() == body or Chase.chasing(z) == id
end

-- Four times a second per survivor (see the header): shove a zombie that is after
-- them and within arm's reach. Returns true when a shove started.
function Fight.react(body, rec, st, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return false end
    if st.fightRestAt ~= nil and now < st.fightRestAt then return false end
    if st.swinging or st.down ~= nil or st.asleep then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, reach2 = Fight.LOOK_R * Fight.LOOK_R, Fight.START_REACH * Fight.START_REACH
    local best, bestD = nil, nil
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then
            local zom = zo[i]
            -- the scan can be a second old: where is it now, and is it still one to shove
            if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                local d2 = HN.dist2(x, y, zom:getX(), zom:getY())
                if d2 <= reach2 and (bestD == nil or d2 < bestD) and not zom:isOnFloor() and Fight.after(zom, body, rec.id) then
                    best, bestD = zom, d2
                end
            end
        end
    end
    if best == nil then return false end
    if not Fight.free(body, st, rec.id) then return false end
    if body:CanSee(best) ~= true then return false end
    st.fightSeenAt = now -- (for the Shove test: when it was first in reach)
    return Fight.shove(body, rec, st, best) == true
end

-- The moment of impact.
local function land(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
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
    local knock = Fight.roll() * 100 < Fight.knockChance(rec, st, behind)
    body:setCriticalHit(knock)
    z:Hit(Fight.hands(), body, Fight.shoveDamage(rec), true, Fight.SHOVE_MOD)
    body:setCriticalHit(false)
    last.hit, last.knock, last.behind = true, knock, behind
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each)
    Skills.gain(rec, "Strength", Fight.XP_SHOVE, "shoving")
    local how = knock and "and knocks it down" or "back"
    HN.log(name .. " shoves a zombie " .. how .. (behind and " (from behind)" or ""))
end

local function finish(id, s)
    swings[id] = nil
    Fight.count = Fight.count - 1
    s.st.fightRestAt = HN.now() + Fight.rest(s.rec)
    s.st.swinging = nil
    -- a walk they were given mid-shove (a flight, an order): now
    local o = s.order
    if o ~= nil and s.body:getCurrentSquare() ~= nil then
        s.order = nil
        Walk.go(s.body, s.rec, s.st, o[1], o[2], o[3], o[4], o[5], o[6])
    end
    if s.body:getCurrentSquare() ~= nil then
        s.body:setVariable(Fight.SHOVE_VAR, false)
        s.body:setVariable(Fight.SHOVE_HIT_VAR, false)
    end
end

-- Drop a swing in the air (the body is rebuilt or removed).
function Fight.cancel(id)
    local s = swings[id]
    if s ~= nil then finish(id, s) end
end

function Fight.swinging(id) return swings[id] ~= nil end

-- A walk order while a shove is in the air: kept, the last one wins (see the header).
Walk.swingHook = function(body, rec, st, x, y, z, viaX, viaY, why)
    local s = swings[rec.id]
    if s == nil then st.swinging = nil return false end
    s.order = { x, y, z, viaX, viaY, why }
    return true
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

-- The weapon level the game would read for them. 0 until they hold weapons (stage 7).
-- The one hook for it.
function Fight.weaponLevel(rec) return 0 end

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
                and HN.dist2(x, y, zom:getX(), zom:getY()) <= on2 and Fight.after(zom, body, rec.id) then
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
    if st.down ~= nil then return biteEnd(z, b, "they are down") end
    local strength, rear, drag = Fight.lore()
    local n = Fight.onThem(body, rec)
    if n < 1 then n = 1 end
    local fx, fy = body:getDotWithForwardDirection(bx + 1, by), body:getDotWithForwardDirection(bx, by + 1)
    local pos = Flee.inFront(zx - bx, zy - by, fx, fy)
    local extra = { n = n, pos = pos }
    if drag and n >= (Fight.DRAG[strength] or 3) then
        HN.log(name .. " is dragged down by " .. n .. " zombies")
        biteEnd(z, b, "dragged down", extra)
        if Fight.onKilled ~= nil then HN.tryOnce("fight.killed", Fight.onKilled, rec, "dragged down by zombies") end
        return
    end
    if pos == 2 and not crawler and n <= 3 and r100() < Fight.defendChance(rec, st, n, strength) then
        z:setStaggerBack(true)
        HN.log(name .. " beats a zombie off")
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
    Health.checkDeath(rec)
end

-- Four times a second per survivor, after Fight.react: zombies that are after them and
-- within biting reach start a bite. Returns how many started.
function Fight.bitten(body, rec, st, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0 end
    if st.down ~= nil then return 0 end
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
                if HN.dist2(x, y, zom:getX(), zom:getY()) <= reach * reach and Fight.after(zom, body, rec.id)
                    and not zom:isStaggerBack() and not zom:isKnockedDown()
                    and Fight.PUSHED[tostring(zom:getCurrentStateName())] == nil then
                    lines = lines - 1
                    if body:CanSee(zom) == true then
                        zom:setVariable(Fight.BITE_HIT_VAR, false)
                        zom:setBumpType(Fight.BITE_VAR)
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
    for id, s in pairs(swings) do
        local body = s.body
        if body:getCurrentSquare() == nil then
            finish(id, s) -- the body went away mid-swing
        elseif not s.hit then
            if body:getVariableBoolean(Fight.SHOVE_HIT_VAR) then
                land(id, s, false)
            elseif now - s.t >= Fight.HIT_MS then
                land(id, s, true)
            end
        elseif not body:getVariableBoolean(Fight.SHOVE_VAR) or now - s.t >= Fight.END_MS then
            finish(id, s)
        end
    end
end

return Fight
