-- HN_Party.lua (v0.2.113, interaction-plan.md P7): people who travel together.
--
-- Somebody comes along with somebody else: with you, or with another survivor. Nobody is hired
-- and nobody obeys. They weigh it, they can say no and say why, they eat, sleep and run by their
-- own needs, and they leave when nothing holds them any more.
--
-- Weighing it (Party.weigh), one sum for asking, for staying and for leaving:
--   for      what they make of the other (trust: what was done for them, how long they have known
--            them, their trusting nature); what they need from them (Bond.need); not being safe
--            alone (no weapon, shaken, hurt); hunger or thirst with nothing on them
--   against  how much of a loner they are; a home of their own to leave behind; a crowd
--   fear     somebody feared enough is gone along with, whatever else (Bond.line)
-- Over Party.JOIN: yes. They go again under Party.STAY, a good deal lower and lower still for the
-- loyal, looked at once a game hour. What held them is kept in words: love, need or fear (Joe,
-- 2026-12-23: "Love is Rick, Fear is Negan, Need is Jesus"). Held by need they go when it runs
-- out; held by fear they slip off at night or while you sleep, and say nothing.
--
-- Between survivors the same sum is asked of both. They must have known each other a while
-- (Party.KNOWN) and be at ease; who leads is who has more of it in them (ambition, nerve). A
-- third falls in the same way. No size is fixed: a crowd counts against joining.
--
-- Following (the goal "company", HN_Goals). A follower walks the ground the one in front walked:
-- Party.trail keeps the last steps of everybody who is followed, a tile apart, and each follower
-- keeps their own distance back along it. So a door is gone through one at a time, a corner is not
-- cut through a wall, and nobody stands on anybody's toes. Fallen behind they run, breath allowing;
-- creeping with one who creeps. They know where the other is while they see them, or hear them
-- close by; otherwise they go on to where the steps they saw led and a little further, look about,
-- and after Party.LOST_MS have lost them: they live their own life, and fall in again if they meet
-- within a day. Nobody is ever put anywhere. Standing about with the one they are with they do
-- small things of their own near by (go through the same house), and drop them when the other
-- moves off. Hungry, thirsty or tired enough, that comes first; then they catch up.
-- One who leads waits for those behind, unless it is fear that holds them. How fast each of them
-- goes, who waits and who calls out: HN_Pace (v0.3.2). The shape they walk in: HN_Form (v0.3.3). One at a time through a door: HN_Turns.
--
-- Together they tell each other what they know (Party.share): water, food, beds, and where the dead
-- were; all of it to somebody trusted, only the last to somebody who is not. Face to face only.
--
-- In a car they come along when there is a seat for them (HN_Ride, v0.3.42); with none, and up a
-- rope, you are not followed: they wait and lose you.
-- Far away (no body): those with a survivor live where that one lives; HN_Paper does the rest.
--
-- Saved, on the one who follows: rec.party = { w = with whom (your key or an id), at, why, gap =
-- "close" or nil, stay = { x, y, z } when asked to wait, lost = since when }. rec.partyNo[w] = the
-- game minute of the last no or parting. Everything else is for the session.
--
-- All numbers are Joe's to change. Hooks: Party.more (fn(rec, who) -> points), Party.changed
-- (fn(rec, who, what)).
--
-- Call rate: Party.trail with the talk step, four times a second, only for somebody who is
-- followed: one position each. Following: once a second per follower, a dozen compares; a walk
-- order only when their place has moved two tiles. Weighing: on asking, and once a game hour.
-- Looking for company among survivors: every Party.LOOK_MS for one who is free, over the people
-- they see. Nobody with anybody: one table read each.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Places = require "HumanNature/HN_Places"
local Breath = require "HumanNature/HN_Breath"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Pack = require "HumanNature/HN_Pack"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"

local Party = {}
HN.Party = Party

Party.ON = true
-- the sum
Party.JOIN, Party.GREY = 16, 4
Party.STAY, Party.LOYAL = 4, 0.12       -- they stay down to here, lower by this for each point of loyalty over 50
Party.NEED = 0.8                        -- each point of Bond.need
Party.SAFE = 10                         -- not safe alone (Bond.SHORT.safety, 0 to 1)
Party.EMPTY = 4                         -- hungry or thirsty (level 2 on) with nothing on them for it
Party.LONER = 0.3                       -- each point of loner over 50, against
Party.HOME, Party.HOME_Q = 6, 0.2       -- against: a home of their own, and how good it is
Party.CROWD = 2                         -- against: each one already along
Party.AGAIN_MIN = 6 * 60                -- after a no or a parting, between survivors
Party.KNOWN = 30                        -- game minutes they have known each other, to pair up
Party.WANTS = 8                         -- this far over the line they ask you themselves
-- following
Party.GAP, Party.CLOSE, Party.EACH = 2.6, 1.6, 1.4 -- tiles behind; when asked to stay close; and for each one between
Party.SCORE = 45                        -- the goal's score: over Peckish, under Hungry
Party.NEAR = 7                          -- standing about: within this of the other they do their own small things
Party.LEASH = 9                         -- ... and drop them beyond this ...
Party.LEASH_MOVE = 5                    -- ... or this, once the other is on the move
Party.IDLE_MS = 6000                    -- the other has stood still this long
Party.RING_MS = 10000                   -- (v0.3.3) ... or this, for those who stand in a ring
Party.HEAR = 9                          -- heard close by, unseen
Party.FURTHER = 6                       -- steps past the last one they saw
Party.LOST_MS = 45000
Party.BACK_MIN = 24 * 60                -- lost: fall in again within a day
Party.BESIDE = 1.5                      -- (v0.3.2) a step this near is one they stand on
Party.CAUGHT_UP = 7                     -- (v0.3.2) this near the other: the older steps no longer matter
Party.ALONG = 8                         -- (v0.3.2) their place further on than this along the steps: that way, not straight at it
Party.STEPS = 90                        -- steps kept
Party.JUMP = 12                         -- one step this long: a car, a teleport; the trail starts afresh
Party.REACH = 14                        -- how far from the other they look through houses
Party.LOOK_MS = 10000
Party.LOOK_R = 7
Party.SHARE_MIN = 30
Party.TRUTH = 12                        -- trust from which they tell all they know
Party.SLIP = 0.35                       -- held by fear, a good moment: the chance an hour
Party.more, Party.changed = nil, nil
Party.testing = false
Party.last = nil                        -- the last thing that happened, for tests: { id, w, what, why }

local function you(w) -- (your key: not one of ours, living or dead)
    return Store.get(w) == nil and string.match(w, "^n%d+$") == nil
end
Party.isYou = you
local function name(id)
    local r = Store.get(id)
    return r ~= nil and Store.fullName(r) or you(id) and "you" or "somebody gone"
end

---------------------------------------------------------------------------
-- Who is with whom
---------------------------------------------------------------------------

