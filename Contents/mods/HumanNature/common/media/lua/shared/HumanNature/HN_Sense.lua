local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Sense = {}
HN.Sense = Sense

Sense.RANGE = 70
Sense.NEAR = 3
Sense.CONE_DOT = 0
Sense.SIDE_DOT = 0.5
Sense.SIDE = 0.5
Sense.FAR = 12
Sense.NEAR_MS = 1000
Sense.FAR_MS = 2000
Sense.VFAR = 40
Sense.VFAR_MS = 4000
Sense.SEEN_MS = 2000
Sense.FORGET_MS = 5000
Sense.TURN_R = 5
Sense.TURN_MOVE = 0.5
Sense.DARK_MIN = 10 / 70
Sense.FOG_CUT = 0.75
Sense.RAIN_CUT = 0.3
Sense.SNEAK = 0.7
Sense.SNEAK_NEAR = 1.5
Sense.MIN_RANGE = 3
Sense.NV_FLOOR = 0.2
Sense.WEARY = 36
Sense.CONE_WIDEN = 18
Sense.eyeNV, Sense.eyeExtra = false, 0
Sense.day = 1
Sense.LIT_FROM = 0.4
Sense.LIT_FULL = 0.8
Sense.LIT_MS = 2000
Sense.LAMP_SCAN_MS = 10000
Sense.LAMP_SCAN_MOVE = 10
Sense.LAMP_KEEP = 30
Sense.LAMP_FADE = 1.5
Sense.BEAM = 15
Sense.GLOW = 5
Sense.MOON = 20
Sense.STILL = 0.8
Sense.RUN = 1.25
Sense.SIDE_WALK = 0.75
Sense.RUN_NEAR = 6
Sense.FLASH_MS = 2500
Sense.GLARE = 0.6
Sense.GLARE_FROM = 0.5
Sense.GLARE_MS = 4000
Sense.SILHOUETTE = 0.5
Sense.SPILL = 6
Sense.SPILL_RANGE = 30
Sense.SPILL_MS = 30000
Sense.WORLD_MS = 10000
Sense.worldAt = nil
Sense.light = 1
Sense.lightIn = 1
Sense.moon = 0
Sense.weather = 1
Sense.nowMs = 0
Sense.skyFlashUntil = 0
Sense.wakeAt = 0
local SLACK = 100

local turn = 0
local toldInvisible = false

local function note(playerObj, text)
    HN.log(text)
    if HN.debug and playerObj ~= nil and HaloTextHelper ~= nil and not HN.hush then
        HN.tryOnce("sense.halo", function() HaloTextHelper.addText(playerObj, text) end)
    end
end

local function clamp01(v)
    if v == nil or v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local function readWorld()
    local cm = getClimateManager()
    local day = clamp01(cm:getDayLightStrength())
    Sense.day = day
    Sense.lightIn = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * day
    Sense.moon = clamp01(getClimateMoon():getMoonFloat()) * (1 - clamp01(cm:getCloudIntensity()))
    local night = Sense.DARK_MIN + Sense.MOON * Sense.moon / Sense.RANGE
    Sense.light = night + (1 - night) * day
    Sense.weather = (1 - Sense.FOG_CUT * clamp01(cm:getFogIntensity())) *
        (1 - Sense.RAIN_CUT * clamp01(cm:getRainIntensity()))
end

local litAt, litVal = {}, {}
local lampSets = {}
local flashUntil = {}

local function dark() return Sense.light < 0.95 end

function Sense.resetLight()
    for k in pairs(litAt) do litAt[k] = nil end
    for _, set in pairs(lampSets) do set.at = nil end
end

local function scanLamps(set, px, py, now)
    set.at, set.px, set.py, set.n = now + Sense.LAMP_SCAN_MS, px, py, 0
    local cell = getCell()
    local list = cell:getLamppostPositions()
    local keep2 = Sense.LAMP_KEEP * Sense.LAMP_KEEP
    for i = 0, list:size() - 1 do
        local src = list:get(i)
        if src ~= nil then
            local x, y = src:getX(), src:getY()
            if HN.dist2(x + 0.5, y + 0.5, px, py) <= keep2 then
                local n = set.n + 1
                set.n = n
                set.src[n], set.x[n], set.y[n], set.z[n], set.r[n] = src, x, y, src:getZ(), src:getRadius()
                local lsq = cell:getGridSquare(x, y, set.z[n])
                set.room[n] = false
                if lsq ~= nil and not lsq:isOutside() then set.room[n] = lsq:getRoom() or true end
            end
        end
    end
    for i = set.n + 1, #set.src do set.src[i], set.room[i] = nil, nil end
