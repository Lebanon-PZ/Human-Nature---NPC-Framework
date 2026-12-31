local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Bond = require "HumanNature/HN_Bond"
local Carry = require "HumanNature/HN_Carry"
local House = require "HumanNature/HN_House"
local Party = require "HumanNature/HN_Party"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Recruit = require "HumanNature/HN_Recruit"
local Thread = require "HumanNature/HN_Thread"

local Lead = {}
HN.Lead = Lead

Lead.ON = true
Lead.SECOND = { trust = 1, line = 8, nerve = 0.15, ambition = 0.15, over = 0.2 }
Lead.GIVE = { like = 1, kind = 0.3, base = -6 }
Lead.PAY = { odds = 25, nerve = 0.4, base = -8 }
Lead.SAID = { given = "lead.given", no = "lead.sentoff", gave = "lead.paid", refused = "lead.defied", taken = "lead.took", paid = "lead.took", part = "lead.took" }
Lead.AIR = { given = "lead.air.given", no = "lead.air.sentoff", gave = "lead.air.paid", refused = "lead.air.defied", taken = "lead.air.took", paid = "lead.air.took", part = "lead.air.took",
    trade = "lead.air.trade", warn = "lead.air.warn", truce = "lead.air.truce", invite = "lead.air.invite", join = "lead.air.join",
    held = "lead.air.held", lost = "lead.air.lost" }
Lead.waysHook = nil
Lead.heirHook = nil
Lead.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function name(rec) return Store.fullName(rec) end
local function house(gid)
    local g = Group.get(gid)
    return g ~= nil and g.hh ~= nil and Store.houses("hh")[g.hh] or nil
end
local function of(id, gid)
    local r = id ~= nil and Store.get(id) or nil
    return r ~= nil and r.grp == gid
end

function Lead.mine(key)
    local t = Store.houses("grpLead")
    if t[key] == nil then t[key] = {} end
    return t[key]
end
function Lead.isYou(who) return type(who) == "string" and string.find(who, "^n%d+$") == nil end
local function yourKey(g)
    local key = nil
    for k in pairs(g.you or {}) do if key == nil or k < key then key = k end end
    return key
end
local function yours(g, key)
    local h = g.hh ~= nil and Store.houses("hh")[g.hh] or nil
    if h == nil then return true end
    if h.you == nil or not h.you[key] then return false end
    return h.joined == nil or h.joined[key] == nil
end
function Lead.movedIn(gid, key)
    local h = house(gid)
    return h ~= nil and h.joined ~= nil and h.joined[key] ~= nil
end
function Lead.of(gid, now)
    local g = Group.get(gid)
    if g == nil or not Lead.ON then return nil end
    if g.you == nil and g.lead == nil then return nil end
    local key = yourKey(g)
    if key ~= nil and yours(g, key) then return key end
    if g.lead ~= nil then
        if of(g.lead, gid) then return g.lead end
        g.lead = nil
        local heir = Lead.heirHook ~= nil and Lead.heirHook(gid, g) or nil
        if heir ~= nil then
            g.lead = heir
            HN.log(name(Store.get(heir)) .. " leads " .. Group.name(gid) .. " now")
            return heir
        end
    end
    if key == nil then return nil end
    local h = house(gid)
    local says = Group.says(gid, now or Group.now())
    local top = nil
    if h ~= nil and h.old ~= nil then
        for id in pairs(h.old) do
            if of(id, gid) then
                local a, b = says.v[id] or 0, top ~= nil and (says.v[top] or 0) or nil
                if top == nil or a > b or (a == b and id < top) then top = id end
            end
        end
        if top == nil and h.you ~= nil and h.you[key] then
            if h.joined ~= nil then h.joined[key] = nil end
            h.old = nil
            HN.log("None of those whose house it was is left: it is yours to lead")
            return key
        end
    end
    top = top or says.top
    if top ~= nil then
        g.lead = top
        HN.log(name(Store.get(top)) .. " leads " .. Group.name(gid))
    end
    return top
end
Group.leadHook = Lead.of

function Lead.theirs(key)
    local gid = Group.of(key)
    if gid == nil then return false end
    local who = Lead.of(gid, Group.now())
    return who ~= nil and who ~= key
end

