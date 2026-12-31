local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Paper = require "HumanNature/HN_Paper"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"

local War = {}
HN.War = War

War.ON = true
War.MOST = 4
War.SHARE = 0.5
War.BREAK = 0.33
War.HOME = 1.3
War.ASLEEP = 0.5
War.LUCK = 0.4
War.BOTH = 0.35
War.ROUNDS = 12
War.OUT_HP, War.OUT_WOUNDS = 50, 2
War.WOUNDS = { { "sc", 0.45 }, { "cu", 0.35 }, { "dw", 0.2 } }
War.GRUDGE = { sc = 8, cu = 14, dw = 26 }
War.MOTIVE = 12
War.RAID = 18
War.YOURS = { over = 1, rest = 1 }
War.M = { grudge = 1, need = 22, got = 4, fear = 0.6, cost = 1, odds = 10 }
War.NEEDY = 0.8
War.KIND, War.HONEST = 45, 50
War.GO = 5
War.G = { anger = 0.4, need = 10, nerve = 0.3, fear = 0.6, loyal = 0.2, temper = 0.1, cost = 0.5, hurt = 15, kind = 5 }
War.FOLD = 1.2
War.FOLD_NERVE = 0.01
War.GAVE = 0.5
War.ROBBED, War.ROBBED_F = 12, 10
War.CAME, War.CAME_F = 4, 4
War.RAIDED, War.RAIDED_F = 15, 12
War.LOOT = 6
War.COST = { wound = 4, lost = 6, nobody = 2, raid = 1 }
War.COST_HALF = 10 * 1440
War.SUE = 12
War.HELP = 25
War.REST = 7 * 1440
War.REST_FRESH = 2 * 1440
War.FRESH, War.FRESH_V = 3 * 1440, 6
War.SETTLED = { gave = 10, won = 12 }
War.FLEE = 2.2
War.AWAY = 220
War.onRaid = nil
War.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function roll() return ZombRand(10000) / 10000 end
local function isPerson(s) return type(s) == "string" and string.find(s, "^n%d+$") ~= nil end
local function isYou(side) return (Group.isId(side) and Group.isYours(side)) or (not Group.isId(side) and not isPerson(side)) end
local function did(what, a, b, more) War.last = { what = what, from = a, to = b, more = more } end

function War.of(gid, side, make)
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m == nil or m.war == nil then
        if not make then return nil end
        m = Group.slot(gid, side)
        m.war = { cost = 0, costAt = Group.now(), n = 0 }
    end
    return m.war
end
function War.cost(gid, side, now)
    local w = War.of(gid, side)
    if w == nil then return 0 end
    return w.cost * 0.5 ^ (((now or Group.now()) - w.costAt) / War.COST_HALF)
end
function War.addCost(gid, side, v, now)
    local w = War.of(gid, side, true)
    w.cost, w.costAt = War.cost(gid, side, now) + v, now
end

function War.odds(gid, side, now)
    local mine = 0
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and Health.overall(r) >= Envoy.HP then mine = mine + Group.might(r) end
    end
    local theirs = Group.strength(side, gid)
    if theirs <= 0 then return 2 end
    return mine / (theirs * War.HOME)
end

function War.wheels(side)
    if isYou(side) then
        if HN.CarTheft.mineNear() then return true end
    end
    for _, id in ipairs(Group.members(side)) do
        local r = Store.get(id)
        if r ~= nil and (r.car ~= nil or r.carId ~= nil) then return true end
    end
    return false
end
function War.motive(gid, side, now)
    local M = War.M
    local s = Group.standing(gid, side, now)
    local voice = Store.get(Group.voice(gid, now) or "")
    local v, why, kind = 0, nil, nil
    if s.word == "odds" or s.word == "enemies" then v, why = -s.like * M.grudge, "grudge" end
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if pe(voice, "kindness") < War.KIND and pe(voice, "honesty") < War.HONEST and s.word ~= "friends" and s.word ~= "good" then
        for _, k in ipairs({ "water", "food", "care" }) do
            local short = Commons.short(gid, k, now)
            if short >= War.NEEDY and m ~= nil and m.has ~= nil and m.has[k] then
                local n = short * M.need * (1 - pe(voice, "kindness") / 100)
                if n > v then v, why, kind = n, "need", k end
                break
            end
        end
    end
    if why == nil then return 0, nil, nil end
    if HN.CarTrade ~= nil and War.wheels(side) and not War.wheels(gid) then v = v * HN.CarTrade.ENVY[1] + HN.CarTrade.ENVY[2] end
    local odds = War.odds(gid, side, now)
    v = v - s.need * M.got - s.fear * M.fear - War.cost(gid, side, now) * M.cost + math.max(-2, math.min(1, odds - 1)) * M.odds
    if why == "grudge" then kind = Commons.worst(gid, now) end
    if kind == "arms" or kind == "rounds" or kind == "stuff" or kind == nil then kind = "food" end
    return v, why, kind
