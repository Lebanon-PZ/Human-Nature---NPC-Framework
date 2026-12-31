require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "ISUI/ISEmoteRadialMenu"

local HN = HumanNature
if ISEmoteRadialMenu ~= nil and ISEmoteRadialMenu.emote ~= nil and not ISEmoteRadialMenu.hnWrapped then
    local own = ISEmoteRadialMenu.emote
    ISEmoteRadialMenu.hnWrapped = true
    function ISEmoteRadialMenu:emote(sign)
        own(self, sign)
        HN.tryOnce("signs.wheel", HN.Signs.fromPlayer, self.character, sign)
    end
end
