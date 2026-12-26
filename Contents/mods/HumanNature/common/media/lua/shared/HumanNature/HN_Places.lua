-- Human Nature: places a survivor knows, and finding new ones (v0.1.106,
-- survival-plan.md stages 2 to 4: "What a survivor knows: places" and "Finding
-- things"). Used by the goals (HN_Goals.lua): where to drink, and later where to eat.
--
-- Knowledge from sight (Joe, 2026-12-19): a survivor uses only what they have found.
--  * A place is learned by standing in the room and looking through it: a few
--    squares a pass (Places.SQUARES_PER_PASS), so a 30-square kitchen takes three
--    seconds, and it looks like someone going through a kitchen.
--  * Known places live in the record (rec.places, Places.MAX at most, oldest out
--    first): plain numbers and a building id, saved with them. A place that failed
--    (dry, gone, could not be reached, zombies there) is left alone for
--    Places.NO_HOURS. A building searched and found to have none of a thing is not
--    searched for it again for Places.EMPTY_HOURS (rec.searched, Places.SEARCHED_MAX).
--  * The one bit of god's eye: from outside they can tell where the nearest
--    building is (a house can be seen from the street). Its rooms and what is in
--    them they have to walk in and look at.
--  * (v0.1.111, Joe's eat test: "hows he know where the food is? he has to find it")
--    A room's name (kitchen, bathroom) is known only once they have stood in it
--    (rec.rooms, Places.seeRoom). In a house they don't know, they go through the
--    rooms nearest first; the kitchen-first order is used only for rooms they have
--    been in. Still known without seeing: where the rooms of a building they are in
--    lie (the way a person sees doors and hallways), not what they are.
--
-- Read from the 42.23 jar and the game's own Lua:
--  * IsoGridSquare:getBuilding():getDef() -> BuildingDef: getIDString() (the exact id,
--    see HN_RouteMap), getRooms() (RoomDef, every floor), isUserDefined() (a building
--    a player made: left alone, survival-plan.md call 4).
--  * RoomDef: getName() ("kitchen", "bathroom" ...), getZ(), getRects() (RoomRect:
--    getX, getY, getW, getH).
--  * IsoGridSquare:getObjects() (a list: size, get), isFree(false), isBlockedTo(sq).
--  * Water, as the game's own "drink" (ISTakeWaterAction): IsoObject:hasWater() (knows
--    about the water being shut off and what is left in the pipes),
--    isTaintedWater(), getFluidAmount(). Only clean water: a river or a rain barrel
--    is tainted and left for later (survival-plan.md call 5).
--    (v0.2.102) Bad water (a river, a rain barrel, a puddle: isTaintedWater) and bad food
--    (rotten, or raw meat) count for somebody who would sooner be ill than go without
--    (Places.daresHook, HN_Ill); a place like that is kept with q = 1 and nobody goes back
--    to it who does not have to.
--  * A name for the console: the object's "CustomName" property ("Sink", "Toilet").
--  * Food on the floor (v0.1.117): the square's world items (getWorldObjects, each an
--    IsoWorldInventoryObject; getItem). Taken as the game's own pick-up does
--    (ISGrabItemAction): transmitRemoveItemFromSquare, removeFromWorld,
--    removeFromSquare, then the item's setWorldItem(nil).
--  * Beds (v0.1.114), as the game's own sleep menu finds them
--    (ISWorldObjectContextMenu): an object with a sprite whose properties have the
--    "bed" flag (IsoFlagType.bed). A bed covers two squares, both flagged. Its
--    quality is its "BedType" property (goodBed, averageBed, badBed; none means
--    averageBed: ISWorldObjectContextMenu.getBedQuality), which sets how fast they
--    rest (Needs.BED).
--  * Food (v0.1.110), as the game's own "eat" sees it: an object's containers
--    (IsoObject:getContainerCount, getContainerByIndex: a fridge has two), the food in
--    one (ItemContainer:getItemsFromCategory("Food")). Good food (Places.goodFood):
--    category "Food", it fills (Food:getHungChange() below 0), not rotten, frozen,
--    poison, a spice or a drink with alcohol, not dangerous raw unless cooked, and not
--    one the game says can't be eaten as it is (a closed can: the script item's
--    isCantEat). A container nobody has opened yet is filled first, exactly as the
--    game does when a player opens it (ISInventoryPage:checkExplored and the loader in
--    LoadGridsquarePerformanceWorkaround: ItemPicker.fillContainer, then
--    setExplored(true)); one that is already filled is never filled again.
--
-- Call rates:
--  * Looking through a room: Places.SQUARES_PER_PASS squares per goal pass (once a
--    game second, only while that survivor is searching that room): each square
--    one getObjects and a few calls per object. About 40 to 80 calls a pass.
--  * Looking for the nearest building from outside: one ring of squares
--    Places.LOOK_STEP apart per pass, out to Places.LOOK_R: at most 8 x 40 / 4 = 80
--    square reads a pass, about 10 passes, once when a search starts outside.
--  * Everything else (known places, the room list of a building) is table work or a
--    few calls, once per search.
--  * Places.seeRoom: once a game second per survivor with a body (from the goals
--    job): one square read and one room read; two more reads only when the room they
--    stand in has changed.
--  * Food: per container on a square looked at, one getItemsFromCategory and at most
--    Places.FOOD_LOOK items, about 10 calls each. Only while going through a room.

