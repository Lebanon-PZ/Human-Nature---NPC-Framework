-- HN_Bond.lua (v0.2.109, interaction-plan.md P3): what somebody holds for you and against you,
-- and what comes of it: trust, and love, fear and need.
--
-- The memory itself is HN_Grudge's, one entry per person about each person they know: what is
-- held against them, what for them, how feared they are, what was had from them. This file only
-- reads it, and tells it what happened. Nothing here is stored and nothing ticks: every number
-- is worked out, when asked, from "how much, since when".
--
-- Trust (Bond.trust): their own resting view of people (Bond.rest: the trusting drift back to
-- mild goodwill, the wary to mild doubt), plus what they hold for you, less what they hold
-- against you, plus how long they have known you. How fast deeds count is their trusting nature
-- too (Grudge.taking): a trusting person gets there in days, a wary one in weeks.
--
-- Three reasons to stay with somebody, kept apart (Joe, 2026-12-23: "Love is Rick, Fear is
-- Negan, Need is Jesus from the walking dead"):
--   love   the good side of the memory, less the bad
--   fear   what you did to them or in front of them, by their nerve; more while you look the
--          stronger, much less while you are badly hurt or down. It fades fastest
--   need   what they had from you lately (safety today; food, treatment, a bed with later
--          stages), as far as they are short of it now: read from their real hunger, wounds,
--          weapon and home. Nothing short: no need
-- Bond.why says which of them would hold somebody, and how far: over the line, which their
-- loyalty moves (Bond.line). Parties (P7) and homes (P9) read it.
--
-- What reads trust today:
--   * HN_Stance: a friend may come close, weapon out or not; somebody feared is kept off;
--   * Flee.alliesHook: they run to friends, and hold steadier in a fight beside them;
--   * HN_Talk: a grudge no longer shuts somebody up for ever when there is more on the good side;
--   * HN_Defend: one who takes what they can, or kills on sight, does not start on a friend;
--   * a blow from a friend is held less against them (Bond.forgive).
--
-- What happened, and who tells: a zombie after them killed (saved), or one beside them in a
-- fight (beside): RT.onZombieDead; time in each other's sight in peace: HN_Meet, as faces are
-- noted; a kind word: HN_Talk. Later stages call Grudge.deed with their own kinds.
-- Knowledge from sight: a deed they could not see did not happen, as far as they know.
--
-- Who started it (Bond.started). Somebody hostile who comes at you began it: whoever saw that,
-- they themselves included, does not hold your hitting back against you. Somebody who saw only
-- the end does. As in life.
--
-- A weapon pointed at them (Joe, 2026-12-23: "melee is a reation, a ranged weapon is a threat
-- after a warning to put it down"): HN_Defend. A gun kept on them after the warning is held
-- against you and feared (Bond.threat). One pointed at a zombie past them is nothing.
--
-- No number of this is ever shown to a player (Joe: "never. not even in a seperate mode"). It
-- shows in what they do and say. An add-on can read Bond.trust, love, fear, need and why.
-- Hooks: Bond.more (fn(rec, who, now) -> points of trust, on top).
--
-- Call rates: on the event, or when asked: a stance (once a second for a survivor who sees you),
-- a fight's company, a choice. About thirty table reads and compares; no game calls.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"

local Bond = {}
HN.Bond = Bond

Bond.REST = 0.2            -- their resting view of anybody: per point of trust over 50 (10 at most)
Bond.KNOWN_DAY, Bond.KNOWN_MOST = 0.5, 10 -- how long they have known you: per day since they first met you
Bond.FRIEND = 25           -- trust from which somebody is a friend ...
Bond.FRIEND_LOVE = 12      -- ... with this much of it earned
Bond.STANCE = 1            -- each point of love takes this off how uneasy you make them ...
Bond.STANCE_MOST = 45
Bond.STANCE_FEAR = 0.5     -- ... and each point of fear puts this on
Bond.FORGIVE, Bond.FORGIVE_MOST = 0.01, 0.6 -- a blow counts this much less per point of love
Bond.LINE = { love = 20, fear = 20, need = 12 } -- from here it would hold somebody
Bond.LOYAL = 0.1           -- the line is lower by this per point of loyalty over 50 (they are harder to lose)
Bond.STRONG, Bond.WEAK = 1.3, 0.4 -- fear while you look the stronger, and while you are badly hurt or down
Bond.WEAK_HP = 40
Bond.STARTED_MS = 600000   -- "they started it" is remembered this long
Bond.THREAT, Bond.THREAT_FEAR = 8, 15 -- a gun kept on them after the warning: held against you, and feared
Bond.THANKS_MS = 60000
Bond.more = nil

---------------------------------------------------------------------------
-- What it comes to
---------------------------------------------------------------------------

function Bond.rest(rec) return (Traits.personality(rec, "trust") - 50) * Bond.REST end

function Bond.love(rec, who, now)
    if rec.gr == nil or rec.gr[who] == nil then return 0 end
    local v = Grudge.goodLevel(rec, who, now) - Grudge.level(rec, who, now)
    if v < 0 then return 0 end
    return v
end

function Bond.trust(rec, who, now)
    now = now or Grudge.now()
    local v = Bond.rest(rec) + Grudge.goodLevel(rec, who, now) - Grudge.level(rec, who, now)
    local m = Meet.met(rec, who)
    if m ~= nil then v = v + math.min(Bond.KNOWN_MOST, (now - m.f) / 1440 * Bond.KNOWN_DAY) end
    if Bond.more ~= nil then v = v + (HN.tryOnce("bond.more", Bond.more, rec, who, now) or 0) end
    return v
end

-- A friend: trusted, and by what they did, not only by a trusting nature.
function Bond.friend(rec, who, now)
    if rec.gr == nil or rec.gr[who] == nil then return false end
    now = now or Grudge.now()
    return Bond.love(rec, who, now) >= Bond.FRIEND_LOVE and Bond.trust(rec, who, now) >= Bond.FRIEND
end

-- show: what shows of them now ({ hp, down, wd = their weapon's top damage, mine = this one's }),
-- or nil when they are not here.
function Bond.fear(rec, who, now, show)
    local v = Grudge.fearLevel(rec, who, now)
    if v <= 0 or show == nil then return v end
    if show.down or (show.hp or 100) < Bond.WEAK_HP then return v * Bond.WEAK end
    if (show.wd or 0) > (show.mine or 0) then return v * Bond.STRONG end
    return v
end

-- How short they are of each thing now, 0 to 1. The hook for what later stages can give.
Bond.SHORT = {
    safety = function(rec)
        local h = Fight.held[rec.id]
        local v = (h == nil or h.item == nil) and 0.6 or 0.2
        if rec.shk ~= nil then v = v + 0.2 end
        if Health.overall(rec) < 70 then v = v + 0.2 end
        return v
    end,
    food = function(rec) return math.min(1, 0.2 + Needs.level(rec, "hunger") * 0.3) end,
    water = function(rec) return math.min(1, 0.2 + Needs.level(rec, "thirst") * 0.3) end,
    care = function(rec) return math.min(1, (100 - Health.overall(rec)) / 50) end,
    home = function(rec) return rec.home == nil and 0.8 or 0.1 end,
}
function Bond.need(rec, who, now)
    local e = rec.gr ~= nil and rec.gr[who] or nil
    if e == nil or e.got == nil then return 0 end
    local v = 0
    for kind in pairs(e.got) do
        local short = Bond.SHORT[kind]
        if short ~= nil then v = v + Grudge.gotLevel(rec, who, kind, now) * short(rec) end
    end
    return v
end

-- From where a reason holds this person: the loyal are held by less, and so let go later.
function Bond.line(rec, reason)
    return math.max(5, Bond.LINE[reason] - (Traits.personality(rec, "loyalty") - 50) * Bond.LOYAL)
end

-- What would hold them to this person: "love", "fear", "need" or nil, how far over its line,
-- and all three. (Love wins a tie: it is what they would say themselves.)
function Bond.why(rec, who, now, show)
    now = now or Grudge.now()
    local all = { love = Bond.love(rec, who, now), fear = Bond.fear(rec, who, now, show), need = Bond.need(rec, who, now) }
    local best, over = nil, 0
    for _, r in ipairs({ "love", "need", "fear" }) do
        local o = all[r] - Bond.line(rec, r)
        if o >= 0 and (best == nil or o > over) then best, over = r, o end
    end
    return best, over, all
end

-- The reason in words, for a refusal or a thank-you: the best and the worst of what they know.
function Bond.reason(rec, who)
    local e = rec.gr ~= nil and rec.gr[who] or nil
    if e == nil then return nil, nil end
    return Grudge.goodLevel(rec, who) > 0 and e.pos ~= nil and e.pos.what or nil, Grudge.level(rec, who) > 0 and e.what or nil
end

---------------------------------------------------------------------------
-- What happens
---------------------------------------------------------------------------

-- How much of a blow from this person counts: less from a friend ("forgives a mistake").
function Bond.forgive(rec, who, now)
    return 1 - math.min(Bond.FORGIVE_MOST, Bond.love(rec, who, now) * Bond.FORGIVE)
end

-- A deed they saw. Says so in the log, and out loud when it was their life. whom: "you" or a name.
function Bond.deed(rec, who, kind, whom, body, st, more)
    local got, off = Grudge.deed(rec, who, kind, nil, more)
    if got <= 0 and off <= 0 then return got, off end
    if (kind == "saved" or kind == "treated" or kind == "gift") and HN.Folk ~= nil and Store.get(who) ~= nil then HN.Folk.saw(rec, who, "helped") end -- (v0.2.120)
    if kind == "saved" then
        if HN.Word ~= nil and Store.get(who) == nil then HN.Word.mark(rec, who, "saved") HN.Word.turn(rec, who, nil, 12) end -- (v0.2.118)
        HN.log(Store.fullName(rec) .. " thinks better of " .. whom .. ": " .. Grudge.DEEDS.saved.words)
        local now = HN.now()
        if body ~= nil and st ~= nil and not st.fleeing and st.down == nil and (st.thankedAt == nil or now - st.thankedAt >= Bond.THANKS_MS) then
            st.thankedAt = now
            Talk.say(rec.id, body, Talk.wording("thanks", Talk.manner(rec, st)))
            if HN.Signs ~= nil then HN.Signs.show(body, rec, st, "thanks") end -- (v0.2.111)
        end
    end
    return got, off
end

-- A gun was kept on them after they said to lower it. Once per threat.
function Bond.threat(rec, who)
    Grudge.add(rec, who, Bond.THREAT * Bond.forgive(rec, who), nil, { k = "struck", what = "a gun held on them" })
    Grudge.scare(rec, who, Bond.THREAT_FEAR)
    HN.log(Store.fullName(rec) .. " holds the gun you kept on them against you")
end
Defend.heldHook = Bond.threat

-- Somebody (id) comes at a person without having been struck: they began it. Everybody who sees
-- them at that moment knows, and so do they.
function Bond.started(id)
    local now = HN.now()
    for oid in pairs(HN.RT.bodies) do
        local st = HN.RT.walkState(oid)
        if oid == id or not st.asleep and Meet.sees(st, id, now) then
            if st.sawStart == nil then st.sawStart = {} end
            st.sawStart[id] = now
        end
    end
end
Defend.startHook = Bond.started
function Bond.sawStart(st, id)
    local at = st ~= nil and st.sawStart ~= nil and st.sawStart[id] or nil
    return at ~= nil and HN.now() - at <= Bond.STARTED_MS
end

-- Time in each other's sight, near, in peace (HN_Meet: as a face is noted again). mins: since
-- the last time, in game minutes.
function Bond.time(rec, who, mins)
    if mins <= 0 or Grudge.holds(rec, who) then return end
    local st = HN.RT.walk[rec.id]
    local k = st ~= nil and Stance.toward(st, who) or nil
    if k == "shun" or k == "afraid" or k == "against" then return end
    Grudge.deed(rec, who, "time", nil, { v = Grudge.DEEDS.time.v * mins / 60 })
end
Meet.timeHook = Bond.time

---------------------------------------------------------------------------
-- Who reads it
---------------------------------------------------------------------------

-- How uneasy they are about somebody (HN_Stance): what they hold against them is in its own sum.
Stance.addHook = function(rec, st, who)
    if rec.gr == nil or rec.gr[who] == nil then return nil end
    local good, fear = Grudge.goodLevel(rec, who), Grudge.fearLevel(rec, who)
    local v = fear * Bond.STANCE_FEAR - math.min(Bond.STANCE_MOST, good * Bond.STANCE)
    if v == 0 then return nil end
    return v, v < 0 and "what they did for them" or "afraid of them"
end

-- Friends, where they were last seen: to run to, and to stand beside.
Flee.alliesHook = function(rec, st, now, add)
    if rec.gr == nil then return end
    if st.seenX ~= nil and st.seenAt ~= nil and now - st.seenAt <= Flee.ALLY_SEEN_MS and not Flee.trustPlayer[rec.id] then
        local player = getSpecificPlayer(0)
        if player ~= nil and Bond.friend(rec, Grudge.key(player)) then add(st.seenX, st.seenY, st.seenZ or 0, "you") end
    end
    if st.ppl == nil then return end
    for id, e in pairs(st.ppl) do
        if now - e.at <= Flee.ALLY_SEEN_MS and Bond.friend(rec, id) then
            local o = Store.get(id)
            add(e.x, e.y, e.z, o ~= nil and Store.fullName(o) or "a friend")
        end
    end
end

---------------------------------------------------------------------------
-- For the list, in words only
---------------------------------------------------------------------------

function Bond.word(v)
    if v < 5 then return "hardly at all" end
    if v < 15 then return "a little" end
    if v < 30 then return "a good deal" end
    return "very much"
end
Bond.HOLDS = { love = "would stay with %s out of fondness", fear = "would do as %s says, out of fear", need = "would stay with %s for what they get" }

function Bond.describe(rec, me)
    local out = {}
    if rec.gr == nil then return out end
    local now = Grudge.now()
    for who in pairs(rec.gr) do
        local o = who ~= me and Store.get(who) or nil
        local whom = who == me and "you" or (o ~= nil and Store.fullName(o) or who)
        local why, _, all = Bond.why(rec, who, now)
        local bits = {}
        if all.love >= 1 then bits[#bits + 1] = "fond of " .. whom .. " " .. Bond.word(all.love) .. (rec.gr[who].pos.what ~= nil and " (" .. rec.gr[who].pos.what .. ")" or "") end
        if all.fear >= 1 then bits[#bits + 1] = "afraid of " .. whom .. " " .. Bond.word(all.fear) end
        if all.need >= 1 then bits[#bits + 1] = "needs " .. whom .. " " .. Bond.word(all.need) end
        if why ~= nil then bits[#bits + 1] = string.gsub(Bond.HOLDS[why], "%%s", function() return whom end) end
        if Bond.friend(rec, who, now) then bits[#bits + 1] = "a friend" end
        if #bits > 0 then
            local t = table.concat(bits, "; ")
            out[#out + 1] = string.upper(string.sub(t, 1, 1)) .. string.sub(t, 2)
        end
    end
    table.sort(out)
    return out
end

return Bond