local lists = nil -- with whom -> { ids, in the order they came }; made afresh when something changes
function Party.touch() lists = nil end
function Party.of(w)
    if lists == nil then
        lists = {}
        for id, r in pairs(Store.records()) do
            local p = r.party
            if p ~= nil then
                if lists[p.w] == nil then lists[p.w] = {} end
                lists[p.w][#lists[p.w] + 1] = id
            end
        end
        for _, l in pairs(lists) do
            table.sort(l, function(a, b)
                local pa, pb = Store.get(a).party.at, Store.get(b).party.at
                if pa ~= pb then return pa < pb end
                return a < b
            end)
        end
    end
    return lists[w]
end
local function rank(rec)
    local l = Party.of(rec.party.w)
    for i = 1, l ~= nil and #l or 0 do if l[i] == rec.id then return i end end
    return 1
end
-- Are these two together: one with the other, or both with the same? who: an id or your key.
-- (v0.3.7) All of them: { [with whom] = { ids } }. Read only.
function Party.all()
    if lists == nil then Party.of("") end
    return lists
end
function Party.with(rec, who)
    local p = rec.party
    if p ~= nil and p.lost == nil and p.w == who then return true end
    local o = Store.get(who)
    if o == nil or o.party == nil or o.party.lost ~= nil then return false end
    return o.party.w == rec.id or (p ~= nil and p.lost == nil and o.party.w == p.w)
end

-- Together, or living in one house (HN_House).
function Party.kin(rec, who) return Party.with(rec, who) or (HN.House ~= nil and HN.House.with(rec, who)) end

-- The one who is followed: body or player, record (nil: you), or nil when they are not here.
function Party.front(w)
    local r = Store.get(w)
    if r ~= nil then
        local b = HN.RT.bodies[w]
        if b == nil or not Body.isAlive(b) then return nil, r end
        return b, r
    end
    local p = getSpecificPlayer(0)
    if p == nil or Grudge.key(p) ~= w then return nil, nil end
    return p, nil
end

---------------------------------------------------------------------------
-- The sum
---------------------------------------------------------------------------

local function shows(front, r)
    if front == nil then return nil end
    if r ~= nil then
        local h = Fight.held[r.id]
        return { hp = Health.overall(r), down = HN.RT.walkState(r.id).down ~= nil, wd = h ~= nil and h.item ~= nil and 1 or 0, mine = 0 }
    end
    local s = Stance.testYou or Stance.you(front, HN.now())
    return { hp = s.hp, down = false, wd = s.weapon ~= nil and 1 or 0, mine = 0 }
end

-- How much there is in it for them to be with who. Returns the sum, the reason ("love", "need",
-- "fear"), and what stands against it: { loner, home, crowd, trust }.
function Party.weigh(rec, st, who, already)
    local now = Grudge.now()
    local front, fr = Party.front(who)
    local trust, love = Bond.trust(rec, who, now), Bond.love(rec, who, now)
    local need = Bond.need(rec, who, now) * Party.NEED
    local alone = Bond.SHORT.safety(rec) * Party.SAFE
    if Needs.level(rec, "hunger") >= 2 and Pack.food(rec) == nil or Needs.level(rec, "thirst") >= 2 and Pack.drink(rec, st) == nil then alone = alone + Party.EMPTY end
    local loner = (Traits.personality(rec, "loner") - 50) * Party.LONER
    local home = 0
    if rec.home ~= nil and not already and HN.Home.usable(rec, st) then home = Party.HOME + (rec.home.q or 0) * Party.HOME_Q end
    local l = Party.of(who)
    local crowd = (l ~= nil and #l or 0) * Party.CROWD
    if already then crowd = 0 end
    local v = trust + need + alone - loner - home - crowd
    if Party.more ~= nil then v = v + (HN.tryOnce("party.more", Party.more, rec, who) or 0) end
    local why = love >= need + alone and love > 0 and "love" or "need"
    local fear = Bond.fear(rec, who, now, shows(front, fr))
    if fear >= Bond.line(rec, "fear") and fear > v then v, why = fear, "fear" end
    return v, why, { loner = loner, home = home, crowd = crowd, trust = trust }
end

-- Would they come along? True and what for, or false and why not: "grudge", "loner", "home",
-- "others" (they are with somebody else, or somebody is with them), "dontknow".
function Party.would(rec, st, who, more)
    if rec.party ~= nil and rec.party.lost == nil and rec.party.w ~= who or Party.of(rec.id) ~= nil then return false, "others" end
    if you(who) and Defend.isHostile(rec, st) then return false, "dontknow" end
    local v, why, a = Party.weigh(rec, st, who)
    if Grey.over(rec, st, "party.join", v - Party.JOIN - (more or 0), Party.GREY, HN.now()) then return true, why end
    if Grudge.level(rec, who) > Grudge.goodLevel(rec, who) then return false, "grudge" end
    if v + a.home >= Party.JOIN and a.home >= a.loner then return false, "home" end
    if v + a.loner >= Party.JOIN and a.loner > 0 then return false, "loner" end
    return false, "dontknow"
end

---------------------------------------------------------------------------
-- Coming along, and parting
---------------------------------------------------------------------------

local function did(rec, w, what, why)
    Party.last = { id = rec.id, w = w, what = what, why = why, at = HN.now() }
    if Party.changed ~= nil then HN.tryOnce("party.changed", Party.changed, rec, w, what) end
end

function Party.join(rec, w, why)
    rec.party = { w = w, at = Places.now(), why = why }
    if rec.partyNo ~= nil then rec.partyNo[w] = nil end
    Party.touch()
    if rec.gr ~= nil and rec.gr[w] ~= nil then rec.gr[w].shy = nil end -- (no more keeping clear)
    if you(w) then
        local p = getSpecificPlayer(0)
        if p ~= nil then Talk.knowName(rec, p) end -- (nobody travels with a stranger)
    end
    Goals.news(rec.id)
    did(rec, w, "joins", why)
    HN.log(Store.fullName(rec) .. " comes along with " .. name(w) .. " (" .. why .. ")")
end

Party.PARTING = { love = "partlove", need = "partneed", fear = nil }
-- why: for the console. quiet: they say nothing.
function Party.leave(rec, why, quiet)
    local p = rec.party
    if p == nil then return end
    rec.party = nil
    HN.Order.free(rec.id) -- (v0.3.4)
    rec.partyNo = rec.partyNo or {}
    rec.partyNo[p.w] = Places.now()
    Party.touch()
    local body, st = HN.RT.bodies[rec.id], HN.RT.walk[rec.id]
    if st ~= nil then
        st.pk, st.pwait = nil, nil
        if st.goal ~= nil and st.goal.name == "company" then
            Goals.drop(st, "they part")
            if body ~= nil and rec.goalX ~= nil then Walk.halt(body, rec) end
        end
        local thought = Party.PARTING[p.why]
        if body ~= nil and not quiet and p.lost == nil and thought ~= nil then Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end
    end
    Goals.news(rec.id)
    did(rec, p.w, "leaves", why)
    HN.log(Store.fullName(rec) .. " is no longer with " .. name(p.w) .. ": " .. why)
end

-- Asked to wait here, or to come on again.
function Party.stay(rec, x, y, z)
    if rec.party == nil then return end
    rec.party.stay = x ~= nil and { x = math.floor(x), y = math.floor(y), z = math.floor(z) } or nil
    did(rec, rec.party.w, x ~= nil and "waits" or "comes")
    -- (seen in game: you walk off as you say it, and they had the next long walk with you in their legs
    -- already: they finished that first, 5 tiles on)
    local body, st = HN.RT.bodies[rec.id], HN.RT.walk[rec.id]
    if x ~= nil and body ~= nil and st ~= nil and st.goal ~= nil and st.goal.name == "company" and not Goals.urgent(st) then
        st.goal.keep = nil
        if rec.goalX ~= nil then Walk.halt(body, rec) end
    end
    Goals.news(rec.id)
end
-- Would they wait here alone? The shaky do not, at night.
function Party.waits(rec, st)
    return not (Goals.isNight() and Traits.personality(rec, "nerve") + Grey.own(rec, st, "party.waits") * 10 < 40 and rec.party ~= nil and rec.party.why ~= "fear")
end

-- Once a game hour: does it still hold? Returns true when they left.
function Party.check(rec, st, seen)
    local p = rec.party
    local w = p.w
    if you(w) == false and Store.get(w) == nil then return false end
    local now = Places.now()
    if p.lost ~= nil then
        if now - p.lost > Party.BACK_MIN then Party.leave(rec, "they never found each other again", true) return true end
        return false
    end
    local v, why = Party.weigh(rec, st, w, true)
    if why ~= p.why and v >= Party.STAY then p.why = why end
    if why == "fear" then
        local front, r = Party.front(w)
        local asleep = r ~= nil and HN.RT.walkState(w).asleep or r == nil and front ~= nil and front:isAsleep()
        if (asleep or Goals.isNight() and not seen) and ZombRand(1000) < Party.SLIP * 1000 then
            Party.leave(rec, "slips off while it can be done", true)
            return true
        end
        return false
    end
    local line = Party.STAY - (Traits.personality(rec, "loyalty") - 50) * Party.LOYAL
    if v >= line then return false end
    Party.leave(rec, p.why == "need" and "there is nothing in it for them any more" or "they have had enough")
    return true
end

---------------------------------------------------------------------------
-- The steps of those who are followed
---------------------------------------------------------------------------

-- (v0.3.3, seen in game: the one in front went into a house by a door, and a friend three steps
-- behind "knew no way in" and walked round the building to look for one) Where did a step lead in or
-- out of a building? The two squares, or nil. Two square reads for a step, up to five more at a door.
local function wentThrough(x0, y0, x1, y1, z)
    local cell = getCell()
    x0, y0, x1, y1 = math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1)
    if x0 == x1 and y0 == y1 or math.abs(x1 - x0) > 3 or math.abs(y1 - y0) > 3 then return nil end
    local a, b = cell:getGridSquare(x0, y0, z), cell:getGridSquare(x1, y1, z)
    if a == nil or b == nil or (a:getRoom() == nil) == (b:getRoom() == nil) then return nil end
    for order = 1, 2 do
        local x, y, from = x0, y0, a
        while x ~= x1 or y ~= y1 do
            local nx, ny = x, y
            if x ~= x1 and (order == 1 or y == y1) then nx = x + (x1 > x and 1 or -1) else ny = y + (y1 > y and 1 or -1) end
            local to = cell:getGridSquare(nx, ny, z)
            if to == nil or from:isBlockedTo(to) then break end
            if (from:getRoom() == nil) ~= (to:getRoom() == nil) then return x, y, nx, ny end
            x, y, from = nx, ny, to
        end
    end
    return nil
end
Party.wentThrough = wentThrough
Party.DOORS = 6                         -- ways in and out remembered on a track

local trails = {} -- with whom -> { first, last, x = { [n] }, y, z, movedAt }
Party.trails = trails

function Party.trail(now)
    if lists == nil then Party.of("") end
    for w in pairs(lists) do
        local front = Party.front(w)
        if front ~= nil then
            local x, y, z = front:getX(), front:getY(), math.floor(front:getZ())
            local t = trails[w]
            if t == nil then
                t = { first = 1, last = 0, x = {}, y = {}, z = {}, movedAt = now }
                trails[w] = t
            end
            local n = t.last
            local d2 = n > 0 and HN.dist2(x, y, t.x[n], t.y[n]) or 9
            if d2 > Party.JUMP * Party.JUMP then t.first = n + 1 end
            if d2 >= 1 or t.z[n] ~= z then
                if n >= t.first and t.z[n] == z then
                    local ax, ay, bx, by = wentThrough(t.x[n], t.y[n], x, y, z)
                    if ax ~= nil then
                        t.ways = t.ways or {}
                        t.wayN = (t.wayN or 0) + 1
                        t.ways[HN.mod(t.wayN, Party.DOORS) + 1] = { n = t.wayN, ax, ay, bx, by, z }
                    end
                end
                n = n + 1
                t.last, t.x[n], t.y[n], t.z[n], t.movedAt = n, x, y, z, now
                if n - t.first >= Party.STEPS then
                    t.x[t.first], t.y[t.first], t.z[t.first] = nil, nil, nil
                    t.first = t.first + 1
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Following
---------------------------------------------------------------------------

-- Do they know where the other is? Keeps in st.pk the last step they know of. Returns the
-- distance, or nil when they do not.
local function known(body, rec, st, w, front, t, now)
    if front == nil or t == nil then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local fx, fy, fz = front:getX(), front:getY(), math.floor(front:getZ())
    local d = math.sqrt(HN.dist2(x, y, fx, fy))
    local sees
    if you(w) then sees = st.seesPlayer == true else sees = Meet.sees(st, w, now) end
    if not sees and not (d <= Party.HEAR and math.abs(fz - z) <= 1) then return nil end
    if st.pk == nil then st.pk = {} end
    st.pk.n, st.pk.at = t.last, now
    -- (a door they see the other use is a door they know)
    if t.wayN ~= nil and st.pk.way ~= t.wayN then
        for i = 1, Party.DOORS do
            local q = t.ways[i]
            if q ~= nil and q.n > (st.pk.way or 0) then HN.tryOnce("party.learn", HN.Know.learnWay, rec, q[1], q[2], q[3], q[4], q[5]) end
        end
        st.pk.way = t.wayN
    end
    -- (v0.3.2, found in review: a companion ran your old laps of the house again before coming to
    -- you) near the other: what they walked before the last few steps is behind them both
    if d <= Party.CAUGHT_UP and fz == z then st.pk.me = math.max(st.pk.me or 0, t.last - math.ceil(d) - 3, t.first) end
    return d, fz ~= z
end

local function pace(body, st, g, want)
    want = math.min(want, Breath.maxPace(st))
    if g.pace == want then return end
    g.pace, g.paceSt, g.paceBody = want, st, body
    HN.tryOnce("party.pace", Body.setPace, body, want)
end
-- The goal is put down (a fright, a meal, parted): back to a walk, unless something else has set
-- their pace since.
local function easy(g)
    local st, body = g.paceSt, g.paceBody
    if st == nil then return end
    st.ease = nil
    if body ~= nil and body:getCurrentSquare() ~= nil then HN.tryOnce("party.stride", Body.setStride, body, st, 1) end
    g.keep = nil
    if g.quiet then
        g.quiet = nil
        if body ~= nil and body:getCurrentSquare() ~= nil then HN.tryOnce("party.quiet", Body.setQuiet, body, false) end
    end
    local rec = g.rec -- (and they stop, if it was our walk they were on)
    if rec ~= nil and rec.goalX ~= nil and rec.goalX == g.tx and rec.goalY == g.ty and not Goals.urgent(st) and body:getCurrentSquare() ~= nil then Walk.halt(body, rec) end
    if g.pace == nil or g.pace == 0 then return end
    g.pace = nil
    if not Goals.urgent(st) and body:getCurrentSquare() ~= nil then HN.tryOnce("party.pace", Body.setPace, body, 0) end
end

Party.setPace = pace
-- (v0.3.4) Is whoever is followed on the move?
function Party.moving(w, now) return trails[w] ~= nil and trails[w].movedAt ~= nil and now - trails[w].movedAt < 900 end
-- (v0.3.4) They were called: from where the other is now, whether they see them or not.
function Party.heard(st, w)
    local t = trails[w]
    if t == nil or t.last < t.first then return end
    if st.pk == nil then st.pk = {} end
    st.pk.n, st.pk.at = t.last, HN.now()
    if st.goal ~= nil then st.goal.lostAt = nil end
end

local function go(body, rec, st, g, x, y, z)
    Goals.go(body, rec, st, g, math.floor(x), math.floor(y), z)
    g.orders = (g.orders or 0) + 1
end

-- Their place: exactly so far back along the steps, from where the other is now (fx, fy; nil: from
-- the last step). Returns the spot, its floor, and the number of the step it lies next to.
local function place(t, last, gap, fx, fy)
    local n, left = last, gap
    local x, y = fx or t.x[last], fy or t.y[last]
    while left > 0 do
        local s = math.sqrt(HN.dist2(x, y, t.x[n], t.y[n]))
        if s >= left then
            return x + (t.x[n] - x) * left / s, y + (t.y[n] - y) * left / s, t.z[n], n
        end
        left = left - s
        x, y = t.x[n], t.y[n]
        if n <= t.first then break end
        n = n - 1
    end
    return x, y, t.z[n], n
end
Party.place = place

-- A step on the trail that is at a door is no place to stand about: on past it, or back from it.
local function doorAt(t, n)
    local cell = getCell()
    local a = cell:getGridSquare(math.floor(t.x[n]), math.floor(t.y[n]), t.z[n])
    if a == nil then return false end
    for k = -1, 1, 2 do
        local m = n + k
        if m >= t.first and m <= t.last and t.z[m] == t.z[n] then
            local b = cell:getGridSquare(math.floor(t.x[m]), math.floor(t.y[m]), t.z[m])
            if b ~= nil and b ~= a and a:getDoorTo(b) ~= nil then return true end
        end
    end
    return false
end
local function clearOf(t, n)
    for k = 0, 3 do
        if n + k < t.last and not doorAt(t, n + k) then return n + k end
    end
    for k = 1, 4 do
        if n - k >= t.first and not doorAt(t, n - k) then return n - k end
    end
    return n
end

-- You walk into somebody you are with: they get out of your way, to the side. Whatever they are
-- doing on their feet; not at a tap, a cupboard, or asleep.
function Party.aside(body, rec, st, front, now)
    if st.pasideAt ~= nil and now - st.pasideAt < 1500 then return false end
    local g = st.goal
    if rec.goalX ~= nil and (g == nil or g.name ~= "company") or Goals.busy(st) or st.asleep or g ~= nil and (g.useAt ~= nil or g.lying ~= nil) then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local fx, fy = front:getX(), front:getY()
    local dx, dy = front:getForwardDirectionX(), front:getForwardDirectionY()
    if (x - fx) * dx + (y - fy) * dy < 0 then return false end -- (behind you: not in the way)
    local best, bestS = nil, nil
    for ox = -2, 2 do
        for oy = -2, 2 do
            local sq = (ox ~= 0 or oy ~= 0) and getCell():getGridSquare(math.floor(x) + ox, math.floor(y) + oy, z) or nil
            if sq ~= nil and Body.isStandable(sq) then
                local rx, ry = math.floor(x) + ox + 0.5 - fx, math.floor(y) + oy + 0.5 - fy
                local along, off = rx * dx + ry * dy, math.abs(rx * dy - ry * dx)
                -- (off your line, and not far to go)
                local s = math.min(off, 1.6) * 2 - math.sqrt(ox * ox + oy * oy) * 0.5 - (along < 0 and 0.6 or 0)
                if off >= 0.9 and (bestS == nil or s > bestS) and HN.Tend.open(body:getCurrentSquare(), sq) then best, bestS = sq, s end
            end
        end
    end
    if best == nil then return false end
    st.pasideAt = now
    if g ~= nil and g.goal.own ~= nil then Goals.go(body, rec, st, g, best:getX(), best:getY(), z) else Walk.go(body, rec, st, best:getX(), best:getY(), z, nil, nil, "out of your way") end
    did(rec, rec.party.w, "aside")
    return true
end

-- Where on the steps are they themselves? The latest step right beside them (Party.BESIDE): the
-- other may have turned back or walked rings, and what lies before that need not be walked again.
-- With none that close, the nearest one within three tiles. Nil when they are off the track.
local function mine(st, t, x, y, z, upTo)
    local k = st.pk
    if k == nil then return nil end
    local best, bestD, latest = nil, 9, nil
    for i = math.max(t.first, k.me or t.first), upTo do
        if t.z[i] == z then
            local d = HN.dist2(x, y, t.x[i], t.y[i])
            if d < bestD then best, bestD = i, d end
            if d <= Party.BESIDE * Party.BESIDE then latest = i end
        end
    end
    k.me = latest or best or k.me
    return latest or best
end
Party.mine = mine

-- (v0.3.3) On the move and about in their place. Asked four times a second (Form.drive), so it
-- looks like walking with somebody and not like being sent from spot to spot:
--   * their walk goes on to a point well ahead of their place (Form.onward) and is only given
--     afresh when it nearly runs out, or their way has turned: every new order is a hitch;
--   * they hold their place by the length of their stride, and jog only from well behind;
--   * ahead of their place they let it come to them. When the others turn right about they do not
--     run round to change places: they stand, out of the way, till the others are past.
Party.STRIDE, Party.LONG_STRIDE = 0.22, 1.28 -- for each tile behind; the longest
Party.JOG_AT, Party.JOG_TO = 3, 0.6   -- jog from so far behind their place, until this near
Party.PAST = 0.7                      -- going by somebody, and this far behind their place: at a jog
Party.HOLD = 0.9                      -- this far ahead of it they stand
Party.HUNG_MS = 1500                  -- getting nowhere for so long: a while by the steps
function Party.keep(body, rec, st, g, f, off, w, front, fr, d, creeps, now, x, y, z)
    g.keep = now
    st.ease = nil
    local lag = (f.x - x) * f.dx + (f.y - y) * f.dy   -- (over 0: behind it)
    local sx, sy = f.x - x - f.dx * lag, f.y - y - f.dy * lag -- (to one side of it)
    local aside = math.sqrt(sx * sx + sy * sy)
    -- (out to a flank they hurry, from wherever they are: it is no use when the rest are there already)
    if f.flank and aside > 1.5 then lag = math.max(lag, aside + 1) end
    -- getting nowhere? (a fence, a tree, somebody in the way)
    if g.hx == nil or HN.dist2(x, y, g.hx, g.hy) > 0.16 or rec.goalX == nil or st.held ~= nil then g.hx, g.hy, g.hAt = x, y, now
    elseif now - g.hAt > Party.HUNG_MS then
        g.hAt, g.hx, g.px = now, nil, nil
        st.formOff = now + 3500
        HN.Form.count.hung = HN.Form.count.hung + 1
        return nil
    end
    local function stand()
        pace(body, st, g, 0)
        Body.setStride(body, st, 1)
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        g.px, g.hx = nil, nil
    end
    if lag < -Party.HOLD then
        -- (in the way of the one in front, who comes this way: a step to their own side)
        if aside > 0.8 and lag > -8 and (g.sideAt == nil or now - g.sideAt > 2500) then
            local k = math.min(aside, 2.5)
            local got = HN.Form.room(x, y, z, sx / aside, sy / aside, k)
            if got >= 0.8 then
                g.sideAt = now
                pace(body, st, g, 0)
                Body.setStride(body, st, 1)
                g.px = nil
                go(body, rec, st, g, x + sx / aside * got, y + sy / aside * got, z)
                return nil
            end
        end
        if g.sideAt ~= nil and now - g.sideAt < 1500 then return nil end
        stand()
        return nil
    end
    -- (the last of them looks behind now and then, and catches up again)
    if f.guard and lag < 1.6 then
        if g.lookAt == nil then g.lookAt = now + HN.Form.LOOK_MS / 2 end
        if now >= g.lookAt then
            if now < g.lookAt + HN.Form.LOOK_FOR then
                if rec.goalX ~= nil then
                    stand()
                    body:faceLocationF(x - f.dx * 5, y - f.dy * 5)
                end
                return nil
            end
            g.lookAt = now + HN.Form.LOOK_MS
        end
    end
    local cur = g.pace or 0
    local with = HN.Pace.of(front, fr)
    local want = with
    if with == 0 then want = lag > (cur > 0 and Party.JOG_TO or Party.JOG_AT) and 1 or 0
    elseif lag < -0.3 then want = 0 end
    if f.sx ~= nil and lag > Party.PAST then want = math.max(want, 1) end -- (v0.3.6: going by somebody: a few quick steps)
    if HN.Order.runs(st) and off > 1.5 then want = 2 end -- (v0.3.4: "Run!")
    want = math.min(want, Breath.maxPace(st))
    if creeps or want > 0 and not HN.Pace.runs(rec) then want = 0 end
    if lag > 1 then HN.tryOnce("pace.call", HN.Pace.call, body, rec, st, w, front, fr, d, now) end
    pace(body, st, g, want)
    -- (as fast as the one in front really goes, and a little more or less for each tile)
    local k, ease = 1, nil
    if want == 0 then
        k, ease = HN.Pace.stride(math.max(0.35, math.min(1, (f.speed or HN.Pace.WALK) / HN.Pace.WALK)) + lag * Party.STRIDE)
        k = math.min(k, Party.LONG_STRIDE)
    end
    st.ease = ease
    -- (eased into: no sudden change)
    local old = st.stride or 1
    Body.setStride(body, st, old + (k - old) * 0.5)
    -- the walk itself (nearer when they have to come over to one side)
    local reach = aside > 0.8 and HN.Form.GO_SIDE or HN.Form.GO
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    local again = ended and (g.goAt == nil or now - g.goAt >= 500)
    if not ended then
        local gx, gy = g.tx + 0.5 - x, g.ty + 0.5 - y
        local left = math.sqrt(gx * gx + gy * gy)
        -- (nearly there, or that way no longer leads to where their place will be)
        local bx, by = f.x + f.dx * reach - x, f.y + f.dy * reach - y
        local far = math.sqrt(bx * bx + by * by)
        local cos = left > 0.3 and far > 0.3 and (gx * bx + gy * by) / (left * far) or 1
        again = left < 1.6 or cos < 0.96 and (g.goAt == nil or now - g.goAt >= 700)
    end
    if (f.sx ~= nil) ~= (g.past == true) then g.past, again = f.sx ~= nil or nil, true end -- (v0.3.6: out to go by somebody, or back in: at once, not when this walk runs out)
    if again then
        local gx, gy = HN.Form.onward(f, reach)
        g.px, g.py, g.pz, g.goAt, g.fails = gx, gy, z, now, 0
        if HN.dist2(gx, gy, x, y) > 1 then go(body, rec, st, g, gx, gy, z) end
    end
    return nil
end

-- (v0.3.3) A halt: to their place in the ring, and look outward. When nothing is about they have
-- time for things of their own after a while, as ever.
function Party.ring(body, rec, st, g, f, w, t, now, x, y)
    pace(body, st, g, 0)
    local off = math.sqrt(HN.dist2(x, y, f.x, f.y))
    if st.pasideAt ~= nil and now - st.pasideAt < 3000 then return nil end
    -- (v0.3.7, seen in game: the one who was to hold a door stopped two steps short of it) To the very
    -- square: a walk of HN_Walk's is over a tile before it.
    -- (Four tries at one square; then what is near is near enough. Not g.stepAt: that is Goals.endStep's.)
    if g.sqX ~= f.x or g.sqY ~= f.y then g.sqX, g.sqY, g.sqN, g.sqAt = f.x, f.y, 0, nil end
    local toSquare = f.kind == "door" and off > 0.6 and off <= 2.5 and g.sqN < 4
    if toSquare and (g.sqAt == nil or now - g.sqAt >= 1500) then
        local sq = getCell():getGridSquare(math.floor(f.x), math.floor(f.y), f.z)
        if sq ~= nil and Body.isStandable(sq) then
            g.sqAt, g.sqN, g.px, g.ringTries = now, g.sqN + 1, nil, 0
            HN.Way.stepTo(body, rec, sq)
            return nil
        end
    end
    if toSquare then return nil end -- (on that step)
    if off <= HN.Form.BAND or g.ringTries ~= nil and g.ringTries >= 3 then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        if g.ringAt == nil or now - g.ringAt >= 5000 then
            g.ringAt = now
            body:faceLocationF(x + f.dx * 5, y + f.dy * 5)
        end
        if now - t.movedAt >= Party.RING_MS and not HN.Form.alert(w) and not HN.Pace.waits(w) then return "keeps " .. name(w) .. " company" end
        return nil
    end
    g.ringAt = nil
    local moved = g.px == nil or HN.dist2(g.px, g.py, f.x, f.y) >= 1
    if moved or rec.goalX == nil and now - (g.goAt or 0) >= 1500 then
        g.ringTries = moved and 0 or (g.ringTries or 0) + 1
        g.px, g.py, g.pz, g.goAt = f.x, f.y, f.z, now
        go(body, rec, st, g, f.x, f.y, f.z)
    end
    return nil
end

-- (v0.3.3) Between two looks of the goal: those who keep a place, four times a second (Form.drive).
function Party.drive(id, w, t, front, fr, now)
    local rec, st, body = Store.get(id), HN.RT.walk[id], HN.RT.bodies[id]
    local g = st ~= nil and st.goal or nil
    if g == nil or g.keep == nil or g.name ~= "company" or body == nil or rec == nil or rec.party == nil or rec.party.stay ~= nil or Goals.busy(st) or now - g.keep > 1600 or now - g.keep < 100 then return end
    if st.turn ~= nil and HN.Turns.fresh(st.turn, now) or st.pasideAt ~= nil and now - st.pasideAt < HN.Way.STAY_MS then return end
    if now - t.movedAt >= 900 then -- (they have stopped: so do they, at once)
        if g.stopped ~= t.last and not HN.Turns.atDoor(body) then -- (not in a doorway: on to where they are out of it)
            g.stopped = t.last
            pace(body, st, g, 0)
            Body.setStride(body, st, 1)
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            g.px = nil
        end
        return
    end
    local z = math.floor(body:getZ())
    local f = HN.Form.spot(rec, st, w, t, front)
    if f == nil or f.kind == "ring" or f.stand or f.z ~= z then return end
    local x, y = body:getX(), body:getY()
    local off = math.sqrt(HN.dist2(x, y, f.x, f.y))
    if off > HN.Form.FAR + (f.flank and 4 or 0) then return end
    Party.keep(body, rec, st, g, f, off, w, front, fr, math.sqrt(HN.dist2(x, y, front:getX(), front:getY())), g.quiet == true, now, x, y, z)
    if st.walkNow ~= (st.ease or 1) then st.walkNow = st.ease or 1 HN.RT.paceNow(id, now) end
end

-- The goal in hand, once a second. Returns nil while it goes on, or the words when it is over.
function Party.follow(body, rec, st, g, now)
    local p = rec.party
    if p == nil then return "is on their own" end
    if st.turn ~= nil and HN.Turns.fresh(st.turn, now) then return nil end -- (v0.3.2: at a door, somebody else first)
    if st.pasideAt ~= nil and now - st.pasideAt < HN.Way.STAY_MS then return nil end -- (v0.3.3: they have just made room for you)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    g.paused, g.rec, g.paceSt, g.paceBody = false, rec, st, body
    if st.part ~= nil then g.keep = nil return nil end -- (v0.3.7: in for a friend, HN_Stand)
    if st.ord ~= nil and HN.Order.own(body, rec, st, g, now) then return nil end -- (v0.3.4: what they were asked to do)
    if p.stay ~= nil then
        g.keep = nil -- (v0.3.4: or they walk on in their shape first)
        pace(body, st, g, 0)
        local s = p.stay
        if HN.dist2(x, y, s.x + 0.5, s.y + 0.5) > 9 or s.z ~= z then
            if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 4000) then
                g.goAt = now
                go(body, rec, st, g, s.x, s.y, s.z)
            end
        end
        return nil
    end
    local w = p.w
    local front, fr = Party.front(w)
    local t = trails[w]
    if t == nil or t.last < t.first then return nil end
    local d, floor = known(body, rec, st, w, front, t, now)
    if d ~= nil and HN.Ride ~= nil then -- (v0.3.42: the one they are with sits in a car, and they know where: seen, or heard close by)
        local car, over = HN.Ride.step(body, rec, st, g, front, fr, now)
        if car then return over end
    end
    local last = t.last
    if d == nil then
        -- (out of sight: on to where the steps led, and a little further)
        local n = st.pk ~= nil and st.pk.n or nil
        if n == nil or n < t.first then n = t.first end
        last = math.min(t.last, n + Party.FURTHER)
        if g.lostAt == nil then g.lostAt = now end
        if now - g.lostAt > Party.LOST_MS then
            p.lost = Places.now()
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            Talk.say(rec.id, body, Talk.wording("lostyou", Talk.manner(rec, st)))
            did(rec, w, "lost")
            return "has lost " .. name(w)
        end
    else g.lostAt = nil end
    local still = now - t.movedAt >= 2000
    local gap = (p.gap == "close" and Party.CLOSE or Party.GAP) + (rank(rec) - 1) * Party.EACH
    -- creep with one who creeps
    local creeps = fr == nil and front ~= nil and front:isSneaking() == true
    if creeps ~= (g.quiet == true) then
        g.quiet, g.paceSt, g.paceBody = creeps or nil, st, body
        HN.tryOnce("party.quiet", Body.setQuiet, body, creeps)
    end
    if HN.Flank ~= nil and HN.tryOnce("flank.step", HN.Flank.step, body, rec, st, g, w, front, not floor and d or nil, creeps, now) == true then return nil end -- (v0.3.9: a post of their own out on the flank)
    st.ease = HN.Pace.ON and HN.Pace.EASY or nil -- (v0.3.2: in their place they walk easier)
    -- (v0.3.3) their place in the shape the others walk in (HN_Form)
    local f = d ~= nil and not floor and HN.tryOnce("form.spot", HN.Form.spot, rec, st, w, t, front) or nil
    if f ~= nil and (f.kind == "ring" or f.stand and still) then return Party.ring(body, rec, st, g, f, w, t, now, x, y) end
    if f ~= nil and f.kind ~= "ring" and still and now - t.movedAt < HN.Form.HALT_MS + 1000 and not HN.Turns.atDoor(body) then return nil end -- (a halt? a moment, then they know)
    if st.formOff ~= nil and now < st.formOff then
        Body.setStride(body, st, 1)
        f = nil
    end
    if f ~= nil and f.kind ~= "ring" and not still and f.z == z then
        local off = math.sqrt(HN.dist2(x, y, f.x, f.y))
        if off <= HN.Form.FAR + (f.flank and 4 or 0) then
            return Party.keep(body, rec, st, g, f, off, w, front, fr, d, creeps, now, x, y, z)
        end
        gap = f.back
    end
    g.keep = nil
    if st.stride ~= nil then Body.setStride(body, st, 1) end
    if d ~= nil and not floor and d <= gap + 0.8 then
        -- there: stand
        pace(body, st, g, 0)
        if st.pasideAt ~= nil and now - st.pasideAt < 3000 then return nil end
        -- (v0.3.3: not in a doorway: on through it, or back out of it, whichever has room)
        if still and HN.Turns.atDoor(body) then
            local at = mine(st, t, x, y, z, t.last) or t.last
            local m = nil
            for k = 1, 5 do
                for s = 1, -1, -2 do
                    local i = at + s * k
                    if m == nil and i >= t.first and i <= t.last and t.z[i] == z and not HN.Turns.nearDoor(t.x[i], t.y[i], z) and HN.dist2(t.x[i], t.y[i], front:getX(), front:getY()) >= 1 then m = i end
                end
            end
            if m ~= nil then
                if rec.goalX == nil and (g.outAt == nil or now - g.outAt > 2000) then
                    local sq = getCell():getGridSquare(math.floor(t.x[m]), math.floor(t.y[m]), t.z[m])
                    if sq ~= nil then
                        g.outAt = now
                        HN.Way.stepTo(body, rec, sq)
                    end
                end
                return nil
            end
        end
        if still and rec.goalX ~= nil then Walk.halt(body, rec) end
        if still and now - t.movedAt >= Party.IDLE_MS and not HN.Form.alert(w) then return "keeps " .. name(w) .. " company" end
        return nil
    end
    local tx, ty, tz, n = place(t, last, d ~= nil and gap or 0, d ~= nil and front:getX() or nil, d ~= nil and front:getY() or nil)
    if still and d ~= nil then
        local m = clearOf(t, n)
        if m ~= n or doorAt(t, n) then tx, ty, tz = t.x[m], t.y[m], t.z[m] end
    end
    local behind = math.sqrt(HN.dist2(x, y, tx, ty))
    if d ~= nil and not floor and d < math.sqrt(HN.dist2(tx, ty, front:getX(), front:getY())) then return nil end -- (nearer than their place already)
    -- (v0.3.2) a long way back along the steps: by the steps, not straight at the place
    local me = mine(st, t, x, y, z, n)
    if me ~= nil and n - me > Party.ALONG then
        behind = math.max(behind, n - me)
        -- (a step that lies where they stand already takes them nowhere: the next that does not)
        local m = me + Party.ALONG
        while m < n and t.z[m] == z and HN.dist2(x, y, t.x[m], t.y[m]) < 4 do m = m + 1 end
        if m < n then tx, ty, tz = t.x[m], t.y[m], t.z[m] end
    end
    if behind > 0.5 then st.ease = nil end
    local want = HN.Pace.behind(front, fr, behind, g.pace or 0, not still)
    if front == nil then want = behind > HN.Pace.JOG and 1 or 0 end
    if HN.Order.runs(st) and behind > 1.5 then want = 2 end -- (v0.3.4)
    if creeps or want > 0 and not HN.Pace.runs(rec) then want = 0 end
    if d ~= nil and not still then HN.tryOnce("pace.call", HN.Pace.call, body, rec, st, w, front, fr, d, now) end
    pace(body, st, g, want)
    local moved = g.px == nil or HN.dist2(g.px, g.py, tx, ty) >= 4 or g.pz ~= tz
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    if behind <= 1.1 and tz == z then return nil end
    if moved or (ended and (g.goAt == nil or now - g.goAt >= 2500)) then
        if ended and not moved then g.fails = (g.fails or 0) + 1 else g.fails = 0 end
        if g.fails >= 5 then -- (no way there for them: over a fence, through a window you came by)
            g.fails = 0
            if d == nil or d > Party.LEASH then
                p.lost = Places.now()
                Talk.say(rec.id, body, Talk.wording("cantfollow", Talk.manner(rec, st)))
                did(rec, w, "lost", "no way")
                return "can't get to where " .. name(w) .. " went"
            end
        end
        g.px, g.py, g.pz, g.goAt = tx, ty, tz, now
        go(body, rec, st, g, tx, ty, tz)
    end
    return nil
end

-- (v0.3.2, seen in game: the one in front stood waiting for a friend, and the friend, five tiles
-- off, took them for standing about and did the same) Are they waited for, and not there yet?
-- Then they come all the way.
local function waited(rec, d)
    local fst = Store.get(rec.party.w) ~= nil and HN.RT.walk[rec.party.w] or nil
    return fst ~= nil and fst.pwait ~= nil and (d == nil or d > Party.GAP + (rank(rec) - 1) * Party.EACH + 0.8)
end

-- The score of keeping company.
function Party.score(rec, st, nowMin, x, y)
    local p = rec.party
    if p == nil or p.lost ~= nil or st == nil or st.asleep or not Party.ON then return 0 end
    if st.part ~= nil then return Party.SCORE end
    if HN.Ask.seeks(st) then return 0 end -- (v0.3.4: asked to look round)
    if p.stay ~= nil then return Party.SCORE end
    local front, fr = Party.front(p.w)
    local t = trails[p.w]
    if front == nil or t == nil then return 0 end
    if HN.Ride ~= nil and HN.Ride.calls(rec, st, front, fr) then return Party.SCORE end -- (v0.3.42: you sit in a car, and wait for them)
    if waited(rec, st.pd) or HN.Order.busy(st) then return Party.SCORE end
    if st.scout ~= nil and st.scout.lines == nil then return Party.SCORE end -- (v0.3.8, seen in game: back from scouting, they stood seven tiles off for two minutes and said nothing)
    if st.pd ~= nil and st.pd <= Party.NEAR and HN.now() - t.movedAt >= (HN.Form.rings(p.w) and Party.RING_MS or Party.IDLE_MS) and not HN.Form.alert(p.w) then return 0 end
    return Party.SCORE
end

Goals.add({
    name = "company", kind = "company", word = "company", keep = 15,
    score = Party.score,
    own = Party.follow, ownStop = easy,
    setOut = function(rec) return rec.party.stay ~= nil and "waits where they were asked to" or "keeps with " .. name(rec.party.w) end,
})
-- With somebody, they do not go off home, look for one, or shop three streets away.
Party.NOT = { gohome = true, findhome = true, stash = true }
Goals.mayHook = function(rec, st, goal)
    local p = rec.party
    return p == nil or p.lost ~= nil or not Party.NOT[goal.name]
end
Stock.reachHook = function(rec, r)
    local p = rec.party
    if p == nil or p.lost ~= nil then return r end
    return math.min(r, Party.REACH)
end

---------------------------------------------------------------------------
-- Once a second (HN_Runtime, before the goals)
---------------------------------------------------------------------------

-- What two who are together tell each other.
function Party.tell(from, to, st, tost, nowMin)
    local trust, n = Bond.trust(from, to.id), 0
    if trust < 0 then return 0 end
    if trust >= Party.TRUTH and from.places ~= nil then
        for i = 1, #from.places do
            local e = from.places[i]
            local has = false
            for _, q in ipairs(to.places or {}) do if q.k == e.k and q.b == e.b and (q.b ~= nil or HN.dist2(q.x, q.y, e.x, e.y) < 9) then has = true break end end
            if not has and e.no == nil and n < 6 then
                local c = Places.remember(to, e.k, e.x, e.y, e.z, e.sx, e.sy, e.b, nowMin)
                c.q, c.w, c.told = e.q, e.w, from.id
                n = n + 1
            end
        end
    end
    local d = st.dz
    if d ~= nil then
        local wnow = Flee.worldMinutes()
        for s = 1, Flee.DANGER_SPOTS do
            local t = d.t[s]
            if t ~= nil and wnow - t < Flee.dangerMinutes(from, d.n[s]) and Flee.dangerOn(to, tost, wnow, d.z[s], d.x[s], d.y[s], d.x[s], d.y[s], 4) == nil then
                Flee.danger(to, tost, t, d.x[s], d.y[s], d.z[s], d.n[s])
                n = n + 1
            end
        end
    end
    return n
end
function Party.share(rec, st, o, ost, nowMin)
    local n = Party.tell(rec, o, st, ost, nowMin) + Party.tell(o, rec, ost, st, nowMin)
    if n > 0 then HN.log(Store.fullName(rec) .. " and " .. Store.fullName(o) .. " tell each other what they know (" .. n .. " thing(s))") end
    return n
end

function Party.step(body, rec, st, now)
    if not Party.ON then return end
    local p = rec.party
    if p ~= nil then
        local w = p.w
        local front, fr = Party.front(w)
        if (fr == nil and not you(w)) or (front ~= nil and fr == nil and front:isDead()) then return Party.leave(rec, "the other is gone", true) end
        if st.feud ~= nil and st.feud.w == w or st.foe ~= nil and st.foe.who == w or st.away ~= nil and st.away.who == w then return Party.leave(rec, "they turned on each other", true) end
        local d, floor = known(body, rec, st, w, front, trails[w], now)
        st.pd = d
        if d ~= nil and d < 1.2 and not floor and fr == nil and not HN.Way.ON and front:isPlayerMoving() == true and Party.aside(body, rec, st, front, now) then return end
        local nowMin = Places.now()
        if p.lost ~= nil then
            if d ~= nil and d <= 15 then
                p.lost = nil
                Talk.say(rec.id, body, Talk.wording("foundyou", Talk.manner(rec, st)))
                HN.log(Store.fullName(rec) .. " has found " .. name(w) .. " again")
                did(rec, w, "found")
                Goals.news(rec.id)
            end
        elseif p.stay == nil and (st.goal == nil or st.goal.name ~= "company") and not Goals.busy(st) then
            local t = trails[w]
            local moving = t ~= nil and now - t.movedAt < 1500
            if (d == nil or floor or d > Party.LEASH or (moving and d > Party.LEASH_MOVE) or waited(rec, d)) and (st.pnews == nil or now - st.pnews > 3000) then
                st.pnews = now
                Goals.news(rec.id)
            end
        end
        if st.pcheck == nil or nowMin - st.pcheck >= 60 then
            local first = st.pcheck == nil
            st.pcheck = nowMin
            if not first and Party.check(rec, st, d ~= nil) then return end
        end
        if fr ~= nil and d ~= nil and d <= 6 and (st.pshare == nil or nowMin - st.pshare >= Party.SHARE_MIN) then
            st.pshare = nowMin
            HN.tryOnce("party.share", Party.share, rec, st, fr, HN.RT.walkState(w), nowMin)
        end
        return
    end
    HN.tryOnce("pace.lead", HN.Pace.lead, body, rec, st, Party.of(rec.id), now) -- (v0.3.2)
    if st.ppl ~= nil and (st.plook == nil or now >= st.plook) then
        st.plook = now + Party.LOOK_MS
        if Stance.quiet() and not Party.testing then return end
        HN.tryOnce("party.look", Party.look, body, rec, st, now)
    end
end

---------------------------------------------------------------------------
-- Survivors with each other
---------------------------------------------------------------------------

local function mayPair(rec, st, id, now)
    if Stance.toward(st, id) ~= "ease" then return false end
    if rec.partyNo ~= nil and rec.partyNo[id] ~= nil and Places.now() - rec.partyNo[id] < Party.AGAIN_MIN then return false end
    local m = Meet.met(rec, id)
    return m ~= nil and ((m.n or 1) > 1 or Places.now() - m.f >= Party.KNOWN)
end
-- Who of two would lead?
function Party.leader(rec)
    return Traits.personality(rec, "ambition") + Traits.personality(rec, "nerve") * 0.5 + (Party.of(rec.id) ~= nil and 200 or 0)
end

-- Is there anybody to go along with? The people they see now.
function Party.look(body, rec, st, now)
    if Goals.busy(st) or st.asleep then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    for id, e in pairs(st.ppl) do
        local o, ost = Store.get(id), HN.RT.walk[id]
        if o ~= nil and ost ~= nil and HN.RT.bodies[id] ~= nil and now - e.at <= Meet.FORGET_MS and e.z == z and HN.dist2(x, y, e.x, e.y) <= Party.LOOK_R * Party.LOOK_R
            and not (Goals.busy(ost) or ost.asleep) and mayPair(rec, st, id, now) and mayPair(o, ost, rec.id, now) then
            -- (somebody who is with a third already: it is that one they would go along with)
            local lead, fol, lst, fst = rec, o, st, ost
            if o.party == nil and Party.leader(o) > Party.leader(rec) then lead, fol, lst, fst = o, rec, ost, st end
            if o.party ~= nil then lead = nil end
            if lead ~= nil and Party.of(fol.id) == nil and fol.party == nil then
                local ok, why = Party.would(fol, fst, lead.id)
                local v = Party.weigh(lead, lst, fol.id)
                if ok and Grey.over(lead, lst, "party.join", v - Party.JOIN, Party.GREY, now) then
                    Party.join(fol, lead.id, why)
                    local lb = HN.RT.bodies[lead.id]
                    if lb ~= nil then Talk.say(lead.id, lb, Talk.wording("comealong", Talk.manner(lead, lst))) end
                    return fol.id
                end
                rec.partyNo = rec.partyNo or {}
                rec.partyNo[id] = Places.now()
            end
        end
    end
    return nil
end

-- Far away: where the one they are with is (HN_Paper, once a game hour, when both are on paper).
function Party.onPaper(rec)
    local p = rec.party
    if p == nil or rec.ride ~= nil then return end -- (v0.3.42: in the car with them, body or none)
    local o = Store.get(p.w)
    if o == nil then
        if not you(p.w) then return Party.leave(rec, "the other is gone", true) end
        if p.lost == nil and p.stay == nil then p.lost = Places.now() end -- (you went off where they could not follow)
        if p.lost ~= nil and Places.now() - p.lost > Party.BACK_MIN then Party.leave(rec, "they never found each other again", true) end
        return
    end
    if HN.RT.bodies[p.w] ~= nil or rec.pp ~= nil then return end
    local q = o.pp
    if q ~= nil and q.x ~= nil then rec.x, rec.y, rec.z = q.x, q.y, q.z or 0 else rec.x, rec.y, rec.z = o.x, o.y, o.z end
    p.lost = nil
end

---------------------------------------------------------------------------
-- Who else asks
---------------------------------------------------------------------------

-- Those they are with are somebody to run to and stand beside, friend or not.
local allies = Flee.alliesHook
Flee.alliesHook = function(rec, st, now, add)
    if allies ~= nil then allies(rec, st, now, add) end
    local p = rec.party
    if p ~= nil and p.lost == nil and p.why ~= "fear" and you(p.w) and st.seenX ~= nil and st.seenAt ~= nil and now - st.seenAt <= Flee.ALLY_SEEN_MS and not Bond.friend(rec, p.w) and not Flee.trustPlayer[rec.id] then
        add(st.seenX, st.seenY, st.seenZ or 0, "you")
    end
    if st.ppl == nil or (p == nil and Party.of(rec.id) == nil) then return end
    for id, e in pairs(st.ppl) do
        if now - e.at <= Flee.ALLY_SEEN_MS and Party.with(rec, id) and not Bond.friend(rec, id) then add(e.x, e.y, e.z, name(id)) end
    end
end

function Party.describe(rec, me)
    local out = {}
    local p = rec.party
    if p ~= nil then
        out[1] = "Goes along with " .. (p.w == me and "you" or name(p.w)) .. " (" .. (p.why == "love" and "out of fondness" or p.why == "fear" and "out of fear" or "for what there is in it") .. ")" .. (p.lost ~= nil and "; lost them" or p.stay ~= nil and "; waits where asked" or "")
    end
    local l = Party.of(rec.id)
    if l ~= nil then
        local n = {}
        for i = 1, #l do n[i] = name(l[i]) end
        out[#out + 1] = "With them: " .. table.concat(n, ", ")
    end
    return out
end

-- Somebody is gone from the world: the lists are made afresh.
local remove = Store.remove
Store.remove = function(id)
    remove(id)
    Party.touch()
end

function Party.reset()
    lists = nil
    for k in pairs(trails) do trails[k] = nil end
end

return Party
