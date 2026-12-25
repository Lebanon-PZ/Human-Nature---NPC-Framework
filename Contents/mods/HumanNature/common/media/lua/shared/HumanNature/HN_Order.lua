-- HN_Order.lua (v0.3.4, tactics-plan.md stage T3): asking the people with you for something.
--
-- An order is a message. It leaves when you make it, arrives if it is seen or heard, is understood
-- a moment later, and is then weighed. Whoever did not get it goes on as they were.
--
--   how        reaches   needs                              the dead
--   a sign     25 tiles  them looking your way, some light  hear nothing
--   a whisper   6        (while you creep)                  only the nearest
--   a word     15                                           hear it that far
--   a shout    30                                           come to it that far
--
-- Signs are the ones on the game's own wheel (HN_Signs reads them: Order.SIGNS). Words come from the
-- wheel (HN_Wheel). Both end in Order.give.
--
-- Do they get it (Order.reach)? A sign is caught by who sees you, less surely from far off, in the
-- dark, frightened; more surely by somebody who has been through things with you. A word is heard
-- by the ear they have, less through a wall, hardly at all under gunfire. In a panic it may not go
-- in at all.
-- Passed on (Order.pass): somebody who does it, with a friend near who missed it (deaf, back
-- turned), lets them know. One told to hold looks outward, and glances back: from near by they
-- catch your sign all the same.
-- When (Order.delay)? Half a second to two: longer frightened, winded or new to each other.
-- Do they do it (Order.weigh)? Joe, 2026-12-24: they weigh it. For: what they make of you, what you
-- have been through together. Against: what it asks of them (Order.KINDS: risk), the dead they know
-- of, a poor nerve, a wound. Holding, closing up and coming along ask nothing: nearly always a yes.
-- Fear of you is a yes as well. A no says why. They show that they got it: a thumbs up, or a word
-- when a word is safe.
--
-- What they do. A shape: it is wanted that much more by the group (Form.more), by the share of them
-- who are doing it; the rest follow by looking. Hold: Party.stay. Ahead: (v0.3.8) a trip of about 50
-- tiles and back, with a report (HN_Scout); where there is no ground for one, on to where you face,
-- through a door if there is one, and hold there till you come. No guns / shoot: the choice
-- of weapon (Gun.choose). Run: after you as fast as they can.
-- It wears off: a shape and a run by themselves (Order.LAST), all of them with "with me again".
--
-- Been through together (Order.together, 0 to 1): the hours, the good that was done. It is
-- Form.practice too: old friends keep a shape better.
--
-- Survivors: the one in front says the shape they want when the dead are about (Order.lead).
--
-- For the session: st.ord = { k, at, x, y, dx, dy, there } the order in hand; st.guns = "no" or
-- "yes"; Order.pending = what is on its way. Hold is kept with their party, and saved with it.
-- All numbers are Joe's to change. Hook: Order.more (fn(rec, st, who, kind) -> points for it).
--
-- Call rate: on an order, a dozen compares for each who goes with you, and one noise. What is on
-- its way is looked at four times a second, usually an empty list.
--
-- Game calls (javap, 42.23): addSound, IsoPlayer.playEmote (HN_Wheel), and those of Form, Signs.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Panic = require "HumanNature/HN_Panic"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Meet = require "HumanNature/HN_Meet"
local Sound = require "HumanNature/HN_Sound"
local Signs = require "HumanNature/HN_Signs"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"

local Order = {}
HN.Order = Order

