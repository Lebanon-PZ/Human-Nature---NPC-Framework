local HN = require "HumanNature/HN_Core"

local Class = {}
Class.__index = Class

Class.BUDGETS = { 1, 2, 3, 4, 6, 8 }
Class.SHARE = 0.18
Class.LEAST_MS = 0.4
Class.LATE_MS = 12
Class.GROW_MS = 150
Class.EASE_MS = 3000
Class.QUEUE_LATE = 2000
Class.EST_CALLS = 40
Class.EST_MOST = 10
Class.SPIKES = { 5, 16, 50, 200 }
Class.BIG_MS = 16
Class.SLOW_MS = 50
Class.MAX_FAILS = 3
Class.FORGIVE_MS = 300000
Class.SLACK = 8
Class.PACE_MS = 250
Class.PACE_MIN = 100
Class.SKIP = "skip"
Class.FAST = 20
Class.CATCH = 2
Class.LAPS_MAX = 3

local function realNow() return getTimestampMs() end
local function gameNow() return HN.now() end

local function ms2(v)
    local c = math.floor(v * 100 + 0.5)
    local whole = math.floor(c / 100)
    local rest = c - whole * 100
    if rest < 10 then return whole .. ".0" .. rest end
    return whole .. "." .. rest
end
Class.ms2 = ms2

local function readGameClock(real)
    local paused = isGamePaused() == true
    HN.tick(real, getGameTime():getTrueMultiplier(), paused)
    return paused, HN.speed
end

function Class.new(opts)
    opts = opts or {}
    local S = setmetatable({}, Class)
    S.real = opts.real or realNow
    S.game = opts.game or gameNow
    S.readClock = opts.readClock or readGameClock
    S.log = opts.log or HN.log
    S.say = opts.log or HN.say
    S.budgetMs = 2
    S.limitMs, S.frameMs, S.late, S.speed, S.more = 2, 1000 / 60, 0, 1, 0
    S.cWork, S.cWorst, S.cOver, S.cLate = 0, 0, 0, 0
    S.jobs = {}
    S.order = {}
    S.units = {}
    S.listeners = { hour = {}, day = {} }
    S.members = function() return {} end
    S.everyone = function() return {} end
    S.gap = 1000
    S.paused = false
    S.clockDue = nil
    S.frames, S.topMs = 0, 0
    S.startUnit = 1
    S.started = false
    S.laps, S.lapHead, S.lapTail, S.waiting, S.dropped = {}, 1, 0, 0, 0
    S.parts = {}
    S.fWork, S.fWorst, S.fOver, S.fFrames, S.fSince, S.lastWork = 0, 0, 0, 0, nil, 0
    S:build()
    return S
end

local function clockOf(u, game, real)
    if u.clock == "real" then return real end
    return game
end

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
    self.say("scheduler: job '" .. tostring(name) .. "' refused: " .. why)
    return false
end

local function newStats(job)
    job.calls, job.ms, job.worst, job.fails, job.off, job.est = 0, 0, 0, 0, false, nil
    job.failAt, job.cool, job.told = nil, nil, nil
end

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

function Class:reset()
    local real = self.real()
    self.paused, self.frames, self.startUnit, self.started = false, 0, 1, true
    self.clockDue = real + Class.PACE_MS - Class.SLACK
    for i = 1, #self.order do newStats(self.order[i]) end
    self:initUnits(real, self.game())
    self.laps, self.lapHead, self.lapTail, self.waiting, self.dropped = {}, 1, 0, 0, 0
    self.fWork, self.fWorst, self.fOver, self.fFrames, self.fSince, self.lastWork = 0, 0, 0, 0, nil, 0
    self.limitMs, self.frameMs, self.late, self.more, self.r0, self.qSince, self.behind = self.budgetMs, 1000 / 60, 0, 0, nil, nil, nil
end

function Class:wait(job, t, frameStart)
    return self.ran and job.est ~= nil and t - frameStart + job.est > self.limitMs + 0.001
end