end

local function lampAt(set, sq, px, py, pz)
    if set.n == 0 then return 0 end
    local best, outside, room = 0, nil, nil
    for i = 1, set.n do
        local r = set.r[i]
        if set.z[i] == pz and r > 0 then
            local d2 = HN.dist2(set.x[i] + 0.5, set.y[i] + 0.5, px, py)
            if d2 < r * r and set.src[i]:isActive() then
                if outside == nil then
                    outside = sq:isOutside()
                    room = sq:getRoom()
                end
                local reaches
                if set.room[i] == false then reaches = outside
                else reaches = (not outside) and set.room[i] ~= true and set.room[i] == room end
                if reaches then
                    local v = Sense.LAMP_FADE * (1 - math.sqrt(d2) / r)
                    if v > best then best = v end
                end
            end
        end
    end
    return clamp01(best)
end

local function lampLight(set, sq, px, py, pz, now)
    if set.at == nil or now >= set.at
            or HN.dist2(px, py, set.px, set.py) > Sense.LAMP_SCAN_MOVE * Sense.LAMP_SCAN_MOVE then
        scanLamps(set, px, py, now)
    end
    return lampAt(set, sq, px, py, pz)
end

local function roomLight(sq)
    local room = sq:getRoom()
    if room == nil then return 0 end
    if not (sq:haveElectricity() or sq:hasGridPower()) then return 0 end
    local list = room:getLightSwitches()
    for i = 0, list:size() - 1 do
        if list:get(i):isActivated() then return 1 end
    end
    return 0
end

function Sense.litParts(playerObj, now)
    if playerObj:getTorchStrength() > 0 then return 1, 0, 0, 0 end
    local sq = playerObj:getCurrentSquare()
    if sq == nil then return 0, 0, 0, 0 end
    local num = playerObj:getPlayerNum()
    local level = clamp01((sq:getLightLevel(num) - Sense.LIT_FROM) / (Sense.LIT_FULL - Sense.LIT_FROM))
    if level >= 1 then return 0, 1, 0, 0 end
    local room = HN.tryOnce("sense.roomLight", roomLight, sq) or 0
    if room >= 1 then return 0, level, 1, 0 end
    local set = lampSets[num + 1]
    if set == nil then
        set = { n = 0, src = {}, x = {}, y = {}, z = {}, r = {}, room = {} }
        lampSets[num + 1] = set
    end
    local lamps = HN.tryOnce("sense.lampLight", lampLight, set, sq, playerObj:getX(), playerObj:getY(),
        math.floor(playerObj:getZ()), now) or 0
    return 0, level, room, lamps
end

function Sense.lit(playerObj)
    local k = playerObj:getPlayerNum() + 1
    local now = HN.now()
    if flashUntil[k] ~= nil and now < flashUntil[k] then return 1 end
    if litAt[k] ~= nil and now < litAt[k] then return litVal[k] end
    local a, b, c, d = Sense.litParts(playerObj, now)
    if b > a then a = b end
    if c > a then a = c end
    if d > a then a = d end
    litAt[k], litVal[k] = now + Sense.LIT_MS, a
    return a
end

function Sense.limits(playerObj, unseen)
    local outside = playerObj:isOutside()
    local light, shown = Sense.lightIn, false
    if outside then
        light = Sense.light
        if Sense.nowMs < Sense.skyFlashUntil then light, shown = 1, true end
    end
    local wasDark = light < 0.95
    if wasDark then
        local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * Sense.lit(playerObj)
        if l > light + 0.01 then light, shown = l, true end
    end
    if Sense.eyeNV and light < Sense.NV_FLOOR then light = Sense.NV_FLOOR end
    local r, near, side = Sense.RANGE * light, Sense.NEAR, 1
    if outside then r = r * Sense.weather end
    if unseen then
        local sneaking = playerObj:isSneaking()
        if sneaking then
            r = r * Sense.SNEAK
            near = Sense.SNEAK_NEAR
        end
        if not playerObj:isPlayerMoving() then
            side = Sense.SIDE
            if wasDark and not shown then r = r * Sense.STILL end
        elseif playerObj:isRunning() or playerObj:isSprinting() then
            if wasDark and not shown then r = r * Sense.RUN end
            if not sneaking then near = Sense.RUN_NEAR end
        else
            side = Sense.SIDE_WALK
        end
    end
    if r > Sense.RANGE then r = Sense.RANGE end
    if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
    return r, near, shown, side
