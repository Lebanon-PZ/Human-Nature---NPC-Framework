local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Give = require "HumanNature/HN_Give"
local Trade = require "HumanNature/HN_Trade"
local Price = require "HumanNature/HN_Price"

local Keep = {}
HN.Keep = Keep

Keep.ON = true
Keep.LEVEL = 3
Keep.NEED = 2
Keep.KIND = { 0.3, 0.4 }
Keep.HEAR = 12
Keep.real = {}

function Keep.with(rec, key) return rec.party ~= nil and rec.party.w == key or House.with(rec, key) end
function Keep.let(rec)
    if rec.keeps == nil then return 0 end
    rec.keeps = nil
    local n = 0
    local function look(l) for i = 1, #l do if l[i].own ~= nil then l[i].own, Keep.real[l[i]], n = nil, nil, n + 1 end end end
    look(rec.inv or {})
    local bag = Carry.bag(rec)
    if bag ~= nil and bag.n ~= nil then look(bag.n) end
    Carry.touch(rec)
    return n
end
local function holds(rec)
    if Keep.with(rec, rec.keeps.w) then return true end
    Keep.let(rec)
    return false
end

local asking = false
local function mustHave(rec, e)
    if e.fp ~= nil and (e.fl or 0) > 0 and Needs.level(rec, "thirst") >= Keep.LEVEL then return true end
    local now = Needs.now()
    return Needs.level(rec, "hunger") >= Keep.LEVEL and not Pack.rotten(e, now) and Pack.fill(e, now, 1) ~= nil
end
local best = Carry.best
function Carry.best(rec, score)
    if rec.keeps == nil or not holds(rec) then return best(rec, score) end
    local e, s = best(rec, function(x) if x.own ~= nil then return nil end return score(x) end)
    if e ~= nil or asking then return e, s end
    asking = true
    e, s = HN.tryOnce("keep.must", function() return best(rec, function(x) if x.own == nil or not mustHave(rec, x) then return nil end return score(x) end) end), nil
    asking = false
    if e ~= nil then s = score(e) end
    return e, s
end
local remove = Carry.remove
function Carry.remove(rec, fullType)
    if rec.keeps == nil or not holds(rec) then return remove(rec, fullType) end
    local e = best(rec, function(x) return x.t == fullType and x.own == nil and 1 or nil end)
    return e ~= nil and Carry.drop(rec, e) and e or nil
end
local count = Carry.count
function Carry.count(rec, fullType)
    local n = count(rec, fullType)
    if rec.keeps == nil or not holds(rec) then return n end
    best(rec, function(x) if x.t == fullType and x.own ~= nil then n = n - 1 end return nil end)
    return n
end
local function took(rec, e, text)
    if e.own == nil or text == nil then return end
    Keep.real[e] = nil
    HN.log(Store.fullName(rec) .. " was starving, and took of what they carry for you: " .. tostring(e.d))
    if rec.keeps == nil or rec.keeps.ate then return end
    rec.keeps.ate = true
    local b = HN.RT.bodies[rec.id]
    if b ~= nil then Talk.say(rec.id, b, Talk.wording("fixdoor.keepate", Talk.manner(rec, HN.RT.walkState(rec.id)))) end
end
for _, fn in ipairs({ "eat", "drinkIt" }) do
    local old = Pack[fn]
    Pack[fn] = function(rec, e)
        local text = old(rec, e)
        if rec.keeps ~= nil then HN.tryOnce("keep.took", took, rec, e, text) end
        return text
    end
end

local function parts(mod)
    local leave = mod.leave
    mod.leave = function(rec, why, ...)
        leave(rec, why, ...)
        if rec.keeps == nil or Keep.with(rec, rec.keeps.w) then return end
        local w, n = rec.keeps.w, Keep.let(rec)
        local b, p = HN.RT.bodies[rec.id], getSpecificPlayer(0)
        if n == 0 or b == nil or p == nil or why == "taken" or Grudge.key(p) ~= w or HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) > Keep.HEAR * Keep.HEAR then return end
        if not Talk.say(rec.id, b, Talk.wording("fixdoor.keepleft", Talk.manner(rec, HN.RT.walkState(rec.id)))) and HaloTextHelper ~= nil then
            HN.tryOnce("keep.halo", HaloTextHelper.addText, p, getText("IGUI_HN_keep_left", Store.fullName(rec)))
        end
    end
end
parts(Party)
parts(House)

