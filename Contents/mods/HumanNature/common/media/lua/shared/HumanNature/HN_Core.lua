HumanNature = HumanNature or {}
local HN = HumanNature

HN.VERSION = "1.1.0.1"
HN.TAG = "[HumanNature]"

HN.enabled = true
HN.debug = false

HN.disabled = HN.disabled or {}
HN.COOL_MS = 30000
HN.RETRIES = 5
HN.WELL_MS = 1800000
HN.failed = {}
HN.CORE = { ["rt.brain"] = true, ["body.create"] = true, ["body.quiet"] = true, body = true, spawn = true, ["goals.step"] = true,
    ["walk.step"] = true, ["fight.react"] = true, ["flee.update"] = true, ["sense.update"] = true, ["talk.step"] = true }
HN.offHook = nil

function HN.cool(f, now)
    if f == nil or now - f.at > HN.WELL_MS then f = { n = 0, wait = HN.COOL_MS / 2 } end
    f.n, f.at, f.wait = f.n + 1, now, f.wait * 2
    if f.n > HN.RETRIES then
        f.till = nil
        return f, "for this session"
    end
    f.till = now + f.wait
    return f, "for " .. math.floor(f.wait / 1000) .. " s"
end
function HN.goodbye(id)
    if HN.offHook == nil or not HN.CORE[id] then return end
    local tell = HN.offHook
    HN.offHook = nil
    pcall(tell, id)
end
local function stamp()
    local ok, ms = pcall(getTimestampMs)
    return ok and ms or HN.lastReal or 0
end
function HN.off(id)
    local words
    HN.failed[id], words = HN.cool(HN.failed[id], stamp())
    HN.disabled[id] = true
    if HN.failed[id].till == nil then HN.goodbye(id) end
    return words
end
function HN.isOff(id)
    local f = HN.failed[id]
    if f == nil or f.till == nil or stamp() < f.till then return true end
    HN.disabled[id] = nil
    return false
end

HN.quiet = false
HN.waits = {}
function HN.say(msg)
    print(HN.TAG .. " " .. msg)
    if HN.logHook ~= nil then HN.logHook(msg) end
end
function HN.log(msg)
    if HN.waits ~= nil then HN.waits[#HN.waits + 1] = msg
    elseif not HN.quiet then print(HN.TAG .. " " .. msg) end
    if HN.logHook ~= nil then HN.logHook(msg) end
    if HN.countHook ~= nil then HN.countHook(msg) end
end

function HN.dlog(msg)
    if HN.debug then print(HN.TAG .. " " .. msg) end
end

local function tryFinish(id, ok, ...)
    if ok then return ... end
    HN.say(id .. " failed, disabled " .. HN.off(id) .. ": " .. tostring((...)))
    return nil
end

HN.PAUSE_MS = 3000
HN.offset, HN.lastReal, HN.speed = 0, nil, 1
HN.watchGap = 1000

function HN.mod(a, b)
    return a - math.floor(a / b) * b
end

HN.shift = 0
function HN.worldMinutes() return getGameTime():getWorldAgeHours() * 60 + HN.shift end
function HN.hourOfDay()
    local h = getGameTime():getTimeOfDay()
    if HN.shift == 0 then return h end
    return HN.mod(h + HN.shift / 60, 24)
end

function HN.now()
    return getTimestampMs() + HN.offset
end

function HN.tick(real, speed, paused)
    if speed == nil or speed < 1 then speed = 1 end
    if HN.lastReal ~= nil then
        local gap = real - HN.lastReal
        if paused or gap > HN.PAUSE_MS then
            HN.offset = HN.offset - gap
        elseif gap > 0 and speed > 1 then
            HN.offset = HN.offset + gap * (speed - 1)
        end
    end
    HN.lastReal, HN.speed = real, speed
end

function HN.clockReset()
    HN.offset, HN.lastReal, HN.speed, HN.watchGap = 0, nil, 1, 1000
end

function HN.tryOnce(id, fn, ...)
    if HN.disabled[id] and HN.isOff(id) then return nil end
    return tryFinish(id, pcall(fn, ...))
end

function HN.try(id, fn, ...)
    if HN.disabled[id] and HN.isOff(id) then return nil, false end
    local ok, res = pcall(fn, ...)
    if ok then return res, true end
    HN.say(id .. " failed, disabled " .. HN.off(id) .. ": " .. tostring(res))
    return nil, false
end

HN.fightNews = nil
function HN.news(rec, st, what)
    if HN.fightNews ~= nil then HN.tryOnce("fight.news", HN.fightNews, rec, st, what) end
end

function HN.readSettings()
    HN.enabled = true
    HN.debug = false
    local sv = SandboxVars and SandboxVars.HumanNature
    if sv ~= nil then
        if sv.Enabled ~= nil then HN.enabled = (sv.Enabled == true) end
        if sv.Debug ~= nil then HN.debug = (sv.Debug == true) end
    end
    if isDebugEnabled ~= nil and isDebugEnabled() then HN.debug = true end
    HN.quiet = not HN.debug
    local waits = HN.waits
    HN.waits = nil
    if waits ~= nil and not HN.quiet then for i = 1, #waits do print(HN.TAG .. " " .. waits[i]) end end
end

function HN.isSinglePlayer()
    return (not isClient()) and (not isServer())
end

function HN.modeName()
    if isServer() then return "MP server" end
    if isClient() then return "MP client" end
    return "single player"
end

function HN.round(v)
    return math.floor(v + 0.5)
end

function HN.dist2(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

return HN
