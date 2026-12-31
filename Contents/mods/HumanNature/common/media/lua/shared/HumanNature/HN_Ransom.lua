local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Feud = require "HumanNature/HN_Feud"
local Come = require "HumanNature/HN_Come"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Held = require "HumanNature/HN_Held"
local Yield = require "HumanNature/HN_Yield"
local Raid = require "HumanNature/HN_Raid"
local Captive = require "HumanNature/HN_Captive"
require "HumanNature/HN_HeldMind"
require "HumanNature/HN_HeldWork"

local Ransom = {}
HN.Ransom = Ransom

Ransom.ON = true
Ransom.YOURS = true
Ransom.WAIT = 720
Ransom.AGAIN = 2 * 1440
Ransom.LIKE = 4
Ransom.GOODS = 4
Ransom.W = { odds = 20, nerve = 0.3, proud = 0.2, food = 25, like = 0.4 }
Ransom.TAKES = { food = 20, hate = 0.4, kind = 0.3, base = 2 }
Ransom.COMES = 8
Ransom.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function did(what, from, to, id) Ransom.last = { what = what, from = from, to = to, id = id } end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end

function Ransom.bond(rec, gid)
    local sum, n = 0, 0
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and r ~= rec and r.held == nil then
            local v = Bond.trust(r, rec.id)
            if r.home ~= nil and rec.held ~= nil and rec.held.home ~= nil and r.home.b == rec.held.home.b then v = v + 6 end
            sum, n = sum + v, n + 1
        end
    end
    if n == 0 then return -100, 0 end
    return sum / n, n
