-- common: the squad world (tests/squad_world.lua of the copy) plus a car. Run from the root of the copy.
REAL_TALK = REAL_TALK ~= false
local W = dofile("tests/squad_world.lua")
local H, G = W.H, W.G
local R = { W = W, H = H, G = G }
local EN = dofile("tools/talk.lua").load("writing").text
R.EN = EN
getText = function(k, ...)
    local t = EN[k]
    if t == nil then return k end
    local a = { ... }
    return (string.gsub(t, "%%(%d)", function(n) return tostring(a[n + 0]) end))
end
-- bodies know the calls HN_Ride makes
local extra = {}
local real = createZombie
createZombie = function(...)
    local b = real(...)
    local e = { drawn = true }
    extra[b] = e
    b.__methods.setDoRender = function(_, v) e.drawn = v end
    b.__methods.getDoRender = function() return e.drawn end
    b.__methods.setVehicle = function(_, v) e.car = v end
    b.__methods.getVehicle = function() return e.car end
    return b
end
R.extra = extra
-- one car, 3 x 5 tiles, doors on both sides
function R.car(x, y, seats)
    local c = { x = x, y = y, speed = 0, gone = false, n = seats or 4, sql = 77, chars = {}, locked = {}, open = {} }
    local parts = {}
    c.o = H.java("BaseVehicle", {
        getX = function() return c.x end, getY = function() return c.y end, getZ = function() return 0 end,
        getCurrentSpeedKmHour = function() return c.speed end, isRemovedFromWorld = function() return c.gone end,
        getMaxPassengers = function() return c.n end, isSeatInstalled = function(_, s) return s < c.n end,
        isSeatOccupied = function(_, s) return c.chars[s] ~= nil end, getCharacter = function(_, s) return c.chars[s] end,
        getPassengerArea = function(_, s) return "Seat" .. s end,
        getAreaCenter = function(_, a) local s = tonumber(string.sub(a, 5))
            local side, row = s - math.floor(s / 2) * 2, math.floor(s / 2)
            return { getX = function() return c.x + (side == 0 and -2 or 2) end, getY = function() return c.y - 1 + row end } end,
        isEnterBlocked = function() return false end, isExitBlocked = function() return false end,
        hasRoof = function(_, s) return true end, getSeat = function() return -1 end,
        getPassengerDoor = function(_, s)
            parts[s] = parts[s] or { s = s, getDoor = function() return { isLocked = function() return c.locked[s] == true end, setLocked = function(_, v) c.locked[s] = v end, setOpen = function(_, v) c.open[s] = v end } end }
            return parts[s] end,
        playPartAnim = function() end, playPartSound = function() end, getSqlId = function() return c.sql end,
        getScript = function() return { getPlayerDamageProtection = function() return 1 end } end })
    R.cars[#R.cars + 1] = c
    return c
end
R.cars = {}
local cell = getCell
getCell = function()
    local c = cell()
    return setmetatable({}, { __index = function(_, k)
        if k == "getVehicles" then return function() return { iterator = function() local i = 0 return { hasNext = function() return i < #R.cars end, next = function() i = i + 1 return R.cars[i].o end } end } end end
        if k == "getGridSquare" then return function(_, x, y, z)
            local q = c:getGridSquare(x, y, z)
            if q ~= nil then
                q.__methods.isVehicleIntersecting = function() for i = 1, #R.cars do local v = R.cars[i] if math.abs(x + 0.5 - v.x) < 1.5 and math.abs(y + 0.5 - v.y) < 2.5 then return true end end return false end
                if q.__methods.getMovingObjects == nil then q.__methods.getMovingObjects = function() return { isEmpty = function() return true end, size = function() return 0 end } end end
            end
            return q end end
        return function(_, ...) return c[k](c, ...) end
    end })
end
R.yourCar = nil
-- every file of the mod, taken by the alphabet as the game does (squad_world.lua only has some)
do
    local p = io.popen('dir /b "Contents\\mods\\HumanNature\\common\\media\\lua\\shared\\HumanNature\\HN_*.lua"')
    local files = {}
    for l in p:lines() do files[#files + 1] = string.gsub(string.gsub(l, "%s+$", ""), "%.lua$", "") end
    p:close()
    table.sort(files)
    assert(#files > 60)
    for i = 1, 60 do
        local n, v = debug.getupvalue(G.startSession, i)
        if n == "MODS" then
            for k = #v, 1, -1 do v[k] = nil end
            for k = 1, #files do v[k] = "HumanNature/" .. files[k] end
            R.files = files
        end
        if n == nil then break end
    end
    assert(R.files ~= nil, "MODS")
end
function R.fresh(seed)
    R.cars = {} R.yourCar = nil
    local HN = W.fresh(seed)
    rawget(W.player, "__methods").getVehicle = function() return R.yourCar ~= nil and R.yourCar.o or nil end
    R.HN = HN
    return HN
end
function R.sit(c) R.yourCar = c c.chars[0] = W.player W.you.x, W.you.y, W.you.vx = c.x, c.y, nil end
function R.out(c) R.yourCar = nil c.chars[0] = nil W.you.x, W.you.y = c.x - 2, c.y - 1 end
-- drive the car dx tiles a second for so long (you in it)
function R.drive(c, vx, sec, each)
    c.speed = math.abs(vx) * 3.6
    W.run(sec, function(t) c.x = c.x + vx * 0.25 W.you.x = c.x if each then return each(t) end end)
    c.speed = 0
end
function R.riding(p) return p.rec.ride ~= nil end
function R.errors() local n = 0 for id in pairs(R.HN.disabled) do n = n + 1 io.write("  DISABLED " .. id .. "\n") end return n end
R.log = {}
function R.lines(pat) local out = {} for i = 1, #H.log do if string.find(H.log[i], pat) then out[#out + 1] = H.log[i] end end return out end
return R
