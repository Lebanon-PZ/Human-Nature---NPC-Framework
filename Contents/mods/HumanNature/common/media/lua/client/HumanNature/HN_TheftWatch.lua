-- HN_TheftWatch.lua (v0.2.114, interaction-plan.md P8): you take something out of somebody's home.
--
-- The game's own moving of things is left as it is. Its one function that puts an item where it
-- goes is wrapped: ours runs after it, and tells HN_Feud when the thing came out of a cupboard,
-- a fridge or off the floor of a house and into your pockets, or went back there. Whether anybody
-- lives there and sees you is HN_Feud's to say.
--
-- Call rate: once per thing you move: two compares and, for a thing out of a house, one look at
-- which house and a pass over the survivors about.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "TimedActions/ISInventoryTransferAction"

local HN = HumanNature

local Watch = {}
HN.TheftWatch = Watch

local function houseOf(c)
    if c == nil then return nil end
    local sq = c:getSourceGrid()
    if sq == nil then
        local o = c:getParent()
        if o == nil or instanceof(o, "IsoGameCharacter") or instanceof(o, "BaseVehicle") or instanceof(o, "IsoDeadBody") then return nil end
        sq = o:getSquare()
    end
    if sq == nil then return nil end
    local _, b = HN.Places.buildingOf(sq)
    return b
end

function Watch.moved(player, item, src, dest)
    local intoYou, outOfYou = dest ~= nil and dest:isInCharacterInventory(player), src ~= nil and src:isInCharacterInventory(player)
    if intoYou == outOfYou then return end
    if intoYou and HN.YouKnow ~= nil then HN.YouKnow.took(player, item, src) end -- (v0.2.118)
    local b = houseOf(intoYou and src or dest)
    if b ~= nil then HN.Feud.youTook(player, b, item:getDisplayName(), outOfYou) end
end

if ISInventoryTransferAction ~= nil and ISInventoryTransferAction.transferItem ~= nil and not ISInventoryTransferAction.hnWrapped then
    ISInventoryTransferAction.hnWrapped = true
    local own = ISInventoryTransferAction.transferItem
    function ISInventoryTransferAction:transferItem(item, ...)
        local player, src, dest = self.character, self.srcContainer, self.destContainer
        local was = item:getContainer()
        local r = own(self, item, ...)
        if was ~= item:getContainer() and player ~= nil and HN.RT.active and instanceof(player, "IsoPlayer") then HN.tryOnce("theft.moved", Watch.moved, player, item, src, dest) end
        return r
    end
end

return Watch
