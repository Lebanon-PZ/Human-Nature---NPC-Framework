local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Pace = require "HumanNature/HN_Pace"
local Turns = require "HumanNature/HN_Turns"
local Form = require "HumanNature/HN_Form"
local Flow = require "HumanNature/HN_Flow"

local Relax = {}
HN.Relax = Relax

Relax.ON = true
Relax.ROAM, Relax.BACK, Relax.BACK_GO = 12, 5, 7
Relax.BLIND_MS, Relax.BLIND_GO = 20000, 4000
Relax.CALM_MS = 4000
Relax.SCORE = 11
Relax.NEAR, Relax.FAR = 2, 6
Relax.STEP = 2
Relax.PAUSE_MS, Relax.PAUSE_MORE = 5000, 10000
Relax.DOOR_MS = 2000
Relax.FIRST_MS = 4000
Relax.MOST_MS = 15000
Relax.APART = 1.5
Relax.TRIES = 5
Relax.GO = 4
Relax.LEAD, Relax.LEAD_MORE = 4, 4
Relax.SIDE, Relax.SIDE_MORE = 1.8, 2.4
Relax.DRIFT_MS = 3000
Relax.AHEAD = 4
Relax.STRIDE = 0.07
Relax.BEHIND, Relax.ONWARD = 3, 3

local function tense(st, body, front, w, now)
    if Goals.urgent(st) then return true end
    if Party.isYou(w) and (front:isSneaking() == true or front:getVehicle() ~= nil) then return true end
    local g = Form.groups[w]
    if g ~= nil and g.alert then return true end
    return Goals.zombieNear(st, now, body:getX(), body:getY(), Form.ALERT_R)
end

function Relax.now(rec, st, body, front, now)
    local p = rec.party
    if p == nil or p.gap ~= "loose" then return false end
    if not Relax.ON or st == nil or body == nil or front == nil or p.lost ~= nil or p.stay ~= nil or p.why == "fear" or rec.ride ~= nil or st.ord ~= nil or st.talk ~= nil then return false end
    if tense(st, body, front, p.w, now) then
        st.tenseAt = now
        return false
    end
    return st.tenseAt == nil or now - st.tenseAt >= Relax.CALM_MS or now < st.tenseAt
end

local function walking(w, now)
    local t = Party.trails[w]
    return t ~= nil and now - t.movedAt < 1500
end
local function floors(body, front) return math.floor(front:getZ()) ~= math.floor(body:getZ()) end

function Relax.free(rec, st, body, front, now)
    if not Relax.now(rec, st, body, front, now) then return false end
    if floors(body, front) then return false end
    if st.scout ~= nil and st.scout.lines == nil then return false end
    local w, name = rec.party.w, st.goal ~= nil and st.goal.name or nil
    if (name == nil or name == "company" or name == "wander") and Party.moving(w, now) and Pace.of(front, Store.get(w)) > 0 then return false end
    local d = st.pd
    if d == nil then
        local k, t = st.pk, Party.trails[w]
        if name == "company" or k == nil or k.n == nil or now - k.at > (st.sawGo and Relax.BLIND_GO or Relax.BLIND_MS) or t == nil or t.x[k.n] == nil then return false end
        d = math.sqrt(HN.dist2(body:getX(), body:getY(), t.x[k.n], t.y[k.n]))
    end
    return d <= (name ~= "company" and Relax.ROAM or walking(w, now) and Relax.BACK_GO or Relax.BACK)
end
function Relax.upstairs(rec, st, body, front, now) return Relax.now(rec, st, body, front, now) and floors(body, front) end

function Relax.good(w, id, x, y, z, on)
    x, y = math.floor(x) + 0.5, math.floor(y) + 0.5
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
    if sq == nil or sq:isVehicleIntersecting() or Turns.nearDoor(x, y, z) then return false end
    local l, r2 = Party.of(w), Relax.APART * Relax.APART
    for i = 1, l ~= nil and #l or 0 do
        local o, b = l[i] ~= id and Store.get(l[i]) or nil, HN.RT.bodies[l[i]]
        if o ~= nil and b ~= nil and (not on and HN.dist2(b:getX(), b:getY(), x, y) < r2 or o.goalX ~= nil and HN.dist2(o.goalX + 0.5, o.goalY + 0.5, x, y) < r2) then return false end
    end
    return true
end

