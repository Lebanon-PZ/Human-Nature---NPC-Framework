local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Health = require "HumanNature/HN_Health"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Goals = require "HumanNature/HN_Goals"

local Vault = {}
HN.Vault = Vault

Vault.ON = true
Vault.VAR, Vault.PLAYED = "HNVault", "HNVaultPlayed"
Vault.REACH = 4
Vault.FAR = 14
Vault.START_MS, Vault.OVER_MS, Vault.FAIL_MS = 750, 1800, 1300
Vault.CROSS = { 0.18, 0.55 }
Vault.EDGE = 0.32
Vault.AGAIN_MS = 1500
Vault.TO_MS = 8000
Vault.may = nil
Vault.active = {}
Vault.last = nil
local n = 0
local WAYS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function Vault.fence(cell, x, y, z, dx, dy)
    local a, b = cell:getGridSquare(x, y, z), cell:getGridSquare(x + dx, y + dy, z)
    if a == nil or b == nil then return false end
    local on, north = (dx > 0 or dy > 0) and b or a, dy ~= 0
    if not on:has(north and IsoFlagType.TallHoppableN or IsoFlagType.TallHoppableW) then return false end
    if on:has(IsoFlagType.CantClimb) or a:getDoorTo(b) ~= nil or a:getWindowTo(b) ~= nil then return false end
    if a:getRoom() ~= nil or b:getRoom() ~= nil or a:getBuilding() ~= nil or b:getBuilding() ~= nil then return false end
    return b:isFree(false) and (z == 0 or b:TreatAsSolidFloor()) and not b:isWaterSquare()
end

function Vault.ahead(cell, x, y, z, dx, dy, r)
    for i = 0, r do
        local px, py = x + dx * i, y + dy * i
        if i > 0 then
            local p, q = cell:getGridSquare(px - dx, py - dy, z), cell:getGridSquare(px, py, z)
            if q == nil or not q:isFree(false) or p:isBlockedTo(q) then return nil end
        end
        if Vault.fence(cell, px, py, z, dx, dy) then return px, py, i end
    end
    return nil
end

function Vault.failChance(rec, st)
    local v = 0.42 - 0.03 * ((Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5)) + 0.12 * Carry.level(rec) + 0.05 * (st.breathLv or 0)
    if Traits.has(rec, "base:gymnast") then v = v - 0.1 end
    if Traits.has(rec, "base:obese") then v = v + 0.15 elseif Traits.has(rec, "base:overweight") then v = v + 0.07 end
    return math.max(0.02, math.min(0.85, v))
end
function Vault.can(body, rec, st)
    if not Vault.ON or st.vault ~= nil or st.down ~= nil or st.asleep or st.swinging or st.smash ~= nil or st.climbing ~= nil or rec.ride ~= nil or st.talk ~= nil then return false end
    if st.vaultAt ~= nil and HN.now() < st.vaultAt then return false end
    if Carry.level(rec) >= 3 or (st.breathLv or 0) >= 4 or math.floor(body:getZ()) ~= 0 then return false end
    if Health.overall(rec) < 25 then return false end
    return Vault.may == nil or HN.tryOnce("vault.may", Vault.may, body, rec, st) ~= false
end

local function var(body, v) HN.tryOnce("vault.var", function() body:setVariable(Vault.VAR, v) end) end
local function put(body, x, y)
    body:setX(x) body:setY(y)
    body:setLastX(x) body:setLastY(y)
end

function Vault.begin(body, rec, st, dx, dy, why)
    if not Vault.can(body, rec, st) then return false end
    local x, y = math.floor(body:getX()), math.floor(body:getY())
    if not Vault.fence(getCell(), x, y, 0, dx, dy) then return false end
    local v = { phase = "start", at = HN.now(), x = x, y = y, dx = dx, dy = dy, sx = body:getX(), sy = body:getY(), body = body, why = why }
    if rec.goalX ~= nil and not st.fleeing then v.goal = { rec.goalX, rec.goalY, rec.goalZ } end
    v.slips = HN.Dice.next01(rec, "vault") < Vault.failChance(rec, st)
    Walk.halt(body, rec)
    HN.tryOnce("vault.stop", function() body:setMoving(false) end)
    st.vaultTo, st.vault = nil, v
    Vault.active[rec.id] = st
    n = n + 1
    body:faceLocationF(x + 0.5 + dx * 2, y + 0.5 + dy * 2)
    HN.tryOnce("vault.played", function() body:setVariable(Vault.PLAYED, "") end)
    var(body, "start")
    HN.tryOnce("vault.sound", function() body:getEmitter():playSound("ClimbOverFenceHighStart") end)
    HN.log(Store.fullName(rec) .. " climbs the tall fence at " .. (x + dx) .. "," .. (y + dy) .. " (" .. tostring(why) .. ")")
    return true
