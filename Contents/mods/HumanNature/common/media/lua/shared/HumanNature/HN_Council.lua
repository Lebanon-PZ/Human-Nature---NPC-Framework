local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Grey = require "HumanNature/HN_Grey"
local Goals = require "HumanNature/HN_Goals"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Group = require "HumanNature/HN_Group"
local Lead = require "HumanNature/HN_Lead"
local Ways = require "HumanNature/HN_Ways"
local Recruit = require "HumanNature/HN_Recruit"
local Travel = require "HumanNature/HN_Travel"
local Feud = require "HumanNature/HN_Feud"
local Cull = require "HumanNature/HN_Cull"
local Missed = require "HumanNature/HN_Missed"
local Thread = require "HumanNature/HN_Thread"
local News = require "HumanNature/HN_News"
local Deeds = require "HumanNature/HN_Deeds"

local Council = {}
HN.Council = Council

Council.ON = true
Council.CALM = 60
Council.DAY = { 8, 19 }
Council.CALL = 8
Council.WARN, Council.EXILE, Council.GREY = 10, 26, 3
Council.R = 40
Council.SCORE = 58
Council.GATHER_MS, Council.GIVEUP_MS, Council.LINE_MS = 45000, 90000, 4500
Council.TROUBLE_MS = 15000
Council.WAIT_MS = 60000
Council.AWAY = 2 * 1440
Council.DAYS = 14
Council.STRONG = 3
Council.V = { saw = 26, heard = 18, fair = 4, ours = 14, close = 15, trust = 0.5, kind = 0.2, fear = 0.3, enemy = 10, warned = 12,
    clears = 14, lie = 12, sorry = 6, defiant = 6 }
Council.BACK = { from = 3 * 1440, to = 40 * 1440, push = 0.9, hold = 180, resolve = 12 }
Council.now = nil
Council.last = nil
Council.count = { met = 0, let = 0, warn = 0, exile = 0, back = 0 }

local floor, min, max = math.floor, math.min, math.max
local function pe(rec, k) return Traits.personality(rec, k) end
local function name(rec) return Store.fullName(rec) end
local function isYou(who) return Lead.isYou(who) end
local function stOf(rec) return HN.RT.walk[rec.id] or { ppl = {} } end
local function pend() return Store.houses("council").pend end
local function setPend(p) Store.houses("council").pend = p end
local RANK = { let = 1, warn = 2, exile = 3 }

