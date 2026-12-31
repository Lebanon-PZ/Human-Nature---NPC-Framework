local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Goals = require "HumanNature/HN_Goals"
local Chase = require "HumanNature/HN_Chase"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"

local Ride = {}
HN.Ride = Ride

Ride.ON = true
Ride.BODY = true
Ride.SLOW = 2
Ride.DOOR = 1.8
Ride.CLAIM_MS = 3000
Ride.COME = 30
Ride.JOG = 5
Ride.MOVED = 0.3
Ride.SHUT_S = 0.7
Ride.TRIES = 3
Ride.FOUND = 12
Ride.FRONT = 8
Ride.SIDE = 6
Ride.PRESS_R = 8
Ride.SCORE = 70
Ride.NEWS_MS = 3000
Ride.AGAIN_MS = 5000
Ride.would, Ride.hurtMore, Ride.changed = nil, nil, nil
Ride.stayHook = nil
Ride.leftHook = nil
Ride.last = nil
Ride.count = { ["in"] = 0, out = 0, noroom = 0, crash = 0, moved = 0 }

Ride.on = {}
Ride.cars = {}
Ride.hidden = {}
Ride.to = {}

local function anyone()
    for _ in pairs(Ride.on) do return true end
    return false
end

local function did(rec, what, seat)
    Ride.last = { id = rec.id, what = what, seat = seat, at = HN.now() }
    Ride.count[what] = (Ride.count[what] or 0) + 1
    if Ride.changed ~= nil then HN.tryOnce("ride.changed", Ride.changed, rec, what) end
end

function Ride.carOf(front, fr)
    if fr ~= nil then return fr.ride ~= nil and Ride.cars[fr.id] or nil end
    if front == nil then return nil end
    return front:getVehicle()
end

function Ride.stands(v) return math.abs(v:getCurrentSpeedKmHour()) <= Ride.SLOW end

function Ride.takenBy(v, seat, but)
    for id in pairs(Ride.on) do
        local r = Store.get(id)
        if id ~= but and r ~= nil and r.ride ~= nil and r.ride.seat == seat and Ride.cars[id] == v then return id end
    end
    local now = HN.now()
    for id, t in pairs(Ride.to) do
        if id ~= but and t.v == v and t.seat == seat and now - t.at <= Ride.CLAIM_MS then return id end
    end
    return nil
end

function Ride.seatFree(v, seat, but)
    if seat < 1 or seat >= v:getMaxPassengers() then return false end
    if not v:isSeatInstalled(seat) or v:isSeatOccupied(seat) then return false end
    return Ride.takenBy(v, seat, but) == nil
end

function Ride.wheelFree(v, but)
    if not v:isSeatInstalled(0) or v:isSeatOccupied(0) then return false end
    if Ride.takenBy(v, 0, but) ~= nil then return false end
    local c = HN.Drive ~= nil and HN.Drive.of(v) or nil
    return c == nil or c.id == but
end
Ride.wheelHook = nil

function Ride.doorSpot(v, seat)
    local area = v:getPassengerArea(seat)
    if area == nil then return nil end
    local c = v:getAreaCenter(area)
    if c == nil then return nil end
    return c:getX(), c:getY()
end

local function blocked(v, body, seat) return v:isEnterBlocked(body, seat) end

local function seatOf(v, front, fr)
    if fr ~= nil then return fr.ride ~= nil and Ride.cars[fr.id] == v and fr.ride.seat or nil end
    if front == nil or front:getVehicle() ~= v then return nil end
    local s = v:getSeat(front)
    return s >= 0 and s or nil
end

local function atEase(v)
    local n, zx, zy, zz, zo = HN.Flee.zombies()
    local x, y, z, k = v:getX(), v:getY(), math.floor(v:getZ()), 0
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(zx[i], zy[i], x, y) <= Ride.PRESS_R * Ride.PRESS_R and not zo[i]:isDead() then k = k + 1 end
    end
    return 1 / (1 + k)
end

