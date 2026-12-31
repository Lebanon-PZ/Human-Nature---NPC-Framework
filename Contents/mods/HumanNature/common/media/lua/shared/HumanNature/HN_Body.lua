local HN = require "HumanNature/HN_Core"

local Body = {}
HN.Body = Body

Body.TAG_VAR = "HumanNature"
Body.VOICE = "HumanNature"
Body.NO_THUMP = 20000
Body.RUN_VAR = "HNRun"
Body.SNEAK_VAR = "HNSneak"
Body.SPRINT_VAR = "HNSprint"
Body.BACK_VAR = "HNBack"
Body.BACK_PLAYED_VAR = "HNBackPlayed"
Body.AIM_VAR = "HNAim"
Body.AIM_PLAYED_VAR = "HNAimPlayed"
Body.HOLD_VAR = "HNHold"
Body.TURN = 2
Body.TURN_ZOMBIE = 1

function Body.silence(body)
    local d = body:getDescriptor()
    if d ~= nil and d:getVoicePrefix() ~= Body.VOICE then d:setVoicePrefix(Body.VOICE) end
end

function Body.turnRate(body) return Body.TURN end

function Body.setRunning(body, on)
    body:setVariable(Body.RUN_VAR, on == true)
end

Body.paces = {}

function Body.setPace(body, pace)
    Body.paces[body] = pace
    body:setVariable(Body.RUN_VAR, pace >= 1)
    body:setVariable(Body.SPRINT_VAR, pace >= 2)
    if pace >= 1 then body:setVariable(Body.SNEAK_VAR, false) end
end

function Body.setBack(body, kind)
    body:setVariable(Body.BACK_VAR, kind or "")
    HN.tryOnce("body.hold", Body.hold, body, kind ~= nil)
end
function Body.hold(body, on) body:setIsAiming(on) end

function Body.setAim(body, kind)
    body:setVariable(Body.AIM_VAR, kind or "")
end
Body.GUNWALK_VAR, Body.GUNLEGS_VAR = "HNGunWalk", "HNGunLegs"
function Body.setGunWalk(body, pose)
    body:setVariable(Body.GUNWALK_VAR, pose or "")
    body:setVariable(Body.GUNLEGS_VAR, pose ~= nil)
end
function Body.setHold(body, kind)
    body:setVariable(Body.HOLD_VAR, kind or "")
end

Body.STRIDE_VAR = "HNStride"
function Body.plainStride(body) body:setVariable(Body.STRIDE_VAR, 1) end
function Body.setStride(body, st, v)
    v = v or 1
    local old = st.stride or 1
    if v ~= 1 and math.abs(v - old) < 0.04 or v == old then return end
    st.stride = v ~= 1 and v or nil
    body:setVariable(Body.STRIDE_VAR, v)
end

function Body.setQuiet(body, on)
    body:setVariable(Body.SNEAK_VAR, on == true)
end

Body.FREE_R = 4

function Body.isStandable(sq)
    return sq ~= nil and sq:isFree(false) and sq:TreatAsSolidFloor() and not sq:isWaterSquare()
end

function Body.freeNear(x, y, z, r)
    local cell = getCell()
    if cell == nil then return nil end
    for d = 0, r or Body.FREE_R do
        local best, best2 = nil, nil
        for dx = -d, d do
            for dy = -d, d do
                if math.abs(dx) == d or math.abs(dy) == d then
                    local sq = cell:getGridSquare(x + dx, y + dy, z)
                    if Body.isStandable(sq) then
                        local d2 = dx * dx + dy * dy
                        if best2 == nil or d2 < best2 then best, best2 = sq, d2 end
                    end
                end
            end
        end
        if best ~= nil then return best end
    end
    return nil
end

