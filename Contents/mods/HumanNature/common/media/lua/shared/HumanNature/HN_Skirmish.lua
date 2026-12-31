local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Panic = require "HumanNature/HN_Panic"
local Fight = require "HumanNature/HN_Fight"
local Gun = require "HumanNature/HN_Gun"
local Defend = require "HumanNature/HN_Defend"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Goals = require "HumanNature/HN_Goals"
local Feud = require "HumanNature/HN_Feud"
local Cover = require "HumanNature/HN_Cover"

local Skirmish = {}
HN.Skirmish = Skirmish

Skirmish.ON = true
Skirmish.EVENTS = { near = 9, beside = 4, hit = 20, mateDown = 14, mateDead = 32, mateRuns = 11, theyRun = -18, theyDown = -20 }
Skirmish.FADE = 2.5
Skirmish.MARKS = { 32, 56, 80 }
Skirmish.WEIGHS = 0.5
Skirmish.BROKE_MS = 30000
Skirmish.LOST_MS = 12000
Skirmish.UNDER_MS = 6000
Skirmish.COVER_MS, Skirmish.COVER_MIN = 3500, 3
Skirmish.IN_MS, Skirmish.IN_SHOCK, Skirmish.IN_NERVE = 900, 32, 14
Skirmish.OUT_MS, Skirmish.SHOTS = 4500, 1
Skirmish.WANT = 10
Skirmish.KITE_R, Skirmish.KITE_MS, Skirmish.KITES, Skirmish.KITE = 4.5, 3200, 3, 7
Skirmish.ASIDES = 6
Skirmish.RUSH_R = 4
Skirmish.RUSH_NERVE, Skirmish.RUSH_TEMPER, Skirmish.RUSH_HELD, Skirmish.RUSH_LOADS, Skirmish.RUSH_TILE = 0.4, 0.2, 20, 28, 2.6
Skirmish.RUSH_GREY = 8
Skirmish.PER, Skirmish.CLAIM_MS = 2, 1300
Skirmish.RING_R, Skirmish.RING_MS = 3.6, 1500
Skirmish.ROUND_LEAST, Skirmish.ROUND_AFTER, Skirmish.ROUND_REST, Skirmish.ROUND_MS = 3, 6000, 25000, 22000
Skirmish.ROUND_OUT = 8
Skirmish.more = nil
Skirmish.side = {}
Skirmish.count = { cover = 0, out = 0, kites = 0, rings = 0, rounds = 0, broke = 0, asked = 0, rushes = 0 }

