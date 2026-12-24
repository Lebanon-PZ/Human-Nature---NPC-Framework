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
-- Night sight, the rest of real life (Joe, 2026-12-18, v0.1.23):
--  * Moonlight. The game has a moon (getClimateMoon():getMoonFloat(), 0 new moon to
--    1 full) and clouds (ClimateManager.getCloudIntensity). A full moon in a clear
--    sky lifts unlit night sight from 10 tiles to 30; clouds take it away again.
--    Outdoors only. Read with the weather, once per 10 s for everyone.
--  * Movement. Motion is what the corner of the eye catches: at the edge of their
--    view a still player gets half the range, a walking one 3/4, a running one all
--    of it. In the dark a still shape is harder (x0.8) and a running one easier
--    (x1.25). Running feet are felt at 6 tiles, not 3. All only before they have
--    noticed you. 1 to 3 engine calls per look, for a player already in range.
--  * Seeing the light, not you. At night a flashlight throws a pool of light about
--    6 tiles ahead of you. A survivor within 30 tiles who has that pool in front of
--    them, with nothing between them and it, notices "a light": they turn to it and
--    remember the spot, but have not seen you. At most once per 30 s per survivor.
--    2 line checks, only at night, only when you weren't seen and your beam is on.
--  * Muzzle flash and lightning. A shot at night (OnPlayerAttackFinished with a
--    ranged weapon) lights the shooter fully for 2.5 s and counts as a light on
--    the back of anyone within 15 tiles. Lightning (OnThunderEvent with its light
--    flag) lights everyone outdoors as by day for 2.5 s. Both wake every survivor
--    to look on the next pass instead of waiting for their own timer. Event-driven:
--    nothing runs until a shot or a strike happens.
--  * Fires and car headlights need no code of their own: IsoFire, IsoFireplace and
--    BaseVehicle put their light sources in the same list as street lights
--    (IsoCell.addLamppost), so the lamp check already counts them. (Barbecues don't.)
--  * Their own eyes. A survivor standing in light (room light or lamp, 0.5 or more)
--    sees only 0.6 of the way into the dark. Worked out once per 4 s per survivor,
--    only at night with a player in range. Lamps are known only within 30 tiles of
--    the player, so a far-off survivor counts as standing in the dark.
--  * Silhouette. An unlit player outdoors with an active outdoor light behind them,
--    as the survivor looks, shows as a shape: sight as if half lit (35 tiles).
--    Plain math over the few lamps kept near the player.
--  * Closed curtains need no code: the game's own line check looks at curtains
--    (IsoGridSquare.testVisionAdjacent tests IsoCurtain), and we use that check.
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
-- (v0.2.23, Joe: turning to what they see "was more of a debug thing") They turn to a
-- player only this near, or when that player's light is on them. Further off they
-- notice, and stay as they are. Not while they stand their ground against a zombie.
Sense.TURN_R = 5
Sense.TURN_MOVE = 0.5     -- turn again only when the player moved this many tiles
Sense.DARK_MIN = 10 / 70  -- sight at full night, as a share of daytime sight (10 tiles)
Sense.FOG_CUT = 0.75      -- thickest fog takes this share of sight (17 tiles left)
Sense.RAIN_CUT = 0.3      -- heaviest rain takes this share of sight (49 tiles left)
Sense.SNEAK = 0.7         -- sight of a sneaking player not yet seen
Sense.SNEAK_NEAR = 1.5    -- "felt" ring for a sneaking player not yet seen
Sense.MIN_RANGE = 3       -- sight never drops under this many tiles
-- Eyes (v0.1.65, needs-progression-plan.md stage 5), the game's own numbers for a
-- player (42.23 jar):
--  * Night Vision: the darkness a player sees in never goes below 0.2 ambient
--    (RenderSettings.PlayerRenderSettings: ambient < 0.2 and NIGHT_VISION -> 0.2).
--    Ours: the light their eyes work with is at least NV_FLOOR, for seeing zombies
--    and players alike.
--  * The view cone (LightingJNI.calculateVisionCone): Eagle Eyed widens it by 36
--    degrees x daylight, Night Vision by 36 degrees x darkness. Ours: half of that
--    on each side of their front half, read as the edge of their view.
--  * Short Sighted, and Eagle Eyed's aiming bonus: the game's sight part of Short
--    Sighted is in its native lighting code, which a mod can't read; what can be read
--    is aiming (HandWeapon), which comes with fighting. Waiting until then.
--  Sense.setEyes(rec) is called at the start of each survivor's sight checks (Flee
--  and Sense update, once a pass); it sets Sense.eyeNV and Sense.eyeExtra, read by
--  spotRange, limits and inFront. A short trait loop, no game call.
Sense.NV_FLOOR = 0.2
Sense.WEARY = 36           -- (v0.2.91) degrees each side tiredness takes, at its most: half of the game's 72
Sense.CONE_WIDEN = 18      -- degrees each side: half of the game's 36
Sense.eyeNV, Sense.eyeExtra = false, 0
Sense.day = 1              -- last read daylight (0..1), for the cone
Sense.LIT_FROM = 0.4      -- light on the player's square under this shows nothing
Sense.LIT_FULL = 0.8      -- this much light or more = seen as well as by day
Sense.LIT_MS = 2000       -- light on a player is worked out this often, for everyone
Sense.LAMP_SCAN_MS = 10000 -- the full light-source list is walked this often
Sense.LAMP_SCAN_MOVE = 10 -- ... or once the player has moved this many tiles
Sense.LAMP_KEEP = 30      -- lamps within this many tiles are kept for the 2 s check
Sense.LAMP_FADE = 1.5     -- lamp light: 1.5 x (1 - distance / radius), capped at full
Sense.BEAM = 15           -- a flashlight beam is felt on the back this far
Sense.GLOW = 5            -- a held light with no beam (lantern) is felt this far
Sense.MOON = 20           -- tiles a full moon in a clear sky adds to unlit night sight
Sense.STILL = 0.8         -- in the dark: sight of a player standing still
Sense.RUN = 1.25          -- in the dark: sight of a running player
Sense.SIDE_WALK = 0.75    -- edge-of-view share for a walking player (SIDE is for still)
Sense.RUN_NEAR = 6        -- "felt" ring for a running player
Sense.FLASH_MS = 2500     -- a muzzle flash or lightning counts for this long
Sense.GLARE = 0.6         -- a survivor standing in light sees this share into the dark
Sense.GLARE_FROM = 0.5    -- ... when this much light or more is on them
Sense.GLARE_MS = 4000     -- the light on a survivor is worked out this often
Sense.SILHOUETTE = 0.5    -- share of day sight for an unlit shape in front of a light
Sense.SPILL = 6           -- a flashlight's pool of light lies this many tiles ahead
Sense.SPILL_RANGE = 30    -- that pool of light is noticed this far
Sense.SPILL_MS = 30000    -- "notices a light" at most this often per survivor
Sense.WORLD_MS = 10000    -- light and weather are read this often, for everyone
Sense.worldAt = nil       -- next shared light/weather read (ms)
Sense.light = 1           -- last read, outdoors: 1 day .. night (moon counted)
Sense.lightIn = 1         -- last read, indoors: 1 day .. DARK_MIN night (no moon)
Sense.moon = 0            -- last read: 0 no moonlight .. 1 full moon, clear sky
Sense.weather = 1         -- last read: 1 clear .. lower in fog and rain
Sense.nowMs = 0           -- time of the look being worked on
Sense.skyFlashUntil = 0   -- lightning: outdoors is lit as by day until this time
Sense.wakeAt = 0          -- a flash happened: everyone looks on their next pass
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

