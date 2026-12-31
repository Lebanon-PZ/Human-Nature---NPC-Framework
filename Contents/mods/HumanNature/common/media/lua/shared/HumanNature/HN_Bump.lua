local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Health = require "HumanNature/HN_Health"

local Bump = {}
HN.Bump = Bump

Bump.EVERY = 4
Bump.R = 0.5
Bump.ZR = 0.55
Bump.ZNEAR_R = 3
Bump.ZNEAR_EVERY = 15
Bump.AHEAD = 4
Bump.PASS = 1.5
Bump.CHASED_R = 2
Bump.WALK_N = 2
Bump.carefulHook = nil
Bump.PERSON_PASS = 0.75
Bump.PERSON_NEAR = 1.5
Bump.PERSON_CROSS = 1.5
Bump.PERSON_SPRINT = 1.5
Bump.SAME_WAY = 0.5
Bump.peopleHook = nil
Bump.REPEAT_MS = 1500
Bump.CHAIN_MS = 3000
Bump.SHOULDER_MS = 800
Bump.HIT_MS = 1200
Bump.GUARD_MS = 1500
Bump.guardHook = nil
Bump.cutHook = nil
Bump.reelHook, Bump.fallHook, Bump.phaseHook, Bump.reelingHook = nil, nil, nil, nil
Bump.FALL_WAIT_MS = 3000
Bump.UP_MS = 1000
Bump.DOWN_UNITS = 60
Bump.STAGGER_UNITS = 58
Bump.STAGGER_BEHIND_UNITS = 52
Bump.bodies = nil
Bump.states = nil
Bump.on = true

local VARS = { "HNBumpL", "HNBumpR", "HNHit", "HNHitBehind", "HNTrip", "HNWall", "HNKnockBack", "HNKnockFront" }
local busy = {}
local frame = 0

local you = {}

function Bump.reset()
    busy, frame, you = {}, 0, {}
end

local function name(rec) return Store.fullName(rec) end

function Bump.chanceN(rec, bumps)
    local n = 10 - bumps * 3 + (Skills.level(rec, "Fitness") or 0) + (Skills.level(rec, "Strength") or 0)
    if Traits.has(rec, "base:clumsy") then n = n - 5 end
    if Traits.has(rec, "base:graceful") then n = n + 5 end
    if Traits.has(rec, "base:very underweight") then n = n - 8 end
    if Traits.has(rec, "base:underweight") then n = n - 4 end
    if Traits.has(rec, "base:obese") then n = n - 8 end
    if Traits.has(rec, "base:overweight") then n = n - 4 end
    if n > 80 then n = 80 end
    if n < 1 then n = 1 end
    return n
end

function Bump.falls(rec, bumps, sprinting, roll)
    if sprinting then return true end
    local n = Bump.chanceN(rec, bumps)
    return (roll or ZombRand)(n) == 0
end

local function setOnly(body, var)
    for i = 1, #VARS do body:setVariable(VARS[i], VARS[i] == var) end
end

local function halt(body, rec, st)
    local d = st.down
    if d ~= nil and d.goal == nil and rec.goalX ~= nil then
        d.goal = { rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY }
    end
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    HN.tryOnce("bump.halt", function()
        body:getPathFindBehavior2():cancel()
        body:setVariable("bPathfind", false)
        body:setMoving(false)
    end)
end

local ANIM = { trip = "HNTrip", wall = "HNWall", knockback = "HNKnockBack", knockfront = "HNKnockFront" }
local ON_BACK = { wall = true, knockback = true }
local function goDown(body, rec, st, how)
    if Bump.cutHook ~= nil then HN.tryOnce("bump.cut", Bump.cutHook, rec.id) end
    st.down = { phase = "fall", at = HN.now(), how = how }
    if st.flinch ~= nil then st.down.order, st.flinch = st.flinch.order, nil end
    HN.news(rec, st, "down")
    st.shoulder = nil
    halt(body, rec, st)
    busy[rec.id] = true
