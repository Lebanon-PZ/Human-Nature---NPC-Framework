-- Human Nature: the scheduler (v0.1.105). The one owner of all background work.
--
-- What it does:
--  * Jobs take turns under a time budget per frame (budgetMs, 2 ms to start; the
--    test window changes it). Work that does not fit waits for the next frame, and
--    the next frame starts where this one stopped, so nothing is starved. The first
--    job of a frame always runs, so work never stops altogether.
--  * The budget follows the frame rate (v0.3.44, Joe: 244 frames a second, never settling
--    under 220 to 200). budgetMs is the most; what a frame really gets (limitMs) is
--    Class.SHARE of the time the rest of the frame takes: 0.75 ms at 244 frames a second,
--    1.25 at 144, and the full 2 ms from about 90 down. The same work, over more frames. It
--    never falls behind for it: while what is due waits longer than LATE_MS of real time the
--    limit grows, up to budgetMs within GROW_MS, and while everything gets done it goes
--    back slowly (EASE_MS). So it settles where the work just fits.
--    A job that would not fit in what is left (by what it took lately) waits for the next frame.
--  * Every job registers with a name and a call rate: how often (ms), on which clock
--    ("game": the mod's clock HN.now, which stands still in a pause and runs faster
--    on fast-forward; "real": the wall clock), and for whom (once for everyone, or
--    per survivor). A job with no rate is refused with one console line.
--  * Stagger: per-survivor jobs with the same rate form a group. The group visits one
--    survivor at a time, spread evenly over the interval: 40 survivors and a 1 s
--    rate = one survivor every 25 ms, never 40 in one frame. A group's jobs run in
--    the order they were added, for one survivor, before the next survivor.
--    A job may also give a fastest real-time gap (minRealMs): on fast-forward it
--    never runs more often than that, so x40 can't run 40 times the work.
--  * Clock events: the game's hour and day marks (EveryHours, EveryDays) only put
--    their listeners in a queue (per survivor: one entry each). The queue is drained
--    under the same budget, so the hour mark never lands in one frame.
--  * Timing labels: every job call is timed by name (calls, average and worst ms).
--    part() times a piece inside a job (panic, breath) under its own name. The test
--    window's "Show job timings" prints them all.
--  * A job that errors is said once; on its 3rd error it switches itself off for
--    the session with one more line (and is marked in HN.disabled, like tryOnce).
--
-- It is an object (Sched.new), so the self-test can make a private one with a
-- pretend clock. The mod's own is the module itself: HN_Runtime calls Sched:add,
-- Sched:frame and so on.
--
-- Call rate: frame() runs every frame (the one OnTick hook in the mod, in
-- HN_Runtime). With nothing due it costs one real-clock read and one compare per
-- unit (about 20). Due work costs one clock read per job call (that read is also
-- the timing). The game clock (pause, speed) is read 4 times a second at normal
-- speed, up to 10 on fast-forward: the old brain-pass pace.
-- getTimestampMs counts whole ms, and Lua has no finer clock (v0.3.44: every class Lua may use
-- was looked through; GameTime.getServerTime is one on a server, and always 0 in single player).
-- A job of 0.2 ms reads 0 four times out of five and 1 the fifth, so its average is right over many calls.
-- A frame's limit is kept by those averages (job.est), and by the clock where that says more.

local HN = require "HumanNature/HN_Core"

local Class = {}
Class.__index = Class

Class.BUDGETS = { 1, 2, 3, 4, 6, 8 }
Class.SHARE = 0.18          -- of the time the rest of a frame takes: what the mod may add to it
Class.LEAST_MS = 0.4        -- but never less than this (or the budget, if that is less)
Class.LATE_MS = 12          -- ms of real time that what is due may wait before the limit grows
Class.GROW_MS = 150         -- late all this time: from its share to the whole budget
Class.EASE_MS = 3000        -- nothing late all this time: back from the whole budget to its share
Class.QUEUE_LATE = 2000     -- the hour's and day's work may wait this much longer
Class.EST_CALLS = 40        -- a job's average is over about so many calls ...
Class.EST_MOST = 10         -- ... and one call counts for this many ms at most
Class.SPIKES = { 5, 16, 50, 200 } -- ms: whole frames this long are counted while somebody measures (probeStart)
Class.BIG_MS = 16           -- ... and from here on by what was behind them
Class.SLOW_MS = 50          -- a single job that takes this long is named in the console (debug)
Class.MAX_FAILS = 3         -- a job that errors this many times is switched off
Class.SLACK = 8             -- ms early that still counts as due (half a frame at 60 fps)
Class.PACE_MS = 250         -- the game clock is read every this much real time ...
Class.PACE_MIN = 100        -- ... and on fast-forward every PACE_MS / speed, never under this
Class.SKIP = "skip"         -- a per-survivor job returns this: the rest of its group skips this survivor
Class.LAPS_MAX = 3          -- so many hours of one listener may wait; past that a new one is left out, counted and said

local function realNow() return getTimestampMs() end
local function gameNow() return HN.now() end

-- ms with two decimals, without string.format (Kahlua: no %.2f)
local function ms2(v)
    local c = math.floor(v * 100 + 0.5)
    local whole = math.floor(c / 100)
    local rest = c - whole * 100
    if rest < 10 then return whole .. ".0" .. rest end
    return whole .. "." .. rest
end
Class.ms2 = ms2

-- The game clock: pause and speed, 2 game calls. Returns paused, speed.
local function readGameClock(real)
    local paused = isGamePaused() == true
    HN.tick(real, getGameTime():getTrueMultiplier(), paused)
    return paused, HN.speed
end

