-- Human Nature: getting better by doing (needs-progression-plan.md, stage 3, v0.1.62).
--
-- XP for what survivors already do, by the game's own rules (Joe's call 3: exactly a
-- player's rate), through one door: Skills.gain, which scales it the way a player's
-- XP is scaled (job and trait knacks, Fast and Slow Learner, the world's XP setting;
-- see HN_Skills).
--
-- The rules, read from the game (42.23):
--  * Running or sprinting (XpUpdate.onPlayerMove): once a second of REAL time, a 1 in
--    20 chance of 1 XP in Fitness and, separately, in Sprinting (IsoPlayer.isRandXp
--    rolls on the real clock). We add the average instead of rolling: 0.05 XP per real
--    second running, in each. The game also asks "not out of breath"; survivors have
--    no breath yet (stage 6), so for now that always holds.
--  * Sneaking (IsoZombie.spottedNew): for each zombie whose spotting check runs on a
--    sneaking, moving player that it could not see, a 1 in 1100 chance per game tick
--    of 1 XP in Sneaking and, separately, in Lightfooted, scaled to game time
--    (Rand.Next(1100 x GameTime.getInvMultiplier)). That is 48 / 1100 = 0.0436 XP per
--    game second per zombie (about 2.6 a minute). Ours: per zombie within 15 tiles on
--    their floor that is not following them (a following zombie has noticed them),
--    4 counted at most, while they creep and move. Per GAME second, as in the game.
--  * Nimble (moving while aiming) and Strength (walking loaded, hitting) wait for
--    fighting and carrying.
--  * Shooting (v0.2.90; XpUpdate.onWeaponHitXp, told by CombatManager for a target that
--    was not missed): 1 Aiming XP for each one hit, x2.7 below Aiming 5. A miss earns
--    nothing. A gun gives no Strength or Fitness.
--  * Loading (v0.2.90): 4 Reloading XP for a magazine put in or a round put in the gun
--    (ISInsertMagazine, ISReloadWeaponAction); from Reloading 5 on, 1 XP one time in 3.
--    A round pushed into a magazine (ISLoadBulletsInMagazine): 4 XP one time in 2, and
--    from Reloading 5 on 1 XP one time in 5. Racking and taking a magazine out: nothing.
--    We add the average instead of rolling, as for running.
--  * Traits that follow Fitness and Strength: on a level change in either, the
--    game's rule (Traits.follow): Weak, Feeble, Stout, Strong; Unfit, Out of Shape,
--    Fit, Athletic. One console line when a trait comes or goes.
--
-- Call rates:
--  * Learn.steps: from the footstep check in HN_Sound (every 2 s of game time per
--    survivor with a body, standing or moving). Plain math: two clock reads and a
--    compare; Skills.gain twice when running; when creeping, one pass over the
--    shared zombie scan (math only, stops after 4 found) and Skills.gain twice.
--    No game call except the real clock (getTimestampMs).
--  * Learn.shot, Learn.load: once per shot that hits, once per round or magazine put
--    in (HN_Gun tells them). Table math.
--  * Learn.onLevel: on a level-up, which is rare. A short table walk.
--  * Learn.selfTest: on command only.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Flee = require "HumanNature/HN_Flee"
local Chase = require "HumanNature/HN_Chase"
local Sound = require "HumanNature/HN_Sound"

local Learn = {}
HN.Learn = Learn

Learn.RUN_XP = 0.05            -- XP per real second running, in Fitness and in Sprinting
Learn.SNEAK_XP = 48 / 1100     -- XP per game second per unaware zombie, in Sneak and in Lightfoot
Learn.SNEAK_RANGE = 15         -- tiles: zombies this near count
Learn.SNEAK_MAX = 4            -- zombies counted at most
Learn.GAP_CAP_MS = 4000        -- longest gap one check may count (a pause, a skipped check)

-- (v0.2.90) What a shot that hits, and each step of loading, teaches: below level 5,
-- and from level 5 on.
Learn.GOOD_AT = 5
Learn.SHOT_XP = { 2.7, 1 }
Learn.LOAD_XP = { insert = { 4, 1 / 3 }, round = { 4, 1 / 3 }, fill = { 2, 1 / 5 } }

local function byLevel(rec, id, two)
    if (Skills.level(rec, id) or 0) < Learn.GOOD_AT then return two[1] end
    return two[2]
end
function Learn.shot(rec)
    return Skills.gain(rec, "Aiming", byLevel(rec, "Aiming", Learn.SHOT_XP), "shooting")
end
-- what: "insert" (a magazine into the gun), "round" (a round into the gun) or "fill" (a
-- round into a magazine). Anything else teaches nothing.
function Learn.load(rec, what)
    local two = Learn.LOAD_XP[what]
    if two == nil then return 0 end
    return Skills.gain(rec, "Reloading", byLevel(rec, "Reloading", two), "loading")
