-- Human Nature: perception (perception-plan.md). Stage 1: a survivor notices the
-- player and turns to look.
--
-- A survivor sees a player when, checked cheapest first:
--   1. the player is within 20 tiles                          (plain Lua math)
--   2. on the same floor, or one up or down                   (plain Lua math)
--   3. in the front half of where the body faces, or within 3 tiles on any side
--      (getDotWithForwardDirection: 1 engine call)
--   4. the player is not invisible (debug) and nothing blocks the line
--      (isInvisible + CanSee: 2 engine calls; CanSee walks the line square by square)
-- The first "no" stops the check, so the dear call runs last and rarely.
--
-- Read from the 42.23 jar:
--  * IsoGameCharacter.CanSee(obj) is LosUtil.lineClear between the two squares and
--    "not Blocked". No facing, no light, no distance: we add those here.
--  * getDotWithForwardDirection(x, y) uses the look vector, which is the angle the
--    model is drawn at. So "in front" matches what the player sees on screen.
--  * faceLocationF(x, y) sets the forward direction. It does nothing during a climb,
--    and prints a warning when asked to face the body's own spot (so we skip a
--    player closer than half a tile). ZombieIdleState never changes the direction,
--    so a standing body keeps looking where we turned it.
--
-- Call rate: Sense.update is called from the watchdog (~1/s at 60 FPS, ~1 per 2 s at
-- 30 FPS) for each survivor with a body, and returns after one number compare unless
-- that survivor's own timer is due:
--   * no player within 20 tiles: every 2 s, plain math only
--   * player in range, not seen: every watchdog pass within 12 tiles, every 2 s beyond
--   * player seen: every 2 s ("still there?")
-- Why: a player walks about 1 tile a second, so sight can't change faster than that.
-- Survivors take turns (half start one pass later), so the 2 s checks of many
-- survivors don't land in the same pass. It allocates nothing; a log line is built
-- only on a change (noticed, lost sight). Lost sight waits 5 s unseen, so the log
-- can't flicker when a player steps behind a doorframe and back.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Sense = {}
HN.Sense = Sense

Sense.RANGE = 20          -- tiles a survivor can see
Sense.NEAR = 3            -- this close, noticed from any side (footsteps)
Sense.CONE_DOT = 0        -- 0 = front half; 0.5 would be a 120 degree cone
Sense.FAR = 12            -- beyond this, an unseen player is checked less often
Sense.NEAR_MS = 1000      -- unseen player within FAR tiles
Sense.FAR_MS = 2000       -- unseen player beyond FAR tiles, or nobody in range
Sense.SEEN_MS = 2000      -- seen player: "still there?"
Sense.FORGET_MS = 5000    -- unseen this long = lost sight
Sense.TURN_MOVE = 0.5     -- turn again only when the player moved this many tiles
local SLACK = 100         -- ms; so "every 2 s" lands on every 2nd watchdog pass

local turn = 0            -- hands out odd and even starts (staggering)
local toldInvisible = false -- the "you are invisible" note is given once a session

-- Runs only on a change. Console line always; text over the player in debug mode, so
-- a test doesn't need the console open.
local function note(playerObj, text)
    HN.log(text)
    if HN.debug and playerObj ~= nil and HaloTextHelper ~= nil then
        HN.tryOnce("sense.halo", function() HaloTextHelper.addText(playerObj, text) end)
    end
end

-- A new body starts fresh: it has not seen anyone yet.
function Sense.reset(st)
    st.senseAt = nil
    st.seesPlayer = false
    st.seenAt = nil
    st.lookX, st.lookY = nil, nil
end