function Ride.pick(v, id, body, bad, lead)
    local best, bx, by, bd = nil, nil, nil, nil
    if (bad == nil or not bad[0]) and Ride.wheelHook ~= nil and Ride.wheelFree(v, id) and HN.tryOnce("ride.wheel", Ride.wheelHook, v, id) == true then
        local x, y = Ride.doorSpot(v, 0)
        if body == nil or (x ~= nil and HN.tryOnce("ride.blocked", blocked, v, body, 0) ~= true) then return 0, x, y end
    end
    local ease, sx, sy, mine = 0, nil, nil, 0
    if body ~= nil then
        ease = HN.tryOnce("ride.ease", atEase, v) or 0
        local ax, ay = Ride.doorSpot(v, 0)
        local cx, cy = Ride.doorSpot(v, 1)
        if lead ~= nil and ax ~= nil and cx ~= nil then
            sx, sy = cx - ax, cy - ay
            local lx, ly = Ride.doorSpot(v, lead)
            if lx ~= nil then mine = (lx - v:getX()) * sx + (ly - v:getY()) * sy end
        end
    end
    for seat = 1, v:getMaxPassengers() - 1 do
        if (bad == nil or not bad[seat]) and Ride.seatFree(v, seat, id) then
            local x, y = Ride.doorSpot(v, seat)
            if body == nil then return seat, x, y end
            if x ~= nil and HN.tryOnce("ride.blocked", blocked, v, body, seat) ~= true then
                local d = math.sqrt(HN.dist2(body:getX(), body:getY(), x, y))
                if seat == 1 then d = d - Ride.FRONT * ease end
                if mine ~= 0 and ((x - v:getX()) * sx + (y - v:getY()) * sy) * mine > 0 then d = d + Ride.SIDE * ease end
                if bd == nil or d < bd then best, bx, by, bd = seat, x, y, d end
            end
        end
    end
    return best, bx, by
end

local function door(v, seat)
    local part = v:getPassengerDoor(seat)
    if part == nil then return end
    local d = part:getDoor()
    if d == nil then return end
    if d:isLocked() then d:setLocked(false) end
    v:playPartAnim(part, "Open")
    v:playPartSound(part, nil, "Open")
    d:setOpen(true)
    HN.RT.after(Ride.SHUT_S, function()
        if v:isRemovedFromWorld() then return end
        v:playPartAnim(part, "Close")
        v:playPartSound(part, nil, "Close")
        d:setOpen(false)
    end)
end

local function put(body, x, y, z)
    body:setX(x) body:setY(y)
    body:setLastX(x) body:setLastY(y)
    if z ~= nil and math.floor(body:getZ()) ~= math.floor(z) then body:setZ(z) end
end

function Ride.hide(body, id, v)
    Ride.hidden[body] = id
    body:setDoRender(false)
    body:setVehicle(v)
    put(body, v:getX(), v:getY(), v:getZ())
end

function Ride.show(body)
    Ride.hidden[body] = nil
    body:setDoRender(true)
    body:setVehicle(nil)
end

Ride.WORDS_MS = 6000
local spoke, spokeOn = {}, false
local function wordsTick()
    local now, any = getTimestampMs(), false
    for body, till in pairs(spoke) do
        local id = Ride.hidden[body]
        local v = id ~= nil and Ride.cars[id] or nil
        if v == nil or now > till or now < till - Ride.WORDS_MS or v:isRemovedFromWorld() then
            spoke[body] = nil
        else
            any = true
            put(body, v:getX(), v:getY(), nil)
        end
    end
    if not any then
        spokeOn = false
        Events.OnTick.Remove(wordsTick)
    end
end
function Ride.spoke(body)
    if Ride.hidden[body] == nil then return end
    spoke[body] = getTimestampMs() + Ride.WORDS_MS
    if not spokeOn then
        spokeOn = true
        Events.OnTick.Add(wordsTick)
    end
end

local release = Body.release
Body.release = function(body)
    if Ride.hidden[body] ~= nil then HN.tryOnce("ride.show", Ride.show, body) end
    release(body)
end

local holds = Chase.holdHook
Chase.holdHook = function(body)
    if Ride.hidden[body] ~= nil then return true end
    return holds ~= nil and holds(body) == true
end
Walk.rideHook = function(rec) return rec.ride ~= nil end

