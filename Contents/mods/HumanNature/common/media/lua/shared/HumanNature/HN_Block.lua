local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Block = {}
HN.Block = Block

Block.R = 0.6
Block.TOUCH = 0.54
Block.NEAR_R = 3
Block.REFRESH = 15
Block.on = true
Block.bodies = nil
Block.states = nil
Block.hook = nil

Block.held = 0

local near = {}
local prev = {}
local frame = 0

function Block.reset()
    near, prev, frame = {}, {}, 0
end

local function blocks(id, p)
    local rec = Store.get(id)
    if rec == nil then return false end
    local st = Block.states ~= nil and Block.states(id) or nil
    if st ~= nil and (st.down ~= nil or st.climbing ~= nil) then return false end
    if Block.hook ~= nil then
        if HN.tryOnce("block.hook", Block.hook, rec, st, p) == false then return false end
    end
    return true
end

local function refresh(n, x, y, z)
    local list = near[n]
    if list == nil then
        list = { n = 0, ids = {}, bodies = {} }
        near[n] = list
    end
    local k = 0
    local r2 = Block.NEAR_R * Block.NEAR_R
    for id, body in pairs(Block.bodies or {}) do
        if math.floor(body:getZ()) == z and HN.dist2(x, y, body:getX(), body:getY()) <= r2 then
            k = k + 1
            list.ids[k], list.bodies[k] = id, body
        end
    end
    for i = k + 1, list.n do list.ids[i], list.bodies[i] = nil, nil end
    list.n = k
end

function Block.onPlayerUpdate(p)
    if not Block.on or p == nil or Block.bodies == nil then return end
    if p:getVehicle() ~= nil then return end
    local n = p:getPlayerNum()
    local x, y, z = p:getX(), p:getY(), math.floor(p:getZ())
    frame = frame + 1
    if near[n] == nil or HN.mod(frame, Block.REFRESH) == 0 then refresh(n, x, y, z) end
    local pv = prev[n]
    local list = near[n]
    if pv ~= nil and pv.z == z and list.n > 0 then
        local sprinting = p:isSprinting() == true
        local running = sprinting or p:IsRunning() == true
        local pass = running or p:isBumped() == true
        if running then
            local hit, at = p:getBumpedChr(), p:getLastBump()
            if hit ~= nil and at ~= pv.bumpAt then
                pv.bumpAt = at
                for i = 1, list.n do
                    if list.bodies[i] == hit and HN.Bump ~= nil then
                        local id = list.ids[i]
                        local rec = Store.get(id)
                        if rec ~= nil then
                            HN.tryOnce("block.bump", HN.Bump.hit, hit, rec, Block.states(id), x, y, "you", sprinting)
                        end
                    end
                end
            end
        end
        local r2 = Block.R * Block.R
        local t2 = Block.TOUCH * Block.TOUCH
        for i = 1, list.n do
            local body = list.bodies[i]
            if math.floor(body:getZ()) == z then
                local bx, by = body:getX(), body:getY()
                local d2 = HN.dist2(x, y, bx, by)
                if running and d2 < t2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and HN.Bump ~= nil then
                    local id = list.ids[i]
                    local rec = Store.get(id)
                    local st = Block.states(id)
                    local fighting = st ~= nil and (st.foe ~= nil or st.away ~= nil)
                    if rec ~= nil and (st == nil or st.down == nil) and (sprinting or not fighting)
                        and HN.tryOnce("block.youBump", HN.Bump.playerRunInto, p, body, sprinting) == true then
                        pv.bumpAt = p:getLastBump()
                        HN.tryOnce("block.bump", HN.Bump.hit, body, rec, st, x, y, "you", sprinting)
                    end
                end
                if d2 < 0.36 and HN.mod(frame, Block.REFRESH) == 0 then
                    local dst = Block.states ~= nil and Block.states(list.ids[i]) or nil
                    if dst ~= nil and dst.down ~= nil then
                        HN.tryOnce("block.check", Block.downCheck, p, body, list.ids[i], dst, x, y, bx, by)
                        local prec = Store.get(list.ids[i])
                        if prec ~= nil and HN.Bump ~= nil then HN.tryOnce("block.pin", HN.Bump.stoodOn, p, body, prec, dst, HN.now()) end
                    end
                end
                if not pass and d2 < r2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and blocks(list.ids[i], p) then
                    local keep = math.min(r2, HN.dist2(pv.x, pv.y, bx, by))
                    if HN.dist2(x, pv.y, bx, by) >= keep then
                        y = pv.y
                    elseif HN.dist2(pv.x, y, bx, by) >= keep then
                        x = pv.x
                    else
                        x, y = pv.x, pv.y
                    end
                    p:setX(x)
                    p:setY(y)
                    local brec = Store.get(list.ids[i])
                    if brec ~= nil and brec.goalX ~= nil then Block.held = Block.held + 1 end
                end
            end
        end
    end
    if pv == nil then
        pv = {}
        prev[n] = pv
    end
    pv.x, pv.y, pv.z = x, y, z
end

local lastSeen = {}
function Block.downCheck(p, body, id, st, x, y, bx, by)
    local was = lastSeen[id]
    local moved, pmoved = "", ""
    if was ~= nil then
        moved = ", they moved " .. HN.round(math.sqrt(HN.dist2(bx, by, was[1], was[2])) * 100) / 100
        pmoved = ", you moved " .. HN.round(math.sqrt(HN.dist2(x, y, was[3], was[4])) * 100) / 100
    end
    lastSeen[id] = { bx, by, x, y }
    HN.log("check: standing on " .. Store.fullName(Store.get(id) or { id = id }) .. " (" .. st.down.phase .. "): on the floor "
        .. tostring(body:isOnFloor()) .. ", state " .. tostring(body:getCurrentStateName()) .. ", solid " .. tostring(body:isSolid()) .. moved .. pmoved)
end

Events.OnPlayerUpdate.Add(function(p) HN.tryOnce("block.update", Block.onPlayerUpdate, p) end)

return Block
