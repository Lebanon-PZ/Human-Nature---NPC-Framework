-- HN_Ask.lua (v0.3.4): the useful things you can ask of the people with you. (Joe, 2026-12-24:
-- "Useful commands too not just RTS fluff".) HN_Order carries the asking (heard or not, how
-- soon); this file has what they then do, and all of it is a thing they could do already:
--
--   tend     somebody who will (HN_Tend.would: trust, kindness, what they have for it) comes over
--            and sees to your wounds.
--   feed     somebody who will (HN_Give.would) brings you food, or water when you are thirstier.
--            Both: the best placed of those who heard answers; the others leave it to them.
--   search   each looks through the cupboards round about, for what they are short of (HN_Stock,
--            at once and without waiting to be short enough), and says what came of it.
--   help     they come running and fight what is after you. Until now a friend only ever fought
--            what was after them. They judge the fight as any other (HN_Pressure): too many, and
--            they call it off.
--   clear    the building before you, or the one you stand in: they share out its rooms, go through
--            them, fight what they find there while they think they can, and say when it is done.
--
-- For the session: st.ord (HN_Order) holds it: { k, at, kind, begun, giveAt, had, you, job, room }; Ask.on lists
-- who helps, searches or clears. All numbers are Joe's to change.
--
-- Call rate: four times a second for whoever helps, searches or clears (nobody, nearly always: one
-- compare): one pass over the zombies already listed by HN_Flee.
--
-- Game calls (javap, 42.23): IsoZombie.getTarget, isDead, getCurrentSquare; IsoBuilding.getDef;
-- BuildingDef.getRooms; RoomDef.getX, getX2, getY, getY2, getZ, isInside, getFreeSquare.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Grey = require "HumanNature/HN_Grey"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Pressure = require "HumanNature/HN_Pressure"
local Carry = require "HumanNature/HN_Carry"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Give = require "HumanNature/HN_Give"
local Tend = require "HumanNature/HN_Tend"
local Stock = require "HumanNature/HN_Stock"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Order = require "HumanNature/HN_Order"

local Ask = {}
HN.Ask = Ask

Order.KINDS.tend = { risk = 0, one = true, own = true }
Order.KINDS.feed = { risk = 0, one = true, own = true }
Order.KINDS.search = { risk = -15 }
Order.KINDS.help = { risk = -12, own = true } -- (whether the fight is worth it they judge there)
Order.KINDS.clear = { risk = 10, own = true }
Order.LAST.tend, Order.LAST.feed, Order.LAST.search, Order.LAST.help, Order.LAST.clear = 30000, 25000, 180000, 20000, 240000
Ask.HELP_R = 12       -- what is after you, this near you
Ask.REACH = 0.9       -- they go in to this
Ask.SPRINT, Ask.JOG = 7, 3.5 -- so far from it at a sprint, at a jog; then at a walk
Ask.BARE = 2          -- with bare hands: against so many at the most
Ask.FOR_YOU = 2       -- "you called": worth so many zombies to them, at full trust (HN_Pressure)
Ask.CLEAR_MS = 2500   -- nothing after you for so long: done
Ask.SCORE = 29        -- searching: above keeping company, below real hunger and thirst
Ask.HOUSE_R = 12      -- the building before you, within this
Ask.HEARD_R, Ask.AGAIN = 6, 3 -- one heard within this of the middle of a room they have been through: it is gone through again, so often
Ask.LOOK_MS = 1200    -- a look round in each room
Ask.ROOM_MS = 40000   -- not there after so long: that room is left
Ask.LEFT_R = 25       -- you walk on, and are further off than this: they leave off looking round or clearing
Ask.MEDIC = 12        -- the medic answers before others up to so much nearer
Ask.POINT_MS = 1800   -- clearing: the point goes in first, the others so long after
Ask.TRIES = 12        -- patch me up, food: all of them busy (running, fighting): asked again each second, so often
Ask.on = {}
Ask.parts = {}           -- (T6) a part in a plan of the group: { [st.part.k] = fn(rec, body, st, part, now) }, four times a second

local function say(rec, body, st, thought) Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end

-- What you need more: "water" or "food", and how plainly.
function Ask.need(player)
    local f, w = Give.yourNeed(player, "food"), Give.yourNeed(player, "water")
    if w >= f and w > 0 then return "water", w end
    return "food", f
