local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Panic = require "HumanNature/HN_Panic"
local Needs = require "HumanNature/HN_Needs"
local Sound = require "HumanNature/HN_Sound"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Grey = require "HumanNature/HN_Grey"
local Pressure = require "HumanNature/HN_Pressure"
local Health = require "HumanNature/HN_Health"
local Defend = require "HumanNature/HN_Defend"
local Traits = require "HumanNature/HN_Traits"
local Learn = require "HumanNature/HN_Learn"

local Gun = {}
HN.Gun = Gun

Gun.PB = 3.5
Gun.AIM_PER_S = 37.5
Gun.MOVING = 40
Gun.FRIEND_R = 0.75
Gun.FIRE_HIT_MS = 200
Gun.FIRE_END_MS = 1500
Gun.UNIT_MS = 1000 / 30
Gun.FLASH_S = 0.12
Gun.flashAt = nil
Gun.TIMES = { insert = 1500, eject = 1200, fill = 500, rack = 1200, rackShotgun = 600,
    round = { shotgun = 833, revolver = 950, boltactionnomag = 590, doublebarrelshotgun = 2500, doublebarrelshotgunsawn = 2500 }, roundElse = 1000 }
Gun.out = {}
Gun.others = nil
Gun.last = nil

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function Gun.kind(item)
    if tostring(item:getSwingAnim()) == "Handgun" then return "handgun" end
    return "rifle"
end
function Gun.reloadType(item)
    local t = nil
    pcall(function() t = item:getWeaponReloadType() end)
    return tostring(t or "handgun")
end
function Gun.ammoType(item)
    local k = nil
    pcall(function() k = item:getAmmoType():getItemKey() end)
    return k
end
function Gun.magType(item)
    local m = nil
    pcall(function() m = item:getMagazineType() end)
    if m == nil or m == "" then return nil end
    return tostring(m)
end

function Gun.canFire(item)
    if item:isJammed() then return false, "it is jammed" end
    if item:haveChamber() then
        if not item:isRoundChambered() then return false, "no round is chambered" end
        return true
    end
    if item:getCurrentAmmoCount() <= 0 then return false, "it is empty" end
    return true
end

function Gun.sync(h)
    local e, item = h.e, h.item
    if e == nil or item == nil then return end
    e.am = item:getCurrentAmmoCount()
    e.ch = (item:haveChamber() and item:isRoundChambered()) or nil
    e.jm = item:isJammed() or nil
    e.cl = (Gun.magType(item) ~= nil and item:isContainsClip()) or nil
    local c, cmax = item:getCondition(), item:getConditionMax()
    if cmax ~= nil and cmax > 0 and c < cmax then e.c = c else e.c = nil end
end

function Gun.carried(rec)
    return Carry.best(rec, function(x)
        if x.g then return 1 + (x.am or 0) + (x.ch and 1 or 0) end
        return nil
    end)
end
function Gun.rounds(rec, ammoType)
    if ammoType == nil then return 0 end
    return Carry.count(rec, ammoType)
end

function Gun.aimTime(rec, a)
    if Traits.has(rec, "base:dextrous") then return a * 0.8 end
    if Traits.has(rec, "base:allthumbs") then return a * 1.2 end
    return a
end
function Gun.eyes(rec, inp)
    if Traits.has(rec, "base:eagleeyed") then inp.sightMul = 1.2 end
    if Traits.has(rec, "base:marksman") then inp.marksman = true end
    return inp
end
function Gun.hands(rec)
    if Traits.has(rec, "base:dextrous") then return -2 end
    if Traits.has(rec, "base:allthumbs") then return 2 end
    return 0
end

function Gun.draw(body, rec, st)
    if Gun.carried(rec) == nil then return nil end
    Gun.out[rec.id] = true
    Fight.forgetHeld(rec.id)
    local h = Fight.arm(body, rec)
    if h == nil or not h.gun then
        Gun.out[rec.id] = nil
        return nil
    end
    st.aimAt, st.aimFrom = HN.now(), Gun.aimTime(rec, h.item:getAimingTime())
    HN.tryOnce("gun.holdPose", Body.setHold, body, h.kind)
    HN.tryOnce("gun.aimPose", Body.setAim, body, nil)
    return h
end
function Gun.stance(body, h, up)
    if body:getCurrentSquare() == nil then return end
    Body.setAim(body, up and h.kind or nil)
end
function Gun.holster(body, rec, st)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    Gun.out[rec.id] = nil
    st.aimAt, st.aimFrom, st.gun = nil, nil, nil
    HN.tryOnce("gun.aimPose", Body.setAim, body, nil)
    HN.tryOnce("gun.holdPose", Body.setHold, body, nil)
    if st.gunWalk ~= nil then
        st.gunWalk = nil
        HN.tryOnce("gun.walkPose", Body.setGunWalk, body, nil)
    end
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
    Fight.forgetHeld(rec.id)
    return Fight.arm(body, rec)
end
Fight.pickHook = function(rec, body)
    if Gun.out[rec.id] then return Gun.carried(rec) end
    return nil
end

Gun.KEEP_ROUNDS = 60
Gun.KEEP_MAGS = 3
Gun.BOX = {
    ["Base.Bullets9mmBox"] = { "Base.Bullets9mm", 50 }, ["Base.Bullets45Box"] = { "Base.Bullets45", 50 }, ["Base.Bullets38Box"] = { "Base.Bullets38", 50 }, ["Base.Bullets357Box"] = { "Base.Bullets357", 50 },
    ["Base.Bullets44Box"] = { "Base.Bullets44", 20 }, ["Base.308Box"] = { "Base.308Bullets", 20 }, ["Base.556Box"] = { "Base.556Bullets", 20 }, ["Base.3030Box"] = { "Base.3030Bullets", 20 },
    ["Base.ShotgunShellsBox"] = { "Base.ShotgunShells", 25 },
}
function Gun.open(rec)
    local takes, n = {}, 0
    Carry.best(rec, function(x) if x.g and x.at ~= nil then takes[x.at] = true end return nil end)
    for box, b in pairs(Gun.BOX) do
        while takes[b[1]] and Carry.count(rec, box) > 0 and Carry.count(rec, b[1]) < Gun.KEEP_ROUNDS do
            local item = instanceItem(b[1])
            if item == nil or Carry.remove(rec, box) == nil then break end
            local one = Carry.read(item)
            for _ = 1, b[2] do
                local e = {}
                for k, v in pairs(one) do e[k] = v end
                Carry.put(rec, e)
            end
            n = n + 1
            HN.dlog(Store.fullName(rec) .. " opens a box of " .. b[2] .. ": " .. tostring(one.d))
        end
    end
    return n
end
local put = Carry.put
Carry.put = function(rec, e)
    local where = put(rec, e)
    if e.g or Gun.BOX[e.t] ~= nil then HN.tryOnce("gun.open", Gun.open, rec) end
    return where
end
function Gun.wantsItem(rec, st, item)
    if instanceof(item, "HandWeapon") then
        if not item:isRanged() or item:isBroken() then return false end
        return Gun.carried(rec) == nil
    end
    local t = item:getFullType()
    local box = Gun.BOX[t]
    if box ~= nil then t = box[1] end
    local fits, isMag = false, false
    Carry.best(rec, function(x)
        if x.g then
            if x.at == t then fits = true end
            if x.mt == t then fits, isMag = true, true end
        end
        return nil
    end)
    if not fits then return false end
    if isMag then return Carry.count(rec, t) < Gun.KEEP_MAGS end
    return Carry.count(rec, t) < Gun.KEEP_ROUNDS
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Gun.wantsItem(rec, st, item) end

local function sightless(d, prone)
    if d > Gun.PB then return -(d - Gun.PB) * (15 + 0.7 * (d - Gun.PB)) end
    if d < Gun.PB then return (Gun.PB - d) / Gun.PB * 40 * (prone and 2 or 1) end
    return 0
end
local function sightlessDelay(D, d)
    if d < Gun.PB then return D * d / Gun.PB end
    if d > Gun.PB then return D * (1 + d - Gun.PB * 0.1) end
    return D
end
local function sighted(d, lo, hi)
    if d < lo then
        if d > Gun.PB then return -(lo - d) * (4 + 0.3 * (lo - d)) end
        return 0
    end
    if d > hi then return -(d - hi) * (4 + 0.3 * (d - hi)) end
    local mid, w = (lo + hi) / 2, 2 * (hi - lo) / 7
    if w <= 0 then return 15 end
    return 15 * math.exp(-((d - mid) * (d - mid)) / (w * w))
end
local function sightedDelay(D, d, lo, hi)
    local v
    if d > hi then
        v = D * (1 + 0.1 * (d - hi))
    else
        local mid, half = (lo + hi) / 2, (hi - lo) / 2
        local off = half > 0 and math.abs(d - mid) / half or 0
        if off > 1 then off = 1 end
        v = D * (1 - 0.25 * (1 - off))
    end
    if d < Gun.PB then v = v * d / Gun.PB end
    return v
end

function Gun.terms(inp)
    local d = inp.dist
    local aim = inp.aiming or 0
    local lo = (inp.minSight or 2) * (1 - aim / 30)
    local hi = (inp.maxSight or 6) * (1 + aim / 30) * (inp.sightMul or 1)
    local D = inp.delay or 0
    if D < 0 then D = 0 end
    local bonus = math.max(sightless(d, inp.prone) - sightlessDelay(D, d), sighted(d, lo, hi) - sightedDelay(D, d, lo, hi))
    local pen = (inp.moving or 0) * (1 - (aim + (inp.nimble or 0)) / 40) * (d < 10 and d / 10 or (1 + 0.07 * (d - 10)))
    pen = pen + (inp.armPain or 0) * 0.1
    pen = pen + (inp.panic or 0) * (4 + 0.5 * d) + (inp.tired or 0) * 2.5 + (inp.breath or 0) * 2.5
    if inp.light ~= nil and inp.light < 0.75 then
        local dark = 50 * (1 - inp.light / 0.75) - (inp.lowLight or 0)
        if dark > 0 then pen = pen + dark end
    end
    if inp.targetMove == "sprint" then pen = pen + 25 elseif inp.targetMove == "run" then pen = pen + 15 elseif inp.targetMove == "move" then pen = pen + 5 end
    return bonus, pen
