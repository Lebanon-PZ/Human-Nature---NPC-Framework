local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Health = require "HumanNature/HN_Health"
local Flee = require "HumanNature/HN_Flee"
local Walk = require "HumanNature/HN_Walk"
local Talk = require "HumanNature/HN_Talk"
local Feud = require "HumanNature/HN_Feud"
local Larder = require "HumanNature/HN_Larder"
local Base = require "HumanNature/HN_Base"

local Watch = {}
HN.Watch = Watch

Watch.ON = true
Watch.AWAKE = 56
Watch.HOLD = 25
Watch.SCORE = 27
Watch.TURN_H = 4
Watch.SHARE = 3
Watch.FEW = { 18, 2 }
Watch.HP = 55
Watch.LOOK_MS = 7000
Watch.SEE_R = 26
Watch.TELL_R = 22
Watch.EARSHOT = 14
Watch.BAND_R = 8
Watch.HEAVY, Watch.NERVES = 3, 0.02
Watch.SAY_MS = 90000
Watch.AT = 1.2
Watch.STAY_MS = 5000

function Watch.base(rec)
    if rec.home == nil then return nil end
    local id, base = Base.house(rec.home.b, nil)
    if id == nil or not Base.theirs(rec, base) then return nil end
    return id, base
end
Watch.free = nil
function Watch.people(base)
    local out, own = {}, {}
    for _, p in ipairs(Watch.posts(base)) do if p.by ~= nil then own[p.by] = true end end
    for id, r in pairs(Store.records()) do
        if r.home ~= nil and base.b[r.home.b] ~= nil and r.party == nil and r.trek == nil and (r.pp == nil or r.pp.trip == nil) and not r.dead and Base.theirs(r, base) and Health.overall(r) >= Watch.HP and (Watch.free == nil or Watch.free(r)) and (own[id] or Watch.rank(r) ~= 0) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end
function Watch.posts(base)
    local out = Base.parts(base, "post")
    for _, p in ipairs(Base.parts(base, "patrol")) do if #p.pts > 1 then out[#out + 1] = p end end
    return out
