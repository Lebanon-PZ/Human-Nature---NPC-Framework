local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Car = {}
HN.Car = Car

local floor = math.floor
local stated = nil

Car.UNSEEN = 45
Car.count = { took = 0, put = 0, left = 0 }
Car.DIRS = { "E", "SE", "S", "SW", "W", "NW", "N", "NE" }

local f3 = nil
function Car.heading(v)
    if f3 == nil then f3 = Vector3f.new() end
    v:getForwardVector(f3)
    return math.atan2(f3:z(), f3:x())
end

Car.BOOTS = { "TruckBed", "TruckBedOpen", "TrailerTrunk" }
function Car.boot(v)
    for i = 1, #Car.BOOTS do
        local p = v:getPartById(Car.BOOTS[i])
        local c = p ~= nil and p:getItemContainer() or nil
        if c ~= nil then return p, c end
    end
    local best, bc, most = nil, nil, 0
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        if p:getArea() == "TruckBed" and p:getItemContainer() ~= nil and p:getContainerSeatNumber() < 0 and p:getContainerCapacity() > most then
            best, bc, most = p, p:getItemContainer(), p:getContainerCapacity()
        end
    end
    return best, bc
end

Car.FLAT = 0.3
function Car.wheels(v)
    local off, flat, types = 0, 0, nil
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        if p:getWheelIndex() ~= -1 and p:isContainer() and p:getContainerContentType() == "Air" then
            if p:getInventoryItem() == nil then
                off = off + 1
                local l = p:getItemType()
                for k = 0, l ~= nil and l:size() - 1 or -1 do
                    types = types or {}
                    types[l:get(k)] = true
                end
            elseif p:getContainerContentAmount() < Car.FLAT * p:getContainerCapacity() then flat = flat + 1 end
        end
    end
    return off, flat, types
end

local PLAIN = { t = true, d = true, w = true }
stated = function(item)
    local Carry = HN.Carry
    if Carry == nil then return nil end
    local e = Carry.read(item)
    for k in pairs(e) do if not PLAIN[k] then return e end end
    return nil
end

function Car.pack(v)
    local d = { s = v:getScriptName(), skin = v:getSkinIndex(), h = v:getColorHue(), sa = v:getColorSaturation(), va = v:getColorValue(),
        eng = { v:getEngineQuality(), v:getEngineLoudness(), v:getEnginePower() }, al = v:isAlarmed(),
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
                local thing = items:get(k)
                local x = HN.tryOnce("car.thing", stated, thing)
                if x ~= nil then
                    e.full = e.full or {}
                    e.full[#e.full + 1] = x
                else
                    local t = thing:getFullType()
                    n[t] = (n[t] or 0) + 1
                end
            end
            for t, k in pairs(n) do
                list = list or {}
                list[#list + 1] = t
                list[#list + 1] = k
            end
            e.it = list
        end
        if p:hasModData() then
            for k, x in pairs(p:getModData()) do
                local tk, tx = type(k), type(x)
                if tk == "string" and (tx == "number" or tx == "string" or tx == "boolean") then
                    e.md = e.md or {}
                    e.md[k] = x
                end
            end
        end
        d.parts[#d.parts + 1] = e
    end
    if HN.CarWorth ~= nil then d.k = HN.CarWorth.facts(v, true) end
    return d
end

function Car.take(v)
    local d = Car.pack(v)
    Car.running(v, false)
    v:permanentlyRemove()
    Car.count.took = Car.count.took + 1
    return d
end

local zero = nil
function Car.ignition(v, on, item)
    if v:isKeysInIgnition() == on then return on or nil end
    local p = getSpecificPlayer(0)
    if p == nil or v:getDriver() ~= nil or v:isHotwired() then return nil end
    local inv, alarm = p:getInventory(), v:isAlarmed()
    if on then
        item = item or v:createVehicleKey()
        if item == nil then return nil end
        inv:AddItem(item)
    end
    if zero == nil then zero = Vector3f.new() end
    v:setPassenger(0, p, zero)
    HN.tryOnce("car.ignition", function() v:setKeysInIgnition(on) end)
    v:clearPassenger(0)
    v:setAlarmed(alarm)
    if on then
        if v:isKeysInIgnition() then return true end
        inv:Remove(item)
        return nil
    end
    if v:isKeysInIgnition() then return nil end
    local items, kid = inv:getItems(), v:getKeyId()
    for i = items:size() - 1, 0, -1 do
        local k = items:get(i)
        if k:getKeyId() == kid then
            inv:Remove(k)
            return k
        end
    end
    return nil
end

local function dirOf(hd)
    local k = math.floor(hd / (math.pi / 4) + 0.5)
    k = k - math.floor(k / 8) * 8
    return IsoDirections[Car.DIRS[k + 1]]
end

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
                for k = 1, e.full ~= nil and #e.full or 0 do
                    local thing = HN.tryOnce("car.make", HN.Carry.make, e.full[k])
                    if thing ~= nil then
                        box:AddItem(thing)
                    end
                end
            end
            if e.md ~= nil then
                local md = p:getModData()
                for k, x in pairs(e.md) do md[k] = x end
            end
        end
    end
    if d.eng ~= nil then v:setEngineFeature(floor(d.eng[1]), floor(d.eng[2] * 2.7) + 1, floor(d.eng[3])) end
    if d.al ~= nil then v:setAlarmed(d.al == true) end
    v:setHotwired(false)
    if d.key ~= nil then HN.tryOnce("car.key", Car.ignition, v, d.key == true) end
    v:setHotwired(d.hot == true)
    v:setNeedPartsUpdate(true)
    Car.count.put = Car.count.put + 1
    return v
end

Car.OFF_MS = 5000
local offAt = nil
function Car.running(v, on) Store.houses("carsOn")["c" .. v:getSqlId()] = on and true or nil end
function Car.offs(now)
    if offAt ~= nil and now - offAt < Car.OFF_MS and now >= offAt then return end
    offAt = now
    local list = Store.houses("carsOn")
    local any = false
    for _ in pairs(list) do any = true break end
    if not any or HN.Drive == nil then return end
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it["next"](it)
        local k = "c" .. v:getSqlId()
        if list[k] and HN.Drive.of(v) == nil then
            list[k] = nil
            if v:getDriver() == nil then
                if v:isEngineRunning() then v:engineDoShuttingDown() end
                v:setHeadlightsOn(false)
                Car.count.off = (Car.count.off or 0) + 1
                HN.log("a car that was left with its engine running is switched off")
            end
        end
    end
end

local some = nil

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

function Car.step()
    if not Store.ready() then return end
    HN.tryOnce("car.offs", Car.offs, HN.now())
    if some == false then return end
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

function Car.reset() some, offAt = nil, nil end

return Car