end

function Gun.chance(inp)
    local bonus, pen = Gun.terms(inp)
    local c = math.min(inp.hit or 50, 95) + (inp.perkMod or 0) * (inp.aiming or 0) + bonus
    if inp.marksman then c = c + 20 end
    local d = inp.dist
    if d < Gun.PB then
        local f = d / Gun.PB
        if f < 0.05 then f = 0.05 end
        pen = pen * f / 5
        c = c / (f * 1.1)
    end
    return clamp(math.floor(c - pen), 5, 100)
end
function Gun.critChance(inp)
    local bonus, pen = Gun.terms(inp)
    if inp.marksman then bonus = bonus + 10 end
    return clamp(math.floor((inp.crit or 0) + (inp.critMod or 0) * (inp.aiming or 0) + bonus - pen), 10, 90)
end

function Gun.delay(rec, st, now)
    if st.aimAt == nil then return 0 end
    local fast = 1 + 0.05 * (Skills.level(rec, "Aiming") or 0)
    if Traits.has(rec, "base:marksman") then fast = fast + 0.1 end
    local left = (st.aimFrom or 0) - (now - st.aimAt) / 1000 * Gun.AIM_PER_S * fast
    if left < 0 then return 0 end
    return left
end

function Gun.jamChance(base, cond, condMax, clumsy)
    if base == nil or base <= 0 then return 0 end
    if cond <= 0 then return 1 end
    local k = 8 * cond / condMax
    return (base + (clumsy and 0.5 or 0) + (condMax - cond) / k) * 0.01
end
function Gun.unjamChance(aiming, panic, cond, condMax, hands)
    if cond <= 0 then return 0 end
    local k = 8 * cond / condMax
    local d = math.max(1, 8 - 0.5 * (aiming or 0) + 3 * (panic or 0) + (hands or 0))
    return clamp(1 - (d + (condMax - cond) / k) * 0.01, 0, 1)
end
function Gun.reloadSpeed(rec, st, racking)
    local lv = Skills.level(rec, "Reloading") or 0
    if racking then return 0.8 + 0.04 * lv end
    local s = 0.8 + 0.10 * lv - 0.05 * Panic.level(st)
    if s < 0.3 then s = 0.3 end
    return s
end

function Gun.read(body, rec, st, item, target, now)
    local dx, dy = target:getX() - body:getX(), target:getY() - body:getY()
    local inp = {
        dist = math.sqrt(dx * dx + dy * dy),
        delay = Gun.delay(rec, st, now),
        aiming = Skills.level(rec, "Aiming") or 0, nimble = Skills.level(rec, "Nimble") or 0,
        moving = rec.goalX ~= nil and Gun.MOVING or 0,
        armPain = Health.armPain(rec),
        panic = Panic.level(st), tired = Needs.level(rec, "fatigue") or 0, breath = st.breathLv or 0,
        hit = 50, perkMod = 0, crit = 0, critMod = 0, minSight = 2, maxSight = 6, lowLight = 0,
    }
    pcall(function() inp.hit = item:getHitChance() end)
    pcall(function() inp.perkMod = item:getAimingPerkHitChanceModifier() end)
    pcall(function() inp.crit = item:getCriticalChance() end)
    pcall(function() inp.critMod = item:getAimingPerkCritModifier() end)
    pcall(function() inp.minSight = item:getMinSightRange() end)
    pcall(function() inp.maxSight = item:getMaxSightRange() end)
    pcall(function() inp.lowLight = item:getLowLightBonus() end)
    Gun.eyes(rec, inp)
    pcall(function() inp.prone = target:isOnFloor() == true end)
    pcall(function() inp.light = target:getCurrentSquare():getLightLevel(0) end)
    if instanceof(target, "IsoPlayer") then
        pcall(function()
            if target:isSprinting() then inp.targetMove = "sprint"
            elseif target:isRunning() then inp.targetMove = "run"
            elseif target:isPlayerMoving() then inp.targetMove = "move" end
        end)
    end
    return inp
end

function Gun.range(rec, item)
    local r, mod = item:getMaxRange(), 0
    pcall(function() mod = item:getAimingPerkRangeModifier() end)
    return r + mod * (Skills.level(rec, "Aiming") or 0) / 2
end

local function pointSeg2(px, py, ax, ay, bx, by)
    local vx, vy = bx - ax, by - ay
    local len2 = vx * vx + vy * vy
    if len2 < 0.0001 then return HN.dist2(px, py, ax, ay), 0 end
    local t = ((px - ax) * vx + (py - ay) * vy) / len2
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    return HN.dist2(px, py, ax + vx * t, ay + vy * t), t
end
function Gun.line(body, target, breakGlass)
    local x0, y0, z = body:getX(), body:getY(), math.floor(body:getZ())
    local x1, y1 = target:getX(), target:getY()
    if math.floor(target:getZ()) ~= z then return false, "they are on another floor" end
    local res = tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z, math.floor(x1), math.floor(y1), z, false))
    if res == "Blocked" then return false, "a wall is in the way" end
    if res == "ClearThroughClosedDoor" then return false, "a shut door is in the way" end
    local r2 = Gun.FRIEND_R * Gun.FRIEND_R
    local function inWay(o)
        if o == nil or o == body or o == target then return false end
        if math.floor(o:getZ()) ~= z then return false end
        local d2, t = pointSeg2(o:getX(), o:getY(), x0, y0, x1, y1)
        return d2 <= r2 and t > 0.02 and t < 0.98
    end
    if Gun.others ~= nil then
        for _, o in pairs(Gun.others()) do
            if inWay(o) then return false, "a friend is in the line of fire" end
        end
    end
    if not instanceof(target, "IsoPlayer") then
        local p = getSpecificPlayer(0)
        if p ~= nil and inWay(p) and not p:isGhostMode() then return false, "you are in the line of fire" end
    end
    if breakGlass and res == "ClearThroughWindow" then HN.tryOnce("gun.glass", Gun.breakGlass, x0, y0, x1, y1, z) end
    return true
end
function Gun.breakGlass(x0, y0, x1, y1, z)
    local cell = getCell()
    local n = math.max(math.abs(math.floor(x1) - math.floor(x0)), math.abs(math.floor(y1) - math.floor(y0)))
    local prev = cell:getGridSquare(math.floor(x0), math.floor(y0), z)
    local broke = 0
    for i = 1, n do
        local t = i / n
        local sq = cell:getGridSquare(math.floor(x0 + (x1 - x0) * t), math.floor(y0 + (y1 - y0) * t), z)
        if sq ~= nil and prev ~= nil and sq ~= prev then
            local w = prev:getWindowTo(sq)
            if w ~= nil and not w:IsOpen() and not w:isSmashed() then
                w:smashWindow()
                broke = broke + 1
            end
        end
        if sq ~= nil then prev = sq end
    end
    return broke
end

function Gun.spend(rec, st, h, roll)
    local item = h.item
    local per = 1
    pcall(function() per = item:getAmmoPerShoot() end)
    local needRack = false
    if item:haveChamber() then
        item:setRoundChambered(false)
        item:setSpentRoundChambered(true)
        if item:isRackAfterShoot() then
            needRack = true
        else
            item:setSpentRoundChambered(false)
            if item:getCurrentAmmoCount() >= per then
                item:setRoundChambered(true)
                item:setCurrentAmmoCount(item:getCurrentAmmoCount() - per)
            end
        end
    else
        item:setCurrentAmmoCount(math.max(0, item:getCurrentAmmoCount() - per))
    end
    if not needRack then
        local base = 0
        pcall(function() base = item:getJamGunChance() end)
        local aim, str = Skills.level(rec, "Aiming") or 0, Skills.level(rec, "Strength") or 0
        local clumsy = Gun.reloadType(item) ~= "revolver" and ((aim < 3 and str < 5) or (aim < 5 and str < 3))
        local c = Gun.jamChance(base * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmJamMultiplier) or 1), item:getCondition(), item:getConditionMax(), clumsy)
        if c > 0 and (roll or ZombRand)(10000) < c * 10000 then
            item:setJammed(true)
            HN.log(Store.fullName(rec) .. "'s " .. tostring(h.name) .. " jams")
        end
    end
    local lower = 200
    pcall(function() lower = item:getConditionLowerChance() end)
    if lower > 0 and (roll or ZombRand)(lower) == 0 and item:getCondition() > 0 then
        item:setCondition(item:getCondition() - 1)
    end
    Gun.sync(h)
    return needRack
end

function Gun.rack(rec, st, h, roll)
    local item = h.item
    local out = "empty"
    if item:haveChamber() then
        if item:isJammed() then
            local c = Gun.unjamChance(Skills.level(rec, "Aiming") or 0, Panic.level(st), item:getCondition(), item:getConditionMax(), Gun.hands(rec))
            if (roll or ZombRand)(10000) >= c * 10000 then
                Gun.sync(h)
                return "still jammed"
            end
            item:setJammed(false)
            out = "cleared"
        end
        if item:isRoundChambered() then
            local at = Gun.ammoType(item)
            if at ~= nil then
                local r = instanceItem(at)
                if r ~= nil then Carry.put(rec, Carry.read(r)) end
            end
        end
        item:setRoundChambered(false)
        item:setSpentRoundChambered(false)
        local per = 1
        pcall(function() per = item:getAmmoPerShoot() end)
        if item:getCurrentAmmoCount() >= per then
            item:setRoundChambered(true)
            item:setCurrentAmmoCount(item:getCurrentAmmoCount() - per)
            if out ~= "cleared" then out = "chambered" end
        end
    else
        item:setJammed(false)
        out = item:getCurrentAmmoCount() > 0 and "chambered" or "empty"
    end
    Gun.sync(h)
    return out
