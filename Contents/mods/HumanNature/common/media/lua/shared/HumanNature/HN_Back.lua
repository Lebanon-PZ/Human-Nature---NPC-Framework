-- HN_Back.lua (tactics-plan.md stage T6): a group backs off from the dead in turns.
--
-- Together they can stand so many (HN_Stand: Stand.HOLD). More than that, and until now everybody ran,
-- each their own way, and the group was gone. This is what people do who have been through it before:
--
--   somebody calls it    whoever has had enough first, instead of running off alone; or, when it is
--                        plainly more than they can stand, the one in front, or with you the steadiest
--                        of them. Heard or not, as any shout (HN_Order.reach); whoever does not get it
--                        does what they think best.
--   one half goes        a few tiles back, past the others: first the winded, the hurt, the empty-
--                        handed, and whoever is furthest from the dead.
--   the other half holds weapons up, hitting what comes near, guns too. They hit what is after the
--                        ones who go as well.
--   and change over      when the first half stands and has turned round, or when those who hold are
--                        pressed. "Go, we've got you!" A moment passes till each of them moves: longer
--                        for those who are new to each other, or frightened (HN_Order.delay).
--
-- Till they are away from them, or so few are left that they can be stood. Nobody is made to: each asks
-- themself at every look whether they still can (Back.nerve: nerve, what they have been through with
-- these people, how bad it is, what is right on them). Who can't any more runs, the others see it, and
-- with fewer than two left there is no turn to take: that is how a group breaks. Strangers break early.
-- Far too many (Back.MOST): nobody tries. You run: so do they. You stay where you are: they wait for you
-- a way off, call you, and go on only when the dead are at them again (Back.LEASH).
--
-- Which way (Back.way): where there is room, away from the dead, with none of them there; the way they
-- came counts for more, and so does being nearer to you, or to the place agreed on (HN_Rally).
-- A door on the way is shut by whoever is last through (HN_Walk).
--
-- One plan at a time for a group: Back.plans[with whom] = { at, turn, turnAt, dx, dy, half = { [id] = 1
-- or 2 } ... }, with a time limit and a rest after it. Each has their part: st.part = { k = "back",
-- plan = the plan, role = "go" | "hold", x, y }, walked by Back.go. Nobody is moved by anything else
-- meanwhile (HN_Party, HN_Goals: st.part). For the session only.
-- All numbers are Joe's to change. Hook: Back.more (fn(rec, st, whom) -> points of nerve).
--
-- Call rate: with HN_Stand's look, twice a second for a group with the dead near: a compare or two.
-- While they back off: a few sums for each of them twice a second, and their own part four times a
-- second. The way is looked for once a turn (every few seconds): nine ways, up to ten squares each.
--
-- Game calls: those of HN_Stand, HN_Form.room and HN_Walk.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Panic = require "HumanNature/HN_Panic"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Bond = require "HumanNature/HN_Bond"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Order = require "HumanNature/HN_Order"
local Ask = require "HumanNature/HN_Ask"
local Stand = require "HumanNature/HN_Stand"

local Back = {}
HN.Back = Back

Back.ON = true
Back.MOST = 2.6            -- the dead weigh more than so many times what they can carry: everybody runs
Back.CALL = 0.9            -- one has had enough: worth a call from so many times on (less: the others see to it, HN_Stand)
Back.EASY = 0.35           -- ... less than this: they stand again
Back.LEAST = 2             -- fewer of the dead than this: no plan is needed
Back.NEAR = 9              -- they begin with one of them this near
Back.BOUND = 6             -- each half goes so far behind the other
Back.ROOM = 3              -- less room than this is no way
Back.TURN_MS, Back.TURN_LEAST = 6000, 1200 -- a turn lasts so long at the most, at the least
Back.PRESS_R, Back.PRESS = 2.2, 2 -- so many this near one who holds: change over, if the others are ...
Back.PAST = 2.5            -- ... this far behind them already
Back.CLEAR, Back.CLEAR_MS = 13, 2500 -- none of them nearer for so long: away
Back.MOST_MS, Back.REST_MS = 60000, 15000
Back.WALK_R = 5.5          -- the nearest further off than this: at a walk, and they keep their breath
Back.STAND_R = 3           -- you stand your ground with one of them this near you: while they can (Stand.GO), they stay and help
Back.LOST_MS = 3000        -- nobody has looked after the plan for so long (the group is gone): it is over
Back.LEASH, Back.WAIT_R, Back.WAIT_MS = 14, 4.5, 9000 -- so far from you they wait for you, while none of the dead are this near them; so long
Back.LINE = -11            -- they keep at it: their nerve over this
Back.NERVE, Back.TOGETHER, Back.TRUST = 0.25, 14, 0.15 -- each point from 50; all they have been through; each point of trust
Back.ODDS, Back.ONE, Back.PANIC = 6, 4, 4 -- against: each time over what they can carry; each one within PRESS_R; each level of panic
Back.GREY = 4
Back.more = nil
Back.plans = {}
Back.count = { plans = 0, turns = 0, broke = 0, away = 0 }

