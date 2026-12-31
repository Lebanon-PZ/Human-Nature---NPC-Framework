local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Needs = require "HumanNature/HN_Needs"
local Tend = require "HumanNature/HN_Tend"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Chat = require "HumanNature/HN_Chat"
local Mood = require "HumanNature/HN_Mood"
local Missed = require "HumanNature/HN_Missed"
local Bitten = require "HumanNature/HN_Bitten"
local Fight = require "HumanNature/HN_Fight"
local Walk = require "HumanNature/HN_Walk"

local You = {}
HN.YouBit = You

You.ON = true
You.LOOK_MS = 3000
You.SEE_R = 7
You.SHOWS, You.SHOWS_R = 0.6, 10
You.STILL_MS = 3000
You.FRESH = 12
You.REST_R = 40
You.REST_MS = 90000
You.SHOW_R = 15
You.REST_WORD = 3500
You.HOLD = 0.25
You.TELL_AFTER = 5
You.LEAVE_AFTER = 360
You.DAY = 1440
You.HELPS = 55
You.QUIET = 100
You.last = nil
You.rest = nil
You.count = { bites = 0, told = 0, left = 0, rested = 0 }

local floor, max = math.floor, math.max
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function player() return getSpecificPlayer(0) end
local function did(rec, what, text)
    You.last = { id = rec.id, what = what }
    HN.log(name(rec) .. " " .. text)
end

function You.of()
    local p = player()
    if not You.ON or p == nil then return nil end
    return p:getModData().HumanNatureBit
end
function You.sick()
    local p = player()
    local v = p ~= nil and HN.tryOnce("youbit.sick", function() return p:getBodyDamage():getApparentInfectionLevel() end) or 0
    return math.max(0, math.min(1, v / 100))
end
function You.first()
    local p = player()
    return p ~= nil and tostring(p:getDescriptor():getForename()) or "you"
