local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Larder = require "HumanNature/HN_Larder"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Give = require "HumanNature/HN_Give"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Party = require "HumanNature/HN_Party"

local Parley = {}
HN.Parley = Parley

Parley.GIVE = 3
Parley.PAY = 3
Parley.CHANCE = { ask = true, warn = true, truce = true }
Parley.NEAR = 15
Parley.COWED = 20
Parley.TAKE = { odds = 20, temper = 0.4, kind = 0.3, need = 15, base = -5 }
Parley.LESS = { base = 6, need = 20, kind = 0.3 }
Parley.THREAT = 4
Parley.FEAR = 8
Parley.SENT_OFF = 2
Parley.LOG = 4
Parley.SIGNS = 8
Parley.NOTE_R, Parley.STORE_R = 3, 6
Parley.TRACKS = 4 * 1440
Parley.SEE_R = 20
Parley.SEEN_R = 15
Parley.kinds = {}
Parley.words = {}
Parley.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function T(k, ...) return getText("IGUI_HN_parley_" .. k, ...) end
local function halo(p, text) if p ~= nil and HaloTextHelper ~= nil then HN.tryOnce("parley.halo", HaloTextHelper.addText, p, text) end end

local function know(key, gid, make)
    local all = Store.houses("grpKnow")
    if all[key] == nil then
        if not make then return nil end
        all[key] = {}
    end
    if all[key][gid] == nil and make then all[key][gid] = { log = {} } end
    return all[key][gid]
end
Parley.knowOf = know
function Parley.mark(key, gid, k, res, how, at)
    local e = know(key, gid, true)
    table.insert(e.log, 1, { k = k, res = res, how = how or "in", at = at or Group.now() })
    while #e.log > Parley.LOG do table.remove(e.log) end
end
function Parley.met(key, rec)
    local t = Store.houses("grpMet")
    if t[key] == nil then t[key] = {} end
    t[key][rec.id] = rec.grp or false
end
function Parley.look(key, gid, now, rec)
    if Group.get(gid) == nil then return end
    local e = know(key, gid, true)
    e.w, e.wAt = Group.standing(gid, Group.side(key), now).word, now
    if rec ~= nil and rec.grp == gid then Parley.met(key, rec) end
