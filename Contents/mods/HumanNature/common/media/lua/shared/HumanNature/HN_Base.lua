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
--     areas = { { x1, y1, x2, y2 }, ... },              -- corners, both inside
--     parts = { { k = "store" (food) | "post" (to stand watch), x, y, z }, ... },   -- (v0.3.10, HN_Watch)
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
Base.AREAS = 6
Base.NAME = 32               -- letters
Base.MOST = { store = 1, post = 8 } -- of each kind of part
Base.n = 0                   -- counts up on every change: the window looks at it
Base.changed = nil           -- hook: fn(id)

function Base.all() return Store.houses("base") end
function Base.get(id) return id ~= nil and Base.all()[id] or nil end
local function touch(id)
    Base.n = Base.n + 1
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
function Base.house(b, key)
    if b == nil then return nil end
    for id, e in pairs(Base.all()) do if e.b[b] ~= nil and (key == nil or e.who == key) then return id, e end end
    return nil
end

function Base.rect(x1, y1, x2, y2)
    return { math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2) }
end
-- May this rectangle be land of base id (nil: of a new one)? nil: yes. Else why not:
-- "small", "big", "many", "other" (somebody's, or another one of yours), "apart" (not touching it).
function Base.no(a, id)
    local w, h = a[3] - a[1] + 1, a[4] - a[2] + 1
    if w < Base.SMALL or h < Base.SMALL then return "small" end
    if w > Base.BIG or h > Base.BIG then return "big" end
    local b = Base.get(id)
    if b ~= nil and #b.areas >= Base.AREAS then return "many" end
    for o, e in pairs(Base.all()) do
        if o ~= id then for i = 1, #e.areas do if meets(a, e.areas[i]) then return "other" end end end
    end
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
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and r.home.b == b and not Base.theirs(r, { who = key }) then return true end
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
    local n, id = 1, nil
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

function Base.add(id, a)
    local base = Base.get(id)
    if base == nil then return "gone" end
    local why = Base.no(a, id)
    if why ~= nil then return why end
    base.areas[#base.areas + 1] = a
    Base.lookRound(id)
    touch(id)
    return nil
end
-- One rectangle less. The last one stays: then it is given up instead.
function Base.drop(id, i)
    local base = Base.get(id)
    if base == nil or base.areas[i] == nil or #base.areas < 2 then return false end
    table.remove(base.areas, i)
    Base.lookRound(id)
    for j = base.parts ~= nil and #base.parts or 0, 1, -1 do -- (what stood on it)
        if Base.at(base.parts[j].x, base.parts[j].y) ~= id then table.remove(base.parts, j) end
    end
    touch(id)
    return true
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
-- Its parts of one kind, in the order they were set.
function Base.parts(base, k)
    local out = {}
    for i = 1, base.parts ~= nil and #base.parts or 0 do if base.parts[i].k == k then out[#out + 1] = base.parts[i] end end
    return out
end
-- Is there one on this square? Its number, or nil.
function Base.partAt(base, k, x, y, z)
    for i = 1, base.parts ~= nil and #base.parts or 0 do
        local p = base.parts[i]
        if p.k == k and p.x == x and p.y == y and p.z == z then return i end
    end
    return nil
end
-- May a part of this kind be here? nil: yes (also: there is one, and it would be taken away).
-- Else "outside", "nocup" (no cupboard for food), "blocked", "enough".
function Base.noPart(id, k, x, y, z)
    local base = Base.get(id)
    if base == nil then return "gone" end
    if Base.partAt(base, k, x, y, z) ~= nil then return nil end
    if Base.at(x, y) ~= id then return "outside" end
    local sq = getCell():getGridSquare(x, y, z)
    if k == "store" then
        if sq == nil or Places.onSquare(sq, "larder", nil) == nil then return "nocup" end
        return nil -- (another one: it takes the place of the first)
    end
    if sq == nil or not HN.Body.isStandable(sq) then return "blocked" end
    if #Base.parts(base, k) >= Base.MOST[k] then return "enough" end
    return nil
end
-- Set it, or take it away when it is there already. True: set; false: taken away; nil and why.
function Base.set(id, k, x, y, z)
    local why = Base.noPart(id, k, x, y, z)
    if why ~= nil then return nil, why end
    local base = Base.get(id)
    base.parts = base.parts or {}
    local i = Base.partAt(base, k, x, y, z)
    if i ~= nil then
        table.remove(base.parts, i)
        touch(id)
        return false
    end
    if Base.MOST[k] == 1 then for j = #base.parts, 1, -1 do if base.parts[j].k == k then table.remove(base.parts, j) end end end
    base.parts[#base.parts + 1] = { k = k, x = x, y = y, z = z }
    touch(id)
    return true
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
