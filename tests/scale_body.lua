-- The body of tests/test_scale.lua (see there). In reach: the made-up game, the map with
-- ALL_HOUSES houses, every file of the mod loaded and switched on (HN), the weather (sky).
-- The harness keeps every made-up game object it ever hands out (for its own "is this a Java
-- object" check). A world of 1,500 rolls tens of thousands of made-up tins, and then the memory
-- measured is theirs and every timing is the rubbish collector's. From here on they are let go.
do
    local function java(class, methods)
        local obj = { __class = class, __methods = methods or {} }
        local m = obj.__methods
        if m.getModData == nil then
            m.getModData = function(self)
                if rawget(self, "__moddata") == nil then rawset(self, "__moddata", {}) end
                return rawget(self, "__moddata")
            end
        end
        if m.hasModData == nil then m.hasModData = function(self) return rawget(self, "__moddata") ~= nil end end
        return setmetatable(obj, { __index = function(t, k) return rawget(t, "__methods")[k] end, __tostring = function() return class .. "@stub" end })
    end
    H.java = function(class, methods) return open(java(class, methods)) end
end
local S, Sp, P = HN.Store, HN.Spawn, HN.Paper
local N, HOURS = SCALE_N, SCALE_HOURS
SandboxVars.Zombies = 4
Sp.MOST = math.max(Sp.MOST, N) -- (a world may have 450 at most; this asks what more would cost)
SandboxVars.HumanNature.StartPeople, SandboxVars.HumanNature.StartCustom, SandboxVars.HumanNature.Newcomers = 7, N, 3
-- (dice of our own: the made-up game's count up one by one. 16807 keeps every product exact in a
-- Lua number; a bigger multiplier loses its low digits and the dice settle into a short loop)
local seed = 20261225
local function rnd()
    seed = seed * 16807
    seed = seed - math.floor(seed / 2147483647) * 2147483647
    return seed / 2147483647
end
ZombRand = function(n) return math.floor(rnd() * (n or 1)) end
Sp.rollHook = rnd
if HN.Happen ~= nil then HN.Happen.rollHook = rnd end

-- every job of the scheduler, timed by this desk's clock: how often, how long in all, the longest once
local jobs = {}
for _, job in ipairs(HN.Sched.order) do
    local fn, rec = job.fn, { name = job.name, calls = 0, ms = 0, worst = 0, each = job.perNpc == true }
    jobs[#jobs + 1] = rec
    job.fn = function(...)
        local t0 = os.clock()
        local a, b = fn(...)
        local d = (os.clock() - t0) * 1000
        rec.calls, rec.ms = rec.calls + 1, rec.ms + d
        if d > rec.worst then rec.worst = d end
        return a, b
    end
end
-- ... and the parts of one far-away person's hour, the same way
local parts = {}
for _, n in ipairs({ "Word.look", "Paper.hour", "Party.onPaper", "Chat.paper", "FarFolk.hour", "Mood.paper", "World.hour", "Travel.hour", "Happen.hour", "Paper.house", "Home.taken", "Paper.back", "Folk.died", "Group.hour", "Group.sync", "Group.passOn", "Commons.hour", "Envoy.hour", "Settle.found", "Needs.update" }) do
    local m, f = string.match(n, "^(%a+)%.(%a+)$")
    if HN[m] ~= nil and type(HN[m][f]) == "function" then
        local fn, rec = HN[m][f], { name = n, calls = 0, ms = 0, worst = 0 }
        parts[#parts + 1] = rec
        HN[m][f] = function(...)
            local t0 = os.clock()
            local a, b, c = fn(...)
            local d = (os.clock() - t0) * 1000
            rec.calls, rec.ms = rec.calls + 1, rec.ms + d
            if d > rec.worst then rec.worst = d end
            return a, b, c
        end
    end
end
local function clear()
    for _, r in ipairs(jobs) do r.calls, r.ms, r.worst = 0, 0, 0 end
    for _, r in ipairs(parts) do r.calls, r.ms, r.worst = 0, 0, 0 end
end
local function kb()
    collectgarbage("collect")
    collectgarbage("collect")
    return collectgarbage("count")
end
local function weigh(v, seen) -- (how much the save holds: values, and about how many bytes written out)
    if type(v) == "string" then return 1, #v + 2 end
    if type(v) ~= "table" then return 1, 9 end
    local n, b = 0, 4
    for k, x in pairs(v) do
        local n1, b1 = weigh(k)
        local n2, b2 = weigh(x)
        n, b = n + n2, b + b1 + b2
    end
    return n, b
end

-- 1. the people of the start, made in the job's own slices
H.clear()
local mem0 = kb()
local t0, slices, worstSlice = os.clock(), 0, 0
Sp.startStep()
nowMs = nowMs + Sp.WAIT_MS + 100
while not Sp.state().done and slices < 20000 do
    nowMs = nowMs + 100
    local t1 = os.clock()
    Sp.startStep()
    worstSlice = math.max(worstSlice, (os.clock() - t1) * 1000)
    slices = slices + 1
end
local makeMs = (os.clock() - t0) * 1000
local made = S.count()
-- 2. their own houses
local t2, stockSlices, worstStock = os.clock(), 0, 0
while P.workN > 0 and stockSlices < 200000 do
    nowMs = nowMs + 100
    local t1 = os.clock()
    Sp.startStep()
    if stockSlices - math.floor(stockSlices / 2) * 2 == 0 then P.workStep() end -- (HN_Paper's own job, four times a second)
    worstStock = math.max(worstStock, (os.clock() - t1) * 1000)
    stockSlices = stockSlices + 1
end
local stockMs = (os.clock() - t2) * 1000
local s = Sp.state()
io.write("PEOPLE " .. made .. " of " .. N .. " wanted, in " .. tostring(s.houses) .. " households (" .. Sp.count.pairs .. " pairs), " .. tostring(s.near) .. " households near you; houses on the map " .. ALL_HOUSES .. "\n")
io.write("START  made in " .. slices .. " slices (" .. math.floor(slices / 10) .. " game seconds): " .. math.floor(makeMs) .. " ms in all, the longest slice " .. math.floor(worstSlice * 100) / 100 .. " ms; then their houses in " ..
    stockSlices .. " slices (" .. math.floor(stockSlices / 10) .. " game seconds): " .. math.floor(stockMs) .. " ms, the longest " .. math.floor(worstStock * 100) / 100 .. " ms\n")
H.expect(made >= N * 0.95, "nearly all of the " .. N .. " people wanted were made (" .. made .. ")")

-- 3. a day of it, every part switched on
clear()
local lines = 0
local realLog = HN.log
HN.log = function(msg) lines = lines + 1 end -- (counted, not kept: 1,500 people say a lot)
local hourMs, worstHour = 0, 0
for hour = 1, HOURS do
    local t1 = os.clock()
    ticks(120)
    worldHours = worldHours + 1
    fire("EveryHours")
    if HN.mod(worldHours, 24) == 0 then fire("EveryDays") end
    ticks(60)
    local d = (os.clock() - t1) * 1000
    hourMs = hourMs + d
    worstHour = math.max(worstHour, d)
end
local alive = S.count()
H.clear()
local mem1 = kb()
local values, bytes = weigh(live)
table.sort(jobs, function(a, b) return a.ms > b.ms end)
io.write("HOURS  " .. HOURS .. " game hours with " .. alive .. " people alive at the end: " .. math.floor(hourMs / HOURS * 10) / 10 .. " ms a game hour on this desk (" ..
    math.floor(hourMs / HOURS / math.max(1, alive) * 1000) .. " thousandths of a ms a person), the slowest hour " .. math.floor(worstHour) .. " ms\n")
io.write("MEMORY " .. math.floor(mem1 - mem0) .. " KB more than the empty world; SAVE " .. values .. " values, about " .. math.floor(bytes / 1024) .. " KB\n")
io.write("JOBS   by work (ms a game hour; calls a game hour; the longest single call in ms):\n")
for i = 1, math.min(12, #jobs) do
    local r = jobs[i]
    if r.ms > 0 then
        io.write("  " .. r.name .. (r.each and " (per person)" or "") .. ": " .. math.floor(r.ms / HOURS * 100) / 100 .. " ms; " .. math.floor(r.calls / HOURS) .. " calls; longest " .. math.floor(r.worst * 100) / 100 .. "\n")
    end
end
table.sort(parts, function(a, b) return a.ms > b.ms end)
io.write("PARTS  of a far-away person's hour (some are inside others):\n")
for i = 1, #parts do
    local r = parts[i]
    if r.calls > 0 then io.write("  " .. r.name .. ": " .. math.floor(r.ms / HOURS * 100) / 100 .. " ms; " .. math.floor(r.calls / HOURS) .. " calls; longest " .. math.floor(r.worst * 100) / 100 .. "\n") end
end
io.write("LINES  written to the console: " .. math.floor(lines / HOURS) .. " a game hour\n")
local slow = {}
for _, r in ipairs(jobs) do if not r.each and r.worst > 20 then slow[#slow + 1] = r.name .. " " .. math.floor(r.worst) .. " ms" end end
io.write("ONCE-FOR-ALL JOBS whose longest call was over 20 ms on this desk: " .. (#slow > 0 and table.concat(slow, ", ") or "none") .. "\n")
local bad = {}
for id in pairs(HN.disabled) do bad[#bad + 1] = id end
table.sort(bad)
for i = 1, math.min(#why, 6) do io.write("  error: " .. string.sub(why[i], 1, 300) .. "\n") end
H.expect(#bad == 0, "nothing went wrong with " .. N .. " people (" .. table.concat(bad, ", ") .. ")")
-- (v0.3.44: with 1,500 people the hourly queue once threw nearly all of it away, and this check passed: nobody died, for nobody lived)
for _, r in ipairs(jobs) do if r.name == "paper.hour" then H.expect(r.calls / HOURS >= alive * 0.95, "everybody far away lives every hour (" .. math.floor(r.calls / HOURS) .. " a game hour of " .. alive .. ")") end end
H.expect((HN.Sched.dropped or 0) == 0, "and none of the hourly work was left out (" .. tostring(HN.Sched.dropped) .. ")")
H.expect(alive >= made * 0.8, "most are alive after " .. HOURS .. " hours (" .. alive .. " of " .. made .. ")")
H.done()
