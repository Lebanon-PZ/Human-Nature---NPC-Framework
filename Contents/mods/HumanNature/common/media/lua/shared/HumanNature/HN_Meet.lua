local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Sense = require "HumanNature/HN_Sense"
local Traits = require "HumanNature/HN_Traits"
local Panic = require "HumanNature/HN_Panic"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"

local Meet = {}
HN.Meet = Meet

Meet.ON = true
Meet.NEAR, Meet.FAR = 12, 40
Meet.NEAR_MS, Meet.FAR_MS, Meet.VFAR_MS = 2000, 4000, 8000
Meet.PAIRS = 120
Meet.LINES = 3
Meet.LAP_MS = 1000
Meet.POS_MS = 500
Meet.EYES_MS = 5000
Meet.FORGET_MS = 10000
Meet.KEEP_MS = 300000
Meet.FACE_R = 12
Meet.FACE_MS = 30000
Meet.AGAIN_MIN = 60
Meet.FADE_ONCE = 7 * 24 * 60
Meet.FEAR_R = 25
Meet.LOOK_BACK = 12
Meet.HOUSE_MS = 180000
Meet.MAKING_FOR = 15
Meet.frightHook = nil
Meet.nearHook, Meet.NEAR_HOOK_R = nil, 6
Meet.TOGETHER_MIN = 30
Meet.timeHook = nil
Meet.againHook = nil

Meet.count = { laps = 0, pairs = 0, lines = 0, waits = 0, seen = 0 }

local ids, n = {}, 0
local ai, bi = 1, 2
local lapAt = nil
local due = {}
local P = {}

