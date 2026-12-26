-- HN_Missed.lua (people-plan.md 1): somebody who does not come home is missed.
--
-- WHOM. Those they live or travel with, and close friends. Once a game hour together, they keep when
-- and where they last had each other near, and where that one said they were off to:
--   rec.with[id] = { n = name, f = first name, at, x, y = when and where; tx, ty, why, back = where to,
--     what for, and when they meant to be home; hx, hy = where they themselves were then; gp = on the
--     road together; wth = whom that one went off with (your key or an id: nobody counts the hours then),
--     mine = it is they themselves who went away; fr = a friend from elsewhere; nb = times they were away
--     and came home; lv = 0 not worried, 1 asks about them, 2 would go and look; v = how worried;
--     left = went off for good, bitten (HN_Bitten); tries, lx, ly = looked for them so often, there last; day, asked = who was asked, on which day }
-- HOW WORRIED (Missed.worry): hours late, counted for more by the careful, the loyal and the fond; for a
-- night gone by; for the dead being thick where they went. For less when that one is often off. There is
-- no fixed hour: the line is blurred (HN_Grey) and differs from person to person.
--   1 asks    at home and of whoever they meet (HN_Chat "missing"), and you (writing/people.txt,
--             thread missed.ask, by themselves: HN_WalkUp). Somebody who saw them, or knows, says so
--   2 looks   goes where that one went (HN_Travel, why "look"), when that is worth more to them than
--             what holds them. Not when they live or travel with you: then it is yours to say
--   sure      they see the body, are told by somebody they believe, or that one comes home. Or they
--             stop waiting, each in their own time (Missed.waits), and mourn them as lost
-- It is never read from the list of who is alive: not here is all they know. (Whoever has a radio and
-- whose dead have one too goes on calling instead: HN_Air, rec.missing. One of the two, never both.)
--
-- KNOWN BY FACE. Store "fallen", a list: { id, n, f, x, y, z, at, skin, hh, t = who knew the name, seen
-- = who has stood there } for each of ours who dies with a body, or whose body HN_Trace makes. Somebody
-- who knew them, near and with nothing between, knows from then on. Those who were close go over and
-- stand there a moment (the goal "farewell"). Gone from the list when the body is gone (buried, moved,
-- got up) or after Missed.LONG days. What happens to the body is HN_Bury's.
--
-- YOU. You can tell them: you will keep your eyes open, you saw them (only when you did), they are dead
-- (true or not: found out when that one walks in), you don't know. What you know of yourself: Store
-- "youknow" [your key] = { saw = { [id] = { x, y, at } }, dead = { [id] = { n, x, y, at } } }.
--
-- Hooks: Missed.moreHook, fn(rec, w, worry) -> worry. All numbers are Joe's to change.
--
-- Call rate: Missed.hour, once a game hour each (queued by HN_Sched): the few they live or travel with,
-- a distance each, and a dozen sums for each who is away. "missed.faces" every 3 game seconds, once for
-- all: with nobody of ours lying dead near, a distance for each body near you; else a distance for each
-- pair of the two, and the squares round the dead one looked at only when somebody is near. Chat and
-- talk: when they talk.
--
-- Game calls (javap, 42.23): IsoGridSquare.getDeadBodys, isCanSee(int); IsoDeadBody.getHumanVisual,
-- getModData; HumanVisual.getSkinTexture; LosUtil.lineClear (by HN_Know.clear's rule).

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grey = require "HumanNature/HN_Grey"
local Dice = require "HumanNature/HN_Dice"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Word = require "HumanNature/HN_Word"
local Chat = require "HumanNature/HN_Chat"
local Mood = require "HumanNature/HN_Mood"
local Folk = require "HumanNature/HN_Folk"
local Radio = require "HumanNature/HN_Radio"
local Air = require "HumanNature/HN_Air"
-- (HN_News, HN_Travel, HN_Trace, HN_FarFolk are asked by HN.Name: they load after this)

local Missed = {}
HN.Missed = Missed

local DAY = 1440
Missed.ON = true
Missed.NEAR = 20              -- tiles: this near they have each other
Missed.MOST = 12              -- people kept in mind
Missed.GRACE = 180            -- game minutes late that nobody thinks about
Missed.WITH = 12 * DAY         -- gone off with somebody they know, or told to wait somewhere: so long
Missed.NEAREST = 25           -- tiles: no looking round where they are themselves
Missed.FRIEND = 4 * DAY       -- a friend who lives elsewhere: so long before anybody wonders
Missed.NIGHT, Missed.NIGHTS = 8, 2 -- worry for each night gone by, for so many
Missed.THICK = 4              -- ... the dead thick where they went: each step of it
Missed.OFTEN = 0.15           -- ... less for those who are often off, and come home: by the root of how often
Missed.ASK, Missed.LOOK = 8, 22 -- worry from which they ask, and would go (about hours late)
Missed.GREY = 3
Missed.PUSH = 20              -- to go and look: this and the worry, against what holds them (Travel.hold)
Missed.FOND = 30              -- ... and what they feel for them, at most
Missed.TRIES = 3              -- they go and look so often
Missed.SEARCH = 80            -- tiles: how far round the place they look; the nearer, the likelier found
Missed.WAIT = 6 * DAY         -- they stop waiting after about so long ...
Missed.TRIED = DAY            -- ... sooner for each time they looked
Missed.FACE = 7               -- tiles: a face is known
Missed.LIST, Missed.LONG = 60, 20 -- the dead kept, and for how many days
Missed.STAND_MS = 11000       -- how long they stand there
Missed.SCORE = 58             -- to go over: before everything but thirst, hunger and fright
Missed.GRIEF, Missed.SHOCK = 45, 15 -- strain at the sight: of somebody close, of somebody they knew
Missed.EVERY = 3000
Missed.YOU_R = 25             -- tiles: you have seen somebody
Missed.moreHook = nil
Missed.last = nil             -- for tests: { id, what, who }
Missed.count = { asked = 0, looked = 0, found = 0, faces = 0, home = 0, lost = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function did(rec, what, who, text)
    Missed.last = { id = rec.id, what = what, who = who }
    HN.log(name(rec) .. " " .. text)
end

-- They say one of these, with their body here. things: { slot = text }. In a talk: nothing over their head.
function Missed.say(rec, thought, things)
    local body, st = HN.RT.bodies[rec.id], HN.RT.walk[rec.id]
    if body == nil or st == nil or st.talk ~= nil or st.asleep then return false end
    local known = {}
    for k, v in pairs(things or {}) do known["{" .. k] = v end
    local key, args = Thread.wording({ rec = rec, st = st, body = body, known = known }, thought, Talk.manner(rec, st))
    if key == nil then return false end
    Talk.say(rec.id, body, key, args)
    return true
end

---------------------------------------------------------------------------
-- Whom they have, and what they know
---------------------------------------------------------------------------

-- Everybody they live or travel with: { id = true }. (Not you: you are not kept here.)
function Missed.kin(rec)
    local out = {}
    local function all(l) for i = 1, l ~= nil and #l or 0 do if l[i] ~= rec.id then out[l[i]] = true end end end
    if rec.hh ~= nil then all(House.members(rec.hh)) end
    all(Party.of(rec.id))
    local p = rec.party
    if p ~= nil and p.lost == nil then
        if Store.get(p.w) ~= nil then out[p.w] = true end
        all(Party.of(p.w))
    end
    return out
end
-- Do they know that this one is dead? (or have stopped waiting)
function Missed.knows(rec, id, n)
    for i = 1, rec.gone ~= nil and #rec.gone or 0 do
        local g = rec.gone[i]
        if g.id == id or g.id == nil and n ~= nil and g.name == n then return true end
    end
    for i = 1, rec.news ~= nil and #rec.news or 0 do
        local p = rec.news[i]
        if p.k == "dead" and p.who == id and not p.f then return true end
    end
    return false
end
-- Did this one matter to them, or is it only a face?
function Missed.close(rec, id, hh)
    local w = rec.with ~= nil and rec.with[id] or nil
    return w ~= nil or hh ~= nil and hh == rec.hh or Party.kin(rec, id) or Bond.trust(rec, id) >= Folk.FRIEND and Grudge.goodLevel(rec, id) > 0
end
local function near(a, b) return a.x ~= nil and b.x ~= nil and HN.dist2(a.x, a.y, b.x, b.y) <= Missed.NEAR * Missed.NEAR end

-- Where o said they were off to: x, y, what for, and when they mean to be back. Asked only by those they
-- set out from, in that hour.
local FOR = { thirst = "water", water = "water", hunger = "food", food = "food", supplies = "supplies", stock = "supplies", drink = "water", eat = "food", find = "somebody", look = "somebody" }
function Missed.off(o, now)
    local tv, p, c = o.tv, o.pp, o.come
    if tv ~= nil and tv.x ~= nil then
        local pace = HN.Travel ~= nil and HN.Travel.perMinute() * HN.Travel.SHARE or 2.5
        local stay = tv.why == "food" and HN.Travel ~= nil and HN.Travel.STAY[2] or 240
        return tv.x, tv.y, FOR[tv.why], tv.back and now + 2 * sqrt(HN.dist2(o.x, o.y, tv.x, tv.y)) / pace * 1.7 + stay + 600 or nil -- (nobody walks at night: they name a day)
    end
    if c ~= nil then return c.x, c.y, "somebody", now + 2 * HN.Come.minutes(o, c.x, c.y) + 120 end
    if p ~= nil then return p.x, p.y, FOR[p.k], p.til end
    local st = HN.RT.bodies[o.id] ~= nil and HN.RT.walk[o.id] or nil
    local g = st ~= nil and st.goal or nil
    if g ~= nil and g.tx ~= nil then return g.tx, g.ty, FOR[g.name], nil end
    return nil
end

-- An hour with each other.
function Missed.together(rec, o, now, friend)
    local l = rec.with
    if l == nil then l = {} rec.with = l end
    local w = l[o.id]
    if w == nil then
        local n, old, oldK = 0, nil, nil
        for k, e in pairs(l) do
            n = n + 1
            if (e.lv or 0) == 0 and (old == nil or e.at < old) then old, oldK = e.at, k end
        end
        if n >= Missed.MOST then
            if oldK == nil then return nil end
            l[oldK] = nil
        end
        w = { nb = 0 }
        l[o.id] = w
    elseif w.away then
        w.nb = (w.nb or 0) + 1
        if (w.lv or 0) >= 1 then Missed.home(rec, o, w) end
    end
    if Missed.knows(rec, o.id, nil) then Missed.alive(rec, o.id) end
    w.n, w.f, w.at, w.x, w.y, w.fr = name(o), tostring(o.first), now, rec.x, rec.y, friend or nil
    w.hx, w.hy, w.gp, w.wth, w.mine, w.left = rec.x, rec.y, Party.with(rec, o.id) or nil, nil, nil, nil
    w.away, w.tx, w.ty, w.why, w.back, w.lv, w.v, w.tries, w.lx, w.ly, w.asked, w.day = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    return w
end

-- They are back.
function Missed.home(rec, o, w)
    Missed.count.home = Missed.count.home + 1
    Grudge.deed(rec, o.id, "time")
    if rec.mood ~= nil then rec.mood.st = max(0, rec.mood.st - 20) end
    did(rec, "home", o.id, "is glad to see " .. name(o) .. " again: they had been worried")
    Missed.say(rec, "missed.back", { missing = w.f })
end
-- Somebody they took for dead stands before them.
function Missed.alive(rec, id)
    local n, o = nil, Store.get(id)
    if o == nil then return false end
    for i = #(rec.gone or {}), 1, -1 do
        local g = rec.gone[i]
        if g.id == id or g.id == nil and g.name == name(o) then
            n = g.name
            table.remove(rec.gone, i)
        end
    end
    if rec.gone ~= nil and #rec.gone == 0 then rec.gone = nil end
    local lie = rec.wrong ~= nil and rec.wrong[id] or nil
    if rec.wrong ~= nil then rec.wrong[id] = nil end
    if HN.News ~= nil then HN.News.alive(rec, id) end -- (whoever told them so is believed a little less)
    if n == nil then return false end
    if rec.grief ~= nil and rec.grief.who == n then rec.grief = nil end
    did(rec, "alive", id, "sees " .. n .. " alive, whom they had given up for dead")
    Missed.say(rec, "missed.alive", { missing = tostring(o.first) })
    if lie ~= nil then Word.caught(rec, lie, "dead") end -- (it was you who said so)
    return true
end

---------------------------------------------------------------------------
-- How worried
---------------------------------------------------------------------------

-- From when on somebody is late.
function Missed.due(w) return max(w.back or 0, w.at) + (w.wth ~= nil and Missed.WITH or w.fr and Missed.FRIEND or Missed.GRACE) end
function Missed.worry(rec, id, w, now)
    if w.mine then return 0 end
    local due = Missed.due(w)
    if now <= due then return 0 end
    local v = (now - due) / 60 * (0.6 + pe(rec, "caution") / 250 + pe(rec, "loyalty") / 250 + min(0.6, Bond.love(rec, id) / 50))
    v = v + Missed.NIGHT * min(Missed.NIGHTS, floor((now - 300) / DAY) - floor((due - 300) / DAY)) -- (nights end at five)
    local News = HN.News
    if News ~= nil then
        local p, b = News.best(rec, "thick", now, function(q) return HN.dist2(q.x, q.y, w.tx or w.x, w.ty or w.y) <= 6400 end)
        if p ~= nil then v = v + Missed.THICK * (p.n or 1) * b end
    end
    v = v / (1 + Missed.OFTEN * sqrt(w.nb or 0))
    if Missed.moreHook ~= nil then v = HN.tryOnce("missed.more", Missed.moreHook, rec, w, v) or v end
    return v
end
-- How long they go on hoping, in game minutes from when that one was due.
function Missed.waits(rec, id, w)
    return Missed.WAIT * (0.6 + pe(rec, "loyalty") / 125 + min(0.6, Bond.love(rec, id) / 50)) - Missed.TRIED * (w.tries or 0) + (w.fr and 2 * Missed.FRIEND or 0)
end

-- The one they are worried about most: id, entry; or nil. (On the radio about the same one: that way.)
function Missed.whom(rec)
    local best, bw = nil, nil
    for id, w in pairs(rec.with or {}) do
        if (w.lv or 0) >= 1 and not (rec.missing ~= nil and rec.missing.id == id) and (bw == nil or (w.v or 0) > (bw.v or 0) or w.v == bw.v and id < best) then best, bw = id, w end
    end
    return best, bw
end

-- They have word of them, from where and when. (Not home before the day they named: that holds still.)
function Missed.word(rec, w, x, y, at)
    w.at, w.x, w.y = at, x, y
    if w.back == nil or w.back <= Places.now() then w.tx, w.ty, w.back, w.why = nil, nil, nil, nil end
    w.lx, w.ly = nil, nil
    w.v = Missed.worry(rec, "", w, Places.now())
    if w.v < Missed.ASK then w.lv = 0 end
end

-- In reach of each other on the radio: they talk.
local function onAir(rec, o)
    if Air == nil or not Air.ON or rec.inv == nil or o.inv == nil then return false end
    local a, b = Radio.set(rec), Radio.set(o)
    return a ~= nil and b ~= nil and a.ch == b.ch and HN.dist2(rec.x, rec.y, o.x, o.y) <= min(a.r, b.r) ^ 2
end

local function review(rec, id, w, now, kin)
    if Missed.knows(rec, id, w.n) then rec.with[id] = nil return end
    if rec.missing ~= nil and rec.missing.id == id then return end
    local o = Store.get(id)
    if o ~= nil then
        -- (parted, as people do: nobody is late who does not live here any more)
        local lost = rec.party ~= nil and rec.party.lost ~= nil and rec.party.w == id or o.party ~= nil and o.party.lost ~= nil and o.party.w == rec.id
        if not kin and not lost and not w.fr and not w.left and (w.lv or 0) == 0 then rec.with[id] = nil return end
        if not w.away and now - w.at <= 100 then -- (they saw them off)
            if o.party ~= nil and o.party.lost == nil and o.party.w ~= rec.id then w.wth = o.party.w
            elseif w.gp and o.party == nil and HN.dist2(o.x, o.y, w.x, w.y) <= Missed.NEAR * Missed.NEAR then w.gp = nil -- (that one stayed behind)
            else w.tx, w.ty, w.why, w.back = Missed.off(o, now) end
        end
        if kin and onAir(rec, o) then w.at, w.back, w.lv, w.v = max(w.at, now - 60), nil, 0, 0 end
    end
    w.away = true
    -- Which of the two went away? Whoever did waits for nobody: not before they are back where they had
    -- each other, and find nobody there.
    if (w.lv or 0) == 0 and not w.gp and w.hx ~= nil then
        if HN.dist2(rec.x, rec.y, w.hx, w.hy) > Missed.NEAR * Missed.NEAR then w.mine, w.v = true, 0 return end
        if w.mine then w.mine, w.at = nil, max(w.at, now) end
    end
    -- Gone off with somebody: when that one is here again, and they are not, it is time to ask.
    if w.wth ~= nil then
        local a = Store.get(w.wth)
        if a == nil and Party.isYou(w.wth) then
            local p = getSpecificPlayer(0)
            if p ~= nil and Grudge.key(p) == w.wth then a = { x = p:getX(), y = p:getY() } end
        end
        if a ~= nil and near(rec, a) then w.wth, w.at = nil, now end
    end
    local News = HN.News
    if News ~= nil then
        local p = News.best(rec, "seen", now, function(q) return q.who == id and q.at > w.at end)
        if p ~= nil then Missed.word(rec, w, p.x, p.y, p.at) end
    end
    local st = HN.RT.walkState(rec.id)
    w.v = Missed.worry(rec, id, w, now)
    local was = w.lv or 0
    if was < 1 and Grey.over(rec, st, "missed.ask", w.v - Missed.ASK, Missed.GREY, HN.now()) then
        w.lv = 1
        did(rec, "worried", id, "is worried: " .. w.n .. " should have been back")
    elseif was == 1 and Grey.over(rec, st, "missed.look", w.v - Missed.LOOK, Missed.GREY, HN.now()) then w.lv = 2 end
    if (w.lv or 0) >= 1 then Mood.strain(rec, min(8, 22 + w.v * 0.2 - (rec.mood ~= nil and rec.mood.st or 0) * 0.5)) end
    if now - Missed.due(w) > Missed.waits(rec, id, w) and rec.tv == nil then Missed.lose(rec, id, w) return end
    if w.lv == 2 and Missed.goes(rec, st, id, w, now) then Missed.go(rec, id, w, now) end
end

-- Nobody has come, and they stop waiting: a loss without a grave.
function Missed.lose(rec, id, w)
    Missed.count.lost = Missed.count.lost + 1
    rec.with[id] = nil
    rec.gone = rec.gone or {}
    rec.gone[#rec.gone + 1] = { id = id, name = w.n, at = Places.now(), close = true, lost = true }
    if #rec.gone > Folk.GONE_MOST then table.remove(rec.gone, 1) end
    HN.tryOnce("mood.grief", Mood.grief, rec, w.n)
    did(rec, "lost", id, "has stopped waiting for " .. w.n)
    Missed.say(rec, "missed.giveup", { missing = w.f })
end

-- Once a game hour each.
function Missed.hour(id)
    if not Missed.ON then return end
    local rec = Store.get(id)
    if rec == nil or rec.x == nil then return end
    local now, kin, met, st = Places.now(), Missed.kin(rec), {}, HN.RT.walk[id]
    -- (a journey whose route was still being worked out when you saved: again. HN_Travel does it for those far away)
    local tv = rec.tv
    if tv ~= nil and tv.st == "plan" and HN.RT.bodies[id] ~= nil and HN.Travel ~= nil and now - tv.at >= 10 then
        local off = tv.off
        HN.Travel.start(rec, tv.why, tv.x, tv.y, { who = tv.who, back = tv.back, o = tv.o }, now).off = off
    end
    for k in pairs(kin) do
        local o = Store.get(k)
        if o ~= nil and (near(rec, o) or st ~= nil and Meet.sees(st, k)) then met[k] = true Missed.together(rec, o, now) end
    end
    for k in pairs(rec.gr or {}) do
        local o = not kin[k] and Store.get(k) or nil
        if o ~= nil and near(rec, o) and (Bond.friend(rec, k) or rec.with ~= nil and rec.with[k] ~= nil) then met[k] = true Missed.together(rec, o, now, true) end
    end
    if rec.with == nil then return end
    local l = {} -- (the list changes on the way)
    for k in pairs(rec.with) do if not met[k] then l[#l + 1] = k end end
    table.sort(l)
    for i = 1, #l do
        local w = rec.with ~= nil and rec.with[l[i]] or nil
        if w ~= nil then review(rec, l[i], w, now, kin[l[i]] == true) end
    end
end

---------------------------------------------------------------------------
-- They go and look
---------------------------------------------------------------------------

-- Where would they look? Where that one went; else where they were last known to be. Never round the place
-- they are standing in, or their own home: they know that nobody is there.
function Missed.where(rec, w)
    local function good(x, y)
        if x == nil or HN.dist2(x, y, rec.x, rec.y) <= Missed.NEAREST * Missed.NEAREST then return false end
        if rec.home ~= nil and HN.dist2(x, y, rec.home.x, rec.home.y) <= Missed.NEAREST * Missed.NEAREST then return false end
        return w.lx == nil or HN.dist2(w.lx, w.ly, x, y) >= 100 -- (they have been there)
    end
    if good(w.tx, w.ty) then return w.tx, w.ty end
    if good(w.x, w.y) then return w.x, w.y end
    return nil
end
local function fit(rec)
    return rec.tv == nil and rec.pp == nil and rec.come == nil and rec.party == nil and not Needs.asleep(rec) and Health.overall(rec) >= 60
        and Needs.level(rec, "hunger") < 2 and Needs.level(rec, "thirst") < 2 and Needs.level(rec, "fatigue") < 2
end
function Missed.goes(rec, st, id, w, now)
    local Travel = HN.Travel
    if Travel == nil or not Travel.ON or not fit(rec) or not Travel.free(rec) or (w.tries or 0) >= Missed.TRIES or Missed.where(rec, w) == nil then return false end
    local h = HN.hourOfDay()
    if h < 6 or h >= 16 or rec.tvNo ~= nil and now < rec.tvNo then return false end
    for k in pairs(Missed.kin(rec)) do -- (one of the house is out looking already)
        local o = Store.get(k)
        if o ~= nil and o.tv ~= nil and o.tv.why == "look" and o.tv.who == id then return false end
    end
    local push = Missed.PUSH + w.v + min(Missed.FOND, Bond.love(rec, id) * 1.5)
    return Grey.over(rec, st, "missed.go", push - Travel.hold(rec, st, now) - Travel.LINE, Travel.GREY, HN.now())
end
function Missed.go(rec, id, w, now, quiet) -- quiet: they have said so already
    local x, y = Missed.where(rec, w)
    if x == nil or HN.Travel == nil then return false end
    Missed.count.looked = Missed.count.looked + 1
    did(rec, "look", id, "goes to look for " .. w.n)
    if not quiet then Missed.say(rec, "missed.going", { missing = w.f }) end
    HN.Travel.start(rec, "look", x, y, { who = id, back = rec.home ~= nil or nil }, now)
    return true
end

-- The dead one's body, as far as the mod knows of it: in the list, or not made yet (HN_Trace).
function Missed.lies(id)
    local l = Missed.fallen()
    for i = 1, #l do if l[i].id == id then return l[i] end end
    l = HN.Turned ~= nil and HN.Turned.list() or {}
    for i = 1, #l do if l[i].id == id and (l[i].out or l[i].walk) then return l[i] end end
    local t = HN.Trace ~= nil and HN.Trace.list() or {}
    for i = 1, #t do if t[i].rec ~= nil and t[i].rec.id == id then return { id = id, n = t[i].wn, f = t[i].rec.first, x = t[i].x, y = t[i].y, z = t[i].z, at = t[i].at, up = t[i].k == "walker" or nil } end end
    return nil
end
-- They are where they meant to look. What is found there is what is there.
function Missed.search(rec, tv, now)
    local id = tv.who
    local w = rec.with ~= nil and rec.with[id] or nil
    if w == nil then return nil end
    w.tries, w.lx, w.ly = (w.tries or 0) + 1, tv.x, tv.y
    local o = Store.get(id)
    local function sees(x, y) return x ~= nil and Dice.next01(rec, "missed.search") >= sqrt(HN.dist2(rec.x, rec.y, x, y)) / Missed.SEARCH end
    if o ~= nil then
        if not sees(o.x, o.y) then did(rec, "nothing", id, "finds no sign of " .. w.n) return "nothing" end
        Missed.count.found = Missed.count.found + 1
        did(rec, "found", id, "finds " .. w.n .. ", alive")
        if HN.RT.bodies[id] == nil and HN.FarFolk ~= nil and HN.FarFolk.ON then HN.tryOnce("missed.meet", HN.FarFolk.meet, rec, o) end
        w.away = true
        Missed.together(rec, o, now, w.fr)
        -- (both go home from there: whoever was only held up comes along)
        if o.tv == nil and o.party == nil and o.home ~= nil and rec.hh ~= nil and rec.hh == o.hh and HN.RT.bodies[id] == nil and o.pp == nil then HN.Travel.start(o, "home", o.home.x, o.home.y, nil, now) end
        return "alive"
    end
    local e = Missed.lies(id)
    if e == nil or not sees(e.x, e.y) then did(rec, "nothing", id, "finds no sign of " .. w.n) return "nothing" end
    Missed.count.found = Missed.count.found + 1
    if HN.RT.bodies[rec.id] ~= nil and not e.up then -- (in person: they walk over, and it is known when they stand there)
        local st = HN.RT.walkState(rec.id)
        st.fare = { id = id, n = e.n, f = e.f, x = e.x, y = e.y, z = e.z, at = HN.now(), tell = true }
        Goals.news(rec.id)
    else Missed.learn(rec, e) end
    did(rec, "body", id, "finds " .. w.n .. ", dead")
    return "dead"
end

-- They know it now: seen with their own eyes, though not as it happened.
function Missed.learn(rec, e)
    if HN.News ~= nil then HN.News.note(rec, "dead", e.x, e.y, { who = e.id, wn = e.n, c = e.up and "they had turned" or nil }) end
    if not Missed.knows(rec, e.id, e.n) or rec.with ~= nil and rec.with[e.id] ~= nil then Folk.learns(rec, e.id, e.n, false, HN.RT.walk[rec.id]) end
end

---------------------------------------------------------------------------
-- Known by face
---------------------------------------------------------------------------

function Missed.fallen() local t = Store.houses("fallen") if t.list == nil then t.list = {} end return t.list end
function Missed.entry(rec, x, y, z)
    local t = nil
    for k in pairs(rec.told or {}) do t = t or {} t[k] = true end
    return { id = rec.id, n = name(rec), f = tostring(rec.first), x = floor(x), y = floor(y), z = floor(z or 0), at = Places.now(), skin = rec.skin, hair = rec.hair, hh = rec.hh, t = t, seen = {},
        o = HN.RT.outfitKey ~= nil and HN.RT.outfitKey(rec.outfitId) or nil, yes = rec.bite ~= nil and rec.bite.yes or nil } -- (for HN_Turned)
end
function Missed.fell(rec, x, y, z)
    local l = Missed.fallen()
    for i = 1, #l do if l[i].id == rec.id then return l[i] end end
    local e = Missed.entry(rec, x, y, z)
    l[#l + 1] = e
    while #l > Missed.LIST do table.remove(l, 1) end
    return e
end
function Missed.drop(e)
    local l = Missed.fallen()
    for i = #l, 1, -1 do if l[i] == e then table.remove(l, i) end end
end

function Missed.listed(id) local l = Missed.fallen() for i = 1, #l do if l[i].id == id then return true end end return false end
-- Their corpse, where it should be. nil: not there; and whether the ground is loaded.
function Missed.corpse(e)
    local best, sure = nil, false
    for dx = -2, 2 do
        for dy = -2, 2 do
            local sq = getCell():getGridSquare(e.x + dx, e.y + dy, e.z)
            if sq == nil and dx == 0 and dy == 0 then return nil, false end
            local l = sq ~= nil and sq:getDeadBodys() or nil
            for i = 0, l ~= nil and l:size() - 1 or -1 do
                local c = l:get(i)
                local id = c:getModData().HNDead
                if id ~= nil and id ~= e.id and not Missed.listed(id) then id = nil end -- (an old mark: the game uses its bodies again)
                if id == e.id then return c, true end
                local v = not sure and id == nil and e.skin ~= nil and c:getHumanVisual() or nil
                if v ~= nil and v:getSkinTexture() == e.skin then -- (the right hair before the wrong hair)
                    local hair = e.hair == nil or v:getHairModel() == e.hair
                    if best == nil or hair then best, sure = c, hair end
                end
            end
        end
    end
    if best ~= nil then best:getModData().HNDead = e.id end -- (the same mark HN_Bury puts there)
    return best, true
end
-- Somebody drags one of them along (HN_Bury, HN_Zone): they lie where they are put down.
function Missed.moved(c, x, y, z)
    local l = Missed.fallen()
    if #l == 0 then return end
    local id = c:getModData().HNDead
    for i = 1, #l do if l[i].id == id then l[i].x, l[i].y, l[i].z, l[i].no = floor(x), floor(y), z, nil end end
end

-- Do they know this face?
function Missed.knew(rec, e) return Missed.close(rec, e.id, e.hh) or Meet.met(rec, e.id) ~= nil end
local function clear(body, e)
    return tostring(LosUtil.lineClear(getCell(), floor(body:getX()), floor(body:getY()), e.z, e.x, e.y, e.z, false)) ~= "Blocked"
end
local function idle(body, rec, st, now)
    return not (st.asleep or st.fleeing or st.swinging or st.talk ~= nil or st.chat ~= nil or Goals.busy(st) or Goals.zombieNear(st, now, body:getX(), body:getY(), 12))
end

-- Somebody comes upon the body of somebody they knew.
function Missed.face(body, rec, st, e, now)
    Missed.count.faces = Missed.count.faces + 1
    e.seen[rec.id] = true
    local close = Missed.close(rec, e.id, e.hh)
    local knew = Missed.knows(rec, e.id, e.n) and not (rec.with ~= nil and rec.with[e.id] ~= nil)
    Mood.strain(rec, close and Missed.GRIEF or Missed.SHOCK)
    HN.tryOnce("missed.look", function() body:faceLocationF(e.x + 0.5, e.y + 0.5) end)
    if close then
        st.fare = { id = e.id, n = e.n, f = e.f, x = e.x, y = e.y, z = e.z, at = now }
        Goals.news(rec.id)
    elseif not knew then Missed.say(rec, "missed.knew", { missing = e.n }) end
    did(rec, "face", e.id, "comes upon " .. e.n .. "'s body" .. (knew and "" or ", and knows now"))
    if not knew then Missed.learn(rec, e) end
end

function Missed.book(k)
    local b = Store.houses("youknow")
    b[k] = b[k] or { saw = {}, dead = {} }
    return b[k]
end
function Missed.youSaw(id, e) Missed.book(Grudge.key(getSpecificPlayer(0))).dead[id] = { n = e.n, x = e.x, y = e.y, at = Places.now() } end

-- The "missed.faces" job.
function Missed.faces(now)
    if not Missed.ON or not Store.ready() then return end
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() then return end
    local px, py, pz, key = p:getX(), p:getY(), floor(p:getZ()), Grudge.key(p)
    -- whom you see, of those whose name you know
    for id, body in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and Talk.knowsName(rec, p) and HN.dist2(px, py, body:getX(), body:getY()) <= Missed.YOU_R * Missed.YOU_R then
            local sq = body:getCurrentSquare()
            if sq ~= nil and sq:isCanSee(0) then
                local s = Missed.book(key).saw
                s[id] = s[id] or {}
                s[id].x, s[id].y, s[id].at = floor(body:getX()), floor(body:getY()), Places.now()
            end
        end
    end
    local l = Missed.fallen()
    if #l == 0 then return end
    local gone = nil
    for i = 1, #l do
        local e = l[i]
        if HN.dist2(e.x, e.y, px, py) <= 6400 then
            local there = nil
            local function here() -- (asked once, and only when somebody is near enough)
                if there == nil then
                    local c, loaded = Missed.corpse(e)
                    there = c ~= nil
                    if there then e.no = nil elseif loaded and Places.now() - e.at > 3 then
                        e.no = (e.no or 0) + 1
                        if e.no >= 3 then gone = e end
                    end
                end
                return there
            end
            for id, body in pairs(HN.RT.bodies) do
                local rec, st = Store.get(id), HN.RT.walk[id]
                if rec ~= nil and st ~= nil and not e.seen[id] and floor(body:getZ()) == e.z and HN.dist2(body:getX(), body:getY(), e.x + 0.5, e.y + 0.5) <= Missed.FACE * Missed.FACE
                    and Missed.knew(rec, e) and idle(body, rec, st, now) and here() and clear(body, e) then HN.tryOnce("missed.face", Missed.face, body, rec, st, e, now) end
            end
            if e.t ~= nil and e.t[key] and pz == e.z and HN.dist2(px, py, e.x + 0.5, e.y + 0.5) <= Missed.FACE * Missed.FACE and Missed.book(key).dead[e.id] == nil and here() then
                local sq = getCell():getGridSquare(e.x, e.y, e.z)
                if sq ~= nil and sq:isCanSee(0) then Missed.youSaw(e.id, e) end
            end
        end
    end
    if gone ~= nil and HN.Turned ~= nil then HN.tryOnce("turned.quiet", HN.Turned.quiet, gone.id) end
    if gone ~= nil then Missed.drop(gone) end -- (one a pass: buried, carried off, or up again)
end

-- Over to them, and stand there.
function Missed.farewell(body, rec, st, g, now)
    local f = st.fare
    if f == nil then return "has nobody to stand by" end
    g.rec, g.onBody = rec, body
    local x, y = body:getX(), body:getY()
    local d2 = HN.dist2(x, y, f.x + 0.5, f.y + 0.5)
    if d2 <= 2.2 * 2.2 or g.tries ~= nil and g.tries >= 4 then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        if g.there == nil then
            g.there = now
            HN.tryOnce("missed.turn", function() body:faceLocationF(f.x + 0.5, f.y + 0.5) end)
            if f.tell then Missed.learn(rec, f) end
            Missed.say(rec, f.word or "missed.body", { missing = f.f })
        elseif now - g.there > Missed.STAND_MS then
            st.fare = nil
            return "has said goodbye to " .. f.n
        end
        return nil
    end
    if now - f.at > 90000 then
        st.fare = nil
        if f.tell then Missed.learn(rec, f) end
        return "can't get to " .. f.n
    end
    if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
        g.goAt, g.tries = now, (g.tries or 0) + 1
        local d = max(0.1, sqrt(d2))
        local sq = Body.findFreeSquare(floor(f.x + 0.5 + (x - f.x) / d * 1.5), floor(f.y + 0.5 + (y - f.y) / d * 1.5), f.z, 0, 1)
        if sq ~= nil then Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to somebody they knew") end
    end
    return nil
end
Goals.add({
    name = "farewell", kind = "farewell", word = "a last look", keep = 8,
    score = function(rec, st) return st ~= nil and st.fare ~= nil and not st.asleep and Missed.SCORE or 0 end,
    own = Missed.farewell,
    ownStop = function(g) if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end end,
    setOut = function(rec) local st = HN.RT.walk[rec.id] return "goes over to " .. (st ~= nil and st.fare ~= nil and st.fare.n or "somebody") end,
})

---------------------------------------------------------------------------
-- Among themselves (HN_Chat)
---------------------------------------------------------------------------

-- What does this one know of the missing? "dead", "saw", "too" or "no"; and where, when.
function Missed.ask(o, id, w)
    if Missed.knows(o, id, w.n) then
        for i = 1, o.gone ~= nil and #o.gone or 0 do if o.gone[i].id == id and o.gone[i].lost then return "too" end end -- (they only gave up)
        return "dead"
    end
    local ow = o.with ~= nil and o.with[id] or nil
    if ow ~= nil and ow.at > w.at + 30 then return "saw", ow.x, ow.y, ow.at end
    if HN.News ~= nil then
        local p = HN.News.best(o, "seen", nil, function(q) return q.who == id and q.at > w.at + 30 end)
        if p ~= nil then return "saw", p.x, p.y, p.at end
    end
    if ow ~= nil and (ow.lv or 0) >= 1 then return "too" end
    return "no"
end
Chat.topics[#Chat.topics + 1] = { name = "missing", key = "missed.chat", find = function(p)
    local id, w = Missed.whom(p.ra)
    if id == nil or id == p.b then return nil end
    local day = floor(Places.now() / DAY)
    if w.day == day and w.asked ~= nil and w.asked[p.b] then return nil end
    local how, x, y, at = Missed.ask(p.rb, id, w)
    return 40 + min(20, (w.v or 0) * 0.5), { id = id, w = w, how = how, x = x, y = y, at = at, day = day }
end, slots = function(p, it) return { missing = it.w.f, way = it.x ~= nil and getText(Thread.way(it.x - p.ra.x, it.y - p.ra.y)) or nil } end,
    news = function(p, it)
        local w = it.w
        if w.day ~= it.day then w.day, w.asked = it.day, {} end
        w.asked[p.b] = true
        Missed.count.asked = Missed.count.asked + 1
        if Bond.trust(p.ra, p.b) < Word.DOUBT then return false end
        if it.how == "dead" then
            local News, q = HN.News, nil
            for i = 1, p.rb.news ~= nil and #p.rb.news or 0 do if p.rb.news[i].k == "dead" and p.rb.news[i].who == it.id then q = p.rb.news[i] end end
            if News ~= nil and q ~= nil then News.hear(p.ra, q, p.b) end
            if p.ra.with ~= nil and p.ra.with[it.id] ~= nil then Folk.learns(p.ra, it.id, w.n, false, p.sa) end
            did(p.ra, "told", it.id, "hears from " .. name(p.rb) .. " that " .. w.n .. " is dead")
            return true
        elseif it.how == "saw" then
            Missed.word(p.ra, w, it.x, it.y, it.at)
            did(p.ra, "word", it.id, "hears from " .. name(p.rb) .. " where " .. w.n .. " was seen")
            return true
        end
        return false
    end, answer = function(_, it) return "missed.chat" .. it.how end }

---------------------------------------------------------------------------
-- You (writing/people.txt)
---------------------------------------------------------------------------

local function them(c) -- (the same one all through a talk, though it may be settled on the way)
    local t = c.st.talk
    if t ~= nil and t.miss ~= nil then return t.miss end
    local id, w = Missed.whom(c.rec)
    if id == nil then return nil end
    local m = { id = id, w = w }
    if t ~= nil then t.miss = m end
    return m
end
local function yours(c, k) local m = them(c) return m ~= nil and Missed.book(c.who)[k][m.id] or nil end
Thread.facts["misses.one"] = function(c) return Missed.ON and Missed.whom(c.rec) ~= nil end
Thread.facts["misses.badly"] = function(c) local _, w = Missed.whom(c.rec) return w ~= nil and w.lv == 2 end
Thread.facts["miss.way"] = function(c) local m = them(c) return m ~= nil and m.w.tx ~= nil end
Thread.facts["miss.friend"] = function(c) local m = them(c) return m ~= nil and m.w.fr == true end
Thread.facts["you.saw.missing"] = function(c) local s, m = yours(c, "saw"), them(c) return s ~= nil and s.at > m.w.at + 30 and yours(c, "dead") == nil end
Thread.facts["you.know.missing"] = function(c) return yours(c, "dead") ~= nil end
Thread.facts["miss.doubt"] = function(c) return c.st.talk ~= nil and c.st.talk.missed == "doubt" end
-- (they live with you and would go, or they are with you: then it is the two of you)
Thread.facts["miss.cango"] = function(c)
    local m = them(c)
    return m ~= nil and House.with(c.rec, c.who) and fit(c.rec) and HN.Travel ~= nil and Missed.where(c.rec, m.w) ~= nil and not Goals.isNight()
end
Thread.slots["missing"] = function(c) local m = them(c) return m ~= nil and m.w.f or nil end
Thread.slots["missplace"] = function(c) local m = them(c) return m ~= nil and Air.spot(m.w.tx or m.w.x, m.w.ty or m.w.y) or nil end
Thread.slots["misswhy"] = function(c) local m = them(c) return m ~= nil and m.w.why ~= nil and m.w.why ~= "somebody" and getText("IGUI_HNT_misswhy_" .. m.w.why) or nil end
Thread.slots["yousawway"] = function(c)
    local s = yours(c, "saw")
    return s ~= nil and getText(Thread.way(s.x - c.body:getX(), s.y - c.body:getY())) or nil
end

-- You tell them that somebody is dead. lie: you do not know it. Returns "told" or "doubt".
function Missed.tellDead(rec, who, id, w, lie)
    if not Word.believes(rec, who) then return "doubt" end
    if HN.News ~= nil then
        local d = Missed.book(who).dead[id]
        HN.News.hear(rec, { o = "you:" .. id, k = "dead", x = d ~= nil and d.x or w.x, y = d ~= nil and d.y or w.y, at = Places.now(), who = id, wn = w.n, sure = 1 }, who)
    end
    if rec.with ~= nil and rec.with[id] ~= nil then Folk.learns(rec, id, w.n, false, HN.RT.walk[rec.id]) end
    if lie then rec.wrong = rec.wrong or {} rec.wrong[id] = who end
    did(rec, "told", id, "hears from you that " .. w.n .. " is dead" .. (lie and " (you don't know that)" or ""))
    return "told"
end
Thread.effects["missed"] = function(c, word)
    local m = them(c)
    if m == nil then return end
    local rec, w = c.rec, m.w
    if word == "eyes" then
        Bond.deed(rec, c.who, "word", "you")
        did(rec, "eyes", m.id, "is told that you will keep your eyes open for " .. w.n)
    elseif word == "saw" then
        local s = Missed.book(c.who).saw[m.id]
        if s == nil then return end
        Missed.word(rec, w, s.x, s.y, s.at)
        Bond.deed(rec, c.who, "news", "you")
        did(rec, "word", m.id, "hears from you where " .. w.n .. " was")
    elseif word == "dead" then
        local how = Missed.tellDead(rec, c.who, m.id, w, c.lie == true)
        if c.st.talk ~= nil then c.st.talk.missed = how end
    elseif word == "go" then
        Missed.afterTalk[c.id] = { id = m.id, w = w } -- (once the talk is over)
    elseif word == "mark" then
        if Word.markHook ~= nil then Word.markHook("other", w.tx or w.x, w.ty or w.y) end
    end
end
Missed.afterTalk = {}

---------------------------------------------------------------------------
-- Joined up. The files that load after this one are taken hold of as a world starts (once).
---------------------------------------------------------------------------

-- Whatever way they learn of it: whoever waited for them mourns them as somebody close.
local learns = Folk.learns
Folk.learns = function(r, id, n, sees, st)
    local w = r.with ~= nil and r.with[id] or nil
    if w ~= nil then r.with[id] = nil end
    learns(r, id, n, sees, st)
    if w == nil then return end
    local e = nil
    for i = 1, #(r.gone or {}) do if r.gone[i].id == id or r.gone[i].id == nil and r.gone[i].name == n then e = r.gone[i] end end
    if e ~= nil and e.close then return end
    if e == nil then
        e = { id = id, name = n, at = Places.now(), saw = sees or nil }
        r.gone = r.gone or {}
        r.gone[#r.gone + 1] = e
        if #r.gone > Folk.GONE_MOST then table.remove(r.gone, 1) end
    end
    e.close = true
    HN.tryOnce("mood.grief", Mood.grief, r, n)
end
-- Somebody of ours is dead. With a body: it lies there, for whoever knew them.
function Missed.dead(rec, body)
    local e = Missed.fell(rec, body:getX(), body:getY(), body:getZ())
    local p, sq = getSpecificPlayer(0), body:getCurrentSquare()
    if p ~= nil and Talk.knowsName(rec, p) and sq ~= nil and HN.dist2(p:getX(), p:getY(), e.x, e.y) <= Missed.YOU_R * Missed.YOU_R and sq:isCanSee(0) then Missed.youSaw(rec.id, e) end
end
local died = Folk.died
Folk.died = function(rec, body)
    if Missed.ON and body ~= nil then HN.tryOnce("missed.dead", Missed.dead, rec, body) end
    return died(rec, body)
end
-- Seen again: at once, not at the next full hour.
Meet.listen(function(_, rec, _, id, o)
    if not Missed.ON then return end
    local w = rec.with ~= nil and rec.with[id] or nil
    if w ~= nil and w.away and (w.lv or 0) >= 1 then Missed.together(rec, o, Places.now(), w.fr) Goals.news(rec.id)
    elseif rec.gone ~= nil and Missed.knows(rec, id, nil) then Missed.alive(rec, id) end
end)

function Missed.join()
    local Travel, Trace, RT = HN.Travel, HN.Trace, HN.RT
    if Travel ~= nil and not Travel.__missed then
        Travel.__missed = true
        local there, over = Travel.there, Travel.over
        Travel.there = function(rec, tv, now)
            if tv.why == "look" then HN.tryOnce("missed.search", Missed.search, rec, tv, now) end
            return there(rec, tv, now)
        end
        Travel.over = function(rec) -- (you sent them, or they said so: living with you does not call them back)
            if rec.tv ~= nil and (rec.tv.why == "look" or rec.tv.off) and rec.party == nil then return end
            return over(rec)
        end
    end
    if Trace ~= nil and not Trace.__missed then
        Trace.__missed = true
        local make = Trace.MAKE.body
        Trace.MAKE.body = function(e)
            local ok = make(e)
            if ok and Missed.ON and e.rec ~= nil then
                local f = Missed.fell(e.rec, e.x, e.y, e.z)
                f.at = Places.now()
            end
            return ok
        end
    end
    if not Talk.__missed then
        Talk.__missed = true
        local finish = Talk.finish
        Talk.finish = function(id, why)
            finish(id, why)
            local a, rec = Missed.afterTalk[id], Store.get(id)
            Missed.afterTalk[id] = nil
            if a ~= nil and rec ~= nil and rec.tv == nil and fit(rec) then HN.tryOnce("missed.go", Missed.go, rec, a.id, a.w, Places.now(), true) end
        end
    end
end
Events.OnGameStart.Add(function() Missed.afterTalk, Missed.last = {}, nil HN.tryOnce("missed.join", Missed.join) end)

-- Once a game day: what is old goes.
function Missed.tidy()
    if not Store.ready() then return end
    local now, l = Places.now(), Missed.fallen()
    for i = #l, 1, -1 do if now - l[i].at > Missed.LONG * DAY then table.remove(l, i) end end
    for _, b in pairs(Store.houses("youknow")) do
        for id, s in pairs(b.saw) do if now - s.at > 10 * DAY then b.saw[id] = nil end end
        for id, s in pairs(b.dead) do if now - s.at > 60 * DAY then b.dead[id] = nil end end
    end
end

function Missed.describe(rec)
    local id, w = Missed.whom(rec)
    if id == nil then return nil end
    return "Worried about " .. w.n .. (w.lv == 2 and ", and would go and look" or "")
end

HN.Sched:add({ name = "missed.faces", every = Missed.EVERY, clock = "game", perNpc = false, fn = Missed.faces, minRealMs = 300, why = "somebody comes upon the body of somebody they knew" })
HN.Sched:onClock("hour", "missed.hour", Missed.hour, true)
HN.Sched:onClock("day", "missed.day", function() Missed.tidy() end, false)

return Missed
