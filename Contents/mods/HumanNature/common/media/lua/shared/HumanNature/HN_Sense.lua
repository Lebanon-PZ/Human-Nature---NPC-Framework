-- Human Nature: perception (perception-plan.md). Stage 1: a survivor notices the
-- player and turns to look. Stage 2 (v0.1.17): fair sight. Dark, fog, rain and
-- sneaking shorten how far a survivor sees, and they remember where they last saw you.
--
-- Stage 2 rules:
--  * How far = 70 tiles x light x weather x sneak, never under 3 tiles.
--    light:   full day 1.0, full night 0.14 (ClimateManager.getDayLightStrength)
--    weather: fog takes up to 75%, rain up to 30%, only for a player who is outside
--    sneak:   0.7, and the "felt" ring shrinks from 3 tiles to 1.5. Only while the
--             survivor has not seen that player yet: crouching in plain view of
--             someone already watching you hides nothing.
--  * Light and weather are read once every 10 s for everyone (3 engine calls), not
--    per survivor: they change over game minutes. Outside and sneaking are read per
--    look (2 engine calls), and only for a player already within range.
--  * Last seen: three numbers kept on each look that sees a player (no table, no
--    timer). Read when sight is lost: the line says where, and a standing survivor
--    faces that spot.
--  * Light shows you (Joe's call, 2026-12-18, v0.1.18): when the sky is dark, the
--    light on the player counts too. A held light that is on (getTorchStrength > 0)
--    is full light. Otherwise the light on the player's square (lamps, fires,
--    someone else's flashlight): IsoGridSquare.getLightLevel(playerNum), the same
--    two calls vanilla foraging uses. Under 0.4 shows nothing (0.43 is where vanilla
--    calls it too dark to read), 0.8 and up is full. Light only ever helps the
--    survivor: the result is never darker than the sky rule.
--    Cost: 4 engine calls per look, only when the sky is dark and the player is
--    within range. By day it costs nothing.
--    To check in game: what a dark square reads at night (the sight check prints it).
--  * Lit areas (Joe's v0.1.18 test, v0.1.19): the square's light level alone did not
--    show a player standing under a street light or in a lit room. Now the light
--    sources themselves are checked too, and the brightest answer wins:
--      room lights: the player's room has a light switch that is on, and the square
--        has power (IsoRoom.getLightSwitches, isActivated, haveElectricity /
--        hasGridPower) = full light
--      lamps and street lights: an active light source (IsoCell.getLamppostPositions,
--        IsoLightSource.isActive) on the player's floor with the player inside its
--        radius. Full light near it, fading to nothing at its edge (see
--        LAMP_FADE). An outdoor lamp lights only a player who is outside; an indoor
--        lamp only a player in the same room, so light never passes through walls.
--  * A light shone on them (Joe, 2026-12-18, v0.1.20): when the sky is dark, a
--    survivor with their back turned still notices a player whose held light lands
--    on them. A beam (flashlight: isTorchCone) counts within 12 tiles when the
--    survivor is inside the beam's cone (the player's facing against getTorchDot,
--    0.5 to 0.75 in the item scripts). A light with no beam (lantern, lighter)
--    counts within 5 tiles on any side. Walls still block it (the same line check).
--    Call rate: asked only when the sky is dark, the player is within 12 tiles and
--    the survivor is facing away: 1 engine call (is a light on?), 3 more when it is.
--    Call rate: the light on a player is a fact about the player, not the watcher,
--    so it is worked out once per player every 2 s and shared by every survivor.
--    Only when the sky is dark and a survivor is within range. The full list of
--    light sources is walked once per 10 s (or after the player moved 10 tiles) to
--    keep the few within 30 tiles; the 2 s check reads only those few.
--    For MP later: the square's light level is what that player's own game draws.
--
-- A survivor sees a player when, checked cheapest first:
--   1. the player is within 70 tiles                          (plain Lua math)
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
-- Realistic ranges (Joe, 2026-12-18: "tiles are about 1x1 m, be realistic"; set
-- again in v0.1.22 once bodies reach across the loaded area, about 65 tiles out).
-- What a person with normal eyes notices, in metres = tiles:
--   clear day, looking that way       70   (a real person is seen further still; 70
--                                           is the cap because no survivor has a body
--                                           further than that from a player)
--   edge of their view (past about 60 degrees off centre)   half of the range above
--   heavy rain                         49   (rain blurs, it doesn't hide)
--   thick fog                          17   (dense fog really does cut sight to metres)
--   night, no light on you             10   (a dark shape against dark ground)
--   night under a street light, in a lit room, or holding a light   70 (lit = as day)
--   sneaking (crouched, slow)          x 0.7, only before they have noticed you
--   felt from any side (footsteps)      3   (1.5 when you sneak)
--   flashlight beam on their back      15   (the pool of light around their feet)
--   lantern glow on their back          5
--   never under                         3
-- The dark, fog and close-up numbers are real distances, so they did not grow with
-- the day range: only what daylight and light allow did.
-- These multiply: sneaking at night in thick fog works out under 3, so it is 3.
-- Cost of the longer range: by day every survivor with a body is in range. To pay
-- for it, a player more than 40 tiles away is looked for only every 4 s (a far
-- figure changes slowly), 12 to 40 tiles every 2 s, within 12 every pass.
--
-- Call rate: Sense.update is called from the watchdog (~1/s at 60 FPS, ~1 per 2 s at
-- 30 FPS) for each survivor with a body, and returns after one number compare unless
-- that survivor's own timer is due:
--   * no player in range, or the nearest is past 40 tiles: every 4 s
--   * player in range, not seen: every watchdog pass within 12 tiles, every 2 s to 40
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

Sense.RANGE = 70          -- tiles a survivor can see on a clear day, looking that way
Sense.NEAR = 3            -- this close, noticed from any side (footsteps)
Sense.CONE_DOT = 0        -- 0 = front half: nothing is seen behind this
Sense.SIDE_DOT = 0.5      -- past this (60 degrees off centre) is the edge of their view
Sense.SIDE = 0.5          -- share of the range that works at the edge of their view
Sense.FAR = 12            -- beyond this, an unseen player is checked less often
Sense.NEAR_MS = 1000      -- unseen player within FAR tiles
Sense.FAR_MS = 2000       -- unseen player between FAR and VFAR tiles
Sense.VFAR = 40           -- beyond this, an unseen player is checked rarely
Sense.VFAR_MS = 4000      -- unseen player beyond VFAR tiles, or nobody in range
Sense.SEEN_MS = 2000      -- seen player: "still there?"
Sense.FORGET_MS = 5000    -- unseen this long = lost sight
Sense.TURN_MOVE = 0.5     -- turn again only when the player moved this many tiles
Sense.DARK_MIN = 10 / 70  -- sight at full night, as a share of daytime sight (10 tiles)
Sense.FOG_CUT = 0.75      -- thickest fog takes this share of sight (17 tiles left)
Sense.RAIN_CUT = 0.3      -- heaviest rain takes this share of sight (49 tiles left)
Sense.SNEAK = 0.7         -- sight of a sneaking player not yet seen
Sense.SNEAK_NEAR = 1.5    -- "felt" ring for a sneaking player not yet seen
Sense.MIN_RANGE = 3       -- sight never drops under this many tiles
Sense.LIT_FROM = 0.4      -- light on the player's square under this shows nothing
Sense.LIT_FULL = 0.8      -- this much light or more = seen as well as by day
Sense.LIT_MS = 2000       -- light on a player is worked out this often, for everyone
Sense.LAMP_SCAN_MS = 10000 -- the full light-source list is walked this often
Sense.LAMP_SCAN_MOVE = 10 -- ... or once the player has moved this many tiles
Sense.LAMP_KEEP = 30      -- lamps within this many tiles are kept for the 2 s check
Sense.LAMP_FADE = 1.5     -- lamp light: 1.5 x (1 - distance / radius), capped at full
Sense.BEAM = 15           -- a flashlight beam is felt on the back this far
Sense.GLOW = 5            -- a held light with no beam (lantern) is felt this far
Sense.WORLD_MS = 10000    -- light and weather are read this often, for everyone
Sense.worldAt = nil       -- next shared light/weather read (ms)
Sense.light = 1           -- last read: 1 day .. DARK_MIN night
Sense.weather = 1         -- last read: 1 clear .. lower in fog and rain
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

local function clamp01(v)
    if v == nil or v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

-- Shared by every survivor: once per WORLD_MS at most (3 engine calls).
local function readWorld()
    local cm = getClimateManager()
    Sense.light = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * clamp01(cm:getDayLightStrength())
    Sense.weather = (1 - Sense.FOG_CUT * clamp01(cm:getFogIntensity())) *
        (1 - Sense.RAIN_CUT * clamp01(cm:getRainIntensity()))
end

-- Per local player (index = player number + 1): the last light answer and the few
-- lamps near that player. Tables are made once per player number and reused.
local litAt, litVal = {}, {}
local lampSets = {}

function Sense.resetLight()
    for k in pairs(litAt) do litAt[k] = nil end
    for _, set in pairs(lampSets) do set.at = nil end
end

-- Walk the cell's light sources and keep those near (px, py). Once per LAMP_SCAN_MS
-- per player at most: 2 engine calls per source, about 6 more per source kept.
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
                set.room[n] = false -- false = an outdoor lamp
                if lsq ~= nil and not lsq:isOutside() then set.room[n] = lsq:getRoom() or true end
            end
        end
    end
    for i = set.n + 1, #set.src do set.src[i], set.room[i] = nil, nil end -- let go of old ones
end

-- Light from lamps and street lights on a player standing on sq. 0 to 1.
local function lampLight(set, sq, px, py, pz, now)
    if set.at == nil or now >= set.at
            or HN.dist2(px, py, set.px, set.py) > Sense.LAMP_SCAN_MOVE * Sense.LAMP_SCAN_MOVE then
        scanLamps(set, px, py, now)
    end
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
                -- an outdoor lamp lights someone outside; an indoor one, its own room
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

-- A switched-on room light with power. 0 or 1.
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

-- The parts, for the debug sight check (and used by Sense.lit). Returns
-- torch, square, room, lamps: each 0 to 1.
function Sense.litParts(playerObj, now)
    if playerObj:getTorchStrength() > 0 then return 1, 0, 0, 0 end -- a held light that is on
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

-- How much light is on this player, 0 (none that counts) to 1 (as good as day).
-- Called only when the sky is dark. The answer is kept LIT_MS and shared by every
-- survivor looking at this player.
function Sense.lit(playerObj)
    local k = playerObj:getPlayerNum() + 1
    local now = getTimestampMs()
    if litAt[k] ~= nil and now < litAt[k] then return litVal[k] end
    local a, b, c, d = Sense.litParts(playerObj, now)
    if b > a then a = b end
    if c > a then a = c end
    if d > a then a = d end
    litAt[k], litVal[k] = now + Sense.LIT_MS, a
    return a
end

-- How far this survivor can see this player right now, the "felt" ring, and true
-- when light on the player is what lets them be seen further than the dark allows.
-- unseen = the survivor has not noticed this player yet (sneaking only helps then).
-- 2 engine calls by day, 3 when the sky is dark (plus the shared light check every
-- LIT_MS); no allocation. Called only for a player within RANGE tiles.
function Sense.limits(playerObj, unseen)
    local light, shown = Sense.light, false
    if light < 0.95 then
        local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * Sense.lit(playerObj)
        if l > light + 0.01 then light, shown = l, true end
    end
    local r, near = Sense.RANGE * light, Sense.NEAR
    if playerObj:isOutside() then r = r * Sense.weather end
    if unseen and playerObj:isSneaking() then
        r = r * Sense.SNEAK
        near = Sense.SNEAK_NEAR
    end
    if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
    return r, near, shown
end

-- Why sight is short, in words. Builds a string: used only on a change and by the
-- debug sight check.
function Sense.why(playerObj, unseen)
    local r, _, shown = Sense.limits(playerObj, unseen)
    if r >= Sense.RANGE - 0.5 then
        if shown then return " (your light shows you)" end
        return ""
    end
    local parts = ""
    if shown then parts = parts .. ", dark but some light is on you"
    elseif Sense.light < 0.95 then parts = parts .. ", dark" end
    if Sense.weather < 0.95 and playerObj:isOutside() then parts = parts .. ", bad weather" end
    if unseen and playerObj:isSneaking() then parts = parts .. ", you were sneaking" end
    return " (sight " .. HN.round(r) .. " tiles" .. string.gsub(parts, "^,", ":", 1) .. ")"
end

-- Is this player's held light landing on the spot (bx, by), d2 = squared distance?
-- Called only at night for a player within BEAM tiles of a survivor facing away.
function Sense.inBeam(playerObj, bx, by, d2)
    if playerObj:getTorchStrength() <= 0 then return false end
    if not playerObj:isTorchCone() then return d2 <= Sense.GLOW * Sense.GLOW end
    local edge = playerObj:getTorchDot()
    if edge == nil or edge <= 0 then edge = 0.5 end
    return playerObj:getDotWithForwardDirection(bx, by) >= edge
end

-- A new body starts fresh: it has not seen anyone yet.
function Sense.reset(st)
    st.senseAt = nil
    st.seesPlayer = false
    st.seenAt = nil
    st.lookX, st.lookY = nil, nil
    st.seenX, st.seenY, st.seenZ = nil, nil, nil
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

    if Sense.worldAt == nil or now >= Sense.worldAt then
        Sense.worldAt = now + Sense.WORLD_MS
        HN.tryOnce("sense.world", readWorld)
    end

    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local range2 = Sense.RANGE * Sense.RANGE
    local unseen = not st.seesPlayer
    local seen, seenD2, closestD2, byBeam = nil, nil, nil, false
    local beam2 = Sense.BEAM * Sense.BEAM
    for i = 1, P.n do
        local dz = math.floor(P.z[i]) - bz
        if dz >= -1 and dz <= 1 then
            local d2 = HN.dist2(bx, by, P.x[i], P.y[i])
            if d2 <= range2 then
                if closestD2 == nil or d2 < closestD2 then closestD2 = d2 end
                local r, near = Sense.limits(P.obj[i], unseen)
                local ok, beam = false, false
                if d2 <= r * r and (seenD2 == nil or d2 < seenD2) then
                    ok = d2 <= near * near
                    if not ok then
                        -- straight ahead: the full range. At the edge of their view: part of it.
                        local dot = body:getDotWithForwardDirection(P.x[i], P.y[i])
                        ok = dot >= Sense.SIDE_DOT
                            or (dot >= Sense.CONE_DOT and d2 <= r * r * Sense.SIDE * Sense.SIDE)
                    end
                    if not ok and Sense.light < 0.95 and d2 <= beam2 then
                        -- back turned, but is a light being shone on them?
                        beam = Sense.inBeam(P.obj[i], bx, by, d2)
                        ok = beam
                    end
                end
                if ok and body:CanSee(P.obj[i]) then
                    if not P.obj[i]:isInvisible() then
                        seen, seenD2, byBeam = i, d2, beam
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
        st.seenX, st.seenY, st.seenZ = P.x[seen], P.y[seen], P.z[seen] -- last seen spot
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
            local what = " notices you, "
            if byBeam then what = " notices your light on them, " end
            note(P.obj[seen], Store.fullName(rec) .. what .. HN.round(math.sqrt(seenD2)) ..
                " tiles away" .. how .. Sense.why(P.obj[seen], true))
        end
        return
    end

    if st.seesPlayer and now - (st.seenAt or 0) >= Sense.FORGET_MS then
        st.seesPlayer = false
        st.lookX, st.lookY = nil, nil
        local where = ""
        if st.seenX ~= nil then
            where = ", last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY)
            -- a standing survivor looks at the spot where you were
            if rec.goalX == nil and not st.fleeing and HN.dist2(bx, by, st.seenX, st.seenY) > 0.25 then
                body:faceLocationF(st.seenX, st.seenY)
            end
        end
        note(P.obj[1], Store.fullName(rec) .. " loses sight of you" .. where)
    end
    if st.seesPlayer then
        st.senseAt = now + Sense.NEAR_MS - SLACK -- just lost: look every pass until sure
    elseif closestD2 ~= nil and closestD2 <= Sense.FAR * Sense.FAR then
        st.senseAt = now + Sense.NEAR_MS - SLACK
    elseif closestD2 == nil or closestD2 > Sense.VFAR * Sense.VFAR then
        st.senseAt = now + Sense.VFAR_MS - SLACK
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
    local okP, pt, ps, pr, pl = pcall(Sense.litParts, playerObj, getTimestampMs())
    if okP then
        out = out .. "; light parts: held light " .. math.floor(pt * 100 + 0.5) .. ", square " ..
            math.floor(ps * 100 + 0.5) .. ", room light " .. math.floor(pr * 100 + 0.5) .. ", lamps " ..
            math.floor(pl * 100 + 0.5)
        local set = lampSets[playerObj:getPlayerNum() + 1]
        if set ~= nil then out = out .. " (" .. set.n .. " light sources within " .. Sense.LAMP_KEEP .. " tiles)" end
    end
    if HN.disabled["sense.roomLight"] then out = out .. "; ROOM LIGHT CHECK IS OFF after an error" end
    if HN.disabled["sense.lampLight"] then out = out .. "; LAMP CHECK IS OFF after an error" end
    if st.seenX ~= nil then out = out .. "; last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY) end
    if HN.disabled["sense.world"] then out = out .. "; LIGHT AND WEATHER READ IS OFF after an error" end
    if HN.disabled["sense.update"] then out = out .. "; SIGHT IS SWITCHED OFF after an error this session" end
    return out
end

return Sense