end

function Gun.fire(body, rec, st, target)
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or h.item == nil then return false, "they hold no gun" end
    if st.gun ~= nil then return false, "they are busy with the gun" end
    local ok, why = Gun.canFire(h.item)
    if not ok then
        if st.clickAt == nil or HN.now() - st.clickAt > 1500 then
            st.clickAt = HN.now()
            HN.tryOnce("gun.click", function()
                local n = h.item:getClickSound()
                if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
            end)
        end
        return false, why
    end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()))
    if d > Gun.range(rec, h.item) then return false, "out of range" end
    local clear, block = Gun.line(body, target, false)
    if not clear then return false, block end
    body:faceLocationF(target:getX(), target:getY())
    local var = h.kind == "handgun" and "HNFireHandgun" or "HNFireRifle"
    local rest = 400
    pcall(function()
        local aim, str = Skills.level(rec, "Aiming") or 0, Skills.level(rec, "Strength") or 5
        rest = math.max(0, h.item:getRecoilDelay() * (1 - aim / 40) * (1 - (str * 2 - 10) / 40)) * Gun.UNIT_MS
    end)
    HN.tryOnce("gun.stance", Gun.stance, body, h, true)
    local started, why2 = Fight.startMove(body, rec, st, { target = target, shot = true, w = h, onVar = var, hitVar = Fight.SWING_HIT_VAR,
        hitMs = Gun.FIRE_HIT_MS, endMs = Gun.FIRE_END_MS, restMs = rest })
    if not started then return false, why2 end
    return true
end

Gun.FACING = 0.7
Gun.SIDE = { "ShotChest", "ShotChestStep", "ShotLeg", "ShotShoulder", "ShotShoulderStep" }
function Gun.reaction(body, target, crit)
    local dx, dy = body:getX() - target:getX(), body:getY() - target:getY()
    local dot = target:getDotWithForwardDirection(body:getX(), body:getY())
    if dot >= Gun.FACING then
        if crit then return "ShotHeadBwd" end
        return ZombRand(2) == 0 and "ShotBelly" or "ShotBellyStep"
    elseif dot <= -Gun.FACING then
        if crit then return ZombRand(2) == 0 and "ShotHeadFwd" or "ShotHeadFwd02" end
        return "ShotBellyStepBehind"
    end
    if crit and ZombRand(4) == 0 then return "ShotHeadBwd" end
    local right = target:getForwardDirectionX() * dy - target:getForwardDirectionY() * dx > 0
    return Gun.SIDE[ZombRand(#Gun.SIDE) + 1] .. (right and "R" or "L")
end

function Gun.onShot(id, s, byClock)
    local body, rec, st, target, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local now = HN.now()
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, weapon = h.name, gun = true, atPlayer = instanceof(target, "IsoPlayer") == true }
    Gun.last = last
    Fight.swingSound(body, item)
    HN.tryOnce("gun.flash", function()
        local fx, fy = body:getX(), body:getY()
        if Gun.flashAt ~= nil then
            local ax, ay = Gun.flashAt(body)
            if ax ~= nil then fx, fy = ax, ay end
        end
        local fps = getAverageFSP ~= nil and getAverageFSP() or 60
        local life = math.max(6, math.floor(fps * Gun.FLASH_S + 0.5))
        local light = IsoLightSource.new(math.floor(fx), math.floor(fy), math.floor(body:getZ()), 0.8, 0.8, 0.6, 18, life)
        getCell():addLamppost(light)
    end)
    HN.tryOnce("gun.trail", function()
        if FBORenderTracerEffects ~= nil and target ~= nil then
            FBORenderTracerEffects.getInstance():addEffect(body, math.sqrt(HN.dist2(body:getX(), body:getY(), target:getX(), target:getY())))
        end
    end)
    local radius, volume = 100, 30
    pcall(function() radius, volume = item:getSoundRadius(), item:getSoundVolume() end)
    radius = radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local outside = true
    pcall(function() outside = body:getCurrentSquare():isOutside() == true end)
    if not outside then radius = radius * 0.5 end
    last.radius = math.floor(radius)
    HN.tryOnce("gun.noise", Sound.shot, body, rec, st, last.radius, volume)
    local inp = Gun.read(body, rec, st, item, target, now)
    last.chance, last.dist = Gun.chance(inp), inp.dist
    if Gun.seatHook ~= nil then last.chance = math.floor(last.chance * (HN.tryOnce("gun.seat", Gun.seatHook, body) or 1)) end
    local gone = target:isDead() or target:getCurrentSquare() == nil
    local clear, block = true, nil
    if not gone then clear, block = Gun.line(body, target, true) end
    last.roll = ZombRand(100)
    if gone then
        last.why = "they are gone"
    elseif not clear then
        last.why = block
    elseif last.roll > last.chance then
        last.why = "a miss"
    elseif Gun.stopHook ~= nil and HN.RT.idOf ~= nil and (last.atPlayer or HN.RT.idOf(target) ~= nil) and HN.tryOnce("gun.stop", Gun.stopHook, body, target) ~= nil then
        last.why = "it hits the car they stand behind"
    else
        local crit = ZombRand(100) < Gun.critChance(inp)
        local lo, hi = item:getMinDamage(), item:getMaxDamage()
        local dmg = lo + (hi - lo) * Fight.roll()
        local lv = clamp(Skills.level(rec, "Aiming") or 0, 0, 10)
        dmg = dmg * (0.3 + 0.1 * lv) / 0.3
        local del = 1
        pcall(function() if item:isRangeFalloff() then del = 2 end end)
        last.before = nil
        if not last.atPlayer then pcall(function() last.before = target:getHealth() end) end
        body:setCriticalHit(crit)
        if instanceof(target, "IsoPlayer") then
            HN.tryOnce("gun.hitpvp", function() target:setVariable("hitpvp", false) end)
            if body:getVariableString(Fight.REACTION_VAR) == "Bite" then body:setVariable(Fight.REACTION_VAR, "Shot") end
            local was = HN.tryOnce("gun.partsRead", Gun.partsRead, target)
            local ok, err = pcall(function() target:Hit(item, body, dmg, false, del) end)
            last.how = "the game's own hit"
            if not ok then
                last.err = tostring(err)
                last.how = "the wound roll alone"
                local ok2, err2 = pcall(function() target:getBodyDamage():DamageFromWeapon(item, -1) end)
                if not ok2 then last.how, last.err2 = "nothing", tostring(err2) end
            end
            if Fight.struckYouHook ~= nil then HN.tryOnce("fight.struckYou", Fight.struckYouHook, id, target) end
            if was ~= nil then last.wound = HN.tryOnce("gun.partsNew", Gun.partsNew, target, was) end
            pcall(function() last.reaction, last.down = tostring(target:getHitReaction()), target:isKnockedDown() == true end)
        else
            last.reaction = Gun.reaction(body, target, crit)
            body:setVariable(Fight.REACTION_VAR, last.reaction)
            target:Hit(item, body, dmg, false, del)
            HN.tryOnce("chase.afterHit", HN.Chase.afterHit, target)
        end
        body:setCriticalHit(false)
        last.hit, last.crit, last.dmg = true, crit, dmg
        HN.tryOnce("gun.learnShot", Learn.shot, rec)
        if not last.atPlayer then pcall(function() last.after = target:getHealth() end) end
        pcall(function() last.dead = target:isDead() end)
    end
    if Gun.firedHook ~= nil then HN.tryOnce("gun.fired", Gun.firedHook, body, rec, target, last.hit) end
    HN.tryOnce("gun.casing", function()
        if not item:isRackAfterShoot() then
            local n = item:getShellFallSound()
            if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
        end
    end)
    st.shotAt = now
    st.needRack = Gun.spend(rec, st, h) or nil
    last.left = item:getCurrentAmmoCount() + ((item:haveChamber() and item:isRoundChambered()) and 1 or 0)
    last.jammed = item:isJammed()
    if last.jammed then HN.news(rec, st, "jammed") elseif last.left == 0 then HN.news(rec, st, "dry") end
    local left = Gun.delay(rec, st, now)
    local rec2, at = 12, 25
    pcall(function() rec2, at = item:getRecoilDelay(), item:getAimingTime() end)
    st.aimAt, st.aimFrom = now, clamp(left + rec2 * 0.25 + at * 0.05, 0, at)
    HN.log(name .. " fires " .. tostring(h.name) .. " at " .. (instanceof(target, "IsoPlayer") and "you" or "a zombie") .. " from " ..
        HN.round(inp.dist * 10) / 10 .. " tiles: " .. (last.hit and ("a hit" .. (last.crit and ", critical" or "")) or tostring(last.why)) ..
        (last.atPlayer and last.hit and (": " .. (last.wound or "it left no wound (clothes can stop a bullet)")) or "") ..
        " (" .. last.chance .. " in 100; " .. last.left .. " left" .. (last.jammed and "; jammed" or "") .. ")")
end
Fight.onShot = Gun.onShot

function Gun.partsRead(p)
    local parts = p:getBodyDamage():getBodyParts()
    local t = {}
    for i = 0, parts:size() - 1 do
        local q = parts:get(i)
        t[i + 1] = { bu = q:haveBullet() == true, de = q:isDeepWounded() == true, bl = q:bleeding() == true, h = q:getHealth() }
    end
    return t
end
function Gun.partsNew(p, was)
    local parts = p:getBodyDamage():getBodyParts()
    local found = nil
    for i = 0, parts:size() - 1 do
        local q, a = parts:get(i), was[i + 1]
        if a ~= nil then
            local what = nil
            if q:haveBullet() == true and not a.bu then what = "a bullet lodged"
            elseif q:isDeepWounded() == true and not a.de then what = "a deep wound"
            elseif q:getHealth() < a.h - 0.01 then what = "hurt" end
            if what ~= nil then
                local part = Health.PARTS[i + 1] ~= nil and Health.PARTS[i + 1].name or ("part " .. (i + 1))
                local text = what .. " in the " .. part .. " (its health " .. HN.round(a.h) .. " to " .. HN.round(q:getHealth()) .. ")"
                found = found ~= nil and (found .. ", " .. text) or text
            end
        end
    end
    return found
end

Gun.CLIP_S = { ejecthandgun = 1.5, loadhandgun = 1.5, ejectrifle = 1.7333, loadrifle = 1.7333, fillmag = 0.5,
    loadrevolver = 0.7667, loadshotgun = 0.7, loaddbshotgun = 2.1333, loadlever = 0.7,
    rackhandgun = 1.3333, rackrevolver = 1.2, rackshotgun = 1.4, rackdouble = 1.2, racklever = 1.1333, rackrifle = 1.7667 }

Gun.FAMILY = { handgun = "handgun", revolver = "revolver", shotgun = "shotgun", doublebarrelshotgun = "double",
    doublebarrelshotgunsawn = "double", leveraction = "lever", boltaction = "rifle", boltactionnomag = "rifle" }
function Gun.family(item)
    local f = Gun.FAMILY[Gun.reloadType(item)]
    if f ~= nil then return f end
    if Gun.kind(item) == "handgun" then return Gun.magType(item) ~= nil and "handgun" or "revolver" end
    return "rifle"
end
Gun.POSES = {
    handgun = { eject = "ejecthandgun", insert = "loadhandgun", round = "loadrevolver", rack = "rackhandgun" },
    revolver = { eject = "ejecthandgun", insert = "loadhandgun", round = "loadrevolver", rack = "rackrevolver" },
    shotgun = { eject = "ejectrifle", insert = "loadrifle", round = "loadshotgun", rack = "rackshotgun" },
    double = { eject = "ejectrifle", insert = "loadrifle", round = "loaddbshotgun", rack = "rackdouble" },
    lever = { eject = "ejectrifle", insert = "loadrifle", round = "loadlever", rack = "racklever" },
    rifle = { eject = "ejectrifle", insert = "loadrifle", round = "loadshotgun", rack = "rackrifle" },
}
function Gun.pose(family, what)
    if what == "fill" or what == "top" then return "fillmag" end
    local p = Gun.POSES[family] or Gun.POSES.rifle
    return p[what] or p.insert
end
function Gun.poseSpeed(pose, ms)
    local len = Gun.CLIP_S[pose]
    if len == nil or ms <= 0 then return 1 end
    return len * 1000 / ms
end

Gun.WALK_RELOAD = true
function Gun.onTheMove(body, rec)
    return rec.goalX ~= nil
end
function Gun.canLoadNow(body, rec, st)
    if not Gun.onTheMove(body, rec) then return true end
    return Gun.WALK_RELOAD and (Body.paces[body] or 0) < 1
end
local function showStep(body, rec, st, pose)
    local walking = pose ~= nil and Gun.WALK_RELOAD and Gun.onTheMove(body, rec)
    local want = walking and pose or nil
    if st.gunWalk ~= want then
        st.gunWalk = want
        Body.setGunWalk(body, want)
    end
end

local function doing(body, st, what, ms, now)
    st.gun = { doing = what, untilAt = now + ms }
    HN.tryOnce("gun.doPose", function()
        local pose = Gun.pose(st.gunFamily, what)
        st.gun.pose = pose
        body:setVariable("HNGunSpeed", Gun.poseSpeed(pose, ms))
        body:setVariable("HNGunDo", pose)
    end)
end
local function playSound(body, name)
    if name ~= nil and name ~= "" then HN.tryOnce("gun.sound", function() body:getEmitter():playSound(name) end) end
end

function Gun.wants(rec, h)
    local item = h.item
    if item:isJammed() then return "rack", "it is jammed" end
    local chamberGun = item:haveChamber()
    if chamberGun and not item:isRoundChambered() and item:getCurrentAmmoCount() > 0 then return "rack", "no round is chambered" end
    if (chamberGun and item:isRoundChambered()) or (not chamberGun and item:getCurrentAmmoCount() > 0) then return nil, "it is ready" end
    local at, mt = Gun.ammoType(item), Gun.magType(item)
    if mt ~= nil then
        local full = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
        if full ~= nil then return "reload", "a loaded magazine is carried" end
        local any = Carry.best(rec, function(x) if x.t == mt then return 1 end return nil end)
        if (any ~= nil or item:isContainsClip()) and Gun.rounds(rec, at) > 0 then return "reload", "rounds for the magazine are carried" end
        return nil, "nothing to load it with"
    end
    if Gun.rounds(rec, at) > 0 then return "reload", "rounds are carried" end
    return nil, "nothing to load it with"
end

function Gun.reload(body, rec, st, now)
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or st.gun ~= nil or st.swinging then return false end
    local want = Gun.wants(rec, h)
    if want == nil then return false end
    local item = h.item
    st.gunItemType = Gun.reloadType(item)
    st.gunFamily = Gun.family(item)
    if want == "rack" then
        local ms = (st.gunItemType == "shotgun" and Gun.TIMES.rackShotgun or Gun.TIMES.rack) / Gun.reloadSpeed(rec, st, true)
        doing(body, st, "rack", ms, now)
        playSound(body, item:getRackSound())
        return true
    end
    local speed = Gun.reloadSpeed(rec, st, false)
    local mt = Gun.magType(item)
    if mt ~= nil then
        if item:isContainsClip() then
            doing(body, st, "eject", Gun.TIMES.eject / speed, now)
            playSound(body, item:getEjectAmmoSound())
        else
            local full = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
            if full ~= nil then
                doing(body, st, "insert", Gun.TIMES.insert / speed, now)
                playSound(body, item:getInsertAmmoSound())
            else
                doing(body, st, "fill", Gun.TIMES.fill / speed, now)
            end
        end
    else
        doing(body, st, "round", (Gun.TIMES.round[st.gunItemType] or Gun.TIMES.roundElse) / speed, now)
        playSound(body, item:getInsertAmmoSound())
    end
    HN.dlog(Store.fullName(rec) .. " starts to " .. st.gun.doing .. " their " .. tostring(h.name))
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, st.gun.pose)
    return true