end

function Bump.floored(body, rec, st, why)
    if st.down ~= nil then return end
    goDown(body, rec, st, "thrown")
    st.down.seen = true
    setOnly(body, nil)
    HN.log(name(rec) .. " " .. why)
end

function Bump.fall(body, rec, st, how, why, cause)
    if st.down ~= nil then return end
    goDown(body, rec, st, how)
    if how == "knockback" or how == "knockfront" then
        HN.tryOnce("bump.endGameBump", function()
            if body:isBumped() then body:setVariable("BumpAnimFinished", true) end
        end)
    end
    setOnly(body, ANIM[how] or "HNTrip")
    local taken = Bump.fallHook ~= nil and HN.tryOnce("bump.fallHook", Bump.fallHook, body, rec, st, not ON_BACK[how]) == true
    if not taken then HN.tryOnce("bump.knock", function()
        body:setFallOnFront(not ON_BACK[how])
        body:setUsePhysicHitReaction(false)
        body:setHitReaction("")
        body:setStaggerBack(false)
        body:setPlayerAttackPosition("")
        body:setKnockedDown(true)
    end) end
    HN.log(name(rec) .. " " .. why)
    if how ~= "wall" then
        local i, kind = HN.tryOnce("bump.hurt", Health.fall, rec, nil, nil, cause)
        if i ~= nil then
            HN.log(name(rec) .. " hurts their " .. Health.PARTS[i].name .. " in the fall: " .. (kind == "dw" and "a deep wound" or "a scratch"))
        end
    end
end

function Bump.shoulder(body, rec, st, side)
    if st.down ~= nil then return end
    st.flinch = nil
    st.shoulder = HN.now() + Bump.SHOULDER_MS
    st.gameBump = nil
    if side == "left" then setOnly(body, "HNBumpL") else setOnly(body, "HNBumpR") end
    busy[rec.id] = true
end

Bump.holdHook = nil
Bump.HOLDS = { ["2handed"] = true, heavy = true }
function Bump.guarded(st, now)
    return st.guardAt ~= nil and (now or HN.now()) < st.guardAt
end
local function brace(rec, st, untilMs)
    local ms = Bump.GUARD_MS
    if Bump.guardHook ~= nil then ms = HN.tryOnce("bump.guard", Bump.guardHook, rec, st, ms) or ms end
    st.guardAt = untilMs + ms
end
function Bump.flinch(body, rec, st, behind)
    if st.down ~= nil then return end
    if st.swinging then return end
    st.shoulder = HN.now() + Bump.HIT_MS
    brace(rec, st, st.shoulder)
    st.flinch = nil
    if rec.goalX == nil then st.flinch = {} end
    st.gameBump, st.staggerSet = nil, nil
    if Bump.reelHook ~= nil and HN.tryOnce("bump.reel", Bump.reelHook, body, rec, st) == true then
        setOnly(body, nil)
        busy[rec.id] = true
        return
    end
    local hold = nil
    if Bump.holdHook ~= nil then hold = HN.tryOnce("bump.hold", Bump.holdHook, rec, body) end
    if not Bump.HOLDS[hold] then hold = "" end
    body:setVariable("HNHold", hold)
    if behind then setOnly(body, "HNHitBehind") else setOnly(body, "HNHit") end
    busy[rec.id] = true
end

Bump.STAGGER_MS = 2000
Bump.STEP_UNITS = 10
Bump.FAR_UNITS = 30
Bump.STAGGER_PAD_MS = 300
function Bump.staggerUnits(force)
    local f = force or 0.5
    if f < 0 then f = 0 end
    if f > 1 then f = 1 end
    return Bump.STEP_UNITS + Bump.FAR_UNITS * f
end

