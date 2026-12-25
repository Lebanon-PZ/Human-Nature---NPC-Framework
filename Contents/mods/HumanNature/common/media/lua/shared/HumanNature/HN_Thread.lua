-- HN_Thread.lua (v0.2.110, dialogue-plan.md D2): the talk engine.
--
-- What there is to talk about is never a fixed menu. It is gathered at that moment from what is
-- true. A thread is one thing to talk about: a small tree of steps, as data (HN_TalkData.lua,
-- built from the writing folder by tools/talk.lua). It says what must be true for it to come up,
-- how much it presses, and how long before it can come up again. This file knows how to ask
-- whether something is true (facts), what a real thing is called (slots), and what a line can
-- do (effects); how to put the list in order; and how to go from step to step. HN_Talk keeps
-- the person standing there and hands the window what to show.
--
-- The list you get: the Thread.TOP that press most, "Something else..." for the next ones when
-- there are more, and goodbye. In the middle of a thread: its own answers, two to four.
--
-- A thread done is done for a while: rec.tk[id] = the game minute it was last had (saved).
--
-- Nothing happens on a matched word. A line can only do what is in Thread.effects, each through
-- the verbs the rest of the mod has.
--
-- Doors for later stages and add-ons: Thread.facts, Thread.slots, Thread.effects take new
-- names; Thread.add(data) brings new threads and wordings, checked first (HN_TalkCheck): a
-- broken one is named in the console and left out.
--
-- Call rate: the list is gathered when the window opens and after each answer: each thread
-- asks its facts, most stop at the first. A fact is a read of something already kept, asked
-- once per gathering. No timer.
--
-- Game calls (javap, 42.23): ClimateManager isRaining, isSnowing, getFogIntensity,
-- getAirTemperatureForCharacter; IsoGameCharacter.isOutside; ISO direction words are ours.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Check = require "HumanNature/HN_TalkCheck"

local Thread = {}
HN.Thread = Thread

Thread.TOP = 3         -- so many things to talk about at once
Thread.TRUST = 12      -- trust from which somebody tells you things of their own
Thread.HURT = 75       -- health under this shows
Thread.SLIGHT = 1.5    -- an unkind word, held against you
Thread.VOICES = { "terse", "warm", "dry", "nervous", "blunt", "careful", "talkative", "cold" }
-- (v0.2.120) What is written in three voices only is said by the nearest of the three.
Thread.NEAR = { terse = "plain", warm = "sweet", dry = "plain", nervous = "sweet", blunt = "rough", careful = "plain", talkative = "sweet", cold = "rough" }
function Thread.voiceOf(count, voice)
    if count == nil or count[voice] ~= nil then return voice end
    local near = Thread.NEAR[voice]
    if near ~= nil and count[near] ~= nil then return near end
    return "any"
end

Thread.facts, Thread.slots, Thread.effects = {}, {}, {}
Thread.data = { threads = {}, count = {}, slots = {}, own = {} }

---------------------------------------------------------------------------
-- Facts. fn(c) -> true or false. c: { id, rec, st, body, player, who, now (HN.now), min (game
-- minute) }. Each is a real thing about now.
---------------------------------------------------------------------------

local function level(kind) return function(c) return Needs.level(c.rec, kind) >= 2 end end
Thread.facts["they.hungry"] = level("hunger")
Thread.facts["they.thirsty"] = level("thirst")
Thread.facts["they.tired"] = level("fatigue")
Thread.facts["they.hurt"] = function(c) return Health.overall(c.rec) < Thread.HURT end
Thread.facts["they.ok"] = function(c)
    return not (Thread.fact(c, "they.hungry") or Thread.fact(c, "they.thirsty") or Thread.fact(c, "they.tired") or Thread.fact(c, "they.hurt"))
end
Thread.facts["they.armed"] = function(c) return Thread.slot(c, "weapon") ~= nil end
Thread.facts["they.alone"] = function(c) return Meet.near(c.st, c.body:getX(), c.body:getY(), 12, c.now) == 0 end
Thread.facts["they.home"] = function(c) return c.rec.home ~= nil end
Thread.facts["they.here.home"] = function(c)
    if c.rec.home == nil then return false end
    local _, b = Places.buildingOf(c.body:getCurrentSquare())
    return b == c.rec.home.b
