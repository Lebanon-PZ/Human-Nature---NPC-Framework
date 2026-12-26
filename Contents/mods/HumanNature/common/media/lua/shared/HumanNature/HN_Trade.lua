-- HN_Trade.lua (v0.2.117, interaction-plan.md P6): swapping things with a survivor.
--
-- The game's own trade is between two players: each puts in up to twenty things, both seal it,
-- and it happens. Ours follows the same steps, in a panel beside the talk (HN_TradePanel). There
-- is no money. A thing is worth to them what it does for them now:
--   what they get   how short they are of its kind (Give.short: their real hunger, thirst, wounds,
--                   pockets and larder), each more of it counting for less
--   what they give  how short it would leave them; a spare tool or weapon a little, odds and ends
--                   next to nothing
-- So water buys food from somebody with a full pantry and a dry bottle, and the same swap is a bad
-- one next door.
--
-- Would they take it (Trade.weigh -> verdict)?
--   start, free, nothing   nothing offered yet; you want nothing for it; you offer nothing for it
--   last     it is the last of what keeps them alive (food or water), and they get none back
--   heavy    they could not carry it. full: you could not
--   short    too little for what they give. A stranger wants a bit more than even (Trade.EDGE),
--            somebody who trusts you less than that (Trade.TRUST)
--   fair     yes.  rich: yes, and it is more than it was worth
-- Fear: somebody more afraid of you than fond agrees to less, and holds it against you after
-- (forced). A fair swap counts for you a little (the deed "trade", so much a day and no more),
-- and is remembered: rec.deals[who] = { n, at, how = "good" or "sour" }.
--
-- Not for swapping (Trade.theirs leaves them out): the weapon in their hand, the bag on their
-- back, and what is in no pocket.
-- Nothing is made or lost: real things change pockets, both ways or not at all (Trade.seal).
--
-- (prices-plan.md) What things are worth is HN_Price's now, for all three ways of trading: it takes the
-- sums below over (gain, loss, want, forced). They stay for when that fails, and for what is no price:
-- nothing offered, the last of what keeps them alive, too heavy.
-- What was to come here (Joe, 2026-12-24): "items will be weighted so trades are more fair. And then depending
-- on the survivors/groups needs, the trade prices change". The needs of the one you deal with,
-- and of their home's larder, already move it. Trade.base is where the weights go; a group's needs
-- go through the hook.
-- All numbers are Joe's to change. Hook: Trade.worthHook, fn(rec, st, who, gain, want) -> want.
-- Call rate: when a panel opens, and on each click in it: one pass over what is offered.
-- Game calls (javap, 42.23): ItemContainer.hasRoomFor(IsoGameCharacter, float), Remove, AddItem.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Treat = require "HumanNature/HN_Treat"
local Fight = require "HumanNature/HN_Fight"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"

local Trade = {}
HN.Trade = Trade

Trade.MOST = 20               -- things a side, as in the game
Trade.EDGE = 0.25             -- they want this share more than what they give is worth ...
Trade.TRUST = 0.01            -- ... less this per point of trust
Trade.EDGE_LEAST, Trade.EDGE_MOST = -0.3, 0.6
Trade.FEAR = 50               -- fear like this halves what they would settle for
Trade.LAST = 0.45             -- left this short of food or water: not that
Trade.RICH, Trade.RICH_OVER = 1.6, 0.15 -- this many times what they wanted, and this much over: too much
Trade.ODD = 0.02              -- odds and ends
Trade.AGAIN = 0.35            -- the same kind of tool again counts this much
Trade.SPARE = { weapon = 0.25, gun = 0.6, mag = 0.3, round = 0.06, opener = 0.4, tool = 0.12, bag = 0.2 }
Trade.GRUDGE = 12             -- they hold this much against you: no swaps
Trade.worthHook = nil
Trade.base = {}               -- (Joe, 2026-12-24: later every item gets a weight of its own) full type -> 0 to 1, what it is worth to anybody
Trade.last = nil              -- the last one done, for tests

---------------------------------------------------------------------------
-- What have they to swap?
---------------------------------------------------------------------------

