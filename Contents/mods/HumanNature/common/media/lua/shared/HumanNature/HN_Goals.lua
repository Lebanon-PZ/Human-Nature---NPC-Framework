-- Human Nature: goals (v0.1.106, survival-plan.md stage 2, brain-review.md gap 1).
-- The goal picker: what a survivor does when nothing is chasing them. The first goal
-- is a drink of water; eating from cupboards and fridges came in v0.1.110 (stage 3).
-- Later systems add theirs with Goals.add (sleep, home, fight, follow, trade).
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
--    safe again, a body just built. Plus a safety net every Goals.THINK_MIN game
--    minutes per survivor (v0.2.104: it was four game hours by mistake: HN.now() runs
--    with play, not with the clock on the wall), which is also when an hour's rest after
--    a search is over, or dusk has come. Thinking is a few table reads, no game calls.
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
--  2. Else, in a building: go through its rooms on their floor, looking at a few
--     squares a second. Bathroom and kitchen first among the rooms they have been
--     in; rooms they have not been in, nearest first (v0.1.111: they know a room's
--     name only once they have stood in it, HN_Places). v0.1.112: or seen it: as a
--     search starts they look round, and while it goes on they glance ahead once a
--     second (Know.seeRooms, their view cone and sight lines); a kitchen they see
--     through a doorway is known, and if it suits better than the room they are
--     heading for or going through, they go there instead ("sees a kitchen").
--     After each room the next is picked again from where they stand.
--  3. Else, outside or the building has none: the nearest building they have not
--     found empty (one ring of squares a second, out to 40 tiles), and go through it.
--     At most Goals.MAX_BUILDINGS buildings, then they rest Goals.REST_MIN game
--     minutes before trying again ("finds no water nearby").
--  4. At the sink: stand facing it for Goals.USE_MS, then drink as a player does
--     (ISTakeWaterAction): water needed = thirst x 2, as much as the sink has, taken
--     from it (IsoObject.useFluid, which knows mains water and rain-fed pipes), and
--     thirst falls by half of what they drank. The sound is the player's
--     ("DrinkingFromTap"), and since v0.2.94 the move too (HN_Meal).
--     v0.1.109: that sound loops until it is stopped (vanilla's ISTakeWaterAction
--     stops it with stopOrTriggerSound when the drink ends), so Goals.stopUse stops it
--     on every way out of standing at the sink: done, a zombie near, the sink gone,
--     paused for a fright, an order, or a better goal.
--
-- Eating (v0.1.110, survival-plan.md stage 3; the same search, food rooms first:
-- kitchen, pantry, storage, dining, living room). Eat scores by the Hunger moodle:
-- Peckish 30, Hungry 60, Very Hungry 80, Starving 92. At the cupboard or fridge they
-- pick one item (Places.bestFood: the fill nearest their hunger, food that goes off
-- first), stand facing it as long as the game's eating takes (ISEatFoodAction: one
-- eating loop, two from a fill of 30, three from 80; Goals.EAT_MS a loop) with the
-- item's own eating sound (getCustomEatSound, else "Eating", played again while they
-- eat, as the game does), then the item is taken out of the container for good and
-- their hunger falls by its fill (and thirst by its thirst change: soup, fruit). The
-- whole item, one at a time: still hungry, they eat again. Food in a player's own
-- building is left alone (survival-plan.md call 4).
--
-- Sleeping (v0.1.114, survival-plan.md stage 6; the same search, bedrooms first).
-- Sleep scores by the Tired moodle as on paper (HN_Paper): Drowsy 0 by day and 55 at
-- night (Goals.NIGHT_FROM to Goals.NIGHT_TO), Tired 70, Very Tired 90, Ridiculously
-- Tired 97. At the bed they lie down on it (Goals.lieDown: the body is put on the
-- middle of the bed's two squares, along it, with the player's own sleeping pose,
-- Bob_Asleep, rule file idle/HN_HumanSleep.xml, switched on by Goals.SLEEP_VAR) and
-- rest at a sleeping player's pace for that bed (Needs.sleep, Needs.BED by the
-- bed's BedType). Asleep (st.asleep):
--  * their eyes are shut: no seeing zombies (HN_Flee) or players (HN_Sense); a zombie
--    felt right beside them still counts;
--  * a sound felt within Goals.WAKE_FELT tiles wakes them (Sound.wakeHook; a faint
--    one, "something, somewhere", never does), and they
--    then react to it as anyone would; they stay up Goals.WAKE_STAY_MS before
--    lying down again;
--  * a zombie they know of near, a fright, your order, or a more pressing need
--    (Very Hungry or Parched: Goals.ASLEEP_KEEP keeps lesser needs from waking them)
--    gets them up (Goals.stopUse, like any other way out of using a thing);
--  * once a game minute they check: rested (tiredness Goals.RESTED or less) or too
--    hungry or thirsty: they wake and get up ("wakes up rested").
-- Getting up puts them back on the square they lay down from.
-- v0.1.115 (Joe's sleep test): the game's "bed" flag is also on couches, chairs,
-- tents and sleeping bags, each with its own BedType (badChair, averageChair ...; the
-- game's sleep sum treats any it doesn't name as an ordinary bed). A chair is a
-- fallback: they go on looking through the building for a real bed
-- and settle for the chair only if there is none. (v0.2.96: Places.restRank says what is
-- a bed, a couch, a chair, and what nobody sleeps on: a toilet, a stool, a table.) In a chair they sleep sitting
-- (Bob_SatChair, Goals.SIT_VAR, idle/HN_HumanSleepSit.xml); on anything else, lying.
-- Before lying down they make the room safe (Joe: "sleeping should be a safety
-- check thing ... they shut blinds if they need, and turn off lights to avoid
-- detection"): no sleep with a zombie known within Goals.SAFE_R tiles; then, one
-- thing a second, walking to each: the room's open doors and windows shut (doors
-- with the walking's own Walk.closeDoor, windows with ToggleWindow as for opening
-- them), its curtains drawn (IsoCurtain:ToggleDoor, as the game's own
-- ISOpenCloseCurtain), its lights off (IsoLightSwitch:toggle, as ISToggleLightAction).
-- Goals.chores lists them once per lying down (the room's squares and its south and
-- east edge). The rest of the house, and locking up, come with a home (stage 7).
-- v0.1.118 (Joe: "it doesnt have to shut every window and make sure things are always
-- perfect, lights matter more for the house, and windows for the rooms, but even
-- then, traits and the actual situation later will dictate"): the room they sleep in
-- gets its door, windows, curtains and light seen to; the rest of the house only its
-- lights, only at night (a lit window shows from the street; by day it doesn't), the
-- Goals.HOUSE_LIGHTS nearest. At most Goals.MAX_CHORES things, nearest first. A
-- thing they can't get to is skipped, and after Goals.SECURE_MS they leave the rest
-- and lie down. Goals.choreHook (nil today, one compare) is where traits and the
-- situation will decide what a person bothers with.
--
-- (v0.2.91, living-plan.md L2) Dead tired (Ridiculously Tired): they still go to a bed
-- they know, and look through the building they are in, but they set out for no other
-- house. With no bed there they lie down where they stand, once no zombie they know of is
-- within Goals.SAFE_R (Goals.floorStep), and rest at the game's pace for the floor
-- (Needs.BED.floor, 0.6 of a bed). Asleep there they wake as in a bed (a noise, a
-- zombie, hunger), or once they are no longer even Drowsy-tired (Goals.FLOOR_ENOUGH):
-- then a real bed is worth looking for. An hour's rest after a search that found
-- nothing does not hold for someone this tired.
--
-- (v0.2.92, living-plan.md L3) Their own pockets first (HN_Pack). A goal with a "pocket"
-- function asks it before any search: what they carry that answers the need. If there is
-- something they stand where they are and eat or drink it (Goals.pocketStep), and no
-- walk is made; an hour's rest after a search that found nothing does not hold then. A
-- goal with an "after" function goes on standing at the place once the need is met and
-- does one more thing at a time there (Goals.packStep): food taken along, a bottle
-- filled. A fright ends that; so does being moved.
--
-- (v0.2.94, Joe's test) Shown: eating, drinking, filling and opening a can have the
-- player's own moves (HN_Meal); a goal's "show" and "pocketShow" say which. On the ground
-- they sit down, lie over and sleep on their side (Goals.FLOOR_VAR): the bed's pose lies
-- 0.4 up, at the height of a mattress. Beds that lie on the ground (Places.lowBed: a
-- sleeping bag, a tent, a mat) use the ground's moves too.
--
-- (v0.2.97, living-plan.md L4) Stocking up (HN_Stock) is a goal of its own kind: no need
-- of now ("why" says the reason), "direct" (at a cupboard they take what they want and go
-- on through the house), "enough" (when to stop), "reach" (how far to the next house),
-- "keep", "squares" and "restMin" in place of the numbers of the others.
--
-- (v0.2.102, living-plan.md L7) Bad water and bad food (HN_Ill): somebody Parched or
-- starving notes what they come across (raw or rotten food, a rain barrel; outside, a river
-- or a puddle) as they note a chair when they want a bed, and looks on. They settle for it
-- when the search is over with nothing better, or at once when it can't wait (Dying of
-- Thirst). A goal's rank says what is bad (1), its cantWait when it can't. Being ill is a
-- goal, "rest": Goals.SCORES.rest by the Sick moodle. The bed is found, the room made safe
-- and lain down in as for sleep, but they lie awake until they are tired (Goals.TIRED_OUT).
-- No bed near, or a Fever: on the ground. Up again when it has passed.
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
local Know = require "HumanNature/HN_Know"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal" -- (v0.2.94: the moves)
local Ill = require "HumanNature/HN_Ill" -- (v0.2.102: being ill)

local Goals = {}
HN.Goals = Goals

Goals.CARRY_ON = 10        -- the score of doing nothing new
Goals.KEEP = 15            -- the goal in hand gets this much more
Goals.KNOWN = 10           -- a place they know for it: this much more
Goals.THINK_MIN = 10       -- safety net: think every 10 game minutes anyway
Goals.ARRIVE = 1.6         -- tiles from the end of a walk that count as there
Goals.DANGER_R = 10        -- no drinking with a zombie known this near
Goals.MAX_BUILDINGS = 3    -- buildings gone through in one search
Goals.REST_MIN = 60        -- after a search that found nothing: game minutes before the next
Goals.USE_MS = { drink = 5000 } -- standing at the sink this long (game time)
Goals.EAT_MS = 232 / 48 * 1000 -- one eating loop (the game's 232 action ticks, 48 a second)
Goals.SLEEP_VAR = "HNSleep" -- animation variable: true = lying asleep (idle/HN_HumanSleep.xml)
Goals.SIT_VAR = "HNSleepSit" -- (v0.1.115) true = asleep sitting in a chair (idle/HN_HumanSleepSit.xml)
Goals.FLOOR_VAR = "HNSleepFloor" -- (v0.2.94) asleep on the ground: "down", "lie", "sleep" (idle/HN_HumanGround*.xml; each hands on to the next)
Goals.REACH = 0.78         -- (v0.2.95) at a sink or a cupboard they stand this far from the middle of it (its tile ends at 0.5, a body is 0.3 wide)
Goals.REACH_OK = 0.12      -- this near to that spot will do
Goals.STEP_MS = 4000       -- the last step takes this long at most
Goals.LOOK_MS = 3000       -- (v0.2.95) a zombie seen or heard while at the tap: they look up this long
Goals.SAFE_R = 20          -- (v0.1.115) no going to sleep with a zombie known this near
Goals.HOUSE_LIGHTS = 4     -- (v0.1.118) lights in the rest of the house switched off, at night, at most
Goals.MAX_CHORES = 8       -- (v0.1.118) things seen to before sleeping, at most
Goals.SECURE_MS = 90000    -- (v0.1.118) seeing to things takes at most this long (game time), then they lie down
Goals.choreHook = nil      -- (v0.1.118) fn(rec, st, chore) -> false to leave it; traits and the situation, later
Goals.SLEEP_CHECK_MS = 60000 -- asleep: rested or too hungry? once a minute of play (24 game minutes with one-hour days)
Goals.DEAD_TIRED = 4       -- (v0.2.91) from this level of tiredness they sleep where they are
Goals.FLOOR_ENOUGH = 0.6   -- (v0.2.91) asleep on the floor: up again once tiredness is under this (the Drowsy line)
Goals.RESTED = 0.01        -- asleep: tiredness this low = rested (as on paper)
Goals.WAKE_FELT = 10       -- asleep: a sound felt this near wakes them
Goals.WAKE_STAY_MS = 120000 -- woken by a sound: up this long before lying down again
Goals.ASLEEP_KEEP = 60     -- asleep: sleep scores this much more (only Very Hungry and worse wake them)
Goals.NIGHT_FROM = 21      -- night, for turning in Drowsy (as HN_Paper) ...
Goals.NIGHT_TO = 6         -- ... until this hour
Goals.NIGHT_DROWSY = 55    -- Drowsy at night

-- Score by moodle level (1 to 4).
Goals.SCORES = { drink = { 35, 65, 85, 95 }, eat = { 30, 60, 80, 92 }, sleep = { 0, 70, 90, 97 },
    rest = { 18, 45, 72, 88 } } -- (v0.2.102: by the Sick moodle; Queasy only with a bed they know)
Goals.FAMISHED = 0.9       -- (v0.2.102) this hungry they eat the raw meat in front of them
Goals.TIRED_OUT = 0.3      -- (v0.2.102) lying down ill: asleep once they are this tired
Goals.REST_REACH = { 40, 40, 20, 8 } -- (v0.2.102) how far the next house may be, by the Sick moodle
Goals.REST_WORDS = { before = " before lying down", wait = " won't lie down yet: a zombie is about", rest = " leaves the rest and lies down" }

Goals.list = {}            -- goals in the order added
Goals.byName = {}
Goals.pending = {}         -- record id -> true: news, think next pass
Goals.ordering = false     -- true while a goal gives its own walk order

-- (v0.2.99) set by HN_Home
Goals.nearHook = function(rec, st, body, r) return r end -- how near a zombie keeps them up
Goals.enterHook = nil  -- fn(rec, building id, x, y, z): they start going through a house
Goals.houseHook = nil  -- fn(body, rec, st, g, nowMin): they have been through it; true: the goal is done
Goals.inUseHook = nil  -- (v0.2.106) fn(rec, st, building id): somebody else is going through it, as far as they know (HN_Meet)
Goals.ateHook = nil    -- (v0.2.100) fn(rec, obj): they ate or took something out of this (HN_Larder)
Goals.bedHook = nil    -- (v0.2.115) fn(rec, x, y, z) -> who is lying in it, or nil (HN_House)
Goals.livedHook = nil  -- (v0.2.114) fn(rec, st, building id): it is somebody's home, and not for them to search (HN_Feud)
Goals.toldHook = nil   -- (v0.2.118) fn(rec, place, so): a place somebody told them of: was it so? (HN_Word)
Goals.tookHook = nil   -- (v0.2.114) fn(rec, building id, what): they took something there
Goals.mayHook = nil    -- (v0.2.113) fn(rec, st, goal) -> false: not now (somebody with others does not go off home, HN_Party)
Goals.restedHook = nil -- fn(body, rec, st, nowMin): they woke up rested

-- How long a game minute lasts on the mod's clock (HN.now), in ms: 2500 with one-hour days.
function Goals.minuteMs()
    local mpd = getGameTime():getMinutesPerDay()
    if type(mpd) ~= "number" or mpd <= 0 then mpd = 60 end
    return mpd / 1440 * 60000
end

function Goals.reset()
    Goals.pending = {}
    Goals.ordering = false
end

-- A goal: { name, kind = what HN_Places looks for, need = the need it answers,
-- word = "water", forWord = "a bed" (after "looking for"; default word),
-- score = fn(rec, st, nowMin, x, y), use = fn(body, rec, st, g, obj, nowMin) (v0.1.114:
-- false = not done yet, look again after g.useFor),
-- and optional: sound (played while using it), prepare = fn(body, rec, st, g, obj)
-- (v0.1.110: picks what to use; returns the sound, false for none, or nil when there
-- is nothing to use there any more), resound = true (the sound is played again when
-- it ends), found = fn(word) (the "finds ..." words) }.
function Goals.add(goal)
    if Goals.byName[goal.name] == nil then Goals.list[#Goals.list + 1] = goal end
    Goals.byName[goal.name] = goal
end

function Goals.news(id) Goals.pending[id] = true end

local function name(rec) return Store.fullName(rec) end
-- "looking for water", "looking for a bed" (v0.1.114: goal.forWord, else goal.word)
local function forWord(goal) return goal.forWord or goal.word end

-- A reflex has them: the goal waits. (v0.2.105: so does being talked to, HN_Talk, which asks
-- for the part that will not wait by itself: Goals.urgent.)
function Goals.busy(st)
    return st.talk ~= nil or st.wary ~= nil or Goals.urgent(st) -- (v0.2.107: or stopped to watch somebody, HN_Stance)
        or st.fetch ~= nil -- (v0.2.4: on their way to pick a thing up, HN_Carry)
        or st.treat ~= nil -- (v0.2.9: bandaging a wound, HN_Treat)
        or st.pwait ~= nil -- (v0.2.113: waiting for those behind, HN_Party)
        or st.part ~= nil -- (v0.3.7: in for a friend, HN_Stand)
        or st.toYou ~= nil -- (v0.2.119: on their way to talk to you, HN_WalkUp)
        or st.help ~= nil or st.tend ~= nil or st.tended ~= nil -- (v0.2.112: helping somebody, or being helped, HN_Tend)
end
function Goals.urgent(st)
    return st.fleeing == true or st.shelter ~= nil or st.hAway ~= nil or st.hWaitAt ~= nil
        or st.feud ~= nil -- (v0.2.114: the same with another survivor, HN_Feud)
        or st.away ~= nil or st.foe ~= nil or st.warn ~= nil -- (v0.2.66: getting away from, fighting or warning a person, HN_Defend)
        or st.down ~= nil -- (v0.1.120: lying where they fell)
        or st.finishing == true -- (v0.2.17: at a zombie on the floor, HN_Fight)
        or st.stand == true -- (v0.2.20: standing their ground against a zombie, HN_Fight)
end

-- A zombie they know of within Goals.DANGER_R tiles.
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

-- The usual score of a need goal: by moodle level, nothing while resting after a
-- search that found nothing, more with a place they know.
function Goals.needScore(goal, rec, nowMin, x, y, st)
    local lv = Needs.level(rec, goal.need)
    local s = (Goals.SCORES[goal.name] or {})[lv] or 0
    if s <= 0 then return 0 end
    if goal.pocket ~= nil and goal.pocket(rec, st, nowMin, x, y) ~= nil then return s + Goals.KNOWN end -- (v0.2.92: it is on them)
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
Goals.go = walk -- (v0.2.113: for a goal with steps of its own, HN_Party)

-- Stop standing at the thing: no use under way, and its sound (it loops) stopped.
-- Once per way out of the "use" stage; a goal that never started a sound costs one
-- nil check.
-- (v0.2.95) The last step to a sink is over or given up. If a walk has been ordered
-- meanwhile (a fright, an order) that walk is theirs now: hands off.
function Goals.endStep(g)
    if g.stepAt == nil then return end
    local body, rec = g.stepBody, g.stepRec
    g.stepAt, g.stepBody, g.stepRec = nil, nil, nil
    if rec.goalX == nil and body:getCurrentSquare() ~= nil then body:setVariable("bPathfind", false) end
end
function Goals.stopUse(g)
    if g == nil then return end
    if g.goal ~= nil and g.goal.ownStop ~= nil then HN.tryOnce("goals.ownStop." .. g.name, g.goal.ownStop, g) end -- (v0.2.113)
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

-- (v0.2.95, Joe: "drinking animation should lock them into the position the sink is. he
-- turned to look at me and it threw off the immersion"). At the tap, drinking or filling:
-- they face it to the end, as a player does. HN_Sense and HN_Sound ask this before they
-- turn someone to a player or to a harmless noise. Two or three compares.
function Goals.fixed(st)
    local g = st.goal
    if g ~= nil and g.name == "rest" and g.lying ~= nil and st.warn == nil then return true end -- (v0.2.102: lying down awake)
    if g == nil or g.goal.kind ~= "water" or st.warn ~= nil then return false end
    if g.stage == "pack" then return g.useAt ~= nil or g.notBefore == nil end
    return g.stage == "use" and (g.useAt ~= nil or (g.notBefore == nil and not g.waitSaid))
end
-- A zombie seen or heard is worth looking up for, once: the drink is broken off, they
-- look, and go back to it Goals.LOOK_MS later if nothing came of it. (Once, or a zombie
-- groaning down the road would keep them from ever finishing; one that comes near still
-- stops them, Goals.zombieNear.) True when they may turn: they looked up, or are not at a tap.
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

local walkTo -- (set below: off to what they noted on the way)
local function giveUp(body, rec, st, g, nowMin)
    if g.fallback ~= nil then return walkTo(body, rec, st, g, nowMin) end -- (v0.2.102)
    if g.name == "rest" and Ill.level(rec) >= 3 then -- (v0.2.102: too ill to go on looking)
        g.beat, g.stage = true, "floor"
        return
    end
    rec.gNo = rec.gNo or {}
    rec.gNo[g.name] = nowMin + (g.goal.restMin or Goals.REST_MIN)
    if g.goal.direct then -- (v0.2.97)
        local text = name(rec) .. ((g.got or 0) > 0 and " has been through the houses worth going to" or g.goal.none or " finds no supplies worth going for")
        HN.log(text)
        return finish(rec, st, (g.got or 0) > 0, text)
    end
    local text = name(rec) .. " finds no " .. g.goal.word .. " nearby; will look again in an hour"
    HN.log(text)
    finish(rec, st, false, text)
end

local arrived, nextRoom, search

-- (v0.2.99) The end of a goal that goes to one place of theirs (home): settle says what has
-- come of it, nil when they are not there. failed: there was no way to it.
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
        g.done[room.id] = true
        g.ri = g.ri + 1
    end
end

-- Going into building def (id b) on floor z, standing at (x, y): read its rooms once,
-- look round (Know.seeRooms) if they are inside it, then the first room.
local function enterBuilding(body, rec, st, g, def, b, z, x, y, nowMin)
    g.def, g.b, g.z = def, b, z
    g.all = Places.roomList(def, z)
    g.done, g.roomsDone = {}, 0
    g.floors = Places.floors(def, z) -- (v0.1.117) the other floors, nearest first
    if math.floor(body:getZ()) == z and Places.buildingOf(body:getCurrentSquare()) ~= nil then
        Know.seeRooms(body, rec, st, g.all, z, false, Know.SEE_START)
    end
    g.rooms = Places.order(g.all, g.goal.kind, x, y, rec, g.done)
    g.ri = 1
    g.buildings = (g.buildings or 0) + 1
    if Goals.enterHook ~= nil then Goals.enterHook(rec, b, math.floor(x), math.floor(y), z) end -- (v0.2.99)
    return goRoom(body, rec, st, g, nowMin)
end

local function searchBuilding(body, rec, st, g, def, b, nowMin)
    return enterBuilding(body, rec, st, g, def, b, math.floor(body:getZ()), body:getX(), body:getY(), nowMin)
end

-- The rooms still to go through, in order, from where they stand (Places.order:
-- table work only).
local function reorder(body, rec, g)
    g.rooms = Places.order(g.all, g.goal.kind, body:getX(), body:getY(), rec, g.done)
    g.ri = 1
end

-- Nothing better: the chair, or the bad water, they noted on the way.
walkTo = function(body, rec, st, g, nowMin)
    local fb = g.fallback
    g.fallback = nil
    local p = Places.remember(rec, g.goal.kind, fb.x, fb.y, fb.z, fb.sx, fb.sy, fb.b, nowMin)
    p.q, p.w = fb.q, fb.word -- (v0.2.96: known for what it is)
    Places.markSearched(rec, g.b, g.goal.kind, nowMin)
    g.stage, g.place, g.obj = "go", p, nil
    HN.log(name(rec) .. " finds no better and settles for " .. (fb.what or "the " .. fb.word) .. " at " .. fb.x .. "," .. fb.y)
    if walk(body, rec, st, g, fb.sx, fb.sy, fb.z) then arrived(body, rec, st, g, nowMin) end
end

-- Done with a room (or with the building: allDone). The next room is picked again from
-- where they stand.
nextRoom = function(body, rec, st, g, nowMin, allDone)
    if not allDone then
        if g.room ~= nil then g.done[g.room.id] = true end
        g.roomsDone = (g.roomsDone or 0) + 1
        if g.roomsDone < Places.MAX_ROOMS then
            reorder(body, rec, g)
            if g.rooms[1] ~= nil then return goRoom(body, rec, st, g, nowMin) end
        end
    end
    -- (v0.1.117) this floor done: the next floor, upstairs or down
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
    -- (v0.1.115) no real one here: the chair they noted
    if g.fallback ~= nil and (g.goal.cantWait == nil or g.goal.cantWait(rec)) then return walkTo(body, rec, st, g, nowMin) end
    Places.markSearched(rec, g.b, g.goal.kind, nowMin)
    if (g.gotHere or 0) > 0 then
        HN.log(name(rec) .. " has been through this building")
    elseif g.goal.none == nil then
        HN.log(name(rec) .. " finds no " .. g.goal.word .. " in this building")
    end
    g.gotHere = 0
    if g.goal.direct and Goals.houseHook ~= nil and HN.tryOnce("goals.house", Goals.houseHook, body, rec, st, g, nowMin) == true then -- (v0.2.99)
        return finish(rec, st, true, name(rec) .. " has somewhere to live")
    end
    if g.goal.enough ~= nil and g.goal.enough(rec, st, nowMin, body) then -- (v0.2.97)
        local text = name(rec) .. " has enough to be going on with"
        HN.log(text)
        return finish(rec, st, true, text)
    end
    if Goals.floorNow(rec, g) then g.stage = "floor" return end -- (v0.2.91)
    if g.buildings >= Goals.MAX_BUILDINGS then return giveUp(body, rec, st, g, nowMin) end
    g.stage = "look"
    g.look = Places.lookStart(body:getX(), body:getY(), math.floor(body:getZ()))
end

-- Where to look first: a known place, the building they are in, or the nearest.
search = function(body, rec, st, g, nowMin)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if st.sleepHere and g.name == "sleep" then g.stage = "floor" return end -- (a test asks for it)
    if g.goal.pocket ~= nil then
        local e = g.goal.pocket(rec, st, nowMin, x, y)
        if e ~= nil then g.stage, g.entry, g.useAt, g.place, g.obj = "pocket", e, nil, nil, nil return end -- (v0.2.92)
    end
    local p = Places.known(rec, g.goal.kind, nowMin, x, y)
    if p ~= nil and p.b ~= nil and Goals.livedHook ~= nil and Goals.livedHook(rec, st, p.b) then -- (v0.2.114: in somebody's home)
        Places.fail(p, nowMin)
        p = nil
    end
    local def, b = Places.buildingOf(getCell():getGridSquare(math.floor(x), math.floor(y), z))
    local new = def ~= nil and not Places.searched(rec, b, g.goal.kind, nowMin)
    if new and Goals.livedHook ~= nil and Goals.livedHook(rec, st, b) then new = false end
    if p ~= nil and p.q ~= nil and (new or (g.goal.cantWait ~= nil and not g.goal.cantWait(rec))) then
        -- (v0.2.96) only a chair, and a house they have not been through: that first
        -- (v0.2.102) and bad water is for when there is nothing better anywhere near
        g.fallback = { x = p.x, y = p.y, z = p.z, sx = p.sx, sy = p.sy, b = p.b, q = p.q, word = p.w or g.goal.word, what = g.goal.badWords ~= nil and g.goal.badWords(p.w or g.goal.word) or nil }
        p = nil
    end
    if p ~= nil then
        g.stage, g.place, g.obj = "go", p, nil
        HN.log(name(rec) .. " goes to the " .. (p.w or g.goal.word) .. " they know at " .. p.x .. "," .. p.y)
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then return arrived(body, rec, st, g, nowMin) end
        return
    end
    if new then
        return searchBuilding(body, rec, st, g, def, b, nowMin)
    end
    if Goals.floorNow(rec, g) then g.stage = "floor" return end -- (v0.2.91)
    g.stage = "look"
    g.look = Places.lookStart(x, y, z)
end

-- At the end of a walk.
arrived = function(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "room" then
        g.stage = "scan"
        g.scan = Places.scanStart(g.room, g.z)
        HN.log(name(rec) .. " looks through the " .. tostring(g.room.name or "room") .. " for " .. forWord(g.goal))
    elseif g.stage == "go" and g.goal.direct then
        g.stage, g.useAt, g.stepped, g.job, g.took = "pack", nil, nil, nil, {} -- (v0.2.97: straight to taking)
        g.obj = g.obj or Places.onSquare(getCell():getGridSquare(g.place.x, g.place.y, g.place.z), g.goal.kind, rec)
    elseif g.stage == "go" then
        g.stage, g.useAt, g.stepped = "use", nil, nil
        if g.goal.secure ~= nil and g.place ~= nil then
            -- (v0.1.115) make the room safe first
            local p = g.place
            g.chores = HN.tryOnce("goals.chores", g.goal.secure, p.x, p.y, p.z) or {}
            g.ci, g.stage = 1, "secure"
        end
    elseif g.stage == "back" then
        if g.goal.settle ~= nil then return Goals.settle(body, rec, st, g, nowMin) end -- (v0.2.99)
        g.stage, g.useAt = "use", nil
    end
end

-- A walk that ended short of where it was going (the walk gave up).
local function walkFailed(body, rec, st, g, nowMin)
    g.walking = false
    if g.stage == "secure" then
        -- (v0.1.118) a thing they can't get to before sleeping: leave it
        g.ci = (g.ci or 1) + 1
        return
    end
    if g.stage == "back" and g.goal.settle ~= nil then return Goals.settle(body, rec, st, g, nowMin) end -- (v0.2.99)
    if g.goal.placeOf ~= nil then return Goals.settle(body, rec, st, g, nowMin, true) end
    if g.stage == "back" then
        g.stage, g.useAt = "use", nil -- (lying down puts them on the bed from where they are)
        return
    end
    if g.stage == "room" then
        HN.log(name(rec) .. " can't get into the " .. tostring(g.room.name or "room"))
        return nextRoom(body, rec, st, g, nowMin)
    end
    if g.goal.direct and g.stage == "go" and g.scan ~= nil then g.stage, g.place, g.obj = "scan", nil, nil return end -- (v0.2.97: leave that one)
    if g.place ~= nil then Places.fail(g.place, nowMin) end
    HN.log(name(rec) .. " can't get to the " .. g.goal.word .. " at " .. tostring(g.place and g.place.x) .. "," .. tostring(g.place and g.place.y))
    g.place, g.obj = nil, nil
    return search(body, rec, st, g, nowMin)
end

-- The thing at a known place, read again (the object is not kept across sessions).
local function thingAt(g, rec)
    if g.obj ~= nil then return g.obj end
    local p = g.place
    return Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), g.goal.kind, rec)
end

-- The sound of eating, drinking or filling, from now on (Goals.stopUse stops it).
local function startSound(body, g, sound)
    if not sound then return end
    g.sound = sound
    local id = HN.tryOnce("goals.sound", function() return body:getEmitter():playSound(sound) end)
    if id ~= nil then g.soundId, g.soundBody = id, body end
end

-- (v0.2.94) They begin: the move for it (shown = fn(rec, thing, g) -> what HN_Meal shows)
-- and the sound. A can is opened first, with that sound, and eaten with its own.
local function begin(body, rec, st, g, now, shown, thing, sound)
    local what = shown ~= nil and HN.tryOnce("goals.show." .. g.name, shown, rec, thing, g) or nil
    if what ~= nil and Meal.start(body, rec, st, what, now) then g.mealOf = st end
    g.thenSound = nil
    if Meal.opening(st) then g.thenSound, sound = sound, what.sound end
    startSound(body, g, sound)
end
-- ... and are at it. Once a game second.
local function meanwhile(body, st, g, now)
    if g.lying == nil and Goals.fixed(st) and g.place ~= nil then -- (v0.2.95: whatever may have turned them, back to the tap)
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
    -- (v0.1.110) eating: the sound again when it ends, as the game's eating does.
    if g.goal.resound and g.soundId ~= nil and g.thenSound == nil then
        HN.tryOnce("goals.resound", function()
            local em = body:getEmitter()
            if not em:isPlaying(g.soundId) then g.soundId = em:playSound(g.sound) end
        end)
    end
end

-- (v0.2.95, Joe: "they dont get close enough") The last step. A walk counts as over up to
-- a tile short, which is fine for a room and not for a sink: from there they walk right up
-- to it, by the game's own route finder (Chase.close: an exact spot, not a tile), to
-- Goals.REACH from the middle of the thing, straight in front of it. In the way of it
-- somebody or something: after Goals.STEP_MS they make do with where they are. True once
-- they are there. One engine call to start and plain math once a game second after.
function Goals.reachSpot(p)
    local dx, dy = p.sx - p.x, p.sy - p.y
    if dx == 0 and dy == 0 then return nil end -- (they stand on its tile: food on the floor)
    return p.x + 0.5 + dx * Goals.REACH, p.y + 0.5 + dy * Goals.REACH
end
local function stepUp(body, rec, st, g, now)
    if g.stepped or (g.goal.kind ~= "water" and g.goal.kind ~= "food" and not g.goal.direct and not g.goal.close) then return true end -- (close: HN_Cook, HN_Fire)
    local tx, ty = Goals.reachSpot(g.place)
    if tx == nil then g.stepped = true return true end
    if g.stepAt == nil and not near(body, g.place.sx, g.place.sy, g.place.z) then -- (a fright took them off: walk back)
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

-- Standing at the place: wait out any zombie near, face it, then use it.
local function useStep(body, rec, st, g, now, nowMin)
    local p = g.place
    if g.notBefore ~= nil and now < g.notBefore then return end -- (v0.1.114: just woken by a noise)
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.nearHook(rec, st, body, g.goal.safeR or Goals.DANGER_R)) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " waits: a zombie is too near to " .. g.name)
        end
        return
    end
    if g.useAt == nil and not stepUp(body, rec, st, g, now) then return end -- (v0.2.95: right up to it first)
    local obj = thingAt(g, rec)
    g.obj = obj -- (read once; a sleeper is checked every pass)
    local sound = g.goal.sound
    if obj ~= nil and g.useAt == nil and g.goal.prepare ~= nil then
        sound = g.goal.prepare(body, rec, st, g, obj)
        if sound == nil then obj = nil end
    end
    if obj == nil then
        Goals.stopUse(g)
        HN.log(name(rec) .. " finds no " .. g.goal.word .. " any more at " .. p.x .. "," .. p.y)
        if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, false) end -- (v0.2.118)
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
        -- (v0.1.114) not done yet (asleep): look again later
        g.useAt = now + (g.useFor or Goals.SLEEP_CHECK_MS)
        return
    end
    if text == nil then
        -- it could not be used after all (dry): leave it alone and look again
        if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, false) end
        Places.fail(p, nowMin)
        Goals.stopUse(g)
        g.place, g.obj = nil, nil
        return search(body, rec, st, g, nowMin)
    end
    HN.log(text)
    if p.told ~= nil and Goals.toldHook ~= nil then HN.tryOnce("goals.told", Goals.toldHook, rec, p, true) end
    if Goals.ateHook ~= nil and g.goal.kind == "food" then HN.tryOnce("goals.ate", Goals.ateHook, rec, obj) end -- (v0.2.100)
    -- (v0.2.92) full: something to take along, while they are here?
    if g.goal.after ~= nil and Needs.level(rec, g.goal.need) == 0 then
        Goals.stopUse(g)
        g.stage, g.doneText, g.useAt, g.took = "pack", text, nil, {}
        return
    end
    finish(rec, st, true, text)
end

-- (v0.2.92) Out of their own pockets, where they stand (see the header).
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

-- (v0.2.92) At the place still, the need met: one more thing at a time (see the header).
-- (v0.2.97) A "direct" goal (stocking up) comes here straight from finding the thing, and
-- goes on through the room when there is nothing more to do at this one.
local function packStep(body, rec, st, g, now)
    local p = g.place
    local fright = Goals.zombieNear(st, now, body:getX(), body:getY(), g.goal.safeR)
    local function done()
        if #g.took > 0 then
            HN.log(name(rec) .. " " .. g.goal.tookWord .. " " .. table.concat(g.took, ", ") .. " (carrying " .. Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
        end
        if not g.goal.direct then
            if Goals.ateHook ~= nil and g.obj ~= nil then HN.tryOnce("goals.ate", Goals.ateHook, rec, g.obj) end -- (v0.2.100)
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
    if g.notBefore ~= nil and now < g.notBefore then return end -- (v0.2.95: looking up)
    if g.goal.direct and g.job == nil and not stepUp(body, rec, st, g, now) then return end
    if g.job ~= nil then
        if g.useAt == nil then g.job = nil return end -- (a fright came between: the thing in hand is left)
        if now < g.useAt then return meanwhile(body, st, g, now) end
        local words = HN.tryOnce("goals.took." .. g.name, g.job.run)
        Goals.stopUse(g)
        g.stepped, g.job = true, nil
        if words == nil then return done() end
        g.took[#g.took + 1] = words
        if Goals.tookHook ~= nil and p ~= nil then HN.tryOnce("goals.tookHook", Goals.tookHook, rec, p.b, words) end -- (v0.2.114)
        -- (v0.2.97: straight on to the next, so that the hands do not stop between two things)
    end
    g.job = HN.tryOnce("goals.after." .. g.name, g.goal.after, body, rec, st, g, g.obj)
    if g.job == nil then return done() end
    g.useAt = now + g.job.ms
    HN.tryOnce("goals.face", function() body:faceLocationF(p.x + 0.5, p.y + 0.5) end)
    local shown = g.job.show
    begin(body, rec, st, g, now, shown ~= nil and function() return shown end or nil, nil, g.job.sound)
end

-- (v0.1.112) Glancing ahead while going through a building: a room seen that suits
-- (a kitchen, for food) and suits better than the room in hand takes over (a living
-- room being gone through for food gives way to a kitchen; a kitchen to nothing). Once a game
-- second, only while a building is being searched room by room. Returns true when
-- they changed course.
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
    -- the room in hand, if they know it suits as well or better, is kept
    local cur = g.room
    if cur ~= nil and Places.knowsRoom(rec, cur.id) and Places.rank(cur, g.goal.kind) <= Places.rank(best, g.goal.kind) then return false end
    HN.log(name(rec) .. " sees a " .. tostring(best.name) .. " and goes there to look for " .. forWord(g.goal))
    reorder(body, rec, g)
    goRoom(body, rec, st, g, nowMin)
    return true
end

-- One pass of the goal in hand.
local function run(body, rec, st, g, now)
    if g.goal.own ~= nil then -- (v0.2.113) a goal that does its own walking: words when it is over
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
            -- someone else's walk (it was not an order: those drop the goal): let it be
            return
        end
        g.paused = false
        return
    end
    if g.stage == "scan" then
        local obj, fx, fy = Places.scanStep(g.scan, g.goal.kind, g.goal.squares, rec)
        if obj == "done" then return nextRoom(body, rec, st, g, nowMin) end
        if obj ~= nil then
            if Places.leftAlone(rec, g.goal.kind, fx, fy, g.z, nowMin) then return end -- (v0.2.104: they could not get to that one: on to the next)
            local sx, sy = Places.standBeside(fx, fy, g.z, body:getX(), body:getY())
            if sx == nil then return end -- nowhere to stand: keep looking
            local q = g.goal.rank ~= nil and g.goal.rank(obj, rec) or nil
            if q ~= nil and q < Places.REAL_BED then
                -- (v0.1.115) a chair, (v0.2.96) a couch: the best so far is kept in mind while they look for a real bed
                if g.fallback == nil or q > g.fallback.q then
                    g.fallback = { x = fx, y = fy, z = g.z, sx = sx, sy = sy, b = g.b, q = q, word = Places.word(obj, g.goal.word) }
                    if g.goal.badWords ~= nil then g.fallback.what = g.goal.badWords(g.fallback.word) end -- (v0.2.102)
                    HN.log(name(rec) .. " notes " .. (g.fallback.what or "a " .. g.fallback.word) .. " at " .. fx .. "," .. fy .. " and looks on for " .. forWord(g.goal))
                end
                return
            end
            local p
            if g.goal.direct then
                p = { k = g.goal.kind, x = fx, y = fy, z = g.z, sx = sx, sy = sy, b = g.b } -- (v0.2.97: not a place to come back to)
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
    if g.stage == "look" and Goals.floorNow(rec, g) then g.stage = "floor" return end -- (v0.2.91: it got that bad on the way)
    if g.stage == "look" and g.goal.reach ~= nil then -- (v0.2.97: how far is it worth going?)
        if g.reach == nil then g.reach = g.goal.reach(rec, st, nowMin, body) end
        if g.look.r > g.reach then g.reach = nil return giveUp(body, rec, st, g, nowMin) end
    end
    if g.stage == "look" then
        local wnow = Flee.worldMinutes()
        local function risky(x, y, b)
            if Flee.dangerOn(rec, st, wnow, g.look.z, x, y, x, y, Flee.DANGER_R) ~= nil then return true end
            if Goals.livedHook ~= nil and Goals.livedHook(rec, st, b) then return true end -- (v0.2.114: somebody's home)
            -- (v0.2.106) a house somebody else is going through: only if there is no other
            if Goals.inUseHook == nil or g.look.any or not Goals.inUseHook(rec, st, b) then return false end
            g.look.passed = true
            return true
        end
        local note = nil
        if g.goal.outside ~= nil and g.fallback == nil and Places.dares(rec, g.goal.kind) then -- (v0.2.102)
            note = function(s2, x, y) if g.fallback == nil then g.goal.outside(rec, g, s2, x, y) end end
        end
        local sq = Places.lookStep(g.look, rec, g.goal.kind, nowMin, risky, note)
        if note ~= nil and g.fallback ~= nil then
            HN.log(name(rec) .. " notes " .. g.fallback.what .. " at " .. g.fallback.x .. "," .. g.fallback.y .. " and looks on for " .. forWord(g.goal))
            if g.goal.cantWait(rec) then return walkTo(body, rec, st, g, nowMin) end
        end
        if (sq == "none" or (g.goal.reach ~= nil and g.reach ~= nil and sq == nil and g.look.r > g.reach)) and g.look.passed then
            -- (v0.2.106) nothing but houses that others are in: they will do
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
    if goal.own ~= nil then
        HN.dlog(name(rec) .. " " .. goal.setOut(rec, body))
        return
    end
    if goal.placeOf ~= nil then -- (v0.2.99: to a place of their own)
        local p = goal.placeOf(rec)
        HN.log(name(rec) .. " " .. goal.setOut(rec, body))
        g.stage, g.place = "go", p
        if walk(body, rec, st, g, p.sx, p.sy, p.z) then arrived(body, rec, st, g, Places.now()) end
        return
    end
    if goal.need == nil then -- (v0.2.97: stocking up answers no need of now)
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

-- What now? The highest score wins over carrying on.
function Goals.think(body, rec, st, now)
    local nowMin = Places.now()
    local x, y = body:getX(), body:getY()
    local g = st.goal
    local best, bestScore = nil, Goals.CARRY_ON
    for i = 1, #Goals.list do
        local goal = Goals.list[i]
        local s = HN.tryOnce("goals.score." .. goal.name, goal.score, rec, st, nowMin, x, y) or 0
        if s > 0 and Goals.mayHook ~= nil and Goals.mayHook(rec, st, goal) == false then s = 0 end -- (v0.2.113)
        if g ~= nil and g.name == goal.name and s > 0 then s = s + (goal.keep or Goals.KEEP) end -- (v0.2.104: s > 0, or what nobody needs any more is never dropped)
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
end

-- The "goals.step" job: once a game second per survivor with a body.
function Goals.step(body, rec, st, now)
    -- (v0.1.111) the room they stand in is known from now on (Places.seeRoom: one
    -- square and one room read, more only when the room changes)
    Places.seeRoom(rec, st, body:getCurrentSquare())
    if Chase.holds(body) then return end
    local g = st.goal
    if Goals.busy(st) then
        if g ~= nil then g.paused = true; Goals.stopUse(g) end
        Ill.stopShow(st) -- (v0.2.102)
        return
    end
    if HN.tryOnce("ill.step", Ill.show, body, rec, st, now) == true then return end -- (v0.2.102: holding their stomach)
    if g == nil and rec.goalX ~= nil then
        Goals.pending[rec.id] = true -- walking on an order: think when it is done
        return
    end
    -- (v0.2.92: not in the middle of taking things along; it is over in half a minute)
    if (Goals.pending[rec.id] or st.gThinkAt == nil or now >= st.gThinkAt) and not (g ~= nil and g.stage == "pack") then
        Goals.pending[rec.id] = nil
        st.gThinkAt = now + Goals.THINK_MIN * Goals.minuteMs()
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
    if bad then Ill.drink(rec, used, nowN) end -- (v0.2.102)
    return name(rec) .. " drinks " .. (bad and "bad water " or "") .. "at the " .. word .. " (thirst " .. HN.round(thirst * 100) .. " to " .. HN.round(after * 100) .. ")"
end

-- (v0.2.102) The player's drinking sound for this water (ISTakeWaterAction).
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
    -- (v0.2.102) bad water: what it is, when it can't wait, and open water seen from outside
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
    show = function() return { move = "tap" } end, -- (v0.2.94: cupped hands)
    pocketShow = function(rec, e) return Meal.drink(Carry.make(e)) end,
    use = function(body, rec, st, g, obj, nowMin) return Goals.drinkAt(body, rec, obj, Places.word(obj, g.place ~= nil and g.place.w or "tap")) end,
    pocket = function(rec, st, nowMin, x, y) return Pack.drink(rec, st, nowMin, x, y) end, -- (v0.2.92)
    pocketMs = function(rec, e) return Pack.drinkMs(rec) end,
    pocketSound = function(e) return Pack.drinkSound(e) end,
    pocketUse = function(rec, e) return Pack.drinkIt(rec, e) end,
    after = function(body, rec, st, g, obj) return Pack.afterDrink(body, rec, st, g, obj) end,
    tookWord = "fills",
})

---------------------------------------------------------------------------
-- Eating (v0.1.110)
---------------------------------------------------------------------------

-- How long eating one item takes: the game's eating loops (ISEatFoodAction:getDuration).
function Goals.eatMs(fill)
    local loops = 1
    if fill * 100 >= 30 then loops = 2 end
    if fill * 100 >= 80 then loops = 3 end
    return loops * Goals.EAT_MS
end

-- At the cupboard: pick the food (g.food) and say how long and with what sound.
-- Returns the sound, or nil when there is no good food there any more.
function Goals.pickFood(body, rec, st, g, obj)
    local f = Places.bestFood(Places.foodIn(obj, false, rec, true), Needs.value(rec, "hunger", Needs.now()))
    if f == nil then return nil end
    g.food = f
    g.useFor = Goals.eatMs(f.fill)
    if f.can then
        -- (v0.2.92) a closed can: opened first, then eaten (HN_Pack has both)
        f.e = Carry.read(f.item)
        g.useFor = Pack.eatMs(rec, f.e)
        return Pack.eatSound(f.e)
    end
    local snd = f.item:getCustomEatSound()
    if type(snd) ~= "string" or snd == "" then snd = "Eating" end
    return snd
end

-- Eat the picked food: it leaves the container for good, hunger falls by its fill and
-- thirst by its thirst change. Returns the console line, or nil when it is gone (a
-- player took it meanwhile).
function Goals.eatAt(body, rec, g, obj, word)
    local f = g.food
    g.food, g.useFor = nil, nil
    if f == nil or not (f.can or Places.goodFood(f.item) or (f.risk ~= nil and Places.riskyFood(f.item))) then return nil end
    local bad = f.risk ~= nil and Ill.read(f.item) or nil -- (v0.2.102)
    local item, c = f.item, f.c
    local label = item:getDisplayName()
    if f.wio ~= nil then
        -- (v0.1.117) off the floor, as the game's own pick-up does (ISGrabItemAction)
        local sq = f.wio:getSquare()
        if sq == nil or f.wio:getItem() ~= item then return nil end -- (someone took it)
        sq:transmitRemoveItemFromSquare(f.wio)
        f.wio:removeFromWorld()
        f.wio:removeFromSquare()
        item:setWorldItem(nil)
    else
        if not c:contains(item) then return nil end
        c:DoRemoveItem(item)
        c:setDrawDirty(true)
        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
    end
    local nowN = Needs.now()
    local hunger = Needs.value(rec, "hunger", nowN)
    local after = hunger - f.fill
    if after < 0 then after = 0 end
    Needs.set(rec, "hunger", after, nowN)
    local drink = item:getThirstChange()
    if f.can then drink = Pack.inCan(f.e.cn).th end
    if type(drink) == "number" and drink ~= 0 then -- (v0.2.92: dry food makes them thirstier, as it does a player)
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
    -- (v0.2.102) raw or rotten: only when there is nothing better
    rank = function(obj, rec) return Places.foodIn(obj, true, rec) ~= nil and Places.REAL_BED or 1 end,
    badWords = function(word) return "bad food in the " .. word end,
    cantWait = function(rec) return Needs.value(rec, "hunger", Needs.now()) >= Goals.FAMISHED end,
    show = function(rec, obj, g) -- (v0.2.94)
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
    pocket = function(rec, st, nowMin, x, y) -- (v0.2.92)
        if Ill.dares(rec, "hunger") then -- (v0.2.102: starving. The rotten bit only once they have looked for better)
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

---------------------------------------------------------------------------
-- Sleeping (v0.1.114)
---------------------------------------------------------------------------

function Goals.isNight()
    local h = HN.hourOfDay()
    return h >= Goals.NIGHT_FROM or h < Goals.NIGHT_TO
end

-- Put the body at (x, y) and keep it there: the walk is over, nothing pulls it on.
local function place(body, x, y)
    body:setX(x); body:setY(y)
    body:setLastX(x); body:setLastY(y) -- (v0.1.115: setLx is not a body method in 42.23; v0.1.114 crashed here)
    body:setVariable("bPathfind", false)
end

-- Which way a thing faces, as a step: its sprite's Facing (N, S, E, W), else south.
local FACE = { N = { 0, -1 }, S = { 0, 1 }, E = { 1, 0 }, W = { -1, 0 } }
local function facing(obj)
    local d = HN.tryOnce("goals.facing", function() return tostring(obj:getFacing()) end)
    local f = FACE[d or ""] or FACE.S
    return f[1], f[2]
end

Goals.place, Goals.facing = place, facing -- (v0.3.48: HN_Points)

-- A chair (its BedType says so): a fallback, and slept in sitting.
function Goals.isChair(obj) return Places.restRank(obj) == 1 end

-- Lie down on the bed at the place in hand (obj is one half of it), or sit down in the
-- chair. Returns false (no sound to play) once they are down, or nil when it is no
-- bed any more or the body could not be put there (v0.1.115: g.lying is set only
-- once that has worked, so a failure is a plain "not there", never a half sleep).
function Goals.lieDown(body, rec, st, g, obj)
    local p = g.place
    if not Places.isBed(obj) then return nil end
    if Goals.bedHook ~= nil then -- (v0.2.115)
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
    if sit then var = Goals.SIT_VAR elseif Places.lowBed(obj) then var, how2 = Goals.FLOOR_VAR, "down" end -- (v0.2.94: a sleeping bag lies on the ground)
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
    if g.name == "rest" then -- (v0.2.102: ill, not tired)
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

-- (v0.2.99: shared with HN_Home) The open doors, windows and curtains, and the lights that
-- are on, of one rectangle of a room and its south and east edge, each handed to put(c).
-- (x, y): where they are measured from.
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
                    -- on the edge squares, only what sits on this room's wall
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

-- The things to see to before sleeping in the room with the bed at (x, y, z): open
-- doors and windows on its walls, open curtains, lights on. A list of
-- { obj, kind, x, y, sx, sy } (sx, sy: a square in the room beside it), nearest the
-- bed first. Game reads: the room's squares and its south and east edge, once.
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
    -- (v0.1.118) at night, the lights in the rest of the house: a lit window shows
    -- from the street. The nearest Goals.HOUSE_LIGHTS, after the room's own things.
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

-- One chore: shut it, draw it, switch it off. Returns true when it is done.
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

-- (v0.1.115) Making the room safe before sleeping, one thing a pass (once a game
-- second): a zombie known within Goals.SAFE_R: they wait. Then each chore: walk to it,
-- face it, do it. Then back to the bed.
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
        -- (v0.1.118) good enough: the rest can wait
        HN.log(name(rec) .. words.rest)
        g.ci, c = #g.chores + 1, nil
    end
    -- (v0.1.118) traits and the situation may say it's not worth it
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

-- Get up (from Goals.stopUse): awake, off the bed, back on the square they lay down
-- from, standing pose.
function Goals.getUp(g)
    local l = g.lying
    g.lying = nil
    if l == nil then return end
    -- (v0.2.104) a body that is no longer theirs is left alone: the game uses it for somebody else
    if HN.RT == nil or HN.RT.bodies[l.rec.id] == l.body then
        l.body:setVariable(Goals.SLEEP_VAR, false)
        l.body:setVariable(Goals.SIT_VAR, false)
        l.body:setVariable(Goals.FLOOR_VAR, "")
        place(l.body, l.x, l.y)
    end
    l.st.asleep = nil
    Needs.wake(l.rec, Needs.now())
end

-- (v0.2.104, the review) Their body is about to go, or has gone (you went away, the game saved
-- or took it): whatever they were doing with it is over. Without this somebody who was asleep
-- came back "asleep" on their feet, eyes shut, for hours; and somebody at a cupboard ate out of
-- it from wherever they stood next. had: it is still there, so they get up properly first.
function Goals.leaveBody(rec, st, had)
    if st == nil then return end
    if had then
        if st.treat ~= nil and HN.Treat ~= nil then HN.Treat.cancel(HN.RT.bodies[rec.id], st) end
        if HN.Tend ~= nil then HN.Tend.cancel(HN.RT.bodies[rec.id], rec, st) end -- (v0.2.112)
        Ill.stopShow(st)
        Goals.drop(st, "their body went away")
    end
    st.goal, st.asleep, st.meal, st.treat, st.ill, st.gThinkAt = nil, nil, nil, nil, nil, nil
    st.help, st.tend, st.tended = nil, nil, nil
    local trip = st.ord ~= nil and st.ord.trip or st.scout ~= nil and st.scout.lines == nil and st.scout.trip or nil -- (v0.3.8)
    st.pk, st.pd, st.pwait = nil, nil, nil -- (v0.2.113)
    st.turn, st.held, st.ease, st.lead, st.callAt = nil, nil, nil, nil, nil -- (v0.3.2)
    st.stride, st.formOff = nil, nil -- (v0.3.3)
    st.ord, st.guns, st.ordSaid = nil, nil, nil -- (v0.3.4)
    st.part, st.partNo, st.outTill, st.tiredAt, st.standSaid, st.rally = nil, nil, nil, nil, nil, nil -- (v0.3.7)
    st.scout, st.post, st.postOld, st.postBad, st.postAt, st.postSaw, st.postFlip, st.postFails, st.postGone = nil, nil, nil, nil, nil, nil, nil, nil, nil -- (v0.3.9)
    if trip ~= nil and rec.party ~= nil then HN.tryOnce("scout.parked", HN.Scout.parked, rec, st, trip) end
    st.feud, st.loot = nil, nil -- (v0.2.114)
    if Needs.asleep(rec) then Needs.wake(rec, Needs.now()) end
    Goals.pending[rec.id] = true
end

-- (v0.2.104) Very Hungry or Parched, and something to be done about it: worth getting up for,
-- and worth more than lying down. With nothing to be done (looked, found nothing, resting from
-- it) they may as well lie: getting up for it had them in and out of bed every minute.
-- Dead tired they stay up only for what they have on them or know of, not to go looking.
function Goals.pressing(rec, st, nowMin, x, y)
    local spent = Needs.level(rec, "fatigue") >= Goals.DEAD_TIRED
    local function worth(goal)
        if Needs.level(rec, goal.need) < 3 or goal.score(rec, st, nowMin, x, y) <= 0 then return false end
        return not spent or Places.known(rec, goal.kind, nowMin, x, y) ~= nil or goal.pocket(rec, st, nowMin, x, y) ~= nil
    end
    return worth(Goals.byName.drink) or worth(Goals.byName.eat)
end
Goals.LIE = 60 -- (v0.2.104) what lying down is worth, at most, while something presses

-- Once a game minute while asleep: rested, or too hungry or thirsty to sleep on?
-- Returns the console line (they get up), or false (asleep still).
function Goals.sleepCheck(body, rec, st, g, obj, nowMin)
    local nowN = Needs.now()
    local f = Needs.value(rec, "fatigue", nowN)
    if f <= Goals.RESTED then
        if Goals.restedHook ~= nil then HN.tryOnce("goals.rested", Goals.restedHook, body, rec, st, nowMin) end -- (v0.2.99)
        return name(rec) .. " wakes up rested"
    end
    if Goals.pressing(rec, st, nowMin, body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y) then
        return name(rec) .. " wakes up too hungry or thirsty to sleep"
    end
    return false
end

-- (v0.2.91) Too tired to go looking any further? (only for the sleep goal)
function Goals.floorNow(rec, g)
    if g.name == "rest" then return g.beat == true or Ill.level(rec) >= 4 end -- (v0.2.102)
    return g.name == "sleep" and Needs.level(rec, "fatigue") >= Goals.DEAD_TIRED
end

-- (v0.2.102) Lying down ill, once a game minute: asleep once they are tired; awake again when
-- they have slept or are too hungry or thirsty; up when it has passed.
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

-- (v0.2.102) How much they want to lie down (see the header).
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

-- (v0.2.91) Asleep where they dropped, once a game second (see the header): wait for it
-- to be calm, lie down, and once a game minute ask whether that is enough.
function Goals.floorStep(body, rec, st, g, now, nowMin, search, finish)
    if g.notBefore ~= nil and now < g.notBefore then return end -- (just woken by a noise)
    if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.nearHook(rec, st, body, Goals.SAFE_R)) then
        Goals.stopUse(g)
        if not g.waitSaid then
            g.waitSaid = true
            HN.log(name(rec) .. " is " .. (g.name == "rest" and "too ill to go on" or "dead on their feet") .. ", but won't lie down: a zombie is about")
        end
        return
    end
    if g.lying == nil then
        if not st.sleepHere and not Goals.floorNow(rec, g) then return search(body, rec, st, g, nowMin) end -- (slept some already: a bed, then)
        local x, y = body:getX(), body:getY()
        local ok = HN.tryOnce("goals.lie", function()
            place(body, x, y)
            body:setVariable(Goals.FLOOR_VAR, "down") -- (v0.2.94: Bob_Asleep is a pose for the top of a bed; it hung in the air here)
            return true
        end)
        if ok ~= true then return finish(rec, st, false, name(rec) .. " could not lie down") end
        g.lying = { body = body, rec = rec, st = st, x = x, y = y }
        g.floor, g.floorAt = true, now + Goals.SLEEP_CHECK_MS
        local feel = Moods.name("Sick", Ill.level(rec))
        if g.name == "rest" then -- (v0.2.102)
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

-- How much they want to sleep (see the header).
function Goals.sleepScore(rec, st, nowMin, x, y)
    local goal = Goals.byName.sleep
    if st ~= nil and st.goal ~= nil and st.goal.name == "rest" and st.goal.lying ~= nil then return 0 end -- (v0.2.102: they sleep where they lie)
    local lv = Needs.level(rec, "fatigue")
    local s = Goals.SCORES.sleep[lv] or 0
    if lv == 1 and Goals.isNight() then s = Goals.NIGHT_DROWSY end
    if st ~= nil and st.asleep then return s + Goals.ASLEEP_KEEP end
    if s <= 0 then return 0 end
    if lv < Goals.DEAD_TIRED and rec.gNo ~= nil and rec.gNo.sleep ~= nil and nowMin < rec.gNo.sleep then return 0 end
    if s > Goals.LIE and Goals.pressing(rec, st, nowMin, x, y) then return Goals.LIE end -- (v0.2.104)
    if Places.known(rec, goal.kind, nowMin, x, y) ~= nil then s = s + Goals.KNOWN end
    return s
end

Goals.add({
    name = "sleep", kind = "bed", need = "fatigue", word = "bed", forWord = "a bed",
    found = function(word) return "a " .. word end,
    score = Goals.sleepScore,
    prepare = Goals.lieDown,
    use = Goals.sleepCheck,
    rank = Places.restRank, -- (v0.2.96)
    secure = Goals.chores,
    safeR = Goals.SAFE_R,
})

Goals.add({ -- (v0.2.102)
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

---------------------------------------------------------------------------
-- Hooks into the reflexes and the news
---------------------------------------------------------------------------

-- (v0.1.114) Asleep, and given a walk (fleeing, stepping aside, an order): up first,
-- so the walk starts from beside the bed with the standing pose.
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

-- (v0.1.114) Asleep, a sound: felt near enough, it wakes them (then HN_Sound has them
-- react to it as anyone would). Returns true when they woke.
Sound.wakeHook = function(body, rec, st, now, felt, what)
    if felt > Goals.WAKE_FELT or what == Sound.WHAT_FAINT then return false end
    wakeUp(rec, st)
    if st.goal ~= nil then st.goal.notBefore = now + Goals.WAKE_STAY_MS end
    HN.log(name(rec) .. " wakes up at a noise")
    return true
end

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
        HN.log(name(rec) .. " feels safe, but won't go back where the zombies were for " .. forWord(g.goal))
        if g.goal.placeOf ~= nil then Goals.drop(st, "zombies were there") Goals.pending[rec.id] = true return true end -- (v0.2.99)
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
    local eat = Goals.byName.eat
    step("not thirsty: carrying on wins; Slightly Thirsty: drink 35; Parched: 85; Hungry: eat 60", function()
        local function score(thirst)
            Needs.forget("goalsTest") -- (the moodle levels are kept by id: a fresh look each time)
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
    -- (v0.1.110) the food rules, on pretend items (plain tables answer the same calls)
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
    -- (v0.1.114) sleep scores; the real clock is set aside for the step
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
                    -- (containers are only counted here, not opened: a self-test fills nothing)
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