end
Thread.facts["they.trust"] = function(c) return HN.Bond.trust(c.rec, c.who) >= Thread.TRUST end
Thread.facts["they.wary"] = function(c)
    local s = HN.Stance.testYou or HN.Stance.you(c.player, c.now)
    return HN.Stance.weigh(c.body, c.rec, c.st, c.who, s, 3, false) >= HN.Stance.EASE
end
Thread.facts["you.armed"] = function(c) return (HN.Stance.testYou or HN.Stance.you(c.player, c.now)).weapon ~= nil end
Thread.facts["name.known"] = function(c) return HN.Talk.knowsName(c.rec, c.player) end
Thread.facts["first.meeting"] = function(c)
    local m = Meet.met(c.rec, c.who)
    return m == nil or (m.n or 1) <= 1 and (c.rec.tk == nil or c.rec.tk["meeting.hello"] == nil)
end
Thread.facts["dead.near"] = function(c) return Thread.dead(c) > 0 end
local function doing(...)
    local names = {}
    for i = 1, select("#", ...) do names[(select(i, ...))] = true end
    return function(c) return c.st.goal ~= nil and names[c.st.goal.name] == true end
end
Thread.facts["doing.water"] = doing("drink")
Thread.facts["doing.food"] = doing("eat")
Thread.facts["doing.supplies"] = doing("stock", "stash")
Thread.facts["doing.home"] = doing("gohome")
Thread.facts["doing.findhome"] = doing("findhome")
Thread.facts["doing.bed"] = doing("sleep", "rest")
Thread.facts["doing.nothing"] = function(c) return c.st.goal == nil end
Thread.facts["raining"] = function() local m = getClimateManager() return m:isRaining() and not m:isSnowing() end
Thread.facts["snowing"] = function() return getClimateManager():isSnowing() end
Thread.facts["foggy"] = function() return getClimateManager():getFogIntensity() >= 0.4 end
local function warmth(c)
    if c.warmth == nil then c.warmth = getClimateManager():getAirTemperatureForCharacter(c.body) end
    return c.warmth
end
Thread.facts["cold"] = function(c) return warmth(c) <= 3 end
Thread.facts["hot"] = function(c) return warmth(c) >= 30 end
Thread.facts["indoors"] = function(c) return not c.body:isOutside() end

-- (v0.2.112, P5) Wounds, giving, asking. HN_Tend and HN_Give weigh it; the answer is theirs.
Thread.facts["in.reach"] = function(c) return HN.Tend.touch(c.body, c.player) end
Thread.facts["tending.you"] = function(c) return c.st.tend ~= nil end
Thread.facts["they.wounded"] = function(c) return HN.Tend.shows(c.rec) ~= nil end
local function lets(c)
    if c.lets == nil then c.lets, c.letsNot = HN.Tend.lets(c.rec, c.st, c.who) end
    return c.lets, c.letsNot
end
Thread.facts["they.lets"] = function(c) return lets(c) == true end
Thread.facts["they.grudge"] = function(c) local ok, why = lets(c) return not ok and why == "grudge" end
local function yours(c)
    if c.yours == nil then
        local k, _, hurt = HN.Tend.youHurt(c.player)
        c.yours = { k = k, hurt = hurt }
        if k ~= nil then c.yours.tends, c.yours.why = HN.Tend.would(c.rec, c.st, c.who, hurt) end
    end
    return c.yours
end
Thread.facts["you.hurt"] = function(c) return yours(c).k ~= nil end
Thread.facts["you.bleeding"] = function(c) return yours(c).k == "bleeding" end
Thread.facts["they.tends"] = function(c) return yours(c).tends == true end
Thread.facts["they.nokit"] = function(c) return yours(c).why == "nokit" end
Thread.facts["they.noblood"] = function(c) return yours(c).why == "blood" end
Thread.facts["you.hungry"] = function(c) return c.player:getMoodles():getMoodleLevel(MoodleType.HUNGRY) >= 1 end
Thread.facts["you.thirsty"] = function(c) return c.player:getMoodles():getMoodleLevel(MoodleType.THIRST) >= 1 end
local function gives(c, kind)
    c.gives = c.gives or {}
    if c.gives[kind] == nil then
        local e, why = HN.Give.would(c.rec, c.st, c.who, kind, HN.Give.yourNeed(c.player, kind))
        c.gives[kind] = e ~= nil and "yes" or why
    end
    return c.gives[kind]
