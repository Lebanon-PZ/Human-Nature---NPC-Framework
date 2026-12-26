-- HN_LiveTest.lua (v0.3.47): the stress test of a living world (test window, World page). Debug tool: a player
-- never runs this. In a world you can lose, Invisible and god mode on, standing still, the zoom left alone.
--
-- (Joe, 2026-12-25: "stress test with 300 NPCs on the map. If that is solid, 900, then 1500"; "at normal or regular
-- accelerated speed, can we run it and can others? So no time skips. Real time or fast forward only"; "zoom affects
-- fps, dont use fps as a measure"; "make sure to measure spikes too".)
--
--  1. Everybody is taken away, and the empty world is measured where you stand: at normal speed and at each of the game's
--     own three fast-forward speeds. Then a save, timed.
--  2. The world is filled with n people by the very job that fills a new one (HN_Spawn): all over the map, in houses, with
--     their homes, kin and things.
--  3. They live, and it is measured again: each speed in turn, LT.WITH seconds of real time. The clock is never
--     moved by hand.
--  4. A save, timed. They stay: "Remove all survivors" takes them away.
-- What is said, for each speed: our work a frame, how long a whole frame took, the spikes with what was behind them,
-- how much of the hourly far-away work waited at most, and how long it took to get through it. And whether they lived: ate,
-- drank, slept, moved, met, died.
--  * FAIL (what broke is named): a Lua error, a job switched off, hourly work left out or never caught up
--    with before the next hour, a freeze of LT.FREEZE ms or more with a job of ours behind it, or people who did not live.
--  * PASS: none of that. Whether the numbers are good enough is for a person.
--
-- Call rate: on command only. While it runs, a look about four times a second (counters, one pass over a list of
-- speeds). One pass over everybody before and after.
-- Game calls (javap, 42.23): getSpeedControls():SetCurrentGameSpeed(int), GameTime.setMultiplier(float) as HN_Auto's speed step,
-- getTrueMultiplier(); saveGame() (global); PerformanceSettings.setFramerateUncapped(boolean).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Spawn"
require "HumanNature/HN_TestWindow"

local HN = HumanNature
local RT, Store, Spawn, Paper, Needs, Sched, Win = HN.RT, HN.Store, HN.Spawn, HN.Paper, HN.Needs, HN.Sched, HN.TestWindow

local LT = {}
HN.LiveTest = LT
LT.SPEEDS = { 1, 5, 20, 40 }           -- the game's own four buttons
LT.WITHOUT = { 45, 30, 30, 30 }        -- real seconds each, nobody there
LT.WITH = { 120, 90, 90, 60 }          -- and with them
LT.SETTLE_S = 4                        -- real seconds after a change of speed that are not measured
LT.FILL_MOST_S = 900                   -- real seconds the filling may take
LT.FREEZE = 200
LT.run = nil
if HN.Auto ~= nil and HN.Auto.LONG ~= nil then for _, n in ipairs({ 300, 450, 900, 1500 }) do HN.Auto.LONG["live" .. n] = 90000 end end -- (counted on the mod's clock, which runs forty times as fast)

local COUNT = { { "ate", " eats " }, { "drank", " drinks " }, { "lay down to sleep", " to sleep" }, { "set out for something", " goes looking for " }, { "went through a house (and home again)", " has been through a house" }, { "came home in the evening", " is home" }, { "died", " dies " } }

local ms2 = Sched.Class.ms2
local function real() return getTimestampMs() end
local function speed(k)
    UIManager.getSpeedControls():SetCurrentGameSpeed(k)
    getGameTime():setMultiplier(LT.SPEEDS[k])
end
local function cap(c, back)
    HN.tryOnce("livetest.cap", function()
        local p = getPerformance()
        if back then p:setFramerateUncapped(c.uncapped) else c.uncapped = p:isFramerateUncapped() == true p:setFramerateUncapped(true) end
    end)
end
local function off()
    local l = {}
    for id in pairs(HN.disabled) do l[#l + 1] = id end
    for i = 1, #Sched.order do if Sched.order[i].off then l[#l + 1] = Sched.order[i].name end end
    table.sort(l)
    return l
end
-- After so much real time (the mod's own timers go by the game's clock).
local function later(c, secs, fn)
    local at = real() + secs * 1000
    local function look()
        if LT.run ~= c then return end
        if real() < at then return RT.after(0.1, look) end
        fn()
    end
    RT.after(0.1, look)
end

-- Who there is, and how they are.
local function people()
    local t = { n = 0, home = 0, group = 0, hungry = 0, thirsty = 0, at = {} }
    for id, r in pairs(Store.records()) do
        t.n = t.n + 1
        if r.home ~= nil then t.home = t.home + 1 end
        if r.grp ~= nil then t.group = t.group + 1 end
        if Needs.level(r, "hunger") >= 3 then t.hungry = t.hungry + 1 end
        if Needs.level(r, "thirst") >= 3 then t.thirsty = t.thirsty + 1 end
        t.at[id] = { r.x, r.y, r.home ~= nil and r.home.b or nil }
    end
    return t
end
local function tally()
    local t = {}
    for _, m in ipairs({ "FarFolk", "Travel", "News", "Happen", "World", "Weather" }) do
        for k, v in pairs(HN[m] ~= nil and HN[m].count or {}) do if type(v) == "number" then t[m .. "." .. k] = v end end
    end
    return t
end

---------------------------------------------------------------------------
-- One reading
---------------------------------------------------------------------------
-- Where the time went: the jobs that took most of it since then, in ms a second and ms a call.
local function jobsNow() local t = {} for _, j in ipairs(Sched.order) do t[j.name] = { j.ms, j.calls } end return t end
local function jobsSince(was, secs)
    local l, out = {}, {}
    for _, j in ipairs(Sched.order) do
        local w = was[j.name] or { 0, 0 }
        if j.ms - w[1] > 0 then l[#l + 1] = { j.name, j.ms - w[1], j.calls - w[2] } end
    end
    table.sort(l, function(a, b) return a[2] > b[2] end)
    for i = 1, math.min(#l, 9) do out[i] = l[i][1] .. " " .. ms2(l[i][2] / secs) .. " (" .. l[i][3] .. " x " .. ms2(l[i][2] / l[i][3]) .. ")" end
    return table.concat(out, ", ")
end
local function measure(c, k, secs, what, fn)
    speed(k)
    later(c, LT.SETTLE_S, function()
        local r = { k = k, what = what, h0 = Needs.now(), t0 = real(), most = 0, long = 0, since = nil, back = 0, houses = 0, drop0 = Sched.dropped }
        local mark, jobs0 = RT.stressMark(), jobsNow()
        local function look()
            if LT.run ~= c then return end
            local t, q = real(), Sched:queued()
            if q > r.most then r.most = q end
            if Paper.workN > r.houses then r.houses = Paper.workN end
            if q > 0 then r.since = r.since or t r.long = math.max(r.long, t - r.since) else r.since = nil end
            if getGameTime():getTrueMultiplier() < LT.SPEEDS[k] then r.back = r.back + 1 speed(k) end -- (the game drops out of fast forward by itself)
            if t - r.t0 < secs * 1000 then return RT.after(0.1, look) end
            local text, frame, spikes, own = RT.stressRead(mark)
            r.frame, r.spikes, r.own, r.secs, r.hours, r.dropped = frame, spikes, own, (t - r.t0) / 1000, (Needs.now() - r.h0) / 60, Sched.dropped - r.drop0
            r.hourMs = r.hours > 0 and r.secs * 1000 / r.hours or 0
            c.reads[#c.reads + 1] = r
            HN.log("LIVING WORLD " .. c.n .. ": " .. what .. ", speed x" .. LT.SPEEDS[k] .. ", " .. HN.round(r.secs) .. " s (" .. HN.round(r.hours * 10) / 10 .. " game hours): " .. text .. "; hourly work waiting: " .. r.most ..
                " at most, " .. HN.round(r.long / 100) / 10 .. " s to get through it (a game hour lasts " .. HN.round(r.hourMs / 100) / 10 .. " s), left out " .. r.dropped .. "; houses being gone through: " .. r.houses .. " at most; put back to x" .. LT.SPEEDS[k] .. " " .. r.back .. " times")
            HN.log("LIVING WORLD " .. c.n .. ": " .. what .. ", speed x" .. LT.SPEEDS[k] .. ", ms a second by job (runs x ms each): " .. jobsSince(jobs0, r.secs))
            fn()
        end
        look()
    end)
end
local function all(c, secs, what, fn, k)
    k = k or 1
    if k > #LT.SPEEDS then speed(1) return fn() end
    measure(c, k, secs[k], what, function() all(c, secs, what, fn, k + 1) end)
end
local function save(c, what, fn)
    speed(1)
    later(c, 2, function()
        local t = real()
        HN.tryOnce("livetest.save", saveGame)
        c[what] = real() - t
        HN.log("LIVING WORLD " .. c.n .. ": a save " .. what .. " took " .. c[what] .. " ms")
        later(c, 3, fn)
    end)
end

---------------------------------------------------------------------------
-- The end
---------------------------------------------------------------------------
local function over(c, text)
    speed(1)
    cap(c, true)
    LT.run, RT.liveRun, RT.inPlay, HN.countHook = nil, nil, nil, nil
    RT.say(c.player, "LIVING WORLD " .. c.n .. " " .. text)
end
local function verdict(c)
    local bad = {}
    local errs = getLuaDebuggerErrorCount() - c.errs
    if errs > 0 then bad[#bad + 1] = errs .. " Lua error(s)" end
    local was, new = {}, {}
    for _, id in ipairs(c.off0) do was[id] = true end
    for _, id in ipairs(off()) do if not was[id] then new[#new + 1] = id end end
    if #new > 0 then bad[#bad + 1] = "switched off: " .. table.concat(new, ", ") end
    for _, r in ipairs(c.reads) do
        if r.what == "with them" then
            if r.dropped > 0 then bad[#bad + 1] = r.dropped .. " pieces of hourly work left out at x" .. LT.SPEEDS[r.k] end
            if r.hours >= 2 and r.long > r.hourMs then bad[#bad + 1] = "never through with the hourly work before the next hour at x" .. LT.SPEEDS[r.k] end
            for name, b in pairs(r.spikes.by) do if name ~= "not ours" and b.most >= LT.FREEZE then bad[#bad + 1] = "a freeze of " .. b.most .. " ms (" .. name .. ") at x" .. LT.SPEEDS[r.k] end end
        end
    end
    -- did they live?
    local a, b, moved, homes = c.p0, people(), 0, 0
    for id, q in pairs(b.at) do
        local p = a.at[id]
        if p ~= nil then
            if HN.dist2(p[1], p[2], q[1], q[2]) > 25 then moved = moved + 1 end
            if p[3] ~= q[3] then homes = homes + 1 end
        end
    end
    local hours = 0
    for _, r in ipairs(c.reads) do if r.what == "with them" then hours = hours + r.hours end end
    local t0, t1, list = c.t0, tally(), {}
    for i = 1, #COUNT do list[i] = COUNT[i][1] .. " " .. c.count[i] end
    local more = {}
    for k, v in pairs(t1) do if v - (t0[k] or 0) ~= 0 then more[#more + 1] = k .. " " .. (v - (t0[k] or 0)) end end
    table.sort(more)
    local lived = "in " .. HN.round(hours) .. " game hours: " .. a.n .. " people, " .. b.n .. " now; " .. table.concat(list, ", ") .. "; " .. moved .. " are somewhere else, " .. homes .. " changed homes; " .. b.home .. " have a home, " .. b.group ..
        " are in a group (" .. a.group .. " before); " .. b.hungry .. " very hungry or worse, " .. b.thirsty .. " very thirsty or worse (" .. a.hungry .. " and " .. a.thirsty .. " before)"
    HN.log("LIVING WORLD " .. c.n .. ": " .. lived)
    HN.log("LIVING WORLD " .. c.n .. ": counted by the parts: " .. table.concat(more, ", "))
    if hours >= 12 and (c.count[1] < a.n * 0.5 or c.count[2] < a.n * 0.5) then bad[#bad + 1] = "they hardly ate or drank" end
    if b.hungry + b.thirsty > b.n * 0.2 then bad[#bad + 1] = (b.hungry + b.thirsty) .. " are very hungry or thirsty" end
    local rows = {}
    for k = 1, #LT.SPEEDS do
        local without, with = nil, nil
        for _, r in ipairs(c.reads) do if r.k == k then if r.what == "with them" then with = r else without = r end end end
        rows[k] = "x" .. LT.SPEEDS[k] .. ": a frame " .. ms2(with.frame) .. " ms (" .. ms2(without.frame) .. " without), ours " .. ms2(with.own.work) .. " (" .. ms2(without.own.work) .. "), frames of 16 ms or more a minute " ..
            HN.round((with.spikes.ours + with.spikes.game) * 60 / with.secs) .. ", " .. HN.round(with.spikes.ours * 60 / with.secs) .. " of them ours (" .. HN.round((without.spikes.ours + without.spikes.game) * 60 / without.secs) .. " without)"
    end
    local detail = table.concat(rows, "; ") .. "; made in " .. HN.round(c.fillS) .. " s (longest frame " .. c.fillMost .. " ms); a save " .. c.with .. " ms (" .. c.without .. " without); " .. lived
    if #bad > 0 then return over(c, "FAIL: " .. table.concat(bad, "; ") .. " | " .. detail) end
    over(c, "PASS: " .. detail)
end

---------------------------------------------------------------------------
-- The filling
---------------------------------------------------------------------------
local function fill(c)
    local t = real()
    speed(2)
    Spawn.fill(c.n)
    RT.stressMark()
    HN.log("LIVING WORLD " .. c.n .. ": filling")
    local function look()
        if LT.run ~= c then return end
        local secs = (real() - t) / 1000
        local s = Spawn.state()
        if s.done and Paper.workN == 0 then
            local p, text = Sched:probeStop()
            c.fillS, c.fillMost = secs, p.most
            HN.log("LIVING WORLD " .. c.n .. ": " .. tostring(s.made) .. " people in " .. tostring(s.houses) .. " households after " .. HN.round(secs) .. " s, " .. tostring(s.near) .. " households in your part of the map; meanwhile " .. text)
            if s.made < c.n * 0.9 then return over(c, "NOT PROVEN: only " .. s.made .. " people found a house") end
            c.p0, c.t0 = people(), tally()
            for i = 1, #COUNT do c.count[i] = 0 end
            return all(c, LT.WITH, "with them", function() save(c, "with", function() verdict(c) end) end)
        end
        if secs > LT.FILL_MOST_S then return over(c, "FAIL: not full after " .. HN.round(secs) .. " s (" .. tostring(s.made) .. " made, " .. Paper.workN .. " houses still to go through)") end
        RT.after(0.5, look)
    end
    look()
end

function LT.go(player, n)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Living world " .. n .. ": a test is already running") end
    local c = { player = player, n = n, reads = {}, count = {}, errs = getLuaDebuggerErrorCount(), off0 = off() }
    LT.run, RT.liveRun, RT.inPlay = c, true, true
    for i = 1, #COUNT do c.count[i] = 0 end
    HN.countHook = function(msg) for i = 1, #COUNT do if string.find(msg, COUNT[i][2], 1, true) ~= nil then c.count[i] = c.count[i] + 1 end end end
    cap(c, false)
    HN.removeAll()
    RT.say(player, "Living world " .. n .. ": stand still, no zooming; the answer comes in about a quarter of an hour")
    later(c, 5, function()
        all(c, LT.WITHOUT, "without them", function() save(c, "without", function() fill(c) end) end)
    end)
end

if Win.ACTIONS.live300 == nil then
    for i = 1, #Win.ROWS do
        if Win.ROWS[i].tab == "World" then
            for k, n in ipairs({ 300, 450, 900, 1500 }) do
                table.insert(Win.ROWS, i + k, { "Living world, " .. n .. " people: the cost, and do they live? (a world you can lose; Invisible on)", "live" .. n, sp = true })
                Win.ACTIONS["live" .. n] = function(_, p) LT.go(p, n) return "Living world " .. n .. ": stand still, no zooming; the answer comes in about a quarter of an hour" end
            end
            break
        end
    end
end

return LT
