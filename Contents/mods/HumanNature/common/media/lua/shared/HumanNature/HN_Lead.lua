-- HN_Lead.lua (groups-near-plan.md, stage 2b): who leads, who is second, and the house while you
-- are away.
--
-- (Joe, 2026-12-25: "Yes, an NPC can lead a group. They just can't take you over unless you die,
-- at which case it passes to a lieutenant that you've chosen or voted for depending on your group
-- ethics and they take over. The Lt. also runs the base while you're away and reports back over
-- radio. Radio operates with vanilla radio ranges".)
--
--   who leads     A group that formed round you is yours for as long as you live: nobody of it
--                 takes it from you. A house you moved into was theirs first, and stays theirs:
--                 whoever led it leads it, and it goes on deciding for itself (callers, trade,
--                 feuds), with you as one of them. Among survivors only, as before: whoever is
--                 listened to most (Group.says), unless somebody was left the lead: they keep it
--                 while they live and are of the group.
--   your second   Somebody of yours who stands in for you. You name one (said to them; they weigh
--                 it), or your people settle on one: whoever they listen to most. Which of the two
--                 holds is for the group's ways to say (Lead.waysHook: there is no such thing in
--                 the mod yet); until then, the one you named, and if you named nobody the one
--                 they settled on.
--   you die       The group is not yours any more. Your second leads it, your houses are theirs,
--                 and a base of yours is their household's. Your next character is nobody to that
--                 lead: they can ask to live there, as anybody.
--   while you     Somebody comes to your door and you are out: your second, if at home, answers
--   are away      what one of the house can: gives or turns away somebody who asks, pays or
--                 defies a demand, takes what is brought. What is yours to decide (a trade, a
--                 warning, peace, living together) is heard and kept for you. What they gave
--                 comes out of your food store, and is gone when you look. In a house somebody
--                 else leads, that one answers, whether you are in or not.
--   the report    Your second says it into their set there and then (HN_Air: a real set with a
--                 battery, on the channel your people share, as far as the set reaches by the
--                 game's own number). If yours is on, on that channel and in reach, you have
--                 heard it. If not, they tell you when you are back, as anybody of yours would.
--
-- Saved: on a group: g.lead = id (somebody who was left the lead), g.lt = { id, how = "chosen" |
-- "voted", at }, g.was = { key, at } (whose it was). Signs for you: HN_Parley.
--
-- All numbers are Joe's to change. Hooks: Lead.waysHook, fn(gid, key) -> "chosen" | "voted" | nil.
-- Call rate: Lead.of whenever somebody asks who speaks for a group (a table read for a group with
-- no player in it; two more with one). Lead.second: when somebody is at your door, when you ask,
-- and twice a second while the window "People you know" is open. Lead.answer and Lead.report: once
-- for a caller. Lead.youDied: on your death. Nothing by the clock.
-- Game calls: none of its own (HN_Air speaks; the event OnPlayerDeath is added by HN_Others).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Bond = require "HumanNature/HN_Bond"
local Carry = require "HumanNature/HN_Carry"
local House = require "HumanNature/HN_House"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Recruit = require "HumanNature/HN_Recruit"
local Thread = require "HumanNature/HN_Thread"

local Lead = {}
HN.Lead = Lead

Lead.ON = true
Lead.SECOND = { trust = 1, line = 8, nerve = 0.15, ambition = 0.15 } -- asked to be your second: what they make of you, over this; bolder and more ambitious people sooner
Lead.GIVE = { like = 1, kind = 0.3, base = -6 }     -- somebody asks at the door: what they make of them, their own kindness
Lead.PAY = { odds = 25, nerve = 0.4, base = -8 }    -- a demand: each time as strong again as those at home counts this much toward paying
Lead.SAID = { given = "lead.given", no = "lead.sentoff", gave = "lead.paid", refused = "lead.defied", taken = "lead.took", paid = "lead.took", part = "lead.took" } -- what they say at the door
Lead.AIR = { given = "lead.air.given", no = "lead.air.sentoff", gave = "lead.air.paid", refused = "lead.air.defied", taken = "lead.air.took", paid = "lead.air.took", part = "lead.air.took",
    trade = "lead.air.trade", warn = "lead.air.warn", truce = "lead.air.truce", invite = "lead.air.invite", join = "lead.air.join",
    held = "lead.air.held", lost = "lead.air.lost" } -- what they say into the set
Lead.waysHook = nil
Lead.last = nil               -- for tests: { k, who, res, heard }

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function name(rec) return Store.fullName(rec) end
local function house(gid)
    local g = Group.get(gid)
    return g ~= nil and g.hh ~= nil and Store.houses("hh")[g.hh] or nil
end
-- Is this one alive and of that group?
local function of(id, gid)
    local r = id ~= nil and Store.get(id) or nil
    return r ~= nil and r.grp == gid
end

---------------------------------------------------------------------------
-- Who leads
---------------------------------------------------------------------------

-- Did you move into a house that was theirs?
function Lead.movedIn(gid, key)
    local h = house(gid)
    return h ~= nil and h.joined ~= nil and h.joined[key] ~= nil
end
-- Who leads this group: your key, an id, or nil: nobody in particular (whoever is listened to
-- most, as HN_Group has it).
function Lead.of(gid, now)
    local g = Group.get(gid)
    if g == nil or not Lead.ON then return nil end
    if g.you == nil and g.lead == nil then return nil end -- (nearly every group, nearly every time)
    local keys = Group.keys(gid)
    if #keys > 0 and not Lead.movedIn(gid, keys[1]) then return keys[1] end
    if g.lead ~= nil then
        if of(g.lead, gid) then return g.lead end
        g.lead = nil -- (dead, or gone their own way)
    end
    if #keys == 0 then return nil end
    -- (a house you live in, and nobody was left the lead: whoever they listen to most, and that
    -- one keeps it, so that the house you live in has one face from day to day)
    local top = Group.says(gid, now or Group.now()).top
    if top ~= nil then
        g.lead = top
        HN.log(name(Store.get(top)) .. " leads " .. Group.name(gid))
    end
    return top
end
Group.leadHook = Lead.of

-- Does somebody else lead the house you live in?
function Lead.theirs(key)
    local gid = Group.of(key)
    if gid == nil then return false end
    local who = Lead.of(gid, Group.now())
    return who ~= nil and who ~= key
end

---------------------------------------------------------------------------
-- Your second
---------------------------------------------------------------------------

function Lead.ways(gid, key)
    if Lead.waysHook ~= nil then return HN.tryOnce("lead.ways", Lead.waysHook, gid, key) end
    return nil
end
-- The second of a group you lead: an id and how they came to it ("chosen", "voted"); or nil.
function Lead.second(gid, now)
    local g = Group.get(gid)
    if g == nil or not Lead.ON then return nil end
    local keys = Group.keys(gid)
    if #keys == 0 or Lead.movedIn(gid, keys[1]) then return nil end
    local ways = Lead.ways(gid, keys[1])
    local lt = g.lt
    if lt ~= nil and (not of(lt.id, gid) or (lt.how == "chosen" and ways == "voted")) then
        g.lt, lt = nil, nil
    end
    if lt ~= nil then return lt.id, lt.how end
    if ways == "chosen" then return nil end
    local top = Group.says(gid, now or Group.now()).top
    if top == nil then return nil end
    g.lt = { id = top, how = "voted", at = now or Group.now() }
    HN.log(name(Store.get(top)) .. " stands in for you: your people look to them")
    return top, "voted"
end
-- Can you ask this one to be your second?
function Lead.canAsk(key, rec)
    local gid = rec ~= nil and rec.grp or nil
    if gid == nil or Group.get(gid) == nil or Lead.of(gid, Group.now()) ~= key then return false end
    if Lead.ways(gid, key) == "voted" then return false end
    local lt = Group.get(gid).lt
    return not (lt ~= nil and lt.id == rec.id and lt.how == "chosen")
end
-- You ask them. True: they are your second.
function Lead.choose(key, rec, now)
    if not Lead.canAsk(key, rec) then return false end
    local S = Lead.SECOND
    local v = Bond.trust(rec, key, now) * S.trust - S.line + (pe(rec, "nerve") - 50) * S.nerve + (pe(rec, "ambition") - 50) * S.ambition
    local yes = Group.over(rec.grp, "lead.second", rec.id, v, now)
    Lead.last = { k = "choose", who = rec.id, res = yes }
    if not yes then return false end
    Group.get(rec.grp).lt = { id = rec.id, how = "chosen", at = now }
    HN.log(name(rec) .. " is your second now")
    return true
end

---------------------------------------------------------------------------
-- You die
---------------------------------------------------------------------------

-- Your group is theirs now. Returns who leads it, or nil.
function Lead.youDied(key)
    local gid = Group.of(key)
    local g = Group.get(gid)
    if g == nil then return nil end
    local now = Group.now()
    if Lead.of(gid, now) ~= key then
        -- (you lived in a house somebody else leads: one of them is dead, no more)
        Recruit.youLeave(key)
        return nil
    end
    local heir = Lead.second(gid, now) or Group.says(gid, now).top
    local hr = heir ~= nil and Store.get(heir) or nil
    for hid, o in pairs(Store.houses("hh")) do
        if o.you ~= nil and o.you[key] then
            Recruit.unyou(o, key)
            House.tidy(hid)
        end
    end
    if hr ~= nil then
        for _, b in pairs(Store.houses("base")) do
            if b.who == key then
                HN.Settle.hand(b, hr.hh or hr.id) -- (and the plans on it)
                b.h, b.did, b.wish = b.h or 0, b.did or {}, nil -- (a household's, as HN_Settle keeps them: worked on, and let go when nobody lives there)
            end
        end
    end
    g.lead, g.lt, g.was = heir, nil, { key = key, at = now }
    House.touch()
    Group.touch()
    Group.sync(now)
    Parley.sideCheck(key)
    Lead.last = { k = "died", who = heir }
    HN.log("You are dead: " .. (hr ~= nil and (name(hr) .. " leads your people now") or "nobody is left to lead your people"))
    return heir
end

---------------------------------------------------------------------------
-- At the door while you are out; or in a house somebody else leads
---------------------------------------------------------------------------

-- Who of those in (records) answers for the house `key` lives in: the one who leads it, or your
-- second. Returns the record and whether the house is theirs to speak for; nil: nobody who may.
function Lead.host(key, hosts, now)
    local gid = Group.of(key)
    if gid == nil or not Lead.ON then return nil end
    local who = Lead.of(gid, now)
    local want = who
    if who == key then want = Lead.second(gid, now) end
    for i = 1, #hosts do if hosts[i].id == want then return hosts[i], who ~= key end end
    if who == key or who == nil then return nil end
    -- (their house, and the one who leads is out: whoever of those in is listened to most)
    local says, best = Group.says(gid, now).v, nil
    for i = 1, #hosts do
        if best == nil or (says[hosts[i].id] or 0) > (says[best.id] or 0) then best = hosts[i] end
    end
    return best, true
end

-- (the one of the house who did it, and the one of theirs who was there to see it)
local function note(v, host, r, now)
    r.by, r.src = host.id, v.who ~= nil and v.who[1] or nil
    Group.note(v.from, Group.side(v.to), r, now)
end
-- What the one in charge makes of it, and does. Returns what came of it: "given", "no" (somebody
-- asked); "gave", "refused" (a demand); "taken", "paid", "part" (something brought); nil: not
-- theirs to decide.
function Lead.answer(v, host, hosts, now)
    local gid, key = v.from, v.to
    local side = Group.side(key)
    local kind = (v.d or {}).kind or "food"
    local short = Group.get(gid) ~= nil and Commons.short(gid, kind, now) or 0
    local word = Envoy.KIND_WORD[kind] or kind
    local res = nil
    if v.k == "ask" and kind == "food" then -- (out of the food store; anything else asked for is yours to say)
        local G = Lead.GIVE
        local like = Group.view(host, gid, now)
        if Group.over(side, "lead.give", gid, like * G.like + (pe(host, "kindness") - 50) * G.kind + G.base, now) then
            Parley.sign(key, { k = "owed", from = gid, by = host.id, owe = Parley.GIVE, who = v.who, at = now })
            note(v, host, { k = "gift", v = Envoy.THANKS[1] + Envoy.THANKS[2] * short, what = "gave them " .. word .. " when they asked" }, now)
            res = "given"
        else
            note(v, host, { k = "refused", v = -(Envoy.REFUSED[1] + Envoy.REFUSED[2] * short), what = "turned them away when they asked for " .. word, own = true }, now)
            res = "no"
        end
    elseif v.k == "demand" then
        local P = Lead.PAY
        local ours, theirs = 0, 0
        for i = 1, #hosts do ours = ours + Group.might(hosts[i]) end
        for _, r in ipairs(Visit.members(v)) do theirs = theirs + Group.might(r) end
        local w = War.of(gid, side, true)
        if Group.over(side, "lead.pay", gid, (theirs / math.max(1, ours) - 1) * P.odds - (pe(host, "nerve") - 50) * P.nerve + P.base, now) then
            Parley.sign(key, { k = "owed", from = gid, by = host.id, owe = Parley.PAY, who = v.who, at = now })
            note(v, host, { k = "amends", v = War.SETTLED.gave, what = "gave way when it came to it" }, now)
            w.step, w.at = nil, now
            res = "gave"
        else
            Envoy.refused(gid, side, now)
            note(v, host, { k = "defied", v = -3, what = "would not make it good", own = true }, now)
            res = "refused"
        end
    elseif v.k == "gift" or v.k == "pay" then
        local n, sum = 0, 0
        for _, q in ipairs(Visit.cargo(v)) do
            local to = nil
            for i = 1, #hosts do if to == nil and Carry.fits(hosts[i], q.e) then to = hosts[i] end end
            if to ~= nil and Carry.drop(q.rec, q.e) then
                q.e.cg = nil
                if HN.Watch ~= nil and HN.Watch.base(to) ~= nil and Group.youLead(Group.of(key)) then q.e.bs = true end -- (for the base: HN_Deal has it put away)
                Carry.put(to, q.e)
                n, sum = n + 1, sum + Commons.amount(q.e, kind, now)
            end
        end
        if n == 0 then return nil end -- (nobody could take it: it is kept for you to hear of)
        res = "taken"
        local pc = v.k == "pay" and Envoy.all()[(v.d or {}).pact or ""] or nil
        if pc ~= nil then
            pc.v = pc.v - sum
            if pc.v <= 0.1 * ((v.d or {}).owed or 1) or pc.v <= 0.05 then
                Envoy.drop(pc)
                res = "paid"
            else res = "part" end
        end
    end
    if res ~= nil then
        Lead.last = { k = v.k, who = host.id, res = res }
        HN.log(name(host) .. " answers " .. Group.name(gid) .. " for the house (" .. v.k .. "): " .. res)
    end
    return res
end

-- Would you hear what was just said into a set? Yours is on, on that channel, in its reach.
function Lead.heard(m)
    local Air = HN.Air
    if m == nil or Air == nil then return false end
    local set = Air.yourSet()
    return set ~= nil and set.ch == m.ch and HN.dist2(set.x, set.y, m.x, m.y) <= m.r * m.r
end
-- Your second tells you, over the air. what: what came of it (Lead.answer), or what it was. sign:
-- what is kept for you until you have been told (HN_Parley). True: you have heard it.
function Lead.report(host, key, what, sign)
    local Air = HN.Air
    local thought = Lead.AIR[what]
    if Air == nil or thought == nil or not Lead.ON then return false end
    local gid = Group.of(key)
    if gid == nil or Lead.of(gid, Group.now()) ~= key or Lead.second(gid, Group.now()) ~= host.id then return false end
    local m = Air.speak(host, thought, nil, { kind = "report" })
    local heard = Lead.heard(m)
    Lead.last = { k = "report", who = host.id, res = what, heard = heard, sent = m ~= nil }
    if heard and sign ~= nil then Parley.told(key, sign, "told") end
    return heard
end

-- Somebody stood at your door, and somebody of the house was in (HN_Visit, on paper and with
-- bodies). Returns what came of it, and the one who answered; nil: nobody who may answer.
function Lead.door(v, hosts, now, away)
    local host, theirs = Lead.host(v.to, hosts, now)
    if host == nil then return nil end
    local res = Lead.answer(v, host, hosts, now)
    local sign = { k = "told", from = v.from, by = host.id, what = v.k, res = res, d = v.d, at = now }
    Parley.sign(v.to, sign)
    if not theirs and away then Lead.report(host, v.to, res or v.k, sign) end
    return res or "heard", host
end
-- They came to take, and you were out.
function Lead.raided(v, hosts, won, sign, now)
    local host, theirs = Lead.host(v.to, hosts, now)
    if host == nil or theirs then return false end
    return Lead.report(host, v.to, won and "lost" or "held", sign)
end

---------------------------------------------------------------------------
-- Said
---------------------------------------------------------------------------

Thread.facts["lead.can"] = function(c) return Lead.canAsk(c.who, c.rec) end
Thread.facts["lead.second"] = function(c) -- (this one is your second)
    local gid = c.rec.grp
    return gid ~= nil and Group.get(gid) ~= nil and Lead.of(gid, Group.now()) == c.who and Lead.second(gid, Group.now()) == c.rec.id
end
Thread.facts["lead.yes"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "second" end
Thread.facts["lead.theirs"] = function(c) return c.rec.grp ~= nil and Group.of(c.who) == c.rec.grp and Lead.theirs(c.who) end
Thread.facts["lead.this"] = function(c) return c.rec.grp ~= nil and Lead.of(c.rec.grp, Group.now()) == c.rec.id end
Thread.effects["lead"] = function(c, word)
    if word == "second" and c.st.talk ~= nil then
        c.st.talk.pres = Lead.choose(c.who, c.rec, Group.now()) and "second" or "no"
    end
end

function Lead.reset() Lead.last = nil end

-- (the talk may have been read before this file was: what it left out for want of these facts
-- is read again. Once, as this file loads.)
HN.tryOnce("lead.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.second"] == nil then Thread.add(require "HumanNature/HN_TalkData") end
end)

return Lead