local function name(id) return Store.fullName(Store.get(id)) end
local function say(id, thought, now, every)
    local rec, b, st = Store.get(id), HN.RT.bodies[id], HN.RT.walkState(id)
    if rec == nil or b == nil or st.backSaid ~= nil and now - st.backSaid < (every or 5000) then return end
    st.backSaid = now
    Talk.say(id, b, Talk.wording(thought, Talk.manner(rec, st)))
    HN.tryOnce("back.noise", Sound.make, b, rec, st, "call", now, b:getX(), b:getY(), math.floor(b:getZ()), false)
end

-- Do they keep at it? v is in points. odds: Stand's; near: how many are right on them.
function Back.nerve(rec, st, w, odds, near, now)
    if Panic.level(st) >= 4 or (st.prBand or 0) >= 2 or Form.bad(rec) and near > 0 then return false end
    local v = (Traits.personality(rec, "nerve") - 50) * Back.NERVE - math.max(0, (odds or 0) - Stand.HOLD) * Back.ODDS - near * Back.ONE - Panic.level(st) * Back.PANIC
    if rec.id ~= w then v = v + Order.together(rec, w) * Back.TOGETHER + math.max(-10, math.min(60, Bond.trust(rec, w))) * Back.TRUST else v = v + Back.TOGETHER * 0.5 end
    if Back.more ~= nil then v = v + (HN.tryOnce("back.more", Back.more, rec, st, w) or 0) end
    return Grey.over(rec, st, "back.nerve", v - Back.LINE, Back.GREY, now), v
end

-- How many of them are within r of this body.
local function close(body, l, r)
    local x, y, n = body:getX(), body:getY(), 0
    for i = 1, #l do if HN.dist2(x, y, l[i].x, l[i].y) <= r * r then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Which way
---------------------------------------------------------------------------

-- From (x, y), the dead (l) and where they came from: a spot about Back.BOUND off, and the way to it, or nil.
-- st: of whoever calls it (what they know of besides). was: the way until now.
function Back.way(w, x, y, z, l, st, front, was, now)
    local ax, ay = 0, 0
    for i = 1, #l do
        local dx, dy = x - l[i].x, y - l[i].y
        local d = math.max(0.5, math.sqrt(dx * dx + dy * dy))
        ax, ay = ax + dx / d / d, ay + dy / d / d -- (the near ones count for more)
    end
    local al = math.sqrt(ax * ax + ay * ay)
    if al > 0.001 then ax, ay = ax / al, ay / al end
    local fx, fy = front:getX() - x, front:getY() - y
    local fd = math.sqrt(fx * fx + fy * fy)
    local best, bestV = nil, nil
    local function weigh(dx, dy, got, px, py, extra)
        local v = math.min(got, Back.BOUND) + (dx * ax + dy * ay) * 6 + extra
        for i = 1, #l do -- (nobody goes to where they are)
            local ox, oy = l[i].x - x, l[i].y - y
            local d = math.max(0.1, math.sqrt(ox * ox + oy * oy))
            if d < 12 and (ox * dx + oy * dy) / d > 0.6 then v = v - 3 end
        end
        if Goals.zombieNear(st, now, px, py, 5) then v = v - 6 end
        if was ~= nil then v = v + (dx * was[1] + dy * was[2]) * 1.5 end
        if fd > 3 then v = v + (dx * fx + dy * fy) / fd * math.min(4, fd / 3) end
        if HN.Rally ~= nil then
            local r = HN.Rally.place(w)
            if r ~= nil and r.z == z then
                local rx, ry = r.x - x, r.y - y
                local d = math.sqrt(rx * rx + ry * ry)
                if d > 4 then v = v + (dx * rx + dy * ry) / d * 1.5 end
            end
        end
        if bestV == nil or v > bestV then best, bestV = { dx = dx, dy = dy, got = got, x = px, y = py }, v end
    end
    for k = 0, 7 do
        local a = k * math.pi / 4
        local dx, dy = math.cos(a), math.sin(a)
        local got = Form.room(x, y, z, dx, dy, Back.BOUND + 2)
        if got >= Back.ROOM then weigh(dx, dy, got, x + dx * math.min(got, Back.BOUND), y + dy * math.min(got, Back.BOUND), got >= Back.BOUND + 2 and 1 or 0) end
    end
    -- (back along the way they came: round corners and through doors)
    local t = Party.trails[w]
    if t ~= nil and t.last > t.first then
        local at, atD = nil, nil
        for i = t.first, t.last do
            if t.z[i] == z then
                local d = HN.dist2(x, y, t.x[i], t.y[i])
                if atD == nil or d <= atD then at, atD = i, d end
            end
        end
        if at ~= nil and atD <= 16 then
            local n, left = at, Back.BOUND
            while n > t.first and left > 0 and t.z[n - 1] == z do left = left - math.sqrt(HN.dist2(t.x[n], t.y[n], t.x[n - 1], t.y[n - 1])) n = n - 1 end
            local dx, dy = t.x[n] - x, t.y[n] - y
            local d = math.sqrt(dx * dx + dy * dy)
            if d >= Back.ROOM and not HN.Turns.nearDoor(t.x[n], t.y[n], z) then
                weigh(dx / d, dy / d, d, t.x[n], t.y[n], 2)
            end
        end
    end
    if bestV ~= nil and bestV <= 0 then return nil end
    return best