end
-- Would this one? True, or false and why.
function Ask.would(rec, st, who, k, player)
    if k == "tend" then
        local _, _, hurt = Tend.youHurt(player)
        return Tend.would(rec, st, who, hurt)
    end
    local kind, need = Ask.need(player)
    local e, why = Give.would(rec, st, who, kind, need)
    return e ~= nil, why
end
-- Of those who heard it (messages): who answers. One who will, the nearest; else the nearest.
function Ask.best(l, k, player)
    local free = false -- (somebody with their hands free before one who runs or fights)
    for i = 1, #l do if not Goals.urgent(HN.RT.walkState(l[i].id)) then free = true end end
    local best, bestD, bestYes = nil, nil, false
    local x, y = player:getX(), player:getY()
    for i = 1, #l do
        local m = l[i]
        local rec, b, st = Store.get(m.id), HN.RT.bodies[m.id], HN.RT.walkState(m.id)
        local yes = rec ~= nil and rec.party ~= nil and b ~= nil and not Goals.urgent(st) and HN.tryOnce("ask.would", Ask.would, rec, st, m.who, k, player) == true
        local d = b ~= nil and HN.dist2(x, y, b:getX(), b:getY()) or 0
        if k == "tend" and rec ~= nil and HN.Role.has(rec, "medic") then d = d - Ask.MEDIC * Ask.MEDIC end -- (v0.3.6)
        m.others = l
        if rec == nil or b == nil or rec.party == nil or free and Goals.urgent(st) then -- (not this one)
        elseif best == nil or yes and not bestYes or yes == bestYes and d < bestD then best, bestD, bestYes = m, d, yes end
    end
    return best
end

