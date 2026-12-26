-- The body of tests/test_livingworld.lua (see there). Everything of the main test's fake game is
-- in reach here: H, LUA, startSession, placePlayer, worldHours, timeOfDay, jlist, SandboxVars ...

---------------------------------------------------------------------------
-- A fake map: zones (roads, towns, water), how thick the dead are, buildings
---------------------------------------------------------------------------
LW = { zones = {}, dead = {}, defs = {}, asked = 0 }
local function hits(z, x, y, w, h) return z.x < x + w and z.x + z.w > x and z.y < y + h and z.y + z.h > y end
LW.cells = { 0, 0, 400, 400 } -- the map, in cells of 256 tiles: from and to
function LW.clear()
    LW.zones, LW.dead, LW.defs, LW.asked = {}, {}, {}, 0
    LW.cells = { 0, 0, 400, 400 }
end
-- a building of the map: rooms by name, 5 tiles square each, in a row. more: { seen, mine }
function LW.house(id, x, y, names, more)
    local rds = {}
    for i, n in ipairs(names) do
        local rx = x + (i - 1) * 5
        local rect = H.java("RoomRect", { getX = function() return rx end, getY = function() return y end, getW = function() return 5 end, getH = function() return 5 end })
        rds[i] = H.java("RoomDef", { getIDString = function() return id .. "r" .. i end, getName = function() return n end, getZ = function() return 0 end, getRects = function() return jlist({ rect }) end })
    end
    local h = more or {}
    h.x, h.y, h.w, h.h, h.id = x, y, #names * 5, 5, id
    h.def = H.java("BuildingDef", { getIDString = function() return id end, getRooms = function() return jlist(rds) end,
        isUserDefined = function() return h.mine == true end, isHasBeenVisited = function() return h.seen == true end,
        getX = function() return x end, getY = function() return y end, getX2 = function() return x + h.w end, getY2 = function() return y + 5 end })
    LW.defs[#LW.defs + 1] = h
    return h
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
            for _, d in ipairs(LW.defs) do if hits(d, x, y, w, h) then out.add(d.def) end end
        end,
        getMinX = function() return LW.cells[1] end, getMinY = function() return LW.cells[2] end, getMaxX = function() return LW.cells[3] end, getMaxY = function() return LW.cells[4] end,
        getBuildings = function()
            local out = {}
            for i, d in ipairs(LW.defs) do out[i] = d.def end
            return jlist(out)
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
    ArrayList = { new = function()
        local t = {}
        local l = H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end, add = function(_, v) t[#t + 1] = v end })
        return setmetatable({ add = function(v) t[#t + 1] = v end }, { __index = l })
    end }
    getSandboxOptions = function() return H.java("SandboxOptions", { getWaterShutModifier = function() return 1000 end, getCurrentLootedChance = function() return 0 end }) end
    -- ground is loaded round you only
    farLand = function(x, y) return math.abs(x - player:getX()) > 70 or math.abs(y - player:getY()) > 70 end
end
-- dice for a test: the numbers in turn, then the last one for ever
function LW.dice(list)
    local i = 0
    return function()
        i = math.min(i + 1, #list)
        return list[i]
    end
end
-- the living-world files, loaded afresh on top of a new session
function LW.session()
    -- (a new save each time: nobody and nothing left over from the section before)
    local root = ModData.getOrCreate("HumanNature")
    for k in pairs(root) do root[k] = nil end
    local HN = startSession()
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World", "Band", "Spawn" }) do
        package.loaded["HumanNature/HN_" .. m] = nil
        local f = io.open(LUA .. "/shared/HumanNature/HN_" .. m .. ".lua", "r")
        if f ~= nil then
            f:close()
            require("HumanNature/HN_" .. m)
        end
    end
    HN.Grey.exact = true
    -- (the fake game lists no skills, so everybody would be at 0: here an ordinary person is at 5 for
    -- strength and fitness, as the game makes them, unless the record says otherwise)
    HN.Skills.level = function(rec, id)
        if rec.lv ~= nil and rec.lv[id] ~= nil then return rec.lv[id] end
        return (id == "Strength" or id == "Fitness") and 5 or 0
    end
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

-- A person on paper, far from you: nature in the middle unless said.
function LW.person(HN, x, y, pe, home)
    local S = HN.Store
    local rec = { id = S.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z, rec.born, rec.prof, rec.tr, rec.inv = x, y, 0, 7, "none", {}, {}
    rec.pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }
    for k, v in pairs(pe or {}) do rec.pe[k] = v end
    if home then rec.home = { b = "lw" .. rec.id, x = x, y = y, z = 0, q = 30, at = 1 } end
    S.add(rec)
    return rec
end

---------------------------------------------------------------------------
-- 2. News (W5): seen or told, old and wrong
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 240, 12
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    local HN = LW.session()
    local N, S, G, B = HN.News, HN.Store, HN.Grudge, HN.Bond
    local now = HN.Places.now()
    N.rollHook = function() return 0.99 end -- (nothing is bent until a check says so)
    local a = LW.person(HN, 40000, 40000)
    local b = LW.person(HN, 40010, 40000)
    local c = LW.person(HN, 40020, 40000, { trust = 5 })

    -- seen
    local p = N.note(a, "food", 41000, 40000)
    H.expect(p ~= nil and #N.of(a) == 1 and p.sure == 1 and p.hops == 0 and p.by == nil and p.o == a.id .. ":1", "something seen is theirs, sure, and from nobody")
    H.expect(#N.of(b) == 0, "nobody else knows it")

    -- told
    H.expect(N.tell(a, b) == 1 and #N.of(b) == 1, "told: the other has it now")
    local q = N.of(b)[1]
    H.expect(q.by == a.id and q.hops == 1 and q.sure < 1 and q.sure > 0.3 and q.o == p.o, "as hearsay: from whom, through one mouth, less sure")
    H.expect(q ~= p and q.x == 41000 and p.sure == 1, "their own copy: the teller's is untouched, and unbent it says the same")
    H.expect(N.tell(a, b) == 0 and N.tell(b, a) == 0, "told once: not again, and not back to the one who told it")
    H.expect(B.trust(c, a.id) < 0 and N.tell(c, a) == 0, "somebody who trusts nobody tells nothing")
    N.note(c, "thick", 42000, 40000, { n = 2 })
    H.expect(N.tell(c, a) == 0 and N.tell(a, c) == 1, "even with something to tell; but they are told things")

    -- old
    local t = N.note(a, "thick", 43000, 40000, { n = 1 })
    local d = N.note(a, "dead", 43000, 41000, { who = "nX", wn = "Mary Hale" })
    H.expect(N.belief(t, now) == 1 and math.abs(N.belief(t, now + 3 * 1440) - 0.5) < 0.001, "the dead being thick somewhere: believed half as much three days on")
    H.expect(N.belief(d, now + 300 * 1440) == 1, "a death does not go stale")
    H.expect(N.best(a, "thick", now + 30 * 1440) == nil and N.best(a, "thick", now) == t, "what is too old to believe is not gone by any more")

    -- wrong: bent in the telling
    N.rollHook = function() return 0 end -- (always bent, as far as it goes)
    local e = LW.person(HN, 40030, 40000)
    N.tell(a, e, 10)
    local et, ef = N.best(e, "thick", now), N.best(e, "food", now)
    H.expect(et ~= nil and et.n == 2 and et.bent == 1, "bent: some of the dead becomes a lot of them")
    H.expect(ef ~= nil and (ef.x ~= 41000 or ef.y ~= 40000) and HN.dist2(ef.x, ef.y, 41000, 40000) <= N.DRIFT * N.DRIFT, "bent: the place drifts, and no further than it can")
    H.expect(t.n == 1 and p.x == 41000, "the teller's own is as it was")
    local f = LW.person(HN, 40040, 40000)
    N.note(f, "hurt", 40040, 40000, { who = b.id, wn = S.fullName(b) })
    N.tell(f, e, 10)
    local ed = N.best(e, "dead", now, function(x) return x.who == b.id end)
    H.expect(ed ~= nil and N.best(e, "hurt", now) == nil, "bent: hurt becomes dead")
    N.rollHook = function() return 0.99 end
    H.expect(N.tell(f, b, 10) == 0, "nobody is told news about themselves")
    local back = LW.person(HN, 40045, 40000)
    back.news = { { o = "zz:1", k = "food", x = 9000, y = 9000, at = now, got = now, hops = 1, sure = 0.8, by = f.id } }
    H.expect(N.tell(back, f, 10) == 0, "nor what they themselves told, even if they have forgotten it since")
    -- an honest teller bends less often than a dishonest one
    local honest, liar = LW.person(HN, 40050, 40000, { honesty = 95 }), LW.person(HN, 40060, 40000, { honesty = 5 })
    local line = N.BEND * 1.0
    N.rollHook = function() return line end
    local x1, x2 = { k = "food", x = 1, y = 1, hops = 0 }, { k = "food", x = 1, y = 1, hops = 0 }
    H.expect(not N.bend(x1, honest) and N.bend(x2, liar), "on the same dice a liar bends what an honest one passes on straight")
    local x3 = { k = "food", x = 1, y = 1, hops = 4 }
    H.expect(N.bend(x3, honest), "and news that has been through many mouths bends easily, whoever tells it")
    N.rollHook = function() return 0.99 end

    -- false: they went and it was not so
    local grudge = G.level(b, a.id)
    N.wrong(b, q)
    H.expect(q.f == true and N.belief(q, now) == 0 and G.level(b, a.id) > grudge, "found false: not believed, and a little is held against whoever told it")
    local g = LW.person(HN, 40070, 40000)
    H.expect(N.tell(b, g, 10) == 0, "and it is not passed on")
    N.wrong(b, q)
    H.expect(G.level(b, a.id) < grudge + N.WRONG + 0.01, "held once, not every time")

    -- only so much is kept: the least worth goes
    local h = LW.person(HN, 40080, 40000)
    N.note(h, "dead", 1, 1, { who = "nY", wn = "Tom Reed" })
    for i = 1, 20 do N.note(h, "bare", 100 * i + 50000, 40000) end
    H.expect(#N.of(h) == N.MOST, "no more than " .. N.MOST .. " pieces are kept (" .. #N.of(h) .. ")")
    H.expect(N.best(h, "dead", now) ~= nil, "and a death is not what is dropped for houses picked clean")
    -- the same thing seen again: one piece, the newer
    local m = LW.person(HN, 40090, 40000)
    N.note(m, "seen", 100, 100, { who = a.id, wn = "A" })
    worldHours = worldHours + 5
    N.note(m, "seen", 900, 900, { who = a.id, wn = "A" })
    H.expect(#N.of(m) == 1 and N.of(m)[1].x == 900, "seen again somewhere else: the newer sighting takes the place of the older")
    N.note(m, "bare", 5000, 5000)
    N.note(m, "bare", 5030, 5000)
    N.note(m, "bare", 5300, 5000)
    H.expect(#N.of(m) == 3, "the same kind of thing at the same spot is one piece; further off it is another")
    worldHours = 240

    -- a death reaches those who knew them, when the news does
    local dead = LW.person(HN, 45000, 45000)
    local knew, stranger = LW.person(HN, 40100, 40000), LW.person(HN, 40110, 40000)
    knew.met = { [dead.id] = { f = now - 9000, l = now - 100, n = 5 } }
    local w = LW.person(HN, 45000, 45000)
    N.note(w, "dead", 45000, 45000, { who = dead.id, wn = S.fullName(dead), c = "the dead got them" })
    H.expect(knew.gone == nil, "before anybody tells them they do not know")
    N.tell(w, knew, 10)
    N.tell(w, stranger, 10)
    H.expect(knew.gone ~= nil and #knew.gone == 1 and knew.gone[1].name == S.fullName(dead), "told of the death of somebody they knew: they have lost them")
    H.expect(stranger.gone == nil, "a stranger to the dead keeps the news and loses nobody")
    N.tell(w, knew, 10)
    H.expect(#knew.gone == 1, "told again: lost once")
    -- ... and a false rumour is over when they see them alive
    H.clear()
    N.alive(knew, dead.id)
    H.expect(#knew.gone == 0 and N.best(knew, "dead", now) == nil and H.logged("had heard that .* was dead, and sees them alive"), "seen alive after all: the rumour is over, and it is said")
    H.expect(G.level(knew, w.id) > 0, "and whoever spread it is believed less")

    -- in plain words
    H.expect(N.way(0, 0, 100, 0) == "east" and N.way(0, 0, 0, -100) == "north" and N.way(0, 0, -70, 70) == "south-west" and N.way(0, 0, 0, 100) == "south", "which way: north is up the map")
    local r = N.read(d, 43000, 43000, now + 2 * 1440)
    H.expect(r.k == "dead" and string.find(r.text, "Mary Hale is dead", 1, true) ~= nil and string.find(r.text, "north of here", 1, true) ~= nil and string.find(r.text, "2 days ago", 1, true) ~= nil, "a death, read out: who, which way, when (" .. r.text .. ")")
    H.expect(r.where.x == 43000 and r.age == 2 * 1440 and r.sure == 1 and r.hops == 0 and r.who == "nX", "and as plain facts for whoever wants them: where, how old, how sure")
    local near = N.read(p, 41003, 40000, now)
    H.expect(string.find(near.text, "close by", 1, true) ~= nil, "near: close by (" .. near.text .. ")")
    local say = N.read({ k = "food", x = 41000, y = 40000, at = now, by = a.id, hops = 2, sure = 0.6 }, 40000, 40000, now)
    H.expect(string.sub(say.text, 1, 9) == "They say:", "hearsay through two mouths is told as hearsay (" .. say.text .. ")")
    H.expect(string.sub(N.read(et, 40000, 40000, now).text, 1, 9) ~= "They say:" and string.sub(N.read(ed, 40000, 40000, now).text, 1, 9) ~= "They say:", "what they saw, or were told by one who did, is told straight")
    for k in pairs(N.kinds) do
        local txt = N.read({ k = k, x = 1, y = 1, at = now, wn = "Ann Lee", on = "Bob Ray", n = 2, sure = 1 }, 500, 500, now).text
        H.expect(type(txt) == "string" and #txt > 10 and string.find(txt, "nil", 1, true) == nil, "words for every kind of news: " .. k .. " (" .. txt .. ")")
    end

    -- the radio's way in
    local listener = LW.person(HN, 46000, 46000)
    local got = N.hear(listener, d, "radio")
    H.expect(got ~= nil and got.by == "radio" and got.hops == 1 and got.sure < 1 and #N.of(listener) == 1, "heard on the radio: theirs, as hearsay from the radio")
    H.expect(#N.top(a, 2, now) == 2 and N.top(a, 1, now)[1].k == "dead", "the pieces most worth telling: a death first")
    local seenHook = nil
    N.learnHook = function(rec, piece) seenHook = piece.k end
    N.note(listener, "food", 1, 1)
    H.expect(seenHook == "food", "the hook hears of everything learnt")
    N.learnHook, N.rollHook = nil, nil
end

---------------------------------------------------------------------------
-- 3. Things that happen (W3): the dead, heat, a fall
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 240, 12
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    local realZ = SandboxVars.Zombies
    SandboxVars.Zombies = 4
    local HN = LW.session()
    local Hp, S, C, N, Hl = HN.Happen, HN.Store, HN.Carry, HN.News, HN.Health
    local now = Hl.now()
    local function bat() return { t = "Base.BaseballBat", d = "Baseball Bat", w = 1, wd = 1.5 } end

    -- heat: what happened there, cooling
    H.expect(Hp.heat(50000, 50000, now) == 0, "a place where nothing happened is cold")
    Hp.warm(50000, 50000, 1, now)
    H.expect(Hp.heat(50010, 50010, now) == 1 and Hp.heat(50000 + Hp.AREA, 50000, now) == 0, "something happened: that place is hot, the next one is not")
    H.expect(math.abs(Hp.heat(50000, 50000, now + Hp.COOL) - 0.5) < 0.001, "half as hot after " .. Hp.COOL / 1440 .. " days")
    Hp.warm(50000, 50000, 1, now + Hp.COOL)
    H.expect(math.abs(Hp.heat(50000, 50000, now + Hp.COOL) - 1.5) < 0.001, "more of it adds to what is left")
    Hp.warm(60000, 60000, 0.05, now)
    Hp.tidy(now + 30 * 1440)
    local left = 0
    for _ in pairs(S.houses("heat")) do left = left + 1 end
    H.expect(left == 0, "long cold: forgotten (" .. left .. " places kept)")
    LW.thick(70000, 70000, 500, 500, 128)
    Hp.warm(70000, 70000, 0.25, now)
    H.expect(math.abs(Hp.thick(70010, 70010, now) - (128 / 255 + 0.25)) < 0.001, "how bad a place is: the map's number and the heat together")

    -- who can stand up to what, and who is careful
    local plain = LW.person(HN, 70010, 70010)
    local armed = LW.person(HN, 70010, 70010)
    C.put(armed, bat())
    local gunman = LW.person(HN, 70010, 70010)
    C.put(gunman, { t = "Base.Pistol", d = "Pistol", w = 1, g = true })
    local m0, m1, m2 = Hp.might(plain), Hp.might(armed), Hp.might(gunman)
    H.expect(m0 > 0.9 and m0 < 1.1 and m1 > m0 + 1 and m2 > m0 + 1, "bare hands about 1, a bat or a gun well over that (" .. m0 .. ", " .. m1 .. ", " .. m2 .. ")")
    H.expect(select(2, Hp.might(gunman)) == true and select(2, Hp.might(armed)) == false, "and it is known who has a gun")
    local hurt = LW.person(HN, 70010, 70010)
    C.put(hurt, bat())
    for i = 1, 6 do Hl.setPartHealth(hurt, i, 20) end
    H.expect(Hp.might(hurt) < m1, "hurt, they stand up to less")
    local careful, careless = LW.person(HN, 1, 1, { caution = 95 }), LW.person(HN, 1, 1, { caution = 5 })
    H.expect(Hp.care(careful, 1) > Hp.care(careless, 1) + 0.3 and Hp.care(careful, 9) < Hp.care(careful, 1), "the cautious are more careful; a crowd is harder to slip past")

    -- meeting the dead
    Hp.rollHook = function() return 0 end
    H.expect(Hp.meetDead(plain, 70010, 70010, 5, now) == "away" and plain.hp == nil, "careful enough: they slip away unhurt")
    H.expect(N.best(plain, "thick", now) ~= nil and N.best(plain, "thick", now).n == 1, "and know now that some of the dead are there")
    Hp.rollHook = function() return 0.99 end
    H.expect(Hp.meetDead(plain, 70010, 70010, 1, now) == "ran" and plain.hp == nil, "seen, with bare hands: they run, and get away")
    local heat0 = Hp.heat(70010, 70010, now)
    Hp.rollHook = LW.dice({ 0.99, 0.5 })
    H.expect(Hp.meetDead(armed, 70010, 70010, 1, now) == "won" and armed.hp == nil, "seen, with a bat, one of them: they stand, and win")
    H.expect(Hp.heat(70010, 70010, now) > heat0 and armed.mo ~= nil and armed.mo.killed ~= nil, "a fight is heard: the place is a little hotter; and they have killed")
    local heat1 = Hp.heat(70010, 70010, now)
    Hp.rollHook = LW.dice({ 0.99, 0.5 })
    Hp.meetDead(gunman, 70010, 70010, 1, now)
    H.expect(Hp.heat(70010, 70010, now) - heat1 > Hp.SHOT, "a gun is heard much further")
    Hp.rollHook = function() return 0.99 end
    H.clear()
    H.expect(Hp.meetDead(armed, 70010, 70010, 1, now) == "hurt", "it goes against them: hurt")
    local wounds, bite = 0, false
    for i = 1, Hl.N do
        local part = armed.hp ~= nil and armed.hp[i] or nil
        if part ~= nil then
            for _, k in ipairs({ "sc", "cu", "bi" }) do if part[k] ~= nil then wounds = wounds + 1 if k == "bi" then bite = true end end end
        end
    end
    H.expect(wounds == 1 and bite, "one real wound, of the kind the game's own dice give (here the worst: a bite)")
    H.expect(H.logged("fights 1 of the dead and comes out of it with a bite"), "and it is said")
    -- running, slowed: caught
    local slow = LW.person(HN, 70010, 70010)
    Hl.wound(slow, 13, "dw", now, nil, "a test")
    Hp.rollHook = LW.dice({ 0.99, 0.13, 0.99 })
    local sound = LW.person(HN, 70010, 70010)
    H.expect(Hp.meetDead(sound, 70010, 70010, 3, now) == "ran", "three of them, sound on their legs: they run and get away")
    Hp.rollHook = LW.dice({ 0.99, 0.13, 0.99 })
    H.expect(Hp.meetDead(slow, 70010, 70010, 3, now) == "caught", "on the same dice somebody with a bad leg is caught")
    -- dragged down, by the game's rule and the world's setting
    local RUN = Hp.RUN
    Hp.RUN = 100
    local bold = LW.person(HN, 70010, 70010)
    C.put(bold, bat())
    local id = bold.id
    Hp.rollHook = function() return 0.99 end
    H.clear()
    H.expect(Hp.meetDead(bold, 70010, 70010, 6, now) == "dragged" and S.get(id) == nil, "standing against six, and losing: dragged down, and dead")
    H.expect(H.logged("is dragged down by 3 of the dead") and H.logged("dies dragged down by zombies"), "it is said, as near you")
    H.expect(Hp.count.dragged == 1, "and counted")
    local bold2 = LW.person(HN, 70010, 70010)
    C.put(bold2, bat())
    SandboxVars.ZombieLore = { ZombiesDragDown = false }
    H.expect(Hp.meetDead(bold2, 70010, 70010, 6, now) == "hurt" and S.get(bold2.id) ~= nil, "a world where the dead do not drag down: hurt, not dead")
    SandboxVars.ZombieLore = nil
    Hp.RUN = RUN

    -- an hour: how thick, how exposed
    local walker = LW.person(HN, 5000, 5000)
    local rolls = 0
    Hp.rollHook = function() rolls = rolls + 1 return 0 end
    H.expect(Hp.hour(walker, "road", now) == nil and rolls == 0, "where there are no dead nothing can happen, and no dice are thrown")
    walker.x, walker.y = 70010, 70010
    local line = Hp.RISK * Hp.thick(70010, 70010, now) * (1.45 - Hp.care(walker, 1))
    Hp.rollHook = LW.dice({ line * 0.5, 0 })
    H.expect(Hp.hour(walker, "road", now) ~= nil, "on the road, on these dice: they meet the dead")
    Hp.rollHook = LW.dice({ line * 0.5, 0 })
    H.expect(Hp.hour(walker, "home", now) == nil, "asleep at home behind shut doors, on the same dice: nothing")
    Hp.rollHook = LW.dice({ line * 0.5, 0 })
    Hp.riskHook = function(rec, x, y, risk) return 0 end
    H.expect(Hp.hour(walker, "road", now) == nil, "another module can make somebody safe (a guarded camp)")
    Hp.riskHook = nil
    Hp.ON = false
    Hp.rollHook = function() return 0 end
    H.expect(Hp.hour(walker, "road", now) == nil, "switched off: nothing")
    Hp.ON = true

    -- a fall
    local f = LW.person(HN, 1, 1)
    Hp.rollHook = LW.dice({ Hp.FALL * 2, 0 })
    H.expect(Hp.walked(f, now, false) == nil and f.hp == nil, "an hour's walk by day, rested: on these dice no fall")
    Hp.rollHook = LW.dice({ Hp.FALL * 2, 0 })
    H.clear()
    H.expect(Hp.walked(f, now, true) ~= nil and f.hp ~= nil and H.logged("falls on the road"), "in the dark, on the same dice: a fall, and a real wound")
    Hp.rollHook = nil
    SandboxVars.Zombies = realZ
end

---------------------------------------------------------------------------
-- 4. Travel (W2, W6): a reason, a real route, real time; on and off your screen
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 252, nil -- (day 10, noon; the hour of the day follows the clock)
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    -- a road from west to east along y = 50000, and a town on it 400 tiles east of its west end
    LW.rect("Nav", 40000, 50000, 4000, 8)
    LW.rect("TownZone", 40380, 49950, 160, 120)
    local HN = LW.session()
    local T, S, N, Hp, P, Nd, Hl, G, Tr = HN.Travel, HN.Store, HN.News, HN.Happen, HN.Paper, HN.Needs, HN.Health, HN.Grudge, HN.Trace
    Hp.ON = false -- (what the road holds is section 3's)
    N.rollHook = function() return 0.99 end
    local short = 0.1
    HN.Stock.short = function() return short end
    local now = HN.Places.now()
    local function st(rec) return HN.RT.walkState(rec.id) end
    local function plan(rec)
        for _ = 1, 400 do
            if rec.tv == nil or rec.tv.st ~= "plan" then return end
            T.work()
        end
    end
    local function onRoad(rec) return rec.y >= 50000 and rec.y <= 50007 end

    H.expect(math.abs(T.perMinute() - 3.5) < 0.01, "a walk covers 3.5 tiles a game minute with one-hour days: a player's walk")

    -- why they leave: what pushes against what holds
    local a = LW.person(HN, 40000, 50004, nil, true)
    H.expect(T.weigh(a, st(a), now) == nil, "a home and a full pack: they stay")
    short = 0.9
    H.expect(T.weigh(a, st(a), now) == nil, "short of things, but the houses round them still give: they stay")
    a.tvE = 3
    local why, x, y, more = T.weigh(a, st(a), now)
    H.expect(why == "food" and more.back == true, "short, and three trips came back empty: they go for food, and mean to come back")
    H.expect(x ~= nil and x > 40300 and x < 40600 and y >= 50000 and y <= 50007, "down the road, the way the road and the town are, to a spot on the road (" .. tostring(x) .. "," .. tostring(y) .. ")")
    a.tvE = 1
    local careful = LW.person(HN, 40000, 50004, { caution = 95 }, true)
    careful.tvE = 1
    H.expect(T.weigh(a, st(a), now) == "food" and T.weigh(careful, st(careful), now) == nil, "one empty trip: an ordinary person goes, a cautious one holds on")
    local hurtOne = LW.person(HN, 40000, 50004, nil, true)
    hurtOne.tvE = 3
    for i = 1, 8 do Hl.setPartHealth(hurtOne, i, 10) end
    H.expect(T.weigh(hurtOne, st(hurtOne), now) == nil, "badly hurt, they stay whatever pushes them")
    -- told of plenty somewhere: there, not just down the road
    a.tvE = 3
    local teller = LW.person(HN, 40010, 50004)
    N.note(teller, "food", 42000, 50004)
    N.tell(teller, a, 5)
    why, x, y, more = T.weigh(a, st(a), now)
    H.expect(why == "food" and x == 42000 and y == 50004 and more.o == teller.id .. ":1", "told of plenty somewhere: that is where they go, by that news")
    a.news, a.tvE = nil, nil
    short = 0.1

    -- danger: what they have seen of the dead where they live
    local d = LW.person(HN, 40300, 50004, nil, true)
    N.note(d, "thick", 40340, 50004, { n = 1 })
    H.expect(T.weigh(d, st(d), now) == nil, "some of the dead about: they stay")
    N.note(d, "thick", 40340, 50004, { n = 3 })
    why, x, y, more = T.weigh(d, st(d), now)
    H.expect(why == "danger" and x < 40300, "the place overrun: they go, away from it and not through it (to " .. tostring(x) .. ")")
    local far = LW.person(HN, 40300, 50004, nil, true)
    N.note(far, "thick", 43000, 50004, { n = 3 })
    H.expect(T.weigh(far, st(far), now) == nil, "the dead thick somewhere else is no reason to leave home")
    local struck = LW.person(HN, 40300, 50004, nil, true)
    N.note(struck, "thick", 40340, 50004, { n = 2 })
    H.expect(T.weigh(struck, st(struck), now) == nil, "a lot of them about: not enough by itself")
    struck.tvA = now - 60
    H.expect(T.weigh(struck, st(struck), now) == "danger", "... but set upon an hour ago as well: they go")
    struck.tvA = now - 3 * 1440
    H.expect(T.weigh(struck, st(struck), now) == nil, "three days on it no longer weighs")

    -- somebody they are fond of
    local friendOf, friend = LW.person(HN, 40000, 50004, nil, true), LW.person(HN, 43000, 50004)
    local love = 20
    local realFriend, realLove = HN.Bond.friend, HN.Bond.love
    HN.Bond.friend = function(rec, who) return rec.fond == who end
    HN.Bond.love = function() return love end
    friendOf.fond, friendOf.gr = friend.id, { [friend.id] = { h = 0, at = now, n = 0 } }
    H.expect(T.weigh(friendOf, st(friendOf), now) == nil, "fond of somebody, with no idea where they are: nowhere to go")
    N.note(friendOf, "seen", 43000, 50004, { who = friend.id, wn = S.fullName(friend) })
    why, x, y, more = T.weigh(friendOf, st(friendOf), now)
    H.expect(why == "find" and x == 43000 and more.who == friend.id, "they know where that one was seen: they go there")
    love = 4
    H.expect(T.weigh(friendOf, st(friendOf), now) == nil, "somebody they only like a little is not worth leaving home for")
    love = 20
    N.note(friendOf, "dead", 43000, 50004, { who = friend.id, wn = S.fullName(friend) })
    H.expect(T.weigh(friendOf, st(friendOf), now) == nil, "nor somebody they believe dead")
    HN.Bond.friend, HN.Bond.love = realFriend, realLove

    -- no home
    local roamer = LW.person(HN, 40000, 50004)
    H.expect(T.weigh(roamer, st(roamer), now) == nil and roamer.tvH == now, "no home since today: they look round here first")
    roamer.tvH = now - 7 * 1440
    why = T.weigh(roamer, st(roamer), now)
    H.expect(why == "roam", "no home for a week: they move on")

    -- who may not go off on their own
    local follower = LW.person(HN, 40000, 50004)
    follower.party = { w = a.id }
    H.expect(not T.free(follower) and T.free(a), "somebody who goes along with another does not go off alone")
    local realOf = HN.House.of
    HN.House.of = function(rec) return rec == a and { you = "me" } or nil end
    H.expect(not T.free(a), "nor somebody who lives with you")
    HN.House.of = realOf
    -- another module's reason
    T.reasonHook = function(rec, s2, n2, add) add("trade", 99, 41000, 50004, { back = true }) end
    why, x = T.weigh(a, st(a), now)
    H.expect(why == "trade" and x == 41000, "another module can put in a reason of its own")
    T.reasonHook = nil

    -- once a game day, at an hour of their own
    local daily = LW.person(HN, 40000, 50004, nil, true)
    local w0 = T.count.weighed
    T.hour(daily, now, 3)
    H.expect(T.count.weighed == w0, "not in the small hours")
    T.hour(daily, now, 17)
    T.hour(daily, now, 18)
    H.expect(T.count.weighed == w0 + 1 and daily.tv == nil, "weighed once that day, and they stay")

    -- the trip itself
    short = 0.9
    a.tvE = 3
    H.clear()
    T.hour(a, now, 17)
    H.expect(a.tv ~= nil and a.tv.why == "food" and a.tv.st == "plan" and H.logged("sets out for food: %d+ tiles east"), "they set out, and it is said")
    plan(a)
    H.expect(a.tv.st == "go" and a.tv.path ~= nil and a.tv.i == 2, "the route is worked out in the background, then they go")
    local tx, f0 = a.tv.x, Nd.value(a, "fatigue", now)
    local homeless = LW.person(HN, 40000, 50004)
    local f1 = Nd.value(homeless, "fatigue", now)
    T.hour(a, now, 12)
    H.expect(math.abs(a.x - 40147) <= 12 and onRoad(a), "an hour by day: about 147 tiles on, on the road (" .. a.x .. "," .. a.y .. ")")
    H.expect(Nd.value(a, "fatigue", now) > f0 + T.TIRE * 0.9, "and a little more tired than an hour at home makes them")
    local x1 = a.x
    T.hour(a, now, 23)
    H.expect(a.x == x1, "at night they stop")
    a.pp = { til = now + 600 }
    T.hour(a, now, 12)
    H.expect(a.x == x1, "nor while they are off to a house for water")
    a.pp = nil
    -- (v0.3.45, HN_Wheels) the same hour with a car: further, less in the tank, the legs spared.
    -- Tried on a way of its own, and everything put back, so the trip above goes on as it was.
    if HN.Wheels ~= nil then
        local keepTv, kx, ky, kf = a.tv, a.x, a.y, Nd.value(a, "fatigue", now)
        HN.Wheels.ON = true -- (off as it ships)
        local trial = { why = keepTv.why, x = a.x + 3000, y = a.y, at = now, st = "go", path = { a.x, a.y, a.x + 3000, a.y }, i = 2 }
        a.tv = trial
        T.hour(a, now, 12)
        local walked, tiredW = a.x - kx, Nd.value(a, "fatigue", now) - kf
        a.x, a.y, a.tv, trial.i, trial.st, trial.near = kx, ky, trial, 2, "go", nil
        Nd.set(a, "fatigue", kf, now)
        a.car = { s = "Base.CarNormal", skin = 0, parts = { { id = "GasTank", c = 100, a = 30, cap = 40 } } }
        T.hour(a, now, 12)
        local drove, tiredD = a.x - kx, Nd.value(a, "fatigue", now) - kf
        H.expect(walked > 100 and drove > walked * (HN.Wheels.RATIO - 0.5), "the same hour with a car: " .. HN.round(drove) .. " tiles on, against " .. HN.round(walked) .. " on foot")
        H.expect(a.car ~= nil and HN.Wheels.tank(a.car) < 30, "... with less in the tank")
        H.expect(tiredD < tiredW, "... and the legs spared")
        HN.Wheels.ON = false
        a.car, a.tv, a.x, a.y = nil, keepTv, kx, ky
        Nd.set(a, "fatigue", kf, now)
    end
    Nd.sleep(a, Nd.BED.averageBed, now)
    T.hour(a, now, 12)
    H.expect(a.x == x1, "nor asleep")
    Nd.wake(a, now)
    local lame = LW.person(HN, 1, 1)
    Hl.wound(lame, 16, "dw", now, nil, "a test")
    H.expect(T.pace(lame) < 0.9 and T.pace(homeless) == 1, "a bad foot makes a slower walk (" .. T.pace(lame) .. ")")
    for _ = 1, 10 do if a.tv.st == "go" then T.hour(a, now, 12) end end
    H.expect(a.tv.st == "stay" and math.abs(a.x - tx) <= 2 and onRoad(a), "they get there, and stay a while (" .. a.x .. " of " .. tx .. ")")
    H.expect(N.best(a, "bare", now) ~= nil and a.tv.til == now + 60, "nothing to find there: they know it now, and do not stay long")
    worldHours = worldHours + 1.1
    now = HN.Places.now()
    T.hour(a, now, 13)
    H.expect(a.tv ~= nil and a.tv.why == "home" and a.tv.st == "plan", "then home")
    plan(a)
    for _ = 1, 10 do if a.tv ~= nil then T.hour(a, now, 13) end end
    H.expect(a.tv == nil and a.x == a.home.x and a.y == a.home.y and T.count.home == 1, "and home they get")
    H.expect(a.tvNo == now + T.REST, "and stay put for a day at least")

    -- told wrong: the news was false, and it is held against the teller
    local fooled, liar = LW.person(HN, 40000, 50004, nil, true), LW.person(HN, 40010, 50004)
    N.note(liar, "food", 40800, 50004)
    N.tell(liar, fooled, 5)
    local piece = N.best(fooled, "food", now)
    T.start(fooled, "food", 40800, 50004, { back = true, o = piece.o }, now)
    plan(fooled)
    for _ = 1, 10 do if fooled.tv.st == "go" then T.hour(fooled, now, 13) end end
    H.expect(piece.f == true and G.level(fooled, liar.id) > 0, "told of plenty, and there is nothing: false news, held against whoever told it")

    -- looking for somebody
    local met = 0
    local realMeet = HN.FarFolk.meet
    HN.FarFolk.meet = function() met = met + 1 return "nod" end
    local seeker, sought = LW.person(HN, 40000, 50004), LW.person(HN, 40850, 50030)
    N.note(seeker, "seen", 40800, 50004, { who = sought.id, wn = "S" })
    T.start(seeker, "find", 40800, 50004, { who = sought.id, o = N.best(seeker, "seen", now).o }, now)
    plan(seeker)
    for _ = 1, 10 do if seeker.tv ~= nil then T.hour(seeker, now, 13) end end
    H.expect(met == 1 and seeker.tv == nil, "the one they look for is there: they meet")
    sought.x = 45000
    local seeker2 = LW.person(HN, 40000, 50004)
    N.note(seeker2, "seen", 40800, 50004, { who = sought.id, wn = "S" })
    local trail = N.best(seeker2, "seen", now)
    T.start(seeker2, "find", 40800, 50004, { who = sought.id, o = trail.o }, now)
    plan(seeker2)
    for _ = 1, 10 do if seeker2.tv ~= nil then T.hour(seeker2, now, 13) end end
    H.expect(met == 1 and trail.f == true and G.level(seeker2, sought.id) == 0, "gone from there: a cold trail, and nobody's fault")
    HN.FarFolk.meet = realMeet

    -- a camp moving on: whoever lives with them and would come, comes
    local head, yes, no = LW.person(HN, 40300, 50004, nil, true), LW.person(HN, 40300, 50004, nil, true), LW.person(HN, 40300, 50004, nil, true)
    head.hh, yes.hh, no.hh = "h1", "h1", "h1"
    yes.comes = true
    local realMembers, realLeave, realWould, realJoin = HN.House.members, HN.House.leave, HN.Party.would, HN.Party.join
    HN.House.members = function() return { head.id, yes.id, no.id } end
    HN.House.leave = function(rec) rec.hh = nil end
    HN.Party.would = function(o) return o.comes == true, "love" end
    HN.Party.join = function(rec, w, wy) rec.party = { w = w, why = wy } end
    N.note(head, "thick", 40340, 50004, { n = 3 })
    local traces = #Tr.list()
    T.hour(head, now, 17)
    H.expect(head.tv ~= nil and head.tv.why == "danger" and head.home == nil and head.hh == nil, "the place overrun: they give it up")
    H.expect(yes.party ~= nil and yes.party.w == head.id and yes.home == nil and yes.hh == nil, "who would come along comes along")
    H.expect(no.party == nil and no.home ~= nil and no.hh == "h1", "who would not stays")
    H.expect(#Tr.list() == traces + 1 and Tr.list()[#Tr.list()].k == "note", "and a note is left behind")
    H.expect(N.best(head, "left", now) ~= nil, "they know they left, and can tell of it")
    HN.House.members, HN.House.leave, HN.Party.would, HN.Party.join = realMembers, realLeave, realWould, realJoin

    -- fleeing, they walk on through the first night
    plan(head)
    local hx = head.x
    T.hour(head, now, 23)
    H.expect(head.x ~= hx, "somebody fleeing does not stop for the dark")

    -- near you: no jump; their place follows the clock, a step at a time (W6)
    worldHours = 13 * 24 + 12
    now = HN.Places.now()
    local t = LW.person(HN, 40000, 50004)
    T.start(t, "roam", 42000, 50004, nil, now)
    plan(t)
    placePlayer(40300.5, 50004.5)
    T.hour(t, now, 12)
    H.expect(math.abs(t.x - 40147) <= 12 and t.tv.near == nil, "you are 300 tiles up their road: the first hour's walk is made as ever")
    local before = t.x
    T.hour(t, now, 12)
    H.expect(t.x == before and t.tv.near == true, "the next would bring them near you: no jump")
    local most, inSight, moved = 0, 0, 0
    for _ = 1, 400 do
        worldHours = worldHours + 1 / 60
        local lx = t.x
        T.second()
        most = math.max(most, math.abs(t.x - lx))
        if t.x ~= lx then moved = moved + 1 end
        if t.tv == nil or t.tv.near == nil then break end
    end
    H.expect(most <= 4 and moved > 100, "from then on they walk it by the clock, a few tiles at a time (the longest step " .. most .. " tiles, " .. moved .. " steps)")
    H.expect(t.tv ~= nil and t.tv.near == nil and t.x > 40300 + T.NEAR_OUT - 5, "past you and far enough off, they go by the hour again (at " .. t.x .. ")")
    H.expect(onRoad(t), "still on the road")
    -- with a body their own legs do it
    local b = LW.person(HN, 40200, 50004)
    T.start(b, "roam", 42000, 50004, nil, HN.Places.now())
    plan(b)
    T.hour(b, HN.Places.now(), 12)
    H.expect(b.tv.near == true, "another one, coming up to you")
    HN.RT.bodies[b.id] = H.java("IsoZombie", { getX = function() return b.x + 0.5 end, getY = function() return b.y + 0.5 end })
    local bx = b.x
    worldHours = worldHours + 5 / 60
    T.second()
    H.expect(b.x == bx, "with a body the clock does not move them")
    -- ... by the goal "travel"
    timeOfDay = 12
    local g = nil
    for i = 1, #HN.Goals.list do if HN.Goals.list[i].name == "travel" then g = HN.Goals.list[i] end end
    H.expect(g ~= nil and g.own == T.walk, "the goal picker knows the goal \"travel\"")
    H.expect(T.goScore(b, st(b), HN.Places.now(), b.x, b.y) == T.SCORE and T.goScore(daily, st(daily), HN.Places.now(), 1, 1) == 0, "on a journey it scores; for anybody else it is nothing")
    timeOfDay = 23
    H.expect(T.goScore(b, st(b), HN.Places.now(), b.x, b.y) == 0, "not at night")
    timeOfDay = 12
    H.expect(HN.Goals.mayHook(b, st(b), { name = "gohome" }) == false and HN.Goals.mayHook(daily, st(daily), { name = "gohome" }) ~= false and HN.Goals.mayHook(b, st(b), { name = "thirst" }) ~= false, "on a journey they are not drawn off home; a drink they still go for")
    placePlayer(b.x + 20.5, 50004.5)
    local ax, ay = T.aim(b.x, b.y, b.tv)
    H.expect(ax ~= nil and math.abs(ax - (b.x + T.AHEAD)) <= 2 and ay >= 50000 and ay <= 50007, "they are sent to a spot " .. T.AHEAD .. " tiles on along their way")
    placePlayer(b.x - 50.5, 50004.5)
    local ex = T.aim(b.x, b.y, b.tv)
    H.expect(ex ~= nil and ex < b.x + T.AHEAD - 5 and ex <= b.x + 20, "near the edge of the loaded ground: as far along as is loaded (" .. tostring(ex) .. ")")
    placePlayer(100.5, 100.5)
    H.expect(T.aim(b.x, b.y, b.tv) == nil, "never to ground that is not loaded")
    placePlayer(b.x + 20.5, 50004.5)
    local went = nil
    local realGo = HN.Goals.go
    HN.Goals.go = function(body, rec, s2, g2, gx, gy, gz) went = { gx, gy, gz } end
    local body = HN.RT.bodies[b.id]
    H.expect(T.walk(body, b, st(b), {}, 1000) == nil and went ~= nil and math.abs(went[1] - ax) <= 1 and went[3] == 0, "the goal walks them there, and is not over")
    went = nil
    b.goalX = 1
    T.walk(body, b, st(b), { goAt = 1000 }, 1500)
    H.expect(went == nil, "a walk under way is left alone")
    b.goalX = nil
    -- they got round a stop without touching it (a fright, a fence): it is behind them, not ahead
    local i0 = b.tv.i
    b.x, b.y = b.tv.path[i0 * 2 - 1] + 20, 50030
    T.walk(body, b, st(b), {}, 5000)
    H.expect(b.tv.i == i0 + 1, "a stop they have got past without touching is not gone back for")
    b.x, b.y, b.tv.i = 41998, 50004, #b.tv.path / 2
    local text = T.walk(body, b, st(b), {}, 9000)
    H.expect(text ~= nil and b.tv == nil, "at the end of the way the goal is over, and so is the journey (" .. tostring(text) .. ")")
    HN.Goals.go = realGo
    HN.RT.bodies[b.id] = nil
    timeOfDay = nil
    placePlayer(100.5, 100.5)

    -- saved in the middle of working out a route; and a world loaded
    local s1 = LW.person(HN, 40000, 50004)
    s1.tv = { why = "roam", x = 41000, y = 50004, at = now, st = "plan" }
    T.hour(s1, now, 12)
    plan(s1)
    H.expect(s1.tv.st == "go", "saved while the route was being worked out: it is worked out again")
    s1.tv.near = true
    T.reset()
    H.expect(s1.tv.near == nil, "a world loaded: nobody is taken to be near you until it is seen that they are")
    T.stop(s1)
    H.expect(s1.tv == nil, "a journey can be called off")
    -- somebody new at the map's edge
    local newcomer = LW.person(HN, 40000, 50004)
    H.expect(T.arrive(newcomer, 41500, 50004) ~= nil and newcomer.tv.why == "roam", "somebody new can be put on the road, walking in")
    N.rollHook = nil
end

---------------------------------------------------------------------------
-- 5. Traces (W4): what happened far away is there when you get there
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 252, nil
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    local HN = LW.session()
    local Tr, S, C, Hl, N = HN.Trace, HN.Store, HN.Carry, HN.Health, HN.News
    local now = HN.Places.now()
    -- the game's three things, and a page to write on
    local realItem, pages, names = instanceItem, {}, {}
    instanceItem = function(t)
        if t == "Base.SheetPaper2" or t == "Base.TinCanEmpty" or t == "Base.RippedSheetsDirty" then
            return H.java("InventoryItem", { getFullType = function() return t end, addPage = function(_, n, text) pages[#pages + 1] = text end,
                setName = function(_, n) names[#names + 1] = n end, setCustomName = function() end, setWorldItem = function() end, getWorldItem = function() return nil end })
        end
        return realItem(t)
    end
    local function kinds()
        local c = {}
        for _, e in ipairs(Tr.list()) do c[e.k] = (c[e.k] or 0) + 1 end
        return c
    end

    -- what is written down
    local dead = LW.person(HN, 60000, 60000)
    C.put(dead, { t = "Base.BaseballBat", d = "Baseball Bat", w = 1, wd = 1.5 })
    local e = Tr.died(dead, 60000, 60000, now)
    H.expect(e ~= nil and e.k == "body" and e.rec == dead and e.wn == S.fullName(dead) and #Tr.list() == 1, "somebody dies far away: a body is written down, with all that they were")
    local bitten = LW.person(HN, 60200, 60000)
    bitten.inf = { at = now, d = 48, c = "a zombie" }
    H.expect(Tr.died(bitten, 60200, 60000, now).k == "walker", "died bitten: they will be on their feet there")
    local camper = LW.person(HN, 60400, 60000)
    H.expect(Tr.camp(camper, now) ~= nil and Tr.camp(camper, now) == nil, "a night in the open: one camp, not one a night in the same place")
    camper.x = 60500
    Hl.wound(camper, 3, "sc", now, nil, "a test")
    local c2 = Tr.camp(camper, now)
    local rag = false
    for _, t in ipairs(c2 ~= nil and c2.items or {}) do if t == "Base.RippedSheetsDirty" then rag = true end end
    H.expect(c2 ~= nil and rag, "further on, another; somebody hurt leaves a dirty rag as well")
    local mover = LW.person(HN, 60600, 60000, nil, true)
    local note = Tr.left(mover, mover.home, 61000, 60000, 2, now)
    H.expect(note.k == "note" and string.find(note.text, "Day 11", 1, true) ~= nil and string.find(note.text, "We have gone east", 1, true) ~= nil and string.find(note.text, S.fullName(mover), 1, true) ~= nil, "a household leaves: a note with the day, the way they went and a name (" .. string.gsub(note.text, "\n", " / ") .. ")")
    local alone = Tr.left(mover, mover.home, 60600, 59000, 0, now)
    H.expect(string.find(alone.text, "I have gone north", 1, true) ~= nil, "somebody alone writes I, not we")
    H.expect(note.news.k == "left" and note.news.who == mover.id and note.news.tx == 61000, "and the note is news for whoever reads it")
    local reader = LW.person(HN, 60600, 60000)
    H.expect(N.hear(reader, Tr.newsOf(note), "note") ~= nil and N.best(reader, "left", now).by == "note", "a survivor who reads it knows it")

    -- made real: on loaded ground, and not where you would see it appear
    local made0 = Tr.count.made
    Tr.step()
    H.expect(Tr.count.made == made0 and #Tr.list() == 6, "nobody near: all of it waits in the save")
    local drops = count("AddWorldInventoryItem")
    placePlayer(60400.5 + 50, 60000.5)
    H.clear()
    Tr.step()
    H.expect(Tr.count.made == made0 + 1 and count("AddWorldInventoryItem") > drops and kinds().camp == 1, "you come within the loaded ground, 50 tiles off: the camp is there, and no longer in the list")
    placePlayer(60000.5 + 20, 60000.5)
    sightBlocked = false
    Tr.step()
    H.expect(kinds().body == 1, "20 tiles from you, in plain sight: nothing appears")
    sightBlocked = true
    H.clear()
    Tr.step()
    H.expect(kinds().body == nil and H.logged(S.fullName(dead) .. "'s body lies at 60000,60000"), "the same spot out of your sight (round a corner): the body is there")
    H.expect(H.count("failed, disabled") == 0, "made as a death near you is made: nothing the game does not have was asked for")
    placePlayer(60200.5 + 3, 60000.5)
    Tr.step()
    H.expect(kinds().walker == 1, "never right beside you, seen or not")
    placePlayer(60200.5 + 20, 60000.5)
    H.clear()
    Tr.step()
    H.expect(kinds().walker == nil and H.logged("what is left of " .. S.fullName(bitten) .. " walks at"), "the bitten one walks there")
    local walkerZ = zombieList[#zombieList]
    H.expect(walkerZ ~= nil and walkerZ:getVariableBoolean(HN.Body.TAG_VAR) ~= true, "as a plain zombie: not one of ours, so the sweep leaves it alone")
    sightBlocked = false
    placePlayer(60600.5 + 50, 60000.5)
    Tr.step()
    Tr.step()
    H.expect(#pages == 2 and string.find(pages[1], "Day 11", 1, true) ~= nil and #names == 2 and string.find(names[1], "Note left by", 1, true) ~= nil, "the notes are sheets of paper with the words on them")

    -- one kind failing does not hold up the rest
    placePlayer(100.5, 100.5)
    Tr.add({ k = "camp", x = 62000, y = 60000, items = { "Base.TinCanEmpty" }, wn = "X" })
    Tr.add({ k = "note", x = 62010, y = 60000, title = "t", text = "words", wn = "Y" })
    local realCamp = Tr.MAKE.camp
    Tr.MAKE.camp = function() error("no such call") end
    placePlayer(62062.5, 60000.5)
    H.clear()
    Tr.step()
    Tr.step()
    H.expect(H.count("trace.camp failed") == 1 and kinds().note == nil and kinds().camp == 2, "a kind that cannot be made is said once and waits; the others are made")
    Tr.MAKE.camp = realCamp
    HN.disabled["trace.camp"] = nil

    -- only so much is kept
    placePlayer(100.5, 100.5)
    for i = 1, Tr.BODIES + 5 do Tr.add({ k = "body", x = 70000 + i, y = 70000, rec = { id = "x" .. i }, wn = "B" .. i }) end
    H.expect(kinds().body == Tr.BODIES and Tr.list()[2].wn ~= "B1", "no more than " .. Tr.BODIES .. " bodies are kept: the oldest goes")
    for i = 1, Tr.MOST do Tr.add({ k = "camp", x = 80000 + i * 40, y = 70000, wn = "C" .. i }) end
    H.expect(#Tr.list() == Tr.MOST and kinds().body == Tr.BODIES, "and " .. Tr.MOST .. " traces in all: camps go before bodies")
    instanceItem, sightBlocked = realItem, false
end

---------------------------------------------------------------------------
-- 6. The world joined up (HN_World): the hour, deaths, meetings, a month
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 252, nil
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    LW.rect("Nav", 40000, 50000, 4000, 8)
    local HN = LW.session()
    local W, T, Tr, S, N, Hp, P, Nd, Hl = HN.World, HN.Travel, HN.Trace, HN.Store, HN.News, HN.Happen, HN.Paper, HN.Needs, HN.Health
    local now = HN.Places.now()
    N.rollHook = function() return 0.99 end
    Hp.ON = false

    local jobs = HN.Sched.jobs
    H.expect(jobs["travel.work"] ~= nil and jobs["travel.second"] ~= nil and jobs["trace.step"] ~= nil and jobs["world.day"] ~= nil, "the jobs are on the scheduler, each with its call rate")
    H.expect(jobs["travel.work"].every == 250 and jobs["travel.second"].every == 1000 and jobs["trace.step"].every == 5000, "four times a second, once a second, every five seconds")
    H.expect(HN.FarFolk.__world and HN.Chat.__world and HN.RT.__world and HN.Folk.hears ~= nil, "meetings, talks and deaths are listened to")
    W.install()
    local meetFn = HN.FarFolk.meet
    W.install()
    H.expect(HN.FarFolk.meet == meetFn, "listened to once, however often it is asked for")

    -- the paper hour calls it
    local a = LW.person(HN, 40000, 50004, nil, true)
    local h0 = W.count.hours
    P.onHour(a.id)
    H.expect(W.count.hours == h0 + 1, "each paper hour, the world's hour follows")
    HN.RT.bodies[a.id] = H.java("IsoZombie", {})
    P.onHour(a.id)
    H.expect(W.count.hours == h0 + 1, "not for somebody with a body")
    HN.RT.bodies[a.id] = nil

    -- how exposed
    local w = LW.person(HN, 41000, 50004, nil, true)
    H.expect(W.where(w, 12) == "inside", "awake at home: indoors")
    Nd.sleep(w, Nd.BED.averageBed, now)
    H.expect(W.where(w, 2) == "home", "asleep at home: behind shut doors")
    Nd.wake(w, now)
    w.pp = { b = "x", x = 1, y = 1 }
    H.expect(W.where(w, 12) == "house", "going through a house")
    w.pp = { k = "thirst", til = now + 60 }
    H.expect(W.where(w, 12) == "road", "out looking in the open: as on the road")
    w.pp = nil
    local r = LW.person(HN, 41500, 50004)
    r.tv = { why = "roam", st = "go", x = 42000, y = 50004, at = now, path = { 41500, 50004, 42000, 50004 }, i = 2 }
    H.expect(W.where(r, 12) == "road" and W.where(r, 23) == "rough", "on a journey: the road by day, the open at night")
    LW.defs[1] = { x = 41490, y = 49995, w = 20, h = 20, def = H.java("BuildingDef", { getIDString = function() return "shed" end }) }
    H.expect(W.where(r, 23) == "inside", "... or a roof, where there is one")
    LW.defs[1] = nil

    -- a night in the open leaves a camp, once
    Nd.sleep(r, Nd.BED.averageBed, now)
    local n0 = #Tr.list()
    W.hour(r)
    W.hour(r)
    H.expect(#Tr.list() == n0 + 1 and Tr.list()[#Tr.list()].k == "camp", "a night in the open: a camp is left there, one")
    Nd.wake(r, now)
    W.hour(r)
    H.expect(r.tvS == nil, "and the next night is a new one")
    r.tv = nil

    -- on a trip to a house they are where the clock says (W6)
    local tr = LW.person(HN, 40000, 50004, nil, true)
    tr.pp = { b = "hs", k = "thirst", x = 40600, y = 50004, z = 0, fx = 40000, fy = 50004, from = now + 30, to = now + 90, til = now + 120 }
    W.onTheWay(tr, now + 15)
    H.expect(tr.x == 40300, "half way there in time: half way there on the ground")
    W.onTheWay(tr, now + 60)
    H.expect(tr.x == 40600, "while they go through it: in it")
    W.onTheWay(tr, now + 105)
    H.expect(tr.x == 40300, "half way back")
    placePlayer(40300.5, 50004.5)
    W.onTheWay(tr, now + 60)
    W.onTheWay(tr, now + 15)
    H.expect(tr.x == 40600, "never put on ground you have loaded")
    placePlayer(100.5, 100.5)
    tr.pp = nil

    -- a house gone through
    local s = LW.person(HN, 40000, 50004, nil, true)
    W.searched(s, { x = 40100, y = 50004 }, 0, true)
    W.searched(s, { x = 40200, y = 50004 }, 0, false)
    H.expect(s.tvE == 2 and N.best(s, "bare", now) ~= nil and #N.of(s) == 1, "two houses with nothing to take: counted; the looted one is known as picked clean")
    W.searched(s, { x = 40300, y = 50004 }, 8, false)
    H.expect(s.tvE == nil and N.best(s, "food", now) ~= nil, "a house with plenty: the count is over, and they know where there is plenty")
    W.searched(s, { x = 40400, y = 50004 }, 8, true)
    H.expect(#N.of(s) == 2, "plenty left in a house somebody had been through is no news")

    -- two meet far away
    local m1, m2 = LW.person(HN, 43000, 50004, { trust = 80 }), LW.person(HN, 43010, 50004, { trust = 80 })
    N.note(m1, "food", 45000, 50004)
    HN.FarFolk.meetHook = function() return "nod" end
    HN.FarFolk.meet(m1, m2)
    H.expect(N.best(m1, "seen", now) ~= nil and N.best(m2, "seen", now).who == m1.id and N.best(m2, "food", now) == nil, "a nod on the road: each has seen the other, and that is all")
    HN.FarFolk.meetHook = function() return "well" end
    HN.FarFolk.meet(m1, m2)
    H.expect(N.best(m2, "food", now) ~= nil, "they get on: the news is passed on")
    HN.FarFolk.meetHook = nil

    -- a death far away: who was there knows; the rest when they are told; and a trace
    local d = LW.person(HN, 60000, 60000)
    local witness, friend = LW.person(HN, 60010, 60000), LW.person(HN, 65000, 60000)
    friend.met = { [d.id] = { f = now - 9000, l = now - 100, n = 5 } }
    witness.met = { [d.id] = { f = now - 9000, l = now - 100, n = 5 } }
    local dn, did, tn = S.fullName(d), d.id, #Tr.list()
    d.tv = { why = "roam", st = "go", x = 1, y = 1, at = now, path = { 1, 1 }, i = 2 }
    HN.RT.die(d, "of thirst")
    H.expect(S.get(did) == nil, "they are gone")
    local wp = N.best(witness, "dead", now)
    H.expect(wp ~= nil and wp.who == did and wp.c == "of thirst" and witness.gone ~= nil and witness.gone[1].name == dn and witness.sawDeath ~= nil, "who was there knows: who, how; and has lost them")
    H.expect(friend.gone == nil and N.best(friend, "dead", now) == nil, "a friend far away does not know yet")
    local last = Tr.list()[#Tr.list()]
    H.expect(#Tr.list() == tn + 1 and last.k == "body" and last.x == 60000 and last.wn == dn, "and their body is written down where they fell")
    witness.pe.trust, friend.pe.trust = 80, 80
    N.tell(witness, friend, 10)
    H.expect(friend.gone ~= nil and friend.gone[1].name == dn and friend.gone[1].saw == nil, "told by the one who was there: now the friend has lost them too, without having seen it")
    -- switched off: as it was before
    W.ON = false
    local d2 = LW.person(HN, 60000, 60000)
    friend.met[d2.id] = { f = now - 9000, l = now - 100, n = 5 }
    local d2n = S.fullName(d2)
    HN.RT.die(d2, "of thirst")
    H.expect(#friend.gone == 2 and friend.gone[2].name == d2n and #Tr.list() == tn + 1, "switched off: everybody who knew them knows at once, as before, and no trace")
    W.ON = true

    -- who is with them sees what befalls them; and the evening's talk
    local p1, p2 = LW.person(HN, 44000, 50004, { trust = 80 }), LW.person(HN, 44002, 50004, { trust = 80 })
    p2.party = { w = p1.id, at = now, why = "love" }
    HN.Party.touch()
    W.befell(p1, "hurt", 2, now)
    H.expect(p1.tvA == now and N.best(p2, "hurt", now) ~= nil and N.best(p2, "hurt", now).who == p1.id, "hurt on the road: whoever is with them knows it; and it weighs on them (set upon)")
    W.befell(p1, "away", 2, now + 5)
    H.expect(p1.tvA == now, "slipping away unseen is not being set upon")
    N.note(p1, "thick", 47000, 50004, { n = 2 })
    timeOfDay = 20
    W.hour(p2)
    H.expect(N.best(p2, "thick", now) ~= nil, "in the evening those who travel together tell each other the day's news")
    timeOfDay = nil
    N.rollHook = nil
end

---------------------------------------------------------------------------
-- 7. A month: a dozen people, a town, roads, the dead. Nothing may break, nobody may be jumped
--    onto loaded ground, and what happened is printed (the numbers are Joe's to judge).
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 10 * 24 + 6, nil
    LW.clear()
    LW.world()
    local realZ, realRand = SandboxVars.Zombies, ZombRand
    SandboxVars.Zombies = 4
    -- a main road west to east, a road north out of the town, the town in the middle
    LW.rect("Nav", 40000, 50000, 4000, 8)
    LW.rect("Nav", 42000, 48000, 8, 2000)
    LW.rect("TownZone", 41800, 49800, 400, 400)
    LW.thick(41800, 49800, 400, 400, 150) -- the town
    LW.thick(41950, 49950, 100, 100, 250) -- its middle
    placePlayer(41000.5, 50004.5) -- (you are on the main road, between the town and its west end)
    local HN = LW.session()
    local W, T, Tr, S, N, Hp, P, Nd, Hl = HN.World, HN.Travel, HN.Trace, HN.Store, HN.News, HN.Happen, HN.Paper, HN.Needs, HN.Health
    HN.Stock.ON, HN.Home.ON, HN.FarFolk.ON = true, true, true
    -- real dice for this one (the fake game's count up one by one)
    local seed = 12345
    local function rnd()
        seed = HN.mod(seed * 1103515245 + 12345, 2147483648)
        return seed / 2147483648
    end
    ZombRand = function(n) return math.floor(rnd() * (n or 1)) end
    Hp.rollHook = rnd
    local people = {}
    for i = 1, 12 do
        local inTown = i <= 8
        local x, y = inTown and 41820 + i * 40 or 40100 + i * 150, inTown and 49900 + HN.mod(i, 3) * 60 or 50004
        people[i] = LW.person(HN, x, y, { caution = 20 + i * 6, nerve = 80 - i * 5, ambition = 30 + i * 5, trust = 40 + i * 4 }, i ~= 12)
        if i <= 4 then HN.Carry.put(people[i], { t = "Base.BaseballBat", d = "Baseball Bat", w = 1, wd = 1.5 }) end
    end
    local ids = {}
    for i = 1, #people do ids[i] = people[i].id end
    local lastX, lastY, jumps, hours = {}, {}, 0, 30 * 24
    for i = 1, #ids do lastX[i], lastY[i] = people[i].x, people[i].y end
    H.clear()
    for hr = 1, hours do
        worldHours = worldHours + 1
        for _ = 1, 8 do T.work() end
        for i = 1, #ids do
            local rec = S.get(ids[i])
            if rec ~= nil then
                Hl.advance(rec, Nd.now())
                if S.get(ids[i]) ~= nil then P.onHour(ids[i]) end
                rec = S.get(ids[i])
                if rec ~= nil then
                    -- a jump onto ground you have loaded?
                    if (math.abs(rec.x - lastX[i]) > 6 or math.abs(rec.y - lastY[i]) > 6) and not farLand(rec.x, rec.y) then jumps = jumps + 1 end
                    lastX[i], lastY[i] = rec.x, rec.y
                end
            end
        end
        -- the minutes between: travellers near you, a step at a time
        local wh = worldHours
        for m = 1, 59 do
            worldHours = wh + m / 60
            T.second()
            for i = 1, #ids do
                local rec = S.get(ids[i])
                if rec ~= nil then
                    if (math.abs(rec.x - lastX[i]) > 6 or math.abs(rec.y - lastY[i]) > 6) and not farLand(rec.x, rec.y) then jumps = jumps + 1 end
                    lastX[i], lastY[i] = rec.x, rec.y
                end
            end
        end
        worldHours = wh
        if HN.mod(hr, 24) == 0 then Hp.tidy(HN.Places.now()) end
    end
    local alive, news, homes, away = 0, 0, 0, 0
    for i = 1, #ids do
        local rec = S.get(ids[i])
        if rec ~= nil then
            alive = alive + 1
            news = news + #N.of(rec)
            if rec.home ~= nil then homes = homes + 1 end
            if HN.dist2(rec.x, rec.y, people[i].x0 or rec.x, people[i].y0 or rec.y) > 0 then away = away + 1 end
        end
    end
    local c, hc = T.count, Hp.count
    local line = "a month, 12 people: " .. alive .. " alive, " .. homes .. " with a home; journeys " .. c.left .. " begun, " .. c.there .. " ended, " .. c.home .. " back home, " .. c.moved .. " moved on for good, " .. c.near .. " came by you; the dead met " .. hc.met .. " times (" .. hc.away .. " slipped away, " .. hc.ran .. " ran, " .. hc.caught .. " caught, " .. hc.stood .. " stood, " .. hc.won .. " won, " .. hc.hurt .. " hurt, " .. hc.dragged .. " dragged down), " .. hc.falls .. " falls; " .. #Tr.list() .. " traces; " .. news .. " pieces of news held; " .. HN.Roads.count.routes .. " routes (" .. HN.Roads.count.straight .. " straight)"
    io.write("  NOTE  " .. line .. "\n")
    for _, l in ipairs(H.log or {}) do if string.find(tostring(l), "failed, disabled", 1, true) ~= nil then io.write("  NOTE  " .. string.sub(tostring(l), 1, 300) .. "\n") end end
    H.expect(H.count("failed, disabled") == 0, "a month of it: nothing failed")
    H.expect(jumps == 0, "nobody was put by a jump on ground you had loaded (" .. jumps .. ")")
    H.expect(c.left >= 1 and c.there >= 1, "somebody went somewhere, and got there")
    H.expect(news > 0, "and people know things")
    H.expect(alive >= 6, "most of them are still alive (" .. alive .. " of 12)")
    ZombRand, Hp.rollHook = realRand, nil
    SandboxVars.Zombies = realZ
end

---------------------------------------------------------------------------
-- Found while joining the night's work
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 240, 12
    placePlayer(100.5, 100.5)
    LW.clear()
    LW.world()
    local HN = LW.session()
    local T, P = HN.Travel, HN.Places
    local far = LW.person(HN, 40000, 50000, nil, true)
    far.x = 40600
    T.hour(far, P.now(), 12)
    H.expect(far.tv ~= nil and far.tv.why == "home", "600 tiles from home with nothing to do there: they set out for home")
    local roamer, lead = LW.person(HN, 41000, 50000), LW.person(HN, 41000, 50000)
    T.start(roamer, "roam", 43000, 50000, nil, P.now())
    roamer.party = { w = lead.id, at = 1, why = "love" }
    HN.Party.touch()
    T.hour(roamer, P.now(), 12)
    H.expect(roamer.tv == nil, "somebody who joins others gives up the trip they were on")
    local mate = LW.person(HN, 45000, 50000)
    HN.House.moveIn(mate, HN.House.found(far.home, far), "love", far.id)
    mate.x, far.x = 45000, 40000
    far.gr = nil
    HN.FarFolk.evening(far)
    H.expect(far.gr == nil or far.gr[mate.id] == nil, "nobody spends the evening with somebody 5000 tiles away")
end
H.done()