Bump.PUSH_EVEN = 0.5
Bump.PUSH_STEP = 0.1
Bump.PUSH_FIT_STEP = 0.05
Bump.PUSH_MIN = 0.05
function Bump.pushForce(rec, st, strength, fitness)
    local theirs = Skills.level(rec, "Strength") or 5
    local theirFit = Skills.level(rec, "Fitness") or 5
    local f = Bump.PUSH_EVEN + ((strength or 5) - theirs) * Bump.PUSH_STEP + ((fitness or 5) - theirFit) * Bump.PUSH_FIT_STEP
    if f < Bump.PUSH_MIN then f = Bump.PUSH_MIN end
    if f > 1 then f = 1 end
    return f
end
Bump.SHOVE_DOWN = 20
function Bump.shoveDownChance(rec, st, strength, fitness, moods, behind)
    moods = moods or {}
    local c = Bump.SHOVE_DOWN
        + 2 * ((strength or 5) - (Skills.level(rec, "Strength") or 5))
        + 1 * ((fitness or 5) - (Skills.level(rec, "Fitness") or 5))
        - 5 * (moods.endurance or 0) - 5 * (moods.load or 0) - 1.3 * (moods.panic or 0)
    if behind then c = c + 5 end
    if c < 0 then c = 0 end
    return c
end
function Bump.moodsOf(p)
    local m = { endurance = 0, load = 0, panic = 0 }
    pcall(function() m.endurance = p:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) end)
    pcall(function() m.load = p:getMoodles():getMoodleLevel(MoodleType.HEAVY_LOAD) end)
    pcall(function() m.panic = p:getMoodles():getMoodleLevel(MoodleType.PANIC) end)
    return m
end

Bump.PIN_TRY_MS = 2000
Bump.PIN_EVEN = 0.5
Bump.PIN_STEP = 0.1
function Bump.pinChance(rec, st, strength, fitness, yourHealth)
    local theirs = ((Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5) / 2) * Health.overall(rec) / 100
    local yours = ((strength or 5) + (fitness or 5) / 2) * (yourHealth or 100) / 100
    local c = Bump.PIN_EVEN + (theirs - yours) * Bump.PIN_STEP
    if c < 0 then c = 0 end
    if c > 1 then c = 1 end
    return c
end
function Bump.throwOff(p, body)
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local front = fx * (body:getX() - px) + fy * (body:getY() - py) >= 0
    p:setBumpedChr(body)
    p:setLastBump(getTimestampMs())
    p:setVariable("BumpDone", false)
    p:setBumpFall(false)
    p:setBumpFallType(front and "pushedFront" or "pushedBehind")
    p:setBumpType("stagger")
end
function Bump.stoodOn(p, body, rec, st, now, roll)
    local d = st.down
    if d == nil or d.phase ~= "down" then return false end
    if d.pinAt ~= nil and now - d.pinAt < Bump.PIN_TRY_MS then return false end
    d.pinAt = now
    if p:isBumped() or p:isOnFloor() then return false end
    local hp = 100
    pcall(function() hp = p:getBodyDamage():getOverallBodyHealth() end)
    local c = Bump.pinChance(rec, st, Bump.strengthOf(p), Bump.fitnessOf(p), hp)
    if c > 0 and (roll or ZombRand)(100) < c * 100 then
        HN.tryOnce("bump.throwOff", Bump.throwOff, p, body)
        HN.tryOnce("bump.rise", function() body:setReanimateTimer(0) end)
        d.pinSaid = nil
        HN.log(name(rec) .. " throws you off and gets up (" .. HN.round(c * 100) .. " in 100 a try)")
        return true
    end
    if not d.pinSaid then
        d.pinSaid = true
        if c <= 0 then HN.log(name(rec) .. " is pinned under you: too weak or too hurt to throw you off")
        else HN.log(name(rec) .. " is pinned under you, and struggles (" .. HN.round(c * 100) .. " in 100 a try)") end
    end
    return false
end

function Bump.pushChance(force)
    if force >= Bump.PUSH_EVEN then return 1 end
    return force / Bump.PUSH_EVEN
