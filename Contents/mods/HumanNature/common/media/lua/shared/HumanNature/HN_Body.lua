-- Human Nature: zombie bodies (the costume).
--
-- Read from the 42.23 jar:
--  * createZombie(x, y, z, desc, palette, dir) (LuaManager global) calls
--    VirtualZombieManager.createRealZombieAlways directly. It has NO zombies-disabled
--    check. addZombiesInOutfit does: it refuses when zombies are None unless the game
--    runs in debug mode. So Human Nature builds bodies with createZombie.
--  * setUseless(true): IsoZombie.RespondToSound returns early, spotting sets the target
--    to nil and returns, and ZombieIdleState skips random wandering. No target means
--    no chase and no bite.
--  * setInvulnerable(true) is god mode (the same flag addZombiesInOutfit's
--    isInvulnerable sets). Keeps the record's person alive while there is no
--    fighting code yet.
--  * Removal like vanilla's debug menu: removeFromWorld() then removeFromSquare().
--    removeFromWorld also releases the body from the population manager.
--    removeFromSquare sets the current square to nil, which is how we spot a body
--    the engine took away.
--  * Also set (matches what ProjectSurvivors does, checked in the 42.23 jar):
--    setNoTeeth(true): IsoZombie treats a no-teeth zombie as unable to bite, so even if
--    something gives the body a target it can't bite. setDressInRandomOutfit(false):
--    stops the engine dressing the body at random if our own dressing fails.
--  * Tag: animation variable "HumanNature" = true (setVariable, like A-Life's
--    "ALifeActor"). Not ModData, not saved; a recycled zombie object has its variables
--    cleared (VirtualZombieManager reuse path), so the tag can't follow it.
--  * (v0.2.23, Joe: "zombies stopped attacking and vice versa") The switches are not
--    all cleared. IsoZombie.resetForReuse takes back "invulnerable" and "no teeth",
--    but leaves useless, "zombies don't attack" and aiming as they were. The game keeps
--    old zombie objects and hands them out again, so a body we let go of came back
--    later as an ordinary-looking zombie that bit nobody, and that our survivors
--    skipped (the shared scan leaves out useless ones). Body.release takes them back,
--    every time a body is let go of: put away, dead, or taken by the game.
--  * (v0.3.7, Joe: "some of the test zombies have weapons in their hands. They don't use them")
--    Nor does it empty the hands: a new zombie came along with the bat of the survivor who had that
--    body before. Body.release empties them.
--  * Bodies stay solid: never setSolid(false). Joe's call, 2026-12-16 (ProjectSurvivors
--    makes its bodies walk-through; we don't). (v0.1.134 made one exception, while
--    down after a fall; v0.1.137 took it out again: the game sets a zombie body solid
--    every frame, so it never held. Down, they are in the game's own on-the-ground
--    states instead, which is what lets you walk over them: HN_Bump.)
--  * Voice: a zombie's groan is the sound named <voice prefix> + "Voice" + A/B/C
--    (IsoZombie.getVoiceSoundName); the prefix is MaleZombie/FemaleZombie, set again by
--    every setFemaleEtc. Body.silence sets the prefix to "HumanNature", which names no
--    sound: the game logs one "no GameSound" warning per name, then plays nothing
--    (GameSounds.getOrCreateSound, FMODSoundEmitter.playSoundImpl). This stops the
--    groan before it starts, instead of cutting it off after (what A-Life and
--    ProjectSurvivors do).
--  * Look: human walk, idle and run come from our anim rules in
--    media/AnimSets/zombie (HN_Human*.xml), switched on by the HumanNature tag.
--  * Footsteps (v0.1.38, sound-plan.md stage 1): our walk, run and sprint rules carry
--    two "PlaySound" events each, naming the game's human step sound
--    (HumanFootstepsCombined). IsoGameCharacter.registerAnimEventCallbacks listens for
--    that event on every character, zombie bodies included, and plays the named sound
--    from the body's own emitter (OnAnimEvent_PlaySound -> emitter.playSoundImpl). So
--    the game times each step to the feet and no Lua runs per step. The step sound
--    picks its variant from three sound parameters (ground, shoes, pace); a zombie
--    only gets those once IsoZombie.addFootstepParametersIfNeeded() has run, which
--    the game does on a zombie's first own footstep. Ours never take one, so
--    Body.stepSound calls it: once per body, when it is built.
--
-- Call rate: create/remove run on spawn, despawn and save only. isAlive runs in the
-- 1-per-second watchdog.

