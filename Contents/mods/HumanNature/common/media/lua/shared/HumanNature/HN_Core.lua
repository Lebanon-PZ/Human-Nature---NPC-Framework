-- Human Nature: core. Version, logging, the fail-once guard, settings, small math.
-- Call rate: this file runs once at load. It adds no events.
-- Checked against game 42.23.0 (projectzomboid.jar decompiled with CFR 0.152).

HumanNature = HumanNature or {}
local HN = HumanNature

HN.VERSION = "0.1.52"
HN.TAG = "[HumanNature]"

-- Settings. Read at OnGameStart (sandbox values are fixed when the world is made).
HN.enabled = true
HN.debug = false

-- Guard: an engine call that throws once is logged once and retired for the session.
-- Kahlua logs Java exceptions even inside pcall, so a call that keeps failing would
-- spam the console every pass. This stops that after the first failure.
HN.disabled = HN.disabled or {}

function HN.log(msg)
    print(HN.TAG .. " " .. msg)
end

function HN.dlog(msg)
    if HN.debug then print(HN.TAG .. " " .. msg) end
end

-- Passes every return value of fn through on success.
local function tryFinish(id, ok, ...)
    if ok then return ... end
    HN.disabled[id] = true
    HN.log(id .. " failed, disabled for this session: " .. tostring((...)))
    return nil
end

function HN.tryOnce(id, fn, ...)
    if HN.disabled[id] then return nil end
    return tryFinish(id, pcall(fn, ...))
end

-- Same as tryOnce, but reports success as a second value, for callers that need to
-- know the difference between "returned nil" and "failed".
function HN.try(id, fn, ...)
    if HN.disabled[id] then return nil, false end
    local ok, res = pcall(fn, ...)
    if ok then return res, true end
    HN.disabled[id] = true
    HN.log(id .. " failed, disabled for this session: " .. tostring(res))
    return nil, false
end

-- Runs once at OnGameStart. Explicit nil checks: "x and y or z" would turn a false
-- setting into the default (Kahlua doc, section 3).
function HN.readSettings()
    HN.enabled = true
    HN.debug = false
    local sv = SandboxVars and SandboxVars.HumanNature
    if sv ~= nil then
        if sv.Enabled ~= nil then HN.enabled = (sv.Enabled == true) end
        if sv.Debug ~= nil then HN.debug = (sv.Debug == true) end
    end
    if isDebugEnabled ~= nil and isDebugEnabled() then HN.debug = true end
end

-- Bootstrap 1 runs single player only. In MP the server owns NPCs (plan rule), and
-- that path is not built yet.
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
