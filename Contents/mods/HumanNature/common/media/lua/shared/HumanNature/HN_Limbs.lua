local HN = require "HumanNature/HN_Core"
local Body = require "HumanNature/HN_Body"
local Bump = require "HumanNature/HN_Bump"

local Limbs = {}
HN.Limbs = Limbs

Limbs.MARK_VAR = "BTF_Human"
Limbs.STEADY_S = 2
Limbs.REEL_MS = 3000
Limbs.FALL_FORCE = 0.5
Limbs.PART = { "handL", "handR", "forearmL", "forearmR", "armL", "armR", "chest", "gut", "head", "neck", "pelvis",
    "thighL", "thighR", "shinL", "shinR", "footL", "footR" }

Limbs.pending = nil

function Limbs.on()
    return RealLimbs_hit ~= nil and RealLimbs_on ~= nil and RealLimbs_on() == true
end

function Limbs.mark(body)
    if RealLimbs_hit ~= nil then body:setVariable(Limbs.MARK_VAR, true) end
end
function Limbs.unmark(body)
    if RealLimbs_hit ~= nil then body:setVariable(Limbs.MARK_VAR, false) end
end
Body.markHook, Body.unmarkHook = Limbs.mark, Limbs.unmark

function Limbs.power(kind, push, maxDmg)
    local v = (push or 0) * 2
    if kind == "shot" then v = (maxDmg or 0) / 2 end
    return math.max(0.15, math.min(2, v))
end

function Limbs.weaponBlow(body, by, weapon, kind, part)
    Limbs.pending = nil
    if not Limbs.on() then return end
    local k = (kind == "bullet" and "shot") or (kind == "blade" and "blade") or "blunt"
    Limbs.pending = { body = body, by = by, kind = k, part = Limbs.PART[part] or "chest",
        power = Limbs.power(k, weapon:getPushBackMod(), weapon:getMaxDamage()) }
end
function Limbs.pushBlow(body, by, force)
    Limbs.pending = nil
    if not Limbs.on() then return end
    Limbs.pending = { body = body, by = by, kind = "punch", part = "chest", power = 0.5 + 1.5 * (force or 0.5) }
end
function Limbs.carBlow(body, v, kmh)
    Limbs.pending = nil
    if not Limbs.on() then return end
    Limbs.pending = { body = body, kind = "blunt", part = "pelvis", power = math.max(1, math.min(5, kmh / 15)),
        dx = body:getX() - v:getX(), dy = body:getY() - v:getY() }
end
function Limbs.done() Limbs.pending = nil end

local function give(body, down, dying)
    local b = Limbs.pending
    if b == nil or b.body ~= body then return false end
    Limbs.pending = nil
    local steady = not down and not dying
    if steady then RealLimbs_steady(body, Limbs.STEADY_S) end
    if RealLimbs_hit(body, b.by, b.kind, b.part, b.dx or 0, b.dy or 0, b.power, down) == true then return true end
    if steady then RealLimbs_steady(body, 0) end
    return false
end

function Limbs.dying(body)
    Limbs.mark(body)
    if Limbs.on() then give(body, false, true) end
end

Bump.reelHook = function(body, rec, st)
    st.limbs = nil
    if not Limbs.on() or not give(body, false) then return false end
    st.limbs = HN.now()
    return true
end

Bump.fallHook = function(body, rec, st, forward)
    st.limbs = nil
    if not Limbs.on() then return false end
    local s = RealLimbs_state(body)
    if s == "falling" or s == "lying" then Limbs.pending = nil return true end
    if give(body, true) then return true end
    local side = forward and 1 or -1
    body:getHitDir():set(body:getForwardDirectionX() * side, body:getForwardDirectionY() * side)
    body:setHitForce(Limbs.FALL_FORCE)
    return false
end

local PHASE = { falling = "fall", lying = "down", rising = "up" }
function Limbs.phase(body)
    if RealLimbs_state == nil then return nil end
    return PHASE[RealLimbs_state(body)]
end
Bump.phaseHook = Limbs.phase

Bump.reelingHook = function(body, st, now)
    if st.limbs == nil then return false end
    if now - st.limbs < Limbs.REEL_MS and RealLimbs_state(body) == "standing" then return true end
    st.limbs = nil
    return false
end

function Limbs.floored(z)
    if RealLimbs_state == nil then return false end
    local s = RealLimbs_state(z)
    return s == "falling" or s == "lying"
end

function Limbs.onBody(z, state)
    if state ~= "falling" and state ~= "lying" then return end
    if not Body.isNpcBody(z) then return end
    local id = HN.RT.idOf(z)
    if id == nil then return end
    local rec, st = HN.Store.get(id), HN.RT.walkState(id)
    if rec == nil or st == nil or rec.ride ~= nil then return end
    Bump.floored(z, rec, st, "is thrown to the ground")
end

local listening = false
Events.OnGameStart.Add(function()
    if listening or Events.OnRealLimbsBody == nil then return end
    listening = true
    Events.OnRealLimbsBody.Add(function(z, state) HN.tryOnce("limbs.body", Limbs.onBody, z, state) end)
    HN.log("Project Real Limbs is here: survivors take blows and falls with its bodies")
end)

return Limbs
