-- HN_Bitten.lua (people-plan.md 2): somebody has been bitten, and the others are not of one mind.
--
-- WHAT THERE WAS: the bite, the infection and its hours (HN_Health, rec.inf), the sickness (HN_Ill), the
-- dying and the getting up. This is what people make of it.
--
-- THE BITTEN ONE knows a bite. A scratch or a cut may be nothing: they know when they fall ill. Whether
-- they tell (Bitten.tells) is weighed for each person: honesty, trust in that one, fear of what comes of
-- it, how long it has been and how ill they are. First the one they are closest to.
--   rec.bite = { at, sure, told = { [id or your key] = { at, how, v = view, s = how strongly } }, hid = {
--     [id] = true: could have said so, and did not }, say = whom they mean to tell next, want = { [id] =
--     true: wants them gone }, bye = said goodbye, yes = your key: you promised they won't get up, asked,
--     off = went off by themselves }
-- HOW OTHERS KNOW: told; were beside them when it happened; saw to the wound; see how ill they are; or
-- somebody who knows told them. To have been kept in the dark is held against the bitten one.
-- WHAT THEY MAKE OF IT (Bitten.view), each by what they are and have been through:
--   stay    stands by them: comes and sits with them
--   apart   keeps clear of them
--   gone    wants them gone, and says so to them; and when they stay, may go themselves
--   over    would rather it was over before they turn, and says that they will do it when it is time
-- No vote and no order. Nobody lifts a hand against somebody who is still alive for it.
-- LATER the bitten one says goodbye to the closest and gives them what they can use; may ask you to see
-- to it that they do not get up; and, wanted gone or not wanting to be a danger, may go off alone in the
-- night (Bitten.off): a note is left (HN_Trace), and whoever loves them goes looking (HN_Missed).
-- YOU are told, or lied to, or hear it from the others. Whether somebody stays with you is yours to say
-- (writing/people.txt, family bitten); what the others think of it is theirs.
--
-- Where the world has no infection (Transmission none, Mortality never) nobody dies of it: nothing here
-- happens. Hooks: Bitten.viewHook, fn(o, rec, scores); rec is nil when it is you who is bitten (HN_YouBit). All numbers are Joe's to change.
--
-- Call rate: at a bite, one pass over the bodies near. Once a game hour each (queued by HN_Sched): one
-- read for everybody who is not bitten; for one who is, a dozen sums for each they live or travel with.
-- The goals: one read while nobody they are with is bitten.
--
-- Game calls: those of HN_Goals and HN_Walk; none of its own.

local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Grey = require "HumanNature/HN_Grey"
local Dice = require "HumanNature/HN_Dice"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Tend = require "HumanNature/HN_Tend"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Chat = require "HumanNature/HN_Chat"
local Mood = require "HumanNature/HN_Mood"
local Missed = require "HumanNature/HN_Missed"

local Bitten = {}
HN.Bitten = Bitten