local function say(rec, st, body, thought, now, loud)
    if st.skSaid ~= nil and now - st.skSaid < 6000 then return end
    st.skSaid = now
    Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st)))
    HN.tryOnce("skirmish.noise", Sound.make, body, rec, st, loud and "call" or "whisper", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
end
local function face(body, x, y) if HN.dist2(body:getX(), body:getY(), x, y) > 0.04 then body:faceLocationF(x, y) end end
local function halt(body, rec) if rec.goalX ~= nil then Walk.halt(body, rec) end Body.setPace(body, 0) end

function Skirmish.shaken(st, now)
    if st.sk == nil then return 0 end
    local fade = Skirmish.FADE * (st.cov ~= nil and st.cov.phase == "in" and 2 or 1)
    return math.max(0, st.sk - (now - (st.skAt or now)) / 1000 * fade)
end
function Skirmish.shock(rec, st, what, now, share)
    local v = (Skirmish.EVENTS[what] or 0) * (share or 1)
    if v > 0 then
        v = v * (1.5 - Traits.personality(rec, "nerve") / 100)
        if what == "near" or what == "hit" then
            st.under = now
            Panic.set(rec, st, math.min(100, (st.panic or 0) + v * 0.4))
        end
    end
    st.sk = math.max(0, math.min(100, Skirmish.shaken(st, now) + v))
    st.skAt = now
end
function Skirmish.underFire(st, now) return st.under ~= nil and now - st.under < Skirmish.UNDER_MS end

Gun.firedHook = function(body, rec, target, hit)
    if not Skirmish.ON then return end
    local id, now = HN.RT.idOf(target), HN.now()
    if id ~= nil and not hit then Skirmish.shock(Store.get(id), HN.RT.walkState(id), "near", now) end
    if id == nil and instanceof(target, "IsoPlayer") ~= true then return end
    local x, y = target:getX(), target:getY()
    for oid, b in pairs(HN.RT.bodies) do
        if oid ~= id and b ~= body and HN.dist2(x, y, b:getX(), b:getY()) <= 9 then Skirmish.shock(Store.get(oid), HN.RT.walkState(oid), "beside", now) end
    end
end
local struckBy = Feud.struckBy
Feud.struckBy = function(id, rec, body, aid, w, dmg, part, fell, killed, words)
    if Skirmish.ON and not killed then Skirmish.shock(rec, HN.RT.walkState(id), "hit", HN.now(), w ~= nil and 1 or 0.5) end
    return struckBy(id, rec, body, aid, w, dmg, part, fell, killed, words)
end
local struck = Defend.struck
Defend.struck = function(body, rec, st, player, now)
    if Skirmish.ON then Skirmish.shock(rec, st, "hit", now) end
    return struck(body, rec, st, player, now)
end

local function shows(key, target)
    local h = Fight.held[key]
    if h ~= nil then return h.gun == true end
    if Store.get(key) ~= nil or target == nil then return false end
    local w = target:getPrimaryHandItem()
    return w ~= nil and instanceof(w, "HandWeapon") == true and w:isRanged() == true
end
Skirmish.shows = shows

function Skirmish.read(body, rec, st, key, now)
    local r = st.skRead
    if r ~= nil and r.key == key and now - r.at < 1000 then return r end
    local was = r ~= nil and r.key == key and r.how or {}
    r = { at = now, key = key, mates = {}, foes = {}, how = {} }
    st.skRead = r
    local enemy = Store.get(key)
    for id, e in pairs(st.ppl or {}) do
        local o, b = Store.get(id), HN.RT.bodies[id]
        if now - e.at <= 6000 and id ~= key then
            if Feud.together(rec, id) then
                local how = "dead"
                if o ~= nil and b ~= nil then
                    local os = HN.RT.walkState(id)
                    how = os.down ~= nil and "down" or (os.fleeing or os.away ~= nil or os.feud ~= nil and os.feud.mode == "away") and "runs" or "up"
                    r.mates[#r.mates + 1] = { id = id, x = b:getX(), y = b:getY(), how = how, fights = os.feud ~= nil and os.feud.mode == "fight" or os.foe ~= nil }
                end
                r.how[id] = how
            elseif o ~= nil and b ~= nil and (enemy ~= nil and Feud.together(o, key) or enemy == nil and Party.with(o, key)) then
                local os = HN.RT.walkState(id)
                if os.down == nil then r.foes[#r.foes + 1] = { x = e.x, y = e.y, id = id, runs = os.feud ~= nil and os.feud.mode == "away" or os.fleeing == true } end
            end
        end
    end
    for id, how in pairs(was) do
        if r.how[id] == nil and how ~= "dead" and Store.get(id) == nil then r.how[id] = "dead" end
        if r.how[id] ~= nil and r.how[id] ~= how then
            if r.how[id] == "dead" then Skirmish.shock(rec, st, "mateDead", now)
            elseif r.how[id] == "down" then Skirmish.shock(rec, st, "mateDown", now)
            elseif r.how[id] == "runs" then Skirmish.shock(rec, st, "mateRuns", now) end
        end
    end
    r.ups = 0
    for i = 1, #r.mates do if r.mates[i].how == "up" then r.ups = r.ups + 1 end end
    return r
end

function Skirmish.ask(body, rec, st, f, target, key, now, why, more)
    Skirmish.count.asked = Skirmish.count.asked + 1
    more = (more or 0) - Skirmish.shaken(st, now) * Skirmish.WEIGHS
    local o = Store.get(key)
    if o ~= nil then
        local how, by = Feud.choose(body, rec, st, o, HN.RT.walkState(key), now, more)
        if how == "fight" then return false end
        st.cov, st.ring, st.goRound, st.kite = nil, nil, nil, nil
        Feud.away(body, rec, st, key, why .. "; " .. by, now)
    else
        local score = Defend.weigh(Defend.read(body, rec, st, target))
        local r = st.skRead
        if Grey.over(rec, st, "defend.fight", score + (r ~= nil and r.ups or 0) * Feud.SIDE + more, Defend.GREY, now) then return false end
        st.cov, st.ring, st.goRound, st.kite = nil, nil, nil, nil
        Defend.breakOff(body, rec, st, key, rec.gr ~= nil and rec.gr[key] or nil, st.seenX, st.seenY, now, why)
    end
    st.brokeAt = now
    Skirmish.count.broke = Skirmish.count.broke + 1
    say(rec, st, body, "enough", now, true)
    return true
end

local function to(body, rec, st, o, x, y, z, now, pace, why)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), x, y))
    if d <= 0.55 then
        halt(body, rec)
        o.goAt, o.tries = nil, 0
        return true
    end
    local other = o.tx ~= x or o.ty ~= y
    if other then o.tx, o.ty, o.tries, o.goAt = x, y, 0, nil end
    if o.goAt == nil or now - o.goAt >= (d > 1.7 and 1500 or 900) then
        o.goAt, o.tries = now, o.tries + 1
        if d > 1.7 then
            Walk.go(body, rec, st, math.floor(x), math.floor(y), z, nil, nil, why)
            Body.setPace(body, HN.Pace.runs(rec) and pace or 0)
        else
            local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z)
            Body.setPace(body, 0)
            if sq ~= nil then HN.Way.stepTo(body, rec, sq) end
        end
    elseif d <= 1.7 and rec.goalX ~= nil then o.goAt = nil end
    return false
