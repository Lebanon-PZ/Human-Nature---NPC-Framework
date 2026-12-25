-- The body of tests/test_livingworld.lua (see there). Everything of the main test's fake game is
-- in reach here: H, LUA, startSession, placePlayer, worldHours, timeOfDay, jlist, SandboxVars ...

---------------------------------------------------------------------------
-- A fake map: zones (roads, towns, water), how thick the dead are, buildings
---------------------------------------------------------------------------
LW = { zones = {}, dead = {}, defs = {}, asked = 0 }
local function hits(z, x, y, w, h) return z.x < x + w and z.x + z.w > x and z.y < y + h and z.y + z.h > y end
function LW.clear()
    LW.zones, LW.dead, LW.defs, LW.asked = {}, {}, {}, 0
end
function LW.rect(kind, x, y, w, h)
    local z = { x = x, y = y, w = w, h = h }
    z.obj = H.java("Zone", { getType = function() return kind end, getX = function() return x end, getY = function() return y end,
        getWidth = function() return w end, getHeight = function() return h end,
        isRectangle = function() return true end, isPolyline = function() return false end })
    LW.zones[#LW.zones + 1] = z
    return z
end
function LW.line(kind, pts)
    local x0, y0, x1, y1 = pts[1], pts[2], pts[1], pts[2]
    for i = 1, #pts, 2 do x0, x1, y0, y1 = math.min(x0, pts[i]), math.max(x1, pts[i]), math.min(y0, pts[i + 1]), math.max(y1, pts[i + 1]) end
    local z = { x = x0, y = y0, w = x1 - x0 + 1, h = y1 - y0 + 1 }
    z.obj = H.java("Zone", { getType = function() return kind end, getX = function() return z.x end, getY = function() return z.y end,
        getWidth = function() return z.w end, getHeight = function() return z.h end,
        isRectangle = function() return false end, isPolyline = function() return true end,
        getPointsToLua = function() return jlist(pts) end })
    LW.zones[#LW.zones + 1] = z
    return z
end
-- how thick the dead are in a box: 0 to 255, as the map has it
function LW.thick(x, y, w, h, v) LW.dead[#LW.dead + 1] = { x = x, y = y, w = w, h = h, v = v } end
function LW.grid()
    return H.java("IsoMetaGrid", {
        getZonesIntersecting = function(_, x, y, z, w, h)
            LW.asked = LW.asked + 1
            local out = {}
            for _, zn in ipairs(LW.zones) do if hits(zn, x, y, w, h) then out[#out + 1] = zn.obj end end
            return jlist(out)
        end,
        getChunkDataFromTile = function(_, x, y)
            local v = 0
            for _, d in ipairs(LW.dead) do if x >= d.x and x < d.x + d.w and y >= d.y and y < d.y + d.h then v = d.v end end
            return H.java("IsoMetaChunk", { getUnadjustedZombieIntensity = function() return v end })
        end,
        getBuildingsIntersecting = function(_, x, y, w, h, out)
            for _, d in ipairs(LW.defs) do if hits(d, x, y, w, h) then out.put(d.def) end end
        end,
        getBuildingAt = function(_, x, y)
            for _, d in ipairs(LW.defs) do if x >= d.x and x < d.x + d.w and y >= d.y and y < d.y + d.h then return d.def end end
            return nil
        end,
    })
end
function LW.world()
    local g = LW.grid()
    getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return g end, getWorld = function() return "LWTest" end }) end
end
-- the living-world files, loaded afresh on top of a new session
function LW.session()
    local HN = startSession()
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World" }) do
        package.loaded["HumanNature/HN_" .. m] = nil
        local f = io.open(LUA .. "/shared/HumanNature/HN_" .. m .. ".lua", "r")
        if f ~= nil then
            f:close()
            require("HumanNature/HN_" .. m)
        end
    end
    HN.Grey.exact = true
    return HN
end
-- does a route pass within r tiles of (x, y)?
function LW.passes(path, x, y, r)
    for p = 1, #path - 3, 2 do
        local ax, ay, bx, by = path[p], path[p + 1], path[p + 2], path[p + 3]
        local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 4))
        for s = 0, n do
            local px, py = ax + (bx - ax) * s / n, ay + (by - ay) * s / n
            if (px - x) ^ 2 + (py - y) ^ 2 <= r * r then return true end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- 0. The new files keep Kahlua's rules: no bare %, no next(), no "%.2f"
