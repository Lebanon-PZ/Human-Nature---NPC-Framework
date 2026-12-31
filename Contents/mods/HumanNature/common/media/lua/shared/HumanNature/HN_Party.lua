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
Party.JOIN, Party.GREY = 16, 4
Party.STAY, Party.LOYAL = 4, 0.12
Party.NEED = 0.8
Party.SAFE = 10
Party.EMPTY = 4
Party.LONER = 0.3
Party.HOME, Party.HOME_Q = 6, 0.2
Party.CROWD = 2
Party.AGAIN_MIN = 6 * 60
Party.KNOWN = 30
Party.WANTS = 8
Party.GAP, Party.CLOSE, Party.EACH = 2.6, 1.6, 1.4
Party.SCORE = 45
Party.NEAR = 7
Party.LEASH = 9
Party.LEASH_MOVE = 5
Party.IDLE_MS = 6000
Party.RING_MS = 10000
Party.HEAR = 9
Party.FURTHER = 6
Party.LOST_MS = 45000
Party.SEEN_R = 30
Party.NO_WAY_MS = 60000
Party.BACK_MIN = 24 * 60
Party.BESIDE = 1.5
Party.CAUGHT_UP = 7
Party.ALONG = 8
Party.STEPS = 90
Party.JUMP = 12
Party.REACH = 14
Party.LOOK_MS = 10000
Party.LOOK_R = 7
Party.SHARE_MIN = 30
Party.TRUTH = 12
Party.SLIP = 0.35
Party.more, Party.changed = nil, nil
Party.testing = false
Party.last = nil

local function you(w)
    return Store.get(w) == nil and string.match(w, "^n%d+$") == nil
end
Party.isYou = you
local function name(id)
    local r = Store.get(id)
    return r ~= nil and Store.fullName(r) or you(id) and "you" or "somebody gone"
end

local lists = nil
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

function Party.kin(rec, who) return Party.with(rec, who) or (HN.House ~= nil and HN.House.with(rec, who)) end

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

local function shows(front, r)
    if front == nil then return nil end
    if r ~= nil then
        local h = Fight.held[r.id]
        return { hp = Health.overall(r), down = HN.RT.walkState(r.id).down ~= nil, wd = h ~= nil and h.item ~= nil and 1 or 0, mine = 0 }
    end
    local s = Stance.testYou or Stance.you(front, HN.now())
    return { hp = s.hp, down = false, wd = s.weapon ~= nil and 1 or 0, mine = 0 }
end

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

local function did(rec, w, what, why)
    Party.last = { id = rec.id, w = w, what = what, why = why, at = HN.now() }
    if Party.changed ~= nil then HN.tryOnce("party.changed", Party.changed, rec, w, what) end
end

function Party.join(rec, w, why)
    rec.party = { w = w, at = Places.now(), why = why }
    if rec.partyNo ~= nil then rec.partyNo[w] = nil end
    Party.touch()
    if rec.gr ~= nil and rec.gr[w] ~= nil then rec.gr[w].shy = nil end
    if you(w) then
        local p = getSpecificPlayer(0)
        if p ~= nil then Talk.knowName(rec, p) end
    end
    Goals.news(rec.id)
    did(rec, w, "joins", why)
    HN.log(Store.fullName(rec) .. " comes along with " .. name(w) .. " (" .. why .. ")")
end

Party.MISS_MS, Party.MISS_MIN, Party.MISS_R = 3000, 20, 12
Party.NO_NOTICE = { ["they live here now"] = true, ["the test"] = true, ["the one they went with is dead"] = true }
Party.SAYS = { ["goes off by themselves"] = "fixfriends.goalone", ["goes off with somebody they were guarding"] = "fixfriends.gowith" }
local function witness(body)
    local p = getSpecificPlayer(0)
    if p == nil or body == nil or p:isDead() or p:isAsleep() or math.abs(p:getZ() - body:getZ()) > 1 then return false end
    local d2 = HN.dist2(p:getX(), p:getY(), body:getX(), body:getY())
    return d2 <= Party.HEAR * Party.HEAR or d2 <= Party.SEEN_R * Party.SEEN_R and HN.tryOnce("party.witness", function() return p:CanSee(body) end) == true
