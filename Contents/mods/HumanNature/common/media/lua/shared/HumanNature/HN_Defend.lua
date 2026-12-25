-- HN_Defend.lua (v0.2.59, combat-plan.md piece 7, stage H4): struck, they weigh it and
-- either get away from you or turn on you.
--
-- H3 made them remember. Here the one you struck decides what to do about it, each
-- time a blow is held against you (never for one let go as an accident).
--
-- The weighing (Defend.weigh; every part is a plain number, positive for fighting back):
--   temper      hot fights, mild does not            (their own 0 to 100, 50 is neither)
--   nerve       steady fights, shaky runs            (the same)
--   arms        their weapon's top damage against yours; empty hands count heavily
--               against fighting (fists come with shoves, H6)
--   health      their health against yours, as far as wounds show
--   body        their Strength and Fitness against yours (Fitness at half, as in a push)
--   anger       how much they hold against you already
--   fear        already scared (panic): less fight in them
-- The sum is held against a line at 0 that is blurred per person and moment (HN_Grey,
-- Defend.GREY either way), so two people in the same spot need not choose alike.
-- What you carry and how hurt you look is read off you at that moment: they have just
-- been hit by you, they are looking at you.
--
-- Getting away (Defend.startAway / update): they run to a spot Defend.STEP tiles
-- further from you, leg after leg, until they are Defend.RUN_R tiles from where they
-- last saw you or have not seen you for Defend.LOST_MS. Zombies come first: while they
-- are running from zombies (HN_Flee) this does nothing. Afterwards, for as long as the
-- grudge lasts, they keep Defend.KEEP_R tiles clear of you when they see you nearer.
--
-- Turning on you (v0.2.60, stage H5: the fight). st.foe is set and, each look:
--   * zombies first: while they run from zombies, or are down or asleep, nothing;
--   * they stop when the grudge is gone, when you are down (on the floor, knocked down
--     or dead), or when you have backed off: Defend.BACK_R tiles away, or out of their
--     sight, for Defend.BACK_MS. Joe's call: "someone only defending themselves stops
--     when you back off or go down. They defend, they do not finish you";
--   * out of reach of their weapon: they come at you (a run from Defend.CLOSE_RUN tiles,
--     else a walk), to where they see you, planned again when you have moved a tile;
--   * in reach: they stop, face you and swing (HN_Fight's swing at a person, the blow
--     proven in H1), resting between swings as after any swing;
--   * no weapon left in hand: they think again (Defend.choose), which with empty hands
--     nearly always means getting away.
-- Struck again while fighting, they weigh it again like anyone struck.
--
-- Give and take (v0.2.65, combat-plan.md piece 14, stage G1).
--   * Faster: the fight's look is Defend.fightStep, four times a second (the fight job,
--     the rate their zombie fight already has), and only for someone with st.foe set.
--     It was once a second, which left up to a second before the first swing.
--   * Giving ground: once per blow of theirs, the room they want (HN_Fight's own sum
--     for it, plus Defend.BACK_HURT for each 10 points of health they are down) is held
--     against a line of their own for that blow (HN_Grey). Over it, and you within
--     reach, they step back from you with the weapon up, as from a zombie:
--     Defend.BACK_STEP tiles, a short step when it was close. Armed only.
--   * Breaking off: when their health has fallen Defend.HURT_ASK points since they last
--     weighed it (bleeding does that too), they weigh it again without waiting to be
--     struck, and may get away.
--
-- Shoves (v0.2.63, stage H6, second half). One who turned on you with empty hands
-- fights with shoves (HN_Fight's shove at a person: a stagger, sometimes a fall, no
-- wound). An armed one shoves too when you are right on top of them
-- (Defend.CROWD tiles): too near to swing. Losing a weapon they had still makes them
-- think again.
--
-- A hostile nature (v0.2.63, stage H8). Joe's calls: "some attack first, by
-- personality, about 1 in 10, armed only"; "a hostile one gives a warning first";
-- not against someone clearly stronger; "a hostile one is different and may keep going".
--   * Who: Defend.hostile(rec), the same answer for a person all their life: about
--     Defend.HOSTILE of people, likelier the hotter their temper and the less their
--     kindness (the hook for traits and, later, for how they came to feel about you).
--   * When: armed, they see you within Defend.HOSTILE_R tiles, no zombie within
--     Defend.ZOMBIE_R of them, not already getting away from or turned on anyone, not
--     within Defend.COOL_MIN game minutes of the last time, and the same weighing as
--     for fighting back comes out for fighting (so not against someone clearly stronger).
--   * The warning: they face you and it is said over your head. Leave their sight or
--     get Defend.HOSTILE_R tiles away within Defend.WARN_MS and they let you go.
--     Still there: they come at you (the fight above).
--   * How it ends differs from self-defence: backing off does not end it, only being
--     out of their sight for Defend.LOST_MS. When you go down they stop, unless their
--     kindness is under Defend.KIND_STOP: those keep going.
-- Hitting one who is warning you is an attack like any other: they weigh it.
-- (v0.2.107) One in four of the hostile gives no warning (Defend.kills), from Defend.KILLS_R
-- tiles, and only when the weighing says they would win.
-- Data: st.warn = { who, at }; st.foe.hostile = true; rec.hosAt = game minutes when it
-- last ended; st.hos = the cached answer to Defend.hostile.
--
-- Witnesses (v0.2.67, combat-plan.md piece 14, stage G3). Joe's call (2026-12-23): "by
-- their nature": most keep clear of you, the timid leave at once, a steady kind armed
-- one steps in with a warning and fights if you strike again. One who sees you strike
-- a person (and so holds a share of it, HN_Grudge) now does one of three things,
-- weighed, in this order:
--   * steps in: armed, and the fighting-back weighing plus their kindness, less
--     Defend.NOT_MINE because it is not their fight, comes out over their line. They
--     face you and it is said over your head. Strike anyone again while they see you
--     and they come at you (a defender's fight: it ends when you back off or go down).
--     Nothing more in Defend.GUARD_MS, or you leave: it ends and they keep clear.
--   * leaves at once: little nerve, a bad thing seen (a killing most of all), already
--     frightened, against Defend.LEAVE_BAR. They get away as one struck does.
--   * keeps clear: everyone else. From now on they keep Defend.KEEP_R tiles from you
--     when they see you nearer, for as long as they hold it.
-- Call rate: once per blow of yours, per person who saw it.
--
-- Data: st.away = { who, at, legAt } while getting away; st.foe = { who, at, farAt = when
-- you were first seen backed off, gx / gy = where they last headed for you } after
-- turning on you; on the record with the grudge: rec.gr[who].did = "away" | "fight",
-- .why = the reason in words, .shy = true once they have got away (keeps clear).
--
-- Call rates: Defend.struck once per blow held against you. Defend.update rides on the
-- flee job (the same rate as their look at zombies) and returns at once for anyone who
-- holds nothing against anybody: two table reads.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Panic = require "HumanNature/HN_Panic"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Dice = require "HumanNature/HN_Dice"
local Outside = require "HumanNature/HN_Outside"

local Defend = {}
HN.Defend = Defend

-- the weights (each: points of the sum per unit of the thing)
Defend.TEMPER = 0.4     -- per point of temper over 50
Defend.NERVE = 0.4      -- per point of nerve over 50
Defend.ARMS = 15        -- per point of top damage their weapon has over yours ...
Defend.ARMS_MOST = 20   -- ... this much at most, either way
Defend.UNARMED = -30    -- empty hands
Defend.HEALTH = 0.3     -- per point of health they have over you
Defend.BODY = 3         -- per level of Strength (and half-levels of Fitness) over you
Defend.ANGER = 0.2      -- per point held against you ...
Defend.ANGER_MOST = 15  -- ... this much at most
Defend.FEAR = -15       -- already scared
Defend.GREY = 10        -- the line at 0 sits within this either way, per person and moment

Defend.STEP = 10        -- each leg: a spot this many tiles further from you
Defend.RUN_R = 14       -- this far from where they last saw you, they stop running
Defend.KEEP_R = 7       -- afterwards they keep this far from you while they hold it
Defend.NEAR = 4         -- you this near while they keep clear: they run, not walk
Defend.LEG_MS = 4000    -- a leg not finished in this long is planned again
Defend.LOST_MS = 15000  -- not seen you for this long: they stop running
Defend.HID_MS = 4000    -- (v0.2.66) out of your sight this long ...
Defend.HID_R = 6        -- ... and at least this far from where they last saw you: far enough
Defend.BACK_R = 6       -- (v0.2.60) you this far off ...
Defend.BACK_MS = 3000   -- ... or out of sight, for this long: you have backed off
Defend.CLOSE_RUN = 4    -- further than this, they come at you at a run
Defend.testBackedOff = nil -- the Duel test: true = read you as far off
Defend.BACK_HURT = 0.1  -- (v0.2.65) room wanted: this much more for each 10 points of health down
Defend.BACK_STEP = 2.5  -- a step back is this far (a short one 1.5)
Defend.HURT_ASK = 10    -- health down this much since they last weighed it: they weigh it again
Defend.testHurt = nil   -- the Duel test: true = weigh it again now, as if badly hurt
Defend.CROWD = 0.7      -- (v0.2.63) you this near an armed one: a shove, not a swing
Defend.HOSTILE = 4 / 30 -- about this share of people are hostile by nature (v0.2.107: 3 in 30 who take what they can, 1 who kills on sight)
Defend.KILLS = 0.25     -- (v0.2.107) ... of whom this share gives no warning: "the rare few that kos" (Joe, 2026-12-23)
Defend.KILLS_R = 12     -- and starts when they see you this near
Defend.testKills = nil  -- a test: true = the hostile one is of that kind
Defend.HOSTILE_R = 7    -- they start when they see you this near
Defend.ZOMBIE_R = 8     -- a zombie this near them: not now
Defend.WARN_MS = 5000   -- the warning lasts this long
Defend.COOL_MIN = 24 * 60 -- game minutes before they start again
Defend.KIND_STOP = 25   -- kindness under this: they do not stop when you go down
Defend.startHook = nil   -- (v0.2.109) fn(id): this one comes at you unprovoked (HN_Bond: who started it)
Defend.heldHook = nil    -- (v0.2.109) fn(rec, who): a gun was kept on them after the warning
Defend.testHostile = nil -- the Hostile test: true = this is a hostile one
Defend.KIND = 0.4       -- (v0.2.67) stepping in: per point of kindness over 50
Defend.NOT_MINE = 15    -- stepping in is this much harder than fighting back: it is not their fight
Defend.SEEN_HARM = 0.5  -- leaving: per point of what they saw, as held against you ...
Defend.SEEN_MOST = 15   -- ... this much at most
Defend.SEEN_KILL = 20   -- leaving: it was a killing
Defend.LEAVE_BAR = 10   -- leaving has to weigh more than this
Defend.GUARD_MS = 10000 -- one who stepped in stands guard this long with no new blow

Defend.testInputs = nil -- the Self-defence test's stand-in numbers (a table of fields)
-- (v0.2.83) A weapon of yours pointed at them. Joe, 2026-12-24: "an npc should also see
-- a weapon being pointed at them as a threat or warning. a melee when close enough".
-- They take it as pointed at them when they can see you (knowledge from sight), you
-- are in the fighting stance with a weapon in hand, they stand inside where you point
-- (Defend.AIM_COS), and they are in its reach: a gun's own range, or Defend.MELEE_R
-- tiles for anything else. They cannot know whether a gun is loaded, so any gun counts
-- as one that is. A sweep past them is nothing: it has to stay on them Defend.THREAT_MS.
-- What they do is weighed as a blow is (Defend.choose: temper, nerve, the weapons,
-- health, build, any grudge), but nobody has been hurt, so the answers are milder:
--    they would get away  ->  they back away from you, using cover, as after a blow;
--    they would fight     ->  they warn you to lower it, with their own gun up if they
--                             carry one (Defend.gunThreat). Lower it or leave and they
--                             stand easy; keep it on them Defend.WARN_MS and they come
--                             at you.
-- No grudge is added for it (Joe's call to make). All the numbers are his to change.
-- Call rate: Defend.update's (the flee job), and only for someone who sees you: two
-- game calls a look while you are not in the fighting stance, about eight while you are.
Defend.AIM_COS = 0.94        -- inside about 20 degrees of where you point
Defend.MELEE_R = 2.5         -- a hand weapon raised this near is a threat
Defend.THREAT_MS = 1000      -- on them this long before it is taken as meant; off them this long before it is over
Defend.THREAT_COOL_MS = 8000 -- after one is over, the next is not taken up sooner than this
Defend.testAim = nil         -- a test's stand-in: "gun" or "melee" = you are pointing one at them
Defend.lastThreat = nil      -- the last one taken up, for tests: { id, kind, did, why }
-- (v0.2.72, combat-plan.md piece 15, stage U5) guns in a fight with a person. HN_Gun sets
-- the three hooks; with none set everything is as it was.
Defend.GUN_WD = 3       -- a gun with rounds for it counts as a weapon of this top damage (a bat is 1.1), theirs or yours
Defend.gunArms = nil    -- fn(rec) -> that number when they carry a gun with rounds for it, else nil
Defend.gunHook = nil    -- fn(body, rec, st, player, f, d2, now) -> true: this look of the fight was the gun's
Defend.gunEnd = nil     -- fn(body, rec, st): the fight is over, the gun goes away
Defend.gunThreat = nil  -- (v0.2.82) fn(body, rec, st, on): a warning starts (the gun comes out and is pointed at you) or ends with no fight (it goes away)

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- Everything the weighing reads, as plain numbers. One place, so the test (and traits
-- later) can change what goes in without touching the sum.
function Defend.read(body, rec, st, player)
    local inp = {
        temper = Traits.personality(rec, "temper"), nerve = Traits.personality(rec, "nerve"),
        kindness = Traits.personality(rec, "kindness"),
        armed = false, theirWd = 0, yourWd = 0, theirHp = Health.overall(rec), yourHp = 100,
        theirBody = (Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5) / 2, yourBody = 7.5,
        anger = Grudge.level(rec, Grudge.key(player)), scared = Panic.scared(st),
    }
    local h = Fight.weapon(rec.id, body)
    if h ~= nil then
        inp.armed = true
        pcall(function() inp.theirWd = h.item:getMaxDamage() end)
    end
    pcall(function()
        local w = player:getPrimaryHandItem()
        if w ~= nil and instanceof(w, "HandWeapon") and w:getType() ~= "BareHands" then inp.yourWd = w:getMaxDamage() end
        -- (v0.2.72) a gun in your hand with a round in it
        if w ~= nil and instanceof(w, "HandWeapon") and w:isRanged() then
            local n = w:getCurrentAmmoCount()
            if w:haveChamber() and w:isRoundChambered() then n = n + 1 end
            if n > 0 and inp.yourWd < Defend.GUN_WD then inp.yourWd = Defend.GUN_WD end
        end
    end)
    -- (v0.2.72) and a gun of theirs with rounds for it, in hand or not
    if Defend.gunArms ~= nil then
        local wd = HN.tryOnce("defend.gunArms", Defend.gunArms, rec)
        if wd ~= nil and wd > inp.theirWd then inp.armed, inp.theirWd = true, wd end
    end
    pcall(function() inp.yourHp = player:getBodyDamage():getOverallBodyHealth() end)
    pcall(function() inp.yourBody = player:getPerkLevel(Perks.Strength) + player:getPerkLevel(Perks.Fitness) / 2 end)
    local t = Defend.testInputs
    if t ~= nil then
        for k, v in pairs(t) do inp[k] = v end
    end
    return inp
end

-- The sum, and each part of it with the words for it either way.
-- Returns score, parts = { { v = points, fight = words, away = words }, ... }.
function Defend.weigh(inp)
    local parts = {}
    local function add(v, fight, away) parts[#parts + 1] = { v = v, fight = fight, away = away } end
    add((inp.temper - 50) * Defend.TEMPER, "a hot temper (" .. HN.round(inp.temper) .. ")", "a mild temper (" .. HN.round(inp.temper) .. ")")
    add((inp.nerve - 50) * Defend.NERVE, "steady nerve (" .. HN.round(inp.nerve) .. ")", "little nerve (" .. HN.round(inp.nerve) .. ")")
    if inp.armed then
        add(clamp((inp.theirWd - inp.yourWd) * Defend.ARMS, -Defend.ARMS_MOST, Defend.ARMS_MOST), "the better weapon", "the worse weapon")
    else
        add(Defend.UNARMED, "", "empty hands")
    end
    add((inp.theirHp - inp.yourHp) * Defend.HEALTH, "in better shape than you (" .. HN.round(inp.theirHp) .. " against " .. HN.round(inp.yourHp) .. ")",
        "hurt worse than you (" .. HN.round(inp.theirHp) .. " against " .. HN.round(inp.yourHp) .. ")")
    add((inp.theirBody - inp.yourBody) * Defend.BODY, "the stronger of you two", "the weaker of you two")
    add(clamp(inp.anger * Defend.ANGER, 0, Defend.ANGER_MOST), "angry at you", "")
    if inp.scared then add(Defend.FEAR, "", "already frightened") end
    local score = 0
    for i = 1, #parts do score = score + parts[i].v end
    return score, parts
end

-- The two things that weighed most the way they chose, in words.
function Defend.reason(parts, fight)
    local a, b = nil, nil
    for i = 1, #parts do
        local p = parts[i]
        local v = fight and p.v or -p.v
        local words = fight and p.fight or p.away
        if v > 0 and words ~= "" then
            if a == nil or v > a.v then
                b = a
                a = { v = v, w = words }
            elseif b == nil or v > b.v then
                b = { v = v, w = words }
            end
        end
    end
    if a == nil then return "it could have gone either way" end
    if b == nil then return a.w end
    return a.w .. ", " .. b.w
end

-- Hostile by nature? The same answer for a person all their life. The hook for traits.
function Defend.hostile(rec)
    local t, k = Traits.personality(rec, "temper"), Traits.personality(rec, "kindness")
    local share = Defend.HOSTILE * clamp(1 + (t - k) / 50, 0, 3)
    return Dice.for01(rec, "hostile", 0) < share
end
-- (v0.2.107) Kills on sight? Only somebody hostile; the same answer all their life.
function Defend.kills(rec)
    if Defend.testKills ~= nil then return Defend.testKills == true end
    if Defend.testHostile ~= nil then return false end
    return Defend.hostile(rec) and Dice.for01(rec, "kills", 0) < Defend.KILLS
end
local function isHostile(rec, st)
    if Defend.testHostile ~= nil then return Defend.testHostile == true end
    if st.hos == nil then st.hos = Defend.hostile(rec) end
    return st.hos
end
Defend.isHostile = isHostile -- (v0.2.105: HN_Talk asks)

-- Fight back or get away? Returns "fight" or "away", the reason, the score.
function Defend.choose(body, rec, st, player, now, inp)
    local score, parts = Defend.weigh(inp or Defend.read(body, rec, st, player))
    local fight = Grey.over(rec, st, "defend.fight", score, Defend.GREY, now)
    local why = Defend.reason(parts, fight)
    if Grey.close(score, Defend.GREY) then why = why .. "; a close call" end
    return fight and "fight" or "away", why, score
end

-- One leg of getting away: a free spot about Defend.STEP tiles off, away from (px, py).
-- (v0.2.66, combat-plan.md piece 14, stage G2) It was the first free spot straight away
-- from you, so they ran in a line across open ground. Now five ways are weighed
-- (straight away, and 40 and 80 degrees to either side), as their flight from zombies
-- weighs its ways:
--   + how nearly it is "away from you" (the cosine of the turn, x Defend.AWAY_W);
--   + Defend.HID_W when a wall stands between you and that spot (out of your sight);
--   - Defend.SHUT_W when the straight way there from where they stand is walled off
--     (the walk would have to go round).
-- So a corner or a doorway to the side beats open ground straight ahead. The game is
-- asked two line checks per way, ten a leg at most, and a leg is planned every few
-- seconds only by someone getting away from a player. True when a walk was started.
Defend.AWAY_W = 1
Defend.HID_W = 0.8
Defend.SHUT_W = 0.5
local TURNS = { 0, 0.7, -0.7, 1.4, -1.4 }
function Defend.startAway(body, rec, st, px, py, now, pace)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = x - px, y - py
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    dx, dy = dx / d, dy / d
    local best, bestScore, bestHid = nil, nil, false
    for i = 1, #TURNS do
        local c, s = math.cos(TURNS[i]), math.sin(TURNS[i])
        local tx, ty = x + (dx * c - dy * s) * Defend.STEP, y + (dx * s + dy * c) * Defend.STEP
        local sq = Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 2) or Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 4)
        if sq ~= nil then
            local score, hid = c * Defend.AWAY_W, false
            local ok, seen = pcall(Outside.line, z, math.floor(px), math.floor(py), sq:getX(), sq:getY())
            if ok and seen == 2 then
                hid = true
                score = score + Defend.HID_W
            end
            local ok2, way = pcall(Outside.line, z, math.floor(x), math.floor(y), sq:getX(), sq:getY())
            if ok2 and way == 2 then score = score - Defend.SHUT_W end
            if bestScore == nil or score > bestScore then best, bestScore, bestHid = sq, score, hid end
        end
    end
    if best == nil then return false end
    Walk.go(body, rec, st, best:getX(), best:getY(), z, nil, nil, "away from you")
    HN.tryOnce("defend.pace", Body.setPace, body, pace or 1)
    if st.away ~= nil then
        st.away.legAt = now
        st.away.hid = bestHid
    end
    return true
end

local function stopAway(body, rec, st, who, why)
    st.away = nil
    HN.tryOnce("defend.pace", Body.setPace, body, 0)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g ~= nil then g.shy = true end
    HN.log(Store.fullName(rec) .. " " .. why)
end

-- A blow of yours is held against them: what do they do? Called once per such blow.
function Defend.struck(body, rec, st, player, now)
    local who = Grudge.key(player)
    local did, why, score = Defend.choose(body, rec, st, player, now)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g ~= nil then g.did, g.why = did, why end
    st.warn = nil
    if HN.Word ~= nil then HN.Word.mark(rec, who, "struck") end -- (v0.2.118)
    if did == "fight" then
        st.away = nil
        st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil }
        if st.down == nil then HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end) end
        HN.log(Store.fullName(rec) .. " turns on you: " .. why .. " (" .. HN.round(score) .. ")")
    else
        st.foe = nil
        st.away = { who = who, at = now, legAt = now }
        if st.down == nil then Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1) end
        HN.log(Store.fullName(rec) .. " gets away from you: " .. why .. " (" .. HN.round(score) .. ")")
    end
    return did, why
