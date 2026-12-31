local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Pack = require "HumanNature/HN_Pack"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Held = require "HumanNature/HN_Held"
local Yield = require "HumanNature/HN_Yield"

local Raid = {}
HN.Raid = Raid

Raid.ON = true
Raid.RALLY = 30
Raid.WAIT_MS = 30000
Raid.ANSWER_MS = 45000
Raid.PAY = 5
Raid.MUTE = { temper = 0.4, deep = 0.6, base = -26 }
Raid.HALF, Raid.LEAVE_DAY = 0.5, 1
Raid.LOOKS = 4
Raid.CARRIES = 3
Raid.STAND_MS = 60000
Raid.rallyHook = nil
Raid.goHook = nil
Raid.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function did(what, more) Raid.last = { what = what, more = more } end

Raid.BLOOD = { struck = true, saw = true, merciless = true, raid = true }
Raid.THEFT = { robbed = true, demand = true }
function Raid.reason(gid, side, why, now)
    for _, r in ipairs(Held.of(side)) do if r.grp == gid then return "rescue", r.first, r.id end end
    if why == "need" then return "need", nil end
    for _, q in ipairs(Group.reasons(gid, side, now)) do
        if q.v < 0 then
            local w = string.lower(tostring(q.r.what or ""))
            if string.find(w, "from their home", 1, true) ~= nil or string.find(w, "robbing", 1, true) ~= nil or Raid.THEFT[q.r.k] then return "theft", q.r.what end
            if Raid.BLOOD[q.r.k] then return "blood", q.r.what end
            return "grudge", q.r.what
        end
    end
    return "grudge", nil
end
local onRaid = War.onRaid
War.onRaid = function(gid, side, ids)
    local ok = onRaid(gid, side, ids)
    if ok then
        local v = Visit.from(gid)
        if v ~= nil and v.k == "raid" then
            v.d.why, v.d.what, v.d.id = Raid.reason(gid, side, v.d.why, Group.now())
            HN.tryOnce("raid.rope", Yield.packRope, Visit.members(v), Group.now())
            if HN.proof ~= nil then HN.proof("a raid on you sets out", Visit.members(v)[1], v.d.why .. (v.d.what ~= nil and ": " .. tostring(v.d.what) or "")) end
            HN.log(Group.name(gid) .. " come at you over " .. v.d.why .. (v.d.what ~= nil and " (" .. tostring(v.d.what) .. ")" or ""))
        end
    end
    return ok
end

function Raid.parts(v)
    local l = Visit.members(v)
    local says = Group.says(v.from).v
    local function best(score, skip)
        local b, bv = nil, nil
        for _, r in ipairs(l) do
            if r.vis.role == nil and not (skip ~= nil and skip(r)) then
                local s = score(r)
                if bv == nil or s > bv then b, bv = r, s end
            end
        end
        return b
    end
    for _, r in ipairs(l) do r.vis.role = nil end
    local sp = best(function(r) return says[r.id] or 0 end)
    if sp ~= nil then sp.vis.role = "speak" end
    v.look = nil
    if #l >= Raid.LOOKS then
        local r = best(function(q) return pe(q, "caution") - pe(q, "nerve") * 0.3 end)
        if r ~= nil then r.vis.role, v.look = "look", 1 end
    end
    if #l >= Raid.CARRIES then
        local r = best(function(q) return -Group.might(q) end)
        if r ~= nil then r.vis.role = "carry" end
    end
    for _, r in ipairs(l) do r.vis.role = r.vis.role or "fight" end
    if sp ~= nil then
        local out = { sp.id }
        for i = 1, #v.who do if v.who[i] ~= sp.id then out[#out + 1] = v.who[i] end end
        v.who = out
    end
end