Order.ON = true
-- risk: what it asks of them. shape: the one it stands for. sign: its name on the game's wheel.
Order.KINDS = {
    hold = { risk = -20 },
    with = { risk = -25 },
    close = { risk = -20 },
    behind = { risk = -12, shape = "file" },
    line = { risk = 2, shape = "line" },
    spread = { risk = 0, shape = "wedge" },
    rear = { risk = 7, shape = "guard" },
    flank = { risk = 13, shape = "flank" },
    ahead = { risk = 13, own = true },
    quiet = { risk = -12 },
    fire = { risk = 3 },
    run = { risk = -25 },
}
Order.SIGNS = { stop = "hold", freeze = "hold", followme = "with", comehere = "close", followbehind = "behind", comefront = "line", moveout = "ahead", signalfire = "fire", ceasefire = "quiet" }
Order.REACH = { sign = 25, whisper = 6, word = 15, shout = 30 }
Order.NOISE = { whisper = 6, word = 15, shout = 30 }
Order.WALL = 0.6              -- a word through a wall: this share of its reach
Order.DIN, Order.DIN_MS = 0.4, 1500 -- gunfire or an alarm lately: this share
Order.SURE = 0.97             -- caught, at best
Order.FAR_SIGN = 0.02         -- a sign, less for each tile past eight
Order.DARK = 0.25             -- a sign at night, less
Order.SCARED = 0.12           -- less for each level of panic ...
Order.PANIC, Order.IN_PANIC = 3, 0.4 -- ... and from this level on it hardly goes in
Order.KNOWN = 0.12            -- more, by all they have been through together
Order.MS, Order.MS_NEW, Order.MS_SCARED, Order.MS_WINDED = 500, 700, 350, 300
Order.TOGETHER_MIN, Order.TOGETHER_GOOD = 3 * 24 * 60, 60 -- half of it from so many game minutes, half from so much good done
Order.TOGETHER = 10           -- points for it, at the most
Order.NERVE, Order.DEAD, Order.HURT = 0.2, 6, 10 -- against, for what is risky: each point of nerve under 50; the dead near by; a bad wound
Order.GREY = 3
Order.GLANCE = 8              -- one who holds here catches a sign from this near, whichever way they look
Order.PASS_R, Order.PASS_MS = 8, 700 -- passed on to a friend this near, after so long
Order.FEW = 0.25              -- this share of them or fewer: the others do not follow it
Order.WANT = 45               -- points for the shape, when all of them do it
Order.LAST = { behind = 150000, line = 90000, spread = 150000, rear = 150000, flank = 180000, ahead = 90000, run = 12000, close = 0 }
Order.AHEAD, Order.DOOR = 12, 6 -- ahead: so far; through a door within this
Order.CLEAR_OF = 4            -- sent ahead of somebody who walks on: at a run till this far past them
Order.MEET = 4                -- you are there: they come along again
Order.GUN_QUIET, Order.GUN_LOUD = 4, 0.25 -- no guns: worth so many of the dead; shoot: the noise counts this much
Order.QUIET_R = 12            -- the dead this near: no word back, a sign
Order.LEAD_MS = 20000         -- the one in front says something again after so long
Order.more = nil
Order.pending = {}
Order.said = nil              -- when you last said one (your shout is not a call for help then)
Order.last = {}               -- what became of the last one, for tests: [id] = "missed" | "yes" | "no" ..., why
Order.count = { given = 0, got = 0, missed = 0, yes = 0, no = 0 }

---------------------------------------------------------------------------
-- What they have been through together
---------------------------------------------------------------------------

function Order.together(rec, who)
    local hours = rec.party ~= nil and rec.party.w == who and math.max(0, Places.now() - (rec.party.at or Places.now())) or 0
    local good = Grudge.goodLevel(rec, who)
    return math.min(0.5, hours / Order.TOGETHER_MIN * 0.5) + math.min(0.5, good / Order.TOGETHER_GOOD * 0.5)
end
Form.practice = function(rec, w) return math.max(Order.together(rec, w), math.min(1, (Places.now() - (rec.party.at or 0)) / Form.PRACTICE_MIN)) end

---------------------------------------------------------------------------
-- The message
---------------------------------------------------------------------------

-- How surely this one gets it: 0 (out of reach) to 1. (x, y): whoever gives it; from: their square's room is asked for.
function Order.reach(body, rec, st, who, way, x, y, z, now)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local d = math.sqrt(HN.dist2(x, y, bx, by)) + math.abs(bz - z) * 4
    if st.asleep or st.down ~= nil then return 0, "asleep" end
    local r, p = Order.REACH[way], Order.SURE
    local lv = Panic.level(st)
    local cell = getCell()
    local a, b = cell:getGridSquare(math.floor(x), math.floor(y), z), body:getCurrentSquare()
    local wall = a ~= nil and b ~= nil and a:getRoom() ~= b:getRoom() and (a:getRoom() == nil or b:getRoom() == nil or a:getRoom():getBuilding() ~= b:getRoom():getBuilding())
    if way == "sign" then
        local sees, holds = nil, rec.party.stay ~= nil and d <= Order.GLANCE and not wall
        if Party.isYou(who) then sees = st.seesPlayer == true else sees = Meet.sees(st, who, now) end
        if d > r or bz ~= z or not holds and (not sees or not Signs.inView(body, x, y)) then return 0, "did not see it" end
        p = p - math.max(0, d - 8) * Order.FAR_SIGN - (Goals.isNight() and Order.DARK or 0)
    else
        r = r * Sound.ears(rec)
        if wall then r = r * Order.WALL end
        if st.loudAt ~= nil and now - st.loudAt < Order.DIN_MS then r = r * Order.DIN end
        if d > r then return 0, "did not hear it" end
        if d > r * 0.7 then p = p - (d / r - 0.7) end
    end
    p = p - lv * Order.SCARED + Order.together(rec, who) * Order.KNOWN
    if lv >= Order.PANIC then p = p * Order.IN_PANIC end
    return math.max(0.05, math.min(Order.SURE, p)), "missed it"
