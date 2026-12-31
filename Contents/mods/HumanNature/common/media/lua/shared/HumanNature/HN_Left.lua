local HN = require "HumanNature/HN_Core"

local Left = {}
HN.Left = Left

Left.FILE = "HumanNature_out.txt"
Left.RANGE = 80
Left.LOADS = 3
Left.MOST = 400
Left.found = nil
Left.count = 0

function Left.world()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and tostring(w:getWorld()) or nil
end

local function read()
    local out = {}
    local store = getModStorage()
    if not store:exists(Left.FILE) then return out end
    local r = store:reader(Left.FILE)
    if r == nil then return out end
    local line = r:readLine()
    while line ~= nil do
        local w, k, x, y, n = string.match(line, "^([^\t]*)\t(%d+)\t(-?%d+)\t(-?%d+)\t(%d+)")
        if w ~= nil then out[#out + 1] = { w, tonumber(k), tonumber(x), tonumber(y), tonumber(n) } end
        line = r:readLine()
    end
    r:close()
    return out
end
local function line(w, k, x, y, n) return w .. "\t" .. string.format("%d", k) .. "\t" .. string.format("%d", math.floor(x)) .. "\t" .. string.format("%d", math.floor(y)) .. "\t" .. string.format("%d", n or 0) .. "\r\n" end

function Left.out(key, x, y)
    if getModStorage == nil or key == nil then return end
    local w = Left.world()
    if w == nil then return end
    local f = getModStorage():appender(Left.FILE)
    if f == nil then return end
    f:write(line(w, key, x, y))
    f:close()
end

function Left.saved()
    if getModStorage == nil then return end
    local w = Left.world()
    if w == nil or not getModStorage():exists(Left.FILE) then return end
    local all = read()
    local f = getModStorage():writer(Left.FILE)
    if f == nil then return end
    for i = 1, #all do if all[i][1] ~= w then f:write(line(all[i][1], all[i][2], all[i][3], all[i][4], all[i][5])) end end
    for k, l in pairs(Left.found or {}) do
        for i = 1, #l do if l[i][3] < Left.LOADS then f:write(line(w, k, l[i][1], l[i][2], l[i][3])) end end
    end
    f:close()
end

function Left.load()
    Left.found, Left.count = nil, 0
    if getModStorage == nil then return 0 end
    local w = Left.world()
    if w == nil then return 0 end
    local n = 0
    local all = read()
    for i = math.max(1, #all - Left.MOST), #all do
        local e = all[i]
        if e[1] == w then
            Left.found = Left.found or {}
            Left.found[e[2]] = Left.found[e[2]] or {}
            local l = Left.found[e[2]]
            l[#l + 1] = { e[3], e[4], e[5] + 1 }
            n = n + 1
        end
    end
    if n > 0 then HN.log("the last game here ended without a save: " .. n .. " bodies were out in the world. Any that were left behind are taken away as the map loads") end
    return n
end

function Left.is(key, x, y)
    local l = Left.found ~= nil and key ~= nil and Left.found[key] or nil
    if l == nil then return false end
    for i = 1, #l do
        if HN.dist2(x, y, l[i][1], l[i][2]) <= Left.RANGE * Left.RANGE then
            table.remove(l, i)
            if #l == 0 then Left.found[key] = nil end
            return true
        end
    end
    return false
end

return Left
