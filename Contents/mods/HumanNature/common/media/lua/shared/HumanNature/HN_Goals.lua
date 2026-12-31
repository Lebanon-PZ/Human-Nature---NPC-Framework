local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"
local Chase = require "HumanNature/HN_Chase"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Places = require "HumanNature/HN_Places"
local Know = require "HumanNature/HN_Know"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Ill = require "HumanNature/HN_Ill"

local Goals = {}
HN.Goals = Goals

Goals.CARRY_ON = 10
Goals.KEEP = 15
Goals.KNOWN = 10
Goals.THINK_MIN = 10
Goals.ARRIVE = 1.6
Goals.DANGER_R = 10
Goals.MAX_BUILDINGS = 3
Goals.REST_MIN = 60
Goals.USE_MS = { drink = 5000 }
Goals.EAT_MS = 232 / 48 * 1000
Goals.SLEEP_VAR = "HNSleep"
Goals.SIT_VAR = "HNSleepSit"
Goals.FLOOR_VAR = "HNSleepFloor"
Goals.REACH = 0.78
Goals.REACH_OK = 0.12
Goals.STEP_MS = 4000
Goals.LOOK_MS = 3000
Goals.SAFE_R = 20
Goals.HOUSE_LIGHTS = 4
Goals.MAX_CHORES = 8
Goals.SECURE_MS = 90000
Goals.choreHook = nil
Goals.SLEEP_CHECK_MS = 60000
Goals.DEAD_TIRED = 4
Goals.FLOOR_ENOUGH = 0.6
Goals.RESTED = 0.01
Goals.WAKE_FELT = 10
Goals.WAKE_STAY_MS = 120000
Goals.ASLEEP_KEEP = 60
Goals.NIGHT_FROM = 21
Goals.NIGHT_TO = 6
Goals.NIGHT_DROWSY = 55

Goals.SCORES = { drink = { 35, 65, 85, 95 }, eat = { 30, 60, 80, 92 }, sleep = { 0, 70, 90, 97 },
    rest = { 18, 45, 72, 88 } }
Goals.FAMISHED = 0.9
Goals.TIRED_OUT = 0.3
Goals.REST_REACH = { 40, 40, 20, 8 }
Goals.REST_WORDS = { before = " before lying down", wait = " won't lie down yet: a zombie is about", rest = " leaves the rest and lies down" }

Goals.list = {}
Goals.byName = {}
Goals.pending = {}
Goals.ordering = false

Goals.nearHook = function(rec, st, body, r) return r end
Goals.enterHook = nil
Goals.houseHook = nil
Goals.inUseHook = nil
Goals.ateHook = nil
Goals.bedHook = nil
Goals.livedHook = nil
Goals.toldHook = nil
Goals.tookHook = nil
Goals.startedHook = nil
Goals.mayHook = nil
Goals.restedHook = nil

function Goals.minuteMs()
    local mpd = getGameTime():getMinutesPerDay()
    if type(mpd) ~= "number" or mpd <= 0 then mpd = 60 end
    return mpd / 1440 * 60000
end

function Goals.reset()
    Goals.pending = {}
    Goals.ordering = false
end

function Goals.add(goal)
    if Goals.byName[goal.name] == nil then Goals.list[#Goals.list + 1] = goal end
    Goals.byName[goal.name] = goal
end

function Goals.news(id) Goals.pending[id] = true end

local function name(rec) return Store.fullName(rec) end
local function forWord(goal) return goal.forWord or goal.word end

function Goals.busy(st)
    return st.talk ~= nil or st.wary ~= nil or Goals.urgent(st)
        or st.fetch ~= nil
        or st.treat ~= nil
        or st.loadUp ~= nil
        or st.pwait ~= nil
        or st.part ~= nil
        or st.toYou ~= nil
        or st.help ~= nil or st.tend ~= nil or st.tended ~= nil
end
function Goals.urgent(st)
    return st.fleeing == true or st.shelter ~= nil or st.hAway ~= nil or st.hWaitAt ~= nil
        or st.feud ~= nil
        or st.away ~= nil or st.foe ~= nil or st.warn ~= nil
        or st.down ~= nil
        or st.finishing == true
        or st.stand == true
end

function Goals.zombieNear(st, now, x, y, r)
    local k = st.zk
    if k == nil then return false end
    r = r or Goals.DANGER_R
    local r2 = r * r
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS and HN.dist2(x, y, k.x[s], k.y[s]) <= r2 then return true end
    end
    return false
end

function Goals.needScore(goal, rec, nowMin, x, y, st)
    local lv = Needs.level(rec, goal.need)
    local s = (Goals.SCORES[goal.name] or {})[lv] or 0
    if s <= 0 then return 0 end
    if goal.pocket ~= nil and goal.pocket(rec, st, nowMin, x, y) ~= nil then return s + Goals.KNOWN end
    if rec.gNo ~= nil and rec.gNo[goal.name] ~= nil and nowMin < rec.gNo[goal.name] then return 0 end
    if Places.known(rec, goal.kind, nowMin, x, y) ~= nil then s = s + Goals.KNOWN end
    return s
end

local function near(body, x, y, z)
    return math.floor(body:getZ()) == z and HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) <= Goals.ARRIVE * Goals.ARRIVE
end

local function walk(body, rec, st, g, x, y, z)
    g.tx, g.ty, g.tz, g.paused = x, y, z, false
    if near(body, x, y, z) then
        g.walking = false
        return true
    end
    g.walking = true
    Goals.ordering = true
    Sound.newOrder(body, st)
    Goals.ordering = false
    Walk.go(body, rec, st, x, y, z, nil, nil, "goal")
    return false
end
Goals.go = walk

function Goals.endStep(g)
    if g.stepAt == nil then return end
    local body, rec = g.stepBody, g.stepRec
    g.stepAt, g.stepBody, g.stepRec = nil, nil, nil
    if rec.goalX == nil and body:getCurrentSquare() ~= nil then body:setVariable("bPathfind", false) end
end
function Goals.stopUse(g)
    if g == nil then return end
    if g.goal ~= nil and g.goal.ownStop ~= nil then HN.tryOnce("goals.ownStop." .. g.name, g.goal.ownStop, g) end
    Goals.endStep(g)
    if g.lying ~= nil then Goals.getUp(g) end
    if g.mealOf ~= nil then
        Meal.stop(g.mealOf)
        g.mealOf = nil
    end
    g.useAt, g.stepped = nil, nil
    local id, body = g.soundId, g.soundBody
    g.soundId, g.soundBody = nil, nil
    if id ~= nil and body ~= nil then
        HN.tryOnce("goals.soundStop", function() body:getEmitter():stopOrTriggerSound(id) end)
    end
end

function Goals.fixed(st)
    local g = st.goal
    if g ~= nil and g.name == "rest" and g.lying ~= nil and st.warn == nil then return true end
    if g == nil or g.goal.kind ~= "water" or st.warn ~= nil then return false end
    if g.stage == "pack" then return g.useAt ~= nil or g.notBefore == nil end
    return g.stage == "use" and (g.useAt ~= nil or (g.notBefore == nil and not g.waitSaid))
end
function Goals.startled(st)
    if not Goals.fixed(st) then return true end
    local g = st.goal
    if g.looked then return false end
    g.looked = true
    Goals.stopUse(g)
    g.notBefore = HN.now() + Goals.LOOK_MS
    return true
end

local function finish(rec, st, ok, text)
    local g = st.goal
    Goals.stopUse(g)
    st.goal = nil
    st.gLast = { name = g and g.name, ok = ok, text = text, at = HN.now() }
    Goals.pending[rec.id] = true
end

local walkTo
local function giveUp(body, rec, st, g, nowMin)
    if g.fallback ~= nil then return walkTo(body, rec, st, g, nowMin) end
    if g.name == "rest" and Ill.level(rec) >= 3 then
        g.beat, g.stage = true, "floor"
        return
    end
    rec.gNo = rec.gNo or {}
    rec.gNo[g.name] = nowMin + (g.goal.restMin or Goals.REST_MIN)
    if g.goal.direct then
        local text = name(rec) .. ((g.got or 0) > 0 and " has been through the houses worth going to" or g.goal.none or " finds no supplies worth going for")
        HN.log(text)
        return finish(rec, st, (g.got or 0) > 0, text)
    end
    local text = name(rec) .. " finds no " .. g.goal.word .. " nearby; will look again in an hour"
    HN.log(text)
    finish(rec, st, false, text)
end

local arrived, nextRoom, search

function Goals.settle(body, rec, st, g, nowMin, failed)
    local text = not failed and g.goal.settle(body, rec, st, g, nowMin) or nil
    local ok = text ~= nil
    if not ok then
        rec.gNo = rec.gNo or {}
        rec.gNo[g.name] = nowMin + (g.goal.restMin or Goals.REST_MIN)
        text = name(rec) .. " can't get " .. g.goal.word
    end
    HN.log(text)
    return finish(rec, st, ok, text)
end

local function goRoom(body, rec, st, g, nowMin)
    while true do
        local room = g.rooms[g.ri]
        if room == nil then return nextRoom(body, rec, st, g, nowMin, true) end
        local x, y = Places.roomSpot(room, g.z)
        if x ~= nil then
            g.stage, g.room = "room", room
            if walk(body, rec, st, g, x, y, g.z) then return arrived(body, rec, st, g, nowMin) end
            return
        end
        g.done[room.id] = true
        g.ri = g.ri + 1
    end
