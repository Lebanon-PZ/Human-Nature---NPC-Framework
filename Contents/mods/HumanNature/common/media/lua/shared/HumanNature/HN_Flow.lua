-- HN_Flow.lua (v0.3.0): how one thing said leads to the next, and when somebody has had enough.
--
-- Joe, 2026-12-24: "there's no continuation to the chat", and: "I want this to emerge from their
-- needs, priorities, personality, current activities, and relationship with the player, not
-- arbitrary conversation timers. NPCs should behave like people who have their own lives."
--
-- 1. What it leads to. A conversation names others it leads to (writing: "lead"), each with what you
--    would say to get there from here. When it is over those are what is offered first, not the list
--    of everything there is; "Something else..." has the list. They go on by themselves (writing:
--    "turn"): having answered, they ask you back, or bring up what it made them think of.
--
-- 2. Talking to you is one of the things they could be doing. Everything else they could do has a
--    score already (HN_Goals: water, food, sleep, supplies, home ...). Being here with you gets one
--    on the same scale, Flow.will:
--      a person stops for a person              Flow.BASE
--      what they hold for you                   trust
--      who they are                             a loner less, somebody sociable more
--      how they feel                            bored or lonely more, low less
--      how this talk goes                       st.talk.joy: a kind word, somebody who listens, their own
--                                               subject; an insult, the same question again, prying
--      how talked out they are                  rec.tw, below
--      where you stand                          rain, cold, the dark outside; hurt; uneasy about you
--      something they still want to tell you    a share of how much it presses
--    They stay while that is worth more to them than the best other thing (Flow.other), and leave when
--    it is not. What wins is why they go, and what they say as they go (flow.wrap in the writing, by
--    the "bye." facts). Nothing counts topics or minutes.
--      * It is asked when something has been said and done with, and while they wait for you to speak:
--        silence wears on them (Flow.SILENCE), so nobody stands before you for ever.
--      * Somebody who likes it here and has more to say holds you up as you say goodbye ("Before you go").
--      * What can't wait is still heard as they turn to go: what presses, and business.
-- 3. Talked out. Company is a need that can be filled: each thing said fills it a little (less when they
--    enjoy it, more for a loner), so does talk with others (HN_Chat), and it empties by itself, sooner
--    for the sociable. Closing the window and opening it again changes nothing.
-- 4. The same sum says when they come over to you by themselves (HN_WalkUp).
--
-- Data: rec.tw = { n = how talked out, 0 to 100, at = game minute }. st.talk: joy, over (they have
-- rounded it off), why (what for), saidAt. Numbers are Joe's to change.
--
-- Call rate: Flow.other goes through the goals' scores (about ten, as a goal pass does): once as a
-- talk opens, once per thing said and done with, and every Flow.LOOK_MS while one stands talking.

local HN = require "HumanNature/HN_Core"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Thread = require "HumanNature/HN_Thread"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"

local Flow = {}
HN.Flow = Flow

Flow.ON = true
Flow.BASE = 29                  -- (the goals: supplies up to 26, Peckish 30, Hungry 60, Drowsy 70)
Flow.TRUST, Flow.TRUST_LOW, Flow.TRUST_HIGH = 0.5, -20, 25
Flow.LONER = 0.3
Flow.MOOD, Flow.LOW = 0.15, 6   -- per point of boredom and of loneliness; feeling low
Flow.WET, Flow.COLD, Flow.DARK, Flow.HURT, Flow.WARY = 10, 8, 8, 14, 12
Flow.TELL, Flow.TELL_MOST = 0.35, 14 -- of what they still want to tell you
Flow.OUT = 0.6                  -- per point of being talked out
Flow.FILL, Flow.CHATTED = 15, 6 -- each thing talked over; a talk with somebody else
Flow.HALF = 170                 -- game minutes in which half of it is gone, for somebody in the middle
Flow.GRACE_MS, Flow.SILENCE = 15000, 0.45 -- you say nothing: this long is nothing; then so many points a second
Flow.GO_MS = 9000               -- they have said goodbye: they give you this long to say what can't wait
Flow.LOOK_MS = 2000
Flow.HOLD = 14                  -- so much rather here than anywhere: "Before you go"
Flow.GREY = 4                   -- the line is not a line
Flow.LEADS = 3
Flow.CHAT = { talkative = 0.8, warm = 0.6, nervous = 0.55, dry = 0.45, blunt = 0.4, careful = 0.35, terse = 0.2, cold = 0.15 }
Flow.BUSINESS = { aid = true, road = true, roof = true, trade = true, hard = true }
-- how a talk goes for them
Flow.JOY = { kind = 6, slight = -22, listen = 3, theirs = 6, deep = 2, same = -5, pry = -7, close = 4, gift = 14, care = 14, deal = 5, caught = -25 }
Flow.JOY_MOST = 16

