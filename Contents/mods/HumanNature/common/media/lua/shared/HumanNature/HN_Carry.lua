-- Human Nature: pockets and bags (v0.2.4, combat-plan.md stage 3).
--
-- Joe (2026-12-20): nobody starts armed, survivors pick up what they find, and
-- "build pockets and bags first". This is the carrying itself: what a survivor has on
-- them, how much they can carry, picking a thing up, and what is on their body when
-- they die. What they CHOOSE to pick up comes with the stages that need it (bandages,
-- weapons, scavenging): Carry.wantHooks is where each adds its own test (v0.2.10).
--
-- Where it lives: on the survivor's saved record (rec.inv), like health. The body is
-- thrown away when you leave and built again when you come back, and far away there
-- is no body at all, so things kept in the body's own inventory would be lost. Each
-- thing is one small entry; the real item is made again from it only when the game
-- needs one (on the floor, on their corpse, later in their hand).
--   entry = { t = full type ("Base.Hammer"), d = name on screen, w = weight,
--             c = condition (only when worn down), u = uses left (things that run out),
--             a = age and h = hunger it still fills (food),
--             (v0.2.92) food, cans, bottles and what is in them, openers: see HN_Pack,
--             bp = bandage power and al = soaked in alcohol (things to bandage with),
--             wd = top damage (a melee weapon),
--             cap, wr = capacity and weight reduction (a bag), n = { entries in it },
--             worn = true (the bag on their back) }
-- Not kept (the item comes back as new in this way): anything another mod wrote on the
-- item.
--
-- The game's rules for a player, read from the 42.23 jar:
--  * How much they can carry (BodyDamage.UpdateStrength, IsoGameCharacter.getWeightMod):
--    8 x the Strength share (Strength 0: 0.8, 1: 0.9, 2: 1.07, 3: 1.24, 4: 1.41,
--    5: 1.58, 6: 1.75, 7: 1.92, 8: 2.09, 9: 2.26, 10: 2.5), rounded down; less 1 when
--    Hungry or Thirsty (level 2) and 2 from level 3; then x 1.5 Strong, 1.25 Stout,
--    0.9 Feeble, 0.75 Weak, rounded down. (The game also takes off for being sick,
--    bleeding and injured, by moodles survivors don't have yet: Carry.limit is the
--    one place for them.)
--  * What they carry weighs (ItemContainer.getCapacityWeight, IsoGameCharacter
--    .getInventoryWeight): each loose thing its weight, a bag with all that is in
--    it. A bag that is worn (InventoryContainer.getEquippedWeight): 0.3 x the bag
--    (defines.lua EquippedOrWornEncumbranceMultiplier) + what is in it x (1 - its
--    weight reduction / 100).
--  * A bag holds its capacity in weight (InventoryContainer.getCapacity; x 1.3
--    Organized, x 0.7 Disorganized: ItemContainer.getEffectiveCapacity).
--  * Heavy Load (MoodleStat.HEAVY_LOAD): the moodle's four levels start when the load
--    is over 1, 1.25, 1.5 and 1.75 times what they can carry. It makes running cost
--    more breath: x 1.5, 1.9, 2.3, 2.8 (the numbers HN_Breath left out until now).
--  * Picking a thing up off the floor (ISGrabItemAction): it leaves the square
--    (transmitRemoveItemFromSquare, removeFromWorld, removeFromSquare, setWorldItem
--    (nil)), after standing by it about a second.
--  * A dying zombie body drops what was handed to it with addItemToSpawnAtDeath
--    (IsoZombie): Carry.onDeath hands it everything they carry, so their corpse has
--    exactly that. (Putting things in the body's own inventory would not do:
--    IsoZombie.DoZombieInventory empties it at death, before the clothes go in.)
--
-- Baseline (one ordinary careful person; each a function, for traits later):
--  * They never take a thing that would put them over what they can carry
--    (Carry.fits). A player may load up past that and suffer; that choice comes later.
--  * A thing goes in the bag on their back if it fits there, else in their pockets.
--  * The first bag they pick up that can be worn goes on their back. (v0.2.98: and a
--    better one takes its place, HN_Bag.)
--
-- An errand (Carry.fetch): walk to a thing on the floor, stand by it Carry.TAKE_MS,
-- take it. A fright drops the errand. Today only the Carry test gives one.
--
-- (v0.2.10, combat-plan.md stage 7) Looking for things. Joe (2026-12-20): "only what
-- they find", and knowledge from sight. A survivor with nothing else to do looks over
-- the floor around them for things they want (Carry.wantHooks: a weapon, HN_Fight; a
-- bandage, HN_Treat) and goes to pick one up.
--  * Where: squares within Carry.LOOK_R tiles on their floor, nearest first, a few
--    (Carry.LOOK_SQ) each look, so a full look round takes a few looks.
--  * Sight: a thing counts only if the game's own line check from where they stand to
--    its square is clear (asked once, for a square that holds a wanted thing).
--  * One person per thing: the one who goes for it claims it until the errand ends.
--  Not yet: things in cupboards, on tables too high to see, or dropped where they
--  can't walk.
--
-- Call rate: nothing on a timer but Carry.step, the "carry.step" job, once a game
-- second per survivor with a body: one compare unless they are on an errand, then 3
-- body reads, and the pick-up itself once (about 6 game calls). Carry.load is plain
-- math over what they carry and is kept until it changes (Carry.touch).
-- (v0.2.10) Carry.look rides the same job, for a survivor with nothing else to do, at
-- most every Carry.LOOK_MS: Carry.LOOK_SQ squares a look, 2 game calls a square (the
-- square, its list of things), and for the rare square with things on it one call per
-- thing and one line check. Walking, running, asleep or busy: one compare.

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
Carry.NEED_COST = { [0] = 0, 0, 1, 2, 2 }   -- off the limit, by Hungry and by Thirst level
Carry.BUILD = { { "base:strong", 1.5 }, { "base:stout", 1.25 }, { "base:feeble", 0.9 }, { "base:weak", 0.75 } }
Carry.WORN = 0.3                            -- a worn bag weighs this share of itself
Carry.HEAVY = { 1, 1.25, 1.5, 1.75 }        -- Heavy Load levels: the load over this x the limit
Carry.BREATH = { [0] = 1, 1.5, 1.9, 2.3, 2.8 }
Carry.HEAVY_EN = { "Heavy Load", "Very Heavy Load", "Extremely Heavy Load", "Terribly Heavy Load" }
Carry.TAKE_MS = 1000                        -- standing by a thing before it is taken (game time)
Carry.ARRIVE = 1.3                          -- tiles from a thing that count as beside it
Carry.MAX_DEPTH = 3                         -- bags in bags, read this deep
Carry.LOOK_MS = 2000                        -- a look for things on the floor, this often (game time)
Carry.LOOK_R = 6                            -- tiles
Carry.LOOK_SQ = 30                          -- squares a look

