local HN = require "HumanNature/HN_Core"

local Solid = {}
HN.Solid = Solid

Solid.KEEP_MS = 12000
Solid.MOST = 12000
Solid.POSTS = { "lighting_outdoor_" }
Solid.SPORTS = { recreational_sports_01_21 = true, recreational_sports_01_19 = true, recreational_sports_01_32 = true }
Solid.count = { read = 0, kept = 0 }

local cache, held = {}, 0
local floor = math.floor

function Solid.read(sq)
    if sq == nil then return "block", false, false end
    local kind = nil
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local name = o:getSpriteName()
        if name ~= nil and (string.find(name, "lighting_outdoor_", 1, true) ~= nil or Solid.SPORTS[name]) then
            local p = o:getProperties()
            if p == nil or not p:has("MoveType") or p:get("MoveType") ~= "WallObject" then kind = "post" end
        end
        if kind == nil and o.getProperties ~= nil then
            local p = o:getProperties()
            if p ~= nil and p:has("HitByCar") then kind = "post" end
        end
    end
    if kind == nil and (sq:HasTree() or sq:has(IsoObjectType.tree)) then kind = "post" end
    local props = sq:getProperties()
    if kind == nil then
        if not sq:isFree(false) or not sq:TreatAsSolidFloor() or sq:isWaterSquare() then kind = "block" end
        if kind == nil and (sq:has(IsoFlagType.solid) or sq:has(IsoFlagType.solidtrans) or sq:has(IsoFlagType.blocksight) or sq:HasStairs() or sq:has("PhysicsShape")
            or sq:has("PhysicsMesh")) then kind = "block" end
        if kind == nil then
            local sp = sq:getSpecialObjects()
            for i = 0, sp:size() - 1 do
                local o = sp:get(i)
                if instanceof(o, "IsoThumpable") and o:isBlockAllTheSquare() then kind = "block" end
            end
        end
        if kind == nil and sq:has(IsoObjectType.isMoveAbleObject) then kind = "post" end
    end
    local w = sq:has(IsoFlagType.collideW) or sq:has(IsoFlagType.windowW) or sq:has(IsoFlagType.DoorWallW) or sq:has(IsoFlagType.HoppableW)
    local n = sq:has(IsoFlagType.collideN) or sq:has(IsoFlagType.windowN) or sq:has(IsoFlagType.DoorWallN) or sq:has(IsoFlagType.HoppableN)
    if props ~= nil and sq:has("PhysicsShape") then
        local shape = props:get("PhysicsShape")
        if shape == "WallW" then w = true elseif shape == "WallN" then n = true end
    end
    local f = sq:getFloor()
    local name = f ~= nil and f:getSpriteName() or nil
    return kind, w == true, n == true, sq:has("CarSlowFactor") == true or sq:hasBush() == true, name ~= nil and string.find(name, "street", 1, true) ~= nil
end

Solid.t = nil
function Solid.at(x, y, z)
    x, y, z = floor(x), floor(y), z or 0
    local k = (z + 8) * 100000000000 + x * 100000 + y
    local now = Solid.t or getTimestampMs()
    local e = cache[k]
    if e ~= nil and now - e[4] < Solid.KEEP_MS then
        Solid.count.kept = Solid.count.kept + 1
        return e[1] or nil, e[2], e[3], e[5], e[6]
    end
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then
        if e ~= nil then cache[k], held = nil, held - 1 end
        return "block", false, false, false, false
    end
    if held > Solid.MOST then cache, held, e = {}, 0, nil end
    local kind, w, n, slow, road = Solid.read(sq)
    if e == nil then held = held + 1 end
    cache[k] = { kind or false, w, n, now, slow == true, road == true }
    Solid.count.read = Solid.count.read + 1
    return kind, w, n, slow == true, road == true
end

function Solid.wall(ax, ay, bx, by, z)
    if ax ~= bx and ay ~= by then
        return Solid.wall(ax, ay, bx, ay, z) or Solid.wall(bx, ay, bx, by, z) or Solid.wall(ax, ay, ax, by, z) or Solid.wall(ax, by, bx, by, z)
    end
    if ax ~= bx then
        local _, w = Solid.at(math.max(ax, bx), ay, z)
        return w
    elseif ay ~= by then
        local _, _, n = Solid.at(ax, math.max(ay, by), z)
        return n
    end
    return false
end

function Solid.reset() cache, held = {}, 0 end

return Solid
