local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Panic = require "HumanNature/HN_Panic"
local Grey = require "HumanNature/HN_Grey"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Carry = require "HumanNature/HN_Carry"
local Bag = require "HumanNature/HN_Bag"
local Goals = require "HumanNature/HN_Goals"
local Fight = require "HumanNature/HN_Fight"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Defend = require "HumanNature/HN_Defend"
local Feud = require "HumanNature/HN_Feud"
local Signs = require "HumanNature/HN_Signs"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Held = require "HumanNature/HN_Held"

local Yield = {}
HN.Yield = Yield

Yield.ON = true
Yield.DEADLY = true
Yield.W = { hurt = 0.45, nerve = 0.4, pride = 0.3, temper = 0.2, gun = 12, armed = 6, empty = 8, each = 7, scared = 8, legs = 8, home = 3, hate = 0.15 }
Yield.LINE = 24
Yield.GREY = 8
Yield.FAR = 8
Yield.SCORE = 99
Yield.WAIT_MS = 90000
Yield.GONE_R = 22
Yield.THINK_MS = 2500
Yield.KEEP = { kind = 0.4, hands = 30, hate = 0.3, food = 25, each = 10, base = 5 }
Yield.KILL = { hate = 0.5, mercy = 0.45, unkind = 1.4, kind = 24, base = -20 }
Yield.ROB = { kind = 0.5, honest = 0.4, need = 10, base = -4 }
Yield.ROB_N = 5
Yield.SPARED, Yield.ROBBED = 12, 12
Yield.CRUEL, Yield.CRUEL_F = 20, 20
Yield.HELPLESS_MIN = 10
Yield.AGAIN_MS = 15000
Yield.VAR = "HNSign"
Yield.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function nm(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or Party.isYou(tostring(id)) and "you" or "somebody" end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function say(rec, body, thought) Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end

function Yield.known(rec, who)
    if rec.gr ~= nil and rec.gr[who] ~= nil and rec.gr[who].cruel then return true end
    local gid = Group.of(rec)
    if gid == nil then return false end
    for _, q in ipairs(Group.reasons(gid, Group.side(who))) do
        if q.r.k == "merciless" and (q.r.told or q.r.src == rec.id) then return true end
    end
    return false
end

local function against(rec, st, who)
    local n = 0
    local mine = Group.side(rec.id)
    for id, e in pairs(st.ppl or {}) do
        local o = Store.get(id)
        if o ~= nil and id ~= who and HN.now() - e.at < 6000 and o.gave == nil and o.held == nil then
            if Party.isYou(who) and Party.kin(o, who) or Group.side(id) == Group.side(who) then n = n + 1
            elseif Group.side(id) == mine then n = n - 1 end
        end
    end
    return n
end
function Yield.weigh(rec, st, who, now)
    local W, v, why, most = Yield.W, 0, "nothing for it", 0
    local function add(x, words) v = v + x if x > most then why, most = words, x end end
    add((100 - Health.overall(rec)) * W.hurt, "too badly hurt")
    add((50 - pe(rec, "nerve")) * W.nerve, "little nerve")
    add(-(pe(rec, "pride") - 50) * W.pride, "no pride in the way")
    add(-(pe(rec, "temper") - 50) * W.temper, "no temper")
    if Fight.weapon(rec.id, HN.RT.bodies[rec.id]) == nil then add(W.empty, "nothing to fight with") end
    local p = Party.isYou(who) and player() or nil
    if p ~= nil then
        local w = p:getPrimaryHandItem()
        if w ~= nil and instanceof(w, "HandWeapon") then if w:isRanged() then add(W.gun, "a gun on them") else add(W.armed, "a weapon over them") end end
    else
        local h = Fight.held[who]
        if h ~= nil and h.item ~= nil then if h.gun then add(W.gun, "a gun on them") else add(W.armed, "a weapon over them") end end
    end
    add(against(rec, st, who) * W.each, "too many against them")
    if Panic.scared(st) then add(W.scared, "frightened") end
    if HN.Form.bad(rec) then add(W.legs, "in no state to run") end
    if rec.home ~= nil or rec.hh ~= nil then add(W.home, "somebody waiting at home") end
    add(-math.max(0, Grudge.level(rec, who) - Grudge.goodLevel(rec, who)) * W.hate, "")
    if Yield.more ~= nil then add(HN.tryOnce("yield.more", Yield.more, rec, who) or 0, "") end
    return v, why
end
function Yield.would(body, rec, st, who, now)
    if not Yield.ON or rec.gave ~= nil or rec.held ~= nil or st.fleeing or st.down ~= nil or st.asleep then return false end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), 6) then return false end
    local front = Party.front(who)
    if front == nil or HN.dist2(body:getX(), body:getY(), front:getX(), front:getY()) > Yield.FAR * Yield.FAR then return false end
    if Yield.known(rec, who) then
        HN.dlog(Store.fullName(rec) .. " knows what " .. nm(who) .. " does with people who give up")
        return false
    end
    local v, why = Yield.weigh(rec, st, who, now)
    return Grey.over(rec, st, "yield", v - Yield.LINE, Yield.GREY, now), why, v