-- The answer to "tend" and "feed" (HN_Order.take).
function Ask.take(m, rec, body, st, now)
    local player = Party.front(m.who)
    if player == nil then return end
    if Goals.urgent(st) or st.asleep then
        -- (they have their hands full: another who heard it, or in a moment)
        m.tries = (m.tries or 0) + 1
        local q = m.tries <= Ask.TRIES and m.others ~= nil and Ask.best(m.others, m.k, player) or nil
        if q == nil then Order.last[rec.id] = { what = "busy" } return end
        q.tries, q.at = m.tries, now + 1000
        Order.pending[#Order.pending + 1] = q
        return
    end
    local yes, why = Ask.would(rec, st, m.who, m.k, player)
    if not yes then
        if why == "fine" then return end -- (there is nothing to see to any more)
        Order.count.no = Order.count.no + 1
        Order.last[rec.id] = { what = "no", why = why }
        HN.log(Store.fullName(rec) .. " will not (" .. m.k .. "): " .. tostring(why))
        -- (somebody beside them who missed it, and would)
        for i = 1, #(m.miss or {}) do
            local id = m.miss[i][1]
            local q, b, s = Store.get(id), HN.RT.bodies[id], HN.RT.walkState(id)
            if q ~= nil and b ~= nil and q.party ~= nil and q.party.w == m.who and not s.asleep and HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= Order.PASS_R * Order.PASS_R
                and math.floor(b:getZ()) == math.floor(body:getZ()) and Ask.would(q, s, m.who, m.k, player) then
                Order.last[id] = { what = "got", why = "passed on" }
                Order.pending[#Order.pending + 1] = { id = id, who = m.who, k = m.k, way = m.way, x = m.x, y = m.y, dx = m.dx, dy = m.dy, at = now + Order.PASS_MS + Order.delay(q, s, m.who) }
                return
            end
        end
        return say(rec, body, st, "askno_" .. why)
    end
    Order.count.yes = Order.count.yes + 1
    Order.last[rec.id] = { what = "yes" }
    HN.log(Store.fullName(rec) .. " does as asked: " .. m.k)
    if st.ord ~= nil and st.ord.trip ~= nil then HN.tryOnce("scout.over", HN.Scout.over, rec, st) end -- (v0.3.8: what they saw is told after)
    st.ord = { k = m.k, at = now }
    if st.goal ~= nil then st.goal.keep = nil end
    Goals.news(rec.id)
    say(rec, body, st, "askcoming")
end

-- On their way to you, and what they came for. Once a second (Order.own). True: that is all they do.
function Ask.own(body, rec, st, g, now, o, front)
    if front == nil then return Order.drop(rec, st) end
    g.keep = nil
    if st.tend ~= nil then return true end
    if o.begun then
        Order.drop(rec, st)
        return false
    end
    local x, y, fx, fy = body:getX(), body:getY(), front:getX(), front:getY()
    local d2 = HN.dist2(x, y, fx, fy)
    if d2 > 1.6 * 1.6 or not Tend.touch(body, front) then
        if o.giveAt ~= nil then Meal.stop(st) o.giveAt = nil end
        Party.setPace(body, st, g, d2 > 25 and HN.Pace.runs(rec) and 1 or 0)
        if rec.goalX == nil or o.x == nil or HN.dist2(o.x, o.y, fx, fy) > 2.25 then
            local d = math.max(0.1, math.sqrt(d2))
            local sq = Body.findFreeSquare(math.floor(fx + (x - fx) / d), math.floor(fy + (y - fy) / d), math.floor(front:getZ()), 0, 1)
            if sq ~= nil then
                o.x, o.y = fx, fy
                Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ())
            end
        end
        return true
    end
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    body:faceLocationF(fx, fy)
    if o.k == "tend" then
        o.begun = true
        say(rec, body, st, "holdstill")
        Tend.begin(body, rec, st, { player = front }, now)
        return true
    end
    if o.giveAt == nil then
        o.giveAt = now
        Meal.start(body, rec, st, { move = "loot", keep = true }, now)
        return true
    end
    if now - o.giveAt < Tend.GIVE_MS then return true end
    Meal.stop(st)
    local e = Give.toYou(rec.id, front, (Ask.need(front)))
    o.gave = e ~= nil
    if e ~= nil then say(rec, body, st, "hereyou") end
    Order.drop(rec, st)
    return true
end

---------------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------------

-- Do you stand in your own base? (as far as this friend knows)
function Ask.atBase(rec)
    local p = getSpecificPlayer(0)
    if p == nil then return false end
    local _, b = HN.Places.buildingOf(p:getCurrentSquare())
    return HN.Feud.yourBase(rec, b)
end
function Ask.seeks(st) return st ~= nil and st.ord ~= nil and st.ord.k == "search" end
function Ask.begin(rec, st, o)
    Ask.on[rec.id] = o
    local body = HN.RT.bodies[rec.id]
    -- (on the run from the very thing: they turn round now, not when they have calmed down)
    if o.k == "help" and st.fleeing and body ~= nil and st.down == nil then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        st.prevGoalX = nil
        Flee.standDown(body, st, HN.now())
    end
    if o.k == "clear" then
        local p = HN.Role.who(rec.party.w, "point")
        if p ~= nil and p ~= rec.id then o.waitTill = HN.now() + Ask.POINT_MS end
    end
    if o.k == "search" then
        o.had = Carry.load(rec)
        if rec.gNo ~= nil then rec.gNo.stock = nil end
    end
end
local function searched(rec, body, st, o)
    local got = Carry.load(rec) - o.had > 0.01
    Order.last[rec.id] = { what = "searched", why = got and "got" or "none" }
    HN.log(Store.fullName(rec) .. " is done looking round: " .. (got and "found something" or "nothing"))
    if not Goals.urgent(st) then say(rec, body, st, got and "searchgot" or "searchnone") end
    Order.drop(rec, st)
end

---------------------------------------------------------------------------
-- Help!
---------------------------------------------------------------------------

-- (or one to look for, in a house they clear: the same fight, HN_Fight's)
-- (v0.3.7: or in for a friend, HN_Stand: st.part)
local function duty(st)
    if st == nil then return nil end
    if st.ord ~= nil and (st.ord.k == "help" or st.ord.k == "clear") then return st.ord end
    if st.part ~= nil and st.part.plan ~= nil then return nil end -- (T6: a plan of the whole group, HN_Back: that has rules of its own)
    return st.part
end
Ask.duty = duty
function Ask.helping(st) return duty(st) ~= nil end
local function theirs(o, z)
    if o.k == "help" then return o.you ~= nil and z:getTarget() == o.you end
    if o.k == "mates" then return o.z == z end
    if o.k == "cover" then return HN.Chase.chasing(z) == o.id or z:getTarget() ~= nil and z:getTarget() == HN.RT.bodies[o.id] end
    if o.k ~= "clear" then return false end
    local sq = z:getCurrentSquare()
    local b = sq ~= nil and sq:getBuilding() or nil
    return b ~= nil and b:getDef() == o.job.def
end
-- Is this zombie one they were called for? (Fight.after)
local after = Fight.after
Fight.after = function(z, body, id)
    if after(z, body, id) then return true end
    local o = Ask.on[id]
    return o ~= nil and theirs(o, z)
end
Flee.afterHook = Fight.after
-- The nearest of those (in a house: that they know of): it, how far from them, how many.
function Ask.threat(body, st, now)
    local n, zx, zy, zz, zo = Flee.zombies()
    local o = duty(st)
    if o == nil then return nil, nil, 0 end
    local you = o.you or body
    local x, y, z, px, py = body:getX(), body:getY(), math.floor(body:getZ()), you:getX(), you:getY()
    local best, bestD, count = nil, nil, 0
    for i = 1, n or 0 do
        if zz[i] == z and (o.k ~= "help" or HN.dist2(px, py, zx[i], zy[i]) <= Ask.HELP_R * Ask.HELP_R) then
            local q = zo[i]
            if not q:isDead() and q:getCurrentSquare() ~= nil and theirs(o, q) and (o.k ~= "clear" or Flee.knows(st, now, zx[i], zy[i], HN.dist2(x, y, zx[i], zy[i]), Flee.MEMORY_MS)) then
                count = count + 1
                local d = HN.dist2(x, y, q:getX(), q:getY())
                if bestD == nil or d < bestD then best, bestD = q, d end
            end
        end
    end
    return best, bestD ~= nil and math.sqrt(bestD) or nil, count
end
-- They hold to it as long as they would to a fight of their own; the way out stays theirs.
-- Is anything they know of after them, besides those? Then it is for the usual rules to say.
local function hunted(body, rec, st, now, r)
    r = r or Fight.STAND_R
    local n, zx, zy, zz, zo = Flee.zombies()
    local o, x, y, z = duty(st), body:getX(), body:getY(), math.floor(body:getZ())
    for i = 1, n or 0 do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r * r and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) and not zo[i]:isDead() and Fight.onto(zo[i], body, rec.id) and (o == nil or not theirs(o, zo[i])) then return true end
        end
    end
    return false
end
Ask.hunted = hunted
local leave = Flee.leaveHook
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    if Ask.helping(st) and not st.stand then
        local yes, known
        if Fight.weapon(rec.id, body) == nil then
            yes = select(3, Ask.threat(body, st, now)) <= Ask.BARE and not hunted(body, rec, st, now)
        else
            yes, known = Fight.stands(body, rec, st, now)
            yes = yes or known == 0 or select(3, Ask.threat(body, st, now)) == 0 and not hunted(body, rec, st, now)
        end
        if yes then return Fight.STAND_RADIUS end
        HN.log(Store.fullName(rec) .. " can't help any longer: too many")
        if duty(st) ~= st.ord then -- (their own idea, HN_Stand: they leave it to the others for a while)
            st.part, st.partNo = nil, now + 8000
            return leave(body, rec, st, now, radius, standing)
        end
        Order.last[rec.id] = { what = "gave up" }
        if st.ord.k == "clear" then say(rec, body, st, "toomany") end
        Order.drop(rec, st)
    end
    return leave(body, rec, st, now, radius, standing)
end
Pressure.more[#Pressure.more + 1] = function(body, rec, st, now, on)
    local o = duty(st)
    if o ~= nil then on(Ask.FOR_YOU * math.max(0, math.min(1, 0.4 + HN.Bond.trust(rec, o.whom or rec.party ~= nil and rec.party.w or "") / 50)), o.whom ~= nil and "a friend needs them" or "you asked") end
end

-- (a run at a zombie ends on the floor: the last tiles at a walk)
local function pace(body, rec, st, o, want)
    if want > 0 and not HN.Pace.runs(rec) then want = 0 end
    want = math.min(want, HN.Breath.maxPace(st))
    if o.pace == want then return end
    o.pace = want
    Body.setPace(body, want)
end
-- In at the nearest of them. False: there is none.
local function goAt(rec, body, st, o, now)
    local z, d = Ask.threat(body, st, now)
    if z == nil then return false end
    if st.swinging or st.down ~= nil or st.fleeing or st.finishing then return true end
    if d <= Ask.REACH then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        body:faceLocationF(z:getX(), z:getY())
        return true
    end
    local far = o.k ~= "clear" and d or 0
    pace(body, rec, st, o, far > Ask.SPRINT and 2 or far > Ask.JOG and 1 or 0)
    if st.gun ~= nil then return true end -- (shooting: from where they stand, HN_Gun)
    if o.goAt == nil or o.x == nil or now - o.goAt >= 500 and (rec.goalX == nil or HN.dist2(o.x, o.y, z:getX(), z:getY()) > 1) then
        o.goAt, o.x, o.y = now, z:getX(), z:getY()
        Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), math.floor(z:getZ()), nil, nil, "to fight it")
    end
    return true
