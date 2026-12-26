-- HN_Heard.lua (people-plan.md 3): "Heard any news?" gets a true answer.
--
-- What they say is what they have (HN_News: a piece they saw, were told, or heard on the radio), never a
-- list of what is so. The piece most worth telling first; what is private (who is hurt, who lives where,
-- where there is food) only to somebody they trust. In the words the radio uses (writing/radio.txt,
-- Air.NEWS), bent a little by the teller as ever (News.bend, on a copy). Ask how they know, and they say:
-- saw it, somebody told them, the radio. It can be old, and it can be wrong.
-- Each piece is told to you once, on the radio or face to face (rec.airTold). Where it was goes on your
-- map as they said it, not as it is.
--
-- YOU can tell them, of what you have seen yourself (HN_Missed, "youknow"): that somebody they know is
-- dead; that somebody they gave up for dead is alive. And when you have been where they sent you: whether
-- it was so. If it was not, they stop telling it, and hold it against whoever told them.
--   Store "youheard" [your key] = { { id = who told you, o, k, x, y = as they said it, at, been = true
--   once you were there }, ... }, Heard.MOST at most.
--
-- All numbers are Joe's to change. Call rate: on a click. "heard.been" every 5 game seconds: one compare
-- while nobody told you of a place, else a distance for each (Heard.MOST at most).
-- Game calls: none of its own.

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Party = require "HumanNature/HN_Party"
local Chat = require "HumanNature/HN_Chat"
local Word = require "HumanNature/HN_Word"
local Folk = require "HumanNature/HN_Folk"
local Mood = require "HumanNature/HN_Mood"
local Air = require "HumanNature/HN_Air"
local Missed = require "HumanNature/HN_Missed"
-- (HN_News is asked by HN.Name: it loads after this)

local Heard = {}
HN.Heard = Heard

Heard.ON = true
Heard.TELL = 4                -- pieces in one talk
Heard.MOST = 16               -- places you were told of, kept
Heard.BEEN = 28               -- tiles: you have been there
Heard.LONG = 10 * 1440        -- so long it can be brought up
Heard.PRIVATE = { lives = true, hurt = true, food = true }
Heard.MARK = { dead = "other", thick = "dead", food = "food", seen = "other", lives = "other", hurt = "other" }
Heard.CHECK = { thick = true, food = true, bare = true } -- (what can be found otherwise by going there)
Heard.last = nil              -- for tests: { id, what, o }

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function did(rec, what, o, text)
    Heard.last = { id = rec.id, what = what, o = o }
    HN.log(name(rec) .. " " .. text)