function Class:call(job, t0, a, b)
    local ok, res = pcall(job.fn, a, b)
    local raw = self.real()
    local ms = raw - self.raw
    self.raw, self.ran = raw, true
    if ms > self.topMs then self.topMs, self.top = ms, job.name end
    local one = ms if one > Class.EST_MOST then one = Class.EST_MOST end
    local few = job.calls + 1 if few > Class.EST_CALLS then few = Class.EST_CALLS end
    job.est = (job.est or 0) + (one - (job.est or 0)) / few
    self.spent = self.spent + (ms > job.est + 1 and ms or job.est)
    local t1 = self.r0 + self.spent
    if raw - 1 > t1 then t1 = raw - 1 end
    if ms >= Class.SLOW_MS and HN.debug and self == HN.Sched then self:slow(job, ms, a) end
    job.calls = job.calls + 1
    job.ms = job.ms + ms
    if ms > job.worst then job.worst = ms end
    if not ok then
        if job.failAt ~= nil and raw - job.failAt > Class.FORGIVE_MS and (job.cool == nil or raw - job.cool.at > HN.WELL_MS) then job.fails = 0 end
        job.fails, job.failAt = job.fails + 1, raw
        if not job.told then
            job.told = true
            self.say("scheduler: job " .. job.name .. " error: " .. tostring(res) ..
                " (said once; off after " .. Class.MAX_FAILS .. " errors)")
        end
        if job.fails >= Class.MAX_FAILS then
            local words
            job.off = true
            job.cool, words = HN.cool(job.cool, raw)
            if self == HN.Sched then
                HN.disabled[job.name] = true
                if job.cool.till == nil then HN.goodbye(job.name) end
            end
            self.say("scheduler: job " .. job.name .. " failed " .. job.fails .. " times, off " .. words)
        end
        return t1, nil
    end
    return t1, res
end

function Class:isOff(job, real)
    if job.cool == nil or job.cool.till == nil or real < job.cool.till then return true end
    job.off = false
    if self == HN.Sched then HN.disabled[job.name] = nil end
    return false
end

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

function Class:groupStep(g, game, real, frameStart)
    if g.pos > #g.roster then
        self:rebuildRoster(g)
        if #g.roster == 0 then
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
    self.gap = g.gap or g.every
    local jobs = g.jobs
    while g.sub <= #jobs do
        local job = jobs[g.sub]
        g.sub = g.sub + 1
        if not job.off or not self:isOff(job, t) then
            local res
            t, res = self:call(job, t, id, game)
            if res == Class.SKIP then g.sub = #jobs + 1 end
            if g.sub <= #jobs and (t - frameStart >= self.limitMs or self:wait(jobs[g.sub], t, frameStart)) then return t, true end
        end
    end
    g.sub = 1
    g.pos = g.pos + 1
    local n = #g.roster
    if n < 1 then n = 1 end
    local c = clockOf(g, game, real)
    g.nextAt = g.nextAt + g.every / n
    if g.nextAt < c - g.every then g.nextAt = c - g.every end
    if g.minRealMs > 0 then
        g.nextReal = g.nextReal + g.minRealMs / n
        if g.nextReal < real - g.minRealMs then g.nextReal = real - g.minRealMs end
    end
    return t, false
end

function Class:due(u, game, real)
    if u.queue then return self.waiting > 0 end
    if u.job ~= nil and u.job.off and self:isOff(u.job, real) then return false end
    if clockOf(u, game, real) < u.nextAt - Class.SLACK then return false end
    return u.minRealMs <= 0 or real >= u.nextReal - Class.SLACK
end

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
    if job.off and self:isOff(job, t) then return t end
    if id ~= nil then return (self:call(job, t, id, game)) end
    return (self:call(job, t, game))
end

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

function Class:limit()
    if self.behind and (self.waiting <= 0 or self.speed < Class.FAST) then self.behind = nil end
    local most = self.budgetMs * (self.behind and Class.CATCH or 1)
    local ms = self.frameMs * Class.SHARE
    if ms < Class.LEAST_MS then ms = Class.LEAST_MS end
    if self.late > Class.LATE_MS then self.more = self.more + self.frameMs / Class.GROW_MS
    elseif self.late <= 0 then self.more = self.more - self.frameMs / Class.EASE_MS end
    if self.more < 0 then self.more = 0 elseif self.more > 1 then self.more = 1 end
    if ms >= most then return most end
    return ms + (most - ms) * self.more
end

function Class:probeStart()
    self.probe = { n = {}, by = {}, frames = 0, most = 0 }
    for i = 1, #Class.SPIKES do self.probe.n[i] = 0 end
    self.probeSkip = true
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

function Class:slow(job, ms, who)
    if self.slowAt ~= nil and self.r0 - self.slowAt < 1000 then return end
    self.slowAt = self.r0
    local test = HN.RT ~= nil and type(HN.RT.talkTesting) == "table" and HN.RT.talkTesting or nil
    local text = "slow: " .. job.name .. " took " .. HN.round(ms) .. " ms in one go, at " .. HN.round(getTimestampMs() / 1000)
    if job.perNpc then text = text .. ", for " .. tostring(who) end
    if test ~= nil then text = text .. " (a test is running: " .. tostring(test.kind0) .. ")" end
    self.log(text)
end

function Class:frame()
    local real = self.real()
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
    local work = self.raw - real
    if work > 0 then
        self.fWork = self.fWork + work
        if work > self.fWorst then self.fWorst = work end
        self.cWork = self.cWork + work
        if work > self.cWorst then self.cWorst = work end
    end
    if HN.debug and self == HN.Sched then self:minuteLine(t) end