end
function Party.gone(rec, p, body, why)
    if not you(p.w) or Party.NO_NOTICE[why] or witness(body) then return end
    local e = { n = Store.fullName(rec), w = p.w, at = Places.now() + Party.MISS_MIN }
    if p.lost ~= nil then e.at = p.lost + Party.BACK_MIN elseif p.stay ~= nil then e.x, e.y = p.stay.x, p.stay.y end
    Store.houses("partyGone")[rec.id] = e
    if HN.proof ~= nil then HN.proof("gone unseen", rec, why) end
end
local missDue = 0
local function miss(now)
    if now < missDue and missDue - now <= Party.MISS_MS then return end
    missDue = now + Party.MISS_MS
    local l = Store.houses("partyGone")
    for id, e in pairs(l) do
        local p, r = getSpecificPlayer(0), Store.get(id)
        if p == nil then return end
        if p:isDead() or e.w ~= Grudge.key(p) or r ~= nil and Party.kin(r, e.w) or HN.Missed ~= nil and HN.Missed.book(e.w).dead[id] ~= nil then l[id] = nil
        elseif not p:isAsleep() and p:getStats():getNumChasingZombies() < 1
            and (e.x == nil and Places.now() >= e.at or e.x ~= nil and HN.dist2(p:getX(), p:getY(), e.x, e.y) <= Party.MISS_R * Party.MISS_R) then
            l[id] = nil
            HN.RT.say(p, getText("IGUI_HN_party_gone", e.n))
            return
        end
    end
end

Party.PARTING = { love = "partlove", need = "partneed", fear = nil }
function Party.leave(rec, why, quiet)
    local p = rec.party
    if p == nil then return end
    rec.party = nil
    HN.Order.free(rec.id)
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
        thought = Party.SAYS[why]
        if thought ~= nil and quiet and you(p.w) and not st.asleep and witness(body) then Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end
    end
    HN.tryOnce("party.gone", Party.gone, rec, p, body, why)
    Goals.news(rec.id)
    did(rec, p.w, "leaves", why)
    HN.log(Store.fullName(rec) .. " is no longer with " .. name(p.w) .. ": " .. why)
end

function Party.stay(rec, x, y, z)
    if rec.party == nil then return end
    rec.party.stay = x ~= nil and { x = math.floor(x), y = math.floor(y), z = math.floor(z) } or nil
    did(rec, rec.party.w, x ~= nil and "waits" or "comes")
    local body, st = HN.RT.bodies[rec.id], HN.RT.walk[rec.id]
    if x ~= nil and body ~= nil and st ~= nil and st.goal ~= nil and st.goal.name == "company" and not Goals.urgent(st) then
        st.goal.keep = nil
        if rec.goalX ~= nil then Walk.halt(body, rec) end
    end
    Goals.news(rec.id)
end
function Party.waits(rec, st)
    return not (Goals.isNight() and Traits.personality(rec, "nerve") + Grey.own(rec, st, "party.waits") * 10 < 40 and rec.party ~= nil and rec.party.why ~= "fear")
end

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
Party.DOORS = 6

local trails = {}
Party.trails = trails

function Party.trail(now)
    HN.tryOnce("party.miss", miss, now)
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
    if t.wayN ~= nil and st.pk.way ~= t.wayN then
        for i = 1, Party.DOORS do
            local q = t.ways[i]
            if q ~= nil and q.n > (st.pk.way or 0) then HN.tryOnce("party.learn", HN.Know.learnWay, rec, q[1], q[2], q[3], q[4], q[5]) end
        end
        st.pk.way = t.wayN
    end
    if d <= Party.CAUGHT_UP and fz == z then st.pk.me = math.max(st.pk.me or 0, t.last - math.ceil(d) - 3, t.first) end
    return d, fz ~= z