function Flow.reset() Flow.glad = {} end
function Flow.roll() return ZombRand(1000) / 1000 end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

---------------------------------------------------------------------------
-- Talked out
---------------------------------------------------------------------------

function Flow.out(rec)
    local w = rec.tw
    if w == nil then return 0 end
    local half = Flow.HALF * (0.5 + Traits.personality(rec, "loner") / 100)
    return w.n * math.pow(0.5, math.max(0, Places.now() - w.at) / half)
end
function Flow.fill(rec, n) rec.tw = { n = clamp(Flow.out(rec) + n, 0, 100), at = Places.now() } end
function Flow.empty(rec) rec.tw = nil end -- (tests)

---------------------------------------------------------------------------
-- Here with you, or elsewhere?
---------------------------------------------------------------------------

-- How it goes for them: something happened in this talk. what: a word of Flow.JOY.
function Flow.felt(st, what)
    local t = st.talk
    if t == nil then return end
    t.joy = clamp((t.joy or 0) + (Flow.JOY[what] or 0), -100, Flow.JOY_MOST)
end

-- What it is worth to them to be here now, and what counts against it most.
function Flow.will(body, rec, st, who)
    local v = Flow.BASE
    local worst, by = nil, 0
    local function less(n, why) v = v - n if n > by then worst, by = why, n end end
    v = v + clamp(Bond.trust(rec, who) * Flow.TRUST, Flow.TRUST_LOW, Flow.TRUST_HIGH)
    v = v - (Traits.personality(rec, "loner") - 50) * Flow.LONER
    if rec.mood ~= nil and HN.Mood ~= nil then
        v = v + (rec.mood.bo + rec.mood.lo) * Flow.MOOD
        if HN.Mood.low(rec) then less(Flow.LOW, "low") end
    end
    local joy = st.talk ~= nil and st.talk.joy or 0
    if joy >= 0 then v = v + joy else less(-joy, "sour") end
    less(Flow.out(rec) * Flow.OUT, "out")
    if rec.hp ~= nil then less(Flow.HURT, "hurt") end
    if st.stance ~= nil and st.stance[who] ~= nil and HN.Stance.toward(st, who) ~= "ease" then less(Flow.WARY, "wary") end
    if body ~= nil and HN.tryOnce("flow.outside", function() return body:isOutside() end) == true then
        local c = { body = body, known = {} }
        if Thread.facts["raining"](c) then less(Flow.WET, "wet") elseif Thread.facts["cold"](c) then less(Flow.COLD, "cold") end
        if Goals.isNight() then less(Flow.DARK, "night") end
    end
    if Flow.moreHook ~= nil then v = v + (HN.tryOnce("flow.more", Flow.moreHook, rec, st, who) or 0) end
    return v, worst
end
Flow.moreHook = nil -- fn(rec, st, who) -> points for staying

-- The best other thing they could be doing, by their own goals: its score and its name.
Flow.NOT = { company = true, visit = true } -- (keeping up with somebody, and looking for company, are not elsewhere)
function Flow.other(body, rec, st, skip) -- skip: { goal = true }: not that one (v0.3.1: this talk is about it)
    local best, what = Goals.CARRY_ON, nil
    if body == nil then return best, nil end
    local x, y, min = body:getX(), body:getY(), Places.now()
    for i = 1, #Goals.list do
        local g = Goals.list[i]
        if not Flow.NOT[g.name] and not (skip ~= nil and skip[g.name]) then
            local s = HN.tryOnce("goals.score." .. g.name, g.score, rec, st, min, x, y) or 0
            if s > 0 and Goals.mayHook ~= nil and Goals.mayHook(rec, st, g) == false then s = 0 end
            if s > 0 and st.goal ~= nil and st.goal.name == g.name then s = s + (g.keep or Goals.KEEP) / 2 end
            if s > best then best, what = s, g.name end
        end
    end
    return best, what
end

-- How much rather here than elsewhere (under 0: they would go), and why they would go.
Flow.GOAL = { drink = "drink", eat = "eat", sleep = "sleep", rest = "ill", stock = "stock", stash = "stock", gohome = "home", findhome = "home" }
Flow.glad = {} -- (tests) record id -> true: nothing would take them away
function Flow.margin(body, rec, st, who, skip)
    if not Flow.ON or Flow.glad[rec.id] then return 100, nil end
    local v, worst = Flow.will(body, rec, st, who)
    local o, what = Flow.other(body, rec, st, skip)
    local why = what ~= nil and (o > Goals.CARRY_ON + 5 or worst == nil) and (Flow.GOAL[what] or "busy") or worst or "out"
    -- (a small errand is not why, when it is you they are tired of)
    if (worst == "sour" or worst == "out") and o < 30 and v < Flow.BASE - 12 then why = worst end
    return v - o, why
end

