-- HN_YouBit.lua: you have been bitten, and the others are not of one mind about it. The other side of
-- HN_Bitten, with the same four ways of seeing it (Bitten.weigh): stay, apart, gone, over.
--
-- WHO KNOWS. Nobody by magic. Those who stood near and saw it happen; whoever sees to the wound; those
-- of yours who see how ill you are; those you tell; and those of yours who hear it from one who knows
-- (over their heads, as with any of them; far from you, within the hour).
-- WHAT THEY DO.
--   seen or found out  they say something there and then, over their head
--   stay    come to you with it, and sit with you while you stand still
--   apart   come to you with it, and keep a few steps off
--   gone    tell you that they won't stay. You can let them go, or ask for a day. Then they go, and say so
--   over    tell you that they will see to it that you don't get up
-- WHAT YOU CAN DO. Tell them (talk, "I've been bitten"); ask what they would do; ask that you are not
-- left to get up; ask them to keep it to themselves; ask them to look after the others. Or lie: asked to
-- your face, "it's only a scratch" is a lie, marked as one, and held against you when it comes out.
-- Cured, or never ill (another mod, a test): it is forgotten, and those near are glad.
--
-- Kept with your character (the player's ModData, HumanNatureBit): { at, n = bites when last looked,
-- told = { [id] = { at, how, v, s, said, sat, yes, keep, til } }, lied = { [id] = game minute } }. So a new
-- character is not taken for a bitten one.
--
-- Where the world has no infection nothing of this happens. Hooks: Bitten.viewHook. All numbers are
-- Joe's to change.
--
-- Call rate: one look at you every 3 s (two game calls while you are not bitten). At a bite, one pass
-- over the bodies near. Once a game hour each (queued by HN_Sched): one compare while you are not bitten.
-- The goals sitwith and keepclear (HN_Bitten): one compare more while you are not bitten.
--
-- Game calls (javap, 42.23): BodyDamage.getNumPartsBitten, isInfected, getApparentInfectionLevel (0 to
-- 100); getModData; SurvivorDesc.getForename; IsoZombie.CanSee.

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Needs = require "HumanNature/HN_Needs"
local Tend = require "HumanNature/HN_Tend"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Chat = require "HumanNature/HN_Chat"
local Mood = require "HumanNature/HN_Mood"
local Missed = require "HumanNature/HN_Missed"
local Bitten = require "HumanNature/HN_Bitten"

local You = {}
HN.YouBit = You

You.ON = true
You.LOOK_MS = 3000
You.SEE_R = 7                 -- tiles: they saw it happen
You.SHOWS, You.SHOWS_R = 0.6, 10 -- of the way: those of yours so near see that you are ill
You.STILL_MS = 6000           -- you stand still so long: they come and sit, or step back
You.TELL_AFTER = 5            -- game minutes after finding out: they come to you with it
You.LEAVE_AFTER = 360         -- game minutes after they told you that they won't stay
You.DAY = 1440                -- "give me a day"
You.HELPS = 55                -- nerve from which one who stands by you would see to it
You.QUIET = 100               -- loyalty and trust together, from which they keep it to themselves
You.last = nil                -- for tests: { id, what }
You.count = { bites = 0, told = 0, left = 0 }

local floor, max = math.floor, math.max
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function player() return getSpecificPlayer(0) end
local function did(rec, what, text)
    You.last = { id = rec.id, what = what }
    HN.log(name(rec) .. " " .. text)
end

---------------------------------------------------------------------------
-- You
---------------------------------------------------------------------------

-- What is kept of your bite, or nil: you have none.
function You.of()
    local p = player()
    if not You.ON or p == nil then return nil end
    return p:getModData().HumanNatureBit
end
-- How far along you look, 0 to 1. What anybody could see, not what the game knows.
function You.sick()
    local p = player()
    local v = p ~= nil and HN.tryOnce("youbit.sick", function() return p:getBodyDamage():getApparentInfectionLevel() end) or 0
    return math.max(0, math.min(1, v / 100))
end
function You.first()
    local p = player()
    return p ~= nil and tostring(p:getDescriptor():getForename()) or "you"