end

local function pace(body, st, g, want)
    want = math.min(want, Breath.maxPace(st))
    if g.pace == want then return end
    g.pace, g.paceSt, g.paceBody = want, st, body
    HN.tryOnce("party.pace", Body.setPace, body, want)
end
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
    local rec = g.rec
    if rec ~= nil and rec.goalX ~= nil and rec.goalX == g.tx and rec.goalY == g.ty and not Goals.urgent(st) and body:getCurrentSquare() ~= nil then Walk.halt(body, rec) end
    if g.pace == nil or g.pace == 0 then return end
    g.pace = nil
    if not Goals.urgent(st) and body:getCurrentSquare() ~= nil then HN.tryOnce("party.pace", Body.setPace, body, 0) end
end

Party.setPace = pace
function Party.moving(w, now) return trails[w] ~= nil and trails[w].movedAt ~= nil and now - trails[w].movedAt < 900 end
function Party.heard(st, w)
    local t = trails[w]
    if t == nil or t.last < t.first then return end
    if st.pk == nil then st.pk = {} end
    st.pk.n, st.pk.at = t.last, HN.now()
    if st.goal ~= nil then st.goal.lostAt = nil end
end

function Party.called(rec, st, w)
    rec.party.lost = nil
    Party.heard(st, w)
    if st.pk ~= nil then st.pk.me = st.pk.n end
    HN.log(Store.fullName(rec) .. " hears " .. name(w) .. " call, and comes")
    did(rec, w, "found")
    Goals.news(rec.id)
end

local function go(body, rec, st, g, x, y, z)
    Goals.go(body, rec, st, g, math.floor(x), math.floor(y), z)
    g.orders = (g.orders or 0) + 1
end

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

function Party.aside(body, rec, st, front, now)
    if st.pasideAt ~= nil and now - st.pasideAt < 1500 then return false end
    local g = st.goal
    if rec.goalX ~= nil and (g == nil or g.name ~= "company") or Goals.busy(st) or st.asleep or g ~= nil and (g.useAt ~= nil or g.lying ~= nil) then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local fx, fy = front:getX(), front:getY()
    local dx, dy = front:getForwardDirectionX(), front:getForwardDirectionY()
    if (x - fx) * dx + (y - fy) * dy < 0 then return false end
    local best, bestS = nil, nil
    for ox = -2, 2 do
        for oy = -2, 2 do
            local sq = (ox ~= 0 or oy ~= 0) and getCell():getGridSquare(math.floor(x) + ox, math.floor(y) + oy, z) or nil
            if sq ~= nil and Body.isStandable(sq) then
                local rx, ry = math.floor(x) + ox + 0.5 - fx, math.floor(y) + oy + 0.5 - fy
                local along, off = rx * dx + ry * dy, math.abs(rx * dy - ry * dx)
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

