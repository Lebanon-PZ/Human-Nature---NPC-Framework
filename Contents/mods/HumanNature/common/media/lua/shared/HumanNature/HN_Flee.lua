-- Human Nature: running from zombies (Bootstrap 2).
--
-- An NPC with a body that has a zombie within 6 tiles on its floor walks to a free
-- spot about 12 tiles the other way. Once nothing has come within 10 tiles for 10 s,
-- it goes back to what it was walking to before, if anything.
--
-- How it works:
--  * One shared zombie scan per watchdog pass (~1/s), not one per NPC (plan rule: one
--    shared NPC/zombie list). It copies positions into reused arrays; each NPC then
--    checks those numbers in plain Lua. Skipped: dead, fake-dead and useless zombies
--    (our bodies, test bodies and other NPC mods' bodies are all useless).
--  * Speed: a fleeing body runs. Body.setRunning switches on our run animation
--    (HN_HumanRun.xml, the player's run); the animation's root motion sets the speed.
--    It switches back to walking once the NPC feels safe.
--  * Vanilla zombies don't chase zombie bodies, so for now fleeing is the NPC's own
--    caution, not an escape from a real chase ("zombies notice and bite" comes later).
--
-- Call rate: scan + checks once per watchdog pass (~1/s), and only while at least one
-- NPC has a body. Cost: one pass over the loaded zombie list (about 5 engine calls per
-- zombie) plus zombies x bodies distance checks in Lua. New walk orders at most once
-- every 4 s per NPC.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"

local Flee = {}
HN.Flee = Flee

Flee.RADIUS = 6           -- a zombie this close (tiles, same floor) is a threat
Flee.DIST = 12            -- flee this far
Flee.CALM_RADIUS = 10     -- nothing within this many tiles ...
Flee.CALM_MS = 10000      -- ... for this long = calm again
Flee.REPLAN_MS = 4000     -- new flee spot at most this often

-- Reused arrays: zombie positions from the last scan.
local zx, zy, zz = {}, {}, {}
local zn = 0
Flee.count = function() return zn end

-- How many threat zombies from the last scan are within r tiles of (x, y) on floor z.
-- Reads the shared scan arrays only (no world scan). Used by the window smash weight.
function Flee.countNear(x, y, z, r)
    local r2, n = r * r, 0
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            if dx * dx + dy * dy <= r2 then n = n + 1 end
        end
    end
    return n
end

-- Our bodies and test bodies are useless, so the useless check skips them too.
function Flee.scan()
    zn = 0
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and not z:isDead() and not z:isUseless() and not z:isFakeDead() then
            zn = zn + 1
            zx[zn] = z:getX()
            zy[zn] = z:getY()
            zz[zn] = math.floor(z:getZ())
        end
    end
end

-- Nearest threat distance (squared) and the summed "away" direction from threats
-- within radius, for a point. Pure Lua over the scan arrays.
local function threats(x, y, z, radius)
    local r2 = radius * radius
    local n, ax, ay, best = 0, 0, 0, nil
    for i = 1, zn do
        if zz[i] == z then
            local dx, dy = x - zx[i], y - zy[i]
            local d2 = dx * dx + dy * dy
            if d2 <= r2 then
                n = n + 1
                if best == nil or d2 < best then best = d2 end
                local d = math.sqrt(d2)
                if d < 0.1 then d = 0.1 end
                ax = ax + dx / d
                ay = ay + dy / d
            end
        end
    end
    return n, ax, ay, best
end

local function fleeSpot(x, y, z, ax, ay)
    local len = math.sqrt(ax * ax + ay * ay)
    if len < 0.01 then
        ax, ay, len = 1, 0, 1 -- zombies all round: pick a side
    end
    for _, dist in ipairs({ Flee.DIST, Flee.DIST * 0.6 }) do
        local tx = math.floor(x + ax / len * dist)
        local ty = math.floor(y + ay / len * dist)
        local sq = Body.findFreeSquare(tx, ty, z, 0, 3)
        if sq ~= nil then return sq:getX(), sq:getY() end
    end
    return nil
end

-- Once per watchdog pass for each NPC with a body.
function Flee.update(body, rec, st, now)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local n, ax, ay = threats(x, y, z, Flee.RADIUS)
    if n > 0 then
        st.calmSince = nil
        if st.fleeing and now - (st.fleeAt or 0) < Flee.REPLAN_MS and rec.goalX ~= nil then return end
        local fx, fy = fleeSpot(x, y, z, ax, ay)
        if fx == nil then return end
        if not st.fleeing then
            -- remember what it was doing (memory only)
            st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ
            HN.log(Store.fullName(rec) .. " runs from " .. n .. " zombie(s) toward " .. fx .. "," .. fy)
        end
        st.fleeing = true
        st.fleeAt = now
        HN.tryOnce("flee.run", Body.setRunning, body, true)
        Walk.go(body, rec, st, fx, fy, z, nil, nil, "flee")
        return
    end
    if not st.fleeing then return end
    local near = threats(x, y, z, Flee.CALM_RADIUS)
    if near > 0 then
        st.calmSince = nil
        return
    end
    if st.calmSince == nil then st.calmSince = now return end
    if now - st.calmSince < Flee.CALM_MS then return end
    st.fleeing = false
    st.calmSince = nil
    HN.tryOnce("flee.run", Body.setRunning, body, false)
    if st.prevGoalX ~= nil then
        HN.log(Store.fullName(rec) .. " feels safe and goes back to " .. st.prevGoalX .. "," .. st.prevGoalY)
        Walk.go(body, rec, st, st.prevGoalX, st.prevGoalY, st.prevGoalZ, nil, nil, "back after fleeing")
    else
        HN.log(Store.fullName(rec) .. " feels safe")
    end
    st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
end

return Flee