end

local function finish(id, st, what)
    local v = st.vault
    st.vault = nil
    if Vault.active[id] ~= nil then Vault.active[id] = nil n = n - 1 end
    if v == nil then return end
    Vault.last = { id = id, what = what, x = v.x, y = v.y }
    if v.body:getCurrentSquare() ~= nil then var(v.body, "") end
    local rec = Store.get(id)
    if rec == nil or HN.RT.bodies[id] ~= v.body then return end
    st.vaultAt = HN.now() + (what == "over" and 0 or Vault.AGAIN_MS)
    if st.fleeing then st.fleeAt, st.fleePAt, st.fleeBlock, st.fleeTight = 0, nil, nil, nil
    elseif v.goal ~= nil and st.down == nil and rec.goalX == nil then Walk.go(v.body, rec, st, v.goal[1], v.goal[2], v.goal[3], nil, nil, "on over the fence") end
end
Vault.finish = finish

local function move(id, st, now)
    local v = st.vault
    local body = v.body
    if body:getCurrentSquare() == nil or HN.RT.bodies[id] ~= body or body:isDead() then return finish(id, st, "gone") end
    if st.down ~= nil then return finish(id, st, "down") end
    local ex, ey = v.x + 0.5 + v.dx * Vault.EDGE, v.y + 0.5 + v.dy * Vault.EDGE
    local t = now - v.at
    if v.phase == "start" then
        local k = math.min(1, t / (Vault.START_MS * 0.5))
        put(body, v.sx + (ex - v.sx) * k, v.sy + (ey - v.sy) * k)
        if t >= Vault.START_MS then
            v.phase, v.at = v.slips and "fail" or "over", now
            var(body, v.phase)
            HN.tryOnce("vault.sound", function()
                body:getEmitter():playSound(v.slips and "ClimbOverFenceHighFail" or "ClimbOverFenceHighSuccess")
                if not v.slips then HN.Voice.say(body, Store.get(id), "JumpHigh") end
            end)
        end
    elseif v.phase == "fail" then
        put(body, ex, ey)
        if t >= Vault.FAIL_MS then
            HN.log(Store.fullName(Store.get(id)) .. " slips off the fence")
            finish(id, st, "slipped")
        end
    else
        local a, b = Vault.CROSS[1] * Vault.OVER_MS, Vault.CROSS[2] * Vault.OVER_MS
        local k = math.max(0, math.min(1, (t - a) / (b - a)))
        local fx, fy = v.x + v.dx + 0.5, v.y + v.dy + 0.5
        put(body, ex + (fx - ex) * k, ey + (fy - ey) * k)
        if t >= Vault.OVER_MS * 0.6 and body:getVariableString(Vault.PLAYED) == "down" or t >= Vault.OVER_MS * 1.5 then finish(id, st, "over") end
    end
end

function Vault.tick()
    if n <= 0 then return end
    local now = HN.now()
    for id, st in pairs(Vault.active) do
        if st.vault == nil then Vault.active[id] = nil n = n - 1 return end
        local was = n
        move(id, st, now)
        if n ~= was then return end
    end
end
local tick = Fight.onTick
Fight.onTick = function()
    if n > 0 then HN.tryOnce("vault.tick", Vault.tick) end
    return tick()
end

local function to(body, rec, st, x, y, dx, dy, far, why)
    if far == 0 then return Vault.begin(body, rec, st, dx, dy, why) end
    local v = { x = x, y = y, dx = dx, dy = dy, till = HN.now() + Vault.TO_MS, why = why }
    if not st.fleeing and rec.goalX ~= nil then v.goal = { rec.goalX, rec.goalY, rec.goalZ } end
    Walk.go(body, rec, st, x, y, 0, nil, nil, "to a fence to climb")
    st.vaultTo = v
    return true
end