end

-- (v0.2.67, stage G3) One who saw you strike a person, and holds a share of it: what
-- do they do? body may be nil (a stand-in on paper): then only the choice is made.
-- harm = what they hold for this blow; killed = it was a killing.
-- Returns "stepped in", "came at you", "left", "clear" or nil (busy with something that
-- comes first).
function Defend.witness(body, rec, st, player, now, harm, killed)
    if st.away ~= nil or st.foe ~= nil or st.fleeing or st.down ~= nil or st.asleep then return nil end
    local who = Grudge.key(player)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    -- already stood in once, and you struck again: they come at you
    if st.warn ~= nil and st.warn.guard then
        st.warn = nil
        st.foe = { who = who, at = now, armed = true, guard = true }
        if g ~= nil then g.did, g.why = "came at you", "you struck again after they stepped in" end
        HN.log(Store.fullName(rec) .. " comes at you: you struck again after they stepped in")
        return "came at you"
    end
    if st.warn ~= nil then return nil end -- (a hostile one already warning you)
    local inp = Defend.read(body, rec, st, player)
    local score, parts = Defend.weigh(inp)
    parts[#parts + 1] = { v = (inp.kindness - 50) * Defend.KIND, fight = "a kind heart (" .. HN.round(inp.kindness) .. ")", away = "" }
    local step = score + (inp.kindness - 50) * Defend.KIND - Defend.NOT_MINE
    if inp.armed and Grey.over(rec, st, "defend.stepIn", step, Defend.GREY, now) then
        local why = Defend.reason(parts, true)
        if g ~= nil then g.did, g.why = "stepped in", why end
        st.warn = { who = who, at = now, guard = true }
        if body ~= nil then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
            local text = Store.fullName(rec) .. " steps in. Leave them alone."
            if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
        end
        HN.log(Store.fullName(rec) .. " steps in: " .. why .. " (" .. HN.round(step) .. ")")
        return "stepped in"
    end
    local seen = (harm or 0) * Defend.SEEN_HARM
    if seen > Defend.SEEN_MOST then seen = Defend.SEEN_MOST end
    local leave = (50 - inp.nerve) * Defend.NERVE + seen + (killed and Defend.SEEN_KILL or 0) + (inp.scared and -Defend.FEAR or 0) - Defend.LEAVE_BAR
    if Grey.over(rec, st, "defend.leave", leave, Defend.GREY, now) then
        local why = killed and "they saw a killing" or (inp.nerve < 50 and ("little nerve (" .. HN.round(inp.nerve) .. ")") or "what they saw")
        if g ~= nil then g.did, g.why = "left", why end
        st.away = { who = who, at = now, legAt = now }
        if body ~= nil then Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1) end
        HN.log(Store.fullName(rec) .. " leaves at once: " .. why .. " (" .. HN.round(leave) .. ")")
        return "left"
    end
    if g ~= nil then
        g.shy = true
        if g.did == nil then g.did, g.why = "clear", "not their fight" end
    end
    HN.log(Store.fullName(rec) .. " will keep clear of you")
    return "clear"