end

function Sense.why(playerObj, unseen)
    local r, _, shown = Sense.limits(playerObj, unseen)
    if r >= Sense.RANGE - 0.5 then
        if shown and Sense.nowMs < Sense.skyFlashUntil and playerObj:isOutside() then return " (lit by lightning)" end
        if shown then return " (your light shows you)" end
        return ""
    end
    local parts = ""
    if shown then parts = parts .. ", dark but some light is on you"
    elseif Sense.lightIn < 0.95 then
        parts = parts .. ", dark"
        if Sense.moon > 0.3 and playerObj:isOutside() then parts = parts .. " with some moonlight" end
    end
    if Sense.weather < 0.95 and playerObj:isOutside() then parts = parts .. ", bad weather" end
    if unseen and playerObj:isSneaking() then parts = parts .. ", you were sneaking" end
    return " (sight " .. HN.round(r) .. " tiles" .. string.gsub(parts, "^,", ":", 1) .. ")"
end

function Sense.inBeam(playerObj, bx, by, d2)
    local f = flashUntil[playerObj:getPlayerNum() + 1]
    if f ~= nil and HN.now() < f then return true end
    if playerObj:getTorchStrength() <= 0 then return false end
    if not playerObj:isTorchCone() then return d2 <= Sense.GLOW * Sense.GLOW end
    local edge = playerObj:getTorchDot()
    if edge == nil or edge <= 0 then edge = 0.5 end
    return playerObj:getDotWithForwardDirection(bx, by) >= edge
end

local function onAttack(playerObj, weapon)
    if Sense.lightIn >= 0.95 then return end
    if playerObj == nil or weapon == nil then return end
    if not instanceof(playerObj, "IsoPlayer") or not playerObj:isLocalPlayer() then return end
    if not weapon:isRanged() then return end
    local now = HN.now()
    flashUntil[playerObj:getPlayerNum() + 1] = now + Sense.FLASH_MS
    Sense.wakeAt = now
end

local function onThunder(x, y, strike, light, rumble)
    if light ~= true or Sense.lightIn >= 0.95 then return end
    local now = HN.now()
    Sense.skyFlashUntil = now + Sense.FLASH_MS
    Sense.wakeAt = now
end

Sense.onAttack = function(playerObj, weapon) HN.tryOnce("sense.flash", onAttack, playerObj, weapon) end
Sense.onThunder = function(x, y, strike, light, rumble) HN.tryOnce("sense.thunder", onThunder, x, y, strike, light, rumble) end
Events.OnPlayerAttackFinished.Add(Sense.onAttack)
Events.OnThunderEvent.Add(Sense.onThunder)

local function lineOpen(x0, y0, z0, x1, y1, z1)
    return tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z0,
        math.floor(x1), math.floor(y1), z1, false)) ~= "Blocked"
end

local function spill(body, playerObj, bx, by, bz, px, py, pz)
    if playerObj:getTorchStrength() <= 0 or not playerObj:isTorchCone() or playerObj:isInvisible() then return nil end
    local fwd = playerObj:getForwardDirection()
    local sx, sy = px + fwd:getX() * Sense.SPILL, py + fwd:getY() * Sense.SPILL
    if HN.dist2(bx, by, sx, sy) < 1 then return nil end
    if body:getDotWithForwardDirection(sx, sy) < Sense.CONE_DOT then return nil end
    pz = math.floor(pz)
    if not lineOpen(px, py, pz, sx, sy, pz) then return nil end
    if not lineOpen(bx, by, bz, sx, sy, pz) then return nil end
    return sx, sy
end

local function ownLight(body, st, now, bx, by, bz)
    if st.ownLitAt ~= nil and now < st.ownLitAt then return st.ownLit end
    st.ownLitAt, st.ownLit = now + Sense.GLARE_MS, 0
    local sq = body:getCurrentSquare()
    if sq == nil then return 0 end
    local v = HN.tryOnce("sense.roomLight", roomLight, sq) or 0
    local set = lampSets[1]
    if v < 1 and set ~= nil then
        local l = HN.tryOnce("sense.lampLight", lampAt, set, sq, bx, by, bz) or 0
        if l > v then v = l end
    end
    st.ownLit = v
    return v
