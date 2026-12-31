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

Trade.MOST = 20
Trade.EDGE = 0.25
Trade.TRUST = 0.01
Trade.EDGE_LEAST, Trade.EDGE_MOST = -0.3, 0.6
Trade.FEAR = 50
Trade.LAST = 0.45
Trade.RICH, Trade.RICH_OVER = 1.6, 0.15
Trade.ODD = 0.02
Trade.AGAIN = 0.35
Trade.SPARE = { weapon = 0.25, gun = 0.6, mag = 0.3, round = 0.06, opener = 0.4, tool = 0.12, bag = 0.2 }
Trade.GRUDGE = 12
Trade.worthHook = nil
Trade.base = {}
Trade.last = nil

function Trade.theirs(rec)
    local out, by = {}, {}
    local held = Fight.held[rec.id]
    local function look(list)
        for i = 1, #list do
            local e = list[i]
            if not e.worn and not (held ~= nil and held.e == e) and not (e.kid ~= nil and HN.CarKeys ~= nil and HN.CarKeys.own(rec, e) and not (HN.CarTrade ~= nil and HN.CarTrade.forSale(rec, e))) then
                local key = e.t .. "|" .. tostring(e.d)
                local g = by[key]
                if g == nil then
                    g = { key = key, name = e.kid ~= nil and HN.CarTrade ~= nil and HN.CarTrade.label(rec, e) or tostring(e.d), items = {} }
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
    if HN.CarTrade ~= nil then look(HN.tryOnce("trade.boot", HN.CarTrade.boot, rec) or {}) end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
    return out
end

function Trade.would(rec, st, who)
    if Grudge.level(rec, who) >= Trade.GRUDGE and Bond.fear(rec, who) < Trade.GRUDGE then return false, "grudge" end
    return true
end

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
    if e.ok ~= nil then return "food", 0, 0 end
    if e.fp ~= nil and (e.fl or 0) > 0 then return "water", e.fl * e.fp * 2, math.min(1, e.fl * e.fp / Give.DRINK_SOME) end
    if e.bp ~= nil and e.bp > 1 and string.find(e.t, "Dirty", 1, true) == nil then return "care", 1, 1 end
    return nil
end

local function ammo(rec, e)
    local gun = HN.Gun ~= nil and HN.Gun.has(rec) or nil
    if gun == nil then return nil end
    return e.t == gun.at and "round" or e.t == gun.mt and "mag" or nil
end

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

function Trade.alike(got, gave)
    local v = 0
    for k, x in pairs(gave) do v = v + math.min(x, got[k] or 0) end
    return v
end
Trade.HAIR = 0.0001

function Trade.weigh(rec, st, who, yours, theirs)
    local now = Needs.now()
    local r = { gain = 0, loss = 0, want = 0, verdict = "start" }
    if #yours == 0 and #theirs == 0 then return r end
    r.kinds = {}
    local net, seen, best = { food = 0, water = 0, care = 0 }, {}, 0
    local got, gave = {}, {}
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
        if net[kind or ""] ~= nil then got[kind] = (got[kind] or 0) + v end
        if kind ~= nil and v > Trade.ODD then r.kinds[kind] = true end
        if v > best then best, r.kind, r.need = v, kind, v end
    end
    local gone = { food = 0, water = 0, care = 0 }
    for i = 1, #theirs do
        local kind, n, share = amount(rec, theirs[i], now)
        if kind ~= nil then
            net[kind], gone[kind] = net[kind] + n, gone[kind] + (theirs[i].cg == nil and n or 0)
            local v = math.max(Trade.ODD, Give.short(rec, kind, net[kind]) * share)
            r.loss, gave[kind] = r.loss + v, (gave[kind] or 0) + v
            if net[kind] > -n then r.kinds[kind] = nil end
        else r.loss = r.loss + spare(rec, theirs[i]) end
    end
    if #theirs == 0 then
        local more = Carry.load(rec)
        local limit = Carry.limit(rec)
        for i = 1, #yours do more = more + Carry.weight(yours[i].e) end
        r.verdict = more > limit and "heavy" or "free"
        return r
    end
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
    local rest = 1 - Trade.alike(got, gave) / math.max(0.0001, r.loss)
    if edge > 0 then edge = edge * rest end
    local want = r.loss * (1 + edge) + Grey.own(rec, st, "trade") * 0.03 * rest
    if fear > trust and fear > 5 then want = want * (1 - math.min(0.5, fear / Trade.FEAR * 0.5)) end
    if Trade.worthHook ~= nil then want = HN.tryOnce("trade.worthHook", Trade.worthHook, rec, st, who, r.gain, want) or want end
    r.want, r.alike = want, Trade.alike(got, gave)
    if r.gain < want - Trade.HAIR then r.verdict = "short"
    elseif r.gain > want * Trade.RICH + Trade.RICH_OVER then r.verdict = "rich"
    else r.verdict = "fair" end
    r.forced = r.verdict == "fair" and r.gain < r.loss * 0.9 and fear > trust
    return r