end

-- One who stepped in, standing guard. True when it used this look.
local function guarding(body, rec, st, player, who, px, py, now)
    local w = st.warn
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(body:getX(), body:getY(), px, py) end
    local gone = not st.seesPlayer or d2 == nil or d2 > Defend.HOSTILE_R * Defend.HOSTILE_R
    if gone or now - w.at >= Defend.GUARD_MS then
        st.warn = nil
        local g = rec.gr ~= nil and rec.gr[who] or nil
        if g ~= nil then g.shy = true end
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
        HN.log(Store.fullName(rec) .. " stands easy: " .. (gone and "you left" or "you struck nobody else"))
        return true
    end
    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    return true
end

-- Where you are as far as they know: where they see you now, else where they last did.
local function yourSpot(st, player)
    if st.seesPlayer then return player:getX(), player:getY() end
    return st.seenX, st.seenY
end

-- (v0.2.109) A zombie on the line you point along, nearer than them or not far behind them: it is
-- meant for that. Once per weapon that has stayed on somebody long enough to be taken as meant.
Defend.PAST = 6
function Defend.pastThem(body, player)
    local n, zx, zy, zz = Flee.zombies()
    local px, py, z = player:getX(), player:getY(), math.floor(player:getZ())
    local far = math.sqrt(HN.dist2(body:getX(), body:getY(), px, py)) + Defend.PAST
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(px, py, zx[i], zy[i]) <= far * far and player:getDotWithForwardDirection(zx[i], zy[i]) >= Defend.AIM_COS then return true end
    end
    return false