-- In groups: { { key, name, items = { entries } } }, by name.
function Trade.theirs(rec)
    local out, by = {}, {}
    local held = Fight.held[rec.id]
    local function look(list)
        for i = 1, #list do
            local e = list[i]
            if not e.worn and not (held ~= nil and held.e == e) then
                local key = e.t .. "|" .. tostring(e.d)
                local g = by[key]
                if g == nil then
                    g = { key = key, name = tostring(e.d), items = {} }
                    by[key] = g
                    out[#out + 1] = g
                end
                g.items[#g.items + 1] = e
            end
        end
    end
    if rec.inv ~= nil then
        look(rec.inv)
        local bag = Carry.bag(rec)
        if bag ~= nil and bag.n ~= nil then look(bag.n) end
    end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
    return out
end

-- Would they swap at all? True, or false and why: "grudge", "nothing".
function Trade.would(rec, st, who)
    if Grudge.level(rec, who) >= Trade.GRUDGE and Bond.fear(rec, who) < Trade.GRUDGE then return false, "grudge" end
    if #Trade.theirs(rec) == 0 then return false, "nothing" end
    return true
end

---------------------------------------------------------------------------
-- What is it worth?
---------------------------------------------------------------------------

-- How much of a need it takes care of: kind, amount (as Stock.have counts), and the share of a
-- whole helping. Nil: it is no such thing.
local function amount(rec, e, now)
    local f = Pack.fill(e, now, Pack.opener(rec))
    if f == nil and e.cn ~= nil then
        local s = Pack.inCan(e.cn)
        f = s ~= nil and s.fill * 0.5 or nil
    end
    if f ~= nil then
        f = f - Pack.bad(e) * 0.5
        return "food", math.max(0, f), math.min(1, math.max(0, f) / Give.FOOD_SOME)
    end
    if e.ok ~= nil then return "food", 0, 0 end -- (rotten)
    if e.fp ~= nil and (e.fl or 0) > 0 then return "water", e.fl * e.fp * 2, math.min(1, e.fl * e.fp / Give.DRINK_SOME) end
    if e.bp ~= nil and e.bp > 1 and string.find(e.t, "Dirty", 1, true) == nil then return "care", 1, 1 end
    return nil
end

-- "round" or "mag": it goes with a gun they carry.
local function ammo(rec, e)
    local gun = HN.Gun ~= nil and HN.Gun.has(rec) or nil
    if gun == nil then return nil end
    return e.t == gun.at and "round" or e.t == gun.mt and "mag" or nil
end

-- What a thing they have is worth to them when it answers no need of the moment.
local function spare(rec, e)
    local S = Trade.SPARE
    if Trade.base[e.t] ~= nil then return Trade.base[e.t] end
    if e.g then return S.gun end
    if e.wd ~= nil then return S.weapon end
    local k = ammo(rec, e)
    if k ~= nil then return S[k] end
    if e.am ~= nil then return S.mag * 0.3 end
    if e.op == 1 then return S.opener end
    if e.cap ~= nil then return S.bag end
    if Treat.isTool(e) then return S.tool end
    return Trade.ODD
end

-- yours: entries you put in ({ e, item }); theirs: entries of theirs. Returns a table: verdict,
-- gain, loss, want, forced, kind (what it helped most), need.
function Trade.weigh(rec, st, who, yours, theirs)
    local now = Needs.now()
    local r = { gain = 0, loss = 0, want = 0, verdict = "start" }
    if #yours == 0 and #theirs == 0 then return r end
    r.kinds = {}
    local net, seen, best = { food = 0, water = 0, care = 0 }, {}, 0
    for i = 1, #yours do
        local e = yours[i].e
        local kind, n, share = amount(rec, e, now)
        local v
        if kind ~= nil then
            v = Give.short(rec, kind, net[kind]) * share
            net[kind] = net[kind] - n
        else
            local k = ammo(rec, e)
            if k ~= nil then v, kind = Trade.SPARE[k], "safety" else v, kind = Give.worth(rec, st, e, yours[i].item) end
            if seen[e.t] and k ~= "round" then v = v * Trade.AGAIN end
            seen[e.t] = true
            local least = Trade.base[e.t] or Trade.ODD
            if v < least then v = least end
        end
        r.gain = r.gain + v
        if kind ~= nil and v > Trade.ODD then r.kinds[kind] = true end
        if v > best then best, r.kind, r.need = v, kind, v end
    end
    local gone = { food = 0, water = 0, care = 0 }
    for i = 1, #theirs do
        local kind, n, share = amount(rec, theirs[i], now)
        if kind ~= nil then
            net[kind], gone[kind] = net[kind] + n, gone[kind] + (theirs[i].cg == nil and n or 0) -- (what they were sent with to swap is not their own dinner)
            r.loss = r.loss + math.max(Trade.ODD, Give.short(rec, kind, net[kind]) * share)
        else r.loss = r.loss + spare(rec, theirs[i]) end
    end
    if #theirs == 0 then r.verdict = "free" return r end
    if #yours == 0 then r.verdict = "nothing" return r end
    for _, k in ipairs({ "food", "water" }) do
        if gone[k] > 0 and net[k] > 0 and Give.short(rec, k, net[k]) >= Trade.LAST then r.verdict = "last" return r end
    end
    local load = Carry.load(rec)
    local after = load
    for i = 1, #yours do after = after + Carry.weight(yours[i].e) end
    for i = 1, #theirs do after = after - Carry.weight(theirs[i]) end
    if after > load and after > Carry.limit(rec) then r.verdict = "heavy" return r end
    local trust, fear = Bond.trust(rec, who), Bond.fear(rec, who)
    local edge = math.max(Trade.EDGE_LEAST, math.min(Trade.EDGE_MOST, Trade.EDGE - trust * Trade.TRUST))
    local want = r.loss * (1 + edge) + Grey.own(rec, st, "trade") * 0.03
    if fear > trust and fear > 5 then want = want * (1 - math.min(0.5, fear / Trade.FEAR * 0.5)) end
    if Trade.worthHook ~= nil then want = HN.tryOnce("trade.worthHook", Trade.worthHook, rec, st, who, r.gain, want) or want end
    r.want = want
    if r.gain < want then r.verdict = "short"
    elseif r.gain > want * Trade.RICH + Trade.RICH_OVER then r.verdict = "rich"
    else r.verdict = "fair" end
    r.forced = r.verdict == "fair" and r.gain < r.loss * 0.9 and fear > trust
    return r
end

-- Would it all fit on you?
function Trade.youCan(player, yours, theirs)
    local w = 0
    for i = 1, #theirs do w = w + Carry.weight(theirs[i]) end
    for i = 1, #yours do w = w - Carry.weight(yours[i].e) end
    return w <= 0 or player:getInventory():hasRoomFor(player, w)
end

---------------------------------------------------------------------------
-- Done
---------------------------------------------------------------------------

-- Both sides at once. Returns the verdict it was done with, or nil and why it was not.
function Trade.seal(id, player, yours, theirs)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil then return nil, "gone" end
    local who = Grudge.key(player)
    for i = 1, #yours do
        if yours[i].item:getContainer() == nil or not player:getInventory():containsRecursive(yours[i].item) then return nil, "gone" end
    end
    local r = Trade.weigh(rec, st, who, yours, theirs)
    if r.verdict ~= "fair" and r.verdict ~= "rich" then return nil, r.verdict end
    if not Trade.youCan(player, yours, theirs) then return nil, "full" end
    local have = {}
    for _, g in ipairs(Trade.theirs(rec)) do for i = 1, #g.items do have[g.items[i]] = true end end
    local made = {}
    for i = 1, #theirs do -- (made first: if one of them cannot be, nothing has changed hands)
        if not have[theirs[i]] then return nil, "gone" end
        made[i] = Carry.make(theirs[i])
        if made[i] == nil then return nil, "gone" end
    end
    for i = 1, #theirs do
        Carry.drop(rec, theirs[i])
        player:getInventory():AddItem(made[i])
    end
    for i = 1, #yours do
        local item, e = yours[i].item, yours[i].e
        player:removeFromHands(item)
        item:getContainer():Remove(item)
        if e.cap ~= nil and e.wear and Carry.bagHook ~= nil then Carry.bagHook(body, rec, st, e) else Carry.put(rec, e) end
    end
    Carry.mood(rec, st)
    rec.deals = rec.deals or {}
    local d = rec.deals[who] or { n = 0 }
    rec.deals[who] = d
    d.n, d.at, d.how = d.n + 1, Grudge.now(), r.forced and "sour" or "good"
    if r.forced then
        Grudge.add(rec, who, 2 + 8 * math.min(2, math.max(0, r.loss - r.gain)), nil, { k = "struck", what = "a swap they felt forced into" })
    else
        local more = { need = r.kind or "none", needV = Give.GOT * 0.5 * (r.need or 0) }
        if r.verdict == "rich" then more.v = 2 + math.min(4, (r.gain - r.want) * 6) end
        Bond.deed(rec, who, "trade", "you", body, st, more)
    end
    if HN.Word ~= nil then for k in pairs(r.kinds) do HN.Word.brought(rec, who, k, body, st) end end -- (v0.2.118: a promise)
    Goals.news(id)
    Trade.last = { id = id, r = r, yours = #yours, theirs = #theirs }
    HN.log(Store.fullName(rec) .. " swaps " .. #theirs .. " thing(s) for " .. #yours .. " of yours (" .. (r.forced and "forced" or r.verdict) .. ")")
    return r.verdict, r
end

return Trade