end
function Parley.known(key, now)
    now = now or Group.now()
    local side, out = Group.side(key), {}
    for gid in pairs(Group.all()) do
        if gid ~= side then
            local n, first, voice = 0, nil, nil
            local vid = Group.voice(gid, now)
            local met = Store.houses("grpMet")[key] or {}
            for _, id in ipairs(Group.members(gid)) do
                local r = Store.get(id)
                if r ~= nil and met[id] == gid then
                    n = n + 1
                    first = first or r
                    if id == vid then voice = r end
                end
            end
            local e = know(key, gid, false)
            if n > 0 or (e ~= nil and #e.log > 0) then
                local q = { gid = gid, n = n, first = first, voice = voice, at = e ~= nil and e.at or nil, w = e ~= nil and e.w or nil, wAt = e ~= nil and e.wAt or nil, log = e ~= nil and e.log or {} }
                for _, p in pairs(Envoy.all()) do
                    if p.k == "debt" and p.from == gid and (p.to == side or p.to == key) then q.owed = p.kind
                    elseif p.k == "debt" and p.to == gid and (p.from == side or p.from == key) then q.owe = p.kind
                    elseif p.k == "truce" and ((p.from == gid and (p.to == side or p.to == key)) or (p.to == gid and (p.from == side or p.from == key))) then q.truce = p.til
                    elseif p.k == "promise" and p.to == gid and (p.from == side or p.from == key) then q.promise = p.til end
                end
                out[#out + 1] = q
            end
        end
    end
    table.sort(out, function(a, b) if #a.log ~= #b.log then return #a.log > #b.log end if a.n ~= b.n then return a.n > b.n end return a.gid < b.gid end)
    return out
end
Group.onChange(function(what, gid, other)
    for _, t in pairs(Store.houses("grpKnow")) do
        if what == "merged" and other ~= nil and t[other] ~= nil then
            if t[gid] == nil then t[gid] = t[other]
            else for i = 1, #t[other].log do if #t[gid].log < Parley.LOG then t[gid].log[#t[gid].log + 1] = t[other].log[i] end end end
            t[other] = nil
        elseif what == "gone" then t[gid] = nil end
    end
end)

function Parley.sideCheck(key, gone)
    local t = Store.houses("grpYou")
    local side = Group.side(key)
    if gone ~= nil and side == gone then side = key end
    local old = t[key]
    t[key] = side
    if old == nil or old == side then return false end
    for _, p in pairs(Envoy.all()) do
        if p.from == old then p.from = side end
        if p.to == old then p.to = side end
    end
    for gid, g in pairs(Group.all()) do
        local m = gid ~= side and g.mem ~= nil and g.mem[old] or nil
        if m ~= nil then
            local n = Group.slot(gid, side)
            for _, f in ipairs({ "warned", "kept", "broke", "has", "hasAt", "war" }) do if n[f] == nil then n[f] = m[f] end end
        end
    end
    HN.log("Your side is " .. tostring(side) .. " now: what stood between you and others stands")
    return true
end
Group.onChange(function(what, gid)
    for key, side in pairs(Store.houses("grpYou")) do
        if what == "gone" and side == gid then Parley.sideCheck(key, gid) elseif what ~= "gone" then Parley.sideCheck(key) end
    end
end)

function Parley.signs(key)
    local all = Store.houses("grpSign")
    if all[key] == nil then all[key] = {} end
    return all[key]
end
function Parley.sign(key, s)
    local l = Parley.signs(key)
    Parley.last = { k = "sign", word = s.k, from = s.from }
    if s.k == "owed" then
        for i = 1, #l do
            if l[i].k == "owed" and l[i].from == s.from then
                l[i].owe, l[i].who, l[i].at = (l[i].owe or 0) + (s.owe or 0), s.who, s.at
                return
            end
        end
    end
    l[#l + 1] = s
    local words = 0
    for i = 1, #l do if l[i].k == "told" or l[i].k == "note" or l[i].k == "armed" then words = words + 1 end end
    local i = 1
    while words > Parley.SIGNS and i <= #l do
        if l[i].k == "told" or l[i].k == "note" or l[i].k == "armed" then
            table.remove(l, i)
            words = words - 1
        else i = i + 1 end
    end
end
local function dropSign(key, s)
    local l = Parley.signs(key)
    for i = #l, 1, -1 do if l[i] == s then table.remove(l, i) end end
end
function Parley.noteText(s)
    local r = Store.get(s.by or "")
    local who = r ~= nil and r.first or nil
    local k = (s.what == "ask" and ("ask_" .. ((s.d or {}).kind or "food"))) or s.what
    if who ~= nil then return T("note_" .. k .. "_by", who) end
    return T("note_" .. k)
end

local function settle(key, s)
    local shelves = Visit.shelves(Visit.yourStores(key), nil)
    local n = 0
    if #shelves == 0 then return 0 end
    local who = {}
    for _, id in ipairs(s.who or {}) do
        local r = Store.get(id)
        if r ~= nil then who[#who + 1] = r end
    end
    local most = s.owe or 0
    if s.k == "raid" and Visit.mostHook ~= nil then most = math.min(most, HN.tryOnce("parley.most", Visit.mostHook, { to = key }, shelves[1], shelves) or most) end
    for _, c in ipairs(shelves) do
    local items, was = c:getItems(), n
    for i = items:size() - 1, 0, -1 do
        if n >= most then break end
        local it = items:get(i)
        local e = Carry.read(it)
        if e ~= nil and Commons.kind(e) == "food" then
            local to = nil
            for j = 1, #who do if to == nil and Carry.fits(who[j], e) then to = who[j] end end
            if to == nil and Group.get(s.from) == nil then break end
            c:DoRemoveItem(it)
            n = n + 1
            if to ~= nil then Carry.put(to, e) else Commons.put(s.from, e) end
        end
    end
    if n > was then c:setDrawDirty(true) end
    end
    return n
end
local function nearOne(l, px, py)
    for i = 1, #l do if HN.dist2(px, py, l[i].x + 0.5, l[i].y + 0.5) <= Parley.STORE_R * Parley.STORE_R then return true end end
    return false
end

function Parley.seek()
    local p = player()
    if p == nil then return end
    local key = Grudge.key(p)
    local l = Store.houses("grpSign")[key]
    if l == nil or #l == 0 then return end
    local px, py = p:getX(), p:getY()
    for i = #l, 1, -1 do
        local s = l[i]
        if s.k == "note" then
            if not s.put and getCell():getGridSquare(s.x, s.y, s.z or 0) ~= nil then
                s.put = HN.tryOnce("parley.note", Visit.note, s.x, s.y, s.z or 0, Parley.noteText(s)) == true
                if not s.put then table.remove(l, i) end
            elseif s.put and HN.dist2(px, py, s.x + 0.5, s.y + 0.5) <= Parley.NOTE_R * Parley.NOTE_R then
                halo(p, T("found_note"))
                if s.what == "warn" and Group.get(s.from) ~= nil then Group.slot(s.from, Group.side(key)).warned = Group.now() end
                Parley.mark(key, s.from, s.what, "note", "in", s.at)
                table.remove(l, i)
            end
        elseif s.k == "armed" then
            if Group.now() - (s.at or 0) > Parley.TRACKS then table.remove(l, i)
            elseif HN.dist2(px, py, s.x + 0.5, s.y + 0.5) <= Parley.STORE_R * Parley.STORE_R then
                halo(p, T("found_armed"))
                table.remove(l, i)
            end
        elseif s.k == "owed" then
            local box = Visit.yourStores(key)
            if box[1] == nil then table.remove(l, i)
            elseif nearOne(box, px, py) then
                HN.tryOnce("parley.settle", settle, key, s)
                table.remove(l, i)
            end
        elseif s.k == "raid" then
            local box = Visit.yourStores(key)
            if box[1] == nil then box[1] = Visit.yourHome(key) end
            if box[1] == nil then table.remove(l, i)
            elseif nearOne(box, px, py) then
                local n = (s.took or 0) + (HN.tryOnce("parley.settle", settle, key, s) or 0)
                if n > 0 then halo(p, T("found_gap")) elseif s.won == false then halo(p, T("found_fight")) else halo(p, T("found_tracks")) end
                Parley.mark(key, s.from, "raid", n > 0 and "looted" or (s.won == false and "beaten" or "nothing"), "in", s.at)
                table.remove(l, i)
            end
        end
    end
end

function Parley.yourMight(p)
    local wd = 0
    HN.tryOnce("parley.weapon", function()
        local w = p:getPrimaryHandItem()
        if w ~= nil and instanceof(w, "HandWeapon") then wd = w:isRanged() and 3 or math.min(3, w:getMaxDamage()) end
    end)
    local hp = 100
    HN.tryOnce("parley.health", function() hp = p:getBodyDamage():getOverallBodyHealth() end)
    local v = math.max(5, wd * 12 + hp * 0.4)
    local key = Grudge.key(p)
    for _, q in ipairs(Visit.yours({ to = key }, p:getX(), p:getY(), Parley.NEAR)) do
        if not q.st.asleep and q.st.down == nil then v = v + Group.might(q.rec) end
    end
    return v
end
local function theirMight(m, rec)
    local v = 0
    if m.chance then return Group.might(rec) end
    for _, r in ipairs(Visit.members(m)) do if HN.RT.bodies[r.id] ~= nil then v = v + Group.might(r) end end
    return math.max(5, v)
end
function Parley.cowed(m, rec, p, now)
    local ratio = Parley.yourMight(p) / theirMight(m, rec)
    local x = (ratio - 1) * Parley.COWED - (pe(rec, "nerve") - 50) * 0.3
    return Group.over(m.from, "parley.cowed", Group.side(m.to), x, now)
end

function Parley.goods(p, kind, now)
    local out = {}
    now = now or Group.now()
    local function look(c)
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:IsInventoryContainer() then look(it:getInventory())
            elseif not it:isEquipped() then
                local e = HN.tryOnce("parley.read", Carry.read, it)
                if e ~= nil and Commons.kind(e) == kind then
                    local v = Commons.amount(e, kind, now)
                    if v > 0 then out[#out + 1] = { it = it, e = e, c = c, v = v } end
                end
            end
        end
    end
    look(p:getInventory())
    table.sort(out, function(a, b) return a.v < b.v end)
    return out
end
local function hand(p, m, rec, st, kind, n, now)
    local l = Parley.goods(p, kind, now)
    local who = { rec }
    if not m.chance then
        for _, r in ipairs(Visit.members(m)) do if r ~= rec and HN.RT.bodies[r.id] ~= nil then who[#who + 1] = r end end
    end
    local got, sum = 0, 0
    for i = 1, #l do
        if got >= n then break end
        local to = nil
        for j = 1, #who do if to == nil and Carry.fits(who[j], l[i].e) then to = who[j] end end
        l[i].c:Remove(l[i].it)
        Carry.put(to or rec, l[i].e)
        got, sum = got + 1, sum + l[i].v
    end
    if got > 0 then Carry.mood(rec, st) end
    return got, sum
end
Parley.hand = hand
local function receive(m, p, kind, now)
    local n, sum = 0, 0
    for _, q in ipairs(Visit.cargo(m)) do
        local item = Carry.make(q.e)
        if item ~= nil and Carry.drop(q.rec, q.e) then
            q.e.cg = nil
            p:getInventory():AddItem(item)
            n, sum = n + 1, sum + Commons.amount(q.e, kind or "food", now)
        end
    end
    return n, sum
end

local function matter(c)
    local t = c.st ~= nil and c.st.talk or nil
    if t ~= nil and t.parley ~= nil then return t.parley end
    if HN.Lead ~= nil and c.who ~= nil and HN.Lead.theirs(c.who) then return nil end
    local v, first = Visit.of(c.rec)
    if v ~= nil then
        if first and v.leg == "door" and v.to == c.who and (v.k ~= "raid" or v.terms) then return v end
        return nil
    end
    local gid = c.rec.grp
    local g = gid ~= nil and Group.get(gid) or nil
    local i = g ~= nil and g.intent or nil
    if i == nil or not Parley.CHANCE[i.k] or Group.isYours(gid) then return nil end
    if i.k == "ask" and not Visit.ASKS[(i.d or {}).kind or "food"] then return nil end
    if i.to ~= c.who and i.to ~= Group.side(c.who) then return nil end
    if Visit.from(gid) ~= nil then return nil end
    return { k = i.k, from = gid, to = c.who, d = i.d or {}, chance = true, who = { c.rec.id } }
end
Parley.matter = matter
Talk.cameHook = function(rec, st)
    local p = player()
    return p ~= nil and matter({ rec = rec, st = st, who = Grudge.key(p) }) ~= nil
end

local function is(k) return function(c) local m = matter(c) return m ~= nil and m.k == k end end
Thread.facts["envoy.ask"] = is("ask")
Thread.facts["envoy.trade"] = is("trade")
Thread.facts["envoy.gift"] = is("gift")
Thread.facts["envoy.pay"] = is("pay")
Thread.facts["envoy.warn"] = is("warn")
Thread.facts["envoy.truce"] = is("truce")
Thread.facts["envoy.demand"] = function(c) local m = matter(c) return m ~= nil and m.k == "demand" and not m.d.trib end
Thread.facts["envoy.answered"] = function(c) local m = matter(c) return m ~= nil and m.ans ~= nil end
Thread.facts["envoy.water"] = function(c) local m = matter(c) return m ~= nil and m.d.kind == "water" end
Thread.facts["envoy.care"] = function(c) local m = matter(c) return m ~= nil and m.d.kind == "care" end
Thread.facts["envoy.wants.water"] = function(c) local m = matter(c) return m ~= nil and m.d.want == "water" end
Thread.facts["envoy.wants.care"] = function(c) local m = matter(c) return m ~= nil and m.d.want == "care" end
Thread.facts["envoy.petrol"] = function(c) local m = matter(c) return m ~= nil and m.d.kind == "petrol" end
Thread.facts["envoy.wants.petrol"] = function(c) local m = matter(c) return m ~= nil and m.d.want == "petrol" end
Thread.facts["envoy.wants.food"] = function(c) local m = matter(c) return m ~= nil and m.d.want == "food" end
Thread.facts["envoy.cargo"] = function(c) local m = matter(c) return m ~= nil and not m.chance and #Visit.cargo(m) > 0 end
Thread.facts["envoy.cowed"] = function(c) local m = matter(c) return m ~= nil and m.res == "cowed" end
Thread.facts["envoy.settled"] = function(c) local m = matter(c) return m ~= nil and (m.res == "gave" or m.res == "given" or m.res == "lent") end
Thread.facts["envoy.part"] = function(c) local m = matter(c) return m ~= nil and m.res == "part" end
Thread.facts["envoy.takes"] = function(c) local m = matter(c) return m ~= nil and m.take == true end
Thread.facts["you.have.asked"] = function(c)
    local m = matter(c)
    return m ~= nil and #Parley.goods(c.player, m.d.kind or "food") > 0
end
Thread.facts["you.have.toll"] = function(c)
    local m = matter(c)
    return m ~= nil and #Parley.goods(c.player, m.d.kind or "food") >= Parley.PAY
end

local function takesNow(m, rec, p, now, more)
    if m.chance then return false end
    local W = Parley.TAKE
    local odds = theirMight(m, rec) / math.max(1, Parley.yourMight(p))
    local need = (m.d.why == "need") and Commons.short(m.from, m.d.kind or "food", now) or 0
    local x = (odds - 1) * W.odds + (pe(rec, "temper") - 50) * W.temper - (pe(rec, "kindness") - 50) * W.kind + need * W.need + W.base + (more or 0)
    return Group.over(m.from, "parley.take", Group.side(m.to), x, now)
end

function Parley.answer(m, word, c)
    local now, p, rec, st = Group.now(), c.player, c.rec, c.st
    local gid, side, key = m.from, Group.side(m.to), m.to
    local kind = m.d.kind or "food"
    local short = Group.get(gid) ~= nil and Commons.short(gid, kind, now) or 0
    local res = nil
    local function note(r)
        r.by, r.src = key, rec.id
        Group.note(gid, side, r, now)
    end
    if m.k == "ask" then
        if word == "give" or word == "lend" then
            local n, sum = hand(p, m, rec, st, kind, Parley.GIVE, now)
            if n > 0 then
                local ms = Group.slot(gid, side)
                ms.has = ms.has or {}
                ms.has[kind], ms.hasAt = true, now
            end
            if n == 0 then res = "none"
            elseif word == "give" then
                note({ k = "gift", v = Envoy.THANKS[1] + Envoy.THANKS[2] * short, what = "gave them " .. Envoy.KIND_WORD[kind] .. " when they asked" })
                res = "given"
            else
                note({ k = "lent", v = Envoy.THANKS[1] + Envoy.THANKS[2] * short * 0.5, what = "lent them " .. Envoy.KIND_WORD[kind] .. " when they asked" })
                Envoy.pact("debt", gid, side, { kind = kind, v = sum, n = n, due = now + Envoy.DUE }, now)
                res = "lent"
            end
        elseif word == "none" then
            local ms = Group.slot(gid, side)
            ms.has = ms.has or {}
            ms.has[kind], ms.hasAt = false, now
            res = "none"
        else
            note({ k = "refused", v = -(Envoy.REFUSED[1] + Envoy.REFUSED[2] * short), what = "turned them away when they asked for " .. Envoy.KIND_WORD[kind], own = true })
            res = "no"
        end
    elseif m.k == "trade" then
        res = word == "look" and "trade" or "none"
    elseif m.k == "gift" or m.k == "pay" then
        if word == "take" then
            local n, sum = receive(m, p, kind, now)
            res = n > 0 and "given" or "nothing"
            local pc = m.k == "pay" and Envoy.all()[m.d.pact or ""] or nil
            if pc ~= nil and n > 0 then
                pc.v = pc.v - sum
                if pc.v <= 0.1 * (m.d.owed or 1) or pc.v <= 0.05 then
                    Envoy.drop(pc)
                    res = "paid"
                else res = "part" end
            end
        else res = "declined" end
    elseif m.k == "warn" then
        if word == "promise" then
            Envoy.pact("promise", side, gid, { til = now + Envoy.WARNED_MIN }, now)
            res = "promised"
        elseif word == "threat" then
            if Parley.cowed(m, rec, p, now) then
                note({ k = "threat", v = 0, f = Parley.FEAR, what = "threatened them when they came with a warning", own = true })
                res = "cowed"
            else
                note({ k = "threat", v = -Parley.THREAT, what = "threatened them when they came with a warning", own = true })
                res = "angered"
            end
        else res = "warned" end
    elseif m.k == "demand" then
        local w = War.of(gid, side, true)
        local function settled()
            note({ k = "amends", v = War.SETTLED.gave, what = "gave way when it came to it" })
            w.step, w.at = nil, now
            res = "gave"
        end
        local function refused(more)
            Envoy.refused(gid, side, now)
            note({ k = "defied", v = -3, what = "would not make it good", own = true })
            res = "refused"
            if takesNow(m, rec, p, now, more) then m.take = true end
        end
        if m.d.trib and HN.Tribute ~= nil and (word == "pay" or word == "less") then
            HN.Tribute.answer(m, word, rec, settled, refused, now)
        elseif word == "pay" then
            if hand(p, m, rec, st, kind, Parley.PAY, now) > 0 then settled() else refused(0) end
        elseif word == "less" then
            local L = Parley.LESS
            local n = hand(p, m, rec, st, kind, 1, now)
            if n > 0 and Group.over(gid, "parley.less", side, L.base - short * L.need + (pe(rec, "kindness") - 50) * L.kind, now) then settled() else refused(0) end
        elseif word == "threat" then
            if Parley.cowed(m, rec, p, now) then
                note({ k = "threat", v = 0, f = Parley.FEAR, what = "faced them down when they came with demands", own = true })
                War.addCost(gid, side, War.COST.lost, now)
                w.step, w.at = nil, now
                res = "cowed"
            else refused(10) end
        else refused(0) end
    elseif m.k == "truce" then
        if word == "yes" then
            if not m.chance then receive(m, p, "food", now) end
            Envoy.makeTruce(gid, side, now)
            res = "truce"
        else
            note({ k = "refused", v = -Parley.SENT_OFF, what = "sent them off when they came to make peace", own = true })
            War.of(gid, side, true).suedAt = now
            res = "no"
        end
    elseif Parley.kinds[m.k] ~= nil then
        res = Parley.kinds[m.k](m, word, c, now)
    end
    m.ans, m.res = word, res
    Parley.mark(key, gid, m.was or m.k, res, "in", now)
    Parley.look(key, gid, now)
    Parley.last = { k = m.k, word = word, res = res, from = gid }
    HN.log("You answer " .. Group.name(gid) .. " (" .. m.k .. "): " .. word .. " -> " .. tostring(res))
    return res
end
function Parley.unanswered(m, rec, now)
    if m.ans ~= nil then return end
    local p = player()
    if m.k == "raid" and m.terms then
        m.ans, m.res = "none", "refused"
        Parley.mark(m.to, m.from, "raid", "refused", "in", Group.now())
        return Visit.attack(m, now)
    end
    if m.k == "demand" and p ~= nil and m.said then
        Parley.answer(m, "no", { player = p, rec = rec, st = HN.RT.walkState(rec.id) })
        if m.take and not m.chance then
            m.take = nil
            Visit.attack(m, now)
        end
        return
    end
    m.ans, m.res = "none", m.said and "said" or "no answer"
    Parley.mark(m.to, m.from, m.k, m.res, "in", Group.now())
end

Thread.effects["envoy"] = function(c, word)
    local m = matter(c)
    if m == nil then return end
    if word == "said" then
        if m.said then return end
        m.said = true
        if c.st.talk ~= nil then c.st.talk.parley = m end
        if m.chance then Envoy.told(m.from, Group.now())
        elseif m.k == "warn" then Group.slot(m.from, Group.side(m.to)).warned = Group.now()
        elseif m.k == "demand" then
            local w = War.of(m.from, Group.side(m.to), true)
            w.asked, w.at, w.kind = Group.now(), Group.now(), m.d.kind or "food"
        end
        local g = Group.get(m.from)
        if g ~= nil and g.intent ~= nil and g.intent.k == m.k then g.intent = nil end
        Parley.look(m.to, m.from, Group.now(), c.rec)
        return
    end
    if m.ans ~= nil then return end
    Parley.answer(m, word, c)
end
Visit.takeHook = function(v) if v.take then v.take = nil return true end return false end

local function news(c)
    local l = Store.houses("grpSign")[c.who]
    if l == nil or #l == 0 then return nil end
    for i = 1, #l do
        if l[i].k == "told" and l[i].by == c.rec.id then return l[i] end
        if l[i].k == "raid" and l[i].by == c.rec.id then return l[i] end
    end
    if not Party.kin(c.rec, c.who) then return nil end
    for i = 1, #l do
        if (l[i].k == "told" or l[i].k == "raid") and l[i].by ~= nil then
            local r = Store.get(l[i].by)
            if r == nil or not Party.kin(r, c.who) then return l[i] end
        end
    end
    return nil
end
Thread.facts["news.callers"] = function(c) return news(c) ~= nil end
local function newsIs(k) return function(c) local s = news(c) return s ~= nil and (s.k == "raid" and "raid" or s.what) == k end end
Thread.facts["news.ask"] = newsIs("ask")
Thread.facts["news.trade"] = newsIs("trade")
Thread.facts["news.warn"] = newsIs("warn")
Thread.facts["news.demand"] = newsIs("demand")
Thread.facts["news.truce"] = newsIs("truce")
Thread.facts["news.raid"] = newsIs("raid")
Thread.facts["news.invite"] = newsIs("invite")
Thread.facts["news.join"] = newsIs("join")
local function newsRes(...)
    local want = { ... }
    return function(c)
        local s = news(c)
        for i = 1, #want do if s ~= nil and s.k == "told" and s.res == want[i] then return true end end
        return false
    end
end
Thread.facts["news.given"] = newsRes("given")
Thread.facts["news.sentoff"] = newsRes("no")
Thread.facts["news.paid"] = newsRes("gave")
Thread.facts["news.defied"] = newsRes("refused")
Thread.facts["news.took"] = newsRes("taken", "paid", "part")
function Parley.told(key, s, how)
    if s.k == "raid" then
        s.by = nil
        if (s.owe or 0) == 0 and (s.took or 0) == 0 and not s.open then
            dropSign(key, s)
            Parley.mark(key, s.from, "raid", s.won == false and "beaten" or "nothing", how or "told", s.at)
        end
        return
    end
    dropSign(key, s)
    if s.what == "ranoff" or s.what == "rancaught" or s.what == "taken" then return end
    if s.what == "warn" and Group.get(s.from) ~= nil then Group.slot(s.from, Group.side(key)).warned = Group.now() end
    Parley.mark(key, s.from, s.what, s.res or "told", how or "told", s.at)
end
Thread.effects["news"] = function(c)
    local s = news(c)
    if s ~= nil then Parley.told(c.who, s, "told") end
end

local function theirs(c)
    local gid = c.rec.grp
    if gid == nil or Group.get(gid) == nil or Group.isYours(gid) or c.rec.vis ~= nil then return nil end
    return gid
end
Thread.facts["parley.group"] = function(c) return theirs(c) ~= nil end
Thread.facts["parley.odds"] = function(c)
    local gid = theirs(c)
    if gid == nil then return false end
    local side = Group.side(c.who)
    if Envoy.truce(gid, side, Group.now()) ~= nil then return false end
    local w = Group.standing(gid, side, Group.now()).word
    return w == "wary" or w == "odds" or w == "enemies" or War.of(gid, side) ~= nil
end
local function got(k) return function(c) return c.st.talk ~= nil and c.st.talk.pres == k end end
Thread.facts["parley.gave"] = got("gave")
Thread.facts["parley.lent"] = got("lent")
Thread.facts["parley.none"] = got("none")
Thread.facts["parley.again"] = got("again")
Thread.facts["parley.promised"] = got("promised")
Thread.facts["parley.cowed"] = got("cowed")
Thread.facts["parley.truce"] = got("truce")

local function giveYou(c, gid, kind, now)
    local n, sum = 0, 0
    local function take(e, drop)
        local item = Carry.make(e)
        if item == nil or not drop(e) then return end
        c.player:getInventory():AddItem(item)
        n, sum = n + 1, sum + Commons.amount(e, kind, now)
    end
    local e = Give.spare(c.rec, kind)
    if e ~= nil then take(e, function(x) return Carry.drop(c.rec, x) end) end
    local list = {}
    for _, x in ipairs(Commons.of(gid) or {}) do if Commons.kind(x) == kind and Commons.amount(x, kind, now) > 0 then list[#list + 1] = x end end
    local g = Group.get(gid)
    local real = g ~= nil and g.real or {}
    for _, x in ipairs(real) do if Commons.kind(x) == kind and Commons.amount(x, kind, now) > 0 then list[#list + 1] = x end end
    table.sort(list, function(a, b) return Commons.amount(a, kind, now) > Commons.amount(b, kind, now) end)
    local most = math.min(Parley.GIVE, math.max(1, math.ceil(#list / 3)))
    for i = 1, #list do
        if n >= most then break end
        take(list[i], function(x)
            if Commons.take(gid, x) then return true end
            for j = #real, 1, -1 do
                if real[j] == x then
                    table.remove(real, j)
                    g.owe = g.owe or {}
                    g.owe[x.t] = (g.owe[x.t] or 0) + 1
                    return true
                end
            end
            return false
        end)
    end
    return n, sum
end

Thread.effects["parley"] = function(c, word)
    local gid = theirs(c)
    local t = c.st.talk
    if gid == nil or t == nil then return end
    local now, key = Group.now(), c.who
    local side = Group.side(key)
    local res = "no"
    if word == "askfood" or word == "askwater" or word == "askcare" then
        local kind = word == "askfood" and "food" or word == "askwater" and "water" or "care"
        local ms = Visit.memo(gid, key)
        if ms.askedAt ~= nil and now - ms.askedAt < 1440 then res = "again"
        else
            ms.askedAt = now
            local x, gift = Envoy.wouldGive(gid, side, kind, now)
            if Group.over(gid, "envoy.give", side, x, now) then
                local n, sum = giveYou(c, gid, kind, now)
                if n == 0 then res = "none"
                elseif gift then res = "gave"
                else
                    Envoy.pact("debt", side, gid, { kind = kind, v = sum, n = n, due = now + Envoy.DUE }, now)
                    res = "lent"
                end
            elseif Commons.short(gid, kind, now) >= Envoy.SPARE then res = "none" end
        end
        Parley.mark(key, gid, "ask", res, "out", now)
    elseif word == "warn" then
        local ms = Visit.memo(gid, key)
        local mine, seen = Parley.yourMight(c.player), Group.strength(gid)
        local ratio = seen > 0 and mine / seen or 1
        local voice = Store.get(Group.voice(gid, now) or "") or c.rec
        local r = { k = "warned", v = 0, f = math.min(Envoy.WARN_FEAR_MOST, Envoy.WARN_FEAR * ratio), by = key, src = c.rec.id, what = "came to their door with a warning", own = true }
        if pe(voice, "pride") >= Envoy.PROUD and ratio < 1 then r.v = -Envoy.PROUD_V end
        if ms.youWarned == nil or now - ms.youWarned >= 1440 then Group.note(gid, side, r, now) end
        ms.youWarned = now
        local s = Group.standing(gid, side, now)
        if s.word == "afraid" or s.word == "good" or s.word == "friends" or (pe(voice, "honesty") >= 55 and ratio >= 0.8 and r.v == 0) then
            if #Envoy.pacts(gid, side, "promise") == 0 then Envoy.pact("promise", gid, side, { til = now + Envoy.WARNED_MIN }, now) end
            res = "promised"
        elseif r.v == 0 and ratio >= 1.5 then res = "cowed" end
        Parley.mark(key, gid, "warn", res, "out", now)
    elseif word == "truce" then
        local ms = Visit.memo(gid, key)
        if (ms.youSued == nil or now - ms.youSued >= 1440) and Group.over(gid, "envoy.truce", side, Envoy.wantsTruce(gid, side, now), now) then
            Envoy.makeTruce(side, gid, now)
            res = "truce"
        end
        ms.youSued = now
        Parley.mark(key, gid, "truce", res, "out", now)
    elseif Parley.words[word] ~= nil then
        res = Parley.words[word](c, gid, key, side, now) or "no"
        Parley.mark(key, gid, word, res, "out", now)
    end
    t.pres = res
    Parley.look(key, gid, now, c.rec)
    Parley.last = { k = "you", word = word, res = res, from = gid }
    HN.log("You, to " .. Group.name(gid) .. " (" .. word .. "): " .. res)
end

function Parley.paid(rec, p, e)
    if e == nil or rec == nil or rec.grp == nil or Group.get(rec.grp) == nil or Group.isYours(rec.grp) then return false end
    local key = Grudge.key(p)
    local side = Group.side(key)
    for _, pc in ipairs(Envoy.pacts(side, rec.grp, "debt")) do
        if Commons.kind(e) == pc.kind then
            local first = pc.first or pc.v
            pc.first = first
            pc.v = pc.v - Commons.amount(e, pc.kind, Group.now())
            if pc.v <= 0.1 * first or pc.v <= 0.05 then
                Envoy.drop(pc)
                local ms = Group.slot(rec.grp, side)
                ms.kept = (ms.kept or 0) + 1
                Group.note(rec.grp, side, { k = "paid", v = Envoy.KEPT, by = key, src = rec.id, what = "paid back what they owed" }, Group.now())
                Parley.mark(key, rec.grp, "pay", "paid", "out", Group.now())
                halo(p, T("paid"))
                return true
            end
            return false
        end
    end
    return false
end
local fromYou = Give.fromYou
Give.fromYou = function(id, p, item)
    local e = HN.tryOnce("parley.read", Carry.read, item)
    local ok, why, need = fromYou(id, p, item)
    if ok then HN.tryOnce("parley.paid", Parley.paid, Store.get(id), p, e) end
    return ok, why, need
end

function Parley.learn()
    local p = player()
    if p == nil then return end
    local key = Grudge.key(p)
    Parley.sideCheck(key)
    local mine = Group.of(key)
    local px, py = p:getX(), p:getY()
    for id, b in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.grp ~= nil and r.grp ~= mine and HN.dist2(b:getX(), b:getY(), px, py) <= Parley.SEE_R * Parley.SEE_R
            and HN.tryOnce("parley.see", function() return p:CanSee(b) end) == true then
            Parley.met(key, r)
            local h = Group.home(r.grp)
            if h ~= nil and HN.dist2(b:getX(), b:getY(), h.x, h.y) <= Parley.SEEN_R * Parley.SEEN_R then
                local e = know(key, r.grp, true)
                if e.at == nil or e.at.x ~= h.x or e.at.y ~= h.y then e.at = { x = h.x, y = h.y } end
            end
        end
    end
end

HN.Sched:add({ name = "parley.seek", every = 60000, clock = "game", perNpc = false, minRealMs = 1000, why = "a note at your door, a gap in your store, where others live",
    fn = function() HN.tryOnce("parley.seek", Parley.seek) HN.tryOnce("parley.learn", Parley.learn) end })

HN.tryOnce("parley.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.ask"] == nil then Thread.load(true) end
end)

return Parley
