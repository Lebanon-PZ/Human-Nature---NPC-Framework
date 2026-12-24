-- HN_Bag.lua (v0.2.98, living-plan.md L4): the bag on their back.
--
-- Joe (2026-12-23): "finding a backpack, or a better weapon, etc", and "there should be a
-- bag heirarchy". HN_Carry could wear a bag since v0.2.4, but nobody went for one, the
-- first one was kept for good, and it could not be seen.
--
-- The hierarchy (Bag.worth): what a bag really does for you, by the game's own numbers.
-- It holds so much (Capacity) and takes so much off the weight of it (WeightReduction),
-- and weighs something itself (0.3 of it while worn): capacity x reduction - its own
-- weight. That puts them in this order (42.23): big frame pack 25, military and survivor
-- pack 23, big hiking bag 17, hiking bag 15, duffel and golf bag 11, school bag 10,
-- satchel 7.5, sheet sling 5. A mod's bags fall into place by their own numbers. Under
-- Bag.MIN it is no bag to them (a fanny pack, a holster, an ammo strap).
--
-- What they do:
--  * They pick up a bag they see when they have none, or one clearly better than theirs
--    (Bag.BETTER more, the line blurred, HN_Grey). Stocking up (HN_Stock), a bag is one of
--    the things to be short of, and one in a cupboard is taken first: the rest fits better.
--  * Putting it on (Bag.don): everything from the old bag and what is loose goes into it, as
--    much as it holds; of what was in the new one they keep what they want of any thing
--    lying about (Carry.wants), and the rest and the old bag are left on the floor.
--  * One bag at a time. (The game lets a player wear a satchel and a pack together.)
--  * Never out of a building a player made.
--
-- Seen (Bag.show): the bag is added to what the body is dressed in, as the game's own item
-- looks, with the colour it had when it was found. What you see is what they have: some of
-- the game's outfits come with a bag, and until now that was only a picture. Whoever is
-- first dressed with one has it for real, empty (Bag.claim); a picture of a bag they do not
-- have is taken off.
--
-- The game's calls (javap, 42.23): InventoryContainer.canBeEquipped / getCapacity /
-- getWeightReduction; InventoryItem.getVisual() (an ItemVisual: getItemType,
-- get/setTextureChoice, get/setBaseTexture, getTint, setTint); IsoZombie.getItemVisuals()
-- (a list: size, get, add, remove), then resetModelNextFrame. A dying zombie body turns
-- what it is dressed in into things on its corpse (WornItems.setFromItemVisuals), so the
-- picture is taken off first: the real bag with all that is in it is on their list.
--
-- Call rate: Bag.sync rides the "carry.step" job, once a game second per survivor: two
-- compares unless what they carry has changed, then a look for the worn bag; the body is
-- only touched when that is another bag than the one shown.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Grey = require "HumanNature/HN_Grey"

local Bag = {}
HN.Bag = Bag

Bag.MIN = 3       -- worth less than this: not a bag to go for or to wear
Bag.BETTER = 2    -- a new one must be worth this much more than theirs
Bag.GREY = 1      -- how far that line is blurred
Bag.MOVE_MS = 250 -- packing over: this long for each thing, 6 s at most (game time)

---------------------------------------------------------------------------
-- The hierarchy
---------------------------------------------------------------------------

-- What a bag is worth: the kilos it takes off when full, less its own.
function Bag.worth(e)
    if e == nil or e.cap == nil or not e.wear then return 0 end
    return e.cap * (e.wr or 0) / 100 - (e.w or 0) * Carry.WORN
end