end

local function drop(st, now, bad)
    if bad and st.cov ~= nil then st.covBad = { x = st.cov.x, y = st.cov.y, till = now + 15000 } end
    st.cov = nil
end

local function aside(body, rec, st, f, target, d, sees, now)
    if not sees or d < Skirmish.KITE_R or st.gun ~= nil or st.swinging then return false end
    f.sees = sees
    if HN.tryOnce("feud.gun", Defend.gunHook, body, rec, st, target, f, d * d, now) == true then return true end
    local a = f.aside
    if a ~= nil and now < a.till then return true end
    local h = Fight.held[rec.id]
    if a ~= nil and a.n >= Skirmish.ASIDES or h == nil or not h.gun or f.gunDone or d > Gun.range(rec, h.item) then return false end
    local clear, why = Gun.line(body, target, false)
    if clear or why ~= "a friend is in the line of fire" then return false end
    local x, y, z, tx, ty = body:getX(), body:getY(), math.floor(body:getZ()), target:getX(), target:getY()
    local dx, dy = (tx - x) / d, (ty - y) / d
    f.aside = { n = a ~= nil and a.n + 1 or 1, till = now + 1300 }
    for k = 1, 4 do
        local s, far = HN.mod(k, 2) == 0 and -1 or 1, k > 2 and 3 or 1.6
        local px, py = x - dy * s * far, y + dx * s * far
        if Form.room(x, y, z, -dy * s, dx * s, far) >= far then
            local there = { getX = function() return px end, getY = function() return py end, getZ = function() return z end }
            if Gun.line(there, target, false) then
                Walk.go(body, rec, st, math.floor(px), math.floor(py), z, nil, nil, "for a clear line")
                Body.setPace(body, 0)
                HN.dlog(Store.fullName(rec) .. " steps aside for a clear line")
                return true
            end
        end
    end
    halt(body, rec)
    face(body, tx, ty)
    return true
end

