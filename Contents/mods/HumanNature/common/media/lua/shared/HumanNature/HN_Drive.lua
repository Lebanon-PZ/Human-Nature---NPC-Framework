local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Ride = require "HumanNature/HN_Ride"
local Lane = require "HumanNature/HN_Lane"
local Solid = require "HumanNature/HN_Solid"

local Drive = {}
HN.Drive = Drive

Drive.ON = true
Drive.KMH = 72
Drive.TOWN = 0.6
Drive.CAREFUL, Drive.BOLD = 0.5, 0.2
Drive.FLEE, Drive.FLEE_HOT = 1.3, 1.3
Drive.CORNER = 3.4
Drive.CORNER_EASE = 5
Drive.CORNER_RUN = 12
Drive.AHEAD = 5
Drive.AHEAD_S, Drive.AHEAD_MOST = 0.9, 30
Drive.AHEAD_LEAST = 2.5
Drive.JERK, Drive.SIDE_JERK = 9, 30
Drive.LINE_HOLD_MS = 1500
Drive.RPM = { 900, 30, 260, 4500 }
Drive.NOSE = 1.5
Drive.STEER, Drive.DAMP = 14, 2.5
Drive.YAW = true
Drive.YAW_GAIN, Drive.YAW_MOST = 1.8, 1.1
Drive.YAW_K = 1.15
Drive.PREVIEW_S = 0.85
Drive.TURN_R = 4.5
Drive.GRIP_USE = 2.2
Drive.GRIP_WIDE, Drive.WIDE_R = 2.8, { 6.5, 8 }
Drive.BEND_SPAN = 4
Drive.CRAWL = 1.4
Drive.GRIP = 3.2
Drive.AGAIN_MS = 1500
Drive.YAW_PUSH, Drive.YAW_HOLD, Drive.YAW_HOLD_MOST = 7, 10, 5
Drive.SIDE_MOST = 9
Drive.TURN_SLOW = 1.4
Drive.GAS, Drive.HOLD = 1.6, 1.0
Drive.SLOWS = 4
Drive.NEAR_MS, Drive.HOLD_MOST = 1.2, 3
Drive.YOURS, Drive.GAIN = 0.95, 2.2
Drive.DRAG = { 0.8, -0.5, 3 }
Drive.FELT_S, Drive.FELT = 0.25, 0.4
Drive.LATE = 0.8
Drive.PUSH_MOST, Drive.BRAKE_MOST = 5, 8
Drive.BRAKE_SOFT = 5.5
Drive.EASE = 2.2
Drive.THERE = 1.6
Drive.GAP = 3.6
Drive.HARD = 5
Drive.SEES = 45
Drive.SEES_LEAST = 30
Drive.AROUND = 5
Drive.PERSON_S = 7
Drive.WAIT_S = 25
Drive.STUCK_S = 2
Drive.WIDE, Drive.WIDE_TO = 3, 20
Drive.SHIFTS = { 0, 0.5, -0.5, 1, -1, 1.5, -1.5, 2, -2, 2.5, -2.5, 3, -3 }
Drive.R_BLOCK, Drive.R_POST, Drive.R_WALL, Drive.R_BODY = 0.6, 0.25, 0.25, 0.3
Drive.ROOM, Drive.ROOM_PERSON, Drive.ROOM_DEAD = 0.15, 0.7, 0.1
Drive.BERTH, Drive.W_BERTH = 0.4, 0.8
Drive.BUSH = 8
Drive.TAIL_HOLD = false
Drive.AIM_DEV = 0.6
Drive.AIM_DEV_STREET = 1.1
Drive.NUDGE_AT, Drive.NUDGE_MS, Drive.ROOM_NUDGE, Drive.NUDGE_FAR = 2, 1.8, -0.2, 25
Drive.TIGHT_MS, Drive.AIM_DEV_TIGHT, Drive.ROOM_TIGHT = 3.6, 0.3, 0.02
Drive.AIM_DEV_FLOW = 0.45
Drive.ARC_OFF, Drive.ARC_MOST = 0.35, 9
Drive.IN_BODY = 0.6
Drive.TAIL = 0.9
Drive.W_VERGE = 0.5
Drive.ROOM_MS = 0.01
Drive.SWING, Drive.SWING_S, Drive.SWING_MIN = 3, 0.5, 2
Drive.SHIFT_RATE = 1.6
Drive.W_SIDE, Drive.W_CHANGE = 1, 1.2
Drive.W_DEAD = 3
Drive.PLOW_MS = 5.5
Drive.PLOW_NEAR = 10
Drive.TRY_FRESH = 60
Drive.BACK_WAIT_S = 2.5
Drive.SCRAPE_S, Drive.SCRAPE = 3, 0.3
Drive.BACK_MS, Drive.BACK_PUSH, Drive.BACK_S, Drive.BACK_TILES = 2.4, 3, 8, 10
Drive.BACK_LEAST = 1.5
Drive.W_HOLD = 3
Drive.TRIES = 4
Drive.LOOSE = 14
Drive.DETOUR = 24
Drive.PER_MIN, Drive.CRUISE = 0.0105, 6
Drive.TANK_TILES = 80000
Drive.HOTWIRE = { 200, 3, 48 }
Drive.BOARD_S = 25
Drive.EDGE = 9
Drive.CRASH_KMH = 13
Drive.CRASH_F = 1.3
Drive.LANES = true
Drive.PIECE = 110
Drive.STOP_NEAR = 12
Drive.PIECE_LEAST, Drive.PIECE_SHORT, Drive.SOON_MS = 24, 35, 400
Drive.PIECE_LOG = false
Drive.NEAR_LEAST = 5
Drive.OVERLAP, Drive.CUT_LEAST = 12, 18
Drive.NEXT = 60
Drive.RATE = 240
Drive.EVERY = nil
Drive.over, Drive.speed, Drive.hasKey = nil, nil, nil
local function behind(o, v) return v ~= nil and v.getVehicleTowing ~= nil and v:getVehicleTowing() == o end
Drive.wayIn, Drive.enter, Drive.turnKey = nil, nil, nil
Drive.count = { start = 0, there = 0, blocked = 0, stuck = 0, dry = 0, crash = 0, pushes = 0 }
Drive.last = nil

Drive.on = {}
local hooked = false
local f3, push, at, vel = nil, nil, nil, nil

local function anyone() return #Drive.on > 0 end
function Drive.of(v) for i = 1, #Drive.on do if Drive.on[i].v == v then return Drive.on[i] end end return nil end
function Drive.driving(id) for i = 1, #Drive.on do if Drive.on[i].id == id then return Drive.on[i] end end return nil end

local function onPath(c, x, y)
    local p, best, bestT, bestD = c.path, c.leg, 0, nil
    for i = c.leg, math.min(c.leg + 2, c.legs) do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local dx, dy = bx - ax, by - ay
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and ((x - ax) * dx + (y - ay) * dy) / l2 or 0
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local d = HN.dist2(x, y, ax + dx * t, ay + dy * t)
        if bestD == nil or d < bestD - 0.01 then best, bestT, bestD = i, t, d end
    end
    return best, bestT, bestD
end

local function along(c, leg, t, far)
    local p = c.path
    local x, y, left = nil, nil, 0
    for i = leg, c.legs do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local dx, dy = bx - ax, by - ay
        local l = math.sqrt(dx * dx + dy * dy)
        local from = i == leg and t or 0
        local rest = l * (1 - from)
        if x == nil and far <= rest and l > 0 then
            local k = from + far / l
            x, y = ax + dx * k, ay + dy * k
        end
        far = far - rest
        left = left + rest
        if x ~= nil and c.cum ~= nil and c.cumOf == p then left = left + c.cum[i] break end
    end
    if x == nil then x, y = p[c.legs * 2 + 1], p[c.legs * 2 + 2] end
    return x, y, left
end

local function pointAhead(c, leg, t, far)
    local p = c.path
    for i = leg, c.fine or 0 do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local l = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))
        local from = i == leg and t or 0
        local rest = l * (1 - from)
        if far <= rest and l > 0 then
            local k = from + far / l
            if (1 - k) * l < 0.5 then return i + 1 end
            table.insert(p, i * 2 + 1, ay + (by - ay) * k)
            table.insert(p, i * 2 + 1, ax + (bx - ax) * k)
            c.legs, c.fine = c.legs + 1, c.fine + 1
            return i + 1
        end
        far = far - rest
    end
    return nil
end
Drive.onPath, Drive.along = onPath, along
local function sumUp(c)
    local p, cum, s = c.path, {}, 0
    for i = c.legs, 1, -1 do
        cum[i] = s
        s = s + math.sqrt(HN.dist2(p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]))
    end
    c.cum, c.cumOf = cum, p
end
Drive.sumUp = sumUp

local ignite
local angle
angle = function(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end

function Drive.grip(R)
    local W = Drive.WIDE_R
    return Drive.GRIP_USE + (Drive.GRIP_WIDE - Drive.GRIP_USE) * math.max(0, math.min(1, (R - W[1]) / (W[2] - W[1])))
end
function Drive.corners(c, leg, t, top)
    local p = c.path
    local best, s = top, 0
    local hot = c.hot or 1
    for i = leg, c.legs - 1 do
        local ax, ay, bx, by, cx, cy = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2], p[i * 2 + 3], p[i * 2 + 4]
        local l = math.sqrt(HN.dist2(ax, ay, bx, by))
        local l2 = math.sqrt(HN.dist2(bx, by, cx, cy))
        s = s + l * (i == leg and (1 - t) or 1)
        local turn = math.abs(angle(math.atan2(cy - by, cx - bx) - math.atan2(by - ay, bx - ax)))
        if turn > 0.05 then
            local R = math.min(l, l2, Drive.BEND_SPAN) / turn
            local vc = math.min(top, math.max(Drive.CRAWL, math.sqrt((c.flowLeft ~= nil and math.min(Drive.grip(R), Drive.FLOW_GRIP[1] + (Drive.FLOW_GRIP[2] - Drive.FLOW_GRIP[1]) * math.min(1, R / Drive.FLOW_GRIP[3])) or Drive.grip(R)) * R) * hot))
            local here = math.sqrt(vc * vc + 2 * Drive.CORNER_EASE * math.max(0, s - 1))
            if here < best then best = here end
        end
        if s > 120 then break end
    end
    return best
end

function Drive.pace(rec, why)
    local Traits = HN.Traits
    local care = Traits ~= nil and Traits.personality(rec, "caution") or 50
    local nerve = Traits ~= nil and Traits.personality(rec, "nerve") or 50
    local k = 1 - (care - 50) / 100 * Drive.CAREFUL + (nerve - 50) / 100 * Drive.BOLD
    local hot = 1 + math.max(0, 50 - care) / 100 * 0.3
    if why == "danger" then k, hot = k * Drive.FLEE, hot * Drive.FLEE_HOT end
    return Drive.KMH * k, hot
end

Drive.OWN = true
Drive.PULL_REF = 9.7
Drive.PULL = { 0.2, 1.2 }
Drive.OFF_WHEEL, Drive.FLAT_WHEEL = 1.25, 1.08
function Drive.car(c)
    if not Drive.OWN then c.pull, c.top, c.rough = nil, nil, nil return end
    local v = c.v
    if c.offN == nil then
        c.offN, c.flatN = 0, 0
        HN.tryOnce("drive.wheels", function() c.offN, c.flatN = HN.Car.wheels(v) end)
    end
    local k = Drive.OFF_WHEEL ^ c.offN * Drive.FLAT_WHEEL ^ c.flatN
    local power, mass, top = v:getEnginePower(), math.max(300, v:getMass()), v:getMaxSpeed()
    local Traits, rec = HN.Traits, Store.get(c.id)
    local slow = Traits ~= nil and rec ~= nil and Traits.has(rec, "base:sundaydriver")
    local fast = Traits ~= nil and rec ~= nil and Traits.has(rec, "base:speeddemon")
    local pull = power / mass / Drive.PULL_REF / k * (slow and 0.75 or 1)
    c.pull = math.max(Drive.PULL[1], math.min(Drive.PULL[2], pull))
    c.top = top * (slow and 0.6 or fast and 1.15 or 1) / Drive.FLAT_WHEEL ^ (c.offN * 2 + c.flatN)
    c.rough = math.max(0.4, math.min(1, 0.8 * v:getOffroadEfficiency()))
end

Drive.WEAR_MS = 1000
Drive.BRAKES = { "BrakeFrontLeft", "BrakeFrontRight", "BrakeRearLeft", "BrakeRearRight" }
function Drive.gearFuel(kmh, top, gears, quality, mass, rpm)
    if kmh < 1 or top <= 0 or gears <= 0 then return 0 end
    local step = top / gears * 0.71
    local gear = math.min(gears, math.floor(kmh / step) + 1)
    local by = math.max(800, (step * gear - kmh) * 350) - 800
    local gas = 90000 / ((100 - quality) / 200 + 1) / (math.abs(1000 - mass) / 300 + 1)
    return by / gas * (rpm / 2500)
end
function Drive.wear(c, now, kmh)
    local v = c.v
    if c.kmhWas ~= nil and c.kmhWas - math.abs(kmh) > 2.5 then c.braked0 = math.max(c.braked0 or 0, c.kmhWas)
    elseif c.braked0 ~= nil then
        local chance = math.min(80, c.braked0) / 20
        c.braked0 = nil
        for i = 1, #Drive.BRAKES do
            local p = v:getPartById(Drive.BRAKES[i])
            if p ~= nil and p:getInventoryItem() ~= nil and p:getCondition() > 0 and ZombRandFloat(0, 100) < chance then p:setCondition(p:getCondition() - 1) end
        end
    end
    if c.wearAt ~= nil and now - c.wearAt < Drive.WEAR_MS then return end
    c.wearAt = now
    local min = getGameTime():getWorldAgeHours() * 60
    local gone = c.wearMin ~= nil and min - c.wearMin or 0
    c.wearMin = min
    if gone <= 0 or gone > 5 then return end
    local sc, tank = v:getScript(), v:getPartById("GasTank")
    if sc == nil or tank == nil then return end
    local more = Drive.gearFuel(math.abs(kmh), v:getMaxSpeed(), sc:getGearRatioCount(), v:getEngineQuality(), sc:getMass(), c.rpm or 1000) * gone
        * (SandboxVars ~= nil and tonumber(SandboxVars.CarGasConsumption) or 1)
    if more > 0 then tank:setContainerContentAmount(math.max(0, tank:getContainerContentAmount() - more), false, true) end
