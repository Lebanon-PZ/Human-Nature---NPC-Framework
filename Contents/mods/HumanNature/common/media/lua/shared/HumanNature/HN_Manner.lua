-- HN_Manner.lua (v0.2.120, dialogue-plan.md D3 and D4): how somebody talks, and what is
-- remembered of talking.
--
-- Eight ways of talking (Joe, 2026-12-24), one to a person for life, by who they are:
--   terse      keeps to themselves, and steady       warm      kind and gentle
--   dry        steady and proud                      nervous   easily frightened
--   blunt      hot, and not kind                     careful   careful
--   talkative  likes company                         cold      neither kind nor hot
-- Each is a sum of how far they are from the middle in those (Manner.OF); the highest wins, with a
-- little of their own dice so that two alike need not sound alike. Kept: rec.voice.
--
-- Mood bends it (D3): badly frightened, most people talk as a nervous one does; angry at you, as
-- a blunt one; heavy with grief, as a terse one. Cold people stay cold.
--
-- What is remembered (D4). You: which wordings you have heard lately (Manner.heard, saved with
-- your character): one not heard, or heard longest ago, is taken first, from whoever says it. A
-- talk broken off by danger, or by you walking off, is picked up where it was the next time
-- within a day (rec.cut). And patience: after so many things talked over in a day they have had
-- enough (Manner.PATIENCE, more for friends and the talkative, less for loners).
--
-- Fewer than eight: what is only written in the three old voices (rough, plain, sweet) is said by
-- the nearest of them (Thread.NEAR).
-- An add-on may bring a voice: Manner.OF[name] = { { what, weight }, ... } and its wordings.
--
-- Call rate: as a talk or a line begins: a few sums, once. A wording: a look at each of its
-- wordings (two or three).

local HN = require "HumanNature/HN_Core"
local Traits = require "HumanNature/HN_Traits"
local Dice = require "HumanNature/HN_Dice"
local Panic = require "HumanNature/HN_Panic"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"

local Manner = {}
HN.Manner = Manner

Manner.OF = {
    terse = { { "loner", 0.9 }, { "nerve", 0.5 }, { "kindness", 0.1 } },
    warm = { { "kindness", 1 }, { "temper", -0.5 } },
    dry = { { "nerve", 0.6 }, { "pride", 0.7 }, { "caution", -0.3 } },
    nervous = { { "nerve", -1.1 }, { "caution", 0.3 } },
    blunt = { { "temper", 0.9 }, { "kindness", -0.6 } },
    careful = { { "caution", 1 }, { "temper", -0.4 } },
    talkative = { { "loner", -1 }, { "trust", 0.4 } },
    cold = { { "kindness", -0.9 }, { "temper", -0.5 }, { "loner", 0.3 } },
}
Manner.OWN = 22                -- points of their own dice
Manner.ANGRY = 8               -- held against you, from here they are blunt with you
Manner.PATIENCE = 9
Manner.CUT = 1440              -- a broken talk is picked up within this
Manner.KEEP, Manner.DROP = 1500, 400 -- wordings remembered; how many go when there are more

---------------------------------------------------------------------------
-- The voice
---------------------------------------------------------------------------