end
local function key() return Grudge.key(player()) end
function You.ours()
    local out, k = {}, key()
    for id, rec in pairs(Store.records()) do if rec.x ~= nil and Party.kin(rec, k) then out[#out + 1] = rec end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function You.leaves(o, s)
    local best = 0
    for _, r in ipairs(You.ours()) do if r.id ~= o.id then best = max(best, Bond.love(o, r.id)) end end
    return s + You.sick() * 12 - max(best * 0.5, Bond.love(o, key()) * 0.7) + 6 > 0
end
local pre = {}
local function view(o)
    local e, now = pre[o.id], Places.now()
    if e == nil or now - e.at > 30 or now < e.at then
        local v, s = Bitten.weigh(o, key(), You.sick(), nil)
        if v == "gone" and Party.kin(o, key()) and not You.leaves(o, s) then v = "apart" end
        e = { v = v, s = s, at = now }
        pre[o.id] = e
    end
    return e
end
function You.view(o)
    local D = You.of()
    if D == nil then return nil end
    return (D.told[o.id] or view(o)).v
end

function You.learn(o, how)
    local D = You.of()
    if D == nil or D.told[o.id] ~= nil then return nil end
    local w, k = view(o), key()
    D.told[o.id] = { at = Places.now(), how = how, v = w.v, s = w.s }
    You.count.told = You.count.told + 1
    if Missed.close(o, k, nil) then Mood.strain(o, Bitten.SHOCK) end
    if how == "told" then Bond.deed(o, k, "word", "you", nil, nil, { words = "told them the truth about the bite" })
    elseif D.lied[o.id] ~= nil then
        Grudge.add(o, k, Bitten.LIE * (0.6 + pe(o, "honesty") / 100) * Bond.forgive(o, k), nil, { k = "struck", what = "lying about a bite" })
        D.told[o.id].lied = true
    end
    D.lied[o.id] = nil
    if how == "saw" or how == "tended" or how == "ill" then Missed.say(o, "youbit." .. how) end
    did(o, "learns", "knows that you are bitten (" .. how .. "): " .. w.v)
    Goals.news(o.id)
    return w.v
end

function You.witnesses(p)
    local x, y, z = p:getX(), p:getY(), floor(p:getZ())
    for id, body in pairs(HN.RT.bodies) do
        local o, st = Store.get(id), HN.RT.walk[id]
        if o ~= nil and st ~= nil and not st.asleep and floor(body:getZ()) == z and HN.dist2(x, y, body:getX(), body:getY()) <= You.SEE_R * You.SEE_R
            and HN.tryOnce("youbit.sees", function() return body:CanSee(p) end) == true then You.learn(o, "saw") end
    end
end
function You.well(D, p)
    p:getModData().HumanNatureBit = nil
    HN.log("You are not bitten any more")
    for id in pairs(D.told) do
        local o, body = Store.get(id), HN.RT.bodies[id]
        if o ~= nil and body ~= nil and HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= You.SHOWS_R * You.SHOWS_R then Missed.say(o, "youbit.well") end
    end
end

local at = { x = 0, y = 0, since = 0 }
function You.still(now) return (now or HN.now()) - at.since >= You.STILL_MS end
function You.look(now)
    if You.rest ~= nil then HN.tryOnce("youbit.vigil", You.vigil, now) end
    if not You.ON or not Store.ready() then return end
    local p = player()
    if p == nil or p:isDead() then return end
    local D = p:getModData().HumanNatureBit
    local bd = p:getBodyDamage()
    local n = bd:getNumPartsBitten()
    if D == nil then
        if n == 0 or Health.infectChance({ id = "you" }, "bi") <= 0 then return end
        D = { at = Places.now(), n = 0, told = {}, lied = {} }
        p:getModData().HumanNatureBit = D
        You.count.bites = You.count.bites + 1
        HN.log("You are bitten")
    end
    if n == 0 and not bd:isInfected() then return You.well(D, p) end
    if n > D.n then HN.tryOnce("youbit.witnesses", You.witnesses, p) end
    D.n = n
    local x, y = p:getX(), p:getY()
    if HN.dist2(x, y, at.x, at.y) > 0.25 then at.x, at.y, at.since, at.told = x, y, now, nil
    elseif at.told == nil and You.still(now) then
        at.told = true
        for id in pairs(D.told) do if HN.RT.bodies[id] ~= nil then Goals.news(id) end end
    end
end

function You.keeps(o, t) return t.keep == true or t.v == "stay" and pe(o, "loyalty") + (100 - pe(o, "honesty")) > 105 end

function You.go(o, quiet)
    local D, k = You.of(), key()
    if not quiet then Missed.say(o, "youbit.igo") end
    You.count.left = You.count.left + 1
    if o.party ~= nil and Party.with(o, k) then Party.leave(o, "would not go on with you, bitten", true) end
    if House.with(o, k) then House.leave(o, "would not live with you, bitten", true) end
    if D ~= nil and D.told[o.id] ~= nil then D.told[o.id].left = true end
    did(o, "leaves", "leaves because you are bitten")
end

function You.hour(id)
    local D = You.of()
    if D == nil then return end
    local o, p, k = Store.get(id), player(), key()
    if o == nil or o.x == nil or not Party.kin(o, k) then return end
    local t, body, now, sick = D.told[id], HN.RT.bodies[id], Places.now(), You.sick()
    local here = body ~= nil and not Needs.asleep(o) and HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= You.SHOWS_R * You.SHOWS_R
    if t == nil then
        if here and sick >= You.SHOWS and HN.tryOnce("youbit.sees", function() return body:CanSee(p) end) == true then You.learn(o, "ill") end
        return
    end
    if sick >= 0.7 and not t.again then
        t.again, pre[id] = true, nil
        local w = view(o)
        if w.v ~= t.v then t.v, t.s, t.turned, t.said = w.v, w.s, true, nil end
    end
    if now - t.at >= 60 and not You.keeps(o, t) then
        for _, r in ipairs(You.ours()) do
            if D.told[r.id] == nil and not (body ~= nil and HN.RT.bodies[r.id] ~= nil) and not Needs.asleep(r) and HN.dist2(o.x, o.y, r.x, r.y) <= Missed.NEAR * Missed.NEAR then You.learn(r, "heard") end
        end
    end
    if here and t.v == "gone" and t.said ~= nil and now >= max(t.said + You.LEAVE_AFTER, t.til or 0) then
        if You.leaves(o, t.s) then return You.go(o) end
        t.v = "apart"
        Missed.say(o, "youbit.stays")
        did(o, "stays", "meant to leave, and can't")
    end
end

Chat.topics[#Chat.topics + 1] = { name = "youbitten", key = "bitten.tale", find = function(p)
    local D = You.of()
    local t = D ~= nil and D.told[p.a] or nil
    if t == nil or D.told[p.b] ~= nil or You.keeps(p.ra, t) or not Party.kin(p.ra, key()) or not Party.kin(p.rb, key()) then return nil end
    return 66, {}
end, slots = function() return { bitten = You.first() } end,
    news = function(p, it) it.v = You.learn(p.rb, "heard") return true end,
    answer = function(_, it) return "bitten.tale" .. (it.v or "stay") end }

function You.fresh(t) return t.came == nil and Places.now() - t.at <= You.FRESH end
local beside = Bitten.beside
Bitten.beside = function(rec, st)
    local b, x, t = beside(rec, st)
    if b ~= nil then return b, x, t end
    local D = You.of()
    if D == nil or st == nil or D.told[rec.id] == nil or not You.still() and not You.fresh(D.told[rec.id]) then return nil end
    local p, body = player(), HN.RT.bodies[rec.id]
    if body == nil or p:isDead() or p:getVehicle() ~= nil or not Party.kin(rec, key()) or HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) > 400 then return nil end
    return p, { id = key(), first = You.first(), last = "", you = true }, D.told[rec.id]