end

local function reloadLook(body, rec, st, now)
    local g = st.gun
    if g == nil then return end
    local h = Fight.held[rec.id]
    local drop = h == nil or not h.gun or st.down ~= nil or st.asleep
    if not drop then
        if Gun.WALK_RELOAD then drop = not Gun.canLoadNow(body, rec, st) else drop = st.fleeing == true end
    end
    if drop then
        st.gun = nil
        HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
        HN.tryOnce("gun.walkPose", showStep, body, rec, st, nil)
        return
    end
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, g.pose)
    if now < g.untilAt then return end
    local item = h.item
    local what = g.doing
    st.gun = nil
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
    local at, mt = Gun.ammoType(item), Gun.magType(item)
    if what == "rack" then
        local out = Gun.rack(rec, st, h)
        st.needRack = nil
        HN.log(Store.fullName(rec) .. " racks their " .. tostring(h.name) .. ": " .. out)
    elseif what == "eject" then
        local m = instanceItem(mt)
        if m ~= nil then
            local e = Carry.read(m)
            e.am = item:getCurrentAmmoCount()
            Carry.put(rec, e)
        end
        item:setCurrentAmmoCount(0)
        item:setContainsClip(false)
        Gun.sync(h)
    elseif what == "fill" then
        local mag = Carry.best(rec, function(x) if x.t == mt then return 1 + (x.am or 0) end return nil end)
        local size = 0
        pcall(function() size = item:getMaxAmmo() end)
        if mag ~= nil and (mag.am or 0) < size and Gun.rounds(rec, at) > 0 and Carry.remove(rec, at) then
            mag.am = (mag.am or 0) + 1
            Carry.touch(rec)
            HN.tryOnce("gun.learnLoad", Learn.load, rec, what)
        end
        Gun.keepArmed(rec, body)
    elseif what == "top" then
        local mag = Gun.notFull(rec, item)
        if mag ~= nil and Carry.remove(rec, at) then
            mag.am = (mag.am or 0) + 1
            Carry.touch(rec)
            HN.tryOnce("gun.learnLoad", Learn.load, rec, "fill")
        end
        Gun.keepArmed(rec, body)
        return
    elseif what == "insert" then
        local mag = Carry.best(rec, function(x) if x.t == mt and (x.am or 0) > 0 then return x.am end return nil end)
        if mag ~= nil then
            local n = mag.am
            Carry.drop(rec, mag)
            Gun.keepArmed(rec, body)
            h = Fight.held[rec.id]
            item = h.item
            item:setCurrentAmmoCount(n)
            item:setContainsClip(true)
            Gun.sync(h)
            HN.tryOnce("gun.learnLoad", Learn.load, rec, what)
            HN.log(Store.fullName(rec) .. " puts a magazine of " .. n .. " in their " .. tostring(h.name))
        end
    elseif what == "round" then
        local n = 1
        pcall(function() if item:isInsertAllBulletsReload() then n = item:getMaxAmmo() end end)
        local max = 0
        pcall(function() max = item:getMaxAmmo() end)
        local put = 0
        while put < n and item:getCurrentAmmoCount() < max and Gun.rounds(rec, at) > 0 do
            if not Carry.remove(rec, at) then break end
            Gun.keepArmed(rec, body)
            h = Fight.held[rec.id]
            item = h.item
            item:setCurrentAmmoCount(item:getCurrentAmmoCount() + 1)
            put = put + 1
        end
        Gun.sync(h)
        if put > 0 then HN.tryOnce("gun.learnLoad", Learn.load, rec, what) end
    end
    h = Fight.held[rec.id]
    if h ~= nil and h.gun then
        local more = false
        if what == "fill" or what == "round" then
            local it = h.item
            local max, magE = 0, nil
            pcall(function() max = it:getMaxAmmo() end)
            if what == "round" then
                more = it:getCurrentAmmoCount() < max and Gun.rounds(rec, at) > 0
            else
                magE = Carry.best(rec, function(x) if x.t == mt then return 1 + (x.am or 0) end return nil end)
                more = magE ~= nil and (magE.am or 0) < max and Gun.rounds(rec, at) > 0
            end
            if more then
                local speed = Gun.reloadSpeed(rec, st, false)
                local ms = what == "fill" and Gun.TIMES.fill or (Gun.TIMES.round[st.gunItemType] or Gun.TIMES.roundElse)
                doing(body, st, what, ms / speed, now)
                return
            end
            if what == "fill" and magE ~= nil and (magE.am or 0) > 0 then
                doing(body, st, "insert", Gun.TIMES.insert / Gun.reloadSpeed(rec, st, false), now)
                playSound(body, it:getInsertAmmoSound())
                return
            end
        end
        if what ~= "rack" then st.gunLoaded = true end
        local on = Gun.reload(body, rec, st, now)
        if not on and st.gunLoaded then
            st.gunLoaded = nil
            if Gun.canFire(h.item) then HN.news(rec, st, "reloaded") end
        end
        if not on and (what == "insert" or what == "round" or what == "fill") then
            HN.log(Store.fullName(rec) .. " has reloaded their " .. tostring(h.name) .. " (" ..
                (h.item:getCurrentAmmoCount() + ((h.item:haveChamber() and h.item:isRoundChambered()) and 1 or 0)) .. " ready)")
        end
    end
