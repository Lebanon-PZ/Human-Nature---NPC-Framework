local HN = require "HumanNature/HN_Core"

local Places = {}
HN.Places = Places

Places.MAX = 8
Places.SEARCHED_MAX = 12
Places.NO_HOURS = 2
Places.EMPTY_HOURS = 24
Places.SQUARES_PER_PASS = 10
Places.MAX_ROOMS = 30
Places.LOOK_R = 40
Places.LOOK_STEP = 4
Places.HOME_NEAR = 20
Places.KNOWN_R = 60
Places.FOOD_LOOK = 40
Places.ROOMS_MAX = 60
Places.KEEPS = 1000000000

Places.ROOMS = {
    water = { "bathroom", "kitchen", "laundry", "bath" },
    food = { "kitchen", "pantry", "storage", "dining", "livingroom" },
    bed = { "bedroom", "bed" },
}

Places.WORD = { sink = "sink", toilet = "toilet", bathtub = "bath", shower = "shower", bed = "bed" }

function Places.now()
    return math.floor(HN.worldMinutes() + 0.5)
end

function Places.remember(rec, k, x, y, z, sx, sy, b, now)
    local list = rec.places
    if list == nil then
        list = {}
        rec.places = list
    end
    for i = 1, #list do
        local p = list[i]
        if p.k == k and p.x == x and p.y == y and p.z == z then
            p.sx, p.sy, p.b, p.at, p.no = sx, sy, b, now, nil
            return p
        end
    end
    local p = { k = k, x = x, y = y, z = z, sx = sx, sy = sy, b = b, at = now }
    list[#list + 1] = p
    if #list > Places.MAX then
        local home = rec.home ~= nil and rec.home.b or nil
        local oldest = nil
        for i = 1, #list do
            if (home == nil or list[i].b ~= home) and (oldest == nil or (list[i].at or 0) < (list[oldest].at or 0)) then oldest = i end
        end
        table.remove(list, oldest or 1)
    end
    return p
end

Places.knownHook = nil
Places.likeHook = nil
function Places.known(rec, k, now, x, y)
    local list = rec.places
    if list == nil then return nil end
    local best, best2 = nil, Places.KNOWN_R * Places.KNOWN_R
    for i = 1, #list do
        local p = list[i]
        if p.k == k and (p.no == nil or now >= p.no) and (Places.knownHook == nil or Places.knownHook(rec, p) ~= false) then
            local d2 = HN.dist2(x, y, p.x, p.y)
            if p.q ~= nil and k ~= "bed" and d2 <= Places.KNOWN_R * Places.KNOWN_R and not Places.dares(rec, k) then d2 = Places.KNOWN_R * Places.KNOWN_R + 1 end
            if d2 <= Places.KNOWN_R * Places.KNOWN_R and rec.home ~= nil and p.b ~= nil and p.b == rec.home.b then
                local d = math.max(0, math.sqrt(d2) - Places.HOME_NEAR)
                d2 = d * d
            end
            if p.q ~= nil and d2 <= best2 then
                local d = math.sqrt(d2) + (Places.REAL_BED - p.q) * Places.WORSE
                d2 = d * d
            end
            if Places.likeHook ~= nil and d2 <= Places.KNOWN_R * Places.KNOWN_R then d2 = Places.likeHook(rec, k, p, d2) or d2 end
            if d2 <= best2 then best, best2 = p, d2 end
        end
    end
    return best
end

function Places.fail(p, now, hours)
    if p ~= nil then p.no = now + math.floor((hours or Places.NO_HOURS) * 60) end
end

function Places.leftAlone(rec, k, x, y, z, now)
    for _, p in ipairs(rec.places or {}) do
        if p.k == k and p.x == x and p.y == y and p.z == z then return p.no ~= nil and now < p.no end
    end
    return false
end

function Places.forget(rec, p)
    local list = rec.places
    if list == nil then return end
    for i = #list, 1, -1 do
        if list[i] == p then table.remove(list, i) end
    end
end

function Places.searched(rec, b, k, now)
    local list = rec.searched
    if list == nil or b == nil then return false end
    for i = 1, #list do
        local s = list[i]
        if s.b == b and s.k == k and now - (s.at or 0) < Places.EMPTY_HOURS * 60 then return true end
    end
    return false
end

function Places.markSearched(rec, b, k, now)
    if b == nil then return end
    local list = rec.searched
    if list == nil then
        list = {}
        rec.searched = list
    end
    for i = 1, #list do
        if list[i].b == b and list[i].k == k then
            list[i].at = now
            return
        end
    end
    list[#list + 1] = { b = b, k = k, at = now }
    while #list > Places.SEARCHED_MAX do table.remove(list, 1) end
end

function Places.buildingOf(sq)
    if sq == nil then return nil end
    local b = sq:getBuilding()
    if b == nil then return nil end
    local def = b:getDef()
    if def == nil then return nil end
    if def:isUserDefined() then return nil end
    return def, def:getIDString()
end

function Places.knowRoom(rec, id, now)
    if id == nil then return end
    local m = rec.rooms
    if m == nil then
        m = {}
        rec.rooms, rec.roomsN = m, 0
    end
    if m[id] == nil then rec.roomsN = (rec.roomsN or 0) + 1 end
    m[id] = now
    if rec.roomsN > Places.ROOMS_MAX then
        local list = {}
        for k, t in pairs(m) do list[#list + 1] = { k = k, t = t } end
        table.sort(list, function(a, b) return a.t < b.t end)
        for i = 1, math.floor(Places.ROOMS_MAX / 4) do
            if list[i].k ~= id then m[list[i].k] = nil; rec.roomsN = rec.roomsN - 1 end
        end
    end
end

function Places.knowsRoom(rec, id)
    return id ~= nil and rec ~= nil and rec.rooms ~= nil and rec.rooms[id] ~= nil
end

function Places.seeRoom(rec, st, sq)
    if sq == nil then return end
    local room = sq:getRoom()
    if room == st.pRoom then return end
    st.pRoom = room
    if room == nil then return end
    local rd = room:getRoomDef()
    if rd == nil then return end
    Places.knowRoom(rec, rd:getIDString(), Places.now())
end

local function roomRank(name, words)
    if name == nil then return 1000 end
    for i = 1, #words do
        if string.find(name, words[i], 1, true) ~= nil then return i end
    end
    return 1000
end

function Places.roomList(def, z)
    local list = {}
    local rds = def:getRooms()
    for i = 0, rds:size() - 1 do
        local rd = rds:get(i)
        if rd:getZ() == z then
            local rs = rd:getRects()
            local rects, area, cx, cy = {}, 0, 0, 0
            for j = 0, rs:size() - 1 do
                local r = rs:get(j)
                local rx, ry, rw, rh = r:getX(), r:getY(), r:getW(), r:getH()
                rects[#rects + 1] = { rx, ry, rw, rh }
                local a = rw * rh
                cx, cy, area = cx + (rx + rw / 2) * a, cy + (ry + rh / 2) * a, area + a
            end
            if area > 0 then
                list[#list + 1] = { name = rd:getName(), id = rd:getIDString(), rects = rects, cx = cx / area, cy = cy / area }
            end
        end
    end
    return list
end

function Places.rank(room, k)
    return roomRank(room.name, Places.ROOMS[k] or {})
end
function Places.suits(room, k) return Places.rank(room, k) < 1000 end

function Places.order(all, k, x, y, rec, skip)
    local words = Places.ROOMS[k] or {}
    local list = {}
    for i = 1, #all do
        local r = all[i]
        if skip == nil or not skip[r.id] then
            r.known = Places.knowsRoom(rec, r.id)
            local rank = roomRank(r.name, words)
            local group = 2
            if not r.known then group, rank = 1, 0 elseif rank < 1000 then group = 0 end
            r.group, r.rank, r.d2 = group, rank, HN.dist2(x, y, r.cx, r.cy)
            list[#list + 1] = r
        end
    end
    table.sort(list, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.d2 < b.d2
    end)
    while #list > Places.MAX_ROOMS do table.remove(list) end
    return list
end

function Places.rooms(def, z, k, x, y, rec)
    return Places.order(Places.roomList(def, z), k, x, y, rec)
end

function Places.roomSpot(room, z)
    local cell = getCell()
    local best, bx, by = nil, nil, nil
    for i = 1, #room.rects do
        local r = room.rects[i]
        for x = r[1], r[1] + r[3] - 1 do
            for y = r[2], r[2] + r[4] - 1 do
                local d2 = HN.dist2(x + 0.5, y + 0.5, room.cx, room.cy)
                if best == nil or d2 < best then
                    local sq = cell:getGridSquare(x, y, z)
                    if sq ~= nil and sq:isFree(false) then best, bx, by = d2, x, y end
                end
            end
        end
    end
    return bx, by
end

local SIDES = { { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }
function Places.standBeside(x, y, z, fx, fy)
    local cell = getCell()
    local osq = cell:getGridSquare(x, y, z)
    if osq == nil then return nil end
    if osq:isFree(false) then return x, y end
    local best, bx, by = nil, nil, nil
    for i = 1, #SIDES do
        local nx, ny = x + SIDES[i][1], y + SIDES[i][2]
        local sq = cell:getGridSquare(nx, ny, z)
        if sq ~= nil and sq:isFree(false) and not osq:isBlockedTo(sq) then
            local d2 = HN.dist2(nx + 0.5, ny + 0.5, fx, fy)
            if best == nil or d2 < best then best, bx, by = d2, nx, ny end
        end
    end
    return bx, by
end

function Places.isWater(obj)
    return obj:hasWater() and not obj:isTaintedWater() and obj:getFluidAmount() > 0
end

Places.daresHook = nil
Places.riskHook = nil
function Places.isBadWater(obj)
    return obj:hasWater() and obj:isTaintedWater() and obj:getFluidAmount() > 0
end
function Places.dares(rec, k)
    return rec ~= nil and Places.daresHook ~= nil and Places.daresHook(rec, k) == true
end
function Places.anyWater(obj, rec)
    if not obj:hasWater() or obj:getFluidAmount() <= 0 then return false end
    return not obj:isTaintedWater() or Places.dares(rec, "water")
end
function Places.openWater(sq)
    local f = sq:getFloor()
    return f ~= nil and f:hasWater() == true and Places.isBadWater(f)
end
function Places.shore(x, y, z, fx, fy)
    local cell = getCell()
    for _ = 1, Places.LOOK_R * 2 do
        if x == fx and y == fy then return nil end
        local nx, ny = x, y
        if math.abs(fx - x) >= math.abs(fy - y) then nx = x + (fx > x and 1 or -1) else ny = y + (fy > y and 1 or -1) end
        local sq = cell:getGridSquare(nx, ny, z)
        if sq == nil then return nil end
        if not Places.openWater(sq) then
            if sq:isFree(false) and not sq:isBlockedTo(cell:getGridSquare(x, y, z)) then return x, y, nx, ny end
            return nil
        end
        x, y = nx, ny
    end
    return nil
end

function Places.word(obj, fallback)
    if instanceof(obj, "IsoWorldInventoryObject") then return "floor" end
    local props = obj:getProperties()
    if props ~= nil then
        local name = props:get("CustomName")
        if type(name) == "string" and name ~= "" then
            local low = string.lower(name)
            return Places.WORD[low] or low
        end
    end
    return fallback or "tap"
end

Places.canHook = nil
function Places.goodFood(item)
    if item:getCategory() ~= "Food" then return false end
    if item:getHungChange() >= 0 then return false end
    if item:isRotten() or item:isFrozen() or item:isPoison() or item:isSpice() or item:isAlcoholic() then return false end
    if item:isbDangerousUncooked() and not item:isCooked() then return false end
    local si = item:getScriptItem()
    if si ~= nil and si:isCantEat() == true then return false end
    return true
end

function Places.riskyFood(item)
    if item:getCategory() ~= "Food" or item:getHungChange() >= 0 then return false end
    if item:isFrozen() or item:isPoison() or item:isSpice() or item:isAlcoholic() then return false end
    if not item:isRotten() and not (item:isbDangerousUncooked() and not item:isCooked()) then return false end
    local si = item:getScriptItem()
    return si == nil or si:isCantEat() ~= true
end

function Places.bad(item)
    local v = 0
    local th, un = item:getThirstChange(), item:getUnhappyChange()
    if type(th) == "number" and th > 0 then v = v + th end
    if type(un) == "number" and un > 0 then v = v + un / 100 end
    return v
end

function Places.containers(obj)
    local n = obj:getContainerCount()
    if n == nil or n <= 0 then return nil end
    local list = {}
    for i = 0, n - 1 do
        local c = obj:getContainerByIndex(i)
        if c ~= nil then list[#list + 1] = c end
    end
    return list
end

function Places.explore(c)
    if c:isExplored() then return end
    if isClient() then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    ItemPicker.fillContainer(c, p)
    c:setExplored(true)
end

function Places.foodIn(obj, first, rec, bad)
    if instanceof(obj, "IsoWorldInventoryObject") then
        local it = obj:getItem()
        if it == nil or not Places.goodFood(it) then return nil end
        return { { item = it, wio = obj, fill = -it:getHungChange(), bad = Places.bad(it), keeps = it:getOffAgeMax() >= Places.KEEPS } }
    end
    local cs = Places.containers(obj)
    if cs == nil then return nil end
    local out, dares = nil, nil
    for i = 1, #cs do
        local c = cs[i]
        Places.explore(c)
        local items = c:getItemsFromCategory("Food")
        local n = items:size()
        if n > Places.FOOD_LOOK then n = Places.FOOD_LOOK end
        for j = 0, n - 1 do
            local it = items:get(j)
            local can, good = nil, it ~= nil and Places.goodFood(it)
            if good then
                out = out or {}
                out[#out + 1] = { item = it, c = c, fill = -it:getHungChange(), bad = Places.bad(it), keeps = it:getOffAgeMax() >= Places.KEEPS }
                if first then return out end
            elseif it ~= nil and rec ~= nil and Places.canHook ~= nil then
                can = Places.canHook(it, rec)
            end
            if can == nil and bad and it ~= nil and dares ~= false and not good and Places.riskyFood(it) then
                if dares == nil then dares = Places.dares(rec, "food") end
                if dares then
                    out = out or {}
                    out[#out + 1] = { item = it, c = c, fill = -it:getHungerChange(), bad = Places.bad(it), keeps = false, risk = Places.riskHook(rec, it) }
                    if first then return out end
                end
            end
            if can ~= nil then
                out = out or {}
                out[#out + 1] = { item = it, c = c, fill = can, keeps = true, can = true }
                if first then return out end
            end
        end
    end
    return out
end

Places.MEAL = 0.3
function Places.part(fill, hunger)
    if fill < Places.MEAL then return 1 end
    if fill * 0.25 >= hunger - 0.0001 then return 0.25 elseif fill * 0.5 >= hunger - 0.0001 then return 0.5 end
    return 1
end

function Places.bestFood(list, hunger)
    if list == nil then return nil end
    local best, bestScore = nil, nil
    for i = 1, #list do
        local f = list[i]
        local score = math.abs(f.fill * (f.can and 1 or Places.part(f.fill, hunger)) - hunger)
        if f.keeps then score = score + 0.05 end
        score = score + (f.bad or 0)
        if f.risk ~= nil then score = score + 1 + f.risk / 30 end
        if bestScore == nil or score < bestScore then best, bestScore = f, score end
    end
    return best
end

function Places.hasFood(obj, rec) return Places.foodIn(obj, true, rec) ~= nil end

Places.REAL_BED = 3
Places.WORSE = 15
Places.NOT_TO_SLEEP = { "toilet", "stool", "swing", "table", "block", "stump", "ottoman", "coffin", "desk", "counter" }
Places.TO_LIE_ON = { "couch", "sofa", "bench", "pew", "hay" }
Places.TO_SIT_IN = { "chair", "seat" }
local function named(n, words)
    for i = 1, #words do if string.find(n, words[i], 1, true) ~= nil then return true end end
    return false
end
function Places.restRank(obj)
    if obj:getSprite() == nil then return nil end
    local props = obj:getProperties()
    if props == nil or props:has(IsoFlagType.bed) ~= true then return nil end
    local n = string.lower(tostring(props:get("CustomName") or ""))
    if named(n, Places.NOT_TO_SLEEP) then return nil end
    if named(n, Places.TO_LIE_ON) then return 2 end
    if named(n, Places.TO_SIT_IN) or string.find(Places.bedType(obj), "Chair", 1, true) ~= nil then return 1 end
    return Places.REAL_BED
end
function Places.isBed(obj) return Places.restRank(obj) ~= nil end

Places.LOW = 8
Places.FLAT = { "sleeping bag", "tent", "shelter", "mat" }
function Places.lowBed(obj)
    local props = obj:getProperties()
    if props == nil then return false end
    local h = tonumber(props:get("Surface") or "")
    if h ~= nil then return h <= Places.LOW end
    local n = string.lower(tostring(props:get("CustomName") or ""))
    for i = 1, #Places.FLAT do
        if n == Places.FLAT[i] or string.find(n, " " .. Places.FLAT[i], 1, true) ~= nil then return true end
    end
    return false
end
function Places.bedType(obj)
    local props = obj:getProperties()
    local t = props ~= nil and props:get("BedType") or nil
    if type(t) ~= "string" or t == "" then return "averageBed" end
    return t
end

function Places.faces(obj)
    local props = obj.getProperties ~= nil and obj:getProperties() or nil
    local f = props ~= nil and tostring(props:get("Facing") or "") or ""
    if f == "N" or f == "S" then return "ns" elseif f == "E" or f == "W" then return "ew" end
    return nil
end
local HALF = { { 0, -1 }, { 0, 1 }, { 1, 0 }, { -1, 0 } }
function Places.bedHalf(x, y, z)
    local cell = getCell()
    for i = 1, #HALF do
        local nx, ny = x + HALF[i][1], y + HALF[i][2]
        if Places.onSquare(cell:getGridSquare(nx, ny, z), "bed") ~= nil then return nx, ny end
    end
    return nil
end

Places.TEST = { water = Places.anyWater, food = function(obj, rec) return Places.foodIn(obj, true, rec, true) ~= nil end, bed = Places.isBed }

Places.noteHook = nil
function Places.onSquare(sq, k, rec)
    local test = Places.TEST[k]
    if sq == nil or test == nil then return nil end
    local objs = sq:getObjects()
    if objs == nil then return nil end
    local note = rec ~= nil and (k == "supplies" or k == "shelter") and Places.noteHook or nil
    local found = nil
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if o ~= nil then
            if note ~= nil then HN.tryOnce("places.note", note, rec, o, sq) end
            if found == nil and test(o, rec) then found = o end
            if found ~= nil and note == nil then return found end
        end
    end
    if found ~= nil then return found end
    if k == "food" then
        local w = sq:getWorldObjects()
        for i = 0, (w ~= nil and w:size() or 0) - 1 do
            local o = w:get(i)
            if o ~= nil and Places.foodIn(o, true) ~= nil then return o end
        end
    end
    return nil
end

function Places.floors(def, z)
    local seen, out = {}, {}
    local rds = def:getRooms()
    for i = 0, rds:size() - 1 do
        local rz = rds:get(i):getZ()
        if rz ~= z and not seen[rz] then
            seen[rz] = true
            out[#out + 1] = rz
        end
    end
    table.sort(out, function(a, b)
        local da, db = math.abs(a - z), math.abs(b - z)
        if da ~= db then return da < db end
        return a > b
    end)
    return out
end

function Places.scanStart(room, z)
    return { room = room, z = z, ri = 1, x = nil, y = nil }
end

function Places.scanStep(scan, k, n, rec)
    local cell = getCell()
    local rects = scan.room.rects
    local left = n or Places.SQUARES_PER_PASS
    while left > 0 do
        local r = rects[scan.ri]
        if r == nil then return "done" end
        if scan.x == nil then scan.x, scan.y = r[1], r[2] end
        local sq = cell:getGridSquare(scan.x, scan.y, scan.z)
        left = left - 1
        local found = Places.onSquare(sq, k, rec)
        local fx, fy = scan.x, scan.y
        scan.x = scan.x + 1
        if scan.x >= r[1] + r[3] then
            scan.x = r[1]
            scan.y = scan.y + 1
            if scan.y >= r[2] + r[4] then
                scan.ri = scan.ri + 1
                scan.x, scan.y = nil, nil
            end
        end
        if found ~= nil then return found, fx, fy end
    end
    return nil
end

function Places.lookStart(x, y, z)
    return { x = math.floor(x), y = math.floor(y), z = z, r = Places.LOOK_STEP }
end

function Places.lookStep(look, rec, k, now, skip, note)
    if look.r > Places.LOOK_R then return "none" end
    local cell = getCell()
    local r, s = look.r, Places.LOOK_STEP
    local best, best2 = nil, nil
    local steps = math.floor(r / s)
    for i = -steps, steps do
        for j = -steps, steps do
            if i == -steps or i == steps or j == -steps or j == steps then
                local x, y = look.x + i * s, look.y + j * s
                local sq = cell:getGridSquare(x, y, look.z)
                if sq ~= nil then
                    if note ~= nil then note(sq, x, y) end
                    local def, id = Places.buildingOf(sq)
                    if def ~= nil and not Places.searched(rec, id, k, now) and (skip == nil or not skip(x, y, id)) then
                        local d2 = HN.dist2(x, y, look.x, look.y)
                        if best2 == nil or d2 < best2 then best, best2 = sq, d2 end
                    end
                end
            end
        end
    end
    look.r = r + s
    return best
end

return Places
