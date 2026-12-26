-- HN_Ways.lua (ethics-plan.md, stage E1): the ways of a group.
--
-- (Joe, 2026-12-25: a lieutenant "that you've chosen or voted for depending on your group
-- ethics"; and, asked whether to wait for them: "Build ethics first".)
--
-- A group has ways: what its people hold to be right, on questions that come in pairs. Nobody
-- sets them in a menu and no number of them is ever shown. They are read off the people:
--   * each survivor leans one way or the other by their nature (Ways.lean), and by what they have
--     lived through (rec.ways: room for it, nothing writes there yet);
--   * a group's way is its people's leanings, weighed by how much each is listened to
--     (Group.says); the one who leads counts for more (Ways.LEADER);
--   * it is settled once, with the group's own blurred line (HN_Grey), and kept: it turns only
--     when its people have come to lean clearly the other way (Ways.HOLD);
--   * in a group you lead, you can say how it is to be (Ways.declare). That holds while you lead.
--     Whoever of yours leans the other way holds it against you a little, by how far they lean.
--
-- The first pair, and the only one so far: who decides.
--   "strong"  the one who leads decides. Who stands in for the leader is the one the leader named.
--   "all"     everybody has a say. They settle among themselves who stands in.
-- For you (HN_Lead asks through Lead.waysHook): under "strong" only the second you named counts,
-- and with none named there is none; your people bring it up when you talk to them. Under "all"
-- your people settle on one. Naming a second yourself is saying "the one who leads decides"; telling
-- them to settle it is saying "everybody has a say". Either is a deed, and costs what it costs.
-- For survivors among themselves, the same: a group whose way is "strong" has one who leads and
-- keeps the lead, and that one has somebody in mind to follow them (whom they trust most). When
-- the one who leads dies, that one leads. In a group of equals it is whoever they listen to, as
-- it always was.
--
-- More pairs (ethics-plan.md, E2) go in Ways.pairs: { a, b = the two sides, lean = fn(rec) ->
-- points toward a }.
--
-- Saved: on a group: g.ways = { [pair] = { v = side, at } }, what its people have settled on;
-- g.heir = whom the one who leads has in mind. With you (Lead.mine): ways = { [pair] = { v, at } },
-- what you said; askedAt = when one of yours last asked you who stands in for you.
--
-- All numbers are Joe's to change.
-- Call rate: Ways.of when somebody asks (who your second is: at the door, in a talk, twice a
-- second while the window is open): a table read when you said how it is; else one pass over
-- the group's people, kept for the game minute. Ways.think once a game day for each group with
-- no player in it: the same pass, and one more over its people for the one who leads. Nothing
-- per frame, nothing per second. No game calls.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Bond = require "HumanNature/HN_Bond"
local Grudge = require "HumanNature/HN_Grudge"
local Group = require "HumanNature/HN_Group"
local Lead = require "HumanNature/HN_Lead"
local Thread = require "HumanNature/HN_Thread"

local Ways = {}
HN.Ways = Ways

Ways.ON = true
Ways.HOLD = 6                 -- points: a way turns when its people lean this far the other way
Ways.LEADER = 2               -- the one who leads counts so many times what they are listened to
Ways.MIND = 4                 -- leaning this far the other way, they mind what you said ...
Ways.COST, Ways.MOST = 0.5, 12 -- ... this much for each point they lean, and never more than this
Ways.ASK_AGAIN = 3 * 1440     -- game minutes before one of yours asks again who stands in for you
Ways.SAY = { pride = 0.3, ambition = 0.3, loyalty = 0.3, kindness = 0.2 } -- who decides: proud and ambitious people lean to "the one who leads"; loyal and kind ones to "everybody"
Ways.last = nil               -- for tests: { k, side, minded }

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end

Ways.pairs = {
    say = { a = "strong", b = "all", lean = function(rec)
        local S = Ways.SAY
        return (pe(rec, "pride") - 50) * S.pride + (pe(rec, "ambition") - 50) * S.ambition - (pe(rec, "loyalty") - 50) * S.loyalty - (pe(rec, "kindness") - 50) * S.kindness
    end },
}

-- How far this one leans toward the first side of a pair, in points (under 0: toward the other).
function Ways.lean(rec, pair)
    local p = Ways.pairs[pair]
    if p == nil or rec == nil then return 0 end
    return p.lean(rec) + (rec.ways ~= nil and rec.ways[pair] or 0)
end

local kept, keptAt = {}, nil
-- How far a group's people lean, each by how much they are listened to.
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

-- The way of a group on a pair: one of the pair's two sides. nil: no such group or pair.
function Ways.of(gid, pair, now)
    local g, p = Group.get(gid), Ways.pairs[pair]
    if g == nil or p == nil or not Ways.ON then return nil end
    now = now or Group.now()
    -- (you lead, and you have said how it is to be)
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

-- You say how it is to be, in a group you lead. Returns how many of yours mind, or nil: not
-- yours to say, or it is so already by your word.
function Ways.declare(key, gid, pair, side, now)
    local g, p = Group.get(gid), Ways.pairs[pair]
    if g == nil or p == nil or (side ~= p.a and side ~= p.b) or Lead.of(gid, now) ~= key then return nil end
    now = now or Group.now()
    local me = Lead.mine(key)
    if me.ways ~= nil and me.ways[pair] ~= nil and me.ways[pair].v == side then return nil end
    local minded = 0
    for _, m in ipairs(Group.members(gid)) do
        local r = Store.get(m)
        local against = Ways.lean(r, pair) * (side == p.a and -1 or 1)
        if r ~= nil and against > Ways.MIND then
            Grudge.add(r, key, math.min(Ways.MOST, against * Ways.COST), now, { k = "ways", what = side == p.a and "decided it alone" or "would not decide it" })
            minded = minded + 1
        end
    end
    me.ways = me.ways or {}
    me.ways[pair] = { v = side, at = now }
    me.askedAt = nil
    Group.touch()
    Ways.last = { k = pair, side = side, minded = minded }
    HN.log("You say how it is to be (" .. pair .. ": " .. side .. "); " .. minded .. " of yours mind")
    return minded
end
-- Does this one mind the way their group has it by your word?
function Ways.minds(rec, pair)
    local p = Ways.pairs[pair]
    local v, said = Ways.of(rec.grp, pair, Group.now())
    if v == nil or not said then return false end
    return Ways.lean(rec, pair) * (v == p.a and -1 or 1) > Ways.MIND
end

---------------------------------------------------------------------------
-- Who stands in for the one who leads
---------------------------------------------------------------------------

-- For a group you lead (HN_Lead): "chosen": only the one you named; "voted": they settle it.
function Ways.second(gid, key)
    local way = Ways.of(gid, "say", Group.now())
    if way == nil then return nil end
    return way == "strong" and "chosen" or "voted"
end
Lead.waysHook = Ways.second

-- Among survivors, once a game day: in a group whose way is "the one who leads decides", one of
-- them leads and keeps the lead, and has somebody in mind to follow them.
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
-- The one who led is gone: whom they had in mind leads, if still of the group (HN_Lead asks).
Lead.heirHook = function(gid, g)
    local r = g.heir ~= nil and Store.get(g.heir) or nil
    local heir = r ~= nil and r.grp == gid and g.heir or nil
    g.heir = nil
    return heir
end

---------------------------------------------------------------------------
-- Said
---------------------------------------------------------------------------

-- Your second is the one you name: nobody is named yet, and this one of yours wonders.
Thread.facts["ways.waiting"] = function(c)
    local gid = c.rec.grp
    if not Lead.isMine(c.who, c.rec) then return false end
    local at = Lead.mine(c.who).askedAt
    if at ~= nil and Group.now() - at < Ways.ASK_AGAIN then return false end
    return Ways.second(gid, c.who) == "chosen" and Lead.second(gid, Group.now()) == nil
end
-- You can tell this one of yours to settle it among themselves: it is not so already.
Thread.facts["ways.cansettle"] = function(c)
    if not Lead.isMine(c.who, c.rec) then return false end
    return Ways.of(c.rec.grp, "say", Group.now()) ~= "all"
end
Thread.facts["ways.glad"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "glad" end
Thread.effects["ways"] = function(c, word)
    local gid = c.rec.grp
    if not Lead.isMine(c.who, c.rec) then return end
    if word == "later" then
        Lead.mine(c.who).askedAt = Group.now()
    elseif word == "all" or word == "strong" then
        Ways.declare(c.who, gid, "say", word, Group.now())
        if c.st.talk ~= nil then c.st.talk.pres = Ways.minds(c.rec, "say") and "sour" or "glad" end
    end
end

function Ways.reset() Ways.touch() Ways.last = nil end

-- (the talk may have been read before this file was: what it left out for want of these facts
-- is read again. Once, as this file loads.)
HN.tryOnce("ways.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.whosecond"] == nil then Thread.add(require "HumanNature/HN_TalkData") end
end)

return Ways