local function shooter(body, rec, st, f, target, key, d, sees, now, ex, ey, theirs, r)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    if not Gun.out[rec.id] then return false end
    if not theirs and sees and d < Skirmish.KITE_R then
        drop(st, now)
        local k = st.kite
        if k ~= nil and k.f == f and now < k.till and rec.goalX ~= nil then return true end
        if st.gun ~= nil or k ~= nil and k.f == f and (now - k.at < Skirmish.KITE_MS or k.n >= Skirmish.KITES) or not HN.Pace.runs(rec) or HN.Breath.maxPace(st) < 1 then return false end
        local ax, ay = (x - ex) / math.max(0.1, d), (y - ey) / math.max(0.1, d)
        local best, bx, by = 3, nil, nil
        for i = -2, 2 do
            local a = i * 0.6
            local dx, dy = ax * math.cos(a) - ay * math.sin(a), ax * math.sin(a) + ay * math.cos(a)
            local got = Form.room(x, y, z, dx, dy, Skirmish.KITE) - math.abs(i) * 0.4
            if got > best then best, bx, by = got, x + dx * (got + math.abs(i) * 0.4), y + dy * (got + math.abs(i) * 0.4) end
        end
        if bx == nil then return false end
        st.kite = { f = f, at = now, till = now + 2200, n = k ~= nil and k.f == f and k.n + 1 or 1 }
        Skirmish.count.kites = Skirmish.count.kites + 1
        Walk.go(body, rec, st, math.floor(bx), math.floor(by), z, nil, nil, "to keep their distance")
        Body.setPace(body, 1)
        HN.dlog(Store.fullName(rec) .. " gets away from them, to shoot again")
        return true
    end
    if not theirs and not Skirmish.underFire(st, now) and #r.foes == 0 then
        drop(st, now)
        return false
    end
    local c = st.cov
    if c ~= nil and c.f ~= f then drop(st, now) c = nil end
    if c == nil then
        if d < Skirmish.COVER_MIN or st.covAt ~= nil and now - st.covAt < Skirmish.COVER_MS then return aside(body, rec, st, f, target, d, sees, now) end
        st.covAt = now
        local foes = { { x = ex, y = ey } }
        for i = 1, #r.foes do foes[#foes + 1] = r.foes[i] end
        c = HN.tryOnce("cover.find", Cover.find, body, rec, st, foes, st.covWant or Skirmish.WANT, now, { mates = r.mates })
        st.covWant = nil
        if c == nil or c.px == nil then HN.dlog(Store.fullName(rec) .. " finds no cover to shoot from, " .. HN.round(d) .. " tiles from them") end
        if c == nil or c.px == nil then return aside(body, rec, st, f, target, d, sees, now) end
        c.f = f
        st.cov = c
        Skirmish.count.cover = Skirmish.count.cover + 1
        HN.dlog(Store.fullName(rec) .. " makes for " .. (c.car and "a car" or "a wall") .. ", " .. HN.round(math.sqrt(HN.dist2(x, y, c.x, c.y))) .. " tiles off")
    end
    local shaken = Skirmish.shaken(st, now)
    if c.phase == "to" then
        if to(body, rec, st, c, c.x, c.y, c.z, now, 1, "to take cover") then
            c.phase, c.inAt, c.lookAt = "in", now, now
            face(body, ex, ey)
        elseif c.tries > 5 then drop(st, now, true) end
        return true
    end
    if c.phase == "in" then
        if HN.dist2(x, y, c.x, c.y) > 1.2 then c.phase = "to" return true end
        if now - c.lookAt >= 1000 then
            c.lookAt = now
            face(body, ex, ey)
            if not c.car and sees and Cover.clear(ex, ey, c.x, c.y, c.z) then
                drop(st, now, true)
                st.covAt = nil
                return false
            end
        end
        local h = Fight.held[rec.id]
        if st.gun ~= nil then return true end
        if h ~= nil and h.gun and Gun.wants(rec, h) ~= nil then
            Gun.reload(body, rec, st, now)
            return true
        end
        if h == nil or not h.gun or not Gun.canFire(h.item) then drop(st, now) return false end
        if now - c.inAt < Skirmish.IN_MS + shaken * Skirmish.IN_SHOCK + (100 - Traits.personality(rec, "nerve")) * Skirmish.IN_NERVE then return true end
        c.phase, c.outAt, c.shotAt, c.shots, c.sk = "out", nil, st.shotAt, 0, shaken
        Skirmish.count.out = Skirmish.count.out + 1
        return true
    end
    if st.swinging then return true end
    if c.outAt == nil then
        if to(body, rec, st, c, c.px, c.py, c.z, now, 0, "to shoot") then
            c.outAt = now
            face(body, ex, ey)
        elseif c.tries > 5 then drop(st, now, true) end
        return true
    end
    if st.shotAt ~= c.shotAt then c.shotAt, c.shots = st.shotAt, c.shots + 1 end
    local h = Fight.held[rec.id]
    local most = Skirmish.SHOTS + (Traits.personality(rec, "nerve") >= 60 and 1 or 0)
    if c.shots >= most or now - c.outAt > Skirmish.OUT_MS or shaken - c.sk >= 12 or h ~= nil and h.gun and Gun.wants(rec, h) ~= nil then
        c.blind = c.shots == 0 and (c.blind or 0) + 1 or 0
        if c.blind >= 2 then
            st.covWant = math.max(4, d - 5)
            drop(st, now, true)
            st.covAt = nil
            return true
        end
        c.phase, c.inAt = "to", now
        return true
    end
    if sees then
        f.sees = sees
        HN.tryOnce("feud.gun", Defend.gunHook, body, rec, st, target, f, d * d, now)
    else face(body, ex, ey) end
    return true
end

local function others(S, id, now)
    local n = 0
    for k, at in pairs(S.at) do if k ~= id and now - at < Skirmish.CLAIM_MS then n = n + 1 end end
    return n
end

