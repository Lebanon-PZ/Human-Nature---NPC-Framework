local HN = require "HumanNature/HN_Core"
local Flee = require "HumanNature/HN_Flee"

local Scare = {}
HN.Scare = Scare

Scare.ON = true
Scare.R = 12
Scare.REAL = 6
Scare.OURS = 9
Scare.FULL = 600
Scare.RATE = 30

local held = {}

function Scare.nearest(px, py, pz)
    local best = nil
    for _, body in pairs(HN.RT.bodies) do
        if math.abs(body:getZ() - pz) < 1.5 then
            local d = HN.dist2(body:getX(), body:getY(), px, py)
            if best == nil or d < best then best = d end
        end
    end
    return best
end
function Scare.one(i, p, now)
    local x, y, z = p:getX(), p:getY(), p:getZ()
    local d, h = Scare.nearest(x, y, z), held[i]
    local hold = d ~= nil and d <= Scare.R * Scare.R
    if hold and d > Scare.OURS * Scare.OURS and Flee.near(x, y, math.floor(z), Scare.REAL) then hold = false end
    if hold then
        if h == nil then held[i] = { was = p:getTimeSinceLastStab(), at = now } end
        p:setTimeSinceLastStab(0)
    elseif h ~= nil then
        p:setTimeSinceLastStab(math.min(Scare.FULL, h.was + math.max(0, now - h.at) / 1000 * Scare.RATE))
        held[i] = nil
    end
end
function Scare.step(now)
    if not Scare.ON then return end
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p ~= nil and not p:isDead() then Scare.one(i, p, now) end
    end
end
function Scare.reset() held = {} end

return Scare
