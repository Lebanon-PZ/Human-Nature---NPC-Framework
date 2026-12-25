-- HN_Stand.lua (v0.3.7, tactics-plan.md stage T5): a group that stands its ground against the dead.
--
-- Until now everybody in a group fought alone, side by side: each only what was after them, each
-- running when they had had enough. This is what people do together:
--
--   Share them out     somebody with nothing on them takes one that is on a friend, or on you. Each
--                      takes a different one while there is another (a claim that runs out by itself).
--   Together it holds  whether this can be stood is judged for all of them (Stand.odds): what they
--                      are up against for what they can carry between them. While it can, those with
--                      nothing on them stay. Everybody's own nerve still has the last word.
--   Hold the doorway   indoors, stopped, with the dead beyond a door: one stands in the way in, the
--                      others a step or two behind (a shape for HN_Form, "door").
--   Swap out           the one in front winded, hurt or at the end of their nerve, and a fresh one
--                      behind them: they change places. Old friends do it sooner (Order.together).
--   Cover the busy     somebody reloading or being bound says so, and what is on them is taken first;
--                      with nothing on them yet, the nearest steps in between.
--   Quiet first        no gun while the hand weapons near by will do (Gun.choose: Stand.QUIET).
--
-- Nobody is moved by this. A person gets one thing to do: st.part = { k = "mates", z = the zombie } or
-- { k = "cover", id = whom }, and HN_Ask walks them in as it does for "Help me!". Who will: by what
-- the one in trouble is to them, their kindness and their nerve (Stand.will). Not when you run:
-- then they run too. "Help me!" still does more: from further off, and whatever they are at.
--
-- For the session only: Stand.groups[with whom] = { at, till, odds, list, claims, door ... }.
-- All numbers are Joe's to change. Hook: Stand.more (fn(rec, st, whom) -> points for going in).
--
-- Call rate: with zombies loaded at all, four times a second for each group the distances to those
-- HN_Flee has listed already, till one is near. With the dead near: twice a second for the group, one pass over the zombies HN_Flee has listed already;
-- the target is asked of those within Stand.R only. Then a few sums for each of the group with
-- each zombie that is on one of them (Stand.MOST at most). The door: once a second, up to 18
-- squares, only indoors and stopped.
--
-- Game calls (javap, 42.23): IsoZombie.getTarget, isDead, isOnFloor; those of HN_Ask and HN_Form.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Flee = require "HumanNature/HN_Flee"
local Chase = require "HumanNature/HN_Chase"
local Fight = require "HumanNature/HN_Fight"
local Pressure = require "HumanNature/HN_Pressure"
local Bond = require "HumanNature/HN_Bond"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Order = require "HumanNature/HN_Order"
local Ask = require "HumanNature/HN_Ask"
require "HumanNature/HN_Scout"

local Stand = {}
HN.Stand = Stand

