local HN = require "HumanNature/HN_Core"

local Store = {}
HN.Store = Store

Store.ROOT_KEY = "HumanNature"
Store.SCHEMA = 1

local root = nil
local counts

local function migrate(r)
    if r.schema == nil then
        r.schema = Store.SCHEMA
        r.nextId = 1
        r.npcs = {}
        HN.log("new save root, schema " .. tostring(Store.SCHEMA))
        return true
    end
    if type(r.schema) ~= "number" then
        HN.say("save root has a bad schema value; Human Nature stays off for this world")
        return false
    end
    if r.schema > Store.SCHEMA then
        HN.say("save was made by a newer Human Nature (schema " .. tostring(r.schema) ..
            "); stays off so it is not damaged")
        return false
    end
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

function Store.ranAt(now)
    if root == nil then return nil end
    if now ~= nil then root.ranAt = now end
    return root.ranAt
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

counts = {}
function Store.houses(what)
    if root == nil then return {} end
    if root[what] == nil then root[what] = {} end
    return root[what]
end
function Store.recount(what) counts[what] = nil end
function Store.houseCount(what)
    if root == nil or root[what] == nil then return 0 end
    if counts[what] == nil then
        local n = 0
        for _ in pairs(root[what]) do n = n + 1 end
        counts[what] = n
    end
    return counts[what]
end
function Store.markHouse(what, b, day)
    local t = Store.houses(what)
    if (t[b] == nil) ~= (day == nil) then counts[what] = nil end
    t[b] = day
end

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
