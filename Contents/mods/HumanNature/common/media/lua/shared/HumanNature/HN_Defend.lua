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
-- Struck again while fighting, they weigh it again like anyone struck. Not in yet:
-- giving ground mid-fight, and fighting with fists (shoves, H6).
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
Defend.BACK_R = 6       -- (v0.2.60) you this far off ...
Defend.BACK_MS = 3000   -- ... or out of sight, for this long: you have backed off
Defend.CLOSE_RUN = 4    -- further than this, they come at you at a run
Defend.testBackedOff = nil -- the Duel test: true = read you as far off

Defend.testInputs = nil -- the Self-defence test's stand-in numbers (a table of fields)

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
    end)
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

-- Fight back or get away? Returns "fight" or "away", the reason, the score.
function Defend.choose(body, rec, st, player, now)
    local score, parts = Defend.weigh(Defend.read(body, rec, st, player))
    local fight = Grey.over(rec, st, "defend.fight", score, Defend.GREY, now)
    local why = Defend.reason(parts, fight)
    if Grey.close(score, Defend.GREY) then why = why .. "; a close call" end
    return fight and "fight" or "away", why, score
end

-- One leg of getting away: a free spot about Defend.STEP tiles further from (px, py),
-- straight away first, then to either side. True when a walk was started.
local TURNS = { 0, 0.7, -0.7, 1.4, -1.4 }
function Defend.startAway(body, rec, st, px, py, now, pace)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = x - px, y - py
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    dx, dy = dx / d, dy / d
    for i = 1, #TURNS do
        local c, s = math.cos(TURNS[i]), math.sin(TURNS[i])
        local tx, ty = x + (dx * c - dy * s) * Defend.STEP, y + (dx * s + dy * c) * Defend.STEP
        local sq = Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 2) or Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 4)
        if sq ~= nil then
            Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "away from you")
            HN.tryOnce("defend.pace", Body.setPace, body, pace or 1)
            if st.away ~= nil then st.away.legAt = now end
            return true
        end
    end
    return false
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
    if did == "fight" then
        st.away = nil
        st.foe = { who = who, at = now }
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

-- Where you are as far as they know: where they see you now, else where they last did.
local function yourSpot(st, player)
    if st.seesPlayer then return player:getX(), player:getY() end
    return st.seenX, st.seenY
end

-- Rides on the flee job. Returns at once for anyone with nothing against anybody.
function Defend.update(body, rec, st, now)
    if st.away == nil and st.foe == nil and rec.gr == nil then return end
    if st.fleeing or st.down ~= nil or st.asleep then return end -- (zombies, the floor and sleep come first)
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local who = Grudge.key(player)
    local px, py = yourSpot(st, player)
    local a = st.away
    if a ~= nil then
        if px == nil then
            stopAway(body, rec, st, who, "has got away from you")
            return
        end
        local d2 = HN.dist2(body:getX(), body:getY(), px, py)
        if d2 >= Defend.RUN_R * Defend.RUN_R or (not st.seesPlayer and now - (st.seenAt or 0) > Defend.LOST_MS) then
            stopAway(body, rec, st, who, "has got away from you")
        elseif rec.goalX == nil or now - (a.legAt or 0) > Defend.LEG_MS then
            if not Defend.startAway(body, rec, st, px, py, now, 1) then a.legAt = now end
        end
        return
    end
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if st.foe ~= nil then
        Defend.fight(body, rec, st, player, who, g, px, py, now)
        return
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

-- (v0.2.60, stage H5) One look of the fight with you. px, py = where they know you to be.
-- Call rate: the flee job's, only for someone who has turned on you.
function Defend.fight(body, rec, st, player, who, g, px, py, now)
    local f = st.foe
    if g == nil or not Grudge.holds(rec, who) then
        standDown(body, rec, st, "they hold nothing against you any more")
        return
    end
    local down = false
    pcall(function() down = player:isDead() or player:isOnFloor() or player:isKnockedDown() end)
    if down then
        standDown(body, rec, st, "you are down")
        return
    end
    local x, y = body:getX(), body:getY()
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(x, y, px, py) end
    local far = Defend.testBackedOff == true or d2 == nil or not st.seesPlayer or d2 > Defend.BACK_R * Defend.BACK_R
    if far then
        if f.farAt == nil then f.farAt = now end
        if now - f.farAt >= Defend.BACK_MS then
            standDown(body, rec, st, "you backed off")
            return
        end
    else
        f.farAt = nil
    end
    if st.swinging then return end
    local h = Fight.weapon(rec.id, body)
    if h == nil then
        -- nothing in hand any more: think again
        local did, why = Defend.choose(body, rec, st, player, now)
        if did ~= "fight" then
            st.foe = nil
            st.away = { who = who, at = now, legAt = now }
            g.did, g.why = "away", why
            if px ~= nil then Defend.startAway(body, rec, st, px, py, now, 1) end
            HN.log(Store.fullName(rec) .. " breaks off and gets away from you: " .. why)
        end
        return
    end
    if d2 == nil or math.floor(player:getZ()) ~= math.floor(body:getZ()) then return end
    local reach = Fight.reach(rec, h)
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
        if st.fightRestAt ~= nil and now < st.fightRestAt then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            return
        end
        if st.seesPlayer then HN.tryOnce("defend.strike", Fight.strike, body, rec, st, player) end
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

-- A line for "Show them": what they did about it.
function Defend.describe(rec, st, who)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or g.did == nil then return nil end
    local now = ""
    if st ~= nil and st.away ~= nil then now = "; getting away from you now" elseif st ~= nil and st.foe ~= nil then now = "; turned on you now"
    elseif g.shy then now = "; keeps clear of you" end
    if g.did == "fight" then return "When you struck them they turned on you: " .. tostring(g.why) .. now end
    return "When you struck them they got away from you: " .. tostring(g.why) .. now
end

function Defend.reset(st) st.away, st.foe = nil, nil end

return Defend
