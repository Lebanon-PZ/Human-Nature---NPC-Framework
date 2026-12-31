local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Flee = require "HumanNature/HN_Flee"
local Goals = require "HumanNature/HN_Goals"
local Carry = require "HumanNature/HN_Carry"
local Fight = require "HumanNature/HN_Fight"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Party = require "HumanNature/HN_Party"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"

local Word = {}
HN.Word = Word

Word.DAY = 1440
Word.DUE = 1440
Word.GRACE = 720
Word.BACK = 60
Word.BROKEN, Word.BROKEN_NEED = 5, 6
Word.LIE = 6
Word.FALSE, Word.FALSE_LIE = 3, 8
Word.TRUE = 3
Word.SORRY = 8
Word.SORRY_AGAIN = 3 * 1440
Word.DOUBT = -4
Word.LATELY = 14 * 1440
Word.OWES = 8
Word.last = nil

function Word.of(rec, who, make)
    if rec.word == nil then
        if not make then return nil end
        rec.word = {}
    end
    local w = rec.word[who]
    if w == nil and make then
        w = { bal = 0 }
        rec.word[who] = w
    end
    return w
end
local function note(what, rec, more) Word.last = { what = what, id = rec.id, more = more } HN.log(Store.fullName(rec) .. ": " .. what .. (more ~= nil and " (" .. tostring(more) .. ")" or "")) end
local function lately(at) return at ~= nil and Places.now() - at < Word.LATELY end

function Word.promise(rec, who, k)
    local w, now = Word.of(rec, who, true), Places.now()
    if w.p ~= nil then return false end
    w.p = { k = k, at = now, due = now + Word.DUE }
    note("you promised them " .. (k == "back" and "to come back" or k), rec)
    return true
end
local function kept(rec, who, w, body, st)
    local p = w.p
    w.p, w.how, w.howAt, w.wasK = nil, "kept", Places.now(), p.k
    Bond.deed(rec, who, "promise", "you", body, st)
    note("you kept your word", rec, p.k)
end
local function broke(rec, who, w, why)
    local p = w.p
    w.p, w.how, w.howAt, w.wasK = nil, "broken", Places.now(), p.k
    local need = p.k ~= "back" and Give.short(rec, p.k) or 0.2
    Grudge.add(rec, who, (Word.BROKEN + Word.BROKEN_NEED * need) * Bond.forgive(rec, who), nil, { k = "struck", what = "a promise you didn't keep" })
    note("you broke your word", rec, p.k .. ", " .. why)
end
function Word.brought(rec, who, kind, body, st)
    local w = Word.of(rec, who)
    if w ~= nil and w.p ~= nil and w.p.k == kind then kept(rec, who, w, body, st) end
end
function Word.again(rec, who, body, st)
    local w = Word.of(rec, who)
    if w ~= nil and w.p ~= nil and w.p.k == "back" and Places.now() - w.p.at >= Word.BACK then kept(rec, who, w, body, st) end
end
function Word.drop(rec, who)
    local w = Word.of(rec, who)
    if w ~= nil and w.p ~= nil then broke(rec, who, w, "you said so yourself") end
end
function Word.later(rec, who)
    local w = Word.of(rec, who)
    if w ~= nil and w.p ~= nil and not w.p.more then w.p.due, w.p.more = Places.now() + Word.DUE, true end
end

function Word.look(rec)
    if rec.word == nil then return end
    local now = Places.now()
    for who, w in pairs(rec.word) do
        if w.p ~= nil and now > w.p.due + Word.GRACE then broke(rec, who, w, "half a day late") end
    end
end

function Word.company(who)
    local l = Party.of(who)
    if l ~= nil then
        for i = 1, #l do if HN.RT.bodies[l[i]] ~= nil then return true, l[i] end end
    end
    return false
end
function Word.about(rec, who, topic, lie, as)
    local w, now = Word.of(rec, who, true), Places.now()
    w.said = w.said or {}
    local s = w.said[topic]
    if topic == "alone" then lie = Word.company(who) end
    if s ~= nil and topic ~= "alone" and s.as ~= nil and as ~= nil and s.as ~= as and (s.lie or lie) then
        w.said[topic] = { at = now, lie = lie == true, as = as }
        Word.caught(rec, who, topic)
        return
    end
    w.said[topic] = { at = now, lie = lie == true, as = as }