Visit.inHook = function(body, rec, st, g, v, L, first, now)
    if v.k ~= "raid" or not Raid.ON then return false end
    if v.rallied then
        if rec.vis.role ~= "look" then return false end
        return Raid.lookout(body, rec, st, g, v, L, now)
    end
    local x, y = body:getX(), body:getY()
    if L.rx == nil then
        if HN.dist2(x, y, v.x, v.y) > 70 * 70 then return false end
        local dx, dy = x - v.x, y - v.y
        local d = math.max(1, math.sqrt(dx * dx + dy * dy))
        if d <= Raid.RALLY then L.rx, L.ry = math.floor(x), math.floor(y)
        else L.rx, L.ry = math.floor(v.x + dx / d * Raid.RALLY), math.floor(v.y + dy / d * Raid.RALLY) end
        if Raid.rallyHook ~= nil then
            local rx, ry = HN.tryOnce("raid.rally", Raid.rallyHook, v, L.rx, L.ry)
            if ry ~= nil then L.rx, L.ry = rx, ry end
        end
        local f = Body.freeNear(L.rx, L.ry, 0)
        if f ~= nil then L.rx, L.ry = f:getX(), f:getY() end
        v.rx, v.ry = L.rx, L.ry
    end
    local how = Visit.to(body, rec, st, g, L.rx, L.ry, 0, 3, now)
    if how == "way" then return true end
    if first then L.rallyAt = L.rallyAt or now end
    if not first then return true end
    local n, near = 0, 0
    for _, r in ipairs(Visit.members(v)) do
        local b = HN.RT.bodies[r.id]
        n = n + 1
        if b ~= nil and HN.dist2(b:getX(), b:getY(), L.rx, L.ry) <= 64 then near = near + 1 end
    end
    if near < n and now - L.rallyAt < Raid.WAIT_MS then return true end
    v.rallied = true
    Raid.parts(v)
    for _, r in ipairs(Visit.members(v)) do Goals.news(r.id) local s = HN.RT.walk[r.id] if s ~= nil and s.goal ~= nil then s.goal.sx, s.goal.best, s.goal.tries = nil, nil, 0 end end
    if Raid.goHook ~= nil then HN.tryOnce("raid.go", Raid.goHook, v) end
    did("rallied", near)
    HN.log(near .. " of " .. Group.name(v.from) .. " have gathered, and go in")
    return true