-- Shared by every survivor: once per WORLD_MS at most (6 engine calls).
local function readWorld()
    local cm = getClimateManager()
    local day = clamp01(cm:getDayLightStrength())
    Sense.day = day
    Sense.lightIn = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * day
    Sense.moon = clamp01(getClimateMoon():getMoonFloat()) * (1 - clamp01(cm:getCloudIntensity()))
    local night = Sense.DARK_MIN + Sense.MOON * Sense.moon / Sense.RANGE
    Sense.light = night + (1 - night) * day
    Sense.weather = (1 - Sense.FOG_CUT * clamp01(cm:getFogIntensity())) *
        (1 - Sense.RAIN_CUT * clamp01(cm:getRainIntensity()))
end

-- Per local player (index = player number + 1): the last light answer and the few
-- lamps near that player. Tables are made once per player number and reused.
local litAt, litVal = {}, {}
local lampSets = {}
local flashUntil = {} -- muzzle flash: this player is fully lit until this time

local function dark() return Sense.light < 0.95 end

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

-- Light from the kept lamps on someone standing on sq at (px, py, pz). 0 to 1.
-- Never walks the full list: used for players and for survivors.
local function lampAt(set, sq, px, py, pz)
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

-- Light from lamps and street lights on a player standing on sq. 0 to 1.
local function lampLight(set, sq, px, py, pz, now)
    if set.at == nil or now >= set.at
            or HN.dist2(px, py, set.px, set.py) > Sense.LAMP_SCAN_MOVE * Sense.LAMP_SCAN_MOVE then
        scanLamps(set, px, py, now)
    end
    return lampAt(set, sq, px, py, pz)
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
    local now = HN.now()
    if flashUntil[k] ~= nil and now < flashUntil[k] then return 1 end -- muzzle flash
    if litAt[k] ~= nil and now < litAt[k] then return litVal[k] end
    local a, b, c, d = Sense.litParts(playerObj, now)
    if b > a then a = b end
    if c > a then a = c end
    if d > a then a = d end
    litAt[k], litVal[k] = now + Sense.LIT_MS, a
    return a
