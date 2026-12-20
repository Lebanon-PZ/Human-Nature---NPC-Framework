-- Human Nature: goals (v0.1.106, survival-plan.md stage 2, brain-review.md gap 1).
-- The goal picker: what a survivor does when nothing is chasing them. The first goal
-- is a drink of water; eating follows (v0.1.107). Later systems add theirs with
-- Goals.add (sleep, home, fight, follow, trade).
--
-- How it decides:
--  * Each goal gives a score from 0 to 100; "carry on" (stay put, or keep to an
--    order) is Goals.CARRY_ON. The highest wins. The goal already in hand gets
--    Goals.KEEP more, so they don't flip between two. A place they know for it gets
--    Goals.KNOWN more (easy, do it now).
--  * Drink, by the Thirst moodle: Slightly Thirsty 35, Thirsty 65, Parched 85, Dying
--    of Thirst 95 (Goals.SCORES). Every score is a function, so traits and
--    personality can change it later (baseline now, traits later).
--  * It thinks only on news: a moodle changing (Moods.listen), a goal ending, feeling
--    safe again, a body just built. Plus a safety net every Goals.THINK_MS of game
--    time per survivor. Thinking is a few table reads, no game calls.
--  * An order (a debug walk, a test) drops the goal in hand; they think again when
--    the order is done. A walk someone else gave is never taken over.
--
-- Danger first: fleeing, hiding, walking away from a noise are reflexes and win
-- (HN_Flee, HN_Sound). While one has them the goal is paused, not dropped. When they
-- feel safe again (Flee.safeHook, set here) the goal picks up where it was, unless
-- the place it was heading for is where the zombies were (Flee.dangerOn): then that
-- place is left alone for a while and they look elsewhere. No drinking with a zombie
-- they know of within Goals.DANGER_R tiles: they wait.
--
-- Drinking (survival-plan.md "Eating, drinking, sleeping", the game's own rule):
--  1. A clean water place they know (rec.places, HN_Places) within reach: go there.
--  2. Else, in a building: go through its rooms on their floor, bathroom and kitchen
--     first, looking at a few squares a second.
--  3. Else, outside or the building has none: the nearest building they have not
--     found empty (one ring of squares a second, out to 40 tiles), and go through it.
--     At most Goals.MAX_BUILDINGS buildings, then they rest Goals.REST_MIN game
--     minutes before trying again ("finds no water nearby").
--  4. At the sink: stand facing it for Goals.USE_MS, then drink as a player does
--     (ISTakeWaterAction): water needed = thirst x 2, as much as the sink has, taken
--     from it (IsoObject.useFluid, which knows mains water and rain-fed pipes), and
--     thirst falls by half of what they drank. The sound is the player's
--     ("DrinkingFromTap"). No new animation: they stand at the sink.
--     v0.1.109: that sound loops until it is stopped (vanilla's ISTakeWaterAction
--     stops it with stopOrTriggerSound when the drink ends), so Goals.stopUse stops it
--     on every way out of standing at the sink: done, a zombie near, the sink gone,
--     paused for a fright, an order, or a better goal.
--
-- Session state: st.goal (the goal in hand), st.gThinkAt, st.gLast (the last goal's
-- end, for the tests). Saved: rec.places, rec.searched (HN_Places) and rec.gNo (a
-- goal resting after a search found nothing, until a game minute).
--
-- Call rate: Goals.step is the "goals.step" job, once a game second per survivor
-- with a body, staggered with the others (HN_Runtime). With no goal and no news it
-- is a few compares. Searching costs what HN_Places says, only while searching.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"
local Chase = require "HumanNature/HN_Chase"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Places = require "HumanNature/HN_Places"

local Goals = {}
HN.Goals = Goals

Goals.CARRY_ON = 10        -- the score of doing nothing new
Goals.KEEP = 15            -- the goal in hand gets this much more
Goals.KNOWN = 10           -- a place they know for it: this much more
Goals.THINK_MS = 600000    -- safety net: think every 10 game minutes anyway
Goals.ARRIVE = 1.6         -- tiles from the end of a walk that count as there
Goals.DANGER_R = 10        -- no drinking with a zombie known this near
Goals.MAX_BUILDINGS = 3    -- buildings gone through in one search
Goals.REST_MIN = 60        -- after a search that found nothing: game minutes before the next
Goals.USE_MS = { drink = 5000 } -- standing at the sink this long (game time)

-- Score by moodle level (1 to 4).
Goals.SCORES = { drink = { 35, 65, 85, 95 } }

Goals.list = {}            -- goals in the order added
Goals.byName = {}
Goals.pending = {}         -- record id -> true: news, think next pass
Goals.ordering = false     -- true while a goal gives its own walk order

function Goals.reset()
    Goals.pending = {}
    Goals.ordering = false
end

-- A goal: { name, kind = what HN_Places looks for, need = the need it answers,
-- word = "water", score = fn(rec, st, nowMin, x, y), use = fn(body, rec, st, g, obj, nowMin) }.
function Goals.add(goal)
    if Goals.byName[goal.name] == nil then Goals.list[#Goals.list + 1] = goal end
    Goals.byName[goal.name] = goal
end

function Goals.news(id) Goals.pending[id] = true end

local function name(rec) return Store.fullName(rec) end

-- A reflex has them: the goal waits.
function Goals.busy(st)
    return st.fleeing == true or st.shelter ~= nil or st.hAway ~= nil or st.hWaitAt ~= nil
end

-- A zombie they know of within Goals.DANGER_R tiles.
function Goals.zombieNear(st, now, x, y)
    local k = st.zk
    if k == nil then return false end
    local r2 = Goals.DANGER_R * Goals.DANGER_R
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS and HN.dist2(x, y, k.x[s], k.y[s]) <= r2 then return true end
    end
    return false
end

-- The usual score of a need goal: by moodle level, nothing while resting after a
-- search that found nothing, more with a place they know.
function Goals.needScore(goal, rec, nowMin, x, y)
    local lv = Needs.level(rec, goal.need)
    local s = (Goals.SCORES[goal.name] or {})[lv] or 0
    if s <= 0 then return 0 end
    if rec.gNo ~= nil and rec.gNo[goal.name] ~= nil and nowMin < rec.gNo[goal.name] then return 0 end
    if Places.known(rec, goal.kind, nowMin, x, y) ~= nil then s = s + Goals.KNOWN end
    return s
end

---------------------------------------------------------------------------
-- Walking for a goal
---------------------------------------------------------------------------

local function near(body, x, y, z)
    return math.floor(body:getZ()) == z and HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) <= Goals.ARRIVE * Goals.ARRIVE
end

-- Walk to (x, y, z) for the goal. Already there: nothing to walk.
local function walk(body, rec, st, g, x, y, z)
    g.tx, g.ty, g.tz, g.paused = x, y, z, false
    if near(body, x, y, z) then
        g.walking = false
        return true
    end
    g.walking = true
    Goals.ordering = true
    Sound.newOrder(body, st) -- (whatever they were going back to is forgotten)
    Goals.ordering = false
    Walk.go(body, rec, st, x, y, z, nil, nil, "goal")
    return false
end

-- Stop standing at the thing: no use under way, and its sound (it loops) stopped.
-- Once per way out of the "use" stage; a goal that never started a sound costs one
-- nil check.
function Goals.stopUse(g)
    if g == nil then return end
    g.useAt = nil
    local id, body = g.soundId, g.soundBody
    g.soundId, g.soundBody = nil, nil
    if id ~= nil and body ~= nil then
        HN.tryOnce("goals.soundStop", function() body:getEmitter():stopOrTriggerSound(id) end)
    end
end

local function finish(rec, st, ok, text)
    local g = st.goal
    Goals.stopUse(g)
    st.goal = nil
    st.gLast = { name = g and g.name, ok = ok, text = text, at = HN.now() }
    Goals.pending[rec.id] = true
end

local function giveUp(rec, st, g, nowMin)
    rec.gNo = rec.gNo or {}
    rec.gNo[g.name] = nowMin + Goals.REST_MIN
    local text = name(rec) .. " finds no " .. g.goal.word .. " nearby; will look again in an hour"
    HN.log(text)
    finish(rec, st, false, text)
end

local arrived, nextRoom, search

-- Set off for room g.ri of the building being searched (or the next one that can be
-- walked to).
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
        g.ri = g.ri + 1
    end
end

-- The rooms of building def (id b) on floor z, then the first of them.
local function searchBuilding(body, rec, st, g, def, b, nowMin)
    g.def, g.b, g.z = def, b, math.floor(body:getZ())
    g.rooms = Places.rooms(def, g.z, g.goal.kind, body:getX(), body:getY())
    g.ri = 1
    g.buildings = (g.buildings or 0) + 1
    return goRoom(body, rec, st, g, nowMin)
end

-- Done with a room (or with the building: allDone).
nextRoom = function(body, rec, st, g, nowMin, allDone)
    if not allDone then
        g.ri = g.ri + 1
        if g.rooms[g.ri] ~= nil then return goRoom(body, rec, st, g, nowMin) end
    end
    Places.markSearched(rec, g.b, g.goal.kind, nowMin)
    HN.log(name(rec) .. " finds no " .. g.goal.word .. " in this building")
    if g.buildings >= Goals.MAX_BUILDINGS then return giveUp(rec, st, g, nowMin) end
    g.stage = "look"
    g.look = Places.lookStart(body:getX(), body:getY(), math.floor(body:getZ()))
end

-- Where to look first: a known place, the building they are in, or the nearest.
search = function(body, rec, st, g, nowMin)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local p = Places.known(rec, g.goal.kind, nowMin, x, y)
    if p ~= nil then
        g.stage, g.place, g.obj = "go", p, nil
        HN.log(name(rec) .. " goes to the " .. g.goal.word .. " they know at " .. p.x .. "," .. p.y)
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then return arrived(body, rec, st, g, nowMin) end
        return
    end
    local def, b = Places.buildingOf(getCell():getGridSquare(math.floor(x), math.floor(y), z))
    if def ~= nil and not Places.searched(rec, b, g.goal.kind, nowMin) then
        return searchBuilding(body, rec, st, g, def, b, nowMin)
    end
    g.stage = "look"
    g.look = Places.lookStart(x, y, z)
end

-- At the end of a walk.
arrived = function(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "room" then
        g.stage = "scan"
        g.scan = Places.scanStart(g.room, g.z)
        HN.log(name(rec) .. " looks through the " .. tostring(g.room.name or "room") .. " for " .. g.goal.word)
    elseif g.stage == "go" then
        g.stage, g.useAt = "use", nil
    end
end

-- A walk that ended short of where it was going (the walk gave up).
local function walkFailed(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "room" then
        HN.log(name(rec) .. " can't get into the " .. tostring(g.room.name or "room"))
        return nextRoom(body, rec, st, g, nowMin)
    end
    if g.place ~= nil then Places.fail(g.place, nowMin) end
    HN.log(name(rec) .. " can't get to the " .. g.goal.word .. " at " .. tostring(g.place and g.place.x) .. "," .. tostring(g.place and g.place.y))
    g.place, g.obj = nil, nil
    return search(body, rec, st, g, nowMin)
end

-- The thing at a known place, read again (the object is not kept across sessions).
local function thingAt(g)
    if g.obj ~= nil then return g.obj end
    local p = g.place
    return Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), g.goal.kind)
end

-- Standing at the place: wait out any zombie near, face it, then use it.
local function useStep(body, rec, st, g, now, nowMin)
    local p = g.place
    if Goals.zombieNear(st, now, body:getX(), body:getY()) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " waits: a zombie is too near to " .. g.name)
        end
        return
    end
    local obj = thingAt(g)
    if obj == nil then
        Goals.stopUse(g)
        HN.log(name(rec) .. " finds no " .. g.goal.word .. " any more at " .. p.x .. "," .. p.y)
        Places.forget(rec, p)
        g.place = nil
        return search(body, rec, st, g, nowMin)
    end
    if g.useAt == nil then
        g.useAt = now + (Goals.USE_MS[g.name] or 5000)
        HN.tryOnce("goals.face", function() body:faceLocationF(p.x + 0.5, p.y + 0.5) end)
        if g.goal.sound ~= nil then
            local id = HN.tryOnce("goals.sound", function() return body:getEmitter():playSound(g.goal.sound) end)
            if id ~= nil then g.soundId, g.soundBody = id, body end
        end
        return
    end
    if now < g.useAt then return end
    local text = g.goal.use(body, rec, st, g, obj, nowMin)
    if text == nil then
        -- it could not be used after all (dry): leave it alone and look again
        Places.fail(p, nowMin)
        Goals.stopUse(g)
        g.place, g.obj = nil, nil
        return search(body, rec, st, g, nowMin)
    end
    HN.log(text)
    finish(rec, st, true, text)