function Council.others(gid, by)
    local l = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = id ~= by and Store.get(id) or nil
        if r ~= nil and not r.dead and r.held == nil and r.x ~= nil then l[#l + 1] = r end
    end
    table.sort(l, function(a, b) return tostring(a.id) < tostring(b.id) end)
    return l
end

function Council.points(o, d, vic, p, gid, now)
    local V = Council.V
    local v = p.j == "first" and V.fair or p.by == nil and V.saw or V.heard * min(1, (p.sure or 1) * 1.2)
    if d.grp ~= nil and d.grp == gid or d.hh ~= nil and d.hh == o.hh then v = v + V.ours end
    for _, g in ipairs(o.gone or {}) do if g.id == vic and g.close then v = v + V.close break end end
    if d.grp ~= nil and d.grp ~= gid and Group.get(d.grp) ~= nil then
        local s = Group.standing(gid, d.grp, now)
        if s ~= nil and (s.word == "odds" or s.word == "enemies") then v = v - V.enemy end
    end
    local t = Bond.trust(o, d.by, now) + Grudge.level(o, d.by, now)
    v = v - max(-20, min(40, t)) * V.trust + (pe(o, "kindness") - 50) * V.kind - Bond.fear(o, d.by, now) * V.fear
    local a = Store.get(d.by)
    if a ~= nil and a.warned ~= nil then v = v + V.warned end
    return v
end

function Council.plea(rec, d)
    if d.first then return "first" end
    local st = stOf(rec)
    if Grey.over(rec, st, "council.lie", 45 - pe(rec, "honesty"), 6, HN.now()) then return "first" end
    if Grey.over(rec, st, "council.defiant", (pe(rec, "pride") + pe(rec, "temper")) / 2 - pe(rec, "kindness") * 0.3 - 45, 6, HN.now()) then return "defiant" end
    return "sorry"
end

function Council.vote(gid, l, d, vic, plea, now)
    local V = Council.V
    local says, voice = Group.says(gid, now).v, Group.voice(gid, now)
    local strong = Ways.of(gid, "say", now) == "strong"
    local fair, foul, tale = false, false, nil
    for _, o in ipairs(l) do
        local p = Deeds.knows(o, vic)
        if p ~= nil and p.by == nil then
            if p.j == "first" then fair = true else foul = true end
            tale = tale or p
        end
    end
    local sum, n, votes = 0, 0, {}
    for i, o in ipairs(l) do
        local p = Deeds.knows(o, vic) or { by = "told", j = tale ~= nil and tale.j or nil, sure = tale ~= nil and 0.8 or 0.5 }
        local v = Council.points(o, d, vic, p, gid, now)
        local saw = p.by == nil
        if plea == "first" and p.j ~= "first" then
            if saw then v = v + V.lie
            else
                local believes = 0.5 + Bond.trust(o, d.by, now) / 60 + (fair and 0.4 or 0) - (foul and 0.5 or 0)
                v = v - V.clears * max(0, min(1, believes))
            end
        elseif plea == "sorry" then v = v - V.sorry - (pe(o, "kindness") - 50) * 0.1
        elseif plea == "defiant" then v = v + V.defiant end
        local w = (says[o.id] or 1) * (strong and o.id == voice and Council.STRONG or 1)
        sum, n = sum + v * w, n + w
        votes[i] = { id = o.id, v = v, lied = plea == "first" and saw and p.j ~= "first" or nil }
    end
    return n > 0 and sum / n or 0, votes
end
function Council.wish(v) return v >= Council.EXILE and "exile" or v >= Council.WARN and "warn" or "let" end
local function decide(avg, l)
    local r = l[1]
    if Grey.over(r, stOf(r), "council.exile", avg - Council.EXILE, Council.GREY, HN.now()) then return "exile" end
    if Grey.over(r, stOf(r), "council.warn", avg - Council.WARN, Council.GREY, HN.now()) then return "warn" end
    return "let"
end
local function speaker(gid, l, now)
    local says, best = Group.says(gid, now).v, nil
    for _, o in ipairs(l) do if best == nil or (says[o.id] or 0) > (says[best.id] or 0) then best = o end end
    return best
end

function Council.exile(rec, gid, votes, key)
    local h = rec.home or Group.home(gid) or rec
    local e = { at = Places.now(), x = floor(h.x), y = floor(h.y), z = h.z or 0, hh = rec.hh, ids = {}, you = key }
    local along = {}
    for _, t in ipairs(votes) do
        local o = Store.get(t.id)
        if o ~= nil and Council.wish(t.v) == "exile" then
            e.ids[#e.ids + 1] = o.id
            Grudge.add(rec, o.id, max(6, 20 + (pe(rec, "pride") - 50) * 0.3 + (pe(rec, "temper") - 50) * 0.3) * Bond.forgive(rec, o.id), nil, { k = "struck", what = "having them sent away" })
        elseif o ~= nil and Council.wish(t.v) == "let" and Grey.over(o, stOf(o), "council.with", Bond.love(o, rec.id) + (pe(o, "loyalty") - 50) * 0.3 - 22, 4, HN.now()) then
            along[#along + 1] = o
        end
    end
    if key ~= nil then Grudge.add(rec, key, 25 * Bond.forgive(rec, key), nil, { k = "struck", what = "sending them away" }) end
    if rec.party ~= nil then Party.leave(rec, "they were sent away", true) end
    HN.tryOnce("council.takeOver", HN.Role.takeOver, rec.id)
    if rec.hh ~= nil then House.leave(rec, "they were sent away", true, "exile") end
    rec.home, rec.exile = nil, e
    for _, o in ipairs(along) do
        if o.party ~= nil then Party.leave(o, "goes with " .. name(rec), true) end
        if o.hh ~= nil then House.leave(o, "goes with somebody else now", true) end
        o.home = nil
        Party.join(o, rec.id, "love")
        HN.log(name(o) .. " goes with " .. name(rec))
    end
    local now = Places.now()
    local x, y = Travel.ahead(rec, rec.x, rec.y, 600, false, rec.x, rec.y, now)
    if x ~= nil then Travel.start(rec, "roam", x, y, {}, now) end
    Group.touch()
    Goals.news(rec.id)
    HN.log(name(rec) .. " is sent away by " .. Group.name(gid) .. " (" .. #along .. " go along)")
    if HN.proof ~= nil then HN.proof("sent away by their group", rec, #e.ids .. " wanted it") end
    return along
end
local welcome = House.welcome
House.welcome = function(id, host, guest)
    if guest ~= nil and guest.exile ~= nil and id ~= nil and guest.exile.hh == id then return false, host ~= nil and host.id or nil end
    return welcome(id, host, guest)
end

function Council.settle(gid, vic, d, votes, what, avg, key)
    d.done = d.done or {}
    d.done[gid] = what
    Council.count[what] = Council.count[what] + 1
    Council.last = { vic = vic, by = d.by, what = what, avg = avg, votes = votes, you = key }
    HN.log(Group.name(gid) .. " settle the killing of " .. tostring(d.vn) .. " by " .. tostring(d.n) .. ": " .. what .. " (" .. HN.round(avg or 0) .. ")")
    if HN.proof ~= nil then HN.proof("a killing was judged", Store.get(votes[1] ~= nil and votes[1].id or ""), what) end
    local rec = Store.get(d.by)
    for _, t in ipairs(votes) do
        local o = Store.get(t.id)
        if o ~= nil then
            if t.lied then Grudge.add(o, d.by, 5, nil, { k = "struck", what = "lying to everybody about it" }) end
            local gap = RANK[what] - RANK[Council.wish(t.v)]
            if what ~= "exile" and gap >= 0 then Grudge.mend(o, d.by, what == "warn" and 10 or 6) end
            if key ~= nil then
                if gap == 0 then Bond.deed(o, key, "word", "you", nil, nil, { words = "settled it fairly" })
                else Grudge.add(o, key, 3 * math.abs(gap) * Bond.forgive(o, key), nil, { k = "struck", what = gap < 0 and "letting a killing go" or "being too hard on " .. tostring(d.n) }) end
            end
        end
    end
    if rec ~= nil then
        if what == "warn" then rec.warned = { at = Places.now(), n = (rec.warned ~= nil and rec.warned.n or 0) + 1 }
        elseif what == "exile" then Council.exile(rec, gid, votes, key) end
        return what
    end
    if isYou(d.by) and what == "exile" then
        if not Group.youLead(gid) then
            HN.tryOnce("council.youOut", Recruit.youLeave, d.by)
        else
            for _, t in ipairs(votes) do
                local o = Store.get(t.id)
                if o ~= nil and Council.wish(t.v) == "exile" then
                    if o.party ~= nil then Party.leave(o, "will not live with a killer", true) end
                    if o.hh ~= nil then House.leave(o, "will not live with a killer", true, "council") end
                end
            end
        end
    end
    return what
end

local function you() local p = getSpecificPlayer(0) if p == nil or p:isDead() then return nil end return p, Grudge.key(p) end
local function bodyNear(id, x, y, z)
    local b = HN.RT.bodies[id]
    return b ~= nil and floor(b:getZ()) == z and HN.dist2(b:getX(), b:getY(), x, y) <= Council.R * Council.R and b or nil
end

function Council.place(gid, d, l)
    local h = Group.home(gid)
    local p, key = you()
    local mine = false
    for _, k in ipairs(Group.keys(gid)) do if k == key then mine = true end end
    if h == nil then h = mine and { x = p:getX(), y = p:getY(), z = p:getZ() } or l[1] end
    local x, y, z = floor(h.x), floor(h.y), floor(h.z or 0)
    if mine then
        if p:getVehicle() ~= nil or HN.dist2(p:getX(), p:getY(), x, y) > Council.R * Council.R then return nil end
        x, y, z = floor(p:getX()), floor(p:getY()), floor(p:getZ())
    end
    if not isYou(d.by) and bodyNear(d.by, x, y, z) == nil then return nil end
    local ids = {}
    for _, o in ipairs(l) do
        local st = HN.RT.walk[o.id]
        if bodyNear(o.id, x, y, z) ~= nil and not st.asleep and not st.fleeing and st.feud == nil then ids[#ids + 1] = o.id end
    end
    if #ids * 2 < #l or #ids == 0 then return nil end
    return x, y, z, ids
end

local function drop(why, hours)
    local c = Council.now
    Council.now = nil
    if c == nil then return end
    if hours ~= nil then c.d.again = Places.now() + hours * 60 end
    for id in pairs(c.ids) do Goals.news(id) end
    HN.log("The meeting is over: " .. why)
end
Council.drop = drop

function Council.begin(gid, vic, d, l, x, y, z, ids)
    local _, key = you()
    local c = { gid = gid, vic = vic, d = d, x = x, y = y, z = z, ids = {}, n = 0, at = HN.now(), stage = "gather", acc = isYou(d.by),
        judge = not isYou(d.by) and Group.youLead(gid) and key or nil }
    for i, id in ipairs(ids) do c.ids[id] = i c.n = c.n + 1 end
    if not c.acc then c.ids[d.by] = 0 end
    Council.now = c
    Council.count.met = Council.count.met + 1
    for id in pairs(c.ids) do Goals.news(id) end
    local s = speaker(gid, l, Group.now())
    if s ~= nil then Missed.say(s, c.acc and "council.callyou" or "council.call", Council.words(d)) end
    HN.log(Group.name(gid) .. " come together about the killing of " .. tostring(d.vn) .. " by " .. tostring(d.n))
    return c
end
function Council.words(d)
    local a = Store.get(d.by)
    return { accused = a ~= nil and tostring(a.first) or tostring(d.n), victim = tostring(d.vn) }
end

local function here(c)
    local l = {}
    for _, o in ipairs(Council.others(c.gid, c.d.by)) do if c.ids[o.id] ~= nil and HN.RT.bodies[o.id] ~= nil then l[#l + 1] = o end end
    return l
end
local function script(c, l)
    local q, d = {}, c.d
    local function add(id, t) q[#q + 1] = { id = id, t = "council." .. t } end
    local sp = speaker(c.gid, l, Group.now())
    c.sp = sp.id
    add(sp.id, c.acc and "openyou" or "open")
    local saw = nil
    for _, o in ipairs(l) do local p = Deeds.knows(o, c.vic) if saw == nil and p ~= nil and p.by == nil then saw = { o = o, p = p } end end
    if saw ~= nil then add(saw.o.id, saw.p.j == "first" and "sawfair" or "sawfoul") else add(l[#l].id, "heard") end
    if c.acc then return q end
    local a = Store.get(d.by)
    c.plea = Council.plea(a, d)
    add(d.by, "plea" .. c.plea)
    c.avg, c.votes = Council.vote(c.gid, l, d, c.vic, c.plea, Group.now())
    c.what = decide(c.avg, l)
    local n = 0
    for _, t in ipairs(c.votes) do
        if n < 3 and t.id ~= sp.id then n = n + 1 add(t.id, t.lied and "liar" or "for" .. Council.wish(t.v)) end
    end
    if c.judge == nil then
        add(sp.id, "end" .. c.what)
        add(d.by, c.what == "exile" and "goes" or "stays")
    end
    return q
end

function Council.step()
    local c = Council.now
    if c == nil then return end
    local now = HN.now()
    if not c.acc and (Store.get(c.d.by) == nil or HN.RT.bodies[c.d.by] == nil) then return drop("the one it was about is gone", 6) end
    local l = here(c)
    if #l == 0 then return drop("nobody is left", 6) end
    local trouble = false
    for id in pairs(c.ids) do
        local st = HN.RT.walk[id]
        if st ~= nil and (st.fleeing or st.feud ~= nil or st.down ~= nil) then trouble = true end
    end
    if trouble then
        c.badAt = c.badAt or now
        if now - c.badAt >= Council.TROUBLE_MS then return drop("something else came first", 3) end
        c.at = c.at + 500
        return
    end
    c.badAt = nil
    if c.stage == "gather" then
        local there = 0
        for id in pairs(c.ids) do local st = HN.RT.walk[id] if st ~= nil and st.goal ~= nil and st.goal.name == "meeting" and st.goal.there then there = there + 1 end end
        local all = 0
        for _ in pairs(c.ids) do all = all + 1 end
        if there >= all or now - c.at >= Council.GATHER_MS and there * 2 >= all then
            c.stage, c.q, c.qi, c.lineAt = "talk", script(c, l), 1, now
        elseif now - c.at >= Council.GIVEUP_MS then return drop("too few came", 6) end
        return
    end
    if c.stage == "talk" then
        if now < c.lineAt then return end
        local e = c.q[c.qi]
        if e ~= nil then
            c.qi, c.lineAt, c.speaks = c.qi + 1, now + Council.LINE_MS, e.id
            local r = Store.get(e.id)
            if r ~= nil then Missed.say(r, e.t, Council.words(c.d)) end
            return
        end
        if c.acc or c.judge ~= nil then
            setPend({ gid = c.gid, vic = c.vic, sp = c.sp, kind = c.acc and "plea" or "judge", you = c.judge or c.d.by, at = Places.now(), lean = c.what, avg = c.avg, votes = c.votes })
            c.stage, c.waitAt = "wait", now
            Goals.news(c.sp)
            return
        end
        local gid, vic, d, votes, what, avg = c.gid, c.vic, c.d, c.votes, c.what, c.avg
        drop("it is settled")
        Council.settle(gid, vic, d, votes, what, avg)
        return
    end
    if pend() == nil then return drop("it is settled") end
    if now - c.waitAt >= Council.WAIT_MS then return drop("they wait for your answer") end
end
Sched:add({ name = "council.step", every = 500, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS, fn = function() HN.tryOnce("council.step", Council.step) end, why = "a meeting: who has come, whose turn it is to speak. One compare while there is none" })

function Council.spot(c, i, from)
    local mid = getCell():getGridSquare(c.x, c.y, c.z)
    local _, b = Places.buildingOf(mid)
    for _, r in ipairs({ 2.5, 1.8, 1.2 }) do
        for k = 0, 3 do
            local a = (i / (c.n + 1) + k * 0.07) * 6.2832
            local f = HN.Body.freeNear(floor(c.x + 0.5 + math.cos(a) * r), floor(c.y + 0.5 + math.sin(a) * r), c.z, 0)
            if f ~= nil then
                local _, fb = Places.buildingOf(f)
                if fb == b and (mid == nil or HN.Tend.open(mid, f)) and (from == nil or HN.dist2(f:getX() + 0.5, f:getY() + 0.5, from.x, from.y) > 1.8 * 1.8) then return f end
            end
        end
    end
    return HN.Body.freeNear(c.x, c.y, c.z)
end
function Council.with(c, sq)
    local mid = getCell():getGridSquare(c.x, c.y, c.z)
    return select(2, Places.buildingOf(mid)) == select(2, Places.buildingOf(sq))
end

local function called(rec)
    local c = Council.now
    return c ~= nil and c.ids[rec.id] ~= nil and not (c.stage == "wait" and c.sp == rec.id) and c or nil
end
Goals.add({
    name = "meeting", word = "the meeting", keep = 12,
    score = function(rec, st) if Council.now == nil or st == nil or st.asleep or called(rec) == nil then return 0 end return Council.SCORE end,
    setOut = function() return "goes to the meeting" end,
    own = function(body, rec, st, g, now)
        local c = called(rec)
        if c == nil then return "leaves the meeting" end
        if g.there then
            local s = c.speaks ~= nil and c.speaks ~= rec.id and HN.RT.bodies[c.speaks] or nil
            if s ~= nil then body:faceLocationF(s:getX(), s:getY()) else body:faceLocationF(c.x + 0.5, c.y + 0.5) end
            return nil
        end
        if g.sx == nil then
            local f = Council.spot(c, c.ids[rec.id] or 0)
            if f == nil then g.there = true return nil end
            g.sx, g.sy = f:getX(), f:getY()
        end
        local there = Cull.to(body, rec, st, g, g.sx, g.sy, c.z, 1.6)
        if there == true and (g.again or 0) < 3 and not Council.with(c, body:getCurrentSquare()) then
            g.again = (g.again or 0) + 1
            local f = Council.spot(c, (c.ids[rec.id] or 0) + g.again, { x = body:getX(), y = body:getY() })
            if f ~= nil then g.sx, g.sy, g.legX = f:getX(), f:getY(), nil return nil end
        end
        if there ~= nil then g.there = true end
        return nil
    end,
})

Council.SEEK, Council.SEEK_R = 57, 3
local function seeks(rec, st)
    local p = pend()
    if p == nil or p.sp ~= rec.id or st == nil or st.asleep or st.toYou ~= nil or st.seesPlayer == true then return nil end
    local you1, key = you()
    if you1 == nil or key ~= p.you or you1:getVehicle() ~= nil then return nil end
    local body, x, y, z = HN.RT.bodies[rec.id], floor(you1:getX()), floor(you1:getY()), floor(you1:getZ())
    if body == nil or bodyNear(rec.id, x, y, z) == nil then return nil end
    return x, y, z
end
Goals.add({
    name = "askyou", word = "you", keep = 5, restMin = 10,
    score = function(rec, st) if pend() == nil or seeks(rec, st) == nil then return 0 end return Council.SEEK end,
    setOut = function() return "comes looking for you" end,
    own = function(body, rec, st, g, now)
        local x, y, z = seeks(rec, st)
        if x == nil then return "has found you" end
        g.since = g.since or now
        if now - g.since > 60000 then return "can't find you" end
        if g.px == nil or HN.dist2(g.px, g.py, x, y) > 9 then
            local f = HN.Body.freeNear(x + 1, y, z, 2)
            if f == nil then return "can't get to you" end
            g.px, g.py, g.tx, g.ty = x, y, f:getX(), f:getY()
        end
        local there = Cull.to(body, rec, st, g, g.tx, g.ty, z, Council.SEEK_R)
        if there == false then return "can't get to you" end
        if there then body:faceLocationF(x + 0.5, y + 0.5) end
        return nil
    end,
})

local function expire(now)
    local p = pend()
    if p == nil then return false end
    local d = Deeds.get(p.vic)
    if d == nil or Group.get(p.gid) == nil or Store.get(p.sp) == nil or p.kind == "judge" and Store.get(d.by) == nil then setPend(nil) return false end
    if now - p.at < Council.AWAY then return true end
    local l = Council.others(p.gid, d.by)
    setPend(nil)
    if #l == 0 then return false end
    local avg, votes = Council.vote(p.gid, l, d, p.vic, p.kind == "plea" and "silent" or nil, now)
    local what = decide(avg, l)
    Council.settle(p.gid, p.vic, d, votes, what == "exile" and "warn" or what, avg)
    return false
end

function Council.consider(gid, vic, d, now)
    local l = Council.others(gid, d.by)
    local mine = Group.isYours(gid)
    if #l + (mine and not isYou(d.by) and 1 or 0) < 2 or #l == 0 then return "too few" end
    local n, sum = 0, 0
    for _, o in ipairs(l) do
        local p = Deeds.knows(o, vic)
        if p ~= nil then n, sum = n + 1, sum + Council.points(o, d, vic, p, gid, now) end
    end
    if n * 2 < #l or n == 0 then return "not known" end
    if sum / n < Council.CALL then
        d.done = d.done or {}
        d.done[gid] = "nobody minds"
        HN.log(Group.name(gid) .. " know that " .. tostring(d.n) .. " killed " .. tostring(d.vn) .. ", and leave it at that")
        return "nobody minds"
    end
    local h = HN.hourOfDay()
    if h < Council.DAY[1] or h > Council.DAY[2] then return "at night" end
    d.wait = d.wait or {}
    d.wait[gid] = d.wait[gid] or now
    local x, y, z, ids = Council.place(gid, d, l)
    if x ~= nil then Council.begin(gid, vic, d, l, x, y, z, ids) return "meets" end
    if isYou(d.by) then return "waits for you" end
    local loaded = HN.RT.bodies[d.by] ~= nil
    for _, o in ipairs(l) do if HN.RT.bodies[o.id] ~= nil then loaded = true end end
    if (mine or loaded) and now - d.wait[gid] < Council.AWAY then return "waits" end
    local a = Store.get(d.by)
    local avg, votes = Council.vote(gid, l, d, vic, Council.plea(a, d), now)
    local what = decide(avg, l)
    if mine and what == "exile" then what = "warn" end
    Council.count.met = Council.count.met + 1
    Council.settle(gid, vic, d, votes, what, avg)
    return "on paper"
end

function Council.hour(now)
    if not Council.ON or not Store.ready() then return end
    now = now or Group.now()
    if expire(now) or Council.now ~= nil then return end
    local list = {}
    for vic, d in pairs(Deeds.all()) do
        if now - d.at >= Council.CALM and now - d.at <= Council.DAYS * 1440 and (d.again == nil or now >= d.again) then list[#list + 1] = vic end
    end
    table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
    for i = 1, #list do
        local d = Deeds.get(list[i])
        local a = not isYou(d.by) and Store.get(d.by) or nil
        local gid = nil
        if isYou(d.by) or a ~= nil and a.held == nil then gid = Group.of(d.by) end
        if gid ~= nil and not (d.done ~= nil and d.done[gid] ~= nil) then
            HN.tryOnce("council.consider", Council.consider, gid, list[i], d, now)
            if Council.now ~= nil then return end
        end
    end
end
Group.onHour(function(now) Council.hour(now) end)

local function mine(c, kind)
    local p = pend()
    return Council.ON and p ~= nil and p.kind == kind and p.sp == c.id and p.you == c.who and Deeds.get(p.vic) ~= nil and p or nil
end
Thread.facts["council.judge"] = function(c) return mine(c, "judge") ~= nil end
Thread.facts["council.plea"] = function(c) return mine(c, "plea") ~= nil end
local function leans(k) return function(c) local p = mine(c, "judge") return p ~= nil and p.lean == k end end
local function came(k) return function() return Council.last ~= nil and Council.last.what == k end end
Thread.facts["council.leanlet"] = leans("let")
Thread.facts["council.outlet"] = came("let")
Thread.facts["council.leanwarn"] = leans("warn")
Thread.facts["council.outwarn"] = came("warn")
Thread.facts["council.leanexile"] = leans("exile")
Thread.facts["council.outexile"] = came("exile")
Thread.facts["council.truth"] = function(c) local p = mine(c, "plea") return p ~= nil and Deeds.get(p.vic).first == true end
Thread.facts["council.yourhouse"] = function(c) local gid = Group.of(c.who) return gid ~= nil and Group.youLead(gid) end
local function said(c, k)
    local p = pend()
    local d = p ~= nil and Deeds.get(p.vic) or nil
    return d ~= nil and Council.words(d)[k] or nil
end
Thread.slots["accused"] = function(c) return said(c, "accused") end
Thread.slots["victim"] = function(c) return said(c, "victim") end
function Council.answer(key, word)
    local p, now = pend(), Group.now()
    local d = p ~= nil and p.you == key and Deeds.get(p.vic) or nil
    if d == nil then return nil end
    setPend(nil)
    if p.kind == "judge" then return Council.settle(p.gid, p.vic, d, p.votes or {}, word, p.avg, key) end
    local l = Council.others(p.gid, d.by)
    if #l == 0 then return nil end
    local avg, votes = Council.vote(p.gid, l, d, p.vic, word, now)
    return Council.settle(p.gid, p.vic, d, votes, decide(avg, l), avg)
end
Thread.effects["council"] = function(c, word) Council.answer(c.who, word) end

function Council.target(rec)
    local e = rec.exile
    if e == nil then return nil end
    for _, id in ipairs(e.ids) do
        local o = Store.get(id)
        if o ~= nil and o.home ~= nil and HN.dist2(o.home.x, o.home.y, e.x, e.y) <= 400 then return id end
    end
    return nil
end
function Council.push(rec, id)
    return (pe(rec, "temper") - 50) * 0.3 + (pe(rec, "pride") - 50) * 0.3 + (pe(rec, "nerve") - 50) * 0.2 - (pe(rec, "kindness") - 50) * 0.4 + 15 + Grudge.level(rec, id) * Council.BACK.push
end
local reasons = Travel.reasonHook
Travel.reasonHook = function(rec, st, now, add)
    if reasons ~= nil then reasons(rec, st, now, add) end
    local e = rec.exile
    if not Council.ON or e == nil or e.done or now - e.at < Council.BACK.from or now - e.at > Council.BACK.to then return end
    local id = Council.target(rec)
    if id ~= nil then add("payback", Council.push(rec, id), e.x, e.y, { who = id, back = rec.home ~= nil }) end
end
Travel.WHY.payback = "to settle something with those who sent them away"
Travel.thereBy.payback = function(rec, tv, now)
    local e = rec.exile
    if e == nil then return false end
    local id = Council.target(rec)
    e.done = true
    rec.tv = { why = "payback", st = "stay", til = now + Council.BACK.hold, x = tv.x, y = tv.y, at = tv.at, back = tv.back }
    if id == nil then return true end
    Council.count.back = Council.count.back + 1
    e.pay = now
    Goals.news(rec.id)
    HN.log(name(rec) .. " is back where they were sent away from")
    if HN.proof ~= nil then HN.proof("one who was sent away came back", rec, name(Store.get(id))) end
    local o = Store.get(id)
    if HN.RT.bodies[rec.id] == nil and HN.RT.bodies[id] == nil and not (o.grp ~= nil and Group.isYours(o.grp)) then
        local function might(r) return Health.overall(r) * 0.4 + (pe(r, "nerve") - 50) * 0.3 + (r == o and 12 or 0) + ZombRand(30) end
        local win = might(rec) > might(o)
        local loser, winner = win and o or rec, win and rec or o
        Health.wound(loser, Health.hitPart(), "cu", Health.now(), nil, "a blow")
        Grudge.add(loser, winner.id, 26, nil, { k = "struck", what = win and "coming back for them" or "beating them off" })
        if win then Grudge.mend(rec, id, 15) else Grudge.add(o, rec.id, 18, nil, { k = "struck", what = "coming back for them" }) end
        e.pay = nil
        HN.log("Far away, " .. name(rec) .. " goes for " .. name(o) .. ": " .. name(loser) .. " is hurt")
    end
    return true
end
local reason = Feud.reason
Feud.reason = function(rec, st, o, ost, d)
    local e = rec.exile
    if e ~= nil and e.pay ~= nil then
        if Places.now() - e.pay > Council.BACK.hold then e.pay = nil
        else for _, id in ipairs(e.ids) do if id == o.id then return "grudge", "being sent away" end end end
    end
    if reason ~= nil then return reason(rec, st, o, ost, d) end
    return nil
end

Council.HUNT, Council.HUNT_R, Council.HUNT_MS = 56, 7, 6000
local function hunts(rec, st)
    local e = rec.exile
    if e == nil or e.pay == nil or st == nil or st.asleep or st.feud ~= nil or Places.now() - e.pay > Council.BACK.hold then return false end
    for _, id in ipairs(e.ids) do
        local q = st.ppl ~= nil and st.ppl[id] or nil
        if q ~= nil and HN.now() - q.at < 3000 then return false end
    end
    return true
end
Goals.add({
    name = "hunt", word = "somebody", keep = 5, restMin = 5,
    score = function(rec, st, nowMin, x, y)
        if rec.exile == nil or rec.exile.pay == nil or HN.dist2(x, y, rec.exile.x, rec.exile.y) > Council.R * Council.R or not hunts(rec, st) then return 0 end
        return Council.HUNT
    end,
    setOut = function() return "goes through the house, looking for somebody" end,
    own = function(body, rec, st, g, now)
        if not hunts(rec, st) then return "is done looking" end
        local e = rec.exile
        if g.tx == nil or g.there ~= nil and now - g.there > Council.HUNT_MS / 3 or now - g.legAt > Council.HUNT_MS * 2 then
            g.n = (g.n or 0) + 1
            if g.n > 12 then return "finds nobody" end
            local r = g.n == 1 and 0 or Council.HUNT_R
            local f = HN.Body.freeNear(e.x + (r > 0 and ZombRand(2 * r + 1) - r or 0), e.y + (r > 0 and ZombRand(2 * r + 1) - r or 0), e.z or 0, 2)
            g.legAt, g.there = now, nil
            if f == nil then g.tx = nil return nil end
            g.tx, g.ty, g.legX = f:getX(), f:getY(), nil
        end
        local there = Cull.to(body, rec, st, g, g.tx, g.ty, e.z or 0, 1.5)
        if there == false then g.tx = nil g.legAt = now return nil end
        if there and g.there == nil then
            g.there = now
            body:faceLocationF(e.x + 0.5 + (ZombRand(3) - 1) * 4, e.y + 0.5 + (ZombRand(3) - 1) * 4)
        end
        return nil
    end,
})

local resolve = Feud.resolve
Feud.resolve = function(rec, o, kind)
    local v = resolve ~= nil and resolve(rec, o, kind) or 0
    if kind == "grudge" and rec.exile ~= nil and rec.exile.pay ~= nil then v = v + Council.BACK.resolve end
    return v
end
local better = Feud.thinksBetter
Feud.thinksBetter = function(body, rec, st, o)
    if better ~= nil then better(body, rec, st, o) end
    if rec.exile == nil or rec.exile.pay == nil then return end
    rec.exile.pay = nil
    Council.count.turned = (Council.count.turned or 0) + 1
    Missed.say(rec, "council.nottoday", {})
    HN.log(name(rec) .. " came to settle it with " .. name(o) .. ", and thinks better of it")
    if rec.tv ~= nil and rec.tv.why == "payback" then
        local now = Places.now()
        local back = rec.tv.back and rec.home ~= nil
        rec.tv = nil
        local x, y = nil, nil
        if back then x, y = rec.home.x, rec.home.y else x, y = Travel.ahead(rec, rec.x, rec.y, 600, false, rec.x, rec.y, now) end
        if x ~= nil then Travel.start(rec, back and "home" or "roam", x, y, {}, now) end
    end
    Goals.news(rec.id)
end

function Council.reset() Council.now = nil end
Events.OnGameStart.Add(function() Council.now, Council.last = nil, nil end)

do
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["council.judge"] == nil then Thread.load(true) end
end

return Council