local youJoin = Recruit.youJoin
Recruit.youJoin = function(key, gid, now)
    local g = Group.get(gid)
    local hid = g ~= nil and g.hh or nil
    local h = hid ~= nil and Store.houses("hh")[hid] or nil
    local old = nil
    if h ~= nil and h.old == nil then
        old = {}
        for _, id in ipairs(House.members(hid)) do old[id] = true end
    end
    local ok = youJoin(key, gid, now)
    if ok and old ~= nil and h.joined ~= nil and h.joined[key] ~= nil then h.old = old end
    return ok
end
local unyou = Recruit.unyou
Recruit.unyou = function(o, key)
    unyou(o, key)
    local any = false
    for _ in pairs(o.joined or {}) do any = true end
    if not any then o.joined, o.old = nil, nil end
end

function Lead.ways(gid, key)
    if Lead.waysHook ~= nil then return HN.tryOnce("lead.ways", Lead.waysHook, gid, key) end
    return nil
end
function Lead.second(gid, now)
    local g = Group.get(gid)
    if g == nil or g.you == nil or not Lead.ON then return nil end
    now = now or Group.now()
    local key = yourKey(g)
    if key == nil or Lead.of(gid, now) ~= key then return nil end
    local me = Lead.mine(key)
    local ways = Lead.ways(gid, key)
    local lt = me.lt
    if lt ~= nil then
        local r = Store.get(lt.id)
        if r == nil or not Party.kin(r, key) or (lt.how == "chosen" and ways == "voted") or (lt.how == "voted" and (ways == "chosen" or r.grp ~= gid)) then
            me.lt, lt = nil, nil
        end
    end
    if lt ~= nil then
        if of(lt.id, gid) then return lt.id, lt.how end
        return nil
    end
    if ways == "chosen" then return nil end
    local top = Group.says(gid, now).top
    if top == nil then return nil end
    me.lt = { id = top, how = "voted", at = now }
    HN.log(name(Store.get(top)) .. " stands in for you: your people look to them")
    return top, "voted"
end
function Lead.isMine(key, rec)
    local gid = rec ~= nil and rec.grp or nil
    return gid ~= nil and Group.get(gid) ~= nil and Lead.of(gid, Group.now()) == key
end
function Lead.canAsk(key, rec)
    if not Lead.isMine(key, rec) then return false end
    local lt = Lead.mine(key).lt
    return not (lt ~= nil and lt.id == rec.id and lt.how == "chosen")
end
function Lead.settled(gid, now)
    local id, how = Lead.second(gid, now)
    if how == "voted" then return id end
    return nil
end
function Lead.overs(key, rec, now)
    if not Lead.canAsk(key, rec) then return nil end
    local old = Lead.settled(rec.grp, now)
    if old == nil or old == rec.id then return nil end
    return old
end
function Lead.choose(key, rec, now)
    if not Lead.canAsk(key, rec) then return false end
    local S = Lead.SECOND
    local W = HN.Ways
    local old = Lead.overs(key, rec, now)
    local v = Bond.trust(rec, key, now) * S.trust - S.line + (pe(rec, "nerve") - 50) * S.nerve + (pe(rec, "ambition") - 50) * S.ambition
    if old ~= nil and W ~= nil then v = v - math.max(0, -W.lean(rec, "say")) * S.over end
    local me = Lead.mine(key)
    if me.over ~= nil and me.over.old == rec.id and me.over.sore ~= nil and W ~= nil and W.sore(rec, key, now) then v = v + (me.over.sore[rec.id] or 0) end
    local yes = Group.over(rec.grp, "lead.second", rec.id, v, now)
    Lead.last = { k = "choose", who = rec.id, res = yes, over = old }
    if not yes then return false end
    local minded = nil
    if W ~= nil then
        if old ~= nil then
            minded = W.overrule(key, rec.grp, old, rec.id, now)
        else
            W.declare(key, rec.grp, "say", "strong", now)
            if me.over ~= nil and me.over.old == rec.id then W.back(key, now) end
        end
    end
    me.lt = { id = rec.id, how = "chosen", at = now }
    HN.log(name(rec) .. " is your second now")
    return true, minded
end

