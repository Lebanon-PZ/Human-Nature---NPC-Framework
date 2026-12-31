local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Moods = require "HumanNature/HN_Moods"

local Needs = {}
HN.Needs = Needs

Needs.KINDS = { "hunger", "thirst", "fatigue" }
Needs.FIELD = { hunger = "h", thirst = "t", fatigue = "f" }
Needs.MOODLE = { hunger = "Hungry", thirst = "Thirst", fatigue = "Tired" }
Needs.WORD = { hunger = "hunger", thirst = "thirst", fatigue = "tiredness" }

Needs.HUNGER = 0.0000032 * 3 * 60
Needs.THIRST = 0.0000040 * 2 * 60
Needs.FATIGUE = 0.0000345 * 60
Needs.FULL_BREATH = 0.3
Needs.STATS = { 2.0, 1.6, 1.0, 0.8, 0.65 }
Needs.NEVER = 1e12
Needs.SLEEP_HUNGER = 0.0000010 * 60
Needs.SLEEP_THIRST = 0.0000010 * 60
Needs.SLEEP_HIGH = 0.7 / 5 / 60
Needs.SLEEP_LOW = 0.3 / 7 / 60
Needs.SLEEP_KNEE = 0.3
Needs.BED = { floor = 0.6, floorPillow = 0.75, badBed = 0.9, badBedPillow = 0.95, averageBed = 1,
              averageBedPillow = 1.05, goodBed = 1.1, goodBedPillow = 1.15 }

local state = {}
local lastMinute = nil

local list, listN, listAt, listNow = {}, 0, 0, 0
function Needs.reset()
    listN, listAt = 0, 0
    state = {}
    lastMinute = nil
end

function Needs.forget(id) state[id] = nil end

function Needs.statsMult()
    local v = SandboxVars and SandboxVars.StatsDecrease
    if type(v) == "number" and Needs.STATS[v] ~= nil then return Needs.STATS[v] end
    return 1
end

function Needs.now()
    return HN.worldMinutes()
end

function Needs.rate(rec, kind)
    local m = Needs.statsMult()
    if kind == "hunger" then
        local a = 1
        if Traits.has(rec, "base:heartyappetite") then a = a * 1.5 end
        if Traits.has(rec, "base:lighteater") then a = a * 0.75 end
        return Needs.HUNGER * m * a
    elseif kind == "thirst" then
        local a = 1
        if Traits.has(rec, "base:highthirst") then a = a * 2 end
        if Traits.has(rec, "base:lowthirst") then a = a * 0.5 end
        return Needs.THIRST * m * a
    elseif kind == "fatigue" then
        local a = 1
        if Traits.has(rec, "base:needslesssleep") then a = 0.7 end
        if Traits.has(rec, "base:needsmoresleep") then a = 1.3 end
        return Needs.FATIGUE * Needs.FULL_BREATH * m * a
    end
    return 0
end

function Needs.sleepRate(rec, kind, low)
    local m = Needs.statsMult()
    if kind == "hunger" then
        local a = 1
        if Traits.has(rec, "base:heartyappetite") then a = a * 1.5 end
        if Traits.has(rec, "base:lighteater") then a = a * 0.75 end
        return Needs.SLEEP_HUNGER * m * a
    elseif kind == "thirst" then
        local a = 1
        if Traits.has(rec, "base:highthirst") then a = a * 2 end
        if Traits.has(rec, "base:lowthirst") then a = a * 0.5 end
        return Needs.SLEEP_THIRST * m * a
    elseif kind == "fatigue" then
        local t, n = 1, 1
        if Traits.has(rec, "base:needslesssleep") then t = 0.75 elseif Traits.has(rec, "base:needsmoresleep") then t = 1.18 end
        if Traits.has(rec, "base:insomniac") then n = n * 0.5 end
        if Traits.has(rec, "base:nightowl") then n = n * 1.4 end
        local bed = (rec.nd and rec.nd.sl) or 1
        local base = Needs.SLEEP_HIGH
        if low then base = Needs.SLEEP_LOW end
        return base / t * n * bed
    end
    return 0
end

function Needs.asleep(rec) return rec.nd ~= nil and rec.nd.sl ~= nil end

local function fatigueAsleep(rec, v0, dt)
    local knee = Needs.SLEEP_KNEE
    local v = v0
    if v > knee then
        local hi = Needs.sleepRate(rec, "fatigue", false)
        local need = (v - knee) / hi
        if dt <= need then return v - hi * dt end
        dt = dt - need
        v = knee
    end
    v = v - Needs.sleepRate(rec, "fatigue", true) * dt
    if v < 0 then return 0 end
    return v