local function fighter(body, rec, st, f, target, key, d, sees, now, ex, ey, theirs, r, S)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local held = false
    for k, e in pairs(S.ids) do if k ~= rec.id and e.gun and now - e.at < 1500 then held = true end end
    if theirs and d > Skirmish.RUSH_R then
        local ost = Store.get(key) ~= nil and HN.RT.walkState(key) or nil
        local v = (Traits.personality(rec, "nerve") - 50) * Skirmish.RUSH_NERVE + (Traits.personality(rec, "temper") - 50) * Skirmish.RUSH_TEMPER + (held and Skirmish.RUSH_HELD or 0)
            + (ost ~= nil and ost.gun ~= nil and ost.gun.doing ~= "rack" and sees and Skirmish.RUSH_LOADS or 0) - (d - Skirmish.RUSH_R) * Skirmish.RUSH_TILE - Skirmish.shaken(st, now) * 0.3
        if Skirmish.more ~= nil then v = v + (HN.tryOnce("skirmish.more", Skirmish.more, rec, st, "rush") or 0) end
        if not Grey.over(rec, st, "skirmish.rush", v, Skirmish.RUSH_GREY, now) then
            local c = st.cov
            if c ~= nil and c.f ~= f then drop(st, now) c = nil end
            if c ~= nil and c.phase == "out" then c.phase = "to" end
            if c == nil or c.phase == "in" and now - c.inAt > 2200 + Skirmish.shaken(st, now) * 60 and (st.covAt == nil or now - st.covAt >= Skirmish.COVER_MS) then
                if st.covAt ~= nil and now - st.covAt < 1200 then return f.rush ~= true end
                st.covAt = now
                local foes = { { x = ex, y = ey } }
                for i = 1, #r.foes do foes[#foes + 1] = r.foes[i] end
                local n = HN.tryOnce("cover.find", Cover.find, body, rec, st, foes, math.max(2, d - 5), now, { mates = r.mates, hide = true, r = Cover.R + 1 })
                if n ~= nil and (c == nil or HN.dist2(n.x, n.y, ex, ey) < HN.dist2(c.x, c.y, ex, ey) - 2) then
                    n.f = f
                    st.cov, c, f.noCover = n, n, 0
                    Skirmish.count.cover = Skirmish.count.cover + 1
                elseif c == nil then
                    f.noCover = (f.noCover or 0) + 1
                    if Skirmish.ask(body, rec, st, f, target, key, now, "no running at a gun", -14 * f.noCover) then return true end
                    if f.noCover >= 2 then Skirmish.count.rushes = Skirmish.count.rushes + 1 st.covAt = now + 6000 f.rush = true end
                    return f.rush ~= true
                else
                    f.waits = (f.waits or 0) + 1
                    if f.waits >= 4 and Skirmish.ask(body, rec, st, f, target, key, now, "there is no getting at them", -6 * f.waits) then return true end
                end
            end
            if f.rush then return false end
            if c == nil then return true end
            if c.phase == "to" then
                if to(body, rec, st, c, c.x, c.y, c.z, now, 1, "from wall to wall") then c.phase, c.inAt = "in", now face(body, ex, ey)
                elseif c.tries > 5 then drop(st, now, true) end
            elseif HN.dist2(x, y, c.x, c.y) > 1.2 then c.phase = "to"
            else face(body, ex, ey) end
            return true
        end
        if st.cov ~= nil then Skirmish.count.rushes = Skirmish.count.rushes + 1 end
        drop(st, now)
        S.at[rec.id] = now
        return false
    end
    drop(st, now)
    local n = others(S, rec.id, now)
    local mine = S.at[rec.id] ~= nil and now - S.at[rec.id] < Skirmish.CLAIM_MS
    if n < Skirmish.PER or mine and n <= Skirmish.PER or Store.get(key) == nil and #r.mates == 0 then
        S.at[rec.id] = now
        st.ring = nil
        return false
    end
    if d > 9 then return false end
    local g = st.ring
    if g == nil or g.f ~= f then
        g = { f = f, at = now }
        st.ring = g
        Skirmish.count.rings = Skirmish.count.rings + 1
    end
    if sees and now - g.at > 1800 and target:getDotWithForwardDirection(x, y) < 0.1 then
        S.at[rec.id] = now
        g.at = now
        return false
    end
    if g.look == nil or now - g.look >= Skirmish.RING_MS then
        g.look = now
        local a0 = math.atan2(y - ey, x - ex)
        local best, bestV = nil, nil
        for k = 0, 7 do
            local a = a0 + k * math.pi / 4
            local dx, dy = math.cos(a), math.sin(a)
            if Form.room(ex, ey, z, dx, dy, Skirmish.RING_R) >= Skirmish.RING_R - 0.6 then
                local least = math.pi
                for id in pairs(S.ids) do
                    local b = id ~= rec.id and HN.RT.bodies[id] or nil
                    if b ~= nil then
                        local t = math.abs(math.atan2(b:getY() - ey, b:getX() - ex) - a)
                        t = HN.mod(t, 2 * math.pi)
                        least = math.min(least, t > math.pi and 2 * math.pi - t or t)
                    end
                end
                local turn = k > 4 and 8 - k or k
                local v = math.min(least, 1.3) * 2 - turn * 0.45
                if bestV == nil or v > bestV then best, bestV = a, v end
            end
        end
        if best ~= nil then g.x, g.y = ex + math.cos(best) * Skirmish.RING_R, ey + math.sin(best) * Skirmish.RING_R end
    end
    if g.x == nil then return false end
    if HN.dist2(x, y, g.x, g.y) > 0.8 then
        if rec.goalX == nil or g.gx ~= math.floor(g.x) or g.gy ~= math.floor(g.y) then
            if g.goAt == nil or now - g.goAt >= 700 then
                g.goAt, g.gx, g.gy = now, math.floor(g.x), math.floor(g.y)
                Walk.go(body, rec, st, g.gx, g.gy, z, nil, nil, "round them")
                Body.setPace(body, d > 6 and HN.Pace.runs(rec) and 1 or 0)
            end
        end
        return true
    end
    halt(body, rec)
    face(body, ex, ey)
    return true
