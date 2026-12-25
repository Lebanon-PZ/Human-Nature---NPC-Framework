-- HN_Larder.lua (v0.2.100, living-plan.md L5, second half): food kept at home.
--
-- Stocking up (HN_Stock) filled their pockets and that was the end of it. With a home
-- (HN_Home) there is somewhere to bring things back to:
--  * One cupboard, crate or fridge at home is their larder (rec.home.box): the one with the
--    most room, a kitchen's before others. Never a stove, a bin or a washing machine.
--  * Out stocking up they carry home more food than they need on them (Pack.wants weighs it
--    as if three days' worth were one: Larder.HAUL), still against its weight.
--  * What they can spare (Larder.spare): the food past about a day's worth, more for a
--    cautious person. What goes off soonest stays on them, to be eaten first. When it is
--    worth the walk they take it home and put it in, thing by thing.
--  * They are real things in a real cupboard: they go off there as anywhere, and a player or
--    another survivor who looks in it can take them.
--  * Hungry, they know there is food there (a known place, and home counts as nearer).
--  * An empty larder is one of the things to be short of (HN_Stock), so they go out again.
--    They count what is in it when they stand at it, and go by that number until the next
--    time: somebody may have been at it since. Their own larder is not raided for supplies.
--
-- (v0.2.103) Far away (HN_Paper) what they put away is a list (rec.home.store) and what they
-- eat out of the real cupboard a number they owe it (rec.home.owe). Once the house is loaded
-- Larder.settle makes it real: the things go in, what was eaten comes out.
--
-- Not yet: bringing home anything but food (a second weapon, medicine), cooking, sharing.
--
-- The game's calls (javap, 42.23): ItemContainer.AddItem(InventoryItem), getCapacity,
-- getCapacityWeight (what is in it), isItemAllowed, getType, setDrawDirty; as a player's
-- own transfer: the overlay of the cupboard is brought up to date.
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes): one pass
-- over what they carry. Choosing a larder: once a home, over the squares of its floor
-- (Home.SQUARES at most). Putting away: a few calls a thing, only at the cupboard.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Home = require "HumanNature/HN_Home"

local Larder = {}
HN.Larder = Larder

Larder.HAUL = 3            -- days of food worth carrying when it is for the larder
Larder.LEAST = 0.15        -- less to spare than this (stomachs) is not worth a walk
Larder.SCORE = { 10, 16 }  -- going: this much, and up to this much more with a good load
Larder.FULL_LOAD = 0.9     -- (stomachs) a good load
Larder.MOST = 26           -- under Peckish (30), as stocking up
Larder.FAR = 0.15          -- against it: each tile
Larder.ROOM = 1            -- kilos of room a larder must have
Larder.NOT = { "stove", "microwave", "bin", "trash", "garbage", "washer", "dryer", "fireplace", "barbecue", "toilet", "vending", "register", "mail", "post", "campfire", "dumpster" }
Larder.boxHook = nil       -- fn(rec, nowMin): the cupboard to use, or nil
Larder.test = nil          -- the id of the survivor of the Larder test

---------------------------------------------------------------------------
-- The cupboard
---------------------------------------------------------------------------

-- The container of this object that would do, and the room in it (kilos), or nil.
function Larder.container(obj)
    local cs = Places.containers(obj)
    for i = 1, cs ~= nil and #cs or 0 do
        local t = string.lower(tostring(cs[i]:getType()))
        local ok = true
        for j = 1, #Larder.NOT do if string.find(t, Larder.NOT[j], 1, true) ~= nil then ok = false end end
        if ok then return cs[i], cs[i]:getCapacity() - cs[i]:getCapacityWeight() end
    end
    return nil
end
Places.TEST.larder = function(obj) return Larder.container(obj) ~= nil end

-- Is this object their own larder?
function Larder.mine(rec, obj)
    local b = rec.home ~= nil and rec.home.box or nil
    return b ~= nil and math.floor(obj:getX()) == b.x and math.floor(obj:getY()) == b.y and math.floor(obj:getZ()) == b.z
end

