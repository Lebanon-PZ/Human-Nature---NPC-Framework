local HN = require "HumanNature/HN_Core"
local Traits = require "HumanNature/HN_Traits"
local Dice = require "HumanNature/HN_Dice"
local Travel = require "HumanNature/HN_Travel"

local Drift = {}
HN.Drift = Drift

Drift.ON = true
Drift.NATURE = { ambition = 0.5, nerve = 0.4, loner = 0.3, caution = -0.5 }
Drift.FROM, Drift.FULL, Drift.MOST = 5, 20, 1.5
Drift.PUSH, Drift.DAY, Drift.DAYS = 30, 14, 10
Drift.START = 4
Drift.FAR = { 700, 1900 }

local floor, max, min = math.floor, math.max, math.min
local function pe(rec, k) return Traits.personality(rec, k) end

function Drift.restless(rec)
    local v = 0
    for k, w in pairs(Drift.NATURE) do v = v + (pe(rec, k) - 50) * w end
    return max(0, min(Drift.MOST, (v - Drift.FROM) / (Drift.FULL - Drift.FROM)))
end
function Drift.days(rec, now)
    local at = rec.home.at or now
    return max(0, now - at) / 1440 + Dice.for01(rec, "drift.here", floor(rec.home.x)) * Drift.START
end
function Drift.push(rec, now)
    local r = Drift.restless(rec)
    if r <= 0 then return 0, 0 end
    return r * (Drift.PUSH + Drift.DAY * min(Drift.DAYS, Drift.days(rec, now))), r
end

local reasons = Travel.reasonHook
Travel.reasonHook = function(rec, st, now, add)
    if reasons ~= nil then reasons(rec, st, now, add) end
    if not Drift.ON or rec.home == nil or rec.mis ~= nil then return end
    local v, r = Drift.push(rec, now)
    if v + Travel.GREY * 2 < Travel.hold(rec, st, now) + Travel.LINE then return end
    local far = Drift.FAR[1] + (Drift.FAR[2] - Drift.FAR[1]) * min(1, r / Drift.MOST)
    local x, y = Travel.ahead(rec, rec.x, rec.y, far, true, nil, nil, now)
    if x ~= nil then add("roam", v, x, y, {}) end
end

return Drift