end

local function think(S, key, target, now)
    if S.thinkAt ~= nil and now - S.thinkAt < 2000 then return end
    S.thinkAt = now
    local n, guns, best, bestV, cx, cy = 0, 0, nil, nil, 0, 0
    for id, e in pairs(S.ids) do
        if now - e.at < 1500 then
            local rec, st, b = Store.get(id), HN.RT.walkState(id), HN.RT.bodies[id]
            if rec ~= nil and b ~= nil then
                n, cx, cy = n + 1, cx + b:getX(), cy + b:getY()
                if e.gun then guns = guns + 1 end
                if st.goRound ~= nil then return end
                local v = Traits.personality(rec, "nerve") * 0.6 + (HN.Health.overall(rec) - 60) * 0.5 - Skirmish.shaken(st, now) * 0.5 - (e.gun and 12 or 0) - (st.breathLv or 0) * 8
                if st.down == nil and not Form.bad(rec) and (S.at[id] == nil or now - S.at[id] > 2500) and v > 25 and (bestV == nil or v > bestV) then best, bestV = id, v end
            end
        end
    end
    if n < Skirmish.ROUND_LEAST or guns < 1 or guns == 1 and best ~= nil and S.ids[best].gun or best == nil or now - S.began < Skirmish.ROUND_AFTER or S.roundAt ~= nil and now - S.roundAt < Skirmish.ROUND_REST then return end
    if others(S, "", now) > 0 then return end
    S.roundAt = now
    local rec, st, body = Store.get(best), HN.RT.walkState(best), HN.RT.bodies[best]
    local e = S.spot
    if e == nil then return end
    local z = math.floor(body:getZ())
    local dx, dy = e.x - cx / n, e.y - cy / n
    local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    if d < 5 then return end
    dx, dy = dx / d, dy / d
    local way, wayV = nil, nil
    for s = -1, 1, 2 do
        local px, py = e.x - dy * s * Skirmish.ROUND_OUT + dx * 1.5, e.y + dx * s * Skirmish.ROUND_OUT + dy * 1.5
        local sq = Body.findFreeSquare(math.floor(px), math.floor(py), z, 0, 3)
        if sq ~= nil then
            local mx, my = body:getX() - dy * s * Skirmish.ROUND_OUT, body:getY() + dx * s * Skirmish.ROUND_OUT
            local seen = 0
            if Cover.clear(e.x, e.y, mx, my, z) then seen = seen + 1 end
            if Cover.clear(e.x, e.y, (mx + sq:getX()) / 2, (my + sq:getY()) / 2, z) then seen = seen + 1 end
            if Cover.clear(e.x, e.y, sq:getX(), sq:getY(), z) then seen = seen + 1 end
            local v = -seen * 4 - math.sqrt(HN.dist2(body:getX(), body:getY(), px, py)) * 0.3
            local msq = Body.findFreeSquare(math.floor(mx), math.floor(my), z, 0, 3)
            if msq ~= nil and (wayV == nil or v > wayV) then way, wayV = { { msq:getX() + 0.5, msq:getY() + 0.5 }, { sq:getX() + 0.5, sq:getY() + 0.5 } }, v end
        end
    end
    if way == nil then return end
    st.goRound = { f = st.feud or st.foe, legs = way, i = 1, z = z, till = now + Skirmish.ROUND_MS, side = S }
    drop(st, now)
    Skirmish.count.rounds = Skirmish.count.rounds + 1
    say(rec, st, body, "goround", now)
    HN.log(Store.fullName(rec) .. " goes round the side of them")