function Relax.spot(w, id, x, y, fx, fy, z)
    for _ = 1, Relax.TRIES do
        local a = ZombRand(360) * math.pi / 180
        local r = Relax.NEAR + ZombRand(math.floor((Relax.FAR - Relax.NEAR) * 10) + 1) / 10
        local dx, dy = math.cos(a), math.sin(a)
        local got = Form.room(fx, fy, z, dx, dy, r)
        local tx, ty = fx + dx * got, fy + dy * got
        if got >= Relax.NEAR and HN.dist2(x, y, tx, ty) >= Relax.STEP * Relax.STEP and Relax.good(w, id, tx, ty, z) then return tx, ty end
    end
    return nil
end

function Relax.beside(w, id, x, y, fx, fy, z, hx, hy, t, going)
    local side, open = (y - fy) * hx - (x - fx) * hy >= 0 and 1 or -1, false
    for i = 1, Relax.TRIES do
        local s = (i < 3 or open) and side or -side
        local got = Form.room(fx, fy, z, hx, hy, Relax.LEAD + ZombRand(Relax.LEAD_MORE * 10 + 1) / 10)
        local bx, by = fx + hx * got, fy + hy * got
        local out = Form.room(bx, by, z, -hy * s, hx * s, Relax.SIDE + ZombRand(math.floor(Relax.SIDE_MORE * 10) + 1) / 10)
        local tx, ty = bx - hy * s * out, by + hx * s * out
        open = open or out >= Relax.SIDE - 0.3
        if got >= 1 and out >= Relax.SIDE - 0.3 and Relax.good(w, id, tx, ty, z, true) then return tx, ty end
    end
    local l, k = Party.of(w), 0
    for i = 1, l ~= nil and #l or 0 do if l[i] == id then k = i - 1 end end
    local back = math.min(Relax.BEHIND + k * Party.EACH, Relax.ROAM - 4)
    if (fx - x) * hx + (fy - y) * hy < back + (going and -1 or 1) then return nil end
    local tx, ty, tz = Party.place(t, t.last, math.max(1.5, back - Relax.ONWARD), fx, fy)
    if tz == z then return tx, ty, back end
    return nil
end

local function pause(body, st, now)
    st.strollAt = now + (Turns.atDoor(body) and Relax.DOOR_MS or Relax.PAUSE_MS + ZombRand(Relax.PAUSE_MORE + 1))
    st.gazeAt = now + 1000
end

function Relax.score(rec, st)
    local p = rec.party
    if p == nil or p.gap ~= "loose" or st == nil or st.asleep then return 0 end
    local now, front, fr = HN.now(), Party.front(p.w)
    if front == nil or not Relax.free(rec, st, HN.RT.bodies[rec.id], front, now) or fr == nil and front:isAsleep() then return 0 end
    if st.goal ~= nil and st.goal.name == "wander" then return Relax.SCORE end
    if st.pd == nil then return 0 end
    return (st.strollAt ~= nil and now >= st.strollAt or walking(p.w, now) and st.pd > Relax.GO) and Relax.SCORE or 0
end

local function go(body, rec, st, g, x, y, z, now)
    g.goAt = now
    Goals.go(body, rec, st, g, math.floor(x), math.floor(y), z)
end

local function drift(body, rec, st, g, w, front, now, x, y, z)
    local t = Party.trails[w]
    local fx, fy = front:getX(), front:getY()
    local n = math.max(t.first, t.last - 3)
    local hx, hy = fx - t.x[n], fy - t.y[n]
    local l = math.sqrt(hx * hx + hy * hy)
    if l < 0.5 then return end
    hx, hy = hx / l, hy / l
    local first = not g.drift
    g.drift, st.ease = true, nil
    local lag = (fx - x) * hx + (fy - y) * hy
    Body.setStride(body, st, math.max(1, math.min(Party.LONG_STRIDE, 1 + (lag - (g.narrow or 0)) * Relax.STRIDE)))
    if not first and g.goAt ~= nil then
        if now - g.goAt < 900 then return end
        if rec.goalX ~= nil and (now - g.goAt < Relax.DRIFT_MS and not g.narrow
            or (g.tx + 0.5 - fx) * hx + (g.ty + 0.5 - fy) * hy >= 1 and HN.dist2(x, y, g.tx + 0.5, g.ty + 0.5) >= 9) then return end
    end
    if lag < -Relax.AHEAD then return end
    local tx, ty, narrow = Relax.beside(w, rec.id, x, y, fx, fy, z, hx, hy, t, rec.goalX ~= nil)
    g.narrow = narrow
    if tx ~= nil then go(body, rec, st, g, tx, ty, z, now) end
end