end

-- One pass of the goal in hand.
local function run(body, rec, st, g, now)
    local nowMin = Places.now()
    if g.walking then
        if rec.goalX == nil then
            if near(body, g.tx, g.ty, g.tz) then return arrived(body, rec, st, g, nowMin) end
            if g.paused then return walk(body, rec, st, g, g.tx, g.ty, g.tz) and arrived(body, rec, st, g, nowMin) end
            return walkFailed(body, rec, st, g, nowMin)
        end
        if rec.goalX ~= g.tx or rec.goalY ~= g.ty or rec.goalZ ~= g.tz then
            if g.paused then return walk(body, rec, st, g, g.tx, g.ty, g.tz) and arrived(body, rec, st, g, nowMin) end
            -- someone else's walk (it was not an order: those drop the goal): let it be
            return
        end
        g.paused = false
        return
    end
    if g.stage == "scan" then
        local obj, fx, fy = Places.scanStep(g.scan, g.goal.kind)
        if obj == "done" then return nextRoom(body, rec, st, g, nowMin) end
        if obj ~= nil then
            local sx, sy = Places.standBeside(fx, fy, g.z, body:getX(), body:getY())
            if sx == nil then return end -- nowhere to stand: keep looking
            local p = Places.remember(rec, g.goal.kind, fx, fy, g.z, sx, sy, g.b, nowMin)
            g.stage, g.place, g.obj = "go", p, obj
            HN.log(name(rec) .. " finds a " .. Places.word(obj, g.goal.word) .. " at " .. fx .. "," .. fy)
            if walk(body, rec, st, g, sx, sy, g.z) then arrived(body, rec, st, g, nowMin) end
        end
        return
    end
    if g.stage == "look" then
        local wnow = Flee.worldMinutes()
        local function risky(x, y) return Flee.dangerOn(rec, st, wnow, g.look.z, x, y, x, y, Flee.DANGER_R) ~= nil end
        local sq = Places.lookStep(g.look, rec, g.goal.kind, nowMin, risky)
        if sq == "none" then return giveUp(rec, st, g, nowMin) end
        if sq ~= nil then
            local def, b = Places.buildingOf(sq)
            HN.log(name(rec) .. " heads for the building at " .. sq:getX() .. "," .. sq:getY() .. " to look for " .. g.goal.word)
            g.z = math.floor(body:getZ())
            g.def, g.b = def, b
            g.rooms = Places.rooms(def, g.z, g.goal.kind, sq:getX(), sq:getY())
            g.ri = 1
            g.buildings = (g.buildings or 0) + 1
            return goRoom(body, rec, st, g, nowMin)
        end
        return
    end
    if g.stage == "use" then return useStep(body, rec, st, g, now, nowMin) end
