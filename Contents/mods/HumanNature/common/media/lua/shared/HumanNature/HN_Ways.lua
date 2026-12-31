local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Bond = require "HumanNature/HN_Bond"
local Grudge = require "HumanNature/HN_Grudge"
local Group = require "HumanNature/HN_Group"
local Lead = require "HumanNature/HN_Lead"
local War = require "HumanNature/HN_War"
local Thread = require "HumanNature/HN_Thread"

local Ways = {}
HN.Ways = Ways

Ways.ON = true
Ways.HOLD = 6
Ways.LEADER = 2
Ways.MIND = 4
Ways.COST, Ways.MOST = 0.5, 12
Ways.ASK_AGAIN = 3 * 1440
Ways.SAY = { pride = 0.3, ambition = 0.3, loyalty = 0.3, kindness = 0.2 }
Ways.OVER = { base = 2, lean = 0.4, you = 0.15, gap = 0.25, passed = 6, pride = 0.15, word = 1.5, stood = 0.5, days = 7, blood = 20, most = 24, speak = 5, back = 0.6 }
Ways.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end

Ways.pairs = {
    say = { a = "strong", b = "all", lean = function(rec)
        local S = Ways.SAY
        return (pe(rec, "pride") - 50) * S.pride + (pe(rec, "ambition") - 50) * S.ambition - (pe(rec, "loyalty") - 50) * S.loyalty - (pe(rec, "kindness") - 50) * S.kindness
    end },
}

function Ways.lean(rec, pair)
    local p = Ways.pairs[pair]
    if p == nil or rec == nil then return 0 end
    return p.lean(rec) + (rec.ways ~= nil and rec.ways[pair] or 0)
end

local kept, keptAt = {}, nil
function Ways.weigh(gid, pair, now)
    now = now or Group.now()
    local minute = math.floor(now)
    if keptAt ~= minute then kept, keptAt = {}, minute end
    local id = gid .. "|" .. pair
    if kept[id] ~= nil then return kept[id] end
    local says = Group.says(gid, now).v
    local lead = Lead.of(gid, now)
    local sum, n = 0, 0
    for _, m in ipairs(Group.members(gid)) do
        local w = (says[m] or 1) * (m == lead and Ways.LEADER or 1)
        sum, n = sum + Ways.lean(Store.get(m), pair) * w, n + w
    end
    local v = n > 0 and sum / n or 0
    kept[id] = v
    return v
end
function Ways.touch() kept, keptAt = {}, nil end

function Ways.of(gid, pair, now)
    local g, p = Group.get(gid), Ways.pairs[pair]
    if g == nil or p == nil or not Ways.ON then return nil end
    now = now or Group.now()
    local who = Lead.of(gid, now)
    if who ~= nil and Lead.isYou(who) then
        local said = Lead.mine(who).ways
        if said ~= nil and said[pair] ~= nil then return said[pair].v, true end
    end
    local w = g.ways ~= nil and g.ways[pair] or nil
    local v = Ways.weigh(gid, pair, now)
    if w == nil then
        w = { v = Group.over(gid, "ways." .. pair, "way", v, now) and p.a or p.b, at = now }
        g.ways = g.ways or {}
        g.ways[pair] = w
    elseif (w.v == p.a and v < -Ways.HOLD) or (w.v == p.b and v > Ways.HOLD) then
        w.v, w.at = w.v == p.a and p.b or p.a, now
        HN.log(Group.name(gid) .. " have come to see it another way (" .. pair .. ": " .. w.v .. ")")
    end
    return w.v
end

function Ways.saidCost(rec, pair, side)
    local p = Ways.pairs[pair]
    if rec == nil or p == nil then return 0 end
    local against = Ways.lean(rec, pair) * (side == p.a and -1 or 1)
    if against <= Ways.MIND then return 0 end
    return math.min(Ways.MOST, against * Ways.COST)
end
function Ways.declare(key, gid, pair, side, now)
    local g, p = Group.get(gid), Ways.pairs[pair]
    if g == nil or p == nil or (side ~= p.a and side ~= p.b) or Lead.of(gid, now) ~= key then return nil end
    now = now or Group.now()
    local me = Lead.mine(key)
    if me.ways ~= nil and me.ways[pair] ~= nil and me.ways[pair].v == side then return nil end
    local minded = 0
    local given = pair == "say" and side == p.b and me.over ~= nil
    for _, m in ipairs(Group.members(gid)) do
        local r = Store.get(m)
        local c = Ways.saidCost(r, pair, side)
        if c > 0 and not (given and Ways.sore(r, key, now)) then
            Grudge.add(r, key, c, now, { k = "ways", what = side == p.a and "decided it alone" or "would not decide it" })
            minded = minded + 1
        end
    end
    me.ways = me.ways or {}
    me.ways[pair] = { v = side, at = now }
    me.askedAt = nil
    if pair == "say" and side == "all" then Ways.back(key, now) end
    Group.touch()
    Ways.last = { k = pair, side = side, minded = minded }
    HN.log("You say how it is to be (" .. pair .. ": " .. side .. "); " .. minded .. " of yours mind")
    return minded
