local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Carry = require "HumanNature/HN_Carry"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Paper = require "HumanNature/HN_Paper"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local Feud = require "HumanNature/HN_Feud"
local Defend = require "HumanNature/HN_Defend"
local Larder = require "HumanNature/HN_Larder"
local Base = require "HumanNature/HN_Base"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local Barter = require "HumanNature/HN_Barter"
local War = require "HumanNature/HN_War"

local Visit = {}
HN.Visit = Visit

Visit.ON = true
Visit.AWAY = true
Visit.REACH = 600
Visit.HOME_R = 15
Visit.SAME = 12
Visit.THERE = 6
Visit.LEG = 38
Visit.TRIES = 5
Visit.SCORE = 58
Visit.LONG = 2 * 1440
Visit.WAIT = 60
Visit.R = 40
Visit.NEAR_YOU = 8
Visit.GATHER_MS = 25000
Visit.CALL_MS = 12000
Visit.CALL_R = 30
Visit.UP_MS = 30000
Visit.UPS = 3
Visit.NOTRY = { ["you can't answer now"] = true, ["something else came first"] = true }
Visit.STAY_MS = 150000
Visit.TALK_MS = 3500
Visit.NEAR = 2.4
Visit.FIGHT_MS = 120000
Visit.WON_MS = 10000
Visit.LOST = 3
Visit.GONE_MS = 20000
Visit.BAGS = 4
Visit.LOOT_MS = 45000
Visit.AGAIN = 2 * 1440
Visit.DEMAND = 3
Visit.POLITE = { ask = true, trade = true, gift = true, pay = true, warn = true, truce = true }
Visit.CARGO = { trade = true, gift = true, pay = true }
Visit.ASKS = { food = true, water = true, care = true, petrol = true }
Visit.TOLL = { food = true, water = true }
Visit.LINE = { ask = "groups.doorask", trade = "grouptrade", gift = "groups.doorgift", pay = "groups.doorpay", warn = "groups.doorwarn", truce = "grouppeace", demand = "groups.doordemand" }
Visit.doneHook = nil
Visit.paceHook = nil
Visit.testHome, Visit.testStore = nil, nil
Visit.driveHook = nil
Visit.inHook = nil
Visit.termsHook = nil
Visit.roleHook = nil
Visit.wonHook = nil
Visit.mostHook = nil
Visit.bagsHook = nil
Visit.takeHook = nil
Visit.STOP = 12
Visit.WORSE = 3
Visit.last = nil
Paper.WORD.visit = "luck"
local live = {}
Visit.live = live