end
function Word.caught(rec, who, topic)
    local w = Word.of(rec, who, true)
    if w.said ~= nil and w.said[topic] ~= nil then w.said[topic].lie = false end
    w.caught = { t = topic, at = Places.now() }
    Grudge.add(rec, who, Word.LIE * (0.5 + Traits.personality(rec, "honesty") / 100) * Bond.forgive(rec, who), nil, { k = "struck", what = "a lie you told them" })
    note("found out a lie of yours", rec, topic)
end
function Word.watch(body, rec, st, now, player)
    if not st.seesPlayer or rec.word == nil or (st.wordAt ~= nil and now < st.wordAt) then return end
    st.wordAt = now + 5000
    local who = Grudge.key(player)
    local w = rec.word[who]
    local s = w ~= nil and w.said ~= nil and w.said.alone or nil
    if s == nil or not s.lie or st.ppl == nil then return end
    local l = Party.of(who)
    for i = 1, l ~= nil and #l or 0 do
        if l[i] ~= rec.id and Meet.sees(st, l[i], now) then
            Word.caught(rec, who, "alone")
            local o = HN.RT.bodies[l[i]]
            if o ~= nil and rec.goalX == nil then HN.tryOnce("word.face", function() body:faceLocationF(player:getX(), player:getY()) end) end
            Talk.say(rec.id, body, Talk.wording("caughtlie", Talk.manner(rec, st)))
            return
        end
    end
end

Word.yours = nil
function Word.spot(kind)
    if Word.yours == nil then return nil end
    return HN.tryOnce("word.yours", Word.yours, kind)
end
function Word.believes(rec, who)
    local w = Word.of(rec, who)
    local v = Bond.trust(rec, who)
    if w ~= nil then
        if w.news == "false" then v = v - 6 elseif w.news == "true" then v = v + 4 end
        if w.caught ~= nil and lately(w.caught.at) then v = v - 6 end
    end
    return v >= Word.DOUBT
end
local function knows(rec, st, kind, x, y, z)
    if kind == "dead" then return Flee.dangerOn(rec, st, Flee.worldMinutes(), z, x, y, x, y, 12) ~= nil end
    for _, e in ipairs(rec.places or {}) do if e.k == kind and e.no == nil and HN.dist2(e.x, e.y, x, y) < 100 then return true end end
    return false
end
function Word.tell(rec, st, who, kind, lie, at)
    at = at or Word.spot(kind)
    if at == nil then return nil end
    if knows(rec, st, kind, at.x, at.y, at.z) then return "knew" end
    if not Word.believes(rec, who) then note("does not believe you", rec, kind) return "doubts" end
    if kind == "dead" then Flee.danger(rec, st, Flee.worldMinutes(), at.x, at.y, at.z, at.n or 3)
    elseif kind == "bed" then return "told"
    else
        local e = Places.remember(rec, kind, at.x, at.y, at.z, at.sx or at.x, at.sy or at.y, at.b, Places.now())
        e.told, e.lie = who, lie or nil
        Goals.news(rec.id)
    end
    note("goes by what you told them", rec, kind)
    return "told"
end
function Word.proved(rec, e, ok)
    local who = e.told
    if who == nil or Store.get(who) ~= nil then return end
    local w = Word.of(rec, who, true)
    w.news, w.newsAt = ok and "true" or "false", Places.now()
    if ok then Bond.deed(rec, who, "news", "you")
    else Grudge.add(rec, who, (e.lie and Word.FALSE_LIE or Word.FALSE) * Bond.forgive(rec, who), nil, { k = "struck", what = "sending them after nothing" }) end
    e.told, e.lie = nil, nil
    note(ok and "found what you told them of" or "went where you sent them, for nothing", rec, e.k)
end

Goals.toldHook = Word.proved

function Word.turn(rec, who, d, by, back)
    local w = Word.of(rec, who, true)
    w.bal = math.max(-30, math.min(30, (w.bal or 0) + (back and -by or by)))
    if d ~= nil then
        if back then w.gave = { d = d, at = Places.now() } else w.got = { d = d, at = Places.now() } end
    end
    return w
end
function Word.mark(rec, who, k) Word.of(rec, who, true)[k] = Places.now() end

function Word.sorry(rec, who)
    local w, now = Word.of(rec, who, true), Places.now()
    local n = w.sorryAt ~= nil and now - w.sorryAt < Word.SORRY_AGAIN and (w.sorryN or 0) or 0
    local v = Word.SORRY / 2 ^ n * (1 + (Traits.personality(rec, "kindness") - Traits.personality(rec, "pride")) / 150)
    w.sorryN, w.sorryAt = n + 1, now
    local _, off = Grudge.mend(rec, who, v)
    if Grudge.level(rec, who) < 2 and off > 0 then w.made = now end
    note("heard you say you are sorry", rec, HN.round(off * 10) / 10)
    return off