end

local function enterBuilding(body, rec, st, g, def, b, z, x, y, nowMin)
    g.def, g.b, g.z = def, b, z
    g.all = Places.roomList(def, z)
    g.done, g.roomsDone = {}, 0
    g.floors = Places.floors(def, z)
    if math.floor(body:getZ()) == z and Places.buildingOf(body:getCurrentSquare()) ~= nil then
        Know.seeRooms(body, rec, st, g.all, z, false, Know.SEE_START)
    end
    g.rooms = Places.order(g.all, g.goal.kind, x, y, rec, g.done)
    g.ri = 1
    g.buildings = (g.buildings or 0) + 1
    if Goals.enterHook ~= nil then Goals.enterHook(rec, b, math.floor(x), math.floor(y), z) end
    return goRoom(body, rec, st, g, nowMin)
end

local function searchBuilding(body, rec, st, g, def, b, nowMin)
    return enterBuilding(body, rec, st, g, def, b, math.floor(body:getZ()), body:getX(), body:getY(), nowMin)
end

local function reorder(body, rec, g)
    g.rooms = Places.order(g.all, g.goal.kind, body:getX(), body:getY(), rec, g.done)
    g.ri = 1
end

walkTo = function(body, rec, st, g, nowMin)
    local fb = g.fallback
    g.fallback = nil
    local p = Places.remember(rec, g.goal.kind, fb.x, fb.y, fb.z, fb.sx, fb.sy, fb.b, nowMin)
    p.q, p.w = fb.q, fb.word
    Places.markSearched(rec, g.b, g.goal.kind, nowMin)
    g.stage, g.place, g.obj = "go", p, nil
    HN.log(name(rec) .. " finds no better and settles for " .. (fb.what or "the " .. fb.word) .. " at " .. fb.x .. "," .. fb.y)
    if walk(body, rec, st, g, fb.sx, fb.sy, fb.z) then arrived(body, rec, st, g, nowMin) end
end

nextRoom = function(body, rec, st, g, nowMin, allDone)
    if not allDone then
        if g.room ~= nil then g.done[g.room.id] = true end
        g.roomsDone = (g.roomsDone or 0) + 1
        if g.roomsDone < Places.MAX_ROOMS then
            reorder(body, rec, g)
            if g.rooms[1] ~= nil then return goRoom(body, rec, st, g, nowMin) end
        end
    end
    while g.floors ~= nil and g.floors[1] ~= nil and (g.roomsDone or 0) < Places.MAX_ROOMS do
        local nz = table.remove(g.floors, 1)
        local all = Places.roomList(g.def, nz)
        if #all > 0 then
            local way = "up"
            if nz < g.z then way = "down" end
            g.z, g.all = nz, all
            reorder(body, rec, g)
            if g.rooms[1] ~= nil then
                HN.log(name(rec) .. " goes " .. way .. "stairs to look for " .. forWord(g.goal))
                return goRoom(body, rec, st, g, nowMin)
            end
        end
    end
    if g.fallback ~= nil and (g.goal.cantWait == nil or g.goal.cantWait(rec)) then return walkTo(body, rec, st, g, nowMin) end
    Places.markSearched(rec, g.b, g.goal.kind, nowMin)
    if (g.gotHere or 0) > 0 then
        HN.log(name(rec) .. " has been through this building")
    elseif g.goal.none == nil then
        HN.log(name(rec) .. " finds no " .. g.goal.word .. " in this building")
    end
    g.gotHere = 0
    if g.goal.direct and Goals.houseHook ~= nil and HN.tryOnce("goals.house", Goals.houseHook, body, rec, st, g, nowMin) == true then
        return finish(rec, st, true, name(rec) .. " has somewhere to live")
    end
    if g.goal.enough ~= nil and g.goal.enough(rec, st, nowMin, body) then
        local text = name(rec) .. " has enough to be going on with"
        HN.log(text)
        return finish(rec, st, true, text)
    end
    if Goals.floorNow(rec, g) then g.stage = "floor" return end
    if g.buildings >= Goals.MAX_BUILDINGS then return giveUp(body, rec, st, g, nowMin) end
    g.stage = "look"
    g.look = Places.lookStart(body:getX(), body:getY(), math.floor(body:getZ()))
end

search = function(body, rec, st, g, nowMin)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if st.sleepHere and g.name == "sleep" then g.stage = "floor" return end
    if g.goal.pocket ~= nil then
        local e = g.goal.pocket(rec, st, nowMin, x, y)
        if e ~= nil then g.stage, g.entry, g.useAt, g.place, g.obj = "pocket", e, nil, nil, nil return end
    end
    local p = Places.known(rec, g.goal.kind, nowMin, x, y)
    if p ~= nil and p.b ~= nil and Goals.livedHook ~= nil and Goals.livedHook(rec, st, p.b) then
        Places.fail(p, nowMin)
        p = nil
    end
    local def, b = Places.buildingOf(getCell():getGridSquare(math.floor(x), math.floor(y), z))
    local new = def ~= nil and not Places.searched(rec, b, g.goal.kind, nowMin)
    if new and Goals.livedHook ~= nil and Goals.livedHook(rec, st, b) then new = false end
    if p ~= nil and p.q ~= nil and (new or (g.goal.cantWait ~= nil and not g.goal.cantWait(rec))) then
        g.fallback = { x = p.x, y = p.y, z = p.z, sx = p.sx, sy = p.sy, b = p.b, q = p.q, word = p.w or g.goal.word, what = g.goal.badWords ~= nil and g.goal.badWords(p.w or g.goal.word) or nil }
        p = nil
    end
    if p == nil and g.goal.knownOnly then return giveUp(body, rec, st, g, nowMin) end
    if p ~= nil then
        g.stage, g.place, g.obj = "go", p, nil
        HN.log(name(rec) .. " goes to the " .. (p.w or g.goal.word) .. " they know at " .. p.x .. "," .. p.y)
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then return arrived(body, rec, st, g, nowMin) end
        return
    end
    if new then
        return searchBuilding(body, rec, st, g, def, b, nowMin)
    end
    if Goals.floorNow(rec, g) then g.stage = "floor" return end
    g.stage = "look"
    g.look = Places.lookStart(x, y, z)
end

arrived = function(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "room" then
        g.stage = "scan"
        g.scan = Places.scanStart(g.room, g.z)
        HN.log(name(rec) .. " looks through the " .. tostring(g.room.name or "room") .. " for " .. forWord(g.goal))
    elseif g.stage == "go" and g.goal.direct then
        g.stage, g.useAt, g.stepped, g.job, g.took = "pack", nil, nil, nil, {}
        g.obj = g.obj or Places.onSquare(getCell():getGridSquare(g.place.x, g.place.y, g.place.z), g.goal.kind, rec)
    elseif g.stage == "go" then
        g.stage, g.useAt, g.stepped = "use", nil, nil
        if g.goal.secure ~= nil and g.place ~= nil then
            local p = g.place
            g.chores = HN.tryOnce("goals.chores", g.goal.secure, p.x, p.y, p.z) or {}
            g.ci, g.stage = 1, "secure"
        end
    elseif g.stage == "back" then
        if g.goal.settle ~= nil then return Goals.settle(body, rec, st, g, nowMin) end
        g.stage, g.useAt = "use", nil
    end
end

local function walkFailed(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "secure" then
        g.ci = (g.ci or 1) + 1
        return
    end
    if g.stage == "back" and g.goal.settle ~= nil then return Goals.settle(body, rec, st, g, nowMin) end
    if g.goal.placeOf ~= nil then return Goals.settle(body, rec, st, g, nowMin, true) end
    if g.stage == "back" then
        g.stage, g.useAt = "use", nil
        return
    end
    if g.stage == "room" then
        HN.log(name(rec) .. " can't get into the " .. tostring(g.room.name or "room"))
        return nextRoom(body, rec, st, g, nowMin)
    end
    if g.goal.direct and g.stage == "go" and g.scan ~= nil then g.stage, g.place, g.obj = "scan", nil, nil return end
    if g.place ~= nil then Places.fail(g.place, nowMin) end
    HN.log(name(rec) .. " can't get to the " .. g.goal.word .. " at " .. tostring(g.place and g.place.x) .. "," .. tostring(g.place and g.place.y))
    g.place, g.obj = nil, nil
    return search(body, rec, st, g, nowMin)
end

local function thingAt(g, rec)
    if g.obj ~= nil then return g.obj end
    local p = g.place
    return Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), g.goal.kind, rec)
end

local function startSound(body, g, sound)
    if not sound then return end
    g.sound = sound
    local id = HN.tryOnce("goals.sound", function() return body:getEmitter():playSound(sound) end)
    if id ~= nil then g.soundId, g.soundBody = id, body end
end

local function begin(body, rec, st, g, now, shown, thing, sound)
    local what = shown ~= nil and HN.tryOnce("goals.show." .. g.name, shown, rec, thing, g) or nil
    if what ~= nil and Meal.start(body, rec, st, what, now) then g.mealOf = st end
    g.thenSound = nil
    if Meal.opening(st) then g.thenSound, sound = sound, what.sound end
    startSound(body, g, sound)
