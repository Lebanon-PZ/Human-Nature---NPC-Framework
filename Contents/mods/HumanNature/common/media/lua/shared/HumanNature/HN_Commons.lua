-- HN_Commons.lua (groups-plan.md G2): what a group has put by together.
--
-- One list for the group, of real things, kept with the house it lives in: food, water, things
-- for wounds, weapons, rounds, tools, building materials. The same entries as in a pocket
-- (HN_Carry), so a thing is never made and never lost: it leaves a pocket and is on the list, or
-- the other way round.
--
-- Far away (nobody near, HN_Paper's hour), for a member who is at home and awake:
--   before their hour  what they are short of comes out of the stores: a meal's worth of food
--                      when Peckish (what goes off first; less while the group is short), water
--                      when thirsty and the tap is dry, something to bind a wound, a weapon for
--                      empty hands, rounds for their gun
--   after it           what they can spare goes in: food past about a day's worth, a second
--                      weapon, rounds for a gun they do not have, bandages past a couple, and
--                      anything the group has asked for. Somebody held there by fear, or not
--                      honest, keeps more back
-- People on the road have no stores: each carries their own.
--
-- When you come near and their house is loaded (Commons.settle, within the hour):
-- the list goes into the real cupboard that is their larder, thing by thing, as far as it fits.
-- From then on those are real things in the world, yours to find. What they last SAW in that
-- cupboard they still know of (g.real, read whenever one of them stands at it), so far away they
-- go on counting it; what is used up of it far away (bandages, rounds, planks) is owed to the
-- cupboard and taken out of it when it is next loaded. Lasting things in a real cupboard
-- (weapons, tools) are never taken on paper: nothing can end up in two places.
--
-- What the group is short of (Commons.short, 0 to 1), a head: days of food and water, bandages
-- against wounds, weapons against empty hands, rounds against guns, and what has been asked for.
-- It never switches off at a number: it pulls less the more there is.
--   * a member values a thing by the group's shortness as well as their own (Give.SHORT), so what
--     they will give away, and what a swap is worth to them, follow the group's larder (Joe,
--     2026-12-24: "depending on the survivors/groups needs, the trade prices change");
--   * what is put by counts as food at home (Larder.stored), so a full store keeps them in and an
--     empty one sends them out.
--
-- The shopping list (Commons.ask): "this group needs 6 planks". Members going through houses
-- take such things as well (Carry.wantHooks), carry them home and put them by.
--
-- For the base builder, four calls: Commons.count(gid, types), Commons.use(gid, types, n),
-- Commons.put(gid, entry), Commons.ask(gid, key, types, n, why). types: one full type
-- ("Base.Plank") or a list of them.
--
-- Saved, on the group: g.stock = { entries }, g.real = { entries, as last seen in the cupboard },
-- g.owe = { [type] = n }, g.asks = { [key] = { types, n, why, at } }, g.full = try the cupboard
-- again after. Store.houses("grpLeft")[building] = { l = { entries } }: what was put by in a house
-- nobody lives in any more, for whoever lives there next. All numbers are Joe's to change. Hook: Commons.changed (fn(gid)).
--
-- Call rate: with the paper hour, once a game hour per survivor: two table reads for anybody in
-- no group, near you, or out; for a member at home one pass over what they carry and one over the
-- stores. Commons.short: worked out at most once a game minute per group that is asked about.
-- Settling: once a game hour, one pass over the groups; the cupboard itself only when its house is
-- loaded and there is something to put in or take out.
-- Game calls, all in use elsewhere in the mod already (javap, 42.23): ItemContainer.getItems,
-- AddItem, DoRemoveItem, isItemAllowed, setDrawDirty; InventoryItem.getFullType, getWorldItem;
-- ItemPicker.updateOverlaySprite; those of HN_Carry.read and make.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Places = require "HumanNature/HN_Places"
local Treat = require "HumanNature/HN_Treat"
local Stock = require "HumanNature/HN_Stock"
local Larder = require "HumanNature/HN_Larder"
local Give = require "HumanNature/HN_Give"
local Paper = require "HumanNature/HN_Paper"
local Group = require "HumanNature/HN_Group"

local Commons = {}
HN.Commons = Commons