end

-- How many zombies within SNEAK_RANGE on this floor are not following this survivor.
-- Plain math over the shared scan (HN_Flee). Stops at SNEAK_MAX.
function Learn.unaware(recId, x, y, z)
    local zn, zx, zy, zz, zo = Flee.zombies()
    local r2, n = Learn.SNEAK_RANGE * Learn.SNEAK_RANGE, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = zx[i] - x, zy[i] - y
            if dx * dx + dy * dy <= r2 and Chase.chasing(zo[i]) ~= recId then
                n = n + 1
                if n >= Learn.SNEAK_MAX then return n end
            end
        end
    end
    return n
end

-- kind: nil (standing), "walk", "run", "sprint" or "sneak". now: game ms.
function Learn.steps(body, rec, st, kind, now, x, y, z)
    local real = getTimestampMs()
    local rgap, ggap = 0, 0
    if st.lRealAt ~= nil then rgap = real - st.lRealAt end
    if st.lGameAt ~= nil then ggap = now - st.lGameAt end
    st.lRealAt, st.lGameAt = real, now
    if rgap > Learn.GAP_CAP_MS then rgap = Learn.GAP_CAP_MS end
    if ggap > Learn.GAP_CAP_MS * 2 then ggap = Learn.GAP_CAP_MS * 2 end
    if kind == "run" or kind == "sprint" then
        if rgap > 0 then
            local xp = Learn.RUN_XP * rgap / 1000
            Skills.gain(rec, "Fitness", xp, kind)
            Skills.gain(rec, "Sprinting", xp, kind)
        end
    elseif kind == "sneak" then
        if ggap > 0 then
            local n = Learn.unaware(rec.id, x, y, z)
            if n > 0 then
                local xp = Learn.SNEAK_XP * n * ggap / 1000
                Skills.gain(rec, "Sneak", xp, "sneak")
                Skills.gain(rec, "Lightfoot", xp, "sneak")
            end
        end
    end
end

-- A level changed: the traits that follow Fitness and Strength.
function Learn.onLevel(rec, id, new, old)
    if Traits.FOLLOW[id] == nil then return end
    local gained, lost = Traits.follow(rec, id, new)
    local who = Store.fullName(rec)
    for i = 1, #lost do HN.dlog(who .. " is no longer " .. Traits.nameOf(lost[i])) end
    if gained ~= nil then HN.dlog(who .. " is now " .. Traits.nameOf(gained)) end
end

-- The test window's "XP x100" switch. Returns the new state.
function Learn.setFast(on)
    if on then Skills.debugMult = 100 else Skills.debugMult = 1 end
    HN.log("XP x100 " .. (on and "on" or "off"))
    return on
end

