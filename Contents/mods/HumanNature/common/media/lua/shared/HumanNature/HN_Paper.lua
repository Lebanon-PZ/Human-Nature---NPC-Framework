-- Human Nature: far survivors live on paper (v0.1.107; v0.2.103, living-plan.md L8).
--
-- A survivor with no body (past the loaded area, or you are elsewhere) goes on living by the
-- same rules as the ones you see, worked out in one look a game hour, with nothing walked and
-- no square read. Joe, 2026-12-23: "We stay true to vanilla and when we can't, we use real
-- world logic." So on paper:
--  * Their pockets first. Slightly Thirsty or Peckish, they drink and eat what they carry
--    (HN_Pack), then what they have at home, and tap water at home while the mains run.
--  * With nothing left they go out to a house: a real one. The game knows every building of the
--    map without loading it (IsoMetaGrid.getBuildingsIntersecting, BuildingDef, RoomDef): the
--    nearest with the rooms they need that nobody has been through. The way there and back
--    takes as long as walking it, going through it Paper.INSIDE minutes. While they are out
--    they are there, not where they came from.
--  * What they find is rolled by the game's own loot dice, on a container that is in no world
--    (ItemPickerJava.getItemContainer and doRollItem, as the game's loot test screen does):
--    the furniture of the rooms it has, the game's lists (mods' too), the world's loot
--    settings, and how much less there is to find as the days go by. The game's chance that a
--    house was looted before holds as well (SandboxOptions.getCurrentLootedChance), and as in
--    the game four things in five are gone from such a house (RBLooted).
--  * They take what they want of it by the same weighing as at a real cupboard (HN_Stock).
--  * The world empties by that: a house is gone through once, by one of them, so the next is
--    further. When you open a cupboard in a house that one of them has been through, four
--    things in five are gone from it too (Paper.filled). They keep out of houses you have been
--    in, and of any where a cupboard was opened in person: what is in those is real.
--  * Water: a house nobody has been through has some, mains or no mains (the game leaves what
--    was in the pipes and the tanks). At home the tap is good until the day the water goes off
--    (SandboxOptions.getWaterShutModifier).
--  * A home (HN_Home): the first house good enough, by what the map says of it (a bedroom, a
--    bathroom, a kitchen, how big). They come back to it, put away the food they can spare
--    (rec.home.store) and sleep there. No home yet: they stay in the house they went to.
--  * Wounds: treated with what they carry, in the same order (HN_Treat).
--  * Ill, they stay in and lie down (HN_Ill); hunger or thirst gets them out, as it would near you.
--  * Quiet day, short of things: out for supplies, by HN_Stock's own score.
--  * Asleep (rec.nd.sl): they wake rested, or Parched or Very Hungry.
-- What is worse goes first, by the numbers of the goal picker (Paper.SCORE, HN_Goals).
--
-- Nobody meets a zombie on paper, and nobody walks the way you could see: a trip never starts
-- or ends on loaded ground.
--
-- When the ground they are on is loaded they are there in person (Paper.arrive): awake, and if
-- they were out, with what they had found so far. What they had put away at home goes into a
-- real cupboard there, and what they ate out of it is gone (Larder.settle).
--
-- Out in the wild, with no house within Paper.REACH: a roll, as before (Paper.ODDS): they
-- find something or they don't.
--
-- Somebody who dies far away dies where nobody sees it: no body is left there, and what they had
-- on them and at home goes with them (ours: the game keeps nothing where nothing is loaded).
--
-- rec.pp while they are out: { til = game minute they are done, from, to = when they get there and
-- are through with it, done = cupboards gone through, k = what for, b = the house,
-- x, y, z = a spot in it, fx, fy, fz = where they set out from, rooms = its room names, wet =
-- there is water, bed = { x, y, z } }. The houses gone through are kept once for the world:
-- the save root's "gone" (house id -> day; HN_Store).
--
-- Call rate: the "paper.hour" clock listener, once a game hour per survivor (HN_Sched works
-- through them under the frame budget). A survivor with a body costs one table read. One
-- without: table sums. Setting out (a few times a day): one call for the houses about and a
-- few for each of them. Coming back: at most Paper.BOXES containers rolled by the game and
-- what is in them looked at, Paper.STEP of them four times a second (the "paper.work" job, one
-- compare while nobody is at it). Paper.filled: once for each container the game fills, a few
-- compares and one look at whose house it is.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Dice = require "HumanNature/HN_Dice"
-- (HN_Pack, HN_Stock, HN_Home and the rest are asked by HN.Name: they load after this file)

local Paper = {}
HN.Paper = Paper

Paper.ODDS = 0.7          -- out in the wild: a search finds something this often
Paper.LOOK_MIN = 1        -- ... hours out looking, at least ...
Paper.LOOK_MAX = 3        -- ... and at most
Paper.RETRY_H = 2         -- found nothing: try again after this many hours
Paper.NIGHT_FROM = 21     -- night, for going to bed Drowsy: from this hour ...
Paper.NIGHT_TO = 6        -- ... to this one
Paper.RESTED = 0.01       -- asleep: tiredness this low = rested
Paper.WAKE_HUNGER = 3     -- asleep: this Hungry level (Very Hungry) wakes them
Paper.WAKE_THIRST = 3     -- ... and this Thirst level (Parched)
Paper.WORD = { thirst = "water", hunger = "food", supplies = "supplies" }
Paper.SCORE = { thirst = { 35, 65, 85, 95 }, hunger = { 30, 60, 80, 92 }, fatigue = { 0, 70, 90, 97 } }
Paper.NIGHT_DROWSY = 55   -- Drowsy at night
Paper.CARRY_ON = 10
Paper.DONE = { thirst = "drinks", hunger = "eats" }
Paper.bodies = {}         -- id -> body (HN_Runtime hands its table over): those live in the world
-- (v0.2.103) houses
Paper.REACH = { 60, 120, 240 } -- how far they look for a house, tiles: the near ones first
Paper.WALK = 1.4          -- tiles a real second, about a player's walk
Paper.INSIDE = { 40, 90 } -- game minutes going through it, from and to
Paper.BOXES = 12          -- cupboards gone through in one house, at most
Paper.TAKES = 14          -- things taken along, at most
Paper.LOOTED_GONE = 80    -- in 100: what is gone from a house somebody has been through (RBLooted)
Paper.OPEN = 10           -- a home chosen off the map: what an ordinary house loses by its doors and windows
Paper.STORE_KG = 20       -- kilos of food put away at home, at most
Paper.WET = { "bathroom", "kitchen", "laundry" }
Paper.FOODY = { "kitchen", "pantry", "grocery", "gigamart", "restaurant", "diner", "cafe", "bakery", "gasstore", "cornerstore", "conveniencestore", "storage", "food" }
Paper.NOT = { bin = true, trash = true, cashregister = true, clothingdryer = true, clothingdryerbasic = true, clothingwasher = true, stove = true, microwave = true, plankstash = true, other = true,
    barbecue = true, barbecuepropane = true, campfire = true, inventorymale = true, inventoryfemale = true, displaycasebakery = true, displaycasebutcher = true }
