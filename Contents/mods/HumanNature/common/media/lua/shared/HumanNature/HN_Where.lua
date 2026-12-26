-- HN_Where.lua: a place in words, exact enough to find it. "A pharmacy on Oak St in West Point".
--
-- Used wherever somebody names a place: over the radio, in a talk about somebody missing, in the
-- news (Air.spot). Put together from what the game's own map knows:
--   * the building: what it is by its rooms (the kinds HN_Scout has). A house, or a building that
--     says nothing, is named with the place next to it that everybody knows: "a house by the church".
--   * outdoors: the corner of two streets; the woods, a field, a trailer park (the map's zones);
--     else "a spot".
--   * the street: the names on the game's map (streets.xml of every map that is loaded, map mods
--     too). Up to Where.ON tiles from the middle of the road it is "on" it, up to Where.OFF "off" it.
--   * the town (Air.TOWNS): in it, which side of it if well off the middle, or how far and which way.
-- What is not known is left out: a map without street names still gives "a house in Rosewood".
--
-- Where.spot(x, y) -> the words
-- Where.street(x, y, r) -> name, tiles to it, a second street that meets it there; or nil
-- Where.kind(def) -> the kind of a building (HN_Scout), Where.near(x, y) -> the known place next to it
--
-- Call rate: the streets are read once, as the game starts (1,100 streets, 4,500 points: about
-- 13,000 small calls), and kept for the session. After that nothing by itself. A place named for the
-- first time: the street pieces of nine squares of 128 tiles, and for a house the buildings within 45
-- tiles; then kept, so naming it again is one table read.
--
-- Game calls (javap, 42.23): the file itself can only be read by Lua in debug mode, but the map
-- window's own street editor is open to Lua and gives name and points: UIWorldMap.new(table),
-- getAPIv3, getStreetsAPI, addStreetData(file), clearStreetData, getEditorAPI; setStreetData(file),
-- getStreetCount, getStreetByIndex(i) (from 0); EditStreetV1 getTranslatedText, getNumPoints,
-- getPointX(i), getPointY(i). The window is never shown. The editor listens to the street data for as
-- long as it has a file, so it is given none at the end. Nothing is changed by it.
-- IsoMetaGrid.getBuildingAt, getBuildingsIntersecting, getZonesAt(x, y, z).

local HN = require "HumanNature/HN_Core"
local Thread = require "HumanNature/HN_Thread"
local Scout = require "HumanNature/HN_Scout"

local Where = {}
HN.Where = Where

Where.ON, Where.OFF = 35, 220  -- tiles from the middle of the street: "on" it, "off" it
Where.CORNER = 14              -- this near to two streets that meet: the corner
Where.BY = 45                  -- a place everybody knows, so near, names the house next to it
Where.SIDE = 0.4               -- further from the middle than this share of the town: which side of it
Where.TOWN = { ["Louisville"] = 1500, ["West Point"] = 450 } -- the big ones reach further than Air.TOWN
Where.BUILT = 2.2              -- in the map's town zone it is still that town, so many times as far
Where.JUST, Where.LONG = 700, 2200 -- tiles from the middle: "just north of", "a long way north of"
Where.SQ = 128
Where.KEEP = 400
Where.DULL = { house = true, building = true, office = true, store = true, warehouse = true, garage = true } -- says little: named with what is next to it
Where.NOT = { "Railroad", "Branch Line", " Park$" } -- on the map, but no street (Park Ave is one)
Where.ZONES = { FarmLand = "field", Farm = "field", TrailerPark = "trailers" }
Where.streets = 0

local floor, sqrt = math.floor, math.sqrt
local cells, spots, spotN = {}, {}, 0

---------------------------------------------------------------------------
-- The streets
---------------------------------------------------------------------------

-- "Dixie Highway (Route 31W)" is "Dixie Highway" to those who live there; nil: no street.
function Where.clean(name)
    if name == nil then return nil end
    for _, no in ipairs(Where.NOT) do if string.find(name, no) ~= nil then return nil end end
    name = string.gsub(name, "%s*%(.*$", "")
    if name == "" then return nil end
    return name
end
-- One piece of a street, from (ax, ay) to (bx, by), into every square it runs through.
function Where.piece(name, ax, ay, bx, by)
    local seg, SQ = { name, ax, ay, bx, by }, Where.SQ
    for cx = floor(math.min(ax, bx) / SQ), floor(math.max(ax, bx) / SQ) do
        for cy = floor(math.min(ay, by) / SQ), floor(math.max(ay, by) / SQ) do
            local k = cx .. "," .. cy
            cells[k] = cells[k] or {}
            cells[k][#cells[k] + 1] = seg
        end
    end
end
function Where.read()
    if UIWorldMap == nil then return 0 end
    local api = UIWorldMap.new({}):getAPIv3():getStreetsAPI()
    local ed, dirs = api:getEditorAPI(), getLotDirectories()
    for d = 0, dirs:size() - 1 do
        local file = "media/maps/" .. dirs:get(d) .. "/streets.xml"
        if fileExists(file) then
            api:addStreetData(file)
            ed:setStreetData(file)
            for i = 0, ed:getStreetCount() - 1 do
                local s = ed:getStreetByIndex(i)
                local name = Where.clean(s:getTranslatedText())
                if name ~= nil then
                    Where.streets = Where.streets + 1
                    local ax, ay = nil, nil
                    for p = 0, s:getNumPoints() - 1 do
                        local bx, by = s:getPointX(p), s:getPointY(p)
                        if ax ~= nil then Where.piece(name, ax, ay, bx, by) end
                        ax, ay = bx, by
                    end
                end
            end
        end
    end
    ed:setStreetData("")
    api:clearStreetData()
    return Where.streets
end
function Where.start()
    cells, spots, spotN, Where.streets = {}, {}, 0, 0
    local n = HN.tryOnce("where.read", Where.read)
    HN.log("streets by name: " .. tostring(n))
end

-- How far (x, y) is from a piece of street, squared.
local function off2(seg, x, y)
    local ax, ay = seg[2], seg[3]
    local dx, dy = seg[4] - ax, seg[5] - ay
    local len, t = dx * dx + dy * dy, 0
    if len > 0 then t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / len)) end
    return HN.dist2(x, y, ax + dx * t, ay + dy * t)