local listeners = {}
function Meet.listen(fn) listeners[#listeners + 1] = fn end

function Meet.reset()
    ids, n, ai, bi, lapAt, due, P = {}, 0, 1, 2, nil, {}, {}
    Meet.count = { laps = 0, pairs = 0, lines = 0, waits = 0, seen = 0 }
end

function Meet.sees(st, id, now)
    local e = st.ppl ~= nil and st.ppl[id] or nil
    return e ~= nil and (now or HN.now()) - e.at <= Meet.FORGET_MS
end

function Meet.near(st, x, y, r, now)
    if st.ppl == nil then return 0 end
    now = now or HN.now()
    local k = 0
    for _, e in pairs(st.ppl) do
        if now - e.at <= Meet.FORGET_MS and HN.dist2(x, y, e.x, e.y) <= r * r then k = k + 1 end
    end
    return k
end

function Meet.met(rec, key)
    return rec.met ~= nil and rec.met[key] or nil
end

local function fades(m) return Meet.FADE_ONCE * math.max(1, m.n or 1) end

function Meet.face(rec, key, nowMin)
    rec.met = rec.met or {}
    local m = rec.met[key]
    if m == nil then
        for k, e in pairs(rec.met) do
            if nowMin - e.l > fades(e) and not Grudge.holds(rec, k) then rec.met[k] = nil end
        end
        m = { f = nowMin, l = nowMin, n = 1 }
        rec.met[key] = m
        return m
    end
    local since = nowMin - m.l
    if since > 0 and since <= Meet.TOGETHER_MIN and Meet.timeHook ~= nil then HN.tryOnce("meet.time", Meet.timeHook, rec, key, since) end
    if nowMin - m.l >= Meet.AGAIN_MIN then
        m.n = (m.n or 1) + 1
        m.before, m.back = m.l, nowMin
        if Meet.againHook ~= nil then HN.tryOnce("meet.again", Meet.againHook, rec, key) end
    end
    m.l = nowMin
    return m
end

local function idle(rec, st, body)
    return rec.goalX == nil and (Body.paces[body] or 0) == 0 and not st.asleep and not st.swinging and st.meal == nil and st.gun == nil
        and not Goals.busy(st) and not Goals.fixed(st)
end

function Meet.fright(body, rec, st, oid, obody, ost, ox, oy, now)
    local e = st.ppl[oid]
    if e.fled == ost.fleeFrom then return false end
    e.fled = ost.fleeFrom
    if st.asleep or st.fleeing then return false end
    local up
    if Meet.frightHook ~= nil then up = HN.tryOnce("meet.fright", Meet.frightHook, rec, st, oid) end
    if up == nil then up = Panic.UP * Panic.mult(rec) end
    if not Traits.has(rec, "base:desensitized") and up > 0 then Panic.set(rec, st, math.min(100, (st.panic or 0) + up)) end
    local looks = idle(rec, st, body)
    if looks then
        local q = P[oid]
        body:faceLocationF(ox - q.fx * Meet.LOOK_BACK, oy - q.fy * Meet.LOOK_BACK)
    end
    HN.log(Store.fullName(rec) .. " sees " .. Store.fullName(Store.get(oid)) .. " running for their life" .. (looks and " and looks where they came from" or ""))
    return true
end

local function homes(rec, st, oid, orec, m, b)
    if b == nil or orec.home == nil or orec.home.b ~= b or m == nil then return end
    if m.h ~= b then
        m.h = b
        HN.dlog(Store.fullName(rec) .. " sees that " .. Store.fullName(orec) .. " lives here")
    end
    if rec.home ~= nil and rec.home.b == b and (rec.home.at or 0) > (orec.home.at or 0) and not (rec.hh ~= nil and rec.hh == orec.hh) then
        rec.home = nil
        Goals.news(rec.id)
        HN.log(Store.fullName(rec) .. " finds " .. Store.fullName(orec) .. " already lives here, and will look for somewhere else")
    end
end

local function sees(a, b, body, obody, d2, now)
    local rec, orec = Store.get(a), Store.get(b)
    if rec == nil or orec == nil then return end
    local st, ost = HN.RT.walkState(a), HN.RT.walkState(b)
    if st.ppl == nil then st.ppl = {} end
    local q = P[b]
    local e = st.ppl[b]
    local fresh = e == nil or now - e.at > Meet.FORGET_MS
    if e == nil then
        e = {}
        st.ppl[b] = e
    end
    if fresh then e.since = now end
    e.at, e.x, e.y, e.z = now, q.x, q.y, q.z
    if q.bAt == nil or now - q.bAt > Meet.NEAR_MS then
        local _, id = Places.buildingOf(obody:getCurrentSquare())
        q.b, q.bAt = id, now
    end
    e.b = q.b
    local m = Meet.met(rec, b)
    if d2 <= Meet.FACE_R * Meet.FACE_R and (m == nil or e.faceAt == nil or now - e.faceAt >= Meet.FACE_MS) then
        e.faceAt = now
        m = Meet.face(rec, b, Places.now())
    end
    homes(rec, st, b, orec, m, e.b)
    if ost.fleeing and (Body.paces[obody] or 0) >= 1 and d2 <= Meet.FEAR_R * Meet.FEAR_R then
        HN.tryOnce("meet.fear", Meet.fright, body, rec, st, b, obody, ost, q.x, q.y, now)
    end
    if Meet.nearHook ~= nil and d2 <= Meet.NEAR_HOOK_R * Meet.NEAR_HOOK_R then
        HN.tryOnce("meet.near", Meet.nearHook, body, rec, st, b, obody, ost, math.sqrt(d2), e.b)
    end
    if not fresh then return end
    Meet.count.seen = Meet.count.seen + 1
    if d2 <= Sense.TURN_R * Sense.TURN_R and d2 > 0.25 and not ost.fleeing and idle(rec, st, body)
        and not (HN.Chase ~= nil and HN.Chase.holdHook ~= nil and HN.Chase.holdHook(body) == true) then
        body:faceLocationF(q.x, q.y)
        HN.dlog(Store.fullName(rec) .. " looks round at " .. Store.fullName(orec))
    end
    for i = 1, #listeners do HN.tryOnce("meet.listen" .. i, listeners[i], body, rec, st, b, orec, d2) end
end

local function read(id, body, now)
    local p = P[id]
    if p == nil then
        p = {}
        P[id] = p
    end
    if p.at == nil or now - p.at >= Meet.POS_MS then
        p.at = now
        p.x, p.y, p.z = body:getX(), body:getY(), math.floor(body:getZ())
        p.fx, p.fy = body:getForwardDirectionX(), body:getForwardDirectionY()
        p.asleep = HN.RT.walkState(id).asleep == true
    end
    return p
end
local function eyes(id, p, body, now)
    if p.eyesAt ~= nil and now - p.eyesAt < Meet.EYES_MS then return end
    p.eyesAt = now
    Sense.eyeNV = false
    p.r = Sense.spotRange(body, p.x, p.y, p.z, now)
    Sense.setEyes(Store.get(id))
    p.nv, p.extra = Sense.eyeNV, Sense.eyeExtra
end

local function would(a, b, dx, dy, d2)
    if a.asleep then return false end
    if d2 <= Sense.NEAR * Sense.NEAR then return true end
    local r = b.r
    if a.nv and r < Sense.RANGE * Sense.NV_FLOOR then r = Sense.RANGE * Sense.NV_FLOOR end
    if d2 > r * r then return false end
    local dot = (dx * a.fx + dy * a.fy) / math.sqrt(d2)
    if dot >= Sense.SIDE_DOT then return true end
    return dot >= Sense.CONE_DOT - a.extra and d2 <= r * r * Sense.SIDE_WALK * Sense.SIDE_WALK
end
Meet.would = would

local function pair(ia, ib, now, left)
    local bodies = HN.RT.bodies
    local A, B = bodies[ia], bodies[ib]
    if A == nil or B == nil then return true, left end
    local row = due[ia]
    if row == nil then
        row = {}
        due[ia] = row
    end
    if row[ib] ~= nil and now < row[ib] then return true, left end
    local a, b = read(ia, A, now), read(ib, B, now)
    local dx, dy = b.x - a.x, b.y - a.y
    local d2 = dx * dx + dy * dy
    local wait = Meet.VFAR_MS
    if d2 <= Meet.NEAR * Meet.NEAR then wait = Meet.NEAR_MS elseif d2 <= Meet.FAR * Meet.FAR then wait = Meet.FAR_MS end
    local dz = a.z - b.z
    if d2 <= Sense.RANGE * Sense.RANGE and dz >= -1 and dz <= 1 and (wait < Meet.VFAR_MS or Sense.day >= 0.5) then
        eyes(ia, a, A, now)
        eyes(ib, b, B, now)
        local ab, ba = would(a, b, dx, dy, d2), would(b, a, -dx, -dy, d2)
        if ab or ba then
            if left <= 0 then
                Meet.count.waits = Meet.count.waits + 1
                return false, left
            end
            left = left - 1
            Meet.count.lines = Meet.count.lines + 1
            if Body.isAlive(A) and Body.isAlive(B) and A:CanSee(B) == true then
                if ab then sees(ia, ib, A, B, d2, now) end
                if ba then sees(ib, ia, B, A, d2, now) end
            end
        end
    end
    row[ib] = now + wait
    return true, left
end

local function newLap(now)
    lapAt = now
    local k = 0
    local bodies = HN.RT.bodies
    for id in pairs(bodies) do
        k = k + 1
        ids[k] = id
    end
    for i = k + 1, n do ids[i] = nil end
    n = k
    ai, bi = 1, 2
    if n < 2 then return end
    table.sort(ids)
    Meet.count.laps = Meet.count.laps + 1
    for id in pairs(P) do
        if bodies[id] == nil then P[id], due[id] = nil, nil end
    end
end

function Meet.step(now)
    if not Meet.ON then return end
    if ai >= n then
        if lapAt ~= nil and now - lapAt < Meet.LAP_MS and now >= lapAt then return end
        newLap(now)
        if n < 2 then return end
    end
    Sense.world(now)
    local left, done = Meet.LINES, 0
    while done < Meet.PAIRS and ai < n do
        done = done + 1
        local ok
        ok, left = pair(ids[ai], ids[bi], now, left)
        if not ok then break end
        bi = bi + 1
        if bi > n then
            ai = ai + 1
            bi = ai + 1
        end
    end
    Meet.count.pairs = Meet.count.pairs + done
end

function Meet.inUse(rec, st, b, now)
    if st.ppl == nil or b == nil then return false end
    now = now or HN.now()
    for id, e in pairs(st.ppl) do
        local age = now - e.at
        if age > Meet.KEEP_MS then st.ppl[id] = nil
        elseif e.b == b and age <= Meet.HOUSE_MS then return true, id
        elseif age <= Meet.FORGET_MS then
            local ost = HN.RT.walk[id]
            local g = ost ~= nil and ost.goal or nil
            if g ~= nil and g.b == b and g.walking and g.tx ~= nil and HN.dist2(e.x, e.y, g.tx, g.ty) <= Meet.MAKING_FOR * Meet.MAKING_FOR then return true, id end
        end
    end
    return false
end

function Meet.livedIn(rec, b)
    if rec.met == nil or b == nil then return false end
    for id, m in pairs(rec.met) do
        if m.h == b then
            local o = Store.get(id)
            if o == nil or o.home == nil or o.home.b ~= b then return true, nil end
            return true, id
        end
    end
    return false
end

function Meet.seesYou(rec, player, d2, st, now)
    if d2 > Meet.FACE_R * Meet.FACE_R or (st.youAt ~= nil and now - st.youAt < Meet.FACE_MS) then return end
    st.youAt = now
    local nowMin = Places.now()
    Meet.face(rec, Grudge.key(player), nowMin)
    if HN.Feud ~= nil then
        local _, b = Places.buildingOf(player:getCurrentSquare())
        HN.Feud.seenIn(rec, Grudge.key(player), b, nowMin)
    end
end

Sense.onSee = Meet.seesYou
Goals.inUseHook = function(rec, st, b) return Meet.inUse(rec, st, b) end

function Meet.describe(rec, st, now)
    now = now or HN.now()
    local out, seeing, metN = {}, {}, 0
    if st ~= nil and st.ppl ~= nil then
        for id, e in pairs(st.ppl) do
            local o = Store.get(id)
            if o ~= nil and now - e.at <= Meet.FORGET_MS then seeing[#seeing + 1] = Store.fullName(o) end
        end
    end
    if #seeing > 0 then
        table.sort(seeing)
        out[1] = "Sees now: " .. table.concat(seeing, ", ")
    end
    for id in pairs(rec.met or {}) do if Store.get(id) ~= nil then metN = metN + 1 end end
    if metN > 0 then out[#out + 1] = "Knows " .. metN .. (metN == 1 and " other survivor" or " other survivors") .. " by sight" end
    return out
end

return Meet