end
local function key(who, o) return who .. ">news>" .. tostring(o) end -- (the radio's own: HN_Air)

-- What they would tell this one now, best first: copies, bent as they tell them.
function Heard.pieces(rec, who)
    local News = HN.News
    if not Heard.ON or News == nil or rec.news == nil then return {} end
    if Bond.trust(rec, who) < 0 and not Party.kin(rec, who) then return {} end
    local open = Party.kin(rec, who) or Bond.trust(rec, who) >= Chat.TRUTH
    local told = rec.airTold or {}
    local you = Missed.book(who)
    -- (of whom you know as much yourself: somebody of yours, or here before you, or seen by you since)
    local function stale(p)
        if p.k == "dead" then return you.dead[p.who] ~= nil end
        if p.who == nil or p.k ~= "seen" and p.k ~= "lives" and p.k ~= "hurt" then return false end
        local o = Store.get(p.who)
        return HN.RT.bodies[p.who] ~= nil or o ~= nil and Party.kin(o, who) or you.saw[p.who] ~= nil and you.saw[p.who].at >= (p.at or 0)
    end
    local top = News.top(rec, Heard.TELL, nil, function(p)
        return Air.NEWS[p.k] == nil or p.who == who or p.who == rec.id or p.by == who or told[key(who, p.o)] ~= nil or Heard.PRIVATE[p.k] and not open or stale(p)
            or p.wn == nil and (p.k == "dead" or p.k == "seen" or p.k == "lives" or p.k == "left" or p.k == "hurt" or p.k == "fight")
    end)
    local out = {}
    for i = 1, #top do
        local p = {}
        for k, v in pairs(top[i]) do p[k] = v end
        News.bend(p, rec)
        out[i] = p
    end
    return out
end

-- The piece in hand in this talk: the first, and the next each time you ask on.
local function now1(c)
    local t = c.st.talk
    if t == nil then return nil end
    if t.heard == nil then t.heard = { l = Heard.pieces(c.rec, c.who), i = 1 } end
    return t.heard.l[t.heard.i], t.heard
end
Heard.current = now1
-- (as it is asked whether it is of this kind, the names and the place it is told with are put in)
local function kind(k)
    return function(c)
        local p = now1(c)
        if p == nil or p.k ~= k then return false end
        c.known["{gone"], c.known["{other"] = p.wn, p.wn
        c.known["{name"], c.known["{spot"] = p.on or getText("IGUI_HNT_airsomebody"), Air.spot(p.x, p.y)
        return true
    end
end
Thread.facts["heard.dead"] = kind("dead")
Thread.facts["heard.thick"] = kind("thick")
Thread.facts["heard.food"] = kind("food")
Thread.facts["heard.bare"] = kind("bare")
Thread.facts["heard.seen"] = kind("seen")
Thread.facts["heard.lives"] = kind("lives")
Thread.facts["heard.left"] = kind("left")
Thread.facts["heard.hurt"] = kind("hurt")
Thread.facts["heard.fight"] = kind("fight")
Thread.facts["heard.any"] = function(c) return now1(c) ~= nil end
Thread.facts["heard.more"] = function(c) local p, h = now1(c) return p ~= nil and h.l[h.i + 1] ~= nil end
Thread.facts["heard.done"] = function(c) -- (they have told you all they had)
    if now1(c) ~= nil or c.rec.airTold == nil then return false end
    for k in pairs(c.rec.airTold) do if string.find(k, c.who .. ">news>", 1, true) == 1 then return true end end
    return false
end
-- how they know
Thread.facts["heard.saw"] = function(c) local p = now1(c) return p ~= nil and p.by == nil end
Thread.facts["heard.air"] = function(c) local p = now1(c) return p ~= nil and p.by == "radio" end
Thread.facts["heard.by"] = function(c) local p = now1(c) return p ~= nil and p.by ~= nil and Store.get(p.by) ~= nil and (p.hops or 0) <= 2 end
Thread.slots["heardby"] = function(c) local p = now1(c) local o = p ~= nil and p.by ~= nil and Store.get(p.by) or nil return o ~= nil and tostring(o.first) or nil end
function Heard.ago(mins) return mins < 180 and 1 or mins < 1080 and 2 or mins < 2 * 1440 and 3 or mins < 5 * 1440 and 4 or 5 end
Thread.slots["heardago"] = function(c)
    local p = now1(c)
    return p ~= nil and getText("IGUI_HNT_heardago_" .. Heard.ago(math.max(0, Places.now() - (p.at or 0)))) or nil
end

-- It has been told: not again; on your map; and kept, to be asked about.
function Heard.told(rec, who, p)
    rec.airTold = rec.airTold or {}
    local n = 0
    for _ in pairs(rec.airTold) do n = n + 1 end
    if n > 60 then rec.airTold = {} end
    rec.airTold[key(who, p.o)] = Places.now()
    if Heard.MARK[p.k] ~= nil then Air.mark(Heard.MARK[p.k], p.x, p.y) end
    local pl = getSpecificPlayer(0)
    if Heard.CHECK[p.k] and pl ~= nil and HN.dist2(pl:getX(), pl:getY(), p.x, p.y) > (Heard.BEEN * 1.5) ^ 2 then -- (not of where you stand)
        local b = Store.houses("youheard")
        b[who] = b[who] or {}
        Store.recount("youheard")
        local l = b[who]
        l[#l + 1] = { id = rec.id, o = p.o, k = p.k, x = p.x, y = p.y, at = Places.now() }
        while #l > Heard.MOST do table.remove(l, 1) end
    end
    did(rec, "tells", p.o, "tells you: " .. HN.News.read(p, rec.x, rec.y).text)
end

---------------------------------------------------------------------------
-- What you can tell them
---------------------------------------------------------------------------

-- Somebody you know to be dead (alive = false), or have seen alive, of whom they think otherwise.
function Heard.yours(rec, who, alive)
    local b = Missed.book(who)
    local best, bid = nil, nil
    for id, s in pairs(alive and b.saw or b.dead) do
        local cares = rec.with ~= nil and rec.with[id] ~= nil or rec.gr ~= nil and rec.gr[id] ~= nil or Meet.met(rec, id) ~= nil
        if id ~= rec.id and (best == nil or s.at > best.at or s.at == best.at and id < bid) then
            if alive then
                local g = nil
                for i = 1, #(rec.gone or {}) do if rec.gone[i].id == id then g = rec.gone[i] end end
                if g ~= nil and s.at > g.at - 1440 and b.dead[id] == nil and Store.get(id) ~= nil then best, bid = s, id end
            elseif cares and not Missed.knows(rec, id, s.n) then best, bid = s, id end
        end
    end
    return bid, best
end
local function yours(c, k)
    local t = c.st.talk
    if t ~= nil and t["mine" .. k] ~= nil then return t["mine" .. k] end
    local id, s = Heard.yours(c.rec, c.who, k == "alive")
    if id == nil then return nil end
    local n = s.n
    if n == nil then local o = Store.get(id) n = o ~= nil and name(o) or nil end
    local m = { id = id, s = s, n = n }
    if t ~= nil then t["mine" .. k] = m end
    return m
end
-- (whom they ask about themselves is their own conversation: missed.ask)
Thread.facts["heard.youdead"] = function(c)
    if Thread.fact(c, "misses.one") then return false end
    return yours(c, "dead") ~= nil
end
Thread.facts["heard.youalive"] = function(c) return yours(c, "alive") ~= nil end
Thread.facts["heard.close"] = function(c) local m = yours(c, "dead") return m ~= nil and (m.close == true or Missed.close(c.rec, m.id, nil)) end
Thread.facts["heard.doubt"] = function(c)
    local how = c.st.talk ~= nil and c.st.talk.heardHow or nil
    if how == nil then return not Word.believes(c.rec, c.who) end
    return how == "doubt"
end
Thread.slots["yourdead"] = function(c) local m = yours(c, "dead") return m ~= nil and m.n or nil end
Thread.slots["youralive"] = function(c) local m = yours(c, "alive") return m ~= nil and m.n or nil end

-- You say that somebody lives whom they had given up. Believed: they hope, and wait again.
function Heard.hope(rec, who, id, n, s)
    if not Word.believes(rec, who) then return "doubt" end
    local g = nil
    for i = #(rec.gone or {}), 1, -1 do if rec.gone[i].id == id then g = table.remove(rec.gone, i) end end
    if g == nil then return "knew" end
    if #rec.gone == 0 then rec.gone = nil end
    if rec.grief ~= nil and rec.grief.who == g.name then rec.grief = nil end
    if HN.News ~= nil then
        HN.News.alive(rec, id)
        HN.News.hear(rec, { o = "you:" .. id .. ":" .. floor(s.at), k = "seen", x = s.x, y = s.y, at = s.at, who = id, wn = g.name, sure = 1 }, who)
    end
    if g.close then
        rec.with = rec.with or {}
        rec.with[id] = { n = g.name, f = string.match(g.name, "^%S+") or g.name, at = s.at, x = s.x, y = s.y, nb = 0, away = true, left = true }
    end
    Bond.deed(rec, who, "news", "you", nil, nil, { v = 9, words = "told them that somebody they mourned is alive" })
    did(rec, "hope", id, "hears from you that " .. g.name .. " is alive")
    return "told"
end

---------------------------------------------------------------------------
-- Was it so?
---------------------------------------------------------------------------

-- The "heard.been" job.
function Heard.been()
    if not Heard.ON or not Store.ready() or Store.houseCount("youheard") == 0 then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    local l = Store.houses("youheard")[Grudge.key(p)]
    if l == nil then return end
    local x, y = p:getX(), p:getY()
    for i = 1, #l do if not l[i].been and HN.dist2(x, y, l[i].x, l[i].y) <= Heard.BEEN * Heard.BEEN then l[i].been = true end end
end
-- Something they told you, and you have been there since.
function Heard.which(rec, who)
    local l = Store.houses("youheard")[who]
    for i = #(l or {}), 1, -1 do
        if l[i].id == rec.id and l[i].been and Places.now() - l[i].at < Heard.LONG then return l[i], i end
    end
    return nil
end
local function which(c)
    local t = c.st.talk
    if t ~= nil and t.which ~= nil then return t.which end
    local e = Heard.which(c.rec, c.who)
    if t ~= nil then t.which = e end
    return e
end
Thread.facts["heard.been"] = function(c) return which(c) ~= nil end
Thread.slots["wasspot"] = function(c) local e = which(c) return e ~= nil and Air.spot(e.x, e.y) or nil end
function Heard.proved(rec, who, e, ok)
    local l = Store.houses("youheard")[who] or {}
    for i = #l, 1, -1 do if l[i] == e then table.remove(l, i) end end
    for i = 1, #(rec.news or {}) do
        local p = rec.news[i]
        if p.o == e.o then
            if ok then p.sure, p.at = 1, Places.now() elseif HN.News ~= nil then HN.News.wrong(rec, p) end
            break
        end
    end
    did(rec, ok and "right" or "wrong", e.o, "hears from you that it was " .. (ok and "" or "not ") .. "so")
end

Thread.effects["heard"] = function(c, word)
    local rec, who, t = c.rec, c.who, c.st.talk
    if word == "told" then
        local p, h = now1(c)
        if p ~= nil and h.done ~= h.i then
            h.done = h.i
            Heard.told(rec, who, p)
        end
    elseif word == "next" then
        local _, h = now1(c)
        if h ~= nil then h.i = h.i + 1 end
    elseif word == "dead" then
        local m = yours(c, "dead")
        if m == nil then return end
        m.close = Missed.close(rec, m.id, nil)
        local w = rec.with ~= nil and rec.with[m.id] or { n = m.n, x = m.s.x, y = m.s.y }
        if t ~= nil then t.heardHow = Missed.tellDead(rec, who, m.id, w, false) end
        if t == nil or t.heardHow ~= "doubt" then
            if m.close then Mood.strain(rec, 25) end
            Bond.deed(rec, who, "news", "you")
        end
    elseif word == "alive" then
        local m = yours(c, "alive")
        if m ~= nil and t ~= nil then t.heardHow = Heard.hope(rec, who, m.id, m.n, m.s) end
    elseif word == "right" or word == "wrong" then
        local e = which(c)
        if e ~= nil then Heard.proved(rec, who, e, word == "right") end
        if word == "right" then Bond.deed(rec, who, "word", "you") end
    end
end

HN.Sched:add({ name = "heard.been", every = 5000, clock = "game", perNpc = false, fn = Heard.been, minRealMs = 500, why = "have you been where somebody sent you? one compare while nobody did" })

return Heard