end
function Bump.strengthOf(p)
    local v = nil
    pcall(function() v = p:getPerkLevel(Perks.Strength) end)
    if type(v) ~= "number" then return 5 end
    return v
end
function Bump.fitnessOf(p)
    local v = nil
    pcall(function() v = p:getPerkLevel(Perks.Fitness) end)
    if type(v) ~= "number" then return 5 end
    return v
end
function Bump.stagger(body, rec, st, ox, oy, force, why)
    if st.down ~= nil then return false end
    if st.shoulder ~= nil and HN.now() < st.shoulder then return false end
    local dx, dy = body:getX() - ox, body:getY() - oy
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    local behind = Bump.behind(body, ox, oy)
    local units = Bump.staggerUnits(force)
    st.shoulder = HN.now() + units / 30 * 1000 + Bump.STAGGER_PAD_MS
    brace(rec, st, st.shoulder)
    if Bump.cutHook ~= nil then HN.tryOnce("bump.cut", Bump.cutHook, rec.id) end
    local held = st.flinch ~= nil and st.flinch.order or nil
    st.flinch = nil
    if held ~= nil then Walk.go(body, rec, st, held[1], held[2], held[3], held[4], held[5], held[6]) end
    st.gameBump, st.staggerSet = nil, nil
    st.staggerUnits = units
    setOnly(body, nil)
    busy[rec.id] = true
    local reels = Bump.reelHook ~= nil and HN.tryOnce("bump.reel", Bump.reelHook, body, rec, st) == true
    if not reels then HN.tryOnce("bump.stagger", function()
        body:getHitDir():set(dx / d, dy / d)
        body:setHitForce(force or 0.5)
        body:setPlayerAttackPosition(behind and "BEHIND" or "FRONT")
        body:setHitReaction("")
        body:setStaggerBack(true)
    end) end
    HN.log(name(rec) .. " " .. tostring(why))
    return true
end

function Bump.behind(body, ox, oy)
    local x, y = body:getX(), body:getY()
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    return fx * (ox - x) + fy * (oy - y) < 0
end

function Bump.side(body, ox, oy)
    local x, y = body:getX(), body:getY()
    local fx = body:getDotWithForwardDirection(x + 1, y)
    local fy = body:getDotWithForwardDirection(x, y + 1)
    local cross = fx * (oy - y) - fy * (ox - x)
    if cross > 0 then return "right" end
    return "left"
end

function Bump.justUp(st, now) return st.upAt ~= nil and now - st.upAt < Bump.UP_MS end

function Bump.runInto(body, rec, st, ox, oy, sprinting, who, roll)
    local now = HN.now()
    if st.down ~= nil or Bump.justUp(st, now) then return end
    if not sprinting and st.bumpAt ~= nil and now - st.bumpAt < Bump.REPEAT_MS then return end
    if st.bumpAt ~= nil and now - st.bumpAt < Bump.CHAIN_MS then st.bumps = (st.bumps or 0) + 1 else st.bumps = 1 end
    st.bumpAt = now
    if Bump.falls(rec, st.bumps, sprinting, roll) then
        local pace = "jogging"
        if sprinting then pace = "sprinting" end
        Bump.fall(body, rec, st, "trip", "runs into " .. who .. " " .. pace .. " and trips")
    else
        Bump.shoulder(body, rec, st, Bump.side(body, ox, oy))
        HN.log(name(rec) .. " shoulders past " .. who)
    end
end

function Bump.knockedDown(rec, roll)
    return (roll or ZombRand)(Bump.chanceN(rec, 1)) == 0
end
function Bump.hit(body, rec, st, ox, oy, who, sprinting, roll)
    if st.down ~= nil then return end
    if sprinting and Bump.knockedDown(rec, roll) then
        local how = "knockback"
        if Bump.behind(body, ox, oy) then how = "knockfront" end
        Bump.fall(body, rec, st, how, "is knocked down by " .. who, "being knocked down by " .. who)
        return
    end
    if st.shoulder ~= nil and HN.now() < st.shoulder then return end
    if st.swinging then return end
    Bump.flinch(body, rec, st, Bump.behind(body, ox, oy))
    HN.log(name(rec) .. " is shouldered by " .. who)
