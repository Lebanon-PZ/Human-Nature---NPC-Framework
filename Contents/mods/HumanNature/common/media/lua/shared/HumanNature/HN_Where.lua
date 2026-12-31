local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Streets"
local Thread = require "HumanNature/HN_Thread"
local Scout = require "HumanNature/HN_Scout"

local Where = {}
HN.Where = Where

Where.ON, Where.OFF = 35, 220
Where.CORNER = 14
Where.BY = 45
Where.SIDE = 0.4
Where.TOWN = { ["Louisville"] = 1500, ["West Point"] = 450 }
Where.BUILT = 2.2
Where.JUST, Where.LONG = 700, 2200
Where.SQ = 128
Where.KEEP = 400
Where.DULL = { house = true, building = true, office = true, store = true, warehouse = true, garage = true }
Where.NOT = { "Railroad", "Branch Line", " Park$" }
Where.ZONES = { FarmLand = "field", Farm = "field", TrailerPark = "trailers" }
Where.SHOPS = {
    { "cyber", { "cybercafe" } },
    { "electronics", { "electronic" } },
    { "books", { "bookstore" } },
    { "library", { "library" } },
    { "clothes", { "clothesstore", "clothingst", "weddingstore", "tailoringst" } },
    { "shoes", { "shoestore" } },
    { "jewelry", { "jewelryst" } },
    { "hair", { "aesthetic" } },
    { "toys", { "toystore" } },
    { "sports", { "sportst", "baseballst", "golfstore" } },
    { "outdoors", { "camping", "outdoorsupply", "fishingst", "hunting" } },
    { "furniture", { "furniturestore", "housewarestore" } },
    { "pets", { "petstore" } },
    { "video", { "movierental" } },
    { "music", { "musicstore", "cdstore" } },
    { "gifts", { "giftst" } },
    { "candy", { "candyst" } },
    { "liquor", { "liquorstore" } },
    { "tobacco", { "tobaccost" } },
    { "comics", { "comicst" } },
    { "pawn", { "pawnshop" } },
    { "art", { "artstore" } },
    { "butcher", { "butcher" } },
    { "florist", { "florist" } },
    { "theater", { "theatre" } },
    { "bowling", { "bowlingalley" } },
    { "gym", { "gym", "boxing" } },
    { "bar", { "barstorage", "stripclub", "barcountertwiggy", "bar=" } },
    { "post", { "poststorage", "post=" } },
}
Where.WHOLE = { police = true, fire = true, school = true, church = true, motel = true, army = true, farm = true }
Where.CLASS = { library = true, gym = true, theater = true, music = true }
Where.WEAK = { store = true, office = true, warehouse = true }
Where.ROOM = 15
Where.streets = 0

local floor, sqrt = math.floor, math.sqrt
local cells, spots, spotN = {}, {}, 0

function Where.clean(name)
    if name == nil then return nil end
    for _, no in ipairs(Where.NOT) do if string.find(name, no) ~= nil then return nil end end
    name = string.gsub(name, "%s*%(.*$", "")
    if name == "" then return nil end
    return name