end
local function key() return Grudge.key(player()) end
-- Those who live or travel with you.
function You.ours()
    local out, k = {}, key()
    for id, rec in pairs(Store.records()) do if rec.x ~= nil and Party.kin(rec, k) then out[#out + 1] = rec end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- One who can't have it (s: how strongly): do they go? For the sake of the others, or yours, they put up
-- with a lot.
function You.leaves(o, s)
    local best = 0
    for _, r in ipairs(You.ours()) do if r.id ~= o.id then best = max(best, Bond.love(o, r.id)) end end
    return s + You.sick() * 12 - max(best * 0.5, Bond.love(o, key()) * 0.7) + 6 > 0
end
-- What o makes of it, before they know as after: the same answer both times.
local pre = {} -- for the session, half an hour of the game's
local function view(o)
    local e, now = pre[o.id], Places.now()
    if e == nil or now - e.at > 30 or now < e.at then
        local v, s = Bitten.weigh(o, key(), You.sick(), nil)
        if v == "gone" and Party.kin(o, key()) and not You.leaves(o, s) then v = "apart" end -- (nobody says they are going who can't)
        e = { v = v, s = s, at = now }
        pre[o.id] = e
    end
    return e
end
function You.view(o)
    local D = You.of()
    if D == nil then return nil end
    return (D.told[o.id] or view(o)).v
end

-- o knows from now on. how: "saw", "tended", "ill", "told", "heard".
function You.learn(o, how)
    local D = You.of()
    if D == nil or D.told[o.id] ~= nil then return nil end
    local w, k = view(o), key()
    D.told[o.id] = { at = Places.now(), how = how, v = w.v, s = w.s }
    You.count.told = You.count.told + 1
    if Missed.close(o, k, nil) then Mood.strain(o, Bitten.SHOCK) end
    if how == "told" then Bond.deed(o, k, "word", "you", nil, nil, { words = "told them the truth about the bite" })
    elseif D.lied[o.id] ~= nil then
        Grudge.add(o, k, Bitten.LIE * (0.6 + pe(o, "honesty") / 100) * Bond.forgive(o, k), nil, { k = "struck", what = "lying about a bite" })
        D.told[o.id].lied = true
    end
    D.lied[o.id] = nil
    if how == "saw" or how == "tended" or how == "ill" then Missed.say(o, "youbit." .. how) end
    did(o, "learns", "knows that you are bitten (" .. how .. "): " .. w.v)
    Goals.news(o.id)
    return w.v
end

-- The bite is new: who saw it?
function You.witnesses(p)
    local x, y, z = p:getX(), p:getY(), floor(p:getZ())
    for id, body in pairs(HN.RT.bodies) do
        local o, st = Store.get(id), HN.RT.walk[id]
        if o ~= nil and st ~= nil and not st.asleep and floor(body:getZ()) == z and HN.dist2(x, y, body:getX(), body:getY()) <= You.SEE_R * You.SEE_R
            and HN.tryOnce("youbit.sees", function() return body:CanSee(p) end) == true then You.learn(o, "saw") end
    end
end
-- It is over, and you are well.
function You.well(D, p)
    p:getModData().HumanNatureBit = nil
    HN.log("You are not bitten any more")
    for id in pairs(D.told) do
        local o, body = Store.get(id), HN.RT.bodies[id]
        if o ~= nil and body ~= nil and HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= You.SHOWS_R * You.SHOWS_R then Missed.say(o, "youbit.well") end
    end
end

local at = { x = 0, y = 0, since = 0 }
function You.still(now) return (now or HN.now()) - at.since >= You.STILL_MS end
-- The "youbit.look" job.
function You.look(now)
    if not You.ON or not Store.ready() then return end
    local p = player()
    if p == nil or p:isDead() then return end
    local D = p:getModData().HumanNatureBit
    local bd = p:getBodyDamage()
    local n = bd:getNumPartsBitten()
    if D == nil then
        if n == 0 or Health.infectChance({ id = "you" }, "bi") <= 0 then return end
        D = { at = Places.now(), n = 0, told = {}, lied = {} }
        p:getModData().HumanNatureBit = D
        You.count.bites = You.count.bites + 1
        HN.log("You are bitten")
    end
    if n == 0 and not bd:isInfected() then return You.well(D, p) end
    if n > D.n then HN.tryOnce("youbit.witnesses", You.witnesses, p) end
    D.n = n
    local x, y = p:getX(), p:getY()
    if HN.dist2(x, y, at.x, at.y) > 0.25 then at.x, at.y, at.since = x, y, now end
end

---------------------------------------------------------------------------
-- Hour by hour
---------------------------------------------------------------------------

-- They keep it to themselves when you asked them to and they said yes; or of themselves, as with anybody.
function You.keeps(o, t) return t.keep == true or t.v == "stay" and pe(o, "loyalty") + (100 - pe(o, "honesty")) > 105 end

-- They go, and say so.
function You.go(o, quiet)
    local D, k = You.of(), key()
    if not quiet then Missed.say(o, "youbit.igo") end
    You.count.left = You.count.left + 1
    if o.party ~= nil and Party.with(o, k) then Party.leave(o, "would not go on with you, bitten", true) end
    if House.with(o, k) then House.leave(o, "would not live with you, bitten", true) end
    if D ~= nil and D.told[o.id] ~= nil then D.told[o.id].left = true end
    did(o, "leaves", "leaves because you are bitten")
end

function You.hour(id)
    local D = You.of()
    if D == nil then return end
    local o, p, k = Store.get(id), player(), key()
    if o == nil or o.x == nil or not Party.kin(o, k) then return end
    local t, body, now, sick = D.told[id], HN.RT.bodies[id], Places.now(), You.sick()
    local here = body ~= nil and not Needs.asleep(o) and HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= You.SHOWS_R * You.SHOWS_R
    if t == nil then
        if here and sick >= You.SHOWS and HN.tryOnce("youbit.sees", function() return body:CanSee(p) end) == true then You.learn(o, "ill") end
        return
    end
    if sick >= 0.7 and not t.again then -- (it looks different now)
        t.again, pre[id] = true, nil
        local w = view(o)
        if w.v ~= t.v then t.v, t.s, t.turned, t.said = w.v, w.s, true, nil end
    end
    -- to those of yours beside them, far from you; near you they say it aloud (HN_Chat)
    if now - t.at >= 60 and not You.keeps(o, t) then
        for _, r in ipairs(You.ours()) do
            if D.told[r.id] == nil and not (body ~= nil and HN.RT.bodies[r.id] ~= nil) and not Needs.asleep(r) and HN.dist2(o.x, o.y, r.x, r.y) <= Missed.NEAR * Missed.NEAR then You.learn(r, "heard") end
        end
    end
    -- they have told you, and it is time: only where you see and hear it
    if here and t.v == "gone" and t.said ~= nil and now >= max(t.said + You.LEAVE_AFTER, t.til or 0) then
        if You.leaves(o, t.s) then return You.go(o) end
        t.v = "apart" -- (something has come between: they say that, too)
        Missed.say(o, "youbit.stays")
        did(o, "stays", "meant to leave, and can't")
    end
end

---------------------------------------------------------------------------
-- Among themselves, aloud; the same words as about any of them
---------------------------------------------------------------------------

Chat.topics[#Chat.topics + 1] = { name = "youbitten", key = "bitten.tale", find = function(p)
    local D = You.of()
    local t = D ~= nil and D.told[p.a] or nil
    if t == nil or D.told[p.b] ~= nil or You.keeps(p.ra, t) or not Party.kin(p.ra, key()) or not Party.kin(p.rb, key()) then return nil end
    return 66, {}
end, slots = function() return { bitten = You.first() } end,
    news = function(p, it) it.v = You.learn(p.rb, "heard") return true end,
    answer = function(_, it) return "bitten.tale" .. (it.v or "stay") end }

---------------------------------------------------------------------------
-- What you can watch: they sit with you, or keep clear of you (the goals of HN_Bitten)
---------------------------------------------------------------------------

local beside = Bitten.beside
Bitten.beside = function(rec, st)
    local b, x, t = beside(rec, st)
    if b ~= nil then return b, x, t end
    local D = You.of()
    if D == nil or st == nil or D.told[rec.id] == nil or not You.still() then return nil end
    local p, body = player(), HN.RT.bodies[rec.id]
    if body == nil or p:isDead() or p:getVehicle() ~= nil or not Party.kin(rec, key()) or HN.dist2(p:getX(), p:getY(), body:getX(), body:getY()) > 400 then return nil end
    return p, { id = key(), first = You.first(), last = "", you = true }, D.told[rec.id]
end

-- Whoever sees to your wound sees what it is (told when they have finished: You.join).
for kind, fn in pairs(Tend.ON_YOU) do
    Tend.ON_YOU[kind] = function(p, b, H, a)
        local ok, why = fn(p, b, H, a)
        if ok and a ~= nil and b:bitten() then You.tended = true end
        return ok, why
    end
end

---------------------------------------------------------------------------
-- Said between you and them (writing/people.txt, family youbit)
---------------------------------------------------------------------------

local function mine(c) local D = You.of() return D ~= nil and D.told[c.id] or nil end
local function sees(v) return function(c) return You.of() ~= nil and You.view(c.rec) == v end end
Thread.facts["you.bitten"] = function() return You.of() ~= nil end
Thread.facts["youbit.knows"] = function(c) return mine(c) ~= nil end
Thread.facts["youbit.stay"] = sees("stay")
Thread.facts["youbit.apart"] = sees("apart")
Thread.facts["youbit.gone"] = sees("gone")
Thread.facts["youbit.over"] = sees("over")
Thread.facts["youbit.ours"] = function(c) return Party.kin(c.rec, c.who) end
Thread.facts["youbit.day"] = function(c) local t = mine(c) return t ~= nil and t.til ~= nil end -- (once)
Thread.facts["youbit.turned"] = function(c) local t = mine(c) return t ~= nil and t.turned == true end
Thread.facts["youbit.lied"] = function(c) local t = mine(c) return t ~= nil and t.lied == true end
Thread.facts["youbit.brings"] = function(c) -- (you did not tell them: they come to you with it)
    local t = mine(c)
    return t ~= nil and t.said == nil and (t.how ~= "told" or t.turned == true) and Party.kin(c.rec, c.who) and c.min - t.at >= You.TELL_AFTER
end
Thread.facts["youbit.helps"] = function(c)
    local v = You.of() ~= nil and You.view(c.rec) or nil
    return v == "over" or v == "stay" and pe(c.rec, "nerve") >= You.HELPS
end
Thread.facts["youbit.promised"] = function(c) local t = mine(c) return t ~= nil and t.yes == true end
Thread.facts["youbit.quiet"] = function(c) return pe(c.rec, "loyalty") + Bond.trust(c.rec, c.who) >= You.QUIET end
Thread.facts["youbit.kept"] = function(c) local t = mine(c) return t ~= nil and t.keep == true end
Thread.effects["youbit"] = function(c, word)
    local D, rec = You.of(), c.rec
    if D == nil then return end
    if word == "told" then You.learn(rec, "told") if mine(c) ~= nil then mine(c).said = c.min end
    elseif word == "look" then You.learn(rec, "saw")
    elseif word == "lie" then if D.told[c.id] == nil then D.lied[c.id] = c.min end
    elseif mine(c) == nil then return
    elseif word == "said" then mine(c).said = c.min
    elseif word == "day" then mine(c).til = c.min + You.DAY
    elseif word == "yes" then if Thread.fact(c, "youbit.helps") then mine(c).yes = true did(rec, "promises", "will see to it that you do not get up") end
    elseif word == "keep" then if Thread.fact(c, "youbit.quiet") then mine(c).keep = true end
    elseif word == "go" then You.sent[c.id] = true end -- (once the talk is over)
end
You.sent = {}
local lies = Thread.lieHook
Thread.lieHook = function(c, p)
    for i = 1, #(p.does or {}) do if p.does[i][1] == "youbit" and p.does[i][2] == "lie" then return You.of() ~= nil or nil end end
    if lies ~= nil then return lies(c, p) end
    return nil
end

---------------------------------------------------------------------------
-- Joined up, as a world starts
---------------------------------------------------------------------------

function You.join()
    if Talk.__youbit then return end
    Talk.__youbit = true
    local done = Tend.doneHook
    Tend.doneHook = function(id, n, why)
        if You.tended and Store.get(id) ~= nil then HN.tryOnce("youbit.tended", You.learn, Store.get(id), "tended") end
        You.tended = nil
        if done ~= nil then return done(id, n, why) end
    end
    local finish = Talk.finish
    Talk.finish = function(id, why)
        finish(id, why)
        local rec = Store.get(id)
        if You.sent[id] == nil then return end
        You.sent[id] = nil
        if rec ~= nil then HN.tryOnce("youbit.go", You.go, rec, true) end
    end
end
Events.OnGameStart.Add(function() You.sent, You.last, You.tended, pre = {}, nil, nil, {} HN.tryOnce("youbit.join", You.join) end)

function You.describe()
    local D = You.of()
    if D == nil then return nil end
    local n = 0
    for _ in pairs(D.told) do n = n + 1 end
    return "You are bitten; " .. (n == 0 and "nobody knows" or n .. " know")
end

HN.Sched:onClock("hour", "youbit.hour", You.hour, true)
HN.Sched:add({ name = "youbit.look", every = You.LOOK_MS, clock = "game", perNpc = false, fn = You.look, minRealMs = 300, why = "have you been bitten, and who saw it? two game calls while you are not" })

return You
