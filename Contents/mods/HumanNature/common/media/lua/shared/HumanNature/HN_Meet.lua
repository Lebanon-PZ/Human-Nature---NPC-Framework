-- HN_Meet.lua (v0.2.106, interaction-plan.md P1): survivors see each other.
--
-- Until now only you existed to them. Here they see one another, with the eyes they already
-- have for you: the same distance, light and weather (Sense.spotRange), the same front half
-- with its weaker edge, the same few tiles round them where somebody is felt, the same walls
-- (CanSee). No new rule of sight.
--
-- What is kept.
--   st.ppl[id] = { at, x, y, z, b, since }   for the session: when and where they last saw that
--       person, and in which building. "Sees now" is Meet.sees: at within Meet.FORGET_MS.
--   rec.met[key] = { f, l, n, h }            saved: first and last seen near enough to know a
--       face (Meet.FACE_R), how many meetings (an hour apart), and h = the house they saw
--       them living in. key: a survivor's id, or your name (Grudge.key). A face seen once is
--       forgotten after Meet.FADE_ONCE game minutes, one seen n times after n times that.
--
-- What it changes at once:
--   * They look round at somebody who comes into view close by (Sense.TURN_R, the same as for
--     you), when they are standing about.
--   * Fear spreads. Somebody running from zombies, seen, frightens whoever sees it as one more
--     zombie would (Panic.UP, by their own nerve; nothing for the Desensitized), once per
--     flight, and they look to where that person came running from. What is there they must
--     see for themselves.
--   * A house somebody is going through is passed over while there is another
--     (Meet.inUse): somebody seen in it lately, or seen making for it and nearly there. With
--     no other house within reach it will do.
--   * Whose home is whose is learned by seeing it: somebody seen inside their own home lives
--     there. Two who find they have settled in the same house: the later one gives it up and
--     looks for another (until they can share one: P9).
--
-- The cost, which is the point of how this is built. Everybody looking at everybody grows
-- with the square of the crowd (40 people: 780 pairs). So:
--   * one job for all, four times a second. It walks the pairs in turn, at most Meet.PAIRS a
--     step, a round of everybody no more often than once a second;
--   * a pair has a time it is next due: near ones every 2 s, further ones 4, far ones 8 and
--     only by day (the bands used for seeing you);
--   * one look serves both: if nothing stands between A and B, nothing stands between B and A;
--     only who faces whom differs;
--   * sums first, and the one game call that costs (the wall check) only for a pair that would
--     see each other but for a wall, at most Meet.LINES a step. The rest wait their turn;
--   * where somebody stands and faces is read at most twice a second, how far they can be made
--     out every few seconds.
-- With one body or none in the world: one count.
--
-- Hooks: Meet.listen(fn(body, rec, st, otherId, otherRec, d2)): somebody has come into view.
-- Meet.frightHook: how much a fleeing person frightens (nil: Panic.UP by their own nerve).
--
-- Game calls (javap, 42.23): IsoGameCharacter.CanSee(IsoMovingObject), getForwardDirectionX /
-- Y, faceLocationF, getCurrentSquare; Places.buildingOf's; Sense.spotRange's.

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
Meet.NEAR, Meet.FAR = 12, 40                              -- tiles: the bands ...
Meet.NEAR_MS, Meet.FAR_MS, Meet.VFAR_MS = 2000, 4000, 8000 -- ... and how often each is looked at
Meet.PAIRS = 120       -- pairs considered a step, at most
Meet.LINES = 3         -- wall checks a step, at most (12 a second for the whole world)
Meet.LAP_MS = 1000     -- a round of all pairs starts no sooner than this after the last
Meet.POS_MS = 500      -- where somebody stands and faces: read again after this
Meet.EYES_MS = 5000    -- how far they can be made out, and what their eyes are like: after this
Meet.FORGET_MS = 10000 -- not seen for this long: no longer "sees now"
Meet.KEEP_MS = 300000  -- where they last saw somebody is kept this long
Meet.FACE_R = 12       -- this near you would know a face again
Meet.FACE_MS = 30000   -- "last seen" is written down this often while they stay in sight
Meet.AGAIN_MIN = 60    -- seen again after this many game minutes: another meeting
Meet.FADE_ONCE = 7 * 24 * 60 -- a face seen once is forgotten after a week
Meet.FEAR_R = 25       -- somebody running for their life is noticed as that within this
Meet.LOOK_BACK = 12    -- they look this far back along the way the runner came
Meet.HOUSE_MS = 180000 -- somebody seen in a house this lately is still going through it
Meet.MAKING_FOR = 15   -- somebody this near to the house they are walking to is seen to make for it
Meet.frightHook = nil
Meet.nearHook, Meet.NEAR_HOOK_R = nil, 6 -- fn(body, rec, st, otherId, obody, ost, distance, building): somebody in sight this near
Meet.TOGETHER_MIN = 30  -- (v0.2.109) seen again within this many game minutes: they were near each other all that time
Meet.timeHook = nil    -- fn(rec, key, minutes): time spent near each other
Meet.againHook = nil   -- fn(rec, key): another meeting