end

function Drive.fit(rec)
    if rec == nil then return 1 end
    local f = 1
    HN.tryOnce("drive.fit", function()
        local H, N = HN.Health, HN.Needs
        if H ~= nil then f = f * math.max(0.6, 1 - H.armPain(rec) / 100 * 0.5) end
        if N ~= nil then
            local l = N.level(rec, "fatigue") or 0
            if l >= 2 then f = f * (1 - 0.1 * (l - 1)) end
        end
    end)
    return math.max(0.45, f)
end

Drive.FOLLOW = true
Drive.FOLLOW_W, Drive.FOLLOW_TILE = 1.5, 0.32
Drive.FOLLOW_LAG, Drive.FOLLOW_OFF, Drive.FOLLOW_AWAY = 0.3, 2.5, 0.9
function Drive.follow(c, x, y, leg, t, h, v)
    if not Drive.FOLLOW then return nil end
    local px, py = along(c, leg, t, 0)
    local x1, y1 = along(c, leg, t, 1.5)
    local dx, dy = x1 - px, y1 - py
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.5 then return nil end
    local e = (-(x - px) * dy + (y - py) * dx) / l - (c.wide or 0)
    local at = math.max(0, v) * Drive.FOLLOW_LAG
    local ax, ay = along(c, leg, t, at)
    local bx, by = along(c, leg, t, at + 1.5)
    local cx, cy = along(c, leg, t, at + 3)
    if (cx - bx) * (cx - bx) + (cy - by) * (cy - by) < 0.25 then return nil end
    local bend = angle(math.atan2(cy - by, cx - bx) - math.atan2(by - ay, bx - ax)) / 1.5
    local psi = angle(h - math.atan2(dy, dx) + bend * 0.75 - (c.wide ~= nil and c.wideGoes or 0))
    if math.abs(e) > Drive.FOLLOW_OFF or math.abs(psi) > Drive.FOLLOW_AWAY then return nil end
    local w = math.min(Drive.FOLLOW_W, Drive.FOLLOW_TILE * math.abs(v))
    c.lineOff = e
    return v * bend - 2 * w * psi - w * w * e / v
end

function Drive.think(c, x, y, fx, fy, v, dt)
    local leg, t = onPath(c, x, y)
    c.leg = leg
    local far = math.min(Drive.AHEAD_MOST, Drive.AHEAD + math.abs(v) * Drive.AHEAD_S)
    if c.aimMost ~= nil and c.aimMost < far then far = c.aimMost end
    c.far = c.far ~= nil and c.far + (far - c.far) * math.min(1, dt * 3) or far
    local tx, ty, left = along(c, leg, t, c.far)
    c.left = left
    if c.tow ~= nil or c.wide ~= nil then
        local w, g, step = c.wide or 0, c.tow ~= nil and c.wideTo or 0, math.abs(v) * Drive.WIDE_RATE * dt
        c.wideGoes = math.abs(g - w) > step and (g > w and Drive.WIDE_RATE or -Drive.WIDE_RATE) or 0
        c.wide = math.abs(g - w) <= step and g or w + (g > w and step or -step)
        if c.tow == nil and c.wide == 0 then c.wide = nil end
    end
    local wide, goal = c.wide or 0, c.shift or 0
    local sh = c.shiftNow or 0
    if sh ~= goal then
        local step = Drive.SHIFT_RATE * dt
        if math.abs(goal - sh) <= step then sh = goal elseif goal > sh then sh = sh + step else sh = sh - step end
        c.shiftNow = sh
    end
    if sh + wide ~= 0 then
        local ox, oy = tx - x, ty - y
        local on = math.sqrt(ox * ox + oy * oy)
        if on > 0.5 then tx, ty = tx - oy / on * (sh + wide), ty + ox / on * (sh + wide) end
    end
    local off = 0
    local bx, by = tx - x, ty - y
    if bx * bx + by * by > 0.04 then off = angle(math.atan2(by, bx) - math.atan2(fy, fx)) end
    if c.turnSide ~= nil then
        if math.abs(off) < Drive.ROUND_DONE then c.turnSide = nil
        elseif off * c.turnSide < 0 and math.abs(off) > math.pi / 2 then off = off + c.turnSide * 2 * math.pi end
    end
    local h = math.atan2(fy, fx)
    local turning = c.h ~= nil and dt > 0 and angle(h - c.h) / dt or 0
    c.turning = c.turning ~= nil and c.turning + (turning - c.turning) * (1 - 0.7 ^ math.min(4, dt * 60)) or turning
    c.h, c.off = h, off
    local side
    if Drive.YAW then
        local cap = math.min(Drive.YAW_MOST, math.abs(v) / Drive.TURN_R, Drive.GRIP / math.max(0.5, math.abs(v)))
        local dist = math.sqrt(bx * bx + by * by)
        local mean = dist > 0.5 and 2 * math.max(1, math.abs(v)) * (math.abs(off) >= math.pi / 2 and (off > 0 and 1 or -1) or math.sin(off)) / dist * Drive.YAW_K or Drive.YAW_GAIN * off
        if c.turnSide ~= nil then mean = c.turnSide * cap
        elseif (c.flowLeft ~= nil or wide ~= 0) and c.back == nil and sh == 0 and v > 0.4 then
            local by2 = Drive.follow(c, x, y, leg, t, h, v)
            if by2 ~= nil then mean = by2 end
        end
        if mean > cap then mean = cap elseif mean < -cap then mean = -cap end
        if c.tow ~= nil and v > 0 then mean = Drive.towHold(c, h, v, mean) end
        if Drive.TAIL_HOLD and ((mean > 0 and c.noLeft) or (mean < 0 and c.noRight)) then mean = 0 end
        local short = mean - c.turning
        c.yi = (c.yi or 0) + short * Drive.YAW_HOLD * dt
        if c.yi > Drive.YAW_HOLD_MOST then c.yi = Drive.YAW_HOLD_MOST elseif c.yi < -Drive.YAW_HOLD_MOST then c.yi = -Drive.YAW_HOLD_MOST end
        if math.abs(v) < 0.5 then c.yi = 0 end
        c.yaw = mean
        side = Drive.YAW_PUSH * short + c.yi
        if c.tow ~= nil and v < 0.3 and c.back == nil then side, c.yi = 0, 0 end
    else
        side = Drive.STEER * off - Drive.DAMP * c.turning
    end
    if side > Drive.SIDE_MOST then side = Drive.SIDE_MOST elseif side < -Drive.SIDE_MOST then side = -Drive.SIDE_MOST end
    if not Drive.YAW then side = side * math.min(1, math.abs(v) / 2) end
    local top = (c.kmhNow or c.kmh) / 3.6
    local want = top / (1 + Drive.TURN_SLOW * math.abs(off))
    local ease = math.sqrt(2 * Drive.EASE * math.max(0, left - 0.4))
    if ease < want then want = ease end
    local corner = c.cornerV
    c.cornerIn = (c.cornerIn or 0) - dt
    if corner == nil or c.cornerIn <= 0 or c.cornerOf ~= c.path then
        corner = Drive.corners(c, leg, t, top)
        c.cornerV, c.cornerIn, c.cornerOf = corner, 0.05, c.path
    end
    if corner < want then want = corner end
    do
        local dist = math.sqrt(bx * bx + by * by)
        local so = math.abs(off) >= math.pi / 2 and 1 or math.abs(math.sin(off))
        if dist > 0.5 and so > 0.05 then
            local arc = math.sqrt(Drive.grip(dist / (2 * so)) * dist / (2 * so))
            if arc < Drive.CRAWL then arc = Drive.CRAWL end
            if arc < want then want = arc end
        end
        if c.turnSide ~= nil and want > Drive.ROUND_MS then want = Drive.ROUND_MS end
    end
    if c.gap ~= nil then
        local g = math.sqrt(2 * Drive.HARD * math.max(0, c.gap - Drive.GAP - math.abs(v) * 0.25))
        if g < want then want = g end
    end
    if c.plow ~= nil and c.plow < want and not c.ram then want = c.plow end
    if c.fine ~= nil and c.tail ~= nil and c.tail > 1 then
        local fl = left - c.tail
        local ev = math.sqrt(Drive.CRAWL * Drive.CRAWL + 2 * Drive.CORNER_EASE * math.max(0, fl - 3))
        if ev < want then want = ev end
    end
    if c.far ~= nil then
        local pv = math.max(Drive.CRAWL, c.far / Drive.PREVIEW_S)
        if pv < want then want = pv end
    end
    if c.verge and c.exact and want > Drive.GRASS_MS then want = Drive.GRASS_MS end
    if c.nudge and want > Drive.NUDGE_MS then want = Drive.NUDGE_MS end
    if c.squeeze ~= nil then
        local w = math.sqrt(Drive.TIGHT_MS * Drive.TIGHT_MS + 2 * Drive.PONDER_EASE * c.squeeze)
        if w < want then want = w end
    end
    if c.lane ~= nil and c.head ~= nil and c.onWay ~= nil then
        local w = math.max(Drive.PONDER_MS, math.sqrt(2 * Drive.PONDER_EASE * math.max(0, c.onWay - Drive.EARLY)))
        if w < want then want = w end
    end
    if c.halt then want = 0 end
    c.want = want
    if c.back ~= nil then
        c.i = 0
        local a = v > -(c.tow ~= nil and Drive.TOW_MS or Drive.BACK_MS) and -Drive.BACK_PUSH or 0
        if c.tow ~= nil then
            local b = c.back
            b.shove = math.max(0, math.min(Drive.TOW_START, (b.shove or 0) + (v > -0.5 and Drive.TOW_GAS or -Drive.TOW_GAS * 2) * dt))
            if a < 0 then a = a - b.shove end
            if v > 0.3 then a = -Drive.BRAKE_SOFT
            elseif v < -Drive.TOW_MS * 1.25 then a = math.min(Drive.BRAKE_MOST, (-v - Drive.TOW_MS) * Drive.SLOWS) end
            side = 0
            if v < -0.2 then
                local short = Drive.towBack(c, h, -v) - c.turning
                c.back.push = math.max(-Drive.TOW_HOLD_MOST, math.min(Drive.TOW_HOLD_MOST, (c.back.push or 0) + short * Drive.TOW_HOLD * dt))
                side = math.max(-Drive.TOW_SIDE, math.min(Drive.TOW_SIDE, math.min(Drive.TOW_PUSH, Drive.TOW_FRAME / math.max(dt, 0.001)) * short + c.back.push))
                c.back.short, c.sideOut = short, side
            end
        elseif c.back.to ~= nil then
            if v > 0.3 then a = -Drive.BRAKE_SOFT end
            local b = c.back
            if v < -0.3 then
                local leg2, t2 = onPath(b.along, x, y)
                b.along.leg = leg2
                local r = Drive.follow(b.along, x, y, leg2, t2, h, v)
                local cap = math.min(Drive.YAW_MOST, math.abs(v) / Drive.TURN_R)
                r = math.max(-cap, math.min(cap, r or 0))
                side = math.max(-Drive.SIDE_MOST, math.min(Drive.SIDE_MOST, Drive.YAW_PUSH * (r - c.turning)))
            else side = 0 end
            c.yi = 0
        end
        c.a = a
        return a, side
    end
    local err = want - v
    if math.abs(err) < Drive.NEAR_MS then c.i = c.i + err * Drive.HOLD * dt else c.i = c.i * (1 - 2 * dt) end
    if c.i > Drive.HOLD_MOST then c.i = Drive.HOLD_MOST elseif c.i < -Drive.HOLD_MOST then c.i = -Drive.HOLD_MOST end
    if want == 0 and math.abs(v) < 0.5 then c.i = 0 end
    local a = err * (err < 0 and Drive.SLOWS or Drive.GAS) + c.i
    local most = Drive.PUSH_MOST
    if c.pull ~= nil then
        local top = math.max(30, c.top or 0)
        local late = math.max(0, math.min(1, (top - v * 3.6) / (top * (1 - Drive.LATE))))
        most = math.max(0.05, (Drive.YOURS * Drive.PULL_REF * c.pull * (c.verge and c.rough or 1) * late + (c.dragged or Drive.DRAG[1])) / Drive.GAIN)
    end
    if c.verge and c.exact then most = math.max(most, Drive.GRASS_PUSH) end
    local brake = c.gap == nil and c.exact and Drive.BRAKE_SOFT or Drive.BRAKE_MOST
    if a > most then a = most elseif a < -brake then a = -brake end
    if v < 0.2 and a < 0 then a = 0 end
    if v < -0.2 then a = math.min(Drive.BRAKE_MOST, -v * Drive.SLOWS) end
    c.aWant = a
    local a0, s0 = c.aOut or 0, c.sideOut or 0
    local da, ds = Drive.JERK * dt, Drive.SIDE_JERK * dt
    if a > -3 then
        if a > a0 + da then a = a0 + da elseif a < a0 - da * 2 then a = a0 - da * 2 end
    end
    if side > s0 + ds then side = s0 + ds elseif side < s0 - ds then side = s0 - ds end
    if v < 0.2 and v > -0.2 and a < 0 then a = 0 end
    HN.tryOnce("drive.felt", Drive.felt, c, v, a, dt)
    c.aOut, c.sideOut = a, side
    c.a = a
    return a, side
end

function Drive.felt(c, v, a, dt)
    local w = c.feel
    if c.tow ~= nil and a > 0.05 and v < 0.5 and v > -0.2 then
        c.dragged = math.min(Drive.TOW_START, (c.dragged or Drive.DRAG[1]) + Drive.TOW_GAS * dt)
        c.feel = nil
        return
    end
    if a <= 0.05 or v < 0.5 then c.feel = nil return end
    if w == nil then
        c.feel = { v = v, t = 0, p = 0 }
        return
    end
    w.t, w.p = w.t + dt, w.p + (c.aOut or 0) * dt
    if w.t < Drive.FELT_S then return end
    local drag = Drive.GAIN * w.p / w.t - (v - w.v) / w.t
    drag = math.max(Drive.DRAG[2], math.min(c.tow ~= nil and Drive.TOW_START or Drive.DRAG[3], drag))
    local was = c.dragged or Drive.DRAG[1]
    c.dragged = was + (drag - was) * Drive.FELT
    w.v, w.t, w.p = v, 0, 0
