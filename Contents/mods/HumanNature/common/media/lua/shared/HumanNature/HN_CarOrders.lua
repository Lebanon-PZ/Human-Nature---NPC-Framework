local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Talk = require "HumanNature/HN_Talk"
local Order = require "HumanNature/HN_Order"
local Ride = require "HumanNature/HN_Ride"
local Cars = require "HumanNature/HN_Cars"
local CarJobs = require "HumanNature/HN_CarJobs"
require "HumanNature/HN_Ask"
require "HumanNature/HN_Drive"

local CO = {}
HN.CarOrders = CO

CO.ALL = { "carfuel", "carmend", "carload", "carunload", "carbring", "carpark" }
CO.KINDS = {}
for i = 1, #CO.ALL do
    local k = CO.ALL[i]
    CO.KINDS[k] = true
    Order.KINDS[k] = { risk = -5, one = true, own = true }
    Order.LAST[k] = 300000
end
CO.R = 9
CO.FAR = 80
CO.LEAST = 6
CO.PARK = 12
CO.WALK_MS = 60000
CO.SIT_MS = 20000
CO.last = nil

local floor, max, min = math.floor, math.max, math.min
local function say(rec, body, thought) Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end

local function ours(v, who)
    local o = HN.CarTheft ~= nil and HN.CarTheft.owner(v) or nil
    return o == nil or HN.Feud.together(o, who)
end
function CO.car(player, k)
    local who = HN.Grudge.key(player)
    local sits = player:getVehicle()
    if sits ~= nil and k ~= "carbring" then return not sits:isRemovedFromWorld() and not sits:isBurntOrSmashed() and ours(sits, who) and sits or nil end
    local px, py, dx, dy = player:getX(), player:getY(), player:getForwardDirectionX(), player:getForwardDirectionY()
    local l = Cars.snapshot(HN.now())
    local best, bs = nil, nil
    for i = 1, #l do
        local v = l[i].v
        if not v:isRemovedFromWorld() and not v:isBurntOrSmashed() then
            local x, y = v:getX(), v:getY()
            local d = math.sqrt(HN.dist2(x, y, px, py))
            local s = nil
            if k == "carbring" then
                local o = HN.CarTheft ~= nil and HN.CarTheft.owner(v) or nil
                if d <= CO.FAR and d > CO.LEAST and (v:getModData().hnYours == true or o ~= nil and HN.Feud.together(o, who)) then s = d end
            elseif d <= CO.R and ours(v, who) then
                s = d * (((x - px) * dx + (y - py) * dy) > d * 0.7 and 0.4 or 1)
            end
            if s ~= nil and (bs == nil or s < bs) then best, bs = v, s end
        end
    end
    return best
end

local function tankOf(v)
    local t = v:getPartById("GasTank")
    if t == nil then return nil end
    return t:getContainerContentAmount(), t:getContainerCapacity()
end