Commons.ON = true
Commons.DAYS = 3              -- days of food or water a head that take the pull down to about a third
Commons.ROOM = 25             -- kilos a head the stores hold on paper
Commons.MEAL = 2              -- things to eat handed out for one meal ...
Commons.TIGHT = 0.6           -- ... one, while the group is this short of food
Commons.BANDAGES = 2          -- bandages a member keeps on them
Commons.ROUNDS = 20           -- rounds for their own gun a member keeps on them
Commons.ROUNDS_ENOUGH = 15    -- rounds a gun that take that pull down to about a third
Commons.BACK = 2              -- held by fear, or not honest: they keep this many days of food more
Commons.HONEST = 35           -- honesty under this: "not honest"
Commons.PRICE = 0.5           -- how far the group's shortness lifts what a thing is worth to a member
Commons.LOOK = 60             -- things read in a cupboard, at most
Commons.KINDS = { "food", "water", "care", "arms", "rounds", "stuff" }
Commons.changed = nil
Commons.last = nil            -- the last thing done, for tests: { id, gid, what, n }

local cache = {}              -- gid -> { min, v = { kind = short } }
local wantIdx = {}            -- gid -> { [type] = true } while something of it is still missing

local function touch(gid)
    cache[gid], wantIdx[gid] = nil, nil
    if Commons.changed ~= nil then HN.tryOnce("commons.changed", Commons.changed, gid) end
end
local function name(rec) return Store.fullName(rec) end
local function typeList(types) if type(types) == "table" then return types end return { types } end
local function isType(t, types)
    for i = 1, #types do if types[i] == t then return true end end
    return false
end

---------------------------------------------------------------------------
-- What kind of thing is it, and how much
---------------------------------------------------------------------------

-- "food", "water", "care", "arms", "rounds" or "stuff". ammo: the round and magazine types of the
-- guns about ({ [type] = true }), or nil.
function Commons.kind(e, ammo)
    if e.cn ~= nil or e.ok ~= nil then return "food" end
    if e.fp ~= nil or e.bt then return "water" end
    if e.g or e.wd ~= nil then return "arms" end -- (first: a gun's "mt" is its magazine, a needle's is its thread)
    if (e.bp ~= nil and e.bp > 1 and string.find(e.t, "Dirty", 1, true) == nil) or Treat.isTool(e) then return "care" end
    if ammo ~= nil and ammo[e.t] then return "rounds" end
    return "stuff"
end
-- How much of its kind it is: stomachs, litres, or a count. (A can counts with or without an
-- opener: somebody in the house will have one.)
function Commons.amount(e, kind, now)
    if kind == "food" then return Pack.fill(e, now, 1) or 0 end
    if kind == "water" then return (e.fl or 0) * (e.fp or 0) * 2 end
    if kind == "rounds" then return e.am ~= nil and e.am or 1 end
    return 1
end

-- The rounds and magazines that the guns of this group take: { [type] = true }.
local function ammoOf(g, ids)
    local out = {}
    local function look(e)
        if e.g then
            if e.at ~= nil then out[e.at] = true end
            if e.mt ~= nil then out[e.mt] = true end
        end
    end
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil then Carry.best(r, function(x) look(x) return nil end) end
    end
    for _, list in ipairs({ g.stock or {}, g.real or {} }) do
        for i = 1, #list do look(list[i]) end
    end
    return out
end
Commons.ammoOf = ammoOf

function Commons.of(gid)
    local g = Group.get(gid)
    if g == nil then return nil end
    if g.stock == nil then g.stock = {} end
    return g.stock
end

-- How many of these types the stores hold: on the list, and as last seen in the cupboard.
function Commons.count(gid, types)
    local g = Group.get(gid)
    if g == nil then return 0 end
    types = typeList(types)
    local n = 0
    for _, list in ipairs({ g.stock or {}, g.real or {} }) do
        for i = 1, #list do if isType(list[i].t, types) then n = n + 1 end end
    end
    return n
end

-- Kilos on the list.
local function weight(list)
    local kg = 0
    for i = 1, #list do kg = kg + Carry.weight(list[i]) end
    return kg
end
function Commons.room(gid)
    local g = Group.get(gid)
    if g == nil then return 0 end
    return Commons.ROOM * math.max(1, Group.size(gid)) - weight(g.stock or {})
end