-- P: the local players as read by the watchdog this pass
-- { n = count, x = {}, y = {}, z = {}, obj = {} } (reused arrays, never rebuilt).
function Sense.update(body, rec, st, now, P)
    if st.senseAt == nil then
        turn = turn + 1
        if turn % 2 == 1 then
            st.senseAt = now + Sense.NEAR_MS - SLACK
            return
        end
    elseif now < st.senseAt then
        return
    end

    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local range2, near2 = Sense.RANGE * Sense.RANGE, Sense.NEAR * Sense.NEAR
    local seen, seenD2, closestD2 = nil, nil, nil
    for i = 1, P.n do
        local dz = math.floor(P.z[i]) - bz
        if dz >= -1 and dz <= 1 then
            local d2 = HN.dist2(bx, by, P.x[i], P.y[i])
            if d2 <= range2 then
                if closestD2 == nil or d2 < closestD2 then closestD2 = d2 end
                if (seenD2 == nil or d2 < seenD2)
                        and (d2 <= near2 or body:getDotWithForwardDirection(P.x[i], P.y[i]) >= Sense.CONE_DOT)
                        and body:CanSee(P.obj[i]) then
                    if not P.obj[i]:isInvisible() then
                        seen, seenD2 = i, d2
                    elseif not toldInvisible then
                        -- v0.1.16: say why nothing happens instead of staying silent
                        toldInvisible = true
                        note(P.obj[i], Store.fullName(rec) .. " would notice you, but you are invisible " ..
                            "(debug cheat). Turn Invisible off to be seen")
                    end
                end
            end
        end
    end

    if seen ~= nil then
        st.seenAt = now
        st.senseAt = now + Sense.SEEN_MS - SLACK
        local standing = rec.goalX == nil and not st.fleeing
        local turned = false
        if not standing then
            st.lookX, st.lookY = nil, nil -- look again once it stops
        elseif seenD2 > 0.25 then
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
            elseif not turned then how = "" end
            note(P.obj[seen], Store.fullName(rec) .. " notices you, " .. HN.round(math.sqrt(seenD2)) ..
                " tiles away" .. how)
        end
        return
    end

    if st.seesPlayer and now - (st.seenAt or 0) >= Sense.FORGET_MS then
        st.seesPlayer = false
        st.lookX, st.lookY = nil, nil
        note(P.obj[1], Store.fullName(rec) .. " loses sight of you")
    end
    if st.seesPlayer then
        st.senseAt = now + Sense.NEAR_MS - SLACK -- just lost: look every pass until sure
    elseif closestD2 ~= nil and closestD2 <= Sense.FAR * Sense.FAR then
        st.senseAt = now + Sense.NEAR_MS - SLACK
    else
        st.senseAt = now + Sense.FAR_MS - SLACK
    end
end

-- Debug command only (never on a timer): every sight check for one survivor and one
-- player, each answer spelled out, so the console says which check said no. Each
-- engine call is tried by itself; a call that fails is named instead of hidden.
function Sense.explain(body, rec, st, playerObj)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local tx, ty, tz = playerObj:getX(), playerObj:getY(), math.floor(playerObj:getZ())
    local d = math.sqrt(HN.dist2(bx, by, tx, ty))
    local out = Store.fullName(rec) .. " sight check: " .. HN.round(d) .. " tiles away (limit " .. Sense.RANGE .. ")"
    out = out .. "; floors apart " .. math.abs(tz - bz) .. " (limit 1)"
    local ok, dot = pcall(function() return body:getDotWithForwardDirection(tx, ty) end)
    if not ok then
        out = out .. "; facing call FAILED"
    elseif d <= Sense.NEAR then
        out = out .. "; within " .. Sense.NEAR .. " tiles, so facing doesn't matter"
    else
        local side = "behind"
        if dot >= Sense.CONE_DOT then side = "in front" end
        out = out .. "; you are " .. side .. " (" .. math.floor(dot * 100 + 0.5) .. " of 100)"
    end
    local okI, inv = pcall(function() return playerObj:isInvisible() end)
    if not okI then out = out .. "; invisible call FAILED"
    else out = out .. "; you invisible " .. tostring(inv) end
    local okC, clear = pcall(function() return body:CanSee(playerObj) end)
    if not okC then out = out .. "; line call FAILED"
    else out = out .. "; line clear " .. tostring(clear) end
    out = out .. "; sees you now " .. tostring(st.seesPlayer == true)
    if HN.disabled["sense.update"] then out = out .. "; SIGHT IS SWITCHED OFF after an error this session" end
    return out
end

return Sense