-- (v0.2.104) Is the whole house loaded? Half of it is not enough to choose a cupboard by: the
-- kitchen may be in the half that is not there yet. Its corners and its middle, five calls.
function Larder.allLoaded(rec)
    local h, cell = rec.home, getCell()
    local def, b = Places.buildingOf(cell:getGridSquare(h.x, h.y, h.z))
    if def == nil or b ~= h.b then return false end
    local x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2() - 1, def:getY2() - 1
    return cell:getGridSquare(x1, y1, 0) ~= nil and cell:getGridSquare(x2, y1, 0) ~= nil and cell:getGridSquare(x1, y2, 0) ~= nil and cell:getGridSquare(x2, y2, 0) ~= nil
end

-- (v0.2.104) They move house. What they had put by on paper goes with them; what they still owe
-- a real cupboard there is kept (rec.owes, the last three), and taken out of it when it is
-- next loaded. old: the home before this one, or nil.
function Larder.move(rec, old)
    if old == nil or rec.home == nil then return end
    if old.store ~= nil and #old.store > 0 then rec.home.store = old.store end
    if (old.owe or 0) > 0.02 and old.box ~= nil then
        rec.owes = rec.owes or {}
        rec.owes[#rec.owes + 1] = { x = old.box.x, y = old.box.y, z = old.box.z, n = old.owe }
        while #rec.owes > 3 do table.remove(rec.owes, 1) end
    end
end
-- So much food out of the cupboard at (x, y, z): how much is still owed, and how many things.
local function takeOut(rec, obj, owe)
    local out = 0
    while owe > 0.02 do
        local f = Places.bestFood(Places.foodIn(obj, false, rec), owe)
        if f == nil then return 0, out end -- (nothing left in it: that is that)
        f.c:DoRemoveItem(f.item)
        owe, out = owe - f.fill, out + 1
    end
    return 0, out
end

-- Choose one at home. Returns it, or nil (none, or the house is not loaded).
function Larder.choose(rec)
    local h, cell = rec.home, getCell()
    local def, b = Places.buildingOf(cell:getGridSquare(h.x, h.y, h.z))
    if b ~= h.b then return nil end
    local best, bestV, left = nil, nil, Home.SQUARES
    local rooms = Places.roomList(def, h.z)
    for i = 1, #rooms do
        local kitchen = Places.rank(rooms[i], "food") <= 2
        for _, r in ipairs(rooms[i].rects) do
            left = left - r[3] * r[4]
            if left < 0 then break end
            for x = r[1], r[1] + r[3] - 1 do
                for y = r[2], r[2] + r[4] - 1 do
                    local obj = Places.onSquare(cell:getGridSquare(x, y, h.z), "larder", rec)
                    if obj ~= nil then
                        local _, room = Larder.container(obj)
                        local v = room + (kitchen and 15 or 0)
                        if room >= Larder.ROOM and (bestV == nil or v > bestV) then
                            local sx, sy = Places.standBeside(x, y, h.z, h.x + 0.5, h.y + 0.5)
                            if sx ~= nil then best, bestV = { x = x, y = y, z = h.z, sx = sx, sy = sy, food = 0, w = Places.word(obj, "cupboard") }, v end
                        end
                    end
                end
            end
        end
    end
    return best
end

-- Their larder, chosen the first time it is needed; nil when there is none.
function Larder.box(rec, nowMin)
    local h = rec.home
    if h == nil then return nil end
    if Larder.boxHook ~= nil then -- (v0.3.10: a food store somebody marked: HN_Watch)
        local b = HN.tryOnce("larder.boxHook", Larder.boxHook, rec, nowMin)
        if b ~= nil then h.box = b return b end
    end
    if h.box ~= nil then return h.box end
    if h.noBox ~= nil and nowMin < h.noBox then return nil end
    if not Larder.allLoaded(rec) then return nil end
    h.box = Larder.choose(rec)
    if h.box == nil then h.noBox = nowMin + 24 * 60 return nil end
    HN.log(Store.fullName(rec) .. " will keep their food in the " .. h.box.w .. " at " .. h.box.x .. "," .. h.box.y)
    return h.box
end

-- They stand at it and look: how much is in there (stomachs).
function Larder.count(rec, obj)
    if not Larder.mine(rec, obj) then return end
    local v, list = 0, Places.foodIn(obj, false, rec) or {}
    for i = 1, #list do v = v + list[i].fill end
    rec.home.box.food, rec.home.box.at = v, Places.now()
end
Goals.ateHook = function(rec, obj) if rec.home ~= nil and rec.home.box ~= nil then Larder.count(rec, obj) end end

-- What is put away at home on paper, in stomachs.
function Larder.stored(rec, now)
    local h, v = rec.home, 0
    for i = 1, h ~= nil and h.store ~= nil and #h.store or 0 do v = v + (Pack.fill(h.store[i], now, 1) or 0) end
    return v
end

-- (Needs.homeHook, once a game minute for those with something to settle) Their house is
-- loaded: a home chosen off the map gets a spot one can stand on; what they put away goes into
-- their cupboard, what they ate is taken out of it.
function Larder.settle(rec, nowMin)
    local h, cell = rec.home, getCell()
    for i = rec.owes ~= nil and #rec.owes or 0, 1, -1 do -- (what they still owe where they lived before)
        local o = rec.owes[i]
        local s2 = cell:getGridSquare(o.x, o.y, o.z)
        if s2 ~= nil then
            local obj2 = Places.onSquare(s2, "larder", rec)
            if obj2 ~= nil then takeOut(rec, obj2, o.n) end
            table.remove(rec.owes, i)
        end
    end
    if rec.owes ~= nil and #rec.owes == 0 then rec.owes = nil end
    if h == nil then return end
    local sq = cell:getGridSquare(h.x, h.y, h.z)
    if sq == nil then return end
    if h.far then
        if not HN.Body.isStandable(sq) then
            local f = HN.Body.freeNear(h.x, h.y, h.z)
            if f ~= nil then
                if rec.x == h.x and rec.y == h.y and HN.RT.bodies[rec.id] == nil then Store.setPos(rec, f:getX(), f:getY(), h.z) end
                h.x, h.y = f:getX(), f:getY()
            end
        end
        h.far = nil
    end
    if h.store == nil and h.owe == nil or (h.full ~= nil and nowMin < h.full) then return end
    local b = Larder.box(rec, nowMin)
    local obj = b ~= nil and Places.onSquare(cell:getGridSquare(b.x, b.y, b.z), "larder", rec) or nil
    if obj == nil then return end -- (not all loaded yet, or nowhere to keep it: it stays on their list)
    local c = Larder.container(obj)
    if c == nil then return end
    Places.explore(c)
    local _, out = takeOut(rec, obj, h.owe or 0)
    local into, left = 0, {}
    for i = 1, h.store ~= nil and #h.store or 0 do
        local _, room = Larder.container(obj)
        local item = room ~= nil and (h.store[i].w or 0) <= room and Carry.make(h.store[i]) or nil
        if item ~= nil and c:isItemAllowed(item) then
            c:AddItem(item)
            into = into + 1
        else
            left[#left + 1] = h.store[i]
        end
    end
    -- what does not fit stays on their list, and is tried again a day later
    h.store, h.owe, h.full = nil, nil, nil
    if #left > 0 then h.store, h.full = left, nowMin + 24 * 60 end
    c:setDrawDirty(true)
    HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
    Larder.count(rec, obj)
    HN.log(Store.fullName(rec) .. "'s " .. tostring(b.w) .. " at home: " .. into .. " thing(s) they put there while you were away, " .. out .. " they ate")
end
Needs.homeHook = function(rec, now) Larder.settle(rec, math.floor(now + 0.5)) end

---------------------------------------------------------------------------
-- What they can spare
---------------------------------------------------------------------------

-- The entries they would leave at home, and how much they fill together.
function Larder.spare(rec, now)
    local op, list = Pack.opener(rec), {}
    Carry.best(rec, function(x)
        local f = Pack.fill(x, now, op)
        if f ~= nil then list[#list + 1] = { e = x, f = f, d = Pack.daysLeft(x, now) or 100000 } end
        return nil
    end)
    -- what goes off first stays on them; of two that keep as long, the lighter for what it fills
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return (a.e.w or 0) / a.f < (b.e.w or 0) / b.f
    end)
    local keep, out, sum = Pack.FOOD_DAY * Pack.care(rec), {}, 0
    for i = 1, #list do
        if keep > 0.001 then keep = keep - list[i].f else out[#out + 1] = list[i].e; sum = sum + list[i].f end
    end
    return out, sum
end

-- (HN_Stock) how many days' food are worth carrying: more when there is a home to take it to.
function Larder.haul(rec, st)
    if rec.home == nil or not Home.ON or (rec.home.noBox ~= nil and Places.now() < rec.home.noBox) or not Home.usable(rec, st) then return nil end
    return Larder.HAUL
end

---------------------------------------------------------------------------
-- The goal: take it home
---------------------------------------------------------------------------

function Larder.score(rec, st, nowMin, x, y)
    if not Home.ON or rec.home == nil or not Home.usable(rec, st) then return 0 end
    local _, sum = Larder.spare(rec, Needs.now())
    if sum < Larder.LEAST then return 0 end
    local b = Larder.box(rec, nowMin)
    if b == nil then return 0 end
    local s = Larder.SCORE[1] + Larder.SCORE[2] * math.min(1, sum / Larder.FULL_LOAD) - Larder.FAR * math.sqrt(HN.dist2(x, y, b.x, b.y))
    return math.max(0, math.min(Larder.MOST, s))
end

-- The next thing to put away, as a job for HN_Goals; nil when there is no more, or no room.
function Larder.next(body, rec, st, g, obj)
    local c, room = Larder.container(obj)
    if c == nil then return nil end
    local list = Larder.spare(rec, Needs.now())
    for i = 1, #list do
        local e = list[i]
        local w = (e.w or 0) + Carry.inside(e)
        local item = w <= room and Carry.make(e) or nil
        if item ~= nil and c:isItemAllowed(item) then
            return { ms = Pack.takeMs(rec, w), show = Meal.loot(c), run = function()
                if not Carry.drop(rec, e) then return nil end
                c:AddItem(item)
                c:setDrawDirty(true)
                HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
                Carry.mood(rec, st)
                if HN.Moment ~= nil then HN.Moment.note(rec, "brought") end -- (v0.2.120)
                if HN.Gab ~= nil then HN.Gab.saw(rec.id, 1) end -- (v0.3.1: whoever sees it knows they have food)
                return tostring(e.d)
            end }
        end
    end
    return nil
end

Goals.add({
    name = "stash", kind = "larder", word = "to their larder", forWord = "their larder", tookWord = "puts away", direct = true, keep = 3, restMin = 60,
    doneSay = " has put away what they can spare",
    score = function(rec, st, nowMin, x, y)
        if st ~= nil and (st.asleep or (Larder.test ~= rec.id and not HN.Stock.free(rec, true))) then return 0 end
        if rec.gNo ~= nil and rec.gNo.stash ~= nil and nowMin < rec.gNo.stash then return 0 end
        return Larder.score(rec, st, nowMin, x, y)
    end,
    placeOf = function(rec)
        local b = rec.home.box
        return { k = "larder", x = b.x, y = b.y, z = b.z, sx = b.sx, sy = b.sy, b = rec.home.b }
    end,
    setOut = function(rec, body)
        if Home.inside(rec, body) then return "goes to put away the food they can spare" end
        return "takes the food they can spare home"
    end,
    after = Larder.next,
    leave = function(rec, g, obj, nowMin)
        Larder.count(rec, obj)
        local p = g.place
        if Places.hasFood(obj, rec) then Places.remember(rec, "food", p.x, p.y, p.z, p.sx, p.sy, p.b, nowMin) end
    end,
    -- (asked at the end: one cupboard is all there is to it)
    enough = function(rec, st, nowMin)
        if st.goal == nil or (st.goal.got or 0) == 0 then -- (full, or gone: another one, later)
            rec.gNo = rec.gNo or {}
            rec.gNo.stash = nowMin + Goals.REST_MIN
            rec.home.box = nil
        end
        return true
    end,
})

return Larder