Meet.count = { laps = 0, pairs = 0, lines = 0, waits = 0, seen = 0 } -- since the session began

local ids, n = {}, 0        -- this round's people
local ai, bi = 1, 2         -- the pair in hand
local lapAt = nil
local due = {}              -- due[a][b] = when that pair is next looked at (a before b)
local P = {}                -- id -> { x, y, z, fx, fy, at, r, side, nv, extra, eyesAt }

local listeners = {}
function Meet.listen(fn) listeners[#listeners + 1] = fn end

function Meet.reset()
    ids, n, ai, bi, lapAt, due, P = {}, 0, 1, 2, nil, {}, {}
    Meet.count = { laps = 0, pairs = 0, lines = 0, waits = 0, seen = 0 }
end

---------------------------------------------------------------------------
-- What they know of each other
---------------------------------------------------------------------------

-- Do they see this person now (or did a moment ago)?
function Meet.sees(st, id, now)
    local e = st.ppl ~= nil and st.ppl[id] or nil
    return e ~= nil and (now or HN.now()) - e.at <= Meet.FORGET_MS
end

-- How many people they see now within r tiles of (x, y).
function Meet.near(st, x, y, r, now)
    if st.ppl == nil then return 0 end
    now = now or HN.now()
    local k = 0
    for _, e in pairs(st.ppl) do
        if now - e.at <= Meet.FORGET_MS and HN.dist2(x, y, e.x, e.y) <= r * r then k = k + 1 end
    end
    return k
end

-- Have they met? key: a survivor's id or your name. The entry, or nil.
function Meet.met(rec, key)
    return rec.met ~= nil and rec.met[key] or nil
end

-- A face is forgotten: how long after they last saw it.
local function fades(m) return Meet.FADE_ONCE * math.max(1, m.n or 1) end

-- They see this face (near enough to know it again). Returns the entry.
function Meet.face(rec, key, nowMin)
    rec.met = rec.met or {}
    local m = rec.met[key]
    if m == nil then
        for k, e in pairs(rec.met) do -- (only as somebody new is added: those who have faded go)
            if nowMin - e.l > fades(e) and not Grudge.holds(rec, k) then rec.met[k] = nil end
        end
        m = { f = nowMin, l = nowMin, n = 1 }
        rec.met[key] = m
        return m
    end
    local since = nowMin - m.l
    if since > 0 and since <= Meet.TOGETHER_MIN and Meet.timeHook ~= nil then HN.tryOnce("meet.time", Meet.timeHook, rec, key, since) end -- (v0.2.109)
    if nowMin - m.l >= Meet.AGAIN_MIN then
        m.n = (m.n or 1) + 1
        m.before, m.back = m.l, nowMin -- (v0.2.118: how long it had been)
        if Meet.againHook ~= nil then HN.tryOnce("meet.again", Meet.againHook, rec, key) end
    end
    m.l = nowMin
    return m
end

---------------------------------------------------------------------------
-- What seeing somebody does
---------------------------------------------------------------------------

-- May they turn their head for this? Not walking, busy, asleep or at a tap.
local function idle(rec, st, body)
    return rec.goalX == nil and (Body.paces[body] or 0) == 0 and not st.asleep and not st.swinging and st.meal == nil and st.gun == nil
        and not Goals.busy(st) and not Goals.fixed(st)
end

-- Somebody running from zombies, seen by rec: once per flight of theirs.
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

-- Somebody inside their own home, seen: they live there.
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

-- A sees B.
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
    if Meet.nearHook ~= nil and d2 <= Meet.NEAR_HOOK_R * Meet.NEAR_HOOK_R then -- (v0.2.107: what they make of them, HN_Stance)
        HN.tryOnce("meet.near", Meet.nearHook, body, rec, st, b, obody, ost, math.sqrt(d2), e.b)
    end
    if not fresh then return end
    Meet.count.seen = Meet.count.seen + 1
    if d2 <= Sense.TURN_R * Sense.TURN_R and d2 > 0.25 and not ost.fleeing and idle(rec, st, body) then
        body:faceLocationF(q.x, q.y)
        HN.dlog(Store.fullName(rec) .. " looks round at " .. Store.fullName(orec))
    end
    for i = 1, #listeners do HN.tryOnce("meet.listen" .. i, listeners[i], body, rec, st, b, orec, d2) end
end

---------------------------------------------------------------------------
-- The shared look
---------------------------------------------------------------------------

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
    p.r = Sense.spotRange(body, p.x, p.y, p.z, now) -- (how far this one can be made out)
    Sense.setEyes(Store.get(id))
    p.nv, p.extra = Sense.eyeNV, Sense.eyeExtra
end

-- Would A see B but for a wall? Sums only.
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

-- One pair. Returns false when it wants a wall check and there is none left this step.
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
    -- (the same order each time, so that a pair is always the same way round)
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
        if not ok then break end -- (out of wall checks: this pair is the first of the next step)
        bi = bi + 1
        if bi > n then
            ai = ai + 1
            bi = ai + 1
        end
    end
    Meet.count.pairs = Meet.count.pairs + done
end

---------------------------------------------------------------------------
-- Houses
---------------------------------------------------------------------------

-- Is somebody they know of going through building b? They saw them in it lately, or see
-- them now, nearly there and walking to it.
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

-- Do they know of somebody living in building b?
function Meet.livedIn(rec, b)
    if rec.met == nil or b == nil then return false end
    for id, m in pairs(rec.met) do
        if m.h == b then
            local o = Store.get(id)
            if o == nil or o.home == nil or o.home.b ~= b then return true, nil end -- (gone since: they can't know)
            return true, id
        end
    end
    return false
end

-- You, seen near enough to know your face (Sense says so each time it sees you).
function Meet.seesYou(rec, player, d2, st, now)
    if d2 > Meet.FACE_R * Meet.FACE_R or (st.youAt ~= nil and now - st.youAt < Meet.FACE_MS) then return end
    st.youAt = now
    local nowMin = Places.now()
    Meet.face(rec, Grudge.key(player), nowMin)
    if HN.Feud ~= nil then -- (v0.2.114: a house they keep seeing you in is yours)
        local _, b = Places.buildingOf(player:getCurrentSquare())
        HN.Feud.seenIn(rec, Grudge.key(player), b, nowMin)
    end
end

Sense.onSee = Meet.seesYou
Goals.inUseHook = function(rec, st, b) return Meet.inUse(rec, st, b) end

-- Lines for "Show them". On command only.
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