end

function Gun.reloadStep(body, rec, st, now)
    if st.gun == nil then return end
    reloadLook(body, rec, st, now)
    HN.tryOnce("gun.walkPose", showStep, body, rec, st, st.gun ~= nil and st.gun.pose or nil)
end

function Gun.keepArmed(rec, body)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    return Fight.arm(body, rec)
end

Gun.THINK_MS = 1000
Gun.CALM_MS = 6000
Gun.HITS_EACH = 2
Gun.SPARE = 0.5
Gun.NOISE = 1.5
Gun.HEARD = 0.5
Gun.LOUD = 0.5
Gun.ROUND = 1
Gun.LOOK_R = 20
Gun.DRAW_MAX = 12
Gun.LOUD_MS = 30000
Gun.WINDED = 0.2
Gun.NERVE = 0.4
Gun.DRAW_GREY = 0.75
Gun.EASE = 1
Gun.AIM_AT = 6
Gun.PATIENCE = 0.8
Gun.HURRY_R = 3
Gun.net = {}
Gun.choice = {}
Gun.stopHook, Gun.firedHook = nil, nil
Gun.seatHook = nil
Gun.holdHook = nil

local have = {}
function Gun.has(rec)
    local c, ver = have[rec.id], Carry.version(rec)
    if c ~= nil and c.ver == ver then return c.e end
    if c == nil then
        c = {}
        have[rec.id] = c
    end
    c.ver, c.e = ver, Gun.carried(rec)
    return c.e
end
function Gun.forget(id) have[id], Gun.net[id], Gun.choice[id], Gun.out[id] = nil, nil, nil, nil end

local specs = {}
function Gun.spec(t)
    local s = specs[t]
    if s ~= nil then return s end
    s = { hit = 50, perkMod = 0, minSight = 2, maxSight = 6, radius = 100, range = 10, rangeMod = 0, name = tostring(t) }
    local item = instanceItem(t)
    if item ~= nil then
        pcall(function() s.hit = item:getHitChance() end)
        pcall(function() s.perkMod = item:getAimingPerkHitChanceModifier() end)
        pcall(function() s.minSight = item:getMinSightRange() end)
        pcall(function() s.maxSight = item:getMaxSightRange() end)
        pcall(function() s.radius = item:getSoundRadius() end)
        pcall(function() s.range = item:getMaxRange() end)
        pcall(function() s.rangeMod = item:getAimingPerkRangeModifier() end)
        pcall(function() s.name = item:getDisplayName() end)
    end
    specs[t] = s
    return s
end

function Gun.stock(rec, e)
    local ready = (e.am or 0) + (e.ch and 1 or 0)
    local spare = Gun.rounds(rec, e.at)
    if e.mt ~= nil then
        Carry.best(rec, function(x)
            if x.t == e.mt then spare = spare + (x.am or 0) end
            return nil
        end)
    end
    return ready, spare
end

function Gun.worthOf(ready, spare, chance, radius, loud)
    local carry = (ready + spare * Gun.SPARE) * chance / 100 / Gun.HITS_EACH
    local noise = Gun.NOISE * radius / 100 * (loud and Gun.LOUD or 1)
    return carry - noise, carry, noise
end

function Gun.roundsCost(stock, use)
    if stock <= 0 or use <= 0 then return 0 end
    if use > stock then use = stock end
    return Gun.ROUND * math.log((stock + 1) / (stock - use + 1))
end

function Gun.choose(q)
    q.cq = math.max(0, q.heavy - q.quiet - q.lean)
    local _, carry = Gun.worthOf(q.ready, q.spare, q.chance, q.radius, q.loud)
    local stock = q.ready + q.spare
    local spend = q.zombies * Gun.HITS_EACH * 100 / math.max(q.chance, 1)
    if spend > stock then spend = stock end
    q.carry, q.spend = carry, spend
    q.rounds = Gun.roundsCost(stock, spend)
    q.noise = (Gun.NOISE * q.radius / 100 + Gun.HEARD * q.idle) * (q.loud and Gun.LOUD or 1)
    if q.asked == "yes" then q.noise = q.noise * HN.Order.GUN_LOUD end
    q.net = carry - q.noise - q.rounds
    q.cg = math.max(0, q.heavy - carry) + q.noise + q.rounds
    local past = math.min(q.cq - q.cg, q.need - q.cg)
    if q.up then past = past + Gun.EASE end
    if q.mates ~= nil then past = past - HN.Stand.quiet(q) end
    if q.asked == "no" then past = past - HN.Order.GUN_QUIET * (q.last and math.max(0, 1 - q.cq) or 1) end
    return past
end

function Gun.drawAt(q)
    local heavy0, zombies0 = q.heavy, q.zombies
    local at = nil
    for n = 1, Gun.DRAW_MAX do
        q.heavy, q.zombies = n + (q.other or 0), n
        if Gun.choose(q) > 0 then
            at = n
            break
        end
    end
    q.heavy, q.zombies = heavy0, zombies0
    return at
end

local function r1(v) return tostring(HN.round(v * 10) / 10) end

function Gun.nerve(rec)
    return Pressure.DARE * Pressure.takes(rec) - Pressure.shaken(rec) * Pressure.SHAKE_DARE
end

function Gun.look(body, rec, st, now, r, earshot)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0, 0, nil, 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2, far2, ear2 = r * r, Pressure.FAR * Pressure.FAR, earshot * earshot
    local coming, comingN, best, idle = 0, 0, nil, 0
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    if Fight.after(zom, body, rec.id) then
                        if best == nil or d2 < best then best = d2 end
                        if d2 > far2 then
                            local kind = Pressure.kind(zom, rec, st, now)
                            coming, comingN = coming + kind, comingN + 1
                        end
                    elseif d2 <= ear2 then
                        idle = idle + 1
                    end
                end
            end
        end
    end
    return coming, comingN, best, idle
end

function Gun.inputs(body, rec, st, now, e, dist, idle, up)
    local q = { up = up, idle = idle or 0 }
    local quiet, quietName = st.gunQuiet, st.gunQuietName
    if not up or quiet == nil then
        local h = Fight.weapon(rec.id, body)
        if h ~= nil and h.gun then h = nil end
        quiet = h ~= nil and Pressure.carries(rec, body) or Pressure.HANDS
        quietName = h ~= nil and tostring(h.name) or "bare hands"
    end
    q.quietFull, q.quietName = quiet, quietName
    q.winded = Pressure.winded(rec, st)
    q.quiet = q.winded and quiet * Gun.WINDED or quiet
    q.lean = Gun.NERVE * (Gun.nerve(rec) - Pressure.DARE)
    q.asked = HN.Order ~= nil and HN.Order.guns(rec, st) or nil
    local spec = Gun.spec(e.t)
    q.dist = dist
    q.chance = Gun.chance(Gun.eyes(rec, { dist = dist, delay = 0, aiming = Skills.level(rec, "Aiming") or 0, hit = spec.hit, perkMod = spec.perkMod,
        minSight = spec.minSight, maxSight = spec.maxSight, panic = Panic.level(st), tired = Needs.level(rec, "fatigue") or 0, breath = st.breathLv or 0 }))
    local radius = spec.radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local outside = true
    pcall(function() outside = body:getCurrentSquare():isOutside() == true end)
    if not outside then radius = radius * 0.5 end
    q.radius = radius
    q.loud = (st.loudAt ~= nil and now - st.loudAt < Pressure.LOUD_MS) or (st.shotAt ~= nil and now - st.shotAt < Gun.LOUD_MS)
    if (st.hCrowd or 0) > 0 and st.hAt ~= nil and now - st.hAt < Pressure.LOUD_MS then q.idle = q.idle + st.hCrowd end
    q.ready, q.spare = Gun.stock(rec, e)
    q.need = Pressure.need(body, rec, st, now)
    q.last = st.prWays == 0 or HN.Form.bad(rec) == true
    q.mates = HN.Stand.hands(rec, body)
    return q
end

function Gun.reach(rec, e)
    local spec = Gun.spec(e.t)
    local r = spec.range + spec.rangeMod * (Skills.level(rec, "Aiming") or 0) / 2
    if r > Gun.LOOK_R then r = Gun.LOOK_R end
    if r < Pressure.FAR then r = Pressure.FAR end
    return r
end