function Manner.voice(rec)
    if rec.voice ~= nil then return rec.voice end
    local names = {}
    for name in pairs(Manner.OF) do names[#names + 1] = name end
    table.sort(names)
    local best, bestV = nil, nil
    for _, name in ipairs(names) do
        local v, size = 0, 0
        for _, w in ipairs(Manner.OF[name]) do
            v = v + (Traits.personality(rec, w[1]) - 50) * w[2]
            size = size + w[2] * w[2]
        end
        v = v / math.sqrt(size) + Dice.for01(rec, "voice." .. name, 1) * Manner.OWN
        if bestV == nil or v > bestV then best, bestV = name, v end
    end
    rec.voice = best
    return best
end

-- As they talk now, to you (who) or anybody.
function Manner.now(rec, st, who)
    local v = Manner.voice(rec)
    if v == "cold" then return v end
    if st ~= nil and (Panic.level(st) >= 3 or HN.Mood ~= nil and HN.Mood.shaken(rec) >= 2) and Traits.personality(rec, "nerve") < 70 then return "nervous" end
    if who ~= nil and Grudge.level(rec, who) - Grudge.goodLevel(rec, who) >= Manner.ANGRY and v ~= "nervous" then return "blunt" end
    if v ~= "terse" and Thread.facts["grief.fresh"] ~= nil and HN.Folk ~= nil then
        local g = HN.Folk.gone(rec)
        if g ~= nil and g.close and Places.now() - g.at < 2 * 1440 then return "terse" end
    end
    return v
end
Talk.mannerHook = function(rec, st)
    local who = nil
    if st ~= nil and st.talk ~= nil and st.talk.player ~= nil then who = Grudge.key(st.talk.player) end
    return Manner.now(rec, st, who)
end

---------------------------------------------------------------------------
-- What you have heard
---------------------------------------------------------------------------

Manner.store = nil -- fn() -> the table it is kept in (the player's saved data; HN_TalkUI)
local loose = {}
function Manner.heard()
    if Manner.store ~= nil then
        local t = HN.tryOnce("manner.store", Manner.store)
        if t ~= nil then return t end
    end
    return loose
end
-- (numbered as they come: "#n" the last number given, "#" how many are kept)
function Manner.note(key)
    local t = Manner.heard()
    if t[key] == nil then
        t["#"] = (t["#"] or 0) + 1
        if t["#"] > Manner.KEEP then
            local l = {}
            for k, at in pairs(t) do if string.sub(k, 1, 1) ~= "#" then l[#l + 1] = { k, at } end end
            table.sort(l, function(a, b) return a[2] < b[2] end)
            for i = 1, math.min(#l, Manner.DROP) do t[l[i][1]] = nil end
            t["#"] = #l - math.min(#l, Manner.DROP) + 1
        end
    end
    t["#n"] = (t["#n"] or 0) + 1
    t[key] = t["#n"]
end
-- Which of these is the freshest to your ears: never heard, or heard longest ago. list: keys that
-- can be said now. Among those never heard: any.
function Manner.fresh(list)
    local t = Manner.heard()
    local n = #list
    local first = n > 1 and ZombRand(n) or 0
    local best, bestAt = nil, nil
    for k = 0, n - 1 do
        local i = HN.mod(first + k, n) + 1
        local at = t[list[i]] or -1
        if bestAt == nil or at < bestAt then best, bestAt = i, at end
    end
    return best
end

---------------------------------------------------------------------------
-- Broken off, and enough
---------------------------------------------------------------------------

local WHY = { danger = true, left = true, you = true, lost = true, wound = true }
function Manner.over(rec, t, why)
    rec.cut = nil
    if WHY[why] and t.cur ~= nil and t.view ~= nil and t.view.picks ~= nil and t.view.picks[1] ~= nil and t.view.picks[1].to ~= nil then
        rec.cut = { t = t.cur[1], s = t.cur[2], at = Places.now(), who = Grudge.key(t.player), danger = why == "danger" or nil }
    end
end
-- Where were we? The thread and its step, once.
function Manner.resume(rec, who)
    local c = rec.cut
    if c == nil then return nil end
    rec.cut = nil
    if c.who ~= who or Places.now() - c.at > Manner.CUT or Thread.data.threads[c.t] == nil then return nil end
    return c.t, c.s, c.danger
end
-- One more thing talked over today. True: they have had enough.
function Manner.tire(rec, who)
    local day = math.floor(Places.now() / 1440)
    if rec.pat == nil or rec.pat.d ~= day then rec.pat = { d = day, n = 0 } end
    rec.pat.n = rec.pat.n + 1
    local most = Manner.PATIENCE + math.max(-4, math.min(8, Bond.trust(rec, who) / 5)) - (Traits.personality(rec, "loner") - 50) / 12
    return rec.pat.n > most
end

function Manner.describe(rec) return "Talks: " .. Manner.voice(rec) end

return Manner