local HN = require "HumanNature/HN_Core"

local Body = {}
HN.Body = Body

Body.TAG_VAR = "HumanNature"
Body.VOICE = "HumanNature"   -- a voice prefix with no sounds behind it
Body.RUN_VAR = "HNRun"       -- true = the run animation (HN_HumanRun.xml)
Body.SNEAK_VAR = "HNSneak"   -- true = the creeping walk (HN_HumanSneak.xml)
Body.SPRINT_VAR = "HNSprint" -- with HNRun: the sprint animation (HN_HumanSprint.xml)
Body.BACK_VAR = "HNBack"     -- "1h" / "2h" = walking backwards with the weapon up (HN_HumanBack1H.xml, ...2H.xml); "" = not
Body.BACK_PLAYED_VAR = "HNBackPlayed" -- set by those rules half way through, so a test can tell the move played
Body.AIM_VAR = "HNAim"       -- "1h" / "2h" = standing with the weapon up (HN_HumanAim1H.xml, ...2H.xml); "" = not
Body.AIM_PLAYED_VAR = "HNAimPlayed"
Body.HOLD_VAR = "HNHold"     -- (v0.2.82) "handgun" / "rifle" = a gun is out, held low unless HNAim says up (HN_HumanHoldHandgun.xml, ...Rifle.xml); "" = no gun out
-- (v0.2.31, Joe: "npcs also turn slowly") How fast a body turns. The game gives every
-- character 1 at a walk (a zombie body too), and 2 to a player who is walked along a
-- route at a run and to anyone turning to get round something in their way
-- (IsoGameCharacter.applyDeltas). A survivor is always walked along a route, so they
-- get the 2: an about-turn in about half a second where it took a whole one.
Body.TURN = 2
Body.TURN_ZOMBIE = 1 -- what the game gives a zombie: put back when a body is let go of

-- Mute the zombie voice. Call after anything that calls setFemaleEtc (dressing does).
function Body.silence(body)
    local d = body:getDescriptor()
    if d ~= nil and d:getVoicePrefix() ~= Body.VOICE then d:setVoicePrefix(Body.VOICE) end
end

-- The hook for traits (a stiff back, a bad leg): how fast this body turns.
function Body.turnRate(body) return Body.TURN end

function Body.setRunning(body, on)
    body:setVariable(Body.RUN_VAR, on == true)
end

-- Pace: 0 walk, 1 run, 2 sprint. Sprint sets both flags, so the sprint rule (four
-- conditions) outranks the run rule (three). 2 engine calls, only on a change of pace.
-- (v0.1.120) each body's pace as last set (body -> 0 walk, 1 run, 2 sprint), plain Lua,
-- so the bump check (HN_Bump) looks only at the runners. Cleared when a body goes.
Body.paces = {}

function Body.setPace(body, pace)
    Body.paces[body] = pace
    body:setVariable(Body.RUN_VAR, pace >= 1)
    body:setVariable(Body.SPRINT_VAR, pace >= 2)
    -- running or sprinting is never quiet: the creep rule must not tie with the run rule
    if pace >= 1 then body:setVariable(Body.SNEAK_VAR, false) end
end

-- (v0.2.15, combat-plan.md piece 11, stage P0) Walking backwards with the weapon up:
-- kind = "1h" or "2h", or nil to stop. An ordinary walk order to a spot behind them is
-- then a walk backwards. At a walk only (the run rules sit under it).
-- (v0.2.16) What keeps them facing the same way is the game's own "aiming" switch, set
-- here. v0.2.15 leaned only on the rule switching the game's "walking backwards" flag
-- on, and in game that failed two walks in three: the flag comes on only once the rule
-- has started playing, and until then the game's path walker turns the body to face
-- its next step. An aiming character it does not turn at all (PathFindBehavior2.update:
-- isAiming() skips every turn; for a zombie body isAiming() is this one field, and
-- nothing else that reads it applies to a melee zombie body). It is what a player is
-- doing when they walk backwards with a weapon up. The rule still sets the flag.
-- While it is on, nobody but our own code turns them: whoever sets it faces them, and
-- must clear it, or a body left with it set walks everywhere backwards.
-- 2 engine calls, only when it changes.
function Body.setBack(body, kind)
    body:setVariable(Body.BACK_VAR, kind or "")
    HN.tryOnce("body.hold", Body.hold, body, kind ~= nil)
end
function Body.hold(body, on) body:setIsAiming(on) end

