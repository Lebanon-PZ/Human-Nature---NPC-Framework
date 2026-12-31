local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Block = require "HumanNature/HN_Block"

local Way = {}
HN.Way = Way

Way.ON = true
Way.SEE, Way.WIDE = 2.4, 0.75
Way.OFF = 0.95
Way.AGAIN_MS = 700
Way.STAY_MS = 2500
Way.ALONG = 7
Way.PRESS_MS = 350
Way.PRESS_WALK_MS = 1000
Way.PRESS_MOVED = 0.5
Way.PASS_MS = 1500
Way.likes = nil
Way.count = { aside = 0, ahead = 0, through = 0 }

function Way.friendly(rec, st, key)
    if Way.likes ~= nil then
        local v = HN.tryOnce("way.likes", Way.likes, rec, st)
        if v ~= nil then return v end
    end
    if st.feud ~= nil or st.foe ~= nil or st.warn ~= nil or HN.Defend.isHostile(rec, st) then return false end
    return Party.kin(rec, key) or Bond.friend(rec, key) or Stance.toward(st, key) == "ease"
end

local function sideStep(body, px, py, dx, dy, z)
    local x, y = math.floor(body:getX()), math.floor(body:getY())
    local cell, from = getCell(), body:getCurrentSquare()
    if from == nil then return nil end
    local best, bestS = nil, nil
    for ox = -2, 2 do
        for oy = -2, 2 do
            if ox ~= 0 or oy ~= 0 then
                local cx, cy = x + ox + 0.5, y + oy + 0.5
                local rx, ry = cx - px, cy - py
                local off = math.abs(rx * dy - ry * dx)
                if off >= Way.OFF then
                    local sq = cell:getGridSquare(x + ox, y + oy, z)
                    if sq ~= nil and Body.isStandable(sq) and HN.Tend.open(from, sq) then
                        local taken = false
                        for _, b in pairs(HN.RT.bodies) do if b ~= body and HN.dist2(b:getX(), b:getY(), cx, cy) < 0.36 then taken = true break end end
                        local s = -math.sqrt(HN.dist2(body:getX(), body:getY(), cx, cy)) - (rx * dx + ry * dy < 0.3 and 1 or 0)
                        if (body:getX() - px) * dy - (body:getY() - py) * dx > 0.1 and rx * dy - ry * dx < 0 then s = s - 1.5
                        elseif (body:getX() - px) * dy - (body:getY() - py) * dx < -0.1 and rx * dy - ry * dx > 0 then s = s - 1.5 end
                        if not taken and (bestS == nil or s > bestS) then best, bestS = sq, s end
                    end
                end
            end
        end
    end
    return best
end

local function goAhead(body, dx, dy, z)
    local x, y = body:getX(), body:getY()
    local along = math.abs(dx) >= math.abs(dy)
    local sx, sy = along and (dx >= 0 and 1 or -1) or 0, along and 0 or (dy >= 0 and 1 or -1)
    local got = HN.Form.room(x, y, z, sx, sy, Way.ALONG)
    for k = 1, got do
        local cx, cy = x + sx * k, y + sy * k
        for side = -1, 1, 2 do
            if HN.Form.room(cx, cy, z, -sy * side, sx * side, 1) >= 1 then return getCell():getGridSquare(math.floor(cx - sy * side), math.floor(cy + sx * side), z) end
        end
    end
    if got >= 1 then return getCell():getGridSquare(math.floor(x + sx * got), math.floor(y + sy * got), z) end
    return nil
end

Way.sideStep, Way.goAhead = sideStep, goAhead

function Way.stepTo(body, rec, sq)
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    body:pathToLocation(sq:getX(), sq:getY(), sq:getZ())
    body:setVariable("bPathfind", true)
    body:setMoving(false)
end

function Way.make(body, rec, st, px, py, dx, dy, now)
    if st.pasideAt ~= nil and now - st.pasideAt < Way.AGAIN_MS then return nil end
    local g = st.goal
    if Goals.busy(st) or st.asleep or st.down ~= nil or st.smash ~= nil or g ~= nil and (g.useAt ~= nil or g.lying ~= nil) then return nil end
    local z = math.floor(body:getZ())
    local how, sq = "aside", sideStep(body, px, py, dx, dy, z)
    if sq == nil then how, sq = "ahead", goAhead(body, dx, dy, z) end
    if sq == nil then return nil end
    st.pasideAt = now
    Body.setStride(body, st, how == "ahead" and 1.25 or 1)
    if g ~= nil and g.goal.own ~= nil then g.px, g.tx, g.ty = nil, sq:getX(), sq:getY()
    elseif rec.goalX ~= nil then return nil end
    if how == "aside" then Way.stepTo(body, rec, sq) else Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "out of your way") end
    Way.count[how] = Way.count[how] + 1
    Party.last = { id = rec.id, w = Grudge.key(getSpecificPlayer(0)), what = "aside", at = now }
    return how
end

function Way.step(now)
    local p = getSpecificPlayer(0)
    if not Way.ON or p == nil or p:isDead() or p:getVehicle() ~= nil or p:isPlayerMoving() ~= true then return end
    local x, y, z = p:getX(), p:getY(), math.floor(p:getZ())
    local dx, dy = p:getForwardDirectionX(), p:getForwardDirectionY()
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.1 then return end
    dx, dy = dx / l, dy / l
    local key = nil
    for id, body in pairs(HN.RT.bodies) do
        local rx, ry = body:getX() - x, body:getY() - y
        local along = rx * dx + ry * dy
        if along > 0 and along <= Way.SEE and math.abs(rx * dy - ry * dx) <= Way.WIDE and math.floor(body:getZ()) == z then
            local rec, st = Store.get(id), HN.RT.walkState(id)
            key = key or Grudge.key(p)
            if rec ~= nil and Way.friendly(rec, st, key) then
                local same = rec.goalX ~= nil and body:getForwardDirectionX() * dx + body:getForwardDirectionY() * dy > 0.7 and along > 0.9 and st.held == nil
                if not same then Way.make(body, rec, st, x, y, dx, dy, now) end
            end
        end
    end
end

Block.hook = function(rec, st, p)
    if not Way.ON or st == nil then return true end
    local now = HN.now()
    if st.passTill ~= nil and now < st.passTill then return false end
    local q = st.press
    local x, y = p:getX(), p:getY()
    if q == nil or now - q.at > 400 or HN.dist2(x, y, q.x, q.y) > Way.PRESS_MOVED * Way.PRESS_MOVED then st.press = { since = now, at = now, x = x, y = y } return true end
    q.at = now
    if now - q.since < Way.PRESS_MS then return true end
    if not (rec.goalX ~= nil and now - q.since >= Way.PRESS_WALK_MS) and not Way.friendly(rec, st, Grudge.key(p)) then return true end
    st.press, st.passTill = nil, now + Way.PASS_MS
    Way.count.through = Way.count.through + 1
    return false
end

function Way.reset() Way.count.aside, Way.count.ahead, Way.count.through = 0, 0, 0 end

return Way