end

-- How far this survivor can see this player right now; the "felt" ring; true when
-- light on the player is what lets them be seen further than the dark allows; and
-- the share of the range that works at the edge of the survivor's view.
-- unseen = the survivor has not noticed this player yet (sneaking and standing
-- still only help then).
-- 3 to 5 engine calls by day, 1 more when the sky is dark (plus the shared light
-- check every LIT_MS); no allocation. Called only for a player within RANGE tiles.
function Sense.limits(playerObj, unseen)
    local outside = playerObj:isOutside()
    local light, shown = Sense.lightIn, false
    if outside then
        light = Sense.light
        if Sense.nowMs < Sense.skyFlashUntil then light, shown = 1, true end -- lightning
    end
    local wasDark = light < 0.95
    if wasDark then
        local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * Sense.lit(playerObj)
        if l > light + 0.01 then light, shown = l, true end
    end
    if Sense.eyeNV and light < Sense.NV_FLOOR then light = Sense.NV_FLOOR end -- Night Vision (v0.1.65)
    local r, near, side = Sense.RANGE * light, Sense.NEAR, 1
    if outside then r = r * Sense.weather end
    if unseen then
        local sneaking = playerObj:isSneaking()
        if sneaking then
            r = r * Sense.SNEAK
            near = Sense.SNEAK_NEAR
        end
        if not playerObj:isPlayerMoving() then
            side = Sense.SIDE
            if wasDark and not shown then r = r * Sense.STILL end
        elseif playerObj:isRunning() or playerObj:isSprinting() then
            if wasDark and not shown then r = r * Sense.RUN end
            if not sneaking then near = Sense.RUN_NEAR end
        else
            side = Sense.SIDE_WALK
        end
    end
    if r > Sense.RANGE then r = Sense.RANGE end
    if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
    return r, near, shown, side
end

-- Why sight is short, in words. Builds a string: used only on a change and by the
-- debug sight check.
function Sense.why(playerObj, unseen)
    local r, _, shown = Sense.limits(playerObj, unseen)
    if r >= Sense.RANGE - 0.5 then
        if shown and Sense.nowMs < Sense.skyFlashUntil and playerObj:isOutside() then return " (lit by lightning)" end
        if shown then return " (your light shows you)" end
        return ""
    end
    local parts = ""
    if shown then parts = parts .. ", dark but some light is on you"
    elseif Sense.lightIn < 0.95 then
        parts = parts .. ", dark"
        if Sense.moon > 0.3 and playerObj:isOutside() then parts = parts .. " with some moonlight" end
    end
    if Sense.weather < 0.95 and playerObj:isOutside() then parts = parts .. ", bad weather" end
    if unseen and playerObj:isSneaking() then parts = parts .. ", you were sneaking" end
    return " (sight " .. HN.round(r) .. " tiles" .. string.gsub(parts, "^,", ":", 1) .. ")"
end

-- Is this player's held light landing on the spot (bx, by), d2 = squared distance?
-- Called only at night for a player within BEAM tiles of a survivor facing away.
function Sense.inBeam(playerObj, bx, by, d2)
    local f = flashUntil[playerObj:getPlayerNum() + 1]
    if f ~= nil and HN.now() < f then return true end -- a muzzle flash lights all round
    if playerObj:getTorchStrength() <= 0 then return false end
    if not playerObj:isTorchCone() then return d2 <= Sense.GLOW * Sense.GLOW end
    local edge = playerObj:getTorchDot()
    if edge == nil or edge <= 0 then edge = 0.5 end
    return playerObj:getDotWithForwardDirection(bx, by) >= edge
end

-- A gunshot at night: the flash lights the shooter. Once per attack, nothing else.
local function onAttack(playerObj, weapon)
    if Sense.lightIn >= 0.95 then return end -- by day a flash shows nothing new
    if playerObj == nil or weapon == nil then return end
    if not instanceof(playerObj, "IsoPlayer") or not playerObj:isLocalPlayer() then return end
    if not weapon:isRanged() then return end
    local now = HN.now()
    flashUntil[playerObj:getPlayerNum() + 1] = now + Sense.FLASH_MS
    Sense.wakeAt = now
end

-- Lightning: for a moment the outdoors is lit as by day. Once per strike.
local function onThunder(x, y, strike, light, rumble)
    if light ~= true or Sense.lightIn >= 0.95 then return end
    local now = HN.now()
    Sense.skyFlashUntil = now + Sense.FLASH_MS
    Sense.wakeAt = now
