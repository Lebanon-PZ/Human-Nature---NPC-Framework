-- HN_Watch.lua (v0.3.10, bases-plan.md B2): what the people of a base do with its parts.
--
--   the food store   a cupboard you marked: those who live in the base put their spare food there and
--                    eat out of it, in place of a cupboard they chose themselves (Larder.boxHook).
--   guard posts      somebody stands at them, in turns.
--
-- Who stands watch (Watch.turn): the day has six turns of four hours. The people of the base take
-- them in order, a day later one further, so everybody gets the night sometimes. A third of them at
-- most is on watch at a time, and one always when there are three or more. One or two alone watch in
-- the evening and the first half of the night only: they have to sleep as well.
-- It is a goal like any other (HN_Goals): hunger, thirst, wounds and sleep come first, and whoever
-- goes with you is not on the list.
--
-- At the post they look out, away from the middle of the base, and to both sides. The dead they see
-- they tell the others about: those near by know then where it is, and it is said aloud.
--
-- For the session: g.lookAt, g.said. All numbers are Joe's to change.
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes): the people of the
-- base once. On watch once a second: a few compares.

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
Watch.AWAKE = 56             -- at night: over a drowsy one's bed (55), under a tired one's
Watch.SCORE = 27             -- over stocking up (26), under being hungry (30)
Watch.TURN_H = 4
Watch.SHARE = 3              -- one of so many
Watch.FEW = { 18, 2 }        -- one or two people: from this hour to that one only
Watch.HP = 55
Watch.LOOK_MS = 7000
Watch.SEE_R = 26             -- the dead this near are worth a word
Watch.TELL_R = 22            -- who is told
Watch.SAY_MS = 90000
Watch.AT = 1.2
Watch.STAY_MS = 5000        -- a patrol: so long at each spot

-- The base somebody lives in: id and base, or nil.
function Watch.base(rec)
    if rec.home == nil then return nil end
    local id, base = Base.house(rec.home.b, nil)
    if id == nil or not Base.theirs(rec, base) then return nil end
    return id, base
end
Watch.free = nil            -- (v0.3.33) fn(rec) -> false: not at this hour (HN_Zone)
-- Everybody who lives there and could stand watch, always in the same order.
function Watch.people(base)
    local out, own = {}, {}
    for _, p in ipairs(Watch.posts(base)) do if p.by ~= nil then own[p.by] = true end end
    for id, r in pairs(Store.records()) do
        if r.home ~= nil and base.b[r.home.b] ~= nil and r.party == nil and r.trek == nil and (r.pp == nil or r.pp.trip == nil) and not r.dead and Base.theirs(r, base) and Health.overall(r) >= Watch.HP and (Watch.free == nil or Watch.free(r)) and (own[id] or Watch.rank(r) ~= 0) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end
-- (v0.3.32) What there is to watch at: the posts, and the patrols.
function Watch.posts(base)
    local out = Base.parts(base, "post")
    for _, p in ipairs(Base.parts(base, "patrol")) do if #p.pts > 1 then out[#out + 1] = p end end
    return out
end
-- (v0.3.43) What place watching has in somebody's list (HN_Zone sets it): 0 never, to 4 last.
function Watch.rank(rec) return HN.Zone ~= nil and HN.Zone.rank(rec, "watch") or 3 end
-- Whose turn it can be: who does it often has two turns to everybody else's one; who does it last only when
-- there are not enough of the others to relieve each other.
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
-- Who has which post at this hour: { [id] = post }. day: a number that goes up by one a day.
function Watch.turn(posts, people, hour, day)
    -- (v0.3.32: whose work it is to stand guard (rec.job) has a post like one that was given a post)
    local guards, given, whose = {}, {}, {}
    for i = 1, #posts do if posts[i].by ~= nil then given[posts[i].by] = true end end
    for i = 1, #people do local r = Store.get(people[i]) if r ~= nil and r.job == "watch" and not given[people[i]] then guards[#guards + 1] = people[i] end end
    for i = 1, #posts do whose[i] = posts[i].by if whose[i] == nil and #guards > 0 then whose[i] = table.remove(guards, 1) end end
    local out, n = {}, #people
    if #posts == 0 or n == 0 then return out end
    -- (a post somebody was given is theirs: by day and by night, but for a turn in three, to sleep)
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
-- This one's post now, or nil.
function Watch.mine(rec)
    local id, base = Watch.base(rec)
    if id == nil then return nil end
    local posts = Watch.posts(base)
    if #posts == 0 then return nil end
    return Watch.turn(posts, Watch.people(base), HN.hourOfDay(), math.floor(Places.now() / 1440))[rec.id], id, base
