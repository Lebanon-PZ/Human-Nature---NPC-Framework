local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Dice = require "HumanNature/HN_Dice"
local Bond = require "HumanNature/HN_Bond"
local Paper = require "HumanNature/HN_Paper"
local Roads = require "HumanNature/HN_Roads"
local News = require "HumanNature/HN_News"
local Happen = require "HumanNature/HN_Happen"
local Travel = require "HumanNature/HN_Travel"
local Mission = require "HumanNature/HN_Mission"

local Missions = {}
HN.Missions = Missions

Missions.PATROL = { base = 78, nerve = 0.25, ambition = 0.15, caution = -0.4, loner = -0.25, mate = 3, mates = 9, again = 42, back = 0.35 }
Missions.SCOUT = { base = 90, nerve = 0.35, ambition = 0.4, caution = -0.5, loner = 0, alone = -8, again = 60, back = 1.3 }
Missions.SUPPLY = { base = 40, nerve = 0.2, ambition = 0.3, caution = 0.1, loner = 0, short = 45, alone = -4, again = 50, back = 1.2 }
Missions.VISIT = { base = 62, trust = 0.25, kindness = 0.2, caution = -0.2, loner = -0.4, lonely = 0.2, like = 1, need = 12, again = 45, back = 2 }
Missions.ROUND = { 180, 480 }
Missions.FAR = { 300, 950 }
Missions.OUT = { 700, 1500 }
Missions.DARE, Missions.NIGHTS = 60, 0.55
Missions.OUT_H = { 32, 56 }
Missions.RUN = { 300, 800 }
Missions.SHOPS = { grocery = true, gas = true, eat = true, store = true, warehouse = true, pharmacy = true, farm = true }
Missions.RUN_R = 140
Missions.STAY = { 20, 60 }
Missions.VISIT_R = { 60, 1300 }
Missions.VISIT_STAY = 90
Missions.SQ, Missions.SEE = 128, 35
Missions.NOTICE = { 0.3, 0.7 }
Missions.THICK = { 0.6, 1, 1.5 }
Missions.OWN = 0.6
Missions.PAIR = 0.8
Missions.eyesHook, Missions.thickHook = nil, nil
Missions.rollHook = nil
Missions.count = { homes = 0, walked = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function pe(rec, k) return Traits.personality(rec, k) end
local function roll()
    if Missions.rollHook ~= nil then return Missions.rollHook() end
    return ZombRand(10000) / 10000
end
local NATURE = { "nerve", "ambition", "caution", "loner", "trust", "kindness" }
local function nature(rec, W)
    local v = W.base
    for i = 1, #NATURE do local k = NATURE[i] if W[k] ~= nil then v = v + (pe(rec, k) - 50) * W[k] end end
    return v
end
local function again(W, days) return W.again * 0.5 ^ (days / W.back) end
local function never(rec, k, days) return Dice.for01(rec, "mission.first." .. k, 1) * days end

local homes, homesHour = nil, nil
local function sq(v) return floor(v / Missions.SQ) end
local function sorted(now)
    local h = floor(now / 60)
    if homes ~= nil and homesHour == h then return homes end
    homes, homesHour = {}, h
    for _, r in pairs(Store.records()) do
        if r.home ~= nil and not r.dead then
            local k = sq(r.home.x) * 65536 + sq(r.home.y)
            local l = homes[k]
            if l == nil then l = {} homes[k] = l end
            l[#l + 1] = r.id
        end
    end
    return homes
end
function Missions.forget() homes, homesHour = nil, nil end

local function knows(rec, who, x, y)
    for i = 1, rec.news ~= nil and #rec.news or 0 do
        local p = rec.news[i]
        if p.k == "lives" and (p.who == who or HN.dist2(p.x, p.y, x, y) <= 30 * 30) and not p.f then return true end
    end
    return false
end
local function thick(rec, now)
    local h = rec.home
    if h ~= nil and HN.dist2(rec.x, rec.y, h.x, h.y) <= Travel.KNOWN * Travel.KNOWN then return end
    local v, T, n = Happen.thick(rec.x, rec.y, now), Missions.THICK, 0
    for i = 1, #T do if v >= T[i] then n = i end end
    if n > 0 and Missions.thickHook ~= nil then n = Missions.thickHook(rec, n) end
    if n > 0 and News.best(rec, "thick", now, function(p) return HN.dist2(p.x, p.y, rec.x, rec.y) <= 200 * 200 end) == nil then News.note(rec, "thick", rec.x, rec.y, { n = n }) end
end
function Missions.look(m, rec, ax, ay, bx, by, now)
    local see = Missions.SEE * (Missions.eyesHook ~= nil and Missions.eyesHook(rec, m) or 1)
    local all, S2 = sorted(now), see * see
    local gx, gy = sq((ax + bx) / 2), sq((ay + by) / 2)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    for ix = -1, 1 do
        for iy = -1, 1 do
            local l = all[(gx + ix) * 65536 + gy + iy]
            for i = 1, l ~= nil and #l or 0 do
                local o = l[i] ~= rec.id and Store.get(l[i]) or nil
                local h = o ~= nil and o.home or nil
                if h ~= nil and not (rec.home ~= nil and rec.home.b == h.b) and not (rec.hh ~= nil and rec.hh == o.hh) then
                    local t = len2 > 0 and max(0, min(1, ((h.x - ax) * dx + (h.y - ay) * dy) / len2)) or 0
                    if HN.dist2(ax + dx * t, ay + dy * t, h.x, h.y) <= S2 and not knows(rec, o.id, h.x, h.y)
                        and roll() < Missions.NOTICE[HN.dist2(o.x, o.y, h.x, h.y) <= 400 and not Needs.asleep(o) and 2 or 1] then
                        Missions.count.homes = Missions.count.homes + 1
                        News.note(rec, "lives", h.x, h.y, { who = o.id, wn = rec.met ~= nil and rec.met[o.id] ~= nil and Store.fullName(o) or nil })
                    end
                end
            end
        end
    end
    thick(rec, now)
end

function Missions.beat(h, wide, n)
    local out, a = {}, (floor(h.x / 7) * 13 + floor(h.y / 7) * 29 + n * 120) * math.pi / 180
    for i = -1, 1 do
        local x, y = h.x + math.cos(a + i * math.pi / 3) * wide, h.y + math.sin(a + i * math.pi / 3) * wide
        if x > 0 and y > 0 and Roads.inMap(x, y) then
            local rx, ry = Roads.nearRoad(x, y, 3)
            local _, _, water = Roads.kind(x, y)
            if rx ~= nil then x, y = rx, ry elseif water then x = nil end
            if x ~= nil and (out[1] == nil or HN.dist2(out[#out - 1], out[#out], x, y) > 20 * 20) then out[#out + 1], out[#out + 2] = floor(x), floor(y) end
        end
    end
    return out
end

Mission.add({ name = "patrol", word = "a walk round the place", why = "to see that all is well", most = 2,
    wish = function(rec, c)
        local W = Missions.PATROL
        local v = nature(rec, W) + min(W.mates, #c.mates * W.mate)
        return v - again(W, c.since("patrol") or never(rec, "patrol", 1.5))
    end,
    plan = function(rec, c)
        local R, h = Missions.ROUND, rec.home
        local wide = R[1] + (R[2] - R[1]) * max(0, min(1, (pe(rec, "nerve") + pe(rec, "ambition")) / 200 + (Dice.for01(rec, "mission.wide", rec.misN or 0) - 0.5) * 0.6))
        wide = floor(min(wide, c.left / 5.2) / 20) * 20
        if wide < 40 then return nil end
        local n = floor(c.now / 720)
        n = n - floor(n / 3) * 3
        local via = Missions.beat(h, wide, n)
        if #via < 4 then return nil end
        return { x = h.x, y = h.y, via = via, loop = true, key = h.x .. "," .. h.y .. ":" .. wide .. ":" .. n }
    end,
    along = Missions.look,
})

function Missions.nightOut(rec, c, must)
    local dare = pe(rec, "nerve") + pe(rec, "ambition") - pe(rec, "caution") * 0.5
    if #c.mates == 0 and rec.hh ~= nil then return nil end
    if not must and (dare < Missions.DARE or Dice.for01(rec, "mission.night", rec.misN or 0) >= Missions.NIGHTS) then return nil end
    local O, H = Missions.OUT, Missions.OUT_H
    local far = O[1] + (O[2] - O[1]) * max(0, min(1, (dare - Missions.DARE) / 80 + (Dice.for01(rec, "mission.nightfar", rec.misN or 0) - 0.5) * 0.5))
    local x, y = Travel.ahead(rec, rec.home.x, rec.home.y, far, must, nil, nil, c.now)
    if x == nil then return nil end
    return x, y, 60 * (H[1] + (H[2] - H[1]) * (far - O[1]) / (O[2] - O[1]))
end

Mission.add({ name = "scout", word = "to see what is further out", why = "to see what is out there", most = 2, rare = 1,
    wish = function(rec, c)
        if c.hour > 12 then return nil end
        local W = Missions.SCOUT
        return nature(rec, W) + (#c.mates == 0 and W.alone or 0) - again(W, c.since("scout") or never(rec, "scout", 3))
    end,
    plan = function(rec, c)
        local F, S = Missions.FAR, Missions.STAY
        local x, y, gone = Missions.nightOut(rec, c, false)
        if x ~= nil then return { x = x, y = y, gone = gone, area = 120, stay = S[1] } end
        local far = F[1] + (F[2] - F[1]) * max(0, min(1, (pe(rec, "nerve") + pe(rec, "ambition") + 60 - pe(rec, "caution")) / 200))
        far = min(far, c.left / 2.7)
        if far < 150 then return nil end
        x, y = Travel.ahead(rec, rec.home.x, rec.home.y, far, false, nil, nil, c.now)
        if x == nil then return nil end
        return { x = x, y = y, stay = S[1] + (S[2] - S[1]) * Dice.next01(rec, "mission.stay") }
    end,
    along = Missions.look,
    there = function(m, recs, now)
        for i = 1, #recs do
            local rec = recs[i]
            rec.tvB = rec.tvB or {}
            rec.tvB[#rec.tvB + 1], rec.tvB[#rec.tvB + 2] = m.x, m.y
            while #rec.tvB > 16 do table.remove(rec.tvB, 1) end
        end
        local rec = recs[1]
        if rec == nil or HN.RT.bodies[rec.id] ~= nil then return end
        local h, d = Paper.house(rec, "hunger")
        for i = 1, #recs do
            if h ~= nil and h ~= false and d <= Paper.REACH[2] then News.note(recs[i], "food", h.x, h.y)
            elseif h == nil then News.note(recs[i], "bare", rec.x, rec.y) end
        end
    end,
})

function Missions.whom(rec, now)
    local W, R, best = Missions.VISIT, Missions.VISIT_R, nil
    local need = max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst")) > 0 and W.need or 0
    for i = 1, rec.news ~= nil and #rec.news or 0 do
        local p = rec.news[i]
        if p.k == "lives" and p.who ~= nil and not p.f and Store.get(p.who) ~= nil then
            local d2, like = HN.dist2(p.x, p.y, rec.home.x, rec.home.y), Bond.trust(rec, p.who)
            if d2 >= R[1] * R[1] and d2 <= R[2] * R[2] and like >= 0 and Bond.fear(rec, p.who) < 10 then
                local v = min(25, like * W.like) + (rec.met ~= nil and rec.met[p.who] ~= nil and 8 or 0) + need - sqrt(d2) / 60
                v = v * News.belief(p, now)
                if best == nil or v > best.v then best = { who = p.who, x = p.x, y = p.y, v = v, o = p.o } end
            end
        end
    end
    return best
end
Mission.add({ name = "visit", word = "to call on somebody", why = "to call on somebody", most = 1, rare = 2,
    wish = function(rec, c)
        if c.hour > 14 then return nil end
        local W, w = Missions.VISIT, Missions.whom(rec, c.now)
        if w == nil then return nil end
        c.whom = w
        return nature(rec, W) + w.v + (HN.Mood ~= nil and HN.Mood.lonely(rec) * W.lonely or 0) - again(W, c.since("visit") or never(rec, "visit", 3))
    end,
    plan = function(rec, c)
        local w = c.whom or Missions.whom(rec, c.now)
        if w == nil then return nil end
        local stay, d = Missions.VISIT_STAY, sqrt(HN.dist2(w.x, w.y, rec.home.x, rec.home.y))
        if d * 2.9 > c.left then
            if d * 1.5 > c.left then return nil end
            stay = (33 - c.hour) * 60 - d * 1.35 / max(0.1, Travel.perMinute() * Travel.SHARE * Travel.pace(rec))
        end
        return { x = w.x, y = w.y, stay = stay, d = { who = w.who, o = w.o } }
    end,
    along = Missions.look,
    there = function(m, recs, now)
        local rec, o = recs[1], Store.get(m.d.who or "")
        if rec == nil or HN.RT.bodies[rec.id] ~= nil then return end
        local h = o ~= nil and o.home or nil
        if h == nil or HN.dist2(h.x, h.y, m.x, m.y) > 60 * 60 then
            for i = 1, rec.news ~= nil and #rec.news or 0 do if rec.news[i].o == m.d.o then News.wrong(rec, rec.news[i]) end end
            return
        end
        local l = o.hh ~= nil and HN.House.members(o.hh) or { o.id }
        for i = 1, #l do
            local p = Store.get(l[i])
            if p ~= nil and HN.RT.bodies[p.id] == nil and HN.dist2(p.x, p.y, h.x, h.y) <= 400 and HN.FarFolk ~= nil then
                m.d.met = HN.tryOnce("missions.meet", HN.FarFolk.meet, rec, p)
                return
            end
        end
    end,
})

Missions.REST = 14 * 60
local back = Paper.back
Paper.back = function(rec, p, now, hour, here)
    local r = back(rec, p, now, hour, here)
    if Mission.ON and p.k == "supplies" and rec.home ~= nil and rec.mis == nil and rec.gNo ~= nil and rec.gNo.stock ~= nil then rec.gNo.stock = max(rec.gNo.stock, now + Missions.REST) end
    return r
end
local setOut = Paper.setOut
local function jump(rec, k, now) return setOut(rec, k, now) end
local function nearYou(ax, ay, bx, by)
    local p = getSpecificPlayer(0)
    if p == nil then return nil end
    local px, py, dx, dy = p:getX(), p:getY(), bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / l2)) or 0
    return sqrt(HN.dist2(ax + dx * t, ay + dy * t, px, py))
end
Missions.nearYou = nearYou
Paper.setOut = function(rec, k, now)
    local m = Mission.of(rec)
    if m ~= nil and m.k == "scavenge" and m.st == "out" and Needs.level(rec, k == "thirst" and "thirst" or "hunger") < Mission.press(m) then return nil end
    local line = jump(rec, k, now)
    local p = rec.pp
    if not Mission.ON or p == nil or p.b == nil or p.fx == nil or rec.home == nil or rec.mis ~= nil or rec.tv ~= nil then return line end
    local d = nearYou(p.fx, p.fy, p.x, p.y)
    if d == nil or d > Travel.NEAR then return line end
    local x, y, z = rec.x, rec.y, rec.z
    rec.pp = nil
    Store.setPos(rec, p.fx, p.fy, p.fz)
    local inside = p.to - p.from
    if Mission.start("scavenge", rec, { x = p.x, y = p.y, stay = inside, d = { pp = p }, now = now, why = p.k }) == nil then
        rec.pp = p
        Store.setPos(rec, x, y, z)
        return line
    end
    Missions.count.walked = Missions.count.walked + 1
    return line
end

Mission.add({ name = "scavenge", word = "through houses for supplies", why = "for supplies", most = 2, rare = 1.5,
    wish = function(rec, c)
        if c.hour > 12 then return nil end
        local W = Missions.SUPPLY
        return nature(rec, W) + W.short * HN.Stock.short(rec) + (#c.mates == 0 and W.alone or 0) - again(W, c.since("scavenge") or never(rec, "scavenge", 2.5))
    end,
    plan = function(rec, c)
        if Paper.house(rec, "supplies") == nil then
            local x, y, gone = Missions.nightOut(rec, c, true)
            if x ~= nil then return { x = x, y = y, gone = gone, area = Missions.RUN_R } end
        end
        local R, F = Missions.RUN, nil
        local far = min(c.left / 3.1, R[1] + (R[2] - R[1]) * Dice.for01(rec, "mission.run", rec.misN or 0))
        if far < R[1] * 0.6 then return nil end
        local p = News.best(rec, "food", c.now, function(q) local d2 = HN.dist2(q.x, q.y, rec.home.x, rec.home.y) return d2 >= 150 * 150 and d2 <= (c.left / 3.1) ^ 2 end)
        if p == nil then p = News.best(rec, "place", c.now, function(q)
            local d2 = HN.dist2(q.x, q.y, rec.home.x, rec.home.y)
            return Missions.SHOPS[q.w] == true and q.read ~= "looted" and (q.move or 0) < 2 and d2 >= 100 * 100 and d2 <= (c.left / 3.1) ^ 2
        end) end
        local x, y = nil, nil
        if p ~= nil then x, y = p.x, p.y else x, y = Travel.ahead(rec, rec.home.x, rec.home.y, far, true, nil, nil, c.now) end
        if x == nil then return nil end
        return { x = x, y = y, gone = (Mission.DARK - c.hour) * 60, area = Missions.RUN_R }
    end,
    along = Missions.look,
    there = function(m, recs, now)
        for i = 1, #recs do
            local rec = recs[i]
            local p = i == 1 and m.d.pp or nil
            if HN.RT.bodies[rec.id] ~= nil then
                if p ~= nil then Paper.markGone(p.b, nil) end
                if rec.gNo ~= nil then rec.gNo.stock = nil end
            elseif p ~= nil then
                local inside = p.to - p.from
                p.from, p.to, p.til, p.fx, p.fy, p.fz = now, now + inside, now + inside, nil, nil, nil
                rec.pp = p
            elseif m.gone == nil then
                local h, d = Paper.house(rec, "supplies")
                if h then HN.log(Paper.goTo(rec, "supplies", h, d, now)) end
                if rec.pp ~= nil and rec.pp.b ~= nil then m.til = max(m.til, floor(rec.pp.til)) end
            end
        end
        m.d.pp = nil
    end,
})
Mission.onChange(function(what, m)
    if what == "over" and m.k == "scavenge" and m.d.pp ~= nil then Paper.markGone(m.d.pp.b, nil) end
end)

local risk = Happen.riskHook
Happen.riskHook = function(rec, x, y, v)
    if risk ~= nil then v = risk(rec, x, y, v) or v end
    local m = rec.mis ~= nil and Mission.of(rec) or nil
    if m == nil then return v end
    if m.k == "patrol" then v = v * Missions.OWN end
    if #m.who > 1 then v = v * Missions.PAIR end
    return v
end

function Missions.reset()
    Missions.forget()
    for k in pairs(Missions.count) do Missions.count[k] = 0 end
end
Events.OnGameStart.Add(function() HN.tryOnce("missions.reset", Missions.reset) end)

return Missions
