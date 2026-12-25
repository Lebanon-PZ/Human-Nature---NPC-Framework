-- HN_Lure.lua (tactics-plan.md stage T6): one of them draws the dead off, so that the others can get away.
--
-- Too many to stand, and no backing off either: far too many of them, no way back, or somebody with them
-- who can't walk fast enough. Then one may offer: "I'll draw them off. Go!" Nobody is told to. It takes
-- nerve and a kind heart, or people one is fond of, breath to run with, and two good legs (Lure.would).
-- Most never do it. You can't ask for it (yet: Order.KINDS has no slice for it on the wheel).
--
--   draw     out to one side of the others, near enough to be seen, shouting. Those of the dead who are
--            nearer to them than to whom they were after come after them now (Chase.turn), and whatever
--            else hears a shout.
--   lead     away from the others, just far enough ahead not to be caught and not to be lost, calling
--            now and then: some 35 tiles.
--   lose     then they run for it, by the rules anybody runs by (HN_Flee: corners, doors, out of sight),
--            and come back to the others: by the place agreed on when it is far (HN_Rally).
--
-- They are alone out there. Out of breath, hurt, cut off or at the end of their nerve they break off and
-- run; some do not come back. The others think a good deal more of them for it (Grudge "saved").
--
-- st.part = { k = "lure", plan = L }; Lure.on[id] = L = { id, w, phase, dx, dy, x0, y0, at }. For the
-- session only. All numbers are Joe's to change.
--
-- Call rate: whether anybody offers: once every few seconds for a group in that kind of trouble, a dozen
-- sums each. While one does it: four times a second one pass over the dead near them.
--
-- Game calls: those of HN_Back, HN_Sound, HN_Chase.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Panic = require "HumanNature/HN_Panic"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Chase = require "HumanNature/HN_Chase"
local Bond = require "HumanNature/HN_Bond"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Ask = require "HumanNature/HN_Ask"
local Stand = require "HumanNature/HN_Stand"
local Back = require "HumanNature/HN_Back"

local Lure = {}
HN.Lure = Lure

Lure.ON = true
Lure.LEAST = 5             -- fewer of the dead than this are no reason
Lure.ODDS = 2.4            -- so many times more than they can stand; with a slow one, or no way back: from ...
Lure.ODDS_SLOW = 1.2
Lure.LINE = 18             -- would they? points over this
Lure.NERVE, Lure.KIND, Lure.TRUST = 0.35, 0.3, 0.3
Lure.GREY = 5
Lure.THINK_MS, Lure.REST_MS = 3000, 240000
Lure.OUT = 7               -- so far out to the side of the others
Lure.DRAW_MS, Lure.LEAD_MS = 9000, 50000
Lure.FAR = 35              -- led so far
Lure.NEAREST, Lure.KEEP_R = 2.3, 7 -- one this near: they break off; the nearest further off than this: they slow down for them
Lure.CALL_MS = 5000
Lure.TURN_R, Lure.TURN = 12, 0.5 -- they notice from this near; the chance at each look
Lure.on = {}
Lure.count = { offers = 0, turned = 0, done = 0, broke = 0 }
local thinkAt = {}

-- Would this one? Points, and the line.
function Lure.would(rec, st, m, now)
    if Form.bad(rec) or not HN.Pace.runs(rec) or (st.breathLv or 0) >= 2 or Panic.level(st) >= 3 or (st.prBand or 0) >= 2 or st.down ~= nil then return false, -99 end
    local t, n = 0, 0
    for i = 1, #m do if m[i].key ~= rec.id then t, n = t + math.max(-20, math.min(60, Bond.trust(rec, m[i].key))), n + 1 end end
    local v = (Traits.personality(rec, "nerve") - 50) * Lure.NERVE + (Traits.personality(rec, "kindness") - 50) * Lure.KIND + (n > 0 and t / n or 0) * Lure.TRUST
        + ((HN.Skills.level(rec, "Fitness") or 5) - 5) * 2 - Panic.level(st) * 3
    return Grey.over(rec, st, "lure.would", v - Lure.LINE, Lure.GREY, now), v
end