-- Put a thing by. Returns true when there was room for it.
function Commons.put(gid, e, quiet)
    local list = Commons.of(gid)
    if list == nil or e == nil then return false end
    if Carry.weight(e) > Commons.room(gid) then return false end
    e.worn = nil
    list[#list + 1] = e
    if not quiet then touch(gid) end
    return true
end

-- Take up to n of these types out, to be used up (building, mostly). Off the list first; then
-- out of what was last seen in the real cupboard, which is owed to it. Returns the entries.
function Commons.use(gid, types, n)
    local g = Group.get(gid)
    local out = {}
    if g == nil then return out end
    types = typeList(types)
    n = n or 1
    local list = g.stock or {}
    for i = #list, 1, -1 do
        if #out >= n then break end
        if isType(list[i].t, types) then out[#out + 1] = table.remove(list, i) end
    end
    local real = g.real or {}
    for i = #real, 1, -1 do
        if #out >= n then break end
        if isType(real[i].t, types) then
            local e = table.remove(real, i)
            g.owe = g.owe or {}
            g.owe[e.t] = (g.owe[e.t] or 0) + 1
            out[#out + 1] = e
        end
    end
    if #out > 0 then touch(gid) end
    return out
end

-- Take this very entry off the list. True when it was there.
function Commons.take(gid, e)
    local list = Commons.of(gid)
    for i = 1, list ~= nil and #list or 0 do
        if list[i] == e then
            table.remove(list, i)
            touch(gid)
            return true
        end
    end
    return false
end

-- The best entry on the list by score(e) (the highest wins, nil: not this one), as Carry.best.
function Commons.best(gid, score)
    local list = Commons.of(gid)
    local best, bs = nil, nil
    for i = 1, list ~= nil and #list or 0 do
        local s = score(list[i])
        if s ~= nil and (bs == nil or s > bs) then best, bs = list[i], s end
    end
    return best, bs
end

---------------------------------------------------------------------------
-- The shopping list
---------------------------------------------------------------------------

-- "This group needs n of these." key: whose wish it is (a build plan's id); asking again under
-- the same key changes it. why: a word for the console.
function Commons.ask(gid, key, types, n, why)
    local g = Group.get(gid)
    if g == nil or key == nil then return false end
    g.asks = g.asks or {}
    g.asks[key] = { types = typeList(types), n = n or 1, why = why, at = Group.now() }
    touch(gid)
    return true
end
function Commons.unask(gid, key)
    local g = Group.get(gid)
    if g == nil or g.asks == nil or g.asks[key] == nil then return end
    g.asks[key] = nil
    for _ in pairs(g.asks) do touch(gid) return end
    g.asks = nil
    touch(gid)
end
-- How many of a wish are still missing.
function Commons.missing(gid, key)
    local g = Group.get(gid)
    local a = g ~= nil and g.asks ~= nil and g.asks[key] or nil
    if a == nil then return 0 end
    return math.max(0, a.n - Commons.count(gid, a.types))
end
-- Is a thing of this type still wanted by the group?
function Commons.wanted(gid, t)
    local idx = wantIdx[gid]
    if idx == nil then
        idx = {}
        local g = Group.get(gid)
        for key, a in pairs(g ~= nil and g.asks or {}) do
            if Commons.missing(gid, key) > 0 then
                for i = 1, #a.types do idx[a.types[i]] = true end
            end
        end
        wantIdx[gid] = idx
    end
    return idx[t] == true
end
-- A member out looking takes what the group asked for as well. (Not from a player's own house,
-- as with food.)
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Commons.ON or rec.grp == nil or Group.get(rec.grp) == nil or Group.get(rec.grp).asks == nil then return false end
    if not Commons.wanted(rec.grp, item:getFullType()) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil and def:isUserDefined() then return false end
    return true
end

---------------------------------------------------------------------------
-- What they have, and how short they are
---------------------------------------------------------------------------

-- What the group has together, pockets and stores: { food (stomachs), water (litres), care,
-- arms, rounds, stuff (things), heads, hungry, wounded, unarmed, guns }.
function Commons.have(gid, now)
    local g = Group.get(gid)
    local h = { food = 0, water = 0, care = 0, arms = 0, rounds = 0, stuff = 0, heads = math.max(1, Group.size(gid)), hungry = 0, thirsty = 0, wounded = 0, unarmed = 0, guns = 0, tap = false }
    if g == nil then return h end
    now = now or Needs.now()
    local ids = Group.members(gid)
    local ammo = ammoOf(g, ids)
    local larder, larderAt = 0, nil
    for i = 1, #ids do
        local r = Store.get(ids[i])
        if r ~= nil then
            local own = Stock.have(r)
            h.food, h.water, h.care = h.food + own.food, h.water + own.water, h.care + own.bandages
            if own.weapon == 0 then h.unarmed = h.unarmed + 1 end
            if own.rounds ~= nil then h.guns, h.rounds = h.guns + 1, h.rounds + own.rounds end
            h.hungry = h.hungry + Needs.level(r, "hunger")
            h.thirsty = h.thirsty + Needs.level(r, "thirst")
            if Health.wantsBandage(r) ~= nil then h.wounded = h.wounded + 1 end
            local box = r.home ~= nil and r.home.box or nil
            if box ~= nil and box.food ~= nil and (larderAt == nil or (box.at or 0) > larderAt) then larder, larderAt = box.food, box.at or 0 end
            if r.home ~= nil and r.home.store ~= nil then
                for j = 1, #r.home.store do h.food = h.food + (Pack.fill(r.home.store[j], now, 1) or 0) end
            end
            if not h.tap and g.hh ~= nil and r.home ~= nil and Paper.homeTap(r) and Paper.mains() then h.tap = true end
        end
    end
    h.food = h.food + larder -- (the one real cupboard, as whoever looked last saw it)
    for _, list in ipairs({ g.stock or {}, g.real or {} }) do
        for i = 1, #list do
            local k = Commons.kind(list[i], ammo)
            h[k] = h[k] + Commons.amount(list[i], k, now)
        end
    end
    return h
end

Commons.SHORT = {
    food = function(h) return math.exp(-(h.food / h.heads / Pack.FOOD_DAY) / Commons.DAYS) + 0.15 * h.hungry / h.heads end,
    water = function(h)
        local v = math.exp(-(h.water / h.heads / Pack.WATER_DAY) / Commons.DAYS) + 0.15 * h.thirsty / h.heads
        if h.tap then v = v * 0.3 end -- (a tap that runs at home)
        return v
    end,
    care = function(h) return 0.6 * math.exp(-h.care / h.heads) + 0.4 * math.min(1, math.max(0, h.wounded - h.care * 0.5) / h.heads) end,
    arms = function(h) return math.max(0, h.unarmed - h.arms) / h.heads end,
    rounds = function(h)
        if h.guns == 0 then return 0 end
        return math.exp(-(h.rounds / h.guns) / Commons.ROUNDS_ENOUGH)
    end,
}
-- How short the group is of a kind, 0 to 1. "stuff": how much of what was asked for is missing.
function Commons.short(gid, kind, now)
    now = now or Needs.now()
    local c = cache[gid]
    local min = math.floor(now)
    if c == nil or c.min ~= min then
        c = { min = min, v = {} }
        cache[gid] = c
    end
    local v = c.v[kind]
    if v ~= nil then return v end
    if kind == "stuff" then
        local g = Group.get(gid)
        local want, miss = 0, 0
        for key, a in pairs(g ~= nil and g.asks or {}) do want, miss = want + a.n, miss + Commons.missing(gid, key) end
        v = want > 0 and miss / want or 0
    else
        if c.h == nil then c.h = Commons.have(gid, now) end
        local fn = Commons.SHORT[kind]
        v = fn ~= nil and math.min(1, math.max(0, fn(c.h))) or 0
    end
    c.v[kind] = v
    return v
end
-- What they are shortest of: the kind, and how short.
function Commons.worst(gid, now)
    local best, bv = nil, 0
    for _, k in ipairs(Commons.KINDS) do
        local v = Commons.short(gid, k, now)
        if v > bv then best, bv = k, v end
    end
    return best, bv
end

-- A member values a thing by the group's shortness as well as their own.
for _, kind in ipairs({ "food", "water", "care" }) do
    local own = Give.SHORT[kind]
    Give.SHORT[kind] = function(rec, h, less)
        local v = own(rec, h, less)
        if not Commons.ON or rec.grp == nil or Group.get(rec.grp) == nil then return v end
        if v > 1 then v = 1 end
        return v + (1 - v) * Commons.short(rec.grp, kind) * Commons.PRICE
    end
end

-- What is put by counts as food at home: each one's share of it.
local stored = Larder.stored
Larder.stored = function(rec, now)
    local v = stored(rec, now)
    local g = Commons.ON and rec.grp ~= nil and Group.get(rec.grp) or nil
    if g == nil or g.stock == nil or #g.stock == 0 then return v end
    local sum = 0
    for i = 1, #g.stock do if g.stock[i].cn ~= nil or g.stock[i].ok ~= nil then sum = sum + (Pack.fill(g.stock[i], now, 1) or 0) end end
    return v + sum / math.max(1, Group.size(rec.grp))
end

---------------------------------------------------------------------------
-- A member at home, far away: out of the stores, and into them
---------------------------------------------------------------------------

-- Is this member at the group's house, in and awake, far from you?
function Commons.atStores(rec, g)
    if g == nil or g.hh == nil or rec.home == nil or rec.pp ~= nil or Paper.bodies[rec.id] ~= nil then return false end
    local hh = Store.houses("hh")[g.hh]
    if hh == nil or hh.b ~= rec.home.b then return false end
    return Paper.atHome(rec)
end

local function did(rec, gid, what, n) Commons.last = { id = rec.id, gid = gid, what = what, n = n } end

-- Before their hour: what they are short of comes out of the stores.
function Commons.serve(rec, g)
    local list = g.stock
    if (list == nil or #list == 0) and (g.real == nil or #g.real == 0) then return end
    if Needs.asleep(rec) then return end
    list = list or {}
    local gid, now = g.id, Needs.now()
    local took = {}
    -- a meal: into what they keep at home, where their hour finds it (Paper.eatHome)
    if Needs.level(rec, "hunger", now) >= 1 then
        for i = #list, 1, -1 do -- (what has gone off is thrown out)
            if list[i].ok ~= nil and list[i].cn == nil and Pack.rotten(list[i], now) then table.remove(list, i) end
        end
        local op = Pack.opener(rec)
        local n = Commons.short(gid, "food", now) >= Commons.TIGHT and 1 or Commons.MEAL
        for _ = 1, n do
            local e = Commons.best(gid, function(x)
                local f = Pack.fill(x, now, op)
                if f == nil then return nil end
                return -(Pack.daysLeft(x, now) or 100000) -- (what goes off first)
            end)
            if e == nil then break end
            Commons.take(gid, e)
            rec.home.store = rec.home.store or {}
            rec.home.store[#rec.home.store + 1] = e
            took[#took + 1] = tostring(e.d)
        end
    end
    local own = Stock.have(rec)
    -- water, when the tap at home is dry
    if Needs.level(rec, "thirst", now) >= 1 and own.water < 0.1 and not (Paper.homeTap(rec) and Paper.mains()) then
        local e = Commons.best(gid, function(x) if x.fp ~= nil and (x.fl or 0) > 0.05 and not x.sl and Carry.fits(rec, x) then return x.fl end return nil end)
        if e ~= nil and Commons.take(gid, e) then
            Carry.put(rec, e)
            took[#took + 1] = tostring(e.d)
        end
    end
    -- something to bind a wound with (used up: it may come out of the real cupboard)
    if Health.wantsBandage(rec) ~= nil and own.bandages == 0 then
        local e = Commons.best(gid, function(x) if x.bp ~= nil and x.bp > 1 and string.find(x.t, "Dirty", 1, true) == nil then return x.bp end return nil end)
        if e ~= nil then Commons.take(gid, e) else
            for i = 1, g.real ~= nil and #g.real or 0 do
                local x = g.real[i]
                if x.bp ~= nil and x.bp > 1 and string.find(x.t, "Dirty", 1, true) == nil then
                    e = Commons.use(gid, x.t, 1)[1]
                    break
                end
            end
        end
        if e ~= nil then
            Carry.put(rec, e)
            took[#took + 1] = tostring(e.d)
        end
    end
    -- a weapon for empty hands (the best there is on the list)
    if own.weapon == 0 then
        local e = Commons.best(gid, function(x) if (x.wd ~= nil or x.g) and Carry.fits(rec, x) then return x.g and 10 or x.wd end return nil end)
        if e ~= nil and Commons.take(gid, e) then
            Carry.put(rec, e)
            took[#took + 1] = tostring(e.d)
        end
    end
    -- rounds for their gun
    local gun = HN.Gun ~= nil and HN.Gun.has(rec) or nil
    if gun ~= nil then
        local ready, spare = HN.Gun.stock(rec, gun)
        local lack = Commons.ROUNDS - ready - spare
        while lack > 0 do
            local e = Commons.best(gid, function(x) if (x.t == gun.at or (gun.mt ~= nil and x.t == gun.mt and (x.am or 0) > 0)) and not x.g and Carry.fits(rec, x) then return 1 end return nil end)
            if e ~= nil then Commons.take(gid, e) elseif gun.at ~= nil and Commons.count(gid, gun.at) > 0 then e = Commons.use(gid, gun.at, 1)[1] end
            if e == nil then break end
            Carry.put(rec, e)
            lack = lack - (e.am ~= nil and e.am or 1)
            took[#took + 1] = tostring(e.d)
        end
    end
    if #took > 0 then
        touch(gid)
        did(rec, gid, "took", #took)
        HN.log(name(rec) .. " takes " .. table.concat(took, ", ") .. " from what " .. Group.name(gid) .. " have put by")
    end
end

-- Does this one keep more back? Held there by fear, or not honest.
function Commons.keepsBack(rec)
    return rec.hhWhy == "fear" or (rec.party ~= nil and rec.party.why == "fear") or Traits.personality(rec, "honesty") < Commons.HONEST
end

-- What a member would put by: { entries }. Their own best weapon, a gun and what it takes, a
-- couple of bandages and about a day of food stay on them.
function Commons.spare(rec, g, now)
    now = now or Needs.now()
    local out, seen = {}, {}
    local function add(e) if not seen[e] and not e.worn then seen[e] = true out[#out + 1] = e end end
    -- food
    local food = Larder.spare(rec, now)
    local back = Commons.keepsBack(rec) and Commons.BACK * Pack.FOOD_DAY or 0
    for i = 1, #food do
        if back > 0.001 then back = back - (Pack.fill(food[i], now, 1) or 0) else add(food[i]) end
    end
    -- arms: all but the best blade or club, and one gun
    local bestW = Carry.best(rec, function(x) return x.wd end)
    local gun = HN.Gun ~= nil and HN.Gun.has(rec) or nil
    local held = HN.Fight ~= nil and HN.Fight.held[rec.id] or nil
    local bandages, rounds, water = 0, 0, 0
    Carry.best(rec, function(x)
        if (held ~= nil and held.e == x) or x == bestW or x == gun then return nil end -- (what they fight with stays on them, asked for or not)
        if x.wd ~= nil and x ~= bestW then add(x)
        elseif x.g and x ~= gun then add(x)
        elseif x.bp ~= nil and x.bp > 1 and string.find(x.t, "Dirty", 1, true) == nil then
            bandages = bandages + 1
            if bandages > Commons.BANDAGES then add(x) end
        elseif x.fp ~= nil and not x.sl and (x.fl or 0) > 0.05 then
            if water >= Pack.WATER_DAY then add(x) end
            water = water + x.fl * x.fp * 2
        elseif gun ~= nil and x.t == gun.at then
            rounds = rounds + 1
            if rounds > Commons.ROUNDS * 2 then add(x) end
        elseif g.asks ~= nil and x ~= bestW and x ~= gun and Commons.wanted(g.id, x.t) then add(x)
        end
        return nil
    end)
    -- rounds and magazines for guns they do not carry, when somebody of the group does
    local ammo = ammoOf(g, Group.members(g.id))
    Carry.best(rec, function(x)
        if not x.g and ammo[x.t] and not (gun ~= nil and (x.t == gun.at or x.t == gun.mt)) then add(x) end
        return nil
    end)
    return out
end

-- After their hour: what they can spare goes in, and what is left of the meal goes back.
function Commons.putBy(rec, g)
    local gid, now = g.id, Needs.now()
    local names = {}
    local h = rec.home
    if h.store ~= nil then
        for i = #h.store, 1, -1 do
            if Commons.put(gid, h.store[i], true) then table.remove(h.store, i) end
        end
        if #h.store == 0 then h.store = nil end
    end
    local list = Commons.spare(rec, g, now)
    for i = 1, #list do
        local e = list[i]
        if Carry.weight(e) <= Commons.room(gid) and Carry.drop(rec, e) then
            Commons.put(gid, e, true)
            names[#names + 1] = tostring(e.d)
        end
    end
    touch(gid)
    if #names > 0 then
        did(rec, gid, "put", #names)
        HN.log(name(rec) .. " puts by " .. table.concat(names, ", ") .. " for " .. Group.name(gid))
    end
end

local onHour = Paper.onHour
Paper.onHour = function(id)
    local rec = Commons.ON and Store.get(id) or nil
    local g = rec ~= nil and rec.grp ~= nil and Group.get(rec.grp) or nil
    if g ~= nil and Commons.atStores(rec, g) then HN.tryOnce("commons.serve", Commons.serve, rec, g) end
    local box = g ~= nil and rec.home ~= nil and rec.home.box or nil
    local food = box ~= nil and box.food or nil
    onHour(id)
    if g ~= nil and Store.get(id) == rec and Group.get(rec.grp) == g then
        local b2 = rec.home ~= nil and rec.home.box or nil
        if food ~= nil and b2 == box and (box.food or 0) < food then HN.tryOnce("commons.tell", Commons.tell, rec, g, true) end -- (they ate out of the cupboard: there is less for all of them)
        if Commons.atStores(rec, g) then HN.tryOnce("commons.putBy", Commons.putBy, rec, g) end
    end
end

---------------------------------------------------------------------------
-- Near you: the list becomes real things in their cupboard
---------------------------------------------------------------------------

-- Everything but food that is in this cupboard now, as entries: what the group knows is there.
function Commons.look(g, obj)
    local out = {}
    local cs = Places.containers(obj)
    for i = 1, cs ~= nil and #cs or 0 do
        local items = cs[i]:getItems()
        for j = 0, math.min(items:size(), Commons.LOOK) - 1 do
            local it = items:get(j)
            if it ~= nil and not instanceof(it, "Food") then out[#out + 1] = Carry.read(it) end
        end
    end
    -- (what was used up far away since is still lying there: it is spoken for)
    local owe = {}
    for t, n in pairs(g.owe or {}) do owe[t] = n end
    for i = #out, 1, -1 do
        if (owe[out[i].t] or 0) > 0 then
            owe[out[i].t] = owe[out[i].t] - 1
            table.remove(out, i)
        end
    end
    g.real, g.realAt = out, Group.now()
    touch(g.id)
    return out
end
-- One of them stands at their larder and counts (HN_Larder): they see the rest of it too.
-- What one of them knows is in the larder, the others of the house know too (each keeps their own
-- note of it, HN_House: this keeps the notes the same). lower: only ever down (somebody ate).
function Commons.tell(rec, g, lower)
    local box = rec.home ~= nil and rec.home.box or nil
    if box == nil or box.food == nil then return end
    for _, id in ipairs(Group.members(g.id)) do
        local o = Store.get(id)
        local ob = o ~= nil and o ~= rec and o.home ~= nil and o.home.b == rec.home.b and o.home.box or nil
        if ob ~= nil and ob.x == box.x and ob.y == box.y and (not lower or (ob.food or 0) > box.food) then ob.food, ob.at = box.food, box.at end
    end
end
local count = Larder.count
Larder.count = function(rec, obj)
    count(rec, obj)
    local g = Commons.ON and rec.grp ~= nil and Group.get(rec.grp) or nil
    if g == nil or g.hh == nil or rec.home == nil or g.b ~= rec.home.b or not Larder.mine(rec, obj) then return end -- (only at the group's own house)
    HN.tryOnce("commons.look", Commons.look, g, obj)
    HN.tryOnce("commons.tell", Commons.tell, rec, g, false)
end

-- So many of each type out of a real container: what was used up far away. Returns how many.
local function takeOut(obj, owe)
    local out = 0
    local cs = Places.containers(obj)
    for i = 1, cs ~= nil and #cs or 0 do
        local c = cs[i]
        local items = c:getItems()
        for j = items:size() - 1, 0, -1 do
            local it = items:get(j)
            local t = it ~= nil and it:getFullType() or nil
            if t ~= nil and (owe[t] or 0) > 0 then
                c:DoRemoveItem(it)
                owe[t], out = owe[t] - 1, out + 1
            end
        end
    end
    return out
end

-- Their house is loaded: the list goes into their larder, and what was used up far away comes
-- out of it. rec: one of them whose home it is. (As Larder.settle does for one person's food.)
function Commons.settle(rec, g, nowMin)
    local h = rec.home
    if h == nil or g.hh == nil then return false end
    local owes = false
    for _ in pairs(g.owe or {}) do owes = true break end
    if (g.stock == nil or #g.stock == 0) and not owes then return false end
    if g.full ~= nil and nowMin < g.full then return false end
    local hh = Store.houses("hh")[g.hh]
    if hh == nil or hh.b ~= h.b then return false end
    local cell = getCell()
    if cell:getGridSquare(h.x, h.y, h.z) == nil then return false end
    local b = Larder.box(rec, nowMin)
    local obj = b ~= nil and Places.onSquare(cell:getGridSquare(b.x, b.y, b.z), "larder", rec) or nil
    if obj == nil then return false end -- (not all loaded yet, or nowhere to keep it: it stays on the list)
    local c = Larder.container(obj)
    if c == nil then return false end
    Places.explore(c)
    local out = owes and takeOut(obj, g.owe) or 0
    g.owe = nil -- (what is not there any more, somebody else took: that is that)
    local into, left = 0, {}
    for i = 1, g.stock ~= nil and #g.stock or 0 do
        local e = g.stock[i]
        local _, room = Larder.container(obj)
        local item = room ~= nil and Carry.weight(e) <= room and Carry.make(e) or nil
        if item ~= nil and c:isItemAllowed(item) then
            c:AddItem(item)
            into = into + 1
        else
            left[#left + 1] = e
        end
    end
    g.stock, g.full = left, nil
    if #left > 0 then g.full = nowMin + 24 * 60 end -- (what does not fit stays on the list, and is tried again a day later)
    c:setDrawDirty(true)
    HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
    Larder.count(rec, obj) -- (and they know what is in it now)
    touch(g.id)
    did(rec, g.id, "settled", into)
    HN.log(Group.name(g.id) .. "'s " .. tostring(b.w) .. ": " .. into .. " thing(s) they put by while you were away, " .. out .. " they used up")
    return true
end
-- Once a game hour for the world (Group.onHour): a group with something on its list whose house is
-- loaded puts it in the cupboard. One pass over the groups; the cupboard only when there is
-- something to do.
function Commons.hour(now)
    local cell = getCell ~= nil and getCell() or nil
    if cell == nil then return end
    local left = Store.houses("grpLeft")
    for gid, g in pairs(Group.all()) do
        if g.b ~= nil and left[g.b] ~= nil then -- (what somebody left put by in this house is theirs who live there now)
            g.stock = g.stock or {}
            for i = 1, #left[g.b].l do g.stock[#g.stock + 1] = left[g.b].l[i] end
            left[g.b] = nil
            touch(gid)
        end
        local owes = false
        for _ in pairs(g.owe or {}) do owes = true break end
        if g.hh ~= nil and ((g.stock ~= nil and #g.stock > 0) or owes) then
            local hh = Store.houses("hh")[g.hh]
            if hh ~= nil and cell:getGridSquare(hh.x, hh.y, hh.z) ~= nil then
                for _, id in ipairs(Group.members(gid)) do
                    local r = Store.get(id)
                    if r ~= nil and r.home ~= nil and r.home.b == hh.b then
                        HN.tryOnce("commons.settle", Commons.settle, r, g, math.floor(now + 0.5))
                        break
                    end
                end
            end
        end
    end
end
Group.onHour(function(now) if Commons.ON then Commons.hour(now) end end)

---------------------------------------------------------------------------
-- Groups come and go
---------------------------------------------------------------------------

Group.onChange(function(what, gid, other, ids)
    cache[gid], wantIdx[gid] = nil, nil
    if what == "merged" then -- (two became one: one store)
        local g, o = Group.get(gid), Group.get(other)
        if g == nil or o == nil then return end
        g.stock = g.stock or {}
        for i = 1, o.stock ~= nil and #o.stock or 0 do g.stock[#g.stock + 1] = o.stock[i] end
        o.stock = nil
        for key, a in pairs(o.asks or {}) do
            g.asks = g.asks or {}
            if g.asks[key] == nil then g.asks[key] = a end
        end
    elseif what == "moved" then -- (another house: what they knew of the old cupboard is no use here)
        local g = Group.get(gid)
        if g ~= nil then g.real, g.realAt, g.owe, g.full = nil, nil, nil, nil end
    elseif what == "gone" then -- (whoever still lives in the house keeps what is in it)
        local g = Group.get(gid)
        if g == nil or g.stock == nil or #g.stock == 0 then return end
        local keeper = nil
        for _, id in ipairs(ids or {}) do
            local r = Store.get(id)
            if r ~= nil and r.home ~= nil and g.b ~= nil and r.home.b == g.b and keeper == nil then keeper = r end
        end
        if keeper ~= nil then
            keeper.home.store = keeper.home.store or {}
            for i = 1, #g.stock do keeper.home.store[#keeper.home.store + 1] = g.stock[i] end
            HN.log(name(keeper) .. " is left with what was put by: " .. #g.stock .. " thing(s)")
        elseif g.b ~= nil then -- (nobody lives there now: it stays in the house, for whoever lives there next)
            local left = Store.houses("grpLeft")
            left[g.b] = left[g.b] or { l = {}, at = Group.now() }
            for i = 1, #g.stock do left[g.b].l[#left[g.b].l + 1] = g.stock[i] end
            HN.log("Nobody is left where " .. #g.stock .. " thing(s) were put by: they stay in the house")
        else
            HN.log("People on the road part: " .. #g.stock .. " thing(s) they had put by are left where they lay")
        end
        g.stock = nil
    end
end)

-- For "Show them": what the group has, a head, and what it is shortest of.
function Commons.describe(gid)
    local g = Group.get(gid)
    if g == nil then return nil end
    local h = Commons.have(gid)
    local k, v = Commons.worst(gid)
    local line = "Between them: food for " .. HN.round(h.food / h.heads / Pack.FOOD_DAY * 10) / 10 .. " day(s) a head, " .. HN.round(h.care) .. " bandage(s), " .. (g.stock ~= nil and #g.stock or 0) .. " thing(s) put by"
    if k ~= nil and v >= 0.5 then line = line .. "; short of " .. (k == "care" and "things for wounds" or k == "arms" and "weapons" or k == "stuff" and "what they asked for" or k) end
    return line
end

function Commons.reset() cache, wantIdx = {}, {} end
if Events ~= nil and Events.OnInitGlobalModData ~= nil then Events.OnInitGlobalModData.Add(function() Commons.reset() end) end

return Commons