end

Trade.NEARLY, Trade.FAR_OFF = 0.75, 0.35
function Trade.howNear(r)
    if r.gain == nil or (r.want or 0) <= 0 then return "swapshort" end
    local x = r.gain / r.want
    return x >= Trade.NEARLY and "fixdoor.swapnear" or x < Trade.FAR_OFF and "fixdoor.swapfar" or "swapshort"
end

function Trade.youCan(player, yours, theirs)
    local w = 0
    for i = 1, #theirs do w = w + Carry.weight(theirs[i]) end
    for i = 1, #yours do w = w - Carry.weight(yours[i].e) end
    return w <= 0 or player:getInventory():hasRoomFor(player, w)
end

local function giftOf(rec, st, body, who, player, yours)
    for i = 1, #yours do
        local e = yours[i].e
        yours[i].ok, yours[i].why, yours[i].need, yours[i].kind = Give.offer(rec, st, e, yours[i].item)
    end
    return function()
        for i = 1, #yours do
            local q = yours[i]
            if q.ok then
                Bond.deed(rec, who, "gift", "you", body, st, { v = 1 + Give.MOST * q.need, need = q.kind or "none", needV = Give.GOT * q.need, words = Give.WORDS[q.kind] or "gave them something they could use" })
            end
            if HN.Parley ~= nil then HN.tryOnce("parley.paid", HN.Parley.paid, rec, player, q.e) end
        end
    end
end
function Trade.seal(id, player, yours, theirs)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    if body == nil or rec == nil then return nil, "gone" end
    local who = Grudge.key(player)
    for i = 1, #yours do
        if yours[i].item:getContainer() == nil or not player:getInventory():containsRecursive(yours[i].item) then return nil, "gone" end
    end
    local r = Trade.weigh(rec, st, who, yours, theirs)
    local free = r.verdict == "free"
    if not free and r.verdict ~= "fair" and r.verdict ~= "rich" then return nil, r.verdict end
    if not Trade.youCan(player, yours, theirs) then return nil, "full" end
    local have = {}
    for _, g in ipairs(Trade.theirs(rec)) do for i = 1, #g.items do have[g.items[i]] = true end end
    local made = {}
    for i = 1, #theirs do
        if not have[theirs[i]] then return nil, "gone" end
        made[i] = Carry.make(theirs[i])
        if made[i] == nil then return nil, "gone" end
    end
    local thanks = free and giftOf(rec, st, body, who, player, yours) or nil
    for i = 1, #theirs do
        if HN.CarTrade == nil or not HN.CarTrade.drop(theirs[i]) then Carry.drop(rec, theirs[i]) end
        player:getInventory():AddItem(made[i])
    end
    for i = 1, #yours do
        local item, e = yours[i].item, yours[i].e
        player:removeFromHands(item)
        item:getContainer():Remove(item)
        if not (e.cap ~= nil and e.wear and Carry.bagHook ~= nil and Carry.bagHook(body, rec, st, e)) then Carry.put(rec, e) end
    end
    Carry.mood(rec, st)
    if free then
        thanks()
        if HN.Word ~= nil then for k in pairs(r.kinds) do HN.Word.brought(rec, who, k, body, st) end end
        Goals.news(id)
        Trade.last = { id = id, r = r, yours = #yours, theirs = 0 }
        HN.log(Store.fullName(rec) .. " takes " .. #yours .. " thing(s) of yours for nothing")
        return r.verdict, r
    end
    rec.deals = rec.deals or {}
    local d = rec.deals[who] or { n = 0 }
    rec.deals[who] = d
    d.n, d.at, d.how = d.n + 1, Grudge.now(), r.forced and "sour" or "good"
    if r.forced then
        Grudge.add(rec, who, 2 + 8 * math.min(2, math.max(0, r.loss - r.gain)), nil, { k = "struck", what = "a swap they felt forced into" })
    else
        local more = { need = r.kind or "none", needV = Give.GOT * 0.5 * (r.need or 0) }
        if r.verdict == "rich" then more.v = 2 + math.min(4, (r.gain - r.want) * 6) end
        if r.alike ~= nil then
            local new = math.max(0, 1 - r.alike / math.max(0.0001, r.gain))
            more.v, more.needV = (more.v or Grudge.DEEDS.trade.v) * new, more.needV * new
        end
        Bond.deed(rec, who, "trade", "you", body, st, more)
    end
    if HN.Word ~= nil then for k in pairs(r.kinds) do HN.Word.brought(rec, who, k, body, st) end end
    Goals.news(id)
    Trade.last = { id = id, r = r, yours = #yours, theirs = #theirs }
    HN.log(Store.fullName(rec) .. " swaps " .. #theirs .. " thing(s) for " .. #yours .. " of yours (" .. (r.forced and "forced" or r.verdict) .. ")")
    return r.verdict, r
end

return Trade