end

function Drive.tick()
    if not anyone() then return end
    if HN.disabled["drive.look"] or HN.disabled["drive.looking"] then
        for n = #Drive.on, 1, -1 do Drive.stop(Drive.on[n].v, "stopped") end
        return
    end
    local now = getTimestampMs()
    for n = 1, #Drive.on do
        local c = Drive.on[n]
        local v = c.v
        if c.lane ~= nil and not c.lane.done then
            local gone = now - (c.at or now)
            Lane.work(c.lane, 1000, math.max(Lane.BUDGET_MS, math.min(Drive.WORK_MOST, gone * Drive.WORK_SHARE)))
        end
        if not c.done and not v:isRemovedFromWorld() then
            local dt = (now - (c.at or now)) / 1000
            if dt > 0.1 then dt = 0.1 end
            c.at = now
            v:getForwardVector(f3)
            local fx, fy = f3:x(), f3:z()
            local l = math.sqrt(fx * fx + fy * fy)
            if l > 0.001 then
                fx, fy = fx / l, fy / l
                local ms = math.abs(v:getCurrentSpeedKmHour()) / 3.6
                v:getLinearVelocity(vel)
                if vel:x() * fx + vel:z() * fy < 0 then ms = -ms end
                c.ms = ms
                local a, side = Drive.think(c, v:getX(), v:getY(), fx, fy, ms, dt)
                if c.standing and c.back == nil then
                    if not c.braked then c.braked = true v:setBrakingForce(c.brake) end
                else
                    if c.braked then c.braked = false end
                    v:setBrakingForce(0)
                    local m = c.mass
                    local k = dt * Drive.RATE
                    local al = a * (c.drag or 1)
                    push:set((fx * al - fy * side) * m * k, 0, (fy * al + fx * side) * m * k)
                    at:set(fx * Drive.NOSE, 0, fy * Drive.NOSE)
                    v:addImpulse(push, at)
                    Drive.count.pushes = Drive.count.pushes + 1
                end
                if not c.wires then
                    local R = Drive.RPM
                    local rpm = math.min(R[4], R[1] + math.abs(v:getCurrentSpeedKmHour()) * R[2] + math.max(0, c.standing and 0 or a) * R[3])
                    c.rpm = (c.rpm or R[1]) + (rpm - (c.rpm or R[1])) * math.min(1, dt * 4)
                    v:setEngineSpeed(c.rpm)
                end
            end
        end
    end
end