Party.STRIDE, Party.LONG_STRIDE = 0.22, 1.28
Party.JOG_AT, Party.JOG_TO = 3, 0.6
Party.PAST = 0.7
Party.HOLD = 0.9
Party.HUNG_MS = 1500
function Party.keep(body, rec, st, g, f, off, w, front, fr, d, creeps, now, x, y, z)
    g.keep = now
    st.ease = nil
    local lag = (f.x - x) * f.dx + (f.y - y) * f.dy
    local sx, sy = f.x - x - f.dx * lag, f.y - y - f.dy * lag
    local aside = math.sqrt(sx * sx + sy * sy)
    if f.flank and aside > 1.5 then lag = math.max(lag, aside + 1) end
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
    if f.guard and lag < 1.6 then
        if g.lookAt == nil then g.lookAt = now + HN.Form.LOOK_MS / 2 end
        if now >= g.lookAt then
            st.glance = true
            g.lookAt = now + HN.Form.LOOK_MS
        end
    end
    local cur = g.pace or 0
    local with = HN.Pace.of(front, fr)
    local want = with
    if with == 0 then want = lag > (cur > 0 and Party.JOG_TO or Party.JOG_AT) and 1 or 0
    elseif lag < -0.3 then want = 0 end
    if f.sx ~= nil and lag > Party.PAST then want = math.max(want, 1) end
    if HN.Order.runs(st) and off > 1.5 then want = 2 end
    want = math.min(want, Breath.maxPace(st))
    if creeps or want > 0 and not HN.Pace.runs(rec) then want = 0 end
    if lag > 1 then HN.tryOnce("pace.call", HN.Pace.call, body, rec, st, w, front, fr, d, now) end
    pace(body, st, g, want)
    local k, ease = 1, nil
    if want == 0 then
        k, ease = HN.Pace.stride(math.max(0.35, math.min(1, (f.speed or HN.Pace.WALK) / HN.Pace.WALK)) + lag * Party.STRIDE)
        k = math.min(k, Party.LONG_STRIDE)
    end
    st.ease = ease
    local old = st.stride or 1
    Body.setStride(body, st, old + (k - old) * 0.5)
    local reach = aside > 0.8 and HN.Form.GO_SIDE or HN.Form.GO
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    local again = ended and (g.goAt == nil or now - g.goAt >= 500)
    if not ended then
        local gx, gy = g.tx + 0.5 - x, g.ty + 0.5 - y
        local left = math.sqrt(gx * gx + gy * gy)
        local bx, by = f.x + f.dx * reach - x, f.y + f.dy * reach - y
        local far = math.sqrt(bx * bx + by * by)
        local cos = left > 0.3 and far > 0.3 and (gx * bx + gy * by) / (left * far) or 1
        again = left < 1.6 or cos < 0.96 and (g.goAt == nil or now - g.goAt >= 700)
    end
    if (f.sx ~= nil) ~= (g.past == true) then g.past, again = f.sx ~= nil or nil, true end
    if again then
        local gx, gy = HN.Form.onward(f, reach)
        g.px, g.py, g.pz, g.goAt, g.fails = gx, gy, z, now, 0
        if HN.dist2(gx, gy, x, y) > 1 then go(body, rec, st, g, gx, gy, z) end
    end
    return nil
end

Party.IN_R, Party.IN_MS, Party.IN_TRIES, Party.IN_HOLD = 3, 1500, 5, 6000
local SX, SY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
local function outerDoor(sq)
    for k = 1, 4 do
        local o = getCell():getGridSquare(sq:getX() + SX[k], sq:getY() + SY[k], sq:getZ())
        if o ~= nil and o:getBuilding() ~= sq:getBuilding() and sq:getDoorTo(o) ~= nil then return true end
    end
    return false
end
local function sameSide(body, front)
    local a, b = body:getCurrentSquare(), front:getCurrentSquare()
    if a == nil or b == nil or a:getZ() ~= b:getZ() then return nil end
    if a:getBuilding() == b:getBuilding() and not outerDoor(a) then return nil end
    return a, b
end
local function besideThem(id, a, b, front, now)
    local best, bestS = nil, nil
    local fx, fy, z = front:getX(), front:getY(), b:getZ()
    for ox = -Party.IN_R, Party.IN_R do
        for oy = -Party.IN_R, Party.IN_R do
            local x, y = b:getX() + ox, b:getY() + oy
            local d = math.sqrt(HN.dist2(x + 0.5, y + 0.5, fx, fy))
            local sq = d >= 1 and d <= Party.IN_R + 0.5 and getCell():getGridSquare(x, y, z) or nil
            if sq ~= nil and sq:getBuilding() == b:getBuilding() and sq:getRoom() == b:getRoom() and Body.isStandable(sq) and not HN.Turns.nearDoor(x, y, z) then
                local taken = false
                for oid, o in pairs(HN.RT.walk) do
                    if oid ~= id and o.cin ~= nil and now - o.cin.at < Party.IN_HOLD and o.cin.x == x and o.cin.y == y then taken = true break end
                end
                local s = math.abs(d - 1.6) + math.sqrt(HN.dist2(x, y, a:getX(), a:getY())) * 0.2
                if not taken and (bestS == nil or s < bestS) then best, bestS = sq, s end
            end
        end
    end
    return best