end

local function fatigueMinutesDown(rec, v, target)
    local knee = Needs.SLEEP_KNEE
    local m = 0
    if v > knee then
        local hi = Needs.sleepRate(rec, "fatigue", false)
        if target >= knee then return (v - target) / hi end
        m = (v - knee) / hi
        v = knee
    end
    return m + (v - target) / Needs.sleepRate(rec, "fatigue", true)
end

function Needs.ensure(rec, now)
    if rec.nd == nil then rec.nd = { at = now or Needs.now(), h = 0, t = 0, f = 0 } end
    return rec.nd
end

local function clamp(v)
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

function Needs.value(rec, kind, now)
    local nd = rec.nd
    if nd == nil then return 0 end
    local v0 = nd[Needs.FIELD[kind]] or 0
    local dt = now - (nd.at or now)
    if dt <= 0 then return clamp(v0) end
    if nd.sl ~= nil then
        if kind == "fatigue" then return clamp(fatigueAsleep(rec, clamp(v0), dt)) end
        local r = Needs.sleepRate(rec, kind)
        if kind == "hunger" then return clamp(1 - (1 - v0) * math.exp(-r * dt)) end
        return clamp(v0 + r * dt)
    end
    local r = Needs.rate(rec, kind)
    if kind == "hunger" then return clamp(1 - (1 - v0) * math.exp(-r * dt)) end
    return clamp(v0 + r * dt)
end

function Needs.minutesTo(rec, kind, target, now)
    if target == nil or target > 1 then return nil end
    local v = Needs.value(rec, kind, now)
    if v >= target then return 0 end
    if Needs.asleep(rec) and kind == "fatigue" then return nil end
    local r = Needs.rate(rec, kind)
    if Needs.asleep(rec) then r = Needs.sleepRate(rec, kind) end
    if r <= 0 then return nil end
    if kind == "hunger" then return math.log((1 - v) / (1 - target)) / r end
    return (target - v) / r
end

function Needs.over(rec, kind, now)
    local nd = rec.nd
    if nd == nil then return 0 end
    local line = Moods.line(Needs.MOODLE[kind], 4)
    if Needs.value(rec, kind, now) < line then return 0 end
    local since = nd.at or now
    local m = Needs.minutesTo(rec, kind, line, since)
    if m == nil then return 0 end
    m = now - since - m
    if m < 0 then return 0 end
    return m
end

function Needs.weary(rec)
    if rec == nil or rec.nd == nil or lastMinute == nil then return 0 end
    return Needs.value(rec, "fatigue", lastMinute)
end

function Needs.minutesDown(rec, target, now)
    if not Needs.asleep(rec) or target == nil then return nil end
    local v = Needs.value(rec, "fatigue", now)
    if v < target then return 0 end
    return fatigueMinutesDown(rec, v, target)
end

function Needs.rebase(rec, now)
    local nd = Needs.ensure(rec, now)
    local h, t, f = Needs.value(rec, "hunger", now), Needs.value(rec, "thirst", now), Needs.value(rec, "fatigue", now)
    nd.h, nd.t, nd.f, nd.at = h, t, f, now
end

function Needs.update(rec, now, quiet)
    local s = state[rec.id]
    if s == nil then
        s = { lv = {}, nextAt = Needs.NEVER }
        state[rec.id] = s
        quiet = true
    end
    local nextAt = Needs.NEVER
    for i = 1, #Needs.KINDS do
        local kind = Needs.KINDS[i]
        local mood = Needs.MOODLE[kind]
        local lv = Moods.level(mood, Needs.value(rec, kind, now))
        local old = s.lv[kind] or 0
        if lv ~= old then
            s.lv[kind] = lv
            if not quiet then
                if lv > 0 then
                    HN.log(Store.fullName(rec) .. " is " .. Moods.name(mood, lv))
                else
                    HN.log(Store.fullName(rec) .. " is no longer " .. Moods.name(mood, old))
                end
                Moods.tell(rec, mood, lv, old)
            end
        end
        local m = Needs.minutesTo(rec, kind, Moods.line(mood, lv + 1), now)
        if kind == "fatigue" and Needs.asleep(rec) and lv > 0 then
            m = Needs.minutesDown(rec, Moods.line(mood, lv), now)
            if m ~= nil then m = m + 0.01 end
        end
        if m ~= nil and now + m < nextAt then nextAt = now + m end
    end
    s.nextAt = nextAt
