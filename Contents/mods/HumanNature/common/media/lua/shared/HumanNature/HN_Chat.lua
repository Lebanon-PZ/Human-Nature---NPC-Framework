local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Flee = require "HumanNature/HN_Flee"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"

local Chat = {}
HN.Chat = Chat

Chat.ON = true
Chat.LOOK_MS = 6000
Chat.R = 4
Chat.EVERY_MIN = 150
Chat.KIN_MIN = 90
Chat.GAP_MS = 3200
Chat.EAR = 18
Chat.TRUTH = 8
Chat.TOLD = 0.35
Chat.MOST = 8
Chat.TALE = 6
Chat.SAW_MS = 60000
Chat.SPOKE = 6
Chat.TALES = 30
Chat.topics = {}
Chat.testing = false
Chat.last = nil
local going = {}
Chat.going = going

local function trust(rec, who) return Bond.trust(rec, who) end
local function direction(rec, x, y) return getText(Thread.way(x - rec.x, y - rec.y)) end

local function pair(a, b)
    local ra, rb = Store.get(a), Store.get(b)
    return { a = a, b = b, ra = ra, rb = rb, sa = HN.RT.walkState(a), sb = HN.RT.walkState(b) }
end

local T = Chat.topics
T[#T + 1] = { name = "dead", find = function(p)
    local d = p.sa.dz
    if d == nil then return nil end
    local w = Flee.worldMinutes()
    for s = 1, Flee.DANGER_SPOTS do
        local t = d.t[s]
        if t ~= nil and w - t < Flee.dangerMinutes(p.ra, d.n[s]) and Flee.dangerOn(p.rb, p.sb, w, d.z[s], d.x[s], d.y[s], d.x[s], d.y[s], 6) == nil then
            return 40, { x = d.x[s], y = d.y[s], z = d.z[s], n = d.n[s], t = t }
        end
    end
    return nil
end, slots = function(p, it) return { way = direction(p.ra, it.x, it.y), many = getText("IGUI_HNT_many_" .. (it.n <= 1 and 1 or it.n <= 3 and 2 or it.n <= 7 and 3 or 4)) } end,
    news = function(p, it) Flee.danger(p.rb, p.sb, it.t, it.x, it.y, it.z, it.n) return true end }

local function place(kind, weight)
    return { name = kind, find = function(p)
        if p.ra.places == nil or trust(p.ra, p.b) < Chat.TRUTH then return nil end
        for i = 1, #p.ra.places do
            local e = p.ra.places[i]
            if e.k == kind and e.no == nil and e.q == nil and (p.ra.home == nil or e.b ~= p.ra.home.b or Party.kin(p.ra, p.b)) then
                local has = false
                for _, q in ipairs(p.rb.places or {}) do if q.k == kind and (q.b == e.b or HN.dist2(q.x, q.y, e.x, e.y) < 100) then has = true break end end
                if not has then return weight + Needs.level(p.rb, kind == "water" and "thirst" or "hunger") * 15, e end
            end
        end
        return nil
    end, slots = function(p, e) return { way = direction(p.ra, e.x, e.y) } end,
    news = function(p, e)
        Places.remember(p.rb, e.k, e.x, e.y, e.z, e.sx, e.sy, e.b, Places.now()).told = p.a
        Goals.news(p.b)
        return true
    end }