end

local function w(c) return Word.of(c.rec, c.who) or {} end
local function was(k) return function(c) return lately(w(c)[k]) end end
Thread.facts["promise.open"] = function(c) return w(c).p ~= nil end
Thread.facts["promise.due"] = function(c) local p = w(c).p return p ~= nil and c.min <= p.due and p.due - c.min <= 480 end
Thread.facts["promise.late"] = function(c) local p = w(c).p return p ~= nil and c.min > p.due end
Thread.facts["promise.more"] = function(c) local p = w(c).p return p ~= nil and p.more == true end
Thread.facts["promise.kept"] = function(c) return w(c).how == "kept" and lately(w(c).howAt) end
Thread.facts["promise.broken"] = function(c) return w(c).how == "broken" and lately(w(c).howAt) end
Thread.facts["they.owe"] = function(c) return (w(c).bal or 0) >= Word.OWES end
Thread.facts["you.owe"] = function(c) return (w(c).bal or 0) <= -Word.OWES end
Thread.facts["lie.caught"] = function(c) local x = w(c).caught return x ~= nil and lately(x.at) end
Thread.facts["news.true"] = function(c) return w(c).news == "true" and lately(w(c).newsAt) end
Thread.facts["news.false"] = function(c) return w(c).news == "false" and lately(w(c).newsAt) end
local function said(topic) return function(c) local s = w(c).said return s ~= nil and s[topic] ~= nil end end
Thread.facts["told.alone"] = said("alone")
Thread.facts["told.family"] = said("family")
Thread.facts["told.job"] = said("job")
Thread.facts["you.with"] = function(c) return Word.company(c.who) end
Thread.facts["gift.them"] = function(c) local g = w(c).got return g ~= nil and lately(g.at) end
Thread.facts["gift.you"] = function(c) local g = w(c).gave return g ~= nil and lately(g.at) end
Thread.facts["treated.them"] = was("saw")
Thread.facts["treated.you"] = was("sawYou")
Thread.facts["helped.before"] = function(c) return Thread.fact(c, "gift.them") or Thread.fact(c, "treated.them") end
Thread.facts["refused.before"] = was("no")
Thread.facts["you.ignored"] = was("left")
Thread.facts["you.sorry.before"] = was("sorryAt")
Thread.facts["made.up"] = was("made")
Thread.facts["you.stole"] = function(c) return lately(w(c).stole) end
Thread.facts["you.stole.seen"] = function(c) return lately(w(c).stole) end
Thread.facts["they.stole"] = was("tookYou")
Thread.facts["they.asked.help"] = function(c) local x = w(c) return x.want ~= nil and c.min - x.want < 3 * 1440 and (x.got == nil or x.got.at < x.want) end
Thread.facts["you.struck"] = was("struck")
Thread.facts["you.hurt.them"] = was("struck")
Thread.facts["they.struck"] = was("hit")
Thread.facts["you.threatened"] = was("threat")
Thread.facts["you.saved.them"] = was("saved")
Thread.facts["they.saved.you"] = was("savedYou")
Thread.facts["they.sorry"] = function(c) local h = w(c).hit return lately(h) and c.min - h > 60 and Traits.personality(c.rec, "kindness") >= 45 and Grudge.level(c.rec, c.who) < 10 end
Thread.facts["away.long"] = function(c) local m = Meet.met(c.rec, c.who) return m ~= nil and m.before ~= nil and (m.back or 0) - m.before > 7 * 1440 and c.min - (m.back or 0) < 120 end
Thread.facts["you.know.dead"] = function(c) return Word.spot("dead") ~= nil end
Thread.facts["you.know.water"] = function(c) return Word.spot("water") ~= nil end
Thread.facts["you.know.food"] = function(c) return Word.spot("food") ~= nil end
Thread.facts["you.know.bed"] = function(c) return Word.spot("bed") ~= nil end
Thread.facts["they.knew"] = function(c) return c.st.talk ~= nil and c.st.talk.told == "knew" end
Thread.facts["they.doubt"] = function(c) return c.st.talk ~= nil and c.st.talk.told == "doubts" end

