-- HN_Base.lua (v0.3.10, bases-plan.md B1): a base of your own.
--
-- (Joe, 2026-12-25: "base claiming (like jeems extension, I want a ui like it)".) This file knows
-- what a base is and says yes or no; the window and the drawing are HN_BaseUI.
--
-- A base is a name, its grounds (rectangles) and the houses that stand in them. It takes in all
-- floors. It joins what was there: a house in your base is your base for the people who go with
-- you or live with you (Feud.yourBase), without them having seen you there for hours.
--
-- Saved: Store.houses("base")[id] = {
--     who = your key, n = name, at = game minute, x, y = where you stood,
--     areas = { { x1, y1, x2, y2, k = "yard" or nil }, ... }, -- corners, both inside. No k: the main area,
--                                                       -- where you live; the yard is what lies round it.
--                                                       -- Where both are, it is main (v0.3.31)
--     parts = { { k = "store" (s = what for; none: food) | "post" (n = its name, by = whose) | "dump"
--                 | "patrol" (pts = { { x, y }, ... }), x, y, z }                    -- a spot
--               { k = "stand" | "sit" | "cook", x, y, z, f = the way they look }   -- (v0.3.48, HN_Points)
--               { k = "beds" | "sick" | "mineonly" | "wood", x, y, x2, y2, z, g }, ... }, -- a room (g: parts
--                                                          -- with the same number are one) (HN_Watch, HN_Zone)
--     b = { [building id] = { x1, y1, x2, y2, k = kind } } }  -- the houses in it
-- All numbers are Joe's to change.
--
-- Call rate: on a press in the window, and on a question about one house or one spot (a pass over
-- your bases: nearly always one). Nothing by itself.
--
-- Game calls (javap, 42.23): IsoMetaGrid.getBuildingsIntersecting; BuildingDef.getX, getX2, getY,
-- getY2, getIDString, isUserDefined; those of HN_Places and HN_Scout.kind.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local Feud = require "HumanNature/HN_Feud"
local Scout = require "HumanNature/HN_Scout"

local Base = {}
HN.Base = Base

Base.ROUND = 3               -- "this house": the house and so many tiles round it
Base.SMALL, Base.BIG = 3, 60 -- a rectangle: tiles a side
Base.AREAS = 8               -- pieces, main and yard together
Base.NAME = 32               -- letters
Base.MOST = { store = 1, arms = 2, ammo = 2, meds = 2, tools = 2, mats = 4, clothes = 2, drop = 2, post = 8, patrol = 3, dump = 1, beds = 6, sick = 2, mineonly = 6, wood = 2, garden = 3, stand = 12, sit = 12, cook = 4 } -- of each kind of part
Base.ROOM = 2                -- a room drawn by hand: tiles a side, at least
Base.WOOD = { 40, 60 }       -- woods: tiles a side at most, and so far from the land
Base.POINTS = 12             -- of a patrol
Base.TAG = 20                -- letters of a post's name
Base.n = 0                   -- counts up on every change: the window looks at it
Base.changed = nil           -- hook: fn(id)

function Base.all() return Store.houses("base") end
function Base.get(id) return id ~= nil and Base.all()[id] or nil end
local function touch(id)
    Base.n = Base.n + 1
    Base.listed(id)
    Store.recount("base")
    if Base.changed ~= nil then HN.tryOnce("base.changed", Base.changed, id) end
end
Base.touch = touch

-- Somebody's bases, the oldest first: { id, ... }.
function Base.of(key)
    local out = {}
    for id, b in pairs(Base.all()) do if b.who == key then out[#out + 1] = id end end
    table.sort(out, function(a, c) local x, y = Base.all()[a].at, Base.all()[c].at if x ~= y then return x < y end return a < c end)
    return out
end

local function meets(a, c) return a[1] <= c[3] and c[1] <= a[3] and a[2] <= c[4] and c[2] <= a[4] end
-- The base this spot belongs to: id and base, or nil.
function Base.at(x, y)
    x, y = math.floor(x), math.floor(y)
    for id, b in pairs(Base.all()) do
        for i = 1, #b.areas do
            local a = b.areas[i]
            if x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] then return id, b end
        end
    end
    return nil
