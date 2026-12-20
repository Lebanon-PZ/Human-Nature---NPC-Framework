-- Human Nature: the room-and-door map (route-map-proposal.md, step 1: the map only).
-- For each building a survivor needs: its rooms, and every door and window that joins
-- two rooms or a room and the outside. Later steps plan routes over it (a few dozen
-- links instead of thousands of squares) and keep each survivor's own memory of what
-- they saw (locked doors, boarded windows) in their record. This step builds the map
-- and logs it. Step 2 (v0.1.14): RouteMap.plan() picks the cheapest chain of doors and
-- windows from one room to another, and HN_Walk walks it one stop at a time.
--
-- Read from the game (42.23 jar, all exposed to Lua):
--  * IsoGridSquare:getBuilding() -> IsoBuilding; :getDef() -> BuildingDef with getID()
--    and getRooms() (an ArrayList of RoomDef, every floor).
--  * RoomDef: getID(), getName(), getZ(), getRects() (ArrayList of RoomRect).
--    RoomRect: getX(), getY(), getW(), getH(); getX2() = x + w, so x2 is one past.
--  * IsoGridSquare:getRoom() -> IsoRoom (nil outside); :getRoomDef() -> RoomDef.
--  * getDoorTo / getWindowTo between two squares, as HN_Walk uses them.
--  * Room and building ids are Java longs, and some are bigger than a Lua number can
--    hold exactly (v0.1.13 test: a building id logged as 1.0696229503631392E16), so two
--    rooms could end up with the same number. getIDString() gives the exact id as text;
--    that is the key used here.
--
-- Built only when a survivor needs it (Joe, Dec 17): never at load, never for every
-- survivor or every walk order. The route planner (step 2) asks for a building when a
-- walk has to get through it; until then only the debug command builds one. Built from
-- the layout only, nothing saved: read fresh each session (Joe, Dec 17).
-- Only the edge squares of each room's rectangles are looked at: a 6x6 room has 20
-- edge squares, each checked toward its outside neighbors. A building is built a few
-- rooms per brain pass (RouteMap.ROOMS_PER_PASS), so a big one never lands in one frame.
-- v0.1.45: an opening with no door in it (a doorway whose door is gone, two rooms with
-- no wall between them, a garage's open side) is a link too, kind "opening", cost 0.
-- Until then the planner only knew doors and windows, which was fine while it was only
-- asked after a walk got stuck; now every walk between rooms is planned before the
-- first step (HN_Walk), and without openings it would send a survivor out the front
-- door and in by a window to reach the next room through an open archway.
-- IsoGridSquare:isWallTo(other) is the game's "a wall stands on this edge" (a window
-- frame with no window is not a wall); isWindowTo is the window-wall flag. A low fence
-- reads as a wall here, so it is no link: the game's own route still hops it.
-- Building cost: for an edge square with no door or window toward a neighbor in
-- another place, 2 to 4 more calls, once per building per session.
-- Call rate: request() is a table lookup; update() runs on brain passes (~4/s) only
-- while a building is waiting to be built; nothing per tick otherwise.