end

-- Is a weapon of yours pointed at them, as far as they can tell? "gun", "melee" or nil.
function Defend.aimedAt(body, st, player)
    if not st.seesPlayer then return nil end
    if Defend.testAim ~= nil then return Defend.testAim end
    -- (no pcall, so nothing is made for it each look: every call here is in the 42.23 jar)
    if not player:isAiming() then return nil end
    local w = player:getPrimaryHandItem()
    if w == nil or not instanceof(w, "HandWeapon") or w:getType() == "BareHands" then return nil end
    local bx, by = body:getX(), body:getY()
    if player:getDotWithForwardDirection(bx, by) < Defend.AIM_COS then return nil end
    local d2 = HN.dist2(bx, by, player:getX(), player:getY())
    if w:isRanged() then
        local r = w:getMaxRange()
        if d2 <= r * r then return "gun" end
        return nil
    end
    if d2 <= Defend.MELEE_R * Defend.MELEE_R then return "melee" end
    return nil
end

-- (v0.2.83) A weapon pointed at them: is it meant, and what do they do? True when
-- they took it up in this look.
function Defend.threatened(body, rec, st, player, now)
    local kind = Defend.aimedAt(body, st, player)
    local t = st.threat
    if kind == nil then
        if t ~= nil then
            t.offAt = t.offAt or now
            if now - t.offAt >= Defend.THREAT_MS then
                st.threat = nil
                st.threatEnd = now
            end
        end
        return false
    end
    if t == nil then
        if st.threatEnd ~= nil and now - st.threatEnd < Defend.THREAT_COOL_MS then return false end
        st.threat = { at = now, kind = kind }
        return false
    end
    t.offAt, t.kind = nil, kind
    if t.done or now - t.at < Defend.THREAT_MS then return false end
    t.done = true
    if Defend.testAim == nil and Defend.pastThem(body, player) then
        HN.dlog(Store.fullName(rec) .. " sees that you are aiming at a zombie, not at them")
        return false
    end
    if st.foe ~= nil or st.away ~= nil or st.warn ~= nil then return false end -- (already dealing with you)
    local who = Grudge.key(player)
    local name = Store.fullName(rec)
    local inp = Defend.read(body, rec, st, player)
    if kind == "gun" and Defend.testInputs == nil and inp.yourWd < Defend.GUN_WD then inp.yourWd = Defend.GUN_WD end -- (they cannot know it is empty)
    local did, why, score = Defend.choose(body, rec, st, player, now, inp)
    local what = kind == "gun" and "a gun pointed at them" or "a weapon raised at them"
    if did == "fight" then
        st.warn = { who = who, at = now, threat = true, melee = kind ~= "gun" }
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
        local text = name .. ": lower it."
        if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
        HN.log(name .. " warns you to lower it: " .. what .. ", and " .. why .. " (" .. HN.round(score) .. ")")
    else
        st.away = { who = who, at = now, legAt = now, gun = kind == "gun" }
        Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1)
        HN.log(name .. " backs away from you: " .. what .. ", and " .. why .. " (" .. HN.round(score) .. ")")
    end
    Defend.lastThreat = { id = rec.id, kind = kind, did = did == "fight" and "warned" or "away", why = why }
    return true