end
function Party.comeIn(body, rec, st, g, front, now)
    local a, b = sameSide(body, front)
    if a == nil then st.cin = nil return false end
    local c = st.cin
    if c == nil or c.fx ~= b:getX() or c.fy ~= b:getY() then c = { fx = b:getX(), fy = b:getY(), n = 0, at = now - Party.IN_MS } st.cin = c end
    if now - c.at < (c.step and Party.IN_MS * 2 or Party.IN_MS) then return c.x ~= nil end
    if c.n >= Party.IN_TRIES then return false end
    if c.n > 0 and rec.goalX ~= nil and now - c.at < Party.IN_HOLD then return true end
    c.n, c.at = c.n + 1, now
    local sq = not outerDoor(b) and besideThem(rec.id, a, b, front, now) or nil
    if sq == nil then c.x = nil return false end
    c.x, c.y = sq:getX(), sq:getY()
    if c.n == 1 then HN.dlog(Store.fullName(rec) .. " comes after " .. name(rec.party.w) .. ", to " .. c.x .. "," .. c.y) end
    pace(body, st, g, 0)
    c.step = a:getBuilding() == b:getBuilding() or c.n % 2 == 0
    if c.step then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        HN.Way.stepTo(body, rec, sq)
    else go(body, rec, st, g, c.x, c.y, sq:getZ()) end
    g.px = nil
    return true
end

function Party.ring(body, rec, st, g, f, w, t, now, x, y)
    pace(body, st, g, 0)
    local off = math.sqrt(HN.dist2(x, y, f.x, f.y))
    if st.pasideAt ~= nil and now - st.pasideAt < 3000 then return nil end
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
    if toSquare then return nil end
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

local function busyWalking(st)
    local t = st.talk
    if t == nil or not t.walking then return Goals.busy(st) end
    st.talk = nil
    local b = Goals.busy(st)
    st.talk = t
    return b
end
function Party.drive(id, w, t, front, fr, now)
    local rec, st, body = Store.get(id), HN.RT.walk[id], HN.RT.bodies[id]
    local g = st ~= nil and st.goal or nil
    if g == nil or g.keep == nil or g.name ~= "company" or body == nil or rec == nil or rec.party == nil or rec.party.stay ~= nil or busyWalking(st) or now - g.keep > 1600 or now - g.keep < 100 then return end
    if st.turn ~= nil and HN.Turns.fresh(st.turn, now) or st.pasideAt ~= nil and now - st.pasideAt < HN.Way.STAY_MS then return end
    if now - t.movedAt >= 900 then
        if g.stopped ~= t.last and not HN.Turns.atDoor(body) then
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

