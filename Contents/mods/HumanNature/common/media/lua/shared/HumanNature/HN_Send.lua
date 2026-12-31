local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Travel = require "HumanNature/HN_Travel"
local House = require "HumanNature/HN_House"
local Mission = require "HumanNature/HN_Mission"
local Marks = require "HumanNature/HN_Marks"
local Route = require "HumanNature/HN_Route"
local Stock = require "HumanNature/HN_Stock"
local Pack = require "HumanNature/HN_Pack"
local Party = require "HumanNature/HN_Party"
local Radio = require "HumanNature/HN_Radio"
local Air = require "HumanNature/HN_Air"
local Missed = require "HumanNature/HN_Missed"
local Missions = require "HumanNature/HN_Missions"

local Send = {}
HN.Send = Send

Send.KINDS = { "scavenge", "scout" }
Send.FOCUS = { "food", "meds", "arms", "tools", "mats", "clothes" }
Send.SIZES = { 30, 60, 110 }
Send.GONE = { 720, 1440, 2880, 4320, 7200 }
Send.MOST = 2
Send.EAR = 25
Send.NEAR = 40
Send.STAY = { scout = 60, scavenge = 180 }
Send.GO = { base = 12, trust = 0.8, nerve = 0.3, kindness = 0.1, mate = 8, night = 5, tired = 9, hungry = 8, hurt = 0.4, thick = 10, food = 9, foodMost = 24, weapon = 9, scout = 0, scavenge = 4 }
Send.DISTRUST = -6
Send.YOU, Send.YOU_TRUST = 12, 0.4
Send.MATE = 14
Send.LIKES = 6
Send.CARRY = 0.5
Send.CARRY_DAYS = 3
Send.GREY = 5
Send.AGAIN = 180
Send.LATE = 60
Send.TELL_R = 12
Send.FORGET = 14 * 1440
Send.CLOSE = 15
Send.OWN_R = 25
Send.OWN_BACK = 60
Send.OWN_DEAD = { 4, 12, 30 }
Send.STEP_MS = 2000
Send.ANSWER_MS = 2500
Send.HUSH_MS = 9000
Send.LONGER = 720
Send.HAUL = { 0.75, 0.4 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function T(k, ...) return getText("IGUI_HNM_" .. k, ...) end
local function you() return getSpecificPlayer(0) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function asked() return Store.houses("asked") end
local function own() return Store.houses("ownrun") end

function Send.people(player, kind)
    local key, out = Grudge.key(player), {}
    for id, r in pairs(Store.records()) do
        if not r.dead and r.x ~= nil and (House.with(r, key) or r.party ~= nil and r.party.w == key) then
            local ok, no = Mission.can(kind, r, key)
            local b = HN.RT.bodies[id]
            if ok and (b == nil or HN.dist2(r.x, r.y, player:getX(), player:getY()) > Send.EAR * Send.EAR) then ok, no = false, "away" end
            out[#out + 1] = { r = r, no = not ok and no or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.no == nil) ~= (b.no == nil) then return a.no == nil end
        return a.r.id < b.r.id
    end)
    return out
end

function Send.lacks(rec, gone)
    local h, n = Stock.have(rec), nil
    local days = min(Send.CARRY_DAYS, gone / 1440)
    local want = days * Pack.FOOD_DAY * Send.CARRY
    if days >= 1 and h.food < want then n = { food = max(1, floor((want - h.food) / (Pack.FOOD_DAY * Send.CARRY) + 0.5)) } end
    if h.weapon == 0 then n = n or {} n.weapon = true end
    return n
end
function Send.weigh(rec, key, o)
    local G = Send.GO
    local trust = Bond.trust(rec, key)
    local v = G.base + (G[o.k] or 0) + trust * G.trust + (pe(rec, "kindness") - 50) * G.kindness
    local why, most = "trust", max(0, -trust * G.trust)
    local function less(n, w)
        if n <= 0 then return end
        v = v - n
        if n > most then why, most = w, n end
    end
    less(max(0, floor(o.gone / 1440 + 0.4)) * G.night * (150 - pe(rec, "nerve")) / 100, "long")
    less(max(0, Needs.level(rec, "fatigue")) * G.tired, "tired")
    less(max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"), 0) * G.hungry, "hungry")
    if rec.hp ~= nil then less((100 - HN.Health.overall(rec)) * G.hurt, "hurt") end
    local nerve = (pe(rec, "nerve") - 50) * G.nerve
    if nerve > 0 then v = v + nerve else less(-nerve, "scared") end
    for i = 1, rec.news ~= nil and #rec.news or 0 do
        local p = rec.news[i]
        if p.k == "thick" and not p.f and HN.dist2(p.x, p.y, o.x, o.y) <= 150 * 150 then less(G.thick * (p.n or 1) * HN.News.belief(p), "scared") break end
    end
    local n, cost = Send.lacks(rec, o.gone), 0
    if n ~= nil then cost = (n.food ~= nil and min(G.foodMost, n.food * G.food) or 0) + (n.weapon and G.weapon or 0) end
    return v, cost, why, n, trust
end
function Send.answer(rec, key, o, mates, about)
    local v, cost, why, need, trust = Send.weigh(rec, key, o)
    if trust < Send.DISTRUST then return { a = "no", why = "trust" } end
    local liked = false
    for i = 1, mates ~= nil and #mates or 0 do
        if mates[i] ~= rec.id then
            if Bond.trust(rec, mates[i]) >= Send.LIKES then liked = true end
            v = v + Send.GO.mate
        end
    end
    if liked then v = v + Send.MATE - Send.GO.mate end
    v = v - Grey.line(rec, HN.RT.walkState(rec.id), "send." .. o.k, Send.GREY, HN.now())
    if v - cost > 0 then return { a = "yes", need = need } end
    if v > 0 then return { a = "need", need = need } end
    if not liked then
        for i = 1, about ~= nil and #about or 0 do
            if about[i] ~= rec.id and Bond.trust(rec, about[i]) >= Send.LIKES and v + Send.MATE > cost then return { a = "mate", mate = about[i] } end
        end
    end
    if v + Send.YOU + max(0, trust) * Send.YOU_TRUST > 0 then return { a = "you", why = why } end
    return { a = "no", why = why }
end

local function near(recs, w)
    for i = 1, #recs do if HN.dist2(recs[i].x, recs[i].y, w.ax, w.ay) > 625 then return false end end
    return true
end
function Send.ask(player, o, ids)
    local key, now = Grudge.key(player), Places.now()
    local recs, says, all = {}, {}, true
    for i = 1, min(#ids, Send.MOST) do recs[i] = Store.get(ids[i]) end
    if recs[1] == nil then return { why = "who" } end
    local h = recs[1].home
    if h ~= nil and HN.dist2(h.x, h.y, o.x, o.y) < Send.NEAR * Send.NEAR then return { why = "near" } end
    for i = 1, #recs do
        local r = recs[i]
        local ok, no = Mission.can(o.k, r, key)
        if not ok then return { why = no } end
        says[i] = { r = r, ans = Send.answer(r, key, o, ids) }
        if says[i].ans.a ~= "yes" then all = false end
    end
    if not all then return { says = says } end
    local sum = o.way ~= nil and Route.sum(o.way, recs[1], o.k, o.gone, now, nil, o.r) or nil
    local m, no = Mission.start(o.k, recs, { by = key, x = floor(o.x), y = floor(o.y), r = o.r, gone = o.gone, focus = o.k == "scavenge" and o.focus or nil, look = o.k == "scavenge",
        route = o.k == "scavenge" and o.way ~= nil and o.way.done and near(recs, o.way) and o.way or nil, way = "foot", how = o.k == "scout" and (o.how or "pass") or nil,
        stay = sum ~= nil and sum.there and max(30, floor(sum.stay - sum.look)) or Send.STAY[o.k] })
    if m == nil then return { why = no } end
    m.gone, m.focus, m.way = m.gone or o.gone, m.focus or o.focus, m.way or "foot"
    if o.k == "scout" then m.how = m.how or o.how or "pass" end
    if Air.yourSet ~= nil then
        local set = Air.yourSet()
        for i = 1, #recs do if set ~= nil then HN.tryOnce("send.channel", Radio.meetYours, recs[i], set.ch) end end
    end
    local names, who = {}, {}
    for i = 1, #recs do names[i], who[i] = HN.Talk.nameFor(recs[i], player), recs[i].id end
    asked()[m.id] = { id = m.id, key = key, who = names, ids = who, k = o.k, how = m.how, focus = o.focus, r = o.r, gone = o.gone, x = m.x, y = m.y, at = m.at, due = floor(m.at + o.gone),
        turn = sum ~= nil and floor(sum.turn or sum.leave) or nil, path = o.way ~= nil and o.way.path ~= nil and Route.keep(o.way.path) or nil, st = "out" }
    Store.recount("asked")
    Marks.touch()
    return { ok = true, m = m, says = says }
end
function Send.along(player, o, ids)
    local key = Grudge.key(player)
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil and r.party == nil then Party.join(r, key, "mission") end
    end
    Send.go(player, o.k, o.x, o.y, o.r)
end

function Send.waiting(key)
    local out = {}
    for _, a in pairs(asked()) do if a.key == key then out[#out + 1] = a end end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.id < b.id end)
    return out
end
function Send.late(a, now) return a.st ~= "home" and (now or Places.now()) > a.due + Send.LATE end
function Send.forget(id)
    if asked()[id] == nil then return false end
    asked()[id] = nil
    Store.recount("asked")
    Marks.touch()
    return true
end
Mission.onChange(function(what, m, res)
    if what ~= "over" then return end
    local a = asked()[m.id]
    if a == nil then return end
    if res == "home" then a.st, a.tell, a.early = "home", m.tell or {}, m.early or m.turned == "bare" and "bare" or nil
    else a.st = "gone" end
end)

function Send.names(l)
    if #l > 1 then return T("two", l[1], l[2]) end
    return l[1] or ""
end
local EARLY = { full = true, bare = true, danger = true, hurt = true }
function Send.report(a, player, now)
    local n, danger = 0, false
    local by = Send.names(a.who)
    if a.early ~= nil and EARLY[a.early] then HN.RT.say(player, T("early_" .. a.early, by)) end
    for i = 1, #(a.tell or {}) do
        local p = a.tell[i]
        if Marks.add(a.key, p, by, now) ~= nil then
            n = n + 1
            if Marks.BAD[p.k] then danger = true end
        end
    end
    if #(a.tell or {}) == 0 and a.k == "scout" then Marks.add(a.key, { k = "went", x = a.x, y = a.y, at = now }, by, now) end
    HN.RT.say(player, n == 0 and T("back_none", by) or n == 1 and T("back_one", by) or T(danger and "back_danger" or "back_some", by, tostring(n)))
    Send.forget(a.id)
    return n
end
local function beside(player, ids, r)
    for i = 1, #ids do
        local b, rec = HN.RT.bodies[ids[i]], Store.get(ids[i])
        if b ~= nil and rec ~= nil and not Needs.asleep(rec) and floor(b:getZ()) == floor(player:getZ()) and HN.dist2(b:getX(), b:getY(), player:getX(), player:getY()) <= r * r then return rec end
    end
    return nil
end

function Send.mine(key) return own()[key] end
function Send.go(player, kind, x, y, r)
    own()[Grudge.key(player)] = { k = kind, x = floor(x), y = floor(y), r = r, at = floor(Places.now()) }
    Store.recount("ownrun")
    Marks.touch()
end
function Send.quit(key)
    own()[key] = nil
    Store.recount("ownrun")
    Marks.touch()
end
local function noted(player, key, o, now)
    local YK, dead, food, R = HN.YouKnow, 0, false, Send.OWN_BACK * Send.OWN_BACK
    if YK ~= nil then
        for i = 1, #YK.dead do local e = YK.dead[i] if e.at >= o.there and HN.dist2(e.x, e.y, o.x, o.y) <= R then dead = dead + e.n end end
        local l = YK.mine(player).food or {}
        for i = 1, #l do
            if l[i].at >= o.there and HN.dist2(l[i].x, l[i].y, o.x, o.y) <= R then
                food = true
                Marks.add(key, { k = "food", x = l[i].x, y = l[i].y, at = now, lk = 2 }, nil, now)
            end
        end
    end
    local n = 0
    for i = 1, #Send.OWN_DEAD do if dead >= Send.OWN_DEAD[i] then n = i end end
    if n > 0 then Marks.add(key, { k = "thick", x = o.x, y = o.y, n = n, at = now, lk = o.close and 2 or 1 }, nil, now)
    elseif not food then Marks.add(key, { k = "went", x = o.x, y = o.y, at = now }, nil, now) end
    HN.RT.say(player, T("own_done"))
end

function Send.look(player, key, a, now)
    local m = Mission.get(a.id)
    local dead = Missed.book(key).dead
    for i = #a.ids, 1, -1 do
        if dead[a.ids[i]] ~= nil then
            HN.RT.say(player, T("found_dead", a.who[i]))
            table.remove(a.ids, i)
            table.remove(a.who, i)
        end
    end
    if #a.ids == 0 then
        Send.over(key, a.id)
        Send.forget(a.id)
        return
    end
    local o = Send.mine(key)
    if o ~= nil and o.mid == a.id or a.late then
        local r = beside(player, a.ids, Send.TELL_R)
        if r ~= nil then
            HN.RT.say(player, T("found", Send.names(a.who)))
            a.late, a.quiet, a.last = nil, nil, { x = floor(r.x), y = floor(r.y), at = floor(now) }
            a.due = max(a.due, floor(now + 720))
            if m ~= nil then Mission.recall(m, now) end
            Send.over(key, a.id)
            Marks.touch()
        end
    end
end
function Send.search(player, id, ids)
    local a, key = asked()[id], Grudge.key(player)
    if a == nil then return false end
    for i = 1, ids ~= nil and #ids or 0 do
        local r = Store.get(ids[i])
        if r ~= nil and r.party == nil then Party.join(r, key, "search") end
    end
    local at = a.last or a
    own()[key] = { k = "search", mid = id, x = at.x, y = at.y, at = floor(Places.now()) }
    Store.recount("ownrun")
    Marks.touch()
    return true
end
function Send.over(key, id)
    local o = own()[key]
    if o ~= nil and o.k == "search" and o.mid == id then Send.quit(key) end
end
function Send.searching(who)
    for _, o in pairs(own()) do
        local a = o.k == "search" and asked()[o.mid] or nil
        for i = 1, a ~= nil and #a.ids or 0 do if a.ids[i] == who then return true end end
    end
    return false
end
Send.youLook = Send.searching

function Send.noCall()
    local set, why = Air.yourSet()
    if set == nil then return why or "none" end
    if set.muted then return "muted" end
    return nil, set
end
function Send.reply(rec, m, a, what)
    if Air.danger(rec) then return "missions.hush" end
    local hurt = rec.hp ~= nil and HN.Health.overall(rec) < Mission.HP
    if m == nil then return hurt and "missions.hurt" or "missions.odd" end
    if what == "home" then return m.st == "back" and "missions.already" or "missions.coming" end
    if what == "longer" then
        if hurt then return "missions.hurt" end
        if m.st == "back" then return "missions.already" end
        local lim = HN.Carry.limit(rec)
        if lim > 0 and HN.Carry.load(rec) >= lim * HN.Errand.FULL then return "missions.full" end
        if max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst")) >= 2 then return "missions.hungry" end
        return "missions.longer"
    end
    if hurt then return "missions.hurt" end
    if m.st == "back" then return "missions.already" end
    if m.st == "out" then return "missions.onway" end
    local lim = HN.Carry.limit(rec)
    local share = lim > 0 and HN.Carry.load(rec) / lim or 0
    if a.k == "scout" then return "missions.looking" end
    return share >= Send.HAUL[1] and "missions.haul" or share >= Send.HAUL[2] and "missions.some" or "missions.little"
end
function Send.call(id, what)
    local a = asked()[id]
    if a == nil or a.st == "home" then return false, "home" end
    local no, set = Send.noCall()
    if no ~= nil then return false, no end
    local said = { by = a.key, x = set.x, y = set.y, z = set.z, ch = set.ch, r = set.r }
    local n = (a.calls or 0) + 1
    a.calls, a.calling, a.quiet = n, true, nil
    Marks.touch()
    local who = nil
    for i = 1, #a.ids do
        local r = Store.get(a.ids[i])
        if who == nil and r ~= nil and not r.dead and Air.hears(r, said) ~= nil then who = r end
    end
    if who ~= nil then
        Air.soon_(Send.ANSWER_MS, function()
            if asked()[id] ~= a or who.dead then return end
            local m = Mission.get(id)
            local thought = Send.reply(who, m, a, what)
            Air.speak(who, thought, { spot = HN.Where.spot(who.x, who.y) }, { kind = "check", ch = set.ch, tells = function()
                a.calling, a.quiet = nil, nil
                a.last = { x = floor(who.x), y = floor(who.y), at = floor(Places.now()), say = string.gsub(thought, "^missions%.", ""), id = who.id }
                if a.late then a.due, a.late = max(a.due, floor(Places.now() + 360)), nil end
                Marks.touch()
                if what == "check" and HN.RoadMap ~= nil then HN.RoadMap.tell(who, "air") end
            end })
            if thought == "missions.coming" and m ~= nil then Mission.recall(m) end
            if thought == "missions.longer" and m ~= nil then Send.extend(m, a) end
        end)
    end
    Air.soon_(Send.HUSH_MS, function()
        if asked()[id] == a and a.calls == n and a.calling then
            a.calling, a.quiet = nil, floor(Places.now())
            Marks.touch()
        end
    end)
    return true
end
function Send.extend(m, a)
    local ok, why = Mission.extend(m, Send.LONGER)
    if not ok then return false, why end
    a.due, a.gone = floor(m.due), m.gone
    Marks.touch()
    return true
end
function Send.heard(id, how)
    local a = asked()[id]
    if a == nil or how == nil then return false end
    a.last = { x = how.x or a.x, y = how.y or a.y, at = floor(Places.now()), by = how.by, say = how.say or how.st == "back" and "already" or how.st == "there" and "looking" or nil }
    a.quiet = nil
    Marks.touch()
    return true
end

local last = nil
function Send.step(now)
    if last ~= nil and now >= last and now - last < Send.STEP_MS then return end
    last = now
    local sent, run = Store.houseCount("asked") > 0, Store.houseCount("ownrun") > 0
    if not sent and not run then return end
    local player = you()
    if player == nil or player:isDead() then return end
    local key, min0 = Grudge.key(player), Places.now()
    if sent then
        for _, a in ipairs(Send.waiting(key)) do
            if a.st == "home" then
                if beside(player, a.ids, Send.TELL_R) ~= nil then Send.report(a, player, min0) end
            elseif a.st == "gone" and beside(player, a.ids, Send.TELL_R) ~= nil then
                HN.RT.say(player, T("back_off", Send.names(a.who)))
                Send.forget(a.id)
            elseif min0 - a.due > Send.FORGET then Send.forget(a.id)
            else
                if a.late == nil and Send.late(a, min0) then
                    a.late = true
                    HN.RT.say(player, T("late_now", Send.names(a.who)))
                end
                HN.tryOnce("send.look", Send.look, player, key, a, min0)
            end
        end
    end
    local o = run and own()[key] or nil
    if o ~= nil and o.k ~= "search" then
        local d2 = HN.dist2(player:getX(), player:getY(), o.x, o.y)
        if o.there == nil then
            if d2 <= Send.OWN_R * Send.OWN_R then
                o.there = floor(min0)
                HN.RT.say(player, T("own_there"))
            end
        elseif d2 <= Send.CLOSE * Send.CLOSE then o.close = true
        elseif d2 > Send.OWN_BACK * Send.OWN_BACK then
            noted(player, key, o, min0)
            Send.quit(key)
        end
    end
end
HN.Sched:add({ name = "send.step", every = Send.STEP_MS, clock = "game", perNpc = false, minRealMs = HN.RT.FAST_CAP_MS, fn = function(now) HN.tryOnce("send.step", Send.step, now) end, why = "somebody you sent is back, or late; you have been where you were going" })

return Send
