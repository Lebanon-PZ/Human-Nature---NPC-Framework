local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Ride = require "HumanNature/HN_Ride"
require "HumanNature/HN_Drive"
require "HumanNature/HN_Roads"
require "HumanNature/HN_Party"
require "HumanNature/HN_Thread"
require "HumanNature/HN_Wheels"

local Ch = {}
HN.Chauffeur = Ch

Ch.ON = true
Ch.MOST = 60000
Ch.COST = { road = 1, town = 30, open = 18, water = 400 }
Ch.PAD = 60
Ch.WORK_MS = 3
Ch.NEAR_ROAD = 6
Ch.SNAP = 22
Ch.END_NEAR = 14
Ch.NO_ROAD = 300
Ch.OFF_STREET = 60
Ch.MARKS = 12
Ch.THERE = 30
Ch.can, Ch.changed = nil, nil
Ch.jobs = {}
Ch.said = {}
Ch.cant = {}
Ch.swaps = {}
Ch.last = nil
Ch.count = { wheel = 0, go = 0, noway = 0, stop = 0, swap = 0, cant = 0 }

local function did(what, id, more)
    Ch.last = { what = what, id = id, more = more }
    if Ch.count[what] ~= nil then Ch.count[what] = Ch.count[what] + 1 end
    if Ch.changed ~= nil then HN.tryOnce("chauffeur.changed", Ch.changed, what, id, more) end
end
local function name(rec) return Store.fullName(rec) end

local function with(rec, player)
    local p = rec.party
    if p == nil or HN.Party == nil then return false end
    local front = HN.Party.front(p.w)
    return front == player
end