end
local function helpStep(rec, body, st, o, now)
    if not goAt(rec, body, st, o, now) then
        -- (on another floor, or too far off to see what it is: to you first)
        local you = o.you
        if math.floor(you:getZ()) ~= math.floor(body:getZ()) or HN.dist2(body:getX(), body:getY(), you:getX(), you:getY()) > 9 and HN.tryOnce("ask.chased", function() return you:getStats():getNumChasingZombies() > 0 end) then
            o.clearAt = nil
            if not (st.swinging or st.down ~= nil or st.fleeing or st.finishing) and (o.goAt == nil or now - o.goAt >= 1000) then
                local d2 = HN.dist2(body:getX(), body:getY(), you:getX(), you:getY())
                pace(body, rec, st, o, d2 > 36 and 2 or 0)
                if rec.goalX == nil or HN.dist2(o.x or 0, o.y or 0, you:getX(), you:getY()) > 4 then
                    o.goAt, o.x, o.y = now, you:getX(), you:getY()
                    Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), math.floor(you:getZ()), nil, nil, "to help you")
                end
            end
            return
        end
        o.clearAt = o.clearAt or now
        if now - o.clearAt >= Ask.CLEAR_MS then Order.last[rec.id] = { what = "helped" } Order.drop(rec, st) end
        return
    end
    o.clearAt = nil