end

function War.rest(gid, side, now)
    for _, q in ipairs(Group.reasons(gid, side, now)) do
        if q.r.v ~= nil and q.r.v < 0 and math.abs(q.v) >= War.FRESH_V and now - q.r.at <= War.FRESH and q.r.k ~= "defied" and q.r.k ~= "refused" then
            local w = War.of(gid, side)
            if w == nil or w.raidAt == nil or q.r.at > w.raidAt + 60 then return War.REST_FRESH end
        end
    end
    return War.REST
end
function War.wouldGo(rec, side, now, need)
    local G = War.G
    local like, fear = Group.view(rec, side, now)
    local v = -like * G.anger + (need or 0) * G.need + (pe(rec, "nerve") - 50) * G.nerve - fear * G.fear + (pe(rec, "loyalty") - 50) * G.loyal
        + (pe(rec, "temper") - 50) * G.temper
    if rec.grp ~= nil then v = v - War.cost(rec.grp, side, now) * G.cost end
    if Health.overall(rec) < 80 then v = v - G.hurt end
    if pe(rec, "kindness") > 70 then v = v - G.kind end
    return v
end
function War.pick(gid, side, now, need, more)
    local list = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and Envoy.atHome(r) and Health.overall(r) >= Envoy.HP
            and Group.over(gid, "war.go|" .. r.id, side, War.wouldGo(r, side, now, need) + (more or 0) - War.GO, now) then
            list[#list + 1] = r
        end
    end
    table.sort(list, function(a, b)
        local x, y = Group.might(a), Group.might(b)
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    local most = math.min(War.MOST, math.max(1, math.floor(Group.size(gid) * War.SHARE)), Group.size(gid) - 1)
    if #list == 0 or most < 1 then return nil end
    local out = {}
    for i = 1, math.min(most, #list) do out[i] = list[i] end
    return out
end

function War.allies(gid, side, now)
    for _, ally in ipairs((function()
        local l = {}
        for s in pairs(Envoy.known(gid)) do l[#l + 1] = s end
        table.sort(l)
        return l
    end)()) do
        if Group.isId(ally) and ally ~= side and not Group.isYours(ally) and Envoy.busy(ally) == nil and Group.knowsHome(gid, ally) ~= nil then
            local back = Group.standing(ally, gid, now)
            local foe = Group.standing(ally, side, now)
            if back.like >= War.HELP and foe.word ~= "friends" and foe.word ~= "good" and foe.word ~= "afraid"
                and Group.over(ally, "war.help", gid, back.like - foe.like - War.HELP, now) then
                local out = {}
                for _, id in ipairs(Group.members(ally)) do
                    local r = Store.get(id)
                    if r ~= nil and #out < 2 and #out < Group.size(ally) - 1 and Envoy.atHome(r) and Health.overall(r) >= Envoy.HP
                        and War.wouldGo(r, side, now, 0) + (pe(r, "loyalty") - 50) * 0.3 + back.like * 0.3 > War.GO then
                        out[#out + 1] = r
                    end
                end
                if #out > 0 then return out, ally end
            end
        end
    end
    return nil
end

function War.folds(side, from, callers, hosts, now)
    local c, h = 0, 0
    for i = 1, #callers do c = c + Group.might(callers[i]) end
    for i = 1, #hosts do h = h + Group.might(hosts[i]) * War.HOME end
    if h <= 0 then return true end
    local voice = hosts[1]
    if Group.isId(side) then voice = Store.get(Group.voice(side, now) or "") or hosts[1] end
    local line = War.FOLD + (pe(voice, "nerve") - 50) * War.FOLD_NERVE + (pe(voice, "pride") - 50) * War.FOLD_NERVE * 0.5
    local x = c / h - line
    if Group.isId(side) then return Group.over(side, "war.fold", from, x, now) end
    return x > 0
end

local function goods(side, kind, now)
    local out = {}
    if Group.isId(side) then
        local g = Group.get(side)
        if g == nil then return out, function() return false end end
        local ammo = Commons.ammoOf(g, Group.members(side))
        for pass = 1, 2 do
            for _, e in ipairs(Commons.of(side) or {}) do
                if Commons.kind(e, ammo) == kind and (pass == 2 or Commons.amount(e, kind, now) > 0) then out[#out + 1] = e end
            end
            if #out > 0 or kind == "food" then break end
            kind = "food"
        end
        return out, function(e) return Commons.take(side, e) end
    end
    local r = Store.get(side)
    local store = r ~= nil and r.home ~= nil and r.home.store or {}
    for i = 1, #store do out[#out + 1] = store[i] end
    return out, function(e)
        for i = #store, 1, -1 do if store[i] == e then table.remove(store, i) return true end end
        return false
    end
end

local function carryOff(list, take, who, n)
    local got = 0
    for i = 1, #list do
        if got >= n then break end
        for j = 1, #who do
            if Carry.fits(who[j], list[i]) and take(list[i]) then
                Carry.put(who[j], list[i])
                got = got + 1
                break
            end
        end
    end
    return got
end

Envoy.acts.demand = { arrive = function(t, who, hosts, now)
    local a, b, kind = t.from, t.to, t.d.kind or "food"
    if Group.isId(b) and (Group.get(b) == nil or Group.isYours(b)) then return "nobody" end
    local w = War.of(a, b, true)
    local hostVoice = hosts[1]
    if War.folds(b, a, who, hosts, now) then
        local list, take = goods(b, kind, now)
        local n = carryOff(list, take, who, math.max(1, math.ceil(#list * War.GAVE)))
        if n == 0 then
            if Group.isId(b) then Group.note(b, a, { k = "demand", v = -War.CAME, f = War.CAME_F, by = who[1].id, src = hostVoice.id, what = "came to their door with demands", own = true }, now) end
            local ma = Group.slot(a, b)
            ma.has = ma.has or {}
            ma.has[kind], ma.hasAt = false, now
            w.step, w.at, w.raidAt = nil, now, now
            did("nothing", a, b, 0)
            HN.log(Group.sideName(b) .. " have nothing to hand over to " .. Group.name(a))
            return "nothing"
        end
        if Group.isId(b) then
            Group.note(b, a, { k = "robbed", v = -War.ROBBED, f = War.ROBBED_F, by = who[1].id, src = hostVoice.id, what = "made them hand over " .. Envoy.KIND_WORD[kind], own = true }, now)
        else
            Grudge.add(hostVoice, who[1].id, War.ROBBED, nil, { k = "struck", what = "made them hand over what they had" })
            Grudge.scare(hostVoice, who[1].id, War.ROBBED_F)
        end
        w.step, w.at = nil, now
        Group.note(a, b, { k = "amends", v = War.SETTLED.gave, by = hostVoice.id, src = who[1].id, what = "gave way when it came to it" }, now)
        did("gave", a, b, n)
        HN.log(Group.sideName(b) .. " give way to " .. Group.name(a) .. ": " .. n .. " thing(s) handed over")
        return "gave"
    end
    if Group.isId(b) then
        Group.note(b, a, { k = "demand", v = -War.CAME, f = War.CAME_F, by = who[1].id, src = hostVoice.id, what = "came to their door with demands", own = true }, now)
    else
        Grudge.add(hostVoice, who[1].id, War.CAME, nil, { k = "struck", what = "came to their door with demands" })
    end
    Group.note(a, b, { k = "defied", v = -3, by = hostVoice.id, src = who[1].id, what = "would not make it good", own = true }, now)
    w.step, w.at = "raid", now
    did("refused", a, b)
    HN.log(Group.sideName(b) .. " send " .. Group.name(a) .. " away with nothing")
    return "refused"
end }

local function woundKind()
    local r, sum = roll(), 0
    for i = 1, #War.WOUNDS do
        sum = sum + War.WOUNDS[i][2]
        if r < sum then return War.WOUNDS[i][1] end
    end
    return War.WOUNDS[#War.WOUNDS][1]
end

function War.fight(att, def, defHome, speakA, speakD, now)
    local function side(list, home)
        local s = { all = {}, n = #list, out = 0, hurt = 0, outIds = {} }
        for i = 1, #list do
            local f = 1
            if home then f = War.HOME end
            if Needs.asleep(list[i]) then f = f * War.ASLEEP end
            s.all[i] = { r = list[i], f = f, w = 0, out = false }
        end
        return s
    end
    local A, D = side(att, false), side(def, defHome)
    local function power(s)
        local v = 0
        for i = 1, #s.all do if not s.all[i].out then v = v + Group.might(s.all[i].r) * s.all[i].f end end
        return v * (1 + (roll() * 2 - 1) * War.LUCK)
    end
    local function hit(s, o)
        local up = {}
        for i = 1, #s.all do if not s.all[i].out then up[#up + 1] = s.all[i] end end
        if #up == 0 then return end
        local x = up[1 + math.floor(roll() * #up)]
        if x == nil then x = up[#up] end
        local kind = woundKind()
        if HN.Armor ~= nil and HN.Armor.stops(x.r, kind) then return end
        Health.wound(x.r, Health.hitPart(), kind, Health.now(), nil, "a fight")
        x.w, s.hurt = x.w + 1, s.hurt + 1
        local by = nil
        for i = 1, #o.all do if not o.all[i].out and by == nil then by = o.all[i].r end end
        if by ~= nil then
            Grudge.add(x.r, by.id, War.GRUDGE[kind] or 10, nil, { k = "struck", what = "wounded them in a fight" })
            Grudge.scare(x.r, by.id, (War.GRUDGE[kind] or 10) * 0.5)
        end
        if x.w >= War.OUT_WOUNDS or Health.overall(x.r) < War.OUT_HP then
            x.out = true
            s.out = s.out + 1
            s.outIds[#s.outIds + 1] = x.r.id
        end
    end
    local function broken(s, speak)
        if s.n == 0 or s.out >= s.n then return true end
        if s.out / s.n >= War.BREAK then return true end
        for i = 1, #s.all do if s.all[i].out and s.all[i].r.id == speak then return true end end
        return false
    end
    local res = { rounds = 0 }
    if D.n == 0 then res.won = "att" end
    while res.won == nil and res.rounds < War.ROUNDS do
        res.rounds = res.rounds + 1
        local pa, pd = power(A), power(D)
        if pa >= pd then
            hit(D, A)
            if roll() < War.BOTH then hit(A, D) end
        else
            hit(A, D)
            if roll() < War.BOTH then hit(D, A) end
        end
        if broken(D, speakD) then res.won = "att" elseif broken(A, speakA) then res.won = "def" end
    end
    if res.won == nil then res.won = "def" end
    res.hurtA, res.hurtD, res.outA, res.outD = A.hurt, D.hurt, A.outIds, D.outIds
    return res
end

Envoy.acts.raid = { empty = true, arrive = function(t, who, hosts, now)
    local a, b, kind = t.from, t.to, t.d.kind or "food"
    if Group.isId(b) and (Group.get(b) == nil or Group.isYours(b)) then return "nobody" end
    local w = War.of(a, b, true)
    w.n = (w.n or 0) + 1
    local def, home = {}, Envoy.place(b)
    for _, id in ipairs(Group.people(b)) do
        local r = Store.get(id)
        if r ~= nil and home ~= nil and r.home ~= nil and r.home.b == home.b and r.pp == nil and Paper.bodies[r.id] == nil and Paper.atHome(r) then def[#def + 1] = r end
    end
    local list, take = goods(b, kind, now)
    if #def == 0 then
        local n = carryOff(list, take, who, War.LOOT * #who)
        w.step, w.at = nil, now
        did("empty", a, b, n)
        HN.log(Group.name(a) .. " find nobody home at " .. Group.sideName(b) .. "'s and take " .. n .. " thing(s)")
        return "empty"
    end
    local nowMin = math.floor(now + 0.5)
    for i = 1, #who do
        for j = 1, #def do
            Meet.face(who[i], def[j].id, nowMin).h = home.b
            Meet.face(def[j], who[i].id, nowMin)
        end
    end
    local res = War.fight(who, def, true, Group.voice(a, now), Group.isId(b) and Group.voice(b, now) or b, now)
    local up = {}
    for i = 1, #who do
        local out = false
        for _, id in ipairs(res.outA) do if id == who[i].id then out = true end end
        if not out then up[#up + 1] = who[i] end
    end
    local n = 0
    if res.won == "att" then n = carryOff(list, take, up, War.LOOT * #up) end
    if Group.isId(b) then
        Group.note(b, a, { k = "raid", v = -War.RAIDED, f = War.RAIDED_F * (res.won == "att" and 1 or 0.4), by = who[1].id, src = def[1].id, what = res.won == "att" and "raided their house and took what they wanted" or "came at their house and were beaten off", own = true }, now)
        Group.slot(b, a).war = Group.slot(b, a).war or { cost = 0, costAt = now, n = 0 }
        Group.slot(b, a).war.hit = now
        War.addCost(b, a, War.COST.wound * res.hurtD + (res.won == "att" and War.COST.lost or 0), now)
    end
    War.addCost(a, b, War.COST.raid + War.COST.wound * res.hurtA + (res.won == "def" and War.COST.lost or 0), now)
    if t.d.ally ~= nil and Group.get(t.d.ally) ~= nil then
        Group.note(a, t.d.ally, { k = "stood", v = 10, what = "stood with them when it came to a fight" }, now)
        if Group.isId(b) then Group.note(b, t.d.ally, { k = "raid", v = -War.RAIDED * 0.5, by = who[#who].id, src = def[1].id, what = "came along on a raid on their house", own = true }, now) end
    end
    w.raidAt = now
    if res.won == "att" then
        w.step, w.at = nil, now
        if n > 0 or t.d.why == "grudge" then Group.note(a, b, { k = "settled", v = War.SETTLED.won, by = def[1].id, src = who[1].id, what = "took what they felt they were owed" }, now) end
        if n == 0 then
            local ma = Group.slot(a, b)
            ma.has = ma.has or {}
            ma.has[kind], ma.hasAt = false, now
        end
    else w.at = now end
    did(res.won == "att" and "won" or "lost", a, b, { res = res, loot = n })
    HN.log(Group.name(a) .. " raid " .. Group.sideName(b) .. ": " .. (res.won == "att" and ("they carry off " .. n .. " thing(s)") or "they are beaten off")
        .. "; " .. res.hurtA .. " wound(s) among those who came, " .. res.hurtD .. " among those at home")
    return res.won == "att" and "won" or "lost"
end }

Envoy.truceHook = function(gid, side, now)
    local w = War.of(gid, side)
    if w == nil then return 0 end
    return War.cost(gid, side, now) * 2 + ((w.hit ~= nil and now - w.hit < 7 * 1440) and 6 or 0)
end
Envoy.onTruce = function(a, b, now)
    for _, x in ipairs({ { a, b }, { b, a } }) do
        local w = Group.isId(x[1]) and War.of(x[1], x[2]) or nil
        if w ~= nil then w.step, w.hit = nil, nil end
    end
end
Envoy.truceBroken = function(gid, side, now)
    local w = War.of(gid, side, true)
    w.step, w.at = "raid", now
end

function War.flee(gid, from, now)
    local g = Group.get(gid)
    local home, foe = Group.home(gid), Envoy.place(from)
    if g == nil or home == nil or Group.isYours(gid) then return false end
    local list = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r == nil or Paper.bodies[id] ~= nil then return false end
        list[#list + 1] = r
    end
    if #list == 0 or getCell():getGridSquare(home.x, home.y, 0) ~= nil then return false end
    local dx, dy = 1, 0
    if foe ~= nil then
        dx, dy = home.x - foe.x, home.y - foe.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < 1 then dx, dy = 1, 0 else dx, dy = dx / d, dy / d end
    end
    local lead = Store.get(Group.voice(gid, now) or "") or list[1]
    local h = Paper.house({ id = lead.id, hh = lead.hh, x = math.floor(home.x + dx * War.AWAY), y = math.floor(home.y + dy * War.AWAY), z = 0 }, "supplies")
    if h == nil or h == false or h.x == nil or h.b == home.b then return false end
    if foe ~= nil and HN.dist2(h.x, h.y, foe.x, foe.y) < HN.dist2(home.x, home.y, foe.x, foe.y) + War.AWAY * War.AWAY * 0.25 then return false end
    local stock = {}
    for _, e in ipairs(g.stock or {}) do stock[#stock + 1] = e end
    table.sort(stock, function(p, q) return ((p.ok ~= nil or p.cn ~= nil) and 1 or 0) > ((q.ok ~= nil or q.cn ~= nil) and 1 or 0) end)
    for i = 1, #stock do
        for j = 1, #list do
            if Carry.fits(list[j], stock[i]) and Commons.take(gid, stock[i]) then
                Carry.put(list[j], stock[i])
                break
            end
        end
    end
    local left = g.stock ~= nil and #g.stock or 0
    if left > 0 and g.b ~= nil then
        local t = Store.houses("grpLeft")
        t[g.b] = t[g.b] or { l = {}, at = now }
        for i = 1, left do t[g.b].l[#t[g.b].l + 1] = g.stock[i] end
    end
    g.stock, g.real, g.owe, g.full = nil, nil, nil, nil
    for j = 1, #list do if list[j].party ~= nil then Party.leave(list[j], "they all go together", true) end end
    for j = 1, #list do House.leave(list[j], "it is not safe there any more", true) end
    for j = 1, #list do
        list[j].home, list[j].pp = nil, nil
        Store.setPos(list[j], h.x, h.y, h.z or 0)
    end
    local s = h.bed or h
    lead.home = { b = h.b, x = s.x, y = s.y, z = s.z or 0, q = 20, at = math.floor(now), wet = h.wet, far = true }
    local hid = House.found(lead.home, lead)
    for j = 1, #list do if list[j] ~= lead then House.moveIn(list[j], hid, "need", lead.id) end end
    Group.touch()
    local w = War.of(gid, from)
    if w ~= nil then w.step, w.hit = nil, nil end
    did("fled", gid, from, left)
    HN.log(Group.name(gid) .. " pack up and move to a house at " .. s.x .. "," .. s.y .. ": " .. Group.sideName(from) .. " are too much for them" .. (left > 0 and (" (" .. left .. " thing(s) stay behind)") or ""))
    return true
end

function War.sue(gid, g, side, now)
    local w = War.of(gid, side)
    if w == nil or w.hit == nil or now - w.hit > 7 * 1440 or Envoy.truce(gid, side, now) ~= nil then return nil end
    if isYou(side) then
        if Envoy.wantsTruce(gid, side, now) >= War.SUE and (w.suedAt == nil or now - w.suedAt >= 3 * 1440) and Envoy.intend(gid, "truce", side, nil, now) then
            w.suedAt = now
            return "truce"
        end
        return nil
    end
    local s = Group.standing(gid, side, now)
    local mine, seen = Group.strength(gid), Group.strength(side, gid)
    local ratio = mine > 0 and seen / mine or 3
    if ratio >= War.FLEE and (w.fledAt == nil) and Group.over(gid, "war.flee", side, ratio - War.FLEE + s.fear * 0.02, now) then
        w.fledAt = now
        if War.flee(gid, side, now) then return "flee" end
    end
    if Envoy.wantsTruce(gid, side, now) + s.fear * 0.5 - math.max(0, -s.like) * 0.3 >= War.SUE and Group.knowsHome(gid, side) ~= nil and (w.suedAt == nil or now - w.suedAt >= 3 * 1440) then
        local who = Envoy.pick(gid, 1, side, now)
        if who == nil then
            local v = Store.get(Group.voice(gid, now) or "")
            if v ~= nil and Envoy.atHome(v) and Group.size(gid) > 1 then who = { v } end
        end
        if who ~= nil then
            local t = Envoy.start(gid, "truce", side, who, { kind = "food" }, now)
            if t ~= nil then
                w.suedAt = now
                if Commons.short(gid, "food", now) < Envoy.ASK then Envoy.mark(t, Envoy.loadUp(gid, "food", 1, who, now)) end
                return "truce"
            end
        end
    end
    return nil
end

function War.think(gid, g, now)
    if not War.ON or Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    local sides = {}
    for s in pairs(Envoy.known(gid)) do sides[#sides + 1] = s end
    table.sort(sides)
    for _, side in ipairs(sides) do
        local did1 = War.sue(gid, g, side, now)
        if did1 ~= nil then return did1 end
    end
    if Group.get(gid) == nil or g.hh == nil then return nil end
    local best, bv, bwhy, bkind = nil, 0, nil, nil
    for _, side in ipairs(sides) do
        if Envoy.truce(gid, side, now) == nil then
            local v, why, kind = War.motive(gid, side, now)
            if why ~= nil and v > bv then best, bv, bwhy, bkind = side, v, why, kind end
        end
    end
    if best == nil then return nil end
    local m = Group.slot(gid, best)
    local w = War.of(gid, best)
    local step = w ~= nil and w.step or nil
    if step == nil and bwhy == "grudge" and (m.warned == nil or now - m.warned > Envoy.WARNED_MIN) then return nil end
    if w ~= nil and w.at ~= nil and now - w.at < 1440 then return nil end
    if w ~= nil and w.raidAt ~= nil and now - w.raidAt < War.rest(gid, best, now) * (isYou(best) and War.YOURS.rest or 1) then return nil end
    local need = bwhy == "need" and Commons.short(gid, bkind, now) or 0
    if step ~= "raid" then
        if not Group.over(gid, "war.demand", best, bv - War.MOTIVE, now) then return nil end
        if isYou(best) then
            if (m.meantDemand == nil or now - m.meantDemand >= War.REST) and Envoy.intend(gid, "demand", best, { kind = bkind, why = bwhy }, now) then
                m.meantDemand = now
                return "demand"
            end
            return nil
        end
        if Group.knowsHome(gid, best) == nil then return nil end
        local who = War.pick(gid, best, now, need, 5)
        if who == nil or (#who < 2 and Group.size(gid) >= 4) then
            War.addCost(gid, best, War.COST.nobody, now)
            did("nobody", gid, best)
            return nil
        end
        local t = Envoy.start(gid, "demand", best, who, { kind = bkind, why = bwhy }, now)
        if t == nil then return nil end
        w = War.of(gid, best, true)
        w.at, w.why, w.kind = now, bwhy, bkind
        return "demand"
    end
    if isYou(best) and War.YOURS.never then return nil end
    if not Group.over(gid, "war.raid", best, bv - War.RAID * (isYou(best) and War.YOURS.over or 1), now) then return nil end
    local who = War.pick(gid, best, now, need, 0)
    if isYou(best) then
        local ids = {}
        for i = 1, who ~= nil and #who or 0 do ids[i] = who[i].id end
        local went = who ~= nil
        if War.onRaid ~= nil then went = HN.tryOnce("war.onRaid", War.onRaid, gid, best, ids) == true end
        if not went then return nil end
        w.at, w.raidAt = now, now
        War.addCost(gid, best, War.COST.raid, now)
        did("you", gid, best, ids)
        return "raid"
    end
    if who == nil then
        War.addCost(gid, best, War.COST.nobody, now)
        did("nobody", gid, best)
        HN.log("Nobody of " .. Group.name(gid) .. " will go against " .. Group.sideName(best))
        return nil
    end
    if Group.knowsHome(gid, best) == nil then return nil end
    local friends, ally = War.allies(gid, best, now)
    local t = Envoy.start(gid, "raid", best, who, { kind = w.kind or bkind, why = bwhy }, now)
    if t == nil then return nil end
    if friends ~= nil then
        t.d.ally = ally
        for i = 1, #friends do
            t.who[#t.who + 1] = friends[i].id
            friends[i].pp = { til = now + Envoy.LOST_MIN + 60, trip = t.id }
        end
        HN.log(#friends .. " of " .. Group.name(ally) .. " go with them")
    end
    w.at = now
    return "raid"
end
table.insert(Envoy.thinkers, 1, War.think)

function War.send(gid, kind, to, who, data, now)
    now = now or Group.now()
    if kind ~= "demand" and kind ~= "raid" then return nil, "kind" end
    local go = {}
    for i = 1, #who do
        if Envoy.atHome(who[i]) and Health.overall(who[i]) >= Envoy.HP and War.wouldGo(who[i], to, now, 0) + (kind == "demand" and 5 or 0) > War.GO then go[#go + 1] = who[i] end
    end
    if #go == 0 then return nil, "unwilling" end
    return Envoy.start(gid, kind, to, go, data or { kind = "food" }, now)
end

function War.describe(rec, me)
    local gid = Group.of(rec)
    if gid == nil then return nil end
    local w = War.of(gid, Group.side(me))
    if w == nil then return nil end
    if w.step == "raid" then return "They have had enough of words with you" end
    if War.cost(gid, Group.side(me)) >= 6 then return "The quarrel with you has cost them" end
    return nil
end

return War
