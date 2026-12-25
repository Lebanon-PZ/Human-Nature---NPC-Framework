-- Human Nature: the save. One global ModData root holds every NPC record.
-- The record is the person; the zombie body is only a costume. Nothing is ever
-- written to a body's own ModData.
--
-- Call rate: load() runs once per world load (OnInitGlobalModData, or OnGameStart as
-- a fallback). Writes happen on change only: spawn, despawn, save, goal change, and a
-- position update in the 1-per-second watchdog when the NPC changed tile. The game
-- writes this table to disk only when it saves (GlobalModData.save, after OnSave).

local HN = require "HumanNature/HN_Core"

local Store = {}
HN.Store = Store

Store.ROOT_KEY = "HumanNature"
Store.SCHEMA = 1

local root = nil
local counts

-- One upgrade step per schema version goes here, oldest first. A save made by a newer
-- version of the mod is left untouched and the mod stays off, so nothing gets broken.
local function migrate(r)
    if r.schema == nil then
        r.schema = Store.SCHEMA
        r.nextId = 1
        r.npcs = {}
        HN.log("new save root, schema " .. tostring(Store.SCHEMA))
        return true
    end
    if type(r.schema) ~= "number" then
        HN.log("save root has a bad schema value; Human Nature stays off for this world")
        return false
    end
    if r.schema > Store.SCHEMA then
        HN.log("save was made by a newer Human Nature (schema " .. tostring(r.schema) ..
            "); stays off so it is not damaged")
        return false
    end
    -- Future steps, for example:
    -- if r.schema == 1 then <upgrade records>; r.schema = 2 end
    if r.npcs == nil then r.npcs = {} end
    if r.nextId == nil then r.nextId = 1 end
    return true
end

function Store.load()
    local r = ModData.getOrCreate(Store.ROOT_KEY)
    if r == nil or not migrate(r) then
        root = nil
        return false
    end
    root = r
    counts = {}
    return true
end

function Store.ready()
    return root ~= nil
end

function Store.schema()
    if root == nil then return nil end
    return root.schema
end

function Store.records()
    return root.npcs
end

function Store.get(id)
    if root == nil then return nil end
    return root.npcs[id]
end

function Store.count()
    if root == nil then return 0 end
    local n = 0
    for _ in pairs(root.npcs) do n = n + 1 end
    return n
end

-- (v0.2.103) Houses, kept once for the world and saved: "gone", those a far survivor has been
-- through or is on the way to (HN_Paper): house id -> the day. (v0.2.104) "real", those where
-- the game has filled a cupboard for somebody in person: what is in there is in the world, so
-- nobody loots them on paper. counts: asking whether there are any costs one compare.
counts = {}
function Store.houses(what)
    if root == nil then return {} end
    if root[what] == nil then root[what] = {} end
    return root[what]
end
function Store.recount(what) counts[what] = nil end -- (v0.3.32: written into by hand, HN_Base)
function Store.houseCount(what)
    if root == nil or root[what] == nil then return 0 end
    if counts[what] == nil then
        local n = 0
        for _ in pairs(root[what]) do n = n + 1 end
        counts[what] = n
    end
    return counts[what]
end
-- day nil: take it off the list.
function Store.markHouse(what, b, day)
    local t = Store.houses(what)
    if (t[b] == nil) ~= (day == nil) then counts[what] = nil end
    t[b] = day
end

-- Ids are strings ("n1", "n2", ...) so the table is never a sparse array, and they
-- are never reused, so a reload can never make a new person out of an old one.
function Store.newId()
    local n = math.floor(root.nextId)
    root.nextId = n + 1
    return "n" .. tostring(n)
end

function Store.add(rec)
    root.npcs[rec.id] = rec
end

function Store.remove(id)
    root.npcs[id] = nil
end

-- Tile position only. Returns true when it changed.
function Store.setPos(rec, x, y, z)
    local tx = math.floor(x)
    local ty = math.floor(y)
    local tz = math.floor(z)
    if rec.x == tx and rec.y == ty and rec.z == tz then return false end
    rec.x = tx
    rec.y = ty
    rec.z = tz
    return true
end

function Store.fullName(rec)
    return tostring(rec.first) .. " " .. tostring(rec.last)
end

return Store