end

function Order.delay(rec, st, who)
    return Order.MS + (1 - Order.together(rec, who)) * Order.MS_NEW + Panic.level(st) * Order.MS_SCARED + (st.breathLv or 0) * Order.MS_WINDED
end

local function note(id, what, why) Order.last[id] = { what = what, why = why } end

-- who: whoever asks (your key, or an id). way: "sign", "whisper", "word", "shout". (dx, dy): where
-- they face. only: an id, when it is for one of them. Returns how many of them got it, and how many there are.
function Order.give(who, front, kind, way, dx, dy, only)
    local k = Order.KINDS[kind]
    if not Order.ON or k == nil or front == nil then return 0, 0 end
    local now = HN.now()
    local x, y, z = front:getX(), front:getY(), math.floor(front:getZ())
    Order.count.given = Order.count.given + 1
    if Order.NOISE[way] ~= nil and Party.isYou(who) then
        Order.said = now
        HN.tryOnce("order.noise", function() addSound(front, math.floor(x), math.floor(y), z, Order.NOISE[way], Order.NOISE[way]) end)
    end
    local got, all, miss = 0, 0, {}
    local send = kind == "ahead" and HN.Role.ON -- (v0.3.6: one scouts, not everybody)
    local job = kind == "clear" and HN.Ask.house(x, y, z, dx, dy) or nil
    local house = kind == "clear" and job ~= nil
    local heard = (k.one or send or house) and {} or nil -- (HN_Ask: one of them answers)
    local l = Party.of(who) or {}
    local ahead = kind == "ahead" and Order.spots(x, y, z, dx, dy, #l) or nil
    for i = 1, #l do
        local id = l[i]
        local rec, body = Store.get(id), HN.RT.bodies[id]
        if rec ~= nil and body ~= nil and rec.party.lost == nil and (only == nil or only == id) then
            all = all + 1
            local st = HN.RT.walkState(id)
            local p, why = Order.reach(body, rec, st, who, way, x, y, z, now)
            if p > 0 and ZombRand(1000) < p * 1000 then
                got = got + 1
                Order.count.got = Order.count.got + 1
                for n = #Order.pending, 1, -1 do if Order.pending[n].id == id then table.remove(Order.pending, n) end end
                local m = { id = id, who = who, k = kind, way = way, at = now + Order.delay(rec, st, who), x = x, y = y, dx = dx or 0, dy = dy or 1, miss = miss, job = job }
                if ahead ~= nil then m.gx, m.gy, m.door = ahead[i][1], ahead[i][2], ahead.door end
                if heard ~= nil then heard[#heard + 1] = m else Order.pending[#Order.pending + 1] = m end
                note(id, "got")
            else
                Order.count.missed = Order.count.missed + 1
                note(id, "missed", why)
                miss[#miss + 1] = { id, ahead ~= nil and ahead[i] or nil }
                HN.dlog(Store.fullName(rec) .. " " .. why .. " (" .. kind .. ", " .. way .. ")")
            end
        end
    end
    if send and #heard > 0 then
        local out = HN.Role.send(heard, kind, who)
        local trip = HN.Scout ~= nil and HN.tryOnce("scout.plan", HN.Scout.plan, who, x, y, z, dx, dy, #out) or nil -- (v0.3.8)
        for i = 1, #out do
            out[i].gx, out[i].gy, out[i].miss = ahead[i][1], ahead[i][2], nil
            if trip ~= nil then out[i].gx, out[i].gy, out[i].trip, out[i].door = trip.spots[i][1], trip.spots[i][2], trip.mates[i], nil end
            Order.pending[#Order.pending + 1] = out[i]
        end
    elseif house then -- (v0.3.6: the medic stays with you, when there are others to go)
        HN.Role.spare(heard)
        for i = 1, #heard do Order.pending[#Order.pending + 1] = heard[i] end
    elseif heard ~= nil and #heard > 0 then Order.pending[#Order.pending + 1] = HN.Ask.best(heard, kind, front) end
    return got, all
end

-- A door before you, within so many squares: where to stand past it, or nil; then where to stand on
-- this side of it, and the way through.
function Order.doorAhead(x, y, z, dx, dy, most)
    local cell = getCell()
    local sx, sy = math.abs(dx) >= math.abs(dy) and (dx > 0 and 1 or -1) or 0, math.abs(dx) >= math.abs(dy) and 0 or (dy > 0 and 1 or -1)
    local fx, fy = math.floor(x), math.floor(y)
    for side = 0, 2 do -- (straight ahead, or a square to the left or right of it)
        local o = side == 0 and 0 or side == 1 and 1 or -1
        local px, py = fx + sy * o, fy + sx * o
        for k = 0, most - 1 do
            local a, b = cell:getGridSquare(px + sx * k, py + sy * k, z), cell:getGridSquare(px + sx * (k + 1), py + sy * (k + 1), z)
            if a == nil or b == nil then break end
            if Walk.asDoor(a:getDoorTo(b)) ~= nil then
                local bx, by = px + sx * (k + 3) + 0.5, py + sy * (k + 3) + 0.5
                if not Body.isStandable(cell:getGridSquare(math.floor(bx), math.floor(by), z)) then bx, by = px + sx * (k + 2) + 0.5, py + sy * (k + 2) + 0.5 end
                return bx, by, px + sx * k + 0.5, py + sy * k + 0.5, sx, sy
            end
            if a:isBlockedTo(b) then break end
        end
    end
    return nil
end

-- "Go on ahead": where to, for each of n people. Through a door ahead when there is one near.
function Order.spots(x, y, z, dx, dy, n)
    local l = math.sqrt((dx or 0) * (dx or 0) + (dy or 0) * (dy or 0))
    if l < 0.1 then dx, dy, l = 0, 1, 1 end
    dx, dy = dx / l, dy / l
    local out = {}
    local bx, by = Order.doorAhead(x, y, z, dx, dy, Order.DOOR)
    local reach = 0
    out.door = bx ~= nil or nil
    if bx == nil then
        reach = Form.room(x, y, z, dx, dy, Order.AHEAD)
        bx, by = x + dx * reach, y + dy * reach
    end
    for i = 1, n do
        local o = math.ceil((i - 1) / 2) * (HN.mod(i, 2) == 0 and 1 or -1) * 1.6
        local px, py = -dy, dx
        if o < 0 then px, py = -px, -py end
        local got = Form.room(bx, by, z, px, py, math.abs(o))
        out[i] = { bx + px * got, by + py * got }
    end
    out.far = reach
    return out
end

---------------------------------------------------------------------------
-- Do they do it?
---------------------------------------------------------------------------

-- For it, against it, and the reason that weighs most against it.
function Order.weigh(rec, st, who, kind, m)
    local k = Order.KINDS[kind]
    local v = Bond.trust(rec, who) + Order.together(rec, who) * Order.TOGETHER
    if Order.more ~= nil then v = v + (HN.tryOnce("order.more", Order.more, rec, st, who, kind) or 0) end
    local cost, why, most = k.risk, "trust", 0
    if k.risk > 0 then
        local body = HN.RT.bodies[rec.id]
        local near = body ~= nil and Goals.zombieNear(st, HN.now(), body:getX(), body:getY(), 18)
        local fright = (50 - Traits.personality(rec, "nerve")) * Order.NERVE + (near and Order.DEAD or 0) + Panic.level(st) * 3 + (m ~= nil and m.door and 3 or 0)
        local hurt = Form.bad(rec) and Order.HURT or 0
        cost = cost + fright + hurt
        if fright > most then why, most = "scared", fright end
        if hurt > most then why = "hurt" end
    end
    return v, cost, why
end

-- Those beside them who missed it.
function Order.pass(m, body, now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    for i = #m.miss, 1, -1 do
        local id = m.miss[i][1]
        local rec, b = Store.get(id), HN.RT.bodies[id]
        local st = rec ~= nil and HN.RT.walkState(id) or nil
        if b ~= nil and rec.party ~= nil and rec.party.w == m.who and not st.asleep and st.down == nil and Panic.level(st) < Order.PANIC
            and math.floor(b:getZ()) == z and HN.dist2(x, y, b:getX(), b:getY()) <= Order.PASS_R * Order.PASS_R then
            local to = m.miss[i][2]
            table.remove(m.miss, i)
            note(id, "got", "passed on")
            Order.pending[#Order.pending + 1] = { id = id, who = m.who, k = m.k, way = m.way, at = now + Order.PASS_MS + Order.delay(rec, st, m.who), x = m.x, y = m.y, dx = m.dx, dy = m.dy,
                miss = m.miss, job = m.job, gx = to ~= nil and to[1] or nil, gy = to ~= nil and to[2] or nil, door = m.door }
            HN.dlog(Store.fullName(rec) .. " is told by a friend (" .. m.k .. ")")
        end
    end
end

local function answer(body, rec, st, m, thought)
    local near = Goals.zombieNear(st, HN.now(), body:getX(), body:getY(), Order.QUIET_R)
    local yes = thought == "orderok"
    if near or m.way == "sign" and yes or m.way == "whisper" and yes then
        if yes and Signs.show(body, rec, st, "up") then return end
        if near and not yes and Signs.show(body, rec, st, "no") then return end
        if near then return end
    end
    if yes and m.way == "sign" then return end -- (on the move: you see them do it)
    Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st)))
end

-- No longer with whoever asked.
function Order.free(id)
    local st = HN.RT.walk[id]
    if st ~= nil then st.ord, st.guns, st.part, st.scout = nil, nil, nil, nil end
end
-- The order is over: as they were.
function Order.drop(rec, st)
    if st.ord == nil then return end
    if st.ord.giveAt ~= nil then HN.Meal.stop(st) end
    if st.ord.trip ~= nil then HN.tryOnce("scout.over", HN.Scout.over, rec, st) end
    st.ord = nil
    Goals.news(rec.id)
end

function Order.take(m, now)
    local rec, body = Store.get(m.id), HN.RT.bodies[m.id]
    if rec == nil or body == nil or rec.party == nil or rec.party.w ~= m.who then
        if m.k == "ahead" and m.others ~= nil then HN.Role.next(m, now) end -- (gone meanwhile: somebody else)
        return
    end
    local st = HN.RT.walkState(m.id)
    if Order.KINDS[m.k].one then return HN.Ask.take(m, rec, body, st, now) end
    if st.asleep or Goals.urgent(st) and m.k ~= "run" and m.k ~= "help" and m.k ~= "with" and m.k ~= "quiet" and m.k ~= "fire" then
        note(m.id, "busy", "has other things to do")
        if m.others ~= nil then HN.Role.next(m, now) end
        return
    end
    -- (v0.3.5) in your own base: they do not go through your cupboards (HN_Feud.BASE_OFF)
    if m.k == "search" and HN.Ask.atBase(rec) then
        note(m.id, "no", "base")
        return Talk.say(rec.id, body, Talk.wording("askno_base", Talk.manner(rec, st)))
    end
    if m.k == "clear" and m.job == nil then return Talk.say(rec.id, body, Talk.wording("nohouse", Talk.manner(rec, st))) end
    local v, cost, why = Order.weigh(rec, st, m.who, m.k, m)
    local afraid = rec.party.why == "fear"
    if not afraid and not Grey.over(rec, st, "order." .. m.k, v - cost, Order.GREY, now) then
        Order.count.no = Order.count.no + 1
        note(m.id, "no", why)
        HN.log(Store.fullName(rec) .. " will not (" .. m.k .. "): " .. why .. " (" .. HN.round(v) .. " for it, " .. HN.round(cost) .. " against)")
        answer(body, rec, st, m, "orderno_" .. why)
        if m.others ~= nil then HN.Role.next(m, now) end -- (then somebody else)
        return
    end
    Order.count.yes = Order.count.yes + 1
    note(m.id, "yes")
    if m.k ~= "quiet" and m.k ~= "fire" and HN.Back ~= nil then HN.Back.leave(m.id, now) end -- (T6: "Run!" in the middle of backing off: they run)
    HN.log(Store.fullName(rec) .. " does as asked: " .. m.k)
    local g = st.goal
    if g ~= nil and g.name == "company" then g.px, g.keep = nil, nil end
    Body.setStride(body, st, 1)
    if st.ord ~= nil and st.ord.giveAt ~= nil then HN.Meal.stop(st) end -- (in the middle of handing something over)
    if st.ord ~= nil and st.ord.trip ~= nil and m.k ~= "quiet" and m.k ~= "fire" then HN.tryOnce("scout.over", HN.Scout.over, rec, st) end -- (called back: what they saw they tell all the same)
    local p = rec.party
    if m.miss ~= nil and #m.miss > 0 then Order.pass(m, body, now) end
    if m.k ~= "hold" then Party.heard(st, m.who) end
    if m.k == "with" then
        p.gap, st.ord, st.guns = nil, nil, nil
        if p.stay ~= nil then Party.stay(rec, nil) end
    elseif m.k == "hold" then
        st.ord = nil
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        Party.stay(rec, body:getX(), body:getY(), body:getZ())
        body:faceLocationF(body:getX() * 2 - m.x, body:getY() * 2 - m.y) -- (away from whoever asked: outward)
    elseif m.k == "quiet" or m.k == "fire" then
        st.guns = m.k == "quiet" and "no" or "yes"
    else
        if p.stay ~= nil then Party.stay(rec, nil) end
        p.gap = m.k == "close" and "close" or nil
        st.ord = m.k ~= "close" and { k = m.k, at = now, x = m.gx, y = m.gy, z = math.floor(body:getZ()), dx = m.dx, dy = m.dy, you = m.k == "help" and Party.front(m.who) or nil, job = m.job, trip = m.trip } or nil
        -- (at once, not at the next look: whoever walks on is a tile further by then)
        if m.k == "ahead" and g ~= nil and g.name == "company" then HN.tryOnce("order.own", Order.own, body, rec, st, g, now) end
        if m.k == "search" or m.k == "help" or m.k == "clear" then HN.Ask.begin(rec, st, st.ord) end
    end
    Goals.news(rec.id)
    answer(body, rec, st, m, "orderok")
end

-- Four times a second (HN_Runtime, "talk.step").
function Order.step(now)
    HN.tryOnce("ask.step", HN.Ask.step, now)
    if HN.Scout ~= nil then HN.tryOnce("scout.step", HN.Scout.step, now) end
    if #Order.pending == 0 then return end
    for i = #Order.pending, 1, -1 do
        local m = Order.pending[i]
        if now >= m.at then
            table.remove(Order.pending, i)
            HN.tryOnce("order.take", Order.take, m, now)
        end
    end
end

---------------------------------------------------------------------------
-- Doing it
---------------------------------------------------------------------------

-- How much the group wants a shape because it was asked for.
local more = Form.more
Form.more = function(w, kind, s)
    local v = more ~= nil and more(w, kind, s) or 0
    local ids = s.ids
    if ids == nil or #ids == 0 then return v end
    local n = 0
    for i = 1, #ids do
        local st = HN.RT.walk[ids[i]]
        local o = st ~= nil and st.ord or nil
        if o ~= nil and Order.KINDS[o.k].shape == kind then n = n + 1 end
    end
    return v + math.max(0, n / #ids - Order.FEW) / (1 - Order.FEW) * Order.WANT -- (one of four doing it moves nobody)
end
-- Was a shape asked for? (Form: then a halt is no ring)
function Order.asked(ids)
    for i = 1, #ids do
        local st = HN.RT.walk[ids[i]]
        if st ~= nil and st.ord ~= nil and Order.KINDS[st.ord.k].shape ~= nil then return true end
    end
    return false
end

-- Does it still hold? And what they do by themselves for it. Once a second from Party.follow: true
-- when that is all they do now.
function Order.own(body, rec, st, g, now)
    local o = st.ord
    if o == nil then return false end
    if o.trip ~= nil then return HN.Scout.own(body, rec, st, g, now) end
    if now - o.at > (Order.LAST[o.k] or 90000) then Order.drop(rec, st) return false end
    if o.k == "help" or o.k == "clear" then g.keep = nil return true end -- (HN_Ask.step has them)
    if o.k == "tend" or o.k == "feed" then return HN.Ask.own(body, rec, st, g, now, o, (Party.front(rec.party.w))) == true end
    if o.k ~= "ahead" then return false end
    if o.x == nil then Order.drop(rec, st) return false end
    local x, y = body:getX(), body:getY()
    local front = Party.front(rec.party.w)
    g.keep = nil -- (not in the shape now: Party.drive would go on steering them)
    -- (you are past it already: no use any more)
    if front ~= nil and (front:getX() - o.x) * o.dx + (front:getY() - o.y) * o.dy > 1 then Order.drop(rec, st) return false end
    local d2 = HN.dist2(x, y, o.x, o.y)
    if d2 <= 1.7 then
        if not o.there then
            o.there = now
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            body:faceLocationF(x + o.dx * 5, y + o.dy * 5)
        end
        if front ~= nil and HN.dist2(x, y, front:getX(), front:getY()) <= Order.MEET * Order.MEET then Order.drop(rec, st) return false end
        return true
    end
    -- (at a walk nobody gets past somebody who walks on)
    local want = 0
    if front ~= nil then
        local fx, fy = front:getX(), front:getY()
        if Party.moving(rec.party.w, now) and HN.Pace.runs(rec) and not (Party.isYou(rec.party.w) and front:isSneaking() == true) then
            want = (x - fx) * o.dx + (y - fy) * o.dy < Order.CLEAR_OF and 2 or 1 -- (at a run till they are well past)
        end
    end
    Party.setPace(body, st, g, want)
    if rec.goalX == nil and (o.goAt == nil or now - o.goAt > 2500) then
        o.tries = (o.tries or 0) + 1
        if o.tries > 4 then Order.drop(rec, st) return false end
        o.goAt = now
        Goals.go(body, rec, st, g, math.floor(o.x), math.floor(o.y), o.z)
    end
    return true
end
function Order.runs(st) return st.ord ~= nil and st.ord.k == "run" end
function Order.busy(st) return st ~= nil and st.ord ~= nil and (Order.KINDS[st.ord.k].own or HN.now() - st.ord.at < 8000) end

-- What "no guns" and "shoot" do to the choice of weapon (HN_Gun).
function Order.guns(rec, st) return st.guns end

---------------------------------------------------------------------------
-- You, by the wheel; and the one in front, among survivors
---------------------------------------------------------------------------

-- A sign of yours, for those who go with you. True: it was an order, and there was somebody to
-- give it to. (Those who do not go with you read it as ever: HN_Signs.)
function Order.sign(player, sign)
    local kind = Order.SIGNS[sign]
    if not Order.ON or kind == nil or player == nil then return false end
    local who = Grudge.key(player)
    if Party.of(who) == nil then return false end
    Order.give(who, player, kind, "sign", player:getForwardDirectionX(), player:getForwardDirectionY())
    return true
end
-- Said (the tests; the wheel's own is Wheel.say).
function Order.speak(player, kind, loud)
    local way = loud and "shout" or player:isSneaking() == true and "whisper" or "word"
    local got, all = Order.give(Grudge.key(player), player, kind, way, player:getForwardDirectionX(), player:getForwardDirectionY())
    return got, all, way
end

Order.LEAD = { line = "orderline", flank = "orderflank", screen = "orderside", guard = "orderrear" }
-- The shape of a group has changed (HN_Form). The one in front says so, when it is a survivor: in
-- a whisper, for these shapes only come up when somebody knows of the dead near by.
function Order.lead(w, kind)
    local thought = Order.LEAD[kind]
    local rec, body = Store.get(w), HN.RT.bodies[w]
    if not Order.ON or thought == nil or rec == nil or body == nil then return false end
    local st, now = HN.RT.walkState(w), HN.now()
    if st.ordSaid ~= nil and now - st.ordSaid < Order.LEAD_MS or Goals.urgent(st) then return false end
    st.ordSaid = now
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    Talk.say(w, body, Talk.wording(thought, Talk.manner(rec, st)))
    HN.tryOnce("order.leadNoise", Sound.make, body, rec, st, "whisper", now, x, y, z, false)
    return true
end

function Order.reset()
    for i = #Order.pending, 1, -1 do Order.pending[i] = nil end
    for k in pairs(Order.last) do Order.last[k] = nil end
    for k in pairs(Order.count) do Order.count[k] = 0 end
    Order.said = nil
    HN.Ask.reset()
    if HN.Scout ~= nil then HN.Scout.reset() end
end

return Order