end

---------------------------------------------------------------------------
-- Clearing a building
---------------------------------------------------------------------------

-- The one you stand in, else the first before you: { def, rooms = { { x, y, z, def, by, done } }, n }.
function Ask.house(x, y, z, dx, dy)
    local l = math.sqrt((dx or 0) * (dx or 0) + (dy or 0) * (dy or 0))
    if l < 0.1 then dx, dy, l = 0, 1, 1 end
    local def = nil
    for k = 0, Ask.HOUSE_R do
        local sq = getCell():getGridSquare(math.floor(x + dx / l * k), math.floor(y + dy / l * k), z)
        local b = sq ~= nil and sq:getBuilding() or nil
        if b ~= nil then def = b:getDef() break end
    end
    if def == nil then return nil end
    local job, rds = { def = def, rooms = {}, n = 0 }, def:getRooms()
    for i = 0, rds:size() - 1 do
        local r = rds:get(i)
        job.rooms[i + 1] = { def = r, x = (r:getX() + r:getX2()) / 2, y = (r:getY() + r:getY2()) / 2, z = r:getZ() }
    end
    return #job.rooms > 0 and job or nil
end
local function inRoom(body, r) return r.def:isInside(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())) end
local function roomDone(o)
    if not o.room.done then o.room.done, o.room.seen, o.job.n = true, true, o.job.n + 1 end
    o.room, o.inAt, o.roomGoAt = nil, nil, nil
end
-- One is heard in a room that was gone through already (it walked in behind them): that room again.
local function heardIn(st, o)
    if st.hAt == nil or st.hWho ~= HN.Sound.ZOMBIE or st.hX == nil or o.heardAt == st.hAt or st.hAt < o.at then return end
    o.heardAt = st.hAt
    local best, bestD = nil, nil
    for i = 1, #o.job.rooms do
        local r = o.job.rooms[i]
        if r.z == math.floor(st.hZ or r.z) then
            local d = r.def:isInside(math.floor(st.hX), math.floor(st.hY), r.z) and 0 or math.sqrt(HN.dist2(st.hX, st.hY, r.x, r.y))
            if bestD == nil or d < bestD then best, bestD = r, d end
        end
    end
    if best ~= nil and bestD <= Ask.HEARD_R and best.done and best.seen and (best.again or 0) < Ask.AGAIN then
        best.done, best.by, best.again, o.job.n = nil, nil, (best.again or 0) + 1, o.job.n - 1
        HN.dlog("one is heard in a room they have been in: they look again")
    end
