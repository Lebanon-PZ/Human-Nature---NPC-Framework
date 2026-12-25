-- HN_Left.lua (v0.3.3): nobody is left behind as a zombie.
--
-- A survivor's body is a zombie underneath. Before the game saves, every body is taken out of the
-- world and only the person's record is saved (HN_Runtime, OnSave). A game that ends without that
-- (a crash, the power, somebody closing it by force) can leave the bodies in the part of the map
-- it had written already. Next time they stand there as plain zombies in their clothes: Joe,
-- 2026-12-24: "you loaded the world and the survivoprs from the last test were now zombies".
--
-- RT.sweep already knows a zombie in the clothes of somebody in the save. It cannot know the ones
-- who joined the world after the last save: nothing was written down about them. So that is what
-- this does. The moment a body is made, a line goes into a small file of its own, outside the
-- save: which world, what they wear (the game's outfit number), where. A proper save wipes that
-- world's lines, for then every body is out. Lines that are still there when a world is loaded
-- are people who were left behind, and the sweep takes them away as the map round them loads.
--
-- The file: Zomboid/mod_storage/humannature/HumanNature_out.txt, one line a body:
--   <world> TAB <outfit number> TAB <x> TAB <y> TAB <how many times this world was loaded since>
-- Lines of people left behind who have not turned up yet are kept for Left.LOADS loads: the map
-- round them may not have been near you.
--
-- Game calls (javap, 42.23): getModStorage, ModStorage.exists / reader / writer / appender;
-- LuaFileWriter.write / close; BufferedReader.readLine / close; IsoWorld.getWorld.
--
-- Call rate: one line written for each body made; the file read once as a world starts and written
-- once per save. In the sweep (every ten seconds): one compare when nobody was left behind.

local HN = require "HumanNature/HN_Core"

local Left = {}
HN.Left = Left

Left.FILE = "HumanNature_out.txt"
Left.RANGE = 80        -- tiles from where they were made: nobody walks further in one go
Left.LOADS = 3         -- looked for over this many loads of the world
Left.MOST = 400        -- lines kept for a world
Left.found = nil       -- [outfit number] = { { x, y, loads }, ... }: left behind in this world; nil: nobody
Left.count = 0         -- taken away since the session began

function Left.world()
    local w = getWorld ~= nil and getWorld() or nil
    return w ~= nil and tostring(w:getWorld()) or nil
end

-- Every line, as { world, key, x, y, loads }.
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

-- A body has been made. key: RT.outfitKey of what they wear.
function Left.out(key, x, y)
    if getModStorage == nil or key == nil then return end
    local w = Left.world()
    if w == nil then return end
    local f = getModStorage():appender(Left.FILE)
    if f == nil then return end
    f:write(line(w, key, x, y))
    f:close()
end

-- Saved properly: nobody of this world is out.
function Left.saved()
    if getModStorage == nil then return end
    local w = Left.world()
    if w == nil or not getModStorage():exists(Left.FILE) then return end
    local all = read()
    local f = getModStorage():writer(Left.FILE)
    if f == nil then return end
    for i = 1, #all do if all[i][1] ~= w then f:write(line(all[i][1], all[i][2], all[i][3], all[i][4], all[i][5])) end end
    for k, l in pairs(Left.found or {}) do -- (not found yet)
        for i = 1, #l do if l[i][3] < Left.LOADS then f:write(line(w, k, l[i][1], l[i][2], l[i][3])) end end
    end
    f:close()
end

-- A world starts: was anybody left behind in it?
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

-- Is a zombie in these clothes, here, one of those? They are looked for no more after it.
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