end

local function silhouette(playerObj, bx, by, px, py, pz)
    local set = lampSets[playerObj:getPlayerNum() + 1]
    if set == nil or set.n == 0 then return false end
    local ux, uy = px - bx, py - by
    local len = math.sqrt(ux * ux + uy * uy)
    if len < 1 then return false end
    ux, uy = ux / len, uy / len
    pz = math.floor(pz)
    for i = 1, set.n do
        if set.room[i] == false and set.z[i] == pz then
            local lx, ly = set.x[i] + 0.5 - px, set.y[i] + 0.5 - py
            local l = math.sqrt(lx * lx + ly * ly)
            if l > 0.5 and l <= set.r[i] + 10 and (lx * ux + ly * uy) / l >= 0.7 and set.src[i]:isActive() then
                return true
            end
        end
    end
    return false
end

local function judge(body, st, now, playerObj, px, py, pz, bx, by, bz, d2, unseen)
    local r, near, shown, side = Sense.limits(playerObj, unseen)
    local ok, beam, shape = false, false, false
    if dark() and not shown then
        if playerObj:isOutside() and d2 > r * r and silhouette(playerObj, bx, by, px, py, pz) then
            local s = Sense.RANGE * Sense.SILHOUETTE * Sense.weather
            if s > r then r, shape = s, true end
        elseif ownLight(body, st, now, bx, by, bz) >= Sense.GLARE_FROM then
            r = r * Sense.GLARE
            if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
        end
    end
    if d2 <= r * r then
        ok = d2 <= near * near
        if not ok then
            local dot = body:getDotWithForwardDirection(px, py)
            ok = dot >= Sense.SIDE_DOT or (dot >= Sense.CONE_DOT - Sense.eyeExtra and d2 <= r * r * side * side)
        end
        if not ok and dark() and d2 <= Sense.BEAM * Sense.BEAM then
            beam = Sense.inBeam(playerObj, bx, by, d2)
            ok = beam
        end
    end
    if ok and not body:CanSee(playerObj) then ok = false end
    return ok, beam, shape, r
end

function Sense.world(now)
    if Sense.worldAt == nil or now >= Sense.worldAt then
        Sense.worldAt = now + Sense.WORLD_MS
        HN.tryOnce("sense.world", readWorld)
    end
end

function Sense.setEyes(rec)
    Sense.eyeNV, Sense.eyeExtra = false, 0
    local T = HN.Traits
    if T == nil or rec == nil then return end
    local w = 0
    if T.has(rec, "base:eagleeyed") then w = w + Sense.CONE_WIDEN * Sense.day end
    if T.has(rec, "base:nightvision") then
        Sense.eyeNV = true
        w = w + Sense.CONE_WIDEN * (1 - Sense.day)
    end
    if HN.Needs ~= nil then
        local f = HN.Needs.weary(rec)
        w = w - Sense.WEARY * f
        if f >= 1 then w = w - Sense.CONE_WIDEN end
    end
    if w ~= 0 then Sense.eyeExtra = math.sin(w * math.pi / 180) end
end

function Sense.spotRange(obj, x, y, z, now)
    if Sense.light >= 0.95 and Sense.weather >= 0.95 then return Sense.RANGE end
    local outside = obj:isOutside()
    local light = Sense.lightIn
    if outside then
        light = Sense.light
        if now < Sense.skyFlashUntil then light = 1 end
    end
    if light < 0.95 then
        local sq = obj:getCurrentSquare()
        if sq ~= nil then
            local v = HN.tryOnce("sense.roomLight", roomLight, sq) or 0
            local set = lampSets[1]
            if v < 1 and set ~= nil then
                local l = HN.tryOnce("sense.lampLight", lampAt, set, sq, x, y, z) or 0
                if l > v then v = l end
            end
            local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * v
            if l > light then light = l end
        end
    end
    if Sense.eyeNV and light < Sense.NV_FLOOR then light = Sense.NV_FLOOR end
    local r = Sense.RANGE * light
    if outside then r = r * Sense.weather end
    if r > Sense.RANGE then r = Sense.RANGE end
    if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
    return r
end

function Sense.reset(st)
    st.ownLitAt, st.spillAt, st.lookedAt = nil, nil, nil
    st.senseAt = nil
    st.seesPlayer = false
    st.seenAt = nil
    st.lookX, st.lookY = nil, nil
    st.seenX, st.seenY, st.seenZ = nil, nil, nil