end
function Watch.rank(rec) return HN.Zone ~= nil and HN.Zone.rank(rec, "watch") or 3 end
local function rota(people, many)
    local out, last, n = {}, {}, 0
    for i = 1, #people do
        local r = Store.get(people[i])
        local k = r ~= nil and Watch.rank(r) or 3
        if k == 4 then last[#last + 1] = people[i] else n = n + 1 out[#out + 1] = people[i] if k == 2 then out[#out + 1] = people[i] end end
    end
    if n <= many then for i = 1, #last do out[#out + 1] = last[i] end end
    return out
end
function Watch.turn(posts, people, hour, day)
    local guards, given, whose = {}, {}, {}
    for i = 1, #posts do if posts[i].by ~= nil then given[posts[i].by] = true end end
    for i = 1, #people do local r = Store.get(people[i]) if r ~= nil and r.job == "watch" and not given[people[i]] then guards[#guards + 1] = people[i] end end
    for i = 1, #posts do whose[i] = posts[i].by if whose[i] == nil and #guards > 0 then whose[i] = table.remove(guards, 1) end end
    local out, n = {}, #people
    if #posts == 0 or n == 0 then return out end
    local own, left, rest = {}, {}, {}
    for i = 1, #people do own[people[i]] = true end
    for i = 1, #posts do
        local by = whose[i]
        if by ~= nil and own[by] == true then
            own[by] = posts[i]
            if HN.mod(math.floor(hour / Watch.TURN_H), 3) ~= 0 then out[by] = posts[i] else left[#left + 1] = posts[i] end
        else left[#left + 1] = posts[i] end
    end
    for i = 1, n do if own[people[i]] == true then rest[#rest + 1] = people[i] end end
    if #rest < n then posts, people, n = left, rest, #rest end
    if #posts == 0 or n == 0 then return out end
    if n < Watch.SHARE and not (hour >= Watch.FEW[1] or hour < Watch.FEW[2]) then return out end
    local many = math.min(#posts, math.max(1, math.floor(n / Watch.SHARE)))
    local turn = math.floor(hour / Watch.TURN_H)
    local list = rota(people, many)
    for i = 1, many do
        for k = 0, #list - 1 do
            local id = list[HN.mod(turn * many + i - 1 + day + k, #list) + 1]
            if out[id] == nil then out[id] = posts[i] break end
        end
    end
    return out
end
function Watch.mine(rec)
    local id, base = Watch.base(rec)
    if id == nil then return nil end
    local posts = Watch.posts(base)
    if #posts == 0 then return nil end
    return Watch.turn(posts, Watch.people(base), HN.hourOfDay(), math.floor(Places.now() / 1440))[rec.id], id, base
end

function Watch.there(base)
    local out = {}
    for id, p in pairs(Watch.turn(Watch.posts(base), Watch.people(base), HN.hourOfDay(), math.floor(Places.now() / 1440))) do
        local st = HN.RT.bodies[id] ~= nil and HN.RT.walkState(id) or nil
        if st ~= nil and st.goal ~= nil and st.goal.name == "watch" then out[id] = p end
    end
    return out
end

function Watch.score(rec, st)
    if not Watch.ON or rec.party ~= nil or st ~= nil and st.asleep then return 0 end
    if rec.gNo ~= nil and rec.gNo.watch ~= nil and Places.now() < rec.gNo.watch then return 0 end
    local g = st ~= nil and st.goal or nil
    if Watch.mine(rec) == nil then return g ~= nil and g.name == "watch" and Watch.relief(rec, g) ~= nil and Watch.AWAKE or 0 end
    local h = HN.hourOfDay()
    local up = HN.Needs.level(rec, "fatigue") <= (g ~= nil and g.name == "watch" and g.there ~= nil and 2 or 1)
    return (h >= 21 or h < 8) and up and Watch.AWAKE or Watch.SCORE
end
local bed = Goals.byName.sleep.score
Goals.byName.sleep.score = function(rec, st, nowMin, x, y)
    local s = bed(rec, st, nowMin, x, y)
    if s <= 0 or rec.home == nil or st == nil or st.asleep or Watch.score(rec, st) ~= Watch.AWAKE then return s end
    return math.max(0, s - Watch.HOLD)
end
function Watch.relief(rec, g)
    local _, base = Watch.base(rec)
    if base == nil or g.post == nil or g.there == nil and g.wake == nil or g.woke then return nil end
    for id, p in pairs(Watch.turn(Watch.posts(base), Watch.people(base), HN.hourOfDay(), math.floor(Places.now() / 1440))) do
        if id ~= rec.id and p.x == g.post.x and p.y == g.post.y and p.z == g.post.z and HN.RT.bodies[id] ~= nil and HN.RT.walkState(id).asleep then return id end
    end
    return nil
end
local function relieve(body, rec, st, g, now, id)
    local b, o, ost = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    local lie = ost.goal ~= nil and ost.goal.lying or nil
    local x, y, z = math.floor(lie ~= nil and lie.x or b:getX()), math.floor(lie ~= nil and lie.y or b:getY()), math.floor(b:getZ())
    if g.wake ~= id then g.wake, g.tries, g.goAt, g.there = id, 0, nil, nil end
    if HN.dist2(body:getX(), body:getY(), x + 0.5, y + 0.5) > 4 or math.floor(body:getZ()) ~= z then
        if rec.goalX ~= nil and rec.goalX == x and rec.goalY == y or g.goAt ~= nil and now - g.goAt < 2500 then return nil end
        g.goAt, g.tries = now, g.tries + 1
        if g.tries > 5 then g.woke = true return "can't get to whoever is next" end
        Goals.go(body, rec, st, g, x, y, z)
        return nil
    end
    g.woke = true
    Talk.say(rec.id, body, Talk.wording("fixbase.yourturn", Talk.manner(rec, st)))
    Goals.rouse(o, ost, now)
    return "wakes " .. Store.fullName(o) .. " for the watch"
end

function Watch.heavy(rec, body, x, y)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), x, y))
    local n = math.max(1, Flee.countNear(x, y, math.floor(body:getZ()), Watch.BAND_R))
    return n * (1.5 - math.min(1, d / Watch.SEE_R)) >= Watch.HEAVY - (HN.Traits.personality(rec, "caution") - 50) * Watch.NERVES
end
function Watch.sleepers(rec, base)
    for id in pairs(HN.RT.bodies) do
        local r = id ~= rec.id and HN.RT.walkState(id).asleep and Store.get(id) or nil
        if r ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then return true end
    end
    return false
end
function Watch.toYou(body, rec, base, what, loud)
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or base.who ~= HN.Grudge.key(p) then return false end
    local r = loud and HN.Sound.RADIUS.shout or Watch.EARSHOT
    if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > r * r then return false end
    p:setHaloNote(getText("IGUI_HNB_heard_" .. what, Talk.nameFor(rec, p)), 235, 140, 110, 400)
    return true
end

local function warn(body, rec, st, g, base, now, bid)
    if g.said ~= nil and now - g.said < Watch.SAY_MS then return end
    local x, y = body:getX(), body:getY()
    local k = st.zk
    local zx, zy = nil, nil
    for s = 1, k ~= nil and Flee.SPOTS or 0 do
        if k.t[s] ~= nil and now - k.t[s] <= 3000 and HN.dist2(x, y, k.x[s], k.y[s]) <= Watch.SEE_R * Watch.SEE_R then zx, zy = k.x[s], k.y[s] end
    end
    if zx == nil then return end
    g.said = now
    Talk.say(rec.id, body, Talk.wording("watchdead", Talk.manner(rec, st)))
    local loud = Watch.sleepers(rec, base) and Watch.heavy(rec, body, zx, zy)
    HN.tryOnce("watch.noise", HN.Sound.make, body, rec, st, loud and "shout" or "whisper", now, x, y, math.floor(body:getZ()), false)
    HN.log(Store.fullName(rec) .. " sees the dead from their post" .. (loud and " and wakes the house" or ""))
    Base.tell(bid, "seen", rec)
    HN.tryOnce("watch.toYou", Watch.toYou, body, rec, base, "seen", loud)
    for id, r in pairs(Store.records()) do
        local b = id ~= rec.id and HN.RT.bodies[id] or nil
        if b ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then
            local ost = HN.RT.walkState(id)
            if loud then Goals.rouse(r, ost, now) end
            if loud or not ost.asleep and HN.dist2(x, y, b:getX(), b:getY()) <= Watch.TELL_R * Watch.TELL_R then Flee.remember(ost, now, zx, zy) end
        end
    end
end

local function strangers(body, rec, st, g, base, now, bid)
    if HN.Visit == nil or Store.houseCount("grpVisit") == 0 or g.cried ~= nil and now - g.cried < Watch.SAY_MS then return end
    if HN.tryOnce("watch.coming", HN.Visit.coming, body, base) ~= true then return end
    g.cried = now
    Talk.say(rec.id, body, Talk.wording("watchpeople", Talk.manner(rec, st)))
    HN.tryOnce("watch.noise", HN.Sound.make, body, rec, st, "shout", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
    HN.log(Store.fullName(rec) .. " sees people coming")
    Base.tell(bid, "people", rec)
    HN.tryOnce("watch.toYou", Watch.toYou, body, rec, base, "people", true)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and HN.RT.bodies[id] ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then
            Goals.rouse(r, HN.RT.walkState(id), now)
            Goals.news(id)
        end
    end
end

function Watch.own(body, rec, st, g, now)
    local p, bid, base = Watch.mine(rec)
    if p == nil then
        local o = Watch.relief(rec, g)
        if o == nil then return "has done their watch" end
        return relieve(body, rec, st, g, now, o)
    end
    if g.post ~= p then g.post, g.tries, g.there, g.leg = p, 0, nil, nil end
    if p.pts ~= nil then
        if g.leg == nil then
            local bestD = nil
            for i = 1, #p.pts do local d = HN.dist2(body:getX(), body:getY(), p.pts[i][1], p.pts[i][2]) if bestD == nil or d < bestD then g.leg, bestD = i, d end end
        end
        if g.there ~= nil and now - g.there >= Watch.STAY_MS then g.leg, g.there, g.lookAt = HN.mod(g.leg, #p.pts) + 1, nil, nil end
        local q = p.pts[g.leg] or p.pts[1]
        p = { x = q[1], y = q[2], z = p.z, pts = p.pts }
    end
    local x, y = body:getX(), body:getY()
    local d2 = HN.dist2(x, y, p.x + 0.5, p.y + 0.5)
    if d2 > Watch.AT * Watch.AT and not (g.there ~= nil and d2 <= 6.25) or math.floor(body:getZ()) ~= p.z then
        g.there = nil
        if rec.goalX ~= nil and rec.goalX == p.x and rec.goalY == p.y then return nil end
        if g.goAt ~= nil and now - g.goAt < 2500 then return nil end
        g.goAt, g.tries = now, (g.tries or 0) + 1
        if g.tries > 5 then
            rec.gNo = rec.gNo or {}
            rec.gNo.watch = Places.now() + 60
            return "can't get to their post"
        end
        Goals.go(body, rec, st, g, p.x, p.y, p.z)
        return nil
    end
    if g.there == nil then
        g.there, g.tries, g.lookN = now, 0, 0
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        if p.pts == nil or not g.told then HN.log(Store.fullName(rec) .. (p.pts ~= nil and " walks the round" or " stands watch")) g.told = true end
    end
    if g.lookAt == nil or now >= g.lookAt then
        g.lookAt, g.lookN = now + Watch.LOOK_MS, (g.lookN or 0) + 1
        local x1, y1, x2, y2 = Base.bounds(base)
        local dx, dy = p.x - (x1 + x2) / 2, p.y - (y1 + y2) / 2
        if dx * dx + dy * dy < 1 then dx, dy = 1, 0 end
        if p.f ~= nil and p.pts == nil then dx, dy = p.f == "E" and 1 or p.f == "W" and -1 or 0, p.f == "S" and 1 or p.f == "N" and -1 or 0 end
        local side = HN.mod(g.lookN, 4)
        if side == 1 then dx, dy = dx - dy, dy + dx elseif side == 3 then dx, dy = dx + dy, dy - dx end
        body:faceLocationF(x + dx * 10, y + dy * 10)
    end
    warn(body, rec, st, g, base, now, bid)
    strangers(body, rec, st, g, base, now, bid)
    return nil
end

Goals.add({
    name = "watch", kind = "watch", word = "watch", keep = 6,
    score = Watch.score, own = Watch.own,
    ownStop = function() end,
    setOut = function() return "goes on watch" end,
})

Larder.partsHook = function(rec)
    local id, base = Watch.base(rec)
    return id ~= nil and Base.parts(base, "store") or nil
end
local function which(l, h)
    if #l < 2 then return l[1] end
    local cur, other = nil, nil
    for i = 1, #l do
        local p = l[i]
        local obj = Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), "larder", nil)
        local c, room = nil, nil
        if obj ~= nil then c, room = Larder.container(obj) end
        local ok = c ~= nil and room >= Larder.ROOM and h.tight ~= p.x .. " " .. p.y .. " " .. p.z
        if h.box ~= nil and h.box.x == p.x and h.box.y == p.y and h.box.z == p.z then
            if ok then return p end
            cur = p
        elseif ok and other == nil then other = p end
    end
    return other or cur or l[1]
end
local box = Larder.boxHook
Larder.boxHook = function(rec, nowMin)
    local id, base = Watch.base(rec)
    local p = id ~= nil and which(Base.parts(base, "store"), rec.home) or nil
    if p == nil then return box ~= nil and box(rec, nowMin) or nil end
    local h = rec.home
    if h.box ~= nil and h.box.x == p.x and h.box.y == p.y and h.box.z == p.z then return h.box end
    local obj = Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), "larder", rec)
    if obj == nil then return nil end
    local sx, sy = Places.standBeside(p.x, p.y, p.z, h.x + 0.5, h.y + 0.5)
    if sx == nil then return nil end
    local o = h.box ~= nil and h.box.part and h.box or nil
    local m = o ~= nil and o.more or nil
    if m ~= nil and (m.x ~= p.x or m.y ~= p.y or m.z ~= p.z) then m = nil end
    return { x = p.x, y = p.y, z = p.z, sx = sx, sy = sy, food = m ~= nil and m.food or 0, at = m ~= nil and m.at or nil, w = Places.word(obj, "cupboard"), part = true, more = o ~= nil and { x = o.x, y = o.y, z = o.z, food = o.food, at = o.at } or nil }
end

local changed = Base.changed
Base.changed = function(id)
    if changed ~= nil then changed(id) end
    local base = Base.get(id)
    for rid, r in pairs(Store.records()) do
        if r.home ~= nil and (base ~= nil and base.b[r.home.b] ~= nil or r.home.box ~= nil and r.home.box.part) then
            if r.home.box ~= nil and r.home.box.part then r.home.box, r.home.noBox = nil, nil end
            if r.gNo ~= nil then r.gNo.watch = nil end
            Goals.news(rid)
        end
    end
end

return Watch