end

function Class:frameNo() return self.frames end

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

function Class:clockEvent(kind)
    local list = self.listeners[kind]
    if list == nil then return end
    local ids, n = nil, 0
    for i = 1, #list do
        local job = list[i]
        if not job.off or not self:isOff(job, self.real()) then
            if job.perNpc and ids == nil then
                ids = {}
                for id, _ in pairs(self.everyone() or {}) do n = n + 1 ids[n] = id end
            end
            local before = 0
            for k = self.lapHead, self.lapTail do if self.laps[k].job == job then before = before + 1 end end
            if before >= 1 and self.speed >= Class.FAST then self.behind = true end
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

function Class:failCount(name)
    local job = self.jobs[name]
    if job == nil then return 0 end
    return job.fails or 0
end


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
    local function make()
        local c = { t = 100000, g = 500000, said = {} }
        c.S = Class.new({
            real = function() return math.floor(c.t) end,
            game = function() return c.g end,
            readClock = function() return false, 1 end,
            log = function(text) c.said[#c.said + 1] = text end,
        })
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
        for i = 1, 10 do
            c.S:add({ name = "slow" .. i, every = 1000, clock = "game",
                      fn = function() c.t = c.t + 1; done = done + 1 end })
        end
        c.S:reset()
        local worst, frames = 0, 0
        c.run(15)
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
        c.run(60 * 2)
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
        c.S:onClock("hour", "heavy", function() c.t = c.t + 1 end, true)
        for _ = 1, 6 do c.S:clockEvent("hour") c.run(10) end
        if c.S.dropped == 0 then return "nothing was left out" end
        if string.find(c.said[#c.said] or "", "falling behind", 1, true) == nil then return "and nothing was said" end
        return true
    end)

    step("a broken job: said once, off after its 3rd error, and left alone for a while", function()
        local c = make()
        local tries = 0
        c.S:add({ name = "broken", every = 1000, clock = "game", fn = function() tries = tries + 1; error("boom") end })
        c.S:reset()
        c.run(60 * 10)
        if tries ~= 3 then return tries .. " tries" end
        if not c.S.jobs.broken.off then return "still on" end
        if #c.said ~= 2 then return #c.said .. " console lines" end
        if string.find(c.said[2], "times, off for 30 s", 1, true) == nil then return c.said[2] end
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
        for _ = 1, 60 * 3 do c.t = c.t + 1000 / 60; c.S:frame() end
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
                if i > fps * 2 and c.t - t0 > most then most = c.t - t0 end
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
        for i = 1, 200 do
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

    step("fast-forward on a slow PC, more to do each hour than the budget allows: it catches up, no hour is left out", function()
        local most = {}
        for _, speed in ipairs({ 40, 1 }) do
            local c = make()
            c.S.everyone = members(1000)
            c.S.readClock = function() return false, speed end
            local done = 0
            c.S:onClock("hour", "hourly", function() c.t = c.t + 1 done = done + 1 end, true)
            c.S:reset()
            c.run(20)
            most[speed] = 0
            for _ = 1, 8 do
                c.S:clockEvent("hour")
                local from = c.t
                while c.t - from < 5600 do c.run(1) if c.S.limitMs > most[speed] then most[speed] = c.S.limitMs end end
            end
            if speed == 40 and c.S.dropped > 0 then return c.S.dropped .. " left out" end
            if speed == 40 then
                c.run(60 * 6)
                if done ~= 8000 or c.S.behind then return done .. " of 8000 done, " .. (c.S.behind and "still" or "not") .. " behind" end
                c.run(2)
                if c.S.limitMs > c.S.budgetMs then return "caught up, and still " .. ms2(c.S.limitMs) .. " ms" end
            end
        end
        if most[40] <= 2 or most[40] > 4 then return "at most " .. ms2(most[40]) .. " ms a frame" end
        if most[1] > 2 then return "at normal speed " .. ms2(most[1]) .. " ms a frame" end
        return true, "at most " .. ms2(most[40]) .. " ms a frame till it had caught up, never over 2 at normal speed"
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
            if i == 100 then c.t = c.t + 30 end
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
        local saved = { id = "dice-a", dice = { test = 0 } }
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

local Sched = Class.new()
Sched.new = Class.new
Sched.Class = Class
HN.Sched = Sched
function Sched.selfTest() return Class.selfTest(require "HumanNature/HN_Dice") end

local function onHour() Sched:clockEvent("hour") end
local function onDay() Sched:clockEvent("day") end
if Events ~= nil then
    if Events.EveryHours ~= nil then Events.EveryHours.Add(onHour) end
    if Events.EveryDays ~= nil then Events.EveryDays.Add(onDay) end
end

return Sched
