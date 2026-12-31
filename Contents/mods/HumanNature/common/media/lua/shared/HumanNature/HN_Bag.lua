local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Grey = require "HumanNature/HN_Grey"
local Dice = require "HumanNature/HN_Dice"

local Bag = {}
HN.Bag = Bag

Bag.MIN = 3
Bag.BETTER = 2
Bag.GREY = 1
Bag.FINE = 12
Bag.BEST = 20
Bag.RARE = { 0.08, 0.35, 180 }
Bag.TOP = 0.25
Bag.PLAIN = { "Base.Bag_Schoolbag", "Base.Bag_Schoolbag_Travel", "Base.Bag_Satchel" }
Bag.MOVE_MS = 250

function Bag.worth(e)
    if e == nil or e.cap == nil or not e.wear then return 0 end
    return e.cap * (e.wr or 0) / 100 - (e.w or 0) * Carry.WORN
end

function Bag.wants(rec, st, e)
    local v = Bag.worth(e)
    if v < Bag.MIN then return false end
    local cur = Carry.bag(rec)
    if cur == nil then return true end
    return Grey.over(rec, st, "bag.better", v - Bag.worth(cur) - Bag.BETTER, Bag.GREY, HN.now())
end

function Bag.wantsItem(rec, st, item)
    if not instanceof(item, "InventoryContainer") or item:canBeEquipped() == nil then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    if def ~= nil and def:isUserDefined() then return false end
    return Bag.wants(rec, st, { cap = item:getCapacity(), wr = item:getWeightReduction(), w = item:getActualWeight(), wear = true })
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Bag.wantsItem(rec, st, item) end

function Bag.moveMs(rec)
    local n = rec.inv ~= nil and #rec.inv or 0
    local cur = Carry.bag(rec)
    if cur ~= nil then n = n + #cur.n end
    return math.min(n * Bag.MOVE_MS, 6000)
end