end

-- Drop the goal in hand (an order, or a better goal).
function Goals.drop(st, why)
    if st == nil or st.goal == nil then return end
    st.gLast = { name = st.goal.name, ok = false, text = why, at = HN.now() }
    Goals.stopUse(st.goal)
    st.goal = nil
end

local function start(body, rec, st, now, goal)
    local g = { name = goal.name, goal = goal, buildings = 0 }
    st.goal = g
    local lv = Needs.level(rec, goal.need)
    HN.log(name(rec) .. " goes looking for " .. goal.word .. " (" .. Moods.name(Needs.MOODLE[goal.need], lv) .. ")")
    search(body, rec, st, g, Places.now())
end

-- What now? The highest score wins over carrying on.
function Goals.think(body, rec, st, now)
    local nowMin = Places.now()
    local x, y = body:getX(), body:getY()
    local g = st.goal
    local best, bestScore = nil, Goals.CARRY_ON
    for i = 1, #Goals.list do
        local goal = Goals.list[i]
        local s = HN.tryOnce("goals.score." .. goal.name, goal.score, rec, st, nowMin, x, y) or 0
        if g ~= nil and g.name == goal.name then s = s + Goals.KEEP end
        if s > bestScore then best, bestScore = goal, s end
    end
    if best == nil then
        if g ~= nil then
            HN.log(name(rec) .. " stops looking for " .. g.goal.word)
            Goals.drop(st, "no longer needed")
        end
        return
    end
    if g ~= nil and g.name == best.name then return end
    if g ~= nil then Goals.drop(st, "something else came first") end
    start(body, rec, st, now, best)