end

local function hands(body, st, up)
    if st.sign ~= nil then Signs.over(st.sign.id or "", st) end
    st.hands = up and body or nil
    HN.tryOnce("yield.hands", function() if body:getCurrentSquare() ~= nil then body:setVariable(Yield.VAR, up and "hands" or "") end end)
end

function Yield.give(body, rec, st, who, now, why)
    if Defend.gunEnd ~= nil then HN.tryOnce("yield.gunEnd", Defend.gunEnd, body, rec, st) end
    Held.still(rec)
    local arms = Held.disarm(rec)
    if #arms > 0 then Bag.leave(body, arms) end
    rec.arms = Held.noteArms(nil, arms, true)
    rec.gave = { to = who, at = Group.now(), by = Group.side(who) }
    rec.gaveAt = Group.now()
    rec.hosAt = Grudge.now()
    st.gaveAt = now
    for id, b in pairs(HN.RT.bodies) do
        local r, s = Store.get(id), HN.RT.walkState(id)
        if r ~= nil and s.feud ~= nil and s.feud.w == rec.id and s.feud.mode ~= "away" then HN.tryOnce("yield.end", Feud.finish, b, r, s, "they have given up") end
    end
    hands(body, st, true)
    say(rec, body, "held.giveup")
    Grudge.scare(rec, who, 8)
    Goals.news(rec.id)
    Yield.last = { id = rec.id, to = who, what = "gives up", why = why }
    HN.log(Store.fullName(rec) .. " gives up to " .. nm(who) .. ": " .. tostring(why))
    return true
end
Defend.giveHook = function(body, rec, st, who, now)
    local yes, why = Yield.would(body, rec, st, who, now)
    if not yes then return false end
    return Yield.give(body, rec, st, who, now, why)
end
function Yield.over(rec, what)
    local st, body = HN.RT.walk[rec.id], HN.RT.bodies[rec.id]
    local to = rec.gave ~= nil and rec.gave.to or nil
    rec.gave = nil
    if what ~= "taken" then rec.arms = nil end
    if st ~= nil then
        st.gaveAt = nil
        if body ~= nil then hands(body, st, false) end
    end
    Goals.news(rec.id)
    Yield.last = { id = rec.id, to = to, what = what }
    HN.log(Store.fullName(rec) .. ", who gave up: " .. what)
end
local off
off = function(rec, who, now)
    local st, body = HN.RT.walk[rec.id], HN.RT.bodies[rec.id]
    local front = Party.front(who)
    if body == nil or st == nil or front == nil or rec.held ~= nil or rec.party ~= nil then return end
    if st.talk ~= nil then return HN.RT.after(2.5, function() Talk.finish(rec.id, "sent") off(rec, who, HN.now()) end) end
    if Party.isYou(who) then st.away = { who = who, at = now, legAt = now }
    else st.feud = { w = who, mode = "away", at = now, legAt = now, why = "let go" } end
    Defend.startAway(body, rec, st, front:getX(), front:getY(), now, 1)
end