end

local function playerStats(p)
    local n = p:getPerkLevel(Perks.Fitness) + p:getPerkLevel(Perks.Strength)
        - 2 * p:getMoodles():getMoodleLevel(MoodleType.DRUNK)
    if p:hasTrait(CharacterTrait.CLUMSY) then n = n - 5 end
    if p:hasTrait(CharacterTrait.GRACEFUL) then n = n + 5 end
    if p:hasTrait(CharacterTrait.VERY_UNDERWEIGHT) then n = n - 8 end
    if p:hasTrait(CharacterTrait.UNDERWEIGHT) then n = n - 4 end
    if p:hasTrait(CharacterTrait.OBESE) then n = n - 8 end
    if p:hasTrait(CharacterTrait.OVERWEIGHT) then n = n - 4 end
    return n
end
function Bump.playerN(p, bumps)
    local ok, s = pcall(playerStats, p)
    if not ok or type(s) ~= "number" then s = 0 end
    local n = 10 - bumps * 3 + s
    if n > 80 then n = 80 end
    if n < 1 then n = 1 end
    return n
end

function Bump.playerRunInto(p, body, sprinting, roll)
    if p:isBumped() or p:isOnFloor() then return false end
    local k = p:getPlayerNum()
    local ps = you[k]
    if ps == nil then
        ps = { bumps = 0 }
        you[k] = ps
    end
    local now = HN.now()
    if not sprinting and ps.at ~= nil and now - ps.at < Bump.REPEAT_MS then return false end
    if ps.at ~= nil and now - ps.at < Bump.CHAIN_MS then ps.bumps = ps.bumps + 1 else ps.bumps = 1 end
    ps.at = now
    local fall = sprinting or (roll or ZombRand)(Bump.playerN(p, ps.bumps)) == 0
    p:setBumpedChr(body)
    p:setLastBump(getTimestampMs())
    if fall then
        p:setVariable("BumpDone", true)
        p:setBumpFall(true)
        p:setVariable("TripObstacleType", "zombie")
    end
    p:setBumpType(p:getBumpedType(body))
    return true
end

local SIDE = { N = "isCollidedN", S = "isCollidedS", E = "isCollidedE", W = "isCollidedW" }
function Bump.hitWall(body)
    if not body:isCollidedThisFrame() then return false end
    local state = tostring(body:getCurrentStateName())
    if string.find(state, "Climb", 1, true) ~= nil then return false end
    local m = SIDE[tostring(body:getDir())]
    return m ~= nil and body[m](body) == true
end

function Bump.zombiesNear(body, list)
    list = list or { n = 0 }
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2, k = Bump.ZNEAR_R * Bump.ZNEAR_R, 0
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= r2 then
            k = k + 1
            list[k] = zo[i]
        end
    end
    for i = k + 1, list.n do list[i] = nil end
    list.n = k
    return list
end

function Bump.giveWay(body, rec, st)
    local x, y = body:getX(), body:getY()
    local list = st.zNear
    local r2 = Bump.ZR * Bump.ZR
    for i = 1, list.n do
        local zb = list[i]
        if zb ~= nil and not zb:isDead() then
            local zx, zy = zb:getX(), zb:getY()
            local dx, dy = zx - x, zy - y
            local d2 = dx * dx + dy * dy
            if d2 < r2 then
                local d = math.sqrt(d2)
                if d < 0.01 then dx, dy, d = 1, 0, 1 end
                local nx, ny = x + dx / d * Bump.ZR, y + dy / d * Bump.ZR
                zb:setX(nx); zb:setY(ny)
                zb:setLastX(nx); zb:setLastY(ny)
                local pace = Body.paces[body]
                if pace ~= nil and pace >= 1 then
                    Bump.runInto(body, rec, st, zx, zy, pace >= 2, "a zombie")
                    if st.down ~= nil then return end
                end
            end
        end
    end
