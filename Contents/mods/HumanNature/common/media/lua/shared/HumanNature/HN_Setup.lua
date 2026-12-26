-- HN_Setup.lua (v0.3.42, bases-plan.md B11): your base set up in one press, and people who plan the rest.
--
-- (Joe, 2026-12-25: "All eight" to the list of what to bring over from his older mod. This is number one.)
--
-- Setup.look(base) goes over the house and its land once and says what it would mark, by what is really
-- there: food where the fridge is, medicine in the bathroom cabinet, clothes in the wardrobe, tools and
-- materials in a garage or in crates, the crew's beds where beds are, a guard before each door outside, a yard
-- round it, a corner for the dead. Nothing is marked by that. Your screen shows it (HN_BaseMode), you leave
-- out what you don't want, and Setup.take marks the rest. What you marked yourself is never touched.
--
-- What is missing is said, not made: no bed for somebody, no cupboard for weapons.
--
-- Planning (Setup.step): in a base whose people may plan (base.wish, a switch), they put down plans for
-- what the place lacks, one at a time and only when nothing else is planned: beds, boards on windows, rain
-- water, storage, a fire to cook on (HN_Settle.wants: the same wishes other people have for their homes).
-- They are plans like yours: somebody builds them with real things, and you can take them away. What you
-- took away they do not ask for again. A thing planned by them has p.w = the wish.
--
-- Saved: base.wish = true; base.did = { [wish] = how often }.
-- All numbers are Joe's to change.
--
-- Call rate: Setup.look on a press: once over the squares of the houses and the land (some thousands of
-- squares at most, a table read or two each). Setup.step once a second: a compare for each base of yours; the
-- look at what is lacking once a game hour, and then forty spots a second until a place is found.
--
-- Game calls (javap, 42.23): those of HN_Places (containers, rooms), IsoGridSquare.getDoorTo, getRoom;
-- ItemContainer.getType, getCapacity.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Base = require "HumanNature/HN_Base"
local Ghost = require "HumanNature/HN_Ghost"
local Larder = require "HumanNature/HN_Larder"
local Watch = require "HumanNature/HN_Watch"
local Settle = require "HumanNature/HN_Settle"
local Zone = require "HumanNature/HN_Zone"

local Setup = {}
HN.Setup = Setup

Setup.YARD = { 7, 5, 3 }     -- tiles of yard round it: the first that goes
Setup.POSTS = 2
Setup.HOUR = 60              -- game minutes between two looks at what is lacking
Setup.DAY = { 7, 20 }
-- What kind of cupboard suits what: by the game's name for it, and by the room it stands in.
Setup.SUITS = {
    { s = nil, k = "store", t = { fridge = 12, freezer = 10, restaurantdisplay = 5, overhead = 4, counter = 3, cupboard = 3, shelves = 2 }, r = { kitchen = 5, pantry = 6, grocery = 3 } },
    { s = "meds", k = "store", t = { medicine = 12, counter = 1, cupboard = 1 }, r = { bathroom = 4, pharmacy = 8, medical = 8 } },
    { s = "clothes", k = "store", t = { wardrobe = 12, dresser = 9, clothingrack = 8 }, r = { bedroom = 1 } },
    { s = "arms", k = "store", t = { militarylocker = 14, locker = 9, displaycase = 3, filingcabinet = 3, metal_shelves = 2, crate = 2, shelves = 1 }, r = { gunstore = 6, armory = 8 } },
    { s = "tools", k = "store", t = { toolcabinet = 14, metal_shelves = 6, crate = 4, shelves = 3, smallbox = 2, filingcabinet = 1 }, r = { garage = 6, shed = 6, storage = 3, toolstore = 5 } },
    { s = "mats", k = "store", t = { crate = 8, metal_shelves = 5, smallbox = 3, cardboardbox = 3, shelves = 2 }, r = { garage = 5, shed = 5, storage = 4 } },
    { s = "drop", k = "store", t = { crate = 5, smallbox = 4, cardboardbox = 4, shelves = 3, counter = 3, metal_shelves = 3, desk = 2, sidetable = 1, cupboard = 2 }, r = { hall = 3, livingroom = 2 }, door = true },
    { s = "ammo", k = "store", t = { militarylocker = 8, locker = 6, filingcabinet = 3, desk = 3, sidetable = 2, dresser = 2 }, r = {} },
}

