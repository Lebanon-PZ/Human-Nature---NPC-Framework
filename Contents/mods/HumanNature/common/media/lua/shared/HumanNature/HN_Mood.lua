-- HN_Mood.lua (v0.2.121, interaction-plan.md P11): how they feel: bored, unhappy, stressed, lonely,
-- grieving.
--
-- The game's rule, for a player (BodyDamage.UpdateBoredom, read from the 42.23 jar; rates from
-- defines.lua, at the default day of an hour, 120 of the game's units to a game minute):
--   boredom      0 to 100. Indoors (or half an hour on one spot) and idle: up 0.12 a game minute;
--                busy: a tenth of that. Down 0.46 a minute with people near, and out of doors;
--                4.6 while speaking; gone when frightened (panic over 5)
--   unhappiness  0 to 100. From boredom level 2 up: 0.06 a minute for each level; from stress
--                level 2: half that for each. An unhappy player takes a quarter longer over
--                things for each level (ISBaseTimedAction)
--   stress       0 to 100 here (0 to 1 in the game). Down 0.36 a minute; up with wounds
--   levels       bored, unhappy and stressed: from 25, 50, 75 and 90
--
-- Beyond the game (Joe, 2026-12-23: "we can expand it outside of the games base stuff"), from life:
--   unhappiness goes down by itself, slowly, and faster in company, fed and rested: a player eats
--                or reads for that, which survivors don't yet do for pleasure
--   lonely       0 to 100. Days on their own wear on most people, less on a loner; company mends
--                it in hours. It makes them readier to come along, and to go where people are
--   grief        somebody close is dead: it weighs on their mood, half of it gone in five days, and
--                for the closest a little of it stays
--   a death seen, a fight: stress
--
-- What it does: Mood.slow (time over things), a stressed one is warier (Stance.addHook), a lonely
-- one easier to take along (Party.more), and a goal of its own: "visit". Somebody bored or
-- lonely goes over to somebody they like and know to be near, and stays a while; the talk between
-- them comes by itself (HN_Chat) and the boredom falls, by the game's rate.
--
-- Kept: rec.mood = { bo, un, st, lo, at }, rec.grief = { v, at, stay }.
-- All numbers are Joe's to change. Hook: Mood.moreHook, fn(rec, mood, minutes): anything on top.
-- Call rate: Mood.tick every 15 s for one with a body; Mood.paper once a game hour for one
-- without. The goal is scored with the others, on news.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Panic = require "HumanNature/HN_Panic"
local Places = require "HumanNature/HN_Places"
local Walk = require "HumanNature/HN_Walk"
local Body = require "HumanNature/HN_Body"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Stance = require "HumanNature/HN_Stance"
local Thread = require "HumanNature/HN_Thread"

local Mood = {}
HN.Mood = Mood

Mood.ON = true
Mood.UP, Mood.BUSY = 0.12, 0.012
Mood.NEAR, Mood.OUT, Mood.TALK = 0.46, 0.46, 4.6
Mood.SAD, Mood.SAD_STRESS = 0.06, 0.03
Mood.CALM = 0.36
Mood.LEVELS = { 25, 50, 75, 90 }
-- beyond the game
Mood.EASE, Mood.EASE_NEAR = 0.02, 0.05 -- unhappiness off by itself; and with somebody they like
Mood.LONE, Mood.COMPANY = 0.03, 0.25   -- a day alone: 43 for one in the middle; three hours of company takes that off
Mood.GRIEF, Mood.STAYS = 60, 0.15
Mood.HALF = 5 * 1440
Mood.DEATH, Mood.CLOSE_DEATH, Mood.KILL, Mood.HURT = 45, 70, 6, 15 -- stress
Mood.SLOW = 0.25
Mood.WARY = 0.12               -- points of unease per point of stress
Mood.JOIN = 0.12               -- easier to take along, per point of loneliness
Mood.R = 6
Mood.GO = 45                   -- bored or lonely from here: go and see somebody
Mood.SCORE = 16                -- (under every need: the least of them scores 30)
Mood.STAY_MS = 90000
Mood.VISIT_R = 40
Mood.AGAIN = 180               -- game minutes between visits
Mood.moreHook = nil
Mood.testing = false

function Mood.of(rec)
    local m = rec.mood
    if m == nil then
        m = { bo = 0, un = 0, st = 0, lo = 0, at = Places.now() }
        rec.mood = m
    end
    return m