function Ride.board(body, rec, st, v, seat)
    local id = rec.id
    Ride.to[id] = nil
    if rec.goalX ~= nil then Walk.halt(body, rec) end
    if st.goal ~= nil then st.goal.keep = nil end
    HN.tryOnce("ride.door", door, v, seat)
    rec.ride = { seat = seat, car = v:getSqlId() }
    Ride.on[id], Ride.cars[id] = true, v
    if Ride.BODY then
        Ride.hide(body, id, v)
    else
        HN.RT.parkBody(id, rec)
        Store.setPos(rec, v:getX(), v:getY(), v:getZ())
    end
    did(rec, "in", seat)
    HN.log(Store.fullName(rec) .. " gets into the car (seat " .. seat .. ")")
end

function Ride.step(body, rec, st, g, front, fr, now)
    local id = rec.id
    if not Ride.ON or rec.ride ~= nil then return rec.ride ~= nil end
    local v = Ride.carOf(front, fr)
    local t = Ride.to[id]
    if v == nil or v:isRemovedFromWorld() then
        Ride.to[id] = nil
        st.rideNo = nil
        return false
    end
    if st.rideNo == v then return false end
    if Ride.would ~= nil and HN.tryOnce("ride.would", Ride.would, rec, st, v) == false then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local vz = math.floor(v:getZ())
    if z ~= vz or HN.dist2(x, y, v:getX(), v:getY()) > Ride.COME * Ride.COME then
        Ride.to[id] = nil
        return false
    end
    if t == nil or t.v ~= v then
        t = { v = v, tries = 0, bad = {} }
        Ride.to[id] = t
    end
    t.at = now
    local lead = seatOf(v, front, fr)
    if t.lead ~= lead then
        t.lead = lead
        if t.seat ~= nil then
            local seat = Ride.pick(v, id, body, t.bad, lead)
            if seat ~= nil and seat ~= t.seat then t.seat, t.tries, t.gx, t.stepAt = seat, 0, nil, nil end
        end
    end
    if t.seat == nil or (t.seat == 0 and not Ride.wheelFree(v, id)) or (t.seat ~= 0 and not Ride.seatFree(v, t.seat, id)) then
        t.seat = nil
        local seat = Ride.pick(v, id, body, t.bad, lead)
        if seat == nil then
            local shut = nil
            for _ in pairs(t.bad) do shut = true end
            Ride.to[id] = nil
            st.rideNo = v
            st.rideNoAt = { x = v:getX(), y = v:getY(), at = now, shut = shut }
            if st.rideSaid ~= v then
                st.rideSaid = v
                Talk.say(id, body, Talk.wording("noroom", Talk.manner(rec, st)))
                HN.log(Store.fullName(rec) .. " finds no seat in the car")
            end
            did(rec, "noroom")
            return false
        end
        t.seat, t.tries, t.gx = seat, 0, nil
    end
    local dx, dy = Ride.doorSpot(v, t.seat)
    local tx, ty = dx ~= nil and math.floor(dx) or nil, dx ~= nil and math.floor(dy) or nil
    if dx == nil or not Body.isStandable(getCell():getGridSquare(tx, ty, vz)) then
        t.bad[t.seat], t.seat = true, nil
        return true
    end
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    local stands = Ride.stands(v)
    local ds, bs = getCell():getGridSquare(tx, ty, vz), body:getCurrentSquare()
    local beside = bs ~= nil and math.abs(bs:getX() - tx) <= 1 and math.abs(bs:getY() - ty) <= 1 and (bs:getX() == tx and bs:getY() == ty or not bs:isBlockedTo(ds))
    if d <= Ride.DOOR and beside then
        if not stands then return true end
        Ride.board(body, rec, st, v, t.seat)
        return true, "gets into the car"
    end
    if not stands then
        Ride.to[id] = nil
        return false
    end
    if d <= Goals.ARRIVE + 0.3 then
        g.keep = nil
        if t.stepAt == nil or now - t.stepAt >= 2500 then
            t.stepAt, t.tries = now, t.tries + 1
            if t.tries > Ride.TRIES then t.bad[t.seat], t.seat = true, nil
            else HN.Way.stepTo(body, rec, ds) end
        end
        return true
    end
    g.keep = nil
    Party.setPace(body, st, g, d > Ride.JOG and 1 or 0)
    local ended = rec.goalX == nil or rec.goalX ~= g.tx or rec.goalY ~= g.ty
    if t.gx ~= tx or t.gy ~= ty then
        t.gx, t.gy, t.goAt = tx, ty, now
        Goals.go(body, rec, st, g, tx, ty, vz)
    elseif ended and now - t.goAt >= 2500 then
        t.tries = t.tries + 1
        if t.tries >= Ride.TRIES then
            t.bad[t.seat], t.seat = true, nil
        else
            t.goAt = now
            Goals.go(body, rec, st, g, tx, ty, vz)
        end
    end
    return true