end
function Raid.lookout(body, rec, st, g, v, L, now)
    if v.rx ~= nil then Visit.to(body, rec, st, g, v.rx, v.ry, 0, 3, now) end
    if rec.goalX == nil then HN.tryOnce("raid.face", function() body:faceLocationF(v.x + 0.5, v.y + 0.5) end) end
    if not g.called and Goals.zombieNear(st, now, body:getX(), body:getY(), 14) then
        g.called = true
        Talk.say(rec.id, body, Talk.wording("groups.lookout", Talk.manner(rec, st)))
        HN.tryOnce("raid.call", HN.Sound.make, body, rec, st, "shout", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
    end
    local others = 0
    for _, r in ipairs(Visit.members(v)) do if r ~= rec and Health.overall(r) >= 25 then others = others + 1 end end
    if others == 0 then
        Group.note(v.from, Group.side(v.to), { k = "lost", v = -14, by = v.to, src = rec.id, what = "those who went to their place did not come back" }, Group.now())
        did("only one home", rec.id)
        Visit.leave(v, "lost")
    end
    return true
end
local function fit(r)
    local s = HN.RT.bodies[r.id] ~= nil and HN.RT.walkState(r.id) or nil
    return s ~= nil and s.down == nil and s.away == nil and r.gave == nil and r.held == nil and Health.overall(r) >= 25, s
end
function Raid.drive(v, L, now)
    if v.k ~= "raid" or not Raid.ON or v.leg ~= "in" and v.leg ~= "door" then return end
    local l = Visit.members(v)
    local ok1, s1 = false, nil
    if l[1] ~= nil then ok1, s1 = fit(l[1]) end
    local blows = false
    for _, r in ipairs(l) do
        local _, s = fit(r)
        if s ~= nil and (s.foe ~= nil and s.foe.who == v.to or s.feud ~= nil and s.feud.mode ~= "away" and Store.get(s.feud.w) ~= nil and Party.kin(Store.get(s.feud.w), v.to)
            or v.terms and (s.down ~= nil or s.away ~= nil)) then blows = true end
    end
    if not ok1 or s1.foe ~= nil or s1.feud ~= nil or l[1].vis.role == "look" then
        local new = nil
        for _, r in ipairs(l) do local f, s = fit(r) if new == nil and f and s.foe == nil and s.feud == nil and r.vis.role ~= "look" then new = r end end
        if new ~= nil and new ~= l[1] then
            local out = { new.id }
            for i = 1, #v.who do if v.who[i] ~= new.id then out[#out + 1] = v.who[i] end end
            v.who = out
            Goals.news(new.id)
        end
    end
    if L.fight ~= nil or HN.dist2(v.x, v.y, l[1] ~= nil and l[1].x or v.x, l[1] ~= nil and l[1].y or v.y) > 50 * 50 then return end
    if blows or v.leg == "door" and v.ans ~= nil and not v.terms and v.res == "refused" then
        if v.terms then Raid.talkOver(v) end
        L.terms = false
        if not v.rallied then v.rallied = true Raid.parts(v) end
        did("starts")
        Visit.attack(v, now)
    end
end
Visit.driveHook = Raid.drive
Visit.roleHook = function(body, rec, st, g, v, L, now)
    local role = rec.vis.role
    if role == "look" then return Raid.lookout(body, rec, st, g, v, L, now) end
    if role == "carry" and L.fight ~= nil and L.m ~= 0 then
        if st.feud ~= nil or st.foe ~= nil then return true end
        L.did, L.got = L.did or {}, L.got or {}
        if not L.did[rec.id] then
            if Visit.carry(v, body, rec, st, g, now) then
                L.did[rec.id] = true
                did("carried", g.got or 0)
            end
            L.got[rec.id] = g.got or 0
        end
        return true
    end
    return false
end

function Raid.mute(v, rec)
    if v.d.why ~= "blood" then return false end
    local M, worst = Raid.MUTE, 0
    for _, q in ipairs(Group.reasons(v.from, Group.side(v.to))) do worst = math.max(worst, -q.v) end
    return Group.over(v.from, "raid.mute", Group.side(v.to), (pe(rec, "temper") - 50) * M.temper + worst * M.deep + M.base, Group.now())
end
function Raid.talkOver(v)
    for _, r in ipairs(Visit.members(v)) do
        local s = HN.RT.walk[r.id]
        if s ~= nil then
            s.toYou = nil
            if s.talk ~= nil then Talk.finish(r.id, "you") end
        end
    end
    v.ans, v.res, v.terms = v.ans or "none", "refused", nil
end
Visit.termsHook = function(v, L, rec, now)
    if not Raid.ON or v.was ~= nil or not v.rallied then return false end
    if L.terms == nil then
        local p = Visit.youIn(v)
        local sp = Visit.members(v)[1]
        if p == nil or p:isAsleep() or HN.Lead ~= nil and HN.Lead.theirs(v.to) or sp == nil or Raid.mute(v, sp) then L.terms = false
        else
            L.terms, L.talkAt, v.terms = true, now, true
            did("terms", v.d.why)
        end
    end
    if L.terms ~= true then return false end
    if v.leg ~= "door" then return true end
    if v.said and L.saidAt == nil then L.saidAt, L.talkAt = now, now end
    local start = now - L.talkAt > Raid.ANSWER_MS + (v.said and 0 or 30000) or v.ans == nil and Visit.youIn(v) == nil
    for _, r in ipairs(Visit.members(v)) do
        local s = HN.RT.bodies[r.id] ~= nil and HN.RT.walkState(r.id) or nil
        if s ~= nil and (s.foe ~= nil or s.feud ~= nil or s.away ~= nil or s.down ~= nil) then start = true end
    end
    if v.ans == nil and start then
        Raid.talkOver(v)
        L.terms = false
        did("starts")
        return false
    end
    return true
end

Thread.facts["envoy.raid"] = function(c) local m = Parley.matter(c) return m ~= nil and m.k == "raid" end
local function over(k) return function(c) local m = Parley.matter(c) return m ~= nil and m.d.why == k end end
Thread.facts["raid.need"] = over("need")
Thread.facts["raid.blood"] = over("blood")
Thread.facts["raid.theft"] = over("theft")
Thread.facts["raid.rescue"] = over("rescue")
Thread.facts["raid.canpay"] = function(c) local m = Parley.matter(c) return m ~= nil and #Parley.goods(c.player, "food") >= Raid.PAY end
function Raid.inStore(v)
    return Raid.most(v, nil, Visit.shelves(Visit.yourStores(v.to), nil))
end
Raid.STORE = 3
Thread.facts["raid.store"] = function(c) return Raid.inStore({ to = c.who }) >= Raid.STORE end
Thread.facts["raid.held"] = function(c)
    local m = Parley.matter(c)
    if m == nil then return false end
    for _, r in ipairs(Held.of(m.to)) do if r.grp == m.from then return true end end
    return false
end
local function resIs(k) return function(c) local m = Parley.matter(c) return m ~= nil and m.res == k end end
Thread.facts["raid.settled"] = function(c) local m = Parley.matter(c) return m ~= nil and (m.res == "gave" or m.res == "back" or m.res == "store") end
Thread.facts["raid.cowed"] = resIs("cowed")
Thread.facts["raid.tied"] = resIs("tied")
Thread.slots["theirone"] = function(c) local m = Parley.matter(c) return m ~= nil and m.d.why == "rescue" and m.d.what or nil end

Parley.kinds.raid = function(m, word, c, now)
    local gid, side, p, rec = m.from, Group.side(m.to), c.player, c.rec
    local w = War.of(gid, side, true)
    local function settled(res)
        Group.note(gid, side, { k = "amends", v = War.SETTLED.gave, by = m.to, src = rec.id, what = "gave way when it came to it" }, now)
        w.step, w.at, w.raidAt = nil, now, now
        return res
    end
    if word == "pay" then
        if Parley.hand(p, m, rec, c.st, "food", Raid.PAY, now) > 0 then return settled("gave") end
    elseif word == "store" and Raid.inStore(m) >= Raid.STORE then
        local L = Visit.live[m.id]
        settled("store")
        m.leg, m.ans, m.res, m.terms = "loot", "store", "gave", nil
        if L ~= nil then L.lootAt, L.did, L.got = HN.now(), {}, {} end
        for _, r in ipairs(Visit.members(m)) do Goals.news(r.id) end
        return "store"
    elseif word == "giveback" then
        local n = 0
        for _, r in ipairs(Held.of(m.to)) do
            if r.grp == gid then
                Held.free(r, "back")
                n = n + 1
                if HN.RT.bodies[r.id] ~= nil then r.vis = { id = m.id, role = "carry" } m.who[#m.who + 1] = r.id end
            end
        end
        if n > 0 then return settled("back") end
    elseif word == "yield" then
        local how = Yield.decide(rec, m.to, now)
        if how == "tie" and (Yield.takeYou == nil or HN.tryOnce("raid.takeYou", Yield.takeYou, p, rec) ~= true) then how = "rob" end
        if how == "kill" then m.take = true return "refused" end
        settled("gave")
        m.leg, m.terms = "loot", nil
        local L = Visit.live[m.id]
        if L ~= nil then L.lootAt, L.did, L.got = HN.now(), {}, {} end
        if how == "tie" then return "tied" end
        Yield.robYou(p, rec, Yield.ROB_N)
        return "gave"
    elseif word == "threat" and Parley.cowed(m, rec, p, now) then
        Group.note(gid, side, { k = "threat", v = 0, f = Parley.FEAR, by = m.to, src = rec.id, what = "faced them down when they came for a fight", own = true }, now)
        War.addCost(gid, side, War.COST.lost, now)
        w.step, w.at, w.raidAt = nil, now, now
        return "cowed"
    end
    m.take = true
    return "refused"
end
Visit.POLITE.raid = nil

function Raid.most(v, c, all)
    local n, sum, l = 0, 0, {}
    local now = Group.now()
    for _, one in ipairs(all or { c }) do
        local items = one:getItems()
        for i = 0, items:size() - 1 do
            local e = Carry.read(items:get(i))
            if e ~= nil and Commons.kind(e) == "food" then
                local a = Commons.amount(e, "food", now)
                n, sum = n + 1, sum + a
                l[#l + 1] = a
            end
        end
    end
    local gid = Group.of(v.to)
    local heads = gid ~= nil and Group.size(gid) or 1
    local keep, most = heads * Pack.FOOD_DAY * Raid.LEAVE_DAY, 0
    for i = #l, 1, -1 do
        if most + 1 > n * Raid.HALF or sum - l[i] < keep then break end
        most, sum = most + 1, sum - l[i]
    end
    return most
end
Visit.mostHook = Raid.most

local ended = Yield.endHook
Yield.endHook = function(rec, how)
    if ended ~= nil then ended(rec, how) end
    local v = Visit.of(rec)
    if v ~= nil and v.k == "raid" and v.leg == "door" then v.gaveUp = how end
end
function Raid.fetch(v)
    local n = 0
    for _, r in ipairs(Held.of(v.to)) do
        if r.grp == v.from then
            r.arms = nil
            Held.free(r, "back")
            n = n + 1
            if HN.RT.bodies[r.id] ~= nil and v.leg ~= "out" then r.vis = { id = v.id, role = "carry" } v.who[#v.who + 1] = r.id end
        end
    end
    if n > 0 then did("fetched", n) HN.log(Group.name(v.from) .. " have back whom they came for") end
    return n
end
local absent = Visit.absent
Visit.absent = function(v, now)
    local raid = v.k == "raid"
    local out = absent(v, now)
    if raid and v.res == "won" then HN.tryOnce("raid.fetch", Raid.fetch, v) end
    return out
end
Visit.wonHook = function(v, L, as, house, p, now)
    HN.tryOnce("raid.fetch", Raid.fetch, v)
    local captor = nil
    for _, q in ipairs(as) do
        if captor == nil and q.st.down == nil and q.rec.gave == nil and Held.ropeOf(q.rec) ~= nil and Yield.keeps(q.rec, Group.side(v.to), Group.now()) > 0 then captor = q.rec end
    end
    if captor == nil then return end
    if v.gaveUp == nil and p ~= nil and Visit.youDown(p) and Yield.takeYou ~= nil then
        if HN.tryOnce("raid.takeYou", Yield.takeYou, p, captor) == true then did("took you") return end
    end
    for _, q in ipairs(house) do
        if q.rec.held == nil and (q.rec.gave ~= nil or q.st.down ~= nil) and Held.tieBy(q.rec, captor) then
            did("took", q.rec.id)
            HN.log(Store.fullName(captor) .. " takes " .. Store.fullName(q.rec) .. " along")
            local gid = Group.of(v.to)
            for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
                local r = Store.get(id)
                if r ~= nil and r.held == nil then Parley.sign(v.to, { k = "told", from = v.from, by = id, what = "taken", d = { id = q.rec.id }, at = Group.now() }) break end
            end
            return
        end
    end
end

Thread.slots["raidway"] = function() return nil end
Raid.alarm = {}
function Raid.warned(body, rec, key, vid, now)
    local v = Visit.all()[vid]
    if v == nil then return end
    Raid.alarm[key] = now + Raid.STAND_MS
    local x, y = nil, nil
    for _, id in ipairs(v.who) do local b = HN.RT.bodies[id] if b ~= nil and x == nil then x, y = b:getX(), b:getY() end end
    if x ~= nil then
        local way = getText(Thread.way(x - body:getX(), y - body:getY()))
        Talk.say(rec.id, body, Talk.wording("groups.comingfrom", Talk.manner(rec, HN.RT.walkState(rec.id))), { way })
    end
    for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and Party.kin(r, key) then Goals.news(id) end end
    local p = player()
    if p ~= nil and HN.Air ~= nil and HN.Lead ~= nil and HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) > Visit.R * Visit.R then
        local m = HN.tryOnce("raid.air", HN.Air.speak, rec, "groups.airraid", nil, { kind = "report" })
        did("called", m ~= nil and HN.Lead.heard(m) and "heard" or m ~= nil and "sent" or "no set")
    else did("called") end
end
local coming = Visit.coming
Visit.coming = function(body, base)
    local yes, vid = coming(body, base)
    if yes then
        for id, b in pairs(HN.RT.bodies) do
            if b == body then HN.tryOnce("raid.warned", Raid.warned, body, Store.get(id), base.who, vid, HN.now()) end
        end
    end
    return yes, vid
end
Goals.add({
    name = "standto", kind = "standto", word = "the door", keep = 4,
    score = function(rec, st)
        if st == nil or st.asleep or rec.held ~= nil or rec.gave ~= nil then return 0 end
        for key, till in pairs(Raid.alarm) do
            if HN.now() < till and Party.kin(rec, key) and not (rec.party ~= nil and rec.party.lost == nil) and Watch.mine(rec) == nil then return 57 end
        end
        return 0
    end,
    own = function(body, rec, st, g, now)
        local h = rec.home
        if h == nil then return "stands by" end
        local on = false
        for key, till in pairs(Raid.alarm) do if now >= till then Raid.alarm[key] = nil break elseif Party.kin(rec, key) then on = true end end
        if not on then return "goes back to what they were doing" end
        g.rec, g.paceSt, g.paceBody = rec, st, body
        if g.sx == nil then
            local sx, sy = Visit.spot({ x = h.x, y = h.y, z = h.z or 0 }, body:getX(), body:getY())
            g.sx, g.sy = math.floor((sx + h.x) / 2), math.floor((sy + h.y) / 2)
        end
        Held.to(body, rec, st, g, g.sx + 0.5, g.sy + 0.5, h.z or 0, 2.2, now, true)
        return nil
    end,
    ownStop = function(g) if g.paceBody ~= nil and g.pace ~= nil and g.pace ~= 0 and g.paceBody:getCurrentSquare() ~= nil then HN.tryOnce("raid.pace", Body.setPace, g.paceBody, 0) end g.pace = nil end,
    setOut = function() return "goes to stand by the door" end,
})
Events.OnGameStart.Add(function() Raid.alarm = {} end)

return Raid