end

-- Who is at a post, or on the way to it: { [id] = post }. (Whose turn it is and who is there are two things.)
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
    if Watch.mine(rec) == nil then return 0 end
    -- (their turn is their turn: a little tired they stand it out; really tired they go to bed)
    local h = HN.hourOfDay()
    return (h >= 21 or h < 8) and HN.Needs.level(rec, "fatigue") <= 1 and Watch.AWAKE or Watch.SCORE
end

-- The dead: those near by are told where.
local function warn(body, rec, st, g, base, now)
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
    HN.tryOnce("watch.noise", HN.Sound.make, body, rec, st, "whisper", now, x, y, math.floor(body:getZ()), false)
    HN.log(Store.fullName(rec) .. " sees the dead from their post")
    for id, r in pairs(Store.records()) do
        local b = id ~= rec.id and HN.RT.bodies[id] or nil
        if b ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil and not HN.RT.walkState(id).asleep and HN.dist2(x, y, b:getX(), b:getY()) <= Watch.TELL_R * Watch.TELL_R then Flee.remember(HN.RT.walkState(id), now, zx, zy) end
    end
end

-- (v0.3.13) People on their way here who mean no good: whoever lives here is called out.
local function strangers(body, rec, st, g, base, now)
    if HN.Visit == nil or Store.houseCount("grpVisit") == 0 or g.cried ~= nil and now - g.cried < Watch.SAY_MS then return end
    if HN.tryOnce("watch.coming", HN.Visit.coming, body, base) ~= true then return end
    g.cried = now
    Talk.say(rec.id, body, Talk.wording("watchpeople", Talk.manner(rec, st)))
    HN.tryOnce("watch.noise", HN.Sound.make, body, rec, st, "shout", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
    HN.log(Store.fullName(rec) .. " sees people coming")
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and HN.RT.bodies[id] ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then
            if HN.Needs.asleep(r) then HN.Needs.wake(r, HN.Needs.now()) end
            Goals.news(id)
        end
    end
end

-- Once a second while it is their goal. Words when it is over.
function Watch.own(body, rec, st, g, now)
    local p, _, base = Watch.mine(rec)
    if p == nil then return "has done their watch" end
    if g.post ~= p then g.post, g.tries, g.there, g.leg = p, 0, nil, nil end
    if p.pts ~= nil then -- (v0.3.32, a patrol: from spot to spot, a look round at each)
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
        -- (out of the base: ahead, to one side, ahead, to the other)
        local x1, y1, x2, y2 = Base.bounds(base)
        local dx, dy = p.x - (x1 + x2) / 2, p.y - (y1 + y2) / 2
        if dx * dx + dy * dy < 1 then dx, dy = 1, 0 end
        if p.f ~= nil and p.pts == nil then dx, dy = p.f == "E" and 1 or p.f == "W" and -1 or 0, p.f == "S" and 1 or p.f == "N" and -1 or 0 end -- (v0.3.48: a post that says which way)
        local side = HN.mod(g.lookN, 4)
        if side == 1 then dx, dy = dx - dy, dy + dx elseif side == 3 then dx, dy = dx + dy, dy - dx end
        body:faceLocationF(x + dx * 10, y + dy * 10)
    end
    warn(body, rec, st, g, base, now)
    strangers(body, rec, st, g, base, now)
    return nil
end

Goals.add({
    name = "watch", kind = "watch", word = "watch", keep = 6,
    score = Watch.score, own = Watch.own,
    ownStop = function() end,
    setOut = function() return "goes on watch" end,
})

-- The food store.
local box = Larder.boxHook
Larder.boxHook = function(rec, nowMin)
    local id, base = Watch.base(rec)
    local p = id ~= nil and Base.parts(base, "store")[1] or nil
    if p == nil then return box ~= nil and box(rec, nowMin) or nil end
    local h = rec.home
    if h.box ~= nil and h.box.x == p.x and h.box.y == p.y and h.box.z == p.z then return h.box end
    local obj = Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), "larder", rec)
    if obj == nil then return nil end -- (not loaded, or no longer there)
    local sx, sy = Places.standBeside(p.x, p.y, p.z, h.x + 0.5, h.y + 0.5)
    if sx == nil then return nil end
    return { x = p.x, y = p.y, z = p.z, sx = sx, sy = sy, food = 0, w = Places.word(obj, "cupboard"), part = true }
end

-- A part more or less: those who live there think again.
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