end
function Ransom.taken(gid)
    local out = {}
    if not Held.any() then return out end
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and r.held ~= nil and r.held.run == nil then out[#out + 1] = r end
    end
    return out
end
function Ransom.choose(gid, rec, side, now)
    local W = Ransom.W
    local bond, n = Ransom.bond(rec, gid)
    if n == 0 or bond < Ransom.LIKE then return "nothing", bond end
    local voice = Store.get(Group.voice(gid, now) or "")
    local odds = War.odds(gid, side, now)
    local m = Group.get(gid).mem ~= nil and Group.get(gid).mem[side] or nil
    local refused = m ~= nil and m.ransomNo ~= nil and now - m.ransomNo < 10 * 1440
    local bold = (odds - 1) * W.odds + (pe(voice, "nerve") - 50) * W.nerve + (pe(voice, "pride") - 50) * W.proud + bond * W.like
    local w = War.of(gid, side)
    if w ~= nil and w.raidAt ~= nil and now - w.raidAt < War.rest(gid, side, now) then return "nothing", bond end
    if refused then return Group.over(gid, "ransom.fetch", side, bold + 4, now) and "fetch" or "nothing", bond end
    local goods = 0
    for _, e in ipairs(Commons.of(gid) or {}) do if Commons.kind(e) == "food" then goods = goods + 1 end end
    if n >= 2 and Group.over(gid, "ransom.demand", side, bold - 6, now) then return "demand", bond end
    if goods >= Ransom.GOODS and Commons.short(gid, "food", now) < 0.9 then return "pay", bond end
    if n >= 2 and bold > -6 then return "demand", bond end
    return "nothing", bond
end
function Ransom.takes(voice, side, from, n, now)
    local T = Ransom.TAKES
    local short = Group.isId(side) and Commons.short(side, "food", now) or 0.5
    local hate = Group.isId(side) and math.max(0, -Group.standing(side, from, now).like) or 0
    return T.base + n * 2 + short * T.food - hate * T.hate + (pe(voice, "kindness") - 50) * T.kind > 0
end
local function goHome(rec, how) Held.free(rec, how or "back") end

function Ransom.think(gid, g, now)
    if not Ransom.ON or not Held.any() or Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    for _, r in ipairs(Ransom.taken(gid)) do
        local side = Held.side(r)
        if side ~= nil and side ~= gid and now - r.held.at >= Ransom.WAIT and (r.held.sent == nil or now - r.held.sent >= Ransom.AGAIN) then
            local what = Ransom.choose(gid, r, side, now)
            local key = nil
            if Group.isId(side) then key = Group.keys(side)[1] elseif Party.isYou(side) then key = side end
            r.held.sent = now
            did(what, gid, side, r.id)
            if what == "nothing" then return nil end
            if key ~= nil then return Ransom.toYou(gid, r, key, what, now) end
            if Group.isId(side) and Group.home(side) ~= nil and not Group.isYours(side) then
                if what == "fetch" then
                    local who = War.pick(gid, side, now, 0, 10)
                    local t = who ~= nil and Envoy.start(gid, "raid", side, who, { kind = "food", why = "rescue", id = r.id }, now) or nil
                    if t ~= nil then War.of(gid, side, true).at = now return "raid" end
                    return nil
                end
                local who = Envoy.pick(gid, what == "demand" and 2 or 1, side, now)
                local t = who ~= nil and Envoy.start(gid, what == "pay" and "ransom" or "giveback", side, who, { kind = "food", id = r.id }, now) or nil
                if t == nil then return nil end
                if what == "pay" then Envoy.mark(t, Envoy.loadUp(gid, "food", Ransom.GOODS, who, now)) end
                return what
            end
        end
    end
    return nil
end
table.insert(Envoy.thinkers, 1, Ransom.think)

function Ransom.toYou(gid, rec, key, what, now)
    if Visit.knowsYou(gid, key) == nil then
        if rec.held.seen or HN.RT.bodies[rec.id] ~= nil then return nil end
        return nil
    end
    if what == "fetch" then
        local w = War.of(gid, Group.side(key), true)
        w.step, w.why = "raid", "grudge"
        return War.onRaid(gid, Group.side(key), {}) and "raid" or nil
    end
    local who = Visit.pick(gid, what == "demand" and 3 or 1, key, now, what == "demand" and "demand" or nil, 0)
    if who == nil then local v = Store.get(Group.voice(gid, now) or "") if v ~= nil and Visit.free(v) then who = { v } end end
    if who == nil then return nil end
    local v = Visit.start(gid, what == "pay" and "ransom" or "giveback", key, who, { kind = "food", id = rec.id, name = rec.first }, now)
    if v == nil then return nil end
    if what == "pay" then
        local l = Envoy.loadUp(gid, "food", 99, who, now)
        for i = 1, #l do l[i].cg = v.id end
        if #l == 0 then Visit.over(v, "nothing") return nil end
    end
    return what
end

Envoy.acts.ransom = { arrive = function(t, who, hosts, now)
    local r = Store.get(t.d.id or "")
    if r == nil or r.held == nil or Held.side(r) ~= Group.side(t.to) then return "gone" end
    local voice = Store.get(Group.isId(t.to) and Group.voice(t.to, now) or t.to) or hosts[1]
    local n = #Envoy.cargo(t, who)
    if not Ransom.takes(voice, t.to, t.from, n, now) then
        Group.slot(t.from, t.to).ransomNo = now
        did("turned down", t.from, t.to, r.id)
        return "no"
    end
    if Group.isId(t.to) then Envoy.deliver(t, who, now) end
    goHome(r)
    Store.setPos(r, who[1].x, who[1].y, who[1].z)
    did("paid", t.from, t.to, r.id)
    HN.log(Group.name(t.from) .. " buy " .. Store.fullName(r) .. " back from " .. Group.sideName(t.to))
    return "paid"
end }
Envoy.acts.giveback = { arrive = function(t, who, hosts, now)
    local r = Store.get(t.d.id or "")
    if r == nil or r.held == nil or Held.side(r) ~= Group.side(t.to) then return "gone" end
    if War.folds(t.to, t.from, who, hosts, now) then
        goHome(r)
        Store.setPos(r, who[1].x, who[1].y, who[1].z)
        did("handed over", t.from, t.to, r.id)
        HN.log(Group.sideName(t.to) .. " hand " .. Store.fullName(r) .. " over")
        return "gave"
    end
    Group.slot(t.from, t.to).ransomNo = now
    r.held.sent = nil
    did("refused", t.from, t.to, r.id)
    return "refused"
end }
Envoy.WEIGHT.ransom, Envoy.WEIGHT.giveback = 4, 4
local raid = Envoy.acts.raid.arrive
Envoy.acts.raid.arrive = function(t, who, hosts, now)
    local res = raid(t, who, hosts, now)
    if (res == "won" or res == "empty") and Held.any() then
        for _, r in ipairs(Ransom.taken(t.from)) do
            if Held.side(r) == Group.side(t.to) then
                goHome(r)
                did("fetched", t.from, t.to, r.id)
                HN.log(Group.name(t.from) .. " bring " .. Store.fullName(r) .. " home")
            end
        end
    end
    return res
end

Visit.LINE.ransom, Visit.LINE.giveback = "groups.doorransom", "groups.doorgiveback"
Visit.CARGO.ransom = true
Thread.facts["envoy.ransom"] = function(c) local m = Parley.matter(c) return m ~= nil and m.k == "ransom" end
Thread.facts["envoy.giveback"] = function(c) local m = Parley.matter(c) return m ~= nil and m.k == "giveback" end
Thread.facts["ransom.done"] = function(c) local m = Parley.matter(c) return m ~= nil and (m.res == "back" or m.res == "paid") end
local slot = Thread.slots["theirone"]
Thread.slots["theirone"] = function(c)
    local m = Parley.matter(c)
    if m ~= nil and m.d ~= nil and m.d.id ~= nil and Store.get(m.d.id) ~= nil then return Store.get(m.d.id).first end
    return slot ~= nil and slot(c) or nil
end
local function hand(m, c, now)
    local r = Store.get(m.d.id or "")
    if r == nil or r.held == nil or not Held.yours(r, m.to) then return nil end
    goHome(r)
    if HN.RT.bodies[r.id] ~= nil then
        r.vis = { id = m.id }
        m.who[#m.who + 1] = r.id
        Goals.news(r.id)
    end
    return r
end
Parley.kinds.ransom = function(m, word, c, now)
    if word == "yes" then
        if hand(m, c, now) == nil then return "nothing" end
        local n = 0
        for _, q in ipairs(Visit.cargo(m)) do
            local item = Carry.make(q.e)
            if item ~= nil and Carry.drop(q.rec, q.e) then q.e.cg = nil c.player:getInventory():AddItem(item) n = n + 1 end
        end
        Group.note(m.from, Group.side(m.to), { k = "ransom", v = 6, by = m.to, src = c.rec.id, what = "let one of theirs go for what they brought" }, now)
        did("paid", m.from, m.to, m.d.id)
        return "paid"
    end
    Group.slot(m.from, Group.side(m.to)).ransomNo = now
    Group.note(m.from, Group.side(m.to), { k = "kept", v = -12, by = m.to, src = c.rec.id, what = "would not give one of theirs back", own = true }, now)
    return "no"
end
Parley.kinds.giveback = function(m, word, c, now)
    if word == "yes" then
        if hand(m, c, now) == nil then return "nothing" end
        Group.note(m.from, Group.side(m.to), { k = "ransom", v = 8, by = m.to, src = c.rec.id, what = "gave one of theirs back" }, now)
        did("handed over", m.from, m.to, m.d.id)
        return "back"
    end
    if word == "threat" and Parley.cowed(m, c.rec, c.player, now) then
        Group.note(m.from, Group.side(m.to), { k = "threat", v = -4, f = Parley.FEAR, by = m.to, src = c.rec.id, what = "faced them down over one of theirs", own = true }, now)
        return "cowed"
    end
    local s = Group.slot(m.from, Group.side(m.to))
    s.ransomNo = now
    Group.note(m.from, Group.side(m.to), { k = "kept", v = -12, by = m.to, src = c.rec.id, what = "would not give one of theirs back", own = true }, now)
    local w = War.of(m.from, Group.side(m.to), true)
    w.step, w.at, w.why = "raid", now, "grudge"
    return "refused"
end

local function yoursThere(c)
    local gid = c.rec.grp
    if gid == nil or not Held.any() then return nil end
    for _, r in ipairs(Held.of(gid)) do if r.grp ~= nil and r.grp == Group.of(c.who) or r.held.party ~= nil and r.held.party.w == c.who or Bond.friend(r, c.who) then return r end end
    return nil
end
Thread.facts["ransom.yoursthere"] = function(c) return c.rec.held == nil and yoursThere(c) ~= nil end
Thread.facts["ransom.canpay"] = function(c) return #Parley.goods(c.player, "food") >= Ransom.GOODS end
Thread.slots["yourone"] = function(c) local r = yoursThere(c) return r ~= nil and r.first or nil end
Parley.words.buyback = function(c, gid, key, side, now)
    local r = yoursThere(c)
    if r == nil then return "no" end
    local voice = Store.get(Group.voice(gid, now) or "") or c.rec
    if not Ransom.takes(voice, gid, side, Ransom.GOODS, now) then return "no" end
    if Parley.hand(c.player, { chance = true }, c.rec, c.st, "food", Ransom.GOODS, now) == 0 then return "none" end
    goHome(r)
    did("bought", side, gid, r.id)
    return "gave"
end
Parley.words.handover = function(c, gid, key, side, now)
    local r = yoursThere(c)
    if r == nil then return "no" end
    local ratio = Parley.yourMight(c.player) / math.max(1, Group.strength(gid))
    if Group.over(gid, "ransom.fold", side, (ratio - 1) * 20 - (pe(Store.get(Group.voice(gid, now) or ""), "nerve") - 50) * 0.3, now) then
        goHome(r)
        did("handed over", side, gid, r.id)
        return "gave"
    end
    Group.note(gid, side, { k = "threat", v = -4, by = key, src = c.rec.id, what = "came for one of theirs with threats", own = true }, now)
    return "no"
end

Come.SCORE.rescue, Come.SCORE.ransom = 66, 66
function Ransom.sendWord(key, now)
    local c = Captive.of(key)
    if c == nil then return end
    c.word = math.min(c.word or now + 120, now + 120)
end
function Ransom.friends(key, now)
    local out, gid = {}, Group.of(key)
    for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
        local r = Store.get(id)
        if r ~= nil and r.held == nil and r.gave == nil and r.come == nil and r.vis == nil and Health.overall(r) >= 60 then
            local v = Bond.trust(r, key) + (pe(r, "loyalty") - 50) * 0.2 + (pe(r, "nerve") - 50) * 0.2
            if v >= Ransom.COMES then out[#out + 1] = { r = r, v = v } end
        end
    end
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.r.id < b.r.id end)
    local l = {}
    for i = 1, math.min(3, #out) do l[i] = out[i].r end
    return l
end
function Ransom.yours(now)
    if not Ransom.YOURS or Store.houseCount("held") == 0 then return nil end
    local p = player()
    if p == nil then return nil end
    local key = Grudge.key(p)
    local c = Captive.of(key)
    if c == nil or not c.there then return nil end
    c.word = c.word or c.at + 1440
    if now < c.word or c.sent ~= nil and now - c.sent < Ransom.AGAIN then return nil end
    local l = Ransom.friends(key, now)
    c.sent = now
    if #l == 0 then did("nobody comes", key, c.by) return nil end
    local food, first = 0, l[1]
    for _, r in ipairs(l) do Carry.best(r, function(e) if Commons.kind(e) == "food" then food = food + 1 end return nil end) end
    local mine, theirs = 0, Group.isId(c.by) and Group.strength(c.by) or 40
    for _, r in ipairs(l) do mine = mine + Group.might(r) end
    local why = nil
    if food >= Ransom.GOODS then why = "ransom" elseif mine >= theirs * 0.7 then why = "rescue" end
    if why == nil then did("too few", key, c.by) return nil end
    for i, r in ipairs(l) do
        if why == "rescue" or i <= 2 then
            if r.party ~= nil and r.party.w == key then r.party.lost, r.party.stay = nil, nil end
            Come.start(r, c.place.x, c.place.y, c.place.z or 0, key, why)
        end
    end
    did(why, key, c.by, first.id)
    HN.log(#l .. " of your people set out for you (" .. why .. ")")
    return why
end
Group.onHour(function(now) HN.tryOnce("ransom.yours", Ransom.yours, now) end)

local there = Come.there
Come.there = function(rec)
    local k = rec.come
    if k == nil or k.why ~= "rescue" and k.why ~= "ransom" then return there(rec) end
    local c = Captive.of(k.who)
    if c == nil then return there(rec) end
    local p = player()
    local body = HN.RT.bodies[rec.id]
    if body == nil or p == nil then return end
    local l = Captive.keepers(c, p, false)
    if k.why == "ransom" then
        local food = {}
        Carry.best(rec, function(e) if Commons.kind(e) == "food" then food[#food + 1] = e end return nil end)
        local voice = Captive.voice(c)
        Come.stop(rec)
        if #food > 0 and voice ~= nil and Ransom.takes(voice, c.by, Group.side(k.who), math.min(#food, Ransom.GOODS) + 2, Group.now()) then
            for i = 1, math.min(#food, Ransom.GOODS) do if Carry.drop(rec, food[i]) then if Group.isId(c.by) then Commons.put(c.by, food[i], true) else Carry.put(voice, food[i]) end end end
            Talk.say(rec.id, body, Talk.wording("held.paidforyou", Talk.manner(rec, HN.RT.walkState(rec.id))))
            did("paid for you", k.who, c.by, rec.id)
            Captive.free(k.who, "paid")
            return
        end
        did("would not take it", k.who, c.by, rec.id)
        c.sent = Group.now()
        return
    end
    Come.stop(rec)
    Talk.say(rec.id, body, Talk.wording("held.herewego", Talk.manner(rec, HN.RT.walkState(rec.id))))
    if Captive.live[k.who] ~= nil then Captive.live[k.who].fought = true end
    local st, best, bd = HN.RT.walkState(rec.id), nil, nil
    for _, q in ipairs(l) do local d = HN.dist2(q.body:getX(), q.body:getY(), body:getX(), body:getY()) if bd == nil or d < bd then best, bd = q, d end end
    did("goes for them", k.who, c.by, rec.id)
    if best ~= nil then Feud.fightOn(body, rec, st, best.rec.id, "they have you", HN.now(), { hostile = true, began = true, kind = "raid" })
    else Captive.free(k.who, "rescued") end
end

HN.tryOnce("ransom.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    local lost = false
    for _, id in ipairs({ "groups.raid", "groups.ransom", "groups.giveback", "held.buyback", "held.prisoner", "held.captive", "groups.news" }) do if Thread.data.threads[id] == nil then lost = true end end
    if any and lost then Thread.load(true) end
end)

return Ransom