end

-- Rides on the flee job. Returns at once for anyone with nothing against anybody who
-- does not see you either.
function Defend.update(body, rec, st, now)
    local busy = st.away ~= nil or st.foe ~= nil or st.warn ~= nil or rec.gr ~= nil or (st.seesPlayer and isHostile(rec, st))
    if not busy and not st.seesPlayer and st.threat == nil then return end
    if st.fleeing or st.down ~= nil or st.asleep then return end -- (zombies, the floor and sleep come first)
    local player = getSpecificPlayer(0)
    if player == nil then return end
    -- (v0.2.83) a weapon of yours pointed at them
    if Defend.threatened(body, rec, st, player, now) then return end
    if not busy and st.warn == nil and st.away == nil then return end
    local who = Grudge.key(player)
    local px, py = yourSpot(st, player)
    local a = st.away
    if a ~= nil and a.gun and now - a.at >= Defend.WARN_MS then
        -- (v0.2.109) backing away with a gun kept on them all the while
        a.gun = nil
        if Defend.heldHook ~= nil and Defend.aimedAt(body, st, player) == "gun" then HN.tryOnce("defend.held", Defend.heldHook, rec, who) end
    end
    if a ~= nil then
        if px == nil then
            stopAway(body, rec, st, who, "has got away from you")
            return
        end
        local d2 = HN.dist2(body:getX(), body:getY(), px, py)
        local unseen = now - (st.seenAt or 0)
        if not st.seesPlayer and unseen > Defend.HID_MS and d2 >= Defend.HID_R * Defend.HID_R then
            -- (v0.2.66) round a corner or behind a door, and a little way off: enough
            a.how = (st.shutDoor ~= nil and (st.shutAt or 0) >= a.at) and "behind a shut door" or "out of your sight"
            st.awayHow = a.how
            stopAway(body, rec, st, who, "has got " .. a.how .. ", " .. HN.round(math.sqrt(d2)) .. " tiles off")
        elseif d2 >= Defend.RUN_R * Defend.RUN_R or (not st.seesPlayer and unseen > Defend.LOST_MS) then
            st.awayHow = "by distance"
            stopAway(body, rec, st, who, "has got away from you")
        elseif rec.goalX == nil or now - (a.legAt or 0) > Defend.LEG_MS then
            if not Defend.startAway(body, rec, st, px, py, now, 1) then a.legAt = now end
        end
        return
    end
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if st.foe ~= nil then return end -- (v0.2.65: the fight has its own, faster look: Defend.fightStep)
    if st.warn ~= nil or (st.seesPlayer and isHostile(rec, st)) then
        if Defend.hostility(body, rec, st, player, who, px, py, now) then return end
    end
    -- afterwards: keeping clear of you
    if g ~= nil and g.shy and st.seesPlayer and px ~= nil then
        local d2 = HN.dist2(body:getX(), body:getY(), px, py)
        if d2 < Defend.KEEP_R * Defend.KEEP_R then
            if not Grudge.holds(rec, who) then
                g.shy = nil
                return
            end
            st.away = { who = who, at = now, legAt = now, keep = true }
            local pace = 0
            if d2 < Defend.NEAR * Defend.NEAR then pace = 1 end
            if Defend.startAway(body, rec, st, px, py, now, pace) then
                HN.log(Store.fullName(rec) .. " keeps clear of you")
            else
                st.away = nil
            end
        end
    end
