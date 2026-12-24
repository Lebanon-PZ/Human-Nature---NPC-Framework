-- HN_SignWheel.lua (v0.2.111, interaction-plan.md P4): the game's emote wheel, listened to.
--
-- The wheel is the game's and stays as it is. Its one function that plays a sign is wrapped: the
-- game's own runs first, then HN_Signs is told which it was (by the wheel's name for it, before
-- the game picks one of two or three clips). The shout is not told from here: it is a noise,
-- and is heard (HN_Sound).
--
-- Call rate: once per sign you make.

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
