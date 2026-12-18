-- Human Nature: the room-and-door map (route-map-proposal.md, step 1: the map only).
-- For each building a survivor needs: its rooms, and every door and window that joins
-- two rooms or a room and the outside. Later steps plan routes over it (a few dozen
-- links instead of thousands of squares) and keep each survivor's own memory of what
-- they saw (locked doors, boarded windows) in their record. This step builds the map
-- and logs it; walking doesn't use it yet.
--
-- Read from the game (42.23 jar, all exposed to Lua):
--  * IsoGridSquare:getBuilding() -> IsoBuilding; :getDef() -> BuildingDef with getID()
--    and getRooms() (an ArrayList of RoomDef, every floor).
--  * RoomDef: getID(), getName(), getZ(), getRects() (ArrayList of RoomRect).
--    RoomRect: getX(), getY(), getW(), getH(); getX2() = x + w, so x2 is one past.
--  * IsoGridSquare:getRoom() -> IsoRoom (nil outside); :getRoomDef() -> RoomDef.
--  * getDoorTo / getWindowTo between two squares, as HN_Walk uses them.
--
-- Built only when a survivor needs it (Joe, Dec 17): never at load, never for every
-- survivor or every walk order. The route planner (step 2) asks for a building when a
-- walk has to get through it; until then only the debug command builds one. Built from
-- the layout only, nothing saved: read fresh each session (Joe, Dec 17).
-- Only the edge squares of each room's rectangles are looked at: a 6x6 room has 20
-- edge squares, each checked toward its outside neighbors. A building is built a few
-- rooms per brain pass (RouteMap.ROOMS_PER_PASS), so a big one never lands in one frame.
-- Call rate: request() is a table lookup; update() runs on brain passes (~4/s) only
-- while a building is waiting to be built; nothing per tick otherwise.

local HN = require "HumanNature/HN_Core"

local RouteMap = {}
HN.RouteMap = RouteMap

RouteMap.ROOMS_PER_PASS = 4
RouteMap.maps = {}   -- building id -> map
RouteMap.queue = {}  -- building ids waiting to be built, oldest first

local function key(ax, ay, bx, by, z)
    if ax > bx or (ax == bx and ay > by) then ax, ay, bx, by = bx, by, ax, ay end
    return ax .. "," .. ay .. ">" .. bx .. "," .. by .. "," .. z
end

