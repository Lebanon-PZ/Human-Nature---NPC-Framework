-- HN_Home.lua (v0.2.99, living-plan.md L5, first half): a home.
--
-- One building at a time that a survivor thinks of as theirs: where they go at dusk, shut
-- the doors, sleep and feel safer.
--   rec.home = { b = the building's id, x, y, z = where they come back to in it, q = how good
--                it seemed, at = since (game minute), shut = when it was last shut up }
-- Saved with them.
--
-- Picking one (Home.rate, Home.consider): whenever they have been through a house (stocking
-- up, or looking for somewhere to live) and when they wake up rested in one. What counts is
-- what they saw there:
--   for it:     somewhere to sleep (a bed 20, a couch 10, a chair 3), water (12), food (6);
--   against it: more than two doors to the outside, windows, a gap with no door in it, a big
--               place with many rooms, zombies seen near it not long ago, somebody else
--               living there.
-- Over Home.LINE it is theirs; as the night comes on they are less choosy. Somebody who has
-- a home moves only to a clearly better one (Home.MOVE more).
--
-- Two goals for the picker (HN_Goals):
--  * "gohome": the pull of home by the hour (Home.pull): nothing by day, from five in the
--    afternoon more and more, strong at night; being hurt pulls too, distance is against it,
--    a cautious person feels it more. It stays under being Drowsy at night (55) and well
--    under real hunger and thirst. There, they shut what is open to the outside: doors,
--    windows, curtains (the chores of HN_Goals, for the whole floor). Shut, not locked.
--  * "findhome": no home, or one that is dangerous now. By day hardly more than doing
--    nothing, so stocking up comes first; at dusk it presses. The search is the one for
--    supplies, with eyes for somewhere to live.
--
-- Safe (Home.safe): inside it, shut up, no zombie known of close by. Worked out when asked,
-- never stored. There a zombie further off in the street does not keep them from sleeping
-- (Goals.nearHook: 8 tiles in place of 20).
--
-- A home gone bad: zombies seen at it are remembered as anywhere (Flee.dangerOn). While that
-- lasts they do not go back; if they find somewhere else first, that is home from then on.
--
-- Their own places come first: a bed, a tap, food at home counts as Places.HOME_NEAR tiles
-- nearer, and is not forgotten for newer ones.
--
-- Joe's call 5 (living-plan.md), built to its suggestion and his to change: never a building
-- a player made (a house on the map that a player happens to live in cannot be told apart
-- from any other), and doors are shut, not locked.
--
-- Not yet: keeping spare things there (the second half of L5), a house shared on purpose
-- (groups), sitting down of an evening, far away on paper (L8).
--
-- Session: Home.seen (id -> what they saw in the house they are going through).
--
-- Call rate: the two scores when the picker thinks (on news, every 10 game minutes): table
-- math and two game calls. While they go through a house: about six calls for each object on
-- the squares they look at anyway (4 or 10 a game second). A rating: once a house, over the
-- route map that walking through it has made already. The chores: the floor's squares once
-- an evening, Home.SQUARES at most.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Flee = require "HumanNature/HN_Flee"
local Grey = require "HumanNature/HN_Grey"
local RouteMap = require "HumanNature/HN_RouteMap"
local Goals = require "HumanNature/HN_Goals"

local Home = {}
HN.Home = Home

Home.ON = true
Home.BED = { 3, 10, 20 }  -- a chair, a couch, a bed (Places.restRank)
Home.WATER, Home.FOOD = 12, 6
Home.DOORS = 2            -- doors to the outside that are no worry
Home.DOOR, Home.WINDOW, Home.GAP = 3, 0.7, 12 -- against it, each: a door more, a window, an opening with no door
Home.ROOMS = 10           -- rooms that are no worry ...
Home.ROOM = 0.5           -- ... and each one more
Home.DANGER, Home.DANGER_R = 20, 25
Home.TAKEN = 12           -- somebody else lives there
Home.LINE = 18            -- good enough by day
Home.LINE_NIGHT = 8       -- ... and at night
Home.MOVE = 12            -- a home is given up for one this much better
Home.GREY = 3
Home.PULL = { { 0, 50 }, { 5, 50 }, { 7, 0 }, { 17, 0 }, { 21, 40 }, { 23, 50 }, { 24, 50 } } -- hour, pull
Home.FAR = 0.15           -- against going back: each tile
Home.HURT = 0.4           -- for it: each point of health gone
Home.MOST = 52            -- under Drowsy at night (55)
Home.LOOKING = 12         -- looking for a home by day
Home.AT_HOME_R = 8        -- home and shut: a zombie further off than this does not keep them awake
Home.BAD_R = 8            -- zombies seen this near it: not now
Home.SHUT_HOURS = 10      -- shut up once an evening
Home.SQUARES = 500        -- of one floor, gone over for open doors
Home.CHORES = 12
Home.ILL = 10             -- (v0.2.102) ... and each level of being ill adds
Home.seen = {}
Home.testHour = nil       -- { id, hour }: a test's own evening

