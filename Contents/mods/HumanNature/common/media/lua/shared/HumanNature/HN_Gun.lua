-- HN_Gun.lua (v0.2.70, combat-plan.md piece 15, stage 10: guns).
--
-- The game's shooting code cannot be called from Lua (combat-facts.md G0), so a
-- survivor's shot is worked out here, by the game's own sums on the survivor's own
-- numbers, and then handed to the game's own hit, which a body is proven to make.
--
-- What is here:
--  * The hit roll (Gun.chance): the game's formula for a player's shot. The gun's hit
--    chance (95 at most), plus its per-level modifier x their Aiming, plus the better of
--    the "sightless" and "sighted" terms for distance and for how long they have aimed,
--    less the penalties: moving, panic, tiredness, being out of breath, the dark at the
--    target, hurt arms; a player target who is moving; inside 3.5 tiles the point-blank
--    rule. Between 5 and 100. One roll a shot: ZombRand(100) <= chance, as the game.
--    Not in it: wind, rain and fog (the weather terms), stress, drink, headgear.
--  * The critical roll (Gun.critChance), the same way: between 10 and 90.
--  * Aiming time (Gun.delay): it starts at the gun's aiming time when the gun comes up,
--    falls about 37 a second (x 1 + 0.05 a level of Aiming), and each shot puts back a
--    quarter of the recoil plus a twentieth of the aiming time. The game counts it down
--    per update; "37 a second" is that at normal speed, measured on our clock.
--  * The line of fire (Gun.line): the game's own line test between the two squares;
--    "Blocked" and "ClearThroughClosedDoor" stop it. A closed window on the way is broken.
--    Friends: another survivor or a player within Gun.FRIEND_R of the line, between the
--    two, and they hold fire.
--  * The shot (Gun.fire, Gun.onShot): the firing move on the swing engine (HN_Fight);
--    when it goes: the gun's own bang from them, a flash of light, the noise zombies
--    hear (the gun's radius and volume, halved indoors, through HN_Sound so our own
--    listeners know whose it was), the round spent, the roll, and on a hit the game's
--    own Hit on the target with the critical flag set for the call.
--    Damage: a roll between the gun's least and most. The game then takes x0.3 for a
--    wielder with no skill levels (a body has none) where a player gets
--    x(0.3 + 0.1 a level): that is put right here, as it is for melee.
--  * Rounds, the chamber, racking, jams, wear (Gun.spend, Gun.rack, Gun.jamChance,
--    Gun.unjamChance): the game's rules from vanilla Lua and HandWeapon, written out,
--    because the game's own calls for them want a player.
--  * Reloading (Gun.reloadStep): from their pockets, with the game's timings divided by
--    the game's reload speed (0.8 + 0.1 a level of Reloading - 0.05 a level of panic).
--    Magazine guns: eject, fill an empty magazine round by round if no loaded one is
--    carried, insert. Others: round by round. Then rack if the chamber is empty.
--
-- Where a gun's state lives: on the real item while it is in their hand (Fight.held),
-- and on its pocket entry (HN_Carry: e.g = a gun, e.am rounds in it, e.ch a round
-- chambered, e.jm jammed, e.cl a magazine in it), which Gun.sync writes after every
-- change, so it is saved with them.
--
-- Call rates: Gun.chance and the line test once per shot (the window walk only when
-- the line says a window). Gun.reloadStep rides on the fight job, four times a second,
-- and is one nil check for anyone not reloading. Nothing per frame of its own: the
-- firing move is timed by HN_Fight's swing engine like any swing.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Panic = require "HumanNature/HN_Panic"
local Needs = require "HumanNature/HN_Needs"
local Sound = require "HumanNature/HN_Sound"
local Fight = require "HumanNature/HN_Fight"

local Gun = {}
HN.Gun = Gun