---------------------------------------------------------------------------
do
    local bad, read = {}, 0
    for _, f in ipairs({ "shared/HumanNature/HN_Roads", "shared/HumanNature/HN_News", "shared/HumanNature/HN_Trace", "shared/HumanNature/HN_Happen",
            "shared/HumanNature/HN_Travel", "shared/HumanNature/HN_World", "client/HumanNature/HN_WorldTest" }) do
        local h = io.open(LUA .. "/" .. f .. ".lua", "r")
        if h ~= nil then
            read = read + 1
            local n = 0
            for line in h:lines() do
                n = n + 1
                local code = string.gsub(string.gsub(line, "%-%-.*$", ""), '"[^"]*"', '""')
                if string.find(code, "[%w_%)%]]%s*%%%s*[%w_%(]") then bad[#bad + 1] = f .. ":" .. n .. " (bare %)" end
                if string.find(code, "%f[%w_]next%s*%(") then bad[#bad + 1] = f .. ":" .. n .. " (next)" end
                if string.find(line, "string%.format%(.*%%%.%d") then bad[#bad + 1] = f .. ":" .. n .. " (%.Nf)" end
            end
            h:close()
        end
    end
    H.expect(read >= 1, "the living-world files were read for the check (" .. read .. ")")
    H.expect(#bad == 0, "no bare %, next() or \"%.2f\" in the living-world files (" .. table.concat(bad, ", ") .. ")")
end

---------------------------------------------------------------------------
-- 1. Roads (W1): the map on paper
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 12, 12
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    local HN = LW.session()
    local R = HN.Roads
    local realZ = SandboxVars.Zombies

    -- a road from west to east, 100 tiles north of where they stand and where they go
    LW.rect("Nav", 1000, 1018, 1000, 4)
    local j = R.route(1000, 1100, 2000, 1100)
    H.expect(j.done and not j.straight, "a route is found")
    H.expect(LW.passes(j.path, 1500, 1020, 6), "it goes by the road, 100 tiles off the straight line (" .. table.concat(j.path, ",") .. ")")
    H.expect(j.path[1] == 1000 and j.path[2] == 1100 and j.path[#j.path - 1] == 2000 and j.path[#j.path] == 1100, "from where they stand to where they go, to the tile")
    H.expect(j.road > 0.6, "most of it is road (" .. tostring(j.road) .. ")")
    H.expect(j.len > 1100 and j.len < 1400, "and it is as long as that walk (" .. math.floor(j.len) .. " tiles)")
    local onRoad = true
    for p = 3, #j.path - 2, 2 do
        local road = R.kind(j.path[p], j.path[p + 1])
        if road and (j.path[p + 1] < 1018 or j.path[p + 1] > 1021) then onRoad = false end
    end
    H.expect(onRoad, "a stop in a road square is on the road itself, not in the middle of the square")
    H.expect(#j.path <= 2 * 30, "a straight road is a stop every few squares, not every one (" .. #j.path / 2 .. " stops)")

    -- the road goes the wrong way: across country
    local k = R.route(1500, 1100, 1500, 1900)
    H.expect(k.done and not k.straight and k.road < 0.2, "a road that goes the wrong way is left alone (" .. tostring(k.road) .. ")")
    H.expect(k.len >= 800 and k.len < 900, "straight across country (" .. math.floor(k.len) .. " tiles)")

    -- the kind of a spot
    LW.rect("TownZone", 3000, 3000, 200, 200)
    local road, town, water = R.kind(1500, 1019)
    H.expect(road and not town and not water, "a tile on the road: road")
    road, town = R.kind(3100, 3100)
    H.expect(town and not road, "a tile in town: town")
    road, town, water = R.kind(5000, 5000)
    H.expect(not road and not town and not water, "open country: none of them")

    -- a river with a bridge: the bridge sooner than the water
    LW.line("WaterFlow", { 6000, 4000, 6000, 8000 })
    LW.rect("Nav", 5900, 6200, 200, 8)
    local b = R.route(5800, 6000, 6200, 6000)
    H.expect(b.done and not b.straight and LW.passes(b.path, 6000, 6204, 10), "a river: over the bridge 200 tiles down, not through the water")
    local s = R.route(5800, 4600, 6200, 4600)
    H.expect(s.done and not LW.passes(s.path, 6000, 6204, 300), "no bridge near: through the water after all")

    -- a road that is a line of points (the game's diagonal roads)
    LW.line("Nav", { 9000, 9000, 9400, 9400, 9800, 9400 })
    local d = R.route(9000, 9040, 9800, 9440)
    H.expect(d.done and d.road > 0.6 and LW.passes(d.path, 9400, 9400, 12), "a road drawn as a line is a road")

    -- a bit at a time: the map first, a few cells a call; then the search
    LW.rect("Nav", 20000, 20000, 1200, 8)
    LW.asked = 0
    local w = R.plan(20000, 20000, 21200, 20000)
    local calls, most, before = 0, 0, 0
    while not R.work(w, 40) do
        calls = calls + 1
        most = math.max(most, LW.asked - before)
        before = LW.asked
        if calls > 5000 then break end
    end
    H.expect(w.done and calls > 3, "a long route takes several calls (" .. calls .. ")")
    H.expect(most <= R.LOADS, "and never reads more than " .. R.LOADS .. " cells of the map in one (" .. most .. ")")
    H.expect(w.n <= 200, "along a road the search goes straight for it (" .. tostring(w.n) .. " squares looked at)")
    local asked = LW.asked
    R.route(20000, 20000, 21200, 20000)
    H.expect(LW.asked == asked, "the map is read once: the same route again asks the game nothing")

    -- a long way with no road at all still comes out, within the limit
    local far = R.route(30000, 30000, 30900, 30700)
    H.expect(far.done and far.len >= 1100 and far.len < 1400, "900 by 700 tiles of open country: a way of about that length (" .. math.floor(far.len) .. ", " .. tostring(far.n) .. " squares)")

    -- the dead, by the game's map and the world's setting
    LW.thick(1000, 1000, 500, 500, 255)
    SandboxVars.Zombies = 4
    H.expect(R.dead(1100, 1100) == 1 and R.dead(5000, 5000) == 0, "how thick the dead are is the map's own number")
    SandboxVars.Zombies = 1
    H.expect(R.dead(1100, 1100) == 4, "times the world's setting: insane, four times")
    SandboxVars.Zombies = 6
    H.expect(R.dead(1100, 1100) == 0, "none: nothing")
    SandboxVars.Zombies = realZ

    -- a game without the call: said once, and everything is open country
    R.reset()
    local g = H.java("IsoMetaGrid", {})
    getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return g end }) end
    H.clear()
    local n = R.route(1000, 1100, 2000, 1100)
    R.route(1000, 1100, 2000, 1100)
    H.expect(n.done and n.road == 0, "the game has no such call: a way all the same, with no roads")
    H.expect(H.count("roads.read failed") == 1, "and it is said once")
    HN.disabled["roads.read"] = nil
    LW.world()
end

H.done()