end
local function meanwhile(body, st, g, now)
    if g.lying == nil and Goals.fixed(st) and g.place ~= nil then
        HN.tryOnce("goals.face", function() body:faceLocationF(g.place.x + 0.5, g.place.y + 0.5) end)
    end
    if g.lying ~= nil then return end
    if g.mealOf ~= nil and Meal.step(st, now) then
        local id = g.soundId
        g.soundId = nil
        if id ~= nil then HN.tryOnce("goals.soundStop", function() body:getEmitter():stopOrTriggerSound(id) end) end
        startSound(body, g, g.thenSound)
        g.thenSound = nil
        return
    end
    if g.goal.resound and g.soundId ~= nil and g.thenSound == nil then
        HN.tryOnce("goals.resound", function()
            local em = body:getEmitter()
            if not em:isPlaying(g.soundId) then g.soundId = em:playSound(g.sound) end
        end)
    end
end

function Goals.reachSpot(p)
    local dx, dy = p.sx - p.x, p.sy - p.y
    if dx == 0 and dy == 0 then return nil end
    return p.x + 0.5 + dx * Goals.REACH, p.y + 0.5 + dy * Goals.REACH
end
local function stepUp(body, rec, st, g, now)
    if g.stepped or (g.goal.kind ~= "water" and g.goal.kind ~= "food" and not g.goal.direct and not g.goal.close) then return true end
    local tx, ty = Goals.reachSpot(g.place)
    if tx == nil then g.stepped = true return true end
    if g.stepAt == nil and not near(body, g.place.sx, g.place.sy, g.place.z) then
        g.stage = "go"
        walk(body, rec, st, g, g.place.sx, g.place.sy, g.place.z)
        return false
    end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), tx, ty))
    if d > Goals.REACH_OK and (g.stepAt == nil or now - g.stepAt < Goals.STEP_MS) then
        if g.stepAt == nil then
            g.stepAt, g.stepBody, g.stepRec = now, body, rec
            if HN.tryOnce("goals.stepUp", function() Chase.close(body, tx, ty, g.place.z, false) return true end) ~= true then g.stepAt = now - Goals.STEP_MS end
        end
        return false
    end
    Goals.endStep(g)
    g.stepped = true
    HN.dlog(name(rec) .. " stands " .. HN.round(d * 100) .. " hundredths of a tile from the right spot")
    return true
end

local function useStep(body, rec, st, g, now, nowMin)
    local p = g.place
    if g.notBefore ~= nil and now < g.notBefore then return end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.nearHook(rec, st, body, g.goal.safeR or Goals.DANGER_R)) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " waits: a zombie is too near to " .. g.name)
        end
        return
    end
    if g.useAt == nil and not stepUp(body, rec, st, g, now) then return end
    local obj = thingAt(g, rec)
    g.obj = obj
    local sound = g.goal.sound
    if obj ~= nil and g.useAt == nil and g.goal.prepare ~= nil then
        sound = g.goal.prepare(body, rec, st, g, obj)
        if sound == nil then obj = nil end
    end
    if obj == nil then
        Goals.stopUse(g)
        HN.log(name(rec) .. " finds no " .. g.goal.word .. " any more at " .. p.x .. "," .. p.y)
        if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, false) end
        Places.forget(rec, p)
        g.place, g.obj = nil, nil
        return search(body, rec, st, g, nowMin)
    end
    if g.useAt == nil then
        g.useAt = now + (g.useFor or Goals.USE_MS[g.name] or 5000)
        HN.tryOnce("goals.face", function() body:faceLocationF(p.x + 0.5, p.y + 0.5) end)
        begin(body, rec, st, g, now, g.goal.show, obj, sound)
        return
    end
    if now < g.useAt then return meanwhile(body, st, g, now) end
    local text = g.goal.use(body, rec, st, g, obj, nowMin)
    if text == false then
        g.useAt = now + (g.useFor or Goals.SLEEP_CHECK_MS)
        return
    end
    if text == nil then
        if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, false) end
        Places.fail(p, nowMin)
        Goals.stopUse(g)
        g.place, g.obj = nil, nil
        return search(body, rec, st, g, nowMin)
    end
    HN.log(text)
    if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, true) end
    if Goals.ateHook ~= nil and g.goal.kind == "food" then HN.tryOnce("goals.ate", Goals.ateHook, rec, obj) end
    if g.goal.after ~= nil and Needs.level(rec, g.goal.need) == 0 then
        Goals.stopUse(g)
        g.stage, g.doneText, g.useAt, g.took = "pack", text, nil, {}
        return
    end
    finish(rec, st, true, text)
end

local function pocketStep(body, rec, st, g, now, nowMin)
    if g.notBefore ~= nil and now < g.notBefore then return end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), g.goal.safeR) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " waits: a zombie is too near to " .. g.name)
        end
        return
    end
    if g.useAt == nil then
        g.useAt = now + g.goal.pocketMs(rec, g.entry)
        begin(body, rec, st, g, now, g.goal.pocketShow, g.entry, g.goal.pocketSound(g.entry))
        return
    end
    if now < g.useAt then return meanwhile(body, st, g, now) end
    local text = g.goal.pocketUse(rec, g.entry)
    Goals.stopUse(g)
    g.entry = nil
    if text == nil then return search(body, rec, st, g, nowMin) end
    HN.log(text)
    finish(rec, st, true, text)
end