end

---------------------------------------------------------------------------
-- The plan
---------------------------------------------------------------------------

local function off(id, b)
    local st = HN.RT.walk[id]
    if st ~= nil and st.part ~= nil and st.part.plan == b then
        Stand.release(id, st)
        st.stand, st.gapping = nil, nil -- (whether they stand is theirs to say again: HN_Fight, at the next look)
    end
end
function Back.over(w, why, now, rest)
    local b = Back.plans[w]
    if b == nil then return end
    Back.plans[w] = nil
    for id in pairs(b.half) do off(id, b) end
    Back.rest[w] = now + (rest or Back.REST_MS)
    HN.log("the " .. b.n .. " with " .. (Store.get(w) ~= nil and name(w) or "you") .. " no longer back off: " .. why .. " (" .. b.turn - 1 .. " turns, " .. HN.round((now - b.at) / 1000) .. " s)")
end
Back.rest = {}
Back.shut = {} -- with whom -> when there was no way back
Back.seen = {} -- what HN_Stand's last look at a group saw
function Back.busy(w) return Back.plans[w] ~= nil end

-- Who can take part: on their feet, hands free, not away on something of their own.
local function fit(p, now)
    local rec, st = p.rec, p.st
    return rec ~= nil and st.down == nil and not st.asleep and st.shelter == nil and st.foe == nil and st.feud == nil and st.away == nil and st.talk == nil
        and st.treat == nil and st.tend == nil and st.tended == nil and (rec.party == nil or rec.party.stay == nil) and not HN.Scout.away(st)
        and (st.partNo == nil or now >= st.partNo) and (st.part == nil or st.part.plan == nil or st.part.k == "back")
end