end
function Ways.minds(rec, pair)
    local p = Ways.pairs[pair]
    local v, said = Ways.of(rec.grp, pair, Group.now())
    if v == nil or not said then return false end
    return Ways.lean(rec, pair) * (v == p.a and -1 or 1) > Ways.MIND
end

function Ways.stake(gid, key, now)
    local O = Ways.OVER
    now = now or Group.now()
    local me = Lead.mine(key)
    local s = 1
    if me.ways ~= nil and me.ways.say ~= nil and me.ways.say.v == "all" then s = s * O.word end
    local lt = me.lt
    if lt ~= nil and lt.how == "voted" and lt.at ~= nil and now > lt.at then
        local d = (now - lt.at) / 1440
        s = s * (1 + O.stood * d / (d + O.days))
    end
    local g = Group.get(gid)
    local blood = 0
    for side in pairs(g ~= nil and g.mem or {}) do blood = blood + War.cost(gid, side, now) end
    return s * O.blood / (O.blood + blood)
end
function Ways.overCost(rec, key, old, new, stake, now)
    if rec == nil or rec.id == new then return 0 end
    local O = Ways.OVER
    local v = O.base - math.max(0, Ways.lean(rec, "say")) * O.lean - Bond.trust(rec, key, now) * O.you
    if rec.id == old then
        v = v + O.passed + (pe(rec, "pride") - 50) * O.pride + (pe(rec, "ambition") - 50) * O.pride
    else
        v = v + (Bond.trust(rec, old, now) - Bond.trust(rec, new, now)) * O.gap
    end
    v = v * (stake or 1)
    local said = Ways.saidCost(rec, "say", "strong")
    if v <= 0 then return said end
    return said + O.most * v / (v + O.most)
end
function Ways.overrule(key, gid, old, new, now)
    if Group.get(gid) == nil or old == nil or old == new or Lead.of(gid, now) ~= key then return nil end
    now = now or Group.now()
    local O = Ways.OVER
    local stake = Ways.stake(gid, key, now)
    local sore, tell, til, minded = {}, {}, {}, 0
    for _, m in ipairs(Group.members(gid)) do
        local r = Store.get(m)
        local c = Ways.overCost(r, key, old, new, stake, now)
        if c >= Grudge.MIN then
            Grudge.add(r, key, c, now, { k = "ways", what = m == old and "passed them over" or "put their pick aside" })
            sore[m], minded = c, minded + 1
            til[m] = now + (Grudge.goneIn(r, key, now) or Grudge.FADE_MIN)
            if Group.over(gid, "ways.sore", m, c - O.speak, now) then tell[m] = true end
        end
    end
    local me = Lead.mine(key)
    me.ways = me.ways or {}
    me.ways.say = { v = "strong", at = now }
    me.askedAt = nil
    local or0 = Store.get(old)
    me.over = { at = now, old = old, new = new, sore = sore, tell = tell, til = til, name = or0 ~= nil and Store.fullName(or0) or nil }
    Group.touch()
    Ways.last = { k = "over", old = old, new = new, minded = minded, stake = stake }
    HN.log("You put aside the one your people settled on; " .. minded .. " of yours mind")
    return minded
end
function Ways.back(key, now)
    local me = Lead.mine(key)
    local o = me.over
    if o == nil then return 0 end
    local n = 0
    for id, c in pairs(o.sore or {}) do
        local r = Store.get(id)
        if r ~= nil and Ways.sore(r, key, now) then
            Grudge.mend(r, key, c * Ways.OVER.back, now)
            n = n + 1
        end
    end
    me.over = nil
    return n
end
function Ways.sore(rec, key, now)
    local o = Lead.mine(key).over
    if rec == nil or o == nil or o.sore == nil or o.sore[rec.id] == nil then return false end
    now = now or Group.now()
    if o.til ~= nil and o.til[rec.id] ~= nil and now >= o.til[rec.id] then return false end
    return Grudge.holds(rec, key, now)
end

