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

-- Every frame, from the mod's one OnTick hook: one compare unless a swing is in the air.
function Fight.onTick()
    if Fight.count <= 0 then return end
    local now = HN.now()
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