end
Thread.facts["gives.food"] = function(c) return gives(c, "food") == "yes" end
Thread.facts["none.food"] = function(c) return gives(c, "food") == "none" end
Thread.facts["short.food"] = function(c) return gives(c, "food") == "short" end
Thread.facts["gives.water"] = function(c) return gives(c, "water") == "yes" end
Thread.facts["none.water"] = function(c) return gives(c, "water") == "none" end
Thread.facts["short.water"] = function(c) return gives(c, "water") == "short" end
Thread.facts["gives.care"] = function(c) return gives(c, "care") == "yes" end
Thread.facts["none.care"] = function(c) return gives(c, "care") == "none" end
Thread.facts["short.care"] = function(c) return gives(c, "care") == "short" end

-- (v0.2.113, P7) Travelling together: HN_Party weighs it.
local function comes(c)
    if c.comes == nil then
        local ok, why = HN.Party.would(c.rec, c.st, c.who)
        c.comes = { ok = ok, why = why }
    end
    return c.comes
end
Thread.facts["together"] = function(c) return c.rec.party ~= nil and c.rec.party.w == c.who and c.rec.party.lost == nil end
Thread.facts["waiting"] = function(c) return c.rec.party ~= nil and c.rec.party.stay ~= nil end
Thread.facts["close"] = function(c) return c.rec.party ~= nil and c.rec.party.gap == "close" end
Thread.facts["with.others"] = function(c)
    local p = c.rec.party
    return p ~= nil and p.lost == nil and p.w ~= c.who or HN.Party.of(c.rec.id) ~= nil
end
Thread.facts["would.come"] = function(c) return comes(c).ok == true end
Thread.facts["for.love"] = function(c) return comes(c).why == "love" end
Thread.facts["for.fear"] = function(c) return comes(c).why == "fear" end
Thread.facts["no.grudge"] = function(c) return comes(c).why == "grudge" end
Thread.facts["no.home"] = function(c) return comes(c).why == "home" end
Thread.facts["no.loner"] = function(c) return comes(c).why == "loner" end
Thread.facts["hold.love"] = function(c) return c.rec.party ~= nil and c.rec.party.why == "love" end
Thread.facts["would.wait"] = function(c) return HN.Party.waits(c.rec, c.st) end
Thread.facts["wants.company"] = function(c)
    if HN.Party.testing or c.rec.party ~= nil or HN.Party.of(c.rec.id) ~= nil then return false end
    local ok, why = HN.Party.would(c.rec, c.st, c.who, HN.Party.WANTS)
    return ok and why ~= "fear"
end

-- (v0.2.117, P6) Swapping things: HN_Trade weighs it.
Thread.facts["would.trade"] = function(c) return HN.Trade.would(c.rec, c.st, c.who) == true end
-- (prices-plan.md) What they would give most for: HN_Price weighs a few everyday things.
local function pays(c, word)
    if c.pays == nil then c.pays = HN.Price ~= nil and HN.tryOnce("price.likes", HN.Price.likes, c.rec) or "nothing" end
    return c.pays == word
end
Thread.facts["pays.food"] = function(c) return pays(c, "food") end
Thread.facts["pays.water"] = function(c) return pays(c, "water") end
Thread.facts["pays.care"] = function(c) return pays(c, "care") end
Thread.facts["pays.rounds"] = function(c) return pays(c, "rounds") end
Thread.facts["pays.medicine"] = function(c) return pays(c, "medicine") end
Thread.facts["pays.seeds"] = function(c) return pays(c, "seeds") end
Thread.facts["pays.tools"] = function(c) return pays(c, "tools") end
Thread.facts["pays.coats"] = function(c) return pays(c, "coats") end
Thread.facts["pays.light"] = function(c) return pays(c, "light") end
Thread.facts["pays.weapons"] = function(c) return pays(c, "weapons") end
Thread.facts["pays.parts"] = function(c) return pays(c, "parts") end
local function known(c, craft)
    if c.knownFor == nil then c.knownFor = HN.Price ~= nil and HN.tryOnce("price.known", HN.Price.known, c.rec) or "nothing" end
    return c.knownFor == craft