function Drive.tile(tx, ty, z, v, out, bad, bare)
    local kind, w, n, slow, road = Solid.at(tx, ty, z)
    if kind == nil and slow then out[#out + 1] = { tx + 0.5, ty + 0.5, 0.5, "bush" }
    elseif kind == nil and not road and not bare then out[#out + 1] = { tx + 0.5, ty + 0.5, 0.5, "verge" } end
    if bad ~= nil and bad[tx * 100000 + ty] then kind = "block" end
    if kind == "block" then out[#out + 1] = { tx + 0.5, ty + 0.5, Drive.R_BLOCK, "wall" }
    elseif kind == "post" then out[#out + 1] = { tx + 0.5, ty + 0.5, Drive.R_POST, "wall" } end
    if w then
        out[#out + 1] = { tx, ty + 0.25, Drive.R_WALL, "wall" }
        out[#out + 1] = { tx, ty + 0.75, Drive.R_WALL, "wall" }
    end
    if n then
        out[#out + 1] = { tx + 0.25, ty, Drive.R_WALL, "wall" }
        out[#out + 1] = { tx + 0.75, ty, Drive.R_WALL, "wall" }
    end
    local sq = getCell():getGridSquare(tx, ty, z)
    if sq == nil then return end
    local o = sq:getVehicleContainer()
    if o ~= nil and o ~= v and not behind(o, v) then
        out.cars = out.cars or {}
        if not out.cars[o] then
            out.cars[o] = true
            local n0 = #out
            if o.getForwardVector ~= nil and f3 ~= nil then
                HN.tryOnce("drive.box", function()
                    local half, nose = Drive.size(o)
                    o:getForwardVector(f3)
                    local fx, fy = f3:x(), f3:z()
                    local len = math.sqrt(fx * fx + fy * fy)
                    if len > 0.001 then
                        fx, fy = fx / len, fy / len
                        local cx, cy, reach = o:getX(), o:getY(), math.max(0, nose - half)
                        out[#out + 1] = { cx, cy, half, "car" }
                        out[#out + 1] = { cx + fx * reach, cy + fy * reach, half, "car" }
                        out[#out + 1] = { cx - fx * reach, cy - fy * reach, half, "car" }
                    end
                end)
            end
            if #out == n0 then out[#out + 1] = { tx + 0.5, ty + 0.5, Drive.R_BLOCK, "car" } end
        end
    end
    local l = sq:getMovingObjects()
    for i = 0, l:size() - 1 do
        local m = l:get(i)
        if Drive.BLIND == true and (instanceof(m, "IsoPlayer") or instanceof(m, "IsoZombie") and Body.isNpcBody(m)) then
        elseif instanceof(m, "IsoPlayer") then
            if m:getVehicle() == nil then out[#out + 1] = { m:getX(), m:getY(), Drive.R_BODY, "person" } end
        elseif instanceof(m, "IsoZombie") and not m:isDead() then
            if Body.isNpcBody(m) then
                if Ride.hidden[m] == nil then out[#out + 1] = { m:getX(), m:getY(), Drive.R_BODY, "person" } end
            else out[#out + 1] = { m:getX(), m:getY(), Drive.R_BODY, "dead" } end
        end
    end
end

function Drive.inWay(tx, ty, z, v, bad)
    local kind = Solid.at(tx, ty, z)
    if kind ~= nil or (bad ~= nil and bad[tx * 100000 + ty]) then return "wall" end
    local sq = getCell():getGridSquare(tx, ty, z)
    if sq == nil then return "wall" end
    local o = sq:getVehicleContainer()
    if o ~= nil and o ~= v and not behind(o, v) then return "car" end
    return nil
end

function Drive.scan(c, x, y, z, kmh)
    local leg, t = onPath(c, x, y)
    local ms = kmh / 3.6
    local far = math.min(Drive.SEES, math.max(Drive.SEES_LEAST, 8 + ms * 0.5 + ms * ms / (2 * Drive.HARD)))
    local seen, obs = {}, {}
    local bare = c.flowLeft ~= nil
    local px, py = along(c, leg, t, -3)
    local l0 = nil
    local again = c.farObs ~= nil and c.farOf == c.path and c.back == nil and not c.halt and c.left ~= nil and c.farLeft ~= nil and c.farLeft - c.left < 14
    local keep = {}
    for d = -2, far do
        if again and d > Drive.WIDE_TO then break end
        local tx, ty = along(c, leg, t, d)
        local dx, dy = tx - px, ty - py
        local n = math.sqrt(dx * dx + dy * dy)
        if n < 0.3 then break end
        dx, dy = dx / n, dy / n
        if d == 1 then l0 = -(x - px) * dy + (y - py) * dx end
        local wide = d <= Drive.WIDE_TO and Drive.WIDE or 1
        for s = -wide, wide do
            local qx, qy = math.floor(tx - dy * s), math.floor(ty + dx * s)
            local k = qx * 100000 + qy
            if not seen[k] then
                seen[k] = true
                local n0 = #obs
                Drive.tile(qx, qy, z, c.v, obs, c.bad, bare or d > (c.nose or 2.3) + 15)
                for i = n0 + 1, #obs do
                    local o = obs[i]
                    local ox, oy = o[1] - tx, o[2] - ty
                    o.d, o.l = d + ox * dx + oy * dy, -ox * dy + oy * dx
                    if d > Drive.WIDE_TO then keep[#keep + 1] = o end
                end
            end
        end
        px, py = tx, ty
    end
    do
        local cx, cy = along(c, leg, t, 0)
        local nx, ny = along(c, leg, t, 1)
        local dx, dy = nx - cx, ny - cy
        local n = math.sqrt(dx * dx + dy * dy)
        if n < 0.01 then dx, dy = math.cos(c.h or 0), math.sin(c.h or 0) else dx, dy = dx / n, dy / n end
        if again then
            local on = c.farLeft - c.left
            for i = 1, #c.farObs do
                local o = c.farObs[i]
                o.d = o.d - on
                obs[#obs + 1] = o
            end
            for i = 1, #c.roundObs do
                local o = c.roundObs[i]
                local ox, oy = o[1] - cx, o[2] - cy
                o.d, o.l = ox * dx + oy * dy, -ox * dy + oy * dx
                obs[#obs + 1] = o
            end
            c.farObs = nil
            return obs, far, l0 or 0
        end
        local round = {}
        c.farObs, c.roundObs, c.farOf, c.farLeft = keep, round, c.path, c.left
        local R = Drive.AROUND
        local bx, by = math.floor(x), math.floor(y)
        for ix = -R, R do
            for iy = -R, R do
                local qx, qy = bx + ix, by + iy
                local k = qx * 100000 + qy
                if not seen[k] then
                    seen[k] = true
                    local n0 = #obs
                    Drive.tile(qx, qy, z, c.v, obs, c.bad, true)
                    for i = n0 + 1, #obs do
                        local o = obs[i]
                        local ox, oy = o[1] - cx, o[2] - cy
                        o.d, o.l = ox * dx + oy * dy, -ox * dy + oy * dx
                        round[#round + 1] = o
                    end
                end
            end
        end
    end
    return obs, far, l0 or 0
end

function Drive.roomFor(c)
    if c.nudge then return Drive.ROOM_NUDGE end
    return (c.squeeze == 0 or c.flowLeft ~= nil and c.back == nil) and Drive.ROOM_TIGHT or Drive.ROOM
end

function Drive.pick(obs, l0, ms, half, nose, wDead, now, hold, only, tight)
    local room = (tight or Drive.ROOM) + ms * Drive.ROOM_MS
    local best, bestCost, bGap, bWhat, bDead, bDeadAt, bFull = 0, nil, nil, nil, 0, nil, false
    for i = 1, #Drive.SHIFTS do
        local s = only or Drive.SHIFTS[i]
        local swing = math.max(Drive.SWING_MIN, Drive.SWING * math.abs(s - l0)) + ms * Drive.SWING_S
        local gap, what, dead, deadAt, beside, full, tight, verge = nil, nil, 0, nil, false, true, 0, 0
        for j = 1, #obs do
            local o = obs[j]
            local d = o.d
            if d > nose then
                local k = (d - nose) / swing
                if k > 1 then k = 1 end
                local lat = l0 + (s - l0) * k
                local w = o[4]
                if w == "verge" or w == "bush" then
                    local over = half + 0.5 - math.abs(o.l - lat)
                    if over > 0 and d < nose + 14 then verge = verge + (over > 1 and 1 or over) * (w == "bush" and Drive.BUSH or 1) end
                    w = nil
                end
                local need = half + o[3] + (w == "person" and Drive.ROOM_PERSON or w == "dead" and Drive.ROOM_DEAD or room)
                if w ~= nil and math.abs(o.l - lat) < need and (o.on ~= false or s ~= (now or 0) or w == "person" or w == "dead" or math.abs(o.l - lat) < half + o[3] - Drive.IN_BODY) then
                    if w == "dead" then
                        dead = dead + 1
                        if deadAt == nil or d < deadAt then deadAt = d end
                    elseif gap == nil or d < gap then gap, what = d, w end
                end
                if w ~= nil and w ~= "dead" and math.abs(o.l - s) < need then full = false end
                if w ~= nil and w ~= "dead" and math.abs(o.l - lat) < need + Drive.BERTH then tight = tight + 1 end
            elseif d > -nose - 0.5 and o[4] ~= "dead" and o[4] ~= "verge" and o[4] ~= "bush" and math.abs(o.l - s) < half + o[3] + 0.05 then
                beside = true
            end
        end
        local cost = math.abs(s) * Drive.W_SIDE + ((s ~= (now or 0) and (s ~= 0 or hold)) and (Drive.W_CHANGE + (hold and Drive.W_HOLD or 0)) or 0) + dead * wDead
        if gap ~= nil then cost = cost + (full and 300 or 1000) + (Drive.SEES - gap) * 10 end
        if beside then cost = cost + 500 end
        cost = cost + math.min(4, tight) * Drive.W_BERTH + math.min(40, verge) * Drive.W_VERGE
        if bestCost == nil or cost < bestCost then best, bestCost, bGap, bWhat, bDead, bDeadAt, bFull = s, cost, gap, what, dead, deadAt, full end
        if only ~= nil then break end
    end
    return best, bGap, bWhat, bDead, bDeadAt, bGap ~= nil and bFull
end

function Drive.aim(c, x, y, z, ms, obs)
    local leg, t, own2 = onPath(c, x, y)
    local own = c.exact and math.min(1.5, math.sqrt(own2 or 0)) or 0
    local dev = c.squeeze == 0 and Drive.AIM_DEV_TIGHT or c.flowLeft ~= nil and Drive.AIM_DEV_FLOW or c.exact and Drive.AIM_DEV_STREET or Drive.AIM_DEV
    local most = math.min(Drive.AHEAD_MOST, Drive.AHEAD + ms * Drive.AHEAD_S)
    local half = (c.half or 1) + Drive.roomFor(c)
    local _, _, _, _, onRoad = Solid.at(x, y, z)
    local sh = c.shiftNow or 0
    local far = most
    while far > Drive.AHEAD_LEAST do
        local tx, ty = along(c, leg, t, far)
        local dx, dy = tx - x, ty - y
        local n = math.sqrt(dx * dx + dy * dy)
        local open = true
        if n > 1 then
            local p, gone = c.path, 0
            for i = leg, c.legs do
                local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
                local l = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))
                gone = gone + l * (i == leg and (1 - t) or 1)
                if gone >= far - 0.1 then break end
                local off = math.abs(-(bx - x) * dy + (by - y) * dx) / n
                if off > dev + own * math.max(0, 1 - gone / far) then open = false break end
            end
        end
        if open and n > 1 then
            dx, dy = dx / n, dy / n
            tx, ty = tx - dy * sh, ty + dx * sh
            dx, dy = tx - x, ty - y
            n = math.sqrt(dx * dx + dy * dy)
            dx, dy = dx / n, dy / n
            local d = (c.nose or 2.3) - 1
            while open and d <= n do
                for s = -1, 1, 0.5 do
                    local qx, qy = x + dx * d - dy * s * half, y + dy * d + dx * s * half
                    local kind, _, _, slow, road = Solid.at(qx, qy, z)
                    if kind ~= nil or (slow and s >= -0.5 and s <= 0.5) or (onRoad and c.flowLeft == nil and not road and s == 0 and d > (c.nose or 2.3) + 3) or (c.bad ~= nil and c.bad[math.floor(qx) * 100000 + math.floor(qy)]) then open = false end
                end
                d = d + 0.5
            end
            if open then
                for i = 1, #obs do
                    local o = obs[i]
                    if o[4] == "car" then
                        local ox, oy = o[1] - x, o[2] - y
                        local al = ox * dx + oy * dy
                        if al > 0 and al < n and math.abs(-ox * dy + oy * dx) < half + o[3] then open = false break end
                    end
                end
            end
        end
        if open then return far, tx, ty end
        far = far * 0.75
    end
    local tx, ty = along(c, leg, t, Drive.AHEAD_LEAST)
    return Drive.AHEAD_LEAST, tx, ty
end

function Drive.mark(c, obs, x, y, ax, ay, ms)
    local hx, hy = math.cos(c.h or 0), math.sin(c.h or 0)
    local cx, cy = (ax or x) - x, (ay or y) - y
    local cn = math.sqrt(cx * cx + cy * cy)
    if cn > 0.01 then cx, cy = cx / cn, cy / cn end
    local half, room = c.half or 1, Drive.roomFor(c) + ms * Drive.ROOM_MS
    local nose = c.nose or 2.3
    local left, right = false, false
    for i = 1, #obs do
        local o = obs[i]
        local ox, oy = o[1] - x, o[2] - y
        local need = half + o[3] + room
        local alN = ox * hx + oy * hy
        local w = o[4]
        if w ~= "verge" and w ~= "bush" and w ~= "dead" and alN > -nose - 0.5 and alN < nose * 0.4 then
            local lat = -ox * hy + oy * hx
            if lat > 0 and lat < half + o[3] + Drive.TAIL then left = true
            elseif lat < 0 and -lat < half + o[3] + Drive.TAIL then right = true end
        end
        local on = alN > 0 and math.abs(-ox * hy + oy * hx) < need
        if not on and cn > 0.01 then
            local alC = ox * cx + oy * cy
            on = alC > 0 and alC < cn + 1 and math.abs(-ox * cy + oy * cx) < need
        end
        o.on = on
    end
    c.noLeft, c.noRight = left or nil, right or nil
end

function Drive.arc(c, obs, x, y, ax, ay, side)
    if ax == nil or c.h == nil then return nil end
    local h = c.h
    local bx, by = ax - x, ay - y
    local dist = math.sqrt(bx * bx + by * by)
    if dist < 1 then return nil end
    local off = angle(math.atan2(by, bx) - h)
    if math.abs(off) < Drive.ARC_OFF then return nil end
    side = side or c.turnSide
    if side ~= nil and off * side < 0 and math.abs(off) > math.pi / 2 then off = off + side * 2 * math.pi end
    local so = math.abs(off) >= math.pi / 2 and 1 or math.abs(math.sin(off))
    local R = math.max(Drive.TURN_R, dist / (2 * so))
    local k = (off > 0 and 1 or -1) / R
    local total = math.min(Drive.ARC_MOST, R * math.min(2 * math.abs(off), math.pi))
    local half, nose = c.half or 1, c.nose or 2.3
    local reach = total + nose + 2
    local near = nil
    for i = 1, #obs do
        local o = obs[i]
        local w = o[4]
        if (w == "wall" or w == "car" or w == "person") and HN.dist2(o[1], o[2], x, y) <= reach * reach then
            near = near or {}
            near[#near + 1] = o
        end
    end
    if near == nil then return nil end
    local sh, ch = math.sin(h), math.cos(h)
    local d = 0.5
    while d <= total do
        local h2 = h + k * d
        local s2, c2 = math.sin(h2), math.cos(h2)
        local nx, ny = x + (s2 - sh) / k + c2 * nose, y - (c2 - ch) / k + s2 * nose
        for j = 1, #near do
            local o = near[j]
            local r = o[3] + 0.3
            for e = -1, 1 do
                local qx, qy = nx - s2 * half * e - o[1], ny + c2 * half * e - o[2]
                if qx * qx + qy * qy < r * r then return d + nose, o[4] end
            end
        end
        d = d + 0.5
    end
    return nil
end

Drive.ROUND, Drive.ROUND_DONE = 1.9, 1.1
Drive.ROUND_MS = 2.2
Drive.BACK_ROUND, Drive.ROUND_TRIES = 4, 9
function Drive.turnAbout(c, obs, x, y, ax, ay)
    if c.turnSide ~= nil or ax == nil or c.h == nil then return c.turnSide end
    local off = angle(math.atan2(ay - y, ax - x) - c.h)
    if math.abs(off) < Drive.ROUND then return nil end
    local l, r = Drive.arc(c, obs, x, y, ax, ay, 1) or 99, Drive.arc(c, obs, x, y, ax, ay, -1) or 99
    if math.abs(l - r) > 0.6 then c.turnSide = l > r and 1 or -1 else c.turnSide = off > 0 and 1 or -1 end
    return c.turnSide
end

function Drive.ahead(c, x, y, z, kmh, now)
    if c.blind then return nil end
    local obs, _, l0 = Drive.scan(c, x, y, z, kmh)
    local ms = kmh / 3.6
    if c.flowLeft ~= nil then
        if (c.left or 0) <= c.flowLeft then c.flowLeft = nil
        else
            local l = {}
            for j = 1, #obs do if obs[j][4] ~= "verge" then l[#l + 1] = obs[j] end end
            obs = l
        end
    end
    c.onWay = nil
    if c.exact then
        for j = 1, #obs do
            local o = obs[j]
            if (o[4] == "car" or o[4] == "wall") and o.d > (c.nose or 2.3) and math.abs(o.l) < (c.half or 1) + o[3] + Drive.ROOM and (c.onWay == nil or o.d < c.onWay) then c.onWay = o.d end
        end
    end
    c.nudge = c.exact and c.backAt ~= nil and (c.tried or 0) >= Drive.NUDGE_AT and HN.dist2(x, y, c.backAt[1], c.backAt[2]) < Drive.NUDGE_FAR * Drive.NUDGE_FAR or nil
    c.squeeze = nil
    if c.tights ~= nil then
        local hx, hy = math.cos(c.h or 0), math.sin(c.h or 0)
        for i = 1, #c.tights, 2 do
            local ox, oy = c.tights[i] - x, c.tights[i + 1] - y
            local al, d2 = ox * hx + oy * hy, ox * ox + oy * oy
            if al > -4 and d2 < 900 then
                local d = math.max(0, math.sqrt(d2) - 5)
                if c.squeeze == nil or d < c.squeeze then c.squeeze = d end
            end
        end
    end
    local aimMost, ax, ay = Drive.aim(c, x, y, z, ms, obs)
    c.aimMost = aimMost
    Drive.mark(c, obs, x, y, ax, ay, ms)
    local only = nil
    if c.flowLeft ~= nil and c.back == nil then
        only = 0
        for j = 1, #obs do if obs[j][4] == "dead" or obs[j][4] == "person" then only = nil break end end
    end
    local s, gap, what, dead, deadAt, swing = Drive.pick(obs, l0, ms, c.half or 1, c.nose or 2.3, c.wDead or Drive.W_DEAD, c.shift, c.back ~= nil, only, Drive.roomFor(c))
    local was = c.shift or 0
    if s ~= was and now ~= nil then
        if c.lineAt ~= nil and now - c.lineAt < Drive.LINE_HOLD_MS then
            local s2, gap2, what2, dead2, deadAt2, swing2 = Drive.pick(obs, l0, ms, c.half or 1, c.nose or 2.3, c.wDead or Drive.W_DEAD, was, true, was)
            if gap2 == nil and dead2 <= dead then s, gap, what, dead, deadAt, swing = was, gap2, what2, dead2, deadAt2, swing2 end
        end
        if s ~= was then c.lineAt = now end
    end
    c.shift = s ~= 0 and s or nil
    c.swing = swing or nil
    Drive.turnAbout(c, obs, x, y, ax, ay)
    local gA, wA = Drive.arc(c, obs, x, y, ax, ay)
    if gA ~= nil and (gap == nil or gA < gap) then gap, what, c.arcShut = gA, wA, true else c.arcShut = nil end
    c.seen = #obs
    if what == "person" then
        c.personAt = nil
        for j = 1, #obs do
            local o = obs[j]
            if o[4] == "person" and o.d > 0 and (c.personAt == nil or o.d < c.personAt[3]) then c.personAt = { o[1], o[2], o.d } end
        end
    end
    if dead > 0 and deadAt ~= nil and deadAt - (c.nose or 2.3) < Drive.PLOW_NEAR + ms * ms / (2 * Drive.EASE) then
        c.plow = Drive.PLOW_MS * (c.flee and Drive.FLEE or 1)
        if c.plowAt == nil then
            c.plowAt = now
            Drive.count.plow = (Drive.count.plow or 0) + 1
        end
    else c.plow, c.plowAt = nil, nil end
    if dead > 0 then Drive.count.deadSeen = (Drive.count.deadSeen or 0) + 1 end
    return gap, what
end

local skipped = 0
Drive.HITCH_MS, Drive.PAUSE_MS = 80, 3000
local smooth, frameAt, ownMs = nil, nil, 0
function Drive.smoothly(t)
    local gap = frameAt ~= nil and t - frameAt or 0
    frameAt = t
    local s = smooth
    if s == nil or gap <= 0 or gap > Drive.PAUSE_MS then return end
    s.n, s.ms = s.n + 1, s.ms + gap
    if gap < Drive.HITCH_MS then return end
    s.long = s.long + 1
    local own = ownMs + (HN.Sched ~= nil and HN.Sched.lastWork or 0)
    if own * 2 >= gap then s.ours = s.ours + 1 end
    if gap > s.worst then s.worst, s.worstOwn = gap, own end
end
function Drive.smoothStart() smooth, frameAt, ownMs = { n = 0, ms = 0, long = 0, ours = 0, worst = 0, worstOwn = 0 }, nil, 0 end
function Drive.smoothEnd()
    local s = smooth
    smooth, frameAt = nil, nil
    if s == nil or s.ms < 5000 then return nil end
    HN.log("driving, " .. HN.round(s.ms / 1000) .. " s: " .. HN.round(s.n / s.ms * 1000) .. " frames a second, " .. s.long .. " hitches of " .. Drive.HITCH_MS .. " ms or more, " .. s.ours
        .. " of them by our own work" .. (s.long > 0 and "; the worst " .. HN.round(s.worst) .. " ms, " .. HN.round(s.worstOwn) .. " of it ours" or ""))
    return s
end
function Drive.onTick()
    if Drive.EVERY ~= nil then
        skipped = skipped + 1
        if skipped < Drive.EVERY then return end
        skipped = 0
    end
    local t0, k = getTimestampMs(), Drive.count
    HN.tryOnce("drive.smooth", Drive.smoothly, t0)
    HN.tryOnce("drive.tick", Drive.tick)
    local ms = getTimestampMs() - t0
    ownMs = ms
    k.ticks, k.tickMs = (k.ticks or 0) + 1, (k.tickMs or 0) + ms
    if ms > (k.tickWorst or 0) then k.tickWorst = ms end
end

Drive.STALL_MS, Drive.TRY_MS, Drive.START_S = 1500, 1000, 20
function Drive.engine(c, now)
    local v = c.v
    if v:isEngineRunning() then
        if c.stalled ~= nil then
            if not c.first then HN.log("the engine runs again") end
            c.stalled, c.tryAt, c.first = nil, nil, nil
        end
        return false
    end
    if c.stalled == nil then
        c.stalled, c.tryAt = now, now + Drive.STALL_MS
        Drive.count.stalled = (Drive.count.stalled or 0) + 1
        HN.log("the engine of the car they drive has stopped")
        if HN.proof ~= nil then HN.proof("engine stopped on the way", Store.get(c.id), "") end
    elseif now >= c.tryAt then
        c.tryAt = now + Drive.TRY_MS
        if v:isEngineWorking() then v:tryStartEngine(true) end
    end
    return now - c.stalled > Drive.START_S * 1000
end

Drive.LIGHT_MS = 5000
function Drive.lights(c, now)
    if HN.Goals == nil or (c.lightAt ~= nil and now - c.lightAt < Drive.LIGHT_MS) then return end
    c.lightAt = now
    HN.tryOnce("drive.car", Drive.car, c)
    c.fit = Drive.fit(Store.get(c.id))
    local dark = HN.Goals.isNight() == true
    if dark == (c.lit == true) then return end
    c.lit = dark or nil
    c.v:setHeadlightsOn(dark)
end

local function finish(c, why)
    c.done = true
    local v = c.v
    local gone = v:isRemovedFromWorld()
    if not gone then
        HN.tryOnce("drive.off", function()
            v:setBrakingForce(c.brake)
            v:engineDoShuttingDown()
            if c.lit then v:setHeadlightsOn(false) end
            if HN.Car ~= nil then HN.Car.running(v, false) end
        end)
    end
    for i = #Drive.on, 1, -1 do if Drive.on[i] == c then table.remove(Drive.on, i) end end
    if not anyone() and hooked then
        hooked = false
        Events.OnTick.Remove(Drive.onTick)
        HN.tryOnce("drive.smooth", Drive.smoothEnd)
    end
    local rec = Store.get(c.id)
    if why == "taken" and rec ~= nil and rec.ride ~= nil then rec.ride.drv = nil end
    Drive.last = { id = c.id, why = why, x = not gone and v:getX() or nil, y = not gone and v:getY() or nil }
    Drive.count[why] = (Drive.count[why] or 0) + 1
    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " stops driving: " .. why)
    if Drive.over ~= nil then HN.tryOnce("drive.over", Drive.over, c, why) end
end

function Drive.stop(v, why)
    local c = Drive.of(v)
    if c ~= nil then finish(c, why or "stopped") end
end

function Drive.look(now)
    if not anyone() then return end
    local t0 = getTimestampMs()
    Solid.t = t0
    HN.tryOnce("drive.looking", Drive.looking, now)
    Solid.t = nil
    local ms, k = getTimestampMs() - t0, Drive.count
    k.looks, k.lookMs = (k.looks or 0) + 1, (k.lookMs or 0) + ms
    if ms > (k.lookWorst or 0) then k.lookWorst = ms end
end

function Drive.looking(now)
    for n = #Drive.on, 1, -1 do
        local c = Drive.on[n]
        local v = c.v
        local rec = Store.get(c.id)
        if v:isRemovedFromWorld() then finish(c, "gone")
        elseif rec == nil or rec.ride == nil or Ride.cars[c.id] ~= v then finish(c, "stopped")
        elseif v:getCharacter(0) ~= nil then finish(c, "taken")
        else
            local x, y, kmh = v:getX(), v:getY(), v:getCurrentSpeedKmHour()
            if not v:isPhysicsActive() and not c.standing then v:setPhysicsActive(true) end
            if c.wires ~= nil and now >= c.wires then
                v:tryHotwire(Drive.level(rec, "Electricity"))
                if v:isHotwired() then
                    c.wires = nil
                    HN.tryOnce("drive.on", ignite, c, true)
                    HN.log(Store.fullName(rec) .. " has the car hotwired")
                elseif v:isHotwiredBroken() then
                    c.wires = nil
                    c.spoilt = true
                else c.wires = now + Drive.wireMs(rec) end
            end
            if c.boarding then
                c.boarding = now - c.from < (c.boardS or Drive.BOARD_S) * 1000 and Drive.awaited(c, rec) or nil
            end
            if Drive.LANES and c.coarse ~= nil then Drive.lanes(c, rec) end
            local shot = false
            if c.wires == nil then
                shot = HN.tryOnce("drive.engine", Drive.engine, c, now) == true
                HN.tryOnce("drive.lights", Drive.lights, c, now)
            end
            c.halt = c.wires ~= nil or c.boarding == true or c.planning == true or c.stalled ~= nil or nil
            if c.back ~= nil then Drive.backing(c, rec, x, y, now) end
            local moved = c.lx ~= nil and math.sqrt(HN.dist2(x, y, c.lx, c.ly)) or 0
            c.lx, c.ly = x, y
            local dry = moved > 0 and HN.tryOnce("drive.burn", Drive.burn, v, moved) == true
            if c.kmhWas ~= nil and c.kmhWas - math.abs(kmh) > Drive.CRASH_KMH and not Drive.playerAboard(v) then
                Drive.count.crash = Drive.count.crash + 1
                HN.tryOnce("drive.crash", Ride.crashed, v, (c.kmhWas - math.abs(kmh)) * Drive.CRASH_F)
            end
            HN.tryOnce("drive.wear", Drive.wear, c, now, kmh)
            if HN.CarSiege ~= nil and math.abs(kmh) > HN.CarSiege.RUN_KMH then HN.tryOnce("drive.hits", HN.CarSiege.hits, v, HN.RT.bodies[c.id], now, true) end
            c.kmhWas = math.abs(kmh)
            local town = false
            if HN.Roads ~= nil then
                local _, t2 = HN.Roads.kind(x, y)
                town = t2 == true
            end
            local means = c.kmh * (c.fit or 1)
            if c.top ~= nil then
                if c.flee then means = math.max(means, c.top * (0.7 + 0.3 * c.nerve)) end
                if means > c.top then means = c.top end
            end
            c.kmhNow = means * (town and not c.flee and Drive.TOWN or 1)
            local _, _, _, _, street = Solid.at(math.floor(x), math.floor(y), c.z)
            c.verge = not street or nil
            local d, what = Drive.ahead(c, x, y, c.z, math.abs(kmh), now)
            c.gap, c.what = d, what
            if c.exact then
                Drive.onLine(c, x, y)
                if HN.RoadMap ~= nil and not Drive.playerAboard(v) then HN.tryOnce("roadmap.went", HN.RoadMap.went, rec, x, y) end
                local tr = c.trail
                if tr == nil then tr = {} c.trail = tr end
                if c.back == nil and (c.ms or 0) > 0.3 and (tr[1] == nil or HN.dist2(tr[#tr][1], tr[#tr][2], x, y) >= 4) then
                    tr[#tr + 1] = { x, y, c.h or 0 }
                    if #tr > 30 then table.remove(tr, 1) end
                end
                if c.onWay ~= nil or c.moreLeft ~= nil then HN.tryOnce("drive.early", Drive.early, c, x, y, now) end
            end
            if c.tow ~= nil and c.back == nil then HN.tryOnce("drive.swing", Drive.swing, c, x, y) end
            if c.park ~= nil then HN.tryOnce("drive.parks", Drive.parks, c, x, y, now) end
            if d ~= nil and d <= Drive.GAP + 0.5 then
                if c.waitAt == nil then
                    c.waitAt = now
                    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " stops the car: " .. what .. " in the way")
                end
            elseif d == nil or d > Drive.GAP + 2 then c.waitAt = nil end
            c.standing = c.back == nil and c.want ~= nil and c.want < 0.3 and math.abs(kmh) < 1.5
            if c.left ~= nil and c.left <= Drive.THERE and math.abs(kmh) < 1.5 then finish(c, "there")
            elseif dry then finish(c, "dry")
            elseif shot then finish(c, "engine")
            elseif c.spoilt then finish(c, "wires")
            elseif HN.RT.edgeDist ~= nil and HN.RT.edgeDist(x, y) < Drive.EDGE and not Drive.playerAboard(v) then finish(c, "edge")
            elseif c.waitAt ~= nil and now - c.waitAt > Drive.WAIT_S * 1000 then finish(c, "blocked")
            elseif c.back == nil and not c.halt then
                local near = c.left ~= nil and (c.left <= Drive.THERE + (c.nose or 2.3) or c.tow ~= nil and c.left <= Drive.TOW_THERE or (c.loose ~= nil and c.left <= c.loose and c.backAt ~= nil and HN.dist2(x, y, c.backAt[1], c.backAt[2]) <= 100))
                local hard = 1.5 * math.min(1, c.pull or 1)
                if what == "person" and HN.CarExtras ~= nil then HN.tryOnce("drive.horn", HN.CarExtras.move, c, now) end
                local still = what ~= "person"
                if c.waitAt ~= nil and what == "person" and c.exact and c.personAt ~= nil and now - c.waitAt > Drive.PERSON_S * 1000 then
                    still = true
                    c.bad = c.bad or {}
                    c.bad[math.floor(c.personAt[1]) * 100000 + math.floor(c.personAt[2])] = true
                end
                if c.waitAt ~= nil and still and math.abs(kmh) < 1 and c.standing and now - c.waitAt > ((c.swing or c.arcShut) and 1.2 or Drive.BACK_WAIT_S) * 1000 then
                    if near then finish(c, "there") else Drive.backUp(c, rec, x, y, now, "blocked", false) end
                elseif c.aWant ~= nil and c.aWant > hard and math.abs(kmh) < 1.5 and not c.standing then
                    if c.stuckAt == nil then c.stuckAt = now end
                    if now - c.stuckAt > Drive.STUCK_S * 1000 then
                        if near then finish(c, "there") else Drive.backUp(c, rec, x, y, now, "stuck", true) end
                    end
                elseif c.want ~= nil and c.want > 2.5 and math.abs(kmh) / 3.6 < c.want * Drive.SCRAPE and c.aWant ~= nil and c.aWant > hard and not c.standing and not Drive.soft(c, x, y) then
                    if c.scrapeAt == nil then c.scrapeAt = now end
                    if now - c.scrapeAt > Drive.SCRAPE_S * 1000 then
                        if near then finish(c, "there") else Drive.backUp(c, rec, x, y, now, "stuck", true) end
                    end
                else c.stuckAt, c.scrapeAt = nil, nil end
            end
        end
    end
end

function Drive.soft(c, x, y)
    local _, _, _, a = Solid.at(x, y, c.z)
    local fx, fy = math.cos(c.h or 0), math.sin(c.h or 0)
    local _, _, _, b = Solid.at(x + fx * (c.nose or 2.3), y + fy * (c.nose or 2.3), c.z)
    return a or b
end

local towF = nil
Drive.TOW_MS = 1.6
Drive.TOW_LONG, Drive.TOW_HITCH = 2, 2.4
Drive.TOW_LONGEST = 14
Drive.TOW_FRAME = 0.33
Drive.TOW_PUSH, Drive.TOW_HOLD, Drive.TOW_HOLD_MOST, Drive.TOW_SIDE = 20, 30, 10, 16
Drive.TOW_AIM = 5.5
Drive.TOW_FOLD = 0.55
Drive.TOW_HANDS, Drive.TOW_TURN = 1.6, 2.4
local function wrap(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end
local function towHeading(o)
    towF = towF or Vector3f.new()
    o:getForwardVector(towF)
    return math.atan2(towF:z(), towF:x())
end
local function towAim(c, x, y, g)
    local fx, fy = math.cos(g), math.sin(g)
    local tr = c.trail
    local at = math.max(Drive.TOW_AIM, (Drive.towSize(c.v, c.tow)) * 1.25)
    for i = tr ~= nil and #tr or 0, 1, -1 do
        local dx, dy = tr[i][1] - x, tr[i][2] - y
        local back = -(dx * fx + dy * fy)
        if back > 2 and dx * dx + dy * dy >= at * at then return math.atan2(-dy, -dx) end
        if #tr - i > 30 then break end
    end
    return nil
end
local tows = {}
function Drive.towSize(v, o)
    local key = tostring(v:getScriptName()) .. "+" .. tostring(o:getScriptName())
    local t = tows[key]
    if t ~= nil then return t[1], t[2] end
    t = { Drive.TOW_LONG, Drive.TOW_HITCH }
    HN.tryOnce("drive.towSize", function()
        local own, his = v:getScript(), o:getScript()
        local a, b = own:getAttachmentById(v:getTowAttachmentSelf() or "trailer"), his:getAttachmentById(v:getTowAttachmentOther() or "trailer")
        if a ~= nil then t[2] = math.max(1, math.min(8, math.abs(a:getOffset():z()))) end
        local n, sum = his:getWheelCount(), 0
        for i = 0, n - 1 do sum = sum + his:getWheel(i):getOffset():z() end
        if b ~= nil and n > 0 then t[1] = math.max(1, math.min(Drive.TOW_LONGEST, b:getOffset():z() - sum / n)) end
    end)
    tows[key] = t
    HN.log("a trailer behind: " .. HN.round(t[1] * 10) / 10 .. " tiles from the hitch to its wheels, the hitch " .. HN.round(t[2] * 10) / 10 .. " behind the car's middle (" .. key .. ")")
    return t[1], t[2]
end
Drive.WIDE_RATE = 0.24
Drive.WIDE_LEAST, Drive.WIDE_MOST = 0.35, 4
Drive.WIDE_DONE = 0.45
Drive.TOW_START, Drive.TOW_GAS = 7, 2.5
function Drive.swing(c, x, y)
    local long = Drive.towSize(c.v, c.tow)
    local leg, t = onPath(c, x, y)
    local step, seen = 1.5, long * 1.2 + 13
    local px, py = along(c, leg, t, 0)
    local last, first, stop, turn = nil, nil, nil, 0
    for d = step, seen + 14, step do
        local qx, qy, left = along(c, leg, t, d)
        local dx, dy = qx - px, qy - py
        if dx * dx + dy * dy > 0.2 then
            local a = math.atan2(dy, dx)
            if last ~= nil then
                local b = angle(a - last)
                if math.abs(b) > 0.05 and (first == nil and d <= seen or first ~= nil and b * turn > 0 and d - stop < 4.6) then
                    first, stop, turn = first or d, d, turn + b
                end
            end
            last = a
        end
        px, py = qx, qy
        if left ~= nil and left <= d - 0.01 then break end
    end
    if first == nil or math.abs(turn) < Drive.WIDE_DONE then c.wideTo = 0 return end
    local R = math.max(3, (stop - first + step) / math.abs(turn))
    local w = math.min(Drive.WIDE_MOST, long * long / (2 * R), long * 0.7)
    if w < Drive.WIDE_LEAST then c.wideTo = 0 return end
    local side = turn > 0 and -1 or 1
    local half = (c.half or 1) + 0.35
    local function clear(o)
        for d = 0, math.max(first, 3), 3 do
            local ax, ay = along(c, leg, t, d)
            local bx, by = along(c, leg, t, d + 1.5)
            local dx, dy = bx - ax, by - ay
            local l = math.sqrt(dx * dx + dy * dy)
            if l > 0.3 then
                local tx, ty = math.floor(ax - dy / l * side * (o + half)), math.floor(ay + dx / l * side * (o + half))
                local kind, _, _, _, road = Solid.at(tx, ty, c.z)
                if kind ~= nil or road ~= true or Drive.inWay(tx, ty, c.z, c.v, c.bad) ~= nil then return false end
            end
        end
        return true
    end
    while w >= Drive.WIDE_LEAST and not clear(w) do w = w - 0.5 end
    c.wideTo = w >= Drive.WIDE_LEAST and side * w or 0
end
Drive.TOW_MOST = 0.68
function Drive.towHold(c, h, v, mean)
    local long, hitch = Drive.towSize(c.v, c.tow)
    local bent = wrap(h - towHeading(c.tow))
    c.bent = bent
    local side = mean >= 0 and 1 or -1
    local b = bent * side
    local most = (v / long * math.sin(b) + (Drive.TOW_MOST - b) * 1.5) / (1 + hitch / long)
    if most < 0 then most = 0 end
    return math.abs(mean) > most and side * most or mean
end
function Drive.towBack(c, h, u)
    local o = c.tow
    local g = towHeading(o)
    local bent = wrap(h - g)
    c.bent = bent
    local aim = towAim(c, o:getX(), o:getY(), g)
    if aim == nil then
        c.back.tg = c.back.tg or g
        aim = c.back.tg
    end
    local want = math.max(-Drive.TOW_FOLD, math.min(Drive.TOW_FOLD, -Drive.TOW_TURN * wrap(aim - g)))
    local long, hitch = Drive.towSize(c.v, o)
    local r = (-u / long * math.sin(bent) - Drive.TOW_HANDS * (bent - want)) / (1 + hitch / long)
    local cap = math.min(Drive.YAW_MOST, u / Drive.TURN_R)
    return math.max(-cap, math.min(cap, r))
end

Drive.TOW_BACK = 12
Drive.TOW_BENT = 0.72
Drive.TOW_THERE = 14
function Drive.roomBehind(c, x, y, z, fx, fy)
    local obs = {}
    local seen = {}
    local own, nose, half, known = c.v, c.nose, c.half, false
    if c.tow ~= nil then
        own = c.tow
        if own:isRemovedFromWorld() then return false end
        half, nose = Drive.size(own)
        local g = towHeading(own)
        local tx, ty = math.cos(g), math.sin(g)
        if tx * fx + ty * fy < math.cos(Drive.TOW_BENT) then c.behind = "the trailer, bent round" return false end
        x, y = own:getX(), own:getY()
        local aim = towAim(c, x, y, g)
        known = aim ~= nil
        aim = aim or g
        fx, fy = math.cos(aim), math.sin(aim)
    end
    local back = (nose or 2.3) + 1.5
    for s = -1, 1 do
        for b = back - 1, back do
            local qx, qy = math.floor(x - fx * b - fy * s), math.floor(y - fy * b + fx * s)
            local k = qx * 100000 + qy
            if not seen[k] then
                seen[k] = true
                Drive.tile(qx, qy, z, own, obs, c.bad)
            end
        end
    end
    for i = 1, #obs do
        local o = obs[i]
        local ox, oy = o[1] - x, o[2] - y
        local behind, side = -(ox * fx + oy * fy), math.abs(-ox * fy + oy * fx)
        if o[4] ~= "dead" and o[4] ~= "verge" and o[4] ~= "bush" and not (known and o[4] == "wall") and behind > 0 and behind < back + 0.5 and side < (half or 1) + o[3] + 0.1 then
            c.behind = o[4] .. " at " .. HN.round(o[1], 1) .. "," .. HN.round(o[2], 1)
            return false
        end
    end
    return true
end

function Drive.backUp(c, rec, x, y, now, why, bumped)
    c.stuckAt, c.scrapeAt, c.waitAt, c.blind = nil, nil, nil, nil
    if c.backAt ~= nil and HN.dist2(x, y, c.backAt[1], c.backAt[2]) > Drive.TRY_FRESH * Drive.TRY_FRESH then c.tried = 0 end
    c.backAt = { x, y }
    c.tried = (c.tried or 0) + 1
    if c.tried > (c.turnSide ~= nil and Drive.ROUND_TRIES or c.tries or Drive.TRIES) then return finish(c, why) end
    local fx, fy = math.cos(c.h or 0), math.sin(c.h or 0)
    if bumped then
        c.bad = c.bad or {}
        local reach = (c.nose or 2.3) + 0.4
        c.bad[math.floor(x + fx * reach) * 100000 + math.floor(y + fy * reach)] = true
    end
    Drive.count.backs = (Drive.count.backs or 0) + 1
    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " backs the car up (" .. why .. (c.what ~= nil and ": " .. c.what or "") .. "), try " .. c.tried .. ", at " .. HN.round(x, 1) .. "," .. HN.round(y, 1))
    c.back = { at = now, x = x, y = y, why = why }
    c.standing, c.braked = false, false
end

Drive.OUT = { 16, 34, 50 }
Drive.OUT_TIGHT = 5
Drive.OUT_S = 25
Drive.OUT_MOST = 3
function Drive.backOut(c, job)
    if job.back == nil or job.parks or c.trail == nil then return nil end
    if c.outAt ~= nil and HN.dist2(c.outAt[1], c.outAt[2], c.v:getX(), c.v:getY()) > Drive.TRY_FRESH * Drive.TRY_FRESH then c.outs = 0 end
    if (c.outs or 0) >= Drive.OUT_MOST then return nil end
    local first = job.first or job
    local k = (job.outK or 0) + 1
    local far = Drive.OUT[k]
    if far == nil or c.tow ~= nil and k > 1 then return nil end
    local tr, gone = c.trail, 0
    local x, y = c.v:getX(), c.v:getY()
    for i = #tr, 1, -1 do
        gone = gone + math.sqrt(HN.dist2(x, y, tr[i][1], tr[i][2]))
        x, y = tr[i][1], tr[i][2]
        if gone >= far then
            local halt, plan = c.halt, c.planning
            c.head = nil
            if not Drive.around(c, c.v:getX(), c.v:getY(), x, y, tr[i][3], 4) then return nil end
            c.halt, c.planning = halt, plan
            c.lane.first, c.lane.outK, c.lane.out = first, k, i
            return c.lane
        end
    end
    return nil
end
local function backTo(c, job, rec, now)
    local tr, p = c.trail, {}
    for i = job.out, #tr do p[#p + 1], p[#p + 2] = tr[i][1], tr[i][2] end
    local x, y = c.v:getX(), c.v:getY()
    if HN.dist2(p[#p - 1], p[#p], x, y) > 0.25 then p[#p + 1], p[#p + 2] = x, y end
    if #p < 4 then return end
    local L = { path = p, legs = #p / 2 - 1, leg = 1 }
    L.leg = math.max(1, L.legs - 2)
    c.back = { at = now, x = x, y = y, why = "blocked", to = tr[job.out], along = L }
    c.outs, c.outAt = (c.outs or 0) + 1, { x, y }
    c.standing, c.braked, c.waitAt, c.stuckAt, c.scrapeAt = false, false, nil, nil, nil
    for i = #tr, job.out + 1, -1 do tr[i] = nil end
    Drive.count.outs = (Drive.count.outs or 0) + 1
    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " backs out and goes round the other way, at " .. HN.round(x, 1) .. "," .. HN.round(y, 1))
end

function Drive.backing(c, rec, x, y, now)
    local b = c.back
    local fx, fy = math.cos(c.h or 0), math.sin(c.h or 0)
    local gone = math.sqrt(HN.dist2(x, y, b.x, b.y))
    local room = Drive.roomBehind(c, x, y, c.z, fx, fy)
    if c.tow ~= nil then
        if (c.ms or 0) < -0.3 or b.still == nil then b.still = now end
        if now - b.still > 2500 then room, c.behind = false, "something at the trailer" end
    end
    if b.to ~= nil then
        local past = (x - b.to[1]) * math.cos(b.to[3]) + (y - b.to[2]) * math.sin(b.to[3]) <= 0.5
        if math.abs(c.ms or 0) > 0.4 or b.moved == nil then b.moved = now end
        local shut = not room and c.behind ~= nil and (string.sub(c.behind, 1, 6) == "person" or c.tow ~= nil) or now - b.moved > 1500
        if not past and now - b.at < (c.tow ~= nil and 2 or 1) * Drive.OUT_S * 1000 and not shut then return end
        c.back = nil
        c.backs = (c.backs or 0) + 1
        if not past and HN.dist2(x, y, b.to[1], b.to[2]) > 9 then Drive.detour(c, x, y) end
        return
    end
    local open = gone >= (b.least or c.turnSide ~= nil and Drive.BACK_ROUND or Drive.BACK_LEAST) and (c.gap == nil or c.turnSide ~= nil) and not c.blind
    if gone < (c.tow ~= nil and math.max(Drive.TOW_BACK, (Drive.towSize(c.v, c.tow)) * 4) or Drive.BACK_TILES) and now - b.at < (c.tow ~= nil and 3 or 1) * Drive.BACK_S * 1000 and room and not open then return end
    c.back = nil
    c.backs = (c.backs or 0) + 1
    if gone < 0.5 and not room and c.exact and (c.tried or 0) < (c.tries or Drive.TRIES) then
        c.tried = math.max(c.tried or 0, Drive.NUDGE_AT)
        return Drive.detour(c, x, y)
    end
    if gone < 0.5 and not room then
        HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " cannot back up: no room behind (" .. tostring(c.behind) .. "; the car at " .. HN.round(x, 1) .. "," .. HN.round(y, 1) .. ", nose to " .. HN.round(math.deg(c.h or 0)) .. ")")
        return finish(c, b.why)
    end
    if c.turnSide ~= nil then return end
    if Drive.LANES and c.coarse ~= nil then Drive.detour(c, x, y) end
end

local function spot(c, leg, t, far)
    local p = c.path
    for i = leg, c.legs do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local l = math.sqrt(HN.dist2(ax, ay, bx, by))
        local from = i == leg and t or 0
        local rest = l * (1 - from)
        if far <= rest and l > 0 then
            local k = from + far / l
            return ax + (bx - ax) * k, ay + (by - ay) * k, i
        end
        far = far - rest
    end
    return nil
end
Drive.PAST = 60
Drive.PAST_FROM = 10
Drive.PAST_PAD = 26
Drive.PAST_LONG = 25
local function roomy(c, x, y)
    local qx, qy = math.floor(x), math.floor(y)
    for ox = -1, 1 do for oy = -1, 1 do
        if Drive.inWay(qx + ox, qy + oy, c.z, c.v, c.bad) ~= nil then return false end
        local _, _, _, slow = Solid.at(qx + ox, qy + oy, c.z)
        if slow then return false end
    end end
    return true
end
local function wayAt(c, x, y, leg)
    local p = c.path
    for i = leg, c.legs do
        local dx, dy = p[i * 2 + 1] - p[i * 2 - 1], p[i * 2 + 2] - p[i * 2]
        if dx * dx + dy * dy > 0.25 then return math.atan2(dy, dx) end
    end
    return nil
end
Drive.FLOW_ON, Drive.FLOW_LEAD = 18, 0.6
Drive.FLOW_TRIES = 9
Drive.FLOW_GRIP = { 1.3, 2.6, 20 }
Drive.FLOW_SIDE = 2.6
Drive.FLOW_GREED = 1.1
Drive.PILE_GRASS, Drive.PILE_NEAR = 1.4, 3
Drive.BACK_IN = 2
Drive.PILE_WIDE, Drive.PILE_ON = 20, 28
local function lineOf(c)
    if c.line == nil or c.line.of ~= c.coarse and c.coarse ~= nil then c.line = { path = c.coarse or c.path, legs = #(c.coarse or c.path) / 2 - 1, leg = 1, of = c.coarse } end
    return c.line
end
function Drive.onLine(c, x, y)
    local L = lineOf(c)
    local p, best, bestT, bestD, gone = L.path, L.leg, 0, nil, 0
    for i = L.leg, L.legs do
        local ax, ay, dx, dy = p[i * 2 - 1], p[i * 2], p[i * 2 + 1] - p[i * 2 - 1], p[i * 2 + 2] - p[i * 2]
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / l2)) or 0
        local d = HN.dist2(x, y, ax + dx * t, ay + dy * t)
        if bestD == nil or d < bestD - 0.01 then best, bestT, bestD = i, t, d end
        gone = gone + math.sqrt(l2)
        if gone > 60 and i > L.leg then break end
    end
    L.leg = best
    return best, bestT, L
end
function Drive.openAt(c, x, y, from)
    local leg, t, L = Drive.onLine(c, x, y)
    local step, run, open, last, shut = 4, 0, nil, nil, from == nil
    for d = 4, Drive.PAST + 40, step do
        local qx, qy = spot(L, leg, t, d)
        if qx == nil or getCell():getGridSquare(math.floor(qx), math.floor(qy), c.z) == nil then break end
        last = d
        if roomy(c, qx, qy) then
            if run == 0 then open = d end
            run = run + 1
            if shut and run * step >= 20 or run * step >= 20 and d - run * step >= from then break end
        else run, open = 0, nil end
    end
    if last == nil then return nil end
    if run * step >= 20 or run > 0 and spot(L, leg, t, last + step) == nil then
        local d = math.max(open + 4, from or 0)
        local qx, qy = spot(L, leg, t, d)
        if qx == nil then qx, qy = L.path[L.legs * 2 + 1], L.path[L.legs * 2 + 2] end
        return qx, qy, d, false, leg, t, L, last
    end
    local qx, qy = spot(L, leg, t, last - 2)
    return qx, qy, last - 2, true, leg, t, L, last
end
local function around(c, cx, cy, x, y, h0, from)
    local tx, ty, d, full, leg, t, L = Drive.openAt(c, cx, cy, from)
    if tx == nil then return false end
    local px, py = spot(L, leg, t, math.max(0, d - 2))
    if px == nil then
        local n = #L.path
        px, py = L.path[n - 3], L.path[n - 2]
        if HN.dist2(px, py, tx, ty) < 0.01 then px, py = cx, cy end
    end
    local h1 = math.atan2(ty - py, tx - px)
    local long = full or d - (from or 0) > Drive.PAST_LONG
    c.lane = Lane.plan(c.v, x, y, tx, ty, c.z, c.bad, nil, Drive.PAST_PAD, long and Drive.PILE_GRASS or Drive.GRASS)
    if not long then c.lane.offLine = Drive.BACK_IN end
    local job = c.lane
    job.strict, job.greed, job.nearby, job.more = 3, Drive.FLOW_GREED, long and Drive.PILE_NEAR or nil, full or nil
    job.half, job.blocks, job.at = c.half, {}, HN.now()
    if h0 ~= nil then job.ahead = { math.cos(h0), math.sin(h0) } end
    job.plane, job.fin = { tx, ty, math.cos(h1), math.sin(h1), Drive.PILE_WIDE }, {}
    do
        local ax, ay = spot(L, leg, t, 0)
        local dx, dy = tx - ax, ty - ay
        local l = math.sqrt(dx * dx + dy * dy)
        if l > 5 then job.road = { ax, ay, dx / l, dy / l } end
    end
    local function back(on)
        local bx, by, at = spot(L, leg, t, d + on)
        local h2 = nil
        if bx ~= nil then h2 = wayAt(L, bx, by, at) else bx, by, at = L.path[L.legs * 2 + 1], L.path[L.legs * 2 + 2], L.legs end
        job.back = { path = L.path, legs = L.legs, at = at, on = HN.dist2(bx, by, L.path[at * 2 + 1], L.path[at * 2 + 2]) > 1, x = bx, y = by }
        return bx, by, h2
    end
    back(Drive.FLOW_ON)
    if Drive.FLOW then
        job.flow = { h0 = h0, half = c.half, x = x, y = y,
            tailFrom = function(ex, ey)
                local off = math.abs(-(ex - tx) * math.sin(h1) + (ey - ty) * math.cos(h1))
                local on = (full and 15 or 0) + math.max(Drive.FLOW_ON, off * Drive.FLOW_SIDE)
                local fx, fy = ex, ey
                if full then fx, fy = ex + math.cos(h1) * 10, ey + math.sin(h1) * 10 end
                local bx, by, h2 = back(on)
                for k = 1, Drive.FLOW_TRIES do
                    if Lane.along(job, fx, fy, bx, by, c.half + 0.1) >= c.half + 0.1 then break end
                    bx, by, h2 = back(on + k * 8)
                end
                job.flow.h1 = h2
                if not full then return { bx, by } end
                return { ex + math.cos(h1) * 10, ey + math.sin(h1) * 10, bx, by }
            end }
        if c.head ~= nil then
            job.flow.from = function()
                local h = c.head
                if h == nil or h.path ~= c.path then return nil end
                local leg2, t2 = onPath(c, c.v:getX(), c.v:getY())
                local qx, qy, from2 = spot(c, leg2, t2, math.max(3, math.abs(c.ms or 0) * Drive.FLOW_LEAD))
                if qx == nil then return nil end
                h.x, h.y, h.from = qx, qy, from2
                return qx, qy, wayAt(c, qx, qy, from2)
            end
        end
    end
    job.head = c.head
    c.detourAt = 0
    return true
end
Drive.around = around
Drive.FLOW = true

Drive.GRASS = 7
Drive.GRASS_PUSH, Drive.GRASS_MS = 5, 9
Drive.WORK_SHARE, Drive.WORK_MOST = 0.18, 6
Drive.PONDER_EASE, Drive.PONDER_MS = 3, 3
Drive.EARLY = 14
Drive.EARLY_MS = 3000
Drive.EARLY_SOON = 700
function Drive.early(c, x, y, now)
    if not c.exact or c.lane ~= nil or c.back ~= nil or c.halt or c.turnSide ~= nil then return false end
    local more = c.moreLeft ~= nil and (c.left or 0) - c.moreLeft < Drive.PILE_ON
    if not more and (c.onWay == nil or c.onWay < Drive.EARLY) then return false end
    if c.earlyAt ~= nil and now < c.earlyAt then return false end
    c.earlyAt = now + Drive.EARLY_SOON
    local leg, t = onPath(c, x, y)
    local ms = math.abs(c.ms or 0)
    local lead = math.max(4, ms * 1.2)
    if c.onWay ~= nil then lead = math.min(c.onWay - 10, lead) end
    local sx, sy, from = spot(c, leg, t, lead)
    if sx == nil then return false end
    c.head = { from = from, x = sx, y = sy, path = c.path }
    if not around(c, x, y, sx, sy, wayAt(c, sx, sy, from), c.onWay ~= nil and c.flowLeft == nil and c.onWay + 8 or lead + 8) then
        c.head = nil
        HN.dlog("a way round is wanted from " .. HN.round(x, 1) .. "," .. HN.round(y, 1) .. ", and no spot past it to go for yet")
        return false
    end
    c.earlyAt = now + (more and Drive.EARLY_SOON or Drive.EARLY_MS)
    return true
end

Drive.PARK_FROM, Drive.PARK_LAST, Drive.PARK_TRIES = 45, 9, 3
function Drive.parks(c, x, y, now)
    local k = c.park
    if c.left == nil or c.left > Drive.PARK_FROM or c.lane ~= nil or c.back ~= nil or c.halt or c.turnSide ~= nil then return false end
    if c.left < Drive.PARK_LAST or (k.n or 0) >= Drive.PARK_TRIES then c.park = nil return false end
    if k.t ~= nil and now < k.t then return false end
    k.t = now + Drive.EARLY_SOON
    local px, py = nil, nil
    if k.at and getCell():getGridSquare(math.floor(k.x), math.floor(k.y), c.z) ~= nil and Drive.inWay(math.floor(k.x), math.floor(k.y), c.z, c.v, c.bad) == nil then px, py = k.x + 0.5, k.y + 0.5
    elseif HN.Cars ~= nil then px, py = HN.Cars.parkAt(k.x, k.y, c.z, k.short or 0, x, y) end
    if px == nil then return false end
    k.n = (k.n or 0) + 1
    local leg, t = onPath(c, x, y)
    local ex, ey = c.path[c.legs * 2 + 1], c.path[c.legs * 2 + 2]
    if HN.dist2(px, py, ex, ey) <= 4 then c.park = nil return false end
    local sx, sy, from = spot(c, leg, t, math.min(c.left - 3, math.max(4, math.abs(c.ms or 0) * 1.2)))
    if sx == nil then return false end
    c.lane, c.detourAt, c.head = Lane.plan(c.v, sx, sy, px, py, c.z, c.bad, nil, Drive.PAST_PAD, Drive.GRASS), 0, { from = from, x = sx, y = sy, path = c.path }
    c.lane.parks = true
    c.lane.back = { path = c.path, legs = c.legs, at = c.legs, on = false }
    if Drive.FLOW then c.lane.flow = { h0 = wayAt(c, sx, sy, from), half = c.half, x = sx, y = sy, ex = px, ey = py } end
    return true
end

function Drive.detour(c, x, y)
    local leg, t = onPath(c, x, y)
    local p = c.path
    local far, tx, ty, at = Drive.DETOUR, nil, nil, nil
    for i = leg, c.legs do
        local ax, ay, bx, by = p[i * 2 - 1], p[i * 2], p[i * 2 + 1], p[i * 2 + 2]
        local l = math.sqrt(HN.dist2(ax, ay, bx, by))
        local from = i == leg and t or 0
        local rest = l * (1 - from)
        if far <= rest and l > 0 then
            local k = from + far / l
            tx, ty, at = ax + (bx - ax) * k, ay + (by - ay) * k, i
            break
        end
        far = far - rest
    end
    if tx == nil then tx, ty, at = p[c.legs * 2 + 1], p[c.legs * 2 + 2], c.legs end
    local z = c.z
    c.head = nil
    if c.exact and around(c, x, y, x, y, c.h, Drive.PAST_FROM) then
        c.planning, c.halt = true, true
        return
    end
    if not c.exact and Drive.inWay(math.floor(tx), math.floor(ty), z, c.v, c.bad) ~= nil then tx, ty = p[at * 2 + 1], p[at * 2 + 2] end
    c.detourOn = c.exact and HN.dist2(tx, ty, p[at * 2 + 1], p[at * 2 + 2]) > 1 or nil
    c.lane, c.detourAt, c.planning, c.halt = Lane.plan(c.v, x, y, tx, ty, z, c.bad, not c.exact and (c.fine == nil or at > c.fine) and at < c.legs and Lane.SNAP or nil, c.exact and Drive.PAST_PAD or nil, c.exact and Drive.GRASS or nil), at, true, true
    if c.exact then c.lane.strict = 2 end
end

local function rejoin(c, job)
    local new, p, at, legWas = {}, c.path, c.detourAt, c.leg
    if job.back ~= nil then at, c.detourOn = job.back.at, job.back.on or nil end
    local h = c.head
    c.head = nil
    if h ~= nil then
        for i = c.leg, h.from do new[#new + 1], new[#new + 2] = p[i * 2 - 1], p[i * 2] end
        new[#new + 1], new[#new + 2] = h.x, h.y
    end
    for i = h ~= nil and 3 or 1, #job.path do new[#new + 1] = job.path[i] end
    if job.back ~= nil and job.back.x ~= nil and not job.flowed then new[#new + 1], new[#new + 2] = job.back.x, job.back.y end
    if job.back ~= nil then p = job.back.path end
    for i = c.detourOn and at or at + 1, job.back ~= nil and job.back.legs or c.legs do new[#new + 1], new[#new + 2] = p[i * 2 + 1], p[i * 2 + 2] end
    c.detourOn = nil
    local fresh = #job.path / 2 - 1
    if c.fine ~= nil then
        if at <= c.fine then c.fine = fresh + (c.fine - at)
        else
            c.ci = c.ci + (at - c.fine - 1)
            c.fine = fresh
        end
        local tail = 0
        for i = c.fine + 1, #new / 2 - 1 do tail = tail + math.sqrt(HN.dist2(new[i * 2 - 1], new[i * 2], new[i * 2 + 1], new[i * 2 + 2])) end
        c.tail = tail
    end
    c.path, c.legs, c.leg, c.detourAt = new, #new / 2 - 1, 1, nil
    if c.exact then
        sumUp(c)
        local last = (h ~= nil and h.from - legWas + 1 or 0) + #job.path / 2 - 1
        c.flowLeft = job.flowed and (c.cum[math.max(1, math.min(last, c.legs))] or 0) or nil
        if job.flowed then c.shift, c.lineAt = nil, nil end
        c.tights = job.tights ~= nil and #job.tights > 0 and job.tights or nil
        c.moreLeft = nil
        if job.more then
            local ex, ey, last = job.plane[1], job.plane[2], nil
            for i = 1, c.legs do
                if (new[i * 2 + 1] - ex) * job.plane[3] + (new[i * 2 + 2] - ey) * job.plane[4] >= 0 then last = i break end
            end
            c.moreLeft = c.cum[last or c.legs]
        end
    end
end
Drive.rejoin = rejoin

function Drive.piece(c, x, y)
    local p, z = c.coarse, c.z
    local tx, ty, idx, mid = nil, nil, nil, false
    local lx, ly, far = x, y, 0
    local ux, uy = nil, nil
    local moved = false
    for i = c.ci, #p / 2 do
        local px, py = p[i * 2 - 1], p[i * 2]
        local l = math.sqrt(HN.dist2(lx, ly, px, py))
        if far + l > Drive.PIECE * 1.3 then
            local k = (Drive.PIECE - far) / l
            if k > 0.05 then tx, ty, idx, mid, ux, uy = lx + (px - lx) * k, ly + (py - ly) * k, i - 1, true, (px - lx) / l, (py - ly) / l end
            break
        end
        if getCell():getGridSquare(math.floor(px), math.floor(py), z) == nil then
            local got = nil
            for d = 16, l - 1, 8 do
                if getCell():getGridSquare(math.floor(lx + (px - lx) * d / l), math.floor(ly + (py - ly) * d / l), z) ~= nil then got = d else break end
            end
            if got ~= nil and (tx == nil or got >= 24) then tx, ty, idx, mid, ux, uy = lx + (px - lx) * got / l, ly + (py - ly) * got / l, i - 1, true, (px - lx) / l, (py - ly) / l end
            break
        end
        if c.snap ~= nil and i < #p / 2 then
            c.snapped = c.snapped or {}
            if not c.snapped[i] then
                if moved then break end
                c.snapped[i] = true
                local nx, ny = Lane.nearStreet(px, py, z, c.snap)
                if nx ~= nil and (nx ~= px or ny ~= py) then
                    px, py, moved = nx, ny, true
                    p[i * 2 - 1], p[i * 2] = nx, ny
                    l = math.sqrt(HN.dist2(lx, ly, px, py))
                end
            end
        end
        if l > 0.5 then ux, uy = (px - lx) / l, (py - ly) / l end
        far, tx, ty, idx, lx, ly = far + l, px, py, i, px, py
    end
    if tx == nil or getCell():getGridSquare(math.floor(tx), math.floor(ty), z) == nil then return "soon" end
    if mid and c.fine ~= nil and HN.dist2(x, y, tx, ty) < Drive.PIECE_LEAST * Drive.PIECE_LEAST and (c.left or 0) - (c.tail or 0) > Drive.PIECE_SHORT then return "soon" end
    if c.endNear ~= nil and not mid and idx == #p / 2 and not c.endSet then
        local ex, ey = nil, nil
        for k = 1, 4 do
            ex, ey = Lane.nearest(c.v, tx, ty, z, c.endNear * k, c.bad)
            if ex ~= nil then break end
        end
        if ex ~= nil then
            tx, ty, c.endSet = ex, ey, true
            p[#p - 1], p[#p] = ex, ey
            if c.path ~= nil and c.fine ~= nil then c.path[#c.path - 1], c.path[#c.path] = ex, ey end
        end
    end
    local near = (mid and Lane.SNAP_MID) or (idx < #p / 2 and Lane.SNAP) or (not c.endSet and c.endNear) or nil
    if near ~= nil then near = math.max(Drive.NEAR_LEAST, math.min(near, math.floor(math.sqrt(HN.dist2(x, y, tx, ty)) / 3))) end
    if HN.Drive.PIECE_LOG then HN.dlog("PIECE from " .. HN.round(x, 1) .. "," .. HN.round(y, 1) .. " to " .. HN.round(tx, 1) .. "," .. HN.round(ty, 1) .. " stop " .. idx .. " of " .. (#p / 2) .. " (ci " .. c.ci .. "), mid " .. tostring(mid) .. ", near " .. tostring(near) .. ", car at " .. HN.round(c.v:getX(), 1) .. "," .. HN.round(c.v:getY(), 1)) end
    c.lane, c.laneTo, c.laneFrom = Lane.plan(c.v, x, y, tx, ty, z, c.bad, near), idx, { x, y }
    return true
end

local function splice(c, job)
    local new, p = {}, c.path
    if c.fine ~= nil and c.cutAt ~= nil and c.leg >= c.cutAt then c.fine = nil end
    if c.fine ~= nil then
        for i = c.leg, c.cutAt or (c.fine + 1) do new[#new + 1], new[#new + 2] = p[i * 2 - 1], p[i * 2] end
        if #new >= 4 and #job.path >= 4 and Lane.sidestep(job, new[#new - 3], new[#new - 2], new[#new - 1], new[#new], job.path[3], job.path[4]) then
            new[#new], new[#new - 1] = nil, nil
        end
        for i = 3, #job.path do new[#new + 1] = job.path[i] end
    else
        for i = 1, #job.path do new[i] = job.path[i] end
    end
    c.fine = #new / 2 - 1
    local tail, lx, ly = 0, new[#new - 1], new[#new]
    for i = c.laneTo + 1, #c.coarse / 2 do
        local px, py = c.coarse[i * 2 - 1], c.coarse[i * 2]
        new[#new + 1], new[#new + 2] = px, py
        tail = tail + math.sqrt(HN.dist2(lx, ly, px, py))
        lx, ly = px, py
    end
    c.path, c.legs, c.leg, c.tail, c.ci = new, #new / 2 - 1, 1, tail, c.laneTo + 1
end

function Drive.lanes(c, rec)
    if c.lane ~= nil then
        if Lane.work(c.lane, Lane.STEP) then
            local job = c.lane
            local none = job.path == nil or #job.path < 4
            if job.out ~= nil and none then
                if Drive.backOut(c, job) ~= nil then return end
                job = job.first
                c.head, c.detourAt, none = job.head, 0, job.path == nil or #job.path < 4
            elseif job.out == nil and job.back ~= nil and (none and job.strict == nil or not none and job.tights ~= nil and #job.tights / 2 > Drive.OUT_TIGHT) then
                if Drive.backOut(c, job) ~= nil then return end
                c.head, c.detourAt = job.head, 0
            end
            if none and job.strict then c.lane = Lane.loose(job) return end
            c.lane = nil
            if job.out ~= nil then
                HN.dlog("WAY ROUND from further back: " .. table.concat(job.path, " "))
                rejoin(c, job)
                backTo(c, job, rec, HN.now())
                c.planning = nil
                return
            end
            if c.head ~= nil and c.leg > c.head.from then
                HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " has a way round too late: past where it begins, " .. HN.round(job.ms or 0) .. " ms of work; again from here")
                c.detourAt, c.detourOn, c.head, c.earlyAt = nil, nil, nil, nil
            elseif c.detourAt ~= nil then
                if job.path ~= nil and #job.path >= 4 then
                    if c.exact then HN.dlog("WAY ROUND from the car at " .. HN.round(c.v:getX(), 1) .. "," .. HN.round(c.v:getY(), 1) .. ": " .. table.concat(job.path, " ")) end
                    rejoin(c, job)
                    if job.parks then c.park = nil end
                    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " has a way round: " .. (#job.path / 2) .. " points over " .. job.n .. " tiles, " .. HN.round(job.ms or 0) .. " ms of work, " .. HN.round((HN.now() - (job.at or HN.now())) / 100) / 10 .. " s after it was asked for")
                else
                    c.detourAt, c.detourOn, c.head = nil, nil, nil
                    HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " finds no way round for the car (" .. job.n .. " tiles looked at)")
                end
            elseif job.path ~= nil and #job.path >= 4 then
                splice(c, job)
                HN.dlog("the stretch: " .. table.concat(job.path, " "))
                HN.dlog((rec ~= nil and Store.fullName(rec) or "somebody") .. " has the next stretch of the way: " .. (#job.path / 2) .. " points over " .. job.n .. " tiles (" .. Lane.seen(job) .. ")")
            else
                c.noLaneAt = HN.now()
                if job.path ~= nil and job.n <= 2 then c.noLaneAt = HN.now() - Drive.AGAIN_MS + Drive.SOON_MS end
                HN.log((rec ~= nil and Store.fullName(rec) or "somebody") .. " finds no way for the car on the ground (" .. job.n .. " tiles looked at: " .. Lane.seen(job) .. ")")
            end
            c.planning = nil
        end
    elseif (c.noLaneAt == nil or HN.now() - c.noLaneAt > Drive.AGAIN_MS) and (c.fine ~= nil or c.noLaneAt ~= nil) and c.ci <= #c.coarse / 2 and c.left ~= nil and c.left - (c.tail or 0) < Drive.NEXT then
        local fx, fy = c.v:getX(), c.v:getY()
        c.cutAt = nil
        local cutLeg, cutT, cutD = nil, nil, nil
        if c.fine ~= nil and c.leg <= c.fine then
            local n = c.fine + 1
            local leg, t = onPath(c, fx, fy)
            local ahead = c.left - (c.tail or 0)
            local d = math.max(math.min(ahead, Drive.CUT_LEAST), ahead - Drive.OVERLAP)
            if d < ahead - 1 then
                cutLeg, cutT, cutD = leg, t, d
                fx, fy = along(c, leg, t, d)
            else fx, fy = c.path[n * 2 - 1], c.path[n * 2] end
        else c.fine, c.tail = nil, 0 end
        local got = Drive.piece(c, fx, fy)
        if got == true and cutD ~= nil then
            local k = pointAhead(c, cutLeg, cutT, cutD)
            if k ~= nil and k <= c.fine then c.cutAt = k end
        end
        if got == true then c.noLaneAt = nil
        elseif got == "soon" then c.noLaneAt = HN.now() - Drive.AGAIN_MS + Drive.SOON_MS
        else c.noLaneAt = HN.now() end
    end
end

ignite = function(c)
    local v = c.v
    if Drive.turnKey ~= nil then HN.tryOnce("drive.turnKey", Drive.turnKey, Store.get(c.id), v) end
    v:tryStartEngine(true)
    c.first = true
    c.stalled, c.tryAt = HN.now(), HN.now() + Drive.TRY_MS
    Drive.engine(c, HN.now())
    v:setPhysicsActive(true)
    if HN.Car ~= nil then HN.Car.running(v, true) end
    if HN.Goals ~= nil and HN.Goals.isNight() then c.lit = true v:setHeadlightsOn(true) end
end

function Drive.size(v)
    local half, nose = 1.0, 2.3
    HN.tryOnce("drive.size", function()
        local sc = v:getScript()
        local e = sc ~= nil and sc:getExtents() or nil
        if e ~= nil then
            local w, l = e:x(), e:z()
            if w < 1.2 then
                local k = sc:getModelScale()
                w, l = w * k, l * k
            end
            half, nose = math.max(0.75, math.min(1.4, w / 2)), math.max(1.6, math.min(string.find(tostring(v:getScriptName()), "Trailer", 1, true) ~= nil and 9 or 3.4, l / 2))
        end
    end)
    return half, nose
end

function Drive.burn(v, tiles)
    local tank = v:getPartById("GasTank")
    if tank == nil then return true end
    return tank:getContainerContentAmount() <= 0
end

local perTile = nil
function Drive.perTile()
    if perTile ~= nil then return perTile end
    local gas, secs = 1, 2.5
    HN.tryOnce("drive.perTile", function()
        if SandboxVars ~= nil and tonumber(SandboxVars.CarGasConsumption) ~= nil then gas = tonumber(SandboxVars.CarGasConsumption) end
        secs = getGameTime():getMinutesPerDay() * 60 / 1440
    end)
    perTile = Drive.PER_MIN * gas / (Drive.CRUISE * math.max(0.5, secs))
    return perTile
end

function Drive.level(rec, skill) return HN.Skills ~= nil and HN.Skills.level(rec, skill) or 0 end
function Drive.wireMs(rec) return (Drive.HOTWIRE[1] - Drive.HOTWIRE[2] * Drive.level(rec, "Electricity")) / Drive.HOTWIRE[3] * 1000 end
Drive.CHARGE = 0.125

function Drive.canHotwire(rec)
    local Skills = HN.Skills
    if rec.prof ~= nil and string.find(string.lower(tostring(rec.prof)), "burglar", 1, true) ~= nil then return true end
    return Skills ~= nil and (Skills.level(rec, "Electricity") or 0) >= 1 and (Skills.level(rec, "Mechanics") or 0) >= 2
end

function Drive.goes(v, rec, mine)
    if v == nil or v:isRemovedFromWorld() or v:isBurntOrSmashed() then return false, "wreck" end
    if not mine and not Drive.can(v) then return false, "wheel" end
    local tank = v:getPartById("GasTank")
    if tank == nil or tank:getContainerContentAmount() <= 0 then return false, "fuel" end
    if v:getBatteryCharge() <= Drive.CHARGE then return false, "battery" end
    if not v:isEngineWorking() then return false, "engine" end
    if not mine and Drive.wayIn ~= nil and HN.tryOnce("drive.wayIn", Drive.wayIn, rec, v) == false then return false, "locked" end
    if v:isHotwired() then return true, "wired" end
    if v:isKeysInIgnition() or v:isKeyIsOnDoor() or SandboxVars ~= nil and SandboxVars.VehicleEasyUse == true then return true, "key" end
    if Drive.hasKey ~= nil and HN.tryOnce("drive.hasKey", Drive.hasKey, rec, v) == true then return true, "key" end
    if Drive.canHotwire(rec) and not v:isHotwiredBroken() then return true, "hotwire" end
    return false, "key"
end

function Drive.playerAboard(v)
    for s = 0, v:getMaxPassengers() - 1 do
        if v:getCharacter(s) ~= nil then return true end
    end
    return false
end

function Drive.awaited(c, rec)
    local l = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    for i = 1, l ~= nil and #l or 0 do
        local o, b = Store.get(l[i]), HN.RT.bodies[l[i]]
        if o ~= nil and b ~= nil and o.ride == nil and o.party ~= nil and o.party.lost == nil and o.party.stay == nil
            and HN.RT.walkState(l[i]).rideNo ~= c.v and HN.dist2(b:getX(), b:getY(), c.v:getX(), c.v:getY()) <= Ride.COME * Ride.COME then return true end
    end
    return false
end

function Drive.can(v)
    if v == nil or v:isRemovedFromWorld() or v:isBurntOrSmashed() then return false end
    if not v:isSeatInstalled(0) or v:getCharacter(0) ~= nil then return false end
    return Ride.takenBy(v, 0, nil) == nil and Drive.of(v) == nil
end

function Drive.take(body, rec, st, v, path, kmh, why)
    if not Drive.ON then return nil, "off" end
    if not Drive.can(v) or rec.ride ~= nil then return nil, "the wheel is not free" end
    if #path < 4 then return nil, "no way" end
    local ok, how = Drive.goes(v, rec)
    if not ok then return nil, how end
    if Drive.enter ~= nil then
        local e = HN.tryOnce("drive.enter", Drive.enter, body, rec, st, v, 0, HN.now())
        if e ~= "in" then return nil, e or "locked" end
    end
    Ride.board(body, rec, st, v, 0)
    rec.ride.drv = true
    return Drive.start(rec.id, v, path, kmh, how, why)
end

function Drive.start(id, v, path, kmh, how, why, opt)
    local rec = Store.get(id)
    if not Drive.ON or rec == nil or rec.ride == nil or rec.ride.seat ~= 0 or Ride.cars[id] ~= v then return nil, "nobody at the wheel" end
    if Drive.of(v) ~= nil then return nil, "driven already" end
    if #path < 4 then return nil, "no way" end
    if f3 == nil then f3, push, at, vel = Vector3f.new(), Vector3f.new(), Vector3f.new(), Vector3f.new() end
    local pace, hot = Drive.pace(rec, why)
    kmh = kmh or pace
    local c = { v = v, id = id, path = path, legs = #path / 2 - 1, leg = 1, i = 0, kmh = kmh, hot = hot, mass = v:getMass(), brake = v:getBrakingForce(), from = HN.now() }
    if Drive.speed ~= nil then c.kmh = HN.tryOnce("drive.speed", Drive.speed, c, kmh) or kmh end
    if opt ~= nil then c.endNear, c.snap = opt.endNear, opt.snap end
    c.z = math.floor(v:getZ() + 0.3)
    c.half, c.nose = Drive.size(v)
    c.flee = why == "danger" or nil
    c.nerve = (HN.Traits ~= nil and HN.Traits.personality(rec, "nerve") or 50) / 100
    c.fit = Drive.fit(rec)
    HN.tryOnce("drive.car", Drive.car, c)
    local Traits = HN.Traits
    local care = Traits ~= nil and Traits.personality(rec, "caution") or 50
    c.wDead = Drive.W_DEAD * (1 + (care - 50) / 100) * (c.flee and 0.5 or 1)
    c.tries = Drive.TRIES + (care >= 65 and 1 or care <= 35 and -1 or 0)
    if how == "hotwire" then
        c.wires = HN.now() + Drive.wireMs(rec)
        c.halt = true
    else HN.tryOnce("drive.on", ignite, c) end
    c.boarding = true
    if opt ~= nil and opt.exact or path.exact then
        c.exact, c.coarse, c.ci, c.tail = true, path, #path / 2 + 1, 0
        sumUp(c)
        c.park = why ~= "danger" and path.park or nil
        if opt ~= nil and opt.onto or path.onto then
            c.lane, c.detourAt = Lane.plan(v, v:getX(), v:getY(), path[3], path[4], c.z, nil, Lane.SNAP), 1
            c.planning, c.halt = true, true
        end
    elseif Drive.LANES then
        c.coarse, c.ci = path, 2
        c.planning = Drive.piece(c, v:getX(), v:getY()) == true or nil
        if not c.planning then c.noLaneAt = HN.now() - Drive.AGAIN_MS + Drive.SOON_MS end
        if c.planning then c.halt = true end
    end
    Drive.on[#Drive.on + 1] = c
    if not hooked then
        hooked = true
        Drive.smoothStart()
        Events.OnTick.Add(Drive.onTick)
    end
    Drive.count.start = Drive.count.start + 1
    HN.log(Store.fullName(rec) .. " drives off (" .. c.legs .. " leg(s), up to " .. HN.round(c.kmh) .. " km/h)")
    return c
end

function Drive.reset()
    for i = #Drive.on, 1, -1 do Drive.on[i] = nil end
    if hooked then
        hooked = false
        Events.OnTick.Remove(Drive.onTick)
    end
end

return Drive