end

-- The "goals.step" job: once a game second per survivor with a body.
function Goals.step(body, rec, st, now)
    if Chase.holds(body) then return end
    local g = st.goal
    if Goals.busy(st) then
        if g ~= nil then g.paused = true; Goals.stopUse(g) end
        return
    end
    if g == nil and rec.goalX ~= nil then
        Goals.pending[rec.id] = true -- walking on an order: think when it is done
        return
    end
    if Goals.pending[rec.id] or st.gThinkAt == nil or now >= st.gThinkAt then
        Goals.pending[rec.id] = nil
        st.gThinkAt = now + Goals.THINK_MS
        Goals.think(body, rec, st, now)
        g = st.goal
    end
    if g ~= nil then run(body, rec, st, g, now) end
end

---------------------------------------------------------------------------
-- Drinking
---------------------------------------------------------------------------

-- Drink at a water object as a player does: thirst x 2 of water, as much as there is.
-- Returns the console line, or nil when there was no water after all.
function Goals.drinkAt(body, rec, obj, word)
    if not Places.isWater(obj) then return nil end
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
    return name(rec) .. " drinks at the " .. word .. " (thirst " .. HN.round(thirst * 100) .. " to " .. HN.round(after * 100) .. ")"
end

Goals.add({
    name = "drink", kind = "water", need = "thirst", word = "water", sound = "DrinkingFromTap",
    score = function(rec, st, nowMin, x, y) return Goals.needScore(Goals.byName.drink, rec, nowMin, x, y) end,
    use = function(body, rec, st, g, obj, nowMin) return Goals.drinkAt(body, rec, obj, Places.word(obj, "tap")) end,
})

