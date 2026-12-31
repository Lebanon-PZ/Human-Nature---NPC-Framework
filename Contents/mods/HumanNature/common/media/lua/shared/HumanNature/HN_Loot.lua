local HN = require "HumanNature/HN_Core"

local Loot = {}
HN.Loot = Loot
Loot.ZERO = { "MaximumLooted", "MaximumDiminishedLoot" }

function Loot.on()
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    return HN.isSinglePlayer() and not (sv ~= nil and sv.Enabled == false)
end

function Loot.force()
    if not Loot.on() then return end
    local all = getSandboxOptions()
    for _, k in ipairs(Loot.ZERO) do
        local o = all:getOptionByName(k)
        if o ~= nil then
            if o:getValue() ~= 0 then
                HN.dlog(k .. " was " .. tostring(o:getValue()) .. ", now 0: the looting is done by people")
                o:setValue(0)
            end
            SandboxVars[k] = 0
        end
    end
end

local function load() HN.tryOnce("loot.force", Loot.force) end
if Events.OnInitGlobalModData ~= nil then Events.OnInitGlobalModData.Add(load) end
Events.OnGameStart.Add(load)

return Loot