local HN = require "HumanNature/HN_Core"

local Places = {}
HN.Places = Places

Places.MAX = 8               -- known places kept per survivor
Places.SEARCHED_MAX = 12     -- buildings remembered as searched
Places.NO_HOURS = 2          -- a place that failed is left alone this long
Places.EMPTY_HOURS = 24      -- a building with none of a thing is not searched for it again this long
Places.SQUARES_PER_PASS = 10 -- squares looked at per pass while going through a room
Places.MAX_ROOMS = 30        -- rooms gone through in one building, every floor, at most
                             -- (v0.1.117: was 8 and one floor; big stores and flats were given up early)
Places.LOOK_R = 40           -- the nearest building is looked for this far out ...
Places.LOOK_STEP = 4         -- ... on squares this far apart (one ring a pass)
Places.HOME_NEAR = 20        -- (v0.2.99) a place at home counts as this much nearer
Places.KNOWN_R = 60          -- a known place further than this is not walked to
Places.FOOD_LOOK = 40        -- food items looked at in one container, at most (v0.1.117: was 10)
Places.ROOMS_MAX = 60        -- rooms remembered as been in, per survivor (oldest quarter out)
Places.KEEPS = 1000000000    -- getOffAgeMax of food that never goes off (the game's own number)

-- Rooms to look in first, by what is wanted. A room whose name holds one of these
-- words comes first, in this order; the other rooms on the floor follow. A mod can
-- add words.
Places.ROOMS = {
    water = { "bathroom", "kitchen", "laundry", "bath" },
    food = { "kitchen", "pantry", "storage", "dining", "livingroom" },
    bed = { "bedroom", "bed" },
}

-- Plain words for what is found, by the object's CustomName (lower case).
Places.WORD = { sink = "sink", toilet = "toilet", bathtub = "bath", shower = "shower", bed = "bed" }

-- The world clock in whole game minutes (the fraction drifts: KAHLUA-LUA51.md 8).
function Places.now()
    return math.floor(HN.worldMinutes() + 0.5)
end

---------------------------------------------------------------------------
-- Known places (in the record, saved)
---------------------------------------------------------------------------

-- Remember a place: k = "water" or "food", x, y, z = the thing, sx, sy = where to
-- stand to use it, b = its building's id (or nil). The same spot again is updated.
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
        -- (v0.2.99: what is at home is kept, unless there is nothing else to let go)
        local home = rec.home ~= nil and rec.home.b or nil
        local oldest = nil
        for i = 1, #list do
            if (home == nil or list[i].b ~= home) and (oldest == nil or (list[i].at or 0) < (list[oldest].at or 0)) then oldest = i end
        end
        table.remove(list, oldest or 1)
    end
    return p
end

-- The nearest known place of kind k that is not being left alone, within
-- Places.KNOWN_R of (x, y) on any floor, or nil.
Places.knownHook = nil      -- (v0.3.32) fn(rec, place) -> false: not for them (HN_Zone)
Places.likeHook = nil       -- (v0.3.48) fn(rec, k, place, d2) -> d2: as if it were nearer (HN_Points)
function Places.known(rec, k, now, x, y)
    local list = rec.places
    if list == nil then return nil end
    local best, best2 = nil, Places.KNOWN_R * Places.KNOWN_R
    for i = 1, #list do
        local p = list[i]
        if p.k == k and (p.no == nil or now >= p.no) and (Places.knownHook == nil or Places.knownHook(rec, p) ~= false) then
            local d2 = HN.dist2(x, y, p.x, p.y)
            if p.q ~= nil and k ~= "bed" and d2 <= Places.KNOWN_R * Places.KNOWN_R and not Places.dares(rec, k) then d2 = Places.KNOWN_R * Places.KNOWN_R + 1 end -- (v0.2.102)
            if d2 <= Places.KNOWN_R * Places.KNOWN_R and rec.home ~= nil and p.b ~= nil and p.b == rec.home.b then -- (v0.2.99) at home
                local d = math.max(0, math.sqrt(d2) - Places.HOME_NEAR)
                d2 = d * d
            end
            if p.q ~= nil and d2 <= best2 then -- (v0.2.96) a chair: as if it were that much further off
                local d = math.sqrt(d2) + (Places.REAL_BED - p.q) * Places.WORSE
                d2 = d * d
            end
            if Places.likeHook ~= nil and d2 <= Places.KNOWN_R * Places.KNOWN_R then d2 = Places.likeHook(rec, k, p, d2) or d2 end
            if d2 <= best2 then best, best2 = p, d2 end
        end
    end
    return best
end

-- A place that failed: left alone for hours (default Places.NO_HOURS).
function Places.fail(p, now, hours)
    if p ~= nil then p.no = now + math.floor((hours or Places.NO_HOURS) * 60) end
end

-- (v0.2.104) Is this very spot one they failed at not long ago? Coming across it again on the
-- same search does not make it any easier to get to.
function Places.leftAlone(rec, k, x, y, z, now)
    for _, p in ipairs(rec.places or {}) do
        if p.k == k and p.x == x and p.y == y and p.z == z then return p.no ~= nil and now < p.no end
    end
    return false
end

-- Forget a place (it is gone).
function Places.forget(rec, p)
    local list = rec.places
    if list == nil then return end
    for i = #list, 1, -1 do
        if list[i] == p then table.remove(list, i) end
    end
end

-- Was building b searched for kind k lately and found to have none?
function Places.searched(rec, b, k, now)
    local list = rec.searched
    if list == nil or b == nil then return false end
    for i = 1, #list do
        local s = list[i]
        if s.b == b and s.k == k and now - (s.at or 0) < Places.EMPTY_HOURS * 60 then return true end
    end
    return false
end

-- Building b has none of kind k (they looked).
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

---------------------------------------------------------------------------
-- Buildings and rooms (game reads)
---------------------------------------------------------------------------

-- The building a square is in: its BuildingDef and id, or nil. A building a player
-- made is left alone (nil).
function Places.buildingOf(sq)
    if sq == nil then return nil end
    local b = sq:getBuilding()
    if b == nil then return nil end
    local def = b:getDef()
    if def == nil then return nil end
    if def:isUserDefined() then return nil end
    return def, def:getIDString()
end

---------------------------------------------------------------------------
-- Rooms they have been in (in the record, saved): room id (the game's exact id
-- text) -> game minute last there. rec.roomsN counts them.
---------------------------------------------------------------------------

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
        -- too many: let go of the oldest quarter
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

-- Where they stand now: the room is known from here on. st.pRoom keeps the room
-- object last seen, so nothing more is read while they stay in one room.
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

-- The rooms of a building on floor z, as read from the game (once per building a
-- search goes into): { name, id, rects = { {x, y, w, h}, ... }, cx, cy } each.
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

-- How well a room suits kind k: its place in Places.ROOMS[k] (1 best), or 1000.
function Places.rank(room, k)
    return roomRank(room.name, Places.ROOMS[k] or {})
end
function Places.suits(room, k) return Places.rank(room, k) < 1000 end

-- The order to go through rooms (from Places.roomList) for kind k, by what survivor
-- rec knows (v0.1.111), standing at (x, y):
--  1. rooms they have been in or seen (v0.1.112) whose name is in Places.ROOMS[k],
--     in that order;
--  2. rooms they don't know, nearest first;
--  3. rooms they know with another name, nearest first.
-- skip[id] true: left out (already gone through). At most Places.MAX_ROOMS. Each
-- room gets known, group and rank set. Table work only: no game calls.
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

-- Both at once: the rooms of a building on floor z in the order to go through them.
function Places.rooms(def, z, k, x, y, rec)
    return Places.order(Places.roomList(def, z), k, x, y, rec)
end

-- A square to walk to in a room: free, nearest the room's middle. At most the room's
-- own squares are looked at (once per room, when they set off for it).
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

-- Where to stand to use a thing on square (x, y, z): the square itself if one can
-- stand there, else the free side square with nothing between, nearest (fx, fy).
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

---------------------------------------------------------------------------
-- What is on a square
---------------------------------------------------------------------------

-- Clean water a person can drink from (as the game's own "drink" checks it).
function Places.isWater(obj)
    return obj:hasWater() and not obj:isTaintedWater() and obj:getFluidAmount() > 0
end

-- (v0.2.102) Water that can make them ill, and whether they would take that risk. The hooks
-- are HN_Ill's. Places.dares is asked only at the sight of something bad.
Places.daresHook = nil -- fn(rec, k): do they need it that badly? k = "water" or "food"
Places.riskHook = nil  -- fn(rec, item): the poison to expect in this food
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
-- Open water on this square: a river, a lake, a deep puddle. Two calls on dry land.
function Places.openWater(sq)
    local f = sq:getFloor()
    return f ~= nil and f:hasWater() == true and Places.isBadWater(f)
end
-- The bank of the open water at (x, y), coming from (fx, fy): the water's last square and the
-- square of dry land beside it, or nil. At most Places.LOOK_R squares and a bit, once.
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

-- A plain word for a thing: "sink", "toilet" ... from its CustomName; an item lying on
-- the ground is "floor".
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

-- Food a person would eat as it is (see the header). One item, about 10 calls.
Places.canHook = nil -- (v0.2.92, set by HN_Pack) fn(item, rec) -> what this closed can fills once open, to someone who can open it
function Places.goodFood(item)
    if item:getCategory() ~= "Food" then return false end
    if item:getHungChange() >= 0 then return false end
    if item:isRotten() or item:isFrozen() or item:isPoison() or item:isSpice() or item:isAlcoholic() then return false end
    if item:isbDangerousUncooked() and not item:isCooked() then return false end
    local si = item:getScriptItem()
    if si ~= nil and si:isCantEat() == true then return false end
    return true
end

-- (v0.2.102) Food that could make them ill: rotten, or meat that is still raw.
function Places.riskyFood(item)
    if item:getCategory() ~= "Food" or item:getHungChange() >= 0 then return false end
    if item:isFrozen() or item:isPoison() or item:isSpice() or item:isAlcoholic() then return false end
    if not item:isRotten() and not (item:isbDangerousUncooked() and not item:isCooked()) then return false end
    local si = item:getScriptItem()
    return si == nil or si:isCantEat() ~= true
end

-- (v0.2.92) What is against eating it, on the same scale as what it fills: the thirst it
-- leaves (dry pasta, coffee powder) and how unpleasant it is (the game's unhappiness: raw
-- fish, a dead rat). Nobody picks that while there is better; someone with nothing else
-- still eats it.
function Places.bad(item)
    local v = 0
    local th, un = item:getThirstChange(), item:getUnhappyChange()
    if type(th) == "number" and th > 0 then v = v + th end
    if type(un) == "number" and un > 0 then v = v + un / 100 end
    return v
end

-- The containers of an object, as a Lua list (most objects: none).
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

-- A container nobody has opened yet: fill it the way the game does for a player. One
-- that is filled already is left as it is. Single player only for now (in MP the
-- server fills containers).
function Places.explore(c)
    if c:isExplored() then return end
    if isClient() then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    ItemPicker.fillContainer(c, p)
    c:setExplored(true)
end

-- The good food in an object's containers, or the food item lying there (obj an
-- IsoWorldInventoryObject, v0.1.117): { {item, c, wio, fill, keeps}, ... } (at most
-- Places.FOOD_LOOK items per container), or nil when there is none. first: stop at the
-- first good one (looking through a room only needs to know there is some). rec
-- (v0.2.92): who is looking: a closed can is food to someone with an opener ({ can = true }).
-- bad (v0.2.102): what could make them ill counts too, to someone who needs it that badly
-- ({ risk = the poison to expect }).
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
            if can == nil and bad and it ~= nil and dares ~= false and not good and Places.riskyFood(it) then -- (v0.2.102)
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

-- The food to eat now from a list (Places.foodIn): the one whose fill is nearest what
-- they need (hunger, 0 to 1); food that goes off before food that keeps, when the two
-- are about as good (0.05).
function Places.bestFood(list, hunger)
    if list == nil then return nil end
    local best, bestScore = nil, nil
    for i = 1, #list do
        local f = list[i]
        local score = math.abs(f.fill - hunger)
        if f.keeps then score = score + 0.05 end
        score = score + (f.bad or 0) -- (v0.2.92)
        if f.risk ~= nil then score = score + 1 + f.risk / 30 end -- (v0.2.102: last of all)
        if bestScore == nil or score < bestScore then best, bestScore = f, score end
    end
    return best
end

function Places.hasFood(obj, rec) return Places.foodIn(obj, true, rec) ~= nil end

-- A bed (see the header): one sprite and one flag read.
-- (v0.2.96, Joe: "whyd she sleep on the toilet? there should be some logic to that") What
-- there is to sleep on, and how willingly. The game lets a player sleep on everything with
-- its "bed" flag, and that is on toilets, bar stools, swings and tables too: it is the
-- player who knows better. By the thing's own name (CustomName):
--   3 a bed: also a sleeping bag, a tent, a mattress; and any name we don't know
--   2 a couch or a bench: stretched out on it
--   1 a chair: sitting up
--   nil nobody sleeps there: the floor is better
-- They look through the building for the best there is, and settle for less only when
-- there is nothing more to look at. A chair they know counts as Places.WORSE tiles
-- further off for each step down, so a bed across the street beats the chair right here.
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

-- How good a bed is, as the game names it (a key of Needs.BED).
-- (v0.2.94) Something to sleep on that lies on the ground: a sleeping bag, a tent, a mat,
-- a bare mattress. The game's tiles give a bed's height in pixels (Surface: 21 to 29 for
-- a bed, 5 for a mattress); the flat ones have none, so they go by name.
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

-- (v0.3.32) Which way a bed lies: "ns", "ew", or nil (the tile does not say).
function Places.faces(obj)
    local props = obj.getProperties ~= nil and obj:getProperties() or nil
    local f = props ~= nil and tostring(props:get("Facing") or "") or ""
    if f == "N" or f == "S" then return "ns" elseif f == "E" or f == "W" then return "ew" end
    return nil
end
-- The other half of the bed on square (x, y, z): the next square, N, S, E or W, with a
-- bed on it. Returns its x, y, or nil (a one-square bed).
local HALF = { { 0, -1 }, { 0, 1 }, { 1, 0 }, { -1, 0 } }
function Places.bedHalf(x, y, z)
    local cell = getCell()
    for i = 1, #HALF do
        local nx, ny = x + HALF[i][1], y + HALF[i][2]
        if Places.onSquare(cell:getGridSquare(nx, ny, z), "bed") ~= nil then return nx, ny end
    end
    return nil
end

-- The kinds of thing looked for, each a test on one object: Places.TEST.water(obj).
Places.TEST = { water = Places.anyWater, food = function(obj, rec) return Places.foodIn(obj, true, rec, true) ~= nil end, bed = Places.isBed }

Places.noteHook = nil -- (v0.2.99) fn(rec, obj, sq): what they see of a house as they go through it (HN_Home)
-- The first thing of kind k on square sq, or nil. rec: who is looking (may be nil).
function Places.onSquare(sq, k, rec)
    local test = Places.TEST[k]
    if sq == nil or test == nil then return nil end
    local objs = sq:getObjects()
    if objs == nil then return nil end
    local note = rec ~= nil and (k == "supplies" or k == "shelter") and Places.noteHook or nil -- (v0.2.99)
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
    -- (v0.1.117) food lying on the floor
    if k == "food" then
        local w = sq:getWorldObjects()
        for i = 0, (w ~= nil and w:size() or 0) - 1 do
            local o = w:get(i)
            if o ~= nil and Places.foodIn(o, true) ~= nil then return o end
        end
    end
    return nil
end

-- The floors of a building other than z, nearest first (v0.1.117: upstairs and the
-- basement are gone through too). Table work on the room list, once per building.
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
        return a > b -- (upstairs before the basement)
    end)
    return out
end

-- Going through a room, a few squares at a time. scan = { room, z, i = next rect,
-- x, y = next square } (made by Places.scanStart). Returns the object and its
-- square when kind k is found, "done" when the whole room has been looked at, or
-- nil when there is more to look at next pass.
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
        -- next square: along x, then the next row, then the next rect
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

---------------------------------------------------------------------------
-- The nearest building, from outside (one ring a pass)
---------------------------------------------------------------------------

-- look = { x, y, z, r }: start at the first ring.
function Places.lookStart(x, y, z)
    return { x = math.floor(x), y = math.floor(y), z = z, r = Places.LOOK_STEP }
end

-- One ring. Returns a square inside the nearest building on this ring that is not
-- known empty of kind k and has no danger there (skip(x, y) true = skip it), "none"
-- when all rings are done, or nil to go on next pass. note (v0.2.102): fn(sq, x, y), shown
-- every square looked at.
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
