-- HN_SpawnTest.lua (spawning-plan.md S4): one-press tests of the living world and of spawning
-- (test window, Living page). Debug tools: a player never runs these.
--
-- World self-test   Asks the game, here and now, for every call the living world and spawning
--                   make on ground that is not loaded: the map's size, its building list, its
--                   road, town and water zones, the zombie number of a chunk, the things a trace
--                   and a traveller's kit are made of, a page to write on. And a route down the
--                   road, a house to live in, a way in at the map's edge.
--                   PASS: every call answered. What came back is said, with how long it took.
-- Spawn test        Makes SpT.PEOPLE people as the start of a world does, all at once, and says
--                   how long each household took. PASS: all made, in real houses, nobody within
--                   150 tiles of you, no failure. They stay (Remove all survivors takes them away).
-- Journey test      Somebody is put on the road 110 tiles from you, bound for a spot 110 tiles the
--                   other side. PASS: they get a body away from you, and walk on along their way on
--                   their own legs. FAIL: they appear near you, never get a body, or stand still.
--                   By day only (at night travellers rest).
-- Month test        SpT.MONTH_N people far away live SpT.MONTH_DAYS days in one go, with travel,
--                   the dead, news and newcomers, by the same code as in play on a clock that runs
--                   ahead. Everything it made is taken away again. PASS: nothing failed and
--                   somebody went somewhere. What happened is said (the numbers are Joe's to judge).
--
-- World of N        Makes a world of N people (300, or 1,500: far more than a world may have, so only in the game's debug mode) by the very job
--                   that fills a new world, in its slices, and says when they are all there: how
--                   long it took and the longest slice. They stay, and live as anybody does: this
--                   is the way to a big world for a stress test. Remove all survivors takes them away.
--
-- Call rate: on command only. A World of N looks once a game second while the world fills. The Journey test looks every 3 game seconds while it runs. The
-- Month test takes several seconds in one go (it rolls the game's loot for every house).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_World"
require "HumanNature/HN_Spawn"

local HN = HumanNature
local RT, Store, Roads, Travel, Spawn, Paper, News, Happen, Trace, Places, Needs, Health = HN.RT, HN.Store, HN.Roads, HN.Travel, HN.Spawn, HN.Paper, HN.News, HN.Happen, HN.Trace, HN.Places, HN.Needs, HN.Health

local SpT = {}
HN.SpawnTest = SpT
SpT.PEOPLE = 40
SpT.MONTH_N, SpT.MONTH_DAYS = 8, 30
SpT.JOURNEY_R = 110      -- tiles from you, either side
SpT.JOURNEY_S = 300      -- game seconds it may take
SpT.JOURNEY_WALK = 20    -- tiles on their own legs that prove the goal

if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.world1500 = 1300 end -- (a self-run waits this long for it, in game seconds)

local floor = math.floor
local function failed()
    local l = {}
    for id in pairs(HN.disabled) do l[#l + 1] = id end
    table.sort(l)
    return l
end
local function newFails(before)
    local was, out = {}, {}
    for i = 1, #before do was[before[i]] = true end
    for _, id in ipairs(failed()) do if not was[id] then out[#out + 1] = id end end
    return out
end

---------------------------------------------------------------------------
-- World self-test
---------------------------------------------------------------------------
function SpT.world(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    local px, py = floor(player:getX()), floor(player:getY())
    local before, bad, said = failed(), {}, {}
    local function ask(what, fn)
        local ok, a = pcall(fn)
        if not ok then
            bad[#bad + 1] = what
            HN.log("WORLD SELF-TEST: " .. what .. ": the game said " .. tostring(a))
            return nil
        end
        if a ~= nil then
            said[#said + 1] = what .. " " .. tostring(a)
            HN.log("WORLD SELF-TEST: " .. what .. ": " .. tostring(a))
        end
        return a
    end
    local g = getWorld():getMetaGrid()
    ask("the built map", function()
        Roads.reset()
        local t0, calls = getTimestampMs(), 0
        while not Roads.boundsStep(5000) do calls = calls + 1 end
        local x0, y0, x1, y1 = Roads.bounds()
        if x0 == nil then error("no buildings on this map") end
        return x0 .. "," .. y0 .. " to " .. x1 .. "," .. y1 .. " (the game's own bounds: cells " .. g:getMinX() .. " to " .. g:getMaxX() .. "; " .. (getTimestampMs() - t0) .. " ms)"
    end)
    ask("buildings on it", function()
        local l = g:getBuildings()
        local d = l:get(0)
        local id = d:getIDString() .. d:getX() .. d:getX2() .. d:getY() .. d:getY2() .. tostring(d:isUserDefined()) .. tostring(d:isHasBeenVisited())
        return l:size()
    end)
    ask("homes among 300 of them", function()
        local l = g:getBuildings()
        local n, t0 = 0, getTimestampMs()
        for i = 1, 300 do
            if Spawn.fit(l:get(ZombRand(l:size())), px, py) ~= nil then n = n + 1 end
        end
        return n .. " (" .. (getTimestampMs() - t0) .. " ms)"
    end)
    ask("roads round you", function()
        local t0, road, town, water = getTimestampMs(), 0, 0, 0
        local cx, cy = floor(px / Roads.CELL), floor(py / Roads.CELL)
        for dy = -1, 1 do
            for dx = -1, 1 do
                local c = Roads.cell(cx + dx, cy + dy)
                for _ in pairs(c.road) do road = road + 1 end
                for _ in pairs(c.town) do town = town + 1 end
                for _ in pairs(c.water) do water = water + 1 end
            end
        end
        return road .. " squares of road, " .. town .. " of town, " .. water .. " of water in 9 map cells (" .. (getTimestampMs() - t0) .. " ms)"
    end)
    ask("the dead here, by the map", function()
        local raw = g:getChunkDataFromTile(px, py):getUnadjustedZombieIntensity()
        return floor(Roads.dead(px, py) * 100) .. " in 100 (the map's own number " .. tostring(raw) .. " of 255, the world's zombie setting " .. tostring(SandboxVars.Zombies) .. ": 6 is none)"
    end)
    ask("on the map", function() return tostring(Roads.inMap(px, py)) .. ", and 100 tiles off it " .. tostring(Roads.inMap(-100, py)) end)
    ask("a route 400 tiles east", function()
        local t0 = getTimestampMs()
        local j = Roads.route(px, py, px + 400, py)
        return floor(j.len) .. " tiles, " .. floor(j.road * 100) .. " in 100 of it road, " .. tostring(j.n) .. " squares looked at" .. (j.straight and ", STRAIGHT (no way found)" or "") .. " (" .. (getTimestampMs() - t0) .. " ms)"
    end)
    ask("a way in at the map's edge", function()
        local t0 = getTimestampMs()
        local found, roads, far = 0, 0, 0
        for i = 1, 12 do
            local x, y, ox, oy, rx, ry = Spawn.edge(px, py)
            if x ~= nil then
                found = found + 1
                if rx ~= nil then
                    roads = roads + 1
                    far = far + math.sqrt(HN.dist2(x, y, rx, ry))
                end
            end
        end
        if found == 0 then error("no way in found in 12 looks") end
        return found .. " ways in out of 12 looks, " .. roads .. " of them with a road inward, " .. (roads > 0 and floor(far / roads) or 0) .. " tiles in on average (" .. (getTimestampMs() - t0) .. " ms)"
    end)
    ask("things", function()
        local missing = {}
        local all = { "Base.SheetPaper2", "Base.TinCanEmpty", "Base.RippedSheetsDirty", "Base.WaterBottle", "Base.Bandage", "Base.TinOpener" }
        for _, t in ipairs(Spawn.KIT_FOOD) do all[#all + 1] = t end
        for _, t in ipairs(Spawn.KIT_WEAPON) do all[#all + 1] = t end
        for _, t in ipairs(all) do if instanceItem(t) == nil then missing[#missing + 1] = t end end
        if #missing > 0 then error("the game has no " .. table.concat(missing, ", ")) end
        return #all .. " kinds, all there"
    end)
    ask("a page written on", function()
        local item = instanceItem("Base.SheetPaper2")
        item:addPage(1, "words")
        item:setName("Note")
        item:setCustomName(true)
        return tostring(item:seePage(1))
    end)
    ask("your square, seen", function() return tostring(player:getCurrentSquare():isCouldSee(0)) end)
    ask("the houses of your part of the map", function()
        local t0 = getTimestampMs()
        local l = Spawn.buildingsIn(g, math.max(0, px - Spawn.NEAR), math.max(0, py - Spawn.NEAR), Spawn.NEAR * 2, Spawn.NEAR * 2)
        local x0, x1 = nil, nil
        for i = 1, #l do
            local x = l[i]:getX()
            if x0 == nil or x < x0 then x0 = x end
            if x1 == nil or x > x1 then x1 = x end
        end
        return #l .. " buildings, from " .. tostring(x0) .. " to " .. tostring(x1) .. " west to east (you are at " .. px .. "; " .. (getTimestampMs() - t0) .. " ms)"
    end)
    local fails = newFails(before)
    for i = 1, #fails do bad[#bad + 1] = fails[i] end
    if #bad > 0 then return RT.say(player, "WORLD SELF-TEST FAIL: " .. table.concat(bad, "; ")) end
    RT.say(player, "WORLD SELF-TEST PASS: " .. #said .. " things asked of the game, all answered (the answers are in the console)")
end

---------------------------------------------------------------------------
-- Spawn test
---------------------------------------------------------------------------
-- (S6) The stories of the people just made: how many groups of each kind, how many people share a
-- house with no story (there should be none), and one story said as its owner would say it to you.
local function stories(ids, player)
    local Band, Thread, Talk, House = HN.Band, HN.Thread, HN.Talk, HN.House
    if Band == nil or Thread == nil or Talk == nil then return nil, 0, "the stories did not load" end
    local kinds, seen, bare, line, groups = {}, {}, 0, nil, 0
    for i = 1, #ids do
        local r = Store.get(ids[i])
        local s = r ~= nil and Band.of(r) or nil
        if r ~= nil and s == nil and r.hh ~= nil and House ~= nil and #House.members(r.hh) > 1 then bare = bare + 1 end
        if s ~= nil and not seen[r.band] then
            seen[r.band] = true
            groups = groups + 1
            kinds[s.k] = (kinds[s.k] or 0) + 1
            if line == nil and #Band.mates(r) > 0 then
                local c = Thread.context(r.id, r, {}, nil, player)
                local key, args = Thread.wording(c, "kin." .. s.k, "plain")
                if key ~= nil then line = tostring(r.first) .. " says: " .. tostring(Talk.text(key, args)) end
            end
        end
    end
    local l = {}
    for k, n in pairs(kinds) do l[#l + 1] = n .. " " .. k end
    table.sort(l)
    return line, bare, groups .. " groups with a story (" .. table.concat(l, ", ") .. ")"
end

function SpT.spawn(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    local px, py = floor(player:getX()), floor(player:getY())
    local before = failed()
    local s = { want = SpT.PEOPLE, made = 0, houses = 0, near = 0, sx = px, sy = py }
    local t0, worst, tries, ids = getTimestampMs(), 0, 0, {}
    local hook = Spawn.madeHook
    Spawn.madeHook = function(rec) ids[#ids + 1] = rec.id end
    local ok, err = pcall(function()
        while s.made < s.want and tries < SpT.PEOPLE * 6 do
            tries = tries + 1
            local t1 = getTimestampMs()
            s.made = s.made + Spawn.household(s, Places.now())
            worst = math.max(worst, getTimestampMs() - t1)
        end
    end)
    Spawn.madeHook = hook
    local ms = getTimestampMs() - t0
    local nearest, pairs2, homeless, here = nil, 0, 0, 0
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil then
            local d = math.sqrt(HN.dist2(r.x, r.y, px, py))
            if nearest == nil or d < nearest then nearest = d end
            if d <= Spawn.NEAR then here = here + 1 end
            if r.kin ~= nil then pairs2 = pairs2 + 1 end
            if r.home == nil then homeless = homeless + 1 end
        end
    end
    local text = s.made .. " of " .. s.want .. " people in " .. s.houses .. " households, " .. pairs2 .. " of them living with somebody they know, " .. here .. " people in your part of the map, the nearest " .. floor(nearest or 0) ..
        " tiles from you; " .. ms .. " ms in all, the slowest household " .. worst .. " ms, " .. tries .. " passes"
    local okS, line, bare, told = pcall(stories, ids, player)
    if not okS then line, bare, told = nil, 0, "the stories failed: " .. tostring(line) end
    text = text .. "; " .. tostring(told) .. (line ~= nil and "; " .. line or "")
    local fails = newFails(before)
    if not ok then return RT.say(player, "SPAWN TEST FAIL: " .. tostring(err)) end
    if #fails > 0 then return RT.say(player, "SPAWN TEST FAIL: " .. table.concat(fails, ", ") .. " failed; " .. text) end
    if s.made < s.want then return RT.say(player, "SPAWN TEST FAIL: not enough houses found; " .. text) end
    if homeless > 0 or (nearest ~= nil and nearest < Spawn.KEEP) then return RT.say(player, "SPAWN TEST FAIL: " .. homeless .. " without a home, or somebody too near; " .. text) end
    if not okS or line == nil or bare > 0 then return RT.say(player, "SPAWN TEST FAIL: " .. bare .. " people share a house with no story, or no story could be said; " .. text) end
    if here == 0 then return RT.say(player, "SPAWN TEST NOT PROVEN: nobody was put in your part of the map (no houses within " .. Spawn.NEAR .. " tiles?); " .. text) end
    RT.say(player, "SPAWN TEST PASS: " .. text)
end

---------------------------------------------------------------------------
-- World of N
---------------------------------------------------------------------------
SpT.f = nil
local function fillLook(player)
    local f = SpT.f
    if f == nil then return end
    local s = Spawn.state()
    local secs = floor((HN.now() - f.at) / 1000)
    if s.done and f.madeAt == nil then f.madeAt = secs end
    if s.done and Paper.workN <= f.work0 then
        SpT.f, RT.talkTesting = nil, nil
        local text = s.made .. " of " .. f.n .. " people in " .. tostring(s.houses) .. " households, " .. tostring(s.near) .. " of them in your part of the map; made in " .. f.madeAt .. " game seconds (" ..
            tostring(Spawn.count.passes) .. " slices, the longest " .. Spawn.count.worstMs .. " ms), through their houses after " .. secs .. "; " .. Store.count() .. " people in the world now"
        local fails = newFails(f.before)
        if #fails > 0 then return RT.say(player, "WORLD OF " .. f.n .. " FAIL: " .. table.concat(fails, ", ") .. " failed; " .. text) end
        if s.made < f.n * 0.9 then return RT.say(player, "WORLD OF " .. f.n .. " NOT PROVEN: the map has not that many houses to live in; " .. text) end
        return RT.say(player, "WORLD OF " .. f.n .. " PASS: " .. text)
    end
    if secs > 1200 then
        SpT.f, RT.talkTesting = nil, nil
        return RT.say(player, "WORLD OF " .. f.n .. " FAIL: not there after " .. secs .. " game seconds (" .. tostring(s.made) .. " made, " .. Paper.workN .. " still in their houses)")
    end
    RT.after(1, function() fillLook(player) end)
end
function SpT.fill(player, n)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() or SpT.f ~= nil or SpT.j ~= nil then return RT.say(player, "World of " .. n .. ": a test is already running") end
    Spawn.count.worstMs, Spawn.count.passes = 0, 0
    SpT.f = { n = n, at = HN.now(), before = failed(), work0 = Paper.workN }
    RT.talkTesting = "fill"
    Spawn.fill(n)
    HN.log("WORLD OF " .. n .. ": filling")
    RT.after(1, function() fillLook(player) end)
    return true
end

---------------------------------------------------------------------------
-- Journey test
---------------------------------------------------------------------------
SpT.j = nil
local function journeyOver(player, text)
    local j = SpT.j
    SpT.j, RT.talkTesting = nil, nil
    if j ~= nil and j.id ~= nil then
        local rec = Store.get(j.id)
        if rec ~= nil then Travel.stop(rec) end
    end
    RT.say(player, text)
end
local function journeyLook(player)
    local j = SpT.j
    if j == nil then return end
    local rec = Store.get(j.id)
    if rec == nil then return journeyOver(player, "JOURNEY TEST NOT PROVEN: they died on the way") end
    local body = RT.bodies[j.id]
    local px, py = player:getX(), player:getY()
    local tv = rec.tv
    local st = RT.walkState(j.id)
    if tv ~= nil and tv.st == "go" and not j.kicked then
        j.kicked = true
        Travel.hour(rec, Places.now(), HN.hourOfDay()) -- (you are near their way: from now on by the clock)
        HN.log("JOURNEY TEST: route of " .. tostring(tv.len) .. " tiles in " .. (#tv.path / 2) .. " stops; near you: " .. tostring(tv.near))
    end
    if body ~= nil and j.bodyAt == nil then
        j.bodyAt, j.bx, j.by = HN.now(), body:getX(), body:getY()
        j.bodyD = math.sqrt(HN.dist2(j.bx, j.by, px, py))
        HN.log("JOURNEY TEST: a body at " .. floor(j.bx) .. "," .. floor(j.by) .. ", " .. floor(j.bodyD) .. " tiles from you, after " .. floor((HN.now() - j.at) / 1000) .. " s on paper")
    end
    if body ~= nil then
        local walked = math.sqrt(HN.dist2(body:getX(), body:getY(), j.bx, j.by))
        j.walked = math.max(j.walked or 0, walked)
        j.goal = st.goal ~= nil and st.goal.name or j.goal
    end
    local secs = floor((HN.now() - j.at) / 1000)
    local where = "they are at " .. rec.x .. "," .. rec.y .. (body ~= nil and " in person" or " on paper") .. ", " .. floor(math.sqrt(HN.dist2(rec.x, rec.y, px, py))) .. " tiles from you; goal " .. tostring(j.goal)
    if j.bodyAt ~= nil and j.bodyD < 25 then return journeyOver(player, "JOURNEY TEST FAIL: they appeared " .. floor(j.bodyD) .. " tiles from you; " .. where) end
    if j.bodyAt ~= nil and (j.walked or 0) >= SpT.JOURNEY_WALK and j.goal == "travel" then
        return journeyOver(player, "JOURNEY TEST PASS: a body " .. floor(j.bodyD) .. " tiles from you, then " .. floor(j.walked) .. " tiles along their way on their own legs (" .. secs .. " s; " .. where .. ")")
    end
    if tv == nil and j.bodyAt == nil then return journeyOver(player, "JOURNEY TEST FAIL: the journey ended before they came into view; " .. where) end
    if secs >= SpT.JOURNEY_S then
        if j.bodyAt == nil then return journeyOver(player, "JOURNEY TEST FAIL: no body in " .. secs .. " s; " .. where) end
        return journeyOver(player, "JOURNEY TEST FAIL: a body, but only " .. floor(j.walked or 0) .. " tiles walked in " .. floor((HN.now() - j.bodyAt) / 1000) .. " s; " .. where)
    end
    RT.after(3, function() journeyLook(player) end)
end
function SpT.journey(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() or SpT.j ~= nil then return RT.say(player, "Journey test: a test is already running") end
    if Paper.isNight(HN.hourOfDay()) then return RT.say(player, "JOURNEY TEST NOT RUN: at night travellers rest (try between 6 and 21)") end
    local px, py = floor(player:getX()), floor(player:getY())
    -- a start and an end either side of you, on a road where there is one
    local best = nil
    for d = 0, 3 do
        local a = d * math.pi / 4
        local ax, ay = floor(px + math.cos(a) * SpT.JOURNEY_R), floor(py + math.sin(a) * SpT.JOURNEY_R)
        local bx, by = floor(px - math.cos(a) * SpT.JOURNEY_R), floor(py - math.sin(a) * SpT.JOURNEY_R)
        local rax, ray = Roads.nearRoad(ax, ay, 2)
        local rbx, rby = Roads.nearRoad(bx, by, 2)
        local score = (rax ~= nil and 1 or 0) + (rbx ~= nil and 1 or 0)
        ax, ay, bx, by = rax or ax, ray or ay, rbx or bx, rby or by
        if getCell():getGridSquare(ax, ay, 0) == nil and (best == nil or score > best.score) then best = { ax = ax, ay = ay, bx = bx, by = by, score = score } end
    end
    if best == nil then return RT.say(player, "JOURNEY TEST NOT RUN: the ground " .. SpT.JOURNEY_R .. " tiles from you is loaded every way (a very big screen?)") end
    local rec = Spawn.person(best.ax, best.ay, 0, "came")
    Spawn.kit(rec)
    Needs.set(rec, "thirst", 0)
    Needs.set(rec, "hunger", 0)
    Travel.start(rec, "roam", best.bx, best.by, nil, Places.now())
    SpT.j = { id = rec.id, at = HN.now() }
    RT.talkTesting = "journey"
    HN.log("JOURNEY TEST: " .. Store.fullName(rec) .. " from " .. best.ax .. "," .. best.ay .. " to " .. best.bx .. "," .. best.by .. " (" .. best.score .. " of the two ends on a road)")
    RT.after(3, function() journeyLook(player) end)
    return true
end

---------------------------------------------------------------------------
-- Month test
---------------------------------------------------------------------------
local function copy(t)
    local c = {}
    for k, v in pairs(t) do
        if type(v) == "table" then c[k] = copy(v) else c[k] = v end
    end
    return c
end
function SpT.month(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() or SpT.j ~= nil then return RT.say(player, "Month test: a test is already running") end
    -- (its people meet, rob and bury each other for a month: nobody real may be among them)
    if Store.count() > 0 then return RT.say(player, "MONTH TEST NOT RUN: it needs the world to itself. Remove all survivors first (Start page)") end
    local px, py = floor(player:getX()), floor(player:getY())
    local before = failed()
    -- what is put back afterwards
    local shift, heat, state = HN.shift, copy(Store.houses("heat")), copy(Spawn.state())
    local traces = {}
    for i, e in ipairs(Trace.list()) do traces[i] = e end
    local realLog, madeHook = HN.log, Spawn.madeHook
    local made, lines = {}, 0
    for k in pairs(Travel.count) do Travel.count[k] = 0 end
    for k in pairs(Happen.count) do Happen.count[k] = 0 end
    local routes0, straight0 = Roads.count.routes, Roads.count.straight
    Spawn.madeHook = function(rec) made[#made + 1] = rec.id end
    local t0, worst = getTimestampMs(), 0
    local ok, err = pcall(function()
        Paper.testGone, Paper.testPeople = {}, {}
        HN.log = function() lines = lines + 1 end
        -- they start as the people of a world do: in houses 300 tiles and more from you
        local s = { want = SpT.MONTH_N, made = 0, houses = 0, near = 0, sx = px + 600, sy = py }
        for _ = 1, SpT.MONTH_N * 8 do
            if s.made >= s.want then break end
            s.made = s.made + Spawn.household(s, Places.now())
        end
        for i = 1, #made do Paper.testPeople[i] = { rec = Store.get(made[i]) } end
        local sp = Spawn.state()
        sp.done, sp.day = true, floor(Places.now() / 1440)
        for hr = 1, SpT.MONTH_DAYS * 24 do
            HN.shift = shift + hr * 60
            local t1 = getTimestampMs()
            for _ = 1, 8 do Travel.work() end
            Spawn.hour()
            for i = 1, #made do
                local rec = Store.get(made[i])
                if rec ~= nil then
                    Health.advance(rec, Needs.now())
                    if Store.get(made[i]) ~= nil and rec.il ~= nil then HN.Ill.tick(rec, Needs.now()) end
                    if Store.get(made[i]) ~= nil then
                        local text = Paper.hour(rec, Needs.now(), HN.hourOfDay())
                        if Store.get(made[i]) ~= nil then
                            HN.FarFolk.hour(rec)
                            HN.World.hour(rec)
                        end
                    end
                end
            end
            worst = math.max(worst, getTimestampMs() - t1)
        end
    end)
    local ms = getTimestampMs() - t0
    HN.log, Spawn.madeHook, HN.shift, Paper.testGone, Paper.testPeople = realLog, madeHook, shift, nil, nil
    -- what became of them
    local alive, homes, news, came = 0, 0, 0, 0
    for i = 1, #made do
        local rec = Store.get(made[i])
        if rec ~= nil then
            alive = alive + 1
            if rec.home ~= nil then homes = homes + 1 end
            news = news + #News.of(rec)
            if rec.sp == "came" then came = came + 1 end
        end
    end
    local newTraces = 0
    do
        local was = {}
        for i = 1, #traces do was[traces[i]] = true end
        for _, e in ipairs(Trace.list()) do if not was[e] then newTraces = newTraces + 1 end end
    end
    -- all of it away again
    for i = 1, #made do
        local rec = Store.get(made[i])
        if rec ~= nil then
            Travel.stop(rec)
            if rec.hh ~= nil then HN.tryOnce("spawntest.leave", HN.House.leave, rec, "the test is over", true) end
            Paper.stopWork(rec.id)
            Store.remove(made[i])
            Needs.forget(made[i])
            HN.Carry.forget(made[i])
            HN.Skills.forget(made[i])
            RT.walk[made[i]] = nil
        end
    end
    local l = Trace.list()
    for i = #l, 1, -1 do l[i] = nil end
    for i = 1, #traces do l[i] = traces[i] end
    local h, sp = Store.houses("heat"), Spawn.state()
    for k in pairs(h) do h[k] = nil end
    for k, v in pairs(heat) do h[k] = v end
    for k in pairs(sp) do sp[k] = nil end
    for k, v in pairs(state) do sp[k] = v end
    HN.House.touch()
    HN.Party.touch()
    local c, hc = Travel.count, Happen.count
    local text = #made .. " people (" .. came .. " of them newcomers still alive), " .. SpT.MONTH_DAYS .. " days: " .. alive .. " alive, " .. homes .. " with a home; journeys " .. c.left .. " begun, " .. c.there .. " ended, " .. c.home .. " back home, " ..
        c.moved .. " moved on for good; the dead met " .. hc.met .. " times (" .. hc.away .. " slipped away, " .. hc.ran .. " ran, " .. hc.caught .. " caught, " .. hc.won .. " won, " .. hc.hurt .. " hurt, " .. hc.dragged ..
        " dragged down), " .. hc.falls .. " falls; " .. newTraces .. " traces; " .. news .. " pieces of news; " .. (Roads.count.routes - routes0) .. " routes (" .. (Roads.count.straight - straight0) .. " straight); " ..
        ms .. " ms in all, the slowest hour " .. worst .. " ms"
    local fails = newFails(before)
    if not ok then return RT.say(player, "MONTH TEST FAIL: " .. tostring(err)) end
    if #fails > 0 then return RT.say(player, "MONTH TEST FAIL: " .. table.concat(fails, ", ") .. " failed; " .. text) end
    if #made < SpT.MONTH_N then return RT.say(player, "MONTH TEST NOT RUN: no houses to live in 300 tiles and more east of you; " .. text) end
    if c.left == 0 then return RT.say(player, "MONTH TEST NOT PROVEN: nobody went anywhere; " .. text) end
    RT.say(player, "MONTH TEST PASS: " .. text)
end

return SpT