-- Would they put this one on? (e: an entry, or just { cap, wr, w, wear })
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
    if def ~= nil and def:isUserDefined() then return false end -- (a player's own house: theirs)
    return Bag.wants(rec, st, { cap = item:getCapacity(), wr = item:getWeightReduction(), w = item:getActualWeight(), wear = true })
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Bag.wantsItem(rec, st, item) end

---------------------------------------------------------------------------
-- Putting it on
---------------------------------------------------------------------------

-- How long packing over takes.
function Bag.moveMs(rec)
    local n = rec.inv ~= nil and #rec.inv or 0
    local cur = Carry.bag(rec)
    if cur ~= nil then n = n + #cur.n end
    return math.min(n * Bag.MOVE_MS, 6000)
end

-- e goes on their back (see the header). Returns the entries left over: the old bag, and
-- what was in the new one that they do not want.
function Bag.don(rec, st, e)
    local left = {}
    local old, found, loose = Carry.bag(rec), e.n or {}, {}
    if rec.inv == nil then rec.inv = {} end
    e.n, e.worn = {}, nil
    -- all they have, taken out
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
    Carry.put(rec, e) -- (nothing on their back now: on it goes)
    -- and in again, the heaviest first: that is where a bag helps most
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

-- On the floor where they stand. (Bag.track: a test's list of what was left, to clear up.)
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

-- HN_Carry and HN_Pack hand every bag they take here. Returns "back", or nil when it is
-- not one to put on (then it is carried like any other thing).
Carry.bagHook = function(body, rec, st, e)
    if not Bag.wants(rec, st, e) then return nil end
    local old = Carry.bag(rec)
    local left = Bag.don(rec, st, e)
    HN.tryOnce("bag.leave", Bag.leave, body, left)
    HN.log(Store.fullName(rec) .. " puts on the " .. tostring(e.d) .. (old ~= nil and " and leaves the " .. tostring(old.d) or "") ..
        " (" .. #e.n .. " thing(s) in it; carrying " .. Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) .. ")")
    return "back"
end

---------------------------------------------------------------------------
-- Seen
---------------------------------------------------------------------------

-- Is this type of thing a bag to us? Its entry (read once a session), or false.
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

-- The looks of one: which of its textures, and its colour (whole numbers, saved).
local function to255(f) return HN.round(f * 255) end
function Bag.look(v)
    if v == nil then return nil end
    local l = { x = v:getTextureChoice(), b = v:getBaseTexture() }
    local c = v:getTint()
    if c ~= nil then l.r, l.g, l.l = to255(c:getRedFloat()), to255(c:getGreenFloat()), to255(c:getBlueFloat()) end
    return l
end
-- (strictly between 0 and 1, so that Kahlua picks the constructor with floats: HN_Look)
local function unit(i) return math.min(0.996, math.max(0.004, i / 255)) end
function Bag.paint(v, l)
    if v == nil or l == nil then return end
    if l.x ~= nil then v:setTextureChoice(l.x) end
    if l.b ~= nil then v:setBaseTexture(l.b) end
    if l.r ~= nil then v:setTint(ImmutableColor.new(unit(l.r), unit(l.g), unit(l.l), 1)) end
end
Carry.lookHook = function(item, e) e.vi = Bag.look(item:getVisual()) end
Carry.paintHook = function(item, e) Bag.paint(item:getVisual(), e.vi) end

-- The pictures of bags on this body.
local function pictures(body)
    local out, iv = {}, body:getItemVisuals()
    for i = 0, (iv ~= nil and iv:size() or 0) - 1 do
        local v = iv:get(i)
        if v ~= nil and Bag.kind(v:getItemType()) then out[#out + 1] = v end
    end
    return out, iv
end
Bag.pictures = pictures

-- The bag they wear, and no other, is on the body.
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

-- First dressed, in an outfit with a bag: it is theirs, empty.
function Bag.claim(body, rec)
    if rec.bg ~= nil then return end
    rec.bg = 1
    if Carry.bag(rec) ~= nil then return end
    local v = pictures(body)[1]
    if v == nil then return end
    local e = Carry.read(instanceItem(v:getItemType()))
    e.n, e.vi = {}, Bag.look(v)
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

-- They die: see the header.
function Bag.hide(body) Bag.show(body, nil) end

return Bag