function Relax.stroll(body, rec, st, g, now)
    g.rec, g.onBody, g.onSt, g.paused, g.on = rec, body, st, false, true
    local p = rec.party
    local front = p ~= nil and Party.front(p.w) or nil
    if front == nil or not Relax.free(rec, st, body, front, now) then return "leaves off strolling" end
    if st.turn ~= nil and Turns.fresh(st.turn, now) then return nil end
    if st.pasideAt ~= nil and now - st.pasideAt < HN.Way.STAY_MS then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if st.pd == nil then
        if rec.goalX ~= nil then return nil end
        pause(body, st, now)
        return "sees nobody to stay near"
    end
    if walking(p.w, now) and (g.drift or st.pd > Relax.GO) then
        drift(body, rec, st, g, p.w, front, now, x, y, z)
        return nil
    end
    if g.drift then
        pause(body, st, now)
        return "strolls along no further"
    end
    if g.goAt == nil then
        local tx, ty = Relax.spot(p.w, rec.id, x, y, front:getX(), front:getY(), z)
        if tx == nil then
            pause(body, st, now)
            return "stays where they are"
        end
        st.ease = Pace.EASY
        go(body, rec, st, g, tx, ty, z, now)
        return nil
    end
    if rec.goalX ~= nil and now - g.goAt < Relax.MOST_MS then return nil end
    pause(body, st, now)
    return "has strolled about a little"
end

local function put(g)
    if not g.on then return end
    g.on = nil
    local rec, body, st = g.rec, g.onBody, g.onSt
    st.ease = nil
    if body:getCurrentSquare() == nil then return end
    Body.setStride(body, st, 1)
    if rec.goalX ~= nil and rec.goalX == g.tx and rec.goalY == g.ty and not Goals.urgent(st) then Walk.halt(body, rec) end
end

Goals.add({ name = "wander", kind = "company", word = "something to do", keep = 0, score = Relax.score, own = Relax.stroll, ownStop = put,
    setOut = function() return "strolls about" end })
Flow.NOT.wander = true

function Relax.along(body, rec, st, now)
    if not walking(rec.party.w, now) then return false end
    Goals.drop(st, "strolls along")
    st.goal = { name = "wander", goal = Goals.byName.wander, buildings = 0 }
    Relax.stroll(body, rec, st, st.goal, now)
    Goals.news(rec.id)
    return true
end

function Relax.step(body, rec, st, front, now)
    if rec.ride ~= nil or st.asleep or body == nil or front == nil then return end
    local o = st.ord
    if o ~= nil and o.trip == nil and not HN.Order.busy(st) and now - o.at > (HN.Order.LAST[o.k] or 90000) then HN.Order.drop(rec, st) end
    if st.pd ~= nil then st.sawGo = walking(rec.party.w, now) or nil end
    local is = Relax.now(rec, st, body, front, now)
    if st.eased ~= is then
        st.eased = is
        if is then st.strollAt = now + ZombRand(Relax.FIRST_MS + 1) end
        Goals.news(rec.id)
    end
    if not is or st.goal ~= nil or rec.goalX ~= nil or Goals.busy(st) then return end
    if st.chat ~= nil or st.meal ~= nil or st.sign ~= nil then st.strollAt = math.max(st.strollAt or 0, now + 2000) return end
    if st.strollAt == nil or st.strollAt - now > Relax.PAUSE_MS + Relax.PAUSE_MORE then pause(body, st, now) end
    if st.pd ~= nil and (now >= st.strollAt or walking(rec.party.w, now) and st.pd > Relax.GO) then Goals.news(rec.id)
    elseif st.gazeAt ~= nil and now >= st.gazeAt then
        st.gazeAt = now + 4000 + ZombRand(4000)
        local x, y = body:getX(), body:getY()
        if st.pd ~= nil and ZombRand(3) == 0 then body:faceLocationF(front:getX(), front:getY()) return end
        local a = ZombRand(360) * math.pi / 180
        body:faceLocationF(x + math.cos(a) * 5, y + math.sin(a) * 5)
    end
end

local walks = Talk.walks
Talk.walks = function(rec, st, player)
    local p, g = rec.party, st.goal
    if p ~= nil and p.gap == "loose" and st.talk ~= nil and p.lost == nil and p.stay == nil and (g == nil or g.name == "wander") and Party.moving(p.w, HN.now()) then
        Goals.drop(st, "walks along as they talk")
        st.goal = { name = "company", goal = Goals.byName.company, buildings = 0 }
    end
    return walks(rec, st, player)
end

return Relax
