-- HN_YouKnow.lua (v0.2.118, dialogue-plan.md D6): what you have seen yourself, so that you can
-- tell somebody of it.
--
-- "There's water north of here" is only offered when you know of some. You do when you have been
-- there: a tap or a bed in a room you stood in, a cupboard you took food out of and left some in,
-- the dead you saw. Nothing is told you by this that you have not seen.
--
-- Kept with your character (their mod data): the last YK.KEEP of each kind. The dead: only for
-- YK.DEAD_MIN game minutes, and not saved.
--
-- Call rate: YK.step every 2 s (with the talk job): the list the game keeps of who you see now,
-- and in a room you have just come into YK.SQUARES squares of it a time, till it is through.
-- Food: once per thing you take out of a cupboard (HN_TheftWatch).
-- Game calls (javap, 42.23): IsoPlayer.getSpottedList, IsoGridSquare.getRoom, IsoRoom.getSquares.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local Places, Word = HN.Places, HN.Word

local YK = {}
HN.YouKnow = YK

YK.EVERY_MS = 2000
YK.KEEP = 6
YK.DEAD_MIN = 360
YK.DEAD_R = 15
YK.SQUARES = 25
YK.dead = {}
YK.room, YK.at, YK.next = nil, 0, 0

function YK.mine(player)
    local md = player:getModData()
    md.HumanNatureKnows = md.HumanNatureKnows or { water = {}, food = {}, bed = {} }
    return md.HumanNatureKnows
end
function YK.learn(player, kind, x, y, z, b)
    local l = YK.mine(player)[kind]
    for i = 1, #l do
        local e = l[i]
        if e.x == x and e.y == y and e.z == z then e.at = Places.now() return e end
    end
    -- (one of a kind in a house is enough)
    for i = 1, #l do if b ~= nil and l[i].b == b then return l[i] end end
    local e = { x = x, y = y, z = z, b = b, at = Places.now() }
    l[#l + 1] = e
    if #l > YK.KEEP then table.remove(l, 1) end
    return e
end
function YK.unlearn(player, kind, x, y, z)
    local l = YK.mine(player)[kind]
    for i = #l, 1, -1 do if l[i].x == x and l[i].y == y and l[i].z == z then table.remove(l, i) end end
end

function YK.see(x, y, z, now)
    for i = 1, #YK.dead do
        local e = YK.dead[i]
        if e.z == z and HN.dist2(e.x, e.y, x, y) <= YK.DEAD_R * YK.DEAD_R then
            if e.at == now then e.n = e.n + 1 else e.n, e.at = 1, now end
            e.x, e.y = x, y
            return
        end
    end
    YK.dead[#YK.dead + 1] = { x = x, y = y, z = z, n = 1, at = now }
    if #YK.dead > YK.KEEP then table.remove(YK.dead, 1) end
end

function YK.look(player)
    local now = Places.now()
    local list = player:getSpottedList()
    for i = 0, list:size() - 1 do
        local o = list:get(i)
        if o ~= nil and instanceof(o, "IsoZombie") and not o:isDead() and HN.RT.idOf(o) == nil then YK.see(math.floor(o:getX()), math.floor(o:getY()), math.floor(o:getZ()), now) end
    end
    local sq = player:getCurrentSquare()
    local room = sq ~= nil and sq:getRoom() or nil
    if room ~= YK.room then YK.room, YK.at = room, 0 end
    if room == nil then return end
    local squares = room:getSquares()
    local n = squares:size()
    if YK.at >= n then return end
    local _, b = Places.buildingOf(sq)
    for i = YK.at, math.min(n, YK.at + YK.SQUARES) - 1 do
        local s = squares:get(i)
        for _, k in ipairs({ "water", "bed" }) do
            if Places.onSquare(s, k) ~= nil then YK.learn(player, k, s:getX(), s:getY(), s:getZ(), b) end
        end
    end
    YK.at = YK.at + YK.SQUARES
end
function YK.step(now)
    if now < YK.next and YK.next - now <= YK.EVERY_MS then return end
    YK.next = now + YK.EVERY_MS
    local player = getSpecificPlayer(0)
    if player ~= nil and not player:isDead() then HN.tryOnce("youknow.look", YK.look, player) end
end
-- You took something out of this: is there food left in it?
function YK.took(player, item, src)
    if not instanceof(item, "Food") then return end
    local o = src:getParent()
    if o == nil or instanceof(o, "IsoGameCharacter") or instanceof(o, "BaseVehicle") or o:getSquare() == nil then return end
    local s = o:getSquare()
    if Places.hasFood(o) then
        local _, b = Places.buildingOf(s)
        YK.learn(player, "food", s:getX(), s:getY(), s:getZ(), b)
    else YK.unlearn(player, "food", s:getX(), s:getY(), s:getZ()) end
end

-- The nearest of a kind that you know of (the dead: where most of them were).
Word.yours = function(kind)
    local player = getSpecificPlayer(0)
    if player == nil then return nil end
    if kind == "dead" then
        local now, best = Places.now(), nil
        for i = 1, #YK.dead do local e = YK.dead[i] if now - e.at <= YK.DEAD_MIN and (best == nil or e.n > best.n) then best = e end end
        return best
    end
    local best, bestD = nil, nil
    local l = YK.mine(player)[kind] or {}
    for i = 1, #l do
        local d = HN.dist2(l[i].x, l[i].y, player:getX(), player:getY())
        if bestD == nil or d < bestD then best, bestD = l[i], d end
    end
    return best
end

---------------------------------------------------------------------------
-- A mark on your map, where they told you of something (Joe's choice 9: words, and a mark)
---------------------------------------------------------------------------

YK.MARK = { water = "Circle", food = "KnifeFork", bed = "Bed", dead = "FaceDead" }
function YK.mark(kind, x, y)
    local map = ISWorldMap_instance
    if map == nil then
        -- (it is made the first time you open it: till then the marks wait)
        YK.waiting = YK.waiting or {}
        YK.waiting[#YK.waiting + 1] = { kind = kind, x = x, y = y }
        return "waits"
    end
    local s = map.mapAPI:getSymbolsAPI():addTexture(YK.MARK[kind] or "X", x, y)
    s:setRGBA(0.89, 0.44, 0.17, 1)
    s:setAnchor(0.5, 0.5)
    s:setScale(ISMap ~= nil and ISMap.SCALE or 0.666)
    return "marked"
end
HN.Word.markHook = function(kind, x, y) return HN.tryOnce("youknow.mark", YK.mark, kind, x, y) end
if ISWorldMap ~= nil and ISWorldMap.ShowWorldMap ~= nil and not ISWorldMap.hnMarks then
    ISWorldMap.hnMarks = true
    local own = ISWorldMap.ShowWorldMap
    ISWorldMap.ShowWorldMap = function(...)
        local r = own(...)
        local l = YK.waiting
        if l ~= nil and ISWorldMap_instance ~= nil then
            YK.waiting = nil
            for i = 1, #l do HN.tryOnce("youknow.mark", YK.mark, l[i].kind, l[i].x, l[i].y) end
        end
        return r
    end
end

Events.OnGameStart.Add(function() YK.dead, YK.room, YK.at, YK.next, YK.waiting = {}, nil, 0, 0, nil end)

return YK