Thread.lieHook = function(c, p)
    for i = 1, #(p.does or {}) do if p.does[i][1] == "about" and p.does[i][2] == "alone" then return Word.company(c.who) end end
    return nil
end

local function thing(k) return function(c) local g = w(c)[k] return g ~= nil and g.d or nil end end
Thread.slots["owed"] = function(c)
    local p = w(c).p
    local k = p ~= nil and p.k or w(c).wasK
    if k == nil or k == "back" then return nil end
    return getText("IGUI_HNT_owed_" .. k)
end
Thread.slots["gift"] = function(c) local x = w(c) local g = Thread.fact(c, "gift.them") and x.got or x.gave return g ~= nil and g.d or nil end
Thread.slots["stolen"] = function(c) return thing(lately(w(c).stole) and "stoleWhat" or "tookWhat")(c) end
local function toward(c, kind)
    local at = Word.spot(kind)
    if at == nil then return nil end
    return getText(Thread.way(at.x - c.body:getX(), at.y - c.body:getY()))
end
Thread.slots["deadway"] = function(c) return toward(c, "dead") end
Thread.slots["place"] = function(c) return toward(c, c.about or (Word.spot("water") ~= nil and "water" or Word.spot("food") ~= nil and "food" or "bed")) end
Thread.slots["waterplace"] = function(c) return toward(c, "water") end
Thread.slots["foodplace"] = function(c) return toward(c, "food") end
Thread.slots["bedplace"] = function(c) return toward(c, "bed") end

Thread.effects["promise"] = function(c, word) Word.promise(c.rec, c.who, word) end
Thread.effects["unpromise"] = function(c) Word.drop(c.rec, c.who) end
Thread.effects["later"] = function(c) Word.later(c.rec, c.who) end
Thread.effects["sorry"] = function(c) Word.sorry(c.rec, c.who) end
Thread.effects["about"] = function(c, word) Word.about(c.rec, c.who, word, c.lie == true, c.picked) end
Thread.effects["tell"] = function(c, word)
    local how = Word.tell(c.rec, c.st, c.who, word, c.lie == true)
    if c.st.talk ~= nil then c.st.talk.told = how end
end
Word.markHook = nil
local function theirs(c, kind)
    local p = Places.known(c.rec, kind, c.min, c.body:getX(), c.body:getY())
    if p ~= nil and c.rec.home ~= nil and p.b == c.rec.home.b and not Party.kin(c.rec, c.who) then return nil end
    return p
end
Thread.facts["know.water"] = function(c) return theirs(c, "water") ~= nil end
Thread.facts["know.food"] = function(c) return theirs(c, "food") ~= nil end
Thread.facts["know.bed"] = function(c) return theirs(c, "bed") ~= nil end
local function way(kind) return function(c) local p = theirs(c, kind) return p ~= nil and getText(Thread.way(p.x - c.body:getX(), p.y - c.body:getY())) or nil end end
Thread.slots["waterway"] = way("water")
Thread.slots["foodway"] = way("food")
Thread.slots["bedway"] = way("bed")
Thread.effects["mark"] = function(c, word)
    local p = theirs(c, word)
    if p ~= nil and Word.markHook ~= nil then Word.markHook(word, p.x, p.y) end
end
Thread.effects["ask"] = function(c) Word.mark(c.rec, c.who, "asked") end
Thread.effects["refuse"] = function(c) Word.mark(c.rec, c.who, "no") end
Thread.effects["settle"] = function(c) local x = Word.of(c.rec, c.who, true) x.caught, x.hit, x.left, x.news = nil, nil, nil, nil end

function Word.describe(rec, who)
    local x = Word.of(rec, who)
    if x == nil then return nil end
    local out = {}
    if x.p ~= nil then out[#out + 1] = "you promised them " .. (x.p.k == "back" and "to come back" or x.p.k) .. ", due in " .. HN.round((x.p.due - Places.now()) / 60) .. " h" end
    if x.how ~= nil then out[#out + 1] = "your last promise: " .. x.how end
    if x.caught ~= nil then out[#out + 1] = "caught you in a lie about " .. x.caught.t end
    if x.news ~= nil then out[#out + 1] = "what you told them last was " .. x.news end
    if math.abs(x.bal or 0) >= Word.OWES then out[#out + 1] = x.bal > 0 and "owes you a good turn" or "you owe them a good turn" end
    if #out == 0 then return nil end
    return "Your word: " .. table.concat(out, "; ")
end

return Word