end

local function round(body, rec, st, f, d, now)
    local o = st.goRound
    if o.f ~= f or now > o.till or d < 3 then st.goRound = nil return false end
    local p = o.legs[o.i]
    if HN.dist2(body:getX(), body:getY(), p[1], p[2]) <= 2.6 then
        o.i = o.i + 1
        if o.legs[o.i] == nil then
            st.goRound, f.round = nil, true
            HN.log(Store.fullName(rec) .. " is round the side of them")
            return false
        end
        p, o.goAt = o.legs[o.i], nil
    end
    if rec.goalX == nil and (o.goAt == nil or now - o.goAt >= 1200) or o.goAt == nil then
        o.goAt, o.tries = now, (o.tries or 0) + 1
        if o.tries > 8 then st.goRound = nil return false end
        Walk.go(body, rec, st, math.floor(p[1]), math.floor(p[2]), o.z, nil, nil, "round the side")
        Body.setPace(body, HN.Pace.runs(rec) and 1 or 0)
    end
    return true
end

function Skirmish.look(body, rec, st, target, f, key, d, sees, now)
    if not Skirmish.ON or d == nil then return false end
    f.skAt = now
    if st.swinging then return false end
    local you = Store.get(key) == nil
    local e = not you and st.ppl ~= nil and st.ppl[key] or nil
    local ex, ey = e ~= nil and e.x or st.seenX, e ~= nil and e.y or st.seenY
    if you and sees then ex, ey = target:getX(), target:getY() end
    if ex == nil then return false end
    if sees then f.skSeen = now end
    f.skD, f.skAt = d, now
    local o = f == st.feud and st.foe or f == st.foe and st.feud or nil
    if o ~= nil and o.skAt ~= nil and now - o.skAt < 700 and (o.mode == nil or o.mode == "fight") then
        local mine, theirs2 = d - (f.owns and 2 or 0) + (sees and 0 or 15), (o.skD or 99) - (o.owns and 2 or 0) + (o.skSeen ~= nil and now - o.skSeen < 1500 and 0 or 15)
        if mine > theirs2 or mine == theirs2 and f == st.foe then f.owns = nil return true end
        f.owns, o.owns = true, nil
        if st.cov ~= nil and st.cov.f == o then st.cov.f = f end
    end
    if you and st.loudAt ~= nil and st.loudAt ~= st.skLoud and now - st.loudAt < 700 then
        st.skLoud = st.loudAt
        if Defend.aimedAt(body, st, target) == "gun" then Skirmish.shock(rec, st, "near", now) end
    end
    local r = Skirmish.read(body, rec, st, key, now)
    local shaken = Skirmish.shaken(st, now)
    local mark = 0
    for i = 1, #Skirmish.MARKS do if shaken >= Skirmish.MARKS[i] then mark = i end end
    if f.mark == nil or mark < f.mark and shaken < (Skirmish.MARKS[f.mark] or 0) - 12 then f.mark = mark
    elseif mark > f.mark then
        f.mark = mark
        if Skirmish.ask(body, rec, st, f, target, key, now, "it is too much for them") then return true end
    end
    local S = Skirmish.side[key]
    if S == nil or now - S.last > 8000 then S = { began = now, last = now, ids = {}, at = {} } Skirmish.side[key] = S end
    S.last = now
    local g = not f.fists and Gun.has(rec) or nil
    local gun = false
    if g ~= nil and not f.gunDone then local ready, spare = Gun.stock(rec, g) gun = ready + spare > 0 end
    local i = S.ids[rec.id]
    if i == nil then i = {} S.ids[rec.id] = i end
    i.at, i.gun = now, gun
    if sees then S.spot = { x = ex, y = ey } f.eyeAt = now end
    think(S, key, target, now)
    if HN.Read ~= nil then
        HN.tryOnce("read.look", HN.Read.look, body, rec, st, key, r, ex, ey, S, now)
        if HN.tryOnce("read.act", HN.Read.act, body, rec, st, target, f, key, now) == true then return true end
        if st.feud ~= f and st.foe ~= f then return true end
    end
    if st.goRound ~= nil and round(body, rec, st, f, d, now) then return true end
    if sees then f.theirs = shows(key, target) end
    local theirs = f.theirs == true
    if not gun and Gun.out[rec.id] and st.gun == nil and not f.gunDone and not f.fists then
        f.sees = sees
        HN.tryOnce("feud.gun", Defend.gunHook, body, rec, st, target, f, d * d, now)
    end
    if gun then return shooter(body, rec, st, f, target, key, d, sees, now, ex, ey, theirs, r) end
    return fighter(body, rec, st, f, target, key, d, sees, now, ex, ey, theirs, r, S)