end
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
                if HN.Streets ~= nil then
                    local no = false
                    for _, w in ipairs(Where.NOT) do if string.find(s:getTranslatedText() or "", w) ~= nil then no = true end end
                    if not no then
                        local pts = {}
                        for p = 0, s:getNumPoints() - 1 do pts[#pts + 1], pts[#pts + 2] = s:getPointX(p), s:getPointY(p) end
                        HN.Streets.add(HN.tryOnce("where.width", function() return s:getWidth() end), pts)
                    end
                end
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
    if HN.Streets ~= nil then HN.Streets.reset() end
    local n = HN.tryOnce("where.read", Where.read)
    if HN.Streets ~= nil then
        local t0 = getTimestampMs()
        local p, q = HN.tryOnce("where.streets", HN.Streets.build)
        HN.log("the net of streets: " .. tostring(p) .. " points, " .. tostring(q) .. " pieces, " .. HN.round(getTimestampMs() - t0) .. " ms")
    end
    HN.log("streets by name: " .. tostring(n))
end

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

local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end
function Where.kind(def) return (Scout.kind(def)) end
local function fits(name, parts)
    for _, part in ipairs(parts) do
        if string.find(part, "=", 1, true) ~= nil then
            if name .. "=" == part then return true end
        elseif string.find(name, part, 1, true) ~= nil then return true end
    end
    return false
end
local roomKinds = {}
function Where.room(name)
    name = string.lower(tostring(name))
    local k = roomKinds[name]
    if k == nil then
        k = false
        for _, list in ipairs({ Where.SHOPS, Scout.KINDS }) do
            for i = 1, k == false and #list or 0 do if k == false and fits(name, list[i][2]) then k = list[i][1] end end
        end
        roomKinds[name] = k
    end
    return k or nil
end
local function row(rooms)
    for i = 0, rooms:size() - 1 do
        local name = string.lower(tostring(rooms:get(i):getName()))
        local k = string.find(name, "cafeteria", 1, true) == nil and Where.room(name) or nil
        if k == "grocery" or k == "eat" then return true end
        for j = 1, (k ~= nil and not Where.CLASS[k]) and #Where.SHOPS or 0 do if Where.SHOPS[j][1] == k then return true end end
    end
    return false
end
function Where.kindAt(def, x, y)
    local whole, rooms = Where.kind(def), def:getRooms()
    if Where.WHOLE[whole] and not (whole == "school" and row(rooms)) then return whole end
    local home = whole == "house" and def:getRoom("livingroom") ~= nil
    x, y = floor(x), floor(y)
    local best, bd, weak = nil, Where.ROOM * Where.ROOM, nil
    for i = 0, rooms:size() - 1 do
        local r = rooms:get(i)
        local name = string.lower(tostring(r:getName()))
        if whole == "hospital" and string.find(name, "hospital", 1, true) ~= nil then return whole end
        local kind = Where.room(name)
        if kind ~= nil then
            local own = r:isInside(x, y, 0)
            if own and not Where.WEAK[kind] then return home and (Where.CLASS[kind] or kind == "bar") and whole or kind end
            if own then weak = kind end
            local dx = math.max(r:getX() - x, 0, x - r:getX2() + 1)
            local dy = math.max(r:getY() - y, 0, y - r:getY2() + 1)
            local d = dx * dx + dy * dy
            if not Where.WEAK[kind] and kind ~= "house" and (d < bd or d == bd and best ~= nil and kind < best) then best, bd = kind, d end
        end
    end
    if whole == "house" then return whole end
    return best or weak or whole
end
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
            local kind = Where.kindAt(def, math.max(def:getX(), math.min(x, def:getX2() - 1)), math.max(def:getY(), math.min(y, def:getY2() - 1)))
            if not Where.DULL[kind] then best, bd = kind, d end
        end
    end
    return best
end
function Where.ground(x, y)
    local g = grid()
    if g == nil then return nil, false end
    local list, kind, town = g:getZonesAt(floor(x), floor(y), 0), nil, false
    for i = 0, (list ~= nil and list:size() or 0) - 1 do
        local t = list:get(i):getType()
        if t == "TownZone" or t == "TrailerPark" then town = true end
        kind = kind or Where.ZONES[t] or t ~= nil and string.find(t, "Forest", 1, true) ~= nil and "woods" or nil
    end
    return kind, town
end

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
        local kind = HN.tryOnce("where.kindAt", Where.kindAt, def, x, y) or Where.kind(def)
        what = getText("IGUI_HNT_found_" .. kind)
        if Where.DULL[kind] then by = HN.tryOnce("where.near", Where.near, x, y) end
        if by ~= nil then what = T("by", what, T("the_" .. by)) end
    elseif street ~= nil and other ~= nil then
        what, street = T("corner", street, other), nil
    else what = T(ground or "spot") end
    if street ~= nil then what = T(d <= Where.ON and "on" or "off", what, street) end
    local how, name, way = town(x, y, built)
    if how == "side" and by ~= nil and street ~= nil then how = "in" end
    return T(how .. (how ~= "in" and not named and "0" or ""), what, name, way)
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