end

local function swore(t) return not t.left and (t.yes == true or t.v == "over" and t.said ~= nil) end
function You.shown(p)
    if player() ~= p or not p:isDead() then return false end
    local x, y, z, n = p:getX(), p:getY(), floor(p:getZ()), p:getPlayerNum()
    for _, body in pairs(HN.RT.bodies) do
        if HN.dist2(body:getX(), body:getY(), x, y) <= You.SHOW_R * You.SHOW_R and floor(body:getZ()) == z then body:setAlphaAndTarget(n, 1) end
    end
    return true
end
function You.show(p)
    if p == nil or p ~= player() then return end
    local function tick()
        if HN.tryOnce("youbit.show", You.shown, p) ~= true then Events.OnTick.Remove(tick) end
    end
    Events.OnTick.Add(tick)
end
function You.died(p)
    You.rest = nil
    if p == nil or p ~= player() or not Store.ready() then return end
    local held = {}
    for id in pairs(Talk.held) do held[#held + 1] = id end
    for i = 1, #held do HN.tryOnce("youbit.talk", Talk.finish, held[i], "died") end
    local D = You.of()
    if D == nil then return end
    local x, y, ids, any = p:getX(), p:getY(), {}, false
    for id, t in pairs(D.told) do
        local o, body, st = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
        if o ~= nil and body ~= nil and st ~= nil and swore(t) and HN.dist2(x, y, body:getX(), body:getY()) <= You.REST_R * You.REST_R then
            ids[id], any = true, true
            if st.asleep then Goals.drop(st, "you have died") end
            if not Goals.urgent(st) and o.goalX ~= nil then Walk.halt(body, o) end
        end
    end
    if not any then return end
    You.rest = { p = p, x = x, y = y, z = floor(p:getZ()), at = HN.now(), ids = ids, no = {} }
    HN.log("You are dead, and somebody promised that you will not get up")
    You.next()
end
function You.next()
    local R = You.rest
    local cur = R.by ~= nil and HN.RT.walk[R.by] or nil
    if cur ~= nil and cur.goal ~= nil and cur.goal.name == "putrest" and not Goals.urgent(cur) then return R.by end
    local best, bestD, some = nil, nil, false
    for id in pairs(R.ids) do
        local body, st = HN.RT.bodies[id], HN.RT.walk[id]
        if body ~= nil and st ~= nil and Store.get(id) ~= nil and not R.no[id] then
            some = true
            local d = HN.dist2(body:getX(), body:getY(), R.x, R.y)
            if not Goals.urgent(st) and (best == nil or d < bestD) then best, bestD = id, d end
        end
    end
    R.by = best
    if best ~= nil then Goals.news(best) end
    return best, some
end
function You.lies(R) return R.corpse:getStaticMovingObjectIndex() >= 0 and R.p:getReanimatedCorpse() == nil end
function You.hold()
    local R = You.rest
    if R == nil or R.corpse == nil or R.done then return end
    if not You.lies(R) then
        You.rest = nil
        HN.log("Your body does not lie there any more")
        return
    end
    local t, now = R.corpse:getReanimateTime(), getGameTime():getWorldAgeHours()
    if t <= 0 then
        You.rest = nil
        HN.log("You will not get up: there is nothing to be done")
    elseif t < now + You.HOLD then R.corpse:setReanimateTime(now + You.HOLD) end
end
function You.onCorpse(corpse)
    local R = You.rest
    if R == nil or R.corpse ~= nil or corpse:isPlayer() ~= true or HN.dist2(corpse:getX(), corpse:getY(), R.x, R.y) > 100 then return end
    R.corpse = corpse
    R.x, R.y, R.z = corpse:getX(), corpse:getY(), floor(corpse:getZ())
    if R.p:shouldBecomeZombieAfterDeath() then
        R.p:getStats():set(CharacterStat.ZOMBIE_INFECTION, 0)
        corpse:setReanimateTime(getGameTime():getWorldAgeHours() + You.HOLD)
    end
    local function look()
        Events.OnTick.Remove(look)
        HN.tryOnce("youbit.hold", You.hold)
    end
    Events.OnTick.Add(look)
end
function You.vigil(now)
    local R = You.rest
    if R.done then return end
    local by, some = You.next()
    if now - R.at > You.REST_MS or by == nil and not some then
        You.rest = nil
        if R.corpse ~= nil and R.corpse:getReanimateTime() > 0 and You.lies(R) then R.corpse:reanimateLater() end
        HN.log("Nobody got to you in time")
        return
    end
    You.hold()
end
function You.side(x, y, z, fx, fy)
    local cell = getCell()
    local osq = cell:getGridSquare(x, y, z)
    if osq == nil then return nil end
    local best, bx, by = nil, nil, nil
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = dx * dy == 0 and dx ~= dy and cell:getGridSquare(x + dx, y + dy, z) or nil
            if sq ~= nil and sq:isFree(false) and not osq:isBlockedTo(sq) then
                local d = HN.dist2(x + dx + 0.5, y + dy + 0.5, fx, fy)
                if best == nil or d < best then best, bx, by = d, x + dx + 0.5, y + dy + 0.5 end
            end
        end
    end
    if bx == nil then return x + 0.5, y + 0.5 end
    return bx, by
end
function You.lay(rec)
    local R = You.rest
    if R == nil or R.corpse == nil or R.done then return end
    if not You.lies(R) then You.rest = nil return end
    R.done = true
    R.corpse:setReanimateTime(0)
    You.count.rested = You.count.rested + 1
    did(rec, "rested", "has seen to it that you do not get up")
end
Goals.add({
    name = "putrest", kind = "company", word = "you", keep = 5,
    score = function(rec, st)
        local R = You.rest
        if R == nil or R.by ~= rec.id or st.asleep then return 0 end
        return 99
    end,
    own = function(body, rec, st, g, now)
        local R = You.rest
        g.rec, g.onBody = rec, body
        if R == nil or R.by ~= rec.id then return name(rec) .. " leaves it" end
        if g.landed ~= nil then
            if now - g.landed < 2500 then return nil end
            Missed.say(rec, "youbit.rested")
            You.rest = nil
            Mood.strain(rec, Bitten.SHOCK)
            return name(rec) .. " has kept the promise"
        end
        if g.there == nil then
            local cx, cy = floor(R.x), floor(R.y)
            if g.cx ~= cx or g.cy ~= cy then
                g.cx, g.cy = cx, cy
                g.sx, g.sy = You.side(cx, cy, R.z, body:getX(), body:getY())
            end
            if g.sx == nil or HN.dist2(body:getX(), body:getY(), g.sx, g.sy) > 0.5 or floor(body:getZ()) ~= R.z then
                if rec.goalX == nil then
                    g.tries = (g.tries or 0) + 1
                    if g.sx == nil or g.tries > 6 then R.no[rec.id], R.by = true, nil return name(rec) .. " can't get to you" end
                    Walk.go(body, rec, st, g.sx, g.sy, R.z, nil, nil, "to keep a promise")
                end
                return nil
            end
            g.there = now
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            body:faceLocationF(R.x, R.y)
            Missed.say(rec, "youbit.promise")
        end
        if now - g.there < You.REST_WORD or R.corpse == nil or g.move then return nil end
        body:faceLocationF(R.x, R.y)
        body:setVariable(Fight.REACTION_VAR, "Floor")
        g.move = Fight.startMove(body, rec, st, { onVar = Fight.STOMP_VAR, hitVar = Fight.STOMP_HIT_VAR, hitMs = Fight.STOMP_HIT_MS, endMs = Fight.STOMP_END_MS,
            onLand = function()
                if You.rest ~= R or not You.lies(R) then return end
                g.landed = HN.now()
                HN.tryOnce("youbit.thud", function() body:getEmitter():playSound("AttackStomp") end)
                You.lay(rec)
            end }) == true
        return nil
    end,
    ownStop = function(g)
        if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end
        if g.landed == nil then g.there, g.move = nil, nil end
    end,
    setOut = function() return "goes to keep a promise" end,
})
Events.OnPlayerDeath.Add(function(p) HN.tryOnce("youbit.died", You.died, p) You.show(p) end)
Events.OnDeadBodySpawn.Add(function(c) if You.rest ~= nil then HN.tryOnce("youbit.corpse", You.onCorpse, c) end end)

for kind, fn in pairs(Tend.ON_YOU) do
    Tend.ON_YOU[kind] = function(p, b, H, a)
        local ok, why = fn(p, b, H, a)
        if ok and a ~= nil and b:bitten() then You.tended = true end
        return ok, why
    end
end

local function mine(c) local D = You.of() return D ~= nil and D.told[c.id] or nil end
local function sees(v) return function(c) return You.of() ~= nil and You.view(c.rec) == v end end
Thread.facts["you.bitten"] = function() return You.of() ~= nil end
Thread.facts["youbit.knows"] = function(c) return mine(c) ~= nil end
Thread.facts["youbit.stay"] = sees("stay")
Thread.facts["youbit.apart"] = sees("apart")
Thread.facts["youbit.gone"] = sees("gone")
Thread.facts["youbit.over"] = sees("over")
Thread.facts["youbit.ours"] = function(c) return Party.kin(c.rec, c.who) end
Thread.facts["youbit.day"] = function(c) local t = mine(c) return t ~= nil and t.til ~= nil end
Thread.facts["youbit.turned"] = function(c) local t = mine(c) return t ~= nil and t.turned == true end
Thread.facts["youbit.lied"] = function(c) local t = mine(c) return t ~= nil and t.lied == true end
Thread.facts["youbit.brings"] = function(c)
    local t = mine(c)
    return t ~= nil and t.said == nil and (t.how ~= "told" or t.turned == true) and Party.kin(c.rec, c.who) and c.min - t.at >= You.TELL_AFTER
end
Thread.facts["youbit.helps"] = function(c)
    local v = You.of() ~= nil and You.view(c.rec) or nil
    return v == "over" or v == "stay" and pe(c.rec, "nerve") >= You.HELPS
end
Thread.facts["youbit.promised"] = function(c) local t = mine(c) return t ~= nil and t.yes == true end
Thread.facts["youbit.quiet"] = function(c) return pe(c.rec, "loyalty") + Bond.trust(c.rec, c.who) >= You.QUIET end
Thread.facts["youbit.kept"] = function(c) local t = mine(c) return t ~= nil and t.keep == true end
Thread.effects["youbit"] = function(c, word)
    local D, rec = You.of(), c.rec
    if D == nil then return end
    if word == "told" then You.learn(rec, "told") if mine(c) ~= nil then mine(c).said = c.min end
    elseif word == "look" then You.learn(rec, "saw")
    elseif word == "lie" then if D.told[c.id] == nil then D.lied[c.id] = c.min end
    elseif mine(c) == nil then return
    elseif word == "said" then mine(c).said = c.min
    elseif word == "day" then mine(c).til = c.min + You.DAY
    elseif word == "yes" then if Thread.fact(c, "youbit.helps") then mine(c).yes = true did(rec, "promises", "will see to it that you do not get up") end
    elseif word == "keep" then if Thread.fact(c, "youbit.quiet") then mine(c).keep = true end
    elseif word == "go" then You.sent[c.id] = true end
end
You.sent = {}
local lies = Thread.lieHook
Thread.lieHook = function(c, p)
    for i = 1, #(p.does or {}) do if p.does[i][1] == "youbit" and p.does[i][2] == "lie" then return You.of() ~= nil or nil end end
    if lies ~= nil then return lies(c, p) end
    return nil
end

function You.join()
    if Talk.__youbit then return end
    Talk.__youbit = true
    local done = Tend.doneHook
    Tend.doneHook = function(id, n, why)
        if You.tended and Store.get(id) ~= nil then HN.tryOnce("youbit.tended", You.learn, Store.get(id), "tended") end
        You.tended = nil
        if done ~= nil then return done(id, n, why) end
    end
    local finish = Talk.finish
    Talk.finish = function(id, why)
        finish(id, why)
        local rec = Store.get(id)
        if You.sent[id] == nil then return end
        You.sent[id] = nil
        if rec ~= nil then HN.tryOnce("youbit.go", You.go, rec, true) end
    end
end
Events.OnGameStart.Add(function() You.sent, You.last, You.tended, You.rest, pre = {}, nil, nil, nil, {} HN.tryOnce("youbit.join", You.join) end)

function You.describe()
    local D = You.of()
    if D == nil then return nil end
    local n = 0
    for _ in pairs(D.told) do n = n + 1 end
    return "You are bitten; " .. (n == 0 and "nobody knows" or n .. " know")
end

HN.Sched:onClock("hour", "youbit.hour", You.hour, true)
HN.Sched:add({ name = "youbit.look", every = You.LOOK_MS, clock = "game", perNpc = false, fn = You.look, minRealMs = 300, why = "have you been bitten, and who saw it? two game calls while you are not" })

return You