end

function Needs.sleep(rec, bed, now)
    now = now or Needs.now()
    Needs.rebase(rec, now)
    rec.nd.sl = bed or 1
    Needs.update(rec, now)
end

function Needs.wake(rec, now)
    if not Needs.asleep(rec) then return end
    now = now or Needs.now()
    Needs.rebase(rec, now)
    rec.nd.sl = nil
    Needs.update(rec, now)
end

function Needs.level(rec, kind, now)
    if state[rec.id] == nil then Needs.update(rec, now or Needs.now(), true) end
    return state[rec.id].lv[kind] or 0
end

Needs.HOME_R = 110
local ppx, ppy, ppn = {}, {}, 0
local function players()
    ppn = 0
    for i = 0, (getNumActivePlayers ~= nil and getNumActivePlayers() or 1) - 1 do
        local p = getSpecificPlayer(i)
        if p ~= nil then
            ppn = ppn + 1
            ppx[ppn], ppy[ppn] = p:getX(), p:getY()
        end
    end
end
local function nearYou(x, y)
    for i = 1, ppn do
        if math.abs(x - ppx[i]) <= Needs.HOME_R and math.abs(y - ppy[i]) <= Needs.HOME_R then return true end
    end
    return false
end
local function toSettle(rec, home)
    if home ~= nil and (home.store ~= nil or home.owe ~= nil or home.far) and nearYou(home.x, home.y) then return true end
    for i = 1, rec.owes ~= nil and #rec.owes or 0 do
        if nearYou(rec.owes[i].x, rec.owes[i].y) then return true end
    end
    return false
end

local function minuteOf(id, rec, now)
    if rec.nd == nil then Needs.ensure(rec, now) end
    local s = state[id]
    if s == nil or now >= s.nextAt then Needs.update(rec, now) end
    local home = rec.home
    if (rec.owes ~= nil or home ~= nil) and Needs.homeHook ~= nil and toSettle(rec, home) then HN.tryOnce("needs.homeHook", Needs.homeHook, rec, now) end
    s = state[id]
    local last = s ~= nil and (s.lv.hunger == 4 or s.lv.thirst == 4)
    if Needs.minuteHook ~= nil and (rec.hp ~= nil or last or rec.il ~= nil or rec.inf ~= nil) then
        HN.tryOnce("needs.minuteHook", Needs.minuteHook, rec, now) end
end

Needs.HOLE = 60
function Needs.away()
    local ran, now = Store.ranAt(), Needs.now()
    local gone = ran ~= nil and now - ran or 0
    Store.ranAt(now)
    if gone <= Needs.HOLE then return 0 end
    local function later(t) if t ~= nil and t.at ~= nil then t.at = math.min(now, t.at + gone) end end
    for _, rec in pairs(Store.records()) do
        later(rec.nd) later(rec.il) later(rec.inf) later(rec.bite)
        if rec.hpAt ~= nil then rec.hpAt = math.min(now, rec.hpAt + gone) end
    end
    HN.log("the mod was off here for " .. math.floor(gone / 60) .. " game hours: nobody went hungry or thirsty meanwhile")
    return gone
end

Needs.CHUNK = 120
Needs.FAR_EVERY = 5
Needs.NEAR_R = 600
local farAt, near = nil, {}
function Needs.rest(most)
    if listAt >= listN then return end
    local stop = math.min(listN, listAt + (most or math.max(Needs.CHUNK, math.ceil(listN / 5))))
    for i = listAt + 1, stop do
        local rec = Store.get(list[i])
        if rec ~= nil then minuteOf(list[i], rec, listNow) end
    end
    listAt = stop
end
function Needs.minute()
    local now = Needs.now()
    local m = math.floor(now)
    if m == lastMinute then return end
    lastMinute = m
    Needs.rest(listN)
    players()
    listN, listAt, listNow = 0, 0, now
    local far = farAt == nil or m - farAt >= Needs.FAR_EVERY or m < farAt
    if far then
        farAt, near = m, {}
        for id, r in pairs(Store.records()) do
            listN = listN + 1
            list[listN] = id
            local h = r.home
            for p = 1, ppn do
                if r.owes ~= nil or h ~= nil and math.abs(h.x - ppx[p]) <= Needs.NEAR_R and math.abs(h.y - ppy[p]) <= Needs.NEAR_R then near[id] = true end
            end
        end
    else
        for id in pairs(HN.RT ~= nil and HN.RT.bodies or {}) do near[id] = true end
        for id in pairs(near) do
            listN = listN + 1
            list[listN] = id
        end
    end
    Needs.rest()
