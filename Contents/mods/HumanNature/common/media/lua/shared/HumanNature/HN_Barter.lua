-- HN_Barter.lua (groups-plan.md G5): groups trade with each other.
--
-- Real things from real stores, carried by real people (an errand of HN_Envoy, kind "trade"). A
-- group with more of one kind of thing than it needs, and too little of another, sends one or two
-- of its members with the goods in their packs to a side it knows and is easy with: best of all
-- one it has heard has what they are after. There is no money.
--
-- What a thing is worth (Barter.worth) is what it does for the group that gets it, now: how much
-- of it there is (days of food, litres, bandages, a weapon, rounds), times how short that group
-- is of its kind. The second thing of a kind counts for a little less than the first, and what is
-- given away costs a little more each time. So water buys food from a house with a full larder
-- and a dry tap, and the same swap is a poor one next door.
--
-- The swap, at the others' door (Barter.deal). The hosts put down things of the kind that is
-- wanted, one by one, for as long as what they are getting is worth it to them; then the callers
-- look at what is on the table and take it, or hold some of their own goods back and ask again.
-- Each side wants a bit more than even from strangers (Trade.EDGE, as between you and a survivor)
-- and less from people it trusts. A side that is feared gets a better price, and it is held
-- against it afterwards. No deal: everybody goes home with what they came with.
--
-- What comes of it:
--   * both remember a fair swap (a little, and no more than one a day counts);
--   * what was had counts as need: a group does not lightly fall out with the people who keep
--     it in bandages (Group.needHook);
--   * after Barter.STANDING good swaps the others expect them again within Barter.EXPECT days.
--     Not coming cools it; three misses and it is over;
--   * shut out (Barter.shut): a group that was robbed, cheated or left unpaid by a side will not
--     deal with it for about three weeks, unless it is made good first (a debt paid, something
--     brought).
-- On the road the carriers are people like any others: whoever meets them (HN_FarFolk) may take
-- what they carry, and their group will hear of it if they get home.
--
-- You: a survivor you trade with wants what their group has asked for (planks for a wall they
-- are building) as well as what they need themselves (Give.worthHook). Your people carry goods
-- to another group only when you send them (Barter.send).
--
-- Kept per side (Group.slot): deals = good swaps so far, dealAt, std = they come regularly,
-- expect = by when, missed, shut = since when, tried, got = { kind = { v, at } }.
--
-- Joe, 2026-12-24: "items will be weighted so trades are more fair": Trade.base[full type] is
-- read here too, as the least a thing is worth to anybody.
-- All numbers are Joe's to change. Hook: Barter.dealHook (fn(t, give, get) after a deal).
--
-- Call rate: Barter.think once a game day per group, last of the day's choices: one pass over the
-- sides it knows. A deal: once, at the door, a few passes over two short lists. Group.needHook:
-- when a standing is asked for, one table read and at most six small sums.
-- No game calls.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Give = require "HumanNature/HN_Give"
local Trade = require "HumanNature/HN_Trade"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"

local Barter = {}
HN.Barter = Barter

Barter.ON = true
Barter.PLENTY = 0.3           -- less short of a kind than this: there is some to sell
Barter.WANT = 0.5             -- this short of a kind: worth a trip
Barter.AGAIN = 2 * 1440       -- the same side not more often than this
Barter.MOST = 8               -- things a side in one swap
Barter.UNIT = { food = 1 / Pack.FOOD_DAY, water = 1 / Pack.WATER_DAY, care = 0.5, arms = 1, rounds = 1 / 15, stuff = 0.1 } -- one of a kind, in days of need
Barter.LEAST = 0.15           -- what a thing is worth to a group that is not short of it at all
Barter.ASKED = 1              -- a thing the group has asked for, a piece
Barter.NEXT = 0.85            -- each more of a kind got counts this much of the one before ...
Barter.DEAR = 1.15            -- ... and each more given away costs this much more
Barter.FEAR = 50              -- fear like this halves what they settle for (as Trade.FEAR)
Barter.GOOD = 2               -- what a fair swap counts
Barter.FORCED = 3             -- held against a feared side after a swap that was leaned on
Barter.STANDING = 3           -- so many good swaps: they expect each other
Barter.EXPECT = 10 * 1440     -- ... within this long
Barter.MISSED, Barter.MISSES = 1, 3 -- not coming: held against them this much; after so many it is over
Barter.SHUT_MIN = 21 * 1440   -- shut out for this long, unless made good (his number from Overhaul)
Barter.SHUT_AT = 8            -- a reason this heavy against a side shuts it out
Barter.GOT_MIN = 3 * 1440     -- what was had counts for three days, less each day
Barter.dealHook = nil
Barter.last = nil             -- the last swap, for tests: { from, to, res, give, get }

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end

