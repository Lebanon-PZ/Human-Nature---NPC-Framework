-- Human Nature: pressure (v0.2.14, combat-plan.md piece 11, stage P1: the number alone).
--
-- Joe (2026-12-20): "i want npc's to have a sort of pressure system when fighting. as
-- they are fighting, pressure rises depending on the situation. more zombies after
-- them, more pressure. they kill zombies, relieves some pressure. negative moodles
-- adds pressure." And (2026-12-21): "NPCs should have unique pressure signatures.
-- Either having more or less, and/or losing or gaining at different rates."
--
-- One number per survivor, 0 to 100: how badly this fight is going for them right now.
-- It is ours, not the game's (a player has no such number, they decide for
-- themselves), so every number in this file is a starting guess, and each sits in one
-- function a trait can change later.
--
-- THIS BUILD ONLY KEEPS THE NUMBER. Nothing a survivor does reads it yet: standing or
-- running is still the count rule of v0.2.12 (HN_Fight.lua). Stage P3 hands that
-- choice to the bands worked out here.
--
-- How it moves, once a second for a survivor who knows of a zombie:
--  * The weight on them: each zombie they know of within Pressure.FAR tiles that is
--    after them counts 1 within Pressure.NEAR tiles and a half further off; one that
--    has not noticed them a quarter. A sprinter counts half as much again, a crawler
--    half. Their own state weighs too: health under half, bleeding, a fresh bite.
--  * What they can carry: bare hands half a zombie, a weapon in hand one and a half,
--    a little more with skill in it and with a long one.
--  * More weight than they can carry: it rises, Pressure.RISE a second for each zombie
--    over. Otherwise it falls: Pressure.FALL a second, twice that once the nearest one
--    they know of is Pressure.GAP tiles off, and Pressure.CLEAR a second when they
--    know of no live zombie at all.
--  * Rising is made faster by panic, the strongest of these (Joe: "a panicked person
--    gets pressure fast which makes them want to leave the fight"), and by each level
--    of another bad moodle. Brave, Cowardly, nerve and Desensitized count through
--    panic only, or they would count twice. Falling is never changed by these.
--  * Things that happen land at once (Pressure.EVENTS): a bite 30, a kill 15 off.
--    Each is told from the one place it happens (HN.news), so nothing counts twice.
--    The number is kept between 0 and 100 and the band looked at there and then.
--
-- Their own make-up (Joe's "unique pressure signatures"): three hidden numbers rolled
-- once per person and saved with them, most people near the middle:
--  * takes: where their lines sit (x0.7 to x1.3). Someone who takes a lot breaks at
--    91, someone who takes little at 49.
--  * builds: how fast it goes up for them (x0.5 to x1.5), every second and every
--    thing that happens.
--  * sheds: how fast it comes off them (x0.5 to x1.5), the same.
--  So two people with the same traits in the same fight give up at different moments.
--
-- The bands (what stage P3 will act on). The line going up is higher than the line
-- coming back down, so nobody flickers between two (Joe's ask):
--    holding; making distance from 40, back under 30; broken from 70, back under 50
--    and only with nothing after them.
--  Coming down, a band is kept at least Pressure.HOLD_MS; going up is never held
--  back. Someone who broke does not come back to holding until the flee rules also
--  call them calm.
--
-- Not saved (the make-up is): it changes in seconds and is 0 again by the time anyone
-- loads.
--
-- Not yet (stage P5, "the smaller things"): zombies on two or three sides, one behind
-- them, alarms and gunfire, the dark, lying on the floor, company, months survived,
-- zombies killed in their life. Pain and Sick moodles are not built yet.
--
-- Call rate: Pressure.update rides the "flee.update" job, once a game second per
-- survivor with a body, straight after the look for zombies they already take.
--  * Pressure 0 and no zombie seen or felt in the last 20 s: six compares, no game
--    calls. That is nearly everybody, nearly always.
--  * Otherwise: plain math over the shared zombie scan; for each zombie they know of
--    within 20 tiles 2 game calls (is it dead, is it in the world), and for each within
--    8 tiles 3 or 4 more (is it after them, a crawler, a sprinter). Then at most one
--    read of their weapon's reach and their health.
-- Pressure.add runs once per thing that happens (a bite, a kill): a few compares.
-- Once a second is enough: it is a mood, not a motion, and takes seconds to cross a line.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Panic = require "HumanNature/HN_Panic"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"

local Pressure = {}
HN.Pressure = Pressure

Pressure.NEAR = 3          -- a zombie after them this close counts in full
Pressure.FAR = 8           -- ... and out to here, a half
Pressure.KNOWN_R = 20      -- "do they know of any live zombie at all" looks this far
Pressure.W_NEAR = 1
Pressure.W_FAR = 0.5
Pressure.W_UNAWARE = 0.25  -- one that has not noticed them
Pressure.SPRINTER = 1.5
Pressure.CRAWLER = 0.5
Pressure.SPEED_SPRINTER = 1 -- the game's own number for a sprinter (IsoZombie.SPEED_SPRINTER)
Pressure.HURT = 0.5        -- health under half
Pressure.BLEED = 0.25      -- a wound that bleeds
Pressure.BITE = 1          -- a fresh bite (Fight.BITE_FRESH_MIN)
Pressure.HANDS = 0.5       -- what bare hands can carry, in zombies
Pressure.ARMED = 1.5       -- a weapon in hand
Pressure.SKILL = 0.05      -- more for each weapon level
Pressure.LONG_REACH = 1.3  -- a weapon that reaches this far (tiles) keeps them further off
Pressure.LONG = 0.25
Pressure.RISE = 6          -- a second, for each zombie over
Pressure.FALL = 4          -- a second
Pressure.GAP = 6           -- the nearest one they know of this far off: it falls faster
Pressure.GAP_MULT = 2
Pressure.CLEAR = 10        -- a second, when they know of no live zombie
Pressure.PANIC = { [0] = 1, 1.25, 1.5, 2, 3 } -- by Panic moodle level
Pressure.MOOD = 0.1        -- faster for each level of: out of breath, Tired, Heavy Load
Pressure.MOOD_HALF = 0.05  -- ... of: Hungry, Thirsty
Pressure.UP = { 40, 70 }   -- making distance, broken: going up
Pressure.DOWN = { 30, 50 } -- ... and coming back down
Pressure.TOP = 95          -- no line sits higher than this, or nothing could reach it
Pressure.HOLD_MS = 1500    -- coming down, a band is kept at least this long
Pressure.MAX_GAP_S = 15    -- a longer gap between updates counts as this (fast-forward)
Pressure.BANDS = { [0] = "holding", "making distance", "broken" }

-- Things that happen, in one go (HN.news tells them; see the header).
Pressure.EVENTS = { bitten = 30, cut = 20, scratched = 12, beatenOff = 5, weaponBroke = 20, down = 40,
    kill = -15, floored = -6, bandaged = -5 }
Pressure.WORDS = { bitten = "bitten", cut = "cut", scratched = "scratched", beatenOff = "beat a bite off",
    weaponBroke = "their weapon broke", down = "knocked down", kill = "a kill", floored = "put one on the floor",
    bandaged = "a wound bandaged" }
-- These count only while they know of a zombie (being tripped up alone is not a fight).
Pressure.FIGHT_ONLY = { down = true }

-- Their own make-up: what the three rolls (0 to 100) become.
Pressure.TAKE = { 0.7, 1.3 }
Pressure.BUILD = { 0.5, 1.5 }
Pressure.SHED = { 0.5, 1.5 }

Pressure.quiet = false     -- the self-test's scratch copies tell no one

---------------------------------------------------------------------------
-- Their own make-up
---------------------------------------------------------------------------

-- 0 to 100, most people near 50: the mean of two rolls (wider than the three of
-- personality, so people differ enough to see).
local function rollOne(r)
    return math.floor((r(101) + r(101)) / 2 + 0.5)
end

-- Once per person, ever (the first time anything asks). Saved with them.
function Pressure.make(rec, r)
    local m = rec.pr
    if m ~= nil then return m end
    r = r or ZombRand
    m = { t = rollOne(r), b = rollOne(r), s = rollOne(r) }
    rec.pr = m
    return m
end

local function span(range, v)
    return range[1] + (range[2] - range[1]) * v / 100
end

-- The three hooks for traits: where their lines sit, how fast it builds, how fast it
-- comes off.
function Pressure.takes(rec) return span(Pressure.TAKE, Pressure.make(rec).t) end
function Pressure.builds(rec) return span(Pressure.BUILD, Pressure.make(rec).b) end
function Pressure.sheds(rec) return span(Pressure.SHED, Pressure.make(rec).s) end

-- Their lines: making distance and broken, going up; then coming back down.
function Pressure.lines(takes)
    local up1, up2 = Pressure.UP[1] * takes, Pressure.UP[2] * takes
    if up2 > Pressure.TOP then up2 = Pressure.TOP end
    if up1 > up2 then up1 = up2 end
    return up1, up2, Pressure.DOWN[1] * takes, Pressure.DOWN[2] * takes
end

---------------------------------------------------------------------------
-- The sums (plain math: the self-test runs these on made-up numbers)
---------------------------------------------------------------------------

-- How much faster it builds: panic, then a tenth for each level of the other bad
-- moodles (half for hunger and thirst), then company (stage P5: 1 for now).
function Pressure.speedOf(panicLv, moods, halfMoods, company)
    return (Pressure.PANIC[panicLv] or 1) * (1 + moods * Pressure.MOOD + halfMoods * Pressure.MOOD_HALF) * (company or 1)
end

-- How fast it moves, a second. over = the weight on them less what they can carry;
-- known = zombies they know of within FAR; best2 = squared distance to the nearest
-- live one they know of (nil: none); any = they know of a live zombie at all.
function Pressure.rate(over, known, best2, any, speed, builds, sheds)
    if known > 0 and over > 0 then return Pressure.RISE * over * speed * builds end
    local fall = Pressure.FALL
    if not any then
        fall = Pressure.CLEAR
    elseif best2 == nil or best2 >= Pressure.GAP * Pressure.GAP then
        fall = fall * Pressure.GAP_MULT
    end
    return -fall * sheds
end

-- Which band they are in now. band = the one they were in, heldMs = for how long,
-- after = zombies after them, calm = the flee rules call them calm, broke = they
-- broke in this fight.
function Pressure.bandFor(p, band, takes, heldMs, after, calm, broke)
    local up1, up2, down1, down2 = Pressure.lines(takes)
    if p >= up2 then return 2 end
    if band == 0 then
        if p >= up1 then return 1 end
        return 0
    end
    if heldMs < Pressure.HOLD_MS then return band end
    if band == 2 then
        if p < down2 and after == 0 then return 1 end
        return 2
    end
    if p < down1 and (not broke or calm) then return 0 end
    return 1
end

-- Seconds for pressure to go from 0 to a line at this rate (nil: it never does).
function Pressure.timeTo(line, rate)
    if rate <= 0 then return nil end
    return line / rate
end

---------------------------------------------------------------------------
-- Reading the survivor and the world
---------------------------------------------------------------------------

-- How much one zombie counts for what it is. The hook for traits.
function Pressure.kind(zom)
    if zom:isCrawling() then return Pressure.CRAWLER end
    if zom:getSpeedType() == Pressure.SPEED_SPRINTER then return Pressure.SPRINTER end
    return 1
end

-- The zombies on them. Returns the weight, how many they know of within FAR, how many
-- of those are after them, the squared distance to the nearest live one they know of
-- (nil: none within KNOWN_R), and whether they know of any live one at all.
function Pressure.weigh(body, rec, st, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0, 0, 0, nil, false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local near2, far2, all2 = Pressure.NEAR * Pressure.NEAR, Pressure.FAR * Pressure.FAR, Pressure.KNOWN_R * Pressure.KNOWN_R
    local w, known, after, best, any = 0, 0, 0, nil, false
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= all2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    any = true
                    if best == nil or d2 < best then best = d2 end
                    if d2 <= far2 then
                        known = known + 1
                        local one = Pressure.W_UNAWARE
                        if Fight.after(zom, body, rec.id) then
                            after = after + 1
                            one = Pressure.W_FAR
                            if d2 <= near2 then one = Pressure.W_NEAR end
                        end
                        w = w + one * Pressure.kind(zom)
                    end
                end
            end
        end
    end
    return w, known, after, best, any
end

-- What their own state adds to the weight. The hook for traits.
function Pressure.hurt(rec)
    local w = 0
    if Health.overall(rec) < 50 then w = w + Pressure.HURT end
    local hp = rec.hp
    if hp ~= nil then
        for i = 1, Health.N do
            local p = hp[i]
            if p ~= nil and p.bl ~= nil and p.ba == nil then
                w = w + Pressure.BLEED
                break
            end
        end
        if Fight.freshBite(rec) then w = w + Pressure.BITE end
    end
    return w
end

-- What they can carry, in zombies. The hook for traits.
function Pressure.carries(rec, body)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return Pressure.HANDS end
    local c = Pressure.ARMED + Fight.weaponLevel(rec) * Pressure.SKILL
    if Fight.reach(rec, h) >= Pressure.LONG_REACH then c = c + Pressure.LONG end
    return c
end

-- Who stands with them (stage P5): 1 = nobody. The hook for groups.
function Pressure.company(rec, st) return 1 end

-- How much faster it builds for them now.
function Pressure.speed(rec, st)
    local moods = (st.breathLv or 0) + Needs.level(rec, "fatigue") + Carry.level(rec)
    local half = Needs.level(rec, "hunger") + Needs.level(rec, "thirst")
    return Pressure.speedOf(Panic.level(st), moods, half, Pressure.company(rec, st))
end

---------------------------------------------------------------------------
-- Keeping the number
---------------------------------------------------------------------------

function Pressure.reset(st)
    st.pr, st.prAt, st.prBand, st.prBandAt, st.prBroke = 0, nil, 0, nil, nil
    st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = nil, nil, nil, nil, nil, nil
end

function Pressure.value(st) return st.pr or 0 end
function Pressure.band(st) return st.prBand or 0 end

-- Look at the band again; a console line (debug) when it changes.
local function setBand(rec, st, now)
    local band = st.prBand or 0
    local held = Pressure.HOLD_MS
    if st.prBandAt ~= nil then held = now - st.prBandAt end
    local nb = Pressure.bandFor(st.pr or 0, band, Pressure.takes(rec), held, st.prAfter or 0, not st.fleeing, st.prBroke == true)
    if nb == band then return end
    st.prBand, st.prBandAt = nb, now
    if nb == 2 then st.prBroke = true elseif nb == 0 then st.prBroke = nil end
    if Pressure.quiet then return end
    local up1, up2 = Pressure.lines(Pressure.takes(rec))
    local name = Store.fullName(rec)
    if nb > band then
        local line = up1
        if nb == 2 then line = up2 end
        HN.dlog(name .. "'s pressure is " .. HN.round(st.pr) .. ", past their line of " .. HN.round(line) .. ": " .. Pressure.BANDS[nb] ..
            " (" .. Pressure.whyText(st) .. ")")
    else
        HN.dlog(name .. "'s pressure is down to " .. HN.round(st.pr) .. ": " .. Pressure.BANDS[nb])
    end
end

-- Once a game second per survivor with a body (see the header).
function Pressure.update(body, rec, st, now)
    local p = st.pr or 0
    if p <= 0 and (st.prBand or 0) == 0 then
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then
            st.prAt = nil
            return
        end
    end
    local dt = 0
    if st.prAt ~= nil then dt = (now - st.prAt) / 1000 end
    if dt < 0 then dt = 0 elseif dt > Pressure.MAX_GAP_S then dt = Pressure.MAX_GAP_S end
    st.prAt = now
    local w, known, after, best, any = Pressure.weigh(body, rec, st, now)
    local carry, speed = 0, 1
    if known > 0 then
        w = w + Pressure.hurt(rec)
        carry = Pressure.carries(rec, body)
        if w > carry then speed = Pressure.speed(rec, st) end
    end
    local rate = Pressure.rate(w - carry, known, best, any, speed, Pressure.builds(rec), Pressure.sheds(rec))
    p = p + rate * dt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    st.pr, st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = p, w, carry, speed, rate, after, known
    setBand(rec, st, now)
end

-- A thing happened to them (see Pressure.EVENTS). Lands at once.
function Pressure.add(rec, st, what, now)
    local amt = Pressure.EVENTS[what]
    if amt == nil then return end
    now = now or HN.now()
    if Pressure.FIGHT_ONLY[what] then
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then return end
    end
    if amt > 0 then amt = amt * Pressure.builds(rec) else amt = amt * Pressure.sheds(rec) end
    local old = st.pr or 0
    local p = old + amt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    if p == old then return end
    st.pr = p
    if not Pressure.quiet then
        local sign = ""
        if amt > 0 then sign = "+" end
        HN.dlog(Store.fullName(rec) .. ": pressure " .. sign .. HN.round(amt) .. " (" .. (Pressure.WORDS[what] or what) .. "), now " .. HN.round(p))
    end
    setBand(rec, st, now)
end

-- Everything that happens in a fight is told through HN.news (HN_Core.lua).
HN.fightNews = function(rec, st, what) Pressure.add(rec, st, what) end

---------------------------------------------------------------------------
-- For people (on command only)
---------------------------------------------------------------------------

local function two(v) return HN.round(v * 100) / 100 end
local function one(v) return HN.round(v * 10) / 10 end

-- "pressure 41 (making distance)"
function Pressure.describe(st)
    local t = "pressure " .. HN.round(st.pr or 0)
    local band = st.prBand or 0
    if band > 0 then t = t .. " (" .. Pressure.BANDS[band] .. ")" end
    return t
end

-- "takes x1.12, builds x0.8, sheds x1.3 (lines at 45 and 78)"
function Pressure.makeText(rec)
    local takes = Pressure.takes(rec)
    local up1, up2 = Pressure.lines(takes)
    return "takes x" .. two(takes) .. ", builds x" .. two(Pressure.builds(rec)) .. ", sheds x" .. two(Pressure.sheds(rec)) ..
        " (lines at " .. HN.round(up1) .. " and " .. HN.round(up2) .. ")"
end

-- Why it last moved: "3 zombie(s) known, 2 after them: weight 2.5 against 1.5, x2 faster, +12 a second"
function Pressure.whyText(st)
    if st.prRate == nil then return "nothing weighed yet" end
    local t = (st.prKnown or 0) .. " zombie(s) known, " .. (st.prAfter or 0) .. " after them: weight " .. two(st.prW or 0) ..
        " against " .. two(st.prC or 0)
    if (st.prK or 1) ~= 1 then t = t .. ", x" .. two(st.prK) .. " faster" end
    local sign = ""
    if st.prRate > 0 then sign = "+" end
    return t .. ", " .. sign .. one(st.prRate) .. " a second"
end

---------------------------------------------------------------------------
-- One-click self-test (on command only), on made-up numbers and scratch copies: the
-- real survivor's pressure is not changed. Returns lines; the last is the summary.
---------------------------------------------------------------------------
function Pressure.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        Pressure.quiet = true
        local good, res, detail = pcall(fn)
        Pressure.quiet = false
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "pressure test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "pressure test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "pressure test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    -- a scratch person: make-up in the middle unless given
    local function copy(t, b, s) return { id = "pressureTest", first = "Test", last = "Copy", pr = { t = t or 50, b = b or 50, s = s or 50 } } end
    local armed, hands = Pressure.ARMED, Pressure.HANDS
    local now = HN.now()
    step("one zombie close: it eases off for an armed person, and builds for bare hands", function()
        local a = Pressure.rate(1 - armed, 1, 1, true, 1, 1, 1)
        local b = Pressure.rate(1 - hands, 1, 1, true, 1, 1, 1)
        if not near(a, -Pressure.FALL) or not near(b, Pressure.RISE * 0.5) then return a .. ", " .. b end
        return true, "armed " .. a .. " a second, bare hands +" .. b
    end)
    step("more zombies, more pressure: two close build slowly, five close break them in seconds", function()
        local r2, r5 = Pressure.rate(2 - armed, 2, 1, true, 1, 1, 1), Pressure.rate(5 - armed, 5, 1, true, 1, 1, 1)
        local t2, t5 = Pressure.timeTo(Pressure.UP[1], r2), Pressure.timeTo(Pressure.UP[2], r5)
        if not near(r2, 3) or not near(r5, 21) or t5 >= 5 or t2 <= 10 then return r2 .. ", " .. r5 end
        return true, "two: the first line in " .. one(t2) .. " s; five: broken in " .. one(t5) .. " s"
    end)
    step("panic builds it fastest: Nervous x1.25, Alarmed x1.5, Frightened x2, Terrified x3", function()
        local S = Pressure.speedOf
        if not near(S(0, 0, 0), 1) or not near(S(1, 0, 0), 1.25) or not near(S(2, 0, 0), 1.5) or not near(S(3, 0, 0), 2) or not near(S(4, 0, 0), 3) then return "speeds" end
        local calm, terr = Pressure.rate(0.5, 2, 1, true, S(0, 0, 0), 1, 1), Pressure.rate(0.5, 2, 1, true, S(4, 0, 0), 1, 1)
        if not near(terr, calm * 3) then return calm .. ", " .. terr end
        -- falling is never changed by it
        if not near(Pressure.rate(-0.5, 1, 1, true, S(4, 0, 0), 1, 1), -Pressure.FALL) then return "falling changed" end
        return true, "two close: calm +" .. calm .. " a second, Terrified +" .. terr
    end)
    step("other bad moodles: a tenth faster for each level; hunger and thirst half that", function()
        local a, b = Pressure.speedOf(0, 3, 0), Pressure.speedOf(0, 0, 2)
        if not near(a, 1.3) or not near(b, 1.1) or not near(Pressure.speedOf(3, 2, 0), 2.4) then return a .. ", " .. b end
        return true
    end)
    step("things that happen land at once: bitten +30, a kill 15 off, kept between 0 and 100", function()
        local c, s = copy(), {}
        Pressure.reset(s)
        Pressure.add(c, s, "bitten", now)
        local a = s.pr
        Pressure.add(c, s, "kill", now)
        local b = s.pr
        Pressure.add(c, s, "kill", now); Pressure.add(c, s, "kill", now)
        local low = s.pr
        for i = 1, 5 do Pressure.add(c, s, "bitten", now) end
        if not near(a, 30) or not near(b, 15) or low ~= 0 or s.pr ~= 100 then return a .. ", " .. b .. ", " .. low .. ", " .. s.pr end
        return true
    end)
    step("the lines: up at 40 and 70, back down only under 30 and 50, so nobody flickers", function()
        local B = Pressure.bandFor
        local long = Pressure.HOLD_MS
        if B(39, 0, 1, long, 1, true, false) ~= 0 or B(40, 0, 1, long, 1, true, false) ~= 1 then return "up at 40" end
        if B(35, 1, 1, long, 1, true, false) ~= 1 or B(29, 1, 1, long, 1, true, false) ~= 0 then return "down under 30" end
        if B(70, 1, 1, 0, 1, true, false) ~= 2 then return "up at 70, never held back" end
        if B(60, 2, 1, long, 0, true, true) ~= 2 or B(49, 2, 1, long, 0, true, true) ~= 1 then return "down under 50" end
        if B(10, 2, 1, long, 1, true, true) ~= 2 then return "broken stays while one is after them" end
        return true
    end)
    step("coming down, a band is kept 1.5 seconds; one who broke holds again only once calm", function()
        local B = Pressure.bandFor
        if B(10, 1, 1, Pressure.HOLD_MS - 1, 0, true, false) ~= 1 or B(10, 1, 1, Pressure.HOLD_MS, 0, true, false) ~= 0 then return "kept" end
        if B(10, 1, 1, 99999, 0, false, true) ~= 1 or B(10, 1, 1, 99999, 0, true, true) ~= 0 then return "calm" end
        return true
    end)
    step("it falls 4 a second, 8 once they have a gap, 10 when they know of none", function()
        local a, b, c = Pressure.rate(-1, 1, 4, true, 1, 1, 1), Pressure.rate(-1, 1, Pressure.GAP * Pressure.GAP, true, 1, 1, 1), Pressure.rate(0, 0, nil, false, 1, 1, 1)
        if not near(a, -4) or not near(b, -8) or not near(c, -10) then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("people differ: the same fight breaks one in seconds and another much later", function()
        local steady, jumpy = copy(100, 0, 100), copy(0, 100, 0)
        local _, upS = Pressure.lines(Pressure.takes(steady))
        local _, upJ = Pressure.lines(Pressure.takes(jumpy))
        local tS = Pressure.timeTo(upS, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(steady), Pressure.sheds(steady)))
        local tJ = Pressure.timeTo(upJ, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(jumpy), Pressure.sheds(jumpy)))
        if not near(upS, 91) or not near(upJ, 49) or not near(tS, 91 / 4.5) or not near(tJ, 49 / 13.5) then return upS .. ", " .. upJ .. ", " .. tS .. ", " .. tJ end
        -- a bite: 15 for one, 45 for the other
        local a, b = {}, {}
        Pressure.reset(a); Pressure.reset(b)
        Pressure.add(steady, a, "bitten", now); Pressure.add(jumpy, b, "bitten", now)
        if not near(a.pr, 15) or not near(b.pr, 45) then return a.pr .. ", " .. b.pr end
        return true, "three close: one breaks in " .. one(tJ) .. " s, the other in " .. one(tS) .. " s"
    end)
    step(Store.fullName(rec) .. "'s own make-up and fights can be read", function()
        local takes, builds = Pressure.takes(rec), Pressure.builds(rec)
        local up1, up2 = Pressure.lines(takes)
        local carry, speed = Pressure.HANDS, 1
        if body ~= nil then carry, speed = Pressure.carries(rec, body), Pressure.speed(rec, st) end
        local parts = {}
        for _, k in ipairs({ 1, 3, 5 }) do
            local rate = Pressure.rate(k - carry, k, 1, true, speed, builds, 1)
            if rate <= 0 then
                parts[#parts + 1] = k .. " close: it eases off"
            else
                parts[#parts + 1] = k .. " close: making distance in " .. one(Pressure.timeTo(up1, rate)) .. " s, broken in " .. one(Pressure.timeTo(up2, rate)) .. " s"
            end
        end
        return true, Pressure.describe(st) .. " now; " .. Pressure.makeText(rec) .. "; can carry " .. two(carry) .. "; " .. table.concat(parts, "; ")
    end)
    lines[#lines + 1] = "PRESSURE TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Pressure