local theirs = Trade.theirs
function Trade.theirs(rec)
    local out = theirs(rec)
    if rec.keeps == nil or not holds(rec) then return out end
    local yours, rest = {}, {}
    for i = 1, #out do
        local a, b = {}, {}
        for _, e in ipairs(out[i].items) do if e.own ~= nil then a[#a + 1] = e else b[#b + 1] = e end end
        if #a > 0 then yours[#yours + 1] = { key = out[i].key .. "|own", name = getText("IGUI_HN_keep_yours", out[i].name), items = a } end
        if #b > 0 then rest[#rest + 1] = { key = out[i].key, name = out[i].name, items = b } end
    end
    for i = 1, #rest do yours[#yours + 1] = rest[i] end
    return yours
end
local would = Trade.would
function Trade.would(rec, st, who)
    if rec.keeps ~= nil and rec.keeps.w == who and holds(rec) then return true end
    return would(rec, st, who)
end

local function split(list, who)
    local back, rest = {}, {}
    for i = 1, #list do if list[i].own == who then back[#back + 1] = list[i] else rest[#rest + 1] = list[i] end end
    return back, rest
end
local function forThem(rec, st, yours)
    for i = 1, #yours do
        local ok, _, _, kind = Give.offer(rec, st, yours[i].e, yours[i].item)
        if not ok or not (kind == "food" and Needs.level(rec, "hunger") >= Keep.NEED or kind == "water" and Needs.level(rec, "thirst") >= Keep.NEED or kind == "care" and Health.wantsBandage(rec) ~= nil) then return false end
    end
    return true
end
function Keep.ask(rec, st, who, list)
    local r = { verdict = "short", say = "fixdoor.askno", gain = 0, loss = 0, want = 0, kinds = {}, ask = true }
    if not would(rec, st, who) then return r end
    local book, now = Price.book(rec), Needs.now()
    local gone = { food = 0, water = 0 }
    for i = 1, #list do
        local e = list[i]
        r.loss = r.loss + (Price.put(book, e, -1))
        local f = Pack.fill(e, now, 1)
        if f ~= nil then gone.food = gone.food + f elseif e.fp ~= nil then gone.water = gone.water + (e.fl or 0) * e.fp * 2
        elseif e.bp ~= nil and e.bp > 1 and Health.wantsBandage(rec) ~= nil then r.verdict, r.say = "last", nil return r end
    end
    for k, n in pairs(gone) do if n > 0 and Give.short(rec, k, n) >= Trade.LAST then r.verdict, r.say = "last", nil return r end end
    local trust = Bond.trust(rec, who)
    local has = trust > 0 and (Price.favour(rec.deals ~= nil and rec.deals[who] or nil, trust, Grudge.now())) or 0
    r.want = has * (Keep.KIND[1] + Keep.KIND[2] * Traits.personality(rec, "kindness") / 100)
    if r.loss <= r.want then r.verdict, r.say, r.done = "free", "fixdoor.askyes", "fixdoor.askdone" end
    r.gain, r.want = 0, 0
    return r
end

local weigh = Trade.weigh
function Trade.weigh(rec, st, who, yours, list)
    if not Keep.ON or not Keep.with(rec, who) then return weigh(rec, st, who, yours, list) end
    if #yours == 0 and #list == 0 then
        local r = weigh(rec, st, who, yours, list)
        r.say = rec.keeps ~= nil and rec.keeps.ate and "fixdoor.keepate" or "fixdoor.keepstart"
        return r
    end
    local back, rest = split(list, who)
    if #rest > 0 then
        if #yours > 0 then return weigh(rec, st, who, yours, rest) end
        return HN.tryOnce("keep.ask", Keep.ask, rec, st, who, rest) or weigh(rec, st, who, yours, rest)
    end
    if #back == 0 and forThem(rec, st, yours) then return weigh(rec, st, who, yours, list) end
    local r = { gain = 0, loss = 0, want = 0, kinds = {}, verdict = "free", keep = true }
    local load = Carry.load(rec)
    local after = load
    for i = 1, #yours do after = after + Carry.weight(yours[i].e) end
    for i = 1, #back do after = after - Carry.weight(back[i]) end
    if after > load and after > Carry.limit(rec) then r.verdict = "heavy" return r end
    r.say, r.done = #yours > 0 and "fixdoor.keep" or "fixdoor.keepback", #yours > 0 and "fixdoor.keepdone" or "fixdoor.askdone"
    return r
end

local function handBack(rec, player, back)
    for i = 1, #back do
        local e = back[i]
        local item = Keep.real[e] or Carry.make(e)
        if item ~= nil and Carry.drop(rec, e) then
            e.own, Keep.real[e] = nil, nil
            player:getInventory():AddItem(item)
        end
    end
    local more = best(rec, function(x) return x.own ~= nil and 1 or nil end)
    if more == nil then rec.keeps = nil end
end
local seal = Trade.seal
function Trade.seal(id, player, yours, list)
    local body, rec, st = HN.RT.bodies[id], Store.get(id), HN.RT.walkState(id)
    local who = Grudge.key(player)
    if not Keep.ON or body == nil or rec == nil or not Keep.with(rec, who) then return seal(id, player, yours, list) end
    local back, rest = split(list, who)
    local r = Trade.weigh(rec, st, who, yours, list)
    if not Trade.youCan(player, yours, list) then return nil, "full" end
    if rec.keeps ~= nil then rec.keeps.ate = nil end
    if not r.keep then
        if r.ask and r.verdict == "free" then
            rec.deals = rec.deals or {}
            rec.deals[who] = rec.deals[who] or { n = 0 }
        end
        local v, r2 = seal(id, player, yours, rest)
        if v ~= nil and #back > 0 then handBack(rec, player, back) end
        return v, r2
    end
    if r.verdict ~= "free" then return nil, r.verdict end
    for i = 1, #yours do
        if yours[i].item:getContainer() == nil or not player:getInventory():containsRecursive(yours[i].item) then return nil, "gone" end
    end
    handBack(rec, player, back)
    for i = 1, #yours do
        local item, e = yours[i].item, yours[i].e
        player:removeFromHands(item)
        item:getContainer():Remove(item)
        e.own, e.worn, e.cg = who, nil, nil
        if e.a == nil and (e.n == nil or #e.n == 0) then Keep.real[e] = item end
        rec.inv = rec.inv or {}
        rec.inv[#rec.inv + 1] = e
        rec.keeps = rec.keeps or { w = who }
    end
    Carry.touch(rec)
    Carry.mood(rec, st)
    Goals.news(id)
    Trade.last = { id = id, r = r, yours = #yours, theirs = #back }
    if HN.proof ~= nil and #yours > 0 then HN.proof("carries something for you", rec, tostring(yours[1].e.d)) end
    HN.log(Store.fullName(rec) .. " carries " .. #yours .. " thing(s) for you, and gives you " .. #back .. " back")
    return r.verdict, r
end

Events.OnGameStart.Add(function() Keep.real = {} end)

return Keep