end
Needs.minuteHook = nil
Needs.homeHook = nil

function Needs.set(rec, kind, v, now)
    now = now or Needs.now()
    Needs.rebase(rec, now)
    rec.nd[Needs.FIELD[kind]] = clamp(v)
    Needs.update(rec, now)
end

function Needs.raise(rec, kind, now)
    now = now or Needs.now()
    local mood = Needs.MOODLE[kind]
    local lv = Moods.level(mood, Needs.value(rec, kind, now))
    local line = Moods.line(mood, lv + 1)
    if line == nil then Needs.set(rec, kind, 0, now) else Needs.set(rec, kind, line + 0.01, now) end
    return Moods.level(mood, Needs.value(rec, kind, now))
end

function Needs.describe(rec, now)
    now = now or Needs.now()
    local parts = {}
    for i = 1, #Needs.KINDS do
        local kind = Needs.KINDS[i]
        local v = Needs.value(rec, kind, now)
        local lv = Moods.level(Needs.MOODLE[kind], v)
        local p = Needs.WORD[kind] .. " " .. HN.round(v * 100)
        if lv > 0 then p = p .. " (" .. Moods.name(Needs.MOODLE[kind], lv) .. ")" end
        parts[#parts + 1] = p
    end
    local text = table.concat(parts, ", ")
    if Needs.asleep(rec) then text = text .. " (asleep)" end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function Needs.nextText(rec, now)
    now = now or Needs.now()
    local best, bestKind, bestLv = nil, nil, nil
    for i = 1, #Needs.KINDS do
        local kind = Needs.KINDS[i]
        local mood = Needs.MOODLE[kind]
        local lv = Moods.level(mood, Needs.value(rec, kind, now))
        local m = Needs.minutesTo(rec, kind, Moods.line(mood, lv + 1), now)
        if m ~= nil and (best == nil or m < best) then best, bestKind, bestLv = m, kind, lv + 1 end
    end
    if best == nil then return "no moodle left to reach" end
    local tenths = math.floor(best / 6 + 0.5)
    return Moods.name(Needs.MOODLE[bestKind], bestLv) .. " in " .. math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10) .. " game hours"
end

