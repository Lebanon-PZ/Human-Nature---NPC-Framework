-- HN_FaceTag.lua (people-plan.md): the name of somebody dead whose name you knew, as you point at them:
-- lying there (HN_Missed, "fallen"), or on their feet again (HN_Turned). The same tag as for the living
-- (HN_NameTag), and nothing for a stranger: you don't know who that was.
--
-- Call rate: with the name tags, four times a second, when the mouse is on no survivor: one compare
-- each while nobody of ours lies dead or has turned; else a distance for each of those, and what is
-- near you is put on the screen (two game calls).
--
-- Game calls (javap, 42.23): those of HN_NameTag and HN_Missed.corpse.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_NameTag"

local HN = HumanNature
local Missed, Tag, Grudge = HN.Missed, HN.NameTag, HN.Grudge

local Face = {}
HN.FaceTag = Face
Face.R = 12          -- tiles
Face.LOW = 34        -- a body on the ground is this high on the screen

local function on(obj, mx, my, high)
    local sx, sy, size = Tag.onScreen(obj)
    local up = sy - my
    return math.abs(mx - sx) <= Tag.HALF * 1.6 * size and up >= -24 * size and up <= high * size
end
function Face.under(mx, my, player)
    local px, py, pz, key = player:getX(), player:getY(), math.floor(player:getZ()), Grudge.key(player)
    if Missed == nil or not HN.Store.ready() then return nil end
    local l = Missed.fallen()
    for i = 1, #l do
        local e = l[i]
        if e.t ~= nil and e.t[key] and e.z == pz and HN.dist2(px, py, e.x, e.y) <= Face.R * Face.R then
            local c = Missed.corpse(e)
            if c ~= nil and on(c, mx, my, Face.LOW) then return "dead" .. e.id, e.n, c, Face.LOW end
        end
    end
    if HN.Turned ~= nil then
        local z, n, id = HN.Turned.near(px, py, pz, key, Face.R, function(o) return on(o, mx, my, Tag.HIGH) end)
        if z ~= nil then return "up" .. id, n, z, Tag.HIGH end
    end
    return nil
end
Tag.moreHook = Face.under

return Face