local function priceText(q)
    local s = "noise " .. r1(q.noise) .. " (heard to " .. math.floor(q.radius) .. " tiles"
    if q.idle > 0 then s = s .. ", " .. q.idle .. " more they know of would come" end
    if q.loud then s = s .. ", and it is loud already" end
    return s .. "), rounds " .. r1(q.rounds) .. " (about " .. math.floor(q.spend + 0.5) .. " of " .. (q.ready + q.spare) .. ")"
end

function Gun.weigh(body, rec, st, now)
    local e = Gun.has(rec)
    if e == nil then return false, "they carry no gun" end
    local up = Gun.out[rec.id] == true
    local _, _, afterNear = Pressure.weigh(body, rec, st, now)
    local spec = Gun.spec(e.t)
    local earshot = spec.radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local coming, comingN, best, idle = Gun.look(body, rec, st, now, Gun.reach(rec, e), earshot)
    local after = afterNear + comingN
    if after == 0 then
        Gun.net[rec.id] = nil
        return false, "none of them is after them", { after = 0 }
    end
    local dist = best ~= nil and math.sqrt(best) or Gun.AIM_AT
    local q = Gun.inputs(body, rec, st, now, e, dist, idle, up)
    q.after = after
    q.zombies = Pressure.seen.full + coming
    q.heavy = q.zombies + Pressure.hurt(rec) + Pressure.around(body, rec, st, now) + Pressure.futile(rec, st)
    local past = Gun.choose(q)
    Gun.net[rec.id] = q.net
    local use = Grey.over(rec, st, "gun.draw", past, Gun.DRAW_GREY, now)
    local odds = q.chance .. " in 100 at " .. r1(dist) .. " tiles, " .. q.ready .. " round(s) ready and " .. q.spare .. " more"
    local quietWord = q.quietName .. (q.winded and " out of breath" or "")
    local why
    if use then
        why = after .. " after them: " .. quietWord .. " falls " .. r1(q.cq) .. " short; the gun costs " .. r1(q.cg) .. ": " .. priceText(q) .. " (" .. odds .. ")"
    elseif q.cq <= q.cg then
        if q.cq <= 0 then
            why = quietWord .. " will do for " .. after .. ": no call for a noise heard to " .. math.floor(q.radius) .. " tiles"
        else
            why = quietWord .. " falls " .. r1(q.cq) .. " short for " .. after .. ", and the gun would cost more (" .. r1(q.cg) .. ": " .. priceText(q) .. "; " .. odds .. ")"
        end
    else
        why = "gun or no gun, " .. after .. " are not worth staying for: the gun would cost " .. r1(q.cg) .. " against the " .. r1(q.need) .. " they need this fight (" ..
            priceText(q) .. "; " .. odds .. ")"
    end
    return use, why, q
end

Pressure.carryHook = function(rec, body, h) return Gun.net[rec.id] end

function Gun.target(body, rec, st, now, h)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r = Gun.range(rec, h.item)
    local r2 = r * r
    local best, bestD = nil, nil
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and (bestD == nil or d2 < bestD) and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil and not zom:isOnFloor() and Fight.after(zom, body, rec.id) then
                    best, bestD = zom, d2
                end
            end
        end
    end
    if best ~= nil and body:CanSee(best) ~= true then return nil end
    return best, bestD
end

local function stop(body, rec)
    if rec.goalX == nil then return end
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    body:getPathFindBehavior2():cancel()
    body:setVariable("bPathfind", false)
    body:setMoving(false)
    HN.tryOnce("gun.pace", Body.setPace, body, 0)
end

local function away(body, rec, st, why)
    local h = Fight.held[rec.id]
    local name = h ~= nil and h.gun and tostring(h.name) or "gun"
    Gun.holster(body, rec, st)
    Fight.showSwap(body, rec, st, h)
    st.gunQuiet, st.gunQuietName, st.gunBusyAt = nil, nil, nil
    HN.log(Store.fullName(rec) .. " puts their " .. name .. " away: " .. why)
end

Gun.CALM_LOOK, Gun.CALM_FAR = 5000, 15
function Gun.notFull(rec, item)
    local mt, size = Gun.magType(item), 0
    pcall(function() size = item:getMaxAmmo() end)
    if mt == nil or size <= 0 or Gun.rounds(rec, Gun.ammoType(item)) <= 0 then return nil end
    return Carry.best(rec, function(x) if x.t == mt and (x.am or 0) < size then return 1 + (x.am or 0) end return nil end)
end
function Gun.toLoad(rec, item)
    if Gun.wants(rec, { item = item }) ~= nil then return "gun" end
    if Gun.magType(item) ~= nil then return Gun.notFull(rec, item) ~= nil and "mags" or nil end
    local max = 0
    pcall(function() max = item:getMaxAmmo() end)
    return item:getCurrentAmmoCount() < max and Gun.rounds(rec, Gun.ammoType(item)) > 0 and "gun" or nil
end
local function quiet(body, rec, st, now)
    return rec.goalX == nil and not st.fleeing and not st.swinging and not st.stand and not HN.Goals.zombieNear(st, now, body:getX(), body:getY(), Gun.CALM_FAR)
end
function Gun.calm(body, rec, st, now, e, up)
    if st.loadUp == nil then
        if up or st.loadAt ~= nil and now < st.loadAt then return false end
        st.loadAt = now + Gun.CALM_LOOK
        local g = st.goal
        if not quiet(body, rec, st, now) or HN.Goals.busy(st) or st.meal ~= nil or st.dress ~= nil or st.ord ~= nil or g ~= nil and (g.useAt ~= nil or g.lying ~= nil or g.till ~= nil or g.stage == "pack") then return false end
        local item = Carry.make(e)
        if item == nil or Gun.toLoad(rec, item) == nil or Gun.draw(body, rec, st) == nil then return false end
        st.loadUp = now
        HN.log(Store.fullName(rec) .. " sees to their " .. tostring(e.d))
        return true
    end
    local h = Fight.held[rec.id]
    local ok = h ~= nil and h.gun and quiet(body, rec, st, now) and st.talk == nil
    if ok and st.gun ~= nil then return true end
    if ok then
        local what = Gun.toLoad(rec, h.item)
        if what == "gun" and Gun.reload(body, rec, st, now) then return true end
        if what ~= nil then
            st.gunItemType, st.gunFamily = Gun.reloadType(h.item), Gun.family(h.item)
            local n = what == "gun" and "round" or "top"
            local ms = n == "top" and Gun.TIMES.fill or Gun.TIMES.round[st.gunItemType] or Gun.TIMES.roundElse
            doing(body, st, n, ms / Gun.reloadSpeed(rec, st, false), now)
            return true
        end
    end
    st.loadUp = nil
    if not ok and (h == nil or not h.gun or st.fleeing or not HN.Goals.zombieNear(st, now, body:getX(), body:getY(), Gun.CALM_FAR)) or ok then
        Gun.holster(body, rec, st)
        if ok then HN.log(Store.fullName(rec) .. " has everything loaded and puts the gun away") end
    end
    return false
end

function Gun.think(body, rec, st, now)
    local e = Gun.has(rec)
    local up = Gun.out[rec.id] == true
    if e == nil then
        if up then Gun.holster(body, rec, st) end
        return
    end
    if st.foe ~= nil or st.feud ~= nil and st.feud.mode ~= "away" then return end
    if st.warn ~= nil then return end
    if st.away ~= nil or st.feud ~= nil then
        if up then Gun.holster(body, rec, st) end
        return
    end
    if Gun.holdHook ~= nil and Gun.holdHook(rec.id) then return end
    if st.down ~= nil or st.asleep then st.loadUp = nil return end
    if HN.tryOnce("gun.calm", Gun.calm, body, rec, st, now, e, up) == true then return end
    up = Gun.out[rec.id] == true
    local n = Flee.zombies()
    if (n == nil or n == 0) and not up then return end
    if st.gunAt == nil or now - st.gunAt >= Gun.THINK_MS then
        st.gunAt = now
        local use, why, r = Gun.weigh(body, rec, st, now)
        local c = Gun.choice[rec.id]
        if c == nil then
            c = {}
            Gun.choice[rec.id] = c
        end
        c.at, c.use, c.why, c.after = now, use, why, r ~= nil and r.after or 0
        c.cq, c.cg, c.dist = r ~= nil and r.cq or nil, r ~= nil and r.cg or nil, r ~= nil and r.dist or nil
        if c.after > 0 then st.gunBusyAt = now end
        if use and not up then
            st.gunQuiet, st.gunQuietName = r.quietFull, r.quietName
            local old = Fight.held[rec.id]
            local h = Gun.draw(body, rec, st)
            if h ~= nil then
                Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
                up = true
                HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. ": " .. why)
            end
        elseif up and not use then
            if c.after > 0 then
                away(body, rec, st, why)
                return
            elseif st.gunBusyAt == nil or now - st.gunBusyAt >= Gun.CALM_MS then
                away(body, rec, st, "nothing is after them any more")
                return
            end
        end
    end
    if not up then return end
    local h = Fight.held[rec.id]
    if h == nil or not h.gun then return end
    local z, d2 = nil, nil
    if st.gun == nil then z, d2 = Gun.target(body, rec, st, now, h) end
    HN.tryOnce("gun.stance", Gun.stance, body, h, z ~= nil)
    if st.gun ~= nil or st.swinging then return end
    if rec.goalX ~= nil then
        if Gun.WALK_RELOAD and Gun.canLoadNow(body, rec, st) and Gun.wants(rec, h) ~= nil then
            Gun.reload(body, rec, st, now)
            return
        end
        if st.fleeing or st.gapping or st.shelter ~= nil or st.prRest ~= nil or not Gun.canFire(h.item) then return end
        if z == nil then return end
        stop(body, rec)
        HN.log(Store.fullName(rec) .. " stops to shoot")
        return
    end
    if Gun.wants(rec, h) ~= nil then
        Gun.reload(body, rec, st, now)
        return
    end
    if not Gun.canFire(h.item) then
        HN.news(rec, st, "noRounds")
        away(body, rec, st, "it is out of rounds")
        return
    end
    if st.fightRestAt ~= nil and now < st.fightRestAt then return end
    if z == nil then return end
    if d2 > Gun.HURRY_R * Gun.HURRY_R then
        local inp = Gun.read(body, rec, st, h.item, z, now)
        local nowC = Gun.chance(inp)
        inp.delay = 0
        if nowC < Gun.chance(inp) * Gun.PATIENCE then return end
    end
    Gun.fire(body, rec, st, z)