Stand.ON = true
Stand.MS = 500
Stand.R = 14               -- zombies this near the one in front are looked at
Stand.MOST = 24
Stand.REACH = 8            -- they go this far for a friend
Stand.OWN = 3.5            -- one after them this near: that is theirs, before anybody else's
Stand.DOUBLE = 4           -- one a friend has already: so many tiles further off
Stand.CROWDED = 1.5        -- each further one on the same friend: so many tiles nearer
Stand.BUSY = 4             -- on somebody who is reloading or being bound: so many tiles nearer
Stand.KEEP = 1.5           -- the one they have: so many tiles nearer
Stand.TILL = 1500          -- a claim not renewed runs out
Stand.LINE = -4            -- who goes in for a friend: trust + kindness + nerve over this
Stand.KIND, Stand.NERVE = 0.25, 0.25 -- each point from 50
Stand.GREY = 3
Stand.HOLD = 1             -- they hold while the dead weigh no more than this for each they can carry
Stand.GO = 1.5            -- more than this for each they can carry: nobody goes in any more
Stand.IDLE = 0.5          -- one that is after nobody yet: so much of one that is
Stand.BRAVE = 0.012        -- each point of nerve from 50: that much more, or less
Stand.WINDED = 2           -- (the game's breath moodle) out of breath from here
Stand.TIRED_HP = 60
Stand.SWAP_R, Stand.SWAP_MS, Stand.SWAP_NEW, Stand.OUT_MS = 4.5, 8000, 2500, 5000 -- so near; so long till the next; slower when new to each other; so long out of it
Stand.LATE_MS = 5000       -- the one for the door is not there after so long: whoever is nearer
Stand.COVER_R = 7
Stand.DOOR = 6
Stand.QUIET = 3            -- hand weapons enough near by: the gun has to be worth so many more
Stand.SAY_MS = 9000
Stand.DOWN, Stand.DOWN_R, Stand.DOWN_GO = 6, 12, 1.7 -- (T6) on somebody who lies on the ground: so many tiles nearer; they come from so far; and against so many times more
Stand.UP_GO = 6            -- somebody free this near goes over to them for it
Stand.UP_R = 1.8           -- one of them this near, and none of the dead: they are pulled to their feet
Stand.more = nil
Stand.groups = {}
Stand.count = { shared = 0, swaps = 0, covers = 0, doors = 0, ups = 0 }

local function say(id, thought, now)
    local rec, b, st = Store.get(id), HN.RT.bodies[id], HN.RT.walkState(id)
    if rec == nil or b == nil or st.standSaid ~= nil and now - st.standSaid < Stand.SAY_MS then return end
    st.standSaid = now
    Talk.say(id, b, Talk.wording(thought, Talk.manner(rec, st)))
    HN.tryOnce("stand.noise", Sound.make, b, rec, st, "whisper", now, b:getX(), b:getY(), math.floor(b:getZ()), false)
end

-- Busy with their hands: reloading, bandaging, being bound.
-- (Not a pump or a bolt worked after a shot: that is part of shooting.)
function Stand.busy(st) return st.gun ~= nil and st.gun.doing ~= "rack" or st.treat ~= nil or st.tend ~= nil or st.tended ~= nil end
-- (T6) On the ground, or with their hands full. p: a member of the group (you, too).
local function lies(b) return b:isOnFloor() == true or b:isKnockedDown() == true end
function Stand.fallen(p)
    if p.st ~= nil then return p.st.down ~= nil end
    return HN.tryOnce("stand.lies", lies, p.body) == true
end
function Stand.helpless(p) return Stand.fallen(p) or p.st ~= nil and Stand.busy(p.st) end
-- Can they take part at all? (Somebody who runs, with nothing after them: they can turn round.)
local function able(rec, st, body)
    local runs = st.fleeing == true and (body == nil or (st.prBand or 0) >= 2 or HN.Panic.level(st) >= 3 or Ask.hunted(body, rec, st, HN.now()))
    return st.down == nil and not st.asleep and not runs and st.shelter == nil and st.foe == nil and st.feud == nil and st.away == nil
        and not Stand.busy(st) and not Form.bad(rec)
end
function Stand.tired(rec, st)
    return (st.breathLv or 0) >= Stand.WINDED or HN.Health.overall(rec) < Stand.TIRED_HP or (st.prBand or 0) >= 1
end

-- Would they go in for whom (an id or your key)? v and the line are in points of trust.
function Stand.will(rec, st, whom, now)
    local v = Bond.trust(rec, whom) + (Traits.personality(rec, "kindness") - 50) * Stand.KIND + (Traits.personality(rec, "nerve") - 50) * Stand.NERVE
    if Stand.more ~= nil then v = v + (HN.tryOnce("stand.more", Stand.more, rec, st, whom) or 0) end
    return Grey.over(rec, st, "stand.will", v - Stand.LINE, Stand.GREY, now)
end

---------------------------------------------------------------------------
-- What the group is up against
---------------------------------------------------------------------------

-- Everybody in it: { id or "you", body, rec, st }.
local function members(w, g)
    local out = {}
    local front, fr = Party.front(w)
    if front == nil then return out, nil end
    out[1] = { id = fr ~= nil and w or "you", key = w, body = front, rec = fr, st = fr ~= nil and HN.RT.walkState(w) or nil }
    for i = 1, #g.ids do
        local r, b = Store.get(g.ids[i]), HN.RT.bodies[g.ids[i]]
        if r ~= nil and b ~= nil and r.party ~= nil and r.party.lost == nil and not HN.Scout.away(HN.RT.walkState(r.id)) then out[#out + 1] = { id = r.id, key = r.id, body = b, rec = r, st = HN.RT.walkState(r.id) } end
    end
    return out, front
end

-- The zombies that are after one of them: { z, x, y, on = index of the member }. And how many are
-- about that are after nobody of them yet.
local function threats(m, front)
    local idle = 0
    local n, zx, zy, zz, zo = Flee.zombies()
    local fx, fy, fz, out = front:getX(), front:getY(), math.floor(front:getZ()), {}
    local byBody, byId = {}, {}
    for i = 1, #m do byBody[m[i].body], byId[m[i].id] = i, i end
    -- (seen in game: you walked on while they backed off in turns; what was on them was soon too far from
    -- you to count, and "so few can be stood" ended it with all nine still there)
    local function about(x, y)
        if HN.dist2(fx, fy, x, y) <= Stand.R * Stand.R then return true end
        for i = 2, #m do
            local o = m[i].st.part
            if o ~= nil and o.k == "back" and HN.dist2(m[i].body:getX(), m[i].body:getY(), x, y) <= Stand.R * Stand.R then return true end
        end
        return false
    end
    for i = 1, n or 0 do
        if zz[i] == fz and #out < Stand.MOST and about(zx[i], zy[i]) then
            local q = zo[i]
            if not q:isDead() and q:getCurrentSquare() ~= nil then
                local on = byId[Chase.chasing(q) or ""]
                if on == nil then
                    local t = q:getTarget()
                    on = t ~= nil and byBody[t] or nil
                end
                if on ~= nil then out[#out + 1] = { z = q, x = q:getX(), y = q:getY(), on = on }
                elseif HN.dist2(fx, fy, zx[i], zy[i]) <= Fight.STAND_R * Fight.STAND_R then idle = idle + 1 end
            end
        end
    end
    return out, idle
end

-- You, as somebody who can fight: what you have in hand.
local function yours()
    local s = HN.Stance.testYou or HN.tryOnce("stand.you", HN.Stance.you, getSpecificPlayer(0), HN.now())
    if s == nil then return 0 end
    return s.weapon ~= nil and Pressure.ARMED or Pressure.HANDS
end
-- (T6) Somebody lies there, a friend stands by them and nothing is on them: a hand, and they are up
-- sooner than by themselves (the body's own get-up timer, HN_Bump).
local function up(m, l, now)
    for i = 1, #m do
        local p = m[i]
        if p.rec ~= nil and p.st.down ~= nil and p.st.down.phase ~= "up" and not p.st.down.pulled then
            local x, y, near, close = p.body:getX(), p.body:getY(), p.st.down.phase ~= "down", false
            for k = 1, #l do
                local d2 = HN.dist2(x, y, l[k].x, l[k].y)
                if d2 <= Stand.UP_R * Stand.UP_R then near = true end
                if d2 <= Stand.OWN * Stand.OWN then close = true end
            end
            -- (seen in game: they stumble a tile or more back before they lie, and nobody came the last step) The
            -- nearest with nothing on them goes over to them, while they fall already; not with one of the dead close.
            local best, bestD = nil, Stand.UP_GO * Stand.UP_GO
            for k = 1, close and 0 or #m do
                local q = m[k]
                if k ~= i and q.rec ~= nil and q.st.part ~= nil and q.st.part.k == "raise" and q.st.part.id == p.id then best = nil break end
                if k ~= i and q.rec ~= nil and (q.st.part == nil or q.st.part.k == "mates") and able(q.rec, q.st, q.body) and q.st.ord == nil and not q.st.stand and not q.st.swinging
                    and math.floor(q.body:getZ()) == math.floor(p.body:getZ()) then
                    local d2 = HN.dist2(x, y, q.body:getX(), q.body:getY())
                    if d2 <= bestD then best, bestD = q, d2 end
                end
            end
            if best ~= nil and best.body:CanSee(p.body) == true and Stand.will(best.rec, best.st, p.key, now) then
                best.st.part = { k = "raise", id = p.id, whom = p.key, at = now }
                Ask.on[best.id] = best.st.part
                HN.log(Store.fullName(best.rec) .. " goes to help " .. Store.fullName(p.rec) .. " up, " .. HN.round(math.sqrt(bestD) * 10) / 10 .. " tiles off")
            end
            for k = 1, #m do
                local q = m[k]
                if not near and k ~= i and q.rec ~= nil and p.st.down.pulled == nil and q.st.down == nil and not q.st.swinging and not q.st.fleeing
                    and math.floor(q.body:getZ()) == math.floor(p.body:getZ()) and HN.dist2(x, y, q.body:getX(), q.body:getY()) <= Stand.UP_R * Stand.UP_R then
                    p.st.down.pulled = q.id
                    HN.tryOnce("stand.pullUp", function() p.body:setReanimateTimer(1) end)
                    say(q.id, "getup", now)
                    HN.Grudge.deed(p.rec, q.id, "beside")
                    Stand.count.ups = Stand.count.ups + 1
                    HN.log(Store.fullName(q.rec) .. " pulls " .. Store.fullName(p.rec) .. " to their feet")
                    if q.st.part ~= nil and q.st.part.k == "raise" then Stand.release(q.id, q.st) end
                end
            end
        end
    end
end

-- What they are up against, for what they can carry between them: 1 = just as much.
-- idle: those about that are after nobody yet count for Stand.IDLE each.
function Stand.odds(m, l, idle)
    local can = 0
    for i = 1, #m do
        if m[i].rec == nil then can = can + yours()
        elseif able(m[i].rec, m[i].st, m[i].body) then can = can + Pressure.carries(m[i].rec, m[i].body) * ((m[i].st.breathLv or 0) >= Stand.WINDED and 0.6 or 1) end
    end
    if can <= 0 then return 99 end
    return (#l + (idle or 0) * Stand.IDLE) / can
end
-- Those with nothing on them: do they stay, as long as the others hold?
function Stand.steady(rec, st, now)
    local w = rec.party ~= nil and rec.party.lost == nil and rec.party.w or rec.id
    local g = Stand.groups[w]
    if g == nil or g.till == nil or now > g.till or g.odds == nil or rec.party ~= nil and rec.party.stay ~= nil or rec.party ~= nil and rec.party.why == "fear" then return false end
    if HN.Scout.away(st) then return false end -- (v0.3.8: out on their own: nobody stands with them)
    if Form.bad(rec) or HN.Panic.level(st) >= 3 or (st.prBand or 0) >= 2 then return false end
    local line = Stand.HOLD + (Traits.personality(rec, "nerve") - 50) * Stand.BRAVE
    return Grey.over(rec, st, "stand.steady", (line - g.odds) * 10, 1.5, now)
end

---------------------------------------------------------------------------
-- Who takes which
---------------------------------------------------------------------------

local function release(id, st)
    if st ~= nil and st.part ~= nil then
        st.part = nil
        Goals.news(id)
    end
end
Stand.release = release

local function share(w, g, m, l, now)
    local claims = g.claims
    for z, c in pairs(claims) do for id, at in pairs(c) do if now - at > Stand.TILL then c[id] = nil end end end
    local onN = {}
    for i = 1, #l do onN[l[i].on] = (onN[l[i].on] or 0) + 1 end
    -- those with one on them have that one
    local free = {}
    for i = 1, #m do
        local p, own, ownD = m[i], nil, nil
        for k = 1, #l do
            if l[k].on == i then
                local d = HN.dist2(p.body:getX(), p.body:getY(), l[k].x, l[k].y)
                if ownD == nil or d < ownD then own, ownD = l[k], d end
            end
        end
        if own ~= nil and ownD <= Stand.OWN * Stand.OWN then
            claims[own.z] = claims[own.z] or {}
            claims[own.z][p.id] = now
            if p.rec ~= nil and (p.st.part == nil or p.st.part.plan == nil) then release(p.id, p.st) end
        elseif p.rec ~= nil and i > 1 or p.rec ~= nil and w == p.id then free[#free + 1] = i end
    end
    for f = 1, #free do
        local p = m[free[f]]
        local st, rec = p.st, p.rec
        local had = st.part
        local best, bestV = nil, nil
        if able(rec, st, p.body) and not (had ~= nil and had.k == "raise") and not (st.ord ~= nil and Order.KINDS[st.ord.k].own) and not (st.outTill ~= nil and now < st.outTill) and st.help == nil and st.talk == nil then
            local x, y, z = p.body:getX(), p.body:getY(), math.floor(p.body:getZ())
            for k = 1, #l do
                local t = l[k]
                if t.on ~= free[f] then
                    local d2 = HN.dist2(x, y, t.x, t.y)
                    local fell = Stand.fallen(m[t.on])
                    local reach = fell and Stand.DOWN_R or Stand.REACH
                    if d2 <= reach * reach and (g.odds or 0) <= Stand.GO * (fell and Stand.DOWN_GO or 1) and (fell or st.part == nil or st.part.plan == nil) and math.floor(m[t.on].body:getZ()) == z and Flee.knows(st, now, t.x, t.y, d2, Flee.MEMORY_MS) then
                        local v = math.sqrt(d2) - (onN[t.on] - 1) * Stand.CROWDED
                        for id in pairs(claims[t.z] or {}) do if id ~= p.id then v = v + Stand.DOUBLE end end
                        if m[t.on].st ~= nil and Stand.busy(m[t.on].st) then v = v - Stand.BUSY end
                        if fell then v = v - Stand.DOWN end
                        if had ~= nil and had.z == t.z then v = v - Stand.KEEP end
                        if bestV == nil or v < bestV then best, bestV = t, v end
                    end
                end
            end
        end
        if best ~= nil and (had ~= nil and had.z == best.z or Stand.will(rec, st, m[best.on].key, now)) and (st.partNo == nil or now >= st.partNo) then
            claims[best.z] = claims[best.z] or {}
            claims[best.z][p.id] = now
            if had == nil or had.k ~= "mates" or had.z ~= best.z then
                if had == nil then
                    Stand.count.shared = Stand.count.shared + 1
                    HN.log(Store.fullName(rec) .. " goes in for " .. (m[best.on].rec ~= nil and Store.fullName(m[best.on].rec) or "you"))
                end
                st.part = { k = "mates", z = best.z, at = now, whom = m[best.on].key }
                Ask.on[p.id] = st.part
            end
            st.part.seen = now
            -- (they ran before anybody could look round: with the others standing, they turn)
            if st.fleeing then
                if rec.goalX ~= nil then Walk.halt(p.body, rec) end
                st.prevGoalX = nil
                Flee.standDown(p.body, st, now)
            end
        elseif had ~= nil and had.k == "mates" then release(p.id, st) end
    end
end

---------------------------------------------------------------------------
-- Covering, swapping, the door
---------------------------------------------------------------------------

local function cover(g, m, l, now)
    for i = 1, #m do
        local p = m[i]
        if (p.rec ~= nil and Stand.busy(p.st) or Stand.fallen(p)) and g.tx ~= nil then
            if p.st ~= nil and p.st.down == nil then say(p.id, p.st.gun ~= nil and "reloading" or "coverme", now) end
            local px, py = p.body:getX(), p.body:getY()
            local dx, dy = g.tx - px, g.ty - py
            local d = math.sqrt(dx * dx + dy * dy)
            local has, best, bestD = false, nil, nil
            for k = 1, #m do
                local q = m[k]
                if q.rec ~= nil and k ~= i then
                    if q.st.part ~= nil and q.st.part.k == "cover" and q.st.part.id == p.id then has = true end
                    local d2 = HN.dist2(px, py, q.body:getX(), q.body:getY())
                    if q.st.part == nil and able(q.rec, q.st) and q.st.ord == nil and not q.st.stand and (q.st.outTill == nil or now >= q.st.outTill) and d2 <= Stand.COVER_R * Stand.COVER_R and (bestD == nil or d2 < bestD) then best, bestD = q, d2 end
                end
            end
            if not has and best ~= nil and d > 2.5 and d <= Stand.R and Stand.will(best.rec, best.st, p.key, now) then
                Stand.count.covers = Stand.count.covers + 1
                best.st.part = { k = "cover", id = p.id, whom = p.key, at = now, x = px + dx / d * 1.3 - dy / d * 0.9, y = py + dy / d * 1.3 + dx / d * 0.9, dx = dx / d, dy = dy / d }
                Ask.on[best.id] = best.st.part
                HN.log(Store.fullName(best.rec) .. " steps in front of " .. (p.rec ~= nil and Store.fullName(p.rec) or "you"))
            end
        end
    end
end

-- The one in front has had enough, and a fresh one is behind them.
local function swap(w, g, f, m, l, now)
    if g.swapAt ~= nil and now - g.swapAt < Stand.SWAP_MS or f.kind ~= "door" and f.kind ~= "line" then return end
    for i = 2, #m do
        local p = m[i]
        local k = f.slot[p.id]
        if k ~= nil and HN.Role.nature(f.kind, k, #f.ids, f.places[k]) == "front" and p.st.down == nil and Stand.tired(p.rec, p.st) then
            p.st.tiredAt = p.st.tiredAt or now
            local best, bestD = nil, nil
            for j = 2, #m do
                local q = m[j]
                if j ~= i and f.slot[q.id] ~= nil and able(q.rec, q.st) and not Stand.tired(q.rec, q.st) and HN.Role.nature(f.kind, f.slot[q.id], #f.ids, f.places[f.slot[q.id]]) ~= "front" and not q.st.stand and (q.st.outTill == nil or now >= q.st.outTill) then
                    local d = HN.dist2(p.body:getX(), p.body:getY(), q.body:getX(), q.body:getY())
                    if d <= Stand.SWAP_R * Stand.SWAP_R and (bestD == nil or d < bestD) then best, bestD = q, d end
                end
            end
            if best ~= nil and now - p.st.tiredAt >= (1 - Order.together(p.rec, w)) * Stand.SWAP_NEW and Stand.will(best.rec, best.st, p.key, now) then
                g.swapAt, p.st.tiredAt = now, nil
                f.slot[p.id], f.slot[best.id] = f.slot[best.id], k
                p.st.outTill, p.st.stand = now + Stand.OUT_MS, nil
                release(p.id, p.st)
                Stand.count.swaps = Stand.count.swaps + 1
                say(p.id, "swapout", now)
                HN.log(Store.fullName(best.rec) .. " changes places with " .. Store.fullName(p.rec) .. ", who has had enough")
                -- (what is on the one takes the other)
                for t = 1, #l do
                    if l[t].on == i then
                        best.st.part = { k = "mates", z = l[t].z, at = now, seen = now, whom = p.key }
                        Ask.on[best.id] = best.st.part
                        g.claims[l[t].z] = { [best.id] = now }
                        break
                    end
                end
                local bx, by = best.body:getX(), best.body:getY()
                Walk.go(p.body, p.rec, p.st, math.floor(bx), math.floor(by), math.floor(p.body:getZ()), nil, nil, "to let another take over")
                return best.id
            end
        else p.st.tiredAt = nil end
    end
end

-- (v0.3.10, seen in game: the one who was to hold a door stood behind the others in a small room, and
-- nobody held it) Not there after so long, and somebody else is nearer to it: they take it.
local function nearest(f, m, now)
    if f.kind ~= "door" or f.dq == nil then f.lateAt = nil return end
    local first, best, bestD, d1 = nil, nil, nil, nil
    for i = 2, #m do
        local p = m[i]
        local d = math.sqrt(HN.dist2(p.body:getX(), p.body:getY(), f.dq.x, f.dq.y))
        if f.slot[p.id] == 1 then first, d1 = p, d
        elseif f.slot[p.id] ~= nil and able(p.rec, p.st, p.body) and not p.st.stand and (bestD == nil or d < bestD) then best, bestD = p, d end
    end
    if first == nil or d1 <= 1.3 then f.lateAt = nil return end
    f.lateAt = f.lateAt or now
    if best == nil or now - f.lateAt < Stand.LATE_MS or bestD > d1 - 0.8 then return end
    f.slot[first.id], f.slot[best.id], f.lateAt = f.slot[best.id], 1, nil
    HN.log(Store.fullName(best.rec) .. " takes the door, being nearer than " .. Store.fullName(first.rec))
end

-- Indoors and stopped, the dead beyond a door: that door. f: the shape's group (HN_Form).
function Stand.doorFor(f, front, now)
    if not Stand.ON or not f.inside or not f.alert or f.tx == nil or f.around then return nil end
    local x, y, z = front:getX(), front:getY(), math.floor(front:getZ())
    local dx, dy = f.tx - x, f.ty - y
    local _, _, ix, iy, sx, sy = Order.doorAhead(x, y, z, dx, dy, Stand.DOOR)
    if ix == nil or (f.tx - ix) * sx + (f.ty - iy) * sy < 0.6 then return nil end
    return { x = ix, y = iy, z = z, dx = sx, dy = sy }
end

---------------------------------------------------------------------------
-- Doing it (HN_Ask.step, four times a second for whoever has a part)
---------------------------------------------------------------------------

function Stand.go(rec, body, st, o, now)
    if o.k == "mates" then
        local z = o.z
        if z:isDead() or z:getCurrentSquare() == nil or now - o.seen > Stand.TILL * 2 then return release(rec.id, st) end
        Ask.goAt(rec, body, st, o, now)
        return
    end
    local q, qst = HN.RT.bodies[o.id], o.id ~= "you" and HN.RT.walkState(o.id) or nil
    if q == nil and o.id == "you" then q = getSpecificPlayer(0) end
    if q == nil or not Stand.helpless({ body = q, st = qst }) or now - o.at > 20000 then return release(rec.id, st) end
    local _, zd = Ask.threat(body, st, now)
    if zd ~= nil and zd <= Stand.OWN then Ask.goAt(rec, body, st, o, now) return end -- (they stay by them: no running out at one far off)
    if st.swinging or st.down ~= nil or st.fleeing or st.finishing then return end
    if HN.dist2(body:getX(), body:getY(), o.x, o.y) > 0.8 then
        if rec.goalX == nil and (o.goAt == nil or now - o.goAt > 1200) then
            o.goAt = now
            Ask.pace(body, rec, st, o, 1)
            local sq = getCell():getGridSquare(math.floor(o.x), math.floor(o.y), math.floor(body:getZ()))
            if sq == nil or not Body.isStandable(sq) or not HN.Way.stepTo(body, rec, sq) then Walk.go(body, rec, st, math.floor(o.x), math.floor(o.y), math.floor(body:getZ()), nil, nil, "to cover somebody") end
        end
        return
    end
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    body:faceLocationF(body:getX() + o.dx * 5, body:getY() + o.dy * 5)
end

-- Over to somebody on the ground, to pull them up (up, above).
Ask.parts.raise = function(rec, body, st, o, now)
    local q, qst = HN.RT.bodies[o.id], HN.RT.walk[o.id]
    if q == nil or qst == nil or qst.down == nil or qst.down.phase == "up" or st.down ~= nil or st.fleeing or now - o.at > 6000 then return release(rec.id, st) end
    if st.swinging then return end
    local x, y, qx, qy = body:getX(), body:getY(), q:getX(), q:getY()
    if HN.dist2(x, y, qx, qy) > 1.96 then
        if o.goAt == nil or now - o.goAt > 700 then
            o.goAt = now
            Ask.pace(body, rec, st, o, 0)
            local d = math.sqrt(HN.dist2(x, y, qx, qy))
            local sx, sy, z = math.floor(qx + (x - qx) / d), math.floor(qy + (y - qy) / d), math.floor(q:getZ())
            local sq = getCell():getGridSquare(sx, sy, z)
            if d <= 3 and sq ~= nil and Body.isStandable(sq) then HN.Way.stepTo(body, rec, sq) else Walk.go(body, rec, st, sx, sy, z, nil, nil, "to help somebody up") end
        end
        return
    end
    Walk.halt(body, rec)
    body:faceLocationF(qx, qy)
end

-- Does this one stay where they are, though the dead are near? (HN_Flee asks before each look)
-- Before anybody runs, a look at how all of them stand (seen in game: each ran on their own the moment
-- a zombie showed, half a second before "together this can be held" had been worked out).
local function fresh(rec, now)
    local w = rec.party ~= nil and rec.party.lost == nil and rec.party.w or rec.id
    local f, g = Party.of(w) ~= nil and Stand.group(w) or nil, Stand.groups[w]
    if f ~= nil and Stand.ON and (g == nil or g.at == nil or now - g.at >= Stand.MS or now < g.at) then HN.tryOnce("stand.look", Stand.look, w, f, now) end
end
local leave = Flee.leaveHook
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    fresh(rec, now)
    if st.outTill ~= nil and now < st.outTill and not st.fleeing and Stand.steady(rec, st, now) and not Ask.hunted(body, rec, st, now, 1.2) then return Fight.STAND_RADIUS end
    local v = leave(body, rec, st, now, radius, standing)
    if v ~= nil or not Stand.ON or st.fleeing then return v end -- (also one whose zombie has just died under their hands)
    local s = Stand.steady(rec, st, now)
    if s and not Ask.hunted(body, rec, st, now) then return Fight.STAND_RADIUS end
    if Stand.debug ~= nil then Stand.debug(rec, st, s, now) end -- (the Hold test: why not)
    return nil
end
-- Changed places with a fresh one: what was after them is that one's now, unless it is right on them.
local after = Fight.after
Fight.after = function(z, body, id)
    local st = HN.RT.walk[id]
    if st ~= nil and st.outTill ~= nil and HN.now() < st.outTill and not st.fleeing and HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > 1.44 then return false end
    return after(z, body, id)
end
Flee.afterHook = Fight.after

---------------------------------------------------------------------------

-- Hand weapons near this one that could do it: how much they carry between them (Gun.inputs).
function Stand.hands(rec, body)
    local w = rec.party ~= nil and rec.party.lost == nil and rec.party.w or rec.id
    local l = Party.of(w)
    if not Stand.ON or l == nil then return 0 end
    local v, x, y = 0, body:getX(), body:getY()
    local function add(id)
        local r, b = Store.get(id), HN.RT.bodies[id]
        if r == nil or b == nil or id == rec.id then return end
        local st = HN.RT.walkState(id)
        local h = Fight.weapon(id, b)
        if h ~= nil and not h.gun and able(r, st) and HN.dist2(x, y, b:getX(), b:getY()) <= Stand.REACH * Stand.REACH then v = v + Pressure.carries(r, b) end
    end
    if Store.get(w) ~= nil then add(w) end
    for i = 1, #l do add(l[i]) end
    return v
end
-- Points against the gun (Gun.choose): q.mates of the hands, q.heavy what is on them.
function Stand.quiet(q)
    if q.mates == nil or q.mates <= 0 or q.asked == "yes" or q.last then return 0 end
    local share = (q.mates + q.quiet) / math.max(0.5, q.heavy)
    return Stand.QUIET * math.max(0, math.min(1, (share - 0.5) * 2)) -- (from half of what it takes)
end

function Stand.look(w, f, now)
    local g = Stand.groups[w]
    if g == nil then g = { claims = {} } Stand.groups[w] = g end
    g.at = now
    local m, front = members(w, f)
    -- (you run: so do they)
    local flees = front == nil or m[1].rec == nil and (front:isRunning() or front:isSprinting()) and front:isPlayerMoving() or m[1].rec ~= nil and m[1].st.fleeing == true
    local l, idle = {}, 0
    if not flees and #m > 1 then l, idle = threats(m, front) end
    g.n, g.tx, g.ty = #l, f.tx, f.ty
    if #l == 0 then
        -- (seen in game: three came in sight, after nobody yet, and three people with bats and somebody
        -- they care for ran off. A few that only stand about are held like any; a crowd is not.)
        g.odds = idle > 0 and Stand.odds(m, l, idle) or nil
        for i = 1, #m do if m[i].rec ~= nil and m[i].st.part ~= nil and m[i].st.part.plan == nil and (flees or m[i].st.part.k == "mates") then release(m[i].id, m[i].st) end end
        if flees then
            if HN.Back ~= nil then
                -- (T6: the one in front has run, and they are a survivor: the others may still keep together)
                if front ~= nil and m[1].rec ~= nil and #m > 1 then
                    l, idle = threats(m, front)
                    g.odds = #l > 0 and Stand.odds(m, l, idle) or nil
                end
                HN.tryOnce("back.look", HN.Back.look, w, g, m, l, idle, front, true, now)
            end
            return
        end
    else g.odds = Stand.odds(m, l, idle) end
    g.till = now + Stand.TILL
    if #m > 1 then up(m, l, now) end
    if HN.Back ~= nil and HN.tryOnce("back.look", HN.Back.look, w, g, m, l, idle, front, false, now) == true then return end -- (T6: they back off in turns)
    if #l > 0 then share(w, g, m, l, now) end
    -- (seen in game: the dead stood beyond the door, after nobody; the one who held it was worn out, and
    -- went on holding it) also when nobody is being gone for just now
    if #l > 0 or f.alert then swap(w, g, f, m, l, now) end
    if f.alert then nearest(f, m, now) end
    cover(g, m, l, now)
end

-- The group as HN_Form has it; or, before they have walked a step together, just who they are.
function Stand.group(w)
    if Form.groups[w] ~= nil then return Form.groups[w] end
    local l, ids = Party.of(w), {}
    for i = 1, l ~= nil and #l or 0 do
        local r = Store.get(l[i])
        if r ~= nil and r.party ~= nil and r.party.lost == nil and r.party.stay == nil and HN.RT.bodies[l[i]] ~= nil then ids[#ids + 1] = l[i] end
    end
    return #ids > 0 and { kind = "none", ids = ids, slot = {}, places = {} } or nil
end
-- Is a zombie near them at all? Distances only.
function Stand.near(w)
    local front = Party.front(w)
    if front == nil then return false end
    local n, zx, zy = Flee.zombies()
    local x, y = front:getX(), front:getY()
    for i = 1, n or 0 do if HN.dist2(x, y, zx[i], zy[i]) <= Stand.R * Stand.R then return true end end
    return false
end

-- Four times a second with the steps (HN_Runtime, "talk.step").
function Stand.step(now)
    if not Stand.ON then return end
    local n = Flee.zombies() or 0
    for w in pairs(Party.all()) do
        local f, g = Stand.group(w), Stand.groups[w]
        if f ~= nil and (f.alert or n > 0 and Stand.near(w) or g ~= nil and g.till ~= nil and now <= g.till) and (g == nil or g.at == nil or now - g.at >= Stand.MS or now < g.at) then HN.tryOnce("stand.look", Stand.look, w, f, now) end
    end
    for w, g in pairs(Stand.groups) do
        if Party.of(w) == nil or g.till ~= nil and now > g.till + 5000 then Stand.groups[w] = nil end
    end
end

function Stand.reset()
    for k in pairs(Stand.groups) do Stand.groups[k] = nil end
    for k in pairs(Stand.count) do Stand.count[k] = 0 end
end

return Stand
