require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_NameTag"

local HN = HumanNature
local Missed, Tag, Grudge = HN.Missed, HN.NameTag, HN.Grudge

local Face = {}
HN.FaceTag = Face
Face.R = 12
Face.LOW = 34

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