function CO.steps(rec, st, v, k)
    if k == "carfuel" then
        local l, cap = tankOf(v)
        if l == nil then return nil, "carfuel" end
        if l >= cap - 1 then return nil, "carfull" end
        if v:getCharacter(0) ~= nil and v:isEngineStarted() then return nil, "carnow" end
        if CarJobs.fullCan(rec) ~= nil then return { { "fuel", "GasTank", nil } } end
        local pump = CarJobs.pumpBy(v)
        if pump ~= nil and CarJobs.powered(pump) then return { { "pump", "GasTank", nil } } end
        local boot, c = HN.Car.boot(v)
        local items = c ~= nil and c:getItems() or nil
        for i = 0, items ~= nil and items:size() - 1 or -1 do
            local it = items:get(i)
            local e = Carry.read(it)
            if e ~= nil and e.fc ~= nil and e.ft == CarJobs.PETROL and (e.fl or 0) > 0 then
                return { { "take", boot, { pick = function(x) return x == it end, heavy = true } }, { "fuel", "GasTank", nil } }
            end
        end
        return nil, "carfuel"
    end
    if k == "carmend" then
        local goes, how = HN.Drive.goes(v, rec, rec.ride ~= nil or HN.Drive.playerAboard(v))
        local steps = CarJobs.plan(rec, st, v, goes, how, HN.now()) or {}
        if CarJobs.can(rec, v, "repair", "Engine", { sits = true }) == true then steps[#steps + 1] = { "repair", "Engine", nil } end
        if #steps > 0 then return steps end
        local engine = v:getPartById("Engine")
        return nil, goes and (engine == nil or engine:getCondition() >= 60) and "carfine" or "carparts"
    end
    local boot, c = HN.Car.boot(v)
    if c == nil then return nil, "carboot" end
    if k == "carload" then
        local list = HN.Larder.spare(rec, HN.Needs.now())
        local steps, room = {}, c:getCapacity() - c:getCapacityWeight()
        for i = 1, #list do
            local w = (list[i].w or 0) + Carry.inside(list[i])
            if w <= room then
                room = room - w
                steps[#steps + 1] = { "put", boot, { e = list[i] } }
            end
        end
        if #steps == 0 then return nil, "carnothing" end
        return steps
    end
    local items, steps, room = c:getItems(), {}, max(0, Carry.limit(rec) - Carry.load(rec))
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local w = it:getUnequippedWeight()
        if w <= room then
            room = room - w
            steps[#steps + 1] = { "take", boot, { pick = function(x) return x == it end } }
        end
    end
    if #steps == 0 then return nil, items:size() == 0 and "carempty" or "carheavy" end
    return steps
end

local function setsOut(v)
    for _, w in pairs(HN.Chauffeur.jobs) do if w.v == v then return true end end
    return false
end
local function atWork(who, v, but)
    local out, l = {}, HN.Party.of(who) or {}
    for i = 1, #l do
        local st = HN.RT.walk[l[i]]
        local o = st ~= nil and st.ord or nil
        if l[i] ~= but and o ~= nil and o.v == v and CO.KINDS[o.k] then out[#out + 1] = l[i] end
    end
    return out
end
function CO.would(rec, st, who, k, player)
    local v, id, r = CO.car(player, k), rec.id, rec.ride
    if v == nil then
        if r ~= nil or k ~= "carbring" and player:getVehicle() ~= nil then return false, "carnow" end
        return false, k == "carbring" and "carwhere" or "carnone"
    end
    if r ~= nil and (Ride.cars[id] ~= v or r.hold or r.crew ~= nil) then return false, "carnow" end
    local c = HN.Drive.of(v)
    if k == "carbring" or k == "carpark" then
        if v:getDriver() ~= nil or Ride.takenBy(v, 0, id) ~= nil or c ~= nil and (r == nil or c.id ~= id) or #atWork(who, v, id) > 0 then return false, "carnow" end
        if HN.Chauffeur.can ~= nil and HN.Chauffeur.can(rec, v) == false then return false, "cardrive" end
        if HN.Drive.goes(v, rec, r ~= nil) ~= true then return false, "cardead" end
        return true
    end
    if c ~= nil or setsOut(v) or not Ride.stands(v) then return false, "carnow" end
    if r ~= nil and HN.CarSiege ~= nil and HN.CarSiege.near(v) then return false, "carnow" end
    local steps, why = CO.steps(rec, st, v, k)
    return steps ~= nil, why
end

function CO.take(o, player)
    o.v, o.px, o.py = CO.car(player, o.k), player:getX(), player:getY()
end

local function over(rec, st, body, thought)
    CO.last = { id = rec.id, k = st.ord ~= nil and st.ord.k or nil, how = thought }
    local v = st.ord ~= nil and st.ord.v or nil
    Order.drop(rec, st)
    if thought ~= nil and (rec.ride == nil or v ~= nil and not v:isRemovedFromWorld() and HN.Drive.playerAboard(v)) then say(rec, body, thought) end
    return true
end
local function drove(rec, st, body)
    local l = HN.Drive.last
    local why = l ~= nil and l.id == rec.id and l.why or "there"
    return over(rec, st, body, why == "there" and "cardone" or why ~= "stopped" and why ~= "taken" and "carnot" or nil)
end

function CO.spot(o, v, front)
    local x, y = o.px, o.py
    if o.k == "carbring" and front ~= nil then x, y = front:getX(), front:getY() end
    if o.k == "carpark" then x, y = v:getX(), v:getY() end
    if o.k == "carpark" then
        local z = floor(v:getZ())
        return Cars.park(floor(x), floor(y), function(a, b) local g = Cars.ground(a, b, z) return g == "street" and "ground" or g == "ground" and "street" or g end, { r = CO.PARK, door = 4 })
    end
    return Cars.parkAt(floor(x), floor(y), floor(v:getZ()), 0, v:getX(), v:getY())
end

function CO.own(body, rec, st, g, now, o, front)
    g.keep = nil
    local v = o.v
    if v == nil or v:isRemovedFromWorld() then return over(rec, st, body, "askno_carnone") end
    if rec.ride ~= nil then return true end
    if o.drove then return drove(rec, st, body) end
    if CarJobs.on[rec.id] ~= nil then return true end
    if o.done ~= nil then return over(rec, st, body, o.done == "done" and "cardone" or "carnot") end
    if o.k ~= "carbring" and o.k ~= "carpark" then
        if o.begun then return over(rec, st, body, "carnot") end
        local steps, why = CO.steps(rec, st, v, o.k)
        if steps == nil then return over(rec, st, body, "askno_" .. why) end
        o.begun = true
        if o.k == "carfuel" and v:isEngineStarted() then v:engineDoShuttingDown() end
        if CarJobs.queue(body, rec, st, v, steps, function(how) o.done = how end) ~= true then return over(rec, st, body, "carnot") end
        return true
    end
    local dx, dy = Ride.doorSpot(v, 0)
    if dx == nil or now - o.at > CO.WALK_MS then return over(rec, st, body, "carnot") end
    local tx, ty = floor(dx), floor(dy)
    if HN.dist2(body:getX(), body:getY(), tx + 0.5, ty + 0.5) > Ride.DOOR * Ride.DOOR then
        if rec.goalX == nil then HN.Goals.go(body, rec, st, g, tx, ty, floor(v:getZ())) end
        return true
    end
    if HN.Drive.enter ~= nil and HN.tryOnce("carorders.enter", HN.Drive.enter, body, rec, st, v, 0, now) == "busy" then return true end
    local x, y = CO.spot(o, v, front)
    if x == nil then return over(rec, st, body, "carnot") end
    local c = HN.Drive.take(body, rec, st, v, Cars.way(v:getX(), v:getY(), x, y), nil, o.k)
    if c == nil then return over(rec, st, body, "carnot") end
    c.endNear = 6
    o.drove = true
    return true
end

local function park(rec, st, body, v, o)
    local Drive, Ch, id = HN.Drive, HN.Chauffeur, rec.id
    if not o.halted then
        o.halted = true
        Ch.halt(id, v)
    elseif Drive.of(v) ~= nil or setsOut(v) then return over(rec, st, body) end
    if not Ride.stands(v) then return end
    if rec.ride.seat ~= 0 then
        if not Ride.wheelFree(v, id) then return over(rec, st, body, "carnot") end
        rec.ride.seat = 0
    end
    local ok, how = Drive.goes(v, rec, true)
    local x, y = nil, nil
    if ok and v:getCharacter(0) == nil then x, y = CO.spot(o, v, nil) end
    if x == nil then return over(rec, st, body, "carnot") end
    rec.ride.drv = true
    local c = Drive.start(id, v, Cars.way(v:getX(), v:getY(), x, y), nil, how, o.k)
    if c == nil then
        rec.ride.drv = nil
        return over(rec, st, body, "carnot")
    end
    c.endNear = 6
    o.drove = true
end

function CO.asked(rec, v, now)
    local st = HN.RT.walk[rec.id]
    local o = st ~= nil and st.ord or nil
    if o == nil or not CO.KINDS[o.k] then return nil end
    local body = HN.RT.bodies[rec.id]
    if body == nil or rec.ride.hold then return nil end
    if o.k == "carbring" or o.k == "carpark" then
        if o.v ~= v then over(rec, st, body)
        elseif o.drove then
            if rec.ride.drv == nil then drove(rec, st, body) end
        elseif o.k == "carpark" then park(rec, st, body, v, o) end
        return nil
    end
    if o.v ~= v or o.begun then over(rec, st, body) return nil end
    if HN.Drive.of(v) ~= nil or setsOut(v) or now - o.at > CO.SIT_MS then over(rec, st, body, "askno_carnow") return nil end
    if not Ride.stands(v) or Ride.stayHook ~= nil and HN.tryOnce("ride.stay", Ride.stayHook, rec, v) == true then return nil end
    return "you asked them to see to the car"
end
function CO.riders(now)
    local out = nil
    for id in pairs(Ride.on) do
        local rec, v = Store.get(id), Ride.cars[id]
        if rec ~= nil and rec.ride ~= nil and v ~= nil and not v:isRemovedFromWorld() then
            local why = CO.asked(rec, v, now)
            if why ~= nil then
                out = out or {}
                out[#out + 1] = { id, why }
            end
        end
    end
    for i = 1, out ~= nil and #out or 0 do
        if HN.tryOnce("ride.alight", Ride.alight, out[i][1], out[i][2]) == true then CarJobs.due[out[i][1]] = nil end
    end
end
do
    local watch = Ride.watch
    Ride.watch = function(now)
        watch(now)
        HN.tryOnce("carorders.riders", CO.riders, now)
    end
end

function CO.callIn(player, v)
    local any = false
    local l = atWork(HN.Grudge.key(player), v, nil)
    for i = 1, #l do
        local rec, st = Store.get(l[i]), HN.RT.walk[l[i]]
        if rec ~= nil and rec.ride == nil then
            CarJobs.stop(l[i], "called away")
            Order.drop(rec, st)
            any = true
        end
    end
    return any
end

local HANDS = { "carfuel", "carmend", "carload", "carunload" }
local function readIn(player, no)
    local v = CO.car(player, "carfuel")
    no.carbring = CO.car(player, "carbring") == nil and "carwhere" or nil
    if v == nil then
        for i = 1, #HANDS do no[HANDS[i]] = "cartheirs" end
        no.carpark = "cartheirs"
        return false
    end
    local on = HN.Drive.of(v) ~= nil or setsOut(v) or not Ride.stands(v)
    for i = 1, #HANDS do no[HANDS[i]] = on and "carnow" or nil end
    if not on then
        local l, cap = tankOf(v)
        if l ~= nil and l >= cap - 1 then no.carfuel = "carfull" elseif v:getCharacter(0) ~= nil and v:isEngineStarted() then no.carfuel = "carengine" end
        local _, c = HN.Car.boot(v)
        if c == nil then no.carload, no.carunload = "carboot", "carboot"
        elseif c:getItems():size() == 0 then no.carunload = "carempty" end
    end
    no.carpark = nil
    if v:getSeat(player) == 0 then no.carpark = "caryou"
    else
        local who, any = HN.Grudge.key(player), false
        local l = HN.Party.of(who) or {}
        for i = 1, #l do
            local rec = Store.get(l[i])
            if not any and rec ~= nil and HN.RT.bodies[l[i]] ~= nil and rec.party ~= nil and rec.party.lost == nil then
                local _, why = CO.would(rec, HN.RT.walkState(l[i]), who, "carpark", player)
                any = why ~= "cardrive"
            end
        end
        if not any then no.carpark = "carwheel" end
    end
    return true
end
function CO.read(player, no)
    if player:getVehicle() ~= nil then return readIn(player, no) end
    local near, mine = CO.car(player, "carfuel"), CO.car(player, "carbring")
    for i = 1, #CO.ALL do
        local k = CO.ALL[i]
        if k == "carbring" then no[k] = mine == nil and "carwhere" or nil
        else no[k] = near == nil and "carnone" or nil end
    end
    if near ~= nil then
        local l, cap = tankOf(near)
        if l ~= nil and l >= cap - 1 then no.carfuel = "carfull" end
        local _, c = HN.Car.boot(near)
        if c == nil then no.carload, no.carunload = "carboot", "carboot"
        elseif c:getItems():size() == 0 then no.carunload = "carempty" end
    end
    return near ~= nil or mine ~= nil
end

return CO