end
local function clamp(v) if v < 0 then return 0 elseif v > 100 then return 100 end return v end
local function level(v)
    local n = 0
    for i = 1, 4 do if v >= Mood.LEVELS[i] then n = i end end
    return n
end
Mood.level = level

-- What is left of a loss.
function Mood.grieving(rec)
    local g = rec.grief
    if g == nil then return 0 end
    local v = g.stay + (g.v - g.stay) * math.pow(0.5, (Places.now() - g.at) / Mood.HALF)
    return v
end
function Mood.unhappy(rec) return clamp(Mood.of(rec).un + Mood.grieving(rec)) end

function Mood.grief(rec, name)
    local old = Mood.grieving(rec)
    local v = Mood.GRIEF * (0.6 + Traits.personality(rec, "loyalty") / 125)
    rec.grief = { v = math.min(100, old + v), at = Places.now(), stay = math.min(25, (rec.grief ~= nil and rec.grief.stay or 0) + v * Mood.STAYS), who = name }
    HN.log(Store.fullName(rec) .. " grieves for " .. tostring(name))
end
function Mood.strain(rec, by) if not Mood.ON then return end local m = Mood.of(rec) m.st = clamp(m.st + by) end
function Mood.sawDeath(rec, st, close) Mood.strain(rec, close and Mood.CLOSE_DEATH or Mood.DEATH) end

-- So many game minutes gone by, like this: { idle, inside, near (people), liked, alone, scared }.
function Mood.pass(rec, mins, how)
    local m = Mood.of(rec)
    if how.scared then m.bo = 0
    elseif how.inside then m.bo = m.bo + (how.idle and Mood.UP or Mood.BUSY) * mins else m.bo = m.bo - Mood.OUT * mins end
    if how.near then m.bo = m.bo - Mood.NEAR * mins end
    m.bo = clamp(m.bo)
    local lb, ls = level(m.bo), level(m.st)
    if lb >= 2 then m.un = m.un + Mood.SAD * lb * mins end
    if ls >= 2 then m.un = m.un + Mood.SAD_STRESS * ls * mins end
    local well = Needs.level(rec, "hunger") < 2 and Needs.level(rec, "thirst") < 2 and Needs.level(rec, "fatigue") < 2
    if lb < 2 and ls < 2 and well then m.un = m.un - (how.liked and Mood.EASE_NEAR or Mood.EASE) * mins end
    m.un = clamp(m.un)
    m.st = clamp(m.st - Mood.CALM * mins)
    if how.near then m.lo = m.lo - Mood.COMPANY * mins
    else m.lo = m.lo + Mood.LONE * (1.6 - Traits.personality(rec, "loner") / 83) * mins end
    m.lo = clamp(m.lo)
    if Mood.moreHook ~= nil then HN.tryOnce("mood.more", Mood.moreHook, rec, m, mins) end
    m.at = Places.now()
end

-- Said something, or was spoken to: a few seconds of the game's speaking rate.
function Mood.spoke(rec) local m = Mood.of(rec) m.bo = clamp(m.bo - Mood.TALK * 1.5) end