end

function Sense.update(body, rec, st, now, P)
    if st.asleep then return end
    Sense.setEyes(rec)
    if st.senseAt == nil then
        turn = turn + 1
        if HN.mod(turn, 2) == 1 then
            st.senseAt = now + Sense.NEAR_MS - SLACK
            return
        end
    elseif now < st.senseAt and (st.lookedAt or 0) > Sense.wakeAt then
        return
    end
    st.lookedAt = now
    Sense.nowMs = now

    Sense.world(now)

    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local range2 = Sense.RANGE * Sense.RANGE
    local unseen = not st.seesPlayer
    local seen, seenD2, closestD2, byBeam, byShape = nil, nil, nil, false, false
    local lightX, lightY, lightD2 = nil, nil, nil
    for i = 1, P.n do
        local dz = math.floor(P.z[i]) - bz
        if dz >= -1 and dz <= 1 then
            local d2 = HN.dist2(bx, by, P.x[i], P.y[i])
            if d2 <= range2 then
                if closestD2 == nil or d2 < closestD2 then closestD2 = d2 end
                local ok, beam, shape, got = false, false, false, false
                if seenD2 == nil or d2 < seenD2 then
                    ok, beam, shape = judge(body, st, now, P.obj[i], P.x[i], P.y[i], P.z[i], bx, by, bz, d2, unseen)
                end
                if ok then
                    if not P.obj[i]:isInvisible() then
                        seen, seenD2, byBeam, byShape, got = i, d2, beam, shape, true
                    elseif not toldInvisible then
                        toldInvisible = true
                        note(P.obj[i], Store.fullName(rec) .. " would notice you, but you are invisible " ..
                            "(debug cheat). Turn Invisible off to be seen")
                    end
                end
                if not got and unseen and lightX == nil and dark()
                        and d2 <= Sense.SPILL_RANGE * Sense.SPILL_RANGE
                        and (st.spillAt == nil or now >= st.spillAt) then
                    local sx, sy = HN.tryOnce("sense.spill", spill, body, P.obj[i], bx, by, bz, P.x[i], P.y[i], P.z[i])
                    if sx ~= nil then lightX, lightY, lightD2 = sx, sy, HN.dist2(bx, by, sx, sy) end
                end
            end
        end
    end

    if seen ~= nil then
        st.seenAt = now
        st.seenX, st.seenY, st.seenZ = P.x[seen], P.y[seen], P.z[seen]
        if Sense.onSee ~= nil then HN.tryOnce("sense.onSee", Sense.onSee, rec, P.obj[seen], seenD2, st, now) end
        st.senseAt = now + Sense.SEEN_MS - SLACK
        local standing = rec.goalX == nil and not st.fleeing
        local turned = false
        local fixed = standing and HN.Goals ~= nil and HN.Goals.fixed(st)
        if not standing or fixed then
            st.lookX, st.lookY = nil, nil
        elseif seenD2 > 0.25 and not st.stand and (byBeam or seenD2 <= Sense.TURN_R * Sense.TURN_R) then
            local tx, ty = P.x[seen], P.y[seen]
            if st.lookX == nil or HN.dist2(tx, ty, st.lookX, st.lookY) > Sense.TURN_MOVE * Sense.TURN_MOVE then
                body:faceLocationF(tx, ty)
                st.lookX, st.lookY = tx, ty
                turned = true
            end
        end
        if not st.seesPlayer then
            st.seesPlayer = true
            local how = " and turns to look"
            if st.fleeing then how = ", but keeps running"
            elseif not standing then how = ", but keeps walking"
            elseif fixed then how = ", but stays at the tap"
            elseif not turned then how = "" end
            local what = " notices you, "
            if byBeam then what = " notices your light on them, "
            elseif byShape then what = " notices your shape against a light, " end
            note(P.obj[seen], Store.fullName(rec) .. what .. HN.round(math.sqrt(seenD2)) ..
                " tiles away" .. how .. Sense.why(P.obj[seen], true))
            if Sense.onNotice ~= nil then HN.tryOnce("sense.onNotice", Sense.onNotice, body, rec, st, P.obj[seen], now) end
        end
        return
    end

    if lightX ~= nil and not st.seesPlayer then
        st.spillAt = now + Sense.SPILL_MS
        st.seenX, st.seenY, st.seenZ = lightX, lightY, bz
        note(P.obj[1], Store.fullName(rec) .. " notices a light, " .. HN.round(math.sqrt(lightD2)) .. " tiles away")
    end

    if st.seesPlayer and now - (st.seenAt or 0) >= Sense.FORGET_MS then
        st.seesPlayer = false
        st.lookX, st.lookY = nil, nil
        local where = ""
        if st.seenX ~= nil then
            where = ", last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY)
        end
        note(P.obj[1], Store.fullName(rec) .. " loses sight of you" .. where)
    end
    if st.seesPlayer then
        st.senseAt = now + Sense.NEAR_MS - SLACK
    elseif closestD2 ~= nil and closestD2 <= Sense.FAR * Sense.FAR then
        st.senseAt = now + Sense.NEAR_MS - SLACK
    elseif closestD2 == nil or closestD2 > Sense.VFAR * Sense.VFAR then
        st.senseAt = now + Sense.VFAR_MS - SLACK
    else
        st.senseAt = now + Sense.FAR_MS - SLACK
    end
