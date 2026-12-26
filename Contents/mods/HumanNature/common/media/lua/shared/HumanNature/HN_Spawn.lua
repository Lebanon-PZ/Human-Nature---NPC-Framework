-- HN_Spawn.lua (spawning-plan.md): who is in the world at the start, and who comes later.
--
-- Until now survivors only came from the test menu (HN_Runtime, RT.newPerson). Joe, 2026-12-25:
-- "Start spawning". His rules: everything organic, nothing spawns big, no ready-made group bigger
-- than a pair, and nobody ever appears on loaded ground or in sight.
--
-- THE START. On a world's first day loners and pairs already live in real houses all over the map.
--   which house   the game keeps every building of the whole map, and of map mods, from the moment
--                 a world starts (IsoMetaGrid.getBuildings): one is picked by dice, so a town with
--                 many houses gets more people and no list of towns is needed. It must be a home (a
--                 bedroom: the game's own test, BuildingDef.isResidential), not too big, nobody's
--                 yet, not one you have been in, not loaded, and not within Spawn.KEEP tiles of
--                 you. Where the dead are thick (HN_Roads.dead) it is taken less often.
--   near you      a few households (Spawn.nearFor: more in a fuller world, 4 to 14) are put in your
--                 own part of the map, within Spawn.NEAR tiles of where you start, so that you
--                 meet somebody early whatever town you chose. The rest go where the houses are.
--   who           made as every survivor is (the game's professions, traits and skills; a name; a
--                 nature; a past from a Knox town: HN_Past).
--   together      most live alone or as two; a few households are three or four (Spawn.SIZES).
--                 Whoever lives together is together for a reason, with one story between them:
--                 family, friends, people from one workplace, neighbors (HN_Band: what each is
--                 to the others, where they were when it started, whom they lost). No factions:
--                 nothing starts bigger than four, and nothing but that story holds them.
--   supplies      they go through their own house first, by the game's own loot dice, as a far
--                 survivor goes through any house (HN_Paper): what they have is what it held.
--   spread out    in slices of Spawn.SLICE_MS ms, ten times a game second, once your own spawn has
--                 settled (Spawn Selector): no freeze as the world starts, and 1,500 people are
--                 there in a few minutes. How far it has got is in the save (the root's "spawn"):
--                 loading again makes nobody twice.
--
-- NEWCOMERS. Later, people come in at the edge of the built map (HN_Roads.bounds: the box round
-- every building; the game's own bounds take in 64,000 tiles of made-up wilderness each way), never
-- within Spawn.EDGE_KEEP tiles of you: alone or as a pair, with a traveller's kit and a past from
-- outside Knox County (rec.from; Past.townHook). From the edge they make for the first road that
-- lies inward of where they came in (Spawn.edge looks for it: few roads of the game's map run all
-- the way out) and on down it, by HN_Travel (Travel.arrive), like anybody on the road. They settle
-- when they find a house good enough; a pair then lives there together (Spawn.together).
--
-- BALANCE. The world leans toward a number: the one chosen for the start (Spawn.target). Once a
-- game day: how many arrive is the chosen share of that number (Spawn.COME) times how empty the
-- world is (full: nobody; half empty: half of it). So a death is not made good at once: the
-- world thins, and fills slowly.
--
-- Sandbox options (fixed when the world is made). Joe, 2026-12-25: "25 is low. Probably gonna
-- want to have presets for the players."
--   HumanNature.StartPeople   how full the world is: 1 nobody, 2 desolate, 3 sparse, 4 lived in,
--                             5 busy, 6 crowded (Spawn.PRESETS), 7 a number of your own
--   HumanNature.StartCustom   that number, 0 to Spawn.MOST
--   HumanNature.Newcomers     1 off, 2 rarely, 3 now and then, 4 often
--
-- All numbers are Joe's to change. Hooks: Spawn.fitHook, fn(h, def) -> false: not this house;
-- Spawn.madeHook, fn(rec, how): somebody was made ("start" or "came").
-- Game calls (javap, 42.23): IsoMetaGrid.getBuildings, getBuildingsIntersecting; BuildingDef.getX, getX2, getY, getY2, getIDString, isUserDefined,
-- isHasBeenVisited; ArrayList.size, get; instanceItem.
-- Call rate: "spawn.start", ten times a game second: until the start is made and its people
-- have been through their houses, a slice of Spawn.SLICE_MS ms (households, each at most
-- Spawn.TRIES picks off the building list and one or two people made; then cupboards of their
-- houses); after that one compare. "spawn.hour", once a game hour: two compares; once a game day
-- one count of the people and a roll, and one pass over the people for pairs to settle; an
-- arrival (rare): Spawn.EDGE_TRIES looks at the map's edge, each a line of up to 30 looks at the
-- road map inward (in game: twelve of them took 4 ms). Everybody made here is a record on paper: bodies are built only near you, as before.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Look = require "HumanNature/HN_Look"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Band = require "HumanNature/HN_Band"
local Paper = require "HumanNature/HN_Paper"
local Past = require "HumanNature/HN_Past"
local Roads = require "HumanNature/HN_Roads"
local Travel = require "HumanNature/HN_Travel"
-- (HN_Home, HN_House, HN_Party are asked by HN.Name)

local Spawn = {}
HN.Spawn = Spawn

Spawn.ON = true
Spawn.PRESETS = { 0, 40, 100, 200, 300, 450 } -- people at the start: nobody, desolate, sparse, lived in, busy, crowded
Spawn.CUSTOM = 7            -- the option's last choice: a number of your own (HumanNature.StartCustom)
Spawn.MOST = 450            -- the most people there may be in a world, however they come to be in it (Joe, 2026-12-25: "Mod releases
                            -- with 450 NPC max cap"). A world that holds more already keeps them all: nobody new comes.
Spawn.TEST_MOST = 1500      -- ... but for the stress tests, and only in the game's own debug mode (-debug): Spawn.fill
Spawn.LEAST = 12            -- a world started with nobody still fills to this, if newcomers are on
Spawn.COME = { 0, 0.01, 0.025, 0.06 } -- households arriving a game day into an empty world, as a share of the number it leans toward
Spawn.DAY_BASE, Spawn.DAY_PER = 2, 40 -- households in one day at most: this many, and one more for every so many people the world leans toward
Spawn.SLICE_MS = 2          -- real ms one pass of the start may take
Spawn.SLICE_MOST = 6        -- households in one pass at most, however fast they are made
Spawn.KEEP = 150            -- tiles from you: nobody is put nearer
Spawn.NEAR = 900            -- tiles from where you start: "your part of the map"
Spawn.NEAR_HOUSES = { 2, 2.4, 14 } -- households put there: this many, and one more for every so many of the square root of the people, up to this
Spawn.SIZES = { { 1, 52 }, { 2, 32 }, { 3, 11 }, { 4, 5 } } -- how many live in one household at the start, and how often (in 100)
Spawn.BANDS = { { "family", 40 }, { "friends", 25 }, { "work", 20 }, { "neighbors", 15 } } -- why those who live together are together
Spawn.PAIR = 0.35           -- of the arrivals, how many are two people
Spawn.ROOMS = 16            -- a house with more rooms is no home for one or two
Spawn.DEAD = 0.7            -- where the map is at its thickest a house is passed over this often
Spawn.TRIES = 8             -- picks off the building list in one pass; looks at the map's edge in one try
Spawn.MISSES = 120          -- passes with no house found, in a row: the start is over with those it has
Spawn.WAIT_MS = 10000       -- after your spawn has settled, before the first is made
Spawn.EDGE_KEEP = 300       -- tiles from you: nobody comes in nearer
Spawn.EDGE_TRIES = 8        -- spots on the map's edge looked at for one arrival: the one nearest a road is taken
Spawn.EDGE_REACH = 1500     -- tiles inward that the first road is looked for
Spawn.EDGE_STEP = 48        -- ... a look every so many tiles
Spawn.CAME_HOURS = { 8, 18 } -- they arrive by day: between these hours of the clock
Spawn.FAR = { 500, 1000 }   -- tiles inward a newcomer makes for first
Spawn.OUTSIDE = { "Lexington", "Frankfort", "Bowling Green", "Owensboro", "Paducah", "Cincinnati", "Dayton", "Columbus", "Indianapolis",
    "Evansville", "Nashville", "Knoxville", "Huntington", "Charleston", "St. Louis" }
Spawn.KIT_FOOD = { "Base.TinnedBeans", "Base.CannedSardines", "Base.TinnedSoup", "Base.CannedCorn", "Base.CannedChili", "Base.Crisps", "Base.BeefJerky" }
Spawn.KIT_WEAPON = { "Base.BaseballBat", "Base.KitchenKnife", "Base.Hammer", "Base.Crowbar", "Base.HuntingKnife" }
Spawn.fitHook, Spawn.madeHook = nil, nil
Spawn.rollHook = nil        -- fn() -> 0 to 1: a test's dice
Spawn.count = { tries = 0, made = 0, pairs = 0, came = 0, worstMs = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function roll()
    if Spawn.rollHook ~= nil then return Spawn.rollHook() end
    return ZombRand(10000) / 10000
end
local function oneOf(list) return list[min(#list, 1 + floor(roll() * #list))] end
local function grid()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and w:getMetaGrid() or nil
end
local function loaded(x, y) return getCell():getGridSquare(floor(x), floor(y), 0) ~= nil end
local function you()
    local p = getSpecificPlayer ~= nil and getSpecificPlayer(0) or nil
    if p == nil then return nil end
    return floor(p:getX()), floor(p:getY())
end

-- What the save knows of it: { want, made, houses, near, done, sx, sy = where you started, day,
-- due = { game minutes }, came, miss }.
function Spawn.state() return Store.houses("spawn") end

-- A sandbox option, 1 to n; anything else: the default.
function Spawn.setting(key, default, n)
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    local v = sv ~= nil and sv[key] or nil
    if type(v) ~= "number" or v < 1 or v > n then return default end
    return floor(v)
end
function Spawn.startSetting() return Spawn.setting("StartPeople", 4, Spawn.CUSTOM) end
function Spawn.comeSetting() return Spawn.setting("Newcomers", 3, #Spawn.COME) end
-- How many people the world starts with.
function Spawn.want()
    local k = Spawn.startSetting()
    if k ~= Spawn.CUSTOM then return min(Spawn.MOST, Spawn.PRESETS[k]) end
    local sv = SandboxVars ~= nil and SandboxVars.HumanNature or nil
    local n = sv ~= nil and sv.StartCustom or nil
    if type(n) ~= "number" then return Spawn.PRESETS[4] end
    return max(0, min(Spawn.MOST, floor(n)))
end
-- The number the world leans toward afterwards.
function Spawn.target() return max(Spawn.LEAST, Spawn.want()) end
-- Households put in your part of the map, for a world of n people.
function Spawn.nearFor(n)
    if n <= 0 then return 0 end
    return min(Spawn.NEAR_HOUSES[3], Spawn.NEAR_HOUSES[1] + floor(sqrt(n) / Spawn.NEAR_HOUSES[2]))
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

-- Somebody new, on paper, at (x, y). how: "start" or "came".
function Spawn.person(x, y, z, how)
    local rec = { id = Store.newId() }
    Look.newLook(rec)
    Look.newName(rec)
    HN.tryOnce("traits.makePerson", Traits.makePerson, rec)
    rec.x, rec.y, rec.z = floor(x), floor(y), floor(z or 0)
    rec.born = floor(getGameTime():getWorldAgeHours())
    rec.sp = how
    HN.tryOnce("needs.ensure", Needs.ensure, rec)
    Store.add(rec)
    Spawn.count.made = Spawn.count.made + 1
    if Spawn.madeHook ~= nil then HN.tryOnce("spawn.madeHook", Spawn.madeHook, rec, how) end
    return rec
end

local function draw(list)
    local all = 0
    for i = 1, #list do all = all + list[i][2] end
    local r = roll() * all
    for i = 1, #list do
        r = r - list[i][2]
        if r < 0 then return list[i][1] end
    end
    return list[#list][1]
end
-- Two who belong together (an arrival). kind: "family", "friends", "work" or "neighbors".
function Spawn.pair(a, b, kind, now)
    Spawn.count.pairs = Spawn.count.pairs + 1
    return Band.make({ a, b }, kind, now)
end
function Spawn.kin(rec, id) return Band.kin(rec, id) end

local function give(rec, t)
    local item = instanceItem(t)
    if item == nil then return end -- (a type a mod has taken away)
    local e = Carry.read(item)
    if e ~= nil and Carry.fits(rec, e) then Carry.put(rec, e) end
end
-- What somebody on the road has with them.
function Spawn.kit(rec)
    for _ = 1, 1 + floor(roll() * 3) do give(rec, oneOf(Spawn.KIT_FOOD)) end
    if roll() < 0.8 then give(rec, "Base.WaterBottle") end
    if roll() < 0.6 then give(rec, oneOf(Spawn.KIT_WEAPON)) end
    if roll() < 0.5 then give(rec, "Base.Bandage") end
    if roll() < 0.5 then give(rec, "Base.TinOpener") end
    Carry.touch(rec)
end

---------------------------------------------------------------------------
-- The start: a house, and who lives in it
---------------------------------------------------------------------------

-- Whose home is which house. While the start is being made (homes ~= nil) it is read off
-- everybody once at the top of each slice and kept up as homes are given: asking everybody for
-- every house looked at would be 1,500 times 1,500. Otherwise everybody is asked.
local homes = nil
local function readHomes()
    homes = {}
    for _, r in pairs(Store.records()) do
        if r.home ~= nil then homes[r.home.b] = true end
    end
end
local function taken(b)
    if homes ~= nil then return homes[b] == true end
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and r.home.b == b then return true end
    end
    return false
end
-- Is this building a home for somebody new? What the map says of it (HN_Paper.read), or nil.
function Spawn.fit(def, px, py)
    if def == nil or def:isUserDefined() or def:isHasBeenVisited() then return nil end
    local cx, cy = floor((def:getX() + def:getX2()) / 2), floor((def:getY() + def:getY2()) / 2)
    if px ~= nil and HN.dist2(cx, cy, px, py) < Spawn.KEEP * Spawn.KEEP then return nil end
    if loaded(cx, cy) then return nil end
    local b = def:getIDString()
    if Paper.gone()[b] ~= nil or Store.houses("real")[b] ~= nil or taken(b) then return nil end
    local h = Paper.read(def)
    if h == nil or h.bed == nil or h.n > Spawn.ROOMS or loaded(h.x, h.y) then return nil end
    if Spawn.fitHook ~= nil and HN.tryOnce("spawn.fitHook", Spawn.fitHook, h, def) == false then return nil end
    return h
end

-- The buildings of a box of the map, as a plain list. Asked one map cell at a time: the game's
-- own call takes the box's width and height for the buildings, but for WHICH CELLS to look in it
-- reads the size of the whole map instead (IsoMetaGrid.getBuildingsIntersecting, 42.23: it walks
-- from the corner's cell to about two cells on), so a box wider than 500 tiles comes back with
-- only its north-west part. A building that sits across two cells is listed once.
function Spawn.buildingsIn(g, x, y, w, h)
    local out, seen, C = {}, {}, Roads.CELL
    for cy = floor(y / C), floor((y + h - 1) / C) do
        for cx = floor(x / C), floor((x + w - 1) / C) do
            local bx, by = max(x, cx * C), max(y, cy * C)
            local list = ArrayList.new()
            g:getBuildingsIntersecting(bx, by, min(x + w, (cx + 1) * C) - bx, min(y + h, (cy + 1) * C) - by, list)
            for i = 0, list:size() - 1 do
                local d = list:get(i)
                local id = d:getIDString()
                if not seen[id] then
                    seen[id] = true
                    out[#out + 1] = d
                end
            end
        end
    end
    return out
end

local nearList = nil -- the buildings of your part of the map, while the start is being made (this session)
-- A home by dice: at most Spawn.TRIES picks. sx, sy: only in that part of the map.
function Spawn.pick(px, py, sx, sy)
    local g = grid()
    if g == nil then return nil end
    local list, n = nil, 0
    if sx ~= nil then
        if nearList == nil then nearList = Spawn.buildingsIn(g, max(0, sx - Spawn.NEAR), max(0, sy - Spawn.NEAR), Spawn.NEAR * 2, Spawn.NEAR * 2) end
        n = #nearList
    else
        list = g:getBuildings()
        n = list:size()
    end
    if n == 0 then return nil end
    for _ = 1, Spawn.TRIES do
        Spawn.count.tries = Spawn.count.tries + 1
        local i = min(n - 1, floor(roll() * n))
        local def = list ~= nil and list:get(i) or nearList[i + 1]
        local h = Spawn.fit(def, px, py)
        -- (your part of the map is a circle round where you started, not the box it was asked for)
        if h ~= nil and sx ~= nil and HN.dist2(h.x, h.y, sx, sy) > Spawn.NEAR * Spawn.NEAR then h = nil end
        -- (fewer people lasted where the dead are thick)
        if h ~= nil and roll() >= Spawn.DEAD * min(1, Roads.dead(h.x, h.y)) then return h end
    end
    return nil
end

-- They live there: the home, as HN_Paper.consider would have written it.
function Spawn.settle(rec, h, now)
    local Home = HN.Home
    local s = h.bed or h
    local q = (h.bed ~= nil and Home.BED[3] or h.couch and Home.BED[2] or 0) + (h.wet and Home.WATER or 0) + (h.foody and Home.FOOD or 0) - Paper.OPEN
    rec.home = { b = h.b, x = s.x, y = s.y, z = s.z, q = q, at = floor(now), wet = h.wet, far = true }
    if homes ~= nil then homes[h.b] = true end
    Store.setPos(rec, s.x, s.y, s.z)
end
-- They go through their own house, as a far survivor goes through any (the cupboards a few at a
-- time: HN_Paper's "paper.work" job). second: somebody was there before them.
function Spawn.stock(rec, h, now, second)
    rec.pp = { k = "supplies", own = true, til = now, from = now, to = now, b = h.b, x = h.x, y = h.y, z = h.z, fx = rec.x, fy = rec.y, fz = rec.z,
        rooms = h.rooms, wet = h.wet, foody = h.foody, bed = h.bed, couch = h.couch, n = h.n }
    Paper.markGone(h.b, floor(now / 1440))
    local w = Paper.search(rec, rec.pp)
    if second and w ~= nil then w.looted = true end
end

-- One household of the start. Returns how many people it made (0: no house found this time).
function Spawn.household(s, now)
    local px, py = you()
    -- (those of your part of the map are made first: they are the ones you could meet in the first minutes)
    local wantNear = (s.near or 0) < Spawn.nearFor(s.want) and (s.nearMiss or 0) < 5
    local h = Spawn.pick(px, py, wantNear and s.sx or nil, wantNear and s.sy or nil)
    if h == nil then
        if wantNear then s.nearMiss = (s.nearMiss or 0) + 1 end -- (you started where nobody lives: anywhere will do)
        return 0
    end
    local a = Spawn.person(h.x, h.y, h.z, "start")
    Spawn.settle(a, h, now)
    Spawn.stock(a, h, now, false)
    -- how many live there: never more than are still wanted, and never more than the house has rooms for
    local n = HN.House ~= nil and math.min(draw(Spawn.SIZES), s.want - s.made, math.max(1, h.n)) or 1
    if n > 1 then
        local all, id = { a }, HN.House.found(a.home, a)
        for i = 2, n do
            local b = Spawn.person(h.x, h.y, h.z, "start")
            HN.House.moveIn(b, id, "love", a.id)
            b.home.wet, b.home.far = a.home.wet, a.home.far -- (the same house: the same tap, and the same spot still to be looked at)
            Store.setPos(b, a.x, a.y, a.z)
            Spawn.stock(b, h, now, true)
            all[i] = b
        end
        Band.make(all, draw(Spawn.BANDS), now)
        Spawn.count.pairs = Spawn.count.pairs + 1
    end
    s.houses = (s.houses or 0) + 1
    if wantNear then s.near = (s.near or 0) + 1 end
    HN.dlog("a household of " .. n .. " lives at " .. a.x .. "," .. a.y .. (wantNear and " (your part of the map)" or ""))
    return n
end

local seenAt = nil -- when your spawn was first seen settled (this session)
local broken = false -- making a household failed: no more tries this session (the next one starts afresh)
local stocking = false -- people of the start are still going through their houses (this session)
-- The "spawn.start" job: ten times a game second. One compare once the world has its people.
function Spawn.startStep()
    if not Spawn.ON or not RT.active or not Store.ready() then return end
    local s = Spawn.state()
    if (s.done and not stocking) or broken then return end
    local t0 = getTimestampMs()
    if s.done then
        -- their own houses, a few cupboards more than HN_Paper's own job gets through
        if Paper.workN == 0 then stocking = false return end
        for _ = 1, Spawn.SLICE_MOST do
            Paper.workStep()
            if Paper.workN == 0 or getTimestampMs() - t0 >= Spawn.SLICE_MS then break end
        end
        return
    end
    if HN.Auto ~= nil and HN.Auto.run ~= nil and not s.asked then return end -- (a self-running test has the world to itself, unless it asked for people)
    local px, py = you()
    if px == nil or RT.settling() then return end
    seenAt = seenAt or HN.now()
    if HN.now() - seenAt < Spawn.WAIT_MS then return end
    if s.want == nil then
        s.want, s.made, s.houses, s.near, s.sx, s.sy = Spawn.want(), 0, 0, 0, px, py
    end
    -- (a world whose people were still being made under a higher limit: no more of them than this one)
    if not s.asked and s.want > Spawn.MOST then s.want = Spawn.MOST end
    local now = Places.now()
    readHomes()
    for _ = 1, Spawn.SLICE_MOST do
        if s.made >= s.want or (s.miss or 0) >= Spawn.MISSES then break end
        local n = HN.tryOnce("spawn.household", Spawn.household, s, now)
        if n == nil then -- (it failed, and that is said once: no more tries this session, and nothing of it in the save)
            broken, homes = true, nil
            HN.log("the people of this world could not be made (" .. s.made .. " of " .. s.want .. " so far); it is tried again when the world is next loaded")
            return
        elseif n == 0 then s.miss = (s.miss or 0) + 1
        else s.made, s.miss = s.made + n, 0 end
        if getTimestampMs() - t0 >= Spawn.SLICE_MS then break end
    end
    homes = nil
    Spawn.count.worstMs = max(Spawn.count.worstMs, getTimestampMs() - t0)
    Spawn.count.passes = (Spawn.count.passes or 0) + 1
    if s.made < s.want and (s.miss or 0) < Spawn.MISSES then return end
    s.done, s.day, s.miss, s.nearMiss, s.asked = true, floor(now / 1440), nil, nil, nil
    nearList, homes, stocking = nil, nil, true
    HN.log("the world has its people: " .. s.made .. " of " .. s.want .. " in " .. s.houses .. " households, " .. (s.near or 0) .. " of them in your part of the map")
end

-- A world of n people, now, whatever the options say (tests; HN_SpawnTest). The start is made
-- afresh by the job above, in its slices. Those already in the world stay.
function Spawn.fill(n)
    local s = Spawn.state()
    for k in pairs(s) do s[k] = nil end
    local px, py = you()
    local most = isDebugEnabled ~= nil and isDebugEnabled() == true and Spawn.TEST_MOST or Spawn.MOST
    s.want, s.made, s.houses, s.near, s.sx, s.sy, s.asked = max(0, min(most, floor(n))), 0, 0, 0, px, py, true
    seenAt, broken, nearList, homes = HN.now() - Spawn.WAIT_MS, false, nil, nil
end

---------------------------------------------------------------------------
-- Newcomers
---------------------------------------------------------------------------

local gates = {} -- ways in with a road found this session: { x, y, ox, oy, rx, ry }
-- A way in: a spot at the edge of the built map (x, y), a point straight outside it (ox, oy), and
-- the first road that lies inward of it (rx, ry; nil: none within Spawn.EDGE_REACH). Of the
-- Spawn.EDGE_TRIES spots looked at, the one whose road is nearest: seen in game (42.23, the game's
-- own map), only one spot in twelve on the edge has a road within 1,500 tiles straight inward, so
-- one look would have had nearly everybody arrive across the fields. nil: not this time (the map's
-- size is not known yet, or every spot looked at was water, loaded or near you).
function Spawn.edge(px, py)
    local x0, y0, x1, y1 = Roads.bounds()
    if x0 == nil then return nil end
    local function ok(x, y) return not loaded(x, y) and (px == nil or HN.dist2(x, y, px, py) >= Spawn.EDGE_KEEP * Spawn.EDGE_KEEP) end
    if #gates >= 3 and roll() < 0.7 then -- (a way they are known to come by)
        local g = oneOf(gates)
        if ok(g[1], g[2]) then return g[1], g[2], g[3], g[4], g[5], g[6] end
    end
    local best, bestD = nil, nil
    for _ = 1, Spawn.EDGE_TRIES do
        local side, t = floor(roll() * 4), roll()
        local x, y, ix, iy
        if side == 0 then x, y, ix, iy = x0, y0 + (y1 - y0) * t, 1, 0
        elseif side == 1 then x, y, ix, iy = x1, y0 + (y1 - y0) * t, -1, 0
        elseif side == 2 then x, y, ix, iy = x0 + (x1 - x0) * t, y0, 0, 1
        else x, y, ix, iy = x0 + (x1 - x0) * t, y1, 0, -1 end
        x, y = floor(x), floor(y)
        local _, _, water = Roads.kind(x, y)
        if not water and ok(x, y) then
            local rx, ry, far = nil, nil, nil
            for d = 0, Spawn.EDGE_REACH, Spawn.EDGE_STEP do
                rx, ry = Roads.nearRoad(x + ix * d, y + iy * d, 1)
                if rx ~= nil then far = d break end
            end
            local g = { x, y, x - ix * 600, y - iy * 600, rx, ry }
            if far ~= nil and (bestD == nil or far < bestD) then best, bestD = g, far
            elseif best == nil then best = g end
        end
    end
    if best == nil then return nil end
    if bestD ~= nil and #gates < 40 then gates[#gates + 1] = best end
    return best[1], best[2], best[3], best[4], best[5], best[6]
end

-- Somebody arrives: alone, or two together. Returns how many (0: no way in found this time).
function Spawn.arrive(now)
    local room = Spawn.MOST - Store.count()
    if room <= 0 then return 0 end
    local px, py = you()
    local x, y, ox, oy, rx, ry = Spawn.edge(px, py)
    if x == nil then return 0 end
    local a = Spawn.person(x, y, 0, "came")
    a.from = oneOf(Spawn.OUTSIDE)
    Spawn.kit(a)
    local n = 1
    if room >= 2 and roll() < Spawn.PAIR and HN.Party ~= nil then
        local b = Spawn.person(x, y, 0, "came")
        local kind = draw(Spawn.BANDS)
        b.from = (kind == "family" or kind == "neighbors" or roll() < 0.6) and a.from or oneOf(Spawn.OUTSIDE)
        Spawn.kit(b)
        Spawn.pair(a, b, kind, now)
        HN.Party.join(b, a.id, "love")
        n = 2
    end
    -- inward: to the road, and down it to a town if the map shows one; else toward the middle of the map
    local far = Spawn.FAR[1] + (Spawn.FAR[2] - Spawn.FAR[1]) * roll()
    local tx, ty = Travel.ahead(a, rx or x, ry or y, far, true, ox, oy, now)
    if tx == nil then
        local x0, y0, x1, y1 = Roads.bounds()
        local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        local d = max(1, sqrt(HN.dist2(x, y, mx, my)))
        tx, ty = x + (mx - x) * min(1, far / d), y + (my - y) * min(1, far / d)
    end
    Travel.arrive(a, tx, ty)
    local s = Spawn.state()
    s.came = (s.came or 0) + n
    Spawn.count.came = Spawn.count.came + n
    HN.dlog(n .. " new at the edge of the map, " .. x .. "," .. y .. (rx ~= nil and ", making for the road at " .. rx .. "," .. ry or ", no road near") .. ", from " .. tostring(a.from))
    return n
end

-- Two who came together and are kin or friends: once the one who leads has a home, the other
-- lives there too (a household of two, as the pairs of the start are). Once a game hour: one
-- compare for nearly everybody.
function Spawn.together()
    if HN.House == nil then return end
    for id, rec in pairs(Store.records()) do
        local p = rec.party
        if p ~= nil and rec.kin ~= nil and rec.kin[p.w] ~= nil and rec.hh == nil and RT.bodies[id] == nil then
            local lead = Store.get(p.w)
            if lead ~= nil and lead.home ~= nil and RT.bodies[lead.id] == nil and not loaded(lead.home.x, lead.home.y) then
                local hid = lead.hh or HN.House.found(lead.home, lead)
                HN.House.moveIn(rec, hid, "love", lead.id)
                if rec.home ~= nil then rec.home.wet, rec.home.far = lead.home.wet, lead.home.far end
                Store.setPos(rec, lead.x, lead.y, lead.z)
                return -- (one an hour: the list of households has changed under the walk)
            end
        end
    end
end

-- The "spawn.hour" listener: once a game hour.
function Spawn.hour()
    if not Spawn.ON or not RT.active or not Store.ready() then return end
    local s = Spawn.state()
    if not s.done then return end
    HN.tryOnce("spawn.together", Spawn.together)
    local rate = Spawn.COME[Spawn.comeSetting()] or 0
    if rate <= 0 then return end
    local now = Places.now()
    local day = floor(now / 1440)
    if s.day ~= day then
        s.day = day
        -- the emptier the world, the likelier somebody comes
        local target = Spawn.target()
        local gap = max(0, 1 - Store.count() / target)
        local want = rate * target * gap
        local n = floor(want)
        if roll() < want - n then n = n + 1 end
        n = min(n, Spawn.DAY_BASE + floor(target / Spawn.DAY_PER))
        s.due = nil
        if n > 0 then
            -- by day, by the clock (the world's age counts its days from seven in the morning: GameTime.getWorldAgeHours)
            local clock = HN.hourOfDay()
            s.due = {}
            for i = 1, n do
                local at = Spawn.CAME_HOURS[1] + roll() * (Spawn.CAME_HOURS[2] - Spawn.CAME_HOURS[1])
                s.due[i] = now + floor(HN.mod(at - clock, 24) * 60)
            end
        end
    end
    if s.due ~= nil and Store.count() >= Spawn.MOST then s.due = nil end -- (the world is full)
    local due = s.due
    for i = 1, due ~= nil and #due or 0 do
        if now >= due[i] then
            local n = HN.tryOnce("spawn.arrive", Spawn.arrive, now) or 0
            if n > 0 or HN.disabled["spawn.arrive"] then
                table.remove(due, i)
                s.miss = nil
            else
                s.miss = (s.miss or 0) + 1
            end
            break -- (one an hour)
        end
    end
    if due ~= nil and #due == 0 then s.due = nil end
end

function Spawn.reset()
    seenAt, nearList, broken, homes, stocking = nil, nil, false, nil, false
    for i = #gates, 1, -1 do gates[i] = nil end
end

Sched:add({ name = "spawn.start", every = 100, clock = "game", perNpc = false, minRealMs = 100,
    fn = function() Spawn.startStep() end, why = "the people of a new world, a slice of 2 ms at a time; one compare once they are made" })
Sched:onClock("hour", "spawn.hour", function() Spawn.hour() end, false)
Events.OnGameStart.Add(function() Spawn.reset() end)

return Spawn
