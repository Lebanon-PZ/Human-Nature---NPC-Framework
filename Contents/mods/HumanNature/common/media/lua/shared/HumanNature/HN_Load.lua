local HN = require "HumanNature/HN_Core"
local Skills = require "HumanNature/HN_Skills"
local Health = require "HumanNature/HN_Health"
local Breath = require "HumanNature/HN_Breath"
local Carry = require "HumanNature/HN_Carry"
local Fight = require "HumanNature/HN_Fight"
require "HumanNature/HN_Weather"
require "HumanNature/HN_Armor"

local Load = {}
HN.Load = Load

Load.ON = true
Load.PACE = 0.15
Load.SWING = 0.07
Load.WALK_BREATH = { [3] = 1.9, [4] = 2.3 }
Load.HURT = 0.0165
Load.STOP = 75
Load.BACK = 1.25
Load.UNITS_S = 48
Load.GAP_MS = 5000

local max, min = math.max, math.min

local walkPace, runPace = Health.walkPace, Health.runPace
local function slowed(rec, v) return Load.ON and max(0, v - Load.PACE * Carry.level(rec)) or v end
Health.walkPace = function(rec, lift) return slowed(rec, walkPace(rec, lift)) end
Health.runPace = function(rec) return slowed(rec, runPace(rec)) end
function Load.swing(rec, lv)
    local b = 0.8 + 0.03 * Fight.weaponLevel(rec) + 0.02 * (Skills.level(rec, "Fitness") or 0)
    local function s(v) return max(0.8, min(1.6, v * 1.15)) end
    return s(b - Load.SWING * lv) / s(b)
end
local rest = Fight.rest
Fight.rest = function(rec, s, st)
    local ms = rest(rec, s, st)
    if not Load.ON or s ~= nil and s.stomp then return ms end
    local lv = Carry.level(rec)
    return lv > 0 and ms / Load.swing(rec, lv) or ms
end

local perSecond = Breath.perSecond
Breath.perSecond = function(rec, st, kind, now)
    local v = perSecond(rec, st, kind, now)
    if not Load.ON or kind == "run" or kind == "sprint" then return v end
    local lv = Carry.level(rec)
    if lv < 2 then return v end
    if v > 0 then v = 0 end
    if kind ~= nil and lv >= 3 then v = v - Breath.drain(rec, "run") / Carry.BREATH[lv] * 3 / 2.3 * Load.WALK_BREATH[lv] / 2 end
    return v
end

function Load.strainFactor()
    local v = SandboxVars ~= nil and SandboxVars.MuscleStrainFactor or nil
    return type(v) == "number" and v or 1
end
function Load.hurt(rec, lv, units)
    if lv < 3 or units <= 0 then return 0 end
    local over = Health.overall(rec) - Load.STOP
    if over <= 0 then return 0 end
    local loss = min(over, Load.HURT / (5 - lv) * units)
    Health.wearDown(rec, loss, loss * Load.BACK * Load.strainFactor())
    return loss
end
function Load.step(body, rec, st, now)
    local last = st.loadAt
    st.loadAt = now
    if not Load.ON or last == nil then return end
    local lv = Carry.level(rec)
    if lv < 3 or st.asleep or rec.ride ~= nil or HN.Needs.asleep(rec) then return end
    Load.hurt(rec, lv, min(Load.GAP_MS, max(0, now - last)) / 1000 * Load.UNITS_S)
end

return Load