local function packStep(body, rec, st, g, now)
    local p = g.place
    local fright = Goals.zombieNear(st, now, body:getX(), body:getY(), g.goal.safeR)
    local function done()
        if #g.took > 0 then
            HN.log(name(rec) .. " " .. g.goal.tookWord .. " " .. table.concat(g.took, ", ") .. " (carrying " .. Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
        end
        if not g.goal.direct then
            if Goals.ateHook ~= nil and g.obj ~= nil then HN.tryOnce("goals.ate", Goals.ateHook, rec, g.obj) end
            return finish(rec, st, true, g.doneText)
        end
        g.got, g.gotHere = (g.got or 0) + #g.took, (g.gotHere or 0) + #g.took
        local nowMin = Places.now()
        if fright then
            rec.gNo = rec.gNo or {}
            rec.gNo[g.name] = nowMin + Goals.REST_MIN
            local text = name(rec) .. " leaves the rest: a zombie is near"
            HN.log(text)
            return finish(rec, st, g.got > 0, text)
        end
        if g.obj ~= nil and p ~= nil then HN.tryOnce("goals.leave", g.goal.leave, rec, g, g.obj, nowMin) end
        if g.goal.enough(rec, st, nowMin, body) then
            local text = name(rec) .. (g.goal.doneSay or " has enough to be going on with")
            HN.log(text)
            return finish(rec, st, true, text)
        end
        g.stage, g.place, g.obj, g.took = "scan", nil, nil, {}
    end
    if p == nil or g.obj == nil or not near(body, p.sx, p.sy, p.z) or fright then
        Goals.stopUse(g)
        return done()
    end
    if g.notBefore ~= nil and now < g.notBefore then return end
    if g.goal.direct and g.job == nil and not stepUp(body, rec, st, g, now) then return end
    if g.job ~= nil then
        if g.useAt == nil then g.job = nil return end
        if now < g.useAt then return meanwhile(body, st, g, now) end
        local words = HN.tryOnce("goals.took." .. g.name, g.job.run)
        Goals.stopUse(g)
        g.stepped, g.job = true, nil
        if words == nil then return done() end
        g.took[#g.took + 1] = words
        if Goals.tookHook ~= nil and p ~= nil then HN.tryOnce("goals.tookHook", Goals.tookHook, rec, p.b, words) end
    end
    g.job = HN.tryOnce("goals.after." .. g.name, g.goal.after, body, rec, st, g, g.obj)
    if g.job == nil then return done() end
    g.useAt = now + g.job.ms
    HN.tryOnce("goals.face", function() body:faceLocationF(p.x + 0.5, p.y + 0.5) end)
    local shown = g.job.show
    begin(body, rec, st, g, now, shown ~= nil and function() return shown end or nil, nil, g.job.sound)
end

local function glance(body, rec, st, g, nowMin)
    if g.all == nil or (g.stage ~= "room" and g.stage ~= "scan") then return false end
    if math.floor(body:getZ()) ~= g.z then return false end
    local seen = Know.seeRooms(body, rec, st, g.all, g.z, true, Know.SEE_GLANCE)
    if seen == nil then return false end
    local best, bd = nil, nil
    local x, y = body:getX(), body:getY()
    for i = 1, #seen do
        local r = seen[i]
        if not g.done[r.id] and Places.suits(r, g.goal.kind) then
            local d = HN.dist2(x, y, r.cx, r.cy)
            if best == nil or d < bd then best, bd = r, d end
        end
    end
    if best == nil then return false end
    local cur = g.room
    if cur ~= nil and Places.knowsRoom(rec, cur.id) and Places.rank(cur, g.goal.kind) <= Places.rank(best, g.goal.kind) then return false end
    HN.log(name(rec) .. " sees a " .. tostring(best.name) .. " and goes there to look for " .. forWord(g.goal))
    reorder(body, rec, g)
    goRoom(body, rec, st, g, nowMin)
    return true
end

local function run(body, rec, st, g, now)
    if g.goal.own ~= nil then
        local text = HN.tryOnce("goals.own." .. g.name, g.goal.own, body, rec, st, g, now)
        if HN.disabled["goals.own." .. g.name] then text = name(rec) .. " leaves it" end
        if text ~= nil then finish(rec, st, true, text) end
        return
    end
    local nowMin = Places.now()
    if glance(body, rec, st, g, nowMin) then return end
    if g.walking then
        if rec.goalX == nil then
            if near(body, g.tx, g.ty, g.tz) then return arrived(body, rec, st, g, nowMin) end
            if g.paused then return walk(body, rec, st, g, g.tx, g.ty, g.tz) and arrived(body, rec, st, g, nowMin) end
            return walkFailed(body, rec, st, g, nowMin)
        end
        if rec.goalX ~= g.tx or rec.goalY ~= g.ty or rec.goalZ ~= g.tz then
            if g.paused then return walk(body, rec, st, g, g.tx, g.ty, g.tz) and arrived(body, rec, st, g, nowMin) end
            return
        end
        g.paused = false
        return
    end
    if g.stage == "scan" then
        local obj, fx, fy = Places.scanStep(g.scan, g.goal.kind, g.goal.squares, rec)
        if obj == "done" then return nextRoom(body, rec, st, g, nowMin) end
        if obj ~= nil then
            if Places.leftAlone(rec, g.goal.kind, fx, fy, g.z, nowMin) then return end
            local sx, sy = Places.standBeside(fx, fy, g.z, body:getX(), body:getY())
            if sx == nil then return end
            local q = g.goal.rank ~= nil and g.goal.rank(obj, rec) or nil
            if q ~= nil and q < Places.REAL_BED then
                if g.fallback == nil or q > g.fallback.q then
                    g.fallback = { x = fx, y = fy, z = g.z, sx = sx, sy = sy, b = g.b, q = q, word = Places.word(obj, g.goal.word) }
                    if g.goal.badWords ~= nil then g.fallback.what = g.goal.badWords(g.fallback.word) end
                    HN.log(name(rec) .. " notes " .. (g.fallback.what or "a " .. g.fallback.word) .. " at " .. fx .. "," .. fy .. " and looks on for " .. forWord(g.goal))
                end
                return
            end
            local p
            if g.goal.direct then
                p = { k = g.goal.kind, x = fx, y = fy, z = g.z, sx = sx, sy = sy, b = g.b }
            else
                p = Places.remember(rec, g.goal.kind, fx, fy, g.z, sx, sy, g.b, nowMin)
            end
            g.stage, g.place, g.obj = "go", p, obj
            local word = Places.word(obj, g.goal.word)
            local what = "a " .. word
            if g.goal.found ~= nil then what = g.goal.found(word) end
            if g.goal.direct then HN.dlog(name(rec) .. " sees something of use in the " .. word .. " at " .. fx .. "," .. fy) else
            HN.log(name(rec) .. " finds " .. what .. " at " .. fx .. "," .. fy) end
            if walk(body, rec, st, g, sx, sy, g.z) then arrived(body, rec, st, g, nowMin) end
        end
        return
    end
    if g.stage == "pocket" then return pocketStep(body, rec, st, g, now, nowMin) end
    if g.stage == "pack" then return packStep(body, rec, st, g, now) end
    if g.stage == "floor" then return Goals.floorStep(body, rec, st, g, now, nowMin, search, finish) end
    if g.stage == "look" and Goals.floorNow(rec, g) then g.stage = "floor" return end
    if g.stage == "look" and g.goal.reach ~= nil then
        if g.reach == nil then g.reach = g.goal.reach(rec, st, nowMin, body) end
        if g.look.r > g.reach then g.reach = nil return giveUp(body, rec, st, g, nowMin) end
    end
    if g.stage == "look" then
        local wnow = Flee.worldMinutes()
        local function risky(x, y, b)
            if Flee.dangerOn(rec, st, wnow, g.look.z, x, y, x, y, Flee.DANGER_R) ~= nil then return true end
            if Goals.livedHook ~= nil and Goals.livedHook(rec, st, b) then return true end
            if Goals.inUseHook == nil or g.look.any or not Goals.inUseHook(rec, st, b) then return false end
            g.look.passed = true
            return true
        end
        local note = nil
        if g.goal.outside ~= nil and g.fallback == nil and Places.dares(rec, g.goal.kind) then
            note = function(s2, x, y) if g.fallback == nil then g.goal.outside(rec, g, s2, x, y) end end
        end
        local sq = Places.lookStep(g.look, rec, g.goal.kind, nowMin, risky, note)
        if note ~= nil and g.fallback ~= nil then
            HN.log(name(rec) .. " notes " .. g.fallback.what .. " at " .. g.fallback.x .. "," .. g.fallback.y .. " and looks on for " .. forWord(g.goal))
            if g.goal.cantWait(rec) then return walkTo(body, rec, st, g, nowMin) end
        end
        if (sq == "none" or (g.goal.reach ~= nil and g.reach ~= nil and sq == nil and g.look.r > g.reach)) and g.look.passed then
            HN.log(name(rec) .. " finds only houses that somebody is going through, and takes one of those")
            g.look = Places.lookStart(g.look.x, g.look.y, g.look.z)
            g.look.any = true
            return
        end
        if sq == "none" then return giveUp(body, rec, st, g, nowMin) end
        if sq ~= nil then
            local def, b = Places.buildingOf(sq)
            g.reach = nil
            HN.log(name(rec) .. " heads for the building at " .. sq:getX() .. "," .. sq:getY() .. " to look for " .. forWord(g.goal))
            return enterBuilding(body, rec, st, g, def, b, math.floor(body:getZ()), sq:getX(), sq:getY(), nowMin)
        end
        return
    end
    if g.stage == "secure" then return Goals.secureStep(body, rec, st, g, now, nowMin) end
    if g.stage == "use" then return useStep(body, rec, st, g, now, nowMin) end
end

function Goals.drop(st, why)
    if st == nil or st.goal == nil then return end
    st.gLast = { name = st.goal.name, ok = false, text = why, at = HN.now() }
    Goals.stopUse(st.goal)
    st.goal = nil
end

local function start(body, rec, st, now, goal)
    local g = { name = goal.name, goal = goal, buildings = 0 }
    st.goal = g
    if goal.own ~= nil then
        HN.dlog(name(rec) .. " " .. goal.setOut(rec, body))
        return
    end
    if goal.placeOf ~= nil then
        local p = goal.placeOf(rec)
        HN.log(name(rec) .. " " .. goal.setOut(rec, body))
        g.stage, g.place = "go", p
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then arrived(body, rec, st, g, Places.now()) end
        return
    end
    if goal.need == nil then
        HN.log(name(rec) .. " goes looking for " .. forWord(goal) .. " (" .. goal.why(rec) .. ")")
        return search(body, rec, st, g, Places.now())
    end
    local lv = Needs.level(rec, goal.need)
    local e = goal.pocket ~= nil and goal.pocket(rec, st, Places.now(), body:getX(), body:getY()) or nil
    if e ~= nil then
        HN.log(name(rec) .. " gets out their " .. tostring(e.d) .. " (" .. Moods.name(Needs.MOODLE[goal.need], lv) .. ")")
        return search(body, rec, st, g, Places.now())
    end
    HN.log(name(rec) .. " goes looking for " .. forWord(goal) .. " (" .. Moods.name(Needs.MOODLE[goal.need], lv) .. ")")
    search(body, rec, st, g, Places.now())
end

function Goals.think(body, rec, st, now)
    local nowMin = Places.now()
    local x, y = body:getX(), body:getY()
    local g = st.goal
    local best, bestScore = nil, Goals.CARRY_ON
    for i = 1, #Goals.list do
        local goal = Goals.list[i]
        local s = HN.tryOnce("goals.score." .. goal.name, goal.score, rec, st, nowMin, x, y) or 0
        if s > 0 and Goals.mayHook ~= nil and Goals.mayHook(rec, st, goal) == false then s = 0 end
        if g ~= nil and g.name == goal.name and s > 0 then s = s + (goal.keep or Goals.KEEP) end
        if s > bestScore then best, bestScore = goal, s end
    end
    if best == nil then
        if g ~= nil then
            HN.log(name(rec) .. " stops looking for " .. forWord(g.goal))
            Goals.drop(st, "no longer needed")
        end
        return
    end
    if g ~= nil and g.name == best.name then return end
    if g ~= nil then Goals.drop(st, "something else came first") end
    start(body, rec, st, now, best)
    if st.goal ~= nil and Goals.startedHook ~= nil then HN.tryOnce("goals.started", Goals.startedHook, body, rec, st, st.goal, now) end
end

function Goals.step(body, rec, st, now)
    Places.seeRoom(rec, st, body:getCurrentSquare())
    if st.meal ~= nil then Meal.orphan(st) end
    if Chase.holds(body) then return end
    local g = st.goal
    if Goals.busy(st) then
        if g ~= nil then g.paused = true; Goals.stopUse(g) end
        Ill.stopShow(st)
        return
    end
    if HN.tryOnce("ill.step", Ill.show, body, rec, st, now) == true then return end
    if g == nil and rec.goalX ~= nil then
        Goals.pending[rec.id] = true
        return
    end
    if (Goals.pending[rec.id] or st.gThinkAt == nil or now >= st.gThinkAt) and not (g ~= nil and g.stage == "pack") then
        Goals.pending[rec.id] = nil
        st.gThinkAt = now + Goals.THINK_MIN * Goals.minuteMs()
        Goals.think(body, rec, st, now)
        g = st.goal
    end
    if g ~= nil then run(body, rec, st, g, now) end
end

function Goals.drinkAt(body, rec, obj, word)
    local bad = not Places.isWater(obj)
    if bad and not Places.anyWater(obj, rec) then return nil end
    local nowN = Needs.now()
    local thirst = Needs.value(rec, "thirst", nowN)
    local want = thirst * 2
    local have = obj:getFluidAmount()
    if have < want then want = have end
    local used = obj:useFluid(want)
    if type(used) ~= "number" then used = want end
    local after = thirst - used / 2
    if after < 0 then after = 0 end
    Needs.set(rec, "thirst", after, nowN)
    if bad then Ill.drink(rec, used, nowN) end
    return name(rec) .. " drinks " .. (bad and "bad water " or "") .. "at the " .. word .. " (thirst " .. HN.round(thirst * 100) .. " to " .. HN.round(after * 100) .. ")"
end

Goals.OPEN_WATER = "open water"
function Goals.waterSound(obj)
    if Places.isWater(obj) then return "DrinkingFromTap" end
    if Places.word(obj, "") == "toilet" then return "DrinkingFromToilet" end
    local props = obj:getProperties()
    if props ~= nil and props:has(IsoFlagType.solidfloor) == true then return "DrinkingFromRiver" end
    return "DrinkingFromPool"
end

Goals.add({
    name = "drink", kind = "water", need = "thirst", word = "water", sound = "DrinkingFromTap",
    score = function(rec, st, nowMin, x, y) return Goals.needScore(Goals.byName.drink, rec, nowMin, x, y, st) end,
    rank = function(obj, rec) return Places.isWater(obj) and Places.REAL_BED or 1 end,
    badWords = function(word) return word == Goals.OPEN_WATER and word or "bad water in the " .. word end,
    cantWait = function(rec) return Needs.level(rec, "thirst") >= 4 end,
    outside = function(rec, g, sq, x, y)
        if not Places.openWater(sq) then return end
        local wx, wy, sx, sy = Places.shore(x, y, g.look.z, g.look.x, g.look.y)
        if wx == nil or Places.leftAlone(rec, "water", wx, wy, g.look.z, Places.now()) then return end
        g.fallback = { x = wx, y = wy, z = g.look.z, sx = sx, sy = sy, q = 1, word = Goals.OPEN_WATER, what = Goals.OPEN_WATER }
    end,
    prepare = function(body, rec, st, g, obj) return Goals.waterSound(obj) end,
    show = function() return { move = "tap" } end,
    pocketShow = function(rec, e) return Meal.drink(Carry.make(e)) end,
    use = function(body, rec, st, g, obj, nowMin) return Goals.drinkAt(body, rec, obj, Places.word(obj, g.place ~= nil and g.place.w or "tap")) end,
    pocket = function(rec, st, nowMin, x, y) return Pack.drink(rec, st, nowMin, x, y) end,
    pocketMs = function(rec, e) return Pack.drinkMs(rec) end,
    pocketSound = function(e) return Pack.drinkSound(e) end,
    pocketUse = function(rec, e) return Pack.drinkIt(rec, e) end,
    after = function(body, rec, st, g, obj) return Pack.afterDrink(body, rec, st, g, obj) end,
    tookWord = "fills",
})

function Goals.eatMs(fill)
    local loops = 1
    if fill * 100 >= 30 then loops = 2 end
    if fill * 100 >= 80 then loops = 3 end
    return loops * Goals.EAT_MS
end

function Goals.pickFood(body, rec, st, g, obj)
    local f = Places.bestFood(Places.foodIn(obj, false, rec, true), Needs.value(rec, "hunger", Needs.now()))
    if f == nil then return nil end
    g.food = f
    f.part = (f.can or f.risk ~= nil) and 1 or Places.part(f.fill, Needs.value(rec, "hunger", Needs.now()))
    g.useFor = Goals.eatMs(f.fill * f.part)
    if f.can then
        f.e = Carry.read(f.item)
        g.useFor = Pack.eatMs(rec, f.e)
        return Pack.eatSound(f.e)
    end
    local snd = f.item:getCustomEatSound()
    if type(snd) ~= "string" or snd == "" then snd = "Eating" end
    return snd
end

function Goals.eatAt(body, rec, g, obj, word)
    local f = g.food
    g.food, g.useFor = nil, nil
    if f == nil or not (f.can or Places.goodFood(f.item) or (f.risk ~= nil and Places.riskyFood(f.item))) then return nil end
    local bad = f.risk ~= nil and Ill.read(f.item) or nil
    local item, c = f.item, f.c
    local label = item:getDisplayName()
    local part = f.part or 1
    local left = part == 1 and not f.can and Pack.vessel(item) or nil
    if part < 1 then
        if f.wio ~= nil and (f.wio:getSquare() == nil or f.wio:getItem() ~= item) or f.wio == nil and not c:contains(item) then return nil end
        label = "some of " .. tostring(label)
    elseif f.wio ~= nil then
        local sq = f.wio:getSquare()
        if sq == nil or f.wio:getItem() ~= item then return nil end
        sq:transmitRemoveItemFromSquare(f.wio)
        f.wio:removeFromWorld()
        f.wio:removeFromSquare()
        item:setWorldItem(nil)
        left = left ~= nil and instanceItem(left) or nil
        if left ~= nil then sq:AddWorldInventoryItem(left, 0.5, 0.5, 0) end
    else
        if not c:contains(item) then return nil end
        c:DoRemoveItem(item)
        left = left ~= nil and instanceItem(left) or nil
        if left ~= nil then c:AddItem(left) end
        c:setDrawDirty(true)
        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
    end
    local nowN = Needs.now()
    local hunger = Needs.value(rec, "hunger", nowN)
    local after = hunger - f.fill * part
    if after < 0 then after = 0 end
    Needs.set(rec, "hunger", after, nowN)
    local drink = item:getThirstChange()
    if f.can then drink = Pack.inCan(f.e.cn).th end
    if type(drink) == "number" then drink = drink * part end
    if part < 1 then Pack.cut(item, part) end
    if type(drink) == "number" and drink ~= 0 then
        local thirst = Needs.value(rec, "thirst", nowN)
        local t2 = thirst + drink
        if t2 < 0 then t2 = 0 end
        Needs.set(rec, "thirst", t2, nowN)
    end
    if bad ~= nil then
        Ill.eat(rec, bad, nowN)
        label = (bad.raw and "raw " or "rotten ") .. tostring(label)
    end
    return name(rec) .. " eats " .. tostring(label) .. " from the " .. word .. " (hunger " .. HN.round(hunger * 100) .. " to " .. HN.round(after * 100) .. ")"
end

Goals.add({
    name = "eat", kind = "food", need = "hunger", word = "food", resound = true,
    found = function(word)
        if word == "floor" then return "food on the floor" end
        return "food in the " .. word
    end,
    score = function(rec, st, nowMin, x, y) return Goals.needScore(Goals.byName.eat, rec, nowMin, x, y, st) end,
    prepare = Goals.pickFood,
    rank = function(obj, rec) return Places.foodIn(obj, true, rec) ~= nil and Places.REAL_BED or 1 end,
    badWords = function(word) return "bad food in the " .. word end,
    cantWait = function(rec) return Needs.value(rec, "hunger", Needs.now()) >= Goals.FAMISHED end,
    show = function(rec, obj, g)
        local f = g.food
        if f.can then return Pack.eatShow(rec, f.e) end
        return Meal.food(instanceItem(f.item:getFullType()))
    end,
    pocketShow = function(rec, e) return Pack.eatShow(rec, e) end,
    use = function(body, rec, st, g, obj, nowMin)
        local word = Places.word(obj, "cupboard")
        local text = Goals.eatAt(body, rec, g, obj, word)
        if text ~= nil and word == "floor" then text = string.gsub(text, " from the floor ", " off the floor ", 1) end
        return text
    end,
    pocket = function(rec, st, nowMin, x, y)
        if Ill.dares(rec, "hunger") then
            local e = Pack.food(rec)
            if e == nil and rec.gNo ~= nil and rec.gNo.eat ~= nil and nowMin < rec.gNo.eat then e = Pack.food(rec, true) end
            return e
        end
        Pack.tidy(rec, Needs.now())
        return Pack.food(rec)
    end,
    pocketMs = function(rec, e) return Pack.eatMs(rec, e) end,
    pocketSound = function(e) return Pack.eatSound(e) end,
    pocketUse = function(rec, e) return Pack.eat(rec, e) end,
    after = function(body, rec, st, g, obj) return Pack.afterMeal(body, rec, st, g, obj) end,
    tookWord = "takes along",
})

function Goals.isNight()
    local h = HN.hourOfDay()
    return h >= Goals.NIGHT_FROM or h < Goals.NIGHT_TO
end

local function place(body, x, y)
    body:setX(x); body:setY(y)
    body:setLastX(x); body:setLastY(y)
    body:setVariable("bPathfind", false)
end

local FACE = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
local function facing(obj)
    local d = HN.tryOnce("goals.facing", function() return tostring(obj:getFacing()) end)
    local f = FACE[d or ""] or FACE.S
    return f[1], f[2]
end

Goals.place, Goals.facing = place, facing

function Goals.isChair(obj) return Places.restRank(obj) == 1 end

function Goals.lieDown(body, rec, st, g, obj)
    local p = g.place
    if not Places.isBed(obj) then return nil end
    if Goals.bedHook ~= nil then
        local who = Goals.bedHook(rec, p.x, p.y, p.z)
        if who ~= nil then
            HN.log(name(rec) .. " finds somebody in that bed already")
            return nil
        end
    end
    local kind = Places.bedType(obj)
    local sit = Goals.isChair(obj)
    local bx, by = p.x + 0.5, p.y + 0.5
    local ax, ay = facing(obj)
    if not sit then
        local hx, hy = Places.bedHalf(p.x, p.y, p.z)
        if hx ~= nil then
            bx, by = (p.x + hx) / 2 + 0.5, (p.y + hy) / 2 + 0.5
            ax, ay = hx - p.x, hy - p.y
        end
    end
    local sx, sy = body:getX(), body:getY()
    local var = Goals.SLEEP_VAR
    local how2 = true
    if sit then var = Goals.SIT_VAR elseif Places.lowBed(obj) then var, how2 = Goals.FLOOR_VAR, "down" end
    local ok = HN.tryOnce("goals.lie", function()
        place(body, bx, by)
        body:faceLocationF(bx + ax, by + ay)
        body:setVariable(var, how2)
        return true
    end)
    if ok ~= true then return nil end
    g.lying = { body = body, rec = rec, st = st, x = sx, y = sy }
    g.useFor = Goals.SLEEP_CHECK_MS
    local lv = Needs.level(rec, "fatigue")
    local how = "lies down on the "
    if sit then how = "sits down in the " end
    local why = " to sleep (" .. Moods.name(Needs.MOODLE.fatigue, lv) .. ")"
    if g.name == "rest" then
        g.bed = Needs.BED[kind] or 1
        why = " to rest (" .. Moods.name("Sick", Ill.level(rec)) .. ")"
    else
        st.asleep = true
        Needs.sleep(rec, Needs.BED[kind] or 1, Needs.now())
    end
    g.lieText = name(rec) .. " " .. how .. Places.word(obj, "bed") .. why
    HN.log(g.lieText)
    return false
end

function Goals.openThings(rx, ry, rw, rh, x, y, z, put)
    local cell = getCell()
    for xx = rx, rx + rw do
        for yy = ry, ry + rh do
            local south, east = yy == ry + rh, xx == rx + rw
            if not (south and east) then
                local s2 = cell:getGridSquare(xx, yy, z)
                local objs = s2 ~= nil and s2:getObjects() or nil
                for k = 0, (objs ~= nil and objs:size() or 0) - 1 do
                    local o = objs:get(k)
                    local kind, north = nil, nil
                    if instanceof(o, "IsoDoor") or (instanceof(o, "IsoThumpable") and o:isDoor()) then
                        if o:IsOpen() then kind, north = "door", o:isNorth() end
                    elseif instanceof(o, "IsoWindow") then
                        if o:IsOpen() and not o:isSmashed() and not o:isDestroyed() then kind, north = "window", o:isNorth() end
                    elseif instanceof(o, "IsoCurtain") then
                        if o:IsOpen() then kind, north = "curtain", o:isNorth() end
                    elseif instanceof(o, "IsoLightSwitch") then
                        if o:isActivated() and not south and not east then kind = "light" end
                    end
                    if kind ~= nil and ((south and north ~= true) or (east and north ~= false)) then kind = nil end
                    if kind ~= nil then
                        local cx = math.max(rx, math.min(xx, rx + rw - 1))
                        local cy = math.max(ry, math.min(yy, ry + rh - 1))
                        put({ obj = o, kind = kind, north = north, x = xx, y = yy, sx = cx, sy = cy, d2 = HN.dist2(x, y, xx, yy) })
                    end
                end
            end
        end
    end
end

function Goals.chores(x, y, z)
    local cell = getCell()
    local sq = cell:getGridSquare(x, y, z)
    local room = sq ~= nil and sq:getRoom() or nil
    local rd = room ~= nil and room:getRoomDef() or nil
    if rd == nil then return {} end
    local out = {}
    local rs = rd:getRects()
    for i = 0, rs:size() - 1 do
        local r = rs:get(i)
        Goals.openThings(r:getX(), r:getY(), r:getW(), r:getH(), x, y, z, function(c) out[#out + 1] = c end)
    end
    table.sort(out, function(a, b) return a.d2 < b.d2 end)
    if Goals.isNight() then
        local def = Places.buildingOf(sq)
        local mine = rd:getIDString()
        local lights = {}
        local all = def ~= nil and Places.roomList(def, z) or {}
        for i = 1, #all do
            local r2 = all[i]
            if r2.id ~= mine then
                for j = 1, #r2.rects do
                    local r = r2.rects[j]
                    for xx = r[1], r[1] + r[3] - 1 do
                        for yy = r[2], r[2] + r[4] - 1 do
                            local s2 = cell:getGridSquare(xx, yy, z)
                            local objs = s2 ~= nil and s2:getObjects() or nil
                            for k = 0, (objs ~= nil and objs:size() or 0) - 1 do
                                local o = objs:get(k)
                                if instanceof(o, "IsoLightSwitch") and o:isActivated() then
                                    lights[#lights + 1] = { obj = o, kind = "light", x = xx, y = yy, sx = xx, sy = yy,
                                                            d2 = HN.dist2(x, y, xx, yy) }
                                end
                            end
                        end
                    end
                end
            end
        end
        table.sort(lights, function(a, b) return a.d2 < b.d2 end)
        for i = 1, math.min(#lights, Goals.HOUSE_LIGHTS) do out[#out + 1] = lights[i] end
    end
    while #out > Goals.MAX_CHORES do table.remove(out) end
    return out
end

local CHORE_LINE = { door = "shuts the door", window = "shuts the window", curtain = "draws the curtains",
                     light = "turns off the light" }

function Goals.doChore(body, c)
    local o = c.obj
    if c.kind == "door" then return Walk.closeDoor(o, body) == true end
    if c.kind == "window" then
        if o:IsOpen() then o:ToggleWindow(body) end
        return not o:IsOpen()
    end
    if c.kind == "curtain" then
        if o:IsOpen() then o:ToggleDoor(body) end
        return not o:IsOpen()
    end
    if c.kind == "light" then
        if o:isActivated() then o:toggle() end
        return not o:isActivated()
    end
    return false
end

Goals.BED_WORDS = { before = " before sleeping", wait = " won't sleep yet: a zombie is about", rest = " leaves the rest and goes to bed" }
function Goals.secureStep(body, rec, st, g, now, nowMin)
    local words = g.goal.words or Goals.BED_WORDS
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.nearHook(rec, st, body, g.goal.safeR or Goals.SAFE_R)) then
        if not g.unsafeSaid then
            g.unsafeSaid = true
            HN.log(name(rec) .. words.wait)
        end
        return
    end
    g.unsafeSaid = nil
    g.secureUntil = g.secureUntil or (now + Goals.SECURE_MS)
    local c = g.chores[g.ci]
    if c ~= nil and now >= g.secureUntil then
        HN.log(name(rec) .. words.rest)
        g.ci, c = #g.chores + 1, nil
    end
    while c ~= nil and Goals.choreHook ~= nil and HN.tryOnce("goals.choreHook", Goals.choreHook, rec, st, c) == false do
        g.ci = g.ci + 1
        c = g.chores[g.ci]
    end
    if c == nil then
        g.secureUntil = nil
        local p = g.place
        g.stage = "back"
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then arrived(body, rec, st, g, nowMin) end
        return
    end
    if not near(body, c.sx, c.sy, g.place.z) then
        walk(body, rec, st, g, c.sx, c.sy, g.place.z)
        return
    end
    HN.tryOnce("goals.choreFace", function() body:faceLocationF(c.x + 0.5, c.y + 0.5) end)
    local ok = HN.tryOnce("goals.chore." .. c.kind, Goals.doChore, body, c)
    if ok == true then
        HN.log(name(rec) .. " " .. CHORE_LINE[c.kind] .. " at " .. c.x .. "," .. c.y .. words.before)
    end
    g.ci = g.ci + 1
end

function Goals.getUp(g)
    local l = g.lying
    g.lying = nil
    if l == nil then return end
    if HN.RT == nil or HN.RT.bodies[l.rec.id] == l.body then
        l.body:setVariable(Goals.SLEEP_VAR, false)
        l.body:setVariable(Goals.SIT_VAR, false)
        l.body:setVariable(Goals.FLOOR_VAR, "")
        place(l.body, l.x, l.y)
    end
    l.st.asleep = nil
    Needs.wake(l.rec, Needs.now())
end

function Goals.leaveBody(rec, st, had)
    if st == nil then return end
    if had then
        if st.treat ~= nil and HN.Treat ~= nil then HN.Treat.cancel(HN.RT.bodies[rec.id], st) end
        if HN.Tend ~= nil then HN.Tend.cancel(HN.RT.bodies[rec.id], rec, st) end
        Ill.stopShow(st)
        Goals.drop(st, "their body went away")
    end
    st.goal, st.asleep, st.meal, st.treat, st.ill, st.gThinkAt = nil, nil, nil, nil, nil, nil
    st.help, st.tend, st.tended = nil, nil, nil
    local trip = st.ord ~= nil and st.ord.trip or st.scout ~= nil and st.scout.lines == nil and st.scout.trip or nil
    st.pk, st.pd, st.pwait = nil, nil, nil
    st.turn, st.held, st.ease, st.lead, st.callAt = nil, nil, nil, nil, nil
    st.stride, st.formOff = nil, nil
    st.ord, st.guns, st.ordSaid = nil, nil, nil
    st.part, st.partNo, st.outTill, st.tiredAt, st.standSaid, st.rally = nil, nil, nil, nil, nil, nil
    st.scout, st.post, st.postOld, st.postBad, st.postAt, st.postSaw, st.postFlip, st.postFails, st.postGone = nil, nil, nil, nil, nil, nil, nil, nil, nil
    if trip ~= nil and rec.party ~= nil then HN.tryOnce("scout.parked", HN.Scout.parked, rec, st, trip) end
    st.feud, st.loot = nil, nil
    if Needs.asleep(rec) then Needs.wake(rec, Needs.now()) end
    Goals.pending[rec.id] = true
end

function Goals.pressing(rec, st, nowMin, x, y)
    local spent = Needs.level(rec, "fatigue") >= Goals.DEAD_TIRED
    local function worth(goal)
        if Needs.level(rec, goal.need) < 3 or goal.score(rec, st, nowMin, x, y) <= 0 then return false end
        return not spent or Places.known(rec, goal.kind, nowMin, x, y) ~= nil or goal.pocket(rec, st, nowMin, x, y) ~= nil
    end
    return worth(Goals.byName.drink) or worth(Goals.byName.eat)
end
Goals.LIE = 60

function Goals.sleepCheck(body, rec, st, g, obj, nowMin)
    local nowN = Needs.now()
    local f = Needs.value(rec, "fatigue", nowN)
    if f <= Goals.RESTED then
        if Goals.restedHook ~= nil then HN.tryOnce("goals.rested", Goals.restedHook, body, rec, st, nowMin) end
        return name(rec) .. " wakes up rested"
    end
    if Goals.pressing(rec, st, nowMin, body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y) then
        return name(rec) .. " wakes up too hungry or thirsty to sleep"
    end
    return false
end

function Goals.floorNow(rec, g)
    if g.name == "rest" then return g.beat == true or Ill.level(rec) >= 4 end
    return g.name == "sleep" and Needs.level(rec, "fatigue") >= Goals.DEAD_TIRED
end

function Goals.restCheck(body, rec, st, g, obj, nowMin)
    local lv = Ill.level(rec)
    if st.asleep then
        local text = Goals.sleepCheck(body, rec, st, g, obj, nowMin)
        if text == false then return false end
        if lv <= 0 or Goals.pressing(rec, st, nowMin, body:getX(), body:getY()) then return text end
        st.asleep = nil
        Needs.wake(rec, Needs.now())
        HN.log(text .. ", still " .. Moods.name("Sick", lv))
        return false
    end
    if lv <= 0 then return name(rec) .. " feels better and gets up" end
    if Goals.pressing(rec, st, nowMin, body:getX(), body:getY()) then return name(rec) .. " gets up, ill as they are: too hungry or thirsty" end
    if Needs.value(rec, "fatigue", Needs.now()) > Goals.TIRED_OUT then
        st.asleep = true
        Needs.sleep(rec, g.bed or 1, Needs.now())
        HN.log(name(rec) .. " falls asleep")
    end
    return false
end

function Goals.restScore(rec, st, nowMin, x, y)
    local lv = Ill.level(rec)
    local g = st ~= nil and st.goal or nil
    if g ~= nil and g.name == "rest" and g.lying ~= nil then
        return Goals.SCORES.rest[math.max(1, lv)] + (st.asleep and Goals.ASLEEP_KEEP or 0)
    end
    if lv <= 0 or (st ~= nil and st.asleep) then return 0 end
    if lv < 4 and rec.gNo ~= nil and rec.gNo.rest ~= nil and nowMin < rec.gNo.rest then return 0 end
    local s = Goals.SCORES.rest[lv]
    if s > Goals.LIE and Goals.pressing(rec, st, nowMin, x, y) then return Goals.LIE end
    if Places.known(rec, "bed", nowMin, x, y) ~= nil then return s + Goals.KNOWN end
    if lv == 1 then return 0 end
    return s
end

function Goals.floorStep(body, rec, st, g, now, nowMin, search, finish)
    if g.notBefore ~= nil and now < g.notBefore then return end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.nearHook(rec, st, body, Goals.SAFE_R)) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " is " .. (g.name == "rest" and "too ill to go on" or "dead on their feet") .. ", but won't lie down: a zombie is about")
        end
        return
    end
    if g.lying == nil then
        if not st.sleepHere and not Goals.floorNow(rec, g) then return search(body, rec, st, g, nowMin) end
        local x, y = body:getX(), body:getY()
        local ok = HN.tryOnce("goals.lie", function()
            place(body, x, y)
            body:setVariable(Goals.FLOOR_VAR, "down")
            return true
        end)
        if ok ~= true then return finish(rec, st, false, name(rec) .. " could not lie down") end
        g.lying = { body = body, rec = rec, st = st, x = x, y = y }
        g.floor, g.floorAt = true, now + Goals.SLEEP_CHECK_MS
        local feel = Moods.name("Sick", Ill.level(rec))
        if g.name == "rest" then
            g.bed = Needs.BED.floor
        else
            st.asleep, st.sleepHere = true, nil
            feel = Moods.name(Needs.MOODLE.fatigue, Needs.level(rec, "fatigue"))
            Needs.sleep(rec, Needs.BED.floor, Needs.now())
        end
        g.lieText = name(rec) .. " can't go on and lies down where they are, at " .. math.floor(x) .. "," .. math.floor(y) .. " (" .. feel .. ")"
        HN.log(g.lieText)
        return
    end
    if now < g.floorAt then return end
    g.floorAt = now + Goals.SLEEP_CHECK_MS
    local text = g.goal.use(body, rec, st, g, nil, nowMin)
    if text == false and g.name == "sleep" and Needs.value(rec, "fatigue", Needs.now()) < Goals.FLOOR_ENOUGH then
        text = name(rec) .. " has slept enough on the ground to go on"
    end
    if text == false then return end
    HN.log(text)
    finish(rec, st, true, text)
end

function Goals.sleepScore(rec, st, nowMin, x, y)
    local goal = Goals.byName.sleep
    if st ~= nil and st.goal ~= nil and st.goal.name == "rest" and st.goal.lying ~= nil then return 0 end
    local lv = Needs.level(rec, "fatigue")
    local s = Goals.SCORES.sleep[lv] or 0
    if lv == 1 and Goals.isNight() then s = Goals.NIGHT_DROWSY end
    if st ~= nil and st.asleep then return s + Goals.ASLEEP_KEEP end
    if s <= 0 or st ~= nil and st.upTill ~= nil and HN.now() < st.upTill then return 0 end
    if lv < Goals.DEAD_TIRED and rec.gNo ~= nil and rec.gNo.sleep ~= nil and nowMin < rec.gNo.sleep then return 0 end
    if s > Goals.LIE and Goals.pressing(rec, st, nowMin, x, y) then return Goals.LIE end
    if Places.known(rec, goal.kind, nowMin, x, y) ~= nil then s = s + Goals.KNOWN end
    return s
end

Goals.add({
    name = "sleep", kind = "bed", need = "fatigue", word = "bed", forWord = "a bed",
    found = function(word) return "a " .. word end,
    score = Goals.sleepScore,
    prepare = Goals.lieDown,
    use = Goals.sleepCheck,
    rank = Places.restRank,
    secure = Goals.chores,
    safeR = Goals.SAFE_R,
})

Goals.add({
    name = "rest", kind = "bed", word = "bed", forWord = "a bed to rest in",
    found = function(word) return "a " .. word end,
    why = function(rec) return Moods.name("Sick", Ill.level(rec)) end,
    score = Goals.restScore,
    prepare = Goals.lieDown,
    use = Goals.restCheck,
    rank = Places.restRank,
    secure = Goals.chores, words = Goals.REST_WORDS,
    safeR = Goals.SAFE_R,
    reach = function(rec) return Goals.REST_REACH[Ill.level(rec)] or Places.LOOK_R end,
})

local function wakeUp(rec, st)
    local g = st.goal
    if g ~= nil and g.lying ~= nil then
        Goals.stopUse(g)
    else
        st.asleep = nil
        Needs.wake(rec, Needs.now())
    end
end
Walk.wakeHook = function(body, rec, st) wakeUp(rec, st) end
function Goals.rouse(rec, st, now)
    if not st.asleep and not Needs.asleep(rec) then return false end
    wakeUp(rec, st)
    st.upTill = now + Goals.WAKE_STAY_MS
    Goals.pending[rec.id] = true
    return true
end

Sound.wakeHook = function(body, rec, st, now, felt, what)
    if felt > Goals.WAKE_FELT or what == Sound.WHAT_FAINT then return false end
    wakeUp(rec, st)
    if st.goal ~= nil then st.goal.notBefore = now + Goals.WAKE_STAY_MS end
    HN.log(name(rec) .. " wakes up at a noise")
    return true
end

Moods.listen(function(rec, kind, lv, old) Goals.pending[rec.id] = true end)

local newOrder = Sound.newOrder
Sound.newOrder = function(body, st)
    if not Goals.ordering then Goals.drop(st, "an order came") end
    return newOrder(body, st)
end

Flee.safeHook = function(body, rec, st, now, gx, gy, gz)
    local g = st.goal
    if g == nil then return nil end
    g.paused = true
    Goals.stopUse(g)
    if g.tx ~= nil and Flee.dangerOn(rec, st, Flee.worldMinutes(), g.tz, g.tx, g.ty, g.tx, g.ty, Flee.DANGER_R) ~= nil then
        local nowMin = Places.now()
        HN.log(name(rec) .. " feels safe, but won't go back where the zombies were for " .. forWord(g.goal))
        if g.goal.placeOf ~= nil then Goals.drop(st, "zombies were there") Goals.pending[rec.id] = true return true end
        if g.place ~= nil then Places.fail(g.place, nowMin) end
        g.place, g.obj, g.walking = nil, nil, false
        if g.b ~= nil then Places.markSearched(rec, g.b, g.goal.kind, nowMin) end
        g.stage = "look"
        g.look = Places.lookStart(body:getX(), body:getY(), math.floor(body:getZ()))
        return true
    end
    HN.log(name(rec) .. " feels safe and goes back to looking for " .. forWord(g.goal))
    return true
end

function Goals.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "goals test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "goals test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "goals test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local nowN = Needs.now()
    local nowMin = Places.now()
    local function scratch(thirst)
        return { id = "goalsTest", first = "Test", last = "Person", tr = {}, nd = { at = nowN, h = 0, t = thirst, f = 0 } }
    end
    local drink = Goals.byName.drink
    local eat = Goals.byName.eat
    step("not thirsty: carrying on wins; Slightly Thirsty: drink 35; Parched: 85; Hungry: eat 60", function()
        local function score(thirst)
            Needs.forget("goalsTest")
            return drink.score(scratch(thirst), {}, nowMin, 0, 0)
        end
        local sa, sb, sc = score(0), score(0.13), score(0.71)
        Needs.forget("goalsTest")
        local hungry = scratch(0)
        hungry.nd.h = 0.30
        local se = eat.score(hungry, {}, nowMin, 0, 0)
        Needs.forget("goalsTest")
        if sa ~= 0 or sb ~= 35 or sc ~= 85 or se ~= 60 then return sa .. ", " .. sb .. ", " .. sc .. ", " .. se end
        return true
    end)
    step("a known water place adds 10; resting after a failed search scores 0", function()
        Needs.forget("goalsTest")
        local a = scratch(0.13)
        Places.remember(a, "water", 5, 5, 0, 5, 6, nil, nowMin)
        local known = drink.score(a, {}, nowMin, 0, 0)
        a.gNo = { drink = nowMin + 30 }
        local resting = drink.score(a, {}, nowMin, 0, 0)
        Needs.forget("goalsTest")
        if known ~= 45 or resting ~= 0 then return known .. ", " .. resting end
        return true
    end)
    step("known places: 8 kept, oldest out; a failed one is left alone 2 hours", function()
        local a = scratch(0)
        for i = 1, 9 do Places.remember(a, "water", i, 0, 0, i, 1, nil, nowMin + i) end
        if #a.places ~= 8 or a.places[1].x ~= 2 then return #a.places .. " kept, first " .. tostring(a.places[1].x) end
        local p = Places.known(a, "water", nowMin + 10, 9, 0)
        Places.fail(p, nowMin + 10)
        local q = Places.known(a, "water", nowMin + 10, 9, 0)
        local back = Places.known(a, "water", nowMin + 10 + 121, 9, 0)
        if p == nil or q == p or back ~= p then return "fail did not hold for 2 hours" end
        return true
    end)
    step("the goal picker is hooked in: news, orders and feeling safe", function()
        local hooked = Flee.safeHook ~= nil and Sound.newOrder ~= newOrder
        if not hooked then return "a hook is missing" end
        local names = {}
        for i = 1, #Goals.list do names[#names + 1] = Goals.list[i].name end
        return true, #Goals.list .. " goal(s): " .. table.concat(names, ", ")
    end)
    step("food: rotten, frozen, raw meat, a closed can and drink with alcohol are left; the fill nearest their hunger is picked", function()
        local function food(t)
            local f = { cat = "Food", hung = -(t.fill or 0.2), off = t.off or 3 }
            local si = { isCantEat = function() return t.can == true end }
            for _, k in ipairs({ "rotten", "frozen", "poison", "spice", "alcohol", "raw", "cooked" }) do f[k] = t[k] == true end
            return {
                getCategory = function() return f.cat end, getHungChange = function() return f.hung end,
                isRotten = function() return f.rotten end, isFrozen = function() return f.frozen end,
                isPoison = function() return f.poison end, isSpice = function() return f.spice end,
                isAlcoholic = function() return f.alcohol end, isbDangerousUncooked = function() return f.raw end,
                isCooked = function() return f.cooked end, getScriptItem = function() return si end,
                getOffAgeMax = function() return f.off end,
            }
        end
        local bad = { food({ rotten = true }), food({ frozen = true }), food({ raw = true }), food({ can = true }),
                      food({ alcohol = true }), food({ fill = 0 }) }
        for i = 1, #bad do if Places.goodFood(bad[i]) then return "bad food " .. i .. " counted as good" end end
        if not Places.goodFood(food({ raw = true, cooked = true })) then return "cooked meat not counted as good" end
        local list = {
            { fill = 0.6, keeps = false }, { fill = 0.2, keeps = true }, { fill = 0.25, keeps = false },
        }
        local pick = Places.bestFood(list, 0.25)
        if pick ~= list[3] then return "picked the one filling " .. tostring(pick and pick.fill) end
        if Places.bestFood({ { fill = 0.25, keeps = true }, list[3] }, 0.25) ~= list[3] then return "food that keeps came first" end
        if Goals.eatMs(0.2) ~= Goals.EAT_MS or Goals.eatMs(0.5) ~= 2 * Goals.EAT_MS or Goals.eatMs(0.9) ~= 3 * Goals.EAT_MS then
            return "eating takes the wrong time"
        end
        return true
    end)
    step("sleep: Drowsy turns in only at night; Tired 70; asleep, only Very Hungry or Parched beats sleeping on", function()
        local realNight = Goals.isNight
        local night = false
        Goals.isNight = function() return night end
        local function score(f, asleep)
            Needs.forget("goalsTest")
            local a = scratch(0)
            a.nd.f = f
            local st2 = {}
            if asleep then st2.asleep = true end
            return Goals.sleepScore(a, st2, nowMin, 0, 0)
        end
        local day1 = score(0.62)
        night = true
        local night1 = score(0.62)
        local tired = score(0.71)
        local keep = score(0, true) + Goals.KEEP
        Goals.isNight = realNight
        Needs.forget("goalsTest")
        if day1 ~= 0 or night1 ~= Goals.NIGHT_DROWSY or tired ~= 70 then return day1 .. ", " .. night1 .. ", " .. tired end
        if not (keep > 65 and keep > 60 and keep < 80 and keep < 85) then return "asleep keeps " .. keep end
        return true
    end)
    step("the game answers where " .. Store.fullName(rec) .. " stands: building, rooms, water, cupboards", function()
        local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
        local cell = getCell()
        local sq = cell:getGridSquare(x, y, z)
        local def, b = Places.buildingOf(sq)
        local where = "outside"
        if def ~= nil then
            local rooms = Places.rooms(def, z, "water", x, y, rec)
            local names = {}
            for i = 1, #rooms do
                local nm = tostring(rooms[i].name)
                if not rooms[i].known then nm = nm .. " (not been in)" end
                names[#names + 1] = nm
            end
            where = "in building " .. tostring(b) .. ", rooms on this floor: " .. table.concat(names, ", ")
        end
        local found, looked, boxes = 0, 0, 0
        for dx = -4, 4 do
            for dy = -4, 4 do
                local s = cell:getGridSquare(x + dx, y + dy, z)
                if s ~= nil then
                    looked = looked + 1
                    if Places.onSquare(s, "water") ~= nil then found = found + 1 end
                    local objs = s:getObjects()
                    for i = 0, objs:size() - 1 do
                        local o = objs:get(i)
                        if o ~= nil and o:getContainerCount() > 0 then boxes = boxes + 1 end
                    end
                end
            end
        end
        return true, where .. "; " .. found .. " clean water place(s) and " .. boxes .. " container(s) in the " .. looked .. " squares round them"
    end)
    lines[#lines + 1] = "GOALS TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Goals