end

-- They stop fighting you, and why.
local function standDown(body, rec, st, why)
    if Defend.gunEnd ~= nil then HN.tryOnce("defend.gunEnd", Defend.gunEnd, body, rec, st) end -- (v0.2.72)
    if st.foe ~= nil and st.foe.hostile then rec.hosAt = Grudge.now() end
    if st.foe ~= nil and st.foe.backing then HN.tryOnce("defend.backEnd", Body.setBack, body, nil) end
    st.foe = nil
    HN.tryOnce("defend.pace", Body.setPace, body, 0)
    if rec.goalX ~= nil and st.swinging ~= true then
        HN.tryOnce("defend.halt", function()
            rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
            body:getPathFindBehavior2():cancel()
            body:setVariable("bPathfind", false)
            body:setMoving(false)
        end)
    end
    HN.log(Store.fullName(rec) .. " stands down: " .. why)
end

-- (v0.2.111, HN_Signs) Hands up, or a sign to stop, that they listen to: the fight or the
-- warning is over.
function Defend.yield(body, rec, st, why)
    local hostile = st.warn ~= nil and not st.warn.guard and not st.warn.threat
    if st.foe ~= nil then standDown(body, rec, st, why) end
    if st.warn ~= nil then
        st.warn = nil
        if hostile then rec.hosAt = Grudge.now() end
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
        HN.log(Store.fullName(rec) .. " stands easy: " .. why)
    end
end

-- (v0.2.65, stage G1) The fight's own look. Call rate: four times a second per survivor
-- (the fight job), one nil check for anyone who has not turned on a player.
function Defend.fightStep(body, rec, st, now)
    if st.foe == nil then return end
    if st.fleeing or st.down ~= nil or st.asleep then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local who = Grudge.key(player)
    local px, py = yourSpot(st, player)
    Defend.fight(body, rec, st, player, who, rec.gr ~= nil and rec.gr[who] or nil, px, py, now)
end

-- They break off the fight and get away (their weapon gone, or badly hurt).
local function breakOff(body, rec, st, who, g, px, py, now, why)
    if Defend.gunEnd ~= nil then HN.tryOnce("defend.gunEnd", Defend.gunEnd, body, rec, st) end -- (v0.2.72)
    local f = st.foe
    if f ~= nil and f.hostile then rec.hosAt = Grudge.now() end
    if f ~= nil and f.backing then HN.tryOnce("defend.backEnd", Body.setBack, body, nil) end
    st.foe = nil
    st.away = { who = who, at = now, legAt = now }
    if g ~= nil then g.did, g.why = "away", why end
    if px ~= nil then Defend.startAway(body, rec, st, px, py, now, 1) end
    HN.log(Store.fullName(rec) .. " breaks off and gets away from you: " .. why)
end

Defend.breakOff = breakOff -- (T7, HN_Skirmish)
Defend.tactic = nil