end

function Sense.explain(body, rec, st, playerObj)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local tx, ty, tz = playerObj:getX(), playerObj:getY(), math.floor(playerObj:getZ())
    local d = math.sqrt(HN.dist2(bx, by, tx, ty))
    local unseen = st.seesPlayer ~= true
    local okL, r, near = pcall(Sense.limits, playerObj, unseen)
    if not okL then r, near = Sense.RANGE, Sense.NEAR end
    local out = Store.fullName(rec) .. " sight check: " .. HN.round(d) .. " tiles away (limit " .. HN.round(r) .. ")"
    if not okL then out = out .. "; outside/sneak call FAILED" end
    local okW, why = pcall(Sense.why, playerObj, unseen)
    if okW and why ~= "" then out = out .. why end
    out = out .. "; floors apart " .. math.abs(tz - bz) .. " (limit 1)"
    local ok, dot = pcall(function() return body:getDotWithForwardDirection(tx, ty) end)
    if not ok then
        out = out .. "; facing call FAILED"
    elseif d <= near then
        out = out .. "; within " .. near .. " tiles, so facing doesn't matter"
    else
        local side = "behind"
        if dot >= Sense.SIDE_DOT then side = "in front"
        elseif dot >= Sense.CONE_DOT then side = "at the edge of their view, limit " .. HN.round(r * Sense.SIDE) end
        out = out .. "; you are " .. side .. " (" .. math.floor(dot * 100 + 0.5) .. " of 100)"
    end
    local okI, inv = pcall(function() return playerObj:isInvisible() end)
    if not okI then out = out .. "; invisible call FAILED"
    else out = out .. "; you invisible " .. tostring(inv) end
    local okC, clear = pcall(function() return body:CanSee(playerObj) end)
    if not okC then out = out .. "; line call FAILED"
    else out = out .. "; line clear " .. tostring(clear) end
    out = out .. "; sees you now " .. tostring(st.seesPlayer == true)
    local okLit, lit = pcall(Sense.lit, playerObj)
    if not okLit then out = out .. "; light call FAILED"
    else out = out .. "; sky light " .. math.floor(Sense.light * 100 + 0.5) .. " of 100, light on you " ..
        math.floor(lit * 100 + 0.5) .. " of 100" end
    local okSq, raw = pcall(function()
        return playerObj:getCurrentSquare():getLightLevel(playerObj:getPlayerNum())
    end)
    if okSq and raw ~= nil then out = out .. " (your square reads " .. math.floor(raw * 100 + 0.5) .. ")" end
    local okB, inBeam = pcall(Sense.inBeam, playerObj, bx, by, d * d)
    if not okB then out = out .. "; beam call FAILED"
    else out = out .. "; your held light lands on them " .. tostring(inBeam and d <= Sense.BEAM) end
    local okP, pt, ps, pr, pl = pcall(Sense.litParts, playerObj, HN.now())
    if okP then
        out = out .. "; light parts: held light " .. math.floor(pt * 100 + 0.5) .. ", square " ..
            math.floor(ps * 100 + 0.5) .. ", room light " .. math.floor(pr * 100 + 0.5) .. ", lamps " ..
            math.floor(pl * 100 + 0.5)
        local set = lampSets[playerObj:getPlayerNum() + 1]
        if set ~= nil then out = out .. " (" .. set.n .. " light sources within " .. Sense.LAMP_KEEP .. " tiles)" end
    end
    local okM, moving = pcall(function()
        if not playerObj:isPlayerMoving() then return "standing still" end
        if playerObj:isRunning() or playerObj:isSprinting() then return "running" end
        return "walking"
    end)
    if okM then out = out .. "; you are " .. moving else out = out .. "; movement call FAILED" end
    out = out .. "; moonlight " .. math.floor(Sense.moon * 100 + 0.5) .. " of 100"
    local okO, own = pcall(ownLight, body, st, HN.now(), bx, by, bz)
    if okO then out = out .. "; light on them " .. math.floor(own * 100 + 0.5) .. " of 100" end
    local okS, sil = pcall(silhouette, playerObj, bx, by, tx, ty, tz)
    if okS then out = out .. "; a light behind you " .. tostring(sil) end
    for _, id in ipairs({ "sense.spill", "sense.flash", "sense.thunder" }) do
        if HN.disabled[id] then out = out .. "; " .. id .. " IS OFF after an error" end
    end
    if HN.disabled["sense.roomLight"] then out = out .. "; ROOM LIGHT CHECK IS OFF after an error" end
    if HN.disabled["sense.lampLight"] then out = out .. "; LAMP CHECK IS OFF after an error" end
    if st.seenX ~= nil then out = out .. "; last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY) end
    if HN.disabled["sense.world"] then out = out .. "; LIGHT AND WEATHER READ IS OFF after an error" end
    if HN.disabled["sense.update"] then out = out .. "; SIGHT IS SWITCHED OFF after an error this session" end
    return out