-- opts (all optional, for the self-test): real, game = clock functions;
-- readClock = function(real) -> paused, speed; log = function(text).
function Class.new(opts)
    opts = opts or {}
    local S = setmetatable({}, Class)
    S.real = opts.real or realNow
    S.game = opts.game or gameNow
    S.readClock = opts.readClock or readGameClock
    S.log = opts.log or HN.log
    S.budgetMs = 2
    S.limitMs, S.frameMs, S.late, S.speed, S.more = 2, 1000 / 60, 0, 1, 0 -- (this frame's limit; a frame without us, evened out; how late work is)
    S.cWork, S.cWorst, S.cOver, S.cLate = 0, 0, 0, 0 -- (v0.2.88) since the session began, never zeroed by the minute line: for the Stress test
    S.jobs = {}             -- name -> job
    S.order = {}            -- jobs (and timed parts) in the order added
    S.units = {}            -- what the frame loop walks: global jobs, per-survivor groups, the queue
    S.listeners = { hour = {}, day = {} }
    -- members: id -> anything, the survivors per-survivor jobs visit (HN_Runtime: the
    -- ones with a body). everyone: id -> record, for per-survivor clock listeners.
    S.members = function() return {} end
    S.everyone = function() return {} end
    S.gap = 1000            -- game ms since a group last visited this survivor (set before its jobs)
    S.paused = false
    S.clockDue = nil        -- real ms of the next game-clock read
    S.frames, S.topMs = 0, 0
    S.startUnit = 1
    S.started = false
    -- (v0.3.44) the clock-event queue: laps, one for each listener: { job, ids, n, i }. All listeners of one hour share
    -- one list of who was there. It was an entry for everybody and every listener, 4000 at most: with ten listeners
    -- and 1500 people most of them were thrown away without a word, and the far-away never ate or slept.
    S.laps, S.lapHead, S.lapTail, S.waiting, S.dropped = {}, 1, 0, 0, 0
    S.parts = {}
    -- frame totals for the debug minute line; lastWork = the last frame's work in ms
    S.fWork, S.fWorst, S.fOver, S.fFrames, S.fSince, S.lastWork = 0, 0, 0, 0, nil, 0
    S:build()
    return S
end

-- The time on a unit's clock.
local function clockOf(u, game, real)
    if u.clock == "real" then return real end
    return game
end

-- "every 1 game s", "every 1/4 game s", "every 10 real s"
local function rateText(job)
    local ms = job.every
    local t
    if ms >= 1000 then
        local s = math.floor(ms / 100 + 0.5) / 10
        if s == math.floor(s) then s = math.floor(s) end
        t = tostring(s)
    else
        local n = math.floor(1000 / ms + 0.5)
        if n * ms == 1000 then t = "1/" .. n else t = tostring(ms / 1000) end
    end
    local text = "every " .. t .. " " .. job.clock .. " s"
    if job.perNpc then text = text .. ", per survivor, staggered" else text = text .. ", once for all" end
    return text
end

function Class:refuse(name, why)
    self.log("scheduler: job '" .. tostring(name) .. "' refused: " .. why)
    return false
end

local function newStats(job)
    job.calls, job.ms, job.worst, job.fails, job.off, job.est = 0, 0, 0, 0, false, nil
end

-- Add (or replace, by name) a job. spec:
--   name      text, unique
--   fn        fn(game) for a job for everyone; fn(id, game) for a per-survivor job
--   every     ms between runs (per survivor: between two visits to the same one)
--   clock     "game" or "real"
--   perNpc    true = per survivor, staggered
--   minRealMs optional: never more often than this in real ms (fast-forward cap)
--   first     optional: ms after the start for the first run (default: one pace)
--   why       optional: one line on what it does
-- Returns true, or false after one console line.
function Class:add(spec)
    if type(spec) ~= "table" then return self:refuse("?", "no description given") end
    local name = spec.name
    if type(name) ~= "string" or name == "" then return self:refuse(name, "no name") end
    if type(spec.fn) ~= "function" then return self:refuse(name, "no function") end
    if type(spec.every) ~= "number" or spec.every <= 0 or (spec.clock ~= "game" and spec.clock ~= "real") then
        return self:refuse(name, "no call rate (needs every = ms, and clock = \"game\" or \"real\"). " ..
            "Every job says how often it runs.")
    end
    local job = self.jobs[name]
    if job == nil then
        job = {}
        self.jobs[name] = job
        self.order[#self.order + 1] = job
    end
    job.name, job.fn, job.every, job.clock = name, spec.fn, spec.every, spec.clock
    job.perNpc = spec.perNpc == true
    job.minRealMs = spec.minRealMs or 0
    job.first = spec.first
    job.why = spec.why
    job.rate = rateText(job)
    newStats(job)
    self:build()
    return true
end

-- A clock-event listener: kind "hour" or "day". perNpc: called once per survivor
-- (everyone, with a body or not) as fn(id, game); else once as fn(game).
function Class:onClock(kind, name, fn, perNpc)
    if self.listeners[kind] == nil then return self:refuse(name, "no clock event called " .. tostring(kind)) end
    if type(name) ~= "string" or type(fn) ~= "function" then return self:refuse(name, "no name or no function") end
    local list = self.listeners[kind]
    local job = nil
    for i = 1, #list do if list[i].name == name then job = list[i] end end
    if job == nil then
        job = {}
        list[#list + 1] = job
        self.jobs[name] = job
        self.order[#self.order + 1] = job
    end
    job.name, job.fn, job.perNpc, job.kind = name, fn, perNpc == true, kind
    job.rate = "each game " .. kind .. ", queued"
    if job.perNpc then job.rate = job.rate .. ", per survivor (everyone)" end
    newStats(job)
    self:build()
    return true
end

-- Units: a global job is its own unit; per-survivor jobs with the same rate share
-- one group unit (same visits, run in the order added); the queue is the last unit.
function Class:build()
    local units, groups = {}, {}
    for i = 1, #self.order do
        local job = self.order[i]
        if job.kind == nil then
            if job.perNpc then
                local key = job.clock .. ":" .. job.every .. ":" .. job.minRealMs
                local g = groups[key]
                if g == nil then
                    g = { group = true, jobs = {}, every = job.every, clock = job.clock, minRealMs = job.minRealMs,
                          first = job.first }
                    groups[key] = g
                    units[#units + 1] = g
                end
                g.jobs[#g.jobs + 1] = job
            else
                units[#units + 1] = { job = job, every = job.every, clock = job.clock, minRealMs = job.minRealMs,
                                      first = job.first }
            end
        end
    end
    units[#units + 1] = { queue = true }
    self.units = units
    self.startUnit = 1
    if self.started then self:initUnits(self.real(), self.game()) end
end

-- Every unit due one pace (or its own "first") from now; groups start a new lap.
function Class:initUnits(real, game)
    for i = 1, #self.units do
        local u = self.units[i]
        local first = u.first or Class.PACE_MS
        u.nextAt, u.nextReal = clockOf(u, game, real) + first, real + first
        if u.group then
            u.roster, u.inRoster, u.pos, u.sub, u.lastVisit = {}, {}, 1, 1, {}
        end
    end
end

-- A new session: every job due one pace after the start (the old first brain pass),
-- stats and switched-off jobs cleared, the queue emptied. Jobs stay registered.
function Class:reset()
    local real = self.real()
    self.paused, self.frames, self.startUnit, self.started = false, 0, 1, true
    self.clockDue = real + Class.PACE_MS - Class.SLACK
    for i = 1, #self.order do newStats(self.order[i]) end
    self:initUnits(real, self.game())
    self.laps, self.lapHead, self.lapTail, self.waiting, self.dropped = {}, 1, 0, 0, 0
    self.fWork, self.fWorst, self.fOver, self.fFrames, self.fSince, self.lastWork = 0, 0, 0, 0, nil, 0
    self.limitMs, self.frameMs, self.late, self.more, self.r0, self.qSince = self.budgetMs, 1000 / 60, 0, 0, nil, nil
end

-- Has something run in this frame, and would this one go over what is left?
function Class:wait(job, t, frameStart)
    return self.ran and job.est ~= nil and t - frameStart + job.est > self.limitMs + 0.001
end

-- Run one job call, timed and guarded. Returns the real time after it and what it
-- returned.
function Class:call(job, t0, a, b)
    local ok, res = pcall(job.fn, a, b)
    local raw = self.real()
    local ms = raw - self.raw -- (whole ms)
    self.raw, self.ran = raw, true
    if ms > self.topMs then self.topMs, self.top = ms, job.name end -- (the longest in this frame)
    -- what it takes as a rule: the average of its first calls, then one that follows slowly
    local one = ms if one > Class.EST_MOST then one = Class.EST_MOST end
    local few = job.calls + 1 if few > Class.EST_CALLS then few = Class.EST_CALLS end
    job.est = (job.est or 0) + (one - (job.est or 0)) / few
    -- the time in this frame: by the averages, or by the clock when that is surely more
    self.spent = self.spent + (ms > job.est + 1 and ms or job.est)
    local t1 = self.r0 + self.spent
    if raw - 1 > t1 then t1 = raw - 1 end
    if ms >= Class.SLOW_MS and HN.debug and self == HN.Sched then self:slow(job, ms, a) end
    job.calls = job.calls + 1
    job.ms = job.ms + ms
    if ms > job.worst then job.worst = ms end
    if not ok then
        job.fails = job.fails + 1
        if job.fails == 1 then
            self.log("scheduler: job " .. job.name .. " error: " .. tostring(res) ..
                " (said once; off after " .. Class.MAX_FAILS .. " errors)")
        end
        if job.fails >= Class.MAX_FAILS then
            job.off = true
            if self == HN.Sched then HN.disabled[job.name] = true end
            self.log("scheduler: job " .. job.name .. " failed " .. job.fails .. " times, off for this session")
        end
        return t1, nil
    end
    return t1, res
end

-- Bring a group's roster up to date at the end of a lap: survivors gone are taken
-- out, new ones added at the end. The order stays the same, so each survivor keeps
-- its slot in the interval. Reuses the group's tables.
function Class:rebuildRoster(g)
    local members = self.members() or {}
    local r, inR = g.roster, g.inRoster
    local n = 0
    for i = 1, #r do
        local id = r[i]
        if members[id] ~= nil then
            n = n + 1
            r[n] = id
        else
            inR[id] = nil
            g.lastVisit[id] = nil
        end
    end
    for i = n + 1, #r do r[i] = nil end
    for id, _ in pairs(members) do
        if not inR[id] then
            n = n + 1
            r[n] = id
            inR[id] = true
        end
    end
    g.pos, g.sub = 1, 1
end

-- One step of a per-survivor group: the jobs for one survivor (from where the last
-- frame stopped). Returns the real time after, and true if the budget ran out.
function Class:groupStep(g, game, real, frameStart)
    if g.pos > #g.roster then
        self:rebuildRoster(g)
        if #g.roster == 0 then
            -- nobody to visit: look again in one interval
            g.nextAt, g.nextReal = clockOf(g, game, real) + g.every, real + g.minRealMs
            return real, false
        end
    end
    local id = g.roster[g.pos]
    local t = real
    if g.sub == 1 and self:wait(g.jobs[1], t, frameStart) then return t, true end
    if g.sub == 1 then
        local last = g.lastVisit[id]
        local c = clockOf(g, game, real)
        if last ~= nil and c > last then g.gap = c - last else g.gap = g.every end
        g.lastVisit[id] = c
    end
    self.gap = g.gap or g.every -- (others may have had a turn since this survivor was begun)
    local jobs = g.jobs
    while g.sub <= #jobs do
        local job = jobs[g.sub]
        g.sub = g.sub + 1
        if not job.off then
            local res
            t, res = self:call(job, t, id, game)
            if res == Class.SKIP then g.sub = #jobs + 1 end
            if g.sub <= #jobs and (t - frameStart >= self.limitMs or self:wait(jobs[g.sub], t, frameStart)) then return t, true end
        end
    end
    -- this survivor done: the next one is one step on
    g.sub = 1
    g.pos = g.pos + 1
    local n = #g.roster
    if n < 1 then n = 1 end
    local c = clockOf(g, game, real)
    g.nextAt = g.nextAt + g.every / n
    if g.nextAt < c - g.every then g.nextAt = c - g.every end -- never more than one lap behind
    if g.minRealMs > 0 then
        g.nextReal = g.nextReal + g.minRealMs / n
        if g.nextReal < real - g.minRealMs then g.nextReal = real - g.minRealMs end
    end
    return t, false
end

function Class:due(u, game, real)
    if u.queue then return self.waiting > 0 end
    if u.job ~= nil and u.job.off then return false end
    if clockOf(u, game, real) < u.nextAt - Class.SLACK then return false end
    return u.minRealMs <= 0 or real >= u.nextReal - Class.SLACK
end

-- One clock-event entry: the next one of the first lap.
function Class:queueStep(game, t)
    local lap = self.laps[self.lapHead]
    local job, id = lap.job, nil
    if lap.ids ~= nil then id = lap.ids[lap.i] end
    lap.i = lap.i + 1
    self.waiting = self.waiting - 1
    if lap.i > lap.n then
        self.laps[self.lapHead] = nil
        self.lapHead = self.lapHead + 1
        if self.lapHead > self.lapTail then self.lapHead, self.lapTail = 1, 0 end
    end
    if job.off then return t end
    if id ~= nil then return (self:call(job, t, id, game)) end
    return (self:call(job, t, game))
end

-- Run one unit while it is due and the budget lasts. Returns the real time after
-- and true if the budget ran out inside it.
function Class:runUnit(u, real, frameStart)
    local t = real
    local game = self.game()
    while self:due(u, game, t) do
        local next = u.job
        if u.queue then next = self.laps[self.lapHead].job end
        if next ~= nil and self:wait(next, t, frameStart) then return t, true end
        if u.queue then
            t = self:queueStep(game, t)
        elseif u.group then
            local out
            t, out = self:groupStep(u, game, t, frameStart)
            if out then return t, true end
        else
            t = self:call(u.job, t, game)
            u.nextAt = clockOf(u, game, t) + u.every
            u.nextReal = t + u.minRealMs
        end
        if t - frameStart >= self.limitMs then return t, true end
        game = self.game()
    end
    return t, false
end

-- How late what is due is, in ms of real time. Only asked when a frame ran out: one look at each unit.
function Class:lateness(real)
    local game, most = self.game(), 0
    for i = 1, #self.units do
        local u = self.units[i]
        local l = 0
        if u.queue then
            if self.waiting > 0 and self.qSince ~= nil then l = real - self.qSince - Class.QUEUE_LATE end
        elseif u.job == nil or not u.job.off then
            l = clockOf(u, game, real) - u.nextAt
            if u.clock ~= "real" then l = l / self.speed end
            if u.minRealMs > 0 and real - u.nextReal < l then l = real - u.nextReal end
        end
        if l > most then most = l end
    end
    return most
end

-- What this frame may take: a share of the rest of the frame, more when work is late.
function Class:limit()
    local most = self.budgetMs
    local ms = self.frameMs * Class.SHARE
    if ms < Class.LEAST_MS then ms = Class.LEAST_MS end
    if self.late > Class.LATE_MS then self.more = self.more + self.frameMs / Class.GROW_MS
    elseif self.late <= 0 then self.more = self.more - self.frameMs / Class.EASE_MS end
    if self.more < 0 then self.more = 0 elseif self.more > 1 then self.more = 1 end
    if ms >= most then return most end
    return ms + (most - ms) * self.more
end

-- Counting spikes (v0.3.44, Joe: "make sure to measure spikes too"): whole frames, ours and the game's, over each size in
-- Class.SPIKES; and for those from BIG_MS on who was behind it: the job that took longest, when our work
-- was half of the frame or more; else "not ours". Only between probeStart and probeStop: otherwise one compare a frame.
function Class:probeStart()
    self.probe = { n = {}, by = {}, frames = 0, most = 0 }
    for i = 1, #Class.SPIKES do self.probe.n[i] = 0 end
    self.probeSkip = true -- (the frame it is started in is not a whole one)
end
function Class:probeFrame(real)
    if self.probeSkip or self.paused then self.probeSkip = false return end
    local p, ms, ours = self.probe, real - self.r0, self.raw - self.r0
    p.frames = p.frames + 1
    if ms > p.most then p.most = ms end
    for i = 1, #Class.SPIKES do if ms >= Class.SPIKES[i] then p.n[i] = p.n[i] + 1 end end
    if ms < Class.BIG_MS then return end
    local who = ours * 2 >= ms and self.top or "not ours"
    local b = p.by[who]
    if b == nil then b = { n = 0, most = 0 } p.by[who] = b end
    b.n = b.n + 1
    if ms > b.most then b.most = ms end
end
-- What was counted, and as text.
function Class:probeStop()
    local p = self.probe
    self.probe = nil
    if p == nil then return nil, "no spikes counted" end
    local sizes, names, by = {}, {}, {}
    for i = 1, #Class.SPIKES do sizes[i] = p.n[i] .. " of " .. Class.SPIKES[i] .. " ms or more" end
    for k in pairs(p.by) do names[#names + 1] = k end
    table.sort(names, function(a, b) if p.by[a].n ~= p.by[b].n then return p.by[a].n > p.by[b].n end return a < b end)
    p.ours, p.game = 0, 0
    for i = 1, #names do
        local b = p.by[names[i]]
        by[i] = names[i] .. " " .. b.n .. " (longest " .. b.most .. " ms)"
        if names[i] == "not ours" then p.game = b.n else p.ours = p.ours + b.n end
    end
    return p, "spikes: " .. table.concat(sizes, ", ") .. " in " .. p.frames .. " frames, longest " .. p.most .. " ms; behind those of " .. Class.BIG_MS .. " ms or more: " ..
        (#by > 0 and table.concat(by, ", ") or "none")
end

-- One line on a job that held a frame up (debug; one a second at most).
function Class:slow(job, ms, who)
    if self.slowAt ~= nil and self.r0 - self.slowAt < 1000 then return end
    self.slowAt = self.r0
    local test = HN.RT ~= nil and type(HN.RT.talkTesting) == "table" and HN.RT.talkTesting or nil
    local text = "slow: " .. job.name .. " took " .. HN.round(ms) .. " ms in one go"
    if job.perNpc then text = text .. ", for " .. tostring(who) end
    if test ~= nil then text = text .. " (a test is running: " .. tostring(test.kind0) .. ")" end
    self.log(text)
end

-- Every frame (HN_Runtime's OnTick).
function Class:frame()
    local real = self.real()
    -- how long a frame takes without us, evened out over about twenty (a hitch or a pause does not count)
    if self.r0 ~= nil then
        local ms = real - self.r0 - self.lastWork
        if ms >= 0 and ms < 100 then self.frameMs = self.frameMs + (ms - self.frameMs) * 0.05 end
    end
    if self.probe ~= nil and self.r0 ~= nil then self:probeFrame(real) end
    self.r0, self.raw, self.spent, self.ran, self.lastWork = real, real, 0, false, 0
    self.topMs, self.top = 0, nil
    if self.clockDue == nil or real >= self.clockDue then
        local speed
        self.paused, speed = self.readClock(real)
        local pace = Class.PACE_MS
        if speed ~= nil and speed > 1 then
            pace = math.floor(Class.PACE_MS / speed)
            if pace < Class.PACE_MIN then pace = Class.PACE_MIN end
        end
        self.clockDue = real + pace - Class.SLACK
        self.speed = speed ~= nil and speed > 1 and speed or 1
    end
    if self.paused then return end
    if self.waiting <= 0 then self.qSince = nil elseif self.qSince == nil then self.qSince = real end
    self.limitMs = self:limit()
    self.frames = self.frames + 1
    local t = real
    local units = self.units
    local n = #units
    local stopped = nil
    for k = 0, n - 1 do
        local i = self.startUnit + k
        if i > n then i = i - n end
        local out
        t, out = self:runUnit(units[i], t, real)
        if out then
            stopped = i
            break
        end
    end
    if stopped ~= nil then
        -- (v0.3.44: one that had this frame to itself lets the others go first in the next; with more people
        -- than there is time for, the jobs for each of them took every frame, and the rest never ran)
        if stopped == self.startUnit then stopped = stopped + 1 if stopped > n then stopped = 1 end end
        self.startUnit = stopped
        self.late = self:lateness(t)
        if self.late > self.cLate then self.cLate = self.late end
        self.fOver = self.fOver + 1
        self.cOver = self.cOver + 1
    else
        self.startUnit, self.late = 1, 0
    end
    self.lastWork = t - real
    local work = self.raw - real -- (what is reported: the clock's own, right over many frames)
    if work > 0 then
        self.fWork = self.fWork + work
        if work > self.fWorst then self.fWorst = work end
        self.cWork = self.cWork + work
        if work > self.cWorst then self.cWorst = work end
    end
    if HN.debug and self == HN.Sched then self:minuteLine(t) end
end

function Class:frameNo() return self.frames end

-- Debug: one line a real minute, how much background work there was.
function Class:minuteLine(t)
    self.fFrames = self.fFrames + 1
    if self.fSince == nil then self.fSince = t end
    if t - self.fSince < 60000 then return end
    local secs = (t - self.fSince) / 1000
    self.log("background work in the last minute: " .. HN.round(self.fWork / secs * 10) / 10 .. " ms a second, worst frame " ..
        HN.round(self.fWorst * 10) / 10 .. " ms, " .. self.fOver .. " of " .. self.fFrames .. " frames used the whole budget (" ..
        ms2(self.limitMs) .. " ms now, " .. self.budgetMs .. " at most), " .. self:queued() .. " clock events waiting")
    self.fWork, self.fWorst, self.fOver, self.fFrames, self.fSince = 0, 0, 0, 0, t
end

-- A game hour or day: queue its listeners. One look over everybody, whatever the number of listeners.
function Class:clockEvent(kind)
    local list = self.listeners[kind]
    if list == nil then return end
    local ids, n = nil, 0
    for i = 1, #list do
        local job = list[i]
        if not job.off then
            if job.perNpc and ids == nil then
                ids = {}
                for id, _ in pairs(self.everyone() or {}) do n = n + 1 ids[n] = id end
            end
            local before = 0
            for k = self.lapHead, self.lapTail do if self.laps[k].job == job then before = before + 1 end end
            if before >= Class.LAPS_MAX then
                self.dropped = self.dropped + (job.perNpc and n or 1)
                if self.saidDrop == nil or self.real() - self.saidDrop > 60000 then
                    self.saidDrop = self.real()
                    self.log("scheduler: falling behind: " .. before .. " hours of " .. job.name .. " still wait, this one is left out (" .. self.dropped .. " so far)")
                end
            elseif not job.perNpc or n > 0 then
                self.lapTail = self.lapTail + 1
                self.laps[self.lapTail] = { job = job, ids = job.perNpc and ids or nil, n = job.perNpc and n or 1, i = 1 }
                self.waiting = self.waiting + (job.perNpc and n or 1)
            end
        end
    end
end

function Class:queued() return self.waiting end

-- Time a piece inside a job under its own name (panic inside fleeing, breath inside
-- footsteps). No guard of its own: the caller keeps its own. Passes results through.
local function partDone(S, p, t0, ...)
    local ms = S.real() - t0
    p.calls = p.calls + 1
    p.ms = p.ms + ms
    if ms > p.worst then p.worst = ms end
    return ...
end
function Class:part(name, parent, fn, ...)
    local p = self.parts[name]
    if p == nil then
        p = { name = name, rate = "inside " .. parent, kind = "part" }
        newStats(p)
        self.parts[name] = p
        self.order[#self.order + 1] = p
    end
    return partDone(self, p, self.real(), fn(...))
end

-- Errors so far for a job (0 if none or unknown). For tests and checks.
function Class:failCount(name)
    local job = self.jobs[name]
    if job == nil then return 0 end
    return job.fails or 0
end


-- The timings: one line per job, slowest average first.
function Class:report()
    local rows = {}
    for i = 1, #self.order do rows[#rows + 1] = self.order[i] end
    local function avg(j) if j.calls > 0 then return j.ms / j.calls end return 0 end
    table.sort(rows, function(a, b)
        local x, y = avg(a), avg(b)
        if x ~= y then return x > y end
        return a.name < b.name
    end)
    local lines = { "Background jobs (budget " .. self.budgetMs .. " ms a frame, " .. self:queued() ..
        " clock events waiting). name: rate | runs | average ms | worst ms" }
    for i = 1, #rows do
        local j = rows[i]
        local state = ""
        if j.off then state = " | OFF after " .. j.fails .. " errors"
        elseif (j.fails or 0) > 0 then state = " | " .. j.fails .. " errors" end
        lines[#lines + 1] = j.name .. ": " .. j.rate .. " | " .. j.calls .. " | " .. ms2(avg(j)) .. " | " .. HN.round(j.worst * 10) / 10 .. state
    end
    return lines
end

-- The budget button: the next value in BUDGETS.
function Class:nextBudget()
    local b = Class.BUDGETS
    local pick = b[1]
    for i = 1, #b do
        if b[i] == self.budgetMs then pick = b[i + 1] or b[1] end
    end
    self.budgetMs = pick
    self.log("background work budget: " .. pick .. " ms a frame")
    return pick
end

---------------------------------------------------------------------------
-- Self-test (test window "Scheduler self-test", and "Run all checks"). Runs a
-- private scheduler on a pretend clock (60 frames a second), so it proves the
-- real code's rules in a few milliseconds without touching the mod's own jobs.
-- Returns lines; the last is "SCHEDULER TEST: n of m OK".
---------------------------------------------------------------------------
function Class.selfTest(Dice)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "scheduler test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "scheduler test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "scheduler test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    -- a private scheduler on a pretend clock: t is real ms, g game ms
    local function make()
        local c = { t = 100000, g = 500000, said = {} }
        c.S = Class.new({
            real = function() return math.floor(c.t) end,
            game = function() return c.g end,
            readClock = function() return false, 1 end,
            log = function(text) c.said[#c.said + 1] = text end,
        })
        -- frames: the pretend clock moves 1000/60 ms each, both clocks alike
        c.run = function(frames, each)
            for _ = 1, frames do
                c.t, c.g = c.t + 1000 / 60, c.g + 1000 / 60
                c.S:frame()
                if each ~= nil then each() end
            end
        end
        return c
    end
    local function members(count)
        local m = {}
        for i = 1, count do m["p" .. i] = true end
        return function() return m end
    end

    step("a job with no call rate is refused, with one line saying why", function()
        local c = make()
        local a = c.S:add({ name = "noRate", fn = function() end })
        local b = c.S:add({ name = "badClock", fn = function() end, every = 1000, clock = "sometimes" })
        if a ~= false or b ~= false then return "taken" end
        if c.S.jobs.noRate ~= nil or c.S.jobs.badClock ~= nil then return "listed" end
        if #c.said ~= 2 or string.find(c.said[1], "no call rate", 1, true) == nil then return tostring(c.said[1]) end
        return true
    end)

    step("the budget: 2 ms a frame; work that doesn't fit waits for the next frame", function()
        local c = make()
        local done = 0
        -- 10 jobs due at once, each takes 1 pretend ms
        for i = 1, 10 do
            c.S:add({ name = "slow" .. i, every = 1000, clock = "game",
                      fn = function() c.t = c.t + 1; done = done + 1 end })
        end
        c.S:reset()
        local worst, frames = 0, 0
        c.run(15) -- first due one pace after the start
        local before = done
        while done < 10 and frames < 20 do
            local d0 = done
            c.run(1)
            frames = frames + 1
            if done - d0 > worst then worst = done - d0 end
            if c.S.lastWork > c.S.budgetMs then return "a frame did " .. c.S.lastWork .. " ms" end
        end
        if done ~= 10 then return "only " .. done .. " of 10 ran" end
        if worst > 2 then return worst .. " jobs in one frame" end
        if frames + (before > 0 and 1 or 0) < 5 then return "all done in " .. frames .. " frames" end
        return true, "10 one-ms jobs over " .. (frames + 1) .. " frames, at most " .. worst .. " a frame"
    end)

    step("one job longer than the budget still runs (the first job of a frame always does)", function()
        local c = make()
        local runs = 0
        c.S:add({ name = "huge", every = 1000, clock = "game", fn = function() c.t = c.t + 5; runs = runs + 1 end })
        c.S:reset()
        c.run(60 * 3)
        if runs < 2 then return runs .. " runs in 3 s" end
        return true
    end)

    step("stagger: 40 survivors, every second, never all in one frame", function()
        local c = make()
        local perFrame, seen, visits = 0, {}, 0
        c.S.members = members(40)
        c.S:add({ name = "think", every = 1000, clock = "game", perNpc = true,
                  fn = function(id) perFrame = perFrame + 1; seen[id] = (seen[id] or 0) + 1; visits = visits + 1 end })
        c.S:reset()
        c.run(60 * 2) -- the first lap
        seen, visits, perFrame = {}, 0, 0
        local most, busy = 0, 0
        c.run(60 * 3, function()
            if perFrame > most then most = perFrame end
            if perFrame > 0 then busy = busy + 1 end
            perFrame = 0
        end)
        local least, top = 99, 0
        for i = 1, 40 do
            local v = seen["p" .. i] or 0
            if v < least then least = v end
            if v > top then top = v end
        end
        if least < 2 or top > 4 then return "visits per survivor in 3 s: " .. least .. " to " .. top end
        if most > 2 then return most .. " survivors in one frame" end
        if busy < 60 then return "only " .. busy .. " frames used" end
        return true, "at most " .. most .. " a frame, " .. busy .. " of 180 frames used, each survivor " .. least .. "-" .. top .. " times in 3 s"
    end)

    step("a group's jobs run in order for one survivor; a SKIP stops the rest for them", function()
        local c = make()
        local log = {}
        c.S.members = members(2)
        c.S:add({ name = "first", every = 1000, clock = "game", perNpc = true,
                  fn = function(id) log[#log + 1] = "a" .. id; if id == "p2" then return Class.SKIP end end })
        c.S:add({ name = "second", every = 1000, clock = "game", perNpc = true,
                  fn = function(id) log[#log + 1] = "b" .. id end })
        c.S:reset()
        c.run(60 * 2)
        local text = table.concat(log, " ")
        if string.find(text, "bp2", 1, true) ~= nil then return "the skipped survivor went on: " .. text end
        if string.find(text, "ap1 bp1", 1, true) == nil then return text end
        return true
    end)

    step("clock events go in a queue: 40 survivors' hour work spread over frames", function()
        local c = make()
        c.S.everyone = members(40)
        local done, most, thisFrame = 0, 0, 0
        c.S:onClock("hour", "hourly", function() c.t = c.t + 1; done = done + 1; thisFrame = thisFrame + 1 end, true)
        c.S:reset()
        c.run(20)
        c.S:clockEvent("hour")
        if c.S:queued() ~= 40 then return c.S:queued() .. " queued" end
        if done ~= 0 then return "ran at once" end
        local frames = 0
        while done < 40 and frames < 100 do
            thisFrame = 0
            c.run(1)
            frames = frames + 1
            if thisFrame > most then most = thisFrame end
        end
        if done ~= 40 then return done .. " of 40 ran" end
        if most > 2 then return most .. " in one frame" end
        return true, "40 over " .. frames .. " frames, at most " .. most .. " a frame"
    end)

    step("1500 people and ten things to do each hour: every one of them gets done, for everybody", function()
        local c = make()
        c.S.everyone = members(1500)
        local did = {}
        for k = 1, 10 do c.S:onClock("hour", "hourly" .. k, function(id) did[k] = (did[k] or 0) + 1 end, true) end
        c.S:reset()
        c.run(20)
        c.S:clockEvent("hour")
        if c.S:queued() ~= 15000 then return c.S:queued() .. " of 15000 queued" end
        c.run(5)
        for k = 1, 10 do if did[k] ~= 1500 then return "number " .. k .. " was done for " .. tostring(did[k]) .. " of 1500" end end
        -- far too much: hours are left out in the end, and it is counted, never silent
        c.S:onClock("hour", "heavy", function() c.t = c.t + 1 end, true)
        for _ = 1, 6 do c.S:clockEvent("hour") c.run(10) end
        if c.S.dropped == 0 then return "nothing was left out" end
        if string.find(c.said[#c.said] or "", "falling behind", 1, true) == nil then return "and nothing was said" end
        return true
    end)

    step("a broken job: said once, off after its 3rd error, then never run again", function()
        local c = make()
        local tries = 0
        c.S:add({ name = "broken", every = 1000, clock = "game", fn = function() tries = tries + 1; error("boom") end })
        c.S:reset()
        c.run(60 * 10)
        if tries ~= 3 then return tries .. " tries" end
        if not c.S.jobs.broken.off then return "still on" end
        if #c.said ~= 2 then return #c.said .. " console lines" end
        if string.find(c.said[2], "off for this session", 1, true) == nil then return c.said[2] end
        return true
    end)

    step("a game-time job waits in a pause; a real-time one is timed by name", function()
        local c = make()
        local g, r = 0, 0
        c.S:add({ name = "gameJob", every = 1000, clock = "game", fn = function() g = g + 1 end })
        c.S:add({ name = "realJob", every = 500, clock = "real", fn = function() r = r + 1 end })
        c.S:reset()
        c.run(60 * 2)
        local g0 = g
        for _ = 1, 60 * 3 do c.t = c.t + 1000 / 60; c.S:frame() end -- real time runs, game time stands
        if g ~= g0 then return "game job ran " .. (g - g0) .. " times while game time stood still" end
        if r < 8 then return "real job ran " .. r .. " times" end
        local rep = c.S:report()
        local found = false
        for i = 1, #rep do if string.find(rep[i], "realJob: every 1/2 real s", 1, true) == 1 then found = true end end
        if not found then return "no timing line for realJob" end
        return true
    end)

    step("a high frame rate: a small share of each frame, the same work, and none of it late", function()
        local out = {}
        for _, fps in ipairs({ 244, 60 }) do
            local c = make()
            local runs, most = 0, 0
            -- 30 jobs a quarter second apart, 0.3 ms each: 36 ms of work a second
            for i = 1, 30 do
                c.S:add({ name = "job" .. i, every = 250, clock = "game", fn = function() c.t = c.t + 0.3 runs = runs + 1 end })
            end
            c.S:reset()
            c.S.frameMs = 1000 / fps
            for i = 1, fps * 4 do
                c.t, c.g = c.t + 1000 / fps, c.g + 1000 / fps
                local t0 = c.t
                c.S:frame()
                c.g = c.g + c.t - t0
                if i > fps * 2 and c.t - t0 > most then most = c.t - t0 end -- (what it really took)
            end
            out[fps] = most
            if runs < 390 then return "at " .. fps .. " frames a second only " .. runs .. " of about 440 runs" end
        end
        if out[244] > 1 then return "a frame of 4 ms was given " .. ms2(out[244]) .. " ms" end
        if out[60] < 1.5 then return "at 60 frames a second a frame got only " .. ms2(out[60]) .. " ms" end
        return true, "at most " .. ms2(out[244]) .. " ms a frame at 244 frames a second, " .. ms2(out[60]) .. " at 60"
    end)

    step("a high frame rate and more work than its share: the limit grows, nothing piles up", function()
        local c = make()
        local runs = 0
        for i = 1, 200 do -- 200 jobs, four times a second, 0.3 ms each: 240 ms of work a second
            c.S:add({ name = "job" .. i, every = 250, clock = "game", fn = function() c.t = c.t + 0.3 runs = runs + 1 end })
        end
        c.S:reset()
        c.S.frameMs = 1000 / 244
        local late = 0
        local from = c.t
        while c.t - from < 10000 do
            local t0 = c.t
            c.t = c.t + 1000 / 244
            c.S:frame()
            c.g = c.g + c.t - t0
            if c.t - from > 2000 and c.S.late > late then late = c.S.late end
        end
        if runs < 7400 then return "only " .. runs .. " of about 7900 runs in 10 s" end
        if late > 100 then return "work waited " .. HN.round(late) .. " ms" end
        return true, runs .. " runs in 10 s, at most " .. HN.round(late) .. " ms late"
    end)

    step("far too much to do: everything still gets its turn", function()
        local c = make()
        c.S.members = members(400)
        local ran = {}
        c.S:add({ name = "first", every = 1000, clock = "game", fn = function() ran[1] = (ran[1] or 0) + 1 end })
        c.S:add({ name = "crowd", every = 250, clock = "game", perNpc = true, fn = function() c.t = c.t + 0.5 end })
        for i = 2, 6 do c.S:add({ name = "after" .. i, every = 1000, clock = "game", fn = function() ran[i] = (ran[i] or 0) + 1 end }) end
        c.S:reset()
        c.run(60 * 10)
        for i = 1, 6 do if (ran[i] or 0) < 8 then return "job " .. i .. " ran " .. (ran[i] or 0) .. " times in 10 s" end end
        return true
    end)

    step("spikes: counted by size, with who was behind them", function()
        local c = make()
        local at = 0
        c.S:add({ name = "sometimes", every = 1000, clock = "game", fn = function() at = at + 1 if at == 3 then c.t = c.t + 60 end end })
        c.S:reset()
        c.S:probeStart()
        for i = 1, 60 * 5 do
            c.t, c.g = c.t + 4, c.g + 1000 / 60
            if i == 100 then c.t = c.t + 30 end -- (the game itself)
            c.S:frame()
        end
        local p, text = c.S:probeStop()
        if p.n[1] ~= 2 or p.n[2] ~= 2 or p.n[3] ~= 1 or p.n[4] ~= 0 then return text end
        if p.ours ~= 1 or p.game ~= 1 or p.by.sometimes == nil or p.by["not ours"] == nil then return text end
        if c.S.probe ~= nil then return "it goes on counting" end
        return true, text
    end)

    step("dice: the same survivor rolls the same way after a reload", function()
        if Dice == nil then return "no dice" end
        local a = { id = "dice-a" }
        local r1, r2, r3 = Dice.next01(a, "test"), Dice.next01(a, "test"), Dice.next01(a, "test")
        local saved = { id = "dice-a", dice = { test = 0 } } -- a reloaded record, its row rewound
        if Dice.next01(saved, "test") ~= r1 or Dice.next01(saved, "test") ~= r2 or Dice.next01(saved, "test") ~= r3 then
            return "a different row after reload"
        end
        if Dice.for01(a, "test", 1) ~= r1 then return "for01 and next01 disagree" end
        if Dice.for01({ id = "dice-b" }, "test", 1) == r1 then return "two survivors rolled the same" end
        if r1 == r2 or r2 == r3 then return "a row repeats" end
        local hits = 0
        for day = 1, 1000 do if Dice.chance(0.1, Dice.for01(a, "day", day)) then hits = hits + 1 end end
        if hits < 60 or hits > 140 then return "a 10% roll hit " .. hits .. " of 1000" end
        return true, "a 10% roll hit " .. hits .. " of 1000"
    end)

    lines[#lines + 1] = "SCHEDULER TEST: " .. ok .. " of " .. n .. " OK"
    return lines
end

---------------------------------------------------------------------------
-- The mod's own scheduler: this module.
---------------------------------------------------------------------------
local Sched = Class.new()
Sched.new = Class.new
Sched.Class = Class
HN.Sched = Sched
function Sched.selfTest() return Class.selfTest(require "HumanNature/HN_Dice") end

-- Game clock events. EveryHours / EveryDays fire once per game hour / day; all they
-- do is put entries in the queue.
local function onHour() Sched:clockEvent("hour") end
local function onDay() Sched:clockEvent("day") end
if Events ~= nil then
    if Events.EveryHours ~= nil then Events.EveryHours.Add(onHour) end
    if Events.EveryDays ~= nil then Events.EveryDays.Add(onDay) end
end

return Sched
