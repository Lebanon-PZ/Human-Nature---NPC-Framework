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
Home.BED = { 3, 10, 20 }
Home.WATER, Home.FOOD = 12, 6
Home.DOORS = 2
Home.DOOR, Home.WINDOW, Home.GAP = 3, 0.7, 12
Home.ROOMS = 10
Home.ROOM = 0.5
Home.DANGER, Home.DANGER_R = 20, 25
Home.TAKEN = 12
Home.LINE = 18
Home.LINE_NIGHT = 8
Home.MOVE = 12
Home.TOGETHER = 20
Home.GREY = 3
Home.PULL = { { 0, 50 }, { 5, 50 }, { 7, 0 }, { 17, 0 }, { 21, 40 }, { 23, 50 }, { 24, 50 } }
Home.FAR = 0.15
Home.HURT = 0.4
Home.MOST = 52
Home.LOOKING = 12
Home.AT_HOME_R = 8
Home.BAD_R = 8
Home.SHUT_HOURS = 10
Home.SQUARES = 500
Home.CHORES = 12
Home.ILL = 10
Home.seen = {}
Home.testHour = nil

Places.ROOMS.shelter = { "bedroom", "kitchen", "bathroom", "livingroom" }
Places.TEST.shelter = function() return false end

local function name(rec) return Store.fullName(rec) end

function Home.hour(rec)
    local t = Home.testHour
    if t ~= nil and t.id == rec.id then return t.hour end
    return HN.hourOfDay()
end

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
    RouteMap.request(getCell():getGridSquare(x, y, z))
end

local function knownIn(rec, k, b)
    local best = nil
    for _, p in ipairs(rec.places or {}) do
        if p.k == k and p.b == b and (k == "bed" or p.q == nil) and (best == nil or (p.q or 3) > (best.q or 3)) then best = p end
    end
    return best
end

function Home.taken(rec, b)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and r.home ~= nil and r.home.b == b and not (rec.hh ~= nil and rec.hh == r.hh) then return true end
    end
    return false
end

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
    if HN.Petrol ~= nil then add(math.floor((HN.tryOnce("home.petrol", HN.Petrol.homeWorth, rec, x, y) or 0) + 0.5), "petrol pumps") end
    if HN.Towns ~= nil then add(math.floor(HN.Towns.points(rec, x, y) + 0.5), "where they like to be") end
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

function Home.shared(rec)
    local h = rec.home ~= nil and HN.House ~= nil and HN.House.of(rec) or nil
    return h ~= nil and h.b == rec.home.b and (h.you ~= nil or #HN.House.members(rec.hh) > 1)
end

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
    local shared = Home.shared(rec)
    if h ~= nil and (shared or Home.usable(rec, st)) then line = math.max(line, (h.q or 0) + Home.MOVE + (shared and Home.TOGETHER or 0)) end
    if not Grey.over(rec, st, "home", v - line, Home.GREY, HN.now()) then
        HN.dlog(name(rec) .. " would not live here: " .. HN.round(v) .. " of " .. HN.round(line) .. " (" .. why .. ")")
        return false
    end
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
    if HN.Larder ~= nil then HN.Larder.move(rec, h) end
    if s ~= nil and s.b == b then
        if s.bed ~= nil then spot = keep("bed", s.bed) end
        if s.water ~= nil then keep("water", s.water) end
    end
    if spot ~= nil and spot.z == z then rec.home.x, rec.home.y = spot.sx, spot.sy end
    HN.log(name(rec) .. " makes this their home, at " .. rec.home.x .. "," .. rec.home.y .. " (" .. HN.round(v) .. ": " .. why .. ")" .. (h ~= nil and " and gives up the old one" or ""))
    return true
end

function Home.inside(rec, body)
    local h = rec.home
    if h == nil or body == nil then return false end
    local _, b = Places.buildingOf(body:getCurrentSquare())
    return b == h.b
end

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

Goals.nearHook = function(rec, st, body, r)
    if rec.home == nil or r <= Home.AT_HOME_R then return r end
    if Home.safe(rec, st, body, Places.now()) then return Home.AT_HOME_R end
    return r
end
Goals.restedHook = function(body, rec, st, nowMin) Home.consider(rec, st, body, nowMin) end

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

local function care(rec) return 0.8 + 0.4 * Traits.personality(rec, "caution") / 100 end
local function resting(rec, what, nowMin) return rec.gNo ~= nil and rec.gNo[what] ~= nil and nowMin < rec.gNo[what] end

function Home.goScore(rec, st, nowMin, x, y, body)
    if not Home.ON or rec.home == nil or resting(rec, "gohome", nowMin) or not Home.usable(rec, st) then return 0 end
    local h = rec.home
    local s = Home.pull(Home.hour(rec))
    if Home.inside(rec, body) then
        if Home.isShut(rec, nowMin) then return 0 end
    else
        if rec.hp ~= nil then s = s + Home.HURT * (100 - Health.overall(rec, Needs.now())) end
        if HN.Ill ~= nil then s = s + Home.ILL * HN.Ill.level(rec) end
        s = s - Home.FAR * math.sqrt(HN.dist2(x, y, h.x, h.y))
    end
    return math.max(0, math.min(Home.MOST, s * care(rec)))
end

function Home.findScore(rec, st, nowMin)
    if not Home.ON or resting(rec, "findhome", nowMin) or (rec.home ~= nil and (Home.usable(rec, st) or Home.shared(rec))) then return 0 end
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

Goals.houseHook = function(body, rec, st, g, nowMin)
    local took = Home.consider(rec, st, body, nowMin)
    return took and g.name == "findhome"
end

return Home
