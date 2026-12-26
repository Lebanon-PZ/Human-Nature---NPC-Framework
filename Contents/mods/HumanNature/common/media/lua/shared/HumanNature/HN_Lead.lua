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
--                 holds is for the group's ways to say (Lead.waysHook: HN_Ways). Naming one is
--                 itself saying that the one who leads decides. Without HN_Ways: the one you
--                 named, and if you named nobody the one they settled on.
--   you die       The group is not yours any more. Your second leads it. Your people live in
--                 one house from then on (the second's); who only went along with you goes along
--                 with the second; a base of yours is their household's. Truces, debts and
--                 quarrels stay with the house. Your next character is nobody to them: they can
--                 ask to live there, as anybody.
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
-- Saved: on a group: g.lead = id (somebody who was left the lead), g.was = { key, at } (whose it
-- was). On a household you moved into: h.old = { [id] = true }, those whose house it was. With
-- you (Lead.mine: Store.houses("grpLead")[key]): lt = { id, how = "chosen" | "voted", at }, your
-- second; ways and askedAt (HN_Ways). Signs for you: HN_Parley.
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
local Party = require "HumanNature/HN_Party"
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
Lead.heirHook = nil           -- fn(gid, g) -> whom the one who led had in mind, or nil (HN_Ways)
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

-- What is yours as the one who leads, kept with you and not with a group (groups come and go as
-- people pair up and part): { lt = { id, how, at }, ways = { [pair] = { v, at } }, askedAt }.
function Lead.mine(key)
    local t = Store.houses("grpLead")
    if t[key] == nil then t[key] = {} end
    return t[key]
end
function Lead.isYou(who) return type(who) == "string" and string.find(who, "^n%d+$") == nil end
-- The player of a group (the first by name, where there are more), with no table made.
local function yourKey(g)
    local key = nil
    for k in pairs(g.you or {}) do if key == nil or k < key then key = k end end
    return key
end
-- Did this group form round you? People who only go with you, or whose house is one you live in
-- and did not move into. Not: a house that was theirs first, whether you moved in or one of them
-- goes along with you.
local function yours(g, key)
    local h = g.hh ~= nil and Store.houses("hh")[g.hh] or nil
    if h == nil then return true end
    if h.you == nil or not h.you[key] then return false end
    return h.joined == nil or h.joined[key] == nil
end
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
    local key = yourKey(g)
    if key ~= nil and yours(g, key) then return key end
    if g.lead ~= nil then
        if of(g.lead, gid) then return g.lead end
        g.lead = nil -- (dead, or gone their own way)
        -- (whom they had in mind to follow them, where the one who leads decides that: HN_Ways)
        local heir = Lead.heirHook ~= nil and Lead.heirHook(gid, g) or nil
        if heir ~= nil then
            g.lead = heir
            HN.log(name(Store.get(heir)) .. " leads " .. Group.name(gid) .. " now")
            return heir
        end
    end
    if key == nil then return nil end
    -- (a house that was theirs first, with you in it, and nobody was left the lead: whoever of
    -- those who were there before you is listened to most; and that one keeps it, so that the
    -- house you live in has one face from day to day)
    local h = house(gid)
    local says = Group.says(gid, now or Group.now())
    local top = nil
    if h ~= nil and h.old ~= nil then
        for id in pairs(h.old) do
            if of(id, gid) then
                local a, b = says.v[id] or 0, top ~= nil and (says.v[top] or 0) or nil
                if top == nil or a > b or (a == b and id < top) then top = id end
            end
        end
        if top == nil and h.you ~= nil and h.you[key] then
            -- (none of them is left: the house is yours now)
            if h.joined ~= nil then h.joined[key] = nil end
            h.old = nil
            HN.log("None of those whose house it was is left: it is yours to lead")
            return key
        end
    end
    top = top or says.top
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

-- You move into their house: those who live there now are the ones whose house it was.
local youJoin = Recruit.youJoin
Recruit.youJoin = function(key, gid, now)
    local g = Group.get(gid)
    local hid = g ~= nil and g.hh or nil
    local h = hid ~= nil and Store.houses("hh")[hid] or nil
    local old = nil
    if h ~= nil and h.old == nil then
        old = {}
        for _, id in ipairs(House.members(hid)) do old[id] = true end
    end
    local ok = youJoin(key, gid, now)
    if ok and old ~= nil and h.joined ~= nil and h.joined[key] ~= nil then h.old = old end
    return ok
end
-- ... and when nobody who moved in is left there, it is simply their house again.
local unyou = Recruit.unyou
Recruit.unyou = function(o, key)
    unyou(o, key)
    local any = false
    for _ in pairs(o.joined or {}) do any = true end
    if not any then o.joined, o.old = nil, nil end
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
    if g == nil or g.you == nil or not Lead.ON then return nil end
    now = now or Group.now()
    local key = yourKey(g)
    if key == nil or Lead.of(gid, now) ~= key then return nil end
    local me = Lead.mine(key)
    local ways = Lead.ways(gid, key)
    local lt = me.lt
    if lt ~= nil then
        local r = Store.get(lt.id)
        -- (dead; no longer with you; or not how this house settles it)
        if r == nil or not Party.kin(r, key) or (lt.how == "chosen" and ways == "voted") or (lt.how == "voted" and (ways == "chosen" or r.grp ~= gid)) then
            me.lt, lt = nil, nil
        end
    end
    if lt ~= nil then
        -- (one you chose who is away with somebody of another house just now is still your
        -- second: they stand in again when they are back)
        if of(lt.id, gid) then return lt.id, lt.how end
        return nil
    end
    if ways == "chosen" then return nil end
    local top = Group.says(gid, now).top
    if top == nil then return nil end
    me.lt = { id = top, how = "voted", at = now }
    HN.log(name(Store.get(top)) .. " stands in for you: your people look to them")
    return top, "voted"
end
-- Is this one of yours, in a group you lead? (You can speak to them about who stands in for you.)
function Lead.isMine(key, rec)
    local gid = rec ~= nil and rec.grp or nil
    return gid ~= nil and Group.get(gid) ~= nil and Lead.of(gid, Group.now()) == key
end
-- Can you ask this one to be your second?
function Lead.canAsk(key, rec)
    if not Lead.isMine(key, rec) then return false end
    local lt = Lead.mine(key).lt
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
    -- (naming the one who stands in for you is saying that the one who leads decides: HN_Ways)
    if HN.Ways ~= nil then HN.Ways.declare(key, rec.grp, "say", "strong", now) end
    Lead.mine(key).lt = { id = rec.id, how = "chosen", at = now }
    HN.log(name(rec) .. " is your second now")
    return true
end

---------------------------------------------------------------------------
-- You die
---------------------------------------------------------------------------

-- Your people are theirs now. Returns who leads them, or nil.
function Lead.youDied(key)
    local now = Group.now()
    local gid = Group.of(key)
    local g = Group.get(gid)
    local led = g ~= nil and Lead.of(gid, now) == key
    local heir = led and (Lead.second(gid, now) or Group.says(gid, now).top) or nil
    local hr = heir ~= nil and Store.get(heir) or nil
    local all = Store.houses("hh")
    local houses = {}
    for hid, o in pairs(all) do if o.you ~= nil and o.you[key] then houses[#houses + 1] = hid end end
    table.sort(houses)
    if hr ~= nil then
        -- (one house from now on: the one the new leader lives in; else the first of yours with
        -- somebody in it. Who lived in another of yours moves there; who only went along with
        -- you goes along with the one who leads now)
        local keep = hr.hh
        for i = 1, #houses do if keep == nil and #House.members(houses[i]) > 0 then keep = houses[i] end end
        if keep ~= nil and hr.hh ~= keep then House.moveIn(hr, keep, "need", nil) end
        for i = 1, #houses do
            if keep ~= nil and houses[i] ~= keep then
                local list = {}
                for _, id in ipairs(House.members(houses[i])) do list[#list + 1] = Store.get(id) end
                Recruit.moveAll(list, keep, heir, now)
            end
        end
    end
    for id, r in pairs(Store.records()) do
        if r.party ~= nil and r.party.w == key then
            if hr == nil or id == heir or (hr.hh ~= nil and r.hh == hr.hh) then Party.leave(r, "the one they went with is dead", true)
            else r.party = { w = heir, at = r.party.at, why = r.party.why } end
        end
    end
    for i = 1, #houses do
        local o = all[houses[i]]
        if o ~= nil then
            Recruit.unyou(o, key)
            House.tidy(houses[i])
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
    -- (what was yours to say, and what was waiting to be told to you, went with you)
    Store.houses("grpLead")[key] = nil
    Store.houses("grpSign")[key] = nil
    Party.touch()
    House.touch()
    Group.touch()
    Group.sync(now)
    -- (what stood between your house and others stays with the house: truces, debts, quarrels.
    -- Whoever you are next is nobody's side but their own)
    Store.houses("grpYou")[key] = Group.side(key)
    local g2 = hr ~= nil and Group.get(hr.grp) or nil
    if g ~= nil and g2 ~= g then g.lead = nil end
    if g2 ~= nil then g2.lead, g2.was = heir, { key = key, at = now } end
    Lead.last = { k = "died", who = heir }
    HN.log("You are dead: " .. (hr ~= nil and (name(hr) .. " leads your people now") or (led and "nobody is left to lead your people" or "nothing was yours to pass on")))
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
    -- (out of the food store of the house, where there is one; anything else is yours to say)
    local store = kind == "food" and Visit.yourStore(key) ~= nil
    if v.k == "ask" and store then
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
    elseif v.k == "demand" and store then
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
            local to = Carry.fits(host, q.e) and host or nil -- (the one who answers, if they can carry it)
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

-- What your second has said into a set and you have not heard yet: [number of the message] =
-- { key, sign }. For the session: after a load they tell you to your face.
local waiting = {}
-- Your set gave something out (HN_Air, from the game's own event: its reach, its static, the
-- weather, the volume and the channel are the game's). Only words that came through whole count.
function Lead.onHeard(id, text)
    local w = waiting[id]
    if w == nil then return end
    waiting[id] = nil
    local p = getSpecificPlayer(0)
    local awake = true
    if p ~= nil then
        local ok, asleep = pcall(function() return p:isAsleep() end)
        awake = not (ok and asleep == true)
    end
    local whole = type(text) == "string" and string.find(text, w.text, 1, true) ~= nil
    if Lead.last ~= nil and Lead.last.k == "report" and Lead.last.id == id then Lead.last.heard = awake and whole end
    if awake and whole and w.sign ~= nil then Parley.told(w.key, w.sign, "told") end
end
local function hookAir()
    local Air = HN.Air
    if Air == nil or Air.leadHooked then return Air end
    Air.leadHooked = true
    local heard = Air.heard
    Air.heard = function(id, text)
        local m = Air.sent[id]
        if m ~= nil and m.got == nil then m.got = text or m.text end -- (what came out, whole or not)
        heard(id, text)
        HN.tryOnce("lead.heard", Lead.onHeard, id, text or (m ~= nil and m.text or nil))
    end
    return Air
end
-- Your second tells you, over the air. what: what came of it (Lead.answer), or what it was. sign:
-- what is kept for you until you have been told (HN_Parley). True: it was said into a set.
function Lead.report(host, key, what, sign)
    local Air = hookAir()
    local thought = Lead.AIR[what]
    if Air == nil or thought == nil or not Lead.ON then return false end
    local gid = Group.of(key)
    if gid == nil or Lead.of(gid, Group.now()) ~= key or Lead.second(gid, Group.now()) ~= host.id then return false end
    Lead.last = { k = "report", who = host.id, res = what, heard = false, sent = false }
    local m = Air.speak(host, thought, nil, { kind = "report" })
    if m == nil then return false end
    Lead.last.sent, Lead.last.id = true, m.id
    waiting[m.id] = { key = key, sign = sign, text = m.text }
    if m.got ~= nil then Lead.onHeard(m.id, m.got) end -- (it came out of your set while it was being sent)
    return true
end

-- Somebody stood at your door, and somebody of the house was in (HN_Visit, on paper and with
-- bodies). away: you were not there to see it. Returns what came of it, and the one who answered;
-- nil: nobody who may answer.
function Lead.door(v, hosts, now, away)
    local host, theirs = Lead.host(v.to, hosts, now)
    if host == nil then return nil end
    local res = Lead.answer(v, host, hosts, now)
    if res ~= nil then
        -- (they have had their answer: it is not in their minds to come with it again)
        v.ans, v.res = "house", res
        local g = Group.get(v.from)
        if g ~= nil and g.intent ~= nil and g.intent.k == v.k then g.intent = nil end
    end
    if not away then
        -- (you stood there: nobody needs to tell you)
        Parley.mark(v.to, v.from, v.k, res or "told", "told", now)
        return res or "heard", host
    end
    local sign = { k = "told", from = v.from, by = host.id, what = v.k, res = res, d = v.d, at = now }
    Parley.sign(v.to, sign)
    if not theirs then Lead.report(host, v.to, res or v.k, sign) end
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

Thread.facts["lead.mine"] = function(c) return Lead.isMine(c.who, c.rec) end
Thread.facts["lead.can"] = function(c) return Lead.canAsk(c.who, c.rec) end
Thread.facts["lead.second"] = function(c) -- (this one is your second)
    return Lead.isMine(c.who, c.rec) and Lead.second(c.rec.grp, Group.now()) == c.rec.id
end
Thread.facts["lead.yes"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "second" end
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