end

function Bump.carefulPace(body, rec, st, now)
    local gx, gy = rec.viaX or rec.goalX, rec.viaY or rec.goalY
    local k = st.zk
    if gx == nil or k == nil then return nil end
    local x, y = body:getX(), body:getY()
    local vx, vy = gx + 0.5 - x, gy + 0.5 - y
    local len = math.sqrt(vx * vx + vy * vy)
    if len < 0.5 then return nil end
    vx, vy = vx / len, vy / len
    local ahead, chased = false, false
    for s = 1, Flee.SPOTS do
        local t = k.t[s]
        if t ~= nil and now - t <= Flee.MEMORY_MS then
            local dx, dy = k.x[s] - x, k.y[s] - y
            local along = dx * vx + dy * vy
            local side = math.abs(dx * vy - dy * vx)
            if along < 0 and dx * dx + dy * dy <= Bump.CHASED_R * Bump.CHASED_R then chased = true end
            if along >= -0.5 and along <= math.min(Bump.AHEAD, len) and side <= Bump.PASS then ahead = true end
        end
    end
    if chased or not ahead then return nil end
    local cap = 1
    if Bump.chanceN(rec, 1) <= Bump.WALK_N then cap = 0 end
    if Bump.carefulHook ~= nil then
        local c = HN.tryOnce("bump.careful", Bump.carefulHook, rec, st, cap)
        if c ~= nil then cap = c end
    end
    return cap
end
Flee.carefulHook = Bump.carefulPace

function Bump.peoplePace(body, rec, st, now)
    local gx, gy = rec.viaX or rec.goalX, rec.viaY or rec.goalY
    if gx == nil or Bump.bodies == nil then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local vx, vy = gx + 0.5 - x, gy + 0.5 - y
    local len = math.sqrt(vx * vx + vy * vy)
    if len < 0.5 then return nil end
    vx, vy = vx / len, vy / len
    local k = st.zk
    if k ~= nil then
        for s = 1, Flee.SPOTS do
            local t = k.t[s]
            if t ~= nil and now - t <= Flee.MEMORY_MS then
                local dx, dy = k.x[s] - x, k.y[s] - y
                if dx * vx + dy * vy < 0 and dx * dx + dy * dy <= Bump.CHASED_R * Bump.CHASED_R then return nil end
            end
        end
    end
    local mine = Body.paces[body] or 0
    local far = Bump.AHEAD
    if mine >= 2 then far = far * Bump.PERSON_SPRINT end
    if far > len then far = len end
    local nearest = nil
    for oid, other in pairs(Bump.bodies) do
        if other ~= body and math.floor(other:getZ()) == z then
            local ox, oy = other:getX(), other:getY()
            local dx, dy = ox - x, oy - y
            local along = dx * vx + dy * vy
            if along > 0 and along <= far then
                local orec = Store.get(oid)
                local theirs, same = -1, false
                if orec ~= nil and orec.goalX ~= nil then
                    theirs = Body.paces[other] or 0
                    local hx, hy = (orec.viaX or orec.goalX) + 0.5 - ox, (orec.viaY or orec.goalY) + 0.5 - oy
                    local hl = math.sqrt(hx * hx + hy * hy)
                    same = hl >= 0.5 and (hx * vx + hy * vy) / hl >= Bump.SAME_WAY
                end
                local wide = Bump.PERSON_PASS
                if theirs >= 0 and not same then wide = Bump.PERSON_CROSS end
                if math.abs(dx * vy - dy * vx) <= wide and not (same and theirs >= mine) and (nearest == nil or along < nearest) then
                    nearest = along
                end
            end
        end
    end
    if nearest == nil then return nil end
    local cap = 1
    if nearest <= Bump.PERSON_NEAR then cap = 0 end
    if Bump.peopleHook ~= nil then
        local c = HN.tryOnce("bump.people", Bump.peopleHook, rec, st, cap)
        if c ~= nil then cap = c end
    end
    return cap