local loads = {} -- record id -> the load, until it changes

local vers = {}  -- record id -> a number that goes up each time what they carry changes
local claims = {} -- (v0.2.10) world item -> record id of the one who is going for it
Carry.claims = claims

-- Something they carry changed: the load is worked out again when next asked.
function Carry.touch(rec)
    loads[rec.id] = nil
    vers[rec.id] = (vers[rec.id] or 0) + 1
end
function Carry.forget(id) loads[id] = nil; vers[id] = nil end
-- (v0.2.10) Has what they carry changed since? (a number to compare; HN_Fight uses it
-- to know when to look again at what is in their hand)
function Carry.version(rec) return vers[rec.id] or 0 end

---------------------------------------------------------------------------
-- Entries and real items
---------------------------------------------------------------------------

-- (v0.2.92) What HN_Pack adds to an entry and puts back on the item. One odd item (from
-- a mod, most likely) must not switch this off for all the others: it is said once, by
-- its name, and that item is only a thing with a weight.
Carry.readHook, Carry.makeHook = nil, nil -- fn(item, e): set by HN_Pack
Carry.lookHook, Carry.paintHook = nil, nil -- (v0.2.98) fn(item, e): a bag's colour, set by HN_Bag
Carry.bagHook = nil -- (v0.2.98) fn(body, rec, st, e) -> "back" when they put it on, set by HN_Bag
local odd = {}
Carry.odd = odd -- type -> true: could not be read or made as food or drink (the Pack test asks)
Carry.medHook = nil -- (v0.2.101) fn(item, e): what HN_Treat asks of a thing
local function hooked(what, fn, item, e, as)
    if fn == nil then return end
    local ok, err = pcall(fn, item, e)
    if not ok and not odd[e.t] then
        odd[e.t] = true
        HN.log(tostring(e.t) .. " could not be " .. what .. " as " .. (as or "food or drink") .. " (" .. tostring(err) .. ")")
    end
