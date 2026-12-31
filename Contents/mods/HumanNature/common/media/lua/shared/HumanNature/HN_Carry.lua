local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Breath = require "HumanNature/HN_Breath"
local Walk = require "HumanNature/HN_Walk"

local Carry = {}
HN.Carry = Carry

Carry.BASE = 8
Carry.STRENGTH = { [0] = 0.8, 0.9, 1.07, 1.24, 1.41, 1.58, 1.75, 1.92, 2.09, 2.26, 2.5 }
Carry.NEED_COST = { [0] = 0, 0, 1, 2, 2 }
Carry.BUILD = { { "base:strong", 1.5 }, { "base:stout", 1.25 }, { "base:feeble", 0.9 }, { "base:weak", 0.75 } }
Carry.WORN = 0.3
Carry.HEAVY = { 1, 1.25, 1.5, 1.75 }
Carry.BREATH = { [0] = 1, 1.5, 1.9, 2.3, 2.8 }
Carry.HEAVY_EN = { "Heavy Load", "Very Heavy Load", "Extremely Heavy Load", "Terribly Heavy Load" }
Carry.TAKE_MS = 1000
Carry.ARRIVE = 1.3
Carry.MAX_DEPTH = 3
Carry.LOOK_MS = 1000
Carry.LOOK_R = 6
Carry.LOOK_SQ = 30
Carry.PASS_MS, Carry.PASS_SQ = 2000, 25
Carry.PASS_AGAIN = 30000

local loads = {}

local vers = {}
local claims = {}
Carry.claims = claims

function Carry.touch(rec)
    loads[rec.id] = nil
    vers[rec.id] = (vers[rec.id] or 0) + 1
end
function Carry.forget(id) loads[id] = nil; vers[id] = nil end
function Carry.version(rec) return vers[rec.id] or 0 end

Carry.readHook, Carry.makeHook = nil, nil
Carry.lookHook, Carry.paintHook = nil, nil
Carry.bagHook = nil
local odd = {}
Carry.odd = odd
Carry.medHook = nil
local function hooked(what, fn, item, e, as)
    if fn == nil then return end
    local ok, err = pcall(fn, item, e)
    if not ok and not odd[e.t] then
        odd[e.t] = true
        HN.log(tostring(e.t) .. " could not be " .. what .. " as " .. (as or "food or drink") .. " (" .. tostring(err) .. ")")
    end
end

