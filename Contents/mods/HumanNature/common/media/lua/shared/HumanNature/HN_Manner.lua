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
Manner.OWN = 22
Manner.ANGRY = 8
Manner.CUT = 1440
Manner.KEEP, Manner.DROP = 1500, 400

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

Manner.store = nil
local loose = {}
function Manner.heard()
    if Manner.store ~= nil then
        local t = HN.tryOnce("manner.store", Manner.store)
        if t ~= nil then return t end
    end
    return loose
end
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

local WHY = { danger = true, left = true, you = true, lost = true, wound = true }
function Manner.over(rec, t, why)
    rec.cut = nil
    if WHY[why] and t.cur ~= nil and t.view ~= nil and t.view.picks ~= nil and t.view.picks[1] ~= nil and t.view.picks[1].to ~= nil then
        rec.cut = { t = t.cur[1], s = t.cur[2], at = Places.now(), who = Grudge.key(t.player), danger = why == "danger" or nil }
    end
end
function Manner.resume(rec, who)
    local c = rec.cut
    if c == nil then return nil end
    rec.cut = nil
    if c.who ~= who or Places.now() - c.at > Manner.CUT or Thread.data.threads[c.t] == nil then return nil end
    return c.t, c.s, c.danger
end
function Manner.describe(rec) return "Talks: " .. Manner.voice(rec) end

return Manner