function Lead.youDied(key)
    local now = Group.now()
    local gid = Group.of(key)
    local g = Group.get(gid)
    local led = g ~= nil and Lead.of(gid, now) == key
    local heir = led and (Lead.second(gid, now) or Group.says(gid, now).top) or nil
    local hr = heir ~= nil and Store.get(heir) or nil
    local all = Store.houses("hh")
    local houses = {}
    for hid, o in pairs(all) do if o.you ~= nil and o.you[key] then houses[#houses + 1] = hid end end
    table.sort(houses)
    if hr ~= nil then
        local keep = hr.hh
        for i = 1, #houses do if keep == nil and #House.members(houses[i]) > 0 then keep = houses[i] end end
        if keep ~= nil and hr.hh ~= keep then House.moveIn(hr, keep, "need", nil) end
        for i = 1, #houses do
            if keep ~= nil and houses[i] ~= keep then
                local list = {}
                for _, id in ipairs(House.members(houses[i])) do list[#list + 1] = Store.get(id) end
                Recruit.moveAll(list, keep, heir, now)
            end
        end
    end
    for id, r in pairs(Store.records()) do
        if r.party ~= nil and r.party.w == key then
            if hr == nil or id == heir or (hr.hh ~= nil and r.hh == hr.hh) then Party.leave(r, "the one they went with is dead", true)
            else r.party = { w = heir, at = r.party.at, why = r.party.why } end
        end
    end
    for i = 1, #houses do
        local o = all[houses[i]]
        if o ~= nil then
            Recruit.unyou(o, key)
            House.tidy(houses[i])
        end
    end
    if hr ~= nil then
        for _, b in pairs(Store.houses("base")) do
            if b.who == key then
                HN.Settle.hand(b, hr.hh or hr.id)
                b.h, b.did, b.wish = b.h or 0, b.did or {}, nil
            end
        end
    else
        local mine = {}
        for _, b in pairs(Store.houses("base")) do
            if b.who == key then
                mine[#mine + 1] = b
                b.h, b.did, b.wish = b.h or 0, b.did or {}, nil
            end
        end
        for i = 1, #mine do
            local who = nil
            for id, r in pairs(Store.records()) do
                if r.home ~= nil and not r.dead and mine[i].b[r.home.b] and (who == nil or id < who.id) then who = r end
            end
            if who ~= nil then HN.Settle.hand(mine[i], who.hh or who.id) end
        end
        if #mine > 0 then HN.Settle.tidy() end
    end
    Store.houses("grpLead")[key] = nil
    Store.houses("grpSign")[key] = nil
    Party.touch()
    House.touch()
    Group.touch()
    Group.sync(now)
    Store.houses("grpYou")[key] = Group.side(key)
    local g2 = hr ~= nil and Group.get(hr.grp) or nil
    if g ~= nil and g2 ~= g then g.lead = nil end
    if g2 ~= nil then g2.lead, g2.was = heir, { key = key, at = now } end
    Lead.last = { k = "died", who = heir }
    HN.log("You are dead: " .. (hr ~= nil and (name(hr) .. " leads your people now") or (led and "nobody is left to lead your people" or "nothing was yours to pass on")))
    return heir
end

Lead.YOURS = { "grpYou", "grpYouMemo", "grpKnow", "grpMet", "grpSign", "youSaw", "yb", "youheard", "youknow" }
function Lead.forget(key)
    local heir = Lead.last ~= nil and Lead.last.k == "died" and Lead.last.who or nil
    local hr = heir ~= nil and Store.get(heir) or nil
    local held = {}
    for _, r in pairs(Store.records()) do
        r.fame, r.yourCh, r.heardYou = nil, nil, nil
        if r.yh ~= nil and r.yh.k == key then r.yh = nil end
        if r.held ~= nil then
            if r.held.party ~= nil and r.held.party.w == key then r.held.party = nil end
            if r.held.who == key then held[#held + 1] = r end
        end
        if r.come ~= nil and r.come.who == key and HN.Come ~= nil then HN.Come.stop(r, "the one who called is dead") end
    end
    for i = 1, #held do
        held[i].held.who = hr ~= nil and hr.id or nil
        if hr == nil then HN.Held.free(held[i], "nobody") end
    end
    local fame = Store.houses("fame")
    fame.deeds, fame.name = nil, nil
    for id, p in pairs(HN.Envoy.all()) do if p.from == key or p.to == key then HN.Envoy.all()[id] = nil end end
    for _, g in pairs(Group.all()) do
        if g.mem ~= nil then g.mem[key] = nil end
        if g.intent ~= nil and g.intent.to == key then g.intent = nil end
    end
    for i = 1, #Lead.YOURS do Store.houses(Lead.YOURS[i])[key] = nil end
    if HN.proof ~= nil then HN.proof("your character died: the next is a stranger", hr) end
end

function Lead.host(key, hosts, now)
    local gid = Group.of(key)
    if gid == nil or not Lead.ON then return nil end
    local who = Lead.of(gid, now)
    local want = who
    if who == key then want = Lead.second(gid, now) end
    for i = 1, #hosts do if hosts[i].id == want then return hosts[i], who ~= key end end
    if who == key or who == nil then return nil end
    local says, best = Group.says(gid, now).v, nil
    for i = 1, #hosts do
        if best == nil or (says[hosts[i].id] or 0) > (says[best.id] or 0) then best = hosts[i] end
    end
    return best, true
end

local function note(v, host, r, now)
    r.by, r.src = host.id, v.who ~= nil and v.who[1] or nil
    Group.note(v.from, Group.side(v.to), r, now)
end
function Lead.answer(v, host, hosts, now)
    local gid, key = v.from, v.to
    local side = Group.side(key)
    local kind = (v.d or {}).kind or "food"
    local short = Group.get(gid) ~= nil and Commons.short(gid, kind, now) or 0
    local word = Envoy.KIND_WORD[kind] or kind
    local res = nil
    local store = kind == "food" and Visit.yourStore(key) ~= nil
    if v.k == "ask" and store then
        local G = Lead.GIVE
        local like = Group.view(host, gid, now)
        if Group.over(side, "lead.give", gid, like * G.like + (pe(host, "kindness") - 50) * G.kind + G.base, now) then
            Parley.sign(key, { k = "owed", from = gid, by = host.id, owe = Parley.GIVE, who = v.who, at = now })
            note(v, host, { k = "gift", v = Envoy.THANKS[1] + Envoy.THANKS[2] * short, what = "gave them " .. word .. " when they asked" }, now)
            local ms = Group.slot(gid, side)
            if ms ~= nil then
                ms.has = ms.has or {}
                ms.has[kind], ms.hasAt = true, now
            end
            res = "given"
        else
            note(v, host, { k = "refused", v = -(Envoy.REFUSED[1] + Envoy.REFUSED[2] * short), what = "turned them away when they asked for " .. word, own = true }, now)
            res = "no"
        end
    elseif v.k == "demand" and store then
        local P = Lead.PAY
        local ours, theirs = 0, 0
        for i = 1, #hosts do ours = ours + Group.might(hosts[i]) end
        for _, r in ipairs(Visit.members(v)) do theirs = theirs + Group.might(r) end
        local w = War.of(gid, side, true)
        if Group.over(side, "lead.pay", gid, (theirs / math.max(1, ours) - 1) * P.odds - (pe(host, "nerve") - 50) * P.nerve + P.base, now) then
            Parley.sign(key, { k = "owed", from = gid, by = host.id, owe = Parley.PAY, who = v.who, at = now })
            note(v, host, { k = "amends", v = War.SETTLED.gave, what = "gave way when it came to it" }, now)
            w.step, w.at = nil, now
            res = "gave"
        else
            Envoy.refused(gid, side, now)
            note(v, host, { k = "defied", v = -3, what = "would not make it good", own = true }, now)
            res = "refused"
        end
    elseif v.k == "gift" or v.k == "pay" then
        local n, sum = 0, 0
        for _, q in ipairs(Visit.cargo(v)) do
            local to = Carry.fits(host, q.e) and host or nil
            for i = 1, #hosts do if to == nil and Carry.fits(hosts[i], q.e) then to = hosts[i] end end
            if to ~= nil and Carry.drop(q.rec, q.e) then
                q.e.cg = nil
                if HN.Watch ~= nil and HN.Watch.base(to) ~= nil and Group.youLead(Group.of(key)) then q.e.bs = true end
                Carry.put(to, q.e)
                n, sum = n + 1, sum + Commons.amount(q.e, kind, now)
            end
        end
        if n == 0 then return nil end
        res = "taken"
        local pc = v.k == "pay" and Envoy.all()[(v.d or {}).pact or ""] or nil
        if pc ~= nil then
            pc.v = pc.v - sum
            if pc.v <= 0.1 * ((v.d or {}).owed or 1) or pc.v <= 0.05 then
                Envoy.drop(pc)
                res = "paid"
            else res = "part" end
        end
    end
    if res ~= nil then
        Lead.last = { k = v.k, who = host.id, res = res }
        HN.log(name(host) .. " answers " .. Group.name(gid) .. " for the house (" .. v.k .. "): " .. res)
    end
    return res
end

local waiting = {}
function Lead.onHeard(id, text)
    local w = waiting[id]
    if w == nil then return end
    waiting[id] = nil
    local p = getSpecificPlayer(0)
    local awake = true
    if p ~= nil then
        local ok, asleep = pcall(function() return p:isAsleep() end)
        awake = not (ok and asleep == true)
    end
    local whole = type(text) == "string" and string.find(text, w.text, 1, true) ~= nil
    if Lead.last ~= nil and Lead.last.k == "report" and Lead.last.id == id then Lead.last.heard = awake and whole end
    if awake and whole and w.sign ~= nil then Parley.told(w.key, w.sign, "told") end
end
local function hookAir()
    local Air = HN.Air
    if Air == nil or Air.leadHooked then return Air end
    Air.leadHooked = true
    local heard = Air.heard
    Air.heard = function(id, text)
        local m = Air.sent[id]
        if m ~= nil and m.got == nil then m.got = text or m.text end
        heard(id, text)
        HN.tryOnce("lead.heard", Lead.onHeard, id, text or (m ~= nil and m.text or nil))
    end
    return Air
end
function Lead.report(host, key, what, sign)
    local Air = hookAir()
    local thought = Lead.AIR[what]
    if Air == nil or thought == nil or not Lead.ON then return false end
    local gid = Group.of(key)
    if gid == nil or Lead.of(gid, Group.now()) ~= key or Lead.second(gid, Group.now()) ~= host.id then return false end
    Lead.last = { k = "report", who = host.id, res = what, heard = false, sent = false }
    local m = Air.speak(host, thought, nil, { kind = "report" })
    if m == nil then return false end
    Lead.last.sent, Lead.last.id = true, m.id
    waiting[m.id] = { key = key, sign = sign, text = m.text }
    if m.got ~= nil then Lead.onHeard(m.id, m.got) end
    return true
end

function Lead.door(v, hosts, now, away)
    local host, theirs = Lead.host(v.to, hosts, now)
    if host == nil then return nil end
    local res = Lead.answer(v, host, hosts, now)
    if res ~= nil then
        v.ans, v.res = "house", res
        local g = Group.get(v.from)
        if g ~= nil and g.intent ~= nil and g.intent.k == v.k then g.intent = nil end
    end
    if not away then
        Parley.mark(v.to, v.from, v.k, res or "told", "told", now)
        return res or "heard", host
    end
    local sign = { k = "told", from = v.from, by = host.id, what = v.k, res = res, d = v.d, at = now }
    Parley.sign(v.to, sign)
    if not theirs then Lead.report(host, v.to, res or v.k, sign) end
    return res or "heard", host
end
function Lead.raided(v, hosts, won, sign, now)
    local host, theirs = Lead.host(v.to, hosts, now)
    if host == nil or theirs then return false end
    return Lead.report(host, v.to, won and "lost" or "held", sign)
end

Thread.facts["lead.mine"] = function(c) return Lead.isMine(c.who, c.rec) end
Thread.facts["lead.can"] = function(c) return Lead.canAsk(c.who, c.rec) end
Thread.facts["lead.second"] = function(c)
    return Lead.isMine(c.who, c.rec) and Lead.second(c.rec.grp, Group.now()) == c.rec.id
end
Thread.facts["lead.yes"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "second" end
Thread.facts["lead.over"] = function(c) return Lead.overs(c.who, c.rec, Group.now()) ~= nil end
Thread.facts["lead.minded"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "second" and c.st.talk.minded == true end
Thread.effects["lead"] = function(c, word)
    if word == "second" and c.st.talk ~= nil then
        local yes, minded = Lead.choose(c.who, c.rec, Group.now())
        c.st.talk.pres = yes and "second" or "no"
        c.st.talk.minded = yes and minded ~= nil and minded > 0 or nil
    end
end

function Lead.reset() Lead.last = nil end

HN.tryOnce("lead.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.second"] == nil then Thread.load(true) end
end)

return Lead
