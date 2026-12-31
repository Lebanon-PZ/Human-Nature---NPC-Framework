local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Sense = require "HumanNature/HN_Sense"
local Grudge = require "HumanNature/HN_Grudge"
require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Chat = require "HumanNature/HN_Chat"
local Air = require "HumanNature/HN_Air"

local Fame = {}
HN.Fame = Fame

Fame.ON = true
Fame.SAME = 10
Fame.NEED = { butcher = 2, brute = 5, thief = 4, liar = 3, guardian = 3, angel = 5 }
Fame.WORTH = { butcher = -14, brute = -7, thief = -8, liar = -6, guardian = 9, angel = 8 }
Fame.FADE = 30 * 1440
Fame.HARM = 9
Fame.NEAR = 9
Fame.sortHook = nil

local function clear(t) return string.lower(tostring(t or "")) end
local function has(s, w) return string.find(s, w, 1, true) ~= nil end

function Fame.bad(harm, how)
    if how == nil or how.k == "told" then return nil end
    local w = clear(how.what)
    if Fame.sortHook ~= nil then local s = HN.tryOnce("fame.sort", Fame.sortHook, w, how.k) if s ~= nil then return s end end
    if string.sub(w, 1, 8) == "killing " then return "butcher" end
    if has(w, "from their home") or has(w, "robbing") or has(w, "to rob") then return "thief" end
    if has(w, "a promise you") or has(w, "a lie you") then return "liar" end
    if has(w, "calling them out") or has(w, "what you said") or has(w, "insult") or has(w, "swap") or has(w, "ill of them") or has(w, "after nothing") then return nil end
    if harm >= Fame.HARM then return "brute" end
    return nil
end
Fame.GOOD = { saved = "guardian", treated = "angel", gift = "angel" }

local function book()
    local f = Store.houses("fame")
    f.deeds = f.deeds or {}
    return f
end
function Fame.name() return Store.ready() and book().name or nil end
function Fame.words(s, t) return getText("IGUI_HNT_fame_" .. s, t) end

function Fame.learn(rec, own, by)
    local n = Fame.name()
    if n == nil or rec == nil then return false end
    local f = rec.fame
    if f ~= nil and f.s == n.s then f.own = f.own or own return false end
    rec.fame = { s = n.s, t = n.t, at = Places.now(), own = own or f ~= nil and f.own or nil, by = by }
    return true
end

function Fame.deed(rec, sort, what)
    if not Fame.ON or not Store.ready() then return end
    local f, now = book(), Places.now()
    local d = f.deeds[sort]
    if d == nil then
        d = { n = 0, at = -100000, w = {}, t = {} }
        f.deeds[sort] = d
    end
    d.w[rec.id] = true
    if now - d.at > Fame.SAME or sort == "butcher" and what ~= d.what then
        d.what = what
        d.n = d.n + 1
        local p = getSpecificPlayer(0)
        local x, y = rec.x, rec.y
        if p ~= nil then x, y = p:getX(), p:getY() end
        if x ~= nil then
            local t = Air.town(x, y)[1]
            d.t[t] = (d.t[t] or 0) + 1
        end
    end
    d.at = now
    local n = f.name
    if n ~= nil and n.s == sort then
        n.n = d.n
        return Fame.learn(rec, true)
    end
    if d.n < (Fame.NEED[sort] or 3) or n ~= nil and d.n <= n.n then return end
    local town, most = nil, 0
    for t, c in pairs(d.t) do if c > most or c == most and (town == nil or t < town) then town, most = t, c end end
    f.name = { s = sort, t = town or Air.TOWNS[1][1], n = d.n, at = now }
    for id in pairs(d.w) do Fame.learn(Store.get(id), true) end
    HN.log("they have a name for you: " .. Fame.words(sort, f.name.t))
end

local function isYou(who) return who ~= nil and Party.isYou(who) end
local add = Grudge.add
Grudge.add = function(rec, who, harm, now, how)
    local v = add(rec, who, harm, now, how)
    if isYou(who) and rec.id ~= nil and Store.get(rec.id) == rec then
        local s = Fame.bad(harm, how)
        if s ~= nil then HN.tryOnce("fame.deed", Fame.deed, rec, s, how.what) end
    end
    return v