end

Sense.onAttack = function(playerObj, weapon) HN.tryOnce("sense.flash", onAttack, playerObj, weapon) end
Sense.onThunder = function(x, y, strike, light, rumble) HN.tryOnce("sense.thunder", onThunder, x, y, strike, light, rumble) end
Events.OnPlayerAttackFinished.Add(Sense.onAttack)
Events.OnThunderEvent.Add(Sense.onThunder)

-- Is the straight line between two spots open? Builds one short string: used only
-- for the rare "light, not you" check. LosUtil.lineClear is what CanSee itself uses.
local function lineOpen(x0, y0, z0, x1, y1, z1)
    return tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z0,
        math.floor(x1), math.floor(y1), z1, false)) ~= "Blocked"
end

-- The pool of light a flashlight throws ahead of the player: can this survivor see
-- it? Returns the spot, or nil. Only at night, for a player not seen on this look.
local function spill(body, playerObj, bx, by, bz, px, py, pz)
    if playerObj:getTorchStrength() <= 0 or not playerObj:isTorchCone() or playerObj:isInvisible() then return nil end
    local fwd = playerObj:getForwardDirection()
    local sx, sy = px + fwd:getX() * Sense.SPILL, py + fwd:getY() * Sense.SPILL
    if HN.dist2(bx, by, sx, sy) < 1 then return nil end
    if body:getDotWithForwardDirection(sx, sy) < Sense.CONE_DOT then return nil end
    pz = math.floor(pz)
    if not lineOpen(px, py, pz, sx, sy, pz) then return nil end   -- the beam reaches the spot
    if not lineOpen(bx, by, bz, sx, sy, pz) then return nil end   -- and they can see the spot
    return sx, sy
end

-- How much light is on the survivor themself (room light or a kept lamp). Kept
-- GLARE_MS per survivor. Lamps are those near player 1 (see the header).
local function ownLight(body, st, now, bx, by, bz)
    if st.ownLitAt ~= nil and now < st.ownLitAt then return st.ownLit end
    st.ownLitAt, st.ownLit = now + Sense.GLARE_MS, 0
    local sq = body:getCurrentSquare()
    if sq == nil then return 0 end
    local v = HN.tryOnce("sense.roomLight", roomLight, sq) or 0
    local set = lampSets[1]
    if v < 1 and set ~= nil then
        local l = HN.tryOnce("sense.lampLight", lampAt, set, sq, bx, by, bz) or 0
        if l > v then v = l end
    end
    st.ownLit = v
    return v
end

-- Is there an active outdoor light behind the player, as seen from (bx, by)?
-- Plain math over the kept lamps, then 1 engine call per lamp that lines up.
local function silhouette(playerObj, bx, by, px, py, pz)
    local set = lampSets[playerObj:getPlayerNum() + 1]
    if set == nil or set.n == 0 then return false end
    local ux, uy = px - bx, py - by
    local len = math.sqrt(ux * ux + uy * uy)
    if len < 1 then return false end
    ux, uy = ux / len, uy / len
    pz = math.floor(pz)
    for i = 1, set.n do
        if set.room[i] == false and set.z[i] == pz then
            local lx, ly = set.x[i] + 0.5 - px, set.y[i] + 0.5 - py
            local l = math.sqrt(lx * lx + ly * ly)
            if l > 0.5 and l <= set.r[i] + 10 and (lx * ux + ly * uy) / l >= 0.7 and set.src[i]:isActive() then
                return true
            end
        end
    end
    return false
end

-- Does this survivor see this player right now? Every rule in order, the line
-- check last. Returns seen, by a light on their back, by silhouette, the range used.
-- (Invisible players are handled by the caller.)
local function judge(body, st, now, playerObj, px, py, pz, bx, by, bz, d2, unseen)
    local r, near, shown, side = Sense.limits(playerObj, unseen)
    local ok, beam, shape = false, false, false
    if dark() and not shown then
        if playerObj:isOutside() and d2 > r * r and silhouette(playerObj, bx, by, px, py, pz) then
            -- an unlit shape against a light behind it
            local s = Sense.RANGE * Sense.SILHOUETTE * Sense.weather
            if s > r then r, shape = s, true end
        elseif ownLight(body, st, now, bx, by, bz) >= Sense.GLARE_FROM then
            -- eyes used to the light see less far into the dark
            r = r * Sense.GLARE
            if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
        end
    end
    if d2 <= r * r then
        ok = d2 <= near * near
        if not ok then
            -- straight ahead: the full range. At the edge of their view: part of it.
            local dot = body:getDotWithForwardDirection(px, py)
            ok = dot >= Sense.SIDE_DOT or (dot >= Sense.CONE_DOT - Sense.eyeExtra and d2 <= r * r * side * side)
        end
        if not ok and dark() and d2 <= Sense.BEAM * Sense.BEAM then
            -- back turned, but is a light being shone on them?
            beam = Sense.inBeam(playerObj, bx, by, d2)
            ok = beam
        end
    end
    if ok and not body:CanSee(playerObj) then ok = false end
    return ok, beam, shape, r