-- (v0.2.60, stage H5) One look of the fight with you. px, py = where they know you to be.
-- Call rate: Defend.fightStep's, only for someone who has turned on you.
function Defend.fight(body, rec, st, player, who, g, px, py, now)
    local f = st.foe
    if not f.hostile and (g == nil or not Grudge.holds(rec, who)) then
        standDown(body, rec, st, "they hold nothing against you any more")
        return
    end
    local down, dead = false, false
    pcall(function() dead = player:isDead() end)
    pcall(function() down = dead or player:isOnFloor() or player:isKnockedDown() end)
    if down then
        -- (v0.2.63) a hostile one with little kindness in them does not stop
        if dead or not f.hostile or Traits.personality(rec, "kindness") >= Defend.KIND_STOP then
            standDown(body, rec, st, "you are down")
            return
        end
        if not f.cruelSaid then
            f.cruelSaid = true
            HN.log(Store.fullName(rec) .. " does not stop though you are down (kindness " .. HN.round(Traits.personality(rec, "kindness")) .. ")")
        end
    end
    local x, y = body:getX(), body:getY()
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(x, y, px, py) end
    -- backed off: 6 tiles or out of sight for 3 s. A hostile one follows: only out of
    -- their sight, for longer, ends it.
    local far, long = Defend.testBackedOff == true or d2 == nil or not st.seesPlayer or d2 > Defend.BACK_R * Defend.BACK_R, Defend.BACK_MS
    if f.hostile then far, long = Defend.testBackedOff == true or not st.seesPlayer, Defend.LOST_MS end
    if far and Defend.testBackedOff ~= true and HN.Skirmish ~= nil and HN.Skirmish.stillOn(st, f, now) then far = false end -- (T7: they are behind something, or you are still shooting)
    if far then
        if f.farAt == nil then f.farAt = now end
        if now - f.farAt >= long then
            standDown(body, rec, st, f.hostile and "they have lost you" or "you backed off")
            return
        end
    else
        f.farAt = nil
    end
    if st.swinging then return end
    -- (v0.2.65) a step back under way: weapon up, facing you, until they are there
    if f.backing then
        if rec.goalX ~= nil and now - f.backAt < 3000 then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            return
        end
        f.backing = nil
        HN.tryOnce("defend.backEnd", Body.setBack, body, nil)
    end
    local h = Fight.weapon(rec.id, body)
    if h == nil and f.armed ~= false then
        -- nothing in hand any more: think again
        f.armed = false
        local did, why = Defend.choose(body, rec, st, player, now)
        if did ~= "fight" then breakOff(body, rec, st, who, g, px, py, now, why) end
        return
    end
    -- (v0.2.65) badly hurt since they last weighed it: they weigh it again
    local hp = Health.overall(rec)
    if f.hpAsk == nil then f.hpAsk = hp end
    if Defend.testHurt == true or f.hpAsk - hp >= Defend.HURT_ASK then
        f.hpAsk = hp
        local did, why = Defend.choose(body, rec, st, player, now)
        if did ~= "fight" then
            breakOff(body, rec, st, who, g, px, py, now, why)
            return
        end
    end
    if d2 == nil or math.floor(player:getZ()) ~= math.floor(body:getZ()) then return end
    -- (T7) cover, distance, not all at once (HN_Skirmish)
    if Defend.tactic ~= nil and HN.tryOnce("skirmish.look", Defend.tactic, body, rec, st, player, f, who, math.sqrt(d2), st.seesPlayer == true, now) == true then return end
    if st.foe ~= f then return end
    -- (v0.2.72, piece 15, stage U5) with a gun and rounds for it they shoot from where
    -- they stand: this look is the gun's when it says so (HN_Gun.atPerson)
    if Defend.gunHook ~= nil then
        if HN.tryOnce("defend.gun", Defend.gunHook, body, rec, st, player, f, d2, now) == true then return end
        h = Fight.weapon(rec.id, body) -- (it may have come up, or gone away)
    end
    local gunUp = h ~= nil and h.gun == true
    -- (v0.2.63) empty hands, or you right on top of them: a shove, not a swing
    -- (v0.2.72: and with a gun up and no shot to be had from here)
    local shove = h == nil or gunUp or d2 < Defend.CROWD * Defend.CROWD
    local reach = Fight.REACH
    if h ~= nil and not gunUp then reach = math.max(Fight.REACH, Fight.reach(rec, h)) end
    if d2 <= reach * reach then
        -- in reach: stand, face, swing
        if rec.goalX ~= nil then
            HN.tryOnce("defend.halt", function()
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
                body:setMoving(false)
            end)
            HN.tryOnce("defend.pace", Body.setPace, body, 0)
        end
        -- (v0.2.65) between blows: do they give ground? Asked once per blow of theirs.
        if h ~= nil and not gunUp and st.fightRestAt ~= nil and f.backTried ~= st.fightRestAt and st.seesPlayer then
            f.backTried = st.fightRestAt
            f.backAsk = (f.backAsk or 0) + 1
            local want = Fight.roomWanted(rec, st, 0) + Defend.BACK_HURT * (100 - hp) / 10
            local over = want - Grey.once(rec, st, "defend.back", Fight.BACK_GREY, f.backAsk)
            if over > 0 then
                local step = Defend.BACK_STEP
                if over < Fight.BACK_SHORT then step = Fight.BACK_SHORT_STEP end
                local dx, dy = x - px, y - py
                local d = math.sqrt(d2)
                if d < 0.01 then dx, dy, d = 1, 0, 1 end
                local tx, ty = math.floor(x + dx / d * step), math.floor(y + dy / d * step)
                local sq = getCell():getGridSquare(tx, ty, math.floor(body:getZ()))
                if sq == nil or not sq:isFree(false) then sq = Body.findFreeSquare(tx, ty, math.floor(body:getZ()), 0, 1) end
                if sq ~= nil and HN.dist2(sq:getX() + 0.5, sq:getY() + 0.5, px, py) > d2 then
                    f.backing, f.backAt = true, now
                    f.backs = (f.backs or 0) + 1
                    HN.tryOnce("defend.backPose", Body.setBack, body, Fight.stance(h))
                    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
                    Walk.go(body, rec, st, sq:getX(), sq:getY(), math.floor(body:getZ()), nil, nil, "backstep from you")
                    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
                    HN.dlog(Store.fullName(rec) .. " gives ground to you, weapon up")
                    return
                end
            end
        end
        if st.fightRestAt ~= nil and now < st.fightRestAt then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            return
        end
        if st.seesPlayer then
            if shove then HN.tryOnce("defend.shove", Fight.shoveAt, body, rec, st, player)
            else HN.tryOnce("defend.strike", Fight.strike, body, rec, st, player) end
        end
        return
    end
    -- out of reach: come at you, to where they see you
    if not far and (rec.goalX == nil or f.gx == nil or HN.dist2(px, py, f.gx, f.gy) > 1) then
        f.gx, f.gy = px, py
        Walk.go(body, rec, st, math.floor(px), math.floor(py), math.floor(body:getZ()), nil, nil, "at you")
        local pace = 0
        if d2 > Defend.CLOSE_RUN * Defend.CLOSE_RUN then pace = 1 end
        HN.tryOnce("defend.pace", Body.setPace, body, pace)
    end
end

Defend.HOME_HELD = 10 -- (v0.2.114) held against you for not leaving their home when faced over it
function Defend.inHome(rec, player)
    if rec.home == nil then return false end
    local _, b = HN.Places.buildingOf(player:getCurrentSquare())
    return b == rec.home.b
end