end

-- A real item, read into an entry. A bag is read with what is in it.
function Carry.read(item, depth)
    depth = depth or 1
    local e = { t = item:getFullType(), d = item:getDisplayName(), w = item:getActualWeight() }
    local c, cmax = item:getCondition(), item:getConditionMax()
    if cmax ~= nil and cmax > 0 and c < cmax then e.c = c end
    if instanceof(item, "DrainableComboItem") then e.u = item:getCurrentUses() end
    if instanceof(item, "Food") then
        e.a = item:getAge()
        e.h = item:getHungChange()
    end
    -- (v0.2.10) a melee weapon: its top damage, to tell which of two is the better
    if instanceof(item, "HandWeapon") and not item:isRanged() and item:getMaxDamage() > 0 and not item:isBroken() then
        e.wd = item:getMaxDamage()
    end
    -- (v0.2.70, combat-plan.md piece 15) a gun: the rounds in it, a round chambered, a
    -- jam, a magazine in it. A magazine: the rounds in it. Kept, so they are saved.
    if instanceof(item, "HandWeapon") and item:isRanged() then
        e.g = true
        pcall(function()
            e.am = item:getCurrentAmmoCount()
            if item:haveChamber() and item:isRoundChambered() then e.ch = true end
            if item:isJammed() then e.jm = true end
            local mt = item:getMagazineType()
            if mt ~= nil and mt ~= "" then
                e.mt = tostring(mt) -- (the magazine it takes, so they know one when they see it)
                if item:isContainsClip() then e.cl = true end
            end
        end)
        pcall(function() e.at = item:getAmmoType():getItemKey() end) -- (the round it takes)
    else
        pcall(function()
            if item:getMaxAmmo() > 0 then e.am = item:getCurrentAmmoCount() end
        end)
    end
    -- (v0.2.9) something to bandage with: its power, and whether it is soaked in alcohol
    if item:isCanBandage() then
        e.bp = item:getBandagePower()
        if item:isAlcoholic() then e.al = true end
    end
    hooked("read", Carry.readHook, item, e) -- (v0.2.92: food and drink, HN_Pack)
    hooked("read", Carry.medHook, item, e, "something to treat a wound with") -- (v0.2.101, HN_Treat)
    if instanceof(item, "InventoryContainer") then
        e.cap, e.wr = item:getCapacity(), item:getWeightReduction()
        e.wear = item:canBeEquipped() ~= nil
        if e.wear and Carry.lookHook ~= nil then HN.tryOnce("carry.look1", Carry.lookHook, item, e) end -- (v0.2.98: its colour)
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

-- The real item again, from an entry. nil if the game no longer has that type.
function Carry.make(e)
    local item = instanceItem(e.t)
    if item == nil then return nil end
    if e.c ~= nil then item:setCondition(e.c) end
    if e.u ~= nil then item:setCurrentUses(e.u) end
    if e.a ~= nil then item:setAge(e.a) end
    if e.h ~= nil then item:setHungChange(e.h) end
    -- (v0.2.70) a gun's or a magazine's rounds, chamber, jam and magazine
    if e.am ~= nil then pcall(function() item:setCurrentAmmoCount(e.am) end) end
    if e.g then
        pcall(function()
            item:setRoundChambered(e.ch == true)
            item:setJammed(e.jm == true)
            item:setContainsClip(e.cl == true)
        end)
    end
    hooked("made", Carry.makeHook, item, e)
    if e.vi ~= nil and Carry.paintHook ~= nil then HN.tryOnce("carry.paint", Carry.paintHook, item, e) end -- (v0.2.98)
    if e.n ~= nil then
        local c = item:getItemContainer()
        for i = 1, #e.n do
            local inner = Carry.make(e.n[i])
            if inner ~= nil then c:AddItem(inner) end
        end
    end
    return item
