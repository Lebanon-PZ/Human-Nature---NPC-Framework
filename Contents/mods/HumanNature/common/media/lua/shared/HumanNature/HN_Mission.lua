local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Dice = require "HumanNature/HN_Dice"
local Grey = require "HumanNature/HN_Grey"
local Paper = require "HumanNature/HN_Paper"
local News = require "HumanNature/HN_News"
local Travel = require "HumanNature/HN_Travel"
local House = require "HumanNature/HN_House"
local Carry = require "HumanNature/HN_Carry"

local Mission = {}
HN.Mission = Mission

local DAY = 1440
Mission.ON = true
Mission.LINE, Mission.GREY = 50, 8
Mission.AM = { 6.5, 9.5 }
Mission.PM = { 12.5, 15.5 }
Mission.FIRST_H = 7
Mission.DARK = 21
Mission.HP = 60
Mission.HOUSE_TWO = 5
Mission.AGAINST = { hurt = 0.6, ill = 12, tired = 8, need = 6, weather = 1, heat = 15 }
Mission.TELL = 4
Mission.LOST = 5 * DAY
Mission.KEEP_TOLD = 40
Mission.wishHook = nil
Mission.count = { out = 0, home = 0, off = 0, lost = 0 }
Mission.kinds, Mission.order = {}, {}

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function pe(rec, k) return Traits.personality(rec, k) end
local function name(rec) return Store.fullName(rec) end
local function dist(ax, ay, bx, by) return sqrt(HN.dist2(ax, ay, bx, by)) end
local function body(id) return HN.RT.bodies[id] end