end

function Gun.atPerson(body, rec, st, player, f, d2, now)
    local sees = f.sees
    if sees == nil then sees = st.seesPlayer == true end
    local e = Gun.has(rec)
    if e == nil then return false end
    local h = Fight.held[rec.id]
    local up = Gun.out[rec.id] == true and h ~= nil and h.gun == true
    if not up then
        if f.gunDone or st.swinging then return false end
        local ready, spare = Gun.stock(rec, e)
        if ready + spare <= 0 then return false end
        local old = h
        h = Gun.draw(body, rec, st)
        if h == nil or not h.gun then return false end
        Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
        f.armed = true
        HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. " on you")
    end
    HN.tryOnce("gun.stance", Gun.stance, body, h, sees and st.gun == nil)
    if d2 < Defend.CROWD * Defend.CROWD then return false end
    if st.gun ~= nil then
        stop(body, rec)
        return true
    end
    if Gun.wants(rec, h) ~= nil then
        stop(body, rec)
        Gun.reload(body, rec, st, now)
        return true
    end
    if not Gun.canFire(h.item) then
        f.gunDone = true
        local name = tostring(h.name)
        Gun.holster(body, rec, st)
        Fight.showSwap(body, rec, st, h)
        HN.news(rec, st, "noRounds")
        HN.log(Store.fullName(rec) .. " puts their " .. name .. " away: it is out of rounds")
        return false
    end
    if not sees then return false end
    local far = Gun.range(rec, h.item)
    if d2 > far * far then return false end
    local clear, why = Gun.line(body, player, false)
    if not clear then
        if why ~= f.gunBlock then
            f.gunBlock = why
            HN.log(Store.fullName(rec) .. " holds fire: " .. tostring(why))
        end
        return false
    end
    f.gunBlock = nil
    stop(body, rec)
    HN.tryOnce("gun.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    if st.swinging or (st.fightRestAt ~= nil and now < st.fightRestAt) then return true end
    if d2 > Gun.HURRY_R * Gun.HURRY_R then
        local inp = Gun.read(body, rec, st, h.item, player, now)
        local nowC = Gun.chance(inp)
        inp.delay = 0
        if nowC < Gun.chance(inp) * Gun.PATIENCE then return true end
    end
    Gun.fire(body, rec, st, player)
    return true
end
Defend.gunHook = Gun.atPerson
Defend.gunArms = function(rec)
    local e = Gun.has(rec)
    if e == nil then return nil end
    local ready, spare = Gun.stock(rec, e)
    if ready + spare <= 0 then return nil end
    return Defend.GUN_WD
end
Defend.gunEnd = function(body, rec, st)
    if Gun.out[rec.id] then Gun.holster(body, rec, st) end
end
Defend.gunThreat = function(body, rec, st, on)
    if not on then
        if Gun.out[rec.id] and st.foe == nil and (st.feud == nil or st.feud.mode ~= "fight") then
            local h = Fight.held[rec.id]
            Gun.holster(body, rec, st)
            Fight.showSwap(body, rec, st, h)
        end
        return
    end
    if Defend.gunArms(rec) == nil then return end
    local old = Fight.held[rec.id]
    local h = old
    if not (Gun.out[rec.id] and old ~= nil and old.gun) then
        h = Gun.draw(body, rec, st)
        if h == nil or not h.gun then return end
        Fight.showSwap(body, rec, st, old, function() if Gun.out[rec.id] then st.aimAt = HN.now() end end)
        HN.log(Store.fullName(rec) .. " draws their " .. tostring(h.name) .. " and points it at you")
    end
    Gun.stance(body, h, true)
end

Gun.TEST_GUN, Gun.TEST_BAT = "Base.Pistol", "Base.BaseballBat"
function Gun.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "combat test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "combat test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "combat test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    local function two(v) return tostring(HN.round(v * 100) / 100) end
    local function pistol(t)
        local inp = { dist = 6, delay = 0, aiming = 0, hit = 50, perkMod = 4, minSight = 2, maxSight = 6 }
        for k, v in pairs(t) do inp[k] = v end
        return Gun.chance(inp)
    end
    local function hurt(hp)
        local c = {}
        for k, v in pairs(rec) do c[k] = v end
        c.hp = hp
        return c
    end
    step("the hit roll: a pistol at 6 tiles 50 in 100, 74 at Aiming 5, 15 at 12 tiles, 100 at arm's length", function()
        local a, b, c, d = pistol({}), pistol({ aiming = 5 }), pistol({ dist = 12 }), pistol({ dist = 1.75 })
        if a ~= 50 or b ~= 74 or c ~= 15 or d ~= 100 then return a .. ", " .. b .. ", " .. c .. ", " .. d end
        return true
    end)
    step("not yet aimed: half the chance; panic, tiredness, moving and the dark all take off", function()
        local a, b, c, d, e2 = pistol({ delay = 25 }), pistol({ panic = 2 }), pistol({ tired = 2, breath = 1 }), pistol({ moving = 40 }), pistol({ light = 0 })
        if a ~= 25 or b ~= 36 or c ~= 43 or d ~= 26 or e2 ~= 5 then return a .. ", " .. b .. ", " .. c .. ", " .. d .. ", " .. e2 end
        return true, "25, 36, 43, 26, 5"
    end)
    step("the critical roll, kept between 10 and 90", function()
        local base = { dist = 6, delay = 0, aiming = 0, crit = 20, critMod = 10, minSight = 2, maxSight = 6 }
        local a = Gun.critChance(base)
        base.aiming = 5
        local b = Gun.critChance(base)
        base.aiming, base.dist = 0, 20
        local c = Gun.critChance(base)
        if a ~= 20 or b ~= 74 or c ~= 10 then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("a jam, and clearing one by racking", function()
        local a, b, c = Gun.jamChance(1, 10, 10, false), Gun.jamChance(1, 10, 10, true), Gun.jamChance(1, 5, 10, false)
        local d, e2, f = Gun.unjamChance(0, 0, 10, 10), Gun.unjamChance(10, 0, 10, 10), Gun.unjamChance(0, 4, 10, 10)
        if not (near(a, 0.01) and near(b, 0.015) and near(c, 0.0225) and near(d, 0.92) and near(e2, 0.97) and near(f, 0.80)) then
            return two(a * 100) .. ", " .. two(b * 100) .. ", " .. two(c * 100) .. " in 100; " .. two(d) .. ", " .. two(e2) .. ", " .. two(f)
        end
        return true, "1, 1.5 and 2.25 in 100 to jam; 92, 97 and 80 in 100 to clear"
    end)
    step("what a gun carries against its noise", function()
        local net, carry, noise = Gun.worthOf(16, 0, 50, 100, false)
        if not (near(carry, 4) and near(noise, 1.5) and near(net, 2.5)) then return two(carry) .. " less " .. two(noise) end
        if not near(Gun.worthOf(16, 15, 50, 100, false), 4.375) then return "pocket rounds: " .. two(Gun.worthOf(16, 15, 50, 100, false)) end
        if Gun.worthOf(4, 0, 50, 100, false) >= 0 then return "four rounds were worth the noise" end
        if not near(Gun.worthOf(16, 0, 50, 100, true), 3.25) then return "already loud: " .. two(Gun.worthOf(16, 0, 50, 100, true)) end
        return true, "16 rounds at an even chance carry 4 zombies; a shot heard 100 tiles off costs 1.5"
    end)
    step("gun, quiet weapon or leave: the cheapest of the three", function()
        local function q(heavy, idle, ready, spare, need)
            return { heavy = heavy, zombies = heavy, quiet = 1.75, lean = 0, ready = ready, spare = spare, chance = 80, radius = 100, loud = false, idle = idle, need = need, up = false }
        end
        local one, five, town, last, hope = q(1, 0, 16, 14, 5), q(5, 0, 16, 14, 5), q(5, 6, 16, 14, 5), q(5, 0, 3, 0, 5), q(9, 6, 16, 14, 5)
        local a, b, c, d, e2 = Gun.choose(one), Gun.choose(five), Gun.choose(town), Gun.choose(last), Gun.choose(hope)
        if not (a < 0 and one.cq == 0) then return "one zombie and a bat: the gun at " .. two(a) end
        if not (b > 0 and near(five.cq, 3.25)) then return "five and a bat: " .. two(b) end
        if not (c < 0 and near(town.noise, 4.5)) then return "five, with six more in earshot: " .. two(c) .. ", noise " .. two(town.noise) end
        if not (d < 0 and near(last.rounds, math.log(4))) then return "five, three rounds left: " .. two(d) .. ", rounds " .. two(last.rounds) end
        if not (e2 < 0 and hope.cq > hope.need and hope.cg > hope.need) then return "nine in a town: " .. two(e2) end
        if not (near(Gun.roundsCost(60, 12), math.log(61 / 49)) and Gun.roundsCost(60, 12) < 0.25) then return "a dozen of sixty: " .. two(Gun.roundsCost(60, 12)) end
        return true, "bat for one; gun for five (the bat is " .. two(five.cq) .. " short, the gun costs " .. two(five.cg) .. "); not with six more in earshot (noise " ..
            two(town.noise) .. "); not on the last three rounds (" .. two(last.rounds) .. "); nine in a town: leave"
    end)
    step("pain of a part: a cut, a bandage over it, a bite, a bullet", function()
        local a = Health.partPain(hurt({ [4] = { cu = { t = 10 } } }), 4)
        local b = Health.partPain(hurt({ [4] = { cu = { t = 10 }, ba = { l = 1 } } }), 4)
        local c = Health.partPain(hurt({ [2] = { bi = { t = 60 } } }), 2)
        local d = Health.partPain(hurt({ [2] = { bi = { t = 60 }, ba = { l = 1 } } }), 2)
        local e2 = Health.partPain(hurt({ [6] = { bt = { t = 1 } } }), 6)
        if not (near(a, 25) and near(b, 25 / 1.5) and near(c, 50) and near(d, 20) and near(e2, 50)) then
            return two(a) .. ", " .. two(b) .. ", " .. two(c) .. ", " .. two(d) .. ", " .. two(e2)
        end
        return true, "25, 16.67, 50, 20, 50"
    end)
    step("arm pain over 10 divides a blow by a tenth of it, by 30 at most", function()
        if not (Health.painFactor(5) == 1 and Health.painFactor(10) == 1 and near(Health.painFactor(25), 0.4) and near(Health.painFactor(400), 1 / 30)) then
            return two(Health.painFactor(5)) .. ", " .. two(Health.painFactor(25)) .. ", " .. two(Health.painFactor(400))
        end
        local c = hurt({ [3] = { cu = { t = 10 } } })
        if not (near(Health.armPain(c), 25) and Health.legPain(c) == 0) then return "a cut left forearm: arm pain " .. two(Health.armPain(c)) end
        c = hurt({ [14] = { cu = { t = 10 } } })
        if not (near(Health.legPain(c), 25) and Health.armPain(c) == 0) then return "a cut shin: leg pain " .. two(Health.legPain(c)) end
        return true
    end)
    step("a cut right forearm: a bat blow and a shove at two fifths, a shot 2 or 3 in 100 worse", function()
        local bat = instanceItem(Gun.TEST_BAT)
        if bat == nil then return "no bat could be made" end
        local h = { item = bat, perk = "Blunt" }
        local half = function() return 0.5 end
        local well, bad = hurt(nil), hurt({ [4] = { cu = { t = 10 } } })
        local a, b = Fight.weaponDamage(well, {}, h, false, half), Fight.weaponDamage(bad, {}, h, false, half)
        local s1, s2 = Fight.shoveDamage(well, half), Fight.shoveDamage(bad, half)
        local c1, c2 = pistol({}), pistol({ armPain = Health.armPain(bad) })
        if not (near(b / a, 0.4) and near(s2 / s1, 0.4) and c1 == 50 and (c1 - c2 == 2 or c1 - c2 == 3)) then
            return "blow " .. two(b / a) .. ", shove " .. two(s2 / s1) .. ", shot " .. c1 .. " to " .. c2
        end
        return true, "a bat " .. two(a) .. " to " .. two(b) .. ", a shot " .. c1 .. " to " .. c2 .. " in 100"
    end)
    step("hurt arms swing slower (the right arm only), never under 0.8", function()
        local a = Health.armSpeed(hurt({ [2] = { sc = { t = 4 } } }))
        local b = Health.armSpeed(hurt({ [6] = { bt = { t = 1 } } }))
        local c = Health.armSpeed(hurt({ [3] = { cu = { t = 10 } } }))
        local d = Health.armSpeed(hurt(nil))
        if not (near(a, 1 - 4 / 85) and b == Health.ARM_FLOOR and c == 1 and d == 1) then return two(a) .. ", " .. two(b) .. ", " .. two(c) .. ", " .. two(d) end
        local r1, r2 = Fight.rest(hurt(nil), { w = { kind = "2handed" } }, nil), Fight.rest(hurt({ [6] = { bt = { t = 1 } } }), { w = { kind = "2handed" } }, nil)
        if not (near(r1, Fight.REST_BIG_MS) and near(r2, Fight.REST_BIG_MS / Health.ARM_FLOOR)) then return "the pause " .. two(r1) .. " to " .. two(r2) end
        return true, "a scratched right hand 0.95; a bullet in the right upper arm 0.8, so " .. HN.round(r1) .. " ms between blows becomes " .. HN.round(r2)
    end)
    step("every call made on a gun exists in this game (asked of a scratch pistol)", function()
        local g = instanceItem(Gun.TEST_GUN)
        if g == nil then return "no pistol could be made" end
        local calls = {
            { "isRanged", function() return g:isRanged() end }, { "getSwingAnim", function() return g:getSwingAnim() end },
            { "getHitChance", function() return g:getHitChance() end }, { "getAimingPerkHitChanceModifier", function() return g:getAimingPerkHitChanceModifier() end },
            { "getCriticalChance", function() return g:getCriticalChance() end }, { "getAimingPerkCritModifier", function() return g:getAimingPerkCritModifier() end },
            { "getAimingPerkRangeModifier", function() return g:getAimingPerkRangeModifier() end }, { "getMinSightRange", function() return g:getMinSightRange() end },
            { "getMaxSightRange", function() return g:getMaxSightRange() end }, { "getLowLightBonus", function() return g:getLowLightBonus() end },
            { "getMaxRange", function() return g:getMaxRange() end }, { "getMinDamage", function() return g:getMinDamage() end },
            { "getMaxDamage", function() return g:getMaxDamage() end }, { "isRangeFalloff", function() return g:isRangeFalloff() end },
            { "getAimingTime", function() return g:getAimingTime() end }, { "getRecoilDelay", function() return g:getRecoilDelay() end },
            { "getSoundRadius", function() return g:getSoundRadius() end }, { "getSoundVolume", function() return g:getSoundVolume() end },
            { "getSwingSound", function() return g:getSwingSound() end }, { "getClickSound", function() return g:getClickSound() end },
            { "getRackSound", function() return g:getRackSound() end }, { "getInsertAmmoSound", function() return g:getInsertAmmoSound() end },
            { "getEjectAmmoSound", function() return g:getEjectAmmoSound() end }, { "getShellFallSound", function() return g:getShellFallSound() end },
            { "getMaxAmmo", function() return g:getMaxAmmo() end }, { "getCurrentAmmoCount", function() return g:getCurrentAmmoCount() end },
            { "setCurrentAmmoCount", function() g:setCurrentAmmoCount(3) return g:getCurrentAmmoCount() end },
            { "haveChamber", function() return g:haveChamber() end }, { "isRoundChambered", function() return g:isRoundChambered() end },
            { "setRoundChambered", function() g:setRoundChambered(true) return g:isRoundChambered() end },
            { "setSpentRoundChambered", function() g:setSpentRoundChambered(false) return true end },
            { "isJammed", function() return g:isJammed() end }, { "setJammed", function() g:setJammed(false) return true end },
            { "getMagazineType", function() return g:getMagazineType() end }, { "isContainsClip", function() return g:isContainsClip() end },
            { "setContainsClip", function() g:setContainsClip(true) return g:isContainsClip() end },
            { "getAmmoType():getItemKey", function() return g:getAmmoType():getItemKey() end }, { "getAmmoPerShoot", function() return g:getAmmoPerShoot() end },
            { "isRackAfterShoot", function() return g:isRackAfterShoot() end }, { "getJamGunChance", function() return g:getJamGunChance() end },
            { "getWeaponReloadType", function() return g:getWeaponReloadType() end }, { "isInsertAllBulletsReload", function() return g:isInsertAllBulletsReload() end },
            { "getConditionLowerChance", function() return g:getConditionLowerChance() end }, { "getCondition", function() return g:getCondition() end },
            { "getConditionMax", function() return g:getConditionMax() end },
        }
        local missing, got = {}, {}
        for i = 1, #calls do
            local good, v = pcall(calls[i][2])
            if good then got[calls[i][1]] = v else missing[#missing + 1] = calls[i][1] end
        end
        if #missing > 0 then return "the game does not have: " .. table.concat(missing, ", ") end
        return true, #calls .. " calls; this pistol: hit chance " .. tostring(got.getHitChance) .. ", heard to " .. tostring(got.getSoundRadius) .. " tiles, takes " ..
            tostring(got["getAmmoType():getItemKey"]) .. " in " .. tostring(got.getMagazineType) .. " (" .. tostring(got.getMaxAmmo) .. "), reloads as \"" ..
            tostring(got.getWeaponReloadType) .. "\", aiming time " .. tostring(got.getAimingTime) .. ", recoil " .. tostring(got.getRecoilDelay)
    end)
    step(Store.fullName(rec) .. "'s own arms, gun and nerve can be read", function()
        local ap, lp = Health.armPain(rec), Health.legPain(rec)
        local e = Gun.has(rec)
        local gunText, drawText = "no gun", ""
        if e ~= nil then
            local ready, spare = Gun.stock(rec, e)
            gunText = tostring(e.d) .. " with " .. ready .. " round(s) ready and " .. spare .. " more"
            local q = Gun.inputs(body, rec, st, HN.now(), e, Gun.AIM_AT, 0, false)
            q.other = Pressure.hurt(rec)
            local at = Gun.drawAt(q)
            drawText = at ~= nil and (", so here and now, with " .. q.quietName .. ", the gun comes out at about " .. at .. " after them")
                or (", and here and now no number up to " .. Gun.DRAW_MAX .. " would bring the gun out")
        end
        return true, "arm pain " .. two(ap) .. ": blows at " .. two(Health.painFactor(ap)) .. " of their strength, swings at " .. two(Health.armSpeed(rec)) ..
            " of their speed; leg pain " .. two(lp) .. ": stomps at " .. two(Health.painFactor(lp)) .. "; " .. gunText .. "; nerve " .. two(Gun.nerve(rec)) ..
            " zombies' worth" .. drawText
    end)
    lines[#lines + 1] = "COMBAT TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

function Gun.reset(st)
    st.gun, st.aimAt, st.aimFrom, st.needRack, st.clickAt = nil, nil, nil, nil, nil
    st.gunAt, st.gunQuiet, st.gunQuietName, st.gunBusyAt, st.shotAt, st.gunLoaded = nil, nil, nil, nil, nil, nil
    st.gunWalk = nil
end

return Gun
