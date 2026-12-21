-- Human Nature: a survivor standing still blocks you like a wall (v0.1.119).
--
-- Joe's test: "they have no collision when not moving". Read from the 42.23 jar: the
-- game keeps characters apart with IsoMovingObject.separate(), each one moving
-- ITSELF away from the others, and IsoPlayer.isPushedByForSeparate says a local
-- player who is moving is never pushed. So when you walk into anyone, they are
-- the one who gives way. A zombie standing still is pushed aside, and so is our
-- survivor: they are zombie bodies. A walking survivor holds its line with its own
-- movement, which is why that felt solid.
--
-- Joe's call (2026-12-20): "both, depends on the npc and how they feel about you.
-- thats later. for now, just block like a wall". So: when your step would take you
-- into a standing survivor (closer than Block.R), you keep your last position on
-- the axis that took you in, so you slide along them, as along a wall. Stepping
-- away is never stopped. Block.hook (nil today) is the one place where, later, a
-- survivor who likes you steps aside instead.
--
-- "Standing" = no walk under way (rec.goalX nil); a walking survivor is left to the
-- game, as before.
--
-- Call rate: OnPlayerUpdate, once a frame per local player: it must, to feel solid.
-- Every Block.REFRESH frames (half a second) one pass over the survivor bodies
-- notes those within Block.NEAR_R tiles on your floor (2 position reads each).
-- Every other frame: plain math over that short list, usually empty; for each body
-- in it 2 position reads. At most 2 position writes on a frame you walk into one.
-- (v0.1.123) Running into one (closer than Block.TOUCH, and closing): 2 game reads,
-- and on a bump started (at most one per 1.5 s jogging) about 6 game writes.
-- Single player only for now (survivors run in single player).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Block = {}
HN.Block = Block

Block.R = 0.6          -- you are kept this far (tiles) from a standing survivor's middle
Block.R_RUN = 0.35     -- (v0.1.120) running, close enough to touch: the game's own bump runs
Block.TOUCH = 0.54     -- (v0.1.123) running in this close = a bump: the game's touch (your width 0.24 + theirs 0.3)
Block.NEAR_R = 3       -- bodies this near are checked every frame
Block.REFRESH = 30     -- frames between looks for nearby bodies
Block.on = true
Block.bodies = nil     -- id -> body (set by HN_Runtime: RT.bodies)
Block.states = nil     -- fn(id) -> walk state (set by HN_Runtime: RT.walkState)
Block.hook = nil       -- fn(rec, st, player) -> false: let them by (later: how they feel about you)

local near = {}        -- player number -> { n, ids = {}, bodies = {} }
local prev = {}        -- player number -> { x, y }
local frame = 0

function Block.reset()
    near, prev, frame = {}, {}, 0
end

-- Does this survivor block you now?
local function blocks(id, p)
    local rec = Store.get(id)
    if rec == nil or rec.goalX ~= nil then return false end
    if Block.hook ~= nil then
        local st = Block.states ~= nil and Block.states(id) or nil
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
        -- (v0.1.120) running: let them touch, so the game's own shoulder check and trip
        -- roll happen for you (HN_Bump), and the survivor you hit is shouldered too
        local sprinting = p:isSprinting() == true
        local running = sprinting or p:IsRunning() == true
        local r = Block.R
        if running then
            r = Block.R_RUN
            local hit, at = p:getBumpedChr(), p:getLastBump()
            if hit ~= nil and at ~= pv.bumpAt then
                pv.bumpAt = at
                for i = 1, list.n do
                    if list.bodies[i] == hit and HN.Bump ~= nil then
                        local id = list.ids[i]
                        local rec = Store.get(id)
                        if rec ~= nil then
                            HN.tryOnce("block.bump", HN.Bump.hit, hit, rec, Block.states(id), x, y, "you")
                        end
                    end
                end
            end
        end
        local r2 = r * r
        local t2 = Block.TOUCH * Block.TOUCH
        for i = 1, list.n do
            local body = list.bodies[i]
            if math.floor(body:getZ()) == z then
                local bx, by = body:getX(), body:getY()
                local d2 = HN.dist2(x, y, bx, by)
                -- (v0.1.123) running into them, walking or standing: the bump starts on
                -- you here (the game never starts one on a jog), and they are shouldered
                if running and d2 < t2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and HN.Bump ~= nil then
                    local id = list.ids[i]
                    local rec = Store.get(id)
                    local st = Block.states(id)
                    if rec ~= nil and (st == nil or st.down == nil)
                        and HN.tryOnce("block.youBump", HN.Bump.playerRunInto, p, body, sprinting) == true then
                        pv.bumpAt = p:getLastBump()
                        HN.tryOnce("block.bump", HN.Bump.hit, body, rec, st, x, y, "you")
                    end
                end
                -- only a step that takes you closer, into them
                if d2 < r2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and blocks(list.ids[i], p) then
                    if HN.dist2(x, pv.y, bx, by) >= r2 then
                        y = pv.y -- slide along x
                    elseif HN.dist2(pv.x, y, bx, by) >= r2 then
                        x = pv.x -- slide along y
                    else
                        x, y = pv.x, pv.y
                    end
                    p:setX(x)
                    p:setY(y)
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

Events.OnPlayerUpdate.Add(function(p) HN.tryOnce("block.update", Block.onPlayerUpdate, p) end)

return Block
