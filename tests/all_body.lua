-- The body of tests/test_all.lua (run as the tail of the made-up world of test_bootstrap1.lua).
local p = io.popen('dir /b "' .. string.gsub(LUA, "/", "\\") .. '\\shared\\HumanNature\\HN_*.lua"')
local files = {}
for l in p:lines() do files[#files + 1] = string.gsub(string.gsub(l, "%s+$", ""), "%.lua$", "") end
p:close()
table.sort(files)
H.expect(#files > 60, "the mod's files were found (" .. #files .. ")")

-- What the made-up game has no answer for is answered with nothing, and written down: the list at
-- the end is to be held against the game's own classes (and says which answers were made up).
local asked, askedList = {}, {}
local java0 = H.java
local function open(o)
    getmetatable(o).__index = function(t, k)
        local f = rawget(t, "__methods")[k]
        if f ~= nil then return f end
        local id = tostring(rawget(t, "__class")) .. "." .. tostring(k)
        if asked[id] == nil then asked[id] = true askedList[#askedList + 1] = id end
        return function() return nil end
    end
    return o
end
H.java = function(class, methods) return open(java0(class, methods)) end
if player ~= nil then open(player) end

-- a small map: a road, a town with forty houses beside it, and the numbers of the dead
local function jl(t) return H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end, isEmpty = function() return #t == 0 end }) end
local function roomDef(rid, name, x, y, w, h)
    local rect = H.java("RoomRect", { getX = function() return x end, getY = function() return y end, getW = function() return w end, getH = function() return h end })
    return H.java("RoomDef", { getIDString = function() return tostring(rid) end, getName = function() return name end, getZ = function() return 0 end, getRects = function() return jl({ rect }) end })
end
local function zone(kind, x, y, w, h)
    return { x = x, y = y, w = w, h = h, obj = H.java("Zone", { getType = function() return kind end, getX = function() return x end, getY = function() return y end,
        getWidth = function() return w end, getHeight = function() return h end, isRectangle = function() return true end, isPolyline = function() return false end }) }
end
local zones, defs = { zone("Nav", 7000, 9020, 5000, 8), zone("Nav", 10000, 7000, 8, 5000), zone("TownZone", 8900, 8900, 700, 300) }, {}
-- (ALL_HOUSES: tests/test_scale.lua asks for a bigger map: towns of 40 houses like the first, six to a row, 1500 tiles apart)
for n = 0, (ALL_HOUSES or 40) - 1 do
    local town, m = math.floor(n / 40), n - math.floor(n / 40) * 40
    local x, y = 8950 + math.floor(m / 2) * 60, m - math.floor(m / 2) * 2 == 0 and 8990 or 9040
    x, y = x + (town - math.floor(town / 6) * 6) * 1500, y + math.floor(town / 6) * 700
    local id, rds = "h" .. n, {}
    for i, nm in ipairs({ "kitchen", "bathroom", "bedroom" }) do rds[i] = roomDef(id .. "r" .. i, nm, x + (i - 1) * 5, y, 5, 5) end
    defs[#defs + 1] = { x = x, y = y, w = 15, h = 5, obj = H.java("BuildingDef", { getIDString = function() return id end, getRooms = function() return jl(rds) end,
        isUserDefined = function() return false end, isHasBeenVisited = function() return false end,
        getX = function() return x end, getY = function() return y end, getX2 = function() return x + 15 end, getY2 = function() return y + 5 end }) }
end
local function hits(d, x, y, w, h) return d.x < x + w and d.x + d.w > x and d.y < y + h and d.y + d.h > y end
-- (the houses by squares of 200 tiles: the real map has an index too, and a big world asks a lot)
local cells = {}
for _, d in ipairs(defs) do for cx = math.floor(d.x / 200), math.floor((d.x + d.w) / 200) do for cy = math.floor(d.y / 200), math.floor((d.y + d.h) / 200) do local k = cx * 1000 + cy cells[k] = cells[k] or {} table.insert(cells[k], d) end end end
local function houses(x, y, w, h)
    local out, seen = {}, {}
    for cx = math.floor(x / 200), math.floor((x + w) / 200) do for cy = math.floor(y / 200), math.floor((y + h) / 200) do
        for _, d in ipairs(cells[cx * 1000 + cy] or {}) do if not seen[d] and hits(d, x, y, w, h) then seen[d] = true out[#out + 1] = d.obj end end
    end end
    return out
end
local function within(t, x, y, w, h) if t == defs then return houses(x, y, w or 1, h or 1) end local out = {} for _, d in ipairs(t) do if hits(d, x, y, w or 1, h or 1) then out[#out + 1] = d.obj end end return out end
local chunkData = H.java("IsoMetaChunk", { getUnadjustedZombieIntensity = function() return 40 end })
local grid = H.java("IsoMetaGrid", {
    getZonesIntersecting = function(_, x, y, _, w, h) return jl(within(zones, x, y, w, h)) end,
    getChunkDataFromTile = function() return chunkData end,
    getMinX = function() return 0 end, getMinY = function() return 0 end, getMaxX = function() return 70 end, getMaxY = function() return 70 end,
    getBuildingAt = function(_, x, y) return within(defs, x, y)[1] end,
    getBuildings = (function() local out = {} for i, d in ipairs(defs) do out[i] = d.obj end local l = jl(out) return function() return l end end)(), -- (the whole map's: HN_Spawn)
    getBuildingsIntersecting = function(_, x, y, w, h, out) for _, d in ipairs(within(defs, x, y, w, h)) do out.add(d) end end,
})
getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return grid end, getWorld = function() return "AllTest" end }) end
ArrayList = { new = function()
    local t = {}
    return setmetatable({ add = function(v) t[#t + 1] = v end }, { __index = (function() local l = jl(t) return function(_, k) return l[k] end end)() })
end }
getSandboxOptions = function() return H.java("SandboxOptions", { getWaterShutModifier = function() return 3 end, getCurrentLootedChance = function() return 10 end }) end
local shelf = { counter = { "Base.TinnedBeans", "Base.WaterBottle" }, fridge = { "Base.Apple", "Base.Steak" }, medicine = { "Base.Bandage" }, wardrobe = { "Base.Hammer" } }
SuburbsDistributions = { kitchen = { counter = { items = {} }, fridge = { items = {} } }, bathroom = { medicine = { items = {} } }, bedroom = { wardrobe = { items = {} } } }
ItemContainer = { new = function(kind)
    local t = {}
    local b = H.java("ItemContainer", { getItems = function() return jl(t) end, DoRemoveItem = function(_, it) for i = #t, 1, -1 do if t[i] == it then table.remove(t, i) end end end })
    return setmetatable({ kind = kind, put = function(it) t[#t + 1] = it end }, { __index = function(_, k) return b[k] end })
end }
ItemPickerJava = {
    getItemContainer = function(room, kind, name, junk) if junk then return nil end return { kind = kind } end,
    doRollItem = function(from, box) for _, t in ipairs(shelf[from.kind] or {}) do local it = instanceItem(t) if it ~= nil then box.put(it) end end end,
}
ItemPicker = { fillContainer = function() end, updateOverlaySprite = function() end }

live = {}
for i = #zombieList, 1, -1 do zombieList[i] = nil end
worldHours, timeOfDay = 9, nil
placePlayer(100.5, 100.5)
for _, f in ipairs(files) do package.loaded["HumanNature/" .. f] = nil end
for i = #MODS, 1, -1 do MODS[i] = nil end -- (the game takes the files by the alphabet, each fetching what it needs first)
for i = 1, #files do MODS[i] = "HumanNature/" .. files[i] end
local sky = { rain = 0, air = 15 }
getClimateManager = function() return H.java("ClimateManager", {
    getRainIntensity = function() return sky.rain end, isRaining = function() return sky.rain > 0 end, isSnowing = function() return false end,
    getTemperature = function() return sky.air end, getAirTemperatureForCharacter = function() return sky.air end, getFogIntensity = function() return 0 end,
    getDayLightStrength = function() return 1 end, getCloudIntensity = function() return 0 end, getAmbient = function() return 1 end,
}) end
local HN = startSession()
for _, f in ipairs(files) do
    local ok, e = pcall(require, "HumanNature/" .. f)
    H.expect(ok, f .. " loads (" .. tostring(ok or e) .. ")")
end
local off = {}
for name, m in pairs(HN) do
    if type(m) == "table" and rawget(m, "ON") == false then off[#off + 1] = name m.ON = true end
end
HN.Fight.judge, HN.Fight.SWAP_ON = H.judge, true
local why, pcall0 = {}, pcall -- (the last thing that went wrong inside a guarded call: said beside whatever was switched off for it)
local lastErr = nil
pcall = function(fn, ...)
    local r = { pcall0(fn, ...) }
    if r[1] ~= true then lastErr = tostring(r[2]) why[#why + 1] = lastErr end
    return unpack(r, 1, 6)
end
farLand = function(x, y) return math.abs(x - player:getX()) > 60 or math.abs(y - player:getY()) > 60 end

-- (the fake game's dice count up one by one, which would pick the same house for ever: the people
-- of the start are drawn with dice of their own)
if HN.Spawn ~= nil then
    SandboxVars.HumanNature.StartPeople, SandboxVars.HumanNature.StartCustom = 7, 25 -- (this map has 40 houses)
    local seed = 20261225
    HN.Spawn.rollHook = function()
        seed = seed * 16807 -- (small enough that every product stays exact in a Lua number)
        seed = seed - math.floor(seed / 2147483647) * 2147483647
        return seed / 2147483647
    end
end
local S = HN.Store
local function person(x, y, home)
    local rec = { id = S.newId() }
    HN.Look.newLook(rec) HN.Look.newName(rec)
    rec.x, rec.y, rec.z, rec.born, rec.prof, rec.tr, rec.inv = x, y, 0, 7, "none", {}, {}
    rec.pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }
    if home then rec.home = { b = "f" .. x, x = x, y = y, z = 0, q = 30, at = 1 } end
    S.add(rec)
    return rec
end
local all = {}
for h = 0, 3 do -- four houses far off, two or three in each, near enough to meet
    local a = person(9000 + h * 70, 9000, true)
    local hid = HN.House.found(a.home, a)
    all[#all + 1] = a
    for _ = 1, 1 + h - math.floor(h / 2) * 2 do
        local b = person(a.x, a.y)
        HN.House.moveIn(b, hid, "love", a.id)
        all[#all + 1] = b
    end
end
for i = 1, 3 do all[#all + 1] = person(100 + i * 6, 110) end -- and three near you

local function size(t) -- (how many things the save holds)
    local n = 0
    for _, v in pairs(t) do n = n + 1 if type(v) == "table" then n = n + size(v) end end
    return n
end
local sizes = {}
for day = 1, ALL_DAYS do
    for hour = 1, 24 do
        -- (mild, then cold, then rain, then hot)
        local kind = HN.mod(day - 1, 4)
        sky.air, sky.rain = ({ [0] = 15, 1, 8, 30 })[kind] + (hour > 14 and -4 or 0), kind == 2 and hour < 12 and 0.6 or 0
        for _, r in pairs(S.records()) do if r.x < 200 then -- (near you there is nothing to eat or drink: so nobody starves of it)
            for _, k in ipairs({ "hunger", "thirst" }) do if HN.Needs.value(r, k, HN.Needs.now()) > 0.6 then HN.Needs.set(r, k, 0.2) end end
        end end
        ticks(150)
        worldHours = worldHours + 1
        fire("EveryHours")
        if HN.mod(worldHours, 24) == 0 then fire("EveryDays") end
        ticks(30)
    end
    local n = 0
    for _ in pairs(S.records()) do n = n + 1 end
    io.write("day " .. day .. ": " .. n .. " people\n")
    sizes[day] = size(serialize(live))
end
local bad = {}
for id in pairs(HN.disabled) do bad[#bad + 1] = id end
table.sort(bad)
for _, id in ipairs(bad) do H.expect(false, "went wrong on the way: " .. id) end
for i = 1, math.min(#why, 8) do io.write("  error: " .. string.sub(why[i], 1, 300) .. "\n") end
H.expect(#bad == 0, "nothing went wrong in " .. ALL_DAYS .. " days with everything on")
if HN.Spawn ~= nil then
    local sp = HN.Spawn.state()
    io.write("the start: " .. tostring(sp.made) .. " of " .. tostring(sp.want) .. " people in " .. tostring(sp.houses) .. " households; newcomers since: " .. tostring(sp.came or 0) .. "\n")
    -- (this map has 40 houses, and here a game hour is three seconds long: the others have been
    -- through every house before the start is over, so it ends short of its number, as it should)
    H.expect(sp.done == true and (sp.made or 0) >= 10, "the people of the start are there, as many as found a house nobody had been through (" .. tostring(sp.made) .. " of " .. tostring(sp.want) .. ")")
end
io.write("switched on: " .. table.concat(off, " ") .. "\nsave size by day: " .. table.concat(sizes, " ") .. "\n")
table.sort(askedList)
io.write("answered with nothing: " .. table.concat(askedList, " ") .. "\n")
H.done()