end
Flee.peopleHook = Bump.peoplePace

function Bump.crowdWay(body, rec, st, now)
    st.crowdX, st.crowdY, st.crowdN = 0, 0, 0
    if Bump.bodies == nil then return end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2 = Flee.CROWD_R * Flee.CROWD_R
    local sx, sy, n = 0, 0, 0
    for oid, other in pairs(Bump.bodies) do
        if other ~= body and math.floor(other:getZ()) == z then
            local ox, oy = other:getX(), other:getY()
            if HN.dist2(x, y, ox, oy) <= r2 then
                local orec, ost = Store.get(oid), Bump.states(oid)
                if orec ~= nil and ost ~= nil and ost.fleeing and ost.down == nil and orec.goalX ~= nil then
                    local hx, hy = orec.goalX + 0.5 - ox, orec.goalY + 0.5 - oy
                    local len = math.sqrt(hx * hx + hy * hy)
                    if len >= 0.5 and body:CanSee(other) == true then
                        sx, sy, n = sx + hx / len, sy + hy / len, n + 1
                    end
                end
            end
        end
    end
    if n == 0 then return end
    local share = math.min(n, Flee.CROWD_FULL) / Flee.CROWD_FULL
    st.crowdX, st.crowdY, st.crowdN = sx / n * share, sy / n * share, n
end
Flee.crowdHook = Bump.crowdWay

local function upAgain(body, rec, st)
    local d = st.down
    st.down = nil
    st.upAt = HN.now()
    setOnly(body, nil)
    if st.away ~= nil then st.away.legAt = 0 end
    brace(rec, st, st.upAt)
    local g = d ~= nil and (d.order or d.goal) or nil
    if g ~= nil then
        Walk.go(body, rec, st, g[1], g[2], g[3], g[4], g[5], "after a fall")
    end
end

local PHASE = { ZombieFallDownState = "fall", ZombieOnGroundState = "down", ZombieGetUpState = "up" }
local function gameState(body) return tostring(body:getCurrentStateName()) end
local function onFloor(body) return body:isOnFloor() end

local function advance(id, body, rec, st, now, check)
    local d = st.down
    if d ~= nil then
        if not check then return true end
        local ph = Bump.phaseHook ~= nil and HN.tryOnce("bump.phase", Bump.phaseHook, body) or PHASE[HN.tryOnce("bump.state", gameState, body) or ""]
        if ph ~= nil then
            if ph ~= d.phase or not d.seen then
                d.seen, d.phase, d.at = true, ph, now
                if ph == "down" then
                    HN.tryOnce("bump.lie", function() body:setReanimateTimer(Bump.DOWN_UNITS) end)
                    HN.log(name(rec) .. " is on the ground")
                end
            end
        elseif d.seen then
            if HN.tryOnce("bump.onFloor", onFloor, body) ~= true then
                HN.log(name(rec) .. " gets up")
                upAgain(body, rec, st)
            end
        elseif now - d.at >= Bump.FALL_WAIT_MS then
            HN.tryOnce("bump.unknock", function() body:setKnockedDown(false) end)
            HN.log(name(rec) .. " keeps their feet")
            upAgain(body, rec, st)
        end
        return true
    end
    if st.shoulder ~= nil then
        if not st.gameBump and (body:isBumped() or body:isStaggerBack() or body:hasHitReaction()) then
            st.gameBump = true
            setOnly(body, nil)
        end
        if st.gameBump and not st.staggerSet and body:isStaggerBack() and gameState(body) == "StaggerBackState" then
            st.staggerSet = true
            local units = Bump.STAGGER_UNITS
            if body:getPlayerAttackPosition() == "BEHIND" then units = Bump.STAGGER_BEHIND_UNITS end
            if st.staggerUnits ~= nil and st.staggerUnits < units then units = st.staggerUnits end
            body:setStateEventDelayTimer(units)
        end
        if now >= st.shoulder and Bump.reelingHook ~= nil and HN.tryOnce("bump.reeling", Bump.reelingHook, body, st, now) == true then
            st.shoulder = now + 100
            return true
        end
        if now >= st.shoulder then
            if st.staggerUnits ~= nil and st.away ~= nil then st.away.legAt = 0 end
            local held = st.flinch ~= nil and st.flinch.order or nil
            st.flinch = nil
            if st.away ~= nil then
                if held ~= nil then st.away.legAt = 0 end
            elseif held ~= nil then
                Walk.go(body, rec, st, held[1], held[2], held[3], held[4], held[5], held[6])
            end
            st.gameBump = nil
            st.staggerSet = nil
            st.staggerUnits = nil
            st.shoulder = nil
            setOnly(body, nil)
            return false
        end
        return true
    end
    return false