Places.ROOMS.shelter = { "bedroom", "kitchen", "bathroom", "livingroom" }
Places.TEST.shelter = function() return false end -- (nothing to walk to: it is what they see on the way, Places.noteHook)

local function name(rec) return Store.fullName(rec) end

function Home.hour(rec)
    local t = Home.testHour
    if t ~= nil and t.id == rec.id then return t.hour end
    return HN.hourOfDay()
end

-- The pull of home at this hour, 0 to 50.
function Home.pull(h)
    local p = Home.PULL
    for i = 2, #p do
        if h <= p[i][1] then
            local a, b = p[i - 1], p[i]
            return a[2] + (b[2] - a[2]) * (h - a[1]) / (b[1] - a[1])
        end
    end
    return p[#p][2]
end

---------------------------------------------------------------------------
-- What they saw of a house
---------------------------------------------------------------------------

-- HN_Places calls this for every object on a square gone through for supplies or shelter.
Places.noteHook = function(rec, o, sq)
    local s = Home.seen[rec.id]
    if s == nil then return end
    local q = Places.restRank(o)
    if q ~= nil and (s.bed == nil or q > s.bed.q) then
        s.bed = { q = q, x = sq:getX(), y = sq:getY(), z = sq:getZ(), w = Places.word(o, "bed") }
    end
    if s.water == nil and Places.isWater(o) then s.water = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
end
Goals.enterHook = function(rec, b, x, y, z)
    Home.seen[rec.id] = { b = b }
    RouteMap.request(getCell():getGridSquare(x, y, z)) -- (its doors and windows, by the time they have been through it)
end

local function knownIn(rec, k, b)
    local best = nil
    for _, p in ipairs(rec.places or {}) do
        if p.k == k and p.b == b and (k == "bed" or p.q == nil) and (best == nil or (p.q or 3) > (best.q or 3)) then best = p end
    end
    return best
end

-- Does somebody else live there? Everybody's record: for people on paper, who can't be asked
-- what they have seen. (v0.2.106: somebody with a body knows it only by having seen it:
-- Meet.livedIn.)
function Home.taken(rec, b)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and r.home ~= nil and r.home.b == b and not (rec.hh ~= nil and rec.hh == r.hh) then return true end
    end
    return false
end

-- How good a home this would be: a number, and the reasons for the console.
-- m = its route map (nil: not known, nothing counted).
function Home.rate(rec, st, b, m, x, y, z)
    local s = Home.seen[rec.id]
    if s ~= nil and s.b ~= b then s = nil end
    local v, why = 0, {}
    local function add(n, text)
        if n ~= 0 then v = v + n; why[#why + 1] = text end
    end
    local bed, water = s ~= nil and s.bed or nil, s ~= nil and s.water or nil
    local kb = knownIn(rec, "bed", b)
    if kb ~= nil and (bed == nil or (kb.q or 3) > bed.q) then bed = { q = kb.q or 3, w = kb.w or "bed" } end
    if bed ~= nil then add(Home.BED[bed.q], "a " .. bed.w) end
    if water ~= nil or knownIn(rec, "water", b) ~= nil then add(Home.WATER, "water") end
    if knownIn(rec, "food", b) ~= nil then add(Home.FOOD, "food") end
    if m ~= nil then
        local doors, windows, gaps = 0, 0, 0
        local out = m.byRoom.out or {}
        for i = 1, #out do
            local k = out[i].kind
            if k == "door" then doors = doors + 1 elseif k == "window" then windows = windows + 1 else gaps = gaps + 1 end
        end
        if doors > Home.DOORS then add(-Home.DOOR * (doors - Home.DOORS), doors .. " doors out") end
        add(-Home.WINDOW * windows, windows .. " windows")
        add(-Home.GAP * gaps, gaps .. " gap(s) with no door")
        local n = 0
        for _ in pairs(m.rooms) do n = n + 1 end
        if n > Home.ROOMS then add(-Home.ROOM * (n - Home.ROOMS), n .. " rooms") end
    end
    if st ~= nil and Flee.dangerOn(rec, st, Flee.worldMinutes(), z, x, y, x, y, Home.DANGER_R) ~= nil then add(-Home.DANGER, "zombies about") end
    if HN.Meet.livedIn(rec, b) then add(-Home.TAKEN, "somebody lives there") end
    return v, table.concat(why, ", ")
end

-- Been through this house, or woken up in it: is it one to live in? True when it is
-- theirs from now on.
function Home.consider(rec, st, body, nowMin)
    if not Home.ON then return false end
    local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    local sq = getCell():getGridSquare(x, y, z)
    local def, b = Places.buildingOf(sq)
    if def == nil then return false end
    local h = rec.home
    if h ~= nil and h.b == b then return false end
    local m = RouteMap.mapFor(sq, true)
    if m ~= nil and not m.built then m = nil end
    local v, why = Home.rate(rec, st, b, m, x, y, z)
    local line = Home.LINE - (Home.LINE - Home.LINE_NIGHT) * Home.pull(Home.hour(rec)) / 50
    if h ~= nil and Home.usable(rec, st) then line = math.max(line, h.q + Home.MOVE) end
    if not Grey.over(rec, st, "home", v - line, Home.GREY, HN.now()) then
        HN.dlog(name(rec) .. " would not live here: " .. HN.round(v) .. " of " .. HN.round(line) .. " (" .. why .. ")")
        return false
    end
    -- what they saw of it is worth remembering
    local s = Home.seen[rec.id]
    local spot = nil
    local function keep(k, p)
        local sx, sy = Places.standBeside(p.x, p.y, p.z, body:getX(), body:getY())
        if sx == nil then return nil end
        local e = Places.remember(rec, k, p.x, p.y, p.z, sx, sy, b, nowMin)
        if p.q ~= nil and p.q < Places.REAL_BED then e.q, e.w = p.q, p.w end
        return e
    end
    rec.home = { b = b, x = x, y = y, z = z, q = v, at = nowMin }
    if HN.Larder ~= nil then HN.Larder.move(rec, h) end -- (v0.2.104)
    if s ~= nil and s.b == b then
        if s.bed ~= nil then spot = keep("bed", s.bed) end
        if s.water ~= nil then keep("water", s.water) end
    end
    if spot ~= nil and spot.z == z then rec.home.x, rec.home.y = spot.sx, spot.sy end
    HN.log(name(rec) .. " makes this their home, at " .. rec.home.x .. "," .. rec.home.y .. " (" .. HN.round(v) .. ": " .. why .. ")" .. (h ~= nil and " and gives up the old one" or ""))
    return true
end

---------------------------------------------------------------------------
-- Being there
---------------------------------------------------------------------------

function Home.inside(rec, body)
    local h = rec.home
    if h == nil or body == nil then return false end
    local _, b = Places.buildingOf(body:getCurrentSquare())
    return b == h.b
end

-- Not while zombies were seen at it not long ago.
function Home.usable(rec, st)
    local h = rec.home
    return h ~= nil and Flee.dangerOn(rec, st, Flee.worldMinutes(), h.z, h.x, h.y, h.x, h.y, Home.BAD_R) == nil
end

function Home.isShut(rec, nowMin)
    local h = rec.home
    return h ~= nil and h.shut ~= nil and nowMin - h.shut < Home.SHUT_HOURS * 60
end

function Home.safe(rec, st, body, nowMin)
    return Home.ON and Home.isShut(rec, nowMin) and Home.inside(rec, body)
        and not Goals.zombieNear(st, HN.now(), body:getX(), body:getY(), Home.AT_HOME_R)
end

-- How near a zombie keeps them up (HN_Goals asks before sleeping).
Goals.nearHook = function(rec, st, body, r)
    if rec.home == nil or r <= Home.AT_HOME_R then return r end
    if Home.safe(rec, st, body, Places.now()) then return Home.AT_HOME_R end
    return r
end
Goals.restedHook = function(body, rec, st, nowMin) Home.consider(rec, st, body, nowMin) end

-- What is open to the outside on this floor of the house at (x, y, z), nearest first.
function Home.chores(x, y, z)
    local cell = getCell()
    local def, b = Places.buildingOf(cell:getGridSquare(x, y, z))
    if def == nil then return {} end
    local function mine(xx, yy)
        local _, b2 = Places.buildingOf(cell:getGridSquare(xx, yy, z))
        return b2 == b
    end
    local out, left, had = {}, Home.SQUARES, {}
    local rooms = Places.roomList(def, z)
    for i = 1, #rooms do
        for _, r in ipairs(rooms[i].rects) do
            left = left - r[3] * r[4]
            if left < 0 then break end
            Goals.openThings(r[1], r[2], r[3], r[4], x, y, z, function(c)
                if c.kind == "light" or had[c.obj] then return end
                -- one side of it is not in the house
                local ox, oy = c.x, c.y - 1
                if c.north ~= true then ox, oy = c.x - 1, c.y end
                if mine(c.x, c.y) == mine(ox, oy) then return end
                had[c.obj] = true
                out[#out + 1] = c
            end)
        end
    end
    table.sort(out, function(p, q) return p.d2 < q.d2 end)
    while #out > Home.CHORES do table.remove(out) end
    return out
end

---------------------------------------------------------------------------
-- The two goals
---------------------------------------------------------------------------

local function care(rec) return 0.8 + 0.4 * Traits.personality(rec, "caution") / 100 end
local function resting(rec, what, nowMin) return rec.gNo ~= nil and rec.gNo[what] ~= nil and nowMin < rec.gNo[what] end

-- How much they want to go home (or, there, to shut it up for the night).
function Home.goScore(rec, st, nowMin, x, y, body)
    if not Home.ON or rec.home == nil or resting(rec, "gohome", nowMin) or not Home.usable(rec, st) then return 0 end
    local h = rec.home
    local s = Home.pull(Home.hour(rec))
    if Home.inside(rec, body) then
        if Home.isShut(rec, nowMin) then return 0 end
    else
        if rec.hp ~= nil then s = s + Home.HURT * (100 - Health.overall(rec, Needs.now())) end
        if HN.Ill ~= nil then s = s + Home.ILL * HN.Ill.level(rec) end -- (v0.2.102)
        s = s - Home.FAR * math.sqrt(HN.dist2(x, y, h.x, h.y))
    end
    return math.max(0, math.min(Home.MOST, s * care(rec)))
end

function Home.findScore(rec, st, nowMin)
    if not Home.ON or resting(rec, "findhome", nowMin) or (rec.home ~= nil and Home.usable(rec, st)) then return 0 end
    local s = math.max(Home.LOOKING, Home.pull(Home.hour(rec)) - 3) * care(rec)
    return math.min(Home.MOST - 3, s)
end

Goals.add({
    name = "gohome", kind = "home", word = "home", keep = 5, safeR = 6, restMin = 60,
    score = function(rec, st, nowMin, x, y)
        if st ~= nil and st.asleep then return 0 end
        return Home.goScore(rec, st, nowMin, x, y, HN.RT.bodies[rec.id])
    end,
    placeOf = function(rec)
        local h = rec.home
        return { k = "home", x = h.x, y = h.y, z = h.z, sx = h.x, sy = h.y, b = h.b }
    end,
    setOut = function(rec, body)
        if Home.inside(rec, body) then return "sees to the house for the night" end
        return "heads home"
    end,
    secure = Home.chores,
    words = { before = " for the night", wait = " keeps still: a zombie is right outside", rest = " leaves the rest as it is" },
    settle = function(body, rec, st, g, nowMin)
        if not Home.inside(rec, body) then return nil end
        rec.home.shut = nowMin
        return name(rec) .. " is home for the night"
    end,
})

Goals.add({
    name = "findhome", kind = "shelter", word = "somewhere to live", tookWord = "takes", direct = true, keep = 5, restMin = 60,
    none = " finds nowhere to live round here",
    score = function(rec, st, nowMin)
        local test = Home.testHour ~= nil and Home.testHour.id == rec.id
        if st ~= nil and (st.asleep or (not test and not HN.Stock.free(rec, true))) then return 0 end
        return Home.findScore(rec, st, nowMin)
    end,
    why = function(rec) return rec.home ~= nil and "zombies were at their home" or "they have no home" end,
    enough = function() return false end,
    after = function() return nil end,
    leave = function() end,
})

-- Been through a house (HN_Goals, at the end of each). True: the search for one is over.
Goals.houseHook = function(body, rec, st, g, nowMin)
    local took = Home.consider(rec, st, body, nowMin)
    return took and g.name == "findhome"
end

return Home