end
Thread.facts["known.heal"] = function(c) return known(c, "heal") end
Thread.facts["known.hunt"] = function(c) return known(c, "hunt") end
Thread.facts["known.shoot"] = function(c) return known(c, "shoot") end
Thread.facts["known.grow"] = function(c) return known(c, "grow") end
Thread.facts["known.build"] = function(c) return known(c, "build") end
Thread.facts["known.mech"] = function(c) return known(c, "mech") end
Thread.facts["known.wire"] = function(c) return known(c, "wire") end
Thread.facts["known.sew"] = function(c) return known(c, "sew") end
Thread.facts["known.fight"] = function(c) return known(c, "fight") end
local function scarce(what) return HN.Price ~= nil and HN.tryOnce("price.scarce", HN.Price.scarce) == what end
Thread.facts["scarce.warm"] = function() return scarce("warm") end
Thread.facts["scarce.light"] = function() return scarce("light") end
Thread.facts["scarce.water"] = function() return scarce("water") end
Thread.facts["scarce.rounds"] = function() return scarce("rounds") end
Thread.facts["scarce.medicine"] = function() return scarce("medicine") end
Thread.facts["scarce.tins"] = function() return scarce("tins") end
Thread.facts["trade.nothing"] = function(c) return select(2, HN.Trade.would(c.rec, c.st, c.who)) == "nothing" end
Thread.facts["deal.good.before"] = function(c) return c.rec.deals ~= nil and c.rec.deals[c.who] ~= nil and c.rec.deals[c.who].how == "good" end
Thread.facts["deal.bad.before"] = function(c) return c.rec.deals ~= nil and c.rec.deals[c.who] ~= nil and c.rec.deals[c.who].how == "sour" end
Thread.facts["deal.first"] = function(c) return c.rec.deals == nil or c.rec.deals[c.who] == nil end

-- (v0.2.115, P9) Sharing a home: HN_House weighs it.
local function stays(c)
    if c.stays == nil then
        local here = HN.House.here(c.rec, c.player)
        c.stays = { here = here }
        if here ~= nil then
            c.stays.ok, c.stays.why = HN.House.would(c.rec, c.st, c.who, here, HN.House.yours(here.b, c.who) or (c.rec.home ~= nil and c.rec.home.b == here.b and c.rec.hh) or nil)
        end
    end
    return c.stays
end
Thread.facts["housemate"] = function(c) return HN.House.with(c.rec, c.who) end
Thread.facts["here.fits"] = function(c) return stays(c).here ~= nil end
Thread.facts["would.stay"] = function(c) return stays(c).ok == true end
Thread.facts["stay.love"] = function(c) return stays(c).why == "love" end
Thread.facts["stay.fear"] = function(c) return stays(c).why == "fear" end
Thread.facts["stay.no.grudge"] = function(c) return stays(c).why == "grudge" end
Thread.facts["stay.no.home"] = function(c) return stays(c).why == "home" end
Thread.facts["stay.no.loner"] = function(c) return stays(c).why == "loner" end
Thread.facts["live.love"] = function(c) return c.rec.hhWhy == "love" end
Thread.facts["live.fear"] = function(c) return c.rec.hhWhy == "fear" end
Thread.facts["they.askin"] = function(c)
    if HN.House.with(c.rec, c.who) or not Thread.fact(c, "they.here.home") or HN.Bond.trust(c.rec, c.who) < HN.House.FRIEND_IN then return false end
    return stays(c).ok == true and HN.House.welcome(c.rec.hh, c.rec, { id = c.who })
end

---------------------------------------------------------------------------
-- Slots: the real thing a line names. fn(c) -> text, or nil when there is none; then the line
-- is not said.
---------------------------------------------------------------------------