-- The building map for a square, or nil (outside, or not built yet). Asking for it
-- queues the building if it isn't known. Cheap: two calls and a table lookup. Call it
-- only where a survivor needs the map, never on load or on every walk order.
function RouteMap.request(sq)
    if sq == nil then return nil end
    local b = sq:getBuilding()
    if b == nil then return nil end
    local def = b:getDef()
    if def == nil then return nil end
    local id = def:getID()
    local m = RouteMap.maps[id]
    if m == nil then
        local rooms = def:getRooms()
        m = { id = id, def = def, rooms = {}, roomCount = 0, links = {}, linkCount = 0,
              doors = 0, windows = 0, outside = 0, missing = 0, next = 0, total = rooms:size(),
              built = false, ms = 0, name = nil }
        RouteMap.maps[id] = m
        RouteMap.queue[#RouteMap.queue + 1] = id
    end
    if m.built then return m end
    return nil
end

-- What links two squares: "door", "window" or nil, and the object.
local function crossing(a, b)
    local d = a:getDoorTo(b)
    if d ~= nil then return "door", d end
    local w = a:getWindowTo(b)
    if w ~= nil then return "window", w end
    return nil, nil
end

-- The room id on a square, or "out".
local function roomOf(sq)
    local r = sq:getRoom()
    if r == nil then return "out" end
    local rd = r:getRoomDef()
    if rd == nil then return "out" end
    return rd:getID()
end

local function addLink(m, kind, obj, ax, ay, bx, by, z, roomA, roomB)
    local k = key(ax, ay, bx, by, z)
    if m.links[k] ~= nil then return end -- seen from the other room already
    m.links[k] = { kind = kind, obj = obj, ax = ax, ay = ay, bx = bx, by = by, z = z, a = roomA, b = roomB }
    m.linkCount = m.linkCount + 1
    if kind == "door" then m.doors = m.doors + 1 else m.windows = m.windows + 1 end
    if roomA == "out" or roomB == "out" then m.outside = m.outside + 1 end
end

-- The edge squares of one room, each checked toward the neighbor outside its rectangle.
local function scanRoom(m, rd)
    local cell = getCell()
    local z = rd:getZ()
    local rid = rd:getID()
    m.rooms[rid] = { name = rd:getName(), z = z }
    m.roomCount = m.roomCount + 1
    local rects = rd:getRects()
    for ri = 0, rects:size() - 1 do
        local r = rects:get(ri)
        local x0, y0, x1, y1 = r:getX(), r:getY(), r:getX() + r:getW() - 1, r:getY() + r:getH() - 1
        for x = x0, x1 do
            for y = y0, y1 do
                if x == x0 or x == x1 or y == y0 or y == y1 then
                    local a = cell:getGridSquare(x, y, z)
                    if a == nil then
                        m.missing = m.missing + 1
                    else
                        for k = 1, 4 do
                            local dx, dy = 0, 0
                            if k == 1 then dx = -1 elseif k == 2 then dx = 1 elseif k == 3 then dy = -1 else dy = 1 end
                            local nx, ny = x + dx, y + dy
                            if nx < x0 or nx > x1 or ny < y0 or ny > y1 then
                                local b = cell:getGridSquare(nx, ny, z)
                                if b ~= nil then
                                    local kind, obj = crossing(a, b)
                                    if kind ~= nil then
                                        local other = roomOf(b)
                                        if other ~= rid then addLink(m, kind, obj, x, y, nx, ny, z, rid, other) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- One brain pass of building work: up to ROOMS_PER_PASS rooms of the oldest waiting
-- building.
function RouteMap.update()
    local id = RouteMap.queue[1]
    if id == nil then return end
    local m = RouteMap.maps[id]
    local t0 = getTimestampMs()
    local rooms = m.def:getRooms()
    local stop = math.min(m.next + RouteMap.ROOMS_PER_PASS, m.total)
    while m.next < stop do
        local rd = rooms:get(m.next)
        if m.name == nil then m.name = rd:getName() end
        scanRoom(m, rd)
        m.next = m.next + 1
    end
    m.ms = m.ms + (getTimestampMs() - t0)
    if m.next >= m.total then
        m.built = true
        table.remove(RouteMap.queue, 1)
        HN.dlog("[route map] building " .. tostring(id) .. " (" .. tostring(m.name) .. "): " .. m.roomCount ..
            " rooms, " .. m.doors .. " doors, " .. m.windows .. " windows, " .. m.outside .. " to the outside, built in " ..
            m.ms .. " ms" .. (m.missing > 0 and (", " .. m.missing .. " squares not loaded") or ""))
    end
end

function RouteMap.busy()
    return RouteMap.queue[1] ~= nil
end

-- New session: forget everything (the layout is read fresh each session).
function RouteMap.reset()
    RouteMap.maps = {}
    RouteMap.queue = {}
end

-- Console / debug menu: the map of the building at (x, y, z), built now if needed.
function RouteMap.describe(x, y, z)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
    if sq == nil or sq:getBuilding() == nil then
        print(HN.TAG .. " [route map] not inside a building")
        return
    end
    RouteMap.request(sq)
    local id = sq:getBuilding():getDef():getID()
    local m = RouteMap.maps[id]
    while not m.built do RouteMap.update() end -- on command only: finish it now
    print(HN.TAG .. " [route map] building " .. tostring(id) .. " (" .. tostring(m.name) .. "): " .. m.roomCount ..
        " rooms, " .. m.doors .. " doors, " .. m.windows .. " windows, " .. m.outside .. " to the outside, built in " .. m.ms .. " ms")
    local n = 0
    for _, l in pairs(m.links) do
        n = n + 1
        if n > 40 then print(HN.TAG .. " [route map]   ...") break end
        local ra = m.rooms[l.a] and m.rooms[l.a].name or tostring(l.a)
        local rb = (l.b == "out") and "outside" or (m.rooms[l.b] and m.rooms[l.b].name or "room " .. tostring(l.b))
        print(HN.TAG .. " [route map]   " .. l.kind .. " " .. l.ax .. "," .. l.ay .. " > " .. l.bx .. "," .. l.by .. "," .. l.z ..
            ": " .. ra .. " - " .. rb)
    end
end

return RouteMap