end

function Ride.calls(rec, st, front, fr)
    if not Ride.ON or rec.ride ~= nil then return false end
    local v = Ride.carOf(front, fr)
    return v ~= nil and st.rideNo ~= v
end

function Ride.notice(body, rec, st, now)
    local p = rec.party
    if not Ride.ON or p == nil or rec.ride ~= nil then return end
    local front, fr = Party.front(p.w)
    local v = Ride.carOf(front, fr)
    if st.rideNo ~= nil then
        local q = st.rideNoAt
        if v ~= st.rideNo then st.rideNo, st.rideNoAt, st.rideSaid = nil, nil, nil
        elseif q ~= nil and now - q.at >= Ride.AGAIN_MS then
            q.at = now
            if (not q.shut or HN.dist2(q.x, q.y, v:getX(), v:getY()) > 4) and Ride.stands(v) and Ride.pick(v, rec.id, body, nil, seatOf(v, front, fr)) ~= nil then st.rideNo, st.rideNoAt = nil, nil end
        end
    end
    local t = Ride.to[rec.id]
    if v == nil then
        st.rideSaid = nil
        if t ~= nil and now - t.at > Ride.CLAIM_MS then Ride.to[rec.id] = nil end
        return
    end
    if p.lost ~= nil or p.stay ~= nil or st.pd == nil or st.pd > Ride.COME or v:isRemovedFromWorld() or not Ride.stands(v) or not Ride.calls(rec, st, front, fr) then return end
    if st.ord ~= nil and st.ord.k == "ahead" then HN.Order.drop(rec, st) end
    if (st.goal == nil or st.goal.name ~= "company") and not Goals.busy(st) and (st.rnews == nil or now - st.rnews >= Ride.NEWS_MS) then
        st.rnews = now
        Goals.news(rec.id)
    end
end
do
    local step = Party.step
    Party.step = function(body, rec, st, now)
        step(body, rec, st, now)
        HN.tryOnce("ride.notice", Ride.notice, body, rec, st, now)
    end
    for i = 1, #Goals.list do
        local goal = Goals.list[i]
        if goal.name == "company" then
            local score = goal.score
            goal.score = function(rec, st, nowMin, x, y)
                local s = score(rec, st, nowMin, x, y)
                if s > 0 and s < Ride.SCORE and rec.party.stay == nil and rec.ride == nil and Ride.calls(rec, st, Party.front(rec.party.w)) then return Ride.SCORE end
                return s
            end
        end
    end
end