end
-- The base this house stands in, if it is this one's (key nil: anybody's).
-- (v0.3.47) By building: every person far away asks it every hour, and it was a look at every base there is. The list is
-- made once, and a base that changes is added again where it stands now (Base.listed). It may name one that is no more, or
-- that has moved: so what it says is held against the base itself, always.
local byHouse, byHouseOf = {}, nil
function Base.listed(id)
    local e = byHouseOf ~= nil and byHouseOf == Base.all() and byHouseOf[id] or nil
    if e == nil then return end
    for hb in pairs(e.b) do
        local l, there = byHouse[hb], false
        if l == nil then l = {} byHouse[hb] = l end
        for i = 1, #l do if l[i] == id then there = true end end
        if not there then l[#l + 1] = id end
    end
end
function Base.house(b, key)
    if b == nil then return nil end
    local all = Base.all()
    if byHouseOf ~= all then
        byHouse, byHouseOf = {}, all
        for id, e in pairs(all) do for hb in pairs(e.b) do byHouse[hb] = byHouse[hb] or {} byHouse[hb][#byHouse[hb] + 1] = id end end
    end
    local l = byHouse[b]
    for i = 1, l ~= nil and #l or 0 do
        local e = all[l[i]]
        if e ~= nil and e.b[b] ~= nil and (key == nil or e.who == key) then return l[i], e end
    end
    return nil
end

-- (v0.3.31) "main" or "yard" (of base id), or nil: not on its land.
function Base.kindAt(id, x, y)
    local b, found = Base.get(id), nil
    x, y = math.floor(x), math.floor(y)
    for i = 1, b ~= nil and #b.areas or 0 do
        local a = b.areas[i]
        if x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] then
            if a.k ~= "yard" then return "main" end
            found = "yard"
        end
    end
    return found
end
-- Do these pieces hang together, each touching another? Without number skip; a in place of number at.
local function whole(areas, skip, at, a)
    local l, seen, todo = {}, {}, {}
    for i = 1, #areas do if i ~= skip then l[#l + 1] = i == at and a or areas[i] end end
    if #l < 2 then return true end
    todo[1], seen[1] = 1, true
    local n = 1
    while #todo > 0 do
        local c = l[table.remove(todo)]
        local wide = { c[1] - 1, c[2] - 1, c[3] + 1, c[4] + 1 }
        for i = 1, #l do if not seen[i] and meets(wide, l[i]) then seen[i], n = true, n + 1 todo[#todo + 1] = i end end
    end
    return n == #l
end

function Base.rect(x1, y1, x2, y2)
    return { math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2) }