end

-- What is in a bag weighs, in full. (v0.2.92) So does what is in a bottle: a kilo a litre.
local function inside(e)
    local w = e.fl or 0
    if e.n ~= nil then
        for i = 1, #e.n do w = w + (e.n[i].w or 0) + inside(e.n[i]) end
    end
    return w
end
Carry.inside = inside

-- What one entry adds to their load.
function Carry.weight(e)
    if e.worn then
        local cut = 1
        if (e.wr or 0) > 0 then cut = 1 - e.wr / 100 end
        return (e.w or 0) * Carry.WORN + inside(e) * cut
    end
    return (e.w or 0) + inside(e)
end

---------------------------------------------------------------------------
-- How much
---------------------------------------------------------------------------

-- Everything they carry, as the game weighs it. Plain math, kept until it changes.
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

-- How much they can carry (see the header). The one hook for every trait, need and
-- wound that changes it.
function Carry.limit(rec)
    local lv = Skills.level(rec, "Strength") or 0
    local v = math.floor(Carry.BASE * (Carry.STRENGTH[lv] or 0.8))
    v = v - (Carry.NEED_COST[Needs.level(rec, "hunger")] or 0) - (Carry.NEED_COST[Needs.level(rec, "thirst")] or 0)
    if HN.Ill ~= nil then v = v - (HN.Ill.CARRY[HN.Ill.level(rec)] or 0) end -- (v0.2.102)
    if v < 0 then v = 0 end
    for i = 1, #Carry.BUILD do
        if Traits.has(rec, Carry.BUILD[i][1]) then
            v = math.floor(v * Carry.BUILD[i][2])
            break
        end
    end
    return v
end

-- The Heavy Load moodle, 0 to 4.
function Carry.level(rec)
    local load = Carry.load(rec)
    if load <= 0 then return 0 end
    local limit = Carry.limit(rec)
    if limit <= 0 then return 4 end
    local r, lv = load / limit, 0
    for i = 1, 4 do
        if r > Carry.HEAVY[i] then lv = i end
    end
    return lv
end

-- Would this thing still be within what they can carry? The baseline: a careful
-- person takes nothing that puts them over. The hook for traits.
function Carry.fits(rec, e)
    -- (v0.2.98) a bag to wear weighs a third of itself and makes the rest lighter; what is in
    -- it is gone through as they put it on (HN_Bag)
    if e.cap ~= nil and e.wear then return Carry.load(rec) + (e.w or 0) * Carry.WORN <= Carry.limit(rec) end
    return Carry.load(rec) + (e.w or 0) + inside(e) <= Carry.limit(rec)
end

-- Do they want this thing? Each stage that needs things adds its own test here:
-- Carry.wantHooks[#Carry.wantHooks + 1] = fn(rec, st, item) -> true (HN_Fight: a
-- weapon; HN_Treat: a bandage). Add-ons can add theirs the same way.
Carry.wantHooks = {}
function Carry.wants(rec, st, item)
    for i = 1, #Carry.wantHooks do
        if Carry.wantHooks[i](rec, st, item) == true then return true end
    end
    return false
end

-- The bag on their back, or nil.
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

-- Put an entry on them: in the worn bag if it fits there, else loose. A bag that can
-- be worn goes on their back if nothing is there. Returns "bag", "back" or "pockets".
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

-- Take the first entry of a type off them (pockets first, then the worn bag).
-- Returns the entry, or nil.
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

-- (v0.2.9) The first entry that passes a test (pockets first, then the worn bag), or
-- the best one when score(e) gives a number (highest wins, nil = not this one).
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

-- Take this very entry off them. Returns true when it was there.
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

-- How many of a type they carry (pockets and the worn bag).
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

---------------------------------------------------------------------------
-- Taking and leaving
---------------------------------------------------------------------------