function Party.follow(body, rec, st, g, now)
    local p = rec.party
    if p == nil then return "is on their own" end
    if st.turn ~= nil and HN.Turns.fresh(st.turn, now) then return nil end
    if st.pasideAt ~= nil and now - st.pasideAt < HN.Way.STAY_MS then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    g.paused, g.rec, g.paceSt, g.paceBody = false, rec, st, body
    if st.part ~= nil then g.keep = nil return nil end
    if st.ord ~= nil and HN.Order.own(body, rec, st, g, now) then return nil end
    if p.stay ~= nil then
        g.keep = nil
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
    if d ~= nil and HN.Ride ~= nil then
        local car, over = HN.Ride.step(body, rec, st, g, front, fr, now)
        if car then return over end
    end
    local last = t.last
    if d == nil then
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
    local loose = p.gap == "loose" and HN.Relax ~= nil and HN.Relax.now(rec, st, body, front, now)
    if loose and HN.Pace.of(front, fr) == 0 then gap = Party.GAP end
    local creeps = fr == nil and front ~= nil and front:isSneaking() == true
    if creeps ~= (g.quiet == true) then
        g.quiet, g.paceSt, g.paceBody = creeps or nil, st, body
        HN.tryOnce("party.quiet", Body.setQuiet, body, creeps)
    end
    if HN.Flank ~= nil and HN.tryOnce("flank.step", HN.Flank.step, body, rec, st, g, w, front, not floor and d or nil, creeps, now) == true then return nil end
    if loose and d ~= nil and not floor and HN.Relax.free(rec, st, body, front, now) then
        st.cin = nil
        if HN.Relax.along(body, rec, st, now) then return nil end
        return "is near " .. name(w) .. " again, and at ease"
    end
    st.ease = HN.Pace.ON and HN.Pace.EASY or nil
    local f = d ~= nil and not floor and HN.tryOnce("form.spot", HN.Form.spot, rec, st, w, t, front) or nil
    if still and d ~= nil and not floor and front ~= nil and (f == nil or f.kind ~= "ring" and not f.stand) then
        if HN.tryOnce("party.comein", Party.comeIn, body, rec, st, g, front, now) == true then g.keep = nil return nil end
    end
    if f ~= nil and (f.kind == "ring" or f.stand and still) then return Party.ring(body, rec, st, g, f, w, t, now, x, y) end
    if f ~= nil and f.kind ~= "ring" and still and now - t.movedAt < HN.Form.HALT_MS + 1000 and not HN.Turns.atDoor(body) then return nil end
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
        pace(body, st, g, 0)
        if st.pasideAt ~= nil and now - st.pasideAt < 3000 then return nil end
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
    if d ~= nil and not floor and d < math.sqrt(HN.dist2(tx, ty, front:getX(), front:getY())) then return nil end
    local me = mine(st, t, x, y, z, n)
    if me ~= nil and n - me > Party.ALONG then
        behind = math.max(behind, n - me)
        local m = me + Party.ALONG
        while m < n and t.z[m] == z and HN.dist2(x, y, t.x[m], t.y[m]) < 4 do m = m + 1 end
        if m < n then tx, ty, tz = t.x[m], t.y[m], t.z[m] end
    end
    if behind > 0.5 then st.ease = nil end
    local want = HN.Pace.behind(front, fr, behind, g.pace or 0, not still)
    if front == nil then want = behind > HN.Pace.JOG and 1 or 0 end
    if HN.Order.runs(st) and behind > 1.5 then want = 2 end
    if creeps or want > 0 and not HN.Pace.runs(rec) then want = 0 end
    if d ~= nil and not still then HN.tryOnce("pace.call", HN.Pace.call, body, rec, st, w, front, fr, d, now) end
    pace(body, st, g, want)
    local moved = g.px == nil or HN.dist2(g.px, g.py, tx, ty) >= 4 or g.pz ~= tz
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    if behind <= 1.1 and tz == z then return nil end
    if moved or (ended and (g.goAt == nil or now - g.goAt >= 2500)) then
        if ended and not moved then g.fails = (g.fails or 0) + 1 else g.fails = 0 end
        if g.fails >= 5 then
            g.fails = 0
            if d == nil or d > Party.LEASH then
                p.lost, st.noWayAt = Places.now(), now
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

local function waited(rec, d)
    local fst = Store.get(rec.party.w) ~= nil and HN.RT.walk[rec.party.w] or nil
    return fst ~= nil and fst.pwait ~= nil and (d == nil or d > Party.GAP + (rank(rec) - 1) * Party.EACH + 0.8)
end