-- (v0.2.15) Standing with the weapon up: kind = "1h" or "2h", or nil to stop.
function Body.setAim(body, kind)
    body:setVariable(Body.AIM_VAR, kind or "")
end
-- (v0.2.84) Loading a gun at a walk: pose = the reload step's move for the hands
-- (HN_HumanGunWalk*.xml) with the legs left to the walk (HN_HumanGunWalkLegs.xml), or
-- nil for neither. 2 engine calls, only when it changes (the caller remembers).
Body.GUNWALK_VAR, Body.GUNLEGS_VAR = "HNGunWalk", "HNGunLegs"
function Body.setGunWalk(body, pose)
    body:setVariable(Body.GUNWALK_VAR, pose or "")
    body:setVariable(Body.GUNLEGS_VAR, pose ~= nil)
end
-- (v0.2.82) A gun is out ("handgun" or "rifle"), or not (nil). 1 engine call.
function Body.setHold(body, kind)
    body:setVariable(Body.HOLD_VAR, kind or "")
end

-- (v0.3.3) How long their stride is: 1 the usual, on a walk or a run (HN_HumanWalk.xml,
-- HN_HumanRun.xml). For keeping pace with others without breaking into a jog. 1 engine call, only
-- when it changes by enough to see (the caller remembers it in st).
-- It must be SET on every body: the game reads 1 for a name nobody ever used, but it uses old zombie
-- bodies again, and on those a name used before reads 0: they stood with their feet nailed to the
-- floor (the second Shape test of a game, 2026-12-24).
Body.STRIDE_VAR = "HNStride"
function Body.plainStride(body) body:setVariable(Body.STRIDE_VAR, 1) end
function Body.setStride(body, st, v)
    v = v or 1
    local old = st.stride or 1
    if v ~= 1 and math.abs(v - old) < 0.04 or v == old then return end
    st.stride = v ~= 1 and v or nil
    body:setVariable(Body.STRIDE_VAR, v)
end

-- Creeping (v0.1.52): the quiet walk a survivor uses to get away from a sound or past
-- a zombie they know is near (HN_HumanSneak.xml: the player's own sneak walk, no
-- footstep sound). 1 engine call, only when it changes.
function Body.setQuiet(body, on)
    body:setVariable(Body.SNEAK_VAR, on == true)
end

-- (v0.1.116, Joe's sleep test: a survivor stood still for good) A body must never
-- be built on a square someone can't stand on (furniture, a wall). There the game's
-- route finder has nowhere to start from: every walk stalls at once and the stuck
-- handling loops for ever. The v0.1.114 lying-down crash had left one on a chair,
-- and the save kept that spot. The nearest free square, ring by ring, up to
-- Body.FREE_R tiles out: at most (2r+1)^2 square reads, only when the square is
-- blocked (once per body built, or per stuck walk).
Body.FREE_R = 4

function Body.isStandable(sq)
    return sq ~= nil and sq:isFree(false) and sq:TreatAsSolidFloor() and not sq:isWaterSquare()
end

function Body.freeNear(x, y, z, r)
    local cell = getCell()
    if cell == nil then return nil end
    for d = 0, r or Body.FREE_R do
        local best, best2 = nil, nil
        for dx = -d, d do
            for dy = -d, d do
                if math.abs(dx) == d or math.abs(dy) == d then
                    local sq = cell:getGridSquare(x + dx, y + dy, z)
                    if Body.isStandable(sq) then
                        local d2 = dx * dx + dy * dy
                        if best2 == nil or d2 < best2 then best, best2 = sq, d2 end
                    end
                end
            end
        end
        if best ~= nil then return best end
    end
    return nil
end

-- Returns body, or nil and a reason.
function Body.create(x, y, z)
    local cell = getCell()
    if cell == nil then return nil, "no cell" end
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil then return nil, "square " .. x .. "," .. y .. "," .. z .. " is not loaded" end
    if not Body.isStandable(sq) then
        local f = Body.freeNear(x, y, z)
        if f ~= nil then
            HN.log("square " .. x .. "," .. y .. " can't be stood on (furniture?): body built at " .. f:getX() .. "," .. f:getY())
            x, y = f:getX(), f:getY()
        end
    end
    local body = HN.tryOnce("body.create", function()
        return createZombie(x + 0.5, y + 0.5, z, nil, 0, IsoDirections.S)
    end)
    if body == nil then return nil, "createZombie returned nothing" end
    Body.quiet(body)
    Body.stepSound(body)
    HN.tryOnce("body.stride", Body.plainStride, body)
    return body
end

-- Give the body the sound parameters the human step sound reads (see the header).
-- 1 engine call, once per body, when it is built. Its own guard: if the call ever
-- fails, bodies are still built and kept quiet, only the steps may sound plain.
function Body.stepSound(body)
    HN.tryOnce("body.stepSound", function()
        body:addFootstepParametersIfNeeded()
    end)
end

function Body.quiet(body)
    HN.tryOnce("body.quiet", function()
        body:setDressInRandomOutfit(false)
        body:setUseless(true)
        body:setNoTeeth(true)
        body:setTarget(nil)
        body:setInvulnerable(true)
        -- (v0.2.0) the game's own bite breaks on a zombie body (it reads a player's
        -- moodles and wounds), and a zombie a survivor hits takes the body as its
        -- target. With this flag IsoZombie.getShouldAttack never starts the attack.
        body:setZombiesDontAttack(true)
        body:setVariable(Body.TAG_VAR, true)
    end)
    HN.tryOnce("body.turn", Body.turn, body)