function Yield.deal(rec, who, how, now, p)
    now = now or HN.now()
    if rec.gave == nil then return "gone" end
    local you, captor = Party.isYou(who), Store.get(who)
    if how == "tie" then
        if you then
            if p == nil or not Held.tie(rec, p) then return "norope" end
        elseif captor == nil or not Held.tieBy(rec, captor) then return "norope" end
        Yield.over(rec, "tied")
        return "tied"
    end
    if how == "ask" then
        local st = HN.RT.walkState(rec.id)
        local ok, why = Party.would(rec, st, who, -Party.JOIN * 0.5)
        if not ok and Bond.fear(rec, who) >= Bond.line(rec, "fear") then ok, why = true, "fear" end
        if not ok then return "no" end
        Yield.over(rec, "joined")
        rec.vis = nil
        if rec.hh ~= nil then HN.House.leave(rec, "goes with somebody else now", true) end
        Party.join(rec, who, why)
        return "joined"
    end
    if how == "rob" then
        local all = {}
        while #all < 60 do
            local e = Carry.best(rec, function(x) return not x.worn and 1 or nil end)
            if e == nil or not Carry.drop(rec, e) then break end
            all[#all + 1] = e
        end
        local body = HN.RT.bodies[rec.id]
        local n = 0
        if captor ~= nil then
            for i = #all, 1, -1 do if n < Yield.ROB_N and Carry.fits(captor, all[i]) then Carry.put(captor, table.remove(all, i)) n = n + 1 end end
            for i = 1, #all do Carry.put(rec, all[i]) end
        elseif body ~= nil then n = Bag.leave(body, all)
        else for i = 1, #all do Carry.put(rec, all[i]) end end
        rec.vis = nil
        Grudge.add(rec, who, Yield.ROBBED, nil, { k = "struck", what = "robbing them" })
        Yield.over(rec, "robbed")
        if n > 0 then HN.log(nm(who) .. " has " .. n .. " thing(s) off " .. Store.fullName(rec)) end
        off(rec, who, now)
        return "robbed"
    end
    rec.vis = nil
    Grudge.deed(rec, who, "spared")
    Yield.over(rec, "spared")
    off(rec, who, now)
    return "spared"
end
Grudge.DEEDS.spared = { v = Yield.SPARED, stay = 0.25, need = "safety", needV = 8, words = "let them live when they gave up" }

function Yield.keeps(rec, against2, now)
    local K, gid = Yield.KEEP, Group.of(rec)
    now = now or Group.now()
    if gid == nil and rec.home == nil then return -100 end
    if gid ~= nil and Group.home(gid) == nil then return -100 end
    local voice = gid ~= nil and Store.get(Group.voice(gid, now) or "") or rec
    local v = K.base + (50 - pe(voice, "kindness")) * K.kind - #Held.of(Group.side(rec.id)) * K.each
    if gid ~= nil then
        if HN.Recruit ~= nil then v = v + HN.Recruit.wants(gid, now) * K.hands end
        v = v - Commons.short(gid, "food", now) * K.food
        if against2 ~= nil then v = v + math.max(0, -Group.standing(gid, against2, now).like) * K.hate end
    end
    return v
end
function Yield.decide(rec, who, now)
    local st = HN.RT.walk[rec.id] or { ppl = {} }
    local hate = math.max(0, Grudge.level(rec, who) - Grudge.goodLevel(rec, who))
    if Yield.DEADLY then
        local k = Yield.KILL
        local v = hate * k.hate - pe(rec, "kindness") * k.mercy + math.max(0, k.kind - pe(rec, "kindness")) * k.unkind + k.base + (Defend.kills(rec) and 15 or 0)
        local keep = Held.ON and Held.ropeOf(rec) ~= nil and Yield.keeps(rec, Group.side(who), now) or -100
        if keep <= v and Grey.over(rec, st, "yield.kill", v, 6, HN.now()) then return "kill" end
    end
    if Held.ON and Held.ropeOf(rec) ~= nil and Grey.over(rec, st, "yield.keep", Yield.keeps(rec, Group.side(who), now), 5, HN.now()) then return "tie" end
    local R = Yield.ROB
    local need = math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"))
    local v = (50 - pe(rec, "kindness")) * R.kind + (50 - pe(rec, "honesty")) * R.honest + need * R.need + R.base
    if Grey.over(rec, st, "yield.rob", v, 6, HN.now()) then return "rob" end
    return "spare"
end

function Yield.score(rec, st) return rec.gave ~= nil and st ~= nil and not st.asleep and Yield.SCORE or 0 end
function Yield.own(body, rec, st, g, now)
    local v = rec.gave
    if v == nil then return "has it behind them" end
    st.gaveAt = st.gaveAt or now
    if st.hands ~= body then hands(body, st, true) end
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    local front, other = Party.front(v.to)
    local d2 = front ~= nil and HN.dist2(body:getX(), body:getY(), front:getX(), front:getY()) or nil
    if d2 == nil or d2 > Yield.GONE_R * Yield.GONE_R or now - st.gaveAt > Yield.WAIT_MS then
        Yield.over(rec, "nobody minds them, and they slip away")
        if d2 ~= nil then off(rec, v.to, now) end
        return "gets away"
    end
    HN.tryOnce("yield.face", function() body:faceLocationF(front:getX(), front:getY()) end)
    if other ~= nil and now - st.gaveAt >= Yield.THINK_MS then
        local ost = HN.RT.walkState(other.id)
        if ost.down ~= nil or ost.asleep or ost.fleeing then return nil end
        local how = Yield.decide(other, rec.id, Group.now())
        if how == "kill" then
            Yield.over(rec, "they get no mercy")
            Feud.fightOn(front, other, ost, rec.id, "they gave up, and it makes no difference", now, { hostile = true })
            off(rec, v.to, now)
            return "runs for their life"
        end
        if d2 > 9 and how ~= "spare" then
            if other.goalX == nil and not Goals.busy(ost) then Goals.drop(ost, "somebody has given up to them") Walk.go(front, other, ost, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), nil, nil, "over to somebody who gave up") end
            return nil
        end
        say(other, front, how == "tie" and "held.youcome" or how == "rob" and "held.handitover" or "held.getlost")
        if Yield.deal(rec, other.id, how, now) == "norope" then Yield.deal(rec, other.id, "spare", now) end
    end
    return nil