-- how many of each a room has, as houses on the map do; a room or a kind not named here: one of each kind
Paper.MANY = { kitchen = { counter = 3, overhead = 3 }, bathroom = { counter = 1, medicine = 1, shelves = 0, metal_shelves = 0 },
    bedroom = { wardrobe = 1, dresser = 1, sidetable = 1, crate = 0, desk = 0, locker = 0, cardboardbox = 0, smallbox = 0 },
    livingroom = { shelves = 1, sidetable = 1, counter = 0, freezer = 0, fridge = 0, overhead = 0, wardrobe = 0 } }

local function who(rec) return Store.fullName(rec) .. " (far away)" end
-- a line HN_Pack or HN_Treat made, with "(far away)" after the name
local function say(rec, text)
    local n = Store.fullName(rec)
    if string.sub(text, 1, #n) == n then text = who(rec) .. string.sub(text, #n + 1) end
    HN.log(text)
end
local function state(rec) return HN.RT.walkState(rec.id) end
local function level(rec, kind, now) return Moods.level(Needs.MOODLE[kind], Needs.value(rec, kind, now)) end
local function named(n, words)
    for i = 1, #words do if string.find(n, words[i], 1, true) ~= nil then return true end end
    return false
end

function Paper.isNight(hour)
    return hour >= Paper.NIGHT_FROM or hour < Paper.NIGHT_TO
end

---------------------------------------------------------------------------
-- Houses
---------------------------------------------------------------------------

-- The houses gone through: id -> the day. A test has its own.
Paper.testGone = nil
function Paper.gone() return Paper.testGone or Store.houses("gone") end
function Paper.markGone(b, day)
    if Paper.testGone ~= nil then Paper.testGone[b] = day else Store.markHouse("gone", b, day) end
end

-- What the map says of a building: { b, x, y, z = a spot in its best room, rooms = names, wet,
-- foody, bed = { x, y, z }, couch, n }. Rooms are read once, when they set out for it.
local function spot(rd)
    local best, bx, by = 0, nil, nil
    local rs = rd:getRects()
    for i = 0, rs:size() - 1 do
        local r = rs:get(i)
        local w, h = r:getW(), r:getH()
        if w * h > best then best, bx, by = w * h, r:getX() + math.floor(w / 2), r:getY() + math.floor(h / 2) end
    end
    return bx, by, rd:getZ()
end
function Paper.read(def)
    local h = { b = def:getIDString(), rooms = {}, n = 0 }
    local rds = def:getRooms()
    for i = 0, rds:size() - 1 do
        local rd = rds:get(i)
        local name = string.lower(tostring(rd:getName()))
        local x, y, z = spot(rd)
        if x ~= nil then
            h.n = h.n + 1
            if #h.rooms < 20 then h.rooms[#h.rooms + 1] = name end
            if named(name, Paper.WET) then h.wet = true end
            if named(name, Paper.FOODY) then h.foody = true end
            if string.find(name, "bedroom", 1, true) ~= nil and h.bed == nil then h.bed = { x = x, y = y, z = z } end
            if string.find(name, "livingroom", 1, true) ~= nil then h.couch = true end
            if h.x == nil or z == 0 and h.z ~= 0 then h.x, h.y, h.z = x, y, z end
        end
    end
    return h.n > 0 and h or nil
end

local function loaded(x, y) return getCell():getGridSquare(x, y, 0) ~= nil end

-- The nearest house for this ("thirst", "hunger", "supplies") that nobody has been through,
-- and how far it is. nil: none; false: there is no map to ask.
-- (v0.3.47) What the map says of a building never changes, and with hundreds of people every house of a town was asked
-- for all of it every hour. Kept for the session, by the building: { b, cx, cy = its middle }, and
-- once somebody has wondered about its rooms: x, y, wet, foody (rd = true).
local facts = {}
function Paper.forgetMap() facts = {} end
local function fact(def)
    local f = facts[def]
    if f == nil then
        f = { b = def:getIDString(), cx = math.floor((def:getX() + def:getX2()) / 2), cy = math.floor((def:getY() + def:getY2()) / 2) }
        facts[def] = f
    end
    return f
end
Paper.LOADED_R = 400 -- tiles from you: past this no ground is loaded, and it is not asked
function Paper.house(rec, k)
    local world = getWorld ~= nil and getWorld() or nil
    local grid = world ~= nil and world:getMetaGrid() or nil
    if grid == nil or rec.x == nil then return false end
    local gone, real, x, y = Paper.gone(), Store.houses("real"), rec.x, rec.y
    local you = getSpecificPlayer(0)
    local px, py = you ~= nil and you:getX() or nil, you ~= nil and you:getY() or nil
    local function near2(hx, hy) return (px == nil or math.abs(hx - px) <= Paper.LOADED_R and math.abs(hy - py) <= Paper.LOADED_R) and loaded(hx, hy) end
    for ring = 1, #Paper.REACH do
        local r = Paper.REACH[ring]
        local all, near = ArrayList.new(), {}
        grid:getBuildingsIntersecting(x - r, y - r, r * 2 + 1, r * 2 + 1, all)
        for i = 0, all:size() - 1 do
            local def = all:get(i)
            local f = fact(def)
            local d2 = HN.dist2(x, y, f.cx, f.cy)
            -- (what they know already first; the game is asked last)
            if d2 <= r * r and gone[f.b] == nil and real[f.b] == nil and (not f.rd or f.x ~= nil and (f.wet or k ~= "thirst") and (f.foody or k ~= "hunger"))
                and not def:isUserDefined() and not def:isHasBeenVisited() and not near2(f.cx, f.cy) then
                near[#near + 1] = { def = def, d2 = d2, f = f }
            end
        end
        table.sort(near, function(a, b) return a.d2 < b.d2 end)
        for i = 1, #near do
            local f = near[i].f
            local h = nil
            if not f.rd then
                h = Paper.read(near[i].def)
                f.rd = true
                if h ~= nil then f.x, f.y, f.wet, f.foody = h.x, h.y, h.wet, h.foody end
            end
            if f.x ~= nil and (f.wet or k ~= "thirst") and (f.foody or k ~= "hunger") and not near2(f.x, f.y) and (rec.home == nil or rec.home.b ~= f.b) and not Paper.taken(rec, f.b) then
                return h or Paper.read(near[i].def), math.sqrt(near[i].d2)
            end
        end
    end
    return nil
end

-- Game minutes to walk this far.
function Paper.walkMinutes(tiles)
    local mpd = getGameTime():getMinutesPerDay()
    if type(mpd) ~= "number" or mpd <= 0 then mpd = 60 end
    return tiles / Paper.WALK * 24 / mpd
end

-- Which of the game's lists this cupboard is filled from (its procList), by weight.
local function pickList(list)
    local sum = 0
    -- (a list the game itself does not have: some rooms name one. Asking the game for it throws
    -- inside the game, ItemPickerJava.getItemContainer, 42.23, so it is never picked.)
    local known = ProceduralDistributions ~= nil and ProceduralDistributions.list or nil
    local function weight(p)
        if known ~= nil and known[p.name] == nil then return 0 end
        if p.weightChance ~= nil then return p.weightChance end
        if p.forceForZones ~= nil or p.forceForTiles ~= nil or p.forceForRooms ~= nil or p.forceForItems ~= nil then return 0 end
        return 100
    end
    for i = 1, #list do sum = sum + weight(list[i]) end
    if sum <= 0 then return nil end
    local r = ZombRand(math.floor(sum))
    for i = 1, #list do
        r = r - weight(list[i])
        if r < 0 then return list[i].name end
    end
    return nil
end

-- The cupboards of a house with these rooms: { room, kind, list }, Paper.BOXES at most.
function Paper.plan(rooms)
    local out, dist = {}, SuburbsDistributions
    if dist == nil then return out end
    for i = 1, #rooms do
        local room, spec = rooms[i], dist[rooms[i]]
        local many = Paper.MANY[room]
        if type(spec) == "table" then
            for kind, c in pairs(spec) do
                local count = type(c) == "table" and not Paper.NOT[kind] and (many ~= nil and many[kind] or 1) or 0
                if count > 0 and c.procedural ~= true and c.items == nil then count = 0 end
                for _ = 1, count do
                    if #out >= Paper.BOXES then return out end
                    local list = c.procedural and pickList(c.procList) or nil
                    if list ~= nil or not c.procedural then out[#out + 1] = { room = room, kind = kind, list = list } end
                end
            end
        end
    end
    return out
end

-- What is in one of them: real items, in no container of the world. looted: somebody was
-- there before.
function Paper.open(c, looted)
    local out, chr = {}, getSpecificPlayer(0)
    -- (v0.3.47) on your square: the house itself is not loaded, and with no square at all the game rolls the same things but
    -- leaves out what it does to each of them last (ItemConfigurator), and writes a line about it every time
    local at = chr ~= nil and chr:getCurrentSquare() or nil
    local t0 = HN.debug and getTimestampMs() or nil
    local box = ItemContainer.new(c.kind, at, nil)
    for junk = 0, 1 do
        local from = ItemPickerJava.getItemContainer(c.room, c.kind, c.list, junk == 1)
        if from ~= nil then ItemPickerJava.doRollItem(from, box, 0, chr, true, nil) end
    end
    -- out of it again, and off the game's list of things that change by themselves: food in a
    -- fridge asks the fridge whether it is plugged in, and there is none (that error threw the
    -- game out to its menu)
    local items = box:getItems()
    for j = items:size() - 1, 0, -1 do
        local item = items:get(j)
        box:DoRemoveItem(item)
        item:removeFromProcessItems()
        if not looted or ZombRand(100) >= Paper.LOOTED_GONE then out[#out + 1] = item end
    end
    if t0 ~= nil and getTimestampMs() - t0 >= 40 then -- (debug: what was in the one that held the game up)
        local l = {}
        for i = 1, #out do l[i] = out[i]:getFullType() end
        HN.log("slow: the game took " .. (getTimestampMs() - t0) .. " ms to fill a " .. tostring(c.kind) .. " of a " .. tostring(c.room) .. " (" .. tostring(c.list) .. "): " .. table.concat(l, ", "))
    end
    return out
end

-- What they take of it (HN_Stock's weighing, once for all and again for each as they pack it).
-- took: the names of what they took before in this house, added to.
function Paper.take(rec, st, items, took)
    local Stock, Carry = HN.Stock, HN.Carry
    local list = {}
    for i = 1, #items do
        local e, v = Stock.would(rec, st, items[i])
        if e ~= nil then list[#list + 1] = { item = items[i], e = e, v = v, n = i } end
    end
    table.sort(list, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.n < b.n end)
    for i = 1, #list do
        if #took >= Paper.TAKES then break end
        local e = list[i].e
        if i > 1 then e = Stock.would(rec, st, list[i].item) end -- (what they have just packed counts)
        if e ~= nil then
            if e.cap ~= nil and e.wear then HN.Bag.don(rec, st, e) else Carry.put(rec, e) end
            took[#took + 1] = tostring(e.d)
        end
    end
    if #list > 0 then Carry.touch(rec) end
end

-- (Events.OnFillContainer) The game fills a container, in a room of this name. In a house one
-- of them has been through most of it is gone; and from now on what is in that house is in the
-- world, so nobody loots it on paper.
-- (v0.2.104, the review) Only cupboards. For a body the game says "Zombie" or "Zombie Bag" (it
-- holds what they had on them, a survivor's own things too), for a bag "Container", and it may
-- hand over its loot list in place of a container. And only the first time: with loot respawn
-- on, a cupboard is filled again with your own things in it (isHasBeenLooted).
function Paper.filled(room, c)
    if type(room) ~= "string" or room == "Container" or string.sub(room, 1, 6) == "Zombie" then return end
    if c == nil or not instanceof(c, "ItemContainer") then return end
    local parent = c:getParent()
    if parent == nil or instanceof(parent, "IsoDeadBody") or instanceof(parent, "BaseVehicle") then return end
    local _, b = HN.Places.buildingOf(c:getSourceGrid())
    if b == nil then return end
    local real = Store.houses("real")[b]
    if real == nil then Store.markHouse("real", b, math.floor(Needs.now() / 1440)) end
    if Store.houseCount("gone") == 0 or Store.houses("gone")[b] == nil or c:isHasBeenLooted() then return end
    local items = c:getItems()
    for i = items:size() - 1, 0, -1 do
        if ZombRand(100) < Paper.LOOTED_GONE then c:DoRemoveItem(items:get(i)) end
    end
end

---------------------------------------------------------------------------
-- What they do without going out
---------------------------------------------------------------------------

-- (v0.2.104: anywhere in the house, not only on the one spot they come back to: you may have
-- left them in the next room. They are on that spot from then on.)
function Paper.atHome(rec)
    local h = rec.home
    if h == nil or rec.x == nil then return false end
    if rec.x == h.x and rec.y == h.y and rec.z == h.z then return true end
    if math.abs(rec.x - h.x) > 60 or math.abs(rec.y - h.y) > 60 then return false end
    local world = getWorld ~= nil and getWorld() or nil
    local grid = world ~= nil and world:getMetaGrid() or nil
    local def = grid ~= nil and grid:getBuildingAt(rec.x, rec.y, rec.z) or nil
    if def == nil or def:getIDString() ~= h.b then return false end
    if not loaded(h.x, h.y) then Store.setPos(rec, h.x, h.y, h.z) end
    return true
end
-- Is there a tap at home that they know of?
function Paper.homeTap(rec)
    if rec.home.wet then return true end
    for _, p in ipairs(rec.places or {}) do if p.k == "water" and p.b == rec.home.b and p.q == nil then return true end end
    return false
end
-- Do the taps still run?
function Paper.mains()
    return getGameTime():getWorldAgeDaysSinceBegin() + HN.shift / 1440 < getSandboxOptions():getWaterShutModifier()
end
-- At a tap: they drink, and fill what they carry.
function Paper.tap(rec, now)
    local Carry = HN.Carry
    Needs.set(rec, "thirst", 0, now)
    for _ = 1, 6 do
        local e = Carry.best(rec, function(x)
            if x.bt and (x.ft == nil or x.ft == "Water") and x.fc - (x.fl or 0) >= 0.05 then return x.fc - (x.fl or 0) end
            return nil
        end)
        if e == nil then break end
        local l = math.min(e.fc - (e.fl or 0), Carry.limit(rec) - Carry.load(rec))
        if l < 0.05 then break end
        e.fl, e.ft, e.fp = (e.fl or 0) + l, "Water", 0.5
        Carry.touch(rec)
    end
end

function Paper.drink(rec, now)
    for _ = 1, 4 do
        if level(rec, "thirst", now) < 1 then return end
        local e = HN.Pack.drink(rec, nil, now, nil, nil)
        local text = e ~= nil and HN.Pack.drinkIt(rec, e) or nil
        if text == nil then return end
        say(rec, text)
    end
end
function Paper.eat(rec, now)
    for _ = 1, 6 do
        if level(rec, "hunger", now) < 1 then return end
        local dares = HN.Ill.dares(rec, "hunger", now)
        if not dares then HN.Pack.tidy(rec, now) end
        local e = HN.Pack.food(rec, dares)
        local text = e ~= nil and HN.Pack.eat(rec, e) or nil
        if text == nil then return end
        say(rec, text)
    end
end

function Paper.treat(rec, st)
    if rec.hp == nil then return end
    local Treat = HN.Treat
    for _ = 1, 10 do
        local a = Treat.choose(rec)
        if a == nil then return end
        local t = { id = rec.id, i = a.i, e = a.e, e2 = a.e2, tool = a.tool, kind = a.kind }
        if Treat.apply(rec, st, t, Treat.hands(rec, st), who(rec), "their") == nil then return end
        if rec.hp == nil then return end
    end
end

---------------------------------------------------------------------------
-- Out, and back
---------------------------------------------------------------------------

-- Off to a house, or (nowhere to go) out into the wild for food and water. Returns the line.
function Paper.setOut(rec, k, now)
    local h, d = Paper.house(rec, k)
    if h then
        local leg, inside = Paper.walkMinutes(d), Paper.INSIDE[1] + (Paper.INSIDE[2] - Paper.INSIDE[1]) * Dice.next01(rec, "paper.inside")
        rec.pp = { k = k, til = now + 2 * leg + inside, from = now + leg, to = now + leg + inside, b = h.b, x = h.x, y = h.y, z = h.z, fx = rec.x, fy = rec.y, fz = rec.z, rooms = h.rooms, wet = h.wet, foody = h.foody, bed = h.bed, couch = h.couch, n = h.n }
        Paper.markGone(h.b, math.floor(now / 1440)) -- (theirs to go through from now on: nobody else sets out for it)
        Store.setPos(rec, h.x, h.y, h.z)
        return who(rec) .. " goes looking for " .. Paper.WORD[k] .. ", to a house " .. HN.round(d) .. " tiles away"
    end
    if k == "supplies" then return nil end
    local ok = Dice.chance(Paper.ODDS, Dice.next01(rec, "paper." .. k))
    local hrs = Dice.range(Paper.LOOK_MIN, Paper.LOOK_MAX, Dice.next01(rec, "paper.hours"))
    rec.pp = { k = k, ok = ok, til = now + hrs * 60 }
    return who(rec) .. " goes looking for " .. Paper.WORD[k]
end

-- Does somebody else live there? (A test's people count for each other.)
Paper.testPeople = nil
Paper.HOMES_MIN = 10
local homes, homesAt = {}, nil
function Paper.forgetHomes() homes, homesAt = {}, nil end
function Paper.taken(rec, b)
    for _, c in ipairs(Paper.testPeople or {}) do
        if c.rec ~= rec and c.rec.home ~= nil and c.rec.home.b == b then return true end
    end
    -- (v0.3.47) who lives where, written down once every few minutes for all of them: it was a look at everybody for every
    -- house anybody thought of. Who moved in a moment ago may be missed; who moved out is not counted.
    local min = Needs.now()
    if homesAt == nil or min - homesAt >= Paper.HOMES_MIN or min < homesAt then
        homes, homesAt = {}, min
        for id, r in pairs(Store.records()) do
            local hb = r.home ~= nil and r.home.b or nil
            if hb ~= nil then homes[hb] = homes[hb] or {} homes[hb][#homes[hb] + 1] = id end
        end
    end
    local l = homes[b]
    for i = 1, l ~= nil and #l or 0 do
        local r = l[i] ~= rec.id and Store.get(l[i]) or nil
        if r ~= nil and r.home ~= nil and r.home.b == b and not (rec.hh ~= nil and rec.hh == r.hh) then return true end
    end
    return false
end

-- Is this house one to live in? (HN_Home's numbers, off the map.)
function Paper.consider(rec, p, now, hour)
    local Home = HN.Home
    if not Home.ON then return false end
    local v = (p.bed ~= nil and Home.BED[3] or p.couch and Home.BED[2] or 0) + (p.wet and Home.WATER or 0) + (p.foody and Home.FOOD or 0) - Paper.OPEN
    if Paper.taken(rec, p.b) then v = v - Home.TAKEN end -- (somebody may have settled there meanwhile)
    if p.n > Home.ROOMS then v = v - Home.ROOM * (p.n - Home.ROOMS) end
    local line = Home.LINE - (Home.LINE - Home.LINE_NIGHT) * Home.pull(hour) / 50
    if rec.home ~= nil and Home.usable(rec, state(rec)) then line = math.max(line, rec.home.q + Home.MOVE) end
    if v < line then return false end
    local s = p.bed or p
    local old = rec.home
    rec.home = { b = p.b, x = s.x, y = s.y, z = s.z, q = v, at = math.floor(now), wet = p.wet, far = true } -- (far: the spot is off the map, HN_Larder looks at it once it is loaded)
    HN.Larder.move(rec, old)
    HN.log(who(rec) .. " makes a house at " .. s.x .. "," .. s.y .. " their home")
    return true
end

-- Going through the house, Paper.STEP cupboards at a time so that no frame has to do it all:
-- Paper.work holds who is at it (this session only: rec.pp stays until they are done, and
-- somebody saved in the middle of it starts over).
Paper.work, Paper.workN = {}, 0
Paper.STEP = 2
Paper.WORK_REAL_MS = 20 -- real ms between two turns, at least
Paper.WORK_MS = 250     -- game ms a turn is worth
Paper.WORK_SAVED = 40   -- turns that may be saved up, at most (a second or so of the fastest speed)
local turns, turnAt = 0, nil
-- One turn, if there is one to be had by the game's clock.
function Paper.workTurn(now)
    if Paper.workN == 0 then turns, turnAt = 0, now return false end
    turns = math.min(Paper.WORK_SAVED, turns + math.max(0, now - (turnAt or now)) / Paper.WORK_MS)
    turnAt = now
    if turns < 1 then return false end
    turns = turns - 1
    Paper.workStep()
    return true
end
function Paper.search(rec, p)
    local w = Paper.work[rec.id]
    if w ~= nil then return w end
    w = { p = p, i = p.done or 0, items = {}, took = {} } -- (p.done: how far they had got when the game was saved)
    w.looted = p.n <= (SandboxVars.MaximumLootedBuildingRooms or 50) and ZombRand(100) < getSandboxOptions():getCurrentLootedChance()
    w.plan = HN.tryOnce("paper.plan", Paper.plan, p.rooms) or {}
    Paper.work[rec.id] = w
    Paper.workN = Paper.workN + 1
    return w
end
-- n cupboards more. True when there are none left.
function Paper.searchOn(rec, w, n)
    for _ = 1, n do
        local c = w.plan[w.i + 1]
        if c == nil then return true end
        w.i = w.i + 1
        w.p.done = w.i
        local items = HN.tryOnce("paper.roll", Paper.open, c, w.looted) or {}
        for i = 1, #items do w.items[#w.items + 1] = items[i] end
        HN.tryOnce("paper.take", Paper.take, rec, state(rec), items, w.took)
    end
    return w.plan[w.i + 1] == nil
end
function Paper.stopWork(id)
    if Paper.work[id] ~= nil then Paper.work[id], Paper.workN = nil, Paper.workN - 1 end
end
-- The "paper.work" job: four times a game second, one compare while nobody is at it; else one
-- of them goes through Paper.STEP cupboards, or is done.
function Paper.workStep()
    if Paper.workN == 0 then return end
    for id, w in pairs(Paper.work) do
        local rec = Store.get(id)
        if rec == nil or Paper.bodies[id] ~= nil or rec.pp ~= w.p then
            Paper.stopWork(id)
        elseif Paper.searchOn(rec, w, Paper.STEP) then
            rec.pp = nil
            Paper.back(rec, w.p, Needs.now(), HN.hourOfDay())
        end
        return
    end
end

-- Done in the house. here: you turned up, so they stay where they are, with what they have found
-- so far: none on the way there, all of it on the way back. Less than half way through, the
-- rest is still in its cupboards for whoever opens them.
function Paper.back(rec, p, now, hour, here)
    local w = Paper.search(rec, p)
    if here and p.to ~= nil and now < p.to then
        local n = math.floor(#w.plan * math.max(0, now - p.from) / (p.to - p.from))
        for i = #w.plan, math.max(n, w.i) + 1, -1 do w.plan[i] = nil end
        if n < Paper.BOXES / 2 then Paper.markGone(p.b, nil) end
        if n == 0 then
            Paper.stopWork(rec.id)
            HN.log(who(rec) .. " has only just got to the house at " .. p.x .. "," .. p.y)
            return
        end
    end
    Paper.searchOn(rec, w, Paper.BOXES) -- (what is left of it, if anything)
    Paper.stopWork(rec.id)
    local items, took, looted = w.items, w.took, w.looted
    local text = who(rec) .. " has been through a house at " .. p.x .. "," .. p.y .. (looted and ", looted before," or "") .. " and " ..
        (#took > 0 and "takes " .. table.concat(took, ", ") or "finds nothing to take")
    if p.wet then
        if level(rec, "thirst", now) >= 1 then text = text .. "; drinks" end
        Paper.tap(rec, now)
    end
    HN.log(text)
    Paper.drink(rec, now)
    Paper.eat(rec, now)
    -- starving still: what nobody else would touch
    if level(rec, "hunger", now) >= 1 and HN.Ill.dares(rec, "hunger", now) then
        local best, risk = nil, nil
        for i = 1, #items do
            if instanceof(items[i], "Food") and HN.Places.riskyFood(items[i]) then
                local r = HN.Places.riskHook(rec, items[i])
                if risk == nil or r < risk then best, risk = items[i], r end
            end
        end
        if best ~= nil then
            Needs.set(rec, "hunger", math.max(0, Needs.value(rec, "hunger", now) + best:getHungerChange()), now)
            HN.Ill.eat(rec, HN.Ill.read(best), now)
            HN.log(who(rec) .. " eats " .. tostring(best:getDisplayName()) .. " as it is, for want of better")
        end
    end
    Paper.consider(rec, p, now, hour)
    if HN.World ~= nil then HN.tryOnce("world.searched", HN.World.searched, rec, p, #took, looted) end -- (empty-handed, or plenty: HN_Travel, HN_News)
    if here then return end
    local h = rec.home
    if h ~= nil and rec.tv == nil and not loaded(h.x, h.y) then -- (on a journey they stay where the house is)
        Store.setPos(rec, h.x, h.y, h.z)
        Paper.putAway(rec, now)
    end
    if p.k == "supplies" then -- (enough walking for a while, as near you)
        rec.gNo = rec.gNo or {}
        rec.gNo.stock = now + HN.Stock.REST_MIN
    end
    if p.k ~= "supplies" and level(rec, p.k, now) >= 1 and level(rec, p.k, now) < 3 then rec.pp = { til = now + Paper.RETRY_H * 60 } end
end

-- At home: the food they can spare is put away.
function Paper.putAway(rec, now)
    local Larder, Carry = HN.Larder, HN.Carry
    local list, sum = Larder.spare(rec, now)
    if sum < Larder.LEAST then return end
    local h = rec.home
    h.store = h.store or {}
    local kg, names = 0, {}
    for i = 1, #h.store do kg = kg + (h.store[i].w or 0) end
    for i = 1, #list do
        local w = list[i].w or 0
        if kg + w <= Paper.STORE_KG and Carry.drop(rec, list[i]) then
            kg = kg + w
            h.store[#h.store + 1] = list[i]
            names[#names + 1] = tostring(list[i].d)
        end
    end
    if #names > 0 then HN.log(who(rec) .. " puts away " .. table.concat(names, ", ") .. " at home") end
end

-- What they have at home to eat: what they put away on paper first, then what they last saw in
-- their real cupboard (it is taken out of it when somebody gets there: Larder.settle).
function Paper.eatHome(rec, now)
    local h, Pack = rec.home, HN.Pack
    for _ = 1, 4 do
        if level(rec, "hunger", now) < 1 then return end
        local best, bs, op = nil, nil, Pack.opener(rec)
        for i = h.store ~= nil and #h.store or 0, 1, -1 do
            if Pack.rotten(h.store[i], now) then table.remove(h.store, i) else
                local f = Pack.fill(h.store[i], now, op)
                local s = f ~= nil and math.abs(f - Needs.value(rec, "hunger", now)) + Pack.bad(h.store[i]) or nil
                if s ~= nil and (bs == nil or s < bs) then best, bs = h.store[i], s end
            end
        end
        if best ~= nil then
            for i = #h.store, 1, -1 do if h.store[i] == best then table.remove(h.store, i) end end
            HN.Carry.put(rec, best)
            local text = Pack.eat(rec, best)
            if text == nil then return end
            say(rec, (string.gsub(text, " from their pockets ", " from what they keep at home ", 1)))
        else
            local f = math.min(h.box ~= nil and h.box.food or 0, Needs.value(rec, "hunger", now))
            if f < 0.05 then return end
            h.box.food, h.owe = h.box.food - f, (h.owe or 0) + f
            Needs.set(rec, "hunger", Needs.value(rec, "hunger", now) - f, now)
            HN.log(who(rec) .. " eats from their " .. tostring(h.box.w) .. " at home")
        end
    end
end

---------------------------------------------------------------------------
-- One hour
---------------------------------------------------------------------------

-- One paper hour for one survivor. now = game minutes (Needs.now), hour = the hour of the day
-- (0 to 24). Returns the console line, or nil when nothing (more) happened.
function Paper.hour(rec, now, hour)
    if rec == nil or Paper.bodies[rec.id] ~= nil then return nil end
    Needs.ensure(rec, now)
    local p = rec.pp
    if p ~= nil then
        if now < p.til then return nil end
        if p.b ~= nil and Paper.testPeople == nil then -- (a bit at a time: Paper.workStep)
            Paper.search(rec, p)
            return nil
        end
        rec.pp = nil
        if p.b ~= nil then return Paper.back(rec, p, now, hour) end
        if p.k == "home" then
            local h = rec.home
            if h == nil or loaded(h.x, h.y) then return nil end
            Store.setPos(rec, h.x, h.y, h.z)
            Paper.putAway(rec, now)
            return who(rec) .. " is home"
        end
        if p.k ~= nil then
            if p.ok then
                Needs.set(rec, p.k, 0, now)
                return who(rec) .. " finds " .. Paper.WORD[p.k] .. " and " .. Paper.DONE[p.k]
            end
            rec.pp = { til = now + Paper.RETRY_H * 60 } -- (a rest before trying again)
            return who(rec) .. " comes back with no " .. Paper.WORD[p.k] .. "; will try again in " .. Paper.RETRY_H .. " hours"
        end
    end
    -- (v0.2.104) a walk they were on when you left is long over
    if rec.goalX ~= nil then rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil end
    local hl, tl = level(rec, "hunger", now), level(rec, "thirst", now)
    if Needs.asleep(rec) then
        if Needs.value(rec, "fatigue", now) <= Paper.RESTED then
            Needs.wake(rec, now)
            return who(rec) .. " wakes up rested"
        end
        if hl >= Paper.WAKE_HUNGER or tl >= Paper.WAKE_THIRST then
            Needs.wake(rec, now)
            return who(rec) .. " wakes up too hungry or thirsty to sleep"
        end
        return nil
    end
    local st, home = state(rec), Paper.atHome(rec)
    if rec.hp ~= nil then HN.tryOnce("paper.treat", Paper.treat, rec, st) end
    if tl >= 1 then
        if home and Paper.homeTap(rec) and Paper.mains() then
            Paper.tap(rec, now)
            HN.log(who(rec) .. " drinks at home")
        else
            Paper.drink(rec, now)
        end
    end
    if hl >= 1 then
        if home then Paper.eatHome(rec, now) end
        Paper.eat(rec, now)
    end
    hl, tl = level(rec, "hunger", now), level(rec, "thirst", now)
    local fl, ill = level(rec, "fatigue", now), HN.Ill.level(rec, now)
    local best, k = Paper.CARRY_ON, nil
    local function weigh(what, s) if s > best then k, best = what, s end end
    weigh("thirst", Paper.SCORE.thirst[tl] or 0)
    weigh("hunger", Paper.SCORE.hunger[hl] or 0)
    local fs = Paper.SCORE.fatigue[fl] or 0
    if fl == 1 and Paper.isNight(hour) then fs = Paper.NIGHT_DROWSY end
    weigh("fatigue", fs)
    weigh("rest", ill > 0 and HN.Goals.SCORES.rest[ill] or 0)
    -- (somebody on a journey is not drawn home by the evening: HN_Travel takes them back)
    if not home and rec.home ~= nil and rec.tv == nil and not loaded(rec.home.x, rec.home.y) then weigh("home", HN.Home.goScore(rec, st, HN.Places.now(), rec.x, rec.y, nil)) end
    if HN.Stock.ON and (rec.gNo == nil or rec.gNo.stock == nil or now >= rec.gNo.stock) then weigh("supplies", (HN.Stock.score(rec, st, HN.Places.now(), rec.x, rec.y, rec.z))) end
    if k == nil then return nil end
    if k == "rest" then -- (ill: they lie down, and sleep once they are tired)
        if Needs.value(rec, "fatigue", now) <= HN.Goals.TIRED_OUT then return nil end
        Needs.sleep(rec, Needs.BED.averageBed, now)
        return who(rec) .. " is ill and sleeps"
    end
    if k == "fatigue" then
        Needs.sleep(rec, Needs.BED.averageBed, now)
        return who(rec) .. " goes to sleep" .. (home and " at home" or "")
    end
    if k == "home" then
        rec.pp = { k = "home", til = now + Paper.walkMinutes(math.sqrt(HN.dist2(rec.x, rec.y, rec.home.x, rec.home.y))) }
        return who(rec) .. " heads home"
    end
    return Paper.setOut(rec, k, now)
end

-- The "paper.hour" listener (HN_Sched, once a game hour per survivor).
-- (debug: which part of somebody's hour held the game up. One clock read a part, and none without the debug tools.)
local partAt = nil
function Paper.lap(what)
    if not HN.debug then return end
    local t = getTimestampMs()
    if what ~= nil and partAt ~= nil and t - partAt >= 40 then HN.log("slow: " .. what .. " took " .. (t - partAt) .. " ms of an hour far away") end
    partAt = t
end
function Paper.onHour(id)
    local rec = Store.get(id)
    Paper.lap()
    if rec ~= nil and HN.Word ~= nil then HN.tryOnce("word.look", HN.Word.look, rec) end -- (v0.2.118: promises, wherever they are)
    if rec == nil or Paper.bodies[id] ~= nil or rec.ride ~= nil then return end -- (v0.3.42: in a car they do nothing on paper)
    local line = Paper.hour(rec, Needs.now(), HN.hourOfDay())
    if line ~= nil then HN.log(line) end
    Paper.lap("their needs")
    if HN.Party ~= nil then HN.tryOnce("party.paper", HN.Party.onPaper, rec) end -- (v0.2.113)
    if HN.Chat ~= nil then HN.tryOnce("chat.paper", HN.Chat.paper, rec) end -- (v0.2.121: they talk among themselves)
    if HN.FarFolk ~= nil then HN.tryOnce("far.hour", HN.FarFolk.hour, rec) end -- (v0.2.122: they meet each other)
    Paper.lap("meeting and talking")
    if HN.Mood ~= nil then HN.tryOnce("mood.paper", HN.Mood.paper, rec) end -- (v0.2.121)
    if HN.World ~= nil and Store.get(id) ~= nil then HN.tryOnce("world.hour", HN.World.hour, rec) end -- (living-world-plan.md: travel, the dead, news)
    Paper.lap("travel, the dead and news")
end

-- A body is being built: they are here now, awake. Whoever was out is in the house they went
-- to, with what they have found there so far; a search in the wild that was going to find
-- something has found it.
function Paper.arrive(rec, now)
    now = now or Needs.now()
    local p = rec.pp
    rec.pp = nil
    if p ~= nil and p.b ~= nil then HN.tryOnce("paper.back", Paper.back, rec, p, now, HN.hourOfDay(), true) end
    if p ~= nil and p.k ~= nil and p.ok then Needs.set(rec, p.k, 0, now) end
    if Needs.asleep(rec) then
        Needs.wake(rec, now)
        HN.log(Store.fullName(rec) .. " wakes up as you come near")
    end
end

---------------------------------------------------------------------------
-- (v0.2.103) For the Far test: n made-up people live so many hours in one go, starting from
-- (x, y), by the very code above, on a clock that runs ahead (HN.shift) and with a list of
-- houses of their own. Nothing in the world or the save changes. Returns what became of each:
-- { rec, trips, ate, drank, slept, worst, dead }, the lines, and how long it took (ms).
---------------------------------------------------------------------------
function Paper.trial(n, hours, x, y)
    local list, lines = {}, {}
    local realLog, realZero = HN.log, HN.Health.onZero
    local t0 = getTimestampMs()
    local ok, err = pcall(function()
        Paper.testGone, Paper.testPeople = {}, list
        HN.log = function(text) lines[#lines + 1] = text end
        HN.Health.onZero = function(rec, why) rec.dead = why end
        for i = 1, n do
            local rec = { id = "farTest" .. i, first = "Far", last = "Test" .. i, x = x, y = y, z = 0, tr = {}, pe = { caution = 20 + 30 * i }, nd = { at = Needs.now(), h = 0.1 * i, t = 0.1, f = 0.2 } }
            list[i] = { rec = rec, trips = 0, ate = 0, drank = 0, slept = 0, worst = 0 }
        end
        for hr = 1, hours do
            HN.shift = hr * 60
            for i = 1, n do
                local c, rec = list[i], list[i].rec
                if rec.dead == nil then
                    HN.Health.advance(rec, Needs.now())
                    if rec.il ~= nil then HN.Ill.tick(rec, Needs.now()) end
                    local out = rec.pp ~= nil
                    local from = #lines
                    local ms0 = getTimestampMs()
                    local text = Paper.hour(rec, Needs.now(), HN.hourOfDay())
                    list.ms = math.max(list.ms or 0, getTimestampMs() - ms0)
                    if text ~= nil then lines[#lines + 1] = text end
                    if not out and rec.pp ~= nil and rec.pp.b ~= nil then c.trips = c.trips + 1 end
                    for j = from + 1, #lines do
                        if string.find(lines[j], " eats ", 1, true) ~= nil then c.ate = c.ate + 1 end
                        if string.find(lines[j], "drinks", 1, true) ~= nil then c.drank = c.drank + 1 end
                    end
                    if Needs.asleep(rec) then c.slept = c.slept + 1 end
                    c.worst = math.max(c.worst, level(rec, "hunger", Needs.now()), level(rec, "thirst", Needs.now()))
                end
            end
        end
        for i = 1, n do -- (what they carry, by the clock it was read at)
            local rec = list[i].rec
            list[i].kg = HN.Carry.load(rec)
            list[i].food = HN.Pack.stock(rec, Needs.now())
            list[i].home = HN.Larder.stored(rec, Needs.now())
        end
    end)
    HN.shift, HN.log, HN.Health.onZero, Paper.testGone, Paper.testPeople = 0, realLog, realZero, nil, nil
    for i = 1, #list do
        local id = list[i].rec.id
        Needs.forget(id)
        HN.Carry.touch(list[i].rec)
        HN.RT.walk[id] = nil
    end
    if not ok then error(err) end
    return list, lines, getTimestampMs() - t0
end

---------------------------------------------------------------------------
-- Self-test (on command only; part of the needs self-test in "Run all checks"):
-- 20 scratch people live two game days on paper. Nobody may end up Dying of Thirst
-- or Starving, everyone must have slept, and the dice must repeat.
---------------------------------------------------------------------------
function Paper.simulate(n, hours, now0)
    local people, worst, slept, lines = {}, 0, 0, 0
    for i = 1, n do
        people[i] = { id = "paperTest" .. i, first = "Paper", last = "Test" .. i, tr = {},
                      nd = { at = now0, h = 0, t = 0, f = 0.5 } }
    end
    -- (scratch people: their moodle lines are not printed)
    local realLog = HN.log
    HN.log = function() end
    local ok, err = pcall(function()
        for hr = 1, hours do
            local now = now0 + hr * 60
            local hourOfDay = HN.mod(7 + hr, 24)
            for i = 1, n do
                local p = people[i]
                if Paper.hour(p, now, hourOfDay) ~= nil then lines = lines + 1 end
                if Needs.asleep(p) then p.didSleep = true end
                local t = Moods.level("Thirst", Needs.value(p, "thirst", now))
                local h = Moods.level("Hungry", Needs.value(p, "hunger", now))
                if t > worst then worst = t end
                if h > worst then worst = h end
            end
        end
    end)
    HN.log = realLog
    if not ok then error(err) end
    for i = 1, n do
        if people[i].didSleep then slept = slept + 1 end
        Needs.forget(people[i].id)
        HN.RT.walk[people[i].id] = nil
    end
    return worst, slept, lines, people
end

return Paper