---------------------------------------------------------------------------
-- Worth
---------------------------------------------------------------------------

-- What this thing is worth to gid now. kind: as Commons.kind says.
function Barter.worth(gid, e, kind, now)
    local v
    if kind == "stuff" then
        v = Commons.wanted(gid, e.t) and Barter.ASKED * (Barter.LEAST + Commons.short(gid, "stuff", now)) or Barter.UNIT.stuff * Barter.LEAST
    else
        v = Commons.amount(e, kind, now) * (Barter.UNIT[kind] or 0.1) * (Barter.LEAST + Commons.short(gid, kind, now))
    end
    local least = Trade.base[e.t]
    if least ~= nil and v < least then v = least end
    return v
end

-- How much more than even gid wants from a side: as between you and a survivor, by regard.
-- Returns the edge, and whether fear is what makes it small.
function Barter.edge(gid, side, now)
    local s = Group.standing(gid, side, now)
    local edge = math.max(Trade.EDGE_LEAST, math.min(Trade.EDGE_MOST, Trade.EDGE - s.like * Trade.TRUST))
    local forced = false
    if s.fear > s.like and s.fear > 5 then
        edge = (1 + edge) * (1 - math.min(0.5, s.fear / Barter.FEAR * 0.5)) - 1
        forced = true
    end
    return edge, forced
end

-- Is this side shut out by gid just now?
function Barter.shut(gid, side, now)
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    return m ~= nil and m.shut ~= nil and (now or Group.now()) - m.shut < Barter.SHUT_MIN
end

-- What a group notes shuts a side out, or lets it in again (Group.noteHook).
local noteHook = Group.noteHook
Group.noteHook = function(gid, side, r, now)
    if noteHook ~= nil then noteHook(gid, side, r, now) end
    if not Barter.ON or r == nil then return end
    if (r.v or 0) <= -Barter.SHUT_AT or r.k == "owes" then
        local m = Group.slot(gid, side)
        if m.shut == nil or now - m.shut >= Barter.SHUT_MIN then HN.log(Group.name(gid) .. " will have no more dealings with " .. Group.sideName(side) .. " for now") end
        m.shut, m.std, m.expect = now, nil, nil
    elseif (r.k == "paid" or r.k == "gift") and (r.v or 0) > 0 then
        local g = Group.get(gid)
        local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
        if m ~= nil and m.shut ~= nil then
            m.shut = nil
            HN.log(Group.name(gid) .. " will deal with " .. Group.sideName(side) .. " again: it was made good")
        end
    end
end

-- What gid had from a side lately, as far as it is short of it now: the "need" of a standing.
local function got(gid, side, kind, v, now)
    local m = Group.slot(gid, side)
    m.got = m.got or {}
    local old = m.got[kind]
    local left = old ~= nil and math.max(0, old.v * (1 - (now - old.at) / Barter.GOT_MIN)) or 0
    m.got[kind] = { v = left + v, at = now }
end
Barter.got = got
local needHook = Group.needHook
Group.needHook = function(gid, side, now)
    local v = needHook ~= nil and needHook(gid, side, now) or 0
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m == nil or m.got == nil then return v end
    for kind, e in pairs(m.got) do
        local left = e.v * (1 - (now - e.at) / Barter.GOT_MIN)
        if left > 0 then v = v + left * Commons.short(gid, kind, now) end
    end
    return v
end

---------------------------------------------------------------------------
-- The swap
---------------------------------------------------------------------------

local function ammoOf(a, b)
    local out = {}
    for _, gid in ipairs({ a, b }) do
        local g = Group.get(gid)
        if g ~= nil then for k in pairs(Commons.ammoOf(g, Group.members(gid))) do out[k] = true end end
    end
    return out
end

