local HN = require "HumanNature/HN_Core"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"

local Fuel = {}
HN.Fuel = Fuel

Fuel.ON = true
Fuel.PETROL = "Petrol"
Fuel.KG = 0.75
Fuel.TRIPS = 2
Fuel.SCARCE = 1.5
Fuel.PULL = 0.5
Fuel.MARGIN = 1
Fuel.TRUST = 0.7
Fuel.HAUL = 0.6
Fuel.HOME = 0.5
Fuel.THIRST = 12
Fuel.DRY = 30
Fuel.STRAND = 28
Fuel.CHANCE = 10
Fuel.GREY = 4
Fuel.STATION = { fuel = 0.4, trade = 12, deny = 6, cars = 8, road = 10, open = 6, folk = 3 }

local min, max, floor = math.min, math.max, math.floor

function Fuel.takes(e)
    if e == nil or e.fc == nil or e.sl then return 0 end
    local have = e.fl or 0
    if have <= 0.001 then return e.fc end
    if e.ft == Fuel.PETROL then return max(0, e.fc - have) end
    return 0
end
function Fuel.cans(rec)
    local list, room, held = {}, 0, 0
    Carry.best(rec, function(e)
        local r = Fuel.takes(e)
        local p = e.ft == Fuel.PETROL and (e.fl or 0) or 0
        if r > 0 or p > 0 then
            list[#list + 1] = e
            room, held = room + r, held + p
        end
        return nil
    end)
    return list, room, held
end
function Fuel.room(rec) local _, r = Fuel.cans(rec) return r end
function Fuel.held(rec) local _, _, h = Fuel.cans(rec) return h end

function Fuel.reserve(rec, o)
    local want = 2 * (o.trip or 0) * (o.perTile or 0.0133) * Fuel.TRIPS * max(1, o.cars or 1)
    want = want * (1 + (Fuel.SCARCE - 1) * (o.dry or 0)) * (0.7 + Traits.personality(rec, "caution") / 166)
    if want <= 0 then return 0, 0 end
    return Fuel.PULL * math.exp(-(o.have or 0) / want), want
end

Fuel.DEAR = { none = 0.6, dry = 1.4, plenty = 40 }
function Fuel.dear(list)
    local cars, litres = 0, 0
    for i = 1, #list do
        local r = list[i]
        if r.car ~= nil then
            cars = cars + 1
            litres = litres + (HN.Wheels.tank(r.car))
        elseif r.carId ~= nil then
            cars = cars + 1
            local v = HN.Cars ~= nil and HN.Cars.find(r.carId) or nil
            local tank = v ~= nil and v:getPartById("GasTank") or nil
            litres = litres + (tank ~= nil and tank:getContainerContentAmount() or 20)
        end
        litres = litres + Fuel.held(r)
    end
    if cars == 0 then return Fuel.DEAR.none end
    return 1 + Fuel.DEAR.dry * math.exp(-2.5 * litres / (cars * Fuel.DEAR.plenty))
end

function Fuel.bring(rec, o)
    local need = (o.tiles or 0) * (o.perTile or 0.0133) * max(1, o.cars or 1)
    local want = need * (1 + Fuel.MARGIN * (1 - (o.sure or 0.5))) - (o.tank or 0)
    want = want * (1 - Fuel.TRUST * (o.station or 0))
    if want <= 0 then return 0 end
    local room = o.room or want
    local kg = o.kg ~= nil and o.kg * (1 - Fuel.HAUL * (o.haul or 0)) / Fuel.KG or want
    local home = o.home ~= nil and o.home * (o.away and 1 or Fuel.HOME) or want
    return max(0, floor(min(want, room, kg, home) * 10 + 0.5) / 10)
end

function Fuel.forWhat(rec, st, o, now)
    local w = (o.thirst or 0) * Fuel.THIRST + Fuel.DRY * (1 - min(1, o.water or 0)) * (o.waterWay and 0.4 or 1)
    local f = (o.stranded or 0) * Fuel.STRAND + (o.chance and Fuel.CHANCE or 0)
    if (o.spare or 0) < 1 and ((o.thirst or 0) >= 1 or (o.water or 0) < 1) then return "water", w, f end
    local line = st ~= nil and Grey.line(rec, st, "fuel.what", Fuel.GREY, now or HN.now()) or 0
    if w - f > Fuel.GREY + line then return "water", w, f end
    if f - w > Fuel.GREY + line and (o.spare or 0) >= 1 then return "petrol", w, f end
    return "keep", w, f
end

function Fuel.draw(pump, want)
    local got = max(0, min(pump or 0, want or 0))
    return got, (pump or 0) - got
end

function Fuel.station(rec, x, y, has)
    local News = HN.News
    if News == nil then return nil end
    Fuel.join()
    return News.note(rec, has and "fuel" or "dry", x, y)
end
function Fuel.dryShare(rec, now)
    local l, n, dry = rec.news, 0, 0
    for i = 1, l ~= nil and #l or 0 do
        if not l[i].f and (l[i].k == "fuel" or l[i].k == "dry") then
            n = n + 1
            if l[i].k == "dry" then dry = dry + 1 end
        end
    end
    if n == 0 then return 0.5 end
    return dry / n
end

function Fuel.stationWorth(o)
    local S = Fuel.STATION
    local p = {}
    p.fuel = min(40, (o.litres or 0) * S.fuel * min(1, (o.cars or 0) + 0.25))
    p.trade = min(3, o.buyers or 0) * S.trade
    p.deny = min(3, o.rivals or 0) * S.deny
    p.cars = min(3, o.cars or 0) * S.cars
    p.road = o.road and S.road or 0
    p.open = (o.open or 0) * S.open * max(1, 4 - (o.folk or 1))
    p.folk = max(0, (o.folk or 1) - 1) * S.folk
    return p.fuel + p.trade + p.deny + p.cars + p.folk - p.road - p.open, p
end

function Fuel.join()
    local News = HN.News
    if News == nil or News.fuelJoined then return end
    News.fuelJoined = true
    News.kinds.fuel = { stale = 6 * 1440, worth = 5, bend = "place" }
    News.kinds.dry = { stale = 30 * 1440, worth = 3, bend = "place" }
    News.words.fuel = function(p, place) return "The pumps " .. place .. " still give petrol." end
    News.words.dry = function(p, place) return "The petrol station " .. place .. " is dry." end
end
Fuel.join()
if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(function() HN.tryOnce("fuel.join", Fuel.join) end) end

return Fuel
