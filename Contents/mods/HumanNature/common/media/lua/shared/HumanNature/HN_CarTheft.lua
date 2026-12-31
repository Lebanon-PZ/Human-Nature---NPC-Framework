local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Grudge = require "HumanNature/HN_Grudge"
local Feud = require "HumanNature/HN_Feud"
local Wheels = require "HumanNature/HN_Wheels"
local Cars = require "HumanNature/HN_Cars"

local Theft = {}
HN.CarTheft = Theft

Theft.ON = true
Theft.YOURS = true
Theft.SIT = 5
Theft.AWAY = 30
Theft.THING = 5
Theft.GONE = 14
Theft.SEE = 25
Theft.HATE = 20
Theft.FIND = 18
Theft.count = { sat = 0, off = 0, thing = 0, yours = 0 }
Theft.last = nil

local floor, sqrt = math.floor, math.sqrt
local function name(rec) return Store.fullName(rec) end
local function did(what, id) Theft.last = { what = what, id = id } end

function Theft.owner(v)
    local id = Wheels.claimed[v:getSqlId()]
    local rec = id ~= nil and Store.get(id) or nil
    if rec == nil or rec.carId ~= v:getSqlId() then return nil end
    return rec
end

function Theft.eyes(owner, player)
    local key, out = Grudge.key(player), {}
    for _, r in ipairs(Cars.mates(owner)) do
        local body, st = HN.RT.bodies[r.id], HN.RT.walkState(r.id)
        if body ~= nil and not st.asleep and st.seesPlayer == true and not Feud.together(r, key)
            and HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) <= Theft.SEE * Theft.SEE then out[#out + 1] = r end
    end
    return out
end
local function mind(owner, player, harm, what, words)
    local eyes, key = Theft.eyes(owner, player), Grudge.key(player)
    for i, r in ipairs(eyes) do
        Grudge.add(r, key, harm, nil, { k = "struck", what = what })
        if i == 1 and words ~= nil and HN.Talk ~= nil then
            HN.tryOnce("cartheft.say", HN.Talk.say, r.id, HN.RT.bodies[r.id], words)
            HN.log(name(r) .. " sees you: " .. what)
        end
        if HN.Folk ~= nil and HN.Folk.saw ~= nil then HN.tryOnce("cartheft.folk", HN.Folk.saw, r, key, "stole") end
    end
    return #eyes
end

function Theft.thing(player, v, what, back)
    local owner = Theft.owner(v)
    if owner == nil or Feud.together(owner, Grudge.key(player)) or HN.CarTrade ~= nil and HN.CarTrade.isLent(v, Grudge.key(player)) then return nil end
    if back then
        for _, r in ipairs(Theft.eyes(owner, player)) do Grudge.mend(r, Grudge.key(player), Theft.THING * 0.7) end
        return "back"
    end
    Theft.count.thing = Theft.count.thing + 1
    did("thing", owner.id)
    return mind(owner, player, Theft.THING, "taking " .. tostring(what) .. " out of their car", "That's our car. Put that back.") > 0 and "seen" or "unseen"
end

local sitting = nil

function Theft.sat(player, v, now)
    local owner = Theft.owner(v)
    if owner == nil or Feud.together(owner, Grudge.key(player)) or HN.CarTrade ~= nil and HN.CarTrade.isLent(v, Grudge.key(player)) then return end
    if sitting == nil or sitting.v ~= v then
        sitting = { v = v, id = owner.id, x = v:getX(), y = v:getY() }
        Theft.count.sat = Theft.count.sat + 1
        did("sat", owner.id)
        sitting.seen = mind(owner, player, Theft.SIT, "sitting at the wheel of their car", "Hey! That's our car. Get out of it.") > 0
    elseif not sitting.off and HN.dist2(v:getX(), v:getY(), sitting.x, sitting.y) > Theft.GONE * Theft.GONE then
        sitting.off = true
        Theft.count.off = Theft.count.off + 1
        local seen = mind(owner, player, Theft.AWAY, "driving off with their car", "Stop! Thief!") > 0 or sitting.seen
        did("off", owner.id)
        HN.log("you drive off with the car of " .. name(owner) .. (seen and ", and they know it was you" or ": nobody saw"))
        if HN.proof ~= nil then HN.proof("you took their car", owner, seen and "seen" or "unseen") end
        if seen then Cars.giveUp(owner, "stolen") end
        v:getModData().hnYours = true
    end
end

function Theft.reason(rec)
    if not Theft.ON or not Theft.YOURS or HN.War ~= nil and HN.War.YOURS.never == true then return false end
    local p = getSpecificPlayer(0)
    if p == nil then return false end
    local key = Grudge.key(p)
    if Feud.together(rec, key) then return false end
    local w = rec.vis ~= nil and HN.Visit ~= nil and HN.Visit.all()[rec.vis.id] or nil
    if w ~= nil and (w.k == "raid" or w.loot ~= nil) then return true end
    return Grudge.level(rec, key) - Grudge.goodLevel(rec, key) >= Theft.HATE and Traits.personality(rec, "kindness") < 65
end
function Theft.free(rec, v)
    if v:getModData().hnYours ~= true then return true end
    if HN.Drive.playerAboard(v) then return false end
    return Theft.reason(rec)
end
function Theft.took(rec, v)
    if v:getModData().hnYours ~= true then return end
    v:getModData().hnYours = nil
    Theft.mine(v, false)
    Theft.count.yours = Theft.count.yours + 1
    did("yours", rec.id)
    HN.log(name(rec) .. " steals a car of yours")
    if HN.proof ~= nil then HN.proof("your car stolen", rec, tostring(v:getScriptName())) end
    Store.houses("stolen")["c" .. v:getSqlId()] = { x = floor(v:getX()), y = floor(v:getY()), s = tostring(v:getScriptName()), by = rec.id, wn = name(rec), at = HN.Places.now() }
    if HN.News ~= nil then
        for id, body in pairs(HN.RT.bodies) do
            local o = Store.get(id)
            if o ~= nil and id ~= rec.id and HN.dist2(body:getX(), body:getY(), v:getX(), v:getY()) <= Theft.SEE * Theft.SEE then
                HN.tryOnce("cartheft.news", HN.News.note, o, "stolen", floor(v:getX()), floor(v:getY()), { who = rec.id, wn = name(rec) })
            end
        end
    end
end
if HN.News ~= nil and HN.News.kinds ~= nil then
    HN.News.kinds.stolen = { stale = 7 * 1440, worth = 6, bend = "place" }
    HN.News.words.stolen = function(p, place) return tostring(p.wn or "Somebody") .. " drove off with a car that wasn't theirs, " .. place .. "." end
end

local function halo(player, key, a)
    if HaloTextHelper ~= nil then HN.tryOnce("cartheft.halo", function() HaloTextHelper.addText(player, a ~= nil and getText(key, a) or getText(key)) end) end
end
Theft.halo = halo

function Theft.mine(v, on)
    local k = "c" .. v:getSqlId()
    if on == false then Store.markHouse("carmine", k, nil) return end
    local q = Store.houses("carmine")[k]
    local x, y = floor(v:getX()), floor(v:getY())
    if q == nil then Store.markHouse("carmine", k, { x = x, y = y }) else q.x, q.y = x, y end
end
function Theft.mineNear(x, y, r)
    if Store.houseCount("carmine") == 0 then return false end
    for _, q in pairs(Store.houses("carmine")) do if x == nil or HN.dist2(q.x, q.y, x, y) <= r * r then return true end end
    return false
end

function Theft.step(now)
    local player = getSpecificPlayer(0)
    if not Theft.ON or player == nil then return end
    local v = player:getVehicle()
    if v ~= nil and v:getDriver() == player then
        Theft.sat(player, v, now)
        if v:getModData().hnYours == true then Theft.mine(v) end
    elseif sitting ~= nil then sitting = nil end
    if Store.houseCount("stolen") > 0 then
        local list = Store.houses("stolen")
        for k, t in pairs(list) do
            if not t.told and HN.dist2(player:getX(), player:getY(), t.x, t.y) <= Theft.FIND * Theft.FIND then
                t.told = true
                local th = Store.get(t.by)
                local seen = th ~= nil and th.ride ~= nil and HN.RT.bodies[t.by] ~= nil
                halo(player, seen and "IGUI_HN_car_stolen_by" or "IGUI_HN_car_stolen", seen and t.wn or nil)
                HN.log("you find your car gone (" .. tostring(t.s) .. ", " .. tostring(t.wn) .. ")")
            end
        end
    end
end

function Theft.reset() sitting = nil end

return Theft