end
function Where.street(x, y, r)
    r = r or Where.OFF
    local SQ, best, bd, by = Where.SQ, nil, r * r, {}
    local reach = math.ceil(r / SQ)
    local cx, cy = floor(x / SQ), floor(y / SQ)
    for i = cx - reach, cx + reach do
        for j = cy - reach, cy + reach do
            local c = cells[i .. "," .. j]
            for k = 1, c ~= nil and #c or 0 do
                local seg = c[k]
                local d = off2(seg, x, y)
                if by[seg[1]] == nil or d < by[seg[1]] then by[seg[1]] = d end
                if d < bd or d == bd and best ~= nil and seg[1] < best then best, bd = seg[1], d end
            end
        end
    end
    if best == nil then return nil end
    local other, od = nil, Where.CORNER * Where.CORNER
    for name, d in pairs(by) do if name ~= best and (d < od or d == od and other ~= nil and name < other) then other, od = name, d end end
    return best, sqrt(bd), other
end

---------------------------------------------------------------------------
-- What stands there
---------------------------------------------------------------------------

local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end
function Where.kind(def) return (Scout.kind(def)) end
-- The nearest place about that everybody knows by its kind.
function Where.near(x, y)
    local g, r = grid(), Where.BY
    if g == nil then return nil end
    local all, best, bd = ArrayList.new(), nil, nil
    g:getBuildingsIntersecting(floor(x) - r, floor(y) - r, r * 2 + 1, r * 2 + 1, all)
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        local dx = math.max(def:getX() - x, 0, x - def:getX2())
        local dy = math.max(def:getY() - y, 0, y - def:getY2())
        local d = dx * dx + dy * dy
        if d > 0 and d <= r * r and (bd == nil or d < bd) then
            local kind = Where.kind(def)
            if not Where.DULL[kind] then best, bd = kind, d end
        end
    end
    return best
end
-- The zones of the map there: the kind of ground, and whether it is town.
function Where.ground(x, y)
    local g = grid()
    if g == nil then return nil, false end
    local list, kind, town = g:getZonesAt(floor(x), floor(y), 0), nil, false
    for i = 0, (list ~= nil and list:size() or 0) - 1 do
        local t = list:get(i):getType()
        if t == "TownZone" or t == "TrailerPark" then town = true end
        kind = kind or Where.ZONES[t] or t ~= nil and string.find(t, "Forest", 1, true) ~= nil and "woods" or nil -- (there are nine kinds of forest)
    end
    return kind, town
end

---------------------------------------------------------------------------
-- In words
---------------------------------------------------------------------------

local function T(key, ...) return getText("IGUI_HNT_where_" .. key, ...) end

local function town(x, y, built)
    local Air = HN.Air
    local t, d = Air.town(x, y)
    local size = Where.TOWN[t[1]] or Air.TOWN
    local way = getText(Thread.way(x - t[2], y - t[3]))
    if d <= size or built and d <= size * Where.BUILT then
        return d > size * Where.SIDE and "side" or "in", t[1], way
    end
    return d <= math.max(Where.JUST, size * 1.4) and "just" or d >= Where.LONG and "long" or "out", t[1], way
end
local function spot(x, y)
    local g = grid()
    local def = g ~= nil and g:getBuildingAt(floor(x), floor(y), 0) or nil
    local ground, built = HN.tryOnce("where.ground", function() return { Where.ground(x, y) } end), nil
    ground, built = ground ~= nil and ground[1] or nil, ground ~= nil and ground[2] or false
    local street, d, other = Where.street(x, y)
    local what, by, named = nil, nil, street ~= nil
    if def ~= nil then
        local kind = Where.kind(def)
        what = getText("IGUI_HNT_found_" .. kind)
        if Where.DULL[kind] then by = HN.tryOnce("where.near", Where.near, x, y) end
        if by ~= nil then what = T("by", what, T("the_" .. by)) end
    elseif street ~= nil and other ~= nil then
        what, street = T("corner", street, other), nil
    else what = T(ground or "spot") end
    if street ~= nil then what = T(d <= Where.ON and "on" or "off", what, street) end
    local how, name, way = town(x, y, built)
    if how == "side" and by ~= nil and street ~= nil then how = "in" end -- (enough to find it)
    return T(how .. (how ~= "in" and not named and "0" or ""), what, name, way) -- (nothing before it but the thing itself: no comma)
end
function Where.spot(x, y)
    local k = floor(x) .. "," .. floor(y)
    local t = spots[k]
    if t ~= nil then return t end
    t = HN.tryOnce("where.spot", spot, x, y)
    if t == nil then return T("in", T("spot"), (HN.Air.town(x, y))[1]) end
    if spotN >= Where.KEEP then spots, spotN = {}, 0 end
    spots[k], spotN = t, spotN + 1
    return t
end
function Where.forget() spots, spotN = {}, 0 end

Events.OnGameStart.Add(Where.start)

return Where