end
-- May this rectangle be land of base id (nil: of a new one)? nil: yes. Else why not:
-- "small", "big", "many", "other" (somebody's, or another one of yours), "apart" (not touching it).
-- at: it takes the place of piece number at (v0.3.31).
function Base.no(a, id, at)
    local w, h = a[3] - a[1] + 1, a[4] - a[2] + 1
    if w < Base.SMALL or h < Base.SMALL then return "small" end
    if w > Base.BIG or h > Base.BIG then return "big" end
    local b = Base.get(id)
    if b ~= nil and at == nil and #b.areas >= Base.AREAS then return "many" end
    for o, e in pairs(Base.all()) do
        if o ~= id then for i = 1, #e.areas do if meets(a, e.areas[i]) then return "other" end end end
    end
    if b ~= nil and at ~= nil then return not whole(b.areas, nil, at, a) and "apart" or nil end
    if b ~= nil then
        local wide, near = { a[1] - 1, a[2] - 1, a[3] + 1, a[4] + 1 }, false
        for i = 1, #b.areas do if meets(wide, b.areas[i]) then near = true end end
        if not near then return "apart" end
    end
    return nil
end

-- The houses that stand in its grounds: at least half of the house has to.
function Base.lookRound(id)
    local base = Base.get(id)
    if base == nil then return end
    local world = getWorld ~= nil and getWorld() or nil
    local grid = world ~= nil and world:getMetaGrid() or nil
    if grid == nil then return end
    local seen = {}
    for i = 1, #base.areas do
        local a, all = base.areas[i], ArrayList.new()
        grid:getBuildingsIntersecting(a[1], a[2], a[3] - a[1] + 1, a[4] - a[2] + 1, all)
        for k = 0, all:size() - 1 do
            local def = all:get(k)
            if not def:isUserDefined() then
                local b = def:getIDString()
                local r = { def:getX(), def:getY(), def:getX2() - 1, def:getY2() - 1 }
                local w = math.max(0, math.min(r[3], a[3]) - math.max(r[1], a[1]) + 1) * math.max(0, math.min(r[4], a[4]) - math.max(r[2], a[2]) + 1)
                seen[b] = seen[b] or { r = r, in_ = 0, all = (r[3] - r[1] + 1) * (r[4] - r[2] + 1), def = def }
                seen[b].in_ = seen[b].in_ + w
            end
        end
    end
    local out = {}
    for b, e in pairs(seen) do
        if e.in_ * 2 >= e.all and Base.house(b, nil) == nil and not Base.lived(b, base.who) or base.b[b] ~= nil and e.in_ > 0 then -- (somebody's home stays theirs)
            e.r.k = base.b[b] ~= nil and base.b[b].k or (Scout.kind(e.def))
            out[b] = e.r
        end
    end
    base.b = out
end

-- Is this base theirs: their household's, their own, or that of somebody they are with?
function Base.theirs(rec, base) return base.who == rec.hh or base.who == rec.id or Feud.together(rec, base.who) end

-- Does somebody live in this house who does not live or go with you?
function Base.lived(b, key)
    local led = HN.Lead ~= nil and HN.Lead.theirs(key) and HN.Group.of(key) or nil -- (a house you moved into is its leader's)
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and r.home.b == b and (not Base.theirs(r, { who = key }) or led ~= nil and r.grp == led) then return true end
    end
    return false
end

local function named(def)
    local kind = Scout.kind(def)
    return getText("IGUI_HNB_name_" .. (kind == "house" and "house" or "place"))
end
-- A new base. a: its first rectangle; b, def: the house, when it is about one. Its id; or nil and why.
function Base.found(key, a, name, x, y, def)
    local why = Base.no(a, nil)
    if why ~= nil then return nil, why end
    if def ~= nil and Base.lived(def:getIDString(), key) then return nil, "lived" end
    local n, id = Store.houseCount("base") + 1, nil -- (counting up from one was a look at every base for each new one)
    while Base.all()["b" .. n] ~= nil do n = n + 1 end
    id = "b" .. n
    Base.all()[id] = { who = key, n = string.sub(name or (def ~= nil and named(def)) or getText("IGUI_HNB_name_place"), 1, Base.NAME), at = Places.now(), x = math.floor(x), y = math.floor(y), areas = { a }, b = {} }
    Base.lookRound(id)
    HN.log("a base: " .. Base.all()[id].n .. ", " .. (a[3] - a[1] + 1) .. " x " .. (a[4] - a[2] + 1))
    touch(id)
    return id
end
-- The grounds "this house" comes with: it and a few tiles round it, less where that would take in
-- somebody else's land.
function Base.round(def)
    for r = Base.ROUND, 0, -1 do
        local a = { def:getX() - r, def:getY() - r, def:getX2() - 1 + r, def:getY2() - 1 + r }
        if Base.no(a, nil) ~= "other" then return a end
    end
    return { def:getX(), def:getY(), def:getX2() - 1, def:getY2() - 1 }
end
-- The house you stand in. nil: you stand in none; false and why: it can't be.
function Base.canHere(player)
    local def, b = Places.buildingOf(player:getCurrentSquare())
    if def == nil then return nil, "nohouse" end
    if Base.house(b, nil) ~= nil or Base.at(player:getX(), player:getY()) ~= nil then return nil, "already" end
    if Base.lived(b, Grudge.key(player)) then return nil, "lived" end
    return def, Base.no(Base.round(def), nil)
end
function Base.here(player)
    local def, why = Base.canHere(player)
    if def == nil or why ~= nil then return nil, why end
    return Base.found(Grudge.key(player), Base.round(def), nil, player:getX(), player:getY(), def)
end

-- k: "yard", or nil (main).
function Base.add(id, a, k)
    local base = Base.get(id)
    if base == nil then return "gone" end
    local why = Base.no(a, id)
    if why ~= nil then return why end
    a.k = k == "yard" and k or nil
    base.areas[#base.areas + 1] = a
    Base.lookRound(id)
    touch(id)
    return nil
end
-- The land is another: the houses on it, and what stood on what is gone.
local function newLand(id, base)
    Base.lookRound(id)
    for j = base.parts ~= nil and #base.parts or 0, 1, -1 do
        if not base.parts[j].far and Base.at(base.parts[j].x, base.parts[j].y) ~= id then table.remove(base.parts, j) end
    end
    touch(id)
end
-- (v0.3.31) Piece i with other edges. nil: done; else why not.
function Base.size(id, i, a)
    local base = Base.get(id)
    if base == nil or base.areas[i] == nil then return "gone" end
    local why = Base.no(a, id, i)
    if why ~= nil then return why end
    local was = base.areas[i]
    base.areas[i] = { a[1], a[2], a[3], a[4], k = was.k }
    newLand(id, base)
    return nil
end
-- May piece i go? nil: yes. "last": the last main piece stays, then it is given up instead;
-- "apart": what is left would be in two halves.
function Base.noDrop(id, i)
    local base = Base.get(id)
    if base == nil or base.areas[i] == nil then return "gone" end
    local main = 0
    for j = 1, #base.areas do if j ~= i and base.areas[j].k ~= "yard" then main = main + 1 end end
    if main == 0 then return "last" end
    return not whole(base.areas, i) and "apart" or nil
end
function Base.drop(id, i)
    local base = Base.get(id)
    if Base.noDrop(id, i) ~= nil then return false end
    table.remove(base.areas, i)
    newLand(id, base)
    return true
end
-- The piece under this spot: the smallest one there. Its number, or nil.
function Base.pieceAt(id, x, y)
    local base, best, bestN = Base.get(id), nil, nil
    for i = 1, base ~= nil and #base.areas or 0 do
        local a = base.areas[i]
        local n = (a[3] - a[1] + 1) * (a[4] - a[2] + 1)
        if x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] and (bestN == nil or n < bestN) then best, bestN = i, n end
    end
    return best
end
-- The edge or corner of the land nearest to this spot, at most r tiles off: { i = piece, x = which of
-- its x (1, 3 or nil), y = which of its y (2, 4 or nil) }, or nil. A corner before an edge.
function Base.edgeAt(id, x, y, r)
    local base, best, bestD = Base.get(id), nil, nil
    for i = 1, base ~= nil and #base.areas or 0 do
        local a = base.areas[i]
        if x >= a[1] - r and x <= a[3] + r and y >= a[2] - r and y <= a[4] + r then
            local ex, ey = math.abs(x - a[1]) <= math.abs(x - a[3]) and 1 or 3, math.abs(y - a[2]) <= math.abs(y - a[4]) and 2 or 4
            local dx, dy = math.abs(x - a[ex]), math.abs(y - a[ey])
            local e, d = nil, nil
            if dx <= r and dy <= r then e, d = { i = i, x = ex, y = ey }, dx + dy
            elseif dx <= r then e, d = { i = i, x = ex }, dx + r
            elseif dy <= r then e, d = { i = i, y = ey }, dy + r end
            if e ~= nil and (bestD == nil or d < bestD) then best, bestD = e, d end
        end
    end
    return best
end
function Base.rename(id, name)
    local base = Base.get(id)
    name = string.gsub(string.gsub(tostring(name or ""), "^%s+", ""), "%s+$", "")
    if base == nil or name == "" then return false end
    base.n = string.sub(name, 1, Base.NAME)
    touch(id)
    return true
end
function Base.giveUp(id)
    local base = Base.get(id)
    if base == nil then return false end
    HN.log("given up: " .. base.n)
    Base.all()[id] = nil
    touch(id)
    return true
end

-- All of it: x1, y1, x2, y2.
function Base.bounds(base)
    local x1, y1, x2, y2 = nil, nil, nil, nil
    for i = 1, #base.areas do
        local a = base.areas[i]
        x1, y1 = math.min(x1 or a[1], a[1]), math.min(y1 or a[2], a[2])
        x2, y2 = math.max(x2 or a[3], a[3]), math.max(y2 or a[4], a[4])
    end
    return x1, y1, x2, y2
end
-- (v0.3.33) What happened there, the last Base.NEWS of it: { k = what ("built", "felled", ...), who = id,
-- n = their name, x = more to it, c = how many times, at = game minute }. The same by the same one within a
-- few hours is one line.
Base.NEWS, Base.NEWS_MIN = 40, 180
-- (v0.3.42) what of it goes on the page of HN_Proof: only what nobody could see by looking
Base.PROOF = { ["in"] = "somebody moved in", out = "somebody moved out", alarm_main = "alarm", alarm_yard = "alarm", wish = "they planned something", took = "fetched something from the stores", ill = "ill or badly hurt at home", noway = "found no way out",
    sent_trade = "sent to a group", sent_gift = "sent to a group", sent_ask = "sent to a group", sent_truce = "sent to a group", sent_warn = "sent to a group", sent_demand = "sent to a group", sent_raid = "sent to a group" }
function Base.tell(id, k, rec, x)
    local base = Base.get(id)
    if base == nil then return end
    local shown = Base.PROOF[k] or string.sub(k, 1, 4) == "res_" and "back from a group" or nil
    if HN.proof ~= nil and shown ~= nil then HN.proof(shown, rec or { x = base.x, y = base.y }, x) end
    base.news = base.news or {}
    local l, who = base.news, rec ~= nil and rec.id or nil
    for i = #l, math.max(1, #l - 5), -1 do
        if l[i].k == k and l[i].who == who and l[i].x == x and Places.now() - l[i].at <= Base.NEWS_MIN then
            local e = table.remove(l, i)
            e.c, e.at = (e.c or 1) + 1, Places.now()
            l[#l + 1] = e
            return
        end
    end
    l[#l + 1] = { k = k, who = who, n = rec ~= nil and Store.fullName(rec) or nil, x = x, at = Places.now() }
    while #l > Base.NEWS do table.remove(l, 1) end
end
-- (v0.3.42) You are away, and back. Away, you know what had happened when you left; back, you are told the
-- rest. True when you have just come home to something new, and how many. now: game minutes.
Base.AWAY, Base.AWAY_MIN = 70, 120
function Base.whereYou(id, x, y, now)
    local base = Base.get(id)
    if base == nil then return false end
    if Base.kindAt(id, x, y) ~= nil then
        local out = base.out
        base.out = nil
        if out == nil or now - out < Base.AWAY_MIN then return false end
        local n = 0
        for _, e in ipairs(base.news or {}) do if e.at >= out then n = n + 1 end end
        base.was = { out, now }
        return n > 0, n
    end
    if base.out == nil and HN.dist2(x, y, base.x, base.y) > Base.AWAY * Base.AWAY then base.out = now end
    return false
end
-- Its parts of one kind, in the order they were set. s: what a store is for (nil: food).
function Base.parts(base, k, s)
    local out = {}
    for i = 1, base.parts ~= nil and #base.parts or 0 do if base.parts[i].k == k and base.parts[i].s == s then out[#out + 1] = base.parts[i] end end
    return out
end
function Base.most(k, s) return s ~= nil and Base.MOST[s] or Base.MOST[k] or 8 end
-- Is there one on this square? Its number, or nil. (A store of any kind: a cupboard is one of them.)
function Base.partAt(base, k, x, y, z)
    for i = 1, base.parts ~= nil and #base.parts or 0 do
        local p = base.parts[i]
        if p.k == k and p.x == x and p.y == y and p.z == z then return i end
    end
    return nil
end
-- May a part of this kind be here? nil: yes (also: there is one, and it would be taken away).
-- Else "outside", "nocup" (no cupboard for food), "blocked", "enough".
function Base.noPart(id, k, x, y, z, s)
    local base = Base.get(id)
    if base == nil then return "gone" end
    if Base.partAt(base, k, x, y, z) ~= nil then return nil end
    if Base.at(x, y) ~= id then return "outside" end
    local sq = getCell():getGridSquare(x, y, z)
    if k == "store" then
        if sq == nil or Places.onSquare(sq, "larder", nil) == nil then return "nocup" end
        return nil -- (another one: it takes the place of the first)
    end
    if sq == nil or not HN.Body.isStandable(sq) and not (k == "sit" and HN.Points ~= nil and HN.Points.chair({ x = x, y = y, z = z }) ~= nil) then return "blocked" end
    if #Base.parts(base, k, s) >= Base.most(k, s) then return "enough" end
    return nil
end
-- Set it, or take it away when it is there already. True: set; false: taken away; nil and why.
function Base.set(id, k, x, y, z, s)
    local why = Base.noPart(id, k, x, y, z, s)
    if why ~= nil then return nil, why end
    local base = Base.get(id)
    base.parts = base.parts or {}
    local i = Base.partAt(base, k, x, y, z)
    if i ~= nil then
        local was = table.remove(base.parts, i)
        if was.s == s then
            touch(id)
            return false
        end -- (another kind of store: that is what it is now)
    end
    if Base.most(k, s) == 1 then for j = #base.parts, 1, -1 do if base.parts[j].k == k and base.parts[j].s == s then table.remove(base.parts, j) end end end
    base.parts[#base.parts + 1] = { k = k, s = s, x = x, y = y, z = z }
    touch(id)
    return true
end
-- (v0.3.32) Rooms. How many of a kind there are (parts with one number are one room).
function Base.rooms(base, k)
    local n, seen = 0, {}
    for _, p in ipairs(Base.parts(base, k)) do if not seen[p.g] then n, seen[p.g] = n + 1, true end end
    return n
end
-- The room of this kind on this square, or nil.
function Base.roomAt(base, k, x, y, z)
    for _, p in ipairs(Base.parts(base, k)) do if p.x2 ~= nil and p.z == z and x >= p.x and x <= p.x2 and y >= p.y and y <= p.y2 then return p end end
    return nil
end
-- May this be one? a: { x1, y1, x2, y2 }. nil: yes. Else "small", "big", "outside", "far", "enough".
function Base.noRoom(id, k, a, z)
    local base = Base.get(id)
    if base == nil then return "gone" end
    local w, h = a[3] - a[1] + 1, a[4] - a[2] + 1
    if w < Base.ROOM or h < Base.ROOM then return "small" end
    if k == "wood" then
        if w > Base.WOOD[1] or h > Base.WOOD[1] then return "big" end
        local x1, y1, x2, y2 = Base.bounds(base)
        local r = Base.WOOD[2]
        if not meets(a, { x1 - r, y1 - r, x2 + r, y2 + r }) then return "far" end
        for o, e in pairs(Base.all()) do if o ~= id and e.who ~= base.who then for i = 1, #e.areas do if meets(a, e.areas[i]) then return "other" end end end end
    else
        for _, q in ipairs({ { a[1], a[2] }, { a[3], a[2] }, { a[1], a[4] }, { a[3], a[4] } }) do if Base.at(q[1], q[2]) ~= id then return "outside" end end
    end
    if Base.rooms(base, k) >= Base.most(k) then return "enough" end
    return nil
end
-- Set one: rects { { x1, y1, x2, y2 }, ... }, all of it one room. A room has one use: what another was
-- there is no more. nil: done; else why not.
function Base.setRoom(id, k, rects, z)
    for i = 1, #rects do
        local why = Base.noRoom(id, k, rects[i], z)
        if why ~= nil and not (why == "small" and #rects > 1) then return why end -- (a corner of a bigger room)
    end
    local base = Base.get(id)
    base.parts = base.parts or {}
    local g = 1
    for i = 1, #base.parts do if (base.parts[i].g or 0) >= g then g = base.parts[i].g + 1 end end
    local gone = {}
    for i = 1, #base.parts do
        local p = base.parts[i]
        if p.x2 ~= nil and p.z == z and p.k ~= "wood" and k ~= "wood" then for j = 1, #rects do if meets(rects[j], { p.x, p.y, p.x2, p.y2 }) then gone[p.g] = true end end end
    end
    for i = #base.parts, 1, -1 do if base.parts[i].g ~= nil and gone[base.parts[i].g] then table.remove(base.parts, i) end end
    for i = 1, #rects do local a = rects[i] base.parts[#base.parts + 1] = { k = k, g = g, x = a[1], y = a[2], x2 = a[3], y2 = a[4], z = z, far = k == "wood" or nil } end
    touch(id)
    return nil
end
function Base.dropRoom(id, g)
    local base = Base.get(id)
    for i = base ~= nil and #base.parts or 0, 1, -1 do if base.parts[i].g == g then table.remove(base.parts, i) end end
    touch(id)
end
-- A patrol: one more spot of patrol p (nil: a new one). The patrol; or nil and why.
function Base.walkTo(id, p, x, y, z)
    local base = Base.get(id)
    if base == nil then return nil, "gone" end
    if Base.at(x, y) ~= id then return nil, "outside" end
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil or not HN.Body.isStandable(sq) then return nil, "blocked" end
    if p == nil then
        if #Base.parts(base, "patrol") >= Base.most("patrol") then return nil, "enough" end
        base.parts = base.parts or {}
        p = { k = "patrol", x = x, y = y, z = z, pts = {} }
        base.parts[#base.parts + 1] = p
    elseif p.z ~= z then return nil, "floor"
    elseif #p.pts >= Base.POINTS then return nil, "enough" end
    p.pts[#p.pts + 1] = { x, y }
    touch(id)
    return p
end
function Base.dropPart(id, p)
    local base = Base.get(id)
    for i = base ~= nil and base.parts ~= nil and #base.parts or 0, 1, -1 do if base.parts[i] == p then table.remove(base.parts, i) end end
    touch(id)
end
-- A name for a post or a patrol. Nothing in it: none.
function Base.tag(id, p, n)
    n = string.gsub(string.gsub(tostring(n or ""), "^%s+", ""), "%s+$", "")
    p.n = n ~= "" and string.sub(n, 1, Base.TAG) or nil
    touch(id)
end
-- Who lives in it with you: how many.
function Base.people(base)
    local n = 0
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and base.b[r.home.b] ~= nil and Feud.together(r, base.who) then n = n + 1 end
    end
    return n
end

-- Nor do your people break its windows to get in or out (HN_Walk).
HN.Walk.oursHook = function(rec, b)
    local id, e = Base.house(b, nil)
    return id ~= nil and Base.theirs(rec, e)
end

-- A house in your base is your base (HN_Feud: for looking round, for supplies).
local yours = Feud.yourBase
function Feud.yourBase(rec, b)
    local p = Feud.BASE_OFF and b ~= nil and getSpecificPlayer(0) or nil
    if p ~= nil and Feud.together(rec, Grudge.key(p)) and Base.house(b, Grudge.key(p)) ~= nil then return true end
    return yours(rec, b)
end

return Base