Gun.PB = 3.5            -- point blank, tiles (the game's)
Gun.AIM_PER_S = 37.5    -- aiming delay coming off, a second, at Aiming 0 and normal speed
Gun.MOVING = 40         -- "been moving for" while they walk (the game's runs 0 to 70)
Gun.FRIEND_R = 0.75     -- a friend this near the line of fire: they hold fire
Gun.FIRE_HIT_MS = 200   -- no "shot gone" from the move by then: it goes on the clock
Gun.FIRE_END_MS = 1500  -- the firing move never lasts longer than this
Gun.UNIT_MS = 1000 / 30 -- one unit of the game's recoil delay, in ms
Gun.TIMES = { insert = 1500, eject = 1200, fill = 500, rack = 1200, rackShotgun = 600,
    round = { shotgun = 833, revolver = 950, boltactionnomag = 590, doublebarrelshotgun = 2500 }, roundElse = 1000 }
Gun.out = {}            -- survivor id -> true: the gun is what they have in hand
Gun.others = nil        -- fn() -> the bodies out (id -> body), set by HN_Runtime, for friends in the line
Gun.last = nil          -- the last shot, for tests

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

---------------------------------------------------------------------------
-- The gun itself
---------------------------------------------------------------------------

-- "handgun" or "rifle" (rifles and shotguns share the player's moves)
function Gun.kind(item)
    if tostring(item:getSwingAnim()) == "Handgun" then return "handgun" end
    return "rifle"
end
function Gun.reloadType(item)
    local t = nil
    pcall(function() t = item:getWeaponReloadType() end)
    return tostring(t or "handgun")
end
-- The full type of the round it takes, and of its magazine (nil for none).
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

-- Can it fire now? The game's rule (ISReloadWeaponAction.canShoot).
function Gun.canFire(item)
    if item:isJammed() then return false, "it is jammed" end
    if item:haveChamber() then
        if not item:isRoundChambered() then return false, "no round is chambered" end
        return true
    end
    if item:getCurrentAmmoCount() <= 0 then return false, "it is empty" end
    return true
end

-- Write the gun's state to its pocket entry (so it is saved, and survives a re-arm).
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

-- The gun they carry with the most rounds ready, or nil.
function Gun.carried(rec)
    return Carry.best(rec, function(x)
        if x.g then return 1 + (x.am or 0) + (x.ch and 1 or 0) end
        return nil
    end)
end
-- Loose rounds of this type they carry.
function Gun.rounds(rec, ammoType)
    if ammoType == nil then return 0 end
    return Carry.count(rec, ammoType)
end

-- The gun comes up, or goes away. The weapon in hand is HN_Fight's to set
-- (Fight.pickHook, below): this says which they want and starts the aiming time.
function Gun.draw(body, rec, st)
    if Gun.carried(rec) == nil then return nil end
    Gun.out[rec.id] = true
    Fight.forgetHeld(rec.id)
    local h = Fight.arm(body, rec)
    if h == nil or not h.gun then
        Gun.out[rec.id] = nil
        return nil
    end
    st.aimAt, st.aimFrom = HN.now(), h.item:getAimingTime()
    HN.tryOnce("gun.aimPose", Body.setAim, body, h.kind)
    return h
end
function Gun.holster(body, rec, st)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    Gun.out[rec.id] = nil
    st.aimAt, st.aimFrom, st.gun = nil, nil, nil
    HN.tryOnce("gun.aimPose", Body.setAim, body, nil)
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
    Fight.forgetHeld(rec.id)
    return Fight.arm(body, rec)
end
Fight.pickHook = function(rec, body)
    if Gun.out[rec.id] then return Gun.carried(rec) end
    return nil
end

-- Do they want this thing off the floor? A gun when they carry none; rounds and
-- magazines that fit a gun they carry, up to Gun.KEEP_ROUNDS and Gun.KEEP_MAGS (what
-- they can carry is HN_Carry's weight limit; these two are the hooks for traits).
Gun.KEEP_ROUNDS = 60
Gun.KEEP_MAGS = 3
function Gun.wantsItem(rec, st, item)
    if instanceof(item, "HandWeapon") then
        if not item:isRanged() or item:isBroken() then return false end
        return Gun.carried(rec) == nil
    end
    local t = item:getFullType()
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

---------------------------------------------------------------------------
-- The game's sums (plain math: the tests run these on made-up numbers)
---------------------------------------------------------------------------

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

-- The distance-and-aim bonus, and the sum of the penalties, from plain numbers.
-- inp: dist, delay (aiming delay left), minSight, maxSight (the gun's, before skill),
-- aiming, nimble (levels), prone (target lying), moving (0 to 70), armPain, panic,
-- tired, breath (levels 0 to 4), light (0 to 1 at the target; nil = lit), lowLight (the
-- gun's bonus), targetMove ("sprint" | "run" | "move" | nil; a player target only).
function Gun.terms(inp)
    local d = inp.dist
    local aim = inp.aiming or 0
    local lo = (inp.minSight or 2) * (1 - aim / 30)
    local hi = (inp.maxSight or 6) * (1 + aim / 30)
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

-- The chance in 100 that this shot hits. inp as Gun.terms, plus hit (the gun's hit
-- chance) and perkMod (its per-level modifier). The hook for traits.
function Gun.chance(inp)
    local bonus, pen = Gun.terms(inp)
    local c = math.min(inp.hit or 50, 95) + (inp.perkMod or 0) * (inp.aiming or 0) + bonus
    local d = inp.dist
    if d < Gun.PB then
        local f = d / Gun.PB
        if f < 0.05 then f = 0.05 end
        pen = pen * f / 5
        c = c / (f * 1.1)
    end
    return clamp(math.floor(c - pen), 5, 100)
end
-- The chance in 100 of a critical hit: crit (the gun's), critMod (its per-level one).
function Gun.critChance(inp)
    local bonus, pen = Gun.terms(inp)
    return clamp(math.floor((inp.crit or 0) + (inp.critMod or 0) * (inp.aiming or 0) + bonus - pen), 10, 90)
end

-- The aiming delay left now.
function Gun.delay(rec, st, now)
    if st.aimAt == nil then return 0 end
    local left = (st.aimFrom or 0) - (now - st.aimAt) / 1000 * Gun.AIM_PER_S * (1 + 0.05 * (Skills.level(rec, "Aiming") or 0))
    if left < 0 then return 0 end
    return left
end

-- A jam on a shot, and clearing one by racking: chances 0 to 1 (the game's).
function Gun.jamChance(base, cond, condMax, clumsy)
    if base == nil or base <= 0 then return 0 end
    if cond <= 0 then return 1 end
    local k = 8 * cond / condMax
    return (base + (clumsy and 0.5 or 0) + (condMax - cond) / k) * 0.01
end
function Gun.unjamChance(aiming, panic, cond, condMax)
    if cond <= 0 then return 0 end
    local k = 8 * cond / condMax
    local d = math.max(1, 8 - 0.5 * (aiming or 0) + 3 * (panic or 0))
    return clamp(1 - (d + (condMax - cond) / k) * 0.01, 0, 1)
end
function Gun.reloadSpeed(rec, st, racking)
    local lv = Skills.level(rec, "Reloading") or 0
    if racking then return 0.8 + 0.04 * lv end
    local s = 0.8 + 0.10 * lv - 0.05 * Panic.level(st)
    if s < 0.3 then s = 0.3 end
    return s
end

---------------------------------------------------------------------------
-- Reading the moment
---------------------------------------------------------------------------

-- Everything the roll reads, for this survivor, this gun and this target.
function Gun.read(body, rec, st, item, target, now)
    local dx, dy = target:getX() - body:getX(), target:getY() - body:getY()
    local inp = {
        dist = math.sqrt(dx * dx + dy * dy),
        delay = Gun.delay(rec, st, now),
        aiming = Skills.level(rec, "Aiming") or 0, nimble = Skills.level(rec, "Nimble") or 0,
        moving = rec.goalX ~= nil and Gun.MOVING or 0,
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

-- How far it shoots for them (the game adds a little per two levels of Aiming).
function Gun.range(rec, item)
    local r, mod = item:getMaxRange(), 0
    pcall(function() mod = item:getAimingPerkRangeModifier() end)
    return r + mod * (Skills.level(rec, "Aiming") or 0) / 2
end

-- The line of fire from the body to the target. Returns true, or false and why.
-- A closed window on the way is broken when breakGlass is set (the shot really goes).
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
    -- friends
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
        if p ~= nil and inWay(p) then return false, "you are in the line of fire" end
    end
    if breakGlass and res == "ClearThroughWindow" then HN.tryOnce("gun.glass", Gun.breakGlass, x0, y0, x1, y1, z) end
    return true
end
-- Break the closed windows a shot passes (the game does the same). Walks the squares
-- of the line; only called when the game's line test said "through a window".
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

---------------------------------------------------------------------------
-- Rounds, the chamber, racking
---------------------------------------------------------------------------

-- After a shot (the game's onShoot). Returns true when the gun must be racked by hand
-- before the next shot (pump, bolt, lever).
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
    -- a jam? (not for guns racked by hand: theirs is checked on the rack)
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
    -- wear
    local lower = 200
    pcall(function() lower = item:getConditionLowerChance() end)
    if lower > 0 and (roll or ZombRand)(lower) == 0 and item:getCondition() > 0 then
        item:setCondition(item:getCondition() - 1)
    end
    Gun.sync(h)
    return needRack
end

-- Rack it (the game's rackBullet). Returns "cleared", "still jammed", "chambered" or "empty".
function Gun.rack(rec, st, h, roll)
    local item = h.item
    local out = "empty"
    if item:haveChamber() then
        if item:isJammed() then
            local c = Gun.unjamChance(Skills.level(rec, "Aiming") or 0, Panic.level(st), item:getCondition(), item:getConditionMax())
            if (roll or ZombRand)(10000) >= c * 10000 then
                Gun.sync(h)
                return "still jammed"
            end
            item:setJammed(false)
            out = "cleared"
        end
        if item:isRoundChambered() then
            -- a live round comes back out, into the pocket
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

---------------------------------------------------------------------------
-- The shot
---------------------------------------------------------------------------

-- Start a shot at this target (a zombie or a player) with the gun in hand.
-- Returns true, or false and why not.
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
    local started, why2 = Fight.startMove(body, rec, st, { target = target, shot = true, w = h, onVar = var, hitVar = Fight.SWING_HIT_VAR,
        hitMs = Gun.FIRE_HIT_MS, endMs = Gun.FIRE_END_MS, restMs = rest })
    if not started then return false, why2 end
    return true
end

-- The moment the shot goes (from HN_Fight's swing engine).
function Gun.onShot(id, s, byClock)
    local body, rec, st, target, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local now = HN.now()
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, weapon = h.name, gun = true }
    Gun.last = last
    -- the bang, the flash, the noise
    Fight.swingSound(body, item)
    HN.tryOnce("gun.flash", function()
        local light = IsoLightSource.new(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), 0.8, 0.8, 0.6, 18, 6)
        getCell():addLamppost(light)
    end)
    local radius, volume = 100, 30
    pcall(function() radius, volume = item:getSoundRadius(), item:getSoundVolume() end)
    radius = radius * (tonumber(SandboxVars ~= nil and SandboxVars.FirearmNoiseMultiplier) or 1)
    local outside = true
    pcall(function() outside = body:getCurrentSquare():isOutside() == true end)
    if not outside then radius = radius * 0.5 end
    last.radius = math.floor(radius)
    HN.tryOnce("gun.noise", Sound.shot, body, rec, st, last.radius, volume)
    -- the roll, on what is true at this moment
    local inp = Gun.read(body, rec, st, item, target, now)
    last.chance, last.dist = Gun.chance(inp), inp.dist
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
    else
        local crit = ZombRand(100) < Gun.critChance(inp)
        local lo, hi = item:getMinDamage(), item:getMaxDamage()
        local dmg = lo + (hi - lo) * Fight.roll()
        -- the game takes x0.3 for a wielder with no skill; a player gets x(0.3 + 0.1 a level)
        local lv = clamp(Skills.level(rec, "Aiming") or 0, 0, 10)
        dmg = dmg * (0.3 + 0.1 * lv) / 0.3
        local del = 1
        pcall(function() if item:isRangeFalloff() then del = 2 end end)
        last.before = nil
        pcall(function() last.before = target:getHealth() end)
        body:setCriticalHit(crit)
        if instanceof(target, "IsoPlayer") then
            HN.tryOnce("gun.hitpvp", function() target:setVariable("hitpvp", false) end)
            if body:getVariableString(Fight.REACTION_VAR) == "Bite" then body:setVariable(Fight.REACTION_VAR, "Shot") end
            local ok, err = pcall(function() target:Hit(item, body, dmg, false, del) end)
            if not ok then
                last.err = tostring(err)
                pcall(function() target:getBodyDamage():DamageFromWeapon(item, -1) end)
            end
        else
            target:Hit(item, body, dmg, false, del)
        end
        body:setCriticalHit(false)
        last.hit, last.crit, last.dmg = true, crit, dmg
        pcall(function() last.after = target:getHealth() end)
        pcall(function() last.dead = target:isDead() end)
    end
    -- the round, the casing, the aiming time
    HN.tryOnce("gun.casing", function()
        if not item:isRackAfterShoot() then
            local n = item:getShellFallSound()
            if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
        end
    end)
    st.needRack = Gun.spend(rec, st, h) or nil
    last.left = item:getCurrentAmmoCount() + ((item:haveChamber() and item:isRoundChambered()) and 1 or 0)
    last.jammed = item:isJammed()
    local left = Gun.delay(rec, st, now)
    local rec2, at = 12, 25
    pcall(function() rec2, at = item:getRecoilDelay(), item:getAimingTime() end)
    st.aimAt, st.aimFrom = now, clamp(left + rec2 * 0.25 + at * 0.05, 0, at)
    HN.log(name .. " fires " .. tostring(h.name) .. " at " .. (instanceof(target, "IsoPlayer") and "you" or "a zombie") .. " from " ..
        HN.round(inp.dist * 10) / 10 .. " tiles: " .. (last.hit and ("a hit" .. (last.crit and ", critical" or "")) or tostring(last.why)) ..
        " (" .. last.chance .. " in 100; " .. last.left .. " left" .. (last.jammed and "; jammed" or "") .. ")")
end
Fight.onShot = Gun.onShot

---------------------------------------------------------------------------
-- Reloading and racking, from their pockets
---------------------------------------------------------------------------

local function doing(body, st, what, ms, now)
    st.gun = { doing = what, untilAt = now + ms }
    HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", Gun.pose(st.gunItemType, what)) end)
end
-- Which move shows it: "load..." or "rack..." by the kind of gun.
function Gun.pose(reloadType, what)
    local rack = what == "rack"
    if reloadType == "handgun" then return rack and "rackhandgun" or "loadhandgun" end
    if reloadType == "revolver" then return rack and "rackhandgun" or "loadrevolver" end
    if reloadType == "shotgun" or reloadType == "doublebarrelshotgun" then return rack and "rackshotgun" or "loadshotgun" end
    return rack and "rackrifle" or "loadrifle"
end
local function playSound(body, name)
    if name ~= nil and name ~= "" then HN.tryOnce("gun.sound", function() body:getEmitter():playSound(name) end) end
end

-- Does it want reloading, and can they? Returns "rack", "reload" or nil, and the reason.
function Gun.wants(rec, h)
    local item = h.item
    if item:isJammed() then return "rack", "it is jammed" end
    local chamberGun = item:haveChamber()
    if chamberGun and not item:isRoundChambered() and item:getCurrentAmmoCount() > 0 then return "rack", "no round is chambered" end
    if (chamberGun and item:isRoundChambered()) or (not chamberGun and item:getCurrentAmmoCount() > 0) then return nil, "it is ready" end
    -- empty: is there anything to put in it?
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

-- Start what the gun wants. True when something was started.
function Gun.reload(body, rec, st, now)
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or st.gun ~= nil or st.swinging then return false end
    local want = Gun.wants(rec, h)
    if want == nil then return false end
    local item = h.item
    st.gunItemType = Gun.reloadType(item)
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
    return true
end

-- One look at a reload or rack under way. Rides on the fight job; one nil check for
-- anyone not at it.
function Gun.reloadStep(body, rec, st, now)
    local g = st.gun
    if g == nil then return end
    local h = Fight.held[rec.id]
    if h == nil or not h.gun or st.down ~= nil or st.fleeing or st.asleep then
        st.gun = nil
        HN.tryOnce("gun.doPose", function() body:setVariable("HNGunDo", "") end)
        return
    end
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
        -- the magazine comes out with whatever is in it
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
        -- one round into an empty magazine they carry
        local mag = Carry.best(rec, function(x) if x.t == mt then return 1 + (x.am or 0) end return nil end)
        local size = 0
        pcall(function() size = item:getMaxAmmo() end)
        if mag ~= nil and (mag.am or 0) < size and Gun.rounds(rec, at) > 0 and Carry.remove(rec, at) then
            mag.am = (mag.am or 0) + 1
            Carry.touch(rec)
        end
        Gun.keepArmed(rec, body)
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
    end
    -- more to do?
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
        if not Gun.reload(body, rec, st, now) and (what == "insert" or what == "round" or what == "fill") then
            HN.log(Store.fullName(rec) .. " has reloaded their " .. tostring(h.name) .. " (" ..
                (h.item:getCurrentAmmoCount() + ((h.item:haveChamber() and h.item:isRoundChambered()) and 1 or 0)) .. " ready)")
        end
    end
end

-- Taking a round out of the pocket changes what they carry, which makes HN_Fight look
-- at the hands again: the same gun entry is picked, but as a new item. Its state is on
-- the entry, so write it first.
function Gun.keepArmed(rec, body)
    local h = Fight.held[rec.id]
    if h ~= nil and h.gun then Gun.sync(h) end
    return Fight.arm(body, rec)
end

function Gun.reset(st) st.gun, st.aimAt, st.aimFrom, st.needRack, st.clickAt = nil, nil, nil, nil, nil end

return Gun
