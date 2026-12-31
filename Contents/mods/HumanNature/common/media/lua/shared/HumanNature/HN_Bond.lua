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

Bond.REST = 0.2
Bond.KNOWN_DAY, Bond.KNOWN_MOST = 0.5, 10
Bond.FRIEND = 25
Bond.FRIEND_LOVE = 12
Bond.STANCE = 1
Bond.STANCE_MOST = 45
Bond.STANCE_FEAR = 0.5
Bond.FORGIVE, Bond.FORGIVE_MOST = 0.01, 0.6
Bond.LINE = { love = 20, fear = 20, need = 12 }
Bond.LOYAL = 0.1
Bond.STRONG, Bond.WEAK = 1.3, 0.4
Bond.WEAK_HP = 40
Bond.STARTED_MS = 600000
Bond.THREAT, Bond.THREAT_FEAR = 8, 15
Bond.THANKS_MS = 60000
Bond.more = nil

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

function Bond.friend(rec, who, now)
    if rec.gr == nil or rec.gr[who] == nil then return false end
    now = now or Grudge.now()
    return Bond.love(rec, who, now) >= Bond.FRIEND_LOVE and Bond.trust(rec, who, now) >= Bond.FRIEND
end

function Bond.fear(rec, who, now, show)
    local v = Grudge.fearLevel(rec, who, now)
    if v <= 0 or show == nil then return v end
    if show.down or (show.hp or 100) < Bond.WEAK_HP then return v * Bond.WEAK end
    if (show.wd or 0) > (show.mine or 0) then return v * Bond.STRONG end
    return v
end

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

function Bond.line(rec, reason)
    return math.max(5, Bond.LINE[reason] - (Traits.personality(rec, "loyalty") - 50) * Bond.LOYAL)
end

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

function Bond.reason(rec, who)
    local e = rec.gr ~= nil and rec.gr[who] or nil
    if e == nil then return nil, nil end
    return Grudge.goodLevel(rec, who) > 0 and e.pos ~= nil and e.pos.what or nil, Grudge.level(rec, who) > 0 and e.what or nil
end

function Bond.forgive(rec, who, now)
    return 1 - math.min(Bond.FORGIVE_MOST, Bond.love(rec, who, now) * Bond.FORGIVE)
end

function Bond.deed(rec, who, kind, whom, body, st, more)
    local got, off = Grudge.deed(rec, who, kind, nil, more)
    if got <= 0 and off <= 0 then return got, off end
    if (kind == "saved" or kind == "treated" or kind == "gift") and HN.Folk ~= nil and Store.get(who) ~= nil then HN.Folk.saw(rec, who, "helped") end
    if kind == "saved" then
        if HN.Word ~= nil and Store.get(who) == nil then HN.Word.mark(rec, who, "saved") HN.Word.turn(rec, who, nil, 12) end
        HN.log(Store.fullName(rec) .. " thinks better of " .. whom .. ": " .. Grudge.DEEDS.saved.words)
        local now = HN.now()
        if body ~= nil and st ~= nil and not st.fleeing and st.down == nil and (st.thankedAt == nil or now - st.thankedAt >= Bond.THANKS_MS) then
            st.thankedAt = now
            Talk.say(rec.id, body, Talk.wording("thanks", Talk.manner(rec, st)))
            if HN.Signs ~= nil then HN.Signs.show(body, rec, st, "thanks") end
        end
    end
    return got, off
end

function Bond.threat(rec, who)
    Grudge.add(rec, who, Bond.THREAT * Bond.forgive(rec, who), nil, { k = "struck", what = "a gun held on them" })
    Grudge.scare(rec, who, Bond.THREAT_FEAR)
    HN.log(Store.fullName(rec) .. " holds the gun you kept on them against you")
end
Defend.heldHook = Bond.threat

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

function Bond.time(rec, who, mins)
    if mins <= 0 or Grudge.holds(rec, who) then return end
    local st = HN.RT.walk[rec.id]
    local k = st ~= nil and Stance.toward(st, who) or nil
    if k == "shun" or k == "afraid" or k == "against" then return end
    Grudge.deed(rec, who, "time", nil, { v = Grudge.DEEDS.time.v * mins / 60 })
end
Meet.timeHook = Bond.time

Stance.addHook = function(rec, st, who)
    if rec.gr == nil or rec.gr[who] == nil then return nil end
    local good, fear = Grudge.goodLevel(rec, who), Grudge.fearLevel(rec, who)
    local v = fear * Bond.STANCE_FEAR - math.min(Bond.STANCE_MOST, good * Bond.STANCE)
    if v == 0 then return nil end
    return v, v < 0 and "what they did for them" or "afraid of them"
end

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