-- Business, and what presses, is always heard.
function Flow.free(id, press)
    return Flow.BUSINESS[string.match(id, "^(.-)%.") or ""] == true or (press or 0) >= HN.Talk.HEARD
end

-- They begin on this one: it fills them a little, and goes well or badly by what it is.
Flow.CLOSE = { before = true, feelings = true }
function Flow.took(c, id, press, how) -- how: "lead" (you picked up what they said), "theirs" (they brought it up)
    if not Flow.ON then return end
    local st, rec = c.st, c.rec
    if rec.tkn ~= nil and rec.tkn[id] then Flow.felt(st, "same") end
    rec.tkn = rec.tkn or {}
    rec.tkn[id] = true
    if how == "lead" then Flow.felt(st, "listen") elseif how == "theirs" then Flow.felt(st, "theirs") end
    if how ~= "theirs" and Flow.CLOSE[string.match(id, "^(.-)%.") or ""] then
        local v = Bond.trust(rec, c.who)
        if v < 6 then Flow.felt(st, "pry") elseif v >= 15 then Flow.felt(st, "close") end
    end
    if HN.Mood ~= nil then HN.Mood.spoke(rec) end
    if Flow.free(id, press) then return end
    local joy = st.talk ~= nil and st.talk.joy or 0
    Flow.fill(rec, Flow.FILL * (0.6 + Traits.personality(rec, "loner") / 125) * (joy > 0 and 1 - joy / 80 or 1))
end

-- For the writing: why they go ("bye.drink" ...).
local function bye(w) return function(c) return c.st.talk ~= nil and c.st.talk.why == w end end
Thread.facts["bye.drink"] = bye("drink")
Thread.facts["bye.eat"] = bye("eat")
Thread.facts["bye.sleep"] = bye("sleep")
Thread.facts["bye.ill"] = bye("ill")
Thread.facts["bye.stock"] = bye("stock")
Thread.facts["bye.home"] = bye("home")
Thread.facts["bye.busy"] = bye("busy")
Thread.facts["bye.low"] = bye("low")
Thread.facts["bye.sour"] = bye("sour")
Thread.facts["bye.out"] = bye("out")
Thread.facts["bye.hurt"] = bye("hurt")
Thread.facts["bye.wary"] = bye("wary")
Thread.facts["bye.wet"] = bye("wet")
Thread.facts["bye.cold"] = bye("cold")
Thread.facts["bye.night"] = bye("night")

---------------------------------------------------------------------------
-- Where it goes from here
---------------------------------------------------------------------------

-- May this one be begun now? how: "when" (you bring it up) or "raise" (they do).
function Flow.may(c, id, said, how)
    local t = Thread.data.threads[id]
    if t == nil or said[id] or t[how] == nil and how == "raise" then return false end
    local last = c.rec.tk ~= nil and c.rec.tk[id] or nil
    if last ~= nil and t.again ~= 0 and (t.again < 0 or c.min - last < t.again) then return false end
    return Thread.holds(c, t[how])
end

-- What stands at the end of this step, or else of the whole conversation.
local function at(cur, what)
    if cur == nil or not Flow.ON then return nil end
    local t = Thread.data.threads[cur[1]]
    if t == nil then return nil end
    local s = t.steps[cur[2] or t.start]
    if s ~= nil and s.quiet then return nil end
    return s ~= nil and s[what] or t[what]
end

-- What you could say to that, or nil when it leads nowhere just now.
function Flow.leads(c, cur, said)
    local out = {}
    for _, l in ipairs(at(cur, "leads") or {}) do
        if #out < Flow.LEADS and Thread.holds(c, l.cond) and Flow.may(c, l.to, said, "when") then
            local args = Thread.args(c, l.key)
            if args ~= nil then out[#out + 1] = { thread = l.to, key = l.key, args = args or nil, v = Thread.press(c, l.to), lead = true } end
        end
    end
    return #out > 0 and out or nil
end

-- What they go on to by themselves, or nil. The gladder they are to be here the likelier.
function Flow.turn(c, cur, said, voice, margin)
    local list = at(cur, "turns")
    if list == nil then return nil end
    if Flow.roll() >= (Flow.CHAT[voice] or 0.4) * clamp(0.5 + margin / 40, 0.2, 1.4) then return nil end
    for _, l in ipairs(list) do
        if Thread.holds(c, l.cond) and Flow.may(c, l.to, said, "raise") then return l.to end
    end
    return nil
end

function Flow.describe(body, rec, st, who)
    local v = Flow.will(body, rec, st, who)
    local o, what = Flow.other(body, rec, st)
    local m, why = Flow.margin(body, rec, st, who)
    return "Would talk to you: " .. HN.round(v) .. " against " .. HN.round(o) .. (what ~= nil and " for " .. what or "") .. (m < 0 and " (would go: " .. tostring(why) .. ")" or "") .. "; talked out " .. HN.round(Flow.out(rec))
end

return Flow
