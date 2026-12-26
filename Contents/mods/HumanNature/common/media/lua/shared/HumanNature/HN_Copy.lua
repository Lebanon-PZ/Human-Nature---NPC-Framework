-- HN_Copy.lua (v0.3.48, bases-plan.md B13): a building that stands in the world, turned into a piece.
--
-- (Joe, 2026-12-25: "a tool that makes it so a user can copy a building in game, something they made, to
-- then turn it into a module in the game".) The other way round from HN_Module: the squares are read, each
-- object is looked up in the game's own list of what can be built (HN_Build), and what is found is the same
-- kind of piece as the ready-made ones: placed as ghosts, built one by one from real materials.
--
-- A module (raw), in the words of Joe's prefab workshop (its FORMAT.md):
--   { id, name, w, h, (job, tier, maker: HN_ModuleName)
--     steps   = { { e = the game's name, f = face, x, y, z }, ... }
--     stand   = { { x, y, z, face = "N", action = Copy.POINTS, object = what for }, ... } where people go (HN_Points)
--     sockets = { { side = "N", from, to, kind = Copy.JOINS, with = { ids } or nil: any }, ... } what joins it, where
--     bring   = { "Bed x2" }   furniture: somebody has to find it
--     left    = n }            what has no recipe, or nothing under it: left out
-- x runs east, y south, from 0 at the north-west corner. A wall on the south or east side stands on the
-- edge of the next square: y = h, x = w.
--
-- Each module is one text file, Zomboid/mod_storage/humannature/modules/<id>.txt: kept for every world, and
-- to pass along put the file in that folder (or the same text through the clipboard). It is only read line
-- by line, never run. An add-on brings its own with HN.Copy.bundle(text).
--
-- No limit on size: the squares are read some at a time (Copy.go), so a big one takes longer and nothing stops.
--
-- Joining. A side of one meets the opposite side of another where both have a socket of the same kind, at the
-- same height along the edge; "with" says which modules may. "clear": nothing may stand against it.
--
-- Call rate: on a click in the base mode. Reading: Copy.SQUARES squares a frame until done. The files once,
-- when the pieces are first looked at. Joining: while a module is in your hand, when the pointer moves on.
--
-- Game calls (javap, 42.23): IsoGridSquare.getObjects, getSpecialObjects; IsoObject.getSpriteName, getName,
-- getProperties; IsoThumpable.isCorner, isNorth; IsoSpriteGrid.getSpriteIndex; ModStorage.list, reader,
-- writer, exists, delete; vanilla ISMoveableSpriteProps.fromObject, Translator.getMoveableDisplayName.

local HN = require "HumanNature/HN_Core"
local Build = require "HumanNature/HN_Build"
local Ghost = require "HumanNature/HN_Ghost"
local Module = require "HumanNature/HN_Module"
local Base = require "HumanNature/HN_Base"

local Copy = {}
HN.Copy = Copy

Copy.SQUARES = 250           -- read a frame
Copy.R = 6                   -- a click finds a building this near
Copy.UP = 16                 -- floors looked at
Copy.SNAP = 3                -- a join is found this near to the pointer
Copy.DIR = "modules"
Copy.HEAD = "Human Nature module 1"
Copy.POINTS = { "stand", "sit", "guard", "cook", "store", "farm" }
Copy.JOINS = { "path", "wall", "clear" }
Copy.EVERY = 2000             -- a module out of a file: no wider and no deeper
Copy.mine = nil              -- { [id] = raw }
Copy.bundled = {}            -- of add-ons
Copy.n = 0                   -- goes up on every change
-- (what the game puts there by itself with a staircase: its landing and its posts)
Copy.SELF = { carpentry_02_57 = true, constructedobjects_01_86 = true, carpentry_02_94 = true, carpentry_02_95 = true }

local NEXT = { n = "e", e = "s", s = "w", w = "n", N = "E", E = "S", S = "W", W = "N" }
local OPP = { N = "S", S = "N", E = "W", W = "E" }
Copy.NEXT, Copy.OPP = NEXT, OPP
local function I(n) return string.format("%d", math.floor(n)) end
local function has(l, v) for i = 1, #l do if l[i] == v then return true end end return false end
local function spot(x, y, z) return x .. " " .. y .. " " .. z end

---------------------------------------------------------------------------
-- What is this object?
---------------------------------------------------------------------------

-- The game's list by picture: { [picture] = { { thing, f, x, y, z (which tile of it) }, ... } }. Once.
local byPic, byPicOf = nil, nil
local function pics()
    local things, list = Build.all()
    if byPicOf ~= things then
        byPic, byPicOf = {}, things
        for i = 1, #list do
            local t = list[i]
            if t.board == nil then
                for _, f in ipairs(Build.FACES) do
                    for pass = 1, 2 do
                        local face = pass == 1 and t.faces[f] or pass == 2 and t.open[f] or nil
                        for k = 1, face ~= nil and #face.tiles or 0 do
                            local q = face.tiles[k]
                            byPic[q.s] = byPic[q.s] or {}
                            byPic[q.s][#byPic[q.s] + 1] = { thing = t, f = f, x = q.x, y = q.y, z = q.z }
                        end
                    end
                end
            end
        end
    end
    return byPic
end
-- { thing, f, x, y, z }: what can be built that this is, and which tile of it. Nil: nothing.
function Copy.what(o)
    local l = pics()[o:getSpriteName() or ""]
    local called = instanceof(o, "IsoThumpable") and o:getName() or nil
    local known = called ~= nil and Build.get(called) or nil
    for i = 1, l ~= nil and #l or 0 do if known == nil or l[i].thing == known then return l[i] end end
    -- (plastered or painted: another picture, the same name)
    if known ~= nil and Build.EDGE[known.kind] and known.board == nil then
        local f = o:isNorth() and "n" or "w"
        if known.faces[f] ~= nil and #known.faces[f].tiles == 1 then return { thing = known, f = f, x = 0, y = 0, z = 0 } end
    end
    return l ~= nil and l[1] or nil
end
-- Put up by somebody, and part of a building (a fence round the yard is not).
local function built(sq)
    local l = sq:getSpecialObjects()
    for i = 0, l:size() - 1 do
        local o = l:get(i)
        if instanceof(o, "IsoThumpable") and not o:isCorner() then
            local q = Copy.what(o)
            if q ~= nil and q.thing.kind ~= "fence" then return true end
        end
    end
    return false
end

-- Found furniture: its name. Else false.
local function furniture(o)
    if ISMoveableSpriteProps == nil then return false end
    local s = HN.tryOnce("copy.furniture", ISMoveableSpriteProps.fromObject, o)
    if s == nil or not s.isMoveable then return false end
    local grid = o:getSprite():getSpriteGrid()
    if grid ~= nil and grid:getSpriteIndex(o:getSprite()) > 0 then return nil end -- (the other half of it)
    return Translator.getMoveableDisplayName(s.name or "") or s.name
end
local STAYS = { "WallN", "WallW", "WallNW", "WallNTrans", "WallWTrans", "WindowN", "WindowW", "windowN", "windowW", "doorN", "doorW", "DoorWallN", "DoorWallW", "solid", "solidtrans" }

---------------------------------------------------------------------------
-- Reading it
---------------------------------------------------------------------------

-- A box on the ground (corners, both inside), from this floor up. Or only a spot: the building there.
function Copy.begin(x1, y1, x2, y2, z)
    if x2 == nil then return { find = true, x = x1, y = y1, z = z, todo = {}, seen = {}, n = 0 } end
    return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = z, i = 0, up = 0, any = false, steps = {}, seen = {}, bring = {}, bringN = {}, left = 0, red = {} }
end
local function readOne(j, sq, x, y, z)
    local rx, ry, rz = x - j.x1, y - j.y1, z - j.z
    local inside = x <= j.x2 and y <= j.y2
    local l = sq:getObjects()
    for i = 0, l:size() - 1 do
        local o = l:get(i)
        if o:getSpriteName() ~= nil and not instanceof(o, "IsoWorldInventoryObject") and not instanceof(o, "IsoTree") and not instanceof(o, "IsoBarricade") and not (instanceof(o, "IsoThumpable") and o:isCorner()) then
            local q = Copy.what(o)
            -- (gravel, sand and earth can be laid too, and the map is full of it: on the ground only what somebody built counts)
            if q ~= nil and q.thing.kind == "floor" and rz == 0 and not instanceof(o, "IsoThumpable") then q = nil end
            if q ~= nil then
                local s = { e = q.thing.id, f = q.f, x = rx - q.x, y = ry - q.y, z = rz - q.z, thing = q.thing }
                local edge = Build.EDGE[q.thing.kind]
                local mine = inside or edge and (q.f == "w" and y <= j.y2 or q.f == "n" and x <= j.x2)
                local k = s.e .. " " .. s.f .. " " .. spot(s.x, s.y, s.z)
                if mine and s.x >= 0 and s.y >= 0 and s.z >= 0 and not j.seen[k] then
                    j.seen[k] = true
                    j.steps[#j.steps + 1] = s
                end
                if mine then j.any = true end
            elseif inside and not Copy.SELF[o:getSpriteName()] then
                local p = o:getProperties()
                local ground = p ~= nil and p:has(IsoFlagType.solidfloor)
                if not (ground and rz == 0) and p ~= nil then
                    local name = not ground and furniture(o) or false
                    if name then
                        if j.bringN[name] == nil then j.bringN[name] = 0 j.bring[#j.bring + 1] = name end
                        j.bringN[name], j.any = j.bringN[name] + 1, true
                    elseif name == false then
                        local stays = ground or rz > 0 and not p:has(IsoFlagType.vegitation) and not p:has(IsoFlagType.canBeRemoved)
                        for k = 1, not stays and #STAYS or 0 do if p:has(IsoFlagType[STAYS[k]]) then stays = true break end end
                        if stays and not p:has(IsoFlagType.vegitation) then
                            j.left, j.any = j.left + 1, true
                            if #j.red < 60 then j.red[#j.red + 1] = { x = rx, y = ry, z = rz } end
                        end
                    end
                end
            end
        end
    end
end

-- Some of it. True: done, and j.raw is the module (or nil and j.why: "none", "gone").
function Copy.go(j, many)
    local cell, n = getCell(), many or Copy.SQUARES
    if j.find then
        if j.x1 == nil and #j.todo == 0 and j.n == 0 then -- (the nearest thing built)
            for r = 0, Copy.R do for dx = -r, r do for dy = -r, r do
                if #j.todo == 0 and math.max(math.abs(dx), math.abs(dy)) == r then
                    local sq = cell:getGridSquare(j.x + dx, j.y + dy, j.z)
                    if sq ~= nil and built(sq) then j.todo[1] = { j.x + dx, j.y + dy } j.seen[(j.x + dx) .. " " .. (j.y + dy)] = true end
                end
            end end end
            if #j.todo == 0 then j.why = "none" return true end
        end
        while n > 0 and #j.todo > 0 do
            local c = table.remove(j.todo)
            n, j.n = n - 9, j.n + 1
            j.x1, j.y1, j.x2, j.y2 = math.min(j.x1 or c[1], c[1]), math.min(j.y1 or c[2], c[2]), math.max(j.x2 or c[1], c[1]), math.max(j.y2 or c[2], c[2])
            for dx = -1, 1 do for dy = -1, 1 do
                local k = (c[1] + dx) .. " " .. (c[2] + dy)
                if not j.seen[k] then
                    j.seen[k] = true
                    local sq = cell:getGridSquare(c[1] + dx, c[2] + dy, j.z)
                    if sq ~= nil and built(sq) then j.todo[#j.todo + 1] = { c[1] + dx, c[2] + dy } end
                end
            end end
        end
        if #j.todo > 0 then return false end
        local q = Copy.begin(j.x1, j.y1, j.x2, j.y2, j.z)
        j.find = nil
        for k, v in pairs(q) do j[k] = v end
        return false
    end
    local w, h = j.x2 - j.x1 + 2, j.y2 - j.y1 + 2 -- (one more: the walls on its south and east side)
    while n > 0 do
        if j.i >= w * h then
            if not j.any or j.up >= Copy.UP then break end
            j.i, j.up, j.any = 0, j.up + 1, false
        end
        local x, y = j.x1 + HN.mod(j.i, w), j.y1 + math.floor(j.i / w)
        j.i, n = j.i + 1, n - 1
        local sq = cell:getGridSquare(x, y, j.z + j.up)
        if sq ~= nil then readOne(j, sq, x, y, j.z + j.up) end
    end
    if n <= 0 then return false end
    j.raw, j.why = Copy.finish(j)
    return true
end

-- How somebody puts it up: floor by floor; the ground, the walls, the stairs and the doors, the rest.
local STAGE = { floor = 1, wall = 2, fence = 2, stairs = 3, door = 3, box = 5, other = 5, board = 6 }
function Copy.stage(s, thing)
    local k = STAGE[thing.kind] or 5
    if thing.kind == "door" and not thing.leaf then k = 2 end
    return s.z * 10 + k
end

-- What hangs in the air is left out: an upper floor begins at a staircase or on a wall, and goes on from there.
local function heldUp(steps)
    local out, lost, top = {}, 0, 0
    for i = 1, #steps do top = math.max(top, steps[i].z) end
    local walls, land = {}, {}
    for z = 0, top do
        local floors, all, ok = {}, {}, {}
        for i = 1, #steps do
            local s = steps[i]
            if s.z == z then
                all[#all + 1] = s
                if s.thing.kind == "floor" and z > 0 then floors[s.x .. " " .. s.y] = s end
            end
        end
        if z > 0 then
            local todo = {}
            for k, s in pairs(floors) do
                local a = spot(s.x, s.y, z - 1)
                if land[k .. " " .. z] or walls["n" .. a] or walls["w" .. a] or walls["n" .. spot(s.x, s.y + 1, z - 1)] or walls["w" .. spot(s.x + 1, s.y, z - 1)]
                    or land[(s.x + 1) .. " " .. s.y .. " " .. z] or land[(s.x - 1) .. " " .. s.y .. " " .. z] or land[s.x .. " " .. (s.y + 1) .. " " .. z] or land[s.x .. " " .. (s.y - 1) .. " " .. z] then ok[k] = true todo[#todo + 1] = s end
            end
            while #todo > 0 do
                local c = table.remove(todo)
                for d = 1, 4 do
                    local k = (c.x + (d == 1 and 1 or d == 2 and -1 or 0)) .. " " .. (c.y + (d == 3 and 1 or d == 4 and -1 or 0))
                    if floors[k] ~= nil and not ok[k] then ok[k] = true todo[#todo + 1] = floors[k] end
                end
            end
        end
        local function floor(x, y) return z == 0 or ok[x .. " " .. y] or land[x .. " " .. y .. " " .. z] end
        for i = 1, #all do
            local s, good = all[i], true
            if z > 0 then
                if s.thing.kind == "floor" then good = ok[s.x .. " " .. s.y] == true
                elseif Build.EDGE[s.thing.kind] then good = floor(s.x, s.y) or floor(s.f == "n" and s.x or s.x - 1, s.f == "n" and s.y - 1 or s.y) or walls[s.f .. spot(s.x, s.y, z - 1)] == true
                else good = floor(s.x, s.y) end
            end
            if good then
                out[#out + 1] = s
                if s.thing.kind == "wall" or s.thing.frame then walls[s.f .. spot(s.x, s.y, z)] = true end
                if s.thing.kind == "stairs" then -- (the game puts a landing at the top of it)
                    local f = s.thing.faces[s.f]
                    if f.w > f.h then land[(s.x - 1) .. " " .. s.y .. " " .. (z + 1)] = true else land[s.x .. " " .. (s.y - 1) .. " " .. (z + 1)] = true end
                end
            else lost = lost + 1 end
        end
    end
    return out, lost
end

-- Where the ends of its walls are and where one walks in and out: joins to begin with.
function Copy.guess(raw)
    local out, seen, east, south = {}, {}, {}, {}
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        if s.z == 0 and t ~= nil and Build.EDGE[t.kind] then (s.f == "n" and east or south)[s.x .. " " .. s.y] = true end
    end
    local function add(side, from, to, kind)
        local k = side .. from .. kind
        if not seen[k] then seen[k] = true out[#out + 1] = { side = side, from = from, to = to, kind = kind } end
    end
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        if s.z == 0 and t ~= nil and Build.EDGE[t.kind] then
            local f = t.faces[s.f]
            if t.kind == "door" then
                if s.f == "n" and s.y == 0 then add("N", s.x, s.x + f.w - 1, "path") elseif s.f == "n" and s.y == raw.h then add("S", s.x, s.x + f.w - 1, "path")
                elseif s.f == "w" and s.x == 0 then add("W", s.y, s.y + f.h - 1, "path") elseif s.f == "w" and s.x == raw.w then add("E", s.y, s.y + f.h - 1, "path") end
            elseif s.f == "n" and s.y < raw.h then -- (it runs on to the west or the east, and nothing closes it off there)
                if s.x == 0 and not south[0 .. " " .. s.y] and not south[0 .. " " .. (s.y - 1)] then add("W", s.y, s.y, "wall") end
                if s.x + f.w == raw.w and not south[raw.w .. " " .. s.y] and not south[raw.w .. " " .. (s.y - 1)] then add("E", s.y, s.y, "wall") end
            elseif s.f == "w" and s.x < raw.w then
                if s.y == 0 and not east[s.x .. " " .. 0] and not east[(s.x - 1) .. " " .. 0] then add("N", s.x, s.x, "wall") end
                if s.y + f.h == raw.h and not east[s.x .. " " .. raw.h] and not east[(s.x - 1) .. " " .. raw.h] then add("S", s.x, s.x, "wall") end
            end
        end
    end
    return out
end

-- What is marked in a base there comes along (HN_Base parts).
local PART = { post = "guard", store = "store", stand = "stand", sit = "sit", cook = "cook" }
local function marked(j)
    local out = {}
    local _, base = nil, nil
    for _, b in pairs(Base.all()) do
        for i = 1, b.parts ~= nil and #b.parts or 0 do
            local p = b.parts[i]
            local z = p.z - j.z
            if z >= 0 and z <= j.up and PART[p.k] ~= nil and p.x >= j.x1 and p.x <= j.x2 and p.y >= j.y1 and p.y <= j.y2 then
                out[#out + 1] = { x = p.x - j.x1, y = p.y - j.y1, z = z, face = p.f, action = PART[p.k], object = p.s }
            elseif z >= 0 and p.k == "garden" then
                for x = math.max(p.x, j.x1), math.min(p.x2, j.x2) do for y = math.max(p.y, j.y1), math.min(p.y2, j.y2) do out[#out + 1] = { x = x - j.x1, y = y - j.y1, z = z, action = "farm" } end end
            end
        end
    end
    return out
end

function Copy.finish(j)
    if #j.steps == 0 then return nil, "none" end
    local steps, lost = heldUp(j.steps)
    -- boards over its own windows and doors
    for i = 1, #steps do
        local s = steps[i]
        if (s.thing.leaf or string.find(string.lower(s.e), "window", 1, true) ~= nil) and (s.f == "n" or s.f == "w") then
            local sq = getCell():getGridSquare(j.x1 + s.x, j.y1 + s.y, j.z + s.z)
            local e = sq ~= nil and Build.opening(sq, s.f) or nil
            local n = e ~= nil and Build.boards(e) or 0
            local id = n >= 4 and "HN_Boards4" or n >= 2 and "HN_Boards2" or nil
            if id ~= nil and Build.get(id) ~= nil then steps[#steps + 1] = { e = id, f = s.f, x = s.x, y = s.y, z = s.z, thing = Build.get(id) } end
        end
    end
    local raw = { name = "", steps = {}, stand = marked(j), sockets = {}, bring = {}, left = j.left + lost }
    -- (only as much ground as it takes, however wide it was marked)
    local x1, y1, x2, y2 = nil, nil, nil, nil
    local function take(x, y, w, h) x1, y1, x2, y2 = math.min(x1 or x, x), math.min(y1 or y, y), math.max(x2 or x + w, x + w), math.max(y2 or y + h, y + h) end
    for i = 1, #steps do
        local s = steps[i]
        local f, edge = s.thing.faces[s.f], Build.EDGE[s.thing.kind]
        take(s.x, s.y, edge and s.f == "w" and 0 or f.w, edge and s.f == "n" and 0 or f.h)
    end
    for i = 1, #raw.stand do take(raw.stand[i].x, raw.stand[i].y, 1, 1) end
    raw.w, raw.h = math.max(1, x2 - x1), math.max(1, y2 - y1)
    table.sort(steps, function(a, b)
        local p, q = Copy.stage(a, a.thing), Copy.stage(b, b.thing)
        if p ~= q then return p < q end
        if a.y ~= b.y then return a.y < b.y end
        if a.x ~= b.x then return a.x < b.x end
        if a.f ~= b.f then return a.f < b.f end
        return a.e < b.e
    end)
    for i = 1, #steps do local s = steps[i] raw.steps[i] = { e = s.e, f = s.f, x = s.x - x1, y = s.y - y1, z = s.z } end
    for i = 1, #raw.stand do local p = raw.stand[i] p.x, p.y = p.x - x1, p.y - y1 end
    for i = 1, #j.bring do local n = j.bringN[j.bring[i]] raw.bring[i] = j.bring[i] .. (n > 1 and " x" .. I(n) or "") end
    raw.sockets = Copy.guess(raw)
    j.atX, j.atY = j.x1 + x1, j.y1 + y1
    for i = 1, #j.red do j.red[i].x, j.red[i].y = j.red[i].x + j.x1, j.red[i].y + j.y1 j.red[i].z = j.red[i].z + j.z end
    return raw, nil
end

---------------------------------------------------------------------------
-- Turning it
---------------------------------------------------------------------------

-- A quarter to the right. Nil: something of it does not go that way (stairs go up to the north or the west).
function Copy.turn(raw)
    local out = { id = raw.id, name = raw.name, w = raw.h, h = raw.w, steps = {}, stand = {}, sockets = {}, bring = raw.bring, left = raw.left }
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        if t ~= nil then
            local g, face = t.faces, t.faces[s.f]
            if face == nil then return nil end
            local nx, ny, f = raw.h - s.y - face.h, s.x, nil
            local function fits(k) return k ~= nil and g[k] ~= nil and g[k].w == face.h and g[k].h == face.w end
            if g.n ~= nil and g.w ~= nil and g.s == nil and g.e == nil and (s.f == "n" or s.f == "w") then -- (it stands on an edge)
                f = s.f == "n" and "w" or "n"
                if s.f == "n" then nx = nx + 1 end
                if not fits(f) then return nil end
            elseif fits(NEXT[s.f]) then f = NEXT[s.f]
            elseif t.kind == "stairs" then return nil
            else
                if fits(NEXT[NEXT[NEXT[s.f] or ""] or ""]) then f = NEXT[NEXT[NEXT[s.f]]] end
                for _, k in ipairs(Build.FACES) do if f == nil and fits(k) then f = k end end
                if f == nil then return nil end
            end
            out.steps[#out.steps + 1] = { e = s.e, f = f, x = nx, y = ny, z = s.z }
        end
    end
    for i = 1, #raw.stand do local p = raw.stand[i] out.stand[i] = { x = raw.h - 1 - p.y, y = p.x, z = p.z, face = p.face ~= nil and NEXT[p.face] or nil, action = p.action, object = p.object } end
    for i = 1, #raw.sockets do
        local q = raw.sockets[i]
        local a, b = q.from, q.to
        if q.side == "E" or q.side == "W" then a, b = raw.h - 1 - q.to, raw.h - 1 - q.from end
        out.sockets[i] = { side = NEXT[q.side], from = a, to = b, kind = q.kind, with = q.with }
    end
    return out
end

-- Ready to be placed, as HN_Module has them.
local function piece(raw)
    local out = { id = raw.id, name = raw.name, w = raw.w, h = raw.h, steps = {}, bring = raw.bring, left = raw.left, skill = {}, need = {}, order = {}, stand = {}, sockets = raw.sockets }
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        if t ~= nil and t.faces[s.f] ~= nil then
            out.steps[#out.steps + 1] = { thing = t, f = s.f, x = s.x, y = s.y, z = s.z, o = Copy.stage(s, t) }
            Module.tally(out, t)
        else out.left = out.left + 1 end
    end
    for i = 1, #raw.stand do local p = raw.stand[i] out.stand[i] = { p.x, p.y, p.action, z = p.z, face = p.face, object = p.object } end
    return out
end
function Copy.make(raw)
    local ready = HN.ModuleName ~= nil and HN.ModuleName.ready(raw)
    local m = { job = ready and raw.job or nil, tier = ready and raw.tier or nil, key = raw.id or "draft", name = raw.name, type = "mine", mine = true, raw = raw, faces = {}, turns = {} }
    local r = raw
    for i = 1, 4 do
        local f = Module.FACES[i]
        if r ~= nil then
            local p = piece(r)
            if #p.steps > 0 then m.faces[f], m.turns[#m.turns + 1] = p, f end
            r = Copy.turn(r)
        end
    end
    -- (it may stop at a side it can't face, and go on from the other end)
    if #m.turns > 0 and #m.turns < 4 then
        for i = 2, 4 do
            if m.faces[Module.FACES[i]] == nil then
                local q = Copy.other(raw, i - 1)
                if q ~= nil then m.faces[Module.FACES[i]] = piece(q) m.turns[#m.turns + 1] = Module.FACES[i] end
            end
        end
    end
    return #m.turns > 0 and Module.done(m) or nil
end
-- Turned so many quarters at once: where the quarters between don't work. (A staircase to the north and one
-- to the west are a quarter to the left of each other: three to the right.)
function Copy.other(raw, quarters)
    if quarters ~= 3 then return nil end
    -- three to the right = one to the left: each thing the other way round, tried by hand
    local out = { id = raw.id, name = raw.name, w = raw.h, h = raw.w, steps = {}, stand = {}, sockets = {}, bring = raw.bring, left = raw.left }
    local BACK = { n = "w", w = "s", s = "e", e = "n", N = "W", W = "S", S = "E", E = "N" }
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        if t ~= nil then
            local g, face = t.faces, t.faces[s.f]
            if face == nil then return nil end
            local nx, ny, f = s.y, raw.w - s.x - face.w, nil
            local function fits(k) return k ~= nil and g[k] ~= nil and g[k].w == face.h and g[k].h == face.w end
            if g.n ~= nil and g.w ~= nil and g.s == nil and g.e == nil and (s.f == "n" or s.f == "w") then
                f = s.f == "n" and "w" or "n"
                if s.f == "w" then ny = ny + 1 end
                if not fits(f) then return nil end
            elseif fits(BACK[s.f]) then f = BACK[s.f]
            elseif t.kind == "stairs" then return nil
            else
                for _, k in ipairs(Build.FACES) do if f == nil and fits(k) then f = k end end
                if f == nil then return nil end
            end
            out.steps[#out.steps + 1] = { e = s.e, f = f, x = nx, y = ny, z = s.z }
        end
    end
    for i = 1, #raw.stand do local p = raw.stand[i] out.stand[i] = { x = p.y, y = raw.w - 1 - p.x, z = p.z, face = p.face ~= nil and BACK[p.face] or nil, action = p.action, object = p.object } end
    for i = 1, #raw.sockets do
        local q = raw.sockets[i]
        local a, b = q.from, q.to
        if q.side == "N" or q.side == "S" then a, b = raw.w - 1 - q.to, raw.w - 1 - q.from end
        out.sockets[i] = { side = BACK[q.side], from = a, to = b, kind = q.kind, with = q.with }
    end
    return out
end

---------------------------------------------------------------------------
-- As a text, and as a file
---------------------------------------------------------------------------

function Copy.write(raw)
    local l = { Copy.HEAD, "id = " .. raw.id, "name = " .. raw.name, "width = " .. I(raw.w), "height = " .. I(raw.h) }
    if raw.job ~= nil then l[#l + 1] = "job = " .. raw.job end -- (HN_ModuleName)
    if raw.tier ~= nil then l[#l + 1] = "tier = " .. I(raw.tier) end
    if raw.maker ~= nil then l[#l + 1] = "maker = " .. raw.maker end
    local now, line = nil, nil
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        if now ~= s.e .. " " .. s.f or string.len(line) > 200 then
            if line ~= nil then l[#l + 1] = line end
            now = s.e .. " " .. s.f
            line = "build = " .. now
        end
        line = line .. " " .. I(s.x) .. "," .. I(s.y) .. "," .. I(s.z)
    end
    if line ~= nil then l[#l + 1] = line end
    for i = 1, #raw.stand do local p = raw.stand[i] l[#l + 1] = "stand = " .. I(p.x) .. "," .. I(p.y) .. "," .. I(p.z) .. " " .. (p.face or "-") .. " " .. p.action .. (p.object ~= nil and " " .. p.object or "") end
    for i = 1, #raw.sockets do local q = raw.sockets[i] l[#l + 1] = "socket = " .. q.side .. " " .. I(q.from) .. "-" .. I(q.to) .. " " .. q.kind .. (q.with ~= nil and " only " .. table.concat(q.with, " ") or "") end
    for i = 1, #raw.bring do l[#l + 1] = "carry = " .. raw.bring[i] end
    l[#l + 1] = "left = " .. I(raw.left)
    return table.concat(l, "\n") .. "\n"
end
-- Out of a text, or nil. Everything in it is checked: it may come from anywhere.
function Copy.parse(text)
    if type(text) ~= "string" or string.find(text, Copy.HEAD, 1, true) == nil then return nil end
    local raw = { steps = {}, stand = {}, sockets = {}, bring = {}, left = 0 }
    local function num(v) v = tonumber(v) return v ~= nil and v >= 0 and v <= Copy.EVERY and math.floor(v) or nil end
    for line in string.gmatch(text, "[^\r\n]+") do
        local k, v = string.match(line, "^%s*(%a+) = (.-)%s*$")
        if k == "id" then raw.id = string.match(v, "^[%w_]+$") if raw.id ~= nil and string.len(raw.id) > 60 then raw.id = nil end
        elseif k == "name" then raw.name = Copy.clean(v)
        elseif k == "width" then raw.w = num(v)
        elseif k == "height" then raw.h = num(v)
        elseif k == "job" then raw.job = string.match(v, "^%l+$")
        elseif k == "tier" then raw.tier = tonumber(string.match(v, "^%d$"))
        elseif k == "maker" then raw.maker = string.match(v, "^[%l%d]+$")
        elseif k == "left" then raw.left = num(v) or 0
        elseif k == "carry" and #raw.bring < 40 then raw.bring[#raw.bring + 1] = Copy.clean(v)
        elseif k == "build" then
            local e, f, rest = string.match(v, "^(%S+) (%l+) (.+)$")
            if e ~= nil and has(Build.FACES, f) then
                for x, y, z in string.gmatch(rest, "(%d+),(%d+),(%d+)") do
                    x, y, z = num(x), num(y), num(z)
                    if x ~= nil and y ~= nil and z ~= nil and z <= Copy.UP then raw.steps[#raw.steps + 1] = { e = e, f = f, x = x, y = y, z = z } end
                end
            end
        elseif k == "stand" then
            local x, y, z, f, a, o = string.match(v, "^(%d+),(%d+),(%d+) (%S) (%l+) ?(%l*)$")
            x, y, z = num(x), num(y), num(z)
            if x ~= nil and y ~= nil and z ~= nil and has(Copy.POINTS, a) then raw.stand[#raw.stand + 1] = { x = x, y = y, z = z, face = NEXT[f] ~= nil and f or nil, action = a, object = o ~= "" and o or nil } end
        elseif k == "socket" then
            local side, a, b, kind, only = string.match(v, "^([NESW]) (%d+)%-(%d+) (%l+)(.*)$")
            a, b = num(a), num(b)
            if a ~= nil and b ~= nil and a <= b and has(Copy.JOINS, kind) then
                local with = nil
                if string.find(only, "^ only") ~= nil then with = {} for id in string.gmatch(string.sub(only, 6), "[%w_]+") do with[#with + 1] = id end end
                raw.sockets[#raw.sockets + 1] = { side = side, from = a, to = b, kind = kind, with = with }
            end
        end
    end
    if raw.id == nil or raw.name == nil or raw.name == "" or (raw.w or 0) < 1 or (raw.h or 0) < 1 or #raw.steps == 0 then return nil end
    return raw
end
function Copy.clean(s) return (string.gsub(string.sub(string.gsub(string.gsub(tostring(s), "%c", " "), "^%s+", ""), 1, 40), "%s+$", "")) end

local function file(id) return Copy.DIR .. "/" .. id .. ".txt" end
Copy.file = file
local function readFile(name)
    local r = getModStorage():reader(Copy.DIR .. "/" .. name)
    if r == nil then return nil end
    local l, line = {}, r:readLine()
    while line ~= nil and #l < 20000 do l[#l + 1] = line line = r:readLine() end
    r:close()
    return table.concat(l, "\n")
end
-- All of yours, by id. The files are read once; again: from anew (a file was put in while you play).
function Copy.all(again)
    if Copy.mine ~= nil and not again then return Copy.mine end
    Copy.mine = {}
    if getModStorage ~= nil then HN.tryOnce("copy.files", function()
        local names, bad = getModStorage():list(Copy.DIR), 0
        for i = 0, names:size() - 1 do
            local name = names:get(i)
            if string.find(name, "%.txt$") ~= nil then
                local ok, raw = pcall(function() return Copy.parse(readFile(name)) end)
                if ok and raw ~= nil then raw.from = name Copy.mine[raw.id] = raw else bad = bad + 1 HN.log("not a module, or a broken one: " .. name) end
            end
        end
    end) end
    -- (those that come with the mod)
    local made = HN.tryOnce("copy.made", require, "HumanNature/HN_MadeModules") or {}
    for i = 1, #made do local raw = Copy.parse(made[i]) if raw ~= nil then raw.fixed = true Copy.bundled[raw.id] = Copy.bundled[raw.id] or raw else HN.log("a module that comes with the mod can't be read: " .. i) end end
    for id, raw in pairs(Copy.bundled) do if Copy.mine[id] == nil then Copy.mine[id] = raw end end
    Copy.n, Copy.made = Copy.n + 1, nil
    return Copy.mine
end
-- For add-ons: a module of theirs, as its text.
function Copy.bundle(text)
    local raw = Copy.parse(text)
    if raw == nil then return nil end
    raw.fixed = true
    Copy.bundled[raw.id] = raw
    if Copy.mine ~= nil then Copy.mine[raw.id] = raw Copy.n, Copy.made = Copy.n + 1, nil end
    return raw.id
end
-- Keep it: under this name, in its own file. Its id.
function Copy.save(raw, name)
    raw.name = Copy.clean(name or raw.name)
    if raw.name == "" then raw.name = "Module" end
    if raw.id == nil then
        local s, k = string.sub(string.gsub(string.gsub(string.lower(raw.name), "[^%w]+", "_"), "^_", ""), 1, 24), "" -- (letters and figures only: it is a file's name too)
        s = string.gsub(s, "_$", "")
        for _ = 1, 5 do local r = ZombRand(36) + 1 k = k .. string.sub("0123456789abcdefghijklmnopqrstuvwxyz", r, r) end
        raw.id = (s == "" and "module" or s) .. "_" .. k -- (two people's cabins stay two)
    end
    -- (v0.3.49: ready for survivors: then its id says what it is)
    local N = HN.ModuleName
    if N ~= nil and raw.job ~= nil then
        if raw.tier == nil then raw.tier = N.tier(raw) end
        local id = N.make(raw)
        if id ~= nil and id ~= raw.id and #N.check(raw) == 0 then
            local was = raw.id
            if Copy.all()[was] ~= nil then Copy.drop(was) end
            raw.id, raw.from = id, nil
            N.moved(was, id)
        end
    end
    Copy.all()[raw.id] = raw
    Copy.n, Copy.made = Copy.n + 1, nil
    Copy.file2(raw)
    HN.log("a module kept: " .. raw.name .. ", " .. #raw.steps .. " things, " .. file(raw.id))
    return raw.id
end
function Copy.file2(raw)
    if getModStorage ~= nil then HN.tryOnce("copy.save", function()
        local w = getModStorage():writer(raw.from ~= nil and Copy.DIR .. "/" .. raw.from or file(raw.id))
        w:write(Copy.write(raw))
        w:close()
    end) end
end
function Copy.drop(id)
    local raw = Copy.all()[id]
    if raw == nil or raw.fixed then return false end
    Copy.mine[id] = nil
    Copy.n, Copy.made = Copy.n + 1, nil
    if getModStorage ~= nil then HN.tryOnce("copy.drop", function() getModStorage():delete(raw.from ~= nil and Copy.DIR .. "/" .. raw.from or file(id)) end) end
    return true
end
-- Deep enough: changed, and not kept yet.
function Copy.twin(raw) local r = Copy.parse(Copy.write(raw)) if r ~= nil then r.from = raw.from end return r end

-- For HN_Module.all: yours, by name.
function Module.own()
    local all = Copy.all()
    if Copy.made ~= nil and Copy.madeOf == Build.things and Build.things ~= nil then return Copy.made, Copy.n end
    local out = {}
    for id, raw in pairs(all) do
        local ok, m = pcall(Copy.make, raw)
        if ok and m ~= nil then out[#out + 1] = m elseif not ok then HN.log("module " .. id .. ": " .. tostring(m)) end
    end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
    Copy.made, Copy.madeOf = out, Build.things
    return out, Copy.n
end

---------------------------------------------------------------------------
-- What joins what
---------------------------------------------------------------------------

function Copy.may(socket, key) return socket.with == nil or has(socket.with, key) end
local function cross(a1, a2, b1, b2) return a1 <= b2 and b1 <= a2 end

-- The modules that were placed in this base and are still there: { { m, p (the piece as it was turned), at }, ... }.
function Copy.placed(base)
    local out = {}
    for i = base.mods ~= nil and #base.mods or 0, 1, -1 do
        local q = base.mods[i]
        local m = Module.find(q.k)
        local p = m ~= nil and m.faces[q.t] or nil
        if p ~= nil then
            local alive = Ghost.set(q.g)
            for k = 1, alive and 0 or math.min(12, #p.steps) do
                local s = p.steps[k]
                if not alive and (getCell():getGridSquare(q.x + s.x, q.y + s.y, q.z) == nil or Build.stands(s.thing.id, s.f, q.x + s.x, q.y + s.y, q.z + s.z) ~= nil) then alive = true end
            end
            if alive then out[#out + 1] = { m = m, p = p, at = q } elseif q.pts == nil then table.remove(base.mods, i) end
        end
    end
    return out
end
-- Where this one joins one that is there, nearest to (x, y): x, y, the other. Nil: nowhere near.
function Copy.join(list, m, p, x, y, z)
    local bx, by, bd, bo = nil, nil, Copy.SNAP * Copy.SNAP + 0.1, nil
    for i = 1, #list do
        local o = list[i]
        for j = 1, o.at.z == z and o.p.sockets ~= nil and p.sockets ~= nil and #o.p.sockets or 0 do
            local a = o.p.sockets[j]
            for k = 1, a.kind ~= "clear" and Copy.may(a, m.key) and #p.sockets or 0 do
                local b = p.sockets[k]
                if b.kind == a.kind and b.side == OPP[a.side] and Copy.may(b, o.m.key) then
                    local px, py = o.at.x + a.from - b.from, o.at.y + a.from - b.from
                    if a.side == "E" then px = o.at.x + o.p.w elseif a.side == "W" then px = o.at.x - p.w elseif a.side == "S" then py = o.at.y + o.p.h else py = o.at.y - p.h end
                    local d = HN.dist2(x, y, px, py)
                    if d < bd and Copy.refuse(list, m, p, px, py, z) == nil then bx, by, bd, bo = px, py, d, o end
                end
            end
        end
    end
    return bx, by, bo
end
-- May it stand here, by the rules of those beside it and its own? Nil: yes. "clear": that side is to stay clear;
-- "nojoin": these two are not to be joined there.
function Copy.refuse(list, m, p, x, y, z)
    for i = 1, #list do
        local o = list[i]
        local ax, ay, aw, ah = o.at.x, o.at.y, o.p.w, o.p.h
        local side, a1, a2 = nil, nil, nil -- (which side of the other it lies against, and where along it)
        if o.at.z == z then
            local across, along = cross(ay, ay + ah - 1, y, y + p.h - 1), cross(ax, ax + aw - 1, x, x + p.w - 1)
            if across and x == ax + aw then side = "E" elseif across and x + p.w == ax then side = "W"
            elseif along and y == ay + ah then side = "S" elseif along and y + p.h == ay then side = "N" end
            if side == "E" or side == "W" then a1, a2 = math.max(ay, y), math.min(ay + ah, y + p.h) - 1 elseif side ~= nil then a1, a2 = math.max(ax, x), math.min(ax + aw, x + p.w) - 1 end
        end
        for pass = 1, side ~= nil and 2 or 0 do
            local l, s, key = pass == 1 and o.p.sockets or pass == 2 and p.sockets or {}, pass == 1 and side or OPP[side], pass == 1 and m.key or o.m.key
            local from = (side == "E" or side == "W") and (pass == 1 and ay or y) or (pass == 1 and ax or x)
            for k = 1, #l do
                if l[k].side == s and cross(l[k].from + from, l[k].to + from, a1, a2) then
                    if l[k].kind == "clear" then return "clear" end
                    if not Copy.may(l[k], key) then return "nojoin" end
                end
            end
        end
    end
    return nil
end

return Copy