end
local deed = Grudge.deed
Grudge.deed = function(rec, who, kind, now, more)
    local a, b = deed(rec, who, kind, now, more)
    if Fame.GOOD[kind] ~= nil and (a or 0) > 0 and isYou(who) and rec.id ~= nil and Store.get(rec.id) == rec then HN.tryOnce("fame.deed", Fame.deed, rec, Fame.GOOD[kind]) end
    return a, b
end

function Fame.worth(rec, now)
    local f = rec.fame
    if f == nil or f.own then return 0 end
    return (Fame.WORTH[f.s] or 0) * math.max(0, 1 - ((now or Places.now()) - f.at) / Fame.FADE)
end
local more = Bond.more
Bond.more = function(rec, who, now)
    local v = more ~= nil and more(rec, who, now) or 0
    if rec.fame ~= nil and isYou(who) then v = v + Fame.worth(rec, now) end
    return v
end

local function good(s) return (Fame.WORTH[s] or 0) > 0 end
local function news(from, to)
    local f, n = from.fame, Fame.name()
    return f ~= nil and n ~= nil and f.s == n.s and (to.fame == nil or to.fame.s ~= f.s)
end
local function told(from, to)
    if not Fame.learn(to, nil, from.id) then return false end
    HN.log(Store.fullName(to) .. " hears of " .. Fame.words(to.fame.s, to.fame.t) .. " from " .. Store.fullName(from))
    return true
end

Chat.topics[#Chat.topics + 1] = { name = "fame", find = function(p)
    if not Fame.ON or not news(p.ra, p.rb) then return nil end
    return 30, p.ra.fame
end, words = function(_, f) return good(f.s) and "famegood" or "famebad" end,
slots = function(_, f) return { fame = Fame.words(f.s, f.t) } end, news = function(p) return told(p.ra, p.rb) end }

Air.topics[#Air.topics + 1] = { name = "fame", key = function(f) return good(f.s) and "air.famegood" or "air.famebad" end, find = function(rec, who)
    if not Fame.ON or rec.fame == nil or Fame.name() == nil or rec.fame.s ~= Fame.name().s then return nil end
    return 19, { name = rec.fame.s .. rec.fame.t, s = rec.fame.s, t = rec.fame.t }
end, slots = function(_, f) return { fame = Fame.words(f.s, f.t) } end, tell = function(o, _, rec) return news(rec, o) and told(rec, o) end }

local tell = Party.tell
Party.tell = function(from, to, st, tost, nowMin)
    local n = tell(from, to, st, tost, nowMin)
    if from.fame ~= nil and news(from, to) and Bond.trust(from, to.id) >= 0 then told(from, to) n = (n or 0) + 1 end
    return n
end

local sees = Sense.onSee
Sense.onSee = function(rec, player, d2, st, now)
    local r = sees ~= nil and sees(rec, player, d2, st, now) or nil
    local f = rec.fame
    if f ~= nil and not f.said and d2 <= Fame.NEAR * Fame.NEAR then HN.tryOnce("fame.meet", Fame.meet, rec, st) end
    return r
end
function Fame.meet(rec, st)
    local f, body = rec.fame, HN.RT.bodies[rec.id]
    if body == nil or st == nil or st.asleep or st.talk ~= nil or st.chat ~= nil or Goals.urgent(st) or HN.Stance.quiet() then return false end
    f.said = true
    if Party.kin(rec, Grudge.key(getSpecificPlayer(0))) and f.own then return false end
    local key, args = Thread.wording({ rec = rec, known = { ["{fame"] = Fame.words(f.s, f.t) } }, good(f.s) and "fame.good" or "fame.bad", Talk.manner(rec, st))
    if key == nil then return false end
    Talk.say(rec.id, body, key, args)
    HN.log(Store.fullName(rec) .. " knows you: " .. Fame.words(f.s, f.t))
    return true
end

Thread.slots["fame"] = function(c) local f = c.rec.fame return f ~= nil and Fame.words(f.s, f.t) or nil end
Thread.facts["heard.of.you"] = function(c) return c.rec.fame ~= nil end
Thread.facts["heard.good"] = function(c) return c.rec.fame ~= nil and good(c.rec.fame.s) end
Thread.facts["you.famous"] = function(c) return Fame.name() ~= nil end

function Fame.describe(rec)
    if rec.fame == nil then return nil end
    return "Has " .. (rec.fame.own and "seen why they call you " or "heard of you as ") .. Fame.words(rec.fame.s, rec.fame.t)
end

return Fame
