-- HN_SizeUp.lua (v0.2.35, combat-plan.md piece 12, stage Z1): what a survivor makes of
-- one zombie. Not every zombie is the same: some run, some take far more killing, and
-- another mod may add kinds nobody here has heard of. Nobody is told which is which.
-- They watch, they fight, they remember (Joe's calls, Dec 22: only what they have seen;
-- people who have lived for months know what is common here; a kind is remembered by
-- how it is dressed).
--
-- Each zombie gets a threat number of that survivor's own. 1 is an ordinary shambler.
--
--  * FAST, seen: its real pace in tiles a second, measured by the chase list while it
--    is after someone (Chase.pace: where it stood at one pointing and at the next). Any
--    survivor who is looking at it sees that. SizeUp.fastOf turns the pace into a level:
--    0 an ordinary shamble, 1 as fast as a person walks, 2 as a person runs, 3 as a
--    person sprints, and anything between or beyond.
--  * FAST, felt: leaving, the gap did not open at the pace they were going though they
--    covered ground (HN_Flee's watch, every 3 s): the nearest one is at least that fast.
--  * TOUGH, learned in the fight: the damage of their own blows it took. An ordinary one
--    takes SizeUp.TAKES in all. One that has taken more and is still up is tough by that
--    much, and the number grows with every blow. One they killed tells them what its
--    kind takes.
--  * ITS KIND: how it is dressed (the game's outfit name). Each one sized up is one
--    meeting with that kind, kept with the person (rec.zk), and with "what zombies are
--    like" (rec.zw). One they know nothing about yet starts from its kind's average,
--    leaning on the general one while meetings are few. So the second odd-looking one is
--    treated as dangerous at once, and one running policeman among twenty walking ones
--    does not make every policeman a runner.
--  * OLD HANDS: someone made in a world that is already a month old has seen what is
--    common here: their "what zombies are like" starts from the world's own settings,
--    counted as SizeUp.OLD_N meetings. A new person starts from what everybody assumes,
--    slow and ordinary, counted as SizeUp.NEW_N meetings, and learns: the first runner
--    makes them careful of all of them, a little; it does not make every zombie a runner.
--
-- Strength is not here yet: in the game's own fights a strong zombie only changes the
-- odds of beating a bite off and how many it takes to drag someone down, which nobody
-- could tell from one fight. It comes with doors (how long one holds).
--
-- Kept for the session only (st.sz): what they know of each single zombie. Saved with
-- the person: their kinds and their general picture (a few numbers each).
--
-- Call rate:
--  * SizeUp.of: asked by HN_Pressure for each zombie they know of within 8 tiles, in the
--    once-a-second weighing that already runs there. Two table reads for most. One game
--    call (its outfit name, a field read) the first time a zombie is sized up, and for
--    each one they know nothing of once they have met a kind worth remembering.
--  * (v0.2.38) Flee.fastHook: one compare a second while leaving and followed.
--    Fight.shoveFirst: SizeUp.of once per look (4 a second), only armed with a zombie
--    within a shove's reach.
--  * SizeUp.blow: at the moment a blow of theirs lands. SizeUp.slow: at most every 3 s
--    while leaving and followed. A few sums each.
--  * SizeUp.sweep: one compare a second for anyone who has sized a zombie up; every 10 s
--    two game calls for each one they remember. A zombie they have not looked at for two
--    minutes is forgotten (its kind is not).
--  * The pace itself costs one square root per chasing zombie every 2 s (HN_Chase).
-- Nothing here runs on a timer of its own.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Chase = require "HumanNature/HN_Chase"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Grey = require "HumanNature/HN_Grey" -- (v0.2.39: blurred lines)

local SizeUp = {}
HN.SizeUp = SizeUp

-- Tiles a second: an ordinary shamble, then a person's walk, run and sprint. (v0.2.38)
-- Measured in game on Dec 22: shamblers 0.38 and 0.41 (the Size-up test); a survivor's
-- walk 2.24, run 4.9 and sprint 6.78 (the Pace test). Before that they were guesses
-- (1.1, 2.2, 3.3), and a made runner at 3.44 came out "as fast as a person sprints".
SizeUp.PACES = { 0.5, 2.25, 4.9, 6.8 }
SizeUp.SPRINTER_PACE = 3.44 -- the game's own sprinter, as measured over its first 12 tiles (at least this)
SizeUp.FAST = 0.25         -- each level of fast adds this to what it counts
SizeUp.RUNNER = 2          -- from this level only a sprint gets away from it ("a runner")
SizeUp.MARGIN = 0.25       -- a pace gets them away only if it is this much of a level faster
SizeUp.MARGIN_GREY = 0.2   -- (v0.2.39) ... give or take this, by their own line: "can I outrun that?" is a judgement
SizeUp.TAKES = 1.95        -- what an ordinary one takes: the game's Normal toughness (1.8 to 2.1)
SizeUp.TOUGH = 0.5         -- each ordinary zombie's worth it takes beyond the first adds this
SizeUp.KIND_DOUBT = 1      -- "what zombies are like" counts as this many meetings with a kind
SizeUp.OLD_N = 10          -- an old hand's picture of this world counts as this many meetings
SizeUp.NEW_N = 3           -- a new person's "they are slow and ordinary" counts as this many
SizeUp.OLD_MONTHS = 1      -- lived this long before we met them: an old hand
SizeUp.MOVED = 2           -- "the gap did not open" only counts if they covered this many tiles
SizeUp.NOTABLE = 0.25      -- a kind this far from ordinary is worth knowing again
SizeUp.HAIR = 0.05         -- this close under a level is called that level, in what is said
SizeUp.FORGET_MS = 120000
SizeUp.SWEEP_MS = 10000
-- The world's settings an old hand has lived with (plain table reads).
SizeUp.LORE_HEALTH = { 3.65, 1.95, 0.65, 2.15 } -- Toughness 1 Tough, 2 Normal, 3 Fragile, 4 Random

SizeUp.quiet = false       -- tests on scratch copies tell no one

local function say(text)
    if not SizeUp.quiet then HN.log(text) end
end

---------------------------------------------------------------------------
-- The sums (plain math)
---------------------------------------------------------------------------

-- A pace in tiles a second as a level: 0 at an ordinary shamble or slower, 1 at a
-- person's walk, 2 at their run, 3 at their sprint; a straight line between, and on past
-- the sprint at the same slope. The hook for traits (someone slow is outrun sooner).
function SizeUp.fastOf(pace)
    local p = SizeUp.PACES
    if pace == nil or pace <= p[1] then return 0 end
    for i = 2, #p do
        if pace <= p[i] then return (i - 2) + (pace - p[i - 1]) / (p[i] - p[i - 1]) end
    end
    local n = #p
    return (n - 1) + (pace - p[n]) / (p[n] - p[n - 1])
end

-- What one counts, for how fast it is (a level) and how much it takes (1 = an ordinary
-- one's worth). The hook for traits.
function SizeUp.threat(f, t)
    local w = 1 + SizeUp.FAST * f
    if t ~= 1 then w = w * (1 + SizeUp.TOUGH * (t - 1)) end
    return w
end

-- (v0.2.38, stage Z3) The slowest pace that gets someone away from a zombie of this fast
-- level: 0 a walk, 1 a run, 2 a sprint, 3 none does. The hook for traits (a bad leg, a
-- heavy pack: slower gaits).
function SizeUp.paceFor(level, m)
    m = m or SizeUp.MARGIN
    if level < 1 - m then return 0 end
    if level < 2 - m then return 1 end
    if level < 3 - m then return 2 end
    return 3
end

-- (v0.2.39) The margin this person wants right now before they trust a pace to get them
-- away: one line of their own for the flight, the fight and "they are faster".
function SizeUp.margin(rec, st, now)
    return SizeUp.MARGIN + Grey.line(rec, st, "flee.fast", SizeUp.MARGIN_GREY, now)
end

-- What this world's settings make common: the fast level and the toughness of the
-- zombies an old hand has lived among.
function SizeUp.lore()
    local lore = (SandboxVars or {}).ZombieLore or {}
    local f = 0
    if lore.Speed == 1 then
        f = SizeUp.fastOf(SizeUp.SPRINTER_PACE)
    elseif lore.Speed == 4 then
        f = SizeUp.fastOf(SizeUp.SPRINTER_PACE) * (tonumber(lore.SprinterPercentage) or 0) / 100
    end
    return f, (SizeUp.LORE_HEALTH[lore.Toughness] or SizeUp.TAKES) / SizeUp.TAKES
end

---------------------------------------------------------------------------
-- What they know
---------------------------------------------------------------------------

-- Months they had lived before we met them: the world's age when they were made, and the
-- "months since the apocalypse" setting. The hook for traits and for histories to come.
function SizeUp.livedMonths(rec)
    local m = math.floor((rec.born or 0) / 24 / 30)
    local since = tonumber((SandboxVars or {}).TimeSinceApo)
    if since ~= nil and since > 1 then m = m + since - 1 end
    return m
end

-- Their picture of zombies in general: { meetings where the pace was seen, the sum of
-- those levels, meetings where it was learned what one takes, the sum of those }. Made
-- once per person, the first time anything asks.
function SizeUp.world(rec)
    local w = rec.zw
    if w ~= nil then return w end
    if SizeUp.livedMonths(rec) >= SizeUp.OLD_MONTHS then
        local f, t = SizeUp.lore()
        local n = SizeUp.OLD_N
        w = { n, f * n, n, t * n }
        if f >= SizeUp.NOTABLE or math.abs(t - 1) >= SizeUp.NOTABLE then rec.zkHot = true end
    else
        w = SizeUp.blank()
    end
    rec.zw = w
    return w
end

-- A new person's picture: slow and ordinary, as from SizeUp.NEW_N meetings.
function SizeUp.blank()
    local n = SizeUp.NEW_N
    return { n, 0, n, n }
end

-- What they expect of one they know nothing of yet: its fast level and what it takes.
-- kind = its outfit name, or nil.
function SizeUp.expect(rec, kind)
    local w = SizeUp.world(rec)
    local wf, wt = 0, 1
    if w[1] > 0 then wf = w[2] / w[1] end
    if w[3] > 0 then wt = w[4] / w[3] end
    local k = nil
    if kind ~= nil and rec.zk ~= nil then k = rec.zk[kind] end
    if k == nil then return wf, wt end
    local d = SizeUp.KIND_DOUBT
    return (k[2] + wf * d) / (k[1] + d), (k[4] + wt * d) / (k[3] + d)
end

-- One more meeting, or a better look at one already met. i = 1 for the pace, 3 for what
-- it takes; v = the new value, old = what was counted for this zombie before (nil: nothing).
local function fold(rec, e, i, v, old)
    local w = SizeUp.world(rec)
    local k = nil
    if e.kind then
        local zk = rec.zk
        if zk == nil then
            zk = {}
            rec.zk = zk
        end
        k = zk[e.kind]
        if k == nil then
            k = { 0, 0, 0, 0 }
            zk[e.kind] = k
        end
    end
    if old == nil then
        w[i] = w[i] + 1
        if k ~= nil then k[i] = k[i] + 1 end
        old = 0
    end
    w[i + 1] = w[i + 1] + v - old
    if k ~= nil then k[i + 1] = k[i + 1] + v - old end
    local far = v
    if i == 3 then far = math.abs(v - 1) end
    if far >= SizeUp.NOTABLE then rec.zkHot = true end
end

-- What they know of this one zombie (made the first time there is something to know).
-- One game call: how it is dressed.
local function entry(st, zom, now)
    local sz = st.sz
    if sz == nil then
        sz = {}
        st.sz = sz
        st.szAt = now + SizeUp.SWEEP_MS
    end
    local e = sz[zom]
    if e == nil then
        e = { at = now, d = 0, kind = zom:getOutfitName() or false }
        sz[zom] = e
    end
    return e
end

-- How fast they hold this one to be, from what they saw and felt (nil: nothing yet).
local function fastKnown(e)
    if e.p == nil and e.felt == nil then return nil end
    local f = SizeUp.fastOf(e.p)
    if e.felt ~= nil and e.felt > f then f = e.felt end
    return f
end

local LEVEL = { "as fast as a person walks", "as fast as a person runs", "as fast as a person sprints" }

-- Its pace is news: count it, and say so the first time it crosses a level.
local function learnFast(rec, e, how)
    local f = fastKnown(e)
    if f == nil or f == e.pf then return end
    -- (a pace within a hair of a run is a run)
    local was = math.floor((e.pf or 0) + SizeUp.HAIR)
    fold(rec, e, 1, f, e.pf)
    e.pf = f
    local lv = math.floor(f + SizeUp.HAIR)
    if lv > was then
        say(Store.fullName(rec) .. " " .. how .. " that one of them is " .. (LEVEL[lv] or "faster than anyone can sprint") ..
            (e.p ~= nil and (" (" .. HN.round(e.p * 10) / 10 .. " tiles a second)") or "") ..
            (e.kind and (", dressed as " .. e.kind) or ""))
    end
end

-- The threat number of one zombie on its feet, for this survivor: the number, its fast
-- level and what it takes. See the header for what it costs.
function SizeUp.of(rec, st, zom, now)
    local e = nil
    if st.sz ~= nil then e = st.sz[zom] end
    local pace = Chase.pace(zom)
    if pace ~= nil and (e == nil or e.p == nil or pace > e.p) then
        if e == nil then e = entry(st, zom, now) end
        e.p = pace
        learnFast(rec, e, "sees")
    end
    if e == nil then
        local kind = nil
        if rec.zkHot then kind = zom:getOutfitName() end
        local f, t = SizeUp.expect(rec, kind)
        return SizeUp.threat(f, t), f, t
    end
    e.at = now
    local ef, et = SizeUp.expect(rec, e.kind or nil)
    local f = fastKnown(e) or ef
    local t = e.d / SizeUp.TAKES
    if t < et then t = et end
    return SizeUp.threat(f, t), f, t
end

-- A blow of theirs landed on it. lost = the health it took off, dead = that killed it.
function SizeUp.blow(rec, st, zom, lost, dead, now)
    if lost == nil or lost < 0 then lost = 0 end
    local e = entry(st, zom, now)
    e.at = now
    e.d = e.d + lost
    local k = e.d / SizeUp.TAKES
    if dead then
        -- now they know what this one took, whatever it was
        fold(rec, e, 3, k, e.tf)
        st.sz[zom] = nil
        return k
    end
    if k > 1 then
        fold(rec, e, 3, k, e.tf)
        e.tf = k
        -- (v0.2.42) it took that and is still up: standing their ground, they ask again
        -- whether this fight is worth it (HN_Pressure.judge reads and clears the flag)
        if k >= 1 + SizeUp.NOTABLE then st.prAgain = true end
        -- said once it is plainly more than most take, and again at each whole one's worth
        -- (v0.2.37: in game the first line read "1 times what puts most down")
        if k >= 1 + SizeUp.NOTABLE and (e.told == nil or math.floor(k) > e.told) then
            e.told = math.floor(k)
            say(Store.fullName(rec) .. " has given one of them " .. HN.round(k * 10) / 10 ..
                " times what puts most down, and it is still up" .. (e.kind and (" (dressed as " .. e.kind .. ")") or ""))
        end
    end
    return k
end
Fight.onBlow = SizeUp.blow

-- Leaving, the gap to the nearest one did not open. level = 1 at a walk, 2 at a run, 3
-- at a sprint; moved = the tiles they covered meanwhile.
function SizeUp.slow(rec, st, zom, level, moved, now)
    if zom == nil or moved == nil or moved < SizeUp.MOVED then return false end
    local e = entry(st, zom, now)
    e.at = now
    if e.felt ~= nil and e.felt >= level then return false end
    e.felt = level
    learnFast(rec, e, "finds")
    return true
end
Flee.slowHook = SizeUp.slow

-- (v0.2.38, stage Z3) Leaving: the pace it takes to get away from the fastest one after
-- them that they know of (st.zFast, kept by HN_Pressure's once-a-second weighing). nil:
-- none after them, or nothing known. One compare.
Flee.fastHook = function(rec, st, now)
    if st.zFast == nil then return nil end
    return SizeUp.paceFor(st.zFast, SizeUp.margin(rec, st, now))
end

-- (v0.2.38, stage Z3) Fighting: should this one be put on the floor first? A fast one:
-- one they could not walk away from. Asked only with a weapon in hand and
-- that zombie within a shove's reach.
-- (v0.2.42, stage Z4) ... or one that takes a lot of killing, as they hold it: on the
-- floor a blow lands on the head far more often (the game's rule).
SizeUp.FLOOR_TOUGH = 1.5
Fight.shoveFirst = function(rec, st, zom, now)
    local _, f, t = SizeUp.of(rec, st, zom, now)
    return SizeUp.paceFor(f, SizeUp.margin(rec, st, now)) >= 1 or t >= SizeUp.FLOOR_TOUGH
end

-- For tests and the console: what they know of this one zombie itself. Its best pace
-- seen (tiles a second), the level felt leaving, the damage of theirs it has taken.
function SizeUp.known(st, zom)
    local e = nil
    if st.sz ~= nil then e = st.sz[zom] end
    if e == nil then return nil, nil, 0 end
    return e.p, e.felt, e.d
end

-- For tests that must leave no trace: forget one zombie.
function SizeUp.forget(st, zom)
    if st.sz == nil then return end
    st.sz[zom] = nil
    for _ in pairs(st.sz) do return end
    st.sz, st.szAt = nil, nil
end

-- Forget the zombies that are gone, and the ones not looked at for a long while (the
-- game uses a zombie's object again for another). Their kinds stay.
local gone = {}
function SizeUp.sweep(st, now)
    local sz = st.sz
    if sz == nil or now < (st.szAt or 0) then return end
    st.szAt = now + SizeUp.SWEEP_MS
    local n, left = 0, 0
    for zom, e in pairs(sz) do
        if now - e.at > SizeUp.FORGET_MS or zom:isDead() or zom:getCurrentSquare() == nil then
            n = n + 1
            gone[n] = zom
        else
            left = left + 1
        end
    end
    for i = 1, n do
        sz[gone[i]] = nil
        gone[i] = nil
    end
    if left == 0 then st.sz, st.szAt = nil, nil end
end

-- For the test window and the console: what they make of zombies in general, and the
-- kinds they would know again. A list of lines.
function SizeUp.describe(rec)
    local name = Store.fullName(rec)
    local w = SizeUp.world(rec)
    local f, t = SizeUp.expect(rec, nil)
    local lines = {}
    local months = SizeUp.livedMonths(rec)
    lines[1] = name .. " (" .. (months >= SizeUp.OLD_MONTHS and (months .. " month(s) lived before we met them: an old hand") or "new to all this") ..
        ") takes an unknown zombie for " .. HN.round(SizeUp.threat(f, t) * 100) / 100 .. " ordinary ones: fast level " ..
        HN.round(f * 100) / 100 .. " from " .. w[1] .. " meetings, takes x" .. HN.round(t * 100) / 100 .. " from " .. w[3]
    if rec.zk ~= nil then
        local names = {}
        for kind in pairs(rec.zk) do names[#names + 1] = kind end
        table.sort(names)
        for i = 1, #names do
            local k = rec.zk[names[i]]
            local kf, kt = SizeUp.expect(rec, names[i])
            -- by what that kind itself showed them, not by what they think of zombies in general
            if (k[1] > 0 and k[2] / k[1] >= SizeUp.NOTABLE) or (k[3] > 0 and math.abs(k[4] / k[3] - 1) >= SizeUp.NOTABLE) then
                lines[#lines + 1] = "  dressed as " .. names[i] .. ": counts " .. HN.round(SizeUp.threat(kf, kt) * 100) / 100 ..
                    " (fast level " .. HN.round(kf * 100) / 100 .. " from " .. k[1] .. ", takes x" .. HN.round(kt * 100) / 100 .. " from " .. k[3] .. ")"
            end
        end
    end
    return lines
end

return SizeUp