function Vault.away(body, rec, st, now)
    if not Vault.can(body, rec, st) then return false end
    if st.vaultTo ~= nil then return now < st.vaultTo.till end
    local cell, x, y = getCell(), math.floor(body:getX()), math.floor(body:getY())
    local zn, zx, zy, zz = Flee.zombies()
    local best, bv = nil, nil
    for _, w in ipairs(WAYS) do
        local fx, fy, far = Vault.ahead(cell, x, y, 0, w[1], w[2], Vault.REACH)
        if fx ~= nil then
            local lx, ly, land, way = fx + w[1] * 2 + 0.5, fy + w[2] * 2 + 0.5, 12, 6
            for i = 1, zn or 0 do
                if zz[i] == 0 and Flee.knows(st, now, zx[i], zy[i], HN.dist2(x, y, zx[i], zy[i]), Flee.MEMORY_MS) then
                    land = math.min(land, math.sqrt(HN.dist2(lx, ly, zx[i], zy[i])))
                    way = math.min(way, math.sqrt(HN.dist2(fx + 0.5, fy + 0.5, zx[i], zy[i])))
                end
            end
            local s = land + way * 1.5 - far
            if way > 1.5 and (bv == nil or s > bv) then best, bv = { fx, fy, w[1], w[2], far }, s end
        end
    end
    if best == nil then return false end
    return to(body, rec, st, best[1], best[2], best[3], best[4], best[5], "getting away")
end
Flee.overHook = Vault.away

function Vault.onWay(body, rec, st)
    if st.fleeing or rec.goalX == nil or rec.goalZ ~= 0 or not Vault.can(body, rec, st) then return false end
    local dx, dy = rec.goalX + 0.5 - body:getX(), rec.goalY + 0.5 - body:getY()
    local cell, x, y = getCell(), math.floor(body:getX()), math.floor(body:getY())
    local a = { dx > 0 and 1 or -1, 0, math.abs(dx) }
    local b = { 0, dy > 0 and 1 or -1, math.abs(dy) }
    if b[3] > a[3] then a, b = b, a end
    for _, w in ipairs({ a, b }) do
        if w[3] >= 0.6 then
            local fx, fy, far = Vault.ahead(cell, x, y, 0, w[1], w[2], math.min(Vault.FAR, math.floor(w[3])))
            if fx ~= nil then return to(body, rec, st, fx, fy, w[1], w[2], far, "it is in the way") end
        end
    end
    return false
end
Walk.overHook = Vault.onWay

local step = Walk.step
Walk.step = function(body, rec, st)
    if st.vault ~= nil then return "climbing" end
    local v = st.vaultTo
    if v ~= nil then
        local there = HN.dist2(body:getX(), body:getY(), v.x + 0.5, v.y + 0.5) <= 0.3 and math.floor(body:getX()) == v.x and math.floor(body:getY()) == v.y
        if there or HN.now() > v.till or rec.goalX ~= v.x or rec.goalY ~= v.y then
            st.vaultTo = nil
            if there and Vault.begin(body, rec, st, v.dx, v.dy, v.why) then
                st.vault.goal = v.goal
                return "climbing"
            end
        end
    end
    return step(body, rec, st)
end
local progress = Walk.progress
Walk.progress = function(body, rec, st)
    if st.vault ~= nil then st.still, st.bestAt = 0, HN.now() return end
    return progress(body, rec, st)
end
local update, react = Flee.update, Fight.react
Flee.update = function(body, rec, st, now) if st.vault ~= nil then return end return update(body, rec, st, now) end
Fight.react = function(body, rec, st, now) if st.vault ~= nil then return false end return react(body, rec, st, now) end
local go = Walk.go
Walk.go = function(body, rec, st, x, y, z, ...)
    if st.vault ~= nil then st.vault.goal = { x, y, z } return end
    st.vaultTo = nil
    return go(body, rec, st, x, y, z, ...)
end
local busy = Goals.busy
Goals.busy = function(st) return st.vault ~= nil or busy(st) end
local leave = Goals.leaveBody
Goals.leaveBody = function(rec, st, had)
    if st ~= nil and st.vault ~= nil then finish(rec.id, st, "gone") end
    if st ~= nil then st.vaultTo = nil end
    return leave(rec, st, had)
end
function Vault.reset() Vault.active, n = {}, 0 end
Events.OnGameStart.Add(Vault.reset)

return Vault
