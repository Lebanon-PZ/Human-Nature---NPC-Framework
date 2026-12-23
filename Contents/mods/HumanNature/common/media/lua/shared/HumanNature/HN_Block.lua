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
-- (v0.1.124) Joe's test of v0.1.123: "animation plays but hes still a wall. normally
-- you still slip past and then fall, like a shoulder check". As with a zombie: the
-- game never pushes a moving player, the one run into moves itself aside. So while
-- you run, or a bump is under way on you, there is no wall: you carry on through and
-- the game moves the survivor aside, and the bump (HN_Bump) decides a shoulder check
-- or a fall. (v0.1.120 held a runner at 0.35 tiles, and once the bump began you were
-- no longer "running", so the full wall came back: that was the wall Joe felt.)
-- Walking into a standing survivor: still a wall. 1 more game read a frame while a
-- survivor is near and you walk (isBumped).
-- Single player only for now (survivors run in single player).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Block = {}
HN.Block = Block

Block.R = 0.6          -- you are kept this far (tiles) from a standing survivor's middle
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
    -- (v0.1.134) down on the floor: you can step over them; up again: a wall again.
    -- (v0.1.136, Joe: "i still cant walk on top of them when they are down", jitter)
    -- not a wall until they are fully up. (v0.1.137) Down is the game's own knock-down
    -- now (HN_Bump): in its fall-down, on-the-ground and get-up states the game pushes
    -- no one off the body, so ours must not either.
    local st = Block.states ~= nil and Block.states(id) or nil
    if st ~= nil and st.down ~= nil then return false end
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
        -- (v0.1.120) running: the game's own shoulder check and trip roll for you
        -- (HN_Bump), and the survivor you hit is shouldered too. (v0.1.124) Running, or
        -- in a bump: no wall at all, you slip past them (see the header)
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
                -- (v0.1.123) running into them, walking or standing: the bump starts on
                -- you here (the game never starts one on a jog), and they are shouldered
                if running and d2 < t2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and HN.Bump ~= nil then
                    local id = list.ids[i]
                    local rec = Store.get(id)
                    local st = Block.states(id)
                    if rec ~= nil and (st == nil or st.down == nil)
                        and HN.tryOnce("block.youBump", HN.Bump.playerRunInto, p, body, sprinting) == true then
                        pv.bumpAt = p:getLastBump()
                        HN.tryOnce("block.bump", HN.Bump.hit, body, rec, st, x, y, "you", sprinting)
                    end
                end
                -- (v0.1.136, a check for Joe's jitter: remove once found) standing on a
                -- survivor who is down: once every Block.REFRESH frames, a console line
                -- with what the game says about them, and how far each of you moved.
                if d2 < 0.36 and HN.mod(frame, Block.REFRESH) == 0 then
                    local dst = Block.states ~= nil and Block.states(list.ids[i]) or nil
                    if dst ~= nil and dst.down ~= nil then
                        HN.tryOnce("block.check", Block.downCheck, p, body, list.ids[i], dst, x, y, bx, by)
                        -- (v0.2.62, stage H7) pinned: can they throw you off? (HN_Bump)
                        local prec = Store.get(list.ids[i])
                        if prec ~= nil and HN.Bump ~= nil then HN.tryOnce("block.pin", HN.Bump.stoodOn, p, body, prec, dst, HN.now()) end
                    end
                end
                -- only a step that takes you closer, into them
                if not pass and d2 < r2 and d2 < HN.dist2(pv.x, pv.y, bx, by) and blocks(list.ids[i], p) then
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

-- (v0.1.136) see the check above. Call rate: twice a second at most, only while you
-- stand on someone who is down.
local lastSeen = {}
function Block.downCheck(p, body, id, st, x, y, bx, by)
    local was = lastSeen[id]
    local moved, pmoved = "", ""
    if was ~= nil then
        -- (no "%.2f": Kahlua's string.format has no precision; hundredths by hand)
        moved = ", they moved " .. HN.round(math.sqrt(HN.dist2(bx, by, was[1], was[2])) * 100) / 100
        pmoved = ", you moved " .. HN.round(math.sqrt(HN.dist2(x, y, was[3], was[4])) * 100) / 100
    end
    lastSeen[id] = { bx, by, x, y }
    HN.log("check: standing on " .. Store.fullName(Store.get(id) or { id = id }) .. " (" .. st.down.phase .. "): on the floor "
        .. tostring(body:isOnFloor()) .. ", state " .. tostring(body:getCurrentStateName()) .. ", solid " .. tostring(body:isSolid()) .. moved .. pmoved)
end

Events.OnPlayerUpdate.Add(function(p) HN.tryOnce("block.update", Block.onPlayerUpdate, p) end)

return Block