---------------------------------------------------------------------------
-- What is there
---------------------------------------------------------------------------

-- The houses of a base: their cupboards, their rooms with beds, their doors to the outside.
local function survey(base)
    local o = { boxes = {}, rooms = {}, doors = {}, beds = 0 }
    local cell, grid = getCell(), getWorld():getMetaGrid()
    local x1, y1, x2, y2 = Base.bounds(base)
    local all, seen = ArrayList.new(), {}
    grid:getBuildingsIntersecting(x1, y1, x2 - x1 + 1, y2 - y1 + 1, all)
    local function boxesOn(sq, room)
        local l = sq:getObjects()
        for i = 0, l:size() - 1 do
            local c = Larder.container(l:get(i))
            if c ~= nil then o.boxes[#o.boxes + 1] = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), t = string.lower(tostring(c:getType())), cap = c:getCapacity(), r = room } return end
        end
    end
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        if base.b[def:getIDString()] ~= nil then
            local floors = Places.floors(def, -99)
            for _, z in ipairs(floors) do
                for _, room in ipairs(Places.roomList(def, z)) do
                    local name, half = string.lower(tostring(room.name)), 0
                    for _, r in ipairs(room.rects) do
                        for x = r[1], r[1] + r[3] - 1 do for y = r[2], r[2] + r[4] - 1 do
                            local sq = not seen[x .. "," .. y .. "," .. z] and cell:getGridSquare(x, y, z) or nil
                            seen[x .. "," .. y .. "," .. z] = true
                            if sq ~= nil then
                                boxesOn(sq, name)
                                local bed = Places.onSquare(sq, "bed")
                                if bed ~= nil and Places.restRank(bed) == Places.REAL_BED then half = half + 1 end
                                if z == 0 then
                                    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                                        local out = cell:getGridSquare(x + d[1], y + d[2], 0)
                                        if out ~= nil and out:getRoom() == nil and sq:getDoorTo(out) ~= nil then o.doors[#o.doors + 1] = { x = x, y = y, dx = d[1], dy = d[2] } end
                                    end
                                end
                            end
                        end end
                    end
                    if half > 0 then
                        local rects = {}
                        for k, r in ipairs(room.rects) do rects[k] = { r[1], r[2], r[1] + r[3] - 1, r[2] + r[4] - 1 } end
                        o.rooms[#o.rooms + 1] = { rects = rects, z = z, beds = math.max(1, math.floor(half / 2)), id = room.id }
                        o.beds = o.beds + math.max(1, math.floor(half / 2))
                    end
                end
            end
        end
    end
    -- (and what stands out on the land: crates of yours)
    for _, a in ipairs(base.areas) do for x = a[1], a[3] do for y = a[2], a[4] do
        local k = x .. "," .. y .. ",0"
        local sq = not seen[k] and cell:getGridSquare(x, y, 0) or nil
        seen[k] = true
        if sq ~= nil and sq:getRoom() == nil then boxesOn(sq, "outside") end
    end end end
    return o
end
Setup.survey = survey

local function suits(e, b, door)
    local v = e.t[b.t] or 0
    if v <= 0 then return 0 end
    for r, more in pairs(e.r) do if string.find(b.r, r, 1, true) ~= nil then v = v + more end end
    if e.door and door ~= nil and b.z == 0 then v = v + math.max(0, 6 - math.sqrt(HN.dist2(b.x, b.y, door.x, door.y))) end
    return v + math.min(1, (b.cap or 0) / 100) -- (of two alike the bigger one)
end

-- What it would mark: { land = rect or nil, marks = { { k, s, x, y, z } or { k, rects, z, x, y } }, lacks = { words' keys } }.
-- people: how many live there with you.
function Setup.look(id, people)
    local base = Base.get(id)
    if base == nil then return nil end
    local o = survey(base)
    local p, used = { marks = {}, lacks = {}, at = Base.n }, {}
    local function add(m) p.marks[#p.marks + 1] = m end
    for _, q in ipairs(base.parts or {}) do used[q.x .. "," .. q.y .. "," .. q.z] = true end
    -- the stores
    for _, e in ipairs(Setup.SUITS) do
        if #Base.parts(base, e.k, e.s) == 0 then
            local best, bestV = nil, 0
            for _, b in ipairs(o.boxes) do
                local v = not used[b.x .. "," .. b.y .. "," .. b.z] and Base.at(b.x, b.y) == id and suits(e, b, o.doors[1]) or 0
                if v > bestV then best, bestV = b, v end
            end
            if best ~= nil then
                used[best.x .. "," .. best.y .. "," .. best.z] = true
                add({ k = e.k, s = e.s, x = best.x, y = best.y, z = best.z })
            else p.lacks[#p.lacks + 1] = e.s or "store" end
        end
    end
    -- the beds: with two rooms or more, the smallest is yours
    if #Base.parts(base, "beds") == 0 and #o.rooms > 0 then
        table.sort(o.rooms, function(a, b) if a.beds ~= b.beds then return a.beds < b.beds end return tostring(a.id) < tostring(b.id) end)
        for i, r in ipairs(o.rooms) do
            local mine = i == 1 and #o.rooms > 1 and #Base.parts(base, "mineonly") == 0
            local ok = true
            for j = 1, #r.rects do for _, q in ipairs({ { r.rects[j][1], r.rects[j][2] }, { r.rects[j][3], r.rects[j][4] } }) do if Base.at(q[1], q[2]) ~= id then ok = false end end end
            if ok then add({ k = mine and "mineonly" or "beds", rects = r.rects, z = r.z, x = r.rects[1][1], y = r.rects[1][2] }) end
        end
    end
    if o.beds < people + 1 then p.lacks[#p.lacks + 1] = "bedsfor" end
    p.beds = o.beds
    -- the yard
    local x1, y1, x2, y2 = Base.bounds(base)
    local yard = false
    for _, a in ipairs(base.areas) do if a.k == "yard" then yard = true end end
    if not yard then
        for _, r in ipairs(Setup.YARD) do
            local a = { x1 - r, y1 - r, x2 + r, y2 + r }
            if p.land == nil and Base.no(a, id) == nil then p.land = a end
        end
    end
    local land = p.land or { x1, y1, x2, y2 }
    local function on(x, y) return Base.at(x, y) == id or p.land ~= nil and x >= land[1] and x <= land[3] and y >= land[2] and y <= land[4] end
    local function open(x, y) local sq = getCell():getGridSquare(x, y, 0) return sq ~= nil and sq:getRoom() == nil and Body.isStandable(sq) and on(x, y) and not used[x .. "," .. y .. ",0"] end
    -- a guard before each door, two at most and not side by side
    if #Watch.posts(base) == 0 then
        local set = {}
        for _, d in ipairs(o.doors) do
            for far = 3, 1, -1 do
                local x, y = d.x + d.dx * far, d.y + d.dy * far
                local near = false
                for _, q in ipairs(set) do if HN.dist2(x, y, q[1], q[2]) < 64 then near = true end end
                if not near and #set < Setup.POSTS and open(x, y) then
                    set[#set + 1] = { x, y }
                    used[x .. "," .. y .. ",0"] = true
                    add({ k = "post", x = x, y = y, z = 0 })
                end
            end
        end
        if #set == 0 then p.lacks[#p.lacks + 1] = "post" end
    end
    -- the dead: a corner of it all, as far from the door as can be
    if #Base.parts(base, "dump") == 0 then
        local d, best, bestD = o.doors[1] or { x = base.x, y = base.y }, nil, nil
        for _, c in ipairs({ { land[1] + 1, land[2] + 1 }, { land[3] - 1, land[2] + 1 }, { land[1] + 1, land[4] - 1 }, { land[3] - 1, land[4] - 1 } }) do
            for dx = 0, 2 do for dy = 0, 2 do
                local x, y = c[1] + (c[1] == land[1] + 1 and dx or -dx), c[2] + (c[2] == land[2] + 1 and dy or -dy)
                local far = open(x, y) and HN.dist2(x, y, d.x, d.y) or nil
                if far ~= nil and HN.Pyre ~= nil and HN.Pyre.safe(x, y, 1) then far = far + 1000000 end -- (one that can be burnt before one that can't)
                if far ~= nil and (bestD == nil or far > bestD) then best, bestD = { x, y }, far end
            end end
        end
        if best ~= nil then add({ k = "dump", x = best[1], y = best[2], z = 0 }) end
    end
    return p
end

-- Marked, all but what was left out (m.no; p.noLand). How many.
function Setup.take(id, p)
    local n = 0
    if p.land ~= nil and not p.noLand and Base.add(id, { p.land[1], p.land[2], p.land[3], p.land[4] }, "yard") == nil then n = n + 1 end
    for _, m in ipairs(p.marks) do
        if not m.no then
            if m.rects ~= nil then if Base.setRoom(id, m.k, m.rects, m.z) == nil then n = n + 1 end
            elseif Base.set(id, m.k, m.x, m.y, m.z, m.s) == true then n = n + 1 end
        end
    end
    Base.get(id).wish = true
    HN.log("set up: " .. n .. " mark(s)")
    return n
end

---------------------------------------------------------------------------
-- They plan too
---------------------------------------------------------------------------

local S = {}                 -- the session's: base id -> { house, wants, list, i, idle }
-- One base of yours, once a second.
function Setup.think(id, base)
    local s = S[id]
    if s == nil or s.of ~= base then s = { of = base } S[id] = s end -- (a new house gets the number of the one given up)
    local now = Places.now()
    if s.idle ~= nil and now < s.idle then return end
    local h = HN.hourOfDay()
    if h < Setup.DAY[1] or h >= Setup.DAY[2] then s.idle = now + Setup.HOUR return end
    for _, p in pairs(Ghost.all()) do if p.who == base.who and HN.Work.baseOf(p.e, p.f, p.x, p.y) == id then s.idle, s.house = now + Setup.HOUR, nil return end end -- (enough planned already)
    if s.house == nil then
        local people = {}
        for rid, r in pairs(Store.records()) do if r.home ~= nil and base.b[r.home.b] ~= nil and not r.dead and Base.theirs(r, base) and HN.RT.bodies[rid] ~= nil then people[#people + 1] = r end end
        table.sort(people, function(a, b) return a.id < b.id end)
        if #people == 0 then s.idle = now + 5 return end -- (nobody about just now: soon again)
        s.people, s.house = people, Settle.read(base, people)
        if s.house == nil then s.idle = now + Setup.HOUR return end
        s.wants, s.list = Settle.wants(base, people, s.house), nil
    end
    local wish = s.wants[1]
    if wish == nil or wish.post then -- (where guards stand is yours to say)
        if wish ~= nil then table.remove(s.wants, 1) return end
        s.idle, s.house = now + Setup.HOUR, nil
        return
    end
    local before = {}
    for pid in pairs(Ghost.all()) do before[pid] = true end
    local r = Settle.plan(id, base, s, wish)
    if r == nil then return end
    base.did = base.did or {}
    if r == "made" then
        base.did[wish.k] = (base.did[wish.k] or 0) + 1
        for pid, p in pairs(Ghost.all()) do if not before[pid] then p.w = wish.k end end
        Base.tell(id, "wish", s.people[1 + HN.mod(now, #s.people)], wish.k)
        HN.log(base.n .. ": they would like: " .. wish.k)
        s.idle, s.house = now + Setup.HOUR, nil
    else
        base.did[wish.k] = 1000 -- (no room for it here)
        table.remove(s.wants, 1)
    end
end
function Setup.step(player)
    if player == nil or Store.houseCount("base") == 0 then return end
    for id, base in pairs(Base.all()) do
        if base.wish and base.h == nil and HN.dist2(player:getX(), player:getY(), base.x, base.y) <= 3600 then HN.tryOnce("setup.think", Setup.think, id, base) end
    end
end
-- You took a plan of theirs away: they do not ask for that again.
function Setup.unwished(p)
    if p == nil or p.w == nil then return end
    local base = Base.get(HN.Work.baseOf(p.e, p.f, p.x, p.y))
    if base ~= nil then base.did = base.did or {} base.did[p.w] = 1000 end
end
function Setup.reset() S = {} end

return Setup