end

-- The shared light and weather read: at most once per WORLD_MS, whoever asks first
-- (player sight here, zombie sight in HN_Flee). One number compare otherwise.
function Sense.world(now)
    if Sense.worldAt == nil or now >= Sense.worldAt then
        Sense.worldAt = now + Sense.WORLD_MS
        HN.tryOnce("sense.world", readWorld)
    end
end

-- How far something that carries no light (a zombie) can be seen when it stands at
-- (x, y, z): the same light and weather numbers as for a player. A lit room or a
-- lamp over it shows it as by day. Clear day: no engine calls. Otherwise 2, plus up
-- to 4 when it's dark there (room light and the kept lamps). Called from HN_Flee for
-- at most 4 zombies per survivor per look.
-- This survivor's eyes, for the checks that follow (see the header). rec may be nil.
function Sense.setEyes(rec)
    Sense.eyeNV, Sense.eyeExtra = false, 0
    local T = HN.Traits
    if T == nil or rec == nil then return end
    local w = 0
    if T.has(rec, "base:eagleeyed") then w = w + Sense.CONE_WIDEN * Sense.day end
    if T.has(rec, "base:nightvision") then
        Sense.eyeNV = true
        w = w + Sense.CONE_WIDEN * (1 - Sense.day)
    end
    -- (v0.2.91) tiredness narrows it (LightingJNI.calculateVisionCone): half of 72
    -- degrees at the most tired they can be, each side, and 18 more right at the top
    if HN.Needs ~= nil then
        local f = HN.Needs.weary(rec)
        w = w - Sense.WEARY * f
        if f >= 1 then w = w - Sense.CONE_WIDEN end
    end
    if w ~= 0 then Sense.eyeExtra = math.sin(w * math.pi / 180) end
end

function Sense.spotRange(obj, x, y, z, now)
    if Sense.light >= 0.95 and Sense.weather >= 0.95 then return Sense.RANGE end
    local outside = obj:isOutside()
    local light = Sense.lightIn
    if outside then
        light = Sense.light
        if now < Sense.skyFlashUntil then light = 1 end -- lightning
    end
    if light < 0.95 then
        local sq = obj:getCurrentSquare()
        if sq ~= nil then
            local v = HN.tryOnce("sense.roomLight", roomLight, sq) or 0
            local set = lampSets[1]
            if v < 1 and set ~= nil then
                local l = HN.tryOnce("sense.lampLight", lampAt, set, sq, x, y, z) or 0
                if l > v then v = l end
            end
            local l = Sense.DARK_MIN + (1 - Sense.DARK_MIN) * v
            if l > light then light = l end
        end
    end
    if Sense.eyeNV and light < Sense.NV_FLOOR then light = Sense.NV_FLOOR end -- Night Vision (v0.1.65)
    local r = Sense.RANGE * light
    if outside then r = r * Sense.weather end
    if r > Sense.RANGE then r = Sense.RANGE end
    if r < Sense.MIN_RANGE then r = Sense.MIN_RANGE end
    return r
end

-- A new body starts fresh: it has not seen anyone yet.
function Sense.reset(st)
    st.ownLitAt, st.spillAt, st.lookedAt = nil, nil, nil
    st.senseAt = nil
    st.seesPlayer = false
    st.seenAt = nil
    st.lookX, st.lookY = nil, nil
    st.seenX, st.seenY, st.seenZ = nil, nil, nil
end