Bitten.ON = true
Bitten.SEE_R = 7              -- tiles: beside them when it happened
Bitten.TELL, Bitten.GREY = 4, 6 -- they tell from here; the line is blurred
Bitten.HONEST, Bitten.TRUST, Bitten.FEAR = 0.35, 0.7, 0.25 -- for it: honesty over 50, trust; against: caution and pride over 50
Bitten.HOUR, Bitten.ILL = 0.4, 22 -- it presses more each hour, and the iller they are
Bitten.SHOWS = 0.72           -- of the way: anybody near can see it
Bitten.LIE = 6                -- held against them for keeping it to themselves
Bitten.SHOCK = 25             -- strain on whoever hears it of somebody close
Bitten.OUT_AFTER = 60         -- game minutes after hearing it: "you have to go"
Bitten.LEAVE_AFTER = 600      -- ... and when nothing came of it, they may go themselves
Bitten.LEAVE = 14             -- how strongly they have to want it
Bitten.BYE, Bitten.ASKS = 0.55, 0.45 -- of the way: they say goodbye; they ask you
Bitten.GIFTS = 3              -- things of a kind they give away
Bitten.OFF_AT = 0.45          -- of the way: from here they may go off by themselves
Bitten.OFF = 30               -- how much has to speak for it
Bitten.FAR = 220              -- tiles: how far off
Bitten.SCORE = { sit = 23, clear = 19, off = 93 } -- (under every need; going off for good over nearly all)
Bitten.WAIT_R = 8             -- tiles: told to wait, they still go this far to sit with them
Bitten.SIT_MS, Bitten.SIT_AGAIN = 45000, 200 -- how long they sit there; game minutes till the next time
Bitten.CLEAR, Bitten.CLEAR_TO = 2.8, 5.5 -- tiles: too near; that will do
Bitten.viewHook = nil
Bitten.last = nil             -- for tests: { id, what, who }
Bitten.count = { bites = 0, told = 0, hid = 0, off = 0, left = 0, sat = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function name(rec) return Store.fullName(rec) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function did(rec, what, who, text)
    Bitten.last = { id = rec.id, what = what, who = who }
    HN.log(name(rec) .. " " .. text)
end
local function near(a, b, r) return a.x ~= nil and b.x ~= nil and HN.dist2(a.x, a.y, b.x, b.y) <= r * r end
local function shown(a, b) return HN.RT.bodies[a.id] ~= nil and HN.RT.bodies[b.id] ~= nil end -- (both here in person: they say it aloud)

-- Is it known to be a bite, and how far along are they? nil: nothing, as far as they know.
function Bitten.of(rec)
    local b = rec.bite
    if not Bitten.ON or b == nil or not b.sure or rec.inf == nil then return nil end
    return b, Health.sick(rec) or 0
end
function Bitten.knows(o, rec) return rec.bite ~= nil and rec.bite.told[type(o) == "table" and o.id or o] ~= nil end

---------------------------------------------------------------------------
-- It happens
---------------------------------------------------------------------------

function Bitten.start(rec, kind)
    Bitten.count.bites = Bitten.count.bites + 1
    if rec.bite == nil then rec.bite = { at = Places.now(), told = {}, hid = {}, want = {} } end
    if kind ~= "bi" or rec.bite.sure then return end
    rec.bite.sure = true
    did(rec, "bitten", nil, "knows what a bite means")
    local body = HN.RT.bodies[rec.id]
    for id, b in pairs(HN.RT.bodies) do
        local o, st = Store.get(id), HN.RT.walk[id]
        if body ~= nil and o ~= nil and st ~= nil and id ~= rec.id and not st.asleep and HN.dist2(b:getX(), b:getY(), body:getX(), body:getY()) <= Bitten.SEE_R * Bitten.SEE_R and Meet.sees(st, rec.id)
            and Missed.close(o, rec.id, rec.hh) then Bitten.learn(o, rec, "saw") end
    end
end
local wound = Health.zombieWound
Health.zombieWound = function(rec, kind, now, r)
    local got = wound(rec, kind, now, r)
    -- (a real bite after a scratch that had them already: now it is plain to see)
    if (got or kind == "bi" and rec.bite ~= nil and not rec.bite.sure) and Bitten.ON and rec.inf ~= nil and Store.get(rec.id) ~= nil then HN.tryOnce("bitten.start", Bitten.start, rec, kind) end
    return got
end

---------------------------------------------------------------------------
-- Told, or not
---------------------------------------------------------------------------

-- Would they tell this one now? who: an id, or your key.
function Bitten.tells(rec, who)
    local b, sick = Bitten.of(rec)
    if b == nil then return false end
    local v = (pe(rec, "honesty") - 50) * Bitten.HONEST + Bond.trust(rec, who) * Bitten.TRUST - (pe(rec, "caution") + pe(rec, "pride") - 100) * Bitten.FEAR
    v = v + min(24, (Places.now() - b.at) / 60) * Bitten.HOUR + sick * sick * Bitten.ILL
    if Party.kin(rec, who) then v = v + 3 end
    return Grey.over(rec, HN.RT.walkState(rec.id), "bitten.tell", v - Bitten.TELL, Bitten.GREY, HN.now())
end

-- What o makes of it: "stay", "apart", "gone" or "over", and how much more than the next.
function Bitten.view(o, rec) return Bitten.weigh(o, rec.id, Health.sick(rec) or 0, rec) end
-- (id: whose bite it is, theirs or your key; rec: nil for you)
function Bitten.weigh(o, id, sick, rec)
    local love, trust = Bond.love(o, id), Bond.trust(o, id)
    local s = {
        stay = 6 + love * 0.9 + (pe(o, "kindness") - 50) * 0.35 + (pe(o, "loyalty") - 50) * 0.35,
        apart = 6 + (pe(o, "caution") - 50) * 0.4 - (pe(o, "nerve") - 50) * 0.2,
        gone = 2 - trust * 0.5 + (pe(o, "caution") - 50) * 0.25 - (pe(o, "kindness") - 50) * 0.45,
        over = (pe(o, "nerve") - 50) * 0.45 - (pe(o, "kindness") - 50) * 0.1 + sick * 8 + (o.sawTurn ~= nil and 10 or 0),
    }
    if Bitten.viewHook ~= nil then HN.tryOnce("bitten.view", Bitten.viewHook, o, rec, s) end
    local st, best, bv, next1 = HN.RT.walkState(o.id), nil, nil, nil
    for _, k in ipairs({ "stay", "apart", "gone", "over" }) do
        local v = s[k] + Grey.own(o, st, "bitten." .. k) * 4
        if bv == nil or v > bv then best, bv, next1 = k, v, bv elseif next1 == nil or v > next1 then next1 = v end
    end
    return best, bv - next1
end

-- o knows from now on. how: "told", "saw", "tended", "ill", "heard".
function Bitten.learn(o, rec, how)
    local b = rec.bite
    if b == nil or b.told[o.id] ~= nil then return nil end
    local v, s = Bitten.view(o, rec)
    b.told[o.id] = { at = Places.now(), how = how, v = v, s = s }
    b.sure = true
    if b.say == o.id then b.say = nil end
    Bitten.count.told = Bitten.count.told + 1
    if Missed.close(o, rec.id, rec.hh) then Mood.strain(o, Bitten.SHOCK) end
    if how ~= "told" and b.hid[o.id] then -- (they could have said so)
        Grudge.add(o, rec.id, Bitten.LIE * (0.4 + pe(o, "honesty") / 100) * Bond.forgive(o, rec.id), nil, { k = "struck", what = "keeping a bite to themselves" })
    elseif how == "told" then Grudge.deed(o, rec.id, "word", nil, { words = "told them the truth about the bite" }) end
    b.hid[o.id] = nil
    did(o, "learns", rec.id, "knows that " .. name(rec) .. " is bitten (" .. how .. "): " .. v)
    Goals.news(o.id)
    return v
end
-- You know.
function Bitten.toldYou(rec, key, how)
    local b = rec.bite
    if b == nil or b.told[key] ~= nil then return false end
    b.told[key] = { at = Places.now(), how = how }
    did(rec, "toldyou", key, how == "told" and "tells you about the bite" or "is bitten, and you know it (" .. how .. ")")
    return true
end

---------------------------------------------------------------------------
-- Hour by hour
---------------------------------------------------------------------------

-- Those with them now who are awake, the closest first.
local function round(rec)
    local l = {}
    for id in pairs(Missed.kin(rec)) do
        local o = Store.get(id)
        if o ~= nil and near(rec, o, Missed.NEAR) and not Needs.asleep(o) then l[#l + 1] = { o = o, v = Bond.love(rec, id) + Bond.trust(rec, id) * 0.3 } end
    end
    table.sort(l, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.o.id < b.o.id end)
    return l
end

function Bitten.hour(id)
    if not Bitten.ON then return end
    local rec = Store.get(id)
    local b = rec ~= nil and rec.bite or nil
    if b == nil or rec.x == nil then return end
    if rec.inf == nil then rec.bite = nil return end
    local sick = Health.sick(rec) or 0
    if not b.sure then
        if sick < 0.25 then return end
        b.sure = true
        did(rec, "fears", nil, "falls ill, and knows now what that scratch was")
    end
    if b.off then return end
    local now, l = Places.now(), round(rec)
    local asleep = Needs.asleep(rec)
    local telling = false
    for i = 1, #l do
        local o = l[i].o
        local t = b.told[o.id]
        if t ~= nil then
            if sick >= 0.7 and not t.again then t.v, t.s = Bitten.view(o, rec) t.again = true end -- (it looks different now)
        elseif sick >= Bitten.SHOWS then Bitten.learn(o, rec, "ill")
        elseif now - b.at < 20 or asleep or telling then
        elseif Bitten.tells(rec, o.id) then
            telling = true -- (one at a time, the closest first)
            if shown(rec, o) then b.say = o.id else Bitten.learn(o, rec, "told") end
        elseif not b.hid[o.id] then
            b.hid[o.id] = true
            Bitten.count.hid = Bitten.count.hid + 1
            did(rec, "hides", o.id, "says nothing to " .. name(o) .. " about the bite")
        end
    end
    -- far from you, word of it goes round the house by itself (near you they say it aloud: HN_Chat)
    for i = 1, #l do
        local o = l[i].o
        local t = b.told[o.id]
        if t ~= nil and now - t.at >= 60 and not Bitten.keeps(o, rec) then
            for j = 1, #l do if b.told[l[j].o.id] == nil and not shown(o, l[j].o) then Bitten.learn(l[j].o, rec, "heard") end end
        end
    end
    for i = 1, #l do
        local o = l[i].o
        local t = b.told[o.id]
        if t ~= nil and HN.tryOnce("bitten.act", Bitten.act, o, rec, b, t, sick, now) == "left" then return end
    end
    if sick >= Bitten.BYE and b.bye == nil and #l > 0 and b.told[l[1].o.id] ~= nil and not asleep and (not shown(rec, l[1].o) or near(rec, l[1].o, 5)) then Bitten.goodbye(rec, l[1].o) end
    if sick >= Bitten.OFF_AT then HN.tryOnce("bitten.offs", Bitten.offs, rec, b, l, sick, now) end
end

-- Does o keep it to themselves? Somebody who stands by them and thinks it is not theirs to tell.
function Bitten.keeps(o, rec)
    local t = rec.bite ~= nil and rec.bite.told[o.id] or nil
    return t ~= nil and t.v == "stay" and pe(o, "loyalty") + (100 - pe(o, "honesty")) > 105
end

-- What o does about it. Small things, and their own.
function Bitten.act(o, rec, b, t, sick, now)
    if t.v == "gone" and now - t.at >= Bitten.OUT_AFTER and not b.want[o.id] and not shown(o, rec) then
        b.want[o.id] = true
        Grudge.add(rec, o.id, 6 * Bond.forgive(rec, o.id), nil, { k = "struck", what = "wanting them gone" })
        did(o, "wants", rec.id, "tells " .. name(rec) .. " to go")
    elseif t.v == "stay" and not shown(o, rec) and (t.sat == nil or now - t.sat >= Bitten.SIT_AGAIN) then
        t.sat = now
        Grudge.deed(rec, o.id, "time")
        Mood.spoke(rec)
    end
    -- they stay, and somebody can't have it: that one goes
    if (t.v == "gone" or t.v == "apart" and sick >= 0.6) and now - t.at >= Bitten.LEAVE_AFTER and (o.party ~= nil and Party.with(o, rec.id) or o.hh ~= nil and o.hh == rec.hh) then
        local best = 0 -- (for the sake of the others they put up with a lot)
        for id in pairs(Missed.kin(o)) do if id ~= rec.id then best = max(best, Bond.love(o, id)) end end
        if o.party ~= nil and Party.isYou(o.party.w) then best = max(best, Bond.love(o, o.party.w)) end
        local v = t.s + sick * 12 - best * 0.5
        if Grey.over(o, HN.RT.walkState(o.id), "bitten.leave", v - Bitten.LEAVE, 5, HN.now()) then
            Bitten.count.left = Bitten.count.left + 1
            Missed.say(o, "bitten.igo", { bitten = tostring(rec.first) })
            if o.party ~= nil then Party.leave(o, "would not go on with somebody who is bitten", true) end
            if o.hh ~= nil and o.hh == rec.hh then House.leave(o, "would not live with somebody who is bitten", true) end
            did(o, "leaves", rec.id, "leaves because of " .. name(rec))
            return "left"
        end
    end
    return nil
end

-- To the closest: goodbye, and what they can use.
function Bitten.goodbye(rec, o)
    local n = 0
    for _, k in ipairs({ "food", "water", "care" }) do
        for _ = 1, Bitten.GIFTS do
            local e = Give.spare(rec, k)
            if e == nil or not Carry.fits(o, e) or not Carry.drop(rec, e) then break end
            Carry.put(o, e)
            n = n + 1
        end
    end
    rec.bite.bye = o.id
    if n > 0 then Grudge.deed(o, rec.id, "gift", nil, { words = "gave them all they had left" }) end
    Missed.say(rec, "bitten.goodbye", { name = tostring(o.first) })
    did(rec, "goodbye", o.id, "says goodbye to " .. name(o) .. (n > 0 and " and gives them " .. n .. " things" or ""))
    return n
end

-- In the night, by themselves: so that nobody has to do it. Weighed.
function Bitten.offs(rec, b, l, sick, now)
    local h = HN.hourOfDay()
    if not (h >= 21 or h < 5) or rec.tv ~= nil or HN.Travel == nil or not HN.Travel.ON or b.yes ~= nil then return false end
    local v = sick * 16 + (pe(rec, "kindness") - 50) * 0.3 + (pe(rec, "loyalty") - 50) * 0.2 + (pe(rec, "nerve") - 50) * 0.15 + (pe(rec, "loner") - 50) * 0.2
    local held = 0
    for id, t in pairs(b.told) do
        local o = Store.get(id)
        if o ~= nil and near(rec, o, Missed.NEAR) then
            if t.v == "gone" then v = v + 12 elseif t.v == "over" then v = v + 7 elseif t.v == "apart" then v = v + 4
            else held = max(held, 6 + Bond.love(rec, id) * 0.4) end
        end
    end
    if #l == 0 and rec.party == nil and rec.hh == nil then return false end -- (alone already)
    if Needs.asleep(rec) and HN.RT.bodies[rec.id] ~= nil then return false end -- (not in their sleep; far away they wake for it)
    v = v + 10 - held
    if not Grey.over(rec, HN.RT.walkState(rec.id), "bitten.off", v - Bitten.OFF, 6, HN.now()) then return false end
    return Bitten.off(rec, "in the night")
end
Bitten.NOTES = {
    "I know what this bite means. I won't have one of you do it. Don't come after me.",
    "I left while you were asleep, or I couldn't have. The food is yours. Be good to each other.",
    "It's got me, and I can feel it. I'd sooner be a long way off. Thank you for everything.",
}
-- They go. by: your key, when it was you who sent them.
function Bitten.off(rec, why, by)
    local Travel, now = HN.Travel, Places.now()
    if Travel == nil then return false end
    local x, y = Travel.ahead(rec, rec.x, rec.y, Bitten.FAR, false, rec.x, rec.y, now)
    if x == nil then return false end
    Bitten.count.off = Bitten.count.off + 1
    local b = rec.bite
    local hx, hy, hz = rec.x, rec.y, rec.z
    if rec.hh ~= nil and rec.home ~= nil then hx, hy, hz = rec.home.x, rec.home.y, rec.home.z end
    if b ~= nil then b.off = true end
    for id in pairs(Missed.kin(rec)) do -- (whoever stays behind has them on their mind)
        local o = Store.get(id)
        if o ~= nil then
            local w = o.with ~= nil and o.with[rec.id] or nil
            if w == nil and near(rec, o, Missed.NEAR) then w = Missed.together(o, rec, now) end
            if w ~= nil then w.left = true end
        end
    end
    if Needs.asleep(rec) and HN.RT.bodies[rec.id] == nil then Needs.wake(rec, Needs.now()) end
    if rec.party ~= nil then Party.leave(rec, "goes off by themselves", true) end
    -- (whoever followed them is not to come: somebody else goes ahead now, or each goes their own way)
    HN.tryOnce("bitten.takeOver", HN.Role.takeOver, rec.id)
    local after = {}
    for _, id in ipairs(Party.of(rec.id) or {}) do after[#after + 1] = id end
    for i = 1, #after do local o = Store.get(after[i]) if o ~= nil and o.party ~= nil and o.party.w == rec.id then Party.leave(o, "is left behind", true) end end
    if rec.hh ~= nil then House.leave(rec, "goes off by themselves", true) end
    rec.home = nil
    if by == nil and HN.Trace ~= nil then
        local day = floor(now / 1440) + 1
        local text = "Day " .. day .. ". " .. Bitten.NOTES[1 + floor(Dice.next01(rec, "bitten.note") * #Bitten.NOTES)] .. "\n\n" .. name(rec)
        HN.tryOnce("bitten.note", HN.Trace.add, { k = "note", x = hx, y = hy, z = hz or 0, at = now, wn = name(rec), title = "Note left by " .. name(rec), text = text })
    end
    Travel.start(rec, "danger", x, y, {}, now).off = true -- (as one who gets away from danger: through the night, too)
    Goals.news(rec.id)
    did(rec, "off", by, "goes off by themselves, " .. why)
    return true
end

---------------------------------------------------------------------------
-- Aloud, among themselves (HN_Chat)
---------------------------------------------------------------------------

local T = Chat.topics
-- the bitten one says it
T[#T + 1] = { name = "bitten", key = "bitten.chat", find = function(p)
    local b = Bitten.of(p.ra)
    if b == nil or b.say ~= p.b or b.told[p.b] ~= nil then return nil end
    local teeth = false
    for _, w in pairs(p.ra.hp or {}) do if type(w) == "table" and w.bi ~= nil then teeth = true end end
    for i = 1, #T do if T[i].name == "bitten" then T[i].key = teeth and "bitten.chat" or "bitten.chatscratch" end end
    return 90, { rec = p.ra }
end, slots = function(p) return { bitten = tostring(p.ra.first) } end,
    news = function(p, it) it.v = Bitten.learn(p.rb, p.ra, "told") return true end,
    answer = function(_, it) return "bitten.re" .. (it.v or "stay") end }
-- somebody who knows says it to somebody who does not
local function whose(o, unknownTo) -- the bitten one o knows of, and the other does not
    for id in pairs(Missed.kin(o)) do
        local x = Store.get(id)
        if x ~= nil and x.bite ~= nil and id ~= unknownTo and Bitten.of(x) ~= nil and x.bite.told[o.id] ~= nil and x.bite.told[unknownTo] == nil and not x.bite.off and not Bitten.keeps(o, x) then return x end
    end
    return nil
end
T[#T + 1] = { name = "bitetale", key = "bitten.tale", find = function(p)
    local x = whose(p.ra, p.b)
    if x == nil or not Missed.close(p.rb, x.id, x.hh) then return nil end
    return 64, { rec = x }
end, slots = function(_, it) return { bitten = tostring(it.rec.first) } end,
    news = function(p, it) it.v = Bitten.learn(p.rb, it.rec, "heard") return true end,
    answer = function(_, it) return "bitten.tale" .. (it.v or "stay") end }
-- somebody who wants them gone says it to their face
T[#T + 1] = { name = "biteout", key = "bitten.out", find = function(p)
    local b = Bitten.of(p.rb)
    local t = b ~= nil and b.told[p.a] or nil
    if t == nil or t.v ~= "gone" or b.want[p.a] or Places.now() - t.at < Bitten.OUT_AFTER then return nil end
    return 58, { rec = p.rb }
end, slots = function(p) return { bitten = tostring(p.rb.first) } end,
    news = function(p)
        p.rb.bite.want[p.a] = true
        Grudge.add(p.rb, p.a, 6 * Bond.forgive(p.rb, p.a), nil, { k = "struck", what = "wanting them gone" })
        did(p.ra, "wants", p.b, "tells " .. name(p.rb) .. " to go")
        return true
    end, re = "bitten.outre" }

---------------------------------------------------------------------------
-- What you can watch: they sit with them, or keep clear of them
---------------------------------------------------------------------------

-- The bitten one this survivor is with and knows about, near enough to see: body, record, what they know.
function Bitten.beside(rec, st)
    if not Bitten.ON or st == nil or st.ppl == nil then return nil end
    for id, e in pairs(st.ppl) do
        local x = Store.get(id)
        if x ~= nil and x.bite ~= nil and x.bite.told[rec.id] ~= nil and x.inf ~= nil and HN.RT.bodies[id] ~= nil and HN.now() - e.at < 60000 and Party.kin(rec, id) then return HN.RT.bodies[id], x, x.bite.told[rec.id] end
    end
    return nil
end
local function busyElse(st) return st.asleep or st.fleeing or st.talk ~= nil end
Goals.add({
    name = "sitwith", kind = "company", word = "company", keep = 5,
    score = function(rec, st, nowMin)
        local b, _, t = Bitten.beside(rec, st)
        if b == nil or t.v ~= "stay" or busyElse(st) or t.sat ~= nil and nowMin - t.sat < Bitten.SIT_AGAIN then return 0 end
        return Bitten.SCORE.sit
    end,
    own = function(body, rec, st, g, now)
        local ob, x, t = Bitten.beside(rec, st)
        g.rec, g.onBody = rec, body
        if ob == nil then return "finds them gone" end
        local ox, oy, oz = ob:getX(), ob:getY(), floor(ob:getZ())
        local d2 = HN.dist2(body:getX(), body:getY(), ox, oy)
        if d2 <= 2.4 * 2.4 and floor(body:getZ()) == oz then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            if g.there == nil then
                g.there, t.sat = now, Places.now()
                Bitten.count.sat = Bitten.count.sat + 1
                HN.tryOnce("bitten.face", function() body:faceLocationF(ox, oy) end)
                Missed.say(rec, "bitten.sit", { bitten = tostring(x.first) })
                if not x.you then
                    Grudge.deed(x, rec.id, "time")
                    Mood.spoke(x)
                end
                did(rec, "sits", x.id, "sits with " .. name(x))
            elseif now - g.there > Bitten.SIT_MS then return "has sat with " .. name(x) end
            return nil
        end
        if g.there ~= nil then return "lets " .. name(x) .. " be" end
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
            g.goAt, g.tries = now, (g.tries or 0) + 1
            if g.tries > 5 then t.sat = Places.now() return "can't get to " .. name(x) end
            local d = max(0.1, sqrt(d2))
            local sq = Body.findFreeSquare(floor(ox + (body:getX() - ox) / d * 1.5), floor(oy + (body:getY() - oy) / d * 1.5), oz, 0, 1)
            if sq ~= nil then Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to sit with somebody") end
        end
        return nil
    end,
    ownStop = function(g) if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end end,
    setOut = function() return "goes to sit with somebody who is bitten" end,
})
Goals.add({
    name = "keepclear", kind = "company", word = "some room", keep = 3,
    score = function(rec, st, nowMin, x, y)
        local b, _, t = Bitten.beside(rec, st)
        if b == nil or t.v ~= "apart" and t.v ~= "gone" or busyElse(st) or rec.goalX ~= nil and st.goal == nil then return 0 end
        if HN.dist2(x, y, b:getX(), b:getY()) > (st.goal ~= nil and st.goal.name == "keepclear" and Bitten.CLEAR_TO or Bitten.CLEAR) ^ 2 then return 0 end
        return Bitten.SCORE.clear
    end,
    own = function(body, rec, st, g, now)
        local ob, x = Bitten.beside(rec, st)
        g.rec, g.onBody = rec, body
        if ob == nil then return "has room enough" end
        local bx, by, ox, oy = body:getX(), body:getY(), ob:getX(), ob:getY()
        local d = sqrt(HN.dist2(bx, by, ox, oy))
        if d >= Bitten.CLEAR_TO - 1 or g.at ~= nil and now - g.at > 9000 then
            HN.tryOnce("bitten.watch", function() body:faceLocationF(ox, oy) end)
            return "keeps clear of " .. name(x)
        end
        if g.at == nil then
            g.at = now
            local k = max(0.1, d)
            local sq = Body.findFreeSquare(floor(ox + (bx - ox) / k * Bitten.CLEAR_TO), floor(oy + (by - oy) / k * Bitten.CLEAR_TO), floor(body:getZ()), 0, 2)
            if sq == nil then return "has nowhere to go" end
            did(rec, "clear", x.id, "moves away from " .. name(x))
            Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to keep clear")
        end
        return nil
    end,
    ownStop = function(g) if g.rec ~= nil and g.rec.goalX ~= nil then Walk.halt(g.onBody, g.rec) end end,
    setOut = function() return "moves off" end,
})

-- Whoever sees to the wound sees what it is.
local tended = Tend.done
Tend.done = function(id, a, H, who, doctor, whom)
    local rec = Store.get(id)
    local ok, why = tended(id, a, H, who, doctor, whom)
    if ok and rec ~= nil and rec.bite ~= nil and rec.bite.sure and rec.hp ~= nil and rec.hp[a.i] ~= nil and rec.hp[a.i].bi ~= nil then
        local o = Store.get(who)
        if o ~= nil then HN.tryOnce("bitten.tended", Bitten.learn, o, rec, "tended") else Bitten.toldYou(rec, who, "seen") end
    end
    return ok, why
end

---------------------------------------------------------------------------
-- You (writing/people.txt, family bitten; and what was written before: feelings.bite, meeting.bitten)
---------------------------------------------------------------------------

local function mine(c) return Bitten.of(c.rec) end
local function yourOwn(c) return Thread.fact(c, "together") or Thread.fact(c, "housemate") end
Thread.facts["bitten.told"] = function(c) local b = mine(c) return b ~= nil and b.told[c.who] ~= nil end
Thread.facts["bitten.open"] = function(c) return Thread.fact(c, "bitten.told") or Thread.fact(c, "they.bitten") and Thread.fact(c, "they.trust") end
Thread.facts["bitten.scratch"] = function(c) return mine(c) ~= nil and not Thread.fact(c, "they.bitten") end -- (it was only a scratch)
-- (asked of themselves once in three hours, not at every look)
Thread.facts["bitten.tells"] = function(c)
    local b = mine(c)
    if b == nil or b.told[c.who] ~= nil or not (yourOwn(c) or Thread.fact(c, "they.trust")) then return false end
    local k = floor(c.min / 180)
    if b.yk ~= k then
        b.yk, b.yt = k, Bitten.tells(c.rec, c.who) or nil
        if not b.yt then b.hid[c.who] = true end
    end
    return b.yt == true
end
Thread.facts["bitten.asks"] = function(c)
    local b, sick = mine(c)
    return b ~= nil and b.told[c.who] ~= nil and b.asked == nil and sick >= Bitten.ASKS and Thread.fact(c, "they.trust")
end
Thread.facts["bitten.promised"] = function(c) local b = mine(c) return b ~= nil and b.yes == c.who end
Thread.facts["bitten.alone"] = function(c) -- (nobody but you knows)
    local b = mine(c)
    if b == nil then return false end
    for k in pairs(b.told) do if k ~= c.who and Store.get(k) ~= nil then return false end end
    return true
end
Thread.facts["bitten.goes"] = function(c) return Bitten.readyToGo(c.rec, c.who) end
-- would they go when you say so, or beg?
function Bitten.readyToGo(rec, who)
    return (pe(rec, "kindness") + pe(rec, "loyalty") + pe(rec, "nerve") + pe(rec, "pride")) / 4 >= 50
end
-- somebody of yours is bitten, this one knows, and you do not
local function other(c)
    local t = c.st.talk
    if t ~= nil and t.bitten ~= nil then return Store.get(t.bitten) end
    local x = whose(c.rec, c.who)
    if x == nil or not (Party.kin(x, c.who) or Talk.knowsName(x, c.player)) then return nil end
    if t ~= nil then t.bitten = x.id end
    return x
end
Thread.facts["bitten.other"] = function(c) return Bitten.ON and yourOwn(c) and other(c) ~= nil end
local function view(k) return function(c) local x = other(c) return x ~= nil and x.bite ~= nil and x.bite.told[c.id] ~= nil and x.bite.told[c.id].v == k end end
Thread.facts["view.stay"] = view("stay")
Thread.facts["view.apart"] = view("apart")
Thread.facts["view.gone"] = view("gone")
Thread.facts["view.over"] = view("over")
Thread.slots["bitten"] = function(c) local x = other(c) return x ~= nil and tostring(x.first) or nil end
Thread.effects["bitten"] = function(c, word)
    local rec, who = c.rec, c.who
    if word == "told" then Bitten.toldYou(rec, who, "told")
    elseif word == "heard" then
        local x = other(c)
        if x ~= nil then Bitten.toldYou(x, who, "heard") end
    elseif word == "keep" then -- you say that they stay: whoever can't have it thinks worse of you
        local x = other(c)
        local t = x ~= nil and x.bite ~= nil and x.bite.told[c.id] or nil
        if t == nil then return end
        if t.v == "gone" then Grudge.add(rec, who, 3 * Bond.forgive(rec, who), nil, { k = "struck", what = "keeping somebody who is bitten" })
        elseif t.v == "stay" then Bond.deed(rec, who, "word", "you") end
        did(rec, "keep", x.id, "is told that " .. name(x) .. " stays")
    elseif word == "yes" or word == "no" then
        local b = mine(c)
        if b == nil then return end
        b.asked, b.yes = true, word == "yes" and who or nil
        if word == "yes" then Bond.deed(rec, who, "word", "you", nil, nil, { v = 6, words = "promised to see to it" }) end
        did(rec, "asked", who, word == "yes" and "has your word that they will not get up" or "is told that you can't promise it")
    elseif word == "go" then Bitten.sent[c.id] = who end -- (once the talk is over)
end
Bitten.sent = {}
-- You have sent them away: they go, and whoever loves them has not forgotten it.
function Bitten.sendOff(rec, who)
    local along = {}
    for id in pairs(Missed.kin(rec)) do
        local o = Store.get(id)
        local t = o ~= nil and rec.bite ~= nil and rec.bite.told[id] or nil
        if o ~= nil and near(rec, o, Missed.NEAR * 2) then
            local love = Bond.love(o, rec.id)
            if t ~= nil and t.v == "stay" or love >= 10 then
                Grudge.add(o, who, (5 + love * 0.2) * Bond.forgive(o, who), nil, { k = "struck", what = "sending " .. name(rec) .. " away to die" })
                -- one who would not leave them goes along
                if o.party ~= nil and Party.isYou(o.party.w) and Grey.over(o, HN.RT.walkState(id), "bitten.with", love + (pe(o, "loyalty") - 50) * 0.3 - Bond.love(o, who) - 6, 4, HN.now()) then
                    Party.leave(o, "goes with " .. name(rec), true)
                    Missed.say(o, "bitten.igotoo", { bitten = tostring(rec.first) })
                    did(o, "goestoo", rec.id, "goes with " .. name(rec))
                    along[#along + 1] = id
                end
            elseif t ~= nil and t.v == "gone" then Bond.deed(o, who, "word", "you") end
        end
    end
    if not Bitten.off(rec, "sent by you", who) then return false end
    for i = 1, #along do if Store.get(along[i]) ~= nil then Party.join(Store.get(along[i]), rec.id, "love") end end
    return true
end

local begins = Thread.beginHook
Thread.beginHook = function(c, id)
    if begins ~= nil then begins(c, id) end
    if (id == "feelings.bite" or id == "meeting.bitten") and Bitten.of(c.rec) ~= nil then
        if Thread.fact(c, "bitten.open") then Bitten.toldYou(c.rec, c.who, "told") else c.rec.bite.hid[c.who] = true end
    end
end

---------------------------------------------------------------------------
-- Joined up, as a world starts
---------------------------------------------------------------------------

function Bitten.join()
    -- Going off to be away from the others comes before bed, food and everything (HN_Travel's goal).
    local g = Goals.byName.travel
    if g ~= nil and not g.__bitten then
        g.__bitten = true
        local score = g.score
        g.score = function(rec, st, nowMin, x, y)
            local v = score(rec, st, nowMin, x, y)
            return v > 0 and rec.tv ~= nil and rec.tv.off and Bitten.SCORE.off or v
        end
    end
    -- Told to wait here: a few steps to sit with somebody, or away from them, is still waiting here.
    g = Goals.byName.company
    if g ~= nil and not g.__bitten then
        g.__bitten = true
        local score = g.score
        g.score = function(rec, st, nowMin, x, y)
            local v = score(rec, st, nowMin, x, y)
            local s = v > 0 and rec.party ~= nil and rec.party.stay or nil
            if s == nil then return v end
            local b = Bitten.beside(rec, st)
            if b == nil or HN.dist2(b:getX(), b:getY(), s.x, s.y) > Bitten.WAIT_R * Bitten.WAIT_R then return v end
            return min(v, Bitten.SCORE.clear - 4)
        end
    end
    if Talk.__bitten then return end
    Talk.__bitten = true
    local finish = Talk.finish
    Talk.finish = function(id, why)
        finish(id, why)
        local who, rec = Bitten.sent[id], Store.get(id)
        Bitten.sent[id] = nil
        if who ~= nil and rec ~= nil then HN.tryOnce("bitten.sent", Bitten.sendOff, rec, who) end
    end
end
Events.OnGameStart.Add(function() Bitten.sent, Bitten.last = {}, nil HN.tryOnce("bitten.join", Bitten.join) end)

function Bitten.describe(rec)
    local b, sick = Bitten.of(rec)
    if b == nil then return nil end
    local n = 0
    for _ in pairs(b.told) do n = n + 1 end
    return "Bitten, " .. HN.round(sick * 100) .. " in 100 of the way; " .. (n == 0 and "has told nobody" or n .. " know")
end

HN.Sched:onClock("hour", "bitten.hour", Bitten.hour, true)

return Bitten