function Party.score(rec, st, nowMin, x, y)
    local p = rec.party
    if p == nil or p.lost ~= nil or st == nil or st.asleep or not Party.ON then return 0 end
    if st.part ~= nil then return Party.SCORE end
    if HN.Ask.seeks(st) then return 0 end
    if p.stay ~= nil then return Party.SCORE end
    local front, fr = Party.front(p.w)
    local t = trails[p.w]
    if front == nil or t == nil then return 0 end
    if HN.Ride ~= nil and HN.Ride.calls(rec, st, front, fr) then return Party.SCORE end
    if waited(rec, st.pd) or HN.Order.busy(st) then return Party.SCORE end
    if st.scout ~= nil and st.scout.lines == nil then return Party.SCORE end
    if st.cin ~= nil and st.cin.x ~= nil and HN.now() - st.cin.at < Party.IN_HOLD then return Party.SCORE end
    if p.gap == "loose" and HN.Relax ~= nil then
        local body, now = HN.RT.bodies[rec.id], HN.now()
        if HN.Relax.free(rec, st, body, front, now) then return 0 end
        if HN.Relax.upstairs(rec, st, body, front, now) then return Party.SCORE end
    end
    if st.pd ~= nil and st.pd <= Party.NEAR and HN.now() - t.movedAt >= (HN.Form.rings(p.w) and Party.RING_MS or Party.IDLE_MS) and not HN.Form.alert(p.w) then return 0 end
    return Party.SCORE
end

Goals.add({
    name = "company", kind = "company", word = "company", keep = 15,
    score = Party.score,
    own = Party.follow, ownStop = easy,
    setOut = function(rec) return rec.party.stay ~= nil and "waits where they were asked to" or "keeps with " .. name(rec.party.w) end,
})
Party.NOT = { gohome = true, findhome = true, stash = true }
Goals.mayHook = function(rec, st, goal)
    local p = rec.party
    if (goal.name == "sleep" or goal.name == "rest") and st ~= nil and st.upTill ~= nil and p ~= nil and HN.now() < st.upTill then return false end
    return p == nil or p.lost ~= nil or not Party.NOT[goal.name]
end
Party.OFF = { eat = "fixfriends.goeat", drink = "fixfriends.godrink", sleep = "fixfriends.gosleep", rest = "fixfriends.gorest" }
Party.OFF_R, Party.OFF_MIN, Party.OFF_ANY = 15, 180, 10
Party.OFF_QUIET = 12
local started = Goals.startedHook
Goals.startedHook = function(body, rec, st, g, now)
    if started ~= nil then started(body, rec, st, g, now) end
    local p, thought = rec.party, Party.OFF[g.name]
    if thought == nil or p == nil or p.lost ~= nil or rec.ride ~= nil or not you(p.w) or g.stage == "pocket" or g.stage == "floor" then return end
    local front = Party.front(p.w)
    if front == nil or front:isDead() or front:isAsleep() then return end
    local x, y = body:getX(), body:getY()
    if HN.dist2(x, y, front:getX(), front:getY()) > Party.OFF_R * Party.OFF_R or math.abs(front:getZ() - body:getZ()) > 1 or Goals.zombieNear(st, now, x, y, Party.OFF_QUIET) then return end
    local nowMin = Places.now()
    local s = st.offSaid or {}
    if s[g.name] ~= nil and nowMin - s[g.name] < Party.OFF_MIN or s.any ~= nil and nowMin - s.any < Party.OFF_ANY then return end
    if Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) then
        s[g.name], s.any = nowMin, nowMin
        st.offSaid = s
    end
end
Stock.reachHook = function(rec, r)
    local p = rec.party
    if p == nil or p.lost ~= nil then return r end
    return math.min(r, Party.REACH)