end
local function clearStep(rec, body, st, o, now)
    heardIn(st, o)
    if goAt(rec, body, st, o, now) then
        o.fought, o.inAt, o.roomGoAt, o.roomAt = true, nil, nil, now
        return
    end
    if st.swinging or st.down ~= nil or st.fleeing or st.finishing or Goals.urgent(st) then return end
    if o.waitTill ~= nil and now < o.waitTill then return end
    if o.room == nil then
        local x, y, z, bestD = body:getX(), body:getY(), math.floor(body:getZ()), nil
        for i = 1, #o.job.rooms do
            local r = o.job.rooms[i]
            local free = r.by == nil or Ask.on[r.by] == nil or Ask.on[r.by].job ~= o.job
            if not r.done and free then
                local d = math.sqrt(HN.dist2(x, y, r.x, r.y)) + math.abs(r.z - z) * 30
                if bestD == nil or d < bestD then o.room, bestD = r, d end
            end
        end
        if o.room == nil then -- (nothing left to share out: done, when the others are)
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            for id, q in pairs(Ask.on) do if id ~= rec.id and q.job == o.job and q.room ~= nil then return end end
            Order.last[rec.id] = { what = "cleared", why = tostring(o.job.n) }
            if not o.job.told then
                o.job.told = true
                HN.log("the building is gone through: " .. o.job.n .. " of " .. #o.job.rooms .. " rooms (" .. Store.fullName(rec) .. ")")
                say(rec, body, st, o.job.n >= #o.job.rooms and "allclear" or o.job.n == 0 and "noway" or "partclear")
            end
            return Order.drop(rec, st)
        end
        o.room.by, o.roomAt = rec.id, now
    end
    local r = o.room
    if inRoom(body, r) then
        if o.inAt == nil then
            o.inAt = now
            if rec.goalX ~= nil and HN.dist2(body:getX(), body:getY(), r.x, r.y) < 4 then Walk.halt(body, rec) end
        end
        body:faceLocationF(r.x, r.y)
        if now - o.inAt >= Ask.LOOK_MS then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            roomDone(o)
        end
        return
    end
    if now - o.roomAt > Ask.ROOM_MS then -- (no way in for them)
        r.done = true
        o.room = nil
        return
    end
    if rec.goalX == nil and (o.roomGoAt == nil or now - o.roomGoAt >= 2000) then
        o.roomGoAt = now
        local sq = r.def:getFreeSquare()
        if sq == nil then r.done, o.room = true, nil return end
        pace(body, rec, st, o, 0)
        Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to look in there")
    end
end

-- Looking round, or clearing a house, while you walk away: they notice, and come.
local function leftBehind(rec, body, st, now)
    if rec.party == nil or not Party.moving(rec.party.w, now) or Goals.urgent(st) then return false end
    local front = Party.front(rec.party.w)
    return front ~= nil and HN.dist2(front:getX(), front:getY(), body:getX(), body:getY()) > Ask.LEFT_R * Ask.LEFT_R
end

-- Four times a second (Order.step).
function Ask.step(now)
    for id, o in pairs(Ask.on) do
        local rec, body, st = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
        if rec == nil or body == nil or st == nil or st.ord ~= o and st.part ~= o then
            Ask.on[id] = st ~= nil and st.ord ~= nil and (st.ord.k == "search" or st.ord.k == "help" or st.ord.k == "clear") and st.ord or st ~= nil and st.part ~= nil and st.part.plan ~= nil and st.part or nil -- (back to what they were asked, before they went in for somebody)
            if body ~= nil and st ~= nil and o.k ~= "search" then
                if not Goals.urgent(st) and st.ord == nil and st.part == nil then -- (another order in hand: that has their feet now)
                    if rec.goalX ~= nil then Walk.halt(body, rec) end
                    Body.setPace(body, 0)
                end
                if st.goal ~= nil then st.goal.pace = nil end
            end
        elseif o.k == "mates" or o.k == "cover" then HN.Stand.go(rec, body, st, o, now)
        elseif Ask.parts[o.k] ~= nil then HN.tryOnce("part." .. o.k, Ask.parts[o.k], rec, body, st, o, now)
        elseif o.k ~= "help" and leftBehind(rec, body, st, now) then
            HN.log(Store.fullName(rec) .. " leaves it: the others are moving on")
            Order.last[rec.id] = { what = "left it" }
            Party.heard(st, rec.party.w)
            Order.drop(rec, st)
        elseif o.k == "help" then
            if now - o.at > Order.LAST.help then Order.drop(rec, st) else helpStep(rec, body, st, o, now) end
        elseif o.k == "clear" then
            if now - o.at > Order.LAST.clear then Order.drop(rec, st) else clearStep(rec, body, st, o, now) end
        elseif o.k == "search" and (now - o.at > Order.LAST.search or now - o.at > 3000 and rec.gNo ~= nil and rec.gNo.stock ~= nil) then
            searched(rec, body, st, o)
        end
    end
end
Ask.goAt = goAt
Ask.pace = pace
function Ask.reset() for id in pairs(Ask.on) do Ask.on[id] = nil end end

return Ask