-- (v0.2.63, stage H8) A hostile one and you: the start, the warning, and what follows.
-- True when it is using this look (warning you, or just started). Call rate: the flee
-- job's, only for a hostile one who sees you, or one already warning you.
function Defend.hostility(body, rec, st, player, who, px, py, now)
    local w = st.warn
    if w ~= nil and st.talk ~= nil then w.at = now return true end -- (v0.2.118: you are talking it over: their patience waits)
    if w ~= nil and w.guard then return guarding(body, rec, st, player, who, px, py, now) end -- (v0.2.67: one who stepped in)
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(body:getX(), body:getY(), px, py) end
    if w ~= nil and w.threat then
        -- (v0.2.83) warned to lower a weapon: over when it is off them, or you are gone
        local on = Defend.aimedAt(body, st, player) ~= nil
        if on then w.offAt = nil else w.offAt = w.offAt or now end
        local gone = not st.seesPlayer
        if gone or (w.offAt ~= nil and now - w.offAt >= Defend.THREAT_MS) then
            st.warn = nil
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            HN.log(Store.fullName(rec) .. " stands easy: " .. (gone and "you are out of their sight" or "you lowered it"))
            return true
        end
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if on and now - w.at >= Defend.WARN_MS and w.melee then
            -- (v0.2.109; Joe, 2026-12-23: "melee is a reation") a hand weapon raised at them is no
            -- reason for a fight: they give you room
            st.warn = nil
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            st.away = { who = who, at = now, legAt = now }
            Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 0)
            HN.log(Store.fullName(rec) .. " has had enough of your raised weapon, and gives you room")
            return true
        end
        if on and now - w.at >= Defend.WARN_MS then
            st.warn = nil
            if Defend.heldHook ~= nil then HN.tryOnce("defend.held", Defend.heldHook, rec, who) end
            st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil, threat = true }
            HN.log(Store.fullName(rec) .. " comes at you: you kept it on them when warned")
        end
        return true
    end
    if w ~= nil then
        if not st.seesPlayer or d2 == nil or d2 > Defend.HOSTILE_R * Defend.HOSTILE_R or (w.home and not Defend.inHome(rec, player)) then
            st.warn = nil
            if not w.home then rec.hosAt = Grudge.now() end
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            HN.log(Store.fullName(rec) .. " lets you go: you left when warned")
            return true
        end
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if now - w.at >= Defend.WARN_MS and w.home then
            -- (v0.2.114) in their home, and faced over it: they weigh it as if struck
            st.warn = nil
            Grudge.add(rec, who, Defend.HOME_HELD, nil, { k = "struck", what = "not leaving their home" })
            local did, why = Defend.choose(body, rec, st, player, now)
            if did == "fight" then
                st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil }
                HN.log(Store.fullName(rec) .. " comes at you: you would not leave their home; " .. why)
            else
                if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
                st.away = { who = who, at = now, legAt = now }
                Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1)
                HN.log(Store.fullName(rec) .. " leaves their home to you: " .. why)
            end
            return true
        end
        if now - w.at >= Defend.WARN_MS then
            st.warn = nil
            st.foe = { who = who, at = now, hostile = true, armed = true }
            if Defend.startHook ~= nil then HN.tryOnce("defend.start", Defend.startHook, rec.id) end
            HN.log(Store.fullName(rec) .. " comes at you: you did not leave when warned")
        end
        return true
    end
    -- may it start?
    local start = Defend.HOSTILE_R
    if d2 ~= nil and d2 > start * start and d2 <= Defend.KILLS_R * Defend.KILLS_R and Defend.kills(rec) then start = Defend.KILLS_R end
    if d2 == nil or d2 > start * start then return false end
    if rec.hosAt ~= nil and Grudge.now() - rec.hosAt < Defend.COOL_MIN then return false end
    if Fight.weapon(rec.id, body) == nil or st.swinging or rec.goalX ~= nil then return false end
    if Flee.trustPlayer[rec.id] or HN.Bond.friend(rec, who) or HN.Party ~= nil and HN.Party.kin(rec, who) then return false end -- (v0.2.109: nor a friend)
    local dead = false
    pcall(function() dead = player:isDead() or player:isOnFloor() end)
    if dead then return false end
    if Flee.countNear(body:getX(), body:getY(), math.floor(body:getZ()), Defend.ZOMBIE_R) > 0 then return false end
    local score, parts = Defend.weigh(Defend.read(body, rec, st, player))
    if not Grey.over(rec, st, "defend.hostile", score, Defend.GREY, now) then return false end
    if Defend.kills(rec) then
        -- (v0.2.107) no warning; but they have weighed it like anybody, and do not start what they would lose
        st.foe = { who = who, at = now, hostile = true, armed = true }
        if Defend.startHook ~= nil then HN.tryOnce("defend.start", Defend.startHook, rec.id) end
        HN.log(Store.fullName(rec) .. " comes at you without a word: they kill on sight, and " .. Defend.reason(parts, true) .. " (" .. HN.round(score) .. ")")
        return true
    end
    st.warn = { who = who, at = now }
    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
    local text = Store.fullName(rec) .. " squares up to you. Back off."
    if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
    HN.log(Store.fullName(rec) .. " warns you off: hostile by nature, and " .. Defend.reason(parts, true) .. " (" .. HN.round(score) .. ")")
    return true
end

-- A line for "Show them": what they did about it.
function Defend.describe(rec, st, who)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or g.did == nil then return nil end
    local now = ""
    if st ~= nil and st.away ~= nil then now = "; getting away from you now" elseif st ~= nil and st.foe ~= nil then now = "; turned on you now"
    elseif st ~= nil and st.warn ~= nil and st.warn.guard then now = "; standing guard now"
    elseif g.shy then now = "; keeps clear of you" end
    -- (v0.2.67) one who saw it
    if g.did == "stepped in" then return "When they saw you strike someone they stepped in: " .. tostring(g.why) .. now end
    if g.did == "came at you" then return "They stepped in, and came at you: " .. tostring(g.why) .. now end
    if g.did == "left" then return "When they saw you strike someone they left at once: " .. tostring(g.why) .. now end
    if g.did == "clear" then return "They saw you strike someone" .. now end
    if g.did == "fight" then return "When you struck them they turned on you: " .. tostring(g.why) .. now end
    return "When you struck them they got away from you: " .. tostring(g.why) .. now
end

-- A line for "Show them": their nature, when it is a hostile one.
function Defend.describeNature(rec, st)
    if st == nil or not isHostile(rec, st) then return nil end
    local t = Defend.kills(rec) and "Kills on sight (about 1 in 30 do): armed and thinking they would win, they come at you without a word" or "Hostile by nature (about 1 in 10 are): armed and seeing you near, they warn you off, then come at you"
    if st.warn ~= nil then t = t .. "; warning you now" elseif st.foe ~= nil and st.foe.hostile then t = t .. "; coming at you now" end
    return t
end

function Defend.reset(st) if HN.Skirmish ~= nil then HN.Skirmish.clear(st) end st.away, st.foe, st.warn, st.hos, st.threat, st.threatEnd = nil, nil, nil, nil, nil, nil end

return Defend
