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

H.done()
