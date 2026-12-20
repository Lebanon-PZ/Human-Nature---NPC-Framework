-- Human Nature: far survivors live on paper (v0.1.107, survival-plan.md stage 8, "Far
-- survivors: on paper"). A survivor with no body (past the loaded area, or you are
-- elsewhere) still gets thirsty, hungry and tired: the needs are worked out from the
-- time gone by (HN_Needs). Until now nothing brought them down again, so everyone far
-- away ended up Dying of Thirst. Now, once a game hour, each of them gets one look:
--
--  * Out looking (rec.pp): until the hour they come back, nothing. Then the result:
--    found = that need goes to 0 ("finds water and drinks", "finds food and eats");
--    not found = they try again in Paper.RETRY_H hours.
--  * Asleep on paper (rec.nd.sl, HN_Needs): they wake when rested, or when hunger or
--    thirst gets bad (Parched, Very Hungry).
--  * Otherwise, the worst need first, scored as the goal picker scores them
--    (Paper.SCORE, by moodle level; survival-plan.md "The goal picker"): thirst 35,
--    65, 85, 95; hunger 30, 60, 80, 92; sleep 70, 90, 97 from Tired up, and Drowsy
--    55 at night (Paper.NIGHT_FROM to Paper.NIGHT_TO), 0 by day. Over
--    Paper.CARRY_ON, the highest wins:
--      looking for water or food: out for Paper.LOOK_MIN to LOOK_MAX hours, found
--        with chance Paper.ODDS (7 in 10; later it falls as the world empties, and a
--        group's stock feeds it). Rolled with the seeded dice (HN_Dice), so a reload
--        rolls the same;
--      sleep: an ordinary bed (Needs.BED.averageBed), at a sleeping player's rates.
--  * Nothing in the world is touched: no containers, no water, no walking.
--  * A body being built for them (they come into range) wakes them and ends a search
--    early: a search that was going to find something has found it.
--
-- Not built: a pack they carry (eating from it first), the odds falling over time,
-- and dying of thirst or hunger (survival-plan.md, Joe's call 2: not yet).
--
-- Call rate: the "paper.hour" clock listener, once a game hour per survivor
-- (HN_Sched queues one entry per survivor at the hour mark and works through them
-- under the frame budget). A survivor with a body costs one table read. One without:
-- a few table reads and sums, a dice roll when they set off, one console line when
-- something happens. No game calls but the clock.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Dice = require "HumanNature/HN_Dice"

local Paper = {}
HN.Paper = Paper

Paper.ODDS = 0.7          -- a search on paper finds something this often
Paper.LOOK_MIN = 1        -- hours out looking, at least ...
Paper.LOOK_MAX = 3        -- ... and at most
Paper.RETRY_H = 2         -- found nothing: try again after this many hours
Paper.NIGHT_FROM = 21     -- night, for going to bed Drowsy: from this hour ...
Paper.NIGHT_TO = 6        -- ... to this one
Paper.RESTED = 0.01       -- asleep: tiredness this low = rested
Paper.WAKE_HUNGER = 3     -- asleep: this Hungry level (Very Hungry) wakes them
Paper.WAKE_THIRST = 3     -- ... and this Thirst level (Parched)
Paper.WORD = { thirst = "water", hunger = "food" }
Paper.SCORE = { thirst = { 35, 65, 85, 95 }, hunger = { 30, 60, 80, 92 }, fatigue = { 0, 70, 90, 97 } }
Paper.NIGHT_DROWSY = 55   -- Drowsy at night
Paper.CARRY_ON = 10
Paper.DONE = { thirst = "drinks", hunger = "eats" }
Paper.bodies = {}         -- id -> body (HN_Runtime hands its table over): those live in the world

local function who(rec) return Store.fullName(rec) .. " (far away)" end

function Paper.isNight(hour)
    return hour >= Paper.NIGHT_FROM or hour < Paper.NIGHT_TO
end

-- One paper hour for one survivor. now = game minutes (Needs.now), hour = the hour of
-- the day (0 to 24). Returns the console line, or nil when nothing happened.
function Paper.hour(rec, now, hour)
    if rec == nil or Paper.bodies[rec.id] ~= nil then return nil end
    Needs.ensure(rec, now)
    local p = rec.pp
    if p ~= nil then
        if now < p.til then return nil end
        rec.pp = nil
        if p.k ~= nil then
            if p.ok then
                Needs.set(rec, p.k, 0, now)
                return who(rec) .. " finds " .. Paper.WORD[p.k] .. " and " .. Paper.DONE[p.k]
            end
            rec.pp = { til = now + Paper.RETRY_H * 60 } -- (a rest before trying again)
            return who(rec) .. " comes back with no " .. Paper.WORD[p.k] .. "; will try again in " .. Paper.RETRY_H .. " hours"
        end
    end
    if Needs.asleep(rec) then
        local f = Needs.value(rec, "fatigue", now)
        local hl = Moods.level("Hungry", Needs.value(rec, "hunger", now))
        local tl = Moods.level("Thirst", Needs.value(rec, "thirst", now))
        if f <= Paper.RESTED then
            Needs.wake(rec, now)
            return who(rec) .. " wakes up rested"
        end
        if hl >= Paper.WAKE_HUNGER or tl >= Paper.WAKE_THIRST then
            Needs.wake(rec, now)
            return who(rec) .. " wakes up too hungry or thirsty to sleep"
        end
        return nil
    end
    local tl = Moods.level("Thirst", Needs.value(rec, "thirst", now))
    local hl = Moods.level("Hungry", Needs.value(rec, "hunger", now))
    local fl = Moods.level("Tired", Needs.value(rec, "fatigue", now))
    local ts, hs, fs = Paper.SCORE.thirst[tl] or 0, Paper.SCORE.hunger[hl] or 0, Paper.SCORE.fatigue[fl] or 0
    if fl == 1 and Paper.isNight(hour) then fs = Paper.NIGHT_DROWSY end
    local k, best = nil, Paper.CARRY_ON
    if ts > best then k, best = "thirst", ts end
    if hs > best then k, best = "hunger", hs end
    if fs > best then k, best = "fatigue", fs end
    if k ~= nil and k ~= "fatigue" then
        local ok = Dice.chance(Paper.ODDS, Dice.next01(rec, "paper." .. k))
        local h = Dice.range(Paper.LOOK_MIN, Paper.LOOK_MAX, Dice.next01(rec, "paper.hours"))
        rec.pp = { k = k, ok = ok, til = now + h * 60 }
        return who(rec) .. " goes looking for " .. Paper.WORD[k]
    end
    if k == "fatigue" then
        Needs.sleep(rec, Needs.BED.averageBed, now)
        return who(rec) .. " goes to sleep"
    end
    return nil
end

-- The "paper.hour" listener (HN_Sched, once a game hour per survivor).
function Paper.onHour(id)
    local rec = Store.get(id)
    if rec == nil or Paper.bodies[id] ~= nil then return end
    local line = Paper.hour(rec, Needs.now(), getGameTime():getTimeOfDay())
    if line ~= nil then HN.log(line) end
end

-- A body is being built: they are here now, awake, and back from any search (one
-- that was going to find something has found it).
function Paper.arrive(rec, now)
    now = now or Needs.now()
    local p = rec.pp
    rec.pp = nil
    if p ~= nil and p.k ~= nil and p.ok then Needs.set(rec, p.k, 0, now) end
    if Needs.asleep(rec) then
        Needs.wake(rec, now)
        HN.log(Store.fullName(rec) .. " wakes up as you come near")
    end
end

---------------------------------------------------------------------------
-- Self-test (on command only; part of the needs self-test in "Run all checks"):
-- 20 scratch people live two game days on paper. Nobody may end up Dying of Thirst
-- or Starving, everyone must have slept, and the dice must repeat.
---------------------------------------------------------------------------
function Paper.simulate(n, hours, now0)
    local people, worst, slept, lines = {}, 0, 0, 0
    for i = 1, n do
        people[i] = { id = "paperTest" .. i, first = "Paper", last = "Test" .. i, tr = {},
                      nd = { at = now0, h = 0, t = 0, f = 0.5 } }
    end
    -- (scratch people: their moodle lines are not printed)
    local realLog = HN.log
    HN.log = function() end
    local ok, err = pcall(function()
        for hr = 1, hours do
            local now = now0 + hr * 60
            local hourOfDay = HN.mod(7 + hr, 24)
            for i = 1, n do
                local p = people[i]
                if Paper.hour(p, now, hourOfDay) ~= nil then lines = lines + 1 end
                if Needs.asleep(p) then p.didSleep = true end
                local t = Moods.level("Thirst", Needs.value(p, "thirst", now))
                local h = Moods.level("Hungry", Needs.value(p, "hunger", now))
                if t > worst then worst = t end
                if h > worst then worst = h end
            end
        end
    end)
    HN.log = realLog
    if not ok then error(err) end
    for i = 1, n do
        if people[i].didSleep then slept = slept + 1 end
        Needs.forget(people[i].id)
    end
    return worst, slept, lines, people
end

return Paper