local function shout(rec, body, st, thought, now)
    Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st)))
    HN.tryOnce("lure.noise", Sound.make, body, rec, st, "shout", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
end

-- With HN_Back's look at a group that can't be helped by it. why: "many", "noway", "slow". True: one goes.
function Lure.think(w, g, m, l, front, now, why)
    if not Lure.ON or #l < Lure.LEAST or #m < 3 or thinkAt[w] ~= nil and now < thinkAt[w] then return false end
    thinkAt[w] = now + Lure.THINK_MS
    if (g.odds or 0) < (why == "many" and Lure.ODDS or Lure.ODDS_SLOW) then return false end
    for id, L in pairs(Lure.on) do
        local s = HN.RT.walk[id]
        if s == nil or s.part == nil or s.part.plan ~= L then Lure.on[id] = nil elseif L.w == w then return false end -- (one is at it)
    end
    local best, bestV = nil, nil
    for i = 1, #m do
        local p = m[i]
        -- (not the one in front: the others go by them)
        if p.rec ~= nil and p.id ~= w and p.st.ord == nil and (p.st.partNo == nil or now >= p.st.partNo) and not p.st.asleep then
            local yes, v = Lure.would(p.rec, p.st, m, now)
            if yes and (bestV == nil or v > bestV) then best, bestV = p, v end
        end
    end
    if best == nil then return false end
    local cx, cy, n = 0, 0, 0
    for i = 1, #m do cx, cy, n = cx + m[i].body:getX(), cy + m[i].body:getY(), n + 1 end
    cx, cy = cx / n, cy / n
    local zx, zy = 0, 0
    for i = 1, #l do zx, zy = zx + l[i].x, zy + l[i].y end
    zx, zy = zx / #l - cx, zy / #l - cy
    local d = math.max(0.1, math.sqrt(zx * zx + zy * zy))
    zx, zy = zx / d, zy / d
    -- (to the side with more room: out, and a little toward them)
    local z = math.floor(best.body:getZ())
    local side, room = nil, nil
    for s = -1, 1, 2 do
        local r = Form.room(best.body:getX(), best.body:getY(), z, -zy * s, zx * s, 12) + ((best.body:getX() - cx) * -zy * s + (best.body:getY() - cy) * zx * s) * 0.5
        if room == nil or r > room then side, room = s, r end
    end
    if room < 5 then return false end
    local L = { id = best.id, w = w, at = now, phase = "draw", dx = -zy * side, dy = zx * side, x0 = cx, y0 = cy, z = z, mates = {} }
    for i = 1, #m do if m[i].key ~= best.id then L.mates[#L.mates + 1] = m[i].key end end
    if best.st.fleeing then
        if best.rec.goalX ~= nil then Walk.halt(best.body, best.rec) end
        best.st.prevGoalX = nil
        Flee.standDown(best.body, best.st, now)
    end
    if best.st.part ~= nil then Stand.release(best.id, best.st) end
    best.st.part = { k = "lure", plan = L, at = now }
    best.st.stand = nil
    Ask.on[best.id] = best.st.part
    Lure.on[best.id] = L
    thinkAt[w] = now + Lure.REST_MS
    Lure.count.offers = Lure.count.offers + 1
    -- (where to find each other: the place they know, or else here, behind them)
    if HN.Rally ~= nil and best.rec.party ~= nil and best.rec.party.meet == nil then best.rec.party.meet = { x = math.floor(cx), y = math.floor(cy), z = z } end
    shout(best.rec, best.body, best.st, "drawoff", now)
    L.callAt = now
    HN.log(Store.fullName(best.rec) .. " draws them off (" .. why .. ", " .. HN.round(bestV) .. " for it, the dead " .. HN.round((g.odds or 0) * 10) / 10 .. " times what they can stand)")
    return true
end

local function over(rec, st, L, why, now)
    Lure.on[rec.id] = nil
    st.gapping = nil
    if st.part ~= nil and st.part.plan == L then Stand.release(rec.id, st) end
    st.partNo = now + 30000
    if L.led ~= nil and L.led > 0 and L.phase ~= "draw" then
        for i = 1, #L.mates do
            local o = Store.get(L.mates[i])
            if o ~= nil then HN.Grudge.deed(o, rec.id, "saved") end
        end
        Lure.count.done = Lure.count.done + 1
    else Lure.count.broke = Lure.count.broke + 1 end
    HN.log(Store.fullName(rec) .. " no longer leads them: " .. why .. " (" .. (L.led or 0) .. " of them came along)")
end

-- Four times a second for whoever does it (HN_Ask.step).
function Lure.go(rec, body, st, o, now)
    local L = o.plan
    if Lure.on[rec.id] ~= L then return Stand.release(rec.id, st) end
    if st.down ~= nil or st.asleep or st.fleeing or rec.party == nil then return over(rec, st, L, "they can't", now) end
    if st.swinging then return end
    st.gapping = true -- (no stopping to shoot: HN_Gun)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local n, zx, zy, zz, zo = Flee.zombies()
    local look = L.lookAt == nil or now - L.lookAt >= 1000
    if look then L.lookAt = now end
    local near, led, ax, ay = nil, 0, 0, 0
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= 400 then
            local q = zo[i]
            if not q:isDead() and q:getCurrentSquare() ~= nil then
                local qx, qy = q:getX(), q:getY()
                local d2 = HN.dist2(x, y, qx, qy)
                local mine = Fight.onto(q, body, rec.id)
                if look and not mine and d2 <= Lure.TURN_R * Lure.TURN_R and ZombRand(1000) < Lure.TURN * 1000 then
                    -- (one that is after somebody else of ours, and has this one nearer now, and louder)
                    local who = Chase.chasing(q)
                    local ob = who ~= nil and HN.RT.bodies[who] or nil
                    if who == nil and q:getTarget() ~= nil then who = HN.RT.idOf(q:getTarget()) ob = who ~= nil and HN.RT.bodies[who] or nil end
                    if who == nil and q:getTarget() == nil or ob ~= nil and HN.dist2(qx, qy, ob:getX(), ob:getY()) > d2 * 0.8 and HN.dist2(qx, qy, ob:getX(), ob:getY()) > 2.25 then
                        if HN.tryOnce("lure.turn", Chase.turn, q, rec, now, x, y, z) == true then mine = true Lure.count.turned = Lure.count.turned + 1 end
                    end
                end
                if mine then led = led + 1 end
                if near == nil or d2 < near then near = d2 end
                if d2 <= 144 then local d = math.max(0.5, math.sqrt(d2)) ax, ay = ax + (x - qx) / d / d, ay + (y - qy) / d / d end
            end
        end
    end
    near = near ~= nil and math.sqrt(near) or 99
    L.led = math.max(L.led or 0, led)
    if (st.breathLv or 0) >= 3 or (st.prBand or 0) >= 2 and near < 3 or Panic.level(st) >= 4 or Form.bad(rec) then return over(rec, st, L, "at the end of it", now) end
    if near < Lure.NEAREST and L.phase ~= "draw" then return over(rec, st, L, "they are too near", now) end
    local out = math.sqrt(HN.dist2(x, y, L.x0, L.y0))
    if L.phase == "draw" and (now - L.at >= Lure.DRAW_MS or out >= Lure.OUT and led >= 1 and near <= 5 or near < Lure.NEAREST) then L.phase, L.leadAt, L.goAt = "lead", now, nil end
    if L.phase == "lead" then
        if out >= Lure.FAR or now - L.leadAt >= Lure.LEAD_MS then return over(rec, st, L, "far enough", now) end
        if led == 0 and near > 14 then return over(rec, st, L, "nobody comes along", now) end
    end
    if now - L.callAt >= Lure.CALL_MS and near > 3 then
        L.callAt = now
        shout(rec, body, st, "overhere", now)
    end
    -- the way: out to the side; then on, away from the others, and from the dead
    local dx, dy = L.dx, L.dy
    if L.phase == "lead" then
        local ox, oy = x - L.x0, y - L.y0
        local d = math.max(0.1, math.sqrt(ox * ox + oy * oy))
        local al = math.max(0.1, math.sqrt(ax * ax + ay * ay))
        dx, dy = ox / d * 1.2 + ax / al + L.dx * 0.5, oy / d * 1.2 + ay / al + L.dy * 0.5
        local k = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        dx, dy = dx / k, dy / k
    end
    local wait = L.phase == "lead" and near > Lure.KEEP_R or L.phase == "draw" and out >= Lure.OUT and near > 5
    if wait then -- (not so far that they lose interest)
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        Ask.pace(body, rec, st, o, 0)
        if look then body:faceLocationF(x - ax, y - ay) end
        L.goAt = nil
        return
    end
    Ask.pace(body, rec, st, o, near < 5 and 1 or 0)
    if L.goAt == nil or now - L.goAt >= 1500 or rec.goalX == nil and now - L.goAt >= 400 then
        L.goAt = now
        local far, bx, by, got = 9, nil, nil, 0
        for _, a in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do -- (round what is in the way)
            local c, s = math.cos(a), math.sin(a)
            local ex, ey = dx * c - dy * s, dx * s + dy * c
            local r = Form.room(x, y, z, ex, ey, far)
            if r > got + 2 then bx, by, got = x + ex * r, y + ey * r, r end
        end
        if got < 3 then
            L.shut = (L.shut or 0) + 1
            if L.shut >= 3 then return over(rec, st, L, "no way on", now) end
            return
        end
        L.shut = nil
        Walk.go(body, rec, st, math.floor(bx), math.floor(by), z, nil, nil, "drawing them off")
    end
end
Ask.parts.lure = Lure.go

local leave = Flee.leaveHook
Flee.leaveHook = function(body, rec, st, now, radius, standing)
    if st.part ~= nil and st.part.k == "lure" and Lure.on[rec.id] == st.part.plan then return Fight.STAND_RADIUS end -- (when to run is theirs to say: Lure.go)
    return leave(body, rec, st, now, radius, standing)
end

function Lure.reset()
    for k in pairs(Lure.on) do Lure.on[k] = nil end
    for k in pairs(thinkAt) do thinkAt[k] = nil end
    for k in pairs(Lure.count) do Lure.count[k] = 0 end
end

return Lure