function Ways.second(gid, key)
    local way = Ways.of(gid, "say", Group.now())
    if way == nil then return nil end
    return way == "strong" and "chosen" or "voted"
end
Lead.waysHook = Ways.second

function Ways.think(gid, g, now)
    if not Ways.ON or g.you ~= nil then return end
    if Ways.of(gid, "say", now) ~= "strong" then
        g.heir = nil
        return
    end
    local lead = Lead.of(gid, now)
    if lead == nil then
        lead = Group.says(gid, now).top
        if lead == nil then return end
        g.lead = lead
        HN.log(Store.fullName(Store.get(lead)) .. " leads " .. Group.name(gid))
    end
    local lr = Store.get(lead)
    local best, bv = nil, nil
    for _, m in ipairs(Group.members(gid)) do
        if m ~= lead then
            local t = Bond.trust(lr, m, now)
            if bv == nil or t > bv then best, bv = m, t end
        end
    end
    g.heir = best
end
Group.onThink(Ways.think)
Lead.heirHook = function(gid, g)
    local r = g.heir ~= nil and Store.get(g.heir) or nil
    local heir = r ~= nil and r.grp == gid and g.heir or nil
    g.heir = nil
    return heir
end

Thread.facts["ways.waiting"] = function(c)
    local gid = c.rec.grp
    if not Lead.isMine(c.who, c.rec) then return false end
    local at = Lead.mine(c.who).askedAt
    if at ~= nil and Group.now() - at < Ways.ASK_AGAIN then return false end
    return Ways.second(gid, c.who) == "chosen" and Lead.second(gid, Group.now()) == nil
end
Thread.facts["ways.cansettle"] = function(c)
    if not Lead.isMine(c.who, c.rec) then return false end
    return Ways.of(c.rec.grp, "say", Group.now()) ~= "all"
end
Thread.facts["ways.glad"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "glad" end
local function toSay(rec, key, now)
    if not Lead.isMine(key, rec) then return false end
    local o = Lead.mine(key).over
    local t = o ~= nil and o.tell ~= nil and o.tell[rec.id] or nil
    if t == nil or t == false then return false end
    if type(t) == "number" and now - t < Ways.ASK_AGAIN then return false end
    return Ways.sore(rec, key, now)
end
Thread.facts["ways.sore"] = function(c) return toSay(c.rec, c.who, Group.now()) end
local Talk = require "HumanNature/HN_Talk"
local came0 = Talk.cameHook
Talk.cameHook = function(rec, st)
    if came0 ~= nil and came0(rec, st) == true then return true end
    local now = nil
    for key, me in pairs(Store.houses("grpLead")) do
        if me.over ~= nil and me.over.tell ~= nil and me.over.tell[rec.id] ~= nil then
            now = now or Group.now()
            if toSay(rec, key, now) then return true end
        end
    end
    return false
end
Thread.facts["ways.passed"] = function(c)
    local o = Lead.mine(c.who).over
    return o ~= nil and o.old == c.rec.id
end
Thread.slots["settled"] = function(c)
    local gid = c.rec ~= nil and c.rec.grp or nil
    if gid == nil or not Lead.isMine(c.who, c.rec) then return nil end
    local id = Lead.settled(gid, Group.now())
    if id == nil then
        local o = Lead.mine(c.who).over
        id = o ~= nil and o.old or nil
    end
    local r = id ~= nil and Store.get(id) or nil
    if r ~= nil then return Store.fullName(r) end
    local o = Lead.mine(c.who).over
    return o ~= nil and o.name or nil
end
Thread.effects["ways"] = function(c, word)
    local gid = c.rec.grp
    if not Lead.isMine(c.who, c.rec) then return end
    if word == "later" then
        Lead.mine(c.who).askedAt = Group.now()
    elseif word == "heard" then
        local o = Lead.mine(c.who).over
        if o ~= nil and o.tell ~= nil and o.tell[c.rec.id] ~= nil then o.tell[c.rec.id] = Group.now() end
    elseif word == "stand" then
        local o = Lead.mine(c.who).over
        if o ~= nil and o.tell ~= nil then o.tell[c.rec.id] = nil end
    elseif word == "all" or word == "strong" then
        local was = word == "all" and Ways.sore(c.rec, c.who, Group.now())
        Ways.declare(c.who, gid, "say", word, Group.now())
        if c.st.talk ~= nil then c.st.talk.pres = not was and Ways.minds(c.rec, "say") and "sour" or "glad" end
    end
end

function Ways.reset() Ways.touch() Ways.last = nil end

HN.tryOnce("ways.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.whosecond"] == nil then Thread.load(true) end
end)

return Ways