function Needs.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "needs test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "needs test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "needs test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function copy(trait) return { id = "needsTest", tr = { trait }, nd = { at = 0, h = 0, t = 0, f = 0 } } end
    local function hoursTo(c, kind, lv) return Needs.minutesTo(c, kind, Moods.line(Needs.MOODLE[kind], lv), 0) / 60 end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.05) end
    local m = Needs.statsMult()
    local now = 0
    step("the world clock and the world's \"stats decrease\" setting can be read", function()
        now = Needs.now()
        if type(now) ~= "number" or now <= 0 then return "world clock " .. tostring(now) end
        return true, "game minute " .. math.floor(now) .. ", needs grow x" .. m
    end)
    step("a player's rates: Peckish after 4.7 game hours, Slightly Thirsty 4.2, Drowsy 16.1 (at Normal)", function()
        local c = copy("none")
        local h, t, f = hoursTo(c, "hunger", 1) * m, hoursTo(c, "thirst", 1) * m, hoursTo(c, "fatigue", 1) * m
        if not near(h, 4.70) or not near(t, 4.17) or not near(f, 16.10) then return h .. ", " .. t .. ", " .. f end
        return true, "here " .. HN.round(h / m * 10) / 10 .. ", " .. HN.round(t / m * 10) / 10 .. ", " .. HN.round(f / m * 10) / 10 .. " h"
    end)
    step("traits: Hearty Appetite, Light Eater, High and Low Thirst, Needs Less and More Sleep", function()
        local base = copy("none")
        local function ratio(trait, kind) return Needs.rate(copy(trait), kind) / Needs.rate(base, kind) end
        local r = { ratio("base:heartyappetite", "hunger"), ratio("base:lighteater", "hunger"), ratio("base:highthirst", "thirst"),
                    ratio("base:lowthirst", "thirst"), ratio("base:needslesssleep", "fatigue"), ratio("base:needsmoresleep", "fatigue") }
        local want = { 1.5, 0.75, 2, 0.5, 0.7, 1.3 }
        for i = 1, #want do
            if not near(r[i], want[i], 0.0001) then return table.concat(r, ", ") end
        end
        return true
    end)
    step("worked out from the time gone by: 10 hours in one go = 600 one-minute steps", function()
        local c = copy("none")
        local h, t, f = 0, 0, 0
        for _ = 1, 600 do
            h = h + Needs.rate(c, "hunger") * (1 - h)
            t = t + Needs.rate(c, "thirst")
            f = f + Needs.rate(c, "fatigue")
        end
        local H, T, F = Needs.value(c, "hunger", 600), Needs.value(c, "thirst", 600), Needs.value(c, "fatigue", 600)
        if not near(h, H, 0.0005) or not near(t, T, 0.0005) or not near(f, F, 0.0005) then
            return "stepped " .. h .. ", " .. t .. ", " .. f .. "; in one go " .. H .. ", " .. T .. ", " .. F
        end
        return true
    end)
    step("the moodle lines: Hungry 15/25/45/70, Thirst 12/25/70/84, Tired 60/70/80/90", function()
        local L = Moods.level
        if L("Hungry", 0.149) ~= 0 or L("Hungry", 0.15) ~= 1 or L("Hungry", 0.45) ~= 3 or L("Hungry", 0.7) ~= 4 then return "Hungry" end
        if L("Thirst", 0.12) ~= 1 or L("Thirst", 0.69) ~= 2 or L("Thirst", 0.84) ~= 4 then return "Thirst" end
        if L("Tired", 0.59) ~= 0 or L("Tired", 0.6) ~= 1 or L("Tired", 0.9) ~= 4 then return "Tired" end
        return true
    end)
    step("the moodles have names", function()
        local a, b, c = Moods.name("Hungry", 3), Moods.name("Thirst", 2), Moods.name("Tired", 1)
        if a == "" or b == "" or c == "" then return "missing" end
        return true, a .. ", " .. b .. ", " .. c
    end)
    step("asleep in an ordinary bed: Tired (0.7) to 0.3 in 2.9 h, to 0 in 9.9 h; thirst an eighth, hunger about a tenth", function()
        local c = copy("none")
        c.nd.f, c.nd.sl = 0.7, 1
        local a, b = Needs.minutesDown(c, 0.3, 0) / 60, Needs.minutesDown(c, 0.0001, 0) / 60
        local ts = Needs.sleepRate(c, "thirst") / Needs.rate(c, "thirst")
        local hs = Needs.sleepRate(c, "hunger") / Needs.rate(c, "hunger")
        if not near(a, 2.86, 0.02) or not near(b, 9.86, 0.05) or not near(ts, 0.125, 0.0001) or not near(hs, 1 / 9.6, 0.0001) then
            return a .. ", " .. b .. ", " .. ts .. ", " .. hs
        end
        return true
    end)
    step("asleep: Needs Less Sleep rests faster, Needs More Sleep and the floor slower; awake again, it rises", function()
        local function hoursFor(trait, bed)
            local c = copy(trait)
            c.nd.f, c.nd.sl = 0.7, bed
            return Needs.minutesDown(c, 0.0001, 0) / 60
        end
        local base, less, more, floor = hoursFor("none", 1), hoursFor("base:needslesssleep", 1), hoursFor("base:needsmoresleep", 1), hoursFor("none", 0.6)
        if not (less < base and more > base and near(floor / base, 1 / 0.6, 0.001)) then return base .. ", " .. less .. ", " .. more .. ", " .. floor end
        local c = copy("none")
        c.nd.f = 0.5
        Needs.sleep(c, 1, 0)
        local asleep = Needs.value(c, "fatigue", 60)
        Needs.wake(c, 60)
        local awake = Needs.value(c, "fatigue", 120)
        Needs.forget("needsTest")
        if not (asleep < 0.5 and awake > asleep) then return asleep .. ", " .. awake end
        return true
    end)
    step("far away, on paper (v0.1.107): 20 people for two game days; nobody Dying of Thirst or Starving, all slept", function()
        local Paper = require "HumanNature/HN_Paper"
        local worst, slept, said = Paper.simulate(20, 48, Needs.now())
        if worst >= 4 or slept < 20 then return "worst moodle " .. worst .. ", " .. slept .. " of 20 slept" end
        local again = Paper.simulate(20, 48, Needs.now())
        if again ~= worst then return "the dice did not repeat" end
        return true, "worst moodle level " .. worst .. ", " .. said .. " things happened"
    end)
    step(Store.fullName(rec) .. "'s own numbers can be worked out now", function()
        local now2 = Needs.now()
        Needs.ensure(rec, now2)
        return true, Needs.describe(rec, now2) .. "; next: " .. Needs.nextText(rec, now2)
    end)
    lines[#lines + 1] = "NEEDS TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Needs