-- v0.1.76, a building that changes (Joe: "will a survivor see a new route if the route
-- changes ahead?"). Read from the 42.23 jar and the game's Lua: in single player the
-- game announces only removals: OnObjectAboutToBeRemoved and OnTileRemoved
-- (IsoGridSquare.RemoveTileObject: a wall, door or window taken away) and
-- OnDestroyIsoThumpable (a built wall or door broken). Building a wall or door,
-- barricading and smashing a window fire no event. So:
--  * a removal in a building drops its map; it is built again the next time a
--    survivor needs it, and walks through it plan again (RouteMap.markChanged);
--  * a map older than RouteMap.MAX_AGE_MIN game minutes is built again when next
--    needed: that is how a new wall or door gets in (Joe's one-hour rule for doors
--    seen locked, the same idea);
--  * barricades, locks and smashed windows are read live from the game whenever a
--    link is costed, and HN_Walk now re-checks every stop left on a plan at each
--    stop, and whether an opening has had a wall put in it.
-- Call rate: the removal events: a table lookup unless the object is in a building
-- whose map we hold (then 3 game calls and the drop); the age check: one world-clock
-- read per map asked for.

local HN = require "HumanNature/HN_Core"

local RouteMap = {}
HN.RouteMap = RouteMap

RouteMap.MAX_AGE_MIN = 60    -- a map this many game minutes old is built again when next needed
RouteMap.changes = 0         -- maps dropped this session because their building changed (tests, probe)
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
    return (RouteMap.mapFor(sq, true))
end

-- The built map for a square's building (nil outside, or when not built yet), and
-- whether the square has a building whose map is not built yet. queue: ask for it to
-- be built (only where a survivor needs it).
function RouteMap.mapFor(sq, queue)
    if sq == nil then return nil, false end
    local b = sq:getBuilding()
    if b == nil then return nil, false end
    local def = b:getDef()
    if def == nil then return nil, false end
    local id = def:getIDString()
    local m = RouteMap.maps[id]
    if m ~= nil and m.built and m.builtAt ~= nil and RouteMap.worldMinutes() - m.builtAt > RouteMap.MAX_AGE_MIN then
        RouteMap.drop(id) -- old: built again from the building as it is now
        m = nil
    end
    if m == nil and queue then
        local rooms = def:getRooms()
        m = { id = id, def = def, rooms = {}, roomCount = 0, links = {}, linkCount = 0, byRoom = {},
              doors = 0, windows = 0, openings = 0, outside = 0, missing = 0, next = 0, total = rooms:size(),
              built = false, ms = 0, name = nil }
        RouteMap.maps[id] = m
        RouteMap.queue[#RouteMap.queue + 1] = id
    end
    if m ~= nil and m.built then return m, false end
    return nil, true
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
    return rd:getIDString()
end
RouteMap.roomOf = roomOf

local function addLink(m, kind, obj, ax, ay, bx, by, z, roomA, roomB)
    local k = key(ax, ay, bx, by, z)
    if m.links[k] ~= nil then return end -- seen from the other room already
    local l = { kind = kind, obj = obj, ax = ax, ay = ay, bx = bx, by = by, z = z, a = roomA, b = roomB }
    m.links[k] = l
    m.linkCount = m.linkCount + 1
    -- each place's own list of links, for the planner
    if m.byRoom[roomA] == nil then m.byRoom[roomA] = {} end
    if m.byRoom[roomB] == nil then m.byRoom[roomB] = {} end
    local la, lb = m.byRoom[roomA], m.byRoom[roomB]
    la[#la + 1] = l
    lb[#lb + 1] = l
    if kind == "door" then m.doors = m.doors + 1
    elseif kind == "window" then m.windows = m.windows + 1
    else m.openings = m.openings + 1 end
    if roomA == "out" or roomB == "out" then m.outside = m.outside + 1 end
end

-- The edge squares of one room, each checked toward the neighbor outside its rectangle.
local function scanRoom(m, rd)
    local cell = getCell()
    local z = rd:getZ()
    local rid = rd:getIDString()
    m.rooms[rid] = { name = rd:getName(), z = z }
    m.roomCount = m.roomCount + 1
    local rects = rd:getRects()
    for ri = 0, rects:size() - 1 do
        local r = rects:get(ri)
        local x0, y0, x1, y1 = r:getX(), r:getY(), r:getX() + r:getW() - 1, r:getY() + r:getH() - 1
        -- (v0.1.93) the middle of the room's first rectangle: where to stand in it (hiding)
        if ri == 0 then m.rooms[rid].cx, m.rooms[rid].cy = math.floor((x0 + x1) / 2), math.floor((y0 + y1) / 2) end
        -- (v0.1.82) the box round the rooms themselves, for walking round the building
        -- (HN_Walk planRound). The building's own outline box also takes in its
        -- outdoor areas (a shop's forecourt), so a spot out front reads as "inside".
        if m.bx0 == nil or x0 < m.bx0 then m.bx0 = x0 end
        if m.by0 == nil or y0 < m.by0 then m.by0 = y0 end
        if m.bx2 == nil or x1 + 1 > m.bx2 then m.bx2 = x1 + 1 end
        if m.by2 == nil or y1 + 1 > m.by2 then m.by2 = y1 + 1 end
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
                                    local other = roomOf(b)
                                    if other ~= rid then
                                        -- no door, no window, no wall: an opening
                                        if kind == nil and not a:isWallTo(b) and not a:isWindowTo(b)
                                                and a:isFree(false) and b:isFree(false) then
                                            kind = "opening"
                                        end
                                        if kind ~= nil then addLink(m, kind, obj, x, y, nx, ny, z, rid, other) end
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
    if m == nil then table.remove(RouteMap.queue, 1) return end -- dropped while waiting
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
        m.builtAt = RouteMap.worldMinutes()
        table.remove(RouteMap.queue, 1)
        HN.dlog("[route map] building " .. tostring(id) .. " (" .. tostring(m.name) .. "): " .. m.roomCount ..
            " rooms, " .. m.doors .. " doors, " .. m.windows .. " windows, " .. m.outside .. " to the outside, built in " ..
            m.ms .. " ms" .. (m.openings > 0 and (", " .. m.openings .. " openings with no door") or "") .. (m.missing > 0 and (", " .. m.missing .. " squares not loaded") or ""))
    end
end

-- Does the line from (ax, ay) to (bx, by) pass through the box?
function RouteMap.hitsBox(ax, ay, bx, by, x0, y0, x2, y2)
    local t0, t1 = 0, 1
    local dx, dy = bx - ax, by - ay
    for k = 1, 4 do
        local p, q
        if k == 1 then p, q = -dx, ax - x0 elseif k == 2 then p, q = dx, x2 - ax
        elseif k == 3 then p, q = -dy, ay - y0 else p, q = dy, y2 - ay end
        if p == 0 then
            if q <= 0 then return false end
        else
            local r = q / p
            if p < 0 then
                if r > t1 then return false end
                if r > t0 then t0 = r end
            else
                if r < t0 then return false end
                if r < t1 then t1 = r end
            end
        end
    end
    return t0 < t1
end

-- (v0.1.86, Joe's log: with a door 8 tiles along the same wall, a survivor planned for
-- one on the far side of the house, "just as near" as the crow flies) How far is the
-- walk between two squares outside, when the box x0..x2, y0..y2 round a building's
-- rooms may stand between them? The straight line when it misses the box; else the
-- shorter way round by the box's corners. A guess for weighing doors against each
-- other, not a route: a handful of sums, no game calls.
local cX, cY, cG = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local BIG = 1e9
function RouteMap.roundBox(ax, ay, bx, by, x0, y0, x2, y2)
    ax, ay, bx, by = ax + 0.5, ay + 0.5, bx + 0.5, by + 0.5
    local straight = math.sqrt(HN.dist2(ax, ay, bx, by))
    local e = 0.05
    local hx0, hy0, hx2, hy2 = x0 + e, y0 + e, x2 - e, y2 - e
    if not RouteMap.hitsBox(ax, ay, bx, by, hx0, hy0, hx2, hy2) then return straight end
    -- the squares one step out from the corners, clockwise from the north-west
    cX[1], cY[1] = x0 - 0.5, y0 - 0.5
    cX[2], cY[2] = x2 + 0.5, y0 - 0.5
    cX[3], cY[3] = x2 + 0.5, y2 + 0.5
    cX[4], cY[4] = x0 - 0.5, y2 + 0.5
    for c = 1, 4 do
        cG[c] = BIG
        if not RouteMap.hitsBox(cX[c], cY[c], bx, by, hx0, hy0, hx2, hy2) then cG[c] = math.sqrt(HN.dist2(cX[c], cY[c], bx, by)) end
    end
    for _ = 1, 3 do
        for c = 1, 4 do
            for s = 1, 3, 2 do
                local o = HN.mod(c + s - 1, 4) + 1 -- the corner after it, and the one before
                if cG[o] < BIG then
                    local v = math.sqrt(HN.dist2(cX[c], cY[c], cX[o], cY[o])) + cG[o]
                    if v < cG[c] then cG[c] = v end
                end
            end
        end
    end
    local best = BIG
    for c = 1, 4 do
        if cG[c] < BIG and not RouteMap.hitsBox(ax, ay, cX[c], cY[c], hx0, hy0, hx2, hy2) then
            local v = math.sqrt(HN.dist2(ax, ay, cX[c], cY[c])) + cG[c]
            if v < best then best = v end
        end
    end
    if best >= BIG then return straight end -- (an end inside the box: no better guess)
    return best
end

-- Step 2: the cheapest chain of doors and windows from (sx, sy) in startRoom to
-- (gx, gy) in goalRoom, on floor z. Places are rooms plus "out"; m1 and m2 are the
-- built maps of the two buildings involved (either may be nil, or both the same).
-- costFn(link, ctx, allowSmash) gives a link's cost in extra tiles as it is right now,
-- or nil when it can't be used (barricaded, locked, tried already). Walking between two
-- links of the same place is counted as a straight line (proposal).
-- Returns the first link to take, its side (0: stand on the a square and cross to b;
-- 1: the other way), the number of stops, and the chain as text for the log. nil when
-- there is no chain.
-- Call rate: only when a walk is ordered or stuck, or a survivor has just crossed a
-- planned stop. Never on a timer. Cost: each usable link is looked at once per place
-- it touches; a store has tens of links.
function RouteMap.plan(m1, m2, startRoom, goalRoom, sx, sy, gx, gy, z, costFn, ctx, allowSmash)
    local nLink, nSide, nDist, nPrev, nDone = {}, {}, {}, {}, {}
    local base, costs, count = {}, {}, 0
    local bestTotal, bestNode = nil, nil

    -- the walk between two squares of place R: a straight line, but outside it goes
    -- round the building (RouteMap.roundBox)
    local function walk(R, ax, ay, bx, by)
        local d = math.sqrt(HN.dist2(ax, ay, bx, by))
        if R ~= "out" then return d end
        if m1 ~= nil and m1.bx0 ~= nil then
            local r = RouteMap.roundBox(ax, ay, bx, by, m1.bx0, m1.by0, m1.bx2, m1.by2)
            if r > d then d = r end
        end
        if m2 ~= nil and m2 ~= m1 and m2.bx0 ~= nil then
            local r = RouteMap.roundBox(ax, ay, bx, by, m2.bx0, m2.by0, m2.bx2, m2.by2)
            if r > d then d = r end
        end
        return d
    end

    -- from (px, py) in place R, through every usable link of R
    local function offer(R, px, py, d, from)
        for pass = 1, 2 do
            local m = m1
            if pass == 2 then m = m2 end
            local list = nil
            if m ~= nil and (pass == 1 or m2 ~= m1) then list = m.byRoom[R] end
            if list ~= nil then
                for i = 1, #list do
                    local l = list[i]
                    if l.z == z and (from == nil or nLink[from] ~= l) then
                        local c = costs[l]
                        if c == nil then
                            c = costFn(l, ctx, allowSmash)
                            if c == nil then c = false end
                            costs[l] = c
                        end
                        -- (l.shutOut, v0.1.79: a door the survivor found locked from
                        -- outside is no way in, but still a way out from its room)
                        if c ~= false and not (l.shutOut and R == "out") then
                            local side, nx, ny = 0, l.ax, l.ay
                            if l.a ~= R then side, nx, ny = 1, l.bx, l.by end
                            local nd = d + walk(R, px, py, nx, ny) + c + 1
                            local b0 = base[l]
                            if b0 == nil then
                                b0 = count + 1
                                base[l] = b0
                                count = count + 2
                                nLink[b0], nLink[b0 + 1] = l, l
                                nSide[b0], nSide[b0 + 1] = 0, 1
                            end
                            local k = b0 + side
                            if not nDone[k] and (nDist[k] == nil or nd < nDist[k]) then
                                nDist[k] = nd
                                nPrev[k] = from
                            end
                        end
                    end
                end
            end
        end
    end

    offer(startRoom, sx, sy, 0, nil)
    while true do
        local k, kd = nil, nil
        for i = 1, count do
            if not nDone[i] and nDist[i] ~= nil and (kd == nil or nDist[i] < kd) then k, kd = i, nDist[i] end
        end
        if k == nil or (bestTotal ~= nil and kd >= bestTotal) then break end
        nDone[k] = true
        local l = nLink[k]
        local R, px, py = l.b, l.bx, l.by -- where this crossing lands
        if nSide[k] == 1 then R, px, py = l.a, l.ax, l.ay end
        if R == goalRoom then
            local total = kd + walk(R, px, py, gx, gy)
            if bestTotal == nil or total < bestTotal then bestTotal, bestNode = total, k end
        else
            offer(R, px, py, kd, k)
        end
    end
    if bestNode == nil then return nil end
    -- walk the chain back to its first link
    local chain, hops, first = {}, 0, bestNode
    local k = bestNode
    while k ~= nil do
        hops = hops + 1
        chain[hops] = k
        first = k
        k = nPrev[k]
    end
    local text, steps = "", {}
    for i = hops, 1, -1 do
        local l = nLink[chain[i]]
        if text ~= "" then text = text .. ", then " end
        text = text .. l.kind .. " " .. l.ax .. "," .. l.ay
        steps[#steps + 1] = { l = l, side = nSide[chain[i]] }
    end
    -- (v0.1.75) steps: the whole chain, first to last, so a walk can keep to it
    return nLink[first], nSide[first], hops, text, steps, bestTotal
end

function RouteMap.worldMinutes()
    return getGameTime():getWorldAgeHours() * 60
end

-- Forget a building's map (and stop building it): the next survivor who needs it
-- gets a fresh one.
function RouteMap.drop(id)
    RouteMap.maps[id] = nil
    for i = #RouteMap.queue, 1, -1 do
        if RouteMap.queue[i] == id then table.remove(RouteMap.queue, i) end
    end
end

-- Something in a building was taken away or broken. Only buildings we hold a map of
-- are looked at further.
function RouteMap.markChanged(obj)
    if obj == nil then return end
    local any = false -- (Kahlua has no next(): a loop that stops at the first map)
    for _ in pairs(RouteMap.maps) do any = true break end
    if not any then return end
    local sq = obj:getSquare()
    if sq == nil then return end
    local b = sq:getBuilding()
    if b == nil then return end
    local def = b:getDef()
    if def == nil then return end
    local id = def:getIDString()
    if RouteMap.maps[id] == nil then return end
    RouteMap.drop(id)
    RouteMap.changes = RouteMap.changes + 1
    HN.dlog("[route map] building " .. tostring(id) .. " changed: its map is built again when next needed")
end

local function onRemoved(obj) HN.tryOnce("routemap.changed", RouteMap.markChanged, obj) end
for _, ev in ipairs({ "OnObjectAboutToBeRemoved", "OnTileRemoved", "OnDestroyIsoThumpable" }) do
    if Events ~= nil and Events[ev] ~= nil then Events[ev].Add(onRemoved) end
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
    local id = sq:getBuilding():getDef():getIDString()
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
