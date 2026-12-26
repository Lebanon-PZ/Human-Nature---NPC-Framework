-- HN_Car.lua (v0.3.45, driving-plan.md D3): a car that leaves your sight, and is the same car when
-- it is seen again.
--
-- Joe, 2026-12-25: "I don't want to spawn cars." The game only keeps a car going where ground is
-- loaded. So a car that is driven out of the loaded ground cannot go on as the game's own thing.
-- Here it is taken out of the world as it is, written down (Car.take), carried on paper by whoever
-- drives it, and set down again where they leave it (Car.put): the same make and colour, the same
-- parts in the same state, the same fuel, the same things in its boot, the same key. Never one
-- more car in the world than there was, and never one less.
--
-- What is written down (Car.pack), plain values only, so it can be saved with a person or the world:
--   s script, skin, h/sa/va colour, rust, hot (hotwired), key (in the ignition), keyId, hd heading
--   (radians on the map), parts = { { id, c condition, t the fitted item's type or nil, u = true
--   when a part that takes an item has none, a what a tank or tyre holds (cap: at most), dl door locked, wd window
--   broken, wo window open, bc the battery's charge, it = { type, count, type, count, ... } what
--   lies in it } }.
-- Not kept: blood, dents the game keeps as a picture, the exact state of each thing in the boot
-- (a thing is its type and how many), a radio's station.
--
-- Game calls (javap, 42.23): BaseVehicle.getScriptName, getSkinIndex, getColorHue/Saturation/Value,
-- setColorHSV, getRust, setRust, isHotwired, setHotwired, isKeysInIgnition, setKeysInIgnition,
-- getKeyId/setKeyId (IsoObject), getForwardVector, getPartCount, getPartByIndex, getPartById,
-- setNeedPartsUpdate, permanentlyRemove; VehiclePart.getId, getCondition, setCondition,
-- getInventoryItem, setInventoryItem(item or nil), isInventoryItemUninstalled, getContainerCapacity,
-- getContainerContentAmount, setContainerContentAmount, getDoor, getWindow, getItemContainer;
-- VehicleDoor.isLocked, setLocked; VehicleWindow.isDestroyed, getHealth, damage(int), isOpen,
-- setOpen; ItemContainer.getItems, AddItems(type, n), removeAllItems; InventoryItem.getFullType,
-- getCurrentUsesFloat, setCurrentUsesFloat; the globals addVehicleDebug(script, IsoDirections,
-- skin, square) and instanceItem(type).
--
-- Cars left on paper (somebody far away parked one): the world's list "cars" (HN_Store), each
-- with where it stands. Car.step, once a second: one that stands on ground that is loaded now, and
-- far enough from every player not to be seen appearing (Car.UNSEEN), is set down.
--
-- Call rate: pack, take and put on the moment only (a car leaves or comes back: rare). Car.step
-- once a second: one compare with no car left anywhere; else a compare for each, and a square read
-- for those near a player.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Car = {}
HN.Car = Car

Car.UNSEEN = 45           -- tiles from a player: nearer than this a car is not set down (it would be seen appearing)
Car.count = { took = 0, put = 0, left = 0 }
Car.DIRS = { "E", "SE", "S", "SW", "W", "NW", "N", "NE" } -- by eighths of a turn from the map's +x

-- Which way a car's nose points on the map, in radians (0 = +x, a quarter turn = +y).
local f3 = nil
function Car.heading(v)
    if f3 == nil then f3 = Vector3f.new() end
    v:getForwardVector(f3)
    return math.atan2(f3:z(), f3:x())
end

