-- Human Nature: running into people and walls (v0.1.120).
--
-- Joe (2026-12-20): "when either the npc or pc is running, and bumps into the npc or
-- another npc, they shoulder check, and theres a chance to trip, depending on
-- jog/sprint. just like vanilla game logic when referring to the player running into
-- zombies. npcs should also, when sprinting, collide with objects if they dont stop
-- running in time, potentially falling, just like a player does".
--
-- The game's own rules, read from the 42.23 jar:
--  * A player running into a character (IsoMovingObject.separate): only while
--    running (WalkSpeed over 0.2, running half a second), and (v0.1.123, read again)
--    only when sprinting, or within 1.5 s of a bump already under way: a jog alone
--    never starts one. (v0.1.120 read that test the wrong way round.) bumpNbr goes up by one; n = 10 - 3 x bumpNbr +
--    Fitness + Strength - 2 x Drunk; Clumsy -5, Graceful +5, Very Underweight -8,
--    Underweight -4, Obese -8, Overweight -4; lower back pain over 20 takes
--    (pain - 20) / 20 more; n is kept between 1 and 80. They fall when sprinting, or
--    on Rand.Next(n) == 0; otherwise a shoulder check, left or right by which side
--    the other is on (getBumpedType). The player's moves: Bob_Run_BumpL / R,
--    Bob_RunStumble (with the FallLight sound), then the floor and Bob_GetUp_Front.
--  * A player sprinting head-on into a wall (IsoMovingObject.checkHitWall: collided
--    on the side they face, not something they vault): always the "collide" state,
--    Bob_SprintIntoWall, on their back, then Bob_GetUp_Back. Jogging into a wall
--    only stops you.
--
-- What we do with them:
--  * You running into a survivor: HN_Block lets you close enough to touch
--    (v0.1.124: no wall while you run). v0.1.120 left your side to the game's own bump, but Joe's test
--    (2026-12-20): "nah i still just run into them and glitch a bit, not colliding or
--    having animations". The game never bumps a jogging player (above), so now we
--    start it ourselves, by Joe's rule: jogging, a shoulder check or a trip at 1 in n;
--    sprinting, a trip (Bump.playerRunInto, your own Fitness, Strength, drink and
--    traits). It is the game's own bump we start (BumpType, BumpFall), so you get the
--    player's own moves, sounds and getting up. If the game bumped you first (a
--    sprint), we leave yours be. The survivor you hit is shouldered too (Bump.hit).
--  * A survivor jogging or sprinting into another survivor: the same rule with the
--    runner's own Fitness, Strength and traits (no drink or pain yet: 0). The one
--    hit is shouldered; if both were running, both roll.
--  * A survivor sprinting head-on into a wall: the same as a player.
--  * Down: they lie a moment and get up (v0.1.137: the game's own knock-down, below). While down
--    they can't walk: an order or a flight given meanwhile is kept and carried out
--    when they are up (Walk.downHook); the goals wait (Goals.busy).
--  * (v0.1.121) Survivors and zombies, as a player and zombies (Joe: "Rule, no
--    collision ... players cant get body blocked by zombies, just grabbed or when
--    sprinting, they collide"). What the game does, read from the jar: a moving
--    player is never pushed (IsoPlayer.isPushedByForSeparate); a zombie in the way
--    moves ITSELF aside (separate). Our survivors are zombie bodies, so the game has
--    them and zombies push each other evenly, and a crowd could hold a survivor up.
--    Lua can't change who the game pushes, so we do the zombie's part first: a
--    zombie touching a walking survivor is set aside (out to Bump.ZR) before the
--    game's own push, which then has nothing left to do. A survivor standing still
--    can be pushed, as a player standing still can. Running into a zombie: the
--    player's rule above (a shoulder check or a trip; sprinting always trips).
--    Grabs come with fighting.
--  * (v0.1.122, Joe: "npc's should be aware of this, and think before they sprint
--    right past a zombie. be smart about it") A sprint into a zombie is a sure fall,
--    a jog only a chance (1 in n, as above), a walk none (it gives way). So while
--    sprinting, a survivor who knows of a zombie close ahead on their way (within
--    Bump.AHEAD tiles along it and Bump.PASS tiles to the side; what they have seen,
--    heard or felt: Flee's known spots) eases to a jog to get past it, or to a walk
--    if even a jog would likely trip them (their n is Bump.WALK_N or less: unfit,
--    clumsy, heavy). The better risk wins: with a zombie right behind them (within
--    Bump.CHASED_R) they keep sprinting. Bump.carefulHook (nil today) is where traits
--    and skill will shape it later.
--
-- Animations: our rule files (idle and pathfind) on the HNBumpL, HNBumpR, HNHit and
-- HNHitBehind variables, priority 40, the player's own moves. Falls: see below.
--
-- (v0.1.137, Joe: "i still cant walk over them when downed") Going down is the game's
-- own knock-down now, not ours. Until now the fall, the lying and the getting up were
-- our own animations played on a body the game still held to be standing (its idle
-- state), and that state takes a zombie body off the floor again EVERY frame
-- (ZombieIdleState.execute: setOnFloor(false) unless it crawls), so "on the floor"
-- never took: the console check said "on the floor false, state ZombieIdleState" the
-- whole time they lay there, and a standing zombie body is one the game pushes you
-- off. So now we only ask for the fall (setKnockedDown, as the game does to a zombie
-- it knocks down) and the game's own states do the rest: fall down, on the ground,
-- get up. In those three states the game never pushes anyone off the body
-- (IsoZombie.isSolidForSeparate), it is on the floor (walk over it, stomp it), and it
-- gets up by itself. Our part: which fall to play (the HNTrip, HNWall, HNKnockBack and
-- HNKnockFront variables pick the player's own move in AnimSets falldown/, priority 41),
-- the side they land on (setFallOnFront: the game's lying and get-up rules go by it; the
-- get-up moves are the player's, AnimSets getup-fromOnBack/ and getup-fromOnFront/),
-- how long they lie (the body's own timer, Bump.DOWN_UNITS), and watching which of the
-- three states the body is in (Bump.EVERY frames, one read) to know when they are up.
-- The game's rule that comes with it: a body someone stands on does not get up
-- (ZombieOnGroundState: isBeingSteppedOn starts its timer again).
-- (v0.1.125, Joe: "they show zombie animations on collision") When you jog into a
-- survivor the game also bumps their body (its BumpType), and the zombie "bumped" state
-- played a zombie's stagger. Our rules in bumped/ play a person's reaction there, and
-- hand the state its finish flag; our own is dropped while the game's plays (one body
-- read a frame while shouldered), so it is not played twice.
-- (v0.1.126, Joe: "they do a weird little half jog away") The one run into used the
-- runner's bump, a jogging stride. Now they flinch as a player does when hit standing:
-- Bob_HitReact_01, or Bob_HitReactBehind_01 from behind (HNHit / HNHitBehind in idle
-- and pathfind, HN_HumanBumped / HN_HumanBumpedBehind in bumped, on the game's
-- FromBehind). The runner keeps the running bump.
--
-- (v0.2.22, Joe: "if a zombie stands on top of the npc, they stand up and then trip")
-- Getting up, they carried on with their flight at the sprint they fell in, and the
-- zombie over them was "run into" in that same frame, before they had taken a step:
-- four falls in a row in his console. The game asks that a player be moving and have
-- been running before a bump counts (IsoMovingObject.separate: WalkSpeed over 0.2 and a
-- runningTime, both nothing after a fall), so for Bump.UP_MS after getting up they run
-- into nobody. The zombie still steps aside for them.
--
-- Call rate: every frame (from the mod's one OnTick hook, in HN_Runtime), but it does
-- next to nothing unless a survivor is walking near a zombie (v0.1.121: the zombies
-- within 3 tiles are picked from the shared scan every 15 frames, then 2 position
-- reads each a frame; a zombie set aside costs 4 writes) or running,
-- shouldering or down. Running survivors (Body.paces, plain Lua) are checked against
-- the other bodies every Bump.EVERY frames (2 position reads per body pair on the
-- same floor), and a sprinting one against walls every frame (5 game reads). A
-- survivor shouldering: a clock compare and 3 body reads a frame for the second or so
-- it lasts (is the game reacting too?). A survivor down (v0.1.137): one body read
-- (its state) every Bump.EVERY frames; the game does the rest.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Health = require "HumanNature/HN_Health" -- (v0.1.127: a trip can hurt)

local Bump = {}
HN.Bump = Bump

Bump.EVERY = 4          -- frames between checks of running survivors against others
Bump.R = 0.5            -- two bodies this close (middle to middle, tiles) touch
Bump.ZR = 0.55          -- (v0.1.121) a zombie touching a walking survivor is set aside to this
Bump.ZNEAR_R = 3        -- (v0.1.121) zombies this near a walking survivor are watched ...
Bump.ZNEAR_EVERY = 15   -- ... picked again from the zombie scan every this many frames
Bump.AHEAD = 4          -- (v0.1.122) a zombie this far ahead along the way ...
Bump.PASS = 1.5         -- ... and this close to the side of it is one they would brush past
Bump.CHASED_R = 2       -- (v0.1.122) a zombie this close behind: keep sprinting
Bump.WALK_N = 2         -- (v0.1.122) n this low: even a jog would likely trip them, so a walk
Bump.carefulHook = nil  -- (v0.1.122) fn(rec, st, cap) -> the pace to use instead; traits later
Bump.PERSON_PASS = 0.75 -- (v0.2.88) a slower person this close to the side of their way is in it ...
Bump.PERSON_NEAR = 1.5  -- ... this near ahead: a walk to get round them; out to Bump.AHEAD: no faster than a jog
Bump.PERSON_CROSS = 1.5 -- (v0.2.89) ... someone moving across their way or toward them: this wide (they will be nearer in a moment)
Bump.PERSON_SPRINT = 1.5 -- (v0.2.89) at a sprint they look this many times as far ahead (a second covers more ground)
Bump.SAME_WAY = 0.5     -- (v0.2.89) going the same way: their headings agree this much or more (60 degrees)
Bump.peopleHook = nil   -- (v0.2.88) fn(rec, st, cap) -> the pace to use instead; traits later
Bump.REPEAT_MS = 1500   -- a jog bumps at most this often (a sprint: no wait)
Bump.CHAIN_MS = 3000    -- bumps closer together than this count up (bumpNbr)
Bump.SHOULDER_MS = 800  -- a shoulder check lasts this long (game time)
Bump.HIT_MS = 1200      -- (v0.1.126) being shouldered: the flinch lasts at most this long
Bump.FALL_WAIT_MS = 3000 -- (v0.1.137) the game hasn't taken them down by then: they keep their feet
Bump.UP_MS = 1000       -- (v0.2.22) just up from a fall: this long before they can run into anyone (ours: the time to get going)
Bump.DOWN_UNITS = 60    -- (v0.1.137) lying there: the body's own get-up timer (30 a second: 2 s)
Bump.STAGGER_UNITS = 58 -- (v0.1.137) shoved: the whole stagger (the game's own time cuts it at half) ...
Bump.STAGGER_BEHIND_UNITS = 52 -- ... and from behind (the two clips' lengths, 30 a second)
Bump.bodies = nil       -- id -> body (set by HN_Runtime)
Bump.states = nil       -- fn(id) -> walk state (set by HN_Runtime)
Bump.on = true

local VARS = { "HNBumpL", "HNBumpR", "HNHit", "HNHitBehind", "HNTrip", "HNWall", "HNKnockBack", "HNKnockFront" }
local busy = {}         -- id -> true while shouldering or down (so OnTick has work)
local frame = 0

local you = {}          -- (v0.1.123) player number -> { at, bumps } (see Bump.playerRunInto)

function Bump.reset()
    busy, frame, you = {}, 0, {}
end

local function name(rec) return Store.fullName(rec) end

-- The game's n (see the header): 1 to 80. bumps = this bump's number in a row.
function Bump.chanceN(rec, bumps)
    local n = 10 - bumps * 3 + (Skills.level(rec, "Fitness") or 0) + (Skills.level(rec, "Strength") or 0)
    if Traits.has(rec, "base:clumsy") then n = n - 5 end
    if Traits.has(rec, "base:graceful") then n = n + 5 end
    if Traits.has(rec, "base:very underweight") then n = n - 8 end
    if Traits.has(rec, "base:underweight") then n = n - 4 end
    if Traits.has(rec, "base:obese") then n = n - 8 end
    if Traits.has(rec, "base:overweight") then n = n - 4 end
    if n > 80 then n = 80 end
    if n < 1 then n = 1 end
    return n
end

-- Do they fall? Sprinting: always (the game's rule). roll(n) = a whole number 0..n-1.
function Bump.falls(rec, bumps, sprinting, roll)
    if sprinting then return true end
    local n = Bump.chanceN(rec, bumps)
    return (roll or ZombRand)(n) == 0
end

local function setOnly(body, var)
    for i = 1, #VARS do body:setVariable(VARS[i], VARS[i] == var) end
end

-- Stop where they are (the walk is kept to carry on later).
local function halt(body, rec, st)
    local d = st.down
    if d ~= nil and d.goal == nil and rec.goalX ~= nil then
        d.goal = { rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY }
    end
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    HN.tryOnce("bump.halt", function()
        body:getPathFindBehavior2():cancel()
        body:setVariable("bPathfind", false)
        body:setMoving(false)
    end)
end

-- Down: how = "trip" (onto their front), "wall" (onto their back), or (v0.1.129)
-- "knockback" (knocked down from the front: onto their back) or "knockfront" (from
-- behind: onto their front). cause = what hurt them, for their wounds (nil: a fall).
local ANIM = { trip = "HNTrip", wall = "HNWall", knockback = "HNKnockBack", knockfront = "HNKnockFront" }
local ON_BACK = { wall = true, knockback = true }
function Bump.fall(body, rec, st, how, why, cause)
    if st.down ~= nil then return end
    st.down = { phase = "fall", at = HN.now(), how = how }
    HN.news(rec, st, "down") -- (v0.2.14: pressure, only while they know of a zombie)
    st.shoulder = nil
    halt(body, rec, st)
    -- (v0.1.129) if the game's own bump is still playing on them (you sprinted into
    -- them), end it now, so the fall plays at once
    if how == "knockback" or how == "knockfront" then
        HN.tryOnce("bump.endGameBump", function()
            if body:isBumped() then body:setVariable("BumpAnimFinished", true) end
        end)
    end
    setOnly(body, ANIM[how] or "HNTrip")
    -- (v0.1.137) ask the game for its own knock-down (see the header): the side they
    -- land on, no rag doll (ours is the player's move), nothing left of an earlier hit
    -- that would send them another way (a hit reaction, a stagger, the side the last
    -- blow came from), then knocked down. The body stays solid: the game's own states
    -- are what let you over it.
    HN.tryOnce("bump.knock", function()
        body:setFallOnFront(not ON_BACK[how])
        body:setUsePhysicHitReaction(false)
        body:setHitReaction("")
        body:setStaggerBack(false)
        body:setPlayerAttackPosition("")
        body:setKnockedDown(true)
    end)
    busy[rec.id] = true
    HN.log(name(rec) .. " " .. why)
    -- (v0.1.127) a trip can hurt, as a player's does (HN_Health: a scratch, or a deep
    -- wound on a part already scratched). A wall doesn't, as for a player. (v0.1.129)
    -- Being knocked down hurts the same way.
    if how ~= "wall" then
        local i, kind = HN.tryOnce("bump.hurt", Health.fall, rec, nil, nil, cause)
        if i ~= nil then
            HN.log(name(rec) .. " hurts their " .. Health.PARTS[i].name .. " in the fall: " .. (kind == "dw" and "a deep wound" or "a scratch"))
        end
    end
end

-- A shoulder check: side = "left" or "right".
function Bump.shoulder(body, rec, st, side)
    if st.down ~= nil then return end
    st.shoulder = HN.now() + Bump.SHOULDER_MS
    st.gameBump = nil
    if side == "left" then setOnly(body, "HNBumpL") else setOnly(body, "HNBumpR") end
    busy[rec.id] = true
end

-- (v0.1.126) Shouldered by a runner: the player's own flinch when hit, standing
-- (Bob_HitReact_01, or Bob_HitReactBehind_01 from behind), not the runner's jogging
-- bump (Joe's test of v0.1.125: "they do a weird little half jog away").
-- (v0.2.53) The flinch goes with what they hold: the game has the player's flinch for
-- empty or one-handed hands, for a two-handed weapon and for a heavy one, and playing the
-- empty-handed one on someone holding a bat looked stiff. Bump.holdHook (set by HN_Fight)
-- says what they hold: "2handed", "heavy", or anything else for the plain flinch. Our
-- rules HN_HumanHit*2H / *Heavy read it from the body's HNHold.
Bump.holdHook = nil -- fn(rec, body) -> the kind of weapon in hand, or nil
Bump.HOLDS = { ["2handed"] = true, heavy = true }
function Bump.flinch(body, rec, st, behind)
    if st.down ~= nil then return end
    st.shoulder = HN.now() + Bump.HIT_MS
    st.gameBump, st.staggerSet = nil, nil
    local hold = nil
    if Bump.holdHook ~= nil then hold = HN.tryOnce("bump.hold", Bump.holdHook, rec, body) end
    if not Bump.HOLDS[hold] then hold = "" end
    body:setVariable("HNHold", hold)
    if behind then setOnly(body, "HNHitBehind") else setOnly(body, "HNHit") end
    busy[rec.id] = true
end

-- (v0.2.55, Joe after pushing and hitting one: "neither seem right for animations") A
-- push, or a blow with weight behind it, rocks them back a step. Until v0.2.51 the
-- game did this to the body itself, inside the part of its hit we now stop
-- (IsoZombie.hitConsequences -> CombatManager.processHit: a stagger, or a zombie's hit
-- reaction); since then a push only made them flinch on the spot, and the hit trace
-- showed exactly that ("idle ... our flinch"). So we start the stagger ourselves, the
-- way the game does: the direction away from the one who did it, the force, which side
-- it came from, and the game's stagger flag. The body then goes into the game's stagger
-- state, where our human stagger rules play (AnimSets staggerback/HN_HumanStagger*),
-- and the timer code in Bump.update lets the whole move play.
-- force: 0 to 1, how far it sends them (the game's own: a push by the pusher's
-- strength, a weapon by its push-back number). False when they are down or still
-- reacting to the last one (nobody is locked in place).
-- Call rate: once per push or heavy blow that lands.
Bump.STAGGER_MS = 2000 -- the human stagger move is just under 2 s
-- (v0.2.57, Joe: "i pushed him, barely moveed. hit him with a hammer, he flew back")
-- How far a stagger carries them is how much of the stagger move plays: the game moves
-- the body by the move's own steps for as long as its stagger state lasts
-- (StaggerBackState: the state's timer, 30 units a second; the game's own is 20 to 30
-- units, and the force does nothing else). We had been giving every stagger the whole
-- move, 58 units, about three tiles: so a hammer tap threw them across the room. Now
-- the time is by the force: Bump.STEP_UNITS for the least, Bump.FAR_UNITS more at full
-- force. Even strength or a bat (0.5) is 25 units, under half the move.
Bump.STEP_UNITS = 10
Bump.FAR_UNITS = 30
Bump.STAGGER_PAD_MS = 300 -- they have their feet again this long after the state ends
function Bump.staggerUnits(force)
    local f = force or 0.5
    if f < 0 then f = 0 end
    if f > 1 then f = 1 end
    return Bump.STEP_UNITS + Bump.FAR_UNITS * f
end

-- (v0.2.56, Joe: "pushing shouldnt always push them soo far back. shoould be a strength
-- difference") How hard a push lands: the pusher's Strength against theirs. Even
-- strength is 0.5; each level of difference moves it 0.1; never quite nothing and never
-- more than 1. It is how far they go (Bump.staggerUnits). (v0.2.57) Someone your equal
-- or weaker always gives ground; only someone stronger than you can stand theirs and
-- just flinch, likelier the stronger they are (Bump.pushChance: the force over the even
-- mark). The hook for traits and for their state (hurt, tired, braced).
-- (v0.2.58, Joe: "fitness should be a modifer too") Fitness counts as well, at half the
-- weight of Strength: Strength is what you put into the push, Fitness is how well you
-- drive it and how well they keep their feet. Each level of Fitness between you moves
-- it 0.05.
Bump.PUSH_EVEN = 0.5
Bump.PUSH_STEP = 0.1
Bump.PUSH_FIT_STEP = 0.05
Bump.PUSH_MIN = 0.05
function Bump.pushForce(rec, st, strength, fitness)
    local theirs = Skills.level(rec, "Strength") or 5
    local theirFit = Skills.level(rec, "Fitness") or 5
    local f = Bump.PUSH_EVEN + ((strength or 5) - theirs) * Bump.PUSH_STEP + ((fitness or 5) - theirFit) * Bump.PUSH_FIT_STEP
    if f < Bump.PUSH_MIN then f = Bump.PUSH_MIN end
    if f > 1 then f = 1 end
    return f
end
-- (v0.2.61, combat-plan.md piece 7, stage H6, first half) A push can put them on the
-- floor. The game's own rule for a shove on a person (CombatManager, the shove's
-- "critical" chance): 20 in 100, + 2 for each level of the pusher's Strength, - 5 for
-- each level of the pusher's Endurance moodle and of Heavy Load, - 1.3 for each level
-- of Panic, + 5 from behind. Ours differs in one thing, by Joe's call on pushes ("should
-- be a strength difference", "fitness should be a modifer too"): the Strength counted
-- is the pusher's over theirs (2 a level), and Fitness the same at half (1 a level), so
-- at even build it is the game's plain 20. Never under 0.
-- moods = { endurance = , load = , panic = } the pusher's moodle levels (0 when unread).
-- The hook for traits and for their state.
Bump.SHOVE_DOWN = 20
function Bump.shoveDownChance(rec, st, strength, fitness, moods, behind)
    moods = moods or {}
    local c = Bump.SHOVE_DOWN
        + 2 * ((strength or 5) - (Skills.level(rec, "Strength") or 5))
        + 1 * ((fitness or 5) - (Skills.level(rec, "Fitness") or 5))
        - 5 * (moods.endurance or 0) - 5 * (moods.load or 0) - 1.3 * (moods.panic or 0)
    if behind then c = c + 5 end
    if c < 0 then c = 0 end
    return c
end
-- A player's moodle levels for the rule above (0 for one that cannot be read).
function Bump.moodsOf(p)
    local m = { endurance = 0, load = 0, panic = 0 }
    pcall(function() m.endurance = p:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) end)
    pcall(function() m.load = p:getMoodles():getMoodleLevel(MoodleType.HEAVY_LOAD) end)
    pcall(function() m.panic = p:getMoodles():getMoodleLevel(MoodleType.PANIC) end)
    return m
end

-- (v0.2.62, combat-plan.md piece 7, stage H7) Pinned. A survivor who is down cannot get
-- up while you stand on them: that is the game's own rule for a body on the ground,
-- and until now that was the end of it. Joe's call (2026-12-20): "their Strength and
-- health against yours. Strong and healthy, they throw you off and get up; weak or
-- badly hurt, they stay pinned."
-- While you stand on one who is lying there, every Bump.PIN_TRY_MS they try. Their
-- build (Strength plus half Fitness) times their health share, against yours times
-- yours: even is 50 in 100 a try, each point of difference 10 in 100, nothing at 5
-- points under and certain at 5 over (Bump.pinChance, the hook for traits). When it
-- works, you are staggered off them (the game's own stagger on a player: the bump
-- type "stagger", back if they are in front of you, forward if behind; no fall, no
-- wound) and their lying time is ended, so they get up.
-- Call rate: Bump.stoodOn is called about twice a second, only while a player stands
-- on someone who is down; it does its sum once per PIN_TRY_MS.
Bump.PIN_TRY_MS = 2000
Bump.PIN_EVEN = 0.5
Bump.PIN_STEP = 0.1
function Bump.pinChance(rec, st, strength, fitness, yourHealth)
    local theirs = ((Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5) / 2) * Health.overall(rec) / 100
    local yours = ((strength or 5) + (fitness or 5) / 2) * (yourHealth or 100) / 100
    local c = Bump.PIN_EVEN + (theirs - yours) * Bump.PIN_STEP
    if c < 0 then c = 0 end
    if c > 1 then c = 1 end
    return c
end
-- You are staggered away from this body (the game's stagger on a player).
function Bump.throwOff(p, body)
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local front = fx * (body:getX() - px) + fy * (body:getY() - py) >= 0
    p:setBumpedChr(body)
    p:setLastBump(getTimestampMs())
    p:setVariable("BumpDone", false)
    p:setBumpFall(false)
    p:setBumpFallType(front and "pushedFront" or "pushedBehind")
    p:setBumpType("stagger")
end
-- A player stands on this survivor, who is down. True when they threw the player off.
function Bump.stoodOn(p, body, rec, st, now, roll)
    local d = st.down
    if d == nil or d.phase ~= "down" then return false end
    if d.pinAt ~= nil and now - d.pinAt < Bump.PIN_TRY_MS then return false end
    d.pinAt = now
    if p:isBumped() or p:isOnFloor() then return false end
    local hp = 100
    pcall(function() hp = p:getBodyDamage():getOverallBodyHealth() end)
    local c = Bump.pinChance(rec, st, Bump.strengthOf(p), Bump.fitnessOf(p), hp)
    if c > 0 and (roll or ZombRand)(100) < c * 100 then
        HN.tryOnce("bump.throwOff", Bump.throwOff, p, body)
        HN.tryOnce("bump.rise", function() body:setReanimateTimer(0) end)
        d.pinSaid = nil
        HN.log(name(rec) .. " throws you off and gets up (" .. HN.round(c * 100) .. " in 100 a try)")
        return true
    end
    if not d.pinSaid then
        d.pinSaid = true
        if c <= 0 then HN.log(name(rec) .. " is pinned under you: too weak or too hurt to throw you off")
        else HN.log(name(rec) .. " is pinned under you, and struggles (" .. HN.round(c * 100) .. " in 100 a try)") end
    end
    return false
end

-- The chance a push of this force moves them at all.
function Bump.pushChance(force)
    if force >= Bump.PUSH_EVEN then return 1 end
    return force / Bump.PUSH_EVEN
end
-- A player's Strength and Fitness levels (5 for one that cannot be read).
function Bump.strengthOf(p)
    local v = nil
    pcall(function() v = p:getPerkLevel(Perks.Strength) end)
    if type(v) ~= "number" then return 5 end
    return v
end
function Bump.fitnessOf(p)
    local v = nil
    pcall(function() v = p:getPerkLevel(Perks.Fitness) end)
    if type(v) ~= "number" then return 5 end
    return v
end
function Bump.stagger(body, rec, st, ox, oy, force, why)
    if st.down ~= nil then return false end
    if st.shoulder ~= nil and HN.now() < st.shoulder then return false end
    local dx, dy = body:getX() - ox, body:getY() - oy
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    local behind = Bump.behind(body, ox, oy)
    local units = Bump.staggerUnits(force)
    st.shoulder = HN.now() + units / 30 * 1000 + Bump.STAGGER_PAD_MS
    st.gameBump, st.staggerSet = nil, nil
    st.staggerUnits = units -- (Bump.update gives the game's stagger state this long)
    setOnly(body, nil)
    busy[rec.id] = true
    HN.tryOnce("bump.stagger", function()
        body:getHitDir():set(dx / d, dy / d)
        body:setHitForce(force or 0.5)
        body:setPlayerAttackPosition(behind and "BEHIND" or "FRONT")
        body:setHitReaction("")
        body:setStaggerBack(true)
    end)
    HN.log(name(rec) .. " " .. tostring(why))
    return true
end

-- (v0.1.126) Is (ox, oy) behind them (by facing)?
function Bump.behind(body, ox, oy)
    local x, y = body:getX(), body:getY()
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    return fx * (ox - x) + fy * (oy - y) < 0
end

-- Which side of them the other is on (the game's getBumpedType, by facing).
function Bump.side(body, ox, oy)
    local x, y = body:getX(), body:getY()
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    local cross = fx * (oy - y) - fy * (ox - x)
    if cross > 0 then return "right" end
    return "left"
end

-- (v0.2.22) Only just up from a fall, not running yet (see the header)?
function Bump.justUp(st, now) return st.upAt ~= nil and now - st.upAt < Bump.UP_MS end

-- A runner (rec, body, st) hits someone at (ox, oy): count it, roll, and either fall
-- or shoulder past. who = a few words for the console.
function Bump.runInto(body, rec, st, ox, oy, sprinting, who, roll)
    local now = HN.now()
    if st.down ~= nil or Bump.justUp(st, now) then return end
    if not sprinting and st.bumpAt ~= nil and now - st.bumpAt < Bump.REPEAT_MS then return end
    if st.bumpAt ~= nil and now - st.bumpAt < Bump.CHAIN_MS then st.bumps = (st.bumps or 0) + 1 else st.bumps = 1 end
    st.bumpAt = now
    if Bump.falls(rec, st.bumps, sprinting, roll) then
        local pace = "jogging"
        if sprinting then pace = "sprinting" end
        Bump.fall(body, rec, st, "trip", "runs into " .. who .. " " .. pace .. " and trips")
    else
        Bump.shoulder(body, rec, st, Bump.side(body, ox, oy))
        HN.log(name(rec) .. " shoulders past " .. who)
    end
end

-- Someone ran into this survivor (who = a few words): shouldered aside. (v0.1.129,
-- Joe: "they cant fall if i sprint into them, which i forgot to add") Sprinted into,
-- they can be knocked down: 1 in n, the game's trip sum on their OWN numbers (Fitness,
-- Strength, traits; Bump.chanceN). The game itself only staggers a zombie a sprinter
-- runs into, so it has no number of its own for this; the trip sum is the closest it
-- has. From the front they fall back (the player's Bob_StumbleBackFall, as when a
-- player is pushed from the front), from behind forward (Bob_WalkStumble).
function Bump.knockedDown(rec, roll)
    return (roll or ZombRand)(Bump.chanceN(rec, 1)) == 0
end
function Bump.hit(body, rec, st, ox, oy, who, sprinting, roll)
    if st.down ~= nil then return end
    if sprinting and Bump.knockedDown(rec, roll) then
        local how = "knockback"
        if Bump.behind(body, ox, oy) then how = "knockfront" end
        Bump.fall(body, rec, st, how, "is knocked down by " .. who, "being knocked down by " .. who)
        return
    end
    if st.shoulder ~= nil and HN.now() < st.shoulder then return end
    Bump.flinch(body, rec, st, Bump.behind(body, ox, oy))
    HN.log(name(rec) .. " is shouldered by " .. who)
end

-- (v0.1.123) Your n: the game's rule (see the header) on your own numbers. Back pain
-- is left out. If a number can't be read, the plain 10 - 3 x bumps.
local function playerStats(p)
    local n = p:getPerkLevel(Perks.Fitness) + p:getPerkLevel(Perks.Strength)
        - 2 * p:getMoodles():getMoodleLevel(MoodleType.DRUNK)
    if p:hasTrait(CharacterTrait.CLUMSY) then n = n - 5 end
    if p:hasTrait(CharacterTrait.GRACEFUL) then n = n + 5 end
    if p:hasTrait(CharacterTrait.VERY_UNDERWEIGHT) then n = n - 8 end
    if p:hasTrait(CharacterTrait.UNDERWEIGHT) then n = n - 4 end
    if p:hasTrait(CharacterTrait.OBESE) then n = n - 8 end
    if p:hasTrait(CharacterTrait.OVERWEIGHT) then n = n - 4 end
    return n
end
function Bump.playerN(p, bumps)
    local ok, s = pcall(playerStats, p)
    if not ok or type(s) ~= "number" then s = 0 end
    local n = 10 - bumps * 3 + s
    if n > 80 then n = 80 end
    if n < 1 then n = 1 end
    return n
end

-- (v0.1.123) You, running, touch a survivor's body: start the game's own bump on you
-- (see the header). True if a bump was started. Once per contact: not while a bump
-- is under way or you are down, and jogging not within Bump.REPEAT_MS of the last.
function Bump.playerRunInto(p, body, sprinting, roll)
    if p:isBumped() or p:isOnFloor() then return false end
    local k = p:getPlayerNum()
    local ps = you[k]
    if ps == nil then
        ps = { bumps = 0 }
        you[k] = ps
    end
    local now = HN.now()
    if not sprinting and ps.at ~= nil and now - ps.at < Bump.REPEAT_MS then return false end
    if ps.at ~= nil and now - ps.at < Bump.CHAIN_MS then ps.bumps = ps.bumps + 1 else ps.bumps = 1 end
    ps.at = now
    local fall = sprinting or (roll or ZombRand)(Bump.playerN(p, ps.bumps)) == 0
    p:setBumpedChr(body)
    p:setLastBump(getTimestampMs())
    if fall then
        p:setVariable("BumpDone", true)
        p:setBumpFall(true)
        p:setVariable("TripObstacleType", "zombie") -- (the game's trip sound for a body)
    end
    p:setBumpType(p:getBumpedType(body))
    return true
end

-- Head-on into a wall while sprinting (the game's checkHitWall)?
local SIDE = { N = "isCollidedN", S = "isCollidedS", E = "isCollidedE", W = "isCollidedW" }
function Bump.hitWall(body)
    if not body:isCollidedThisFrame() then return false end
    local state = tostring(body:getCurrentStateName())
    if string.find(state, "Climb", 1, true) ~= nil then return false end -- (a fence or window they climb)
    local m = SIDE[tostring(body:getDir())]
    return m ~= nil and body[m](body) == true
end

-- (v0.1.121) The zombies near a walking survivor, from the shared zombie scan (Flee,
-- once a second): plain math on its numbers. list = the last list, reused.
function Bump.zombiesNear(body, list)
    list = list or { n = 0 }
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2, k = Bump.ZNEAR_R * Bump.ZNEAR_R, 0
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= r2 then
            k = k + 1
            list[k] = zo[i]
        end
    end
    for i = k + 1, list.n do list[i] = nil end
    list.n = k
    return list
end

-- (v0.1.121) A zombie touching a walking survivor steps aside (see the header); a
-- running survivor shoulders it or trips, by the player's rule.
function Bump.giveWay(body, rec, st)
    local x, y = body:getX(), body:getY()
    local list = st.zNear
    local r2 = Bump.ZR * Bump.ZR
    for i = 1, list.n do
        local zb = list[i]
        if zb ~= nil and not zb:isDead() then
            local zx, zy = zb:getX(), zb:getY()
            local dx, dy = zx - x, zy - y
            local d2 = dx * dx + dy * dy
            if d2 < r2 then
                local d = math.sqrt(d2)
                if d < 0.01 then dx, dy, d = 1, 0, 1 end
                local nx, ny = x + dx / d * Bump.ZR, y + dy / d * Bump.ZR
                zb:setX(nx); zb:setY(ny)
                zb:setLastX(nx); zb:setLastY(ny)
                local pace = Body.paces[body]
                if pace ~= nil and pace >= 1 then
                    Bump.runInto(body, rec, st, zx, zy, pace >= 2, "a zombie")
                    if st.down ~= nil then return end
                end
            end
        end
    end
end

-- (v0.1.122) Sprinting: the fastest wise pace past the zombies they know of close
-- ahead (see the header), or nil to sprint on. Once a second while a sprint is on
-- (Flee's pace), plain math over their few known zombie spots.
function Bump.carefulPace(body, rec, st, now)
    local gx, gy = rec.viaX or rec.goalX, rec.viaY or rec.goalY
    local k = st.zk
    if gx == nil or k == nil then return nil end
    local x, y = body:getX(), body:getY()
    local vx, vy = gx + 0.5 - x, gy + 0.5 - y
    local len = math.sqrt(vx * vx + vy * vy)
    if len < 0.5 then return nil end
    vx, vy = vx / len, vy / len
    local ahead, chased = false, false
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS then
            local dx, dy = k.x[s] - x, k.y[s] - y
            local along = dx * vx + dy * vy
            local side = math.abs(dx * vy - dy * vx)
            if along < 0 and dx * dx + dy * dy <= Bump.CHASED_R * Bump.CHASED_R then chased = true end
            if along >= -0.5 and along <= math.min(Bump.AHEAD, len) and side <= Bump.PASS then ahead = true end
        end
    end
    if chased or not ahead then return nil end
    local cap = 1
    if Bump.chanceN(rec, 1) <= Bump.WALK_N then cap = 0 end
    if Bump.carefulHook ~= nil then
        local c = HN.tryOnce("bump.careful", Bump.carefulHook, rec, st, cap)
        if c ~= nil then cap = c end
    end
    return cap
end
Flee.carefulHook = Bump.carefulPace

-- (v0.2.88, Joe watching a crowd run from zombies: "the amount of tripping was crazy.
-- They kept running straight into others") Running: the fastest wise pace with a
-- slower person in their way, or nil to run on. A person does not run through
-- someone they can see in front of them: they slow, and at a walk nobody is run into.
-- Someone ahead going the same way at their pace or faster is not in the way. With a
-- zombie right behind them (Bump.CHASED_R) they run on, as past a zombie.
-- Call rate: once a second while they run (Flee's pace): plain math over the bodies
-- that are built, two reads each.
function Bump.peoplePace(body, rec, st, now)
    local gx, gy = rec.viaX or rec.goalX, rec.viaY or rec.goalY
    if gx == nil or Bump.bodies == nil then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local vx, vy = gx + 0.5 - x, gy + 0.5 - y
    local len = math.sqrt(vx * vx + vy * vy)
    if len < 0.5 then return nil end
    vx, vy = vx / len, vy / len
    local k = st.zk
    if k ~= nil then
        for s = 1, Flee.SPOTS do
            local t = k.t[s]
            if t ~= nil and now - t <= Flee.MEMORY_MS then
                local dx, dy = k.x[s] - x, k.y[s] - y
                if dx * vx + dy * vy < 0 and dx * dx + dy * dy <= Bump.CHASED_R * Bump.CHASED_R then return nil end
            end
        end
    end
    local mine = Body.paces[body] or 0
    local far = Bump.AHEAD
    if mine >= 2 then far = far * Bump.PERSON_SPRINT end
    if far > len then far = len end
    local nearest = nil
    for oid, other in pairs(Bump.bodies) do
        if other ~= body and math.floor(other:getZ()) == z then
            local ox, oy = other:getX(), other:getY()
            local dx, dy = ox - x, oy - y
            local along = dx * vx + dy * vy
            if along > 0 and along <= far then
                -- (v0.2.89: the first run in a crowd still had sprinters meeting head-on
                -- and across: someone as fast as them is only out of the way if they
                -- are going the same way)
                local orec = Store.get(oid)
                local theirs, same = -1, false -- (standing)
                if orec ~= nil and orec.goalX ~= nil then
                    theirs = Body.paces[other] or 0
                    local hx, hy = (orec.viaX or orec.goalX) + 0.5 - ox, (orec.viaY or orec.goalY) + 0.5 - oy
                    local hl = math.sqrt(hx * hx + hy * hy)
                    same = hl >= 0.5 and (hx * vx + hy * vy) / hl >= Bump.SAME_WAY
                end
                local wide = Bump.PERSON_PASS
                if theirs >= 0 and not same then wide = Bump.PERSON_CROSS end
                if math.abs(dx * vy - dy * vx) <= wide and not (same and theirs >= mine) and (nearest == nil or along < nearest) then
                    nearest = along
                end
            end
        end
    end
    if nearest == nil then return nil end
    local cap = 1
    if nearest <= Bump.PERSON_NEAR then cap = 0 end
    if Bump.peopleHook ~= nil then
        local c = HN.tryOnce("bump.people", Bump.peopleHook, rec, st, cap)
        if c ~= nil then cap = c end
    end
    return cap
end
Flee.peopleHook = Bump.peoplePace

-- (v0.2.89) The way the people they can see are running from zombies, for Flee's pick
-- of a way out: st.crowdX, st.crowdY (their mean heading, full length once
-- Flee.CROWD_FULL are seen) and st.crowdN (how many). Only people in their line of
-- sight within Flee.CROWD_R tiles, on their feet, getting away, with somewhere to go.
-- Call rate: once per pick of a way out (every 4 s at most while they flee, 1 s as a
-- sprint starts): plain math over the bodies that are built, and one line-of-sight
-- call for each one near and fleeing.
function Bump.crowdWay(body, rec, st, now)
    st.crowdX, st.crowdY, st.crowdN = 0, 0, 0
    if Bump.bodies == nil then return end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2 = Flee.CROWD_R * Flee.CROWD_R
    local sx, sy, n = 0, 0, 0
    for oid, other in pairs(Bump.bodies) do
        if other ~= body and math.floor(other:getZ()) == z then
            local ox, oy = other:getX(), other:getY()
            if HN.dist2(x, y, ox, oy) <= r2 then
                local orec, ost = Store.get(oid), Bump.states(oid)
                if orec ~= nil and ost ~= nil and ost.fleeing and ost.down == nil and orec.goalX ~= nil then
                    local hx, hy = orec.goalX + 0.5 - ox, orec.goalY + 0.5 - oy
                    local len = math.sqrt(hx * hx + hy * hy)
                    if len >= 0.5 and body:CanSee(other) == true then
                        sx, sy, n = sx + hx / len, sy + hy / len, n + 1
                    end
                end
            end
        end
    end
    if n == 0 then return end
    local share = math.min(n, Flee.CROWD_FULL) / Flee.CROWD_FULL
    st.crowdX, st.crowdY, st.crowdN = sx / n * share, sy / n * share, n
end
Flee.crowdHook = Bump.crowdWay

-- Carry on after getting up: the walk they were on, or the one given while down.
local function upAgain(body, rec, st)
    local d = st.down
    st.down = nil
    st.upAt = HN.now()
    setOnly(body, nil)
    local g = d ~= nil and (d.order or d.goal) or nil
    if g ~= nil then
        Walk.go(body, rec, st, g[1], g[2], g[3], g[4], g[5], "after a fall")
    end
end

-- (v0.1.137) Which part of the game's own knock-down a body is in, by its state.
local PHASE = { ZombieFallDownState = "fall", ZombieOnGroundState = "down", ZombieGetUpState = "up" }
local function gameState(body) return tostring(body:getCurrentStateName()) end
local function onFloor(body) return body:isOnFloor() end

local function advance(id, body, rec, st, now, check)
    local d = st.down
    if d ~= nil then
        if not check then return true end
        local ph = PHASE[HN.tryOnce("bump.state", gameState, body) or ""]
        if ph ~= nil then
            if ph ~= d.phase or not d.seen then
                d.seen, d.phase, d.at = true, ph, now
                -- lying: how long is ours to say (the game's own is 1 to 3 s at random)
                if ph == "down" then
                    HN.tryOnce("bump.lie", function() body:setReanimateTimer(Bump.DOWN_UNITS) end)
                    HN.log(name(rec) .. " is on the ground")
                end
            end
        elseif d.seen then
            -- out of the three states: up, unless they are still on the floor (stomped
            -- while lying: the game's hit reaction on the floor, then lying again)
            if HN.tryOnce("bump.onFloor", onFloor, body) ~= true then
                HN.log(name(rec) .. " gets up")
                upAgain(body, rec, st)
            end
        elseif now - d.at >= Bump.FALL_WAIT_MS then
            -- the game never took them down (mid-climb, say): they keep their feet
            HN.tryOnce("bump.unknock", function() body:setKnockedDown(false) end)
            HN.log(name(rec) .. " keeps their feet")
            upAgain(body, rec, st)
        end
        return true
    end
    if st.shoulder ~= nil then
        -- (v0.1.125) the game bumped them too (you jogged into them): its bump state
        -- plays the shoulder check (AnimSets bumped/HN_HumanBumped*), so ours is dropped,
        -- or it would play a second time afterwards
        -- (v0.1.137, Joe: "they play the animation, then it glitches out and repeats
        -- again but only the last part") the same for a shove or a weapon blow: the game
        -- staggers the body or has it flinch in a state of its own (AnimSets staggerback/,
        -- hitreaction/), and ours played again after it. And the game's stagger state
        -- lasts under a second, half the player's stagger move, so it was cut short:
        -- its timer is set to the move's own length, once, when the state is seen.
        if not st.gameBump and (body:isBumped() or body:isStaggerBack() or body:hasHitReaction()) then
            st.gameBump = true
            setOnly(body, nil)
        end
        if st.gameBump and not st.staggerSet and body:isStaggerBack() and gameState(body) == "StaggerBackState" then
            st.staggerSet = true
            local units = Bump.STAGGER_UNITS
            if body:getPlayerAttackPosition() == "BEHIND" then units = Bump.STAGGER_BEHIND_UNITS end
            if st.staggerUnits ~= nil and st.staggerUnits < units then units = st.staggerUnits end -- (v0.2.57: by the force)
            body:setStateEventDelayTimer(units)
        end
        if now >= st.shoulder then
            st.gameBump = nil
            st.staggerSet = nil
            st.staggerUnits = nil
            st.shoulder = nil
            setOnly(body, nil)
            return false
        end
        return true
    end
    return false
end

function Bump.onTick()
    if not Bump.on or Bump.bodies == nil then return end
    frame = frame + 1
    local now = HN.now()
    local check = HN.mod(frame, Bump.EVERY) == 0
    -- survivors down or shouldering: move them on
    for id in pairs(busy) do
        local body = Bump.bodies[id]
        local rec = Store.get(id)
        if body == nil or rec == nil then
            busy[id] = nil
        elseif not advance(id, body, rec, Bump.states(id), now, check) then
            busy[id] = nil
        end
    end
    -- (v0.1.121) walking survivors and zombies: the zombie gives way, as to a player
    local pick = HN.mod(frame, Bump.ZNEAR_EVERY) == 0
    for id, body in pairs(Bump.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.goalX ~= nil then
            local st = Bump.states(id)
            if st ~= nil and st.down == nil then
                if pick or st.zNear == nil then st.zNear = Bump.zombiesNear(body, st.zNear) end
                if st.zNear.n > 0 then Bump.giveWay(body, rec, st) end
            end
        end
    end
    -- running survivors
    for id, body in pairs(Bump.bodies) do
        local pace = Body.paces[body]
        if pace ~= nil and pace >= 1 then
            local rec = Store.get(id)
            local st = rec ~= nil and Bump.states(id) or nil
            if st ~= nil and rec.goalX ~= nil and st.down == nil then
                local sprinting = pace >= 2
                if sprinting and not Bump.justUp(st, now) and HN.tryOnce("bump.wall", Bump.hitWall, body) == true then
                    Bump.fall(body, rec, st, "wall", "sprints into a wall and falls")
                elseif check then
                    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
                    local r2 = Bump.R * Bump.R
                    for oid, other in pairs(Bump.bodies) do
                        if oid ~= id and math.floor(other:getZ()) == z then
                            local ox, oy = other:getX(), other:getY()
                            if HN.dist2(x, y, ox, oy) < r2 then
                                local orec = Store.get(oid)
                                -- (v0.2.88) nobody runs into someone behind them: the one in
                                -- front of a runner is the one run into. Two side by side
                                -- or one on another's heels no longer both roll.
                                if orec ~= nil and not Bump.behind(body, ox, oy) then
                                    Bump.runInto(body, rec, st, ox, oy, sprinting, Store.fullName(orec))
                                    local ost = Bump.states(oid)
                                    local opace = Body.paces[other]
                                    if opace ~= nil and opace >= 1 and orec.goalX ~= nil and not Bump.behind(other, x, y) then
                                        Bump.runInto(other, orec, ost, x, y, opace >= 2, name(rec))
                                    else
                                        Bump.hit(other, orec, ost, x, y, name(rec), sprinting)
                                    end
                                end
                                break
                            end
                        end
                    end
                end
            end
        end
    end
end

-- A walk given while they are down (fleeing, an order): kept for when they are up.
Walk.downHook = function(body, rec, st, x, y, z, viaX, viaY)
    if st.down == nil then return false end
    st.down.order = { x, y, z, viaX, viaY }
    return true
end

-- (Bump.onTick is called from the mod's one OnTick hook, in HN_Runtime.)

return Bump