end
Feud.tactic = Skirmish.look
Defend.tactic = Skirmish.look

function Skirmish.next(body, rec, st, key, now)
    if st.down ~= nil or st.fleeing or st.asleep or st.brokeAt ~= nil and now - st.brokeAt < Skirmish.BROKE_MS then return false end
    local x, y, best, bestD = body:getX(), body:getY(), nil, nil
    for id, e in pairs(st.ppl or {}) do
        local o, os = Store.get(id), HN.RT.walkState(id)
        if id ~= key and o ~= nil and HN.RT.bodies[id] ~= nil and now - e.at <= 6000 and not Feud.together(rec, id) and os.down == nil then
            local w = os.feud ~= nil and os.feud.mode == "fight" and os.feud.w or nil
            if w ~= nil and (w == rec.id or Feud.together(rec, w)) then
                local d = HN.dist2(x, y, e.x, e.y)
                if d <= 625 and (bestD == nil or d < bestD) then best, bestD = id, d end
            end
        end
    end
    if best == nil then return false end
    local how, why = Feud.choose(body, rec, st, Store.get(best), HN.RT.walkState(best), now, -Skirmish.shaken(st, now) * Skirmish.WEIGHS)
    if how ~= "fight" then return false end
    Feud.fightOn(body, rec, st, best, "the others are still at it; " .. why, now, { kind = "side" })
    return true
end
function Skirmish.mateFights(rec, st, now)
    if not Skirmish.ON or st.ppl == nil or st.brokeAt ~= nil and now - st.brokeAt < Skirmish.BROKE_MS then return false end
    for id, e in pairs(st.ppl) do
        local os = HN.RT.walk[id]
        if os ~= nil and now - e.at <= 20000 and (os.feud ~= nil and os.feud.mode == "fight" or os.foe ~= nil) and Feud.together(rec, id) then return true end
    end
    return false
end
local thinks = Feud.think
Feud.think = function(body, rec, st, now)
    local did = thinks(body, rec, st, now)
    if did ~= nil or not Skirmish.ON or Goals.urgent(st) or st.meal ~= nil or st.help ~= nil or st.treat ~= nil or Goals.zombieNear(st, now, body:getX(), body:getY(), Defend.ZOMBIE_R) or st.feud ~= nil or st.foe ~= nil or st.away ~= nil or st.swinging or st.talk ~= nil or st.tend ~= nil or st.tended ~= nil or st.part ~= nil then return did end
    if Skirmish.mateFights(rec, st, now) and Skirmish.next(body, rec, st, "", now) then return "joins" end
    return did
end
local function loose(st) st.cov, st.ring, st.goRound, st.kite = nil, nil, nil, nil end
local finish = Feud.finish
Feud.finish = function(body, rec, st, why)
    local f = st.feud
    loose(st)
    finish(body, rec, st, why)
    if Skirmish.ON and f ~= nil and f.mode == "fight" and body ~= nil and body:getCurrentSquare() ~= nil and why ~= "zombies are a worse trouble" then HN.tryOnce("skirmish.next", Skirmish.next, body, rec, st, f.w, HN.now()) end
end
local away = Feud.away
Feud.away = function(body, rec, st, w, why, now)
    loose(st)
    return away(body, rec, st, w, why, now)
end

function Skirmish.stillOn(st, f, now)
    if not Skirmish.ON or f == nil then return false end
    if Skirmish.underFire(st, now) then return true end
    local c, seen = st.cov, f.skSeen ~= nil and now - f.skSeen or 99999
    if f == st.foe and not f.hostile and ((f.skD or 0) > Defend.BACK_R or seen > 5000) then return false end
    if seen > Skirmish.LOST_MS then return false end
    if st.goRound ~= nil and st.goRound.f == f and now < st.goRound.till then return true end
    return c ~= nil and c.f == f and now - c.at < 40000 and (c.phase ~= "out" or c.outAt == nil)
end

function Skirmish.clear(st) if HN.Read ~= nil then HN.Read.clear(st) end st.cov, st.kite, st.ring, st.goRound, st.sk, st.skAt, st.under, st.skRead, st.covBad, st.covAt, st.covWant, st.skLoud, st.skSaid, st.brokeAt = nil end

function Skirmish.reset()
    for k in pairs(Skirmish.side) do Skirmish.side[k] = nil end
    for k in pairs(Skirmish.count) do Skirmish.count[k] = 0 end
end

return Skirmish