function Body.create(x, y, z)
    local cell = getCell()
    if cell == nil then return nil, "no cell" end
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil then return nil, "square " .. x .. "," .. y .. "," .. z .. " is not loaded" end
    if not Body.isStandable(sq) then
        local f = Body.freeNear(x, y, z)
        if f ~= nil then
            HN.log("square " .. x .. "," .. y .. " can't be stood on (furniture?): body built at " .. f:getX() .. "," .. f:getY())
            x, y = f:getX(), f:getY()
        end
    end
    if HN.disabled["body.quiet"] and HN.isOff("body.quiet") then return nil, "it could not be made harmless" end
    local body = HN.tryOnce("body.create", function()
        return createZombie(x + 0.5, y + 0.5, z, nil, 0, IsoDirections.S)
    end)
    if body == nil then return nil, "createZombie returned nothing" end
    if not Body.quiet(body) then
        Body.remove(body)
        return nil, "it could not be made harmless"
    end
    Body.stepSound(body)
    HN.tryOnce("body.stride", Body.plainStride, body)
    return body
end

function Body.stepSound(body)
    HN.tryOnce("body.stepSound", function()
        body:addFootstepParametersIfNeeded()
    end)
end

Body.markHook, Body.unmarkHook = nil, nil

function Body.quiet(body)
    local ok = HN.tryOnce("body.quiet", function()
        body:setDressInRandomOutfit(false)
        body:setUseless(true)
        body:setNoTeeth(true)
        body:setTarget(nil)
        body:setInvulnerable(true)
        body:setZombiesDontAttack(true)
        body:setVariable(Body.TAG_VAR, true)
        return true
    end)
    if Body.markHook ~= nil then HN.tryOnce("body.mark", Body.markHook, body) end
    HN.tryOnce("body.turn", Body.turn, body)
    HN.tryOnce("body.noThump", Body.noThump, body)
    return ok == true
end

function Body.noThump(body)
    if body:getThumpTimer() < Body.NO_THUMP / 2 then body:setThumpTimer(Body.NO_THUMP) end
end

function Body.turn(body)
    local want = Body.turnRate(body)
    if body:getTurnDelta() ~= want then body:setTurnDelta(want) end
end

function Body.keepQuiet(body)
    if body:getTarget() ~= nil then
        body:setTarget(nil)
    end
    if not body:isUseless() then
        body:setUseless(true)
    end
    if not body:isNoTeeth() then
        body:setNoTeeth(true)
    end
    HN.tryOnce("body.turn", Body.turn, body)
    HN.tryOnce("body.noThump", Body.noThump, body)
    Body.silence(body)
end

function Body.isNpcBody(z)
    return z:getVariableBoolean(Body.TAG_VAR) == true
end

function Body.release(body)
    Body.paces[body] = nil
    HN.tryOnce("body.release", function()
        body:setUseless(false)
        body:setNoTeeth(false)
        body:setInvulnerable(false)
        body:setZombiesDontAttack(false)
        body:setIsAiming(false)
    end)
    if Body.unmarkHook ~= nil then HN.tryOnce("body.unmark", Body.unmarkHook, body) end
    HN.tryOnce("body.unturn", function() body:setTurnDelta(Body.TURN_ZOMBIE) end)
    HN.tryOnce("body.thumps", function() body:setThumpTimer(0) end)
    HN.tryOnce("body.hands", function()
        if body:getPrimaryHandItem() ~= nil then body:setPrimaryHandItem(nil) end
        if body:getSecondaryHandItem() ~= nil then body:setSecondaryHandItem(nil) end
    end)
end

function Body.remove(body)
    if body == nil then return end
    Body.release(body)
    HN.tryOnce("body.hush", function() body:getEmitter():stopAll() end)
    HN.tryOnce("body.remove", function()
        body:removeFromWorld()
        body:removeFromSquare()
    end)
end

function Body.isAlive(body)
    if body == nil then return false end
    if body:getCurrentSquare() == nil then return false end
    if body:isDead() then return false end
    return true
end

function Body.findFreeSquare(cx, cy, z, rMin, rMax)
    local cell = getCell()
    if cell == nil then return nil end
    for _ = 1, 24 do
        local dx = ZombRand(rMax * 2 + 1) - rMax
        local dy = ZombRand(rMax * 2 + 1) - rMax
        local d2 = dx * dx + dy * dy
        if d2 >= rMin * rMin and d2 <= rMax * rMax then
            local sq = cell:getGridSquare(cx + dx, cy + dy, z)
            if sq ~= nil and sq:isFree(false) and sq:TreatAsSolidFloor() and not sq:isWaterSquare() then
                return sq
            end
        end
    end
    return nil
end

return Body