-- P: the local players as read by the watchdog this pass
-- { n = count, x = {}, y = {}, z = {}, obj = {} } (reused arrays, never rebuilt).
function Sense.update(body, rec, st, now, P)
    if st.asleep then return end -- (v0.1.114) eyes shut: they see nobody
    Sense.setEyes(rec) -- (v0.1.65: Eagle Eyed, Night Vision)
    if st.senseAt == nil then
        turn = turn + 1
        if HN.mod(turn, 2) == 1 then
            st.senseAt = now + Sense.NEAR_MS - SLACK
            return
        end
    elseif now < st.senseAt and (st.lookedAt or 0) > Sense.wakeAt then
        return -- not due, and no flash since the last look
    end
    st.lookedAt = now
    Sense.nowMs = now

    Sense.world(now)

    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local range2 = Sense.RANGE * Sense.RANGE
    local unseen = not st.seesPlayer
    local seen, seenD2, closestD2, byBeam, byShape = nil, nil, nil, false, false
    local lightX, lightY, lightD2 = nil, nil, nil -- a pool of flashlight light seen, not its owner
    for i = 1, P.n do
        local dz = math.floor(P.z[i]) - bz
        if dz >= -1 and dz <= 1 then
            local d2 = HN.dist2(bx, by, P.x[i], P.y[i])
            if d2 <= range2 then
                if closestD2 == nil or d2 < closestD2 then closestD2 = d2 end
                local ok, beam, shape, got = false, false, false, false
                if seenD2 == nil or d2 < seenD2 then
                    ok, beam, shape = judge(body, st, now, P.obj[i], P.x[i], P.y[i], P.z[i], bx, by, bz, d2, unseen)
                end
                if ok then
                    if not P.obj[i]:isInvisible() then
                        seen, seenD2, byBeam, byShape, got = i, d2, beam, shape, true
                    elseif not toldInvisible then
                        -- v0.1.16: say why nothing happens instead of staying silent
                        toldInvisible = true
                        note(P.obj[i], Store.fullName(rec) .. " would notice you, but you are invisible " ..
                            "(debug cheat). Turn Invisible off to be seen")
                    end
                end
                if not got and unseen and lightX == nil and dark()
                        and d2 <= Sense.SPILL_RANGE * Sense.SPILL_RANGE
                        and (st.spillAt == nil or now >= st.spillAt) then
                    -- they don't see you: do they see the light your flashlight throws?
                    local sx, sy = HN.tryOnce("sense.spill", spill, body, P.obj[i], bx, by, bz, P.x[i], P.y[i], P.z[i])
                    if sx ~= nil then lightX, lightY, lightD2 = sx, sy, HN.dist2(bx, by, sx, sy) end
                end
            end
        end
    end

    if seen ~= nil then
        st.seenAt = now
        st.seenX, st.seenY, st.seenZ = P.x[seen], P.y[seen], P.z[seen] -- last seen spot
        if Sense.onSee ~= nil then HN.tryOnce("sense.onSee", Sense.onSee, rec, P.obj[seen], seenD2, st, now) end -- (v0.2.106: HN_Meet)
        st.senseAt = now + Sense.SEEN_MS - SLACK
        local standing = rec.goalX == nil and not st.fleeing
        local turned = false
        local fixed = standing and HN.Goals ~= nil and HN.Goals.fixed(st) -- (v0.2.95: at a tap they see you, and drink on)
        if not standing or fixed then
            st.lookX, st.lookY = nil, nil -- look again once it stops
        elseif seenD2 > 0.25 and not st.stand and (byBeam or seenD2 <= Sense.TURN_R * Sense.TURN_R) then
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
            elseif fixed then how = ", but stays at the tap"
            elseif not turned then how = "" end
            local what = " notices you, "
            if byBeam then what = " notices your light on them, "
            elseif byShape then what = " notices your shape against a light, " end
            note(P.obj[seen], Store.fullName(rec) .. what .. HN.round(math.sqrt(seenD2)) ..
                " tiles away" .. how .. Sense.why(P.obj[seen], true))
            -- (v0.1.74) "hey": HN_Voice sets this hook
            if Sense.onNotice ~= nil then HN.tryOnce("sense.onNotice", Sense.onNotice, body, rec, st, P.obj[seen], now) end
        end
        return
    end

    if lightX ~= nil and not st.seesPlayer then
        -- a light, not a person: remember the spot (v0.2.23: they no longer turn to it)
        st.spillAt = now + Sense.SPILL_MS
        st.seenX, st.seenY, st.seenZ = lightX, lightY, bz
        note(P.obj[1], Store.fullName(rec) .. " notices a light, " .. HN.round(math.sqrt(lightD2)) .. " tiles away")
    end

    if st.seesPlayer and now - (st.seenAt or 0) >= Sense.FORGET_MS then
        st.seesPlayer = false
        st.lookX, st.lookY = nil, nil
        local where = ""
        if st.seenX ~= nil then
            where = ", last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY)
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
    local okP, pt, ps, pr, pl = pcall(Sense.litParts, playerObj, HN.now())
    if okP then
        out = out .. "; light parts: held light " .. math.floor(pt * 100 + 0.5) .. ", square " ..
            math.floor(ps * 100 + 0.5) .. ", room light " .. math.floor(pr * 100 + 0.5) .. ", lamps " ..
            math.floor(pl * 100 + 0.5)
        local set = lampSets[playerObj:getPlayerNum() + 1]
        if set ~= nil then out = out .. " (" .. set.n .. " light sources within " .. Sense.LAMP_KEEP .. " tiles)" end
    end
    local okM, moving = pcall(function()
        if not playerObj:isPlayerMoving() then return "standing still" end
        if playerObj:isRunning() or playerObj:isSprinting() then return "running" end
        return "walking"
    end)
    if okM then out = out .. "; you are " .. moving else out = out .. "; movement call FAILED" end
    out = out .. "; moonlight " .. math.floor(Sense.moon * 100 + 0.5) .. " of 100"
    local okO, own = pcall(ownLight, body, st, HN.now(), bx, by, bz)
    if okO then out = out .. "; light on them " .. math.floor(own * 100 + 0.5) .. " of 100" end
    local okS, sil = pcall(silhouette, playerObj, bx, by, tx, ty, tz)
    if okS then out = out .. "; a light behind you " .. tostring(sil) end
    for _, id in ipairs({ "sense.spill", "sense.flash", "sense.thunder" }) do
        if HN.disabled[id] then out = out .. "; " .. id .. " IS OFF after an error" end
    end
    if HN.disabled["sense.roomLight"] then out = out .. "; ROOM LIGHT CHECK IS OFF after an error" end
    if HN.disabled["sense.lampLight"] then out = out .. "; LAMP CHECK IS OFF after an error" end
    if st.seenX ~= nil then out = out .. "; last seen at " .. math.floor(st.seenX) .. "," .. math.floor(st.seenY) end
    if HN.disabled["sense.world"] then out = out .. "; LIGHT AND WEATHER READ IS OFF after an error" end
    if HN.disabled["sense.update"] then out = out .. "; SIGHT IS SWITCHED OFF after an error this session" end
    return out