function Ch.riders(player, v)
    local out = {}
    for id in pairs(Ride.on) do
        local rec = Store.get(id)
        if rec ~= nil and rec.ride ~= nil and Ride.cars[id] == v and with(rec, player) then
            if rec.ride.seat == 0 then table.insert(out, 1, id) else out[#out + 1] = id end
        end
    end
    return out
end

function Ch.driverOf(player)
    local v = player ~= nil and player:getVehicle() or nil
    if v == nil then return nil end
    local l = Ch.riders(player, v)
    local rec = l[1] ~= nil and Store.get(l[1]) or nil
    if rec == nil or rec.ride.seat ~= 0 then return nil, nil, v end
    return l[1], rec, v
end

function Ch.wheel(v, id)
    if not Ch.ON then return false end
    local rec = Store.get(id)
    if rec == nil or rec.party == nil or HN.Party == nil then return false end
    local front = HN.Party.front(rec.party.w)
    if front == nil or front.getVehicle == nil or Ride.carOf(front, nil) ~= v then return false end
    if front:getVehicle() == v and v:getSeat(front) == 0 then return false end
    if Ch.can ~= nil and HN.tryOnce("chauffeur.can", Ch.can, rec, v) == false then return false end
    return true
end
Ride.wheelHook = Ch.wheel

function Ch.marks(player)
    local md = player:getModData()
    md.HumanNatureMarks = md.HumanNatureMarks or {}
    return md.HumanNatureMarks
end

function Ch.mark(player, text, x, y)
    text = text ~= nil and string.gsub(string.gsub(tostring(text), "^%s+", ""), "%s+$", "") or ""
    if text == "" then return nil, "name" end
    if #text > 28 then text = string.sub(text, 1, 28) end
    local l = Ch.marks(player)
    for i = 1, #l do
        if l[i].n == text then l[i].x, l[i].y = math.floor(x), math.floor(y) return true end
    end
    if #l >= Ch.MARKS then return nil, "full" end
    l[#l + 1] = { n = text, x = math.floor(x), y = math.floor(y) }
    return true
end

function Ch.unmark(player, text)
    local l = Ch.marks(player)
    for i = #l, 1, -1 do if l[i].n == text then table.remove(l, i) return true end end
    return false
end

Ch.OF = 600
Ch.KNOWN = 330
function Ch.heard(text)
    if type(text) ~= "string" then return end
    local T = HN.Air ~= nil and HN.Air.TOWNS or {}
    local told = nil
    for i = 1, #T do
        if string.find(text, T[i][1], 1, true) ~= nil then
            told = told or Store.houses("towntold")
            if told[T[i][1]] == nil then Store.markHouse("towntold", T[i][1], true) end
        end
    end
end
local function townOf(x, y)
    local T, best, bd = HN.Air ~= nil and HN.Air.TOWNS or {}, nil, Ch.OF * Ch.OF
    for i = 1, #T do
        local d = HN.dist2(x, y, T[i][2], T[i][3])
        if d < bd then best, bd = T[i][1], d end
    end
    return best
end
function Ch.knows(rec)
    local out = {}
    local function add(x, y) local n = x ~= nil and y ~= nil and townOf(x, y) or nil if n ~= nil then out[n] = true end end
    if rec == nil then return out end
    if rec.home ~= nil then add(rec.home.x, rec.home.y) end
    for i = 1, rec.news ~= nil and #rec.news or 0 do if not rec.news[i].f then add(rec.news[i].x, rec.news[i].y) end end
    return out
end
function Ch.knownTown(t, them)
    if Store.houses("towntold")[t[1]] ~= nil or them ~= nil and them[t[1]] then return true end
    if WorldMapVisited == nil then return false end
    local r, q = Ch.OF, Ch.KNOWN
    return HN.tryOnce("chauffeur.map", function()
        local m = WorldMapVisited.getInstance()
        return m:isVisited(t[2] - r, t[3] - r, t[2] + r, t[3] + r) or m:isKnown(t[2] - q, t[3] - q, t[2] + q, t[3] + q)
    end) == true
end

function Ch.places(player)
    local out = {}
    local px, py = player:getX(), player:getY()
    local function far(x, y) return HN.dist2(px, py, x, y) > Ch.THERE * Ch.THERE end
    local l = Ch.marks(player)
    for i = 1, #l do
        if far(l[i].x, l[i].y) then out[#out + 1] = { name = l[i].n, x = l[i].x, y = l[i].y, kind = "mark" } end
    end
    local Base, Grudge = HN.Base, HN.Grudge
    if Base ~= nil and Base.of ~= nil and Grudge ~= nil then
        local ids = HN.tryOnce("chauffeur.bases", Base.of, Grudge.key(player)) or {}
        for i = 1, #ids do
            local b = Base.get(ids[i])
            if b ~= nil and b.x ~= nil and far(b.x, b.y) then out[#out + 1] = { name = b.n or "Base", x = b.x, y = b.y, kind = "base" } end
        end
    end
    local towns = {}
    local T = HN.Air ~= nil and HN.Air.TOWNS or {}
    local id = Ch.driverOf(player)
    local them = id ~= nil and Ch.knows(Store.get(id)) or nil
    for i = 1, #T do
        if far(T[i][2], T[i][3]) and Ch.knownTown(T[i], them) then towns[#towns + 1] = { name = T[i][1], x = T[i][2], y = T[i][3], kind = "town", d = HN.dist2(px, py, T[i][2], T[i][3]) } end
    end
    table.sort(towns, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.name < b.name end)
    for i = 1, #towns do out[#out + 1] = towns[i] end
    return out
end

function Ch.home(player)
    local l = Ch.places(player)
    for i = 1, #l do if l[i].kind == "base" then return l[i] end end
    return nil
end

function Ch.hasBase(player)
    local ids = HN.Base ~= nil and HN.Base.of ~= nil and HN.tryOnce("chauffeur.bases", HN.Base.of, HN.Grudge.key(player)) or nil
    return ids ~= nil and #ids > 0
end

local function clear(id)
    if Ch.cant[id] == nil then return end
    Ch.cant[id] = nil
    did("clear", id)
end

function Ch.over(c, why)
    if c.forYou and c.out and why == "there" and Ch.sayHook ~= nil then HN.tryOnce("chauffeur.say", Ch.sayHook, c.id, "rideclear") end
    if not c.forYou or why == "there" or why == "taken" or why == "stopped" or why == "gone" or why == "edge" then return end
    local rec = Store.get(c.id)
    if rec == nil then return end
    Ch.cant[c.id] = { why = why, v = c.v, at = HN.now() }
    did("cant", c.id, why)
    HN.log(name(rec) .. " cannot get you through (" .. tostring(why) .. "): they stop, and it is yours to drive")
    if HN.proof ~= nil then HN.proof("could not get through", rec, tostring(why)) end
    if Ch.sayHook ~= nil then HN.tryOnce("chauffeur.say", Ch.sayHook, c.id, why == "dry" and "ridenofuel" or why == "engine" and "ridenoengine" or "ridetakeover") end
end
do
    local over = HN.Drive.over
    HN.Drive.over = function(c, why)
        if over ~= nil then over(c, why) end
        HN.tryOnce("chauffeur.over", Ch.over, c, why)
    end
end

function Ch.halt(id, v)
    Ch.jobs[id] = nil
    clear(id)
    if HN.Drive.of(v) ~= nil then HN.Drive.stop(v, "stopped") end
end
local function callIn(player, v) return HN.CarOrders ~= nil and HN.tryOnce("chauffeur.callIn", HN.CarOrders.callIn, player, v) == true end

function Ch.go(player, dest)
    if not Ch.ON then return nil, "off" end
    local id, rec, v = Ch.driverOf(player)
    if id == nil then return nil, "nodriver" end
    clear(id)
    local ok, how = HN.Drive.goes(v, rec, true)
    if not ok then
        Ch.said[id] = { ok = false, why = how }
        did("noway", id, how)
        return nil, how
    end
    local sx, sy = v:getX(), v:getY()
    if HN.dist2(sx, sy, dest.x, dest.y) <= 64 then
        Ch.said[id] = { ok = false, why = "there" }
        return nil, "there"
    end
    local Roads = HN.Roads
    local ax, ay = Roads.nearRoad(sx, sy, Ch.NEAR_ROAD)
    local bx, by = Roads.nearRoad(dest.x, dest.y, Ch.NEAR_ROAD)
    if dest.kind == "town" and bx ~= nil then dest = { x = bx, y = by, name = dest.name, kind = "town" } end
    local function rough() return Roads.plan(ax or sx, ay or sy, bx or dest.x, by or dest.y, { cost = Ch.COST, pad = Ch.PAD, most = Ch.MOST, every = 1 }) end
    local St = HN.Streets
    local job = St ~= nil and HN.tryOnce("chauffeur.streets", St.plan, sx, sy, dest.x, dest.y) or nil
    local exact = job ~= nil and not job.done and job.sd <= Ch.OFF_STREET
    if not exact then job = rough() end
    Ch.jobs[id] = { job = job, exact = exact, rough = rough, v = v, dest = { x = dest.x, y = dest.y, name = dest.name, kind = dest.kind }, how = how, at = HN.now(), player = player, called = callIn(player, v) }
    Ch.said[id] = { ok = true }
    HN.log(name(rec) .. " works out the way to " .. tostring(dest.name or (math.floor(dest.x) .. "," .. math.floor(dest.y))) .. " for you")
    return true
end

local function setOut(id, w)
    local rec, v = Store.get(id), w.v
    if rec == nil or rec.ride == nil or rec.ride.seat ~= 0 or Ride.cars[id] ~= v or v:isRemovedFromWorld() then return end
    local Drive, j = HN.Drive, w.job
    local sx, sy = v:getX(), v:getY()
    local d = math.sqrt(HN.dist2(sx, sy, w.dest.x, w.dest.y))
    if (j.path == nil or j.straight) and d > Ch.NO_ROAD then
        Ch.said[id] = { ok = false, why = "noroad" }
        did("noway", id, "noroad")
        HN.log(name(rec) .. " knows no road to " .. tostring(w.dest.name) .. " (" .. math.floor(d) .. " tiles)")
        if Ch.sayHook ~= nil then HN.tryOnce("chauffeur.say", Ch.sayHook, id, "ridenoroad") end
        return
    end
    local path, onto = { sx, sy }, nil
    if w.exact then path, onto = HN.Streets.from(j, sx, sy)
    elseif j.path ~= nil and not j.straight then
        for i = 1, #j.path, 2 do
            local x, y = j.path[i] + 0.5, j.path[i + 1] + 0.5
            if #path > 2 or HN.dist2(x, y, sx, sy) > 100 then path[#path + 1], path[#path + 2] = x, y end
        end
    end
    if not w.exact then path[#path + 1], path[#path + 2] = math.floor(w.dest.x) + 0.5, math.floor(w.dest.y) + 0.5 end
    HN.dlog("CHAUFFEUR way: " .. table.concat(path, " ") .. " | road share " .. tostring(j.road) .. ", straight " .. tostring(j.straight) .. ", " .. tostring(j.n) .. " squares looked at")
    local on = Drive.of(v)
    if on ~= nil then Drive.stop(v, "stopped") end
    rec.ride.drv = true
    local c, why = Drive.start(id, v, path, nil, w.how, "you", w.exact and { exact = true, onto = onto } or { endNear = Ch.END_NEAR, snap = Ch.SNAP })
    if c == nil then
        rec.ride.drv = nil
        Ch.said[id] = { ok = false, why = tostring(why) }
        did("noway", id, why)
        HN.log(name(rec) .. " cannot drive you: " .. tostring(why))
        return
    end
    c.forYou, c.dest, c.called = true, w.dest, w.called or nil
    if c.exact and w.dest.kind == "base" then c.park = { x = w.dest.x, y = w.dest.y, short = 0 } end
    did("go", id, w.dest)
    if HN.proof ~= nil then HN.proof("drives you", rec, tostring(w.dest.name or "a spot on the map") .. ", " .. math.floor(d) .. " tiles off") end
    HN.log(name(rec) .. " drives you to " .. tostring(w.dest.name) .. " (" .. (#path / 2 - 1) .. " leg(s), " .. math.floor(d) .. " tiles as the crow flies)")
    local short = false
    HN.tryOnce("chauffeur.tank", function()
        local tank = v:getPartById("GasTank")
        short = tank ~= nil and (j.len or d) * Drive.perTile() > tank:getContainerContentAmount()
    end)
    c.shortTank = short or nil
    if Ch.sayHook ~= nil then HN.tryOnce("chauffeur.say", Ch.sayHook, id, short and "ridelowfuel" or "rideonway") end
end

function Ch.work(now)
    for id, w in pairs(Ch.jobs) do
        local t0, ready = getTimestampMs(), false
        repeat ready = (w.exact and HN.Streets or HN.Roads).work(w.job) until ready or getTimestampMs() - t0 >= Ch.WORK_MS
        if ready and w.exact and w.job.path == nil then w.exact, w.job, ready = false, w.rough(), false end
        if ready then
            Ch.jobs[id] = nil
            HN.tryOnce("chauffeur.setOut", setOut, id, w)
        elseif now - w.at > 60000 then
            Ch.jobs[id] = nil
        end
    end
end

Ch.OUT_FAR = 240
Ch.OUT_SEES = 45
Ch.OUT_WAIT_S, Ch.OUT_NEAR = 6, 14
Ch.WANT_MS = 45000
Ch.wanted = {}
local function deadBy(v)
    local out, x, y, z = {}, v:getX(), v:getY(), math.floor(v:getZ())
    local n, zx, zy, zz, zo = HN.Flee.zombies()
    for i = 1, n do
        if zz[i] == z and HN.dist2(zx[i], zy[i], x, y) <= Ch.OUT_SEES * Ch.OUT_SEES then out[#out + 1] = { zo[i], zx[i], zy[i] } end
    end
    return out
end
local function late(player, v)
    local l = HN.Party ~= nil and HN.Party.of(HN.Grudge.key(player)) or {}
    for i = 1, #l do
        local r, b = Store.get(l[i]), HN.RT.bodies[l[i]]
        if r ~= nil and b ~= nil and r.ride == nil and r.party ~= nil and r.party.lost == nil and r.party.stay == nil and HN.RT.walkState(l[i]).rideNo ~= v
            and HN.dist2(b:getX(), b:getY(), v:getX(), v:getY()) <= Ch.OUT_NEAR * Ch.OUT_NEAR then return true end
    end
    return false
end
local awaited = HN.Drive.awaited
HN.Drive.awaited = function(c, rec)
    if awaited(c, rec) then return true end
    if not c.forYou or not (c.called or c.out) or rec.party == nil then return false end
    local front, fr = HN.Party.front(rec.party.w)
    return front ~= nil and fr == nil and late(front, c.v)
end
function Ch.does(player, what)
    if not Ch.ON then return nil, "off" end
    local id, rec, v = Ch.driverOf(player)
    if v == nil then return nil, "nocar" end
    if v:getSeat(player) == 0 then return nil, "you" end
    if id == nil then
        if #Ch.riders(player, v) == 0 then return nil, "nodriver" end
        Ch.wanted[player] = { v = v, what = what, at = HN.now() }
        return true
    end
    Ch.wanted[player] = nil
    if what == "home" then
        local home = Ch.home(player)
        if home == nil then return nil, "base" end
        if HN.Drive.of(v) ~= nil then HN.Drive.stop(v, "stopped") end
        return Ch.go(player, home)
    end
    Ch.jobs[id] = nil
    clear(id)
    local ok, how = HN.Drive.goes(v, rec, true)
    if not ok then
        did("noway", id, how)
        Ch.sayHook(id, how == "fuel" and "ridenofuel" or how == "battery" and "ridenobattery" or "ridenoengine")
        return nil, how
    end
    if HN.Drive.of(v) ~= nil then HN.Drive.stop(v, "stopped") end
    local list = deadBy(v)
    local done, c = HN.CarSiege.away(v, rec, list, HN.now(), Ch.OUT_FAR)
    if done ~= true then return nil, c end
    c.forYou, c.out = true, true
    c.dest = { x = c.path[#c.path - 1], y = c.path[#c.path] }
    if callIn(player, v) or late(player, v) then c.boarding, c.boardS = true, Ch.OUT_WAIT_S end
    did("out", id, #list)
    HN.log(name(rec) .. " gets you out of here (" .. #list .. " of the dead about)")
    Ch.sayHook(id, "rideout")
    return true
end
function Ch.canGo(player, v)
    local l = HN.Party ~= nil and HN.Party.of(HN.Grudge.key(player)) or {}
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil and (HN.Drive.goes(v, r, r.ride ~= nil and Ride.cars[l[i]] == v)) == true then return true end
    end
    return false
end
function Ch.callOut(player, what)
    if not Ch.ON or player:getVehicle() ~= nil then return Ch.does(player, what) end
    local v = HN.CarOrders ~= nil and HN.CarOrders.car(player, "carfuel") or nil
    if v == nil then return nil, "nocar" end
    Ch.wanted[player] = { v = v, what = what, at = HN.now() }
    did("called", nil, what)
    return true
end
do
    local own = Ride.carOf
    function Ride.carOf(front, fr)
        local v = own(front, fr)
        if v == nil and fr == nil and front ~= nil and Ch.wanted[front] ~= nil then
            local w = Ch.wanted[front]
            if not w.v:isRemovedFromWorld() and HN.now() - w.at <= Ch.WANT_MS then return w.v end
        end
        return v
    end
end
local function wants(now)
    for p, w in pairs(Ch.wanted) do
        local v = p:getVehicle()
        if w.v:isRemovedFromWorld() or now - w.at > Ch.WANT_MS or p:isDead() or v ~= nil and v ~= w.v then Ch.wanted[p] = nil
        elseif v ~= nil and v:getSeat(p) == 0 then Ch.wanted[p] = nil
        elseif v ~= nil and Ch.driverOf(p) ~= nil then HN.tryOnce("chauffeur.does", Ch.does, p, w.what) end
    end
end

function Ch.stop(player)
    local id, rec, v = Ch.driverOf(player)
    if id == nil then return nil, "nodriver" end
    Ch.halt(id, v)
    did("stop", id)
    return true
end

local function seatFor(v, player, notSeat)
    for s = 1, v:getMaxPassengers() - 1 do
        if s ~= notSeat and v:isSeatInstalled(s) and v:getCharacter(s) == nil and not v:isSeatOccupied(s) and Ride.takenBy(v, s, nil) == nil then return s end
    end
    return nil
end

local function swapNow(player, v)
    local seat = v:getSeat(player)
    local id, rec = Ch.driverOf(player)
    if id ~= nil then
        clear(id)
        rec.ride.drv = nil
        rec.ride.seat = seat
        v:switchSeat(player, 0)
        if triggerEvent ~= nil then triggerEvent("OnSwitchVehicleSeat", player) end
        HN.log("you take the wheel, and " .. name(rec) .. " moves over to seat " .. seat)
        did("swap", id, "you")
        return true
    end
    if seat ~= 0 then return nil, "nodriver" end
    local l = Ch.riders(player, v)
    for i = 1, #l do
        local r = Store.get(l[i])
        if Ch.can == nil or HN.tryOnce("chauffeur.can", Ch.can, r, v) ~= false then
            local to = r.ride.seat
            r.ride.seat = 0
            v:switchSeat(player, to)
            if triggerEvent ~= nil then triggerEvent("OnSwitchVehicleSeat", player) end
            HN.log(name(r) .. " takes the wheel, and you move over to seat " .. to)
            did("swap", l[i], "they")
            return true
        end
    end
    return nil, "nobody"
end

function Ch.swap(player)
    local v = player ~= nil and player:getVehicle() or nil
    if v == nil then return nil, "nocar" end
    local id = Ch.driverOf(player)
    if id == nil and v:getSeat(player) ~= 0 then return nil, "nodriver" end
    if id == nil and #Ch.riders(player, v) == 0 then return nil, "nobody" end
    if id ~= nil then
        Ch.jobs[id] = nil
        if HN.Drive.of(v) ~= nil then HN.Drive.stop(v, "stopped") end
    end
    if Ride.stands(v) then return swapNow(player, v) end
    Ch.swaps[#Ch.swaps + 1] = { player = player, v = v, at = HN.now() }
    return true
end

function Ch.watch(now)
    if not Ch.ON then return end
    wants(now)
    for i = #Ch.swaps, 1, -1 do
        local s = Ch.swaps[i]
        if s.player:getVehicle() ~= s.v or now - s.at > 15000 then table.remove(Ch.swaps, i)
        elseif Ride.stands(s.v) then
            table.remove(Ch.swaps, i)
            HN.tryOnce("chauffeur.swap", swapNow, s.player, s.v)
        end
    end
    for id, w in pairs(Ch.cant) do
        local rec = Store.get(id)
        if rec == nil or rec.ride == nil or Ride.cars[id] ~= w.v or w.v:isRemovedFromWorld() or w.v:getCharacter(0) ~= nil or not HN.Drive.playerAboard(w.v) then clear(id) end
    end
    for n = 0, (getNumActivePlayers ~= nil and getNumActivePlayers() or 1) - 1 do
        local p = getSpecificPlayer(n)
        local v = p ~= nil and p:getVehicle() or nil
        if v ~= nil and v:getSeat(p) ~= 0 and Ride.stands(v) and Ride.wheelFree(v, nil) then
            local l = Ch.riders(p, v)
            for i = 1, #l do
                if Ch.wheel(v, l[i]) then
                    local rec = Store.get(l[i])
                    rec.ride.seat = 0
                    HN.log(name(rec) .. " moves over to the wheel")
                    did("wheel", l[i])
                    break
                end
            end
        end
    end
end

Ch.sayHook = function(id, thought)
    local Talk, RT = HN.Talk, HN.RT
    local rec, body = Store.get(id), RT ~= nil and RT.bodies[id] or nil
    if Talk == nil or rec == nil or body == nil then return end
    local key, args = Talk.wording(thought, Talk.manner(rec, RT.walkState(id)))
    if key ~= nil then Talk.say(id, body, key, args) end
end

function Ch.reset() Ch.wanted = {} Ch.jobs, Ch.said, Ch.swaps, Ch.cant, Ch.last = {}, {}, {}, {}, nil end

local Thread = HN.Thread
local function car(c) return c.player ~= nil and c.player:getVehicle() or nil end
local function saidWhy(c, why) local s = Ch.said[c.id] return s ~= nil and s.why == why end
Thread.facts["ride.with"] = function(c) local v = car(c) return v ~= nil and c.rec.ride ~= nil and Ride.cars[c.id] == v end
Thread.facts["ride.wheel"] = function(c) local v = car(c) return v ~= nil and c.rec.ride ~= nil and Ride.cars[c.id] == v and c.rec.ride.seat == 0 end
Thread.facts["ride.driving"] = function(c) return HN.Drive.driving(c.id) ~= nil or Ch.jobs[c.id] ~= nil end
Thread.facts["ride.youdrive"] = function(c) local v = car(c) return v ~= nil and v:getSeat(c.player) == 0 and c.rec.ride ~= nil and Ride.cars[c.id] == v end
Thread.facts["ride.home"] = function(c) return Ch.home(c.player) ~= nil end
Thread.facts["ride.ok"] = function(c) local s = Ch.said[c.id] return s ~= nil and s.ok == true end
Thread.facts["ride.nofuel"] = function(c) return saidWhy(c, "fuel") end
Thread.facts["ride.nobattery"] = function(c) return saidWhy(c, "battery") end
Thread.facts["ride.noengine"] = function(c) return saidWhy(c, "engine") end
Thread.facts["ride.nokey"] = function(c) return saidWhy(c, "key") end
Thread.facts["ride.nothere"] = function(c) return saidWhy(c, "there") end
Thread.effects["drive"] = function(c, dest)
    if dest == "home" then dest = Ch.home(c.player) end
    if type(dest) == "table" then Ch.go(c.player, dest) else Ch.said[c.id] = { ok = false, why = "nowhere" } end
end
Thread.effects["halt"] = function(c) Ch.said[c.id] = { ok = Ch.stop(c.player) == true } end
Thread.effects["swap"] = function(c) Ch.said[c.id] = { ok = Ch.swap(c.player) == true } end

local enter = Thread.enter
Thread.enter = function(c, id, step, voice, again)
    local key, args, picks, leave = enter(c, id, step, voice, again)
    if id == "ride.where" and key ~= nil and (step == nil or step == "" or step == "start") then
        local l = HN.tryOnce("chauffeur.places", Ch.places, c.player) or {}
        local home = Ch.home(c.player)
        local out = {}
        local function put(kind)
            for i = 1, #l do
                if l[i].kind == kind and not (home ~= nil and kind == "base" and l[i].x == home.x and l[i].y == home.y) then
                    out[#out + 1] = { thread = id, to = "go", key = kind == "mark" and "IGUI_HN_ride_place" or "IGUI_HN_ride_town", args = { l[i].name }, does = { { "drive", l[i] } } }
                end
            end
        end
        put("mark")
        for i = 1, picks ~= nil and #picks or 0 do if picks[i].to == "go" then out[#out + 1] = picks[i] end end
        put("base")
        put("town")
        for i = 1, picks ~= nil and #picks or 0 do if picks[i].to ~= "go" then out[#out + 1] = picks[i] end end
        picks = #out > 0 and out or nil
    end
    return key, args, picks, leave
end

return Ch