---------------------------------------------------------------------------
-- One-click self-test (on command only). Uses a scratch copy of the survivor:
-- nothing about the real person changes. Returns lines; the last is the summary.
---------------------------------------------------------------------------
function Learn.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res = pcall(fn)
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "learn test " .. n .. " ok: " .. what
        elseif good then
            lines[#lines + 1] = "learn test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "learn test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function scratch()
        local s = { id = "learnTest" .. n, first = "Test", last = "Copy", sk = {}, kn = {}, tr = {} }
        for k, v in pairs(rec.kn or {}) do s.kn[k] = v end
        for i = 1, #(rec.tr or {}) do s.tr[i] = rec.tr[i] end
        return s
    end
    local mult = Skills.debugMult
    Skills.debugMult = 1
    step("the four skills are in the game's list, with costs", function()
        for _, id in ipairs({ "Fitness", "Sprinting", "Sneak", "Lightfoot" }) do
            if Skills.costs(id) == nil then return id .. " missing" end
        end
        return true
    end)
    step("learning speed follows the knack (none x0.25, Sprinting never slower)", function()
        local s = { id = "learnSpeed", sk = {}, kn = {}, tr = {} }
        local w = Skills.worldMult("Sneak")
        if math.abs(Skills.learn(s, "Sneak") - 0.25 * w) > 1e-6 then return "Sneak " .. Skills.learn(s, "Sneak") end
        if math.abs(Skills.learn(s, "Sprinting") - Skills.worldMult("Sprinting")) > 1e-6 then return "Sprinting " .. Skills.learn(s, "Sprinting") end
        s.kn.Sneak = 3
        if math.abs(Skills.learn(s, "Sneak") - 1.66 * w) > 1e-6 then return "Sneak knack 3 " .. Skills.learn(s, "Sneak") end
        return true
    end)
    step("2 seconds of running: Fitness and Sprinting XP", function()
        local s = scratch()
        local fake = { lRealAt = getTimestampMs() - 2000, lGameAt = HN.now() - 2000 }
        Learn.steps(body, s, fake, "run", HN.now(), 0, 0, 0)
        local f, sp = Skills.xp(s, "Fitness"), Skills.xp(s, "Sprinting")
        if f <= 0 or sp <= 0 then return "Fitness " .. f .. ", Sprinting " .. sp end
        return true
    end)
    step("walking gives no XP", function()
        local s = scratch()
        local fake = { lRealAt = getTimestampMs() - 2000, lGameAt = HN.now() - 2000 }
        Learn.steps(body, s, fake, "walk", HN.now(), 0, 0, 0)
        if s.sk.Fitness ~= nil or s.sk.Sprinting ~= nil then return "got XP" end
        return true
    end)
    step("creeping past a zombie: Sneaking and Lightfooted XP; none with no zombie", function()
        local zn, zx, zy, zz = Flee.zombies()
        local s = scratch()
        local fake = { lRealAt = getTimestampMs() - 2000, lGameAt = HN.now() - 2000 }
        if zn > 0 then
            -- stand the scratch copy on the first zombie from the scan
            Learn.steps(body, s, fake, "sneak", HN.now(), zx[1] + 1, zy[1], zz[1])
            if Skills.xp(s, "Sneak") <= 0 or Skills.xp(s, "Lightfoot") <= 0 then return "no XP next to a zombie" end
        end
        local s2 = scratch()
        local fake2 = { lRealAt = getTimestampMs() - 2000, lGameAt = HN.now() - 2000 }
        Learn.steps(body, s2, fake2, "sneak", HN.now(), -100000, -100000, 0)
        if s2.sk.Sneak ~= nil then return "XP with no zombie near" end
        return true
    end)
    step("Fitness 9 makes them Athletic, Strength 1 Weak", function()
        local s = scratch()
        Traits.follow(s, "Fitness", 9)
        Traits.follow(s, "Strength", 1)
        if not Traits.has(s, "base:athletic") or not Traits.has(s, "base:weak") then return "traits: " .. table.concat(s.tr, ", ") end
        Traits.follow(s, "Fitness", 5)
        if Traits.has(s, "base:athletic") then return "Athletic kept at Fitness 5" end
        return true
    end)
    step("a shot that hits and loading a gun teach; a rack and an eject do not", function()
        local s = { id = "learnShot", sk = {}, kn = { Aiming = 1, Reloading = 1 }, tr = {} }
        local wa, wr = Skills.worldMult("Aiming"), Skills.worldMult("Reloading")
        Learn.shot(s)
        if math.abs(Skills.xp(s, "Aiming") - 2.7 * wa) > 1e-4 then return "a hit gave " .. Skills.xp(s, "Aiming") .. " Aiming" end
        Learn.load(s, "rack")
        Learn.load(s, "eject")
        if s.sk.Reloading ~= nil then return "racking taught them" end
        Learn.load(s, "insert")
        Learn.load(s, "round")
        Learn.load(s, "fill")
        if math.abs(Skills.xp(s, "Reloading") - 10 * wr) > 1e-4 then return "loading gave " .. Skills.xp(s, "Reloading") .. " Reloading" end
        return true
    end)
    step("quick and clumsy hands, sharp eyes and the axe man count", function()
        local G, F = HN.Gun, HN.Fight
        local function who(t) return { id = "learnHands", sk = {}, kn = {}, tr = { t } } end
        local none, quick, slow = who("base:none"), who("base:dextrous"), who("base:allthumbs")
        if G.aimTime(quick, 25) ~= 20 or G.aimTime(slow, 25) ~= 30 or G.aimTime(none, 25) ~= 25 then
            return "aiming time " .. G.aimTime(quick, 25) .. ", " .. G.aimTime(none, 25) .. ", " .. G.aimTime(slow, 25)
        end
        local far = { dist = 12, delay = 0, aiming = 0, hit = 50, perkMod = 4, minSight = 2, maxSight = 6 }
        local plain = G.chance(far)
        G.eyes(who("base:eagleeyed"), far)
        if G.chance(far) <= plain then return "Eagle Eyed shoots no better far off" end
        local axe = { w = { kind = "2handed", perk = "Axe" } }
        if F.rest(who("base:axeman"), axe, nil) >= F.rest(none, axe, nil) then return "the axe man swings no faster" end
        return true
    end)
    Skills.debugMult = mult
    lines[#lines + 1] = "LEARN TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

-- Wiring (once, at load).
Skills.listen(function(rec, id, new, old) Learn.onLevel(rec, id, new, old) end)
Sound.stepHook = function(body, rec, st, kind, now, x, y, z)
    HN.tryOnce("learn.steps", Learn.steps, body, rec, st, kind, now, x, y, z)
end

return Learn