---------------------------------------------------------------------------
-- Hooks into the reflexes and the news
---------------------------------------------------------------------------

-- A moodle got worse (or better): think.
Moods.listen(function(rec, kind, lv, old) Goals.pending[rec.id] = true end)

-- An order drops the goal (a goal's own walk does not).
local newOrder = Sound.newOrder
Sound.newOrder = function(body, st)
    if not Goals.ordering then Goals.drop(st, "an order came") end
    return newOrder(body, st)
end

-- Feeling safe again: the goal in hand takes over from "go back to what they were
-- doing" (brain-review.md gap 1). The place it was heading for, if that is where the
-- zombies were, is left alone for a while and they look elsewhere.
Flee.safeHook = function(body, rec, st, now, gx, gy, gz)
    local g = st.goal
    if g == nil then return nil end
    g.paused = true
    Goals.stopUse(g)
    if g.tx ~= nil and Flee.dangerOn(rec, st, Flee.worldMinutes(), g.tz, g.tx, g.ty, g.tx, g.ty, Flee.DANGER_R) ~= nil then
        local nowMin = Places.now()
        HN.log(name(rec) .. " feels safe, but won't go back where the zombies were for " .. g.goal.word)
        if g.place ~= nil then Places.fail(g.place, nowMin) end
        g.place, g.obj, g.walking = nil, nil, false
        if g.b ~= nil then Places.markSearched(rec, g.b, g.goal.kind, nowMin) end
        g.stage = "look"
        g.look = Places.lookStart(body:getX(), body:getY(), math.floor(body:getZ()))
        return true
    end
    HN.log(name(rec) .. " feels safe and goes back to looking for " .. g.goal.word)
    return true
end

---------------------------------------------------------------------------
-- One-click self-test (on command only; "Run all checks"). Scratch records: the
-- real survivor is not changed. Returns lines; the last is the summary.
---------------------------------------------------------------------------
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
    step("not thirsty: carrying on wins; Slightly Thirsty: drink 35; Parched: 85", function()
        local function score(thirst)
            Needs.forget("goalsTest") -- (the moodle levels are kept by id: a fresh look each time)
            return drink.score(scratch(thirst), {}, nowMin, 0, 0)
        end
        local sa, sb, sc = score(0), score(0.13), score(0.71)
        Needs.forget("goalsTest")
        if sa ~= 0 or sb ~= 35 or sc ~= 85 then return sa .. ", " .. sb .. ", " .. sc end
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
        return true, #Goals.list .. " goal(s): " .. Goals.list[1].name
    end)
    step("the game answers where " .. Store.fullName(rec) .. " stands: building, rooms, water", function()
        local x, y, z = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
        local cell = getCell()
        local sq = cell:getGridSquare(x, y, z)
        local def, b = Places.buildingOf(sq)
        local where = "outside"
        if def ~= nil then
            local rooms = Places.rooms(def, z, "water", x, y)
            local names = {}
            for i = 1, #rooms do names[#names + 1] = tostring(rooms[i].name) end
            where = "in building " .. tostring(b) .. ", rooms on this floor: " .. table.concat(names, ", ")
        end
        local found, looked = 0, 0
        for dx = -4, 4 do
            for dy = -4, 4 do
                local s = cell:getGridSquare(x + dx, y + dy, z)
                if s ~= nil then
                    looked = looked + 1
                    if Places.onSquare(s, "water") ~= nil then found = found + 1 end
                end
            end
        end
        return true, where .. "; " .. found .. " clean water place(s) in the " .. looked .. " squares round them"
    end)
    lines[#lines + 1] = "GOALS TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Goals