end
T[#T + 1] = place("water", 22)
T[#T + 1] = place("food", 20)

local function tale(p, who)
    if p.ra.tales ~= nil and p.ra.tales[who .. ">" .. p.b] ~= nil then return nil end
    local good, bad = Grudge.goodLevel(p.ra, who), Grudge.level(p.ra, who)
    local v = good - bad
    if math.abs(v) < Chat.TALE then return nil end
    return v
end
local function told(rec, key)
    rec.tales = rec.tales or {}
    rec.tales[key] = Places.now()
    local n, old, oldK = 0, nil, nil
    for k, t in pairs(rec.tales) do
        n = n + 1
        if k ~= key and (old == nil or t < old) then old, oldK = t, k end
    end
    if n > Chat.TALES then rec.tales[oldK] = nil end
end
function Chat.hear(rec, from, who, v)
    local share = Chat.TOLD * math.max(0, math.min(1, 0.5 + trust(rec, from) / 40))
    local n = math.abs(v) * share
    if v < 0 then
        n = math.min(n, Chat.MOST - Grudge.level(rec, who))
        if n < 0.5 then return 0 end
        Grudge.add(rec, who, n, nil, { k = "told", what = "what they were told" })
        return -n
    end
    n = math.min(n, Chat.MOST - Grudge.goodLevel(rec, who))
    if n < 0.5 then return 0 end
    Grudge.deed(rec, who, "told", nil, { v = n / math.max(0.1, Grudge.taking(rec)), words = "well spoken of" })
    return n
end
local function person(kind, weight, list)
    return { name = kind, find = function(p)
        local best, it = nil, nil
        for _, who in ipairs(list(p)) do
            local v = tale(p, who)
            if v ~= nil and (best == nil or math.abs(v) > math.abs(best)) then best, it = v, { who = who, v = v } end
        end
        if best == nil then return nil end
        return weight + math.min(15, math.abs(best) * 0.4), it
    end, words = function(p, it) return it.v > 0 and kind .. "good" or kind .. "bad" end,
    slots = function(p, it) local o = Store.get(it.who) return { other = o ~= nil and Store.fullName(o) or nil } end,
    news = function(p, it)
        told(p.ra, it.who .. ">" .. p.b)
        local n = Chat.hear(p.rb, p.a, it.who, it.v)
        it.n = n
        if n ~= 0 then HN.log(Store.fullName(p.rb) .. " is told about " .. (Store.get(it.who) ~= nil and Store.fullName(Store.get(it.who)) or "you") .. " by " .. Store.fullName(p.ra) .. ", and thinks " .. (n > 0 and "better" or "worse") .. " of them") end
        return n ~= 0
    end }
end
T[#T + 1] = person("you", 26, function(p)
    local pl = getSpecificPlayer(0)
    if pl == nil or HN.now() - (p.sa.seenAt or -Chat.SAW_MS) >= Chat.SAW_MS or Party.kin(p.rb, Grudge.key(pl)) then return {} end
    return { Grudge.key(pl) }
end)
T[#T + 1] = person("them", 20, function(p)
    local out = {}
    for who in pairs(p.ra.gr or {}) do if who ~= p.b and Store.get(who) ~= nil and not Party.kin(p.rb, who) then out[#out + 1] = who end end
    table.sort(out)
    return out
end)
T[#T + 1] = { name = "said", find = function(p)
    local h = p.ra.heard ~= nil and p.ra.heard[p.b] or nil
    if h == nil or h.told or Store.get(h.by) ~= nil then return nil end
    if h.v < 0 and trust(p.ra, h.by) > trust(p.ra, p.b) + 5 then return nil end
    return 32, h
end, words = function(_, h) return h.v > 0 and "saidgood" or "saidbad" end,
news = function(p, h)
    h.told = true
    if h.v > 0 then Grudge.deed(p.rb, h.by, "word", nil, { words = "spoke well of them" })
    else Grudge.add(p.rb, h.by, Chat.SPOKE * Bond.forgive(p.rb, h.by), nil, { k = "struck", what = "speaking ill of them" }) end
    HN.log(Store.fullName(p.rb) .. " hears what you said of them")
    return true
end }
T[#T + 1] = { name = "need", find = function(p)
    local how = Talk.state(p.ra)
    if how == "ok" or how == "hungry" and HN.Gab.ON then return nil end
    return 18, { how = how }
end, words = function(_, it) return "need" .. it.how end }
T[#T + 1] = { name = "light", find = function(p)
    local m = HN.tryOnce("chat.weather", getClimateManager)
    local wet = m ~= nil and HN.tryOnce("chat.rain", function() return m:isRaining() end) == true
    return 6, { how = wet and "rain" or Goals.isNight() and "night" or "day" }
end, words = function(_, it) return "light" .. it.how end }

local function lately(x, days) return x ~= nil and Places.now() - x.at < days * 1440 end
T[#T + 1] = { name = "warned", find = function(p)
    local w = p.ra.warn ~= nil and p.ra.warn[p.b] or nil
    if not lately(w, 5) or Store.get(w.by) == nil then return nil end
    return 44, w
end, key = "gab.warned", re = "gab.warnedre", slots = function(_, w) return { other = Store.fullName(Store.get(w.by)) } end,
news = function(p, w)
    p.ra.warn[p.b] = nil
    Grudge.add(p.rb, w.by, 5 * Bond.forgive(p.rb, w.by), nil, { k = "told", what = "wanting to take what is theirs" })
    Grudge.deed(p.rb, p.a, "word", nil, { v = 4, words = "warned them" })
    HN.log(Store.fullName(p.rb) .. " is warned by " .. Store.fullName(p.ra) .. " of " .. Store.fullName(Store.get(w.by)))
    return true
end }
T[#T + 1] = { name = "beg", find = function(p)
    local a = p.ra.askOf
    if a == nil or a.who ~= p.b or not lately(a, 2) or Needs.level(p.ra, "hunger") < 1 then return nil end
    return 70, a
end, key = "gab.beg", answer = function(p)
    p.ra.askOf = nil
    local e = HN.Give.would(p.rb, p.sb, p.a, "food", math.min(1, Needs.level(p.ra, "hunger") * 0.35))
    if e ~= nil and p.sb.help == nil then
        p.sb.help = { id = p.a, kind = "give", e = e, at = HN.now() }
        HN.log(Store.fullName(p.ra) .. " asks " .. Store.fullName(p.rb) .. " for food, and gets it")
        return "gab.begYes"
    end
    Grudge.add(p.ra, p.b, 2, nil, { k = "struck", what = "turning them away hungry" })
    HN.log(Store.fullName(p.ra) .. " asks " .. Store.fullName(p.rb) .. " for food, and is turned away")
    return "gab.begNo"
end }
T[#T + 1] = { name = "gab", find = function(p)
    local name, v, g = HN.Gab.open(p.a, p.b)
    if name == nil then return nil end
    g.first = name
    return v, g
end }

local function line(rec, st, thought, things)
    local key = Talk.wording(thought, Talk.manner(rec, st))
    local names = Thread.data.slots[key]
    if names == nil then return { key = key } end
    local args = {}
    for i = 1, #names do
        args[i] = things[names[i]]
        if args[i] == nil then return nil end
    end
    return { key = key, args = args, named = false }
end

function Chat.due(ra, b, nowMin)
    local t = ra.chat ~= nil and ra.chat[b] or nil
    return t == nil or nowMin - t.at >= (Party.kin(ra, b) and Chat.KIN_MIN or Chat.EVERY_MIN)
end
local function noted(ra, b, topic, nowMin)
    ra.chat = ra.chat or {}
    local n, old, oldK = 0, nil, nil
    for k, t in pairs(ra.chat) do
        n = n + 1
        if old == nil or t.at < old then old, oldK = t.at, k end
    end
    if n >= 12 and ra.chat[b] == nil then ra.chat[oldK] = nil end
    ra.chat[b] = { at = nowMin, on = topic }
end

function Chat.pick(a, b, not1)
    local p = pair(a, b)
    local had = p.ra.chat ~= nil and p.ra.chat[b] ~= nil and p.ra.chat[b].on or nil
    local best, bestV, bestIt = nil, nil, nil
    for i = 1, #T do
        local v, it = nil, nil
        if not1 == nil or not not1[T[i].name] then v, it = HN.tryOnce("chat.find." .. T[i].name, T[i].find, p) end
        if v ~= nil then
            if T[i].name == had then v = v * 0.5 end
            v = v + ZombRand(8)
            if bestV == nil or v > bestV then best, bestV, bestIt = T[i], v, it end
        end
    end
    return best, bestIt, p, bestV
end

function Chat.compose(p, topic, it)
    local a, b = p.a, p.b
    local things = topic.slots ~= nil and topic.slots(p, it) or {}
    things.name = tostring(p.rb.first)
    local word = topic.words ~= nil and topic.words(p, it) or topic.name
    local news = false
    if topic.news ~= nil then news = HN.tryOnce("chat.news." .. topic.name, topic.news, p, it) == true end
    local lines = {}
    if ZombRand(3) == 0 and Meet.met(p.ra, b) ~= nil then lines[#lines + 1] = { who = a, l = line(p.ra, p.sa, "chathey", things), name = b } end
    lines[#lines + 1] = { who = a, l = line(p.ra, p.sa, topic.key or "chat" .. word, things) }
    local re = topic.answer ~= nil and HN.tryOnce("chat.answer." .. topic.name, topic.answer, p, it) or topic.re or "chat" .. word .. "re"
    if Thread.data.count[re] == nil then re = "chatre" end
    lines[#lines + 1] = { who = b, l = line(p.rb, p.sb, re, things) }
    return lines, word, news
end

function Chat.begin(a, b, topic, it, p, now)
    if topic == nil then topic, it, p = Chat.pick(a, b) end
    if topic == nil then return nil end
    local nowMin = Places.now()
    if topic.name == "gab" then
        noted(p.ra, b, topic.name, nowMin)
        noted(p.rb, a, topic.name, nowMin)
        going[a] = { a = a, b = b, gab = it, lines = {}, i = 0, at = now, had = { gab = true } }
        p.sa.chat, p.sb.chat = a, a
        Chat.last = { a = a, b = b, topic = "gab", word = it.first, news = false, it = it, shown = {}, beats = {} }
        HN.log(Store.fullName(p.ra) .. " talks to " .. Store.fullName(p.rb) .. " (" .. it.first .. ")")
        return topic.name
    end
    local lines, word, news = Chat.compose(p, topic, it)
    for _, r in ipairs({ p.ra, p.rb }) do HN.Flow.fill(r, HN.Flow.CHATTED) end
    noted(p.ra, b, topic.name, nowMin)
    noted(p.rb, a, topic.name, nowMin)
    going[a] = { a = a, b = b, lines = lines, i = 0, at = now, had = { [topic.name] = true } }
    p.sa.chat, p.sb.chat = a, a
    Chat.last = { a = a, b = b, topic = topic.name, word = word, news = news, it = it, shown = {} }
    HN.log(Store.fullName(p.ra) .. " talks to " .. Store.fullName(p.rb) .. " (" .. word .. (news and ", news to them" or "") .. ")")
    return topic.name
end

local function over(id)
    local c = going[id]
    going[id] = nil
    if c == nil then return end
    for _, w in ipairs({ c.a, c.b }) do local st = HN.RT.walk[w] if st ~= nil then st.chat = nil end end
end

local function free(id, st, now)
    local body = HN.RT.bodies[id]
    if body == nil then return false end
    local g = st.goal
    return not (Goals.busy(st) or Talk.held[id] or st.asleep or st.swinging or st.down ~= nil or st.meal ~= nil or st.chat ~= nil or (g ~= nil and (g.useAt ~= nil or g.lying ~= nil)) or Goals.fixed(st))
        and not Goals.zombieNear(st, now, body:getX(), body:getY(), 15)
end

function Chat.gab(c)
    local n, who, why = HN.Gab.next(c.gab)
    local rec, st
    if n == nil then
        c.gab = nil
        if who == nil then return nil end
        c.done = true
        rec, st = Store.get(who), HN.RT.walkState(who)
        local key, args = Thread.enter({ rec = rec, st = { talk = { why = why } }, body = HN.RT.bodies[who], known = {}, who = who == c.a and c.b or c.a, min = Places.now(), id = who }, "flow.wrap", nil, Talk.manner(rec, st))
        return key ~= nil and { who = who, l = { key = key, args = args } } or nil
    end
    rec, st = Store.get(n.who), HN.RT.walkState(n.who)
    if Chat.last ~= nil and Chat.last.beats ~= nil then Chat.last.beats[#Chat.last.beats + 1] = n.thought end
    return { who = n.who, l = line(rec, st, n.thought, n.things) }
end
Chat.THINGS = 3
Chat.WORTH = 12
function Chat.goOn(c, now)
    c.n = (c.n or 1) + 1
    if c.n > Chat.THINGS or not HN.Gab.ON then return false end
    for _, w in ipairs({ { c.a, c.b }, { c.b, c.a } }) do
        local m = HN.Flow.margin(HN.RT.bodies[w[1]], Store.get(w[1]), HN.RT.walkState(w[1]), w[2])
        if m < 0 then return false end
    end
    local a, b = c.a, c.b
    if HN.mod(c.n, 2) == 0 then a, b = b, a end
    local topic, it, p, v = Chat.pick(a, b, c.had)
    if topic == nil or v < Chat.WORTH then return false end
    c.had[topic.name] = true
    if topic.name == "gab" then
        c.gab, c.lines, c.i = it, {}, 1
        c.lines[1] = Chat.gab(c)
        if Chat.last ~= nil then Chat.last.then_ = it.first end
        return c.lines[1] ~= nil
    end
    c.lines, c.i = Chat.compose(p, topic, it), 1
    return c.lines[1] ~= nil
end

function Chat.step(now)
    for id, c in pairs(going) do
        local ba, bb = HN.RT.bodies[c.a], HN.RT.bodies[c.b]
        local sa, sb = HN.RT.walk[c.a], HN.RT.walk[c.b]
        if ba == nil or bb == nil or sa == nil or sb == nil or Goals.urgent(sa) or Goals.urgent(sb) or sa.talk ~= nil or sb.talk ~= nil
            or HN.dist2(ba:getX(), ba:getY(), bb:getX(), bb:getY()) > (Chat.R + 4) * (Chat.R + 4) then
            over(id)
            return
        end
        if now >= c.at then
            c.i = c.i + 1
            local l = c.lines[c.i]
            if l == nil and c.gab ~= nil then l = Chat.gab(c) end
            if l == nil and not c.done and Chat.goOn(c, now) then l = c.lines[c.i] end
            if l == nil then
                over(id)
                return
            end
            c.at = now + Chat.GAP_MS
            local body, other = l.who == c.a and ba or bb, l.who == c.a and bb or ba
            local rec, st = Store.get(l.who), l.who == c.a and sa or sb
            if rec.goalX == nil then HN.tryOnce("chat.face", function() body:faceLocationF(other:getX(), other:getY()) end) end
            local player = getSpecificPlayer(0)
            if l.l ~= nil and player ~= nil and HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) <= Chat.EAR * Chat.EAR then
                Talk.say(l.who, body, l.l.key, l.l.args)
                if Chat.last ~= nil and Chat.last.a == c.a then Chat.last.shown[#Chat.last.shown + 1] = Talk.text(l.l.key, l.l.args) end
                if l.name ~= nil and not Talk.knowsName(Store.get(l.name), player) then Talk.knowName(Store.get(l.name), player) end
            end
            if HN.Mood ~= nil then HN.Mood.spoke(rec) end
            if l.l ~= nil then HN.Sound.make(body, rec, st, "whisper", now, body:getX(), body:getY(), math.floor(body:getZ()), false) end
        end
    end
end

Chat.PAPER = 4
function Chat.paper(rec)
    if ZombRand(Chat.PAPER) ~= 0 then return nil end
    local other = nil
    if rec.party ~= nil and rec.party.lost == nil then other = Store.get(rec.party.w)
    elseif rec.hh ~= nil then
        local l = HN.House.members(rec.hh)
        if #l > 1 then
            local id = l[ZombRand(#l) + 1]
            if id ~= rec.id then other = Store.get(id) end
        end
    end
    if other == nil or HN.RT.bodies[other.id] ~= nil then return nil end
    for who in pairs(rec.gr or {}) do
        if who ~= other.id and not (Store.get(who) ~= nil and Party.kin(other, who)) then
            local v = tale({ ra = rec, b = other.id }, who)
            if v ~= nil then
                told(rec, who .. ">" .. other.id)
                Chat.hear(other, rec.id, who, v)
                return other.id, who
            end
        end
    end
    return nil
end

function Chat.look(body, rec, st, now)
    if not free(rec.id, st, now) then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local nowMin = Places.now()
    for id, e in pairs(st.ppl) do
        if now - e.at <= Meet.FORGET_MS and e.z == z and HN.dist2(x, y, e.x, e.y) <= Chat.R * Chat.R and Chat.due(rec, id, nowMin)
            and (Party.kin(rec, id) or Stance.toward(st, id) == "ease") then
            local o, ost = Store.get(id), HN.RT.walk[id]
            if o ~= nil and ost ~= nil and (Party.kin(o, rec.id) or Stance.toward(ost, rec.id) == "ease") and free(id, ost, now) and Meet.sees(ost, rec.id, now) then
                local ta, ia, pa, va = Chat.pick(rec.id, id)
                local tb, ib, pb, vb = Chat.pick(id, rec.id)
                if tb ~= nil and vb > (va or 0) then return Chat.begin(id, rec.id, tb, ib, pb, now) end
                return Chat.begin(rec.id, id, ta, ia, pa, now)
            end
        end
    end
    return nil
end

function Chat.think(body, rec, st, now)
    if not Chat.ON or st.ppl == nil or (st.chatAt ~= nil and now < st.chatAt) then return end
    st.chatAt = now + Chat.LOOK_MS
    if Stance.quiet() and not Chat.testing then return end
    HN.tryOnce("chat.look", Chat.look, body, rec, st, now)
end

function Chat.reset() for k in pairs(going) do going[k] = nil end Chat.last = nil end

return Chat