end

-- One-click self-test (debug command only, never on a timer). For one person: stand
-- 8 to 15 tiles in front of a survivor, in the open, and run it. It keeps the real
-- player, the real survivor and every real engine call, but sets the sky itself
-- (day, night, moon, fog, a flash, "back turned") for a moment, so night rules can
-- be checked at noon. Each step is tried by itself: a game call that fails shows as
-- ERROR with its message instead of stopping the rest. Returns the lines, the last
-- one being the total. Everything it changed is put back.
function Sense.selfTest(body, rec, st, playerObj)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local bx, by, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local px, py, pz = playerObj:getX(), playerObj:getY(), playerObj:getZ()
    local d2 = HN.dist2(bx, by, px, py)
    local d = math.sqrt(d2)
    local k = playerObj:getPlayerNum() + 1
    local now = HN.now()
    local dot = body:getDotWithForwardDirection(px, py)
    if d < 8 or d > 15 or dot < Sense.SIDE_DOT or not body:CanSee(playerObj) or playerObj:isInvisible() then
        out[1] = "SIGHT TEST not run: stand 8 to 15 tiles straight in front of " .. name ..
            ", nothing in between, Invisible off (now " .. HN.round(d) .. " tiles, in front " ..
            tostring(dot >= Sense.SIDE_DOT) .. ", line clear " .. tostring(body:CanSee(playerObj)) .. ")"
        return out
    end
    local keep = { Sense.light, Sense.lightIn, Sense.moon, Sense.weather, Sense.CONE_DOT, Sense.SIDE_DOT,
                   Sense.skyFlashUntil, Sense.nowMs, flashUntil[k], Sense.worldAt }
    local tmp = {} -- stands in for the survivor's own state, so the real one is untouched
    local function sky(light, lightIn, moon, weather)
        Sense.light, Sense.lightIn, Sense.moon, Sense.weather = light, lightIn, moon, weather
        Sense.skyFlashUntil, flashUntil[k], Sense.nowMs = 0, nil, now
        Sense.resetLight()
        tmp.ownLitAt = nil
    end
    local function facing(on)
        if on then Sense.CONE_DOT, Sense.SIDE_DOT = keep[5], keep[6]
        else Sense.CONE_DOT, Sense.SIDE_DOT = 2, 2 end -- nothing counts as "in front"
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "sight test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end
    local function sees() return (judge(body, tmp, now, playerObj, px, py, pz, bx, by, bz, d2, true)) end
    local function limit() return (Sense.limits(playerObj, true)) end
    local night = Sense.DARK_MIN
    local outside = playerObj:isOutside()

    step("the sky can be read", function()
        readWorld()
        return true, "daylight share " .. math.floor(Sense.lightIn * 100 + 0.5) .. ", moonlight " ..
            math.floor(Sense.moon * 100 + 0.5) .. ", weather share " .. math.floor(Sense.weather * 100 + 0.5)
    end)
    step("clear day, you in front: seen", function()
        sky(1, 1, 0, 1); facing(true)
        return sees() == true, HN.round(d) .. " tiles, limit " .. HN.round(limit())
    end)
    step("clear day, their back turned: not seen", function()
        sky(1, 1, 0, 1); facing(false)
        return sees() == false, "back turned is set for the test"
    end)
    local darkLimit = nil
    step("night, no moon: sight is short unless light is on you", function()
        sky(night, night, 0, 1); facing(true)
        local lit = Sense.lit(playerObj)
        darkLimit = limit()
        if lit > 0 then return darkLimit > 13, "light on you " .. math.floor(lit * 100 + 0.5) .. " of 100, limit " .. HN.round(darkLimit) end
        return darkLimit <= 12.6, "no light on you, limit " .. HN.round(darkLimit)
    end)
    step("night, full moon, clear sky: see further outdoors", function()
        local full = night + Sense.MOON / Sense.RANGE
        sky(full, night, 1, 1)
        local r = limit()
        if not outside then return r <= darkLimit + 0.01, "you are indoors: no moon help, limit " .. HN.round(r) end
        return r >= darkLimit, "limit " .. HN.round(r) .. " against " .. HN.round(darkLimit) .. " with no moon"
    end)
    step("thick fog by day: sight is short outdoors", function()
        sky(1, 1, 0, 1 - Sense.FOG_CUT)
        local r = limit()
        if not outside then return r > 60, "you are indoors: fog doesn't count, limit " .. HN.round(r) end
        return r < 20, "limit " .. HN.round(r)
    end)
    step("a shot at night: the flash shows you", function()
        sky(night, night, 0, 1)
        flashUntil[k] = now + Sense.FLASH_MS
        local r = limit()
        flashUntil[k] = nil
        return r > 60, "limit " .. HN.round(r)
    end)
    step("lightning at night: seen as by day outdoors", function()
        sky(night, night, 0, 1)
        Sense.skyFlashUntil = now + Sense.FLASH_MS
        local r = limit()
        Sense.skyFlashUntil = 0
        if not outside then return true, "you are indoors: lightning doesn't count, limit " .. HN.round(r) end
        return r > 60, "limit " .. HN.round(r)
    end)
    step("night, back turned, a flash behind them: noticed", function()
        sky(night, night, 0, 1); facing(false)
        local before = sees()
        flashUntil[k] = now + Sense.FLASH_MS
        local after = sees()
        flashUntil[k] = nil
        local torch = playerObj:getTorchStrength() > 0
        return after == true, "before the flash " .. tostring(before) .. " (your flashlight on: " .. tostring(torch) .. "), after " .. tostring(after)
    end)
    step("the line check works both ways", function()
        local a = lineOpen(bx, by, bz, px, py, math.floor(pz))
        return a == true, "open " .. tostring(a)
    end)
    step("the flashlight's pool of light can be looked for", function()
        sky(night, night, 0, 1); facing(true)
        local sx, sy = spill(body, playerObj, bx, by, bz, px, py, pz)
        if sx == nil then return true, "none in their view (flashlight on: " .. tostring(playerObj:getTorchStrength() > 0) .. ")" end
        return true, "pool at " .. math.floor(sx) .. "," .. math.floor(sy)
    end)
    step("lights near you can be listed", function()
        sky(night, night, 0, 1)
        local t, s, r, l = Sense.litParts(playerObj, now)
        local set = lampSets[k]
        local n = 0
        if set ~= nil then n = set.n end
        return true, n .. " light sources within " .. Sense.LAMP_KEEP .. " tiles; held light " .. t .. ", square " ..
            math.floor(s * 100 + 0.5) .. ", room light " .. r .. ", lamps " .. math.floor(l * 100 + 0.5)
    end)
    step("light on the survivor, and a light behind you, can be read", function()
        local own = ownLight(body, tmp, now, bx, by, bz)
        local sil = silhouette(playerObj, bx, by, px, py, pz)
        return true, "light on them " .. math.floor(own * 100 + 0.5) .. " of 100, light behind you " .. tostring(sil)
    end)
    step("how you move can be read", function()
        local m = "walking"
        if not playerObj:isPlayerMoving() then m = "standing still"
        elseif playerObj:isRunning() or playerObj:isSprinting() then m = "running" end
        return true, m .. ", sneaking " .. tostring(playerObj:isSneaking()) .. ", outside " .. tostring(outside)
    end)

    Sense.light, Sense.lightIn, Sense.moon, Sense.weather, Sense.CONE_DOT, Sense.SIDE_DOT = keep[1], keep[2], keep[3], keep[4], keep[5], keep[6]
    Sense.skyFlashUntil, Sense.nowMs, flashUntil[k], Sense.worldAt = keep[7], keep[8], keep[9], nil
    Sense.resetLight()
    local verdict = "SIGHT TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

return Sense