-- The word for a direction (y grows to the south). Within 22 degrees of straight: one word.
function Thread.way(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    local ns, ew = dy < 0 and "n" or "s", dx < 0 and "w" or "e"
    if ax > ay * 2.414 then ns = "" elseif ay > ax * 2.414 then ew = "" end
    return "IGUI_HNT_way_" .. ns .. ew
end
-- The zombies they know of: how many, and the middle of them.
function Thread.dead(c)
    local k = c.st.zk
    local n, x, y = 0, 0, 0
    if k ~= nil then
        for s = 1, Flee.SPOTS do
            local t = k.t[s]
            if t ~= nil and c.now - t <= Flee.MEMORY_MS then n, x, y = n + 1, x + k.x[s], y + k.y[s] end
        end
    end
    if n == 0 then return 0 end
    return n, x / n, y / n
end
Thread.slots["weapon"] = function(c)
    local h = Fight.weapon(c.id, c.body)
    if h == nil or h.item == nil then return nil end
    return h.item:getDisplayName()
end
Thread.slots["name"] = function(c) return Store.fullName(c.rec) end
Thread.slots["other"] = function(c) return c.other end -- (v0.2.116: somebody else's name; between survivors HN_Chat fills it)
Thread.slots["count"] = function() return nil end -- (v0.3.8: these two HN_Scout fills)
Thread.slots["found"] = function() return nil end
Thread.slots["many"] = function(c)
    local n = Thread.dead(c)
    if n == 0 then return nil end
    return getText("IGUI_HNT_many_" .. (n == 1 and 1 or n <= 3 and 2 or n <= 7 and 3 or 4))
end
Thread.slots["way"] = function(c)
    local n, x, y = Thread.dead(c)
    if n == 0 then return nil end
    return getText(Thread.way(x - c.body:getX(), y - c.body:getY()))
end
Thread.slots["homeway"] = function(c)
    local h = c.rec.home
    if h == nil then return nil end
    return getText(Thread.way(h.x - c.body:getX(), h.y - c.body:getY()))
end

---------------------------------------------------------------------------
-- Effects: all a line can do. fn(c, word).
---------------------------------------------------------------------------

-- A friendly word: a little for you, and only so much in a day.
Thread.effects["kind"] = function(c) HN.Flow.felt(c.st, "kind") HN.Bond.deed(c.rec, c.who, "word", "you") end
-- An unkind one: a little against you.
Thread.effects["slight"] = function(c)
    HN.Flow.felt(c.st, "slight")
    Grudge.add(c.rec, c.who, Thread.SLIGHT * HN.Bond.forgive(c.rec, c.who), nil, { k = "struck", what = "what you said" })
    HN.dlog(Store.fullName(c.rec) .. " did not like that")
end
-- They have said their name.
Thread.effects["name"] = function(c) HN.Talk.knowName(c.rec, c.player) end
-- They are easier with you for a day (HN_Stance).
Thread.effects["ease"] = function(c)
    local m = Meet.face(c.rec, c.who, c.min)
    m.calm = c.min
end
-- (v0.2.112) A panel opens beside the talk: "give" or "medical" (HN_SidePanel).
Thread.effects["open"] = function(c, word) if HN.Talk.panelHook ~= nil then HN.Talk.panelHook(c.id, word) end end
-- They see to your wounds (HN_Tend).
Thread.effects["tend"] = function(c) HN.Tend.begin(c.body, c.rec, c.st, { player = c.player }, c.now) end
-- (v0.2.113) They come along, wait here, come on again, keep closer or further, or part (HN_Party).
Thread.effects["join"] = function(c)
    local _, why = HN.Party.weigh(c.rec, c.st, c.who)
    HN.Party.join(c.rec, c.who, why)
end
Thread.effects["wait"] = function(c) HN.Party.stay(c.rec, c.body:getX(), c.body:getY(), c.body:getZ()) end
Thread.effects["resume"] = function(c) HN.Party.stay(c.rec, nil) end
Thread.effects["part"] = function(c) HN.Party.leave(c.rec, "you parted", true) end
Thread.effects["gap"] = function(c, word) if c.rec.party ~= nil then c.rec.party.gap = word == "close" and "close" or nil end end
-- (v0.2.115) They live with you from now on, in the house you stand in; or no longer (HN_House).
Thread.effects["movein"] = function(c)
    local s = stays(c)
    if s.here ~= nil then HN.House.withYou(c.rec, c.player, s.here, s.why or "love") end
end
Thread.effects["evict"] = function(c)
    HN.House.leave(c.rec, "you told them to go", true)
    Grudge.add(c.rec, c.who, 8, nil, { k = "struck", what = "throwing them out" })
end
-- They hand you some: "food", "water" or "care" (HN_Give).
Thread.effects["hand"] = function(c, word) HN.Give.toYou(c.id, c.player, word) end

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------

function Thread.context(id, rec, st, body, player)
    return { id = id, rec = rec, st = st, body = body, player = player, who = Grudge.key(player), now = HN.now(), min = Places.now(), known = {} }
end

function Thread.fact(c, name)
    local v = c.known[name]
    if v == nil then
        v = HN.tryOnce("talk.fact." .. name, Thread.facts[name] or function() return false end, c) == true
        c.known[name] = v
    end
    return v
end
function Thread.slot(c, name)
    local k = "{" .. name
    local v = c.known[k]
    if v == nil then
        v = Thread.slots[name] ~= nil and HN.tryOnce("talk.slot." .. name, Thread.slots[name], c) or false
        c.known[k] = v
    end
    return v or nil
end

function Thread.holds(c, cond)
    if cond == nil then return true end
    for i = 1, #cond do
        local all = true
        for j = 1, #cond[i] do
            local f = cond[i][j]
            local want = true
            if string.sub(f, 1, 1) == "-" then f, want = string.sub(f, 2), false end
            if Thread.fact(c, f) ~= want then
                all = false
                break
            end
        end
        if all then return true end
    end
    return false
end

-- The real things for this wording, in order; nil when one is missing. false: it names none.
function Thread.args(c, key)
    local s = Thread.data.slots[key]
    if s == nil then return false end
    local out = {}
    for i = 1, #s do
        out[i] = Thread.slot(c, s[i])
        if out[i] == nil then return nil end
    end
    return out
end

-- One wording of a thought in this voice: its key and what fills it. Not the one said last. nil:
-- none can be said now.
function Thread.wording(c, thought, voice)
    local n = Thread.data.count[thought]
    if n == nil then return nil end
    voice = Thread.voiceOf(n, voice)
    local most = n[voice] or 0
    if most == 0 then return nil end
    local what = string.gsub(thought, "%.", "_") .. "_" .. voice
    -- (v0.3.0) What is so of their own life ("words x own") is told the same way ever after: the last
    -- breakfast with somebody they lost was not another morning the next time you ask.
    local mine = Thread.data.own ~= nil and Thread.data.own[thought] == true and c.rec ~= nil
    if mine and c.rec.ownw ~= nil and c.rec.ownw[thought] ~= nil then
        local key = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. c.rec.ownw[thought]
        local args = Thread.args(c, key)
        if args ~= nil then HN.Manner.note(key) return key, args or nil end
    end
    -- (v0.2.120: the one you have not heard, or heard longest ago: HN_Manner)
    local keys, fills = {}, {}
    for i = 1, most do
        local key = "IGUI_HNT_" .. what .. "_" .. math.floor(i)
        local args = Thread.args(c, key)
        if args ~= nil then keys[#keys + 1], fills[#fills + 1] = key, args end
    end
    if #keys == 0 then return nil end
    local i = HN.Manner.fresh(keys)
    HN.Manner.note(keys[i])
    if mine then
        c.rec.ownw = c.rec.ownw or {}
        c.rec.ownw[thought] = string.sub(keys[i], string.len("IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_") + 1)
    end
    return keys[i], fills[i] or nil
end

-- (v0.2.120) What comes to mind differs from talk to talk: a little on top of each, the same all
-- through one talk.
Thread.JITTER = 16
-- (v0.2.124) A conversation you have had lately, with anybody, gives way to one you have not.
Thread.HAD = 16
local function jitter(c, id)
    local t = c.st.talk
    if t == nil or Thread.JITTER <= 0 then return 0 end
    t.jit = t.jit or {}
    if t.jit[id] == nil then t.jit[id] = ZombRand(Thread.JITTER) end
    return t.jit[id]
end
-- (v0.2.124) A gun pointed, or one of you robbing the other: nobody talks of the weather then. Only
-- the hard talk is on offer.
function Thread.grave(c)
    for _, f in ipairs({ "gun.on.them", "gun.on.you", "they.robbing", "you.robbing" }) do if Thread.facts[f] ~= nil and Thread.fact(c, f) then return true end end
    return false
end

-- How much it presses now: all its "press" lines that hold, added up.
function Thread.press(c, id)
    local v = 0
    for _, p in ipairs(Thread.data.threads[id].press) do if Thread.holds(c, p.cond) then v = v + p.v end end
    return v
end

-- Everything that could be talked about now, what presses most first.
-- said: { thread id = true }, had already in this talk.
function Thread.gather(c, said)
    local out = {}
    local grave = Thread.grave(c)
    for id, t in pairs(Thread.data.threads) do
        if t.ask ~= nil and not said[id] and (not grave or string.sub(id, 1, 5) == "hard.") then
            local last = c.rec.tk ~= nil and c.rec.tk[id] or nil
            if (last == nil or t.again == 0 or (t.again > 0 and c.min - last >= t.again)) and Thread.holds(c, t.when) then
                local args = Thread.args(c, t.ask)
                if args ~= nil then
                    local v = 0
                    for i = 1, #t.press do if Thread.holds(c, t.press[i].cond) then v = v + t.press[i].v end end
                    local real = v
                    v = v + jitter(c, id) - (Thread.HAD > 0 and HN.Manner.heard()["@" .. id] ~= nil and Thread.HAD or 0)
                    out[#out + 1] = { thread = id, key = t.ask, args = args or nil, v = v, press = real }
                end
            end
        end
    end
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.thread < b.thread end)
    return out
end

-- (v0.2.112) What they bring up themselves as a talk opens: of the threads they may raise
-- (raise = facts), the one that presses most; or nil.
function Thread.raise(c, said)
    local best, bestV = nil, nil
    local grave = Thread.grave(c)
    for id, t in pairs(Thread.data.threads) do
        if t.raise ~= nil and not (said ~= nil and said[id]) and (not grave or string.sub(id, 1, 5) == "hard.") then
            local last = c.rec.tk ~= nil and c.rec.tk[id] or nil
            if (last == nil or t.again == 0 or (t.again > 0 and c.min - last >= t.again)) and Thread.holds(c, t.raise) then
                local v = 0
                for i = 1, #t.press do if Thread.holds(c, t.press[i].cond) then v = v + t.press[i].v end end
                if best == nil or v > bestV or (v == bestV and id < best) then best, bestV = id, v end
            end
        end
    end
    return best, bestV -- (v0.2.119: and how much it presses)
end

-- Two conversations about one thing: having had one, the other rests as well.
Thread.SAME = { { "help.keptit", "youthem.kept" }, { "help.owing", "youthem.owing" }, { "help.whynice", "youthem.whynice" }, { "help.collects", "deals.youowe" }, { "hard.youhit", "youthem.struck" }, { "help.clumsy", "youthem.gift" } }

local function run(c, does)
    for i = 1, #(does or {}) do
        local e = does[i]
        if Thread.holds(c, e.cond) and Thread.effects[e[1]] ~= nil then
            HN.tryOnce("talk.effect." .. e[1], Thread.effects[e[1]], c, e[2])
        end
    end
end

-- Go to a step of a thread (nil: its start). Returns what they say (key, args), the picks that
-- can be made there (nil when there are none: the thread is over), and whether they leave.
function Thread.enter(c, id, step, voice, again) -- again: picked up where it was: nothing is done twice
    local t = Thread.data.threads[id]
    if t == nil then return nil end
    if step == nil or step == "" then
        step = t.start
        c.rec.tk = c.rec.tk or {}
        c.rec.tk[id] = c.min
        if t.ask ~= nil and Thread.HAD > 0 then HN.Manner.note("@" .. id) end
        if Thread.beginHook ~= nil then HN.tryOnce("talk.begins", Thread.beginHook, c, id) end
        -- (v0.2.124: the same matter in another family is not brought up right after)
        for _, pair in ipairs(Thread.SAME) do
            for k = 1, 2 do if pair[k] == id then c.rec.tk[pair[3 - k]] = c.min end end
        end
    end
    local s = t.steps[step]
    if s == nil then return nil end
    -- (v0.2.124: what you tell them is taken in first: they answer by whether they knew, or believe it)
    if not again then
        for i = 1, #(s.does or {}) do
            local e = s.does[i]
            if e[1] == "tell" and Thread.holds(c, e.cond) then run(c, { e }) c.known["they.knew"], c.known["they.doubt"] = nil, nil end
        end
    end
    local key, args
    for i = 1, #s.they do
        if Thread.holds(c, s.they[i].cond) then
            key, args = Thread.wording(c, s.they[i].t, voice)
            if key ~= nil then break end
        end
    end
    -- (after the words are chosen: what they are is what they were when you spoke)
    if not again then
        local rest = {}
        for i = 1, #(s.does or {}) do if s.does[i][1] ~= "tell" then rest[#rest + 1] = s.does[i] end end
        run(c, rest)
    end
    if c.st.talk ~= nil then c.st.talk.cur = { id, step } end
    local picks = {}
    for i = 1, #(s.picks or {}) do
        local p = s.picks[i]
        if Thread.holds(c, p.cond) then
            for j = 1, #(p.does or {}) do -- (v0.2.118: "there's food {place}" is about food)
                if p.does[j][1] == "tell" then c.about, c.known["{place"] = p.does[j][2], nil end
            end
            local a = Thread.args(c, p.key)
            if a ~= nil then picks[#picks + 1] = { thread = id, to = p.to, key = p.key, args = a or nil, lie = p.lie or Thread.lieHook ~= nil and Thread.lieHook(c, p) or nil, does = p.does } end
        end
    end
    return key, args, #picks > 0 and picks or nil, s.leave == true
end

-- You picked this in the middle of a thread. Returns what Thread.enter does.
function Thread.pick(c, p, voice)
    c.lie, c.picked = p.lie, p.key -- (v0.2.118)
    run(c, p.does)
    c.lie, c.picked = nil, nil
    c.known = {} -- (it may have changed what is true)
    c.lets, c.yours, c.gives, c.comes, c.stays, c.odds = nil, nil, nil, nil, nil, nil
    local other, step = string.match(p.to, "^(.-)/(.*)$")
    if other ~= nil then return Thread.enter(c, other, step, voice) end
    return Thread.enter(c, p.thread, p.to, voice)
end

---------------------------------------------------------------------------
-- Threads coming in
---------------------------------------------------------------------------

local known = {
    fact = function(n) return Thread.facts[n] ~= nil end,
    slot = function(n) return Thread.slots[n] ~= nil end,
    effect = function(n) return Thread.effects[n] ~= nil end,
    voices = Thread.VOICES, near = Thread.NEAR,
}

-- Take in threads and wordings: ours as the mod loads, an add-on's after it. Returns how many
-- threads were taken, and how many were broken and left out.
function Thread.add(data)
    local all = { threads = {}, count = {}, slots = data.slots or {} }
    for k, v in pairs(Thread.data.count) do all.count[k] = v end
    for k, v in pairs(data.count or {}) do all.count[k] = v end
    for k, v in pairs(Thread.data.threads) do all.threads[k] = v end
    for k, v in pairs(data.threads or {}) do all.threads[k] = v end
    local broken, nb = {}, 0
    for _, b in ipairs(Check.run(all, known)) do
        if b.id == nil or data.threads[b.id] ~= nil then
            HN.log("talk: " .. b.text)
            if b.id ~= nil and not broken[b.id] then broken[b.id] = true; nb = nb + 1 end
        end
    end
    local n = 0
    for k, v in pairs(data.count or {}) do Thread.data.count[k] = v end
    for k, v in pairs(data.slots or {}) do Thread.data.slots[k] = v end
    for k, v in pairs(data.own or {}) do Thread.data.own[k] = v end
    for k, v in pairs(data.threads or {}) do
        if not broken[k] then
            Thread.data.threads[k] = v
            n = n + 1
        end
    end
    if nb > 0 then HN.log("talk: " .. nb .. " broken thread(s) left out") end
    return n, nb
end

-- (v0.2.118) Once every module has said what it knows (HN_Runtime, after the last of them).
function Thread.load() HN.tryOnce("talk.load", function() Thread.add(require "HumanNature/HN_TalkData") end) end
Thread.lieHook = nil -- fn(c, pick) -> true: it would be a lie, whatever the writing says (HN_Word)

return Thread