-- Their spots for this turn: those who go, side by side, Back.BOUND behind those who hold.
local function deal(w, b, m, l, front, now)
    local z, hx, hy, hn, gx, gy, gn = math.floor(front:getZ()), 0, 0, 0, 0, 0, 0
    for i = 1, #m do
        local h = b.half[m[i].id]
        if h ~= nil then
            local x, y = m[i].body:getX(), m[i].body:getY()
            if h == b.goes or b.free[m[i].id] then gx, gy, gn = gx + x, gy + y, gn + 1 else hx, hy, hn = hx + x, hy + y, hn + 1 end
        end
    end
    if hn > 0 then hx, hy = hx / hn, hy / hn else hx, hy = gx / gn, gy / gn end
    local way = Back.way(w, hx, hy, z, l, HN.RT.walkState(b.by), front, b.dx ~= nil and { b.dx, b.dy } or nil, now)
    if way == nil then return false end
    b.dx, b.dy = way.dx, way.dy
    local px, py, n = -way.dy, way.dx, 0
    -- (whoever is further to the left takes the left: nobody crosses over)
    local list = {}
    for i = 1, #m do
        local id = m[i].id
        local o = m[i].st ~= nil and m[i].st.part or nil
        if o ~= nil and o.plan == b and (b.half[id] == b.goes or b.free[id]) then
            list[#list + 1] = { id = id, o = o, at = (m[i].body:getX() - hx) * px + (m[i].body:getY() - hy) * py }
        end
    end
    table.sort(list, function(p, q) return p.at < q.at end)
    for i = 1, #list do
        local side = (i - (#list + 1) / 2) * Form.SIDE
        local s = side < 0 and -1 or 1
        local got = side ~= 0 and Form.room(way.x, way.y, z, px * s, py * s, math.abs(side)) or 0
        local o = list[i].o
        -- (not in a doorway: the others have to get by)
        local ox, oy = way.x + px * s * got, way.y + py * s * got
        for k = 2, 1, -1 do
            if HN.Turns.nearDoor(ox, oy, z) and Form.room(ox, oy, z, way.dx, way.dy, k) >= k and not HN.Turns.nearDoor(ox + way.dx * k, oy + way.dy * k, z) then ox, oy = ox + way.dx * k, oy + way.dy * k end
        end
        o.x, o.y, o.z, o.there, o.tries, o.goAt = ox, oy, z, nil, 0, nil
        o.nx, o.ny = way.dx, way.dy
        n = n + 1
    end
    return n > 0
end

-- What each does in this turn; each hears of it a moment later than the last.
local function roles(w, b, now)
    for id, h in pairs(b.half) do
        local rec, st = Store.get(id), HN.RT.walkState(id)
        local o = st.part
        if rec ~= nil and o ~= nil and o.plan == b then
            o.want, o.wantAt = (h == b.goes or b.free[id]) and "go" or "hold", now + (id == b.by and 150 or Order.delay(rec, st, w) * 0.4)
        end
    end
end

local function enter(w, b, p, half, now)
    b.half[p.id] = half
    p.st.part = { k = "back", plan = b, role = "hold", want = "hold", wantAt = now, at = now, whom = w, x = p.body:getX(), y = p.body:getY(), z = math.floor(p.body:getZ()) }
    Ask.on[p.id] = p.st.part
    b.free[p.id] = Fight.weapon(p.id, p.body) == nil or nil
    if p.st.fleeing then -- (they turn round)
        if p.rec.goalX ~= nil then Walk.halt(p.body, p.rec) end
        p.st.prevGoalX = nil
        Flee.standDown(p.body, p.st, now)
    end
end

local function nearest(m, l, half) -- (half: only those who are in it)
    local best = nil
    for i = 1, #m do
        for k = 1, half == nil and #l or half[m[i].id] ~= nil and #l or 0 do
            local d = HN.dist2(m[i].body:getX(), m[i].body:getY(), l[k].x, l[k].y)
            if best == nil or d < best then best = d end
        end
    end
    return best ~= nil and math.sqrt(best) or nil
end

-- You stand and fight, one of them on you, and together it can be done: nobody backs off from that.
-- (Found in review: with eight on you, four old friends went ten tiles off and called.)
local function youStand(w, g, m, l, front, now)
    if m[1] == nil or m[1].rec ~= nil or (g.odds or 99) > Stand.GO or Party.moving(w, now) then return false end
    for i = 1, #l do if l[i].on == 1 and HN.dist2(front:getX(), front:getY(), l[i].x, l[i].y) <= Back.STAND_R * Back.STAND_R then return true end end
    return false
end

-- Is it time? Somebody has to see it, call it, and at least one other has to get it. by: the id of one
-- who has had enough, and calls it.
local function begin(w, g, m, l, front, now, by)
    if #l < Back.LEAST or g.odds == nil or g.odds > Back.MOST or Back.rest[w] ~= nil and now < Back.rest[w] then return false end
    local near = nearest(m, l)
    if near == nil or near > Back.NEAR or youStand(w, g, m, l, front, now) then return false end
    local fz = math.floor(front:getZ()) -- (those on this floor: the dead HN_Stand counts are on it)
    local who, whoV = nil, nil
    for i = 1, #m do
        if fit(m[i], now) and math.floor(m[i].body:getZ()) == fz then
            local yes, v = Back.nerve(m[i].rec, m[i].st, w, g.odds, close(m[i].body, l, Back.PRESS_R), now)
            if yes then
                if by ~= nil then v = m[i].id == by and 1000 or v elseif m[i].id == w then v = v + 100 end -- (the one in front calls it)
                if whoV == nil or v > whoV then who, whoV = m[i], v end
            end
        end
    end
    -- (a little more than they can stand, by that one's own line)
    if who == nil or by ~= nil and who.id ~= by or not Grey.over(who.rec, who.st, "back.call", (g.odds - (by ~= nil and Back.CALL or Stand.HOLD)) * 10, 1.5, now) then return false end
    local bx, by, z = who.body:getX(), who.body:getY(), math.floor(who.body:getZ())
    local list = { who }
    for i = 1, #m do
        local p = m[i]
        if p ~= who and fit(p, now) and math.floor(p.body:getZ()) == fz then
            local got = 1
            if p.rec.party ~= nil then got = Order.reach(p.body, p.rec, p.st, who.id, "shout", bx, by, z, now) end
            if got > 0 and ZombRand(1000) < got * 1000 and Back.nerve(p.rec, p.st, w, g.odds, close(p.body, l, Back.PRESS_R), now) then list[#list + 1] = p end
        end
    end
    if #list < 2 then return false end
    local b = { w = w, at = now, turn = 1, turnAt = now, goes = 1, by = who.id, half = {}, free = {}, zeds = {}, n = #list }
    -- (first the winded, the hurt, the empty-handed; then whoever is furthest from the dead)
    for i = 1, #list do
        local p = list[i]
        local d = nearest({ p }, l) or 0
        p.first = d + (Stand.tired(p.rec, p.st) and 20 or 0) + (Fight.weapon(p.id, p.body) == nil and 40 or 0)
    end
    table.sort(list, function(p, q) if p.first ~= q.first then return p.first > q.first end return p.id < q.id end)
    local k = math.floor(#list / 2)
    for i = 1, #list do enter(w, b, list[i], i <= k and 1 or 2, now) end
    Back.plans[w] = b
    if not deal(w, b, m, l, front, now) then
        Back.over(w, "no way back", now, 4000)
        Back.shut[w] = now
        return false
    end
    roles(w, b, now)
    Back.count.plans, Back.count.turns = Back.count.plans + 1, Back.count.turns + 1
    say(who.id, "fallback", now, 0)
    HN.log(name(who.id) .. " calls it: back off, in turns (" .. #list .. " of them, the dead " .. HN.round(g.odds * 10) / 10 .. " times what they can stand)")
    return true
end

-- With every look of HN_Stand at a group. True: that is all they do now.
function Back.look(w, g, m, l, idle, front, flees, now)
    local b = Back.plans[w]
    if not Back.ON then if b ~= nil then Back.over(w, "off", now) end return false end
    local c = Back.seen[w]
    if c == nil then c = {} Back.seen[w] = c end
    c.g, c.m, c.l, c.front, c.at = g, m, l, front, now
    if b == nil then
        if flees and not (m[1] ~= nil and m[1].rec ~= nil and (m[1].st.prBand or 0) < 2) or front == nil then return false end
        local noway = Back.shut[w] ~= nil and now - Back.shut[w] < 5000
        -- (far too many, or no way back: does one of them draw them off? The others go meanwhile)
        if HN.Lure ~= nil and g.odds ~= nil and (g.odds > HN.Lure.ODDS or noway) then HN.tryOnce("lure.think", HN.Lure.think, w, g, m, l, front, now, noway and "noway" or "many") end
        return not noway and begin(w, g, m, l, front, now)
    end
    if front == nil then Back.over(w, "nobody is in front any more", now) return false end
    if flees and m[1].rec == nil then Back.over(w, "you run", now) return false end
    if #l > 0 and youStand(w, g, m, l, front, now) then Back.over(w, "you stand your ground", now, 4000) return false end
    for z in pairs(b.zeds) do b.zeds[z] = nil end
    for i = 1, #l do b.zeds[l[i].z] = true end
    -- who is still in it
    local n, holds, pressed, back, down = 0, 0, false, true, false
    local here = {}
    for i = 1, #m do
        local p = m[i]
        here[p.id] = true
        if p.st ~= nil and p.st.down ~= nil or p.rec == nil and Stand.helpless(p) then down = true end
        -- (somebody at them, or on other stairs by now: no part in it any more)
        if b.half[p.id] ~= nil and (p.st.feud ~= nil or p.st.foe ~= nil or p.st.away ~= nil or math.floor(p.body:getZ()) ~= math.floor(front:getZ())) then off(p.id, b) b.half[p.id] = nil end
        if b.half[p.id] ~= nil then
            local o = p.st.part
            if o == nil or o.plan ~= b then
                if o == nil and fit(p, now) and not p.st.fleeing then enter(w, b, p, b.half[p.id], now) o = p.st.part o.want, o.wantAt = "hold", now
                elseif o == nil or not fit(p, now) then b.half[p.id] = nil end -- (gone in for somebody: they come back to it)
            end
            if o ~= nil and o.plan == b then
                n = n + 1
                if b.half[p.id] == b.goes or b.free[p.id] then
                    if not o.there then back = false end
                else
                    holds = holds + 1
                    if close(p.body, l, Back.PRESS_R) >= Back.PRESS then pressed = true end
                end
            elseif b.half[p.id] ~= nil then n = n + 1 end
        end
    end
    for id in pairs(b.half) do if not here[id] then off(id, b) b.half[id] = nil end end
    b.n = math.max(b.n, n)
    if n < 2 then Back.over(w, "too few are left for it", now) return false end
    if now - b.at > Back.MOST_MS then Back.over(w, "that is long enough", now) return false end
    if g.odds ~= nil and g.odds > Back.MOST * 1.25 then
        local by = HN.RT.bodies[b.by] ~= nil and b.by or nil
        Back.over(w, "far too many", now)
        if by ~= nil then say(by, "fallrun", now, 0) end
        return false
    end
    local near = nearest(m, l, b.half)
    if near == nil or near > Back.CLEAR then
        b.clearAt = b.clearAt or now
        if now - b.clearAt >= Back.CLEAR_MS then Back.count.away = Back.count.away + 1 Back.over(w, "they are away from them", now, 3000) return false end
    else b.clearAt = nil end
    if #l < Back.LEAST or (g.odds or 0) <= Stand.HOLD * Back.EASY then
        if near ~= nil and near <= Back.CLEAR then Back.over(w, "so few can be stood", now, 3000) return false end
    end
    b.near = near
    -- (more of them have come since: does one draw them off after all?)
    if HN.Lure ~= nil and (g.odds or 0) > HN.Lure.ODDS then HN.tryOnce("lure.think", HN.Lure.think, w, g, m, l, front, now, "many") end
    -- (somebody with them who can't walk fast enough)
    if HN.Lure ~= nil then
        for i = 1, #m do
            if m[i].rec ~= nil and Form.bad(m[i].rec) or m[i].rec == nil and Form.groups[w] ~= nil and Form.groups[w].hurtLead then HN.tryOnce("lure.think", HN.Lure.think, w, g, m, l, front, now, "slow") break end
        end
    end
    if down then b.turnAt = now return false end -- (one of them is on the ground: nobody goes on without them. HN_Stand shares out what is on them)
    -- change over?
    local halfWay = false
    if pressed and not back then
        halfWay = true
        for i = 1, #m do
            local o = m[i].st ~= nil and m[i].st.part or nil
            if o ~= nil and o.plan == b and (b.half[m[i].id] == b.goes or b.free[m[i].id]) and not o.there then
                local hd = nil
                for k = 1, #m do
                    local q = m[k].st ~= nil and m[k].st.part or nil
                    if q ~= nil and q.plan == b and b.half[m[k].id] ~= b.goes then local d = (m[i].body:getX() - m[k].body:getX()) * b.dx + (m[i].body:getY() - m[k].body:getY()) * b.dy if hd == nil or d < hd then hd = d end end
                end
                if hd ~= nil and hd < Back.PAST then halfWay = false end
            end
        end
    end
    local t = now - b.turnAt
    -- (you are a good way behind: they hold where they are, as long as they can)
    if m[1].rec == nil and t >= Back.TURN_LEAST and (b.near or 99) > Back.WAIT_R and (b.waitAt == nil or now - b.waitAt < Back.WAIT_MS) then
        local fx, fy, far = front:getX(), front:getY(), nil
        for i = 2, #m do
            if b.half[m[i].id] ~= nil then local d = HN.dist2(fx, fy, m[i].body:getX(), m[i].body:getY()) if far == nil or d < far then far = d end end
        end
        if far ~= nil and far > (Back.LEASH - Back.BOUND) ^ 2 and back then
            b.turnAt, b.waitAt = now - Back.TURN_LEAST, b.waitAt or now
            for id in pairs(b.half) do local o = HN.RT.walkState(id).part if o ~= nil and o.plan == b and not b.free[id] then o.want, o.wantAt = "hold", o.wantAt or now end end
            say(b.by, "fallcome", now, 7000)
            return true
        end
    end
    if t >= Back.TURN_LEAST and (back or halfWay or holds == 0) or t >= Back.TURN_MS then
        b.goes, b.turn, b.turnAt = 3 - b.goes, b.turn + 1, now
        if not deal(w, b, m, l, front, now) then
            b.stuck = (b.stuck or 0) + 1
            if b.stuck >= 3 then Back.over(w, "there is no way back", now) return false end
        else
            b.stuck = nil
            roles(w, b, now)
            Back.count.turns = Back.count.turns + 1
            HN.log("they change over (turn " .. b.turn .. ", " .. #l .. " of the dead counted, " .. HN.round((g.odds or 0) * 10) / 10 .. " times what they can stand, the nearest " .. HN.round(near or 99) .. " tiles off)")
            for id, h in pairs(b.half) do if h ~= b.goes and not b.free[id] and b.turn <= 4 then say(id, "fallgo", now, 9000) break end end
        end
    end
    return true
end

---------------------------------------------------------------------------
-- One of them
---------------------------------------------------------------------------

-- The nearest of the dead the plan is about, from here.
local function toward(body, b)
    local x, y, best, bestD = body:getX(), body:getY(), nil, nil
    for z in pairs(b.zeds) do
        if not z:isDead() and z:getCurrentSquare() ~= nil then
            local d = HN.dist2(x, y, z:getX(), z:getY())
            if bestD == nil or d < bestD then best, bestD = z, d end
        end
    end
    return best, bestD
end

-- Four times a second for whoever has a part (HN_Ask.step).
function Back.go(rec, body, st, o, now)
    local b = o.plan
    if Back.plans[b.w] ~= b then return Stand.release(rec.id, st) end
    -- (found in review: the last of those who followed was gone, nobody looked at the group any more, and
    -- the one who led stood there, weapon up, for good)
    local c = Back.seen[b.w]
    if c ~= nil and now - c.at > math.max(Back.LOST_MS, 3 * (HN.watchGap or 0)) then return Back.over(b.w, "nobody looks after it any more", now) end
    if o.want ~= o.role and now >= o.wantAt then
        o.role = o.want
        o.goAt = nil
    end
    if st.down ~= nil or st.asleep or st.fleeing then return end
    if o.role == "go" and not o.there then
        if st.swinging or st.finishing then return end
        st.stand, st.gapping, st.backing = nil, true, nil -- (no stopping to shoot or to stamp: HN_Gun, HN_Fight)
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), o.x, o.y))
        if d <= 1.1 or o.tries ~= nil and o.tries >= 4 then
            o.there, st.gapping = true, nil
            if rec.goalX ~= nil then Walk.halt(body, rec) end
        else
            local z, zd = toward(body, b)
            Ask.pace(body, rec, st, o, z ~= nil and zd < Back.WALK_R * Back.WALK_R and 1 or 0)
            if o.goAt == nil or now - o.goAt >= 700 and (rec.goalX == nil or rec.goalX ~= math.floor(o.x) or rec.goalY ~= math.floor(o.y)) then
                o.goAt, o.tries = now, (o.tries or 0) + 1
                Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), o.z, nil, nil, "backing off")
            end
            return
        end
    end
    -- holding: weapon up, facing them
    st.stand, st.gapping = Fight.weapon(rec.id, body) ~= nil or nil, nil
    if st.swinging or st.finishing or st.backing ~= nil then return end
    if o.offDoor ~= nil and now - o.offDoor < 900 then return end
    if b.dx ~= nil and (o.offDoor == nil or now - o.offDoor > 3000) and HN.Turns.atDoor(body) then -- (out of the doorway)
        local x, y, fz = body:getX(), body:getY(), math.floor(body:getZ())
        local got = Form.room(x, y, fz, b.dx, b.dy, 2)
        local sq = got >= 1 and getCell():getGridSquare(math.floor(x + b.dx * got), math.floor(y + b.dy * got), fz) or nil
        if sq ~= nil then
            o.offDoor = now
            HN.Way.stepTo(body, rec, sq)
            return
        end
    end
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    Ask.pace(body, rec, st, o, 0)
    local z = toward(body, b)
    if z ~= nil then body:faceLocationF(z:getX(), z:getY()) end
end
Ask.parts.back = Back.go

-- They run by their own rules or not at all: asked before each look round (HN_Flee), once a second.
local leave = Flee.leaveHook
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    local o = st.part
    if o ~= nil and o.plan ~= nil and o.k == "back" then
        local b = o.plan
        local near, g = 0, Stand.groups[b.w]
        local x, y = body:getX(), body:getY()
        for z in pairs(b.zeds) do if not z:isDead() and HN.dist2(x, y, z:getX(), z:getY()) <= Back.PRESS_R * Back.PRESS_R then near = near + 1 end end
        if Back.plans[b.w] == b then
            if Back.nerve(rec, st, b.w, g ~= nil and g.odds or 0, near, now) then return Fight.STAND_RADIUS end
            -- (shaky; but alone they would stand here as well: then they stay with the others)
            st.part = nil
            local v = leave(body, rec, st, now, radius, standing)
            if v == Fight.STAND_RADIUS and st.part == nil then st.part = o return v end
        end
        st.part = o
        off(rec.id, b)
        b.half[rec.id] = nil
        st.partNo = now + 12000
        Back.count.broke = Back.count.broke + 1
        HN.log(Store.fullName(rec) .. " can't stand it any longer, and runs")
    end
    local v = leave(body, rec, st, now, radius, standing)
    if st.part ~= nil and st.part.k == "back" then return Fight.STAND_RADIUS end -- (called just now)
    if v == Fight.STAND_RADIUS or st.fleeing or st.part ~= nil then return v end
    -- (they would go now: do they call the others, and go together?)
    local w = rec.party ~= nil and rec.party.lost == nil and rec.party.w or rec.id
    local c = Back.seen[w]
    if not Back.ON or c == nil or Back.plans[w] ~= nil or now - c.at > 1000 or c.front == nil or #c.l < Back.LEAST then return v end
    if close(body, c.l, v or radius) == 0 then return v end
    if c.m[1].rec == nil and (c.front:isRunning() or c.front:isSprinting()) and c.front:isPlayerMoving() then return v end
    if HN.tryOnce("back.call", begin, w, c.g, c.m, c.l, c.front, now, rec.id) == true then return Fight.STAND_RADIUS end
    return v
end
-- Those who hold hit what is after any of them.
local after = Fight.after
Fight.after = function(z, body, id)
    if after(z, body, id) then return true end
    local st = HN.RT.walk[id]
    local o = st ~= nil and st.part or nil
    return o ~= nil and o.k == "back" and o.role == "hold" and o.plan.zeds[z] == true
end
Flee.afterHook = Fight.after

-- You have asked them for something else, and they do it (HN_Order.take): out of any plan.
function Back.leave(id, now)
    local st = HN.RT.walk[id]
    local b = st ~= nil and st.part ~= nil and st.part.plan or nil
    if b == nil then return end
    if b.half ~= nil then b.half[id] = nil end
    Stand.release(id, st)
    st.stand, st.gapping, st.partNo = nil, nil, now + 10000
end
-- Is anybody of theirs, or you, still on the near side of this door? Then nobody shuts it. (HN_Walk)
Back.DOOR_R = 14
function Back.behind(b, id, near, far)
    local nx, ny, dx, dy = near:getX() + 0.5, near:getY() + 0.5, far:getX() - near:getX(), far:getY() - near:getY()
    local function on(q)
        if q == nil or math.floor(q:getZ()) ~= near:getZ() then return false end
        local ox, oy = q:getX() - nx, q:getY() - ny
        return ox * ox + oy * oy <= Back.DOOR_R * Back.DOOR_R and ox * dx + oy * dy < 0.5
    end
    for k in pairs(b.half) do if k ~= id and on(HN.RT.bodies[k]) then return true end end
    return on((Party.front(b.w)))
end

function Back.reset()
    for k in pairs(Back.plans) do Back.plans[k] = nil end
    for k in pairs(Back.rest) do Back.rest[k] = nil end
    for k in pairs(Back.seen) do Back.seen[k] = nil end
    for k in pairs(Back.shut) do Back.shut[k] = nil end
    for k in pairs(Back.count) do Back.count[k] = 0 end
end

return Back