end
Goals.add({
    name = "gaveup", kind = "gaveup", word = "their life", keep = 0,
    score = Yield.score, own = Yield.own, ownStop = function() end,
    setOut = function() return "stands with their hands up" end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if rec.gave ~= nil and goal.name ~= "gaveup" then return false end
    return may == nil or may(rec, st, goal)
end
for _, x in ipairs({ { Defend, "update" }, { Defend, "witness" }, { Feud, "think" }, { HN.Stance, "update" }, { HN.WalkUp, "think" }, { Carry, "look" } }) do
    local mod, fn = x[1], x[2]
    if mod ~= nil and mod[fn] ~= nil then
        local old = mod[fn]
        mod[fn] = function(body, rec, ...)
            if rec ~= nil and rec.gave ~= nil then return nil end
            return old(body, rec, ...)
        end
    end
end
local hour = HN.Paper.hour
HN.Paper.hour = function(rec, now, h)
    if rec ~= nil and rec.gave ~= nil then rec.gave = nil end
    return hour(rec, now, h)
end

function Yield.cruel(rec, who, seen)
    local what = "killed " .. Store.fullName(rec) .. ", who had given up"
    for _, r in ipairs(seen) do
        if r.id ~= rec.id then
            Grudge.add(r, who, Yield.CRUEL * (pe(r, "kindness") / 50), nil, { k = "saw", what = "killing " .. Store.fullName(rec) .. ", who had given up" })
            Grudge.scare(r, who, Yield.CRUEL_F)
            if rec.held == nil or Group.side(r.id) ~= Group.side(who) then rec.seenBy = true end
            if r.gr ~= nil and r.gr[who] ~= nil then r.gr[who].cruel = true end
            local gid = Group.of(r)
            if gid ~= nil then Group.note(gid, Group.side(who), { k = "merciless", v = -Yield.CRUEL, f = Yield.CRUEL_F, by = who, src = r.id, what = what }, Group.now()) end
        end
    end
    Yield.last = { id = rec.id, to = who, what = "killed", seen = #seen }
    HN.log(nm(who) .. " " .. what .. ": " .. #seen .. " saw it")
end
local function wasHelpless(rec)
    if rec.gave ~= nil or rec.held ~= nil and rec.held.run == nil then return true end
    if rec.gaveAt == nil or Group.now() - rec.gaveAt > Yield.HELPLESS_MIN then return false end
    local st = rec.id ~= nil and HN.RT.walk[rec.id] or nil
    return st == nil or st.foe == nil and not (st.feud ~= nil and st.feud.mode == "fight")
end
local struckYou = HN.RT.struckBy
HN.RT.struckBy = function(id, rec, body, wielder, w, dmg, part, fell, killed, words)
    local helpless = rec ~= nil and wasHelpless(rec)
    local out = struckYou(id, rec, body, wielder, w, dmg, part, fell, killed, words)
    if helpless and killed and wielder ~= nil and instanceof(wielder, "IsoPlayer") then
        local seen = {}
        for oid in pairs(HN.RT.bodies) do
            local o, ost = Store.get(oid), HN.RT.walkState(oid)
            if oid ~= id and o ~= nil and ost.seesPlayer == true and not ost.asleep then seen[#seen + 1] = o end
        end
        HN.tryOnce("yield.cruel", Yield.cruel, rec, Grudge.key(wielder), seen)
    elseif helpless and rec.gave ~= nil and not killed then
        Yield.over(rec, "struck with their hands up")
    end
    return out
end
local struckBy = Feud.struckBy
Feud.struckBy = function(id, rec, body, aid, w, dmg, part, fell, killed, words)
    local helpless = rec ~= nil and wasHelpless(rec)
    local out = struckBy(id, rec, body, aid, w, dmg, part, fell, killed, words)
    if helpless and killed then
        local seen = {}
        for oid in pairs(HN.RT.bodies) do
            local o, ost = Store.get(oid), HN.RT.walkState(oid)
            if oid ~= id and oid ~= aid and o ~= nil and not ost.asleep and HN.Meet.sees(ost, aid, HN.now()) then seen[#seen + 1] = o end
        end
        HN.tryOnce("yield.cruel", Yield.cruel, rec, aid, seen)
    elseif helpless and rec.gave ~= nil and not killed then Yield.over(rec, "struck with their hands up") end
    return out
end

local yours = { at = nil, res = nil }
Yield.takeYou = nil
Yield.endHook = nil

function Yield.robYou(p, rec, n)
    local list = {}
    local function look(c)
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:IsInventoryContainer() then look(it:getInventory())
            else
                local e = HN.tryOnce("yield.read", Carry.read, it)
                local worn = false
                pcall(function() worn = it:isEquipped() and not instanceof(it, "HandWeapon") end)
                if e ~= nil and not worn then
                    local k = Commons.kind(e)
                    local s = (e.g and 5) or (e.wd ~= nil and 4) or k == "food" and 3 or k == "care" and 2 or k == "water" and 1 or nil
                    if s ~= nil then list[#list + 1] = { it = it, c = c, e = e, s = s } end
                end
            end
        end
    end
    look(p:getInventory())
    table.sort(list, function(a, b) return a.s > b.s end)
    local got = 0
    for i = 1, #list do
        local q = list[i]
        if got >= n then break end
        if Carry.fits(rec, q.e) then
            pcall(function()
                if p:getPrimaryHandItem() == q.it then p:setPrimaryHandItem(nil) end
                if p:getSecondaryHandItem() == q.it then p:setSecondaryHandItem(nil) end
            end)
            q.c:Remove(q.it)
            Carry.put(rec, q.e)
            got = got + 1
        end
    end
    return got
end

function Yield.you(body, rec, st, p, now)
    local key = Grudge.key(p)
    if yours.at ~= nil and now - yours.at < Yield.AGAIN_MS then
        if yours.res == "kill" then return false end
        Defend.yield(body, rec, st, "you gave up")
        return true
    end
    local with = {}
    for id, b in pairs(HN.RT.bodies) do
        local r, s = Store.get(id), HN.RT.walkState(id)
        if r ~= nil and s.foe ~= nil and s.foe.who == key then with[#with + 1] = { rec = r, body = b, st = s } end
    end
    table.sort(with, function(a, b) return a.rec.id < b.rec.id end)
    local lead = rec
    local voice = rec.grp ~= nil and Group.voice(rec.grp) or nil
    for i = 1, #with do if with[i].rec.id == voice then lead = with[i].rec end end
    local how = Yield.decide(lead, key, Group.now())
    if how == "tie" and Yield.takeYou == nil then how = "rob" end
    yours = { at = now, res = how }
    Yield.last = { id = lead.id, to = "you", what = how }
    HN.log("You give up to " .. Store.fullName(lead) .. ": " .. how)
    if how == "kill" then
        say(lead, HN.RT.bodies[lead.id], "held.nomercy")
        return false
    end
    for i = 1, #with do HN.tryOnce("yield.stop", Defend.yield, with[i].body, with[i].rec, with[i].st, "you gave up") end
    local lb = HN.RT.bodies[lead.id]
    if how == "tie" and HN.tryOnce("yield.takeYou", Yield.takeYou, p, lead) ~= true then how = "rob" end
    if how == "rob" then
        local n = Yield.robYou(p, lead, Yield.ROB_N)
        if n == 0 then how = "spare" end
    end
    yours.res = how
    say(lead, lb, how == "tie" and "held.youcome" or how == "rob" and "held.handitover" or "held.getlost")
    if Yield.endHook ~= nil then HN.tryOnce("yield.end", Yield.endHook, lead, how) end
    return true
end
Signs.givesHook = Yield.you
function Yield.reset() yours = { at = nil, res = nil } end
Events.OnGameStart.Add(Yield.reset)

function Yield.after(win, lost, out, now)
    local captor = nil
    for i = 1, #win do
        if captor == nil and Health.overall(win[i]) >= 50 and Held.ropeOf(win[i]) ~= nil then captor = win[i] end
    end
    if captor == nil or not Held.ON then return nil end
    for _, id in ipairs(out) do
        local r = Store.get(id)
        if r ~= nil and r.held == nil and not Yield.known(r, captor.id) then
            local side = Group.side(id)
            if Group.over(captor.grp or "none", "yield.take", side, Yield.keeps(captor, side, now), now) and Yield.weigh(r, { ppl = {} }, captor.id, now) + 12 > Yield.LINE and Held.tieBy(r, captor, now) then
                HN.log(Store.fullName(captor) .. " takes " .. Store.fullName(r) .. " along")
                return r
            end
        end
    end
    return nil
end
local raid = Envoy.acts.raid
if raid ~= nil then
    local arrive = raid.arrive
    raid.arrive = function(t, who, hosts, now)
        War.last = nil
        local res = arrive(t, who, hosts, now)
        local L = War.last
        if L ~= nil and (L.what == "won" or L.what == "lost") and type(L.more) == "table" and L.more.res ~= nil then
            HN.tryOnce("yield.after", function()
                local home = {}
                for _, id in ipairs(Group.people(t.to)) do local r = Store.get(id) if r ~= nil then home[#home + 1] = r end end
                if L.what == "won" then L.more.taken = Yield.after(who, home, L.more.res.outD, now) else L.more.taken = Yield.after(home, who, L.more.res.outA, now) end
            end)
        end
        return res
    end
end
function Yield.packRope(who, now)
    for _, r in ipairs(who) do
        if Carry.best(r, function(x) for i = 1, #Held.ROPES do if Held.ROPES[i] == x.t then return 1 end end return nil end) ~= nil then return true end
    end
    local r = who[1]
    if r == nil or Yield.keeps(r, nil, now) <= 0 then return false end
    local e, take = Held.ropeOf(r)
    if e == nil or not Carry.fits(r, e) or not take() then return false end
    Carry.put(r, e)
    return true
end
local start = Envoy.start
Envoy.start = function(gid, kind, to, who, data, now, from)
    local t, why = start(gid, kind, to, who, data, now, from)
    if t ~= nil and kind == "raid" then HN.tryOnce("yield.rope", Yield.packRope, who, now) end
    return t, why
end
Envoy.thinkers[#Envoy.thinkers + 1] = function(gid, g, now)
    if Group.youLead(gid) or g.hh == nil then return nil end
    local v = Store.get(Group.voice(gid, now) or "")
    if v ~= nil and Yield.keeps(v, nil, now) > 0 then Commons.ask(gid, "held.rope", Held.ROPES, 1, "to tie somebody with") else Commons.unask(gid, "held.rope") end
    return nil
end

Thread.facts["held.gaveup"] = function(c) return c.rec.gave ~= nil and Group.side(c.rec.gave.to) == Group.side(c.who) end
local function got(k) return function(c) return c.st.talk ~= nil and c.st.talk.gres == k end end
Thread.facts["held.joined"] = got("joined")
Thread.effects["gaveup"] = function(c, word)
    local t = c.st.talk
    local res
    if word == "tie" and Held.handsHook ~= nil then
        res = "tied"
        Held.handsHook(c.player, c.id, function()
            local why = Held.canTie(c.rec, c.player)
            if Yield.deal(c.rec, c.who, "tie", nil, c.player) ~= "tied" then HN.log(Store.fullName(c.rec) .. " is not tied: " .. tostring(why)) end
        end)
    else res = Yield.deal(c.rec, c.who, word, nil, c.player) end
    if t ~= nil then t.gres = res end
end

return Yield