local function all() return Store.houses("grpVisit") end
Visit.all = all
local function name(rec) return Store.fullName(rec) end
local function body_(id) local b = HN.RT.bodies[id] if b ~= nil and Body.isAlive(b) then return b end return nil end
local function say(rec, st, body, thought) HN.tryOnce("visit.say", Talk.say, rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end
local function nextId()
    local t = Store.houses("grpN")
    t.v = math.floor((t.v or 0) + 1)
    return "v" .. tostring(t.v)
end
local function now_(v) if live[v.id] == nil then live[v.id] = {} end return live[v.id] end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end

local function members(v)
    local out = {}
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil and r.vis ~= nil and r.vis.id == v.id then out[#out + 1] = r end
    end
    return out
end
Visit.members = members
local function down(q) return q.rec.gave ~= nil or q.rec.held ~= nil or q.st.down ~= nil or (q.st.feud ~= nil and q.st.feud.mode == "away") or q.st.away ~= nil or Health.overall(q.rec) < 25 end
local function outOfIt(q)
    local d = q.st.down
    if d ~= nil and d.how == "trip" then
        q.st.down = nil
        local other = down(q)
        q.st.down = d
        return other
    end
    return down(q)
end
local function able(v)
    local l = {}
    for _, r in ipairs(members(v)) do
        local b = body_(r.id)
        if b ~= nil then l[#l + 1] = { rec = r, body = b, st = HN.RT.walkState(r.id) } end
    end
    return l
end
function Visit.from(gid)
    if Store.houseCount("grpVisit") == 0 then return nil end
    local now = Group.now()
    for _, v in pairs(all()) do if v.from == gid and now - v.at <= Visit.LONG * 1.5 then return v end end
    return nil
end
function Visit.of(rec)
    if rec == nil or rec.vis == nil then return nil end
    local v = all()[rec.vis.id]
    if v == nil then return nil end
    local l = members(v)
    return v, l[1] == rec
end
local busy = Envoy.busy
Envoy.busy = function(gid) return busy(gid) or Visit.from(gid) end

function Visit.yourHome(key)
    if Visit.testHome ~= nil then return Visit.testHome end
    local gid = Group.of(key)
    local h = gid ~= nil and Group.home(gid) or nil
    if h ~= nil then return { x = h.x, y = h.y, z = h.z or 0, b = h.b } end
    local ids = Base.of(key)
    local base = ids[1] ~= nil and Base.get(ids[1]) or nil
    if base ~= nil and base.x ~= nil then return { x = base.x, y = base.y, z = 0, base = ids[1] } end
    for _, hh in pairs(Store.houses("hh")) do
        if hh.you ~= nil and hh.you[key] and hh.x ~= nil then return { x = hh.x, y = hh.y, z = hh.z or 0, b = hh.b } end
    end
    return nil
end
function Visit.yourStore(key)
    if Visit.testHome ~= nil then return Visit.testStore end
    local gid = Group.of(key)
    local h = gid ~= nil and Group.home(gid) or nil
    local ids = Base.of(key)
    for i = 1, #ids do
        local base = Base.get(ids[i])
        local part = base ~= nil and Base.parts(base, "store")[1] or nil
        if part ~= nil and (h == nil or Base.at(h.x, h.y) == ids[i]) then return { x = part.x, y = part.y, z = part.z or 0 } end
    end
    for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.home.box ~= nil and (h == nil or r.home.b == h.b) then return { x = r.home.box.x, y = r.home.box.y, z = r.home.box.z or 0 } end
    end
    return nil
end
function Visit.yourStores(key)
    local first = Visit.yourStore(key)
    local out = { first }
    if first == nil then return out end
    for _, id in ipairs(Base.of(key)) do
        local base = Base.get(id)
        if base ~= nil and Base.partAt(base, "store", first.x, first.y, first.z) ~= nil then
            for _, p in ipairs(Base.parts(base, "store")) do
                if p.x ~= first.x or p.y ~= first.y or (p.z or 0) ~= first.z then out[#out + 1] = { x = p.x, y = p.y, z = p.z or 0 } end
            end
        end
    end
    return out
end
function Visit.shelves(l, rec)
    local out = {}
    for i = 1, #l do
        local sq = getCell():getGridSquare(l[i].x, l[i].y, l[i].z or 0)
        local obj = sq ~= nil and Places.onSquare(sq, "larder", rec) or nil
        local c = obj ~= nil and Larder.container(obj) or nil
        if c ~= nil then out[#out + 1] = c end
    end
    return out
end
function Visit.memo(gid, key)
    local t = Store.houses("grpYouMemo")
    if t[key] == nil then t[key] = {} end
    if t[key][gid] == nil then t[key][gid] = {} end
    return t[key][gid]
end
local function samePlace(a, home)
    if a.b ~= nil and a.b == home.b or HN.dist2(a.x, a.y, home.x, home.y) <= Visit.SAME * Visit.SAME then return true end
    local id = Base.at(home.x, home.y)
    return id ~= nil and Base.at(a.x, a.y) == id
end
function Visit.knowsYou(gid, key)
    if Group.get(gid) == nil then return nil end
    local home = Visit.yourHome(key)
    if home == nil then return nil end
    local m = Visit.memo(gid, key)
    if m.yh ~= nil and samePlace(m.yh, home) then return home end
    return nil
end
function Visit.know(gid, key, home, now)
    if Group.get(gid) == nil or home == nil then return end
    Visit.memo(gid, key).yh = { x = home.x, y = home.y, z = home.z or 0, b = home.b, at = now or Group.now() }
end
Group.onChange(function(what, gid, other)
    for _, t in pairs(Store.houses("grpYouMemo")) do
        if what == "merged" and other ~= nil and t[other] ~= nil then
            if t[gid] == nil then t[gid] = t[other] end
            t[other] = nil
        elseif what == "gone" then t[gid] = nil end
    end
end)
function Visit.learnFrom(rec, x, y)
    local p = player()
    if not Visit.ON or p == nil or rec == nil or x == nil then return false end
    local key = Grudge.key(p)
    local home = Visit.yourHome(key)
    if home == nil or HN.dist2(x, y, home.x, home.y) > Visit.HOME_R * Visit.HOME_R and not samePlace({ x = x, y = y }, home) then return false end
    local new = rec.yh == nil or rec.yh.k ~= key or not samePlace(rec.yh, home)
    if new then
        rec.yh = { k = key, x = home.x, y = home.y, z = home.z or 0, b = home.b, at = Group.now() }
        HN.log(name(rec) .. " knows where you live now")
        if HN.proof ~= nil then HN.proof("learned where you live", rec) end
    end
    Visit.tellHome(rec, key, home)
    return new
end
function Visit.tellHome(rec, key, home)
    local gid = rec.grp
    if gid == nil or gid == Group.of(key) or Group.get(gid) == nil or not samePlace(rec.yh, home) or Visit.knowsYou(gid, key) ~= nil then return end
    local l = Group.members(gid)
    local told = #l <= 1
    for i = 1, #l do
        local o = l[i] ~= rec.id and Store.get(l[i]) or nil
        if o ~= nil and o.x ~= nil and rec.x ~= nil and HN.dist2(o.x, o.y, rec.x, rec.y) <= Group.NEAR * Group.NEAR then told = true end
    end
    if not told then return end
    Visit.know(gid, key, home)
    HN.log(Group.name(gid) .. " know where you live, from " .. name(rec))
    if HN.proof ~= nil then HN.proof("a group knows where you live", rec) end
end
Group.onHour(function()
    local p = player()
    if p == nil or not Visit.ON then return end
    local key = Grudge.key(p)
    local home = Visit.yourHome(key)
    if home == nil then return end
    for _, rec in pairs(Store.records()) do
        if rec.yh ~= nil and rec.grp ~= nil and rec.yh.k == key then Visit.tellHome(rec, key, home) end
    end
end)
function Visit.anyKnows(key)
    local home = Visit.yourHome(key)
    if home == nil then return nil end
    for gid, m in pairs(Store.houses("grpYouMemo")[key] or {}) do
        if m.yh ~= nil and Group.get(gid) ~= nil and gid ~= Group.of(key) and samePlace(m.yh, home) then return true end
    end
    return false
end
function Visit.learn()
    local p = player()
    if p == nil or not Visit.ON then return end
    local home = Visit.yourHome(Grudge.key(p))
    if home == nil or HN.dist2(p:getX(), p:getY(), home.x, home.y) > 90 * 90 then return end
    local now, yours = HN.now(), HN.tryOnce("visit.house", function() local _, b = Places.buildingOf(p:getCurrentSquare()) return b end)
    for id, body in pairs(HN.RT.bodies) do
        local st, r = HN.RT.walk[id], Store.get(id)
        if r ~= nil and st ~= nil and not st.asleep and (r.yh == nil or not samePlace(r.yh, home)) then
            if st.seesPlayer then Visit.learnFrom(r, p:getX(), p:getY())
            elseif st.seenAt ~= nil and st.seenX ~= nil and now - st.seenAt <= 60000 then Visit.learnFrom(r, st.seenX, st.seenY)
            elseif yours ~= nil then
                local _, b = Places.buildingOf(body:getCurrentSquare())
                if b == yours then Visit.learnFrom(r, p:getX(), p:getY()) end
            end
        end
    end
end

function Visit.free(rec)
    if rec.home == nil or rec.pp ~= nil or rec.vis ~= nil or rec.come ~= nil then return false end
    local b = body_(rec.id)
    if b == nil then return HN.RT.bodies[rec.id] == nil and not Needs.asleep(rec) and Paper.atHome(rec) end
    local st = HN.RT.walkState(rec.id)
    if st.asleep or st.feud ~= nil or st.foe ~= nil or st.down ~= nil or st.talk ~= nil then return false end
    return HN.dist2(b:getX(), b:getY(), rec.home.x, rec.home.y) <= 400
end
function Visit.pick(gid, n, key, now, hard, need)
    local side = Group.side(key)
    local says = Group.says(gid, now)
    local list = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and Visit.free(r) and Health.overall(r) >= Envoy.HP then
            local x = hard and (War.wouldGo(r, side, now, need or 0) + (hard == "demand" and 5 or 0) - War.GO) or Envoy.willing(r, side, now)
            if Group.over(gid, "visit.go|" .. r.id, side, x, now) then list[#list + 1] = { r = r, s = hard and Group.might(r) or (says.v[r.id] or 0) } end
        end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.r.id < b.r.id end)
    local most = math.min(n, #Group.members(gid) - 1)
    if hard then most = math.min(most, math.max(1, math.floor(#Group.members(gid) / 2))) end
    if most < 1 or #list == 0 then return nil end
    local out = {}
    for i = 1, math.min(most, #list) do out[i] = list[i].r end
    return out
end

function Visit.start(gid, kind, key, who, data, now)
    now = now or Group.now()
    local home, dest = Group.home(gid), Visit.yourHome(key)
    if home == nil then return nil, "home" end
    if dest == nil then return nil, "where" end
    if Envoy.busy(gid) ~= nil then return nil, "busy" end
    local d = math.sqrt(HN.dist2(home.x, home.y, dest.x, dest.y))
    if d > (HN.CarTrips ~= nil and HN.tryOnce("visit.reach", HN.CarTrips.reach, who, Visit.REACH) or Visit.REACH) then return nil, "far" end
    local v = { id = nextId(), k = kind, from = gid, to = key, who = {}, at = now, d = data or {}, leg = "in",
        x = dest.x, y = dest.y, z = dest.z or 0, hx = home.x, hy = home.y, hz = home.z or 0 }
    for i = 1, #who do
        local r = who[i]
        v.who[i] = r.id
        r.vis = { id = v.id }
        if body_(r.id) == nil then
            if Needs.asleep(r) then Needs.wake(r, Needs.now()) end
            r.pp = { k = "visit", til = now + Visit.LONG * 2 }
        else Goals.news(r.id) end
    end
    Store.markHouse("grpVisit", v.id, v)
    Visit.memo(gid, key).calledAt = now
    local names = {}
    for i = 1, #who do names[i] = name(who[i]) end
    HN.log(table.concat(names, " and ") .. " of " .. Group.name(gid) .. " set out for your place (" .. kind .. ", " .. HN.round(d) .. " tiles)")
    return v
end

function Visit.cargo(v)
    local out = {}
    for _, r in ipairs(members(v)) do
        Carry.best(r, function(x) if x.cg == v.id then out[#out + 1] = { e = x, rec = r } end return nil end)
    end
    return out
end
local function unmark(v)
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil then Carry.best(r, function(x) if x.cg == v.id then x.cg = nil end return nil end) end
    end
end

function Visit.plan(gid, now)
    local g = Group.get(gid)
    local i = g ~= nil and g.intent or nil
    if not Visit.ON or i == nil or g.hh == nil then return nil, "nothing" end
    local p = player()
    if p == nil then return nil, "you" end
    local key = Grudge.key(p)
    if i.to ~= key and i.to ~= Group.side(key) then return nil, "you" end
    if Visit.knowsYou(gid, key) == nil then return nil, "where" end
    local m = Visit.memo(gid, key)
    if m.calledAt ~= nil and now - m.calledAt < Visit.AGAIN then return nil, "again" end
    local hard = i.k == "demand" and "demand" or nil
    local data = {}
    for k2, x in pairs(i.d or {}) do data[k2] = x end
    data.kind = data.kind or "food"
    if i.k == "ask" and not Visit.ASKS[data.kind] then return nil, "kind" end
    if hard and not Visit.TOLL[data.kind] then data.kind = "food" end
    if not hard and i.k ~= "truce" and i.k ~= "warn" and #Envoy.pacts(gid, Group.side(key), "promise") > 0 then return nil, "promised" end
    local need = hard and data.why == "need" and Commons.short(gid, data.kind, now) or 0
    local who = Visit.pick(gid, hard and Visit.DEMAND or 1, key, now, hard, need)
    if who == nil then return nil, "nobody" end
    if hard and #who < 2 and Group.size(gid) >= 4 then return nil, "few" end
    local v, why = Visit.start(gid, i.k, key, who, data, now)
    if v == nil then return nil, why end
    if i.k == "truce" and Commons.short(gid, "food", now) < Envoy.ASK then
        local l = Envoy.loadUp(gid, "food", 1, who, now)
        for j = 1, #l do l[j].cg = v.id end
    end
    return v
end
local intend = Envoy.intend
Envoy.intend = function(gid, kind, side, data, now)
    local new = intend(gid, kind, side, data, now)
    if new then HN.tryOnce("visit.plan", Visit.plan, gid, now) end
    return new
end

function Visit.think(gid, g, now)
    if not Visit.ON or Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    local p = player()
    if p == nil then return nil end
    local key = Grudge.key(p)
    local side = Group.side(key)
    if side == gid then return nil end
    if g.intent ~= nil then
        return Visit.plan(gid, now) ~= nil and g.intent.k or nil
    end
    if Visit.knowsYou(gid, key) == nil then return nil end
    local m = Visit.memo(gid, key)
    if m.calledAt ~= nil and now - m.calledAt < Visit.AGAIN then return nil end
    for _, pc in ipairs(Envoy.pacts(gid, nil, "debt")) do
        if (pc.to == side or pc.to == key) and Commons.short(gid, pc.kind, now) < Envoy.SPARE then
            local who = Visit.pick(gid, 1, key, now)
            local v = who ~= nil and Visit.start(gid, "pay", key, who, { kind = pc.kind, pact = pc.id, owed = pc.v }, now) or nil
            if v ~= nil then
                local l = Envoy.loadUp(gid, pc.kind, pc.v, who, now)
                for j = 1, #l do l[j].cg = v.id end
                if #l > 0 then return "pay" end
                Visit.over(v, "nothing")
            end
        end
    end
    local s0 = Group.standing(gid, side, now)
    local voice = Store.get(Group.voice(gid, now) or "")
    if (s0.word == "afraid" or (s0.word == "odds" and voice ~= nil and HN.Traits.personality(voice, "kindness") >= 60)) and Commons.short(gid, "food", now) < Envoy.SPARE
        and (m.giftAt == nil or now - m.giftAt >= Envoy.ASK_AGAIN) then
        local who = Visit.pick(gid, 1, key, now)
        local v = who ~= nil and Visit.start(gid, "gift", key, who, { kind = "food" }, now) or nil
        if v ~= nil then
            m.giftAt = now
            local l = Envoy.loadUp(gid, "food", 2, who, now)
            for j = 1, #l do l[j].cg = v.id end
            if #l > 0 then return "gift" end
            Visit.over(v, "nothing")
        end
    end
    local have, want = Barter.wares(gid, now)
    if have ~= nil and Visit.ASKS[want] and #Envoy.pacts(gid, side, "promise") == 0 and not Barter.shut(gid, side, now) and (m.tried == nil or now - m.tried >= Barter.AGAIN) then
        local s = Group.standing(gid, side, now)
        if s.word == "friends" or s.word == "good" or s.word == "nothing" then
            local n, h = 2, Visit.yourHome(key)
            if HN.CarTrips ~= nil and h ~= nil then n = HN.tryOnce("visit.crew", HN.CarTrips.crew, gid, 2, "trade", 8, h.x, h.y, now) or 2 end
            local who = Visit.pick(gid, n, key, now)
            local v = who ~= nil and Visit.start(gid, "trade", key, who, { kind = have, want = want }, now) or nil
            if v ~= nil then
                m.tried = now
                local l = Envoy.loadUp(gid, have, 99, who, now)
                for j = 1, #l do l[j].cg = v.id end
                return "trade"
            end
        end
    end
    return nil
end
Envoy.thinkers[#Envoy.thinkers + 1] = Visit.think

War.onRaid = function(gid, side, ids)
    if not Visit.ON then return false end
    local p = player()
    if p == nil then return false end
    local key = Grudge.key(p)
    if Visit.knowsYou(gid, key) == nil then return false end
    local now = Group.now()
    local w = War.of(gid, side)
    local who = Visit.pick(gid, War.MOST, key, now, "raid", 0)
    if who == nil then return false end
    local v = Visit.start(gid, "raid", key, who, { kind = w ~= nil and w.kind or "food", why = w ~= nil and w.why or "grudge" }, now)
    return v ~= nil
end

function Visit.over(v, res)
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil and r.vis ~= nil and r.vis.id == v.id then
            r.vis, r.trunk = nil, nil
            if r.pp ~= nil and r.pp.k == "visit" then r.pp = nil end
            Goals.news(r.id)
        end
    end
    unmark(v)
    Store.markHouse("grpVisit", v.id, nil)
    live[v.id] = nil
    Visit.last = { id = v.id, k = v.k, from = v.from, res = res or v.res }
    HN.log("The visit of " .. Group.name(v.from) .. " is over (" .. v.k .. ": " .. tostring(res or v.res) .. ")")
    if Visit.doneHook ~= nil then HN.tryOnce("visit.done", Visit.doneHook, v, res or v.res) end
end
local function leave(v, res)
    if v.leg == "out" then return end
    v.leg, v.res = "out", res or v.res
    live[v.id] = nil
    HN.log("They go home: " .. tostring(v.res))
    for _, r in ipairs(members(v)) do
        r.vis.fx, r.vis.fy, r.vis.t = nil, nil, nil
        Goals.news(r.id)
    end
end
Visit.leave = leave
local peace = Envoy.onTruce
Envoy.onTruce = function(a, b, now)
    if peace ~= nil then peace(a, b, now) end
    for _, v in pairs(all()) do
        local side = Group.side(v.to)
        if (v.k == "raid" or v.k == "demand") and v.leg == "in" and (v.from == a and (b == side or b == v.to) or v.from == b and (a == side or a == v.to)) then leave(v, "truce") end
    end
end
Visit.to = nil

local function ground(x, y) return HN.RT.edgeDist(x, y) >= HN.RT.EDGE_BUILD and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil end

local function walkPaper(v, rec, nowMin)
    local c = rec.vis
    if rec.pp == nil or rec.pp.k ~= "visit" then rec.pp = { k = "visit", til = nowMin + Visit.LONG * 2 } end
    local tx, ty, tz = v.x, v.y, v.z
    if v.leg == "out" then
        local h = rec.home
        tx, ty, tz = v.hx, v.hy, v.hz
        if h ~= nil then tx, ty, tz = h.x, h.y, h.z or 0 end
    end
    local dt = nowMin - (c.t or nowMin)
    c.t = nowMin
    c.fx, c.fy = c.fx or rec.x, c.fy or rec.y
    local dx, dy = tx - c.fx, ty - c.fy
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= (v.leg == "out" and Visit.THERE or Visit.STOP) then
        if v.leg == "out" then Store.setPos(rec, tx, ty, tz) end
        return "there"
    end
    if Needs.level(rec, "hunger") >= Visit.WORSE or Needs.level(rec, "thirst") >= Visit.WORSE then
        HN.tryOnce("visit.eat", function() Paper.drink(rec, nowMin) Paper.eat(rec, nowMin) end)
    end
    if dt <= 0 then return nil end
    local step = math.min(d, dt / math.max(0.0001, Paper.walkMinutes(1)))
    if Visit.paceHook ~= nil then step = math.min(d, step * (HN.tryOnce("visit.pace", Visit.paceHook, v, rec, step, d, nowMin) or 1)) end
    c.fx, c.fy = c.fx + dx / d * step, c.fy + dy / d * step
    local x, y, z = c.fx, c.fy, 0
    if ground(x, y) then
        local sq = Body.findFreeSquare(math.floor(x), math.floor(y), 0, 0, 4)
        if sq == nil then return nil end
        x, y, z = sq:getX(), sq:getY(), sq:getZ()
        c.fx, c.fy = x, y
    end
    Store.setPos(rec, x, y, z)
    return nil
end

local function yoursAtHome(v)
    local out = {}
    local gid = Group.of(v.to)
    for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
        local r = Store.get(id)
        if r ~= nil and Envoy.atHome(r) and HN.dist2(r.x, r.y, v.x, v.y) <= 900 then out[#out + 1] = r end
    end
    return out
end

local function leaveNote(v, rec, x, y, z, at)
    local polite = Visit.POLITE[v.k]
    if HN.Parley == nil or not polite and v.k ~= "demand" then return end
    if not polite and HN.proof ~= nil then HN.proof("armed people found nobody at your home", rec, "why: " .. tostring((v.d or {}).why) .. ", after " .. tostring((v.d or {}).kind)) end
    HN.Parley.sign(v.to, { k = polite and "note" or "armed", from = v.from, by = rec.id, what = v.k, d = v.d, x = math.floor(x), y = math.floor(y), z = math.floor(z or 0), at = at })
end

function Visit.absent(v, now)
    local P = HN.Parley
    if v.ans ~= nil and v.k ~= "raid" then return leave(v, v.res or "said") end
    local who, hosts = members(v), yoursAtHome(v)
    Visit.know(v.from, v.to, { x = v.x, y = v.y, z = v.z }, now)
    if v.k == "raid" then
        if not Visit.AWAY then return leave(v, "nobody") end
        local mine = Group.of(v.to)
        local won, hurt = true, 0
        if #hosts > 0 then
            local res = War.fight(who, hosts, true, Group.voice(v.from, now), mine ~= nil and Group.voice(mine, now) or hosts[1].id, now)
            won, hurt = res.won == "att", res.hurtD
            War.addCost(v.from, Group.side(v.to), War.COST.wound * res.hurtA + (won and 0 or War.COST.lost), now)
        end
        local n = 0
        if won then for _, r in ipairs(who) do if Health.overall(r) >= 50 then n = n + Visit.BAGS end end end
        local sign = { k = "raid", from = v.from, by = hosts[1] ~= nil and hosts[1].id or nil, owe = n, who = v.who, hurt = hurt, won = won, at = now }
        if P ~= nil then P.sign(v.to, sign) end
        if P ~= nil and HN.Lead ~= nil and #hosts > 0 then HN.tryOnce("lead.raided", HN.Lead.raided, v, hosts, won, sign, now) end
        if won then Group.note(v.from, Group.side(v.to), { k = "settled", v = War.SETTLED.won, src = who[1].id, what = "took what they felt they were owed" }, now) end
        HN.log(Group.name(v.from) .. " raid your place while you are away: " .. (won and "they go through the food store" or "your people beat them off"))
        return leave(v, won and "won" or "lost")
    end
    if #hosts > 0 then
        local res, host = nil, nil
        if P ~= nil and HN.Lead ~= nil then res, host = HN.tryOnce("lead.door", HN.Lead.door, v, hosts, now, true) end
        if res == nil and P ~= nil then P.sign(v.to, { k = "told", from = v.from, by = hosts[1].id, what = v.k, d = v.d, at = now }) end
        HN.log(name(host or hosts[1]) .. " hears out " .. Group.name(v.from) .. " at your door while you are away (" .. v.k .. ": " .. tostring(res or "heard") .. ")")
        return leave(v, res or "heard")
    end
    leaveNote(v, who[1], v.x, v.y, v.z, now)
    HN.log(Group.name(v.from) .. " find nobody at your place (" .. v.k .. ")")
    leave(v, "nobody")
end

local function lootSign(v, owe, took)
    if HN.Parley == nil then return end
    for _, s in ipairs(HN.Parley.signs(v.to)) do
        if s.k == "raid" and s.vid == v.id then
            s.owe, s.took = (s.owe or 0) + owe, (s.took or 0) + took
            return
        end
    end
    HN.Parley.sign(v.to, { k = "raid", vid = v.id, from = v.from, owe = owe, took = took, who = v.who, at = Group.now() })
end
local function one(v, nowMin, now)
    local l = members(v)
    if #l == 0 or Group.get(v.from) == nil then return Visit.over(v, "lost") end
    if nowMin - v.at > Visit.LONG then return Visit.over(v, "too long") end
    local bodies, home, atDoor = 0, 0, 0
    for _, r in ipairs(l) do
        if HN.RT.bodies[r.id] ~= nil then
            bodies = bodies + 1
            r.vis.t, r.vis.fx, r.vis.fy = nil, nil, nil
        elseif v.leg == "door" or v.leg == "loot" then
            atDoor = atDoor + 1
        else
            local how = walkPaper(v, r, nowMin)
            if how == "there" then if v.leg == "out" then home = home + 1 else atDoor = atDoor + 1 end end
        end
    end
    if v.leg == "out" then
        if home == #l then
            for _, r in ipairs(l) do Store.setPos(r, (r.home or {}).x or v.hx, (r.home or {}).y or v.hy, (r.home or {}).z or v.hz) end
            Visit.over(v, v.res)
        end
        return
    end
    if bodies > 0 then
        v.waitAt = nil
        if Visit.driveHook ~= nil then HN.tryOnce("visit.drive", Visit.driveHook, v, now_(v), now) end
        if all()[v.id] == nil then return end
        local L = live[v.id]
        if v.leg == "door" and L ~= nil and L.fight ~= nil then HN.tryOnce("visit.watch", Visit.watch, v, L, now) end
        if v.leg == "loot" then HN.tryOnce("visit.looted", Visit.looted, v, now) end
        return
    end
    if atDoor == 0 then return end
    if v.leg == "loot" then
        local n = 0
        for _, r in ipairs(l) do if Health.overall(r) >= 50 then n = n + Visit.BAGS end end
        if v.most ~= nil then n = math.min(n, math.max(0, v.most - (v.taken or 0))) end
        lootSign(v, n, (v.unseen or v.res == "empty") and v.taken or 0)
        return leave(v, v.res or "won")
    end
    if v.leg == "door" then
        if v.k == "raid" then v.said, v.ans, v.res, v.terms, v.take = nil, nil, nil, nil, nil end
        if v.said then return leave(v, v.res or "said") end
        v.leg, v.waitAt = "in", nil
        live[v.id] = nil
        for _, r in ipairs(l) do r.vis.fx, r.vis.fy, r.vis.t = nil, nil, nil end
        return
    end
    v.waitAt = v.waitAt or nowMin
    if nowMin - v.waitAt >= Visit.WAIT then Visit.absent(v, nowMin) end
end
Visit.one = one

function Visit.step(now)
    if Store.houseCount("grpVisit") == 0 then return end
    local nowMin = Group.now()
    local ids = {}
    for id in pairs(all()) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local v = all()[id]
        if v ~= nil then HN.tryOnce("visit.one", one, v, nowMin, now) end
    end
    for id in pairs(live) do if all()[id] == nil then live[id] = nil break end end
end

local function to(body, rec, st, g, tx, ty, tz, r, now)
    local x, y = body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    if d <= r and (math.floor(body:getZ()) == tz or d > 3) then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        g.tries, g.best, g.goAt = 0, nil, nil
        return "there"
    end
    if rec.goalX ~= nil or (g.goAt ~= nil and now - g.goAt < 2500) then return "way" end
    g.goAt = now
    if g.best ~= nil and d > g.best - 2 then
        g.tries = (g.tries or 0) + 1
        if g.tries > Visit.TRIES then g.tries, g.best = 0, nil return "no" end
    else g.tries = 0 end
    g.best = math.min(g.best or d, d)
    local sq = nil
    if d <= Visit.LEG then sq = Body.findFreeSquare(tx, ty, tz, 0, 2) end
    local leg = Visit.LEG
    while sq == nil and leg >= 4 do
        if leg < d then sq = Body.findFreeSquare(math.floor(x + (tx - x) / d * leg), math.floor(y + (ty - y) / d * leg), 0, 0, leg > 12 and 5 or 2) end
        leg = leg - 7
    end
    if sq ~= nil and Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ()) == true and d <= r + 2 then return "there" end
    return "way"
end

Visit.to = to

function Visit.spot(v, x, y)
    local x1, y1, x2, y2 = v.x, v.y, v.x, v.y
    local sq0 = getCell():getGridSquare(v.x, v.y, v.z)
    local def = sq0 ~= nil and Places.buildingOf(sq0) or nil
    if def ~= nil then x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2() end
    local mx, my = math.floor((x1 + x2) / 2), math.floor((y1 + y2) / 2)
    local best, bestD = nil, nil
    for _, q in ipairs({ { mx, y1 - 3 }, { mx, y2 + 2 }, { x1 - 3, my }, { x2 + 2, my } }) do
        local sq = getCell():getGridSquare(q[1], q[2], 0)
        local f = sq ~= nil and Body.freeNear(q[1], q[2], 0) or nil
        if f ~= nil and f:getRoom() == nil then
            local d = HN.dist2(x, y, f:getX(), f:getY())
            if bestD == nil or d < bestD then best, bestD = f, d end
        end
    end
    if best == nil then return v.x, v.y end
    return best:getX(), best:getY()
end

local function youIn(v)
    local p = player()
    if p == nil or Grudge.key(p) ~= v.to then return nil end
    if HN.dist2(p:getX(), p:getY(), v.x, v.y) > Visit.R * Visit.R then return nil end
    return p
end
Visit.youIn = youIn
local function yours(v, x, y, r)
    local l = {}
    for id, b in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.vis == nil and rec.ride == nil and Body.isAlive(b) and Party.kin(rec, v.to) and HN.dist2(b:getX(), b:getY(), x, y) <= r * r then
            l[#l + 1] = { rec = rec, body = b, st = HN.RT.walkState(id) }
        end
    end
    table.sort(l, function(a, b) return a.rec.id < b.rec.id end)
    return l
end
Visit.yours = yours
local function nearest(l, x, y, awake)
    local best, bestD = nil, nil
    for i = 1, #l do
        local q = l[i]
        if not down(q) and not (awake and (q.st.asleep or q.st.talk ~= nil or q.st.feud ~= nil)) then
            local d = HN.dist2(x, y, q.body:getX(), q.body:getY())
            if bestD == nil or d < bestD then best, bestD = q, d end
        end
    end
    return best, bestD
end

local function inOf(l)
    local out = {}
    for i = 1, #l do
        local st = l[i].st
        if not down(l[i]) and not st.asleep and st.talk == nil and st.feud == nil and st.foe == nil then out[#out + 1] = l[i].rec end
    end
    return out
end

function Visit.note(x, y, z, text)
    local sq = getCell():getGridSquare(x, y, z or 0)
    if sq == nil then return false end
    local it = sq:AddWorldInventoryItem("Base.Note", 0.5, 0.5, 0)
    if it == nil then return false end
    it:setName(text)
    it:setCustomName(true)
    return true
end

local function door(v, L, body, rec, st, g, now)
    local P = HN.Parley
    local hard = v.k == "demand"
    if L.up ~= nil and st.toYou == nil and st.talk == nil then
        L.up = nil
        local w = HN.WalkUp ~= nil and HN.WalkUp.last or nil
        if w ~= nil and w.id == rec.id and Visit.NOTRY[w.how] and now - (L.at or now) <= Visit.STAY_MS then L.ups, L.upAt = math.max(0, (L.ups or 1) - 1), now - Visit.UP_MS + 5000 end
    end
    if v.k == "raid" and not v.terms then return end
    if v.ans ~= nil and v.loot ~= nil then
        v.leg, v.res, L.lootAt, L.looted, L.did, L.got = "loot", "gave", now, 0, nil, nil
        for _, r in ipairs(members(v)) do Goals.news(r.id) end
        return
    end
    if v.ans ~= nil then
        if Visit.takeHook ~= nil and Visit.takeHook(v) then return Visit.attack(v, now) end
        return leave(v, v.res or "said")
    end
    if v.said and (v.k ~= "demand" and not v.terms or (L.ups or 0) >= Visit.UPS) then
        if P ~= nil then HN.tryOnce("parley.unanswered", P.unanswered, v, rec, now) end
        if L.fight ~= nil then return end
        if v.k == "raid" then return end
        return leave(v, v.res or "said")
    end
    local p = youIn(v)
    local LD = P ~= nil and HN.Lead or nil
    if p ~= nil and LD ~= nil and LD.theirs(v.to) then p = nil end
    local x, y = body:getX(), body:getY()
    if p ~= nil and p:isAsleep() then
        if L.callAt == nil or now - L.callAt > Visit.CALL_MS then
            L.callAt = now
            say(rec, st, body, "groupcall")
            if HN.dist2(x, y, p:getX(), p:getY()) <= Visit.CALL_R * Visit.CALL_R then HN.tryOnce("visit.wake", function() p:forceAwake() end) end
        end
        return
    end
    if p ~= nil then
        local cant = p:getVehicle() ~= nil or HN.speed > 1
        if v.k ~= "raid" and (L.callAt == nil or cant and now - L.callAt > Visit.CALL_MS) then
            L.callAt = now
            say(rec, st, body, "groupcall")
        end
        if cant and v.k ~= "raid" and (L.ups or 0) < Visit.UPS then
            if now - (L.at or now) <= Visit.STAY_MS then return end
            L.ups = Visit.UPS
        end
        if st.toYou ~= nil then return end
        if (L.ups or 0) >= Visit.UPS then
            if Visit.POLITE[v.k] and not v.said then
                leaveNote(v, rec, x, y, body:getZ(), Group.now())
                return leave(v, "no answer")
            end
            if P ~= nil then HN.tryOnce("parley.unanswered", P.unanswered, v, rec, now) end
            if v.k == "raid" and v.terms then return Visit.attack(v, now) end
            if v.k == "raid" then return end
            return leave(v, v.res or "no answer")
        end
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        if HN.dist2(x, y, p:getX(), p:getY()) > Visit.NEAR_YOU * Visit.NEAR_YOU then
            if to(body, rec, st, g, px, py, pz, Visit.NEAR_YOU - 1, now) == "no" then L.ups = (L.ups or 0) + 1 end
            return
        end
        if L.upAt ~= nil and now - L.upAt < Visit.UP_MS then return end
        L.upAt, L.up, L.ups = now, true, (L.ups or 0) + 1
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        st.toYou = { thread = "groups." .. v.k, at = now, player = p }
        if HN.WalkUp ~= nil then HN.WalkUp.last = { id = rec.id, thread = "groups." .. v.k, how = "comes" } end
        HN.log(name(rec) .. " of " .. Group.name(v.from) .. " has come to see you (" .. v.k .. ")")
        return
    end
    local all2 = yours(v, v.x, v.y, Visit.CALL_R)
    local o = nil
    for i = 1, #all2 do if all2[i].rec.id == L.host and not down(all2[i]) then o = all2[i] end end
    if o == nil then
        L.host = nil
        if now - L.at > Visit.STAY_MS then
            leaveNote(v, rec, x, y, body:getZ(), Group.now())
            return leave(v, "nobody")
        end
        if L.callAt ~= nil and now - L.callAt < Visit.CALL_MS then return end
        L.callAt = now
        say(rec, st, body, "groupcall")
        o = nearest(all2, x, y, true)
        local may = LD ~= nil and LD.host(v.to, inOf(all2), Group.now()) or nil
        for i = 1, #all2 do if may ~= nil and all2[i].rec == may then o = all2[i] end end
        if o ~= nil then
            L.host, L.hostAt, L.line = o.rec.id, now, 0
            Goals.news(o.rec.id)
        end
        return
    end
    if HN.dist2(x, y, o.body:getX(), o.body:getY()) > Visit.NEAR * Visit.NEAR then
        if now - L.hostAt > Visit.STAY_MS then L.host = nil end
        return
    end
    if L.line == 0 then
        HN.tryOnce("visit.face", function() body:faceLocationF(o.body:getX(), o.body:getY()) o.body:faceLocationF(x, y) end)
        say(rec, st, body, Visit.LINE[v.k] or "groupcall")
        L.line, L.lineAt = 1, now
        return
    end
    if now - L.lineAt < Visit.TALK_MS then return end
    if L.line == 1 then
        local res = nil
        if LD ~= nil then
            local ins = inOf(all2)
            if LD.host(v.to, ins, Group.now()) == o.rec then res = HN.tryOnce("lead.door", LD.door, v, ins, Group.now(), youIn(v) == nil) end
        end
        if res ~= nil then
            say(o.rec, o.st, o.body, LD.SAID[res] or "groups.doortell")
            L.res = res
        else
            say(o.rec, o.st, o.body, hard and "groups.doornotmine" or "groups.doortell")
            if P ~= nil then P.sign(v.to, { k = "told", from = v.from, by = o.rec.id, what = v.k, d = v.d, at = Group.now() }) end
        end
        L.line, L.lineAt = 2, now
        return
    end
    leave(v, L.res or "heard")
end

local function youDown(p)
    local down = false
    pcall(function() down = p:isOnFloor() or p:isKnockedDown() end)
    return down == true
end
Visit.youDown = youDown
local function atYou(q, p, now)
    if q.st.foe ~= nil then return end
    if q.st.goal ~= nil then
        q.st.goal.paused = true
        Goals.stopUse(q.st.goal)
    end
    q.st.warn, q.st.away = nil, nil
    q.st.foe = { who = Grudge.key(p), at = now, hostile = true, armed = true, raid = true }
    if Defend.startHook ~= nil then HN.tryOnce("visit.foe", Defend.startHook, q.rec.id) end
    HN.log(name(q.rec) .. " comes at you: a raid on your place")
end
local function goFor(v, q, house, now, began)
    if q.rec.vis ~= nil and (q.rec.vis.role == "carry" or q.rec.vis.role == "look") then return end
    local t, d2 = nearest(house, q.body:getX(), q.body:getY(), false)
    local p = youIn(v)
    if p ~= nil and youDown(p) then p = nil end
    local dy = p ~= nil and HN.dist2(q.body:getX(), q.body:getY(), p:getX(), p:getY()) or nil
    if p ~= nil and (t == nil or dy < d2) then return atYou(q, p, now) end
    if t ~= nil then HN.tryOnce("visit.fight", Feud.fightOn, q.body, q.rec, q.st, t.rec.id, "a raid on their house", now, { hostile = true, began = began, kind = "raid" }) end
end

function Visit.attack(v, now)
    local L = now_(v)
    local as = able(v)
    if #as == 0 or L.fight ~= nil then return end
    local house = yours(v, v.x, v.y, Visit.R)
    local p = youIn(v)
    v.was = v.k ~= "raid" and v.k or v.was or "raid"
    v.k, v.leg, v.terms = "raid", "door", nil
    L.fight, L.n, L.m, L.you = now, #as, #house + (p ~= nil and 1 or 0), p ~= nil
    L.awayAt = nil
    say(as[1].rec, as[1].st, as[1].body, "groupraid")
    if p ~= nil and p:isAsleep() then HN.tryOnce("visit.wake", function() p:forceAwake() end) end
    if L.m == 0 then return end
    for i = 1, #as do
        if not down(as[i]) then HN.tryOnce("visit.goFor", goFor, v, as[i], house, now, i == 1) end
    end
    local w = War.of(v.from, Group.side(v.to), true)
    w.n = (w.n or 0) + 1
end

function Visit.carry(v, body, rec, st, g, now)
    g.got = g.got or 0
    return Visit.lootStep(v, body, rec, st, g, now)
end
function Visit.watch(v, L, now)
    if v.leg ~= "door" then return end
    local as, house = able(v), yours(v, v.x, v.y, Visit.R)
    local p = youIn(v)
    if p ~= nil then L.you = true end
    local a, b = (L.n or #as) - #as, 0
    for i = 1, #as do if outOfIt(as[i]) then a = a + 1 end end
    local up = 0
    for i = 1, #house do if down(house[i]) then b = b + 1 else up = up + 1 end end
    local youUp = false
    if L.you then
        if p == nil then
            L.awayAt = L.awayAt or now
            if now - L.awayAt < Visit.GONE_MS then youUp = true else b = b + 1 end
        else
            L.awayAt = nil
            if youDown(p) then b = b + 1 else youUp = true end
        end
    end
    local m = math.max(L.m or 0, #house + (L.you and 1 or 0))
    local lost = a >= math.ceil((L.n or 1) / Visit.LOST)
    local won = up == 0 and not youUp
    if not won then L.wonAt = nil elseif v.gaveUp == nil and not lost then
        L.wonAt = L.wonAt or now
        if now - L.wonAt < Visit.WON_MS then
            if p ~= nil and youDown(p) then for _, q in ipairs(as) do if q.st.foe ~= nil then HN.tryOnce("visit.yield", Defend.yield, q.body, q.rec, q.st, "you are down") end end end
            return
        end
    end
    if v.gaveUp ~= nil and not lost then won = true end
    if p ~= nil and youDown(p) then
        for _, q in ipairs(as) do if q.st.foe ~= nil then HN.tryOnce("visit.yield", Defend.yield, q.body, q.rec, q.st, "you are down") end end
    end
    if not lost and not won then
        for _, q in ipairs(as) do
            if q.st.feud == nil and q.st.foe == nil and not down(q) then HN.tryOnce("visit.goFor", goFor, v, q, house, now, nil) end
        end
        if now - L.fight < Visit.FIGHT_MS then return end
        if a > 0 then lost = true else won = true end
    end
    for _, q in ipairs(as) do
        if q.st.foe ~= nil then HN.tryOnce("visit.yield", Defend.yield, q.body, q.rec, q.st, lost and "their side has lost it" or "it is won") end
        if q.st.feud ~= nil and q.st.feud.mode == "fight" then
            if lost then HN.tryOnce("visit.break", Feud.away, q.body, q.rec, q.st, q.st.feud.w, "their side has lost it", now)
            else HN.tryOnce("visit.end", Feud.finish, q.body, q.rec, q.st, "it is won") end
        end
    end
    for _, q in ipairs(house) do
        if q.st.feud ~= nil and q.st.feud.mode == "fight" and not lost then HN.tryOnce("visit.break", Feud.away, q.body, q.rec, q.st, q.st.feud.w, "their side has lost it", now) end
    end
    local nowMin = Group.now()
    local side = Group.side(v.to)
    War.addCost(v.from, side, War.COST.wound * a + (lost and War.COST.lost or 0), nowMin)
    local w = War.of(v.from, side, true)
    w.raidAt, w.at = nowMin, nowMin
    if not lost then
        w.step = nil
        Group.note(v.from, side, { k = "settled", v = War.SETTLED.won, src = as[1] ~= nil and as[1].rec.id or nil, what = "took what they felt they were owed" }, nowMin)
    end
    HN.log("The raid on your place is " .. (lost and "beaten off" or "won") .. ": out of it " .. a .. " of " .. tostring(L.n) .. " of them, " .. b .. " of " .. m .. " of the house")
    if HN.Parley ~= nil then
        if L.you then HN.Parley.mark(v.to, v.from, "raid", lost and "beaten" or "won", "in", nowMin)
        else
            local ins = {}
            for _, q in ipairs(house) do if not down(q) then ins[#ins + 1] = q.rec end end
            v.unseen = true
            local sign = { k = "raid", vid = v.id, from = v.from, by = ins[1] ~= nil and ins[1].id or nil, owe = 0, who = v.who, won = not lost, open = not lost or nil, at = nowMin }
            HN.Parley.sign(v.to, sign)
            if HN.Lead ~= nil and #ins > 0 then HN.tryOnce("lead.raided", HN.Lead.raided, v, ins, not lost, sign, nowMin) end
        end
    end
    L.fight = nil
    if lost then return leave(v, "lost") end
    if Visit.wonHook ~= nil then HN.tryOnce("visit.won", Visit.wonHook, v, L, as, house, p, now) end
    v.leg, v.res, L.lootAt, L.looted = "loot", "won", now, 0
    for _, q in ipairs(as) do Goals.news(q.rec.id) end
end

function Visit.looted(v, now)
    local L = now_(v)
    L.lootAt, L.did, L.got = L.lootAt or now, L.did or {}, L.got or {}
    local left = 0
    for _, q in ipairs(able(v)) do if not L.did[q.rec.id] and not down(q) then left = left + 1 end end
    if left > 0 and now - L.lootAt <= Visit.LOOT_MS then return end
    local took = 0
    for _, n in pairs(L.got) do took = took + n end
    if v.res == "empty" or took > 0 and v.unseen then lootSign(v, 0, took) end
    leave(v, v.res or "won")
end

local function loot(v, body, rec, st, g, now)
    local stores = Visit.yourStores(v.to)
    local box = stores[g.shelf or 1]
    if box == nil or g.got >= (Visit.bagsHook ~= nil and Visit.bagsHook(v) or Visit.BAGS) then return true end
    local function on()
        g.shelf, g.bx, g.by = (g.shelf or 1) + 1, nil, nil
        return stores[g.shelf] == nil
    end
    local c = Visit.shelves({ box }, rec)[1]
    if c == nil then return on() end
    if v.most == nil and v.loot ~= nil and HN.Tribute ~= nil then v.most = HN.tryOnce("visit.share", HN.Tribute.most, v, Visit.shelves(stores, rec)) or 0 end
    if v.most == nil then v.most = Visit.mostHook ~= nil and HN.tryOnce("visit.most", Visit.mostHook, v, c, Visit.shelves(stores, rec)) or 999 end
    if (v.taken or 0) >= v.most then return true end
    if g.bx == nil then g.bx, g.by = Places.standBeside(box.x, box.y, box.z, body:getX(), body:getY()) end
    if g.bx == nil then return on() end
    local how = to(body, rec, st, g, g.bx, g.by, box.z, 1.6, now)
    if how == "no" then return on() end
    if how == "way" then return false end
    HN.tryOnce("visit.face", function() body:faceLocationF(box.x + 0.5, box.y + 0.5) end)
    if g.takeAt ~= nil and now - g.takeAt < 900 then return false end
    g.takeAt = now
    local items = c:getItems()
    if v.loot ~= nil and HN.Tribute ~= nil then
        local best, bv, be = nil, nil, nil
        for i = items:size() - 1, 0, -1 do
            local it = items:get(i)
            local e = Carry.read(it)
            if e ~= nil and Carry.fits(rec, e) then
                local w = HN.Tribute.worth(e)
                if bv == nil or w > bv then best, bv, be = it, w, e end
            end
        end
        if best == nil then return on() end
        c:DoRemoveItem(best)
        c:setDrawDirty(true)
        Carry.put(rec, be)
        Carry.mood(rec, st)
        g.got, v.taken = g.got + 1, (v.taken or 0) + 1
        return false
    end
    for i = items:size() - 1, 0, -1 do
        local it = items:get(i)
        local e = Carry.read(it)
        if e ~= nil and Commons.kind(e) == "food" and Carry.fits(rec, e) then
            c:DoRemoveItem(it)
            c:setDrawDirty(true)
            Carry.put(rec, e)
            Carry.mood(rec, st)
            g.got = g.got + 1
            v.taken = (v.taken or 0) + 1
            return false
        end
    end
    return on()
end

Visit.lootStep = loot

function Visit.score(rec, st)
    if rec.vis == nil or st == nil or st.asleep then return 0 end
    return all()[rec.vis.id] ~= nil and Visit.SCORE or 0
end
function Visit.own(body, rec, st, g, now)
    local v, first = Visit.of(rec)
    if v == nil then
        rec.vis = nil
        return "is back from it"
    end
    local x, y = body:getX(), body:getY()
    local L = now_(v)
    if HN.CarTrips ~= nil and HN.tryOnce("visit.car", HN.CarTrips.visit, body, rec, st, g, v, now) == true then return nil end
    if v.leg == "in" then
        if Visit.inHook ~= nil and HN.tryOnce("visit.in", Visit.inHook, body, rec, st, g, v, L, first, now) == true then return nil end
        if L.sx == nil then
            if HN.dist2(x, y, v.x, v.y) <= 60 * 60 and getCell():getGridSquare(v.x, v.y, v.z) ~= nil then L.sx, L.sy = Visit.spot(v, x, y) end
        end
        local tx, ty = L.sx or v.x, L.sy or v.y
        if g.sx == nil and L.sx ~= nil then
            local at = 0
            local with = members(v)
            for i = 1, #with do if with[i] == rec then at = i - 1 end end
            local f = at > 0 and Body.freeNear(L.sx + (at > 2 and -1 or 1), L.sy + HN.mod(at, 2), 0) or nil
            g.sx, g.sy = f ~= nil and f:getX() or L.sx, f ~= nil and f:getY() or L.sy
        end
        local how = to(body, rec, st, g, g.sx or tx, g.sy or ty, 0, 2, now)
        if how == "no" and first then leave(v, "no way there") return nil end
        if how ~= "there" or L.sx == nil then return nil end
        if not first then return nil end
        L.first = L.first or now
        local with, near = able(v), 0
        for i = 1, #with do if HN.dist2(L.sx, L.sy, with[i].body:getX(), with[i].body:getY()) <= 49 then near = near + 1 end end
        if near < #members(v) - (v.look or 0) and now - L.first < Visit.GATHER_MS then return nil end
        v.leg, L.at = "door", now
        Visit.know(v.from, v.to, { x = v.x, y = v.y, z = v.z })
        HN.log(name(rec) .. " of " .. Group.name(v.from) .. " is before your house (" .. v.k .. ")")
        return nil
    end
    if v.leg == "door" then
        L.at = L.at or now
        if v.k == "raid" then
            if Visit.roleHook ~= nil and HN.tryOnce("visit.role", Visit.roleHook, body, rec, st, g, v, L, now) == true then return nil end
            if L.fight == nil and Visit.termsHook ~= nil and HN.tryOnce("visit.terms", Visit.termsHook, v, L, rec, now) == true then
                if first then door(v, L, body, rec, st, g, now) end
                return nil
            end
            if L.fight == nil and first then Visit.attack(v, now) end
            if L.fight ~= nil and L.m == 0 then
                v.leg, v.res, L.lootAt, L.looted, L.fight = "loot", "empty", now, 0, nil
            end
            return nil
        end
        if first then door(v, L, body, rec, st, g, now)
        elseif v.k == "demand" then
            local with = able(v)
            if with[1] ~= nil and with[1].rec ~= rec and HN.dist2(x, y, with[1].body:getX(), with[1].body:getY()) > 16 then
                to(body, rec, st, g, math.floor(with[1].body:getX()), math.floor(with[1].body:getY()), math.floor(with[1].body:getZ()), 3, now)
            end
        end
        return nil
    end
    if v.leg == "loot" then
        L.did = L.did or {}
        if L.did[rec.id] or down({ rec = rec, st = st }) then return nil end
        g.got = g.got or L.got and L.got[rec.id] or 0
        if loot(v, body, rec, st, g, now) then
            L.did[rec.id] = true
            if (g.got or 0) > 0 then HN.log(name(rec) .. " takes " .. g.got .. " things out of your food store") end
        end
        L.got = L.got or {}
        L.got[rec.id] = g.got
        return nil
    end
    local h = rec.home
    local tx, ty, tz = v.hx, v.hy, v.hz
    if h ~= nil then tx, ty, tz = h.x, h.y, h.z or 0 end
    local how = to(body, rec, st, g, tx, ty, tz, 4, now)
    if how ~= "there" then return nil end
    rec.vis, rec.trunk = nil, nil
    if #members(v) == 0 then Visit.over(v, v.res) end
    return "is home from your place"
end
Goals.add({
    name = "caller", kind = "caller", word = "your place", keep = 8,
    score = Visit.score, own = Visit.own, ownStop = function() end,
    setOut = function() return "is on the way to your place" end,
})

local function caller(rec)
    if Store.houseCount("grpVisit") == 0 then return nil end
    for id, L in pairs(live) do
        if L.host == rec.id then
            local v = all()[id]
            if v ~= nil and v.leg == "door" then return members(v)[1] end
        end
    end
    return nil
end
Goals.add({
    name = "door", kind = "door", word = "the door", keep = 6,
    score = function(rec, st) if st ~= nil and (st.asleep or st.feud ~= nil) then return 0 end return caller(rec) ~= nil and 42 or 0 end,
    own = function(body, rec, st, g, now)
        local w = caller(rec)
        local b = w ~= nil and body_(w.id) or nil
        if b == nil then return "has seen to the door" end
        if HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= Visit.NEAR * Visit.NEAR * 0.8 then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            return nil
        end
        if g.fx == nil then
            local f = Body.freeNear(math.floor(b:getX()), math.floor(b:getY()) + 1, math.floor(b:getZ()))
            if f == nil then return "can't get to the door" end
            g.fx, g.fy = f:getX(), f:getY()
        end
        if to(body, rec, st, g, g.fx, g.fy, math.floor(b:getZ()), 1, now) == "no" then
            g.fx = nil
            return "can't get to the door"
        end
        return nil
    end,
    ownStop = function() end,
    setOut = function() return "goes to see who is at the door" end,
})

function Visit.coming(body, base)
    if Store.houseCount("grpVisit") == 0 then return false end
    for id, v in pairs(all()) do
        if v.to == base.who and (v.k == "raid" or v.k == "demand") and (v.leg == "in" or v.leg == "door") then
            for _, w in ipairs(v.who) do
                local b = HN.RT.bodies[w]
                if b ~= nil and HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= 625 and body:CanSee(b) then return true, id end
            end
        end
    end
    return false
end

function Visit.reset()
    for id in pairs(live) do live[id] = nil end
    if not Store.ready() then return end
    for _, rec in pairs(Store.records()) do
        if rec.vis ~= nil then
            rec.vis.t = nil
            if all()[rec.vis.id] == nil then rec.vis = nil end
        end
    end
end
Events.OnGameStart.Add(function() HN.tryOnce("visit.reset", Visit.reset) end)
HN.Sched:add({ name = "visit.step", every = 1000, clock = "game", perNpc = false, fn = Visit.step, minRealMs = 100, why = "people on their way to your door" })
HN.Sched:add({ name = "visit.learn", every = 60000, clock = "game", perNpc = false, fn = function() HN.tryOnce("visit.learn", Visit.learn) end, minRealMs = 1000, why = "does somebody of a group see where you live" })

return Visit