-- The car, written down.
function Car.pack(v)
    local d = { s = v:getScriptName(), skin = v:getSkinIndex(), h = v:getColorHue(), sa = v:getColorSaturation(), va = v:getColorValue(),
        rust = v:getRust(), hot = v:isHotwired(), key = v:isKeysInIgnition(), keyId = v:getKeyId(), hd = Car.heading(v), parts = {} }
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        local e = { id = p:getId(), c = p:getCondition() }
        local item = p:getInventoryItem()
        if item ~= nil then
            e.t = item:getFullType()
            if e.id == "Battery" then e.bc = item:getCurrentUsesFloat() end
        elseif p:isInventoryItemUninstalled() then e.u = true end
        if p:getContainerCapacity() > 0 and p:getItemContainer() == nil then e.a, e.cap = p:getContainerContentAmount(), p:getContainerCapacity() end
        local door = p:getDoor()
        if door ~= nil and door:isLocked() then e.dl = true end
        local w = p:getWindow()
        if w ~= nil then
            if w:isDestroyed() then e.wd = true elseif w:isOpen() then e.wo = true end
        end
        local box = p:getItemContainer()
        if box ~= nil then
            local items, n, list = box:getItems(), {}, nil
            for k = 0, items:size() - 1 do
                local t = items:get(k):getFullType()
                n[t] = (n[t] or 0) + 1
            end
            for t, k in pairs(n) do
                list = list or {}
                list[#list + 1] = t
                list[#list + 1] = k
            end
            e.it = list
        end
        d.parts[#d.parts + 1] = e
    end
    return d
end

-- Out of the world as it is: written down, and gone from where it stood. Nobody of the game's may
-- sit in it (the caller has seen to ours). Returns what was written down.
function Car.take(v)
    local d = Car.pack(v)
    v:permanentlyRemove()
    Car.count.took = Car.count.took + 1
    return d
end

local function dirOf(hd)
    local k = math.floor(hd / (math.pi / 4) + 0.5)
    k = k - math.floor(k / 8) * 8
    return IsoDirections[Car.DIRS[k + 1]]
end

-- Set down at (x, y, z), its nose as it was (or hd): the car that was written down. Returns the
-- car, or nil when the ground is not there or the game will not make it.
function Car.put(d, x, y, z, hd)
    local sq = getCell():getGridSquare(math.floor(x), math.floor(y), z or 0)
    if sq == nil then return nil end
    local v = addVehicleDebug(d.s, dirOf(hd or d.hd or 0), d.skin, sq)
    if v == nil then return nil end
    if d.h ~= nil then v:setColorHSV(d.h, d.sa, d.va) end
    if d.rust ~= nil then v:setRust(d.rust) end
    if d.keyId ~= nil then v:setKeyId(d.keyId) end
    for i = 1, #d.parts do
        local e = d.parts[i]
        local p = v:getPartById(e.id)
        if p ~= nil then
            local item = p:getInventoryItem()
            if e.t == nil then
                if e.u and item ~= nil then p:setInventoryItem(nil) end
            elseif item == nil or item:getFullType() ~= e.t then
                item = instanceItem(e.t)
                if item ~= nil then p:setInventoryItem(item) end
            end
            p:setCondition(e.c)
            item = p:getInventoryItem()
            if e.bc ~= nil and item ~= nil then item:setCurrentUsesFloat(e.bc) end
            if e.a ~= nil then p:setContainerContentAmount(e.a) end
            local door = p:getDoor()
            if door ~= nil then door:setLocked(e.dl == true) end
            local w = p:getWindow()
            if w ~= nil then
                if e.wd and not w:isDestroyed() then w:damage(w:getHealth()) end
                if not e.wd then w:setOpen(e.wo == true) end
            end
            local box = p:getItemContainer()
            if box ~= nil then
                box:removeAllItems()
                for k = 1, e.it ~= nil and #e.it or 0, 2 do box:AddItems(e.it[k], e.it[k + 1]) end
            end
        end
    end
    v:setHotwired(d.hot == true)
    v:setKeysInIgnition(d.key == true)
    v:setNeedPartsUpdate(true)
    Car.count.put = Car.count.put + 1
    return v
end

---------------------------------------------------------------------------
-- Cars left standing where nobody is
---------------------------------------------------------------------------

local some = nil -- is there any car left on paper? (nil: not counted yet)

-- Somebody far away leaves this car standing at (x, y, z). It is set down when that ground is
-- loaded (Car.step).
function Car.leave(d, x, y, z)
    local list = Store.houses("cars")
    local k = "c" .. math.floor(x) .. "_" .. math.floor(y)
    while list[k] ~= nil do k = k .. "b" end
    d.x, d.y, d.z = math.floor(x), math.floor(y), z or 0
    list[k] = d
    some = true
    Car.count.left = Car.count.left + 1
    return k
end

function Car.near2(x, y)
    local best = nil
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p ~= nil then
            local d = HN.dist2(x, y, p:getX(), p:getY())
            if best == nil or d < best then best = d end
        end
    end
    return best
end

-- Once a second: a car that was left where ground is loaded now is set down there.
function Car.step()
    if some == false or not Store.ready() then return end
    local list = Store.houses("cars")
    some = false
    local done = nil
    for k, d in pairs(list) do
        some = true
        local d2 = Car.near2(d.x + 0.5, d.y + 0.5)
        if d2 ~= nil and d2 >= Car.UNSEEN * Car.UNSEEN and getCell():getGridSquare(d.x, d.y, d.z) ~= nil then
            done = done or {}
            done[#done + 1] = k
        end
    end
    for i = 1, done ~= nil and #done or 0 do
        local d = list[done[i]]
        if HN.tryOnce("car.put", Car.put, d, d.x, d.y, d.z) ~= nil then
            list[done[i]] = nil
            HN.log("a car that was left at " .. d.x .. "," .. d.y .. " stands there now")
        end
    end
end

function Car.reset() some = nil end

return Car