-- A whole number of tenths as "1.5" (string.format("%.1f") throws in Kahlua).
local function tenths(v)
    local t = math.floor(v * 10 + 0.5)
    return math.floor(t / 10) .. "." .. HN.mod(t, 10)
end
Carry.tenths = tenths

-- Is this thing still lying on the floor? (v0.2.5: asked of the square's own list. A
-- world item that has been picked up still answers getSquare() with the square it
-- lay on: Joe's first Carry test said "STILL on the floor" about a hammer that was
-- already in her pockets.)
function Carry.onFloor(wio)
    local sq = wio:getSquare()
    return sq ~= nil and sq:getWorldObjects():contains(wio) == true
end

-- Take a thing off the floor (wio = its IsoWorldInventoryObject), as the game's own
-- pick-up does. Returns the entry and where it went, or nil and why not.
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
    return e, where
end

-- The Heavy Load moodle: one console line when its level changes.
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

-- They die: everything they carry is handed to the body, so the corpse has it.
function Carry.onDeath(body, rec)
    -- the game reuses zombie objects: whatever an earlier owner of this one was to
    -- drop must not land on this person's corpse (an idea from A-Life, which wipes
    -- its bodies' death lists for the same reason)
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

-- What they carry, as lines for the console and the test window.
-- (v0.2.74) What a gun or a magazine holds, for the list: "" for anything else.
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

---------------------------------------------------------------------------
-- An errand: go and take a thing off the floor
---------------------------------------------------------------------------

-- Send them to take this thing. Returns true, or false and why not.
function Carry.fetch(body, rec, st, wio)
    local sq = wio:getSquare()
    if wio:getItem() == nil or not Carry.onFloor(wio) then return false, "it is gone" end
    st.fetchLast = nil
    st.fetch = { wio = wio, x = sq:getX(), y = sq:getY(), z = sq:getZ(), name = wio:getItem():getDisplayName() }
    claims[wio] = rec.id -- (v0.2.10: nobody else goes for it meanwhile)
    Walk.go(body, rec, st, st.fetch.x, st.fetch.y, st.fetch.z, nil, nil, "fetch")
    HN.dlog(Store.fullName(rec) .. " goes to pick up " .. tostring(st.fetch.name))
    return true
end

local function endFetch(st, ok, why)
    if st.fetch ~= nil then claims[st.fetch.wio] = nil end
    st.fetch = nil
    st.fetchLast = { ok = ok, why = why, at = HN.now() }
end

-- Once a game second per survivor: one compare unless they are on an errand.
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
            -- the walk ended somewhere else (no way there)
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
end

---------------------------------------------------------------------------
-- Looking for things (v0.2.10, see the header)
---------------------------------------------------------------------------

-- The squares round them, nearest first: { dx, dy } pairs, made once.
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

-- Is something else going for this thing?
function Carry.claimed(wio, id)
    local c = claims[wio]
    return c ~= nil and c ~= id
end

-- One look (see the header). free = they have nothing else to do (HN_Runtime decides).
-- Returns the thing they set off for, or nil.
function Carry.look(body, rec, st, now, free)
    if not free or st.fetch ~= nil then return nil end
    if st.scanAt ~= nil and now < st.scanAt then return nil end
    st.scanAt = now + Carry.LOOK_MS
    local list = squaresRound()
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    -- they moved: start again from the nearest square
    if st.scanX ~= bx or st.scanY ~= by or st.scanZ ~= bz then
        st.scanX, st.scanY, st.scanZ, st.scanK = bx, by, bz, 0
    end
    local cell = getCell()
    local k = st.scanK or 0
    for _ = 1, Carry.LOOK_SQ do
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
                if item ~= nil and not Carry.claimed(wio, rec.id) and Carry.wants(rec, st, item) and Carry.fits(rec, Carry.read(item))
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

-- Heavy Load makes running cost more breath (see the header).
local plainDrain = Breath.drain
Breath.drain = function(rec, kind)
    return plainDrain(rec, kind) * (Carry.BREATH[Carry.level(rec)] or 1)
end

return Carry