end

-- (v0.2.31) Their turning speed (see Body.TURN). 1 engine read; 1 call more only when
-- it is not what it should be (a new body, or the game set it again).
function Body.turn(body)
    local want = Body.turnRate(body)
    if body:getTurnDelta() ~= want then body:setTurnDelta(want) end
end

-- Cheap re-check, run by the watchdog: if anything gave the body a target, clear it.
function Body.keepQuiet(body)
    if body:getTarget() ~= nil then
        body:setTarget(nil)
    end
    if not body:isUseless() then
        body:setUseless(true)
    end
    if not body:isNoTeeth() then
        body:setNoTeeth(true)
    end
    HN.tryOnce("body.turn", Body.turn, body) -- (v0.2.31: a body from a save, or one the game set again)
    Body.silence(body)
end

-- A Human Nature body, live or left over: our tag only. "Useless with no teeth" would
-- also match other NPC mods' bodies (ProjectSurvivors sets both), and the stray sweep
-- must never remove those. Used by the stray sweep.
function Body.isNpcBody(z)
    return z:getVariableBoolean(Body.TAG_VAR) == true
end

-- (v0.2.23) This zombie object is not one of our bodies any more: take back what
-- Body.quiet and the fighting walk set on it and the game would leave on (see the
-- header). 8 engine calls, once per body let go of.
function Body.release(body)
    Body.paces[body] = nil
    HN.tryOnce("body.release", function()
        body:setUseless(false)
        body:setNoTeeth(false)
        body:setInvulnerable(false)
        body:setZombiesDontAttack(false)
        body:setIsAiming(false)
    end)
    -- (v0.2.31) on its own, so that a failure here can't stop the five above
    HN.tryOnce("body.unturn", function() body:setTurnDelta(Body.TURN_ZOMBIE) end)
    HN.tryOnce("body.hands", function()
        if body:getPrimaryHandItem() ~= nil then body:setPrimaryHandItem(nil) end
        if body:getSecondaryHandItem() ~= nil then body:setSecondaryHandItem(nil) end
    end)
end

function Body.remove(body)
    if body == nil then return end
    Body.release(body)
    -- (v0.1.130) its breathing and any other sound it plays stop with it
    HN.tryOnce("body.quiet", function() body:getEmitter():stopAll() end)
    HN.tryOnce("body.remove", function()
        body:removeFromWorld()
        body:removeFromSquare()
    end)
end

function Body.isAlive(body)
    if body == nil then return false end
    if body:getCurrentSquare() == nil then return false end
    if body:isDead() then return false end
    return true
end

-- A free, solid-floor square on the same level, between rMin and rMax tiles from
-- (cx, cy). Tries a handful of random spots. Runs on spawn only.
function Body.findFreeSquare(cx, cy, z, rMin, rMax)
    local cell = getCell()
    if cell == nil then return nil end
    for _ = 1, 24 do
        local dx = ZombRand(rMax * 2 + 1) - rMax
        local dy = ZombRand(rMax * 2 + 1) - rMax
        local d2 = dx * dx + dy * dy
        if d2 >= rMin * rMin and d2 <= rMax * rMax then
            local sq = cell:getGridSquare(cx + dx, cy + dy, z)
            if sq ~= nil and sq:isFree(false) and sq:TreatAsSolidFloor() and not sq:isWaterSquare() then
                return sq
            end
        end
    end
    return nil
end

return Body