local function ground(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    return sq ~= nil and Body.isStandable(sq) and not sq:isVehicleIntersecting() and sq:getMovingObjects():isEmpty()
end

function Ride.outSpot(v, seat, cx, cy, z)
    if v ~= nil then
        for k = 0, v:getMaxPassengers() - 1 do
            local s = k == 0 and seat or k == seat and 0 or k
            if v:isExitBlocked(s) ~= true then
                local x, y = Ride.doorSpot(v, s)
                if x ~= nil and ground(math.floor(x), math.floor(y), z) then return math.floor(x) + 0.5, math.floor(y) + 0.5 end
            end
        end
    end
    cx, cy = math.floor(cx), math.floor(cy)
    for r = 1, 6 do
        local bx, by, bd = nil, nil, nil
        for ox = -r, r do
            for oy = -r, r do
                if (math.abs(ox) == r or math.abs(oy) == r) and ground(cx + ox, cy + oy, z) then
                    local d = ox * ox + oy * oy
                    if bd == nil or d < bd then bx, by, bd = cx + ox + 0.5, cy + oy + 0.5, d end
                end
            end
        end
        if bx ~= nil then return bx, by end
    end
    return nil
end

function Ride.alight(id, why)
    local rec = Store.get(id)
    if rec == nil or rec.ride == nil then
        Ride.on[id], Ride.cars[id] = nil, nil
        return true
    end
    local v, seat = Ride.cars[id], rec.ride.seat
    local gone = v == nil or v:isRemovedFromWorld()
    local body = HN.RT.bodies[id]
    local cx, cy, cz = rec.x + 0.5, rec.y + 0.5, rec.z
    if not gone then cx, cy, cz = v:getX(), v:getY(), math.floor(v:getZ()) end
    local x, y = Ride.outSpot(not gone and v or nil, seat, cx, cy, cz)
    if x == nil then return false end
    if not gone then HN.tryOnce("ride.door", door, v, seat) end
    local drove = rec.ride.drv == true or seat == 0
    rec.ride = nil
    Ride.on[id], Ride.cars[id] = nil, nil
    if body ~= nil then
        Ride.show(body)
        put(body, x, y, cz)
    end
    Store.setPos(rec, x, y, cz)
    if body ~= nil then HN.tryOnce("left.out", HN.Left.out, HN.RT.outfitKey(rec.outfitId), x, y) end
    Goals.news(id)
    if not gone and Ride.leftHook ~= nil then HN.tryOnce("ride.left", Ride.leftHook, rec, v, seat, drove) end
    did(rec, "out", seat)
    HN.log(Store.fullName(rec) .. " gets out of the car: " .. why)
    return true
end

function Ride.carry()
    if not anyone() then return end
    for id in pairs(Ride.on) do
        local v, body = Ride.cars[id], HN.RT.bodies[id]
        if v ~= nil and body ~= nil and Ride.hidden[body] ~= nil then
            local x, y = v:getX(), v:getY()
            if HN.dist2(x, y, body:getX(), body:getY()) > Ride.MOVED * Ride.MOVED then
                put(body, x, y, v:getZ())
                Ride.count.moved = Ride.count.moved + 1
            end
        end
    end
end

function Ride.watch(now)
    if not anyone() then return end
    Ride.from = Ride.from or now
    local out = nil
    for id in pairs(Ride.on) do
        local rec = Store.get(id)
        local v = Ride.cars[id]
        local why = nil
        if rec == nil or rec.ride == nil then why = "gone"
        elseif v == nil then
            local p = getSpecificPlayer(0)
            local c = p ~= nil and p:getVehicle() or nil
            if c ~= nil and c:getSqlId() == rec.ride.car then
                Ride.cars[id] = c
                Store.setPos(rec, c:getX(), c:getY(), c:getZ())
            elseif p ~= nil and HN.RT.bodies[id] == nil and now - Ride.from > 10000 then
                rec.ride, Ride.on[id] = nil, nil
            end
        elseif v:isRemovedFromWorld() then why = "the car is gone"
        elseif rec.ride.hold then
            if HN.RT.bodies[id] == nil then Store.setPos(rec, v:getX(), v:getY(), v:getZ()) end
        elseif rec.ride.drv then
            if HN.RT.bodies[id] == nil then Store.setPos(rec, v:getX(), v:getY(), v:getZ()) end
            if HN.Drive == nil or HN.Drive.driving(id) == nil then why = "the drive is over" end
            if why ~= nil and rec.party ~= nil then
                local front, fr = Party.front(rec.party.w)
                if Ride.carOf(front, fr) == v then rec.ride.drv, why = nil, nil end
            end
            if why ~= nil and not Ride.stands(v) then why = nil end
        else
            local seat = rec.ride.seat
            if HN.RT.bodies[id] == nil then Store.setPos(rec, v:getX(), v:getY(), v:getZ()) end
            if v:getCharacter(seat) ~= nil or v:isSeatOccupied(seat) then
                local other = Ride.pick(v, id, nil, nil)
                if other ~= nil then
                    rec.ride.seat = other
                    HN.log(Store.fullName(rec) .. " moves over to seat " .. other)
                else why = "no seat left for them" end
            end
            local p = rec.party
            if why == nil then
                if rec.ride.crew ~= nil then why = Ride.crewHook ~= nil and HN.tryOnce("ride.crew", Ride.crewHook, rec, v) or nil
                elseif p == nil then why = "they are with nobody now"
                else
                    local front, fr = Party.front(p.w)
                    if Ride.carOf(front, fr) ~= v then why = "the one they are with is out" end
                end
            end
            if why ~= nil and not Ride.stands(v) then why = nil end
        end
        if why ~= nil and rec ~= nil and rec.ride ~= nil and v ~= nil and not v:isRemovedFromWorld() and Ride.stayHook ~= nil and HN.tryOnce("ride.stay", Ride.stayHook, rec, v) == true then why = nil end
        if why ~= nil then
            out = out or {}
            out[#out + 1] = { id, why }
        end
    end
    for i = 1, out ~= nil and #out or 0 do HN.tryOnce("ride.alight", Ride.alight, out[i][1], out[i][2]) end
end

function Ride.resume(rec, body)
    if rec.ride == nil then return end
    local id = rec.id
    Ride.on[id] = true
    local v = Ride.cars[id]
    if v ~= nil and v:isRemovedFromWorld() then v = nil end
    if v == nil then
        local it = getCell():getVehicles():iterator()
        while it:hasNext() do
            local c = it["next"](it)
            if c:getSqlId() == rec.ride.car and HN.dist2(c:getX(), c:getY(), rec.x + 0.5, rec.y + 0.5) <= Ride.FOUND * Ride.FOUND then v = c break end
        end
    end
    if v == nil or not Ride.BODY then
        rec.ride = nil
        Ride.on[id], Ride.cars[id] = nil, nil
        HN.log(Store.fullName(rec) .. " is out of the car: it is not where they are")
        return
    end
    Ride.cars[id] = v
    Ride.hide(body, id, v)
end

function Ride.noBody(rec)
    if rec.ride == nil then return false end
    Ride.on[rec.id] = true
    return not Ride.BODY
end

function Ride.crash(rec, f, protect, r)
    r = r or ZombRand
    local n = 1
    if f > 40 then n = 1 + r(2) end
    if f > 70 then n = 2 + r(2) end
    local now = Health.now()
    for _ = 1, n do
        local i = Health.hitPart(r)
        local d = math.max(f - 15 + 15 * r(10000) / 10000, 5) * Health.severity() * (protect or 1) * 0.9
        if Ride.hurtMore ~= nil then d = HN.tryOnce("ride.hurtMore", Ride.hurtMore, rec, d) or d end
        Health.setPartHealth(rec, i, Health.partHealth(rec, i) - d)
        if f > 40 and r(12) == 0 then Health.wound(rec, i, "dw", now, r, "a car crash") end
        if f > 30 and r(12) == 0 then
            Health.wound(rec, i, r(5) == 0 and "dw" or "sc", now, r, "glass in a car crash")
        end
    end
    did(rec, "crash")
    return n
end

local crashAt, crashCar = nil, nil
function Ride.onCrash(player, kind, f)
    if kind ~= "CARCRASHDAMAGE" or player == nil or not anyone() then return end
    local v = player:getVehicle()
    if v == nil then return end
    local now = HN.now()
    if crashCar == v and crashAt ~= nil and now - crashAt < 500 then return end
    crashAt, crashCar = now, v
    Ride.crashed(v, f)
end
function Ride.crashed(v, f)
    if SandboxVars ~= nil and SandboxVars.PlayerDamageFromCrash == false then return end
    local protect = v:getScript():getPlayerDamageProtection()
    local ids = {}
    for id in pairs(Ride.on) do
        if Ride.cars[id] == v then ids[#ids + 1] = id end
    end
    for i = 1, #ids do
        local rec = Store.get(ids[i])
        if rec ~= nil then
            local name = Store.fullName(rec)
            local n = Ride.crash(rec, f, protect)
            HN.log(name .. " is hurt in the crash (" .. n .. " place(s), strength " .. HN.round(f) .. ")")
        end
    end
end
if Events ~= nil and Events.OnPlayerGetDamage ~= nil then
    Events.OnPlayerGetDamage.Add(function(player, kind, f) HN.tryOnce("ride.crash", Ride.onCrash, player, kind, f) end)
end

local remove = Store.remove
Store.remove = function(id)
    Ride.on[id], Ride.cars[id], Ride.to[id] = nil, nil, nil
    remove(id)
end

function Ride.describe(rec)
    if rec.ride == nil then return nil end
    return "Rides in a car (seat " .. rec.ride.seat .. ")"
end

function Ride.reset()
    for k in pairs(spoke) do spoke[k] = nil end
    for k in pairs(Ride.on) do Ride.on[k] = nil end
    for k in pairs(Ride.cars) do Ride.cars[k] = nil end
    for k in pairs(Ride.hidden) do Ride.hidden[k] = nil end
    for k in pairs(Ride.to) do Ride.to[k] = nil end
end

return Ride