-- Once a game second for one with a body: one compare; the sum every Mood.EVERY_MS (six game
-- minutes at the default day).
Mood.EVERY_MS = 15000
function Mood.tick(body, rec, st, now)
    if not Mood.ON then return end
    if st.moodAt == nil then st.moodAt = now + Mood.EVERY_MS if rec.mood ~= nil then return end end
    if rec.mood ~= nil and now < st.moodAt then return end
    st.moodAt = now + Mood.EVERY_MS
    local m = Mood.of(rec)
    local mins = Places.now() - m.at
    if mins < 1 then return end
    if mins > 60 then mins = 60 end -- (what is further back was the hourly one's)
    local near, liked = false, false
    for id, e in pairs(st.ppl or {}) do
        if now - e.at <= Meet.FORGET_MS and HN.dist2(body:getX(), body:getY(), e.x, e.y) <= Mood.R * Mood.R then
            near = true
            if Bond.trust(rec, id) >= 5 or Party.kin(rec, id) then liked = true break end
        end
    end
    if not near and st.seesPlayer then
        local p = getSpecificPlayer(0)
        if p ~= nil and HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= Mood.R * Mood.R then near, liked = true, Bond.trust(rec, Grudge.key(p)) >= 5 end
    end
    local idle = st.goal == nil and rec.goalX == nil or st.asleep
    local before = level(m.bo) + level(m.lo)
    if st.asleep then m.at = Places.now() return end -- (as for a player: nothing of it in their sleep)
    Mood.pass(rec, mins, { idle = idle, inside = not body:isOutside(), near = near, liked = liked, scared = Panic.level(st) >= 1 })
    if level(m.bo) + level(m.lo) > before then Goals.news(rec.id) end
end
-- An hour far away: at home with those they live with, or on their own.
function Mood.paper(rec)
    local with = rec.party ~= nil and rec.party.lost == nil or rec.hh ~= nil and #House.members(rec.hh) > 1
    Mood.pass(rec, 60, { idle = false, inside = rec.home ~= nil, near = with, liked = with })
end

-- 0 to 2: how shaken, beyond a fright of the moment (HN_Panic has that).
function Mood.shaken(rec)
    if rec.mood == nil then return 0 end
    local lv = level(rec.mood.st)
    return lv >= 3 and 2 or lv >= 2 and 1 or 0
end
function Mood.low(rec) return level(Mood.unhappy(rec)) >= 2 end
function Mood.bored(rec) return level(Mood.of(rec).bo) >= 2 end
function Mood.good(rec) local m = Mood.of(rec) return Mood.unhappy(rec) < 12 and m.bo < 25 and m.st < 25 and m.lo < 40 and Needs.level(rec, "hunger") < 1 and Needs.level(rec, "thirst") < 1 end
function Mood.lonely(rec) return Mood.of(rec).lo end
-- How much longer things take them, by the game's rule.
function Mood.slow(rec) if rec.mood == nil and rec.grief == nil then return 1 end return 1 + level(Mood.unhappy(rec)) * Mood.SLOW end

Thread.facts["feels.low"] = function(c) return Mood.low(c.rec) end
Thread.facts["feels.good"] = function(c) return Mood.good(c.rec) end
Thread.facts["feels.bored"] = function(c) return Mood.bored(c.rec) end

---------------------------------------------------------------------------
-- What it does
---------------------------------------------------------------------------

local more = Party.more
Party.more = function(rec, who)
    return (more ~= nil and more(rec, who) or 0) + (rec.mood ~= nil and rec.mood.lo * Mood.JOIN or 0)
end
local add = Stance.addHook
Stance.addHook = function(rec, st, who)
    local v, words = 0, nil
    if add ~= nil then v, words = add(rec, st, who) end
    local s = rec.mood ~= nil and rec.mood.st or 0
    if s >= 25 then return (v or 0) + s * Mood.WARY, "on edge" end
    if v == 0 then return nil end
    return v, words
end

-- Whom would they go and see? Somebody they like whom they saw not long ago, or who lives with
-- them and is at home. Nearest first.
function Mood.whom(body, rec, st)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local now, best, bestD = HN.now(), nil, nil
    -- (v0.3.1: hungry, and they mean to ask somebody who has food)
    local ask = Mood.asks(rec)
    if ask ~= nil and st.ppl ~= nil and st.ppl[ask] ~= nil and now - st.ppl[ask].at < 600000 and st.ppl[ask].z == z then local e = st.ppl[ask] return { id = ask, x = e.x, y = e.y, z = e.z } end
    local function try(id, ex, ey, ez)
        local d = HN.dist2(x, y, ex, ey)
        if ez == z and d <= Mood.VISIT_R * Mood.VISIT_R and (bestD == nil or d < bestD) then best, bestD = { id = id, x = ex, y = ey, z = ez }, d end
    end
    for id, e in pairs(st.ppl or {}) do
        if now - e.at < 600000 and Store.get(id) ~= nil and (Party.kin(rec, id) or Bond.trust(rec, id) >= 5 and Stance.toward(st, id) ~= "shun") then try(id, e.x, e.y, e.z) end
    end
    if best == nil and rec.hh ~= nil and rec.home ~= nil then
        for _, id in ipairs(House.members(rec.hh)) do if id ~= rec.id then try(id, rec.home.x, rec.home.y, rec.home.z) break end end
    end
    return best
end
function Mood.asks(rec)
    local a = rec.askOf
    return a ~= nil and Places.now() - a.at < 2 * 1440 and Needs.level(rec, "hunger") >= 1 and Store.get(a.who) ~= nil and a.who or nil
end
Mood.ASK = 38 -- (over Peckish with nothing in reach, under one who knows where to find food)
function Mood.score(rec, st, nowMin, x, y)
    if st == nil or st.asleep or rec.party ~= nil and rec.party.lost == nil or rec.mood == nil then return 0 end
    if Mood.asks(rec) ~= nil and HN.RT.bodies[rec.id] ~= nil then
        local w = Mood.whom(HN.RT.bodies[rec.id], rec, st)
        if w ~= nil and w.id == rec.askOf.who then return Mood.ASK end
    end
    local m = rec.mood
    local v = math.max(m.bo, m.lo * (1.3 - Traits.personality(rec, "loner") / 125))
    if v < Mood.GO or rec.visitAt ~= nil and nowMin - rec.visitAt < Mood.AGAIN or Goals.isNight() and not Mood.testing then return 0 end
    local body = HN.RT.bodies[rec.id]
    if body == nil or Mood.whom(body, rec, st) == nil then return 0 end
    return Mood.SCORE + (v - Mood.GO) * 0.2
end
-- Over to them, and stay a while.
function Mood.visit(body, rec, st, g, now)
    g.rec, g.onBody = rec, body -- (for ownStop, which is handed only the goal)
    if g.to == nil then
        g.to = Mood.whom(body, rec, st)
        rec.visitAt = Places.now()
        if g.to == nil then return "finds nobody to sit with" end
        g.since = now
    end
    local t = g.to
    local ob = HN.RT.bodies[t.id]
    local e = st.ppl ~= nil and st.ppl[t.id] or nil
    if ob ~= nil and e ~= nil and now - e.at <= Meet.FORGET_MS then t.x, t.y, t.z = ob:getX(), ob:getY(), math.floor(ob:getZ()) end
    local d2 = HN.dist2(body:getX(), body:getY(), t.x, t.y)
    if d2 <= 2.6 * 2.6 and e ~= nil and now - e.at <= Meet.FORGET_MS then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        if g.there == nil then
            g.there = now
            HN.tryOnce("mood.face", function() body:faceLocationF(t.x, t.y) end)
            HN.log(Store.fullName(rec) .. " keeps " .. Store.fullName(Store.get(t.id)) .. " company")
        end
        if now - g.there > Mood.STAY_MS or rec.mood.bo < 10 and rec.mood.lo < 25 and now - g.there > Mood.STAY_MS / 3 then return "has had some company" end
        return nil
    end
    if g.there ~= nil then g.there = nil end
    if now - g.since > 60000 then return "did not find them" end
    if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
        g.goAt, g.tries = now, (g.tries or 0) + 1
        if g.tries > 5 then return "can't get to them" end
        local d = math.max(0.1, math.sqrt(d2))
        local sq = Body.findFreeSquare(math.floor(t.x + (body:getX() - t.x) / d * 1.6), math.floor(t.y + (body:getY() - t.y) / d * 1.6), t.z, 0, 1)
        if sq ~= nil then Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to see somebody") end
        if e == nil and d2 < 9 then return "finds nobody there" end
    end
    return nil
end
Goals.add({
    name = "visit", kind = "company", word = "company", keep = 4,
    score = Mood.score, own = Mood.visit,
    ownStop = function(g) if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end end,
    setOut = function(rec) return level(rec.mood.lo) >= level(rec.mood.bo) and "has been alone too long, and goes to see somebody" or "is bored, and goes to see somebody" end,
})

Mood.WORDS = { [0] = nil, "a little ", "", "very ", "badly " }
function Mood.describe(rec)
    if rec.mood == nil and rec.grief == nil then return nil end
    local m, out = Mood.of(rec), {}
    for _, x in ipairs({ { m.bo, "bored" }, { Mood.unhappy(rec), "unhappy" }, { m.st, "stressed" }, { m.lo, "lonely" } }) do
        local lv = level(x[1])
        if lv > 0 then out[#out + 1] = Mood.WORDS[lv] .. x[2] end
    end
    local g = Mood.grieving(rec)
    if g >= 5 then out[#out + 1] = "grieving for " .. tostring(rec.grief.who) end
    if #out == 0 then return nil end
    return "Mood: " .. table.concat(out, ", ")
end

return Mood
