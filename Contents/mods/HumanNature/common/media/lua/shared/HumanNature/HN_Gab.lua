-- HN_Gab.lua (v0.3.1): a talk between two survivors that develops by itself.
--
-- Joe, 2026-12-24: "Two survivors start talking about food. One mentions they haven't eaten properly
-- in days. The other remembers seeing someone hoarding canned goods. They start discussing who might
-- have supplies. One gets uncomfortable because they're friends with that person. The conversation
-- shifts into trust, loyalty, and group politics. Nobody needed to trigger a special scripted
-- encounter. The conversation developed naturally."
--
-- There is no script. There are beats: one thing one person can say. A beat knows three things:
--   may   what has to be true for me to say it to you now, and how much I would (nil: I can't)
--   next  which beats it leaves open: for you to answer with, or for me to go on with (own = true)
--   does  what it changes, for real
-- After each beat the one whose turn it is weighs what is open by who they are, what they need, what
-- they know, and what the one spoken of is to them. The likeliest is said. Nobody, no beat either,
-- knows where it is going.
--
-- What they know of others is what they saw (Gab.saw): somebody eating, putting food away, taking it
-- out. Only who was looking, and it wears off (Gab.KEEP).
--
-- It ends when no beat fits, or when one of them would rather be elsewhere (HN_Flow.margin, the same
-- sum as with you): they say why, and go.
--
-- What is left behind, all of it in things that were there already:
--   trust between the two, up or down          (Grudge)
--   the one spoken of hears of it from a friend (rec.warn: told when they next talk, HN_Chat)
--   a hungry one goes and asks                  (rec.askOf: asked when they next meet; HN_Give decides)
--   one is tempted to take, or talked out of it (rec.tempt: HN_Feud.mayTake)
--   food really handed over                     (st.help, HN_Tend)
--
-- An add-on adds a beat to Gab.beats and names it in the "next" of another; its words are said by
-- the name gab.<beat>.
--
-- Call rate: Gab.next once per line said, one every three seconds or so while two talk near you (a
-- dozen compares). Gab.saw when somebody eats or stores food in sight of others. Nothing else.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Give = require "HumanNature/HN_Give"

local Gab = {}
HN.Gab = Gab

Gab.ON = true
Gab.KEEP = 3 * 1440           -- game minutes: what they saw somebody have
Gab.PLENTY = 2                -- seen with food so often: they have plenty
Gab.FRIEND = 10               -- trust from which somebody is a friend
Gab.LUCK = 12                 -- points of chance in what is said next
Gab.FOOD = { eat = true }
Gab.FILL = 3                  -- each line fills them a little (HN_Flow)
Gab.MOST = 14                 -- lines, at the very most
Gab.MIND = 2.5                -- agreeing, or not: points of trust
Gab.TEMPT, Gab.TEMPT_MIN = 14, 2 * 1440 -- points of kindness, for so long

local function pe(m, what) return Traits.personality(m.rec, what) end
local function trust(m, id) return Bond.trust(m.rec, id) end
local function friend(m, id) return id ~= nil and (Party.kin(m.rec, id) or trust(m, id) >= Gab.FRIEND) end
local function hungry(m) return Needs.level(m.rec, "hunger") end
local function first(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or nil end

---------------------------------------------------------------------------
-- What they saw
---------------------------------------------------------------------------

-- id ate, put food away or took it out: whoever sees them now knows they have some. n: 1, more for a load.
function Gab.saw(id, n)
    local now = Places.now()
    for oid, _ in pairs(HN.RT.bodies) do
        local o, ost = Store.get(oid), HN.RT.walk[oid]
        if oid ~= id and o ~= nil and ost ~= nil and not ost.asleep and Meet.sees(ost, id) then
            o.has = o.has or {}
            local h = o.has[id]
            if h == nil or now - h.at > Gab.KEEP then h = { n = 0 } o.has[id] = h end
            h.n, h.at = math.min(6, h.n + (n or 1)), now
        end
    end
end
-- Somebody I know to have plenty, who is neither of us: the one I am surest of.
function Gab.whoHas(m, not1)
    local best, bestN = nil, Gab.PLENTY - 0.01
    for id, h in pairs(m.rec.has or {}) do
        if Places.now() - h.at > Gab.KEEP or Store.get(id) == nil then m.rec.has[id] = nil break end
        if id ~= not1 and id ~= m.id and h.n > bestN then best, bestN = id, h.n end
    end
    return best
end

---------------------------------------------------------------------------
-- What it leaves behind
---------------------------------------------------------------------------

local function nearer(m, you, k) Grudge.deed(m.rec, you.id, "word", nil, { v = Gab.MIND * (k or 1), words = "saw it the same way" }) end
local function further(m, you, k) Grudge.add(m.rec, you.id, Gab.MIND * (k or 1) * Bond.forgive(m.rec, you.id), nil, { k = "struck", what = "how they spoke of others" }) end
local function tempt(m, who, v) m.rec.tempt = m.rec.tempt or {} m.rec.tempt[who] = { v = v, at = Places.now() } end
-- For HN_Feud.mayTake: points off their scruples about this one's things; under 0: more of them.
function Gab.tempted(rec, who)
    local t = rec.tempt ~= nil and rec.tempt[who] or nil
    if t == nil or Places.now() - t.at > Gab.TEMPT_MIN then return 0 end
    return t.v
end

---------------------------------------------------------------------------
-- The beats
---------------------------------------------------------------------------

local B = {}
Gab.beats = B

-- Food -------------------------------------------------------------------
B.hungry = { open = true, next = { "offer", "hoarder", "metoo", "cantHelp" },
    may = function(m) local lv = hungry(m) return lv >= 1 and 13 + lv * 13 or nil end } -- (Hungry: before any gossip)
B.offer = { next = { "grateful" },
    may = function(m, you)
        local e = Give.would(m.rec, m.st, you.id, "food", math.min(1, hungry(you) * 0.35))
        m.e = e
        return e ~= nil and 34 + (pe(m, "kindness") - 50) * 0.2 or nil
    end,
    does = function(m, you) if m.st.help == nil and m.e ~= nil then m.st.help = { id = you.id, kind = "give", e = m.e, at = HN.now() } end end }
B.grateful = { next = {}, may = function() return 20 end, does = function(m, you) nearer(m, you) end }
B.hoarder = { next = { "friendOf", "takeIt", "askThem", "unfair", "wonder" },
    may = function(m, you, g)
        local who = Gab.whoHas(m, you.id)
        if who == nil then return nil end
        -- (a friend's cupboard is not talked about)
        if friend(m, who) and not friend(m, you.id) then return nil end
        return 26 + trust(m, you.id) * 0.3 - (Party.kin(m.rec, who) and 12 or 0), who
    end }
B.metoo = { next = { "hoarder", "stick", "weary" }, may = function(m) return hungry(m) >= 1 and 18 or nil end }
B.cantHelp = { next = { "weary", "stick" }, may = function() return 8 end }
B.weary = { next = {}, may = function() return 5 end }
-- They talk about whoever it is
B.friendOf = { next = { "onlySaw", "pushBack", "whoShares", "toldYou", "letBe" },
    may = function(m, _, g) return friend(m, g.third) and 40 or nil end,
    does = function(m, you) further(m, you, 0.4) end }
B.onlySaw = { next = { "letBe", "askThem", "torn" }, may = function(m, _, g) return g.food and 14 + (pe(m, "caution") - 50) * 0.2 + (pe(m, "kindness") - 50) * 0.15 or nil end }
B.pushBack = { next = { "wouldTell", "loyal", "torn" },
    may = function(m, _, g) return g.food and hungry(m) >= 1 and 12 + (pe(m, "temper") - 50) * 0.25 + (pe(m, "pride") - 50) * 0.15 or nil end, does = function(m, you) further(m, you) further(you, m) end }
B.whoShares = { next = { "loyal", "torn" }, may = function(m, _, g) return g.food and 13 - (pe(m, "loyalty") - 50) * 0.1 + (pe(m, "nerve") - 50) * 0.1 or nil end }
B.loyal = { next = { "envy", "letBe" }, may = function(m, _, g) return friend(m, g.third) and 10 + math.min(20, trust(m, g.third)) + (pe(m, "loyalty") - 50) * 0.25 or nil end,
    -- (somebody who stands by their friends: worth something, to one who would do the same)
    does = function(m, you) if pe(you, "loyalty") >= 40 then nearer(you, m, 0.8) else further(you, m, 0.5) end end }
B.torn = { next = { "trustYou", "askThem", "letBe" }, may = function(m, _, g) return friend(m, g.third) and 16 - (pe(m, "loyalty") - 50) * 0.25 or nil end }
B.envy = { next = {}, may = function(m) return 11 + (pe(m, "loner") - 50) * 0.1 end }
B.wonder = { next = { "sawIt" }, may = function() return 11 end }
B.sawIt = { next = { "askThem", "takeIt", "unfair", "letBe" }, may = function() return 15 end }
B.unfair = { next = { "ownIt", "splitIt", "strong", "askThem" }, may = function(m) return 13 + (pe(m, "temper") - 50) * 0.15 + hungry(m) * 3 end }
-- What to do about it
B.askThem = { next = { "goodIdea", "theyWont", "ownIt" },
    may = function(m, _, g)
        if g.third == nil or hungry(m) < 1 and hungry(g.o) < 1 then return nil end
        return 14 + (pe(m, "honesty") - 50) * 0.2 + (pe(m, "kindness") - 50) * 0.1 + (friend(m, g.third) and 8 or 0)
    end,
    does = function(m, _, g) if hungry(m) >= 1 then m.rec.askOf = { who = g.third, at = Places.now() } end end }
B.goodIdea = { next = {}, may = function(m) return 14 + (pe(m, "kindness") - 50) * 0.15 end, does = function(m, you) nearer(m, you) nearer(you, m) end }
B.theyWont = { next = { "takeIt", "strong", "letBe" }, may = function(m, _, g) return 10 - math.min(15, trust(m, g.third) * 0.5) - (pe(m, "trust") - 50) * 0.2 end }
B.takeIt = { next = { "imIn", "wouldTell", "wrong", "ownIt" },
    may = function(m, _, g)
        if g.third == nil or friend(m, g.third) then return nil end
        local v = 6 + hungry(m) * 8 - (pe(m, "honesty") - 50) * 0.35 - (pe(m, "kindness") - 50) * 0.2
        return v > 0 and v or nil
    end,
    does = function(m, _, g) tempt(m, g.third, Gab.TEMPT) end }
B.imIn = { next = {}, may = function(m, _, g)
        if friend(m, g.third) then return nil end
        local v = 2 + hungry(m) * 8 - (pe(m, "honesty") - 50) * 0.35
        return v > 0 and v or nil
    end, does = function(m, you, g) tempt(m, g.third, Gab.TEMPT) nearer(m, you) nearer(you, m) end }
B.wrong = { next = { "rules", "takeBack" }, may = function(m) return 12 + (pe(m, "honesty") - 50) * 0.4 end, does = function(m, you) further(m, you) end }
B.wouldTell = { next = { "trustYou", "takeBack" },
    may = function(m, _, g) return friend(m, g.third) and 22 + (pe(m, "loyalty") - 50) * 0.2 or nil end,
    does = function(m, you, g) m.rec.warn = m.rec.warn or {} m.rec.warn[g.third] = { by = you.id, at = Places.now() } further(m, you) end }
B.takeBack = { next = { "letBe" }, may = function(m, you) return 10 + (pe(m, "kindness") - 50) * 0.2 + trust(m, you.id) * 0.3 end,
    does = function(m, _, g) if g.third ~= nil then tempt(m, g.third, -Gab.TEMPT) end end }
-- Whose is it, and who says so
B.rules = { next = { "ownIt", "splitIt", "strong", "stick" }, may = function(m) return 10 + (pe(m, "pride") - 50) * 0.25 + (pe(m, "temper") - 50) * 0.1 end }
B.ownIt = { next = { "agree", "differ" }, may = function(m) return 12 + (pe(m, "honesty") - 50) * 0.25 end, view = "own" }
B.splitIt = { next = { "agree", "differ" }, may = function(m) return 12 + (pe(m, "kindness") - 50) * 0.3 + hungry(m) * 2 end, view = "split" }
B.strong = { next = { "agree", "differ" }, may = function(m) return 8 + (pe(m, "ambition") - 50) * 0.3 - (pe(m, "kindness") - 50) * 0.2 end, view = "strong" }
-- (do I see it that way? what I would have said myself)
local function mine(m, view) return B[view == "own" and "ownIt" or view == "split" and "splitIt" or "strong"].may(m) end
B.agree = { next = { "stick" }, may = function(m, _, g) return g.view ~= nil and 6 + mine(m, g.view) * 0.7 or nil end, does = function(m, you) nearer(m, you) nearer(you, m) end }
B.differ = { next = { "trustYou", "stick", "letBe" }, may = function(m, _, g) return g.view ~= nil and 24 - mine(m, g.view) * 0.8 or nil end, does = function(m, you) further(m, you, 0.6) end }
-- You and me
B.trustYou = { next = { "canTrust", "dontMakeMe" }, may = function(m, you) return 12 + (pe(m, "caution") - 50) * 0.1 + trust(m, you.id) * 0.2 end }
B.canTrust = { next = {}, may = function(m, you) return 9 + trust(m, you.id) * 0.6 + (pe(m, "loyalty") - 50) * 0.2 end,
    does = function(m, you, g)
        nearer(you, m, 1.4)
        -- (and so the friend is not told after all)
        if m.rec.warn ~= nil and g.third ~= nil and m.rec.warn[g.third] ~= nil and m.rec.warn[g.third].by == you.id then m.rec.warn[g.third] = nil end
    end }
B.dontMakeMe = { next = { "letBe" }, may = function(m, you) return 12 - trust(m, you.id) * 0.3 end, does = function(m, you) further(you, m, 0.6) end }
B.stick = { next = { "together", "alone" }, may = function(m, you) return 9 + trust(m, you.id) * 0.3 - (pe(m, "loner") - 50) * 0.2 end }
B.together = { next = {}, may = function(m, you) return 10 + trust(m, you.id) * 0.4 - (pe(m, "loner") - 50) * 0.2 end, does = function(m, you) nearer(m, you) nearer(you, m) end }
B.alone = { next = {}, may = function(m) return 10 + (pe(m, "loner") - 50) * 0.35 end }
B.letBe = { next = {}, may = function() return 9 end }
-- Somebody who can't be trusted ---------------------------------------------
B.badWord = { open = true, next = { "friendOf", "sameHere", "whatDid" },
    may = function(m, you)
        local best, v = nil, 6
        for who in pairs(m.rec.gr or {}) do
            local bad = Grudge.level(m.rec, who) - Grudge.goodLevel(m.rec, who)
            if who ~= you.id and Store.get(who) ~= nil and bad > v and not Party.kin(m.rec, who) then best, v = who, bad end
        end
        if best == nil then return nil end
        return 14 + math.min(16, v * 0.5) + trust(m, you.id) * 0.2, best
    end }
B.sameHere = { next = { "keepClear", "stick" }, may = function(m, _, g) local v = Grudge.level(m.rec, g.third) - Grudge.goodLevel(m.rec, g.third) return v >= 4 and 16 + math.min(14, v * 0.5) or nil end, does = function(m, you) nearer(m, you) nearer(you, m) end }
B.whatDid = { next = { "toldYou" }, may = function(m, _, g) return not friend(m, g.third) and 15 or nil end }
B.toldYou = { next = { "keepClear", "twoSides" }, may = function(m, _, g) return not g.food and 20 or nil end,
    does = function(m, you, g) HN.Chat.hear(you.rec, m.id, g.third, -(Grudge.level(m.rec, g.third) - Grudge.goodLevel(m.rec, g.third))) end }
B.keepClear = { next = {}, may = function(m, _, g) return not friend(m, g.third) and 12 + (pe(m, "caution") - 50) * 0.2 or nil end }
B.twoSides = { next = { "letBe", "stick" }, may = function(m, _, g) return 11 + (pe(m, "kindness") - 50) * 0.2 + (pe(m, "honesty") - 50) * 0.1 + (friend(m, g.third) and 10 or 0) end }
-- Somebody who died -----------------------------------------------------------
B.missThem = { open = true, next = { "missToo", "sorryFor" },
    may = function(m, _, g)
        local x = HN.Folk ~= nil and HN.Folk.gone(m.rec) or nil
        if x == nil or not x.close or Places.now() - x.at > 14 * 1440 then return nil end
        return 15 + (pe(m, "kindness") - 50) * 0.1, nil, x.name
    end }
B.missToo = { next = { "whoNext", "together" }, may = function(m, _, g)
        for _, x in ipairs(m.rec.gone or {}) do if x.name == g.name then return 30 end end
        return nil
    end, does = function(m, you) nearer(m, you) nearer(you, m) end }
B.sorryFor = { next = { "thanksFor" }, may = function(m) return 14 + (pe(m, "kindness") - 50) * 0.2 end, does = function(m, you) nearer(you, m) end }
B.thanksFor = { next = { "whoNext" }, may = function() return 14 end }
B.whoNext = { next = { "stick", "weary", "together" }, may = function(m) return 10 - (pe(m, "nerve") - 50) * 0.2 end }

---------------------------------------------------------------------------
-- A talk
---------------------------------------------------------------------------

local function one(id) return { id = id, rec = Store.get(id), st = HN.RT.walkState(id), body = HN.RT.bodies[id] } end

local function weigh(name, m, you, g)
    local b = B[name]
    if b == nil or g.said[name] then return nil end
    local v, third, who = HN.tryOnce("gab." .. name, b.may, m, you, g)
    if type(v) ~= "number" then return nil end
    return v + ZombRand(Gab.LUCK), third, who
end
local function best(list, m, you, g)
    local name, bv, third, who = nil, nil, nil, nil
    for i = 1, #list do
        local v, t, w = weigh(list[i], m, you, g)
        if v ~= nil and v > 0 and (bv == nil or v > bv) then name, bv, third, who = list[i], v, t, w end
    end
    return name, bv, third, who
end

-- Has a something to open with, to b? The beat, how much it presses, and the talk to be; or nil.
function Gab.open(a, b)
    if not Gab.ON then return nil end
    local m, you = one(a), one(b)
    if m.rec == nil or you.rec == nil then return nil end
    local g = { a = m, b = you, o = you, said = {}, n = 0 }
    local opens = {}
    for name, x in pairs(B) do if x.open then opens[#opens + 1] = name end end
    table.sort(opens)
    local name, v, third, who = best(opens, m, you, g)
    if name == nil then return nil end
    g.third, g.name, g.ready, g.food = third, who, name, name == "hungry"
    return name, v, g
end

-- What is said next: { who = id, thought = "gab.x", things }, or nil when it is over (and why somebody
-- would rather go). What it changes is done as it is said.
function Gab.next(g)
    local name, m, you = g.ready, nil, nil
    g.ready = nil
    if name ~= nil then m, you = g.a, g.b
    else
        if g.n >= Gab.MOST then return nil end
        local last = B[g.last]
        m, you = g.o, g.m -- (whose turn: the other's)
        g.o = you
        -- (would they rather be elsewhere?)
        -- (talking of who has food is looking for food: hunger does not take them away from that)
        local margin, why = HN.Flow.margin(m.body, m.rec, m.st, you.id, g.food and Gab.FOOD or nil)
        if margin < 0 then return nil, m.id, why end
        local third, who
        name, _, third, who = best(last.next, m, you, g)
        if name == nil then return nil end
        if third ~= nil then g.third = third end
        if who ~= nil then g.name = who end
    end
    local b = B[name]
    g.said[name], g.last, g.m, g.o, g.n = true, name, m, you, g.n + 1
    if b.view ~= nil then g.view = b.view end
    if b.does ~= nil then HN.tryOnce("gab.does." .. name, b.does, m, you, g) end
    HN.Flow.fill(m.rec, Gab.FILL)
    return { who = m.id, thought = "gab." .. name, things = { name = tostring(you.rec.first), other = g.third ~= nil and first(g.third) or nil, gone = g.name } }
end

return Gab