function Bag.don(rec, st, e)
    local left = {}
    local old, found, loose = Carry.bag(rec), e.n or {}, {}
    if rec.inv == nil then rec.inv = {} end
    e.n, e.worn = {}, nil
    for i = #rec.inv, 1, -1 do
        local x = rec.inv[i]
        if x == old or x.cap == nil then table.remove(rec.inv, i) end
        if x ~= old and x.cap == nil then loose[#loose + 1] = x end
    end
    if old ~= nil then
        for i = 1, #old.n do loose[#loose + 1] = old.n[i] end
        old.n, old.worn = {}, nil
        left[1] = old
    end
    Carry.put(rec, e)
    table.sort(loose, function(a, b) return (a.w or 0) + Carry.inside(a) > (b.w or 0) + Carry.inside(b) end)
    for i = 1, #loose do Carry.put(rec, loose[i]) end
    for i = 1, #found do
        local x = found[i]
        local item = Carry.make(x)
        if item ~= nil and x.cap == nil and Carry.wants(rec, st, item) and Carry.fits(rec, x) then Carry.put(rec, x) else left[#left + 1] = x end
    end
    Carry.touch(rec)
    return left
end

function Bag.leave(body, left)
    local sq = body:getCurrentSquare()
    if sq == nil then return 0 end
    local n = 0
    for i = 1, #left do
        local item = Carry.make(left[i])
        if item ~= nil then
            local there = sq:AddWorldInventoryItem(item, 0.2 + 0.15 * HN.mod(i, 5), 0.2 + 0.12 * HN.mod(i, 6), 0)
            if Bag.track ~= nil and there ~= nil then Bag.track[#Bag.track + 1] = there:getWorldItem() end
            n = n + 1
        end
    end
    return n
end

Carry.bagHook = function(body, rec, st, e)
    if not Bag.wants(rec, st, e) then return nil end
    local old = Carry.bag(rec)
    local left = Bag.don(rec, st, e)
    HN.tryOnce("bag.leave", Bag.leave, body, left)
    HN.log(Store.fullName(rec) .. " puts on the " .. tostring(e.d) .. (old ~= nil and " and leaves the " .. tostring(old.d) or "") ..
        " (" .. #e.n .. " thing(s) in it; carrying " .. Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
    return "back"
end

local kinds = {}
function Bag.kind(t)
    if t == nil then return false end
    local k = kinds[t]
    if k ~= nil then return k end
    k = false
    local item = instanceItem(t)
    if item ~= nil and instanceof(item, "InventoryContainer") and item:canBeEquipped() ~= nil then
        local e = { t = t, cap = item:getCapacity(), wr = item:getWeightReduction(), w = item:getActualWeight(), wear = true }
        if Bag.worth(e) >= Bag.MIN then k = e end
    end
    kinds[t] = k
    return k
end

local function to255(f) return HN.round(f * 255) end
function Bag.look(v)
    if v == nil then return nil end
    local l = { x = v:getTextureChoice(), b = v:getBaseTexture() }
    local c = v:getTint()
    if c ~= nil then l.r, l.g, l.l = to255(c:getRedFloat()), to255(c:getGreenFloat()), to255(c:getBlueFloat()) end
    return l
end
local function unit(i) return math.min(0.996, math.max(0.004, i / 255)) end
function Bag.paint(v, l)
    if v == nil or l == nil then return end
    if l.x ~= nil then v:setTextureChoice(l.x) end
    if l.b ~= nil then v:setBaseTexture(l.b) end
    if l.r ~= nil then v:setTint(ImmutableColor.new(unit(l.r), unit(l.g), unit(l.l), 1)) end
end
Carry.lookHook = function(item, e) e.vi = Bag.look(item:getVisual()) end
Carry.paintHook = function(item, e) Bag.paint(item:getVisual(), e.vi) end

local function pictures(body)
    local out, iv = {}, body:getItemVisuals()
    for i = 0, (iv ~= nil and iv:size() or 0) - 1 do
        local v = iv:get(i)
        if v ~= nil and Bag.kind(v:getItemType()) then out[#out + 1] = v end
    end
    return out, iv
end
Bag.pictures = pictures

function Bag.show(body, e)
    local old, iv = pictures(body)
    for i = 1, #old do iv:remove(old[i]) end
    if e ~= nil then
        local item = instanceItem(e.t)
        local v = item ~= nil and item:getVisual() or nil
        if v ~= nil then
            Bag.paint(v, e.vi)
            iv:add(v)
        end
    end
    if e ~= nil or #old > 0 then body:resetModelNextFrame() end
    return true
end

function Bag.first(rec, t)
    local v = Bag.worth(Bag.kind(t) or nil)
    if v < Bag.FINE then return t end
    local R = Bag.RARE
    local days = HN.Outfit ~= nil and HN.Outfit.days() or 0
    local p = R[1] + (R[2] - R[1]) * math.min(1, math.max(0, days / R[3]))
    if v >= Bag.BEST then p = p * Bag.TOP end
    if Dice.for01(rec, "bag.fine", 1) < p then return t end
    local plain = Bag.PLAIN[math.min(#Bag.PLAIN, 1 + math.floor(Dice.for01(rec, "bag.plain", 1) * #Bag.PLAIN))]
    return Bag.kind(plain) and plain or t
end

function Bag.claim(body, rec)
    if rec.bg ~= nil then return end
    rec.bg = 1
    if Carry.bag(rec) ~= nil then return end
    local v = pictures(body)[1]
    if v == nil then return end
    local t = v:getItemType()
    local own = Bag.first(rec, t)
    local item = instanceItem(own)
    local e = Carry.read(item)
    e.n, e.vi = {}, Bag.look(own == t and v or item:getVisual())
    Carry.put(rec, e)
    HN.dlog(Store.fullName(rec) .. " has a " .. tostring(e.d) .. " to begin with")
end

function Bag.sync(body, rec, st)
    local ver = Carry.version(rec)
    if st.bagBody == body and st.bagVer == ver then return end
    if st.bagBody ~= body then
        HN.tryOnce("bag.claim", Bag.claim, body, rec)
        st.bagShown = nil
    end
    local e = Carry.bag(rec)
    if st.bagBody ~= body or st.bagShown ~= e then HN.tryOnce("bag.show", Bag.show, body, e) end
    st.bagBody, st.bagVer, st.bagShown = body, Carry.version(rec), e
end

function Bag.hide(body) Bag.show(body, nil) end

return Bag