function Carry.read(item, depth)
    depth = depth or 1
    local e = { t = item:getFullType(), d = item:getDisplayName(), w = item:getActualWeight() }
    local c, cmax = item:getCondition(), item:getConditionMax()
    if cmax ~= nil and cmax > 0 and c < cmax then e.c = c end
    if instanceof(item, "DrainableComboItem") then e.u = item:getCurrentUses() end
    if string.find(e.t, "Key", 1, true) ~= nil and not instanceof(item, "InventoryContainer") and not instanceof(item, "HandWeapon") then
        local kid = item:getKeyId()
        if kid ~= nil and kid > 0 then e.kid = kid end
    end
    if instanceof(item, "Food") then
        e.a = item:getAge()
        e.h = item:getHungChange()
    end
    if instanceof(item, "HandWeapon") and not item:isRanged() and item:getMaxDamage() > 0 and not item:isBroken() then
        e.wd = item:getMaxDamage()
    end
    if instanceof(item, "HandWeapon") and item:isRanged() then
        e.g = true
        pcall(function()
            e.am = item:getCurrentAmmoCount()
            if item:haveChamber() and item:isRoundChambered() then e.ch = true end
            if item:isJammed() then e.jm = true end
            local mt = item:getMagazineType()
            if mt ~= nil and mt ~= "" then
                e.mt = tostring(mt)
                if item:isContainsClip() then e.cl = true end
            end
        end)
        pcall(function() e.at = item:getAmmoType():getItemKey() end)
    else
        pcall(function()
            if item:getMaxAmmo() > 0 then e.am = item:getCurrentAmmoCount() end
        end)
    end
    if item:isCanBandage() then
        e.bp = item:getBandagePower()
        if item:isAlcoholic() then e.al = true end
    end
    hooked("read", Carry.readHook, item, e)
    hooked("read", Carry.medHook, item, e, "something to treat a wound with")
    if instanceof(item, "InventoryContainer") then
        e.cap, e.wr = item:getCapacity(), item:getWeightReduction()
        e.wear = item:canBeEquipped() ~= nil
        if e.wear and Carry.lookHook ~= nil then HN.tryOnce("carry.look1", Carry.lookHook, item, e) end
        e.n = {}
        if depth < Carry.MAX_DEPTH then
            local list = item:getItemContainer():getItems()
            for i = 0, list:size() - 1 do
                e.n[#e.n + 1] = Carry.read(list:get(i), depth + 1)
            end
        end
    end
    return e
end

function Carry.make(e)
    local item = instanceItem(e.t)
    if item == nil then return nil end
    if e.c ~= nil then item:setCondition(e.c) end
    if e.u ~= nil then item:setCurrentUses(e.u) end
    if e.kid ~= nil then
        item:setKeyId(e.kid)
        if e.d ~= nil then item:setName(e.d) end
    end
    if e.a ~= nil then item:setAge(e.a) end
    if e.h ~= nil then item:setHungChange(e.h) end
    if e.am ~= nil then pcall(function() item:setCurrentAmmoCount(e.am) end) end
    if e.g then
        pcall(function()
            item:setRoundChambered(e.ch == true)
            item:setJammed(e.jm == true)
            item:setContainsClip(e.cl == true)
        end)
    end
    hooked("made", Carry.makeHook, item, e)
    if e.vi ~= nil and Carry.paintHook ~= nil then HN.tryOnce("carry.paint", Carry.paintHook, item, e) end
    if e.n ~= nil then
        local c = item:getItemContainer()
        for i = 1, #e.n do
            local inner = Carry.make(e.n[i])
            if inner ~= nil then c:AddItem(inner) end
        end
    end
    return item
end

local function inside(e)
    local w = e.fl or 0
    if e.n ~= nil then
        for i = 1, #e.n do w = w + (e.n[i].w or 0) + inside(e.n[i]) end
    end
    return w
end
Carry.inside = inside

function Carry.weight(e)
    if e.worn then
        local cut = 1
        if (e.wr or 0) > 0 then cut = 1 - e.wr / 100 end
        return (e.w or 0) * Carry.WORN + inside(e) * cut
    end
    return (e.w or 0) + inside(e)
end

function Carry.load(rec)
    local v = loads[rec.id]
    if v ~= nil then return v end
    v = 0
    local inv = rec.inv
    if inv ~= nil then
        for i = 1, #inv do v = v + Carry.weight(inv[i]) end
    end
    loads[rec.id] = v
    return v
end

function Carry.limit(rec)
    local lv = Skills.level(rec, "Strength") or 0
    local v = math.floor(Carry.BASE * (Carry.STRENGTH[lv] or 0.8))
    v = v - (Carry.NEED_COST[Needs.level(rec, "hunger")] or 0) - (Carry.NEED_COST[Needs.level(rec, "thirst")] or 0)
    if rec.trunk ~= nil then v = v + rec.trunk end
    if HN.Ill ~= nil then v = v - (HN.Ill.CARRY[HN.Ill.level(rec)] or 0) end
    if v < 0 then v = 0 end
    for i = 1, #Carry.BUILD do
        if Traits.has(rec, Carry.BUILD[i][1]) then
            v = math.floor(v * Carry.BUILD[i][2])
            break
        end
    end
    return v
end

Carry.HAND = 0.3
Carry.GEN = 40
function Carry.level(rec)
    local load = Carry.load(rec)
    if rec.gen ~= nil then load = load + (rec.gen.w or Carry.GEN) * Carry.HAND
    elseif load > 0 and HN.Fight ~= nil and HN.Fight.held ~= nil then
        local h = HN.Fight.held[rec.id]
        if h ~= nil and h.item ~= nil and h.e ~= nil and h.e.cap == nil then load = load - Carry.weight(h.e) * (1 - Carry.HAND) end
    end
    if load <= 0 then return 0 end
    local limit = Carry.limit(rec)
    if limit <= 0 then return 4 end
    local r, lv = load / limit, 0
    for i = 1, 4 do
        if r > Carry.HEAVY[i] then lv = i end
    end
    return lv
end

function Carry.fits(rec, e)
    if e.cap ~= nil and e.wear then return Carry.load(rec) + (e.w or 0) * Carry.WORN <= Carry.limit(rec) end
    return Carry.load(rec) + (e.w or 0) + inside(e) <= Carry.limit(rec)
end

Carry.wantHooks = {}
function Carry.wants(rec, st, item)
    for i = 1, #Carry.wantHooks do
        if Carry.wantHooks[i](rec, st, item) == true then return true end
    end
    return false
end

function Carry.bag(rec)
    local inv = rec.inv
    if inv == nil then return nil end
    for i = 1, #inv do
        if inv[i].worn then return inv[i] end
    end
    return nil
end

local function bagRoom(rec, bag, e)
    local cap = bag.cap or 0
    if Traits.has(rec, "base:organized") then cap = cap * 1.3 elseif Traits.has(rec, "base:disorganized") then cap = cap * 0.7 end
    return inside(bag) + (e.w or 0) + inside(e) <= cap
end

function Carry.put(rec, e)
    if rec.inv == nil then rec.inv = {} end
    local where = "pockets"
    local bag = Carry.bag(rec)
    if e.cap ~= nil and e.wear and bag == nil then
        e.worn = true
        where = "back"
        rec.inv[#rec.inv + 1] = e
    elseif bag ~= nil and e.cap == nil and bagRoom(rec, bag, e) then
        bag.n[#bag.n + 1] = e
        where = "bag"
    else
        rec.inv[#rec.inv + 1] = e
    end
    Carry.touch(rec)
    return where
end

function Carry.remove(rec, fullType)
    local inv = rec.inv
    if inv == nil then return nil end
    for i = 1, #inv do
        if inv[i].t == fullType then
            Carry.touch(rec)
            return table.remove(inv, i)
        end
    end
    local bag = Carry.bag(rec)
    if bag ~= nil then
        for i = 1, #bag.n do
            if bag.n[i].t == fullType then
                Carry.touch(rec)
                return table.remove(bag.n, i)
            end
        end
    end
    return nil
end

function Carry.best(rec, score)
    local inv = rec.inv
    if inv == nil then return nil end
    local best, bestS = nil, nil
    local function look(list)
        for i = 1, #list do
            local s = score(list[i])
            if s ~= nil and (bestS == nil or s > bestS) then best, bestS = list[i], s end
        end
    end
    look(inv)
    local bag = Carry.bag(rec)
    if bag ~= nil then look(bag.n) end
    return best, bestS
end

function Carry.drop(rec, e)
    local inv = rec.inv
    if inv == nil then return false end
    local function from(list)
        for i = 1, #list do
            if list[i] == e then
                table.remove(list, i)
                Carry.touch(rec)
                return true
            end
        end
        return false
    end
    if from(inv) then return true end
    local bag = Carry.bag(rec)
    return bag ~= nil and from(bag.n)
end

function Carry.count(rec, fullType)
    local n = 0
    local inv = rec.inv
    if inv == nil then return 0 end
    for i = 1, #inv do
        if inv[i].t == fullType then n = n + 1 end
        if inv[i].worn then
            for j = 1, #inv[i].n do
                if inv[i].n[j].t == fullType then n = n + 1 end
            end
        end
    end
    return n
end

local function tenths(v)
    local t = math.floor(v * 10 + 0.5)
    return math.floor(t / 10) .. "." .. HN.mod(t, 10)
end
Carry.tenths = tenths

function Carry.onFloor(wio)
    local sq = wio:getSquare()
    return sq ~= nil and sq:getWorldObjects():contains(wio) == true
end

function Carry.take(body, rec, st, wio)
    local item = wio:getItem()
    local sq = wio:getSquare()
    if item == nil or not Carry.onFloor(wio) then return nil, "it is gone" end
    local e = Carry.read(item)
    if not Carry.fits(rec, e) then return nil, "it is too much to carry" end
    sq:transmitRemoveItemFromSquare(wio)
    wio:removeFromWorld()
    wio:removeFromSquare()
    item:setWorldItem(nil)
    local where = e.cap ~= nil and e.wear and Carry.bagHook ~= nil and Carry.bagHook(body, rec, st, e) or Carry.put(rec, e)
    local how = "in their pockets"
    if where == "bag" then how = "in their bag" elseif where == "back" then how = "on their back" end
    HN.log(Store.fullName(rec) .. " picks up " .. tostring(e.d) .. " (" .. how .. "; carrying " ..
        tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
    Carry.mood(rec, st)
    if e.cap == nil then HN.tryOnce("carry.handful", Carry.handful, rec, st, sq, e.t, (e.w or 0) <= Carry.SMALL and 1000 or Carry.ARMFUL) end
    return e, where
end

Carry.SMALL, Carry.ARMFUL = 0.06, 4
function Carry.handful(rec, st, sq, t, most)
    local list, n = sq:getWorldObjects(), 0
    for i = list:size() - 1, 0, -1 do
        local wio = list:get(i)
        local item = wio:getItem()
        if n < most and item ~= nil and item:getFullType() == t and not Carry.claimed(wio, rec.id) then
            local e = Carry.read(item)
            if not Carry.wants(rec, st, item) or not Carry.fits(rec, e) then break end
            sq:transmitRemoveItemFromSquare(wio)
            wio:removeFromWorld()
            wio:removeFromSquare()
            item:setWorldItem(nil)
            Carry.put(rec, e)
            n = n + 1
        end
    end
    if n > 0 then HN.log(Store.fullName(rec) .. " picks up " .. n .. " more with it") end
    return n
end

function Carry.mood(rec, st)
    local lv = Carry.level(rec)
    local old = st.loadLv or 0
    if lv == old then return lv end
    st.loadLv = lv
    if lv > 0 then
        HN.log(Store.fullName(rec) .. " has a " .. Carry.HEAVY_EN[lv])
    else
        HN.log(Store.fullName(rec) .. " is no longer loaded down")
    end
    return lv
end

function Carry.onDeath(body, rec)
    body:clearItemsToSpawnAtDeath()
    local inv = rec.inv
    if inv == nil then return 0 end
    local n = 0
    for i = 1, #inv do
        local item = Carry.make(inv[i])
        if item ~= nil then
            body:addItemToSpawnAtDeath(item)
            n = n + 1
        end
    end
    return n
end

local function rounds(e)
    if e.g then
        return " (" .. (e.am or 0) .. " round(s) in it" .. (e.ch and ", one chambered" or "") .. (e.jm and ", jammed" or "") ..
            (e.mt ~= nil and (e.cl and ", magazine in" or ", no magazine in it") or "") .. ")"
    end
    if e.am ~= nil then return " (" .. e.am .. " round(s))" end
    return ""
end
function Carry.list(rec)
    local lines = { Store.fullName(rec) .. " carries " .. tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) ..
        " (Heavy Load level " .. Carry.level(rec) .. ")" }
    local inv = rec.inv
    if inv == nil or #inv == 0 then
        lines[#lines + 1] = "  nothing"
        return lines
    end
    for i = 1, #inv do
        local e = inv[i]
        local tag = e.worn and " (on their back)" or ""
        lines[#lines + 1] = "  " .. tostring(e.d) .. ", " .. tenths(e.w or 0) .. tag .. rounds(e)
        if e.n ~= nil then
            for j = 1, #e.n do
                lines[#lines + 1] = "    in it: " .. tostring(e.n[j].d) .. ", " .. tenths(e.n[j].w or 0) .. rounds(e.n[j])
            end
        end
    end
    return lines
end

function Carry.fetch(body, rec, st, wio)
    local sq = wio:getSquare()
    if wio:getItem() == nil or not Carry.onFloor(wio) then return false, "it is gone" end
    st.fetchLast = nil
    st.fetch = { wio = wio, x = sq:getX(), y = sq:getY(), z = sq:getZ(), name = wio:getItem():getDisplayName() }
    claims[wio] = rec.id
    Walk.go(body, rec, st, st.fetch.x, st.fetch.y, st.fetch.z, nil, nil, "fetch")
    HN.dlog(Store.fullName(rec) .. " goes to pick up " .. tostring(st.fetch.name))
    return true
end

local function endFetch(st, ok, why)
    if st.fetch ~= nil then claims[st.fetch.wio] = nil end
    st.fetch = nil
    st.fetchLast = { ok = ok, why = why, at = HN.now() }
end

function Carry.step(body, rec, st, now)
    local f = st.fetch
    if f == nil then return end
    if st.fleeing or st.down ~= nil or st.away ~= nil or st.foe ~= nil then
        endFetch(st, false, "a fright came first")
        return
    end
    if not Carry.onFloor(f.wio) then
        endFetch(st, false, "it is gone")
        return
    end
    local near = math.floor(body:getZ()) == f.z and
        HN.dist2(body:getX(), body:getY(), f.x + 0.5, f.y + 0.5) <= Carry.ARRIVE * Carry.ARRIVE
    if not near then
        if rec.goalX == nil then
            endFetch(st, false, "they could not get to it")
        end
        return
    end
    if f.at == nil then
        f.at = now
        body:faceLocationF(f.x + 0.5, f.y + 0.5)
        return
    end
    if now - f.at < Carry.TAKE_MS then return end
    local e, why = Carry.take(body, rec, st, f.wio)
    endFetch(st, e ~= nil, why)
    if e ~= nil then Carry.look(body, rec, st, now, true, "more") end
end

local ring = nil
local function squaresRound()
    if ring ~= nil then return ring end
    ring = {}
    local r = Carry.LOOK_R
    for dx = -r, r do
        for dy = -r, r do
            if dx * dx + dy * dy <= r * r then ring[#ring + 1] = { dx, dy, dx * dx + dy * dy } end
        end
    end
    table.sort(ring, function(a, b) return a[3] < b[3] end)
    return ring
end
Carry.squaresRound = squaresRound

function Carry.claimed(wio, id)
    local c = claims[wio]
    return c ~= nil and c ~= id
end

function Carry.mayPass(rec, st, now)
    local g = st.goal
    if st.meal ~= nil or st.ord ~= nil or st.sign ~= nil or st.dress ~= nil or st.climbing ~= nil or st.quiet or rec.ride ~= nil or rec.held ~= nil then return false end
    if st.foe ~= nil or st.away ~= nil or st.swinging then return false end
    if g ~= nil and (g.useAt ~= nil or g.lying ~= nil or g.till ~= nil or g.stage == "pack" or g.stage == "work" or g.name == "held" or g.name == "sleep") then return false end
    local l = st.fetchLast
    return l == nil or l.ok == true or now - l.at >= Carry.PASS_AGAIN
end

function Carry.look(body, rec, st, now, free, passing)
    if not free or st.fetch ~= nil then return nil end
    if passing ~= "more" and st.scanAt ~= nil and now < st.scanAt then return nil end
    st.scanAt = now + (passing and Carry.PASS_MS or Carry.LOOK_MS)
    local list = squaresRound()
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    if st.scanX ~= bx or st.scanY ~= by or st.scanZ ~= bz then
        st.scanX, st.scanY, st.scanZ, st.scanK = bx, by, bz, 0
    end
    local cell = getCell()
    local k = passing and 0 or st.scanK or 0
    for _ = 1, passing == "more" and #list or passing and Carry.PASS_SQ or Carry.LOOK_SQ do
        k = k + 1
        if k > #list then k = 1 end
        local o = list[k]
        local sq = cell:getGridSquare(bx + o[1], by + o[2], bz)
        if sq ~= nil then
            local things = sq:getWorldObjects()
            local n = things:size()
            for i = 0, n - 1 do
                local wio = things:get(i)
                local item = wio:getItem()
                if item ~= nil and (passing ~= true or instanceof(item, "HandWeapon") or instanceof(item, "InventoryContainer")) and not Carry.claimed(wio, rec.id) and Carry.wants(rec, st, item) and Carry.fits(rec, Carry.read(item))
                    and tostring(LosUtil.lineClear(cell, bx, by, bz, bx + o[1], by + o[2], bz, false)) ~= "Blocked" then
                    st.scanK = k
                    if Carry.fetch(body, rec, st, wio) then
                        HN.log(Store.fullName(rec) .. " sees " .. tostring(item:getDisplayName()) .. " and goes to pick it up")
                        return wio
                    end
                end
            end
        end
    end
    st.scanK = k
    return nil
end

local plainDrain = Breath.drain
Breath.drain = function(rec, kind)
    return plainDrain(rec, kind) * (Carry.BREATH[Carry.level(rec)] or 1)
end

return Carry