-- The things of a kind in gid's stores, the most of each first.
local function stockOf(gid, kind, ammo, now)
    local list = {}
    for _, e in ipairs(Commons.of(gid) or {}) do
        if Commons.kind(e, ammo) == kind and (kind == "stuff" or Commons.amount(e, kind, now) > 0) then list[#list + 1] = e end
    end
    table.sort(list, function(x, y) return Commons.amount(x, kind, now) > Commons.amount(y, kind, now) end)
    return list
end

-- What would change hands. a: those who came, with cargo (entries, of kind ka) and wanting kw; b:
-- the hosts. room: fn(e) -> true when the callers can still carry it. Returns give (cargo that is
-- handed over), get (entries out of b's stores), whether b was leaned on, and why not ("shut",
-- "none": they have none to spare, "worth": not worth it to the hosts, "dear": not to the callers).
function Barter.offer(a, b, cargo, ka, kw, now, room)
    if Barter.shut(b, a, now) or Barter.shut(a, b, now) then return nil, nil, false, "shut" end
    local ammo = ammoOf(a, b)
    local stock = stockOf(b, kw, ammo, now)
    if #stock == 0 or Commons.short(b, kw, now) >= Envoy.ASK then return nil, nil, false, "none" end
    local edgeB, forced = Barter.edge(b, a, now)
    local edgeA = Barter.edge(a, b, now)
    local dear = false -- (v0.3.40: it was the callers who would not have it)
    -- (the goods the hosts want most go first)
    local order = {}
    for i = 1, #cargo do order[i] = cargo[i] end
    table.sort(order, function(x, y) return Barter.worth(b, x, ka, now) > Barter.worth(b, y, ka, now) end)
    for n = math.min(#order, Barter.MOST), 1, -1 do
        local gainB, lossA = 0, 0
        for i = 1, n do
            gainB = gainB + Barter.worth(b, order[i], ka, now) * Barter.NEXT ^ (i - 1)
            lossA = lossA + Barter.worth(a, order[i], ka, now) * Barter.DEAR ^ (i - 1)
        end
        local get, lossB, gainA = {}, 0, 0
        local most = math.min(Barter.MOST, math.max(1, math.ceil(#stock / 2))) -- (never more than half of what they have of it)
        for i = 1, #stock do
            if #get >= most then break end
            local cost = Barter.worth(b, stock[i], kw, now) * Barter.DEAR ^ #get
            if (lossB + cost) * (1 + edgeB) <= gainB and (room == nil or room(stock[i], get)) then
                lossB, gainA = lossB + cost, gainA + Barter.worth(a, stock[i], kw, now) * Barter.NEXT ^ #get
                get[#get + 1] = stock[i]
            end
        end
        if #get > 0 and gainA < lossA * (1 + edgeA) then dear = true end
        if #get > 0 and gainA >= lossA * (1 + edgeA) then
            local give = {}
            for i = 1, n do give[i] = order[i] end
            return give, get, forced and gainB < lossB * 1.1, nil
        end
    end
    return nil, nil, false, dear and "dear" or "worth"
end

-- A swap is done between the two: both remember it, and expect the next.
function Barter.done(a, b, ka, kw, give, get, forced, who, hosts, now)
    local va, vb = 0, 0
    for i = 1, #get do va = va + Commons.amount(get[i], kw, now) * (Barter.UNIT[kw] or 0.1) end
    for i = 1, #give do vb = vb + Commons.amount(give[i], ka, now) * (Barter.UNIT[ka] or 0.1) end
    got(a, b, kw, va, now)
    got(b, a, ka, vb, now)
    Group.note(a, b, { k = "trade", v = Barter.GOOD, by = hosts[1] ~= nil and hosts[1].id or nil, src = who[1] ~= nil and who[1].id or nil, what = "a fair swap" }, now)
    if forced then
        Group.note(b, a, { k = "leaned", v = -Barter.FORCED, f = 2, by = who[1] ~= nil and who[1].id or nil, src = hosts[1] ~= nil and hosts[1].id or nil, what = "a swap they felt leaned into", own = true }, now)
    else
        Group.note(b, a, { k = "trade", v = Barter.GOOD, by = who[1] ~= nil and who[1].id or nil, src = hosts[1] ~= nil and hosts[1].id or nil, what = "a fair swap" }, now)
    end
    for _, x in ipairs({ { a, b }, { b, a } }) do
        local m = Group.slot(x[1], x[2])
        m.deals, m.dealAt, m.missed = (m.deals or 0) + 1, now, nil
        if m.deals >= Barter.STANDING and not forced then m.std = true end
    end
    local mb = Group.slot(b, a)
    if mb.std then mb.expect = now + Barter.EXPECT end -- (the hosts expect the callers again)
    Group.slot(a, b).wants, Group.slot(b, a).wants = nil, nil
end

Envoy.acts.trade = { arrive = function(t, who, hosts, now)
    local a, b, ka, kw = t.from, t.to, t.d.kind, t.d.want
    -- (what is still in their packs: somebody may have taken some on the way)
    local cargo = Envoy.cargo(t, who)
    Group.slot(b, a).wants, Group.slot(b, a).wantsAt = kw, now
    Group.slot(a, b).tried = now
    local function room(e, get)
        -- (what they hand over makes room; counted roughly: all of it fits if the load after fits)
        local w = Carry.weight(e)
        for i = 1, #get do w = w + Carry.weight(get[i]) end
        local free = 0
        for j = 1, #who do free = free + Carry.limit(who[j]) - Carry.load(who[j]) end
        for i = 1, #cargo do free = free + Carry.weight(cargo[i]) end
        return w <= free
    end
    local give, get, forced, why = Barter.offer(a, b, cargo, ka, kw, now, room)
    if give ~= nil then -- (is there room in the hosts' stores for what they would get?)
        local w = 0
        for i = 1, #give do w = w + Carry.weight(give[i]) end
        for i = 1, #get do w = w - Carry.weight(get[i]) end
        if w > Commons.room(b) then give, get, why = nil, nil, "full" end
    end
    local mk = Group.slot(a, b)
    mk.has = mk.has or {}
    if why == "none" then mk.has[kw], mk.hasAt = false, now elseif give ~= nil then mk.has[kw], mk.hasAt = true, now end -- (now they know)
    if give == nil then
        if why == "shut" then Group.note(a, b, { k = "shutout", v = -1, src = who[1].id, what = "would not deal with them", own = true }, now) end
        Barter.last = { from = a, to = b, res = why }
        HN.log(Group.name(a) .. " and " .. Group.name(b) .. " do not come to a swap (" .. tostring(why) .. ")")
        return why
    end
    for i = 1, #give do
        for j = 1, #who do
            if Carry.drop(who[j], give[i]) then
                give[i].cg = nil
                if not Commons.put(b, give[i]) then Commons.of(b)[#Commons.of(b) + 1] = give[i] end -- (agreed is agreed: it is theirs, room or no room)
                break
            end
        end
    end
    local n = 0
    for i = 1, #get do
        if Commons.take(b, get[i]) then
            local put = false
            for j = 1, #who do
                if not put and Carry.fits(who[j], get[i]) then
                    Carry.put(who[j], get[i])
                    put = true
                end
            end
            if not put then Carry.put(who[1], get[i]) end -- (agreed is agreed: they manage)
            n = n + 1
        end
    end
    Barter.done(a, b, ka, kw, give, get, forced, who, hosts, now)
    Barter.last = { from = a, to = b, res = forced and "leaned" or "swap", give = #give, get = n }
    if Barter.dealHook ~= nil then HN.tryOnce("barter.dealHook", Barter.dealHook, t, give, get) end
    HN.log(Group.name(a) .. " swap " .. #give .. " thing(s) of " .. Envoy.KIND_WORD[ka] .. " for " .. n .. " of " .. Envoy.KIND_WORD[kw] .. " with " .. Group.name(b))
    return forced and "leaned" or "swap"
end }

---------------------------------------------------------------------------
-- Setting out
---------------------------------------------------------------------------

-- What gid has to sell and what it is after: the kind it has most to spare of, the kind it is
-- shortest of, and how short. nil when there is nothing in it.
function Barter.wares(gid, now)
    local ammo = Commons.ammoOf(Group.get(gid), Group.members(gid))
    local want, wv = nil, Barter.WANT
    local have, hv = nil, nil
    for _, k in ipairs(Commons.KINDS) do
        local s = Commons.short(gid, k, now)
        if k ~= "stuff" and s >= wv then want, wv = k, s end
    end
    for _, k in ipairs(Commons.KINDS) do
        local s = Commons.short(gid, k, now)
        local n = #stockOf(gid, k, ammo, now)
        if k ~= want and k ~= "stuff" and s < Barter.PLENTY and n >= 2 and (hv == nil or n > hv) then have, hv = k, n end
    end
    if want == nil or have == nil then return nil end
    return have, want, wv
end

-- Goods of a kind into the carriers' packs: up to a third of what there is, Barter.MOST at most.
local function pack(gid, kind, who, now)
    local ammo = Commons.ammoOf(Group.get(gid), Group.members(gid))
    local list = stockOf(gid, kind, ammo, now)
    local n = math.min(Barter.MOST, math.max(1, math.floor(#list / 3)))
    local out = {}
    for i = 1, #list do
        if #out >= n then break end
        for j = 1, #who do
            if Carry.fits(who[j], list[i]) and Commons.take(gid, list[i]) then
                Carry.put(who[j], list[i])
                out[#out + 1] = list[i]
                break
            end
        end
    end
    return out
end

-- The side gid would go to with this: easy with them, not shut out either way, their house known,
-- not tried lately; one known to have what is wanted first, then one that wants what they bring.
function Barter.partner(gid, have, want, now)
    local g = Group.get(gid)
    local best, bv = nil, nil
    local sides = {}
    for side in pairs(Envoy.known(gid)) do sides[#sides + 1] = side end
    table.sort(sides)
    for _, side in ipairs(sides) do
        if Group.isId(side) and not Group.isYours(side) and not Barter.shut(gid, side, now) and not Barter.shut(side, gid, now) and Group.knowsHome(gid, side) ~= nil then
            local m = g.mem ~= nil and g.mem[side] or nil
            local none = m ~= nil and m.has ~= nil and m.has[want] == false and now - (m.hasAt or 0) < Envoy.KNOWN_MIN -- (known to have none of it)
            if (m == nil or m.tried == nil or now - m.tried >= Barter.AGAIN) and not none then
                local s = Group.standing(gid, side, now)
                if s.word == "friends" or s.word == "good" or s.word == "nothing" then
                    local v = s.like
                    if m ~= nil and m.has ~= nil and m.has[want] then v = v + 20 end
                    if m ~= nil and m.wants == have then v = v + 10 end
                    if m ~= nil and m.std then v = v + 15 end
                    if bv == nil or v > bv then best, bv = side, v end
                end
            end
        end
    end
    return best
end

function Barter.think(gid, g, now)
    if not Barter.ON then return nil end
    -- (somebody who used to come and has not: it cools)
    for side, m in pairs(g.mem or {}) do
        if m.expect ~= nil and now > m.expect then
            m.missed = (m.missed or 0) + 1
            Group.note(gid, side, { k = "missed", v = -Barter.MISSED, what = "did not come to trade as they used to", own = true }, now)
            if m.missed >= Barter.MISSES then m.std, m.expect = nil, nil else m.expect = now + Barter.EXPECT end
        end
    end
    if Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    local have, want = Barter.wares(gid, now)
    if have == nil then return nil end
    local side = Barter.partner(gid, have, want, now)
    if side == nil then return nil end
    local who = Envoy.pick(gid, 2, side, now, true)
    if who == nil then return nil end
    local t = Envoy.start(gid, "trade", side, who, { kind = have, want = want }, now)
    if t == nil then return nil end
    Group.slot(gid, side).tried = now -- (whether or not anybody is in: not again tomorrow)
    Envoy.mark(t, pack(gid, have, who, now))
    return "trade"
end
Envoy.thinkers[#Envoy.thinkers + 1] = Barter.think

-- You send your own people to trade (for a window to call). who: records of yours.
function Barter.send(gid, to, who, have, want, now)
    now = now or Group.now()
    local t, why = Envoy.send(gid, "trade", to, who, { want = want }, now)
    if t == nil then return nil, why end
    t.d.kind = have
    Envoy.mark(t, pack(gid, have, Envoy.carriers(t), now))
    return t
end

---------------------------------------------------------------------------
-- You
---------------------------------------------------------------------------

-- A survivor you trade with wants what their group has asked for as well.
local worthHook = Give.worthHook
Give.worthHook = function(rec, st, e, item)
    if worthHook ~= nil then
        local n, k = worthHook(rec, st, e, item)
        if n ~= nil then return n, k end
    end
    if not Barter.ON or rec.grp == nil or Group.get(rec.grp) == nil or Group.get(rec.grp).asks == nil then return nil end
    if Commons.wanted(rec.grp, e.t) then return math.min(1, Barter.LEAST + Commons.short(rec.grp, "stuff")), nil end
    return nil
end

-- For "Show them": how trade stands between this one's group and you.
function Barter.describe(rec, me)
    local gid = Group.of(rec)
    if gid == nil then return nil end
    local side = Group.side(me)
    local g = Group.get(gid)
    local m = g.mem ~= nil and g.mem[side] or nil
    if m == nil then return nil end
    if Barter.shut(gid, side) then return "They will not trade with you for now" end
    if m.std then return "They expect you to come and trade" end
    if (m.deals or 0) > 0 then return "You have traded with them " .. m.deals .. " time(s)" end
    return nil
end

return Barter