end

function Sense.selfTest(body, rec, st, playerObj)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local px, py, pz = playerObj:getX(), playerObj:getY(), playerObj:getZ()
    local d2 = HN.dist2(bx, by, px, py)
    local d = math.sqrt(d2)
    local k = playerObj:getPlayerNum() + 1
    local now = HN.now()
    local dot = body:getDotWithForwardDirection(px, py)
    if d < 8 or d > 15 or dot < Sense.SIDE_DOT or not body:CanSee(playerObj) or playerObj:isInvisible() then
        out[1] = "SIGHT TEST not run: stand 8 to 15 tiles straight in front of " .. name ..
            ", nothing in between, Invisible off (now " .. HN.round(d) .. " tiles, in front " ..
            tostring(dot >= Sense.SIDE_DOT) .. ", line clear " .. tostring(body:CanSee(playerObj)) .. ")"
        return out
    end
    local keep = { Sense.light, Sense.lightIn, Sense.moon, Sense.weather, Sense.CONE_DOT, Sense.SIDE_DOT,
                   Sense.skyFlashUntil, Sense.nowMs, flashUntil[k], Sense.worldAt }
    local tmp = {}
    local function sky(light, lightIn, moon, weather)
        Sense.light, Sense.lightIn, Sense.moon, Sense.weather = light, lightIn, moon, weather
        Sense.skyFlashUntil, flashUntil[k], Sense.nowMs = 0, nil, now
        Sense.resetLight()
        tmp.ownLitAt = nil
    end
    local function facing(on)
        if on then Sense.CONE_DOT, Sense.SIDE_DOT = keep[5], keep[6]
        else Sense.CONE_DOT, Sense.SIDE_DOT = 2, 2 end
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "sight test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end
    local function sees() return (judge(body, tmp, now, playerObj, px, py, pz, bx, by, bz, d2, true)) end
    local function limit() return (Sense.limits(playerObj, true)) end
    local night = Sense.DARK_MIN
    local outside = playerObj:isOutside()

    step("the sky can be read", function()
        readWorld()
        return true, "daylight share " .. math.floor(Sense.lightIn * 100 + 0.5) .. ", moonlight " ..
            math.floor(Sense.moon * 100 + 0.5) .. ", weather share " .. math.floor(Sense.weather * 100 + 0.5)
    end)
    step("clear day, you in front: seen", function()
        sky(1, 1, 0, 1); facing(true)
        return sees() == true, HN.round(d) .. " tiles, limit " .. HN.round(limit())
    end)
    step("clear day, their back turned: not seen", function()
        sky(1, 1, 0, 1); facing(false)
        return sees() == false, "back turned is set for the test"
    end)
    local darkLimit = nil
    step("night, no moon: sight is short unless light is on you", function()
        sky(night, night, 0, 1); facing(true)
        local lit = Sense.lit(playerObj)
        darkLimit = limit()
        if lit > 0 then return darkLimit > 13, "light on you " .. math.floor(lit * 100 + 0.5) .. " of 100, limit " .. HN.round(darkLimit) end
        return darkLimit <= 12.6, "no light on you, limit " .. HN.round(darkLimit)
    end)
    step("night, full moon, clear sky: see further outdoors", function()
        local full = night + Sense.MOON / Sense.RANGE
        sky(full, night, 1, 1)
        local r = limit()
        if not outside then return r <= darkLimit + 0.01, "you are indoors: no moon help, limit " .. HN.round(r) end
        return r >= darkLimit, "limit " .. HN.round(r) .. " against " .. HN.round(darkLimit) .. " with no moon"
    end)
    step("thick fog by day: sight is short outdoors", function()
        sky(1, 1, 0, 1 - Sense.FOG_CUT)
        local r = limit()
        if not outside then return r > 60, "you are indoors: fog doesn't count, limit " .. HN.round(r) end
        return r < 20, "limit " .. HN.round(r)
    end)
    step("a shot at night: the flash shows you", function()
        sky(night, night, 0, 1)
        flashUntil[k] = now + Sense.FLASH_MS
        local r = limit()
        flashUntil[k] = nil
        return r > 60, "limit " .. HN.round(r)
    end)
    step("lightning at night: seen as by day outdoors", function()
        sky(night, night, 0, 1)
        Sense.skyFlashUntil = now + Sense.FLASH_MS
        local r = limit()
        Sense.skyFlashUntil = 0
        if not outside then return true, "you are indoors: lightning doesn't count, limit " .. HN.round(r) end
        return r > 60, "limit " .. HN.round(r)
    end)
    step("night, back turned, a flash behind them: noticed", function()
        sky(night, night, 0, 1); facing(false)
        local before = sees()
        flashUntil[k] = now + Sense.FLASH_MS
        local after = sees()
        flashUntil[k] = nil
        local torch = playerObj:getTorchStrength() > 0
        return after == true, "before the flash " .. tostring(before) .. " (your flashlight on: " .. tostring(torch) .. "), after " .. tostring(after)
    end)
    step("the line check works both ways", function()
        local a = lineOpen(bx, by, bz, px, py, math.floor(pz))
        return a == true, "open " .. tostring(a)
    end)
    step("the flashlight's pool of light can be looked for", function()
        sky(night, night, 0, 1); facing(true)
        local sx, sy = spill(body, playerObj, bx, by, bz, px, py, pz)
        if sx == nil then return true, "none in their view (flashlight on: " .. tostring(playerObj:getTorchStrength() > 0) .. ")" end
        return true, "pool at " .. math.floor(sx) .. "," .. math.floor(sy)
    end)
    step("lights near you can be listed", function()
        sky(night, night, 0, 1)
        local t, s, r, l = Sense.litParts(playerObj, now)
        local set = lampSets[k]
        local n = 0
        if set ~= nil then n = set.n end
        return true, n .. " light sources within " .. Sense.LAMP_KEEP .. " tiles; held light " .. t .. ", square " ..
            math.floor(s * 100 + 0.5) .. ", room light " .. r .. ", lamps " .. math.floor(l * 100 + 0.5)
    end)
    step("light on the survivor, and a light behind you, can be read", function()
        local own = ownLight(body, tmp, now, bx, by, bz)
        local sil = silhouette(playerObj, bx, by, px, py, pz)
        return true, "light on them " .. math.floor(own * 100 + 0.5) .. " of 100, light behind you " .. tostring(sil)
    end)
    step("how you move can be read", function()
        local m = "walking"
        if not playerObj:isPlayerMoving() then m = "standing still"
        elseif playerObj:isRunning() or playerObj:isSprinting() then m = "running" end
        return true, m .. ", sneaking " .. tostring(playerObj:isSneaking()) .. ", outside " .. tostring(outside)
    end)

    Sense.light, Sense.lightIn, Sense.moon, Sense.weather, Sense.CONE_DOT, Sense.SIDE_DOT = keep[1], keep[2], keep[3], keep[4], keep[5], keep[6]
    Sense.skyFlashUntil, Sense.nowMs, flashUntil[k], Sense.worldAt = keep[7], keep[8], keep[9], nil
    Sense.resetLight()
    local verdict = "SIGHT TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

return Sense