end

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
            if d ~= nil and (d <= 15 or d <= Party.SEEN_R and (st.noWayAt == nil or now - st.noWayAt > Party.NO_WAY_MS)) then
                p.lost = nil
                Talk.say(rec.id, body, Talk.wording("foundyou", Talk.manner(rec, st)))
                HN.log(Store.fullName(rec) .. " has found " .. name(w) .. " again")
                did(rec, w, "found")
                Goals.news(rec.id)
            end
        elseif p.stay == nil and (st.goal == nil or st.goal.name ~= "company") and not Goals.busy(st) then
            if p.gap == "loose" and HN.Relax ~= nil then HN.tryOnce("relax.step", HN.Relax.step, body, rec, st, front, now) end
            local t = trails[w]
            local moving = t ~= nil and now - t.movedAt < 1500
            local far = d == nil or floor or d > Party.LEASH or (moving and d > Party.LEASH_MOVE)
            if far and p.gap == "loose" and HN.Relax ~= nil and HN.Relax.free(rec, st, body, front, now) then far = false end
            if (far or waited(rec, d)) and (st.pnews == nil or now - st.pnews > 3000) then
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
    HN.tryOnce("pace.lead", HN.Pace.lead, body, rec, st, Party.of(rec.id), now)
    if st.ppl ~= nil and (st.plook == nil or now >= st.plook) then
        st.plook = now + Party.LOOK_MS
        if Stance.quiet() and not Party.testing then return end
        HN.tryOnce("party.look", Party.look, body, rec, st, now)
    end
end

local function mayPair(rec, st, id, now)
    if Stance.toward(st, id) ~= "ease" then return false end
    if rec.partyNo ~= nil and rec.partyNo[id] ~= nil and Places.now() - rec.partyNo[id] < Party.AGAIN_MIN then return false end
    local m = Meet.met(rec, id)
    return m ~= nil and ((m.n or 1) > 1 or Places.now() - m.f >= Party.KNOWN)
end
function Party.leader(rec)
    return Traits.personality(rec, "ambition") + Traits.personality(rec, "nerve") * 0.5 + (Party.of(rec.id) ~= nil and 200 or 0)
end

function Party.look(body, rec, st, now)
    if Goals.busy(st) or st.asleep then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    for id, e in pairs(st.ppl) do
        local o, ost = Store.get(id), HN.RT.walk[id]
        if o ~= nil and ost ~= nil and HN.RT.bodies[id] ~= nil and now - e.at <= Meet.FORGET_MS and e.z == z and HN.dist2(x, y, e.x, e.y) <= Party.LOOK_R * Party.LOOK_R
            and not (Goals.busy(ost) or ost.asleep) and mayPair(rec, st, id, now) and mayPair(o, ost, rec.id, now) then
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

function Party.onPaper(rec)
    local p = rec.party
    if p == nil or rec.ride ~= nil then return end
    local o = Store.get(p.w)
    if o == nil then
        if not you(p.w) then return Party.leave(rec, "the other is gone", true) end
        if p.lost == nil and p.stay == nil then p.lost = Places.now() end
        if p.lost ~= nil and Places.now() - p.lost > Party.BACK_MIN then Party.leave(rec, "they never found each other again", true) end
        return
    end
    if HN.RT.bodies[p.w] ~= nil or rec.pp ~= nil then return end
    local q = o.pp
    if q ~= nil and q.x ~= nil then rec.x, rec.y, rec.z = q.x, q.y, q.z or 0 else rec.x, rec.y, rec.z = o.x, o.y, o.z end
    p.lost = nil
end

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
        out[1] = "Goes along with " .. (p.w == me and "you" or name(p.w)) .. " (" .. (p.why == "love" and "out of fondness" or p.why == "fear" and "out of fear" or "for what there is in it") .. ")" .. (p.lost ~= nil and "; lost them" or p.stay ~= nil and "; waits where asked" or p.gap == "loose" and "; at ease" or "")
    end
    local l = Party.of(rec.id)
    if l ~= nil then
        local n = {}
        for i = 1, #l do n[i] = name(l[i]) end
        out[#out + 1] = "With them: " .. table.concat(n, ", ")
    end
    return out
end

local remove = Store.remove
Store.remove = function(id)
    remove(id)
    Party.touch()
end

function Party.reset()
    lists, missDue = nil, 0
    for k in pairs(trails) do trails[k] = nil end
end

return Party