function Mission.add(d)
    if Mission.kinds[d.name] == nil then Mission.order[#Mission.order + 1] = d.name end
    Mission.kinds[d.name] = d
    Travel.WHY[d.name] = d.why or d.word
    return d
end

function Mission.all() return Store.houses("mission") end
function Mission.get(id) return id ~= nil and Mission.all()[id] or nil end
function Mission.of(rec) return Mission.get(rec.mis) end
local function people(m)
    local out = {}
    for i = 1, #m.who do
        local r = Store.get(m.who[i])
        if r ~= nil and r.mis == m.id then out[#out + 1] = r end
    end
    return out
end
Mission.people = people
local function sorted(l) table.sort(l, function(a, b) if a.at ~= b.at then return (a.at or 0) < (b.at or 0) end return tostring(a.id) < tostring(b.id) end) return l end
function Mission.list(by)
    local out = {}
    for _, m in pairs(Mission.all()) do if by == nil or m.by == by then out[#out + 1] = m end end
    return sorted(out)
end
function Mission.under(by)
    local out = Mission.list(by)
    local function mine(rec) return by == nil or rec.id == by or rec.hh ~= nil and House.of(rec) ~= nil and House.of(rec).you ~= nil and House.of(rec).you[by] ~= nil end
    if HN.Envoy ~= nil then
        for _, t in pairs(HN.Envoy.trips()) do
            local r = Store.get(t.who[1])
            if r ~= nil and mine(r) then out[#out + 1] = { view = true, id = t.id, k = "envoy", why = t.k, who = t.who, x = t.x, y = t.y, at = t.at, st = t.stage, due = t.back or t.arrive + t.walk } end
        end
    end
    for id, r in pairs(Store.records()) do
        local tv, p = r.tv, r.pp
        if r.mis == nil and mine(r) then
            if tv ~= nil and tv.mis == nil and (tv.why == "food" or tv.why == "find" or tv.why == "look") then
                out[#out + 1] = { view = true, id = id, k = tv.why == "food" and "scavenge" or "visit", why = tv.why, who = { id }, x = tv.x, y = tv.y, at = tv.at, st = tv.st == "stay" and "there" or "out" }
            elseif tv == nil and p ~= nil and p.b ~= nil and p.til ~= nil then
                out[#out + 1] = { view = true, id = id, k = "scavenge", why = p.k, who = { id }, x = p.x, y = p.y, at = p.from, st = "out", due = p.til }
            end
        end
    end
    return sorted(out)
end
function Mission.out(rec)
    local n, seen = 0, {}
    local l = rec.hh ~= nil and House.members(rec.hh) or {}
    for i = 1, #l do
        local o = l[i] ~= rec.id and Store.get(l[i]) or nil
        if o ~= nil and o.mis ~= nil and not seen[o.mis] then n, seen[o.mis] = n + 1, true
        elseif o ~= nil and o.mis == nil and o.tv ~= nil then n = n + 1 end
    end
    return n
end
function Mission.due(m) return m.due end

local changeFns = {}
function Mission.onChange(fn) changeFns[#changeFns + 1] = fn end
local function changed(what, m, res)
    for i = 1, #changeFns do HN.tryOnce("mission.change" .. i, changeFns[i], what, m, res) end
end

function Mission.can(kind, rec, by)
    if rec == nil or rec.dead or rec.x == nil then return false, "nobody" end
    if rec.held ~= nil or rec.gave ~= nil then return false, "held" end
    if rec.party ~= nil then return false, "follows" end
    if rec.home == nil then return false, "home" end
    if rec.mis ~= nil or rec.tv ~= nil or rec.pp ~= nil or rec.come ~= nil or rec.vis ~= nil or rec.ride ~= nil then return false, "busy" end
    if Needs.asleep(rec) then return false, "asleep" end
    if rec.hp ~= nil and Health.overall(rec) < Mission.HP then return false, "hurt" end
    if by == nil and not Travel.free(rec) then return false, "busy" end
    return true
end
local function home(rec) return rec.home ~= nil and rec.x ~= nil and HN.dist2(rec.x, rec.y, rec.home.x, rec.home.y) <= 40 * 40 end

function Mission.against(rec, st, now)
    local A = Mission.AGAINST
    local v = A.tired * Needs.level(rec, "fatigue") + A.need * max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"))
    if rec.hp ~= nil then v = v + A.hurt * (100 - Health.overall(rec, now)) end
    if HN.Ill ~= nil then v = v + A.ill * HN.Ill.level(rec, now) end
    if HN.Weather ~= nil then v = v + A.weather * (HN.tryOnce("mission.weather", HN.Weather.putOff, rec, st) or 0) end
    if HN.Happen ~= nil then v = v + A.heat * min(1, HN.Happen.heat(rec.home.x, rec.home.y, now)) end
    return v
end
local function context(rec, st, now, hour)
    local mates = {}
    local l = rec.hh ~= nil and House.members(rec.hh) or {}
    for i = 1, #l do
        local o = l[i] ~= rec.id and Store.get(l[i]) or nil
        if o ~= nil and home(o) and o.pp == nil then mates[#mates + 1] = o end
    end
    table.sort(mates, function(a, b) return a.id < b.id end)
    return { now = now, hour = hour, st = st, mates = mates,
        left = max(0, (Mission.DARK - hour - 1) * 60 * Travel.perMinute() * Travel.SHARE * Travel.pace(rec)),
        since = function(k) local t = rec.misT ~= nil and rec.misT[k] or nil return t ~= nil and (now - t) / DAY or nil end }
end

local ways, wayN = {}, 0
Mission.WAYS = 500
function Mission.forgetWays() ways, wayN = {}, 0 end

Mission.hourHook, Mission.startHook = nil, nil
local function go(m, rec, x, y, via, key, now, way)
    local more = { mis = m.id, via = via, back = true }
    local w = key ~= nil and ways[key] or nil
    if w ~= nil then more.path, more.len = w.path, w.len end
    if way ~= nil and via == nil and way.path ~= nil then
        local p = {}
        for i = 1, #way.path do p[i] = way.path[i] end
        p[1], p[2] = floor(rec.x), floor(rec.y)
        more.path, more.len = p, way.len
    end
    local tv = Travel.start(rec, m.k, x, y, more, now)
    tv.key = w == nil and key or nil
    if m.sent then tv.off = true end
end

function Mission.ring(cx, cy, r, turn)
    local out = {}
    for i = 0, 3 do
        local a = turn + i * math.pi / 2
        local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        local rx, ry = HN.Roads.nearRoad(max(0, x), max(0, y), 2)
        out[#out + 1], out[#out + 2] = floor(rx or max(1, x)), floor(ry or max(1, y))
    end
    return out
end

function Mission.start(kind, recs, o)
    o = o or {}
    local K = Mission.kinds[kind]
    if K == nil then return nil, "kind" end
    if recs ~= nil and recs.id ~= nil then recs = { recs } end
    if recs == nil or recs[1] == nil then return nil, "nobody" end
    local now, sent = o.now or Places.now(), o.by ~= nil and Store.get(o.by) == nil
    for i = 1, #recs do
        local ok, why = Mission.can(kind, recs[i], sent and o.by or nil)
        if not ok then return nil, why end
    end
    local p = o
    if o.x ~= nil and o.via == nil and o.r ~= nil then
        p = { x = o.x, y = o.y, via = {}, stay = o.stay, d = o.d, why = o.why }
        p.via = Mission.ring(o.x, o.y, o.r, 0)
    end
    if o.x == nil and o.via == nil then
        p = K.plan ~= nil and HN.tryOnce("mission.plan." .. kind, K.plan, recs[1], o.c or context(recs[1], HN.RT.walkState(recs[1].id), now, HN.hourOfDay())) or nil
        if p == nil then return nil, "where" end
    end
    local h = recs[1].home
    local n = Store.houses("missionN")
    n.n = (n.n or 0) + 1
    local m = { id = "m" .. n.n, k = kind, by = o.by or recs[1].id, sent = sent or nil, who = {}, why = p.why or o.why, x = floor(p.x or h.x), y = floor(p.y or h.y),
        at = floor(now), st = p.loop and "back" or "out", loop = p.loop, stay = p.stay or o.stay, found = {}, tell = sent and {} or nil, d = p.d or o.d or {}, way = o.way, how = o.how }
    local len, x, y = 0, recs[1].x, recs[1].y
    for i = 1, p.via ~= nil and #p.via or 0, 2 do len, x, y = len + dist(x, y, p.via[i], p.via[i + 1]), p.via[i], p.via[i + 1] end
    len = len + dist(x, y, m.x, m.y) + (p.loop and 0 or dist(m.x, m.y, h.x, h.y))
    m.due = floor(now + (m.stay or 0) + 60 + len * 1.35 / max(0.1, Travel.perMinute() * Travel.SHARE * Travel.pace(recs[1])))
    Mission.all()[m.id] = m
    if Mission.startHook ~= nil then HN.tryOnce("mission.startHook", Mission.startHook, m, recs, p.gone ~= nil and p or o, now) end
    local names = {}
    for i = 1, #recs do
        local r = recs[i]
        m.who[i], names[i] = r.id, name(r)
        r.mis = m.id
        if sent then Carry.best(r, function(e) if e.bs == nil then e.ow = true end return nil end) end
        go(m, r, m.x, m.y, p.via, p.key, now, o.route)
        r.misN = (r.misN or 0) + 1
    end
    local l = recs[1].hh ~= nil and House.members(recs[1].hh) or { recs[1].id }
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil then r.misT = r.misT or {} r.misT[kind] = floor(now) end
    end
    Mission.count.out = Mission.count.out + 1
    HN.log(table.concat(names, " and ") .. (#names > 1 and " set out: " or " sets out: ") .. (K.word or kind))
    changed("out", m)
    return m
end

Mission.go = go
local function over(m, res)
    for i = 1, m.sent and #m.who or 0 do
        local r = Store.get(m.who[i])
        if r ~= nil then Carry.best(r, function(e) if e.ow then e.ow = nil elseif res == "home" and not e.worn then e.bs = true end return nil end) end
    end
    for _, r in ipairs(people(m)) do r.mis = nil end
    Mission.all()[m.id] = nil
    Mission.count[res] = (Mission.count[res] or 0) + 1
    changed("over", m, res)
end
Mission.over = over
function Mission.recall(m, now, why)
    if m == nil or m.st == "back" and not m.loop then return end
    now = now or Places.now()
    m.st, m.loop, m.turned = "back", nil, why
    changed("back", m)
    for _, r in ipairs(people(m)) do
        if r.home ~= nil then
            r.tv = nil
            go(m, r, r.home.x, r.home.y, nil, nil, now)
        end
    end
end
local function drop(rec, m)
    rec.mis = nil
    if m ~= nil and #people(m) == 0 then over(m, "off") end
end
Mission.drop = drop

local function told(m, recs, now)
    for i = 1, #recs do
        local r = recs[i]
        local l = r.hh ~= nil and House.members(r.hh) or {}
        for j = 1, #l do
            local o = Store.get(l[j])
            if o ~= nil and o.mis ~= m.id and home(o) then News.tell(r, o, Mission.TELL) end
        end
    end
end

Mission.STRETCH = 90
local function look(m, rec, tv, now)
    local K = Mission.kinds[m.k]
    if K == nil or K.along == nil or tv.path == nil then return end
    local p, i = tv.path, tv.li or 1
    local ax, ay = tv.lx or p[1], tv.ly or p[2]
    local last = min(tv.i or 1, floor(#p / 2) + 1)
    local function saw(x, y, all)
        local d2 = HN.dist2(ax, ay, x, y)
        if d2 >= Mission.STRETCH * Mission.STRETCH or all and d2 > 100 then
            HN.tryOnce("mission.along." .. m.k, K.along, m, rec, ax, ay, x, y, now)
            ax, ay = x, y
        end
    end
    while i < last do
        saw(p[i * 2 - 1], p[i * 2])
        i = i + 1
    end
    saw(rec.x, rec.y, true)
    tv.lx, tv.ly, tv.li = rec.x, rec.y, last
end

function Mission.arrived(rec, tv, now)
    local m = Mission.get(tv.mis)
    if m ~= nil and rec.x ~= nil then look(m, rec, tv, now) end
    if m == nil or m.st == "back" then
        rec.tv = nil
        local h = rec.home
        if h ~= nil and body(rec.id) == nil and getCell():getGridSquare(h.x, h.y, 0) == nil then
            Store.setPos(rec, h.x, h.y, h.z)
            HN.tryOnce("mission.putAway", Paper.putAway, rec, now)
        end
        if m == nil then rec.mis = nil return end
        local l = people(m)
        for i = 1, #l do if l[i].tv ~= nil and l[i].tv.mis == m.id then return end end
        local K = Mission.kinds[m.k]
        if K ~= nil and K.home ~= nil then HN.tryOnce("mission.home." .. m.k, K.home, m, l, now) end
        HN.tryOnce("mission.told", told, m, l, now)
        over(m, "home")
        return
    end
    if m.st == "out" then
        m.st, m.til = "there", floor(now + (m.stay or 30))
        local K = Mission.kinds[m.k]
        if K ~= nil and K.there ~= nil then HN.tryOnce("mission.there." .. m.k, K.there, m, people(m), now, rec) end
        changed("there", m)
    end
    if rec.mis == m.id then rec.tv = { why = m.k, st = "stay", til = m.til, x = tv.x, y = tv.y, at = tv.at, back = true, mis = m.id, off = tv.off } end
end

local there = Travel.there
Travel.there = function(rec, tv, now)
    if tv.mis == nil then return there(rec, tv, now) end
    Travel.count.there = Travel.count.there + 1
    HN.tryOnce("mission.arrived", Mission.arrived, rec, tv, now or Places.now())
    if rec.tv == tv then rec.tv = nil end
end
local leave = Travel.leave
Travel.leave = function(rec, tv, now)
    local m = Mission.get(tv.mis)
    if m == nil then return leave(rec, tv, now) end
    if m.st ~= "back" then m.st = "back" changed("back", m) end
    rec.tv = nil
    if rec.home ~= nil then go(m, rec, rec.home.x, rec.home.y, nil, nil, now) end
end
local pace = Travel.pace
Travel.pace = function(rec)
    local v = pace(rec)
    local m = rec.tv ~= nil and rec.tv.mis ~= nil and Mission.get(rec.tv.mis) or nil
    for i = 1, m ~= nil and #m.who > 1 and #m.who or 0 do
        local o = m.who[i] ~= rec.id and Store.get(m.who[i]) or nil
        if o ~= nil and o.mis == m.id then v = min(v, pace(o)) end
    end
    return v
end
function Mission.press(m) return m ~= nil and m.gone ~= nil and m.st ~= "back" and not m.soon and 2 or 3 end
local setOut = Paper.setOut
Paper.setOut = function(rec, k, now)
    if rec.mis ~= nil and (k == "supplies" or Needs.level(rec, k) < Mission.press(Mission.of(rec))) then return nil end
    return setOut(rec, k, now)
end
local learned = News.learnHook
News.learnHook = function(rec, p)
    if learned ~= nil then learned(rec, p) end
    local m = rec.mis ~= nil and Mission.of(rec) or nil
    if m == nil or p.by ~= nil then return end
    m.found[p.k] = (m.found[p.k] or 0) + 1
    if m.tell ~= nil and (p.b ~= nil or #m.tell < Mission.KEEP_TOLD) then
        local q = {}
        if p.b ~= nil then for i = #m.tell, 1, -1 do if m.tell[i].b == p.b then table.remove(m.tell, i) end end end
        for k, v in pairs(p) do q[k] = v end
        m.tell[#m.tell + 1] = q
    end
end

function Mission.alone(rec)
    local l = House.members(rec.hh)
    for i = 1, #l do
        local o = l[i] ~= rec.id and Store.get(l[i]) or nil
        if o ~= nil and home(o) and o.pp == nil then return false end
    end
    return true
end
function Mission.think(rec, st, now, hour)
    local c = context(rec, st, now, hour)
    if Mission.out(rec) >= (#c.mates + 1 >= Mission.HOUSE_TWO and 2 or 1) then return nil end
    if rec.hh ~= nil and #c.mates == 0 then return nil end
    local no = Mission.against(rec, st, now)
    local list = {}
    for i = 1, #Mission.order do
        local K = Mission.kinds[Mission.order[i]]
        local v = K.wish ~= nil and HN.tryOnce("mission.wish." .. K.name, K.wish, rec, c) or nil
        if v ~= nil and Mission.wishHook ~= nil then v = HN.tryOnce("mission.wishHook", Mission.wishHook, rec, K.name, v) or v end
        if v ~= nil and Grey.over(rec, st, "mission." .. K.name, v - no - Mission.LINE, Mission.GREY, HN.now()) then
            list[#list + 1] = { K = K, n = (K.rare or 0) * 100 - i }
        end
    end
    table.sort(list, function(a, b) return a.n > b.n end)
    for i = 1, #list do
        local m = Mission.set(list[i].K, rec, c, now)
        if m ~= nil then return m end
    end
    return nil
end
function Mission.set(bk, rec, c, now)
    local recs = { rec }
    if (bk.most or 1) > 1 and #c.mates >= 2 then
        local w, bv = nil, nil
        for i = 1, #c.mates do
            local o = c.mates[i]
            if Mission.can(bk.name, o) and (body(o.id) == nil) == (body(rec.id) == nil) then
                local v = pe(o, "nerve") - pe(o, "caution") - (pe(o, "loner") - 50) * 0.5 - Mission.against(o, HN.RT.walkState(o.id), now)
                if v > -25 and (bv == nil or v > bv) then w, bv = o, v end
            end
        end
        recs[2] = w
    end
    return (Mission.start(bk.name, recs, { now = now, c = c }))
end

function Mission.hour(id)
    if not Mission.ON then return end
    local rec = Store.get(id)
    if rec == nil or rec.dead or rec.x == nil then return end
    local now = Places.now()
    if rec.mis ~= nil then
        local m, tv = Mission.of(rec), rec.tv
        if m == nil or tv == nil or tv.mis ~= m.id then drop(rec, m) return end
        if tv.key ~= nil and tv.path ~= nil then
            if wayN >= Mission.WAYS then Mission.forgetWays() end
            ways[tv.key], wayN, tv.key = { path = tv.path, len = tv.len }, wayN + 1, nil
        end
        if tv.st == "go" then look(m, rec, tv, now) end
        if now - m.at > Mission.LOST + (m.gone or 0) then drop(rec, m) return end
        if Mission.hourHook ~= nil and HN.tryOnce("mission.hourHook", Mission.hourHook, m, rec, now) then return end
        if m.gone == nil and m.k ~= "scavenge" and body(id) == nil and (m.st == "out" or m.loop) and max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"), Needs.level(rec, "fatigue")) >= 2 then Mission.recall(m, now) end
        return
    end
    local hour = HN.hourOfDay()
    if hour < Mission.AM[1] or hour > Mission.PM[2] + 1 then return end
    local day = floor(now / DAY)
    local slot, W = day * 2, Mission.AM
    if hour >= Mission.PM[1] then slot, W = slot + 1, Mission.PM elseif hour > Mission.AM[2] + 1 then return end
    if rec.misD == slot then return end
    if rec.misD == nil then
        rec.misD = -(now + floor(Dice.for01(rec, "mission.first", 1) * Mission.FIRST_H * 60))
    end
    if rec.misD < 0 and now < -rec.misD or hour < W[1] + (W[2] - W[1]) * Dice.for01(rec, "mission.hour", slot) then return end
    if not home(rec) or not Mission.can(nil, rec) then return end
    if rec.hh ~= nil and hour < W[2] + 1 and Mission.alone(rec) then return end
    rec.misD = slot
    local st = HN.RT.walkState(id)
    if body(id) ~= nil and (st.talk ~= nil or st.asleep or HN.Goals ~= nil and HN.Goals.zombieNear(st, HN.now(), rec.x, rec.y, 20)) then return end
    Mission.think(rec, st, now, hour)
end
local onHour = Paper.onHour
Paper.onHour = function(id)
    onHour(id)
    HN.tryOnce("mission.hour", Mission.hour, id)
end

function Mission.tidy()
    local gone = {}
    for _, m in pairs(Mission.all()) do
        if #people(m) == 0 then
            local alive = false
            for i = 1, #m.who do if Store.get(m.who[i]) ~= nil then alive = true end end
            gone[#gone + 1] = { m, alive and "off" or "lost" }
        end
    end
    for i = 1, #gone do over(gone[i][1], gone[i][2]) end
end
HN.Sched:onClock("day", "mission.day", function() if Store.ready() then HN.tryOnce("mission.tidy", Mission.tidy) end end, false)
local die = HN.RT.die
HN.RT.die = function(rec, why)
    local m = rec ~= nil and rec.mis ~= nil and Mission.of(rec) or nil
    local r = die(rec, why)
    if m ~= nil then
        rec.mis = nil
        if #people(m) == 0 then over(m, "lost") end
    end
    return r
end

function Mission.reset()
    for k in pairs(Mission.count) do Mission.count[k] = 0 end
    Mission.forgetWays()
end
Events.OnGameStart.Add(function() HN.tryOnce("mission.reset", Mission.reset) end)

return Mission