end

function Bump.onTick()
    if not Bump.on or Bump.bodies == nil then return end
    frame = frame + 1
    local now = HN.now()
    local check = HN.mod(frame, Bump.EVERY) == 0
    for id in pairs(busy) do
        local body = Bump.bodies[id]
        local rec = Store.get(id)
        if body == nil or rec == nil then
            busy[id] = nil
        elseif not advance(id, body, rec, Bump.states(id), now, check) then
            busy[id] = nil
        end
    end
    local pick = HN.mod(frame, Bump.ZNEAR_EVERY) == 0
    for id, body in pairs(Bump.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.goalX ~= nil then
            local st = Bump.states(id)
            if st ~= nil and st.down == nil then
                if pick or st.zNear == nil then st.zNear = Bump.zombiesNear(body, st.zNear) end
                if st.zNear.n > 0 then Bump.giveWay(body, rec, st) end
            end
        end
    end
    for id, body in pairs(Bump.bodies) do
        local pace = Body.paces[body]
        if pace ~= nil and pace >= 1 then
            local rec = Store.get(id)
            local st = rec ~= nil and Bump.states(id) or nil
            if st ~= nil and rec.goalX ~= nil and st.down == nil then
                local sprinting = pace >= 2
                if sprinting and not Bump.justUp(st, now) and HN.tryOnce("bump.wall", Bump.hitWall, body) == true then
                    Bump.fall(body, rec, st, "wall", "sprints into a wall and falls")
                elseif check then
                    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
                    local r2 = Bump.R * Bump.R
                    for oid, other in pairs(Bump.bodies) do
                        if oid ~= id and math.floor(other:getZ()) == z then
                            local ox, oy = other:getX(), other:getY()
                            if HN.dist2(x, y, ox, oy) < r2 then
                                local orec = Store.get(oid)
                                if orec ~= nil and not Bump.behind(body, ox, oy) then
                                    Bump.runInto(body, rec, st, ox, oy, sprinting, Store.fullName(orec))
                                    local ost = Bump.states(oid)
                                    local opace = Body.paces[other]
                                    if opace ~= nil and opace >= 1 and orec.goalX ~= nil and not Bump.behind(other, x, y) then
                                        Bump.runInto(other, orec, ost, x, y, opace >= 2, name(rec))
                                    else
                                        Bump.hit(other, orec, ost, x, y, name(rec), sprinting)
                                    end
                                end
                                break
                            end
                        end
                    end
                end
            end
        end
    end
end

Walk.flinchHook = function(body, rec, st, x, y, z, viaX, viaY, why)
    local f = st.flinch
    if f == nil then return false end
    if st.shoulder == nil or HN.now() >= st.shoulder or st.fleeing then
        st.flinch = nil
        return false
    end
    f.order = { x, y, z, viaX, viaY, why }
    return true
end

Walk.downHook = function(body, rec, st, x, y, z, viaX, viaY)
    if st.down == nil then return false end
    st.down.order = { x, y, z, viaX, viaY }
    return true
end

return Bump
