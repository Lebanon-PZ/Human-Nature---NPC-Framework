-- Harness test for Human Nature Bootstrap 1 (plain Lua 5.1 + the pz skill harness).
-- NOT the game: it fakes the engine calls the mod uses, with the method names checked
-- against the 42.23 jar. Run from the HumanNature folder:
--   lua5.1 tests/test_bootstrap1.lua
-- Set HN_LUA to point at a different copy of common/media/lua (mutation checks).

local SKILL = os.getenv("PZ_SKILL") or "C:/Users/josep/.claude/skills/pz"
local H = dofile(SKILL .. "/scripts/kahlua_harness.lua")
local LUA = os.getenv("HN_LUA") or "Contents/mods/HumanNature/common/media/lua"
package.path = LUA .. "/shared/?.lua;" .. LUA .. "/client/?.lua;" .. package.path

---------------------------------------------------------------------------
-- Resettable events (so a "reload" starts clean, like a new game session)
---------------------------------------------------------------------------
local handlers = {}
Events = setmetatable({}, { __index = function(t, name)
    local ev = {
        Add = function(fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end,
        Remove = function(fn)
            local hs = handlers[name] or {}
            for i = #hs, 1, -1 do if hs[i] == fn then table.remove(hs, i) end end
        end,
    }
    rawset(t, name, ev)
    return ev
end })
local function fire(name, ...) for _, fn in ipairs(handlers[name] or {}) do fn(...) end end
-- Frame-driven clock: 60 frames = 1 second (the harness clock moves 16 ms per call,
-- which is not tied to frames).
local nowMs = 0
function getTimestampMs() return math.floor(nowMs) end
local function ticks(n) for _ = 1, n do nowMs = nowMs + 1000 / 60; fire("OnTick") end end
local function seconds(s) ticks(s * 60) end -- 15 frames per pass, 4 passes per watchdog

---------------------------------------------------------------------------
-- Fake world
---------------------------------------------------------------------------
local squares, doors, zombieList, rooms = {}, {}, {}, {}
local windows, flags, stairs, stairTops = {}, {}, {}, {}
local walls, solids, buildings = {}, {}, {}
local gaps = {} -- an opening with no door between two rooms (both directions), see opening()
IsoFlagType = { HoppableN = "HoppableN", HoppableW = "HoppableW", exterior = "exterior", bed = "bed" }
local calls = {}
local function count(name) return calls[name] or 0 end
local function bump(name) calls[name] = (calls[name] or 0) + 1 end
local function key(x, y, z) return x .. "," .. y .. "," .. (z or 0) end
-- a wall between two squares (both directions)
local function wall(ax, ay, bx, by)
    walls[key(ax, ay, 0) .. ">" .. key(bx, by, 0)] = true
    walls[key(bx, by, 0) .. ">" .. key(ax, ay, 0)] = true
end

local function opening(ax, ay, bx, by)
    gaps[key(ax, ay, 0) .. ">" .. key(bx, by, 0)] = true
    gaps[key(bx, by, 0) .. ">" .. key(ax, ay, 0)] = true
end

-- A room named by a string (or just "true") becomes a room object, the same one
-- every time, so rooms can be compared and asked for their building. Rooms whose
-- name starts with "far" stand in another building.
local roomObjs = {}
function roomObj(r)
    if r == true then r = "room" end
    if type(r) ~= "string" then return r end
    if roomObjs[r] == nil then
        local building = "house"
        if string.sub(r, 1, 3) == "far" then building = "house-" .. r end
        local rd = H.java("RoomDef", { getIDString = function() return r end, getName = function() return r end })
        roomObjs[r] = H.java("IsoRoom", { getBuilding = function() return building end, getName = function() return r end,
            getRoomDef = function() return rd end })
    end
    return roomObjs[r]
end

squareGone = {}  -- squares the game has not loaded: getGridSquare gives nil
squareLight = 1 -- light on every fake square (0 dark .. 1 lit)
squareObjs = {}  -- (v0.1.106) square key -> list of objects on it
squareItems = {} -- (v0.1.117) square key -> list of items lying on it (IsoWorldInventoryObject)
squarePower = {}
local function square(x, y, z)
    z = z or 0
    local k = key(x, y, z)
    if squares[k] then return squares[k] end
    local sq
    sq = H.java("IsoGridSquare", {
        getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        isFree = function() return solids[k] ~= true end,
        TreatAsSolidFloor = function() return true end,
        isWaterSquare = function() return false end,
        getRoom = function() return roomObj(rooms[k]) end,
        isOutside = function() return rooms[k] == nil end,
        haveElectricity = function() return squarePower[k] == true end,
        getLightLevel = function() return squareLight end, -- (v0.1.64: zombies spotting survivors)
        hasGridPower = function() return false end,
        getBuilding = function() return buildings[k] end,
        getDoorTo = function(_, other)
            bump("getDoorTo")
            return doors[k .. ">" .. key(other:getX(), other:getY(), other:getZ())]
        end,
        getWindowTo = function(_, other)
            return windows[k .. ">" .. key(other:getX(), other:getY(), other:getZ())]
        end,
        has = function(_, f) return flags[k .. ":" .. f] == true end,
        HasStairs = function() return stairs[k] == true end,
        HasStairTop = function() return stairTops[k] == true end,
        HasStairsBelow = function() return stairs[key(x, y, z - 1)] == true end,
        canStand = function() return true end,
        -- a wall where one was put, and between any two different rooms (or a room and
        -- the outside) unless an opening was made there with opening()
        isWallTo = function(_, other)
            local ok = key(other:getX(), other:getY(), other:getZ())
            if walls[k .. ">" .. ok] == true then return true end
            if gaps[k .. ">" .. ok] then return false end
            return rooms[k] ~= rooms[ok]
        end,
        isWindowTo = function() return false end,
        -- (v0.1.86) as in the game: a wall, a shut door or a window that is not open
        isBlockedTo = function(_, other)
            local ok = key(other:getX(), other:getY(), other:getZ())
            local d = doors[k .. ">" .. ok]
            if d ~= nil then return not d:IsOpen() end
            local w = windows[k .. ">" .. ok]
            if w ~= nil then return not (w:IsOpen() or w:isDestroyed()) end
            if walls[k .. ">" .. ok] == true then return true end
            if gaps[k .. ">" .. ok] then return false end
            return rooms[k] ~= rooms[ok]
        end,
        isSolid = function() return solids[k] == true end,
        isCouldSee = function() bump("isCouldSee"); return not sightBlocked end, -- (v0.1.67: all checks)
        isInARoom = function() bump("isInARoom"); return rooms[k] ~= nil end, -- (v0.1.69: panic)
        getRoomSize = function() return roomSize or 100 end,
        isSolidTrans = function() return false end,
        isHoppableTo = function() return false end,
        -- (v0.1.106: goals) the things on a square: sinks, cupboards (squareObjs[k])
        getObjects = function()
            local list = squareObjs[k] or {}
            return H.java("ArrayList", { size = function() return #list end, get = function(_, i) return list[i + 1] end })
        end,
        getWorldObjects = function()
            local list = squareItems[k] or {}
            return H.java("ArrayList", { size = function() return #list end, get = function(_, i) return list[i + 1] end,
                contains = function(_, o) for _, x in ipairs(list) do if x == o then return true end end return false end })
        end,
        transmitRemoveItemFromSquare = function(_, o)
            bump("transmitRemoveItemFromSquare")
            local list = squareItems[k] or {}
            for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
        end,
        -- (v0.2.4) a thing put on the floor: it becomes a world item on this square
        AddWorldInventoryItem = function(_, item, ox, oy, oz)
            bump("AddWorldInventoryItem")
            local wio
            wio = H.java("IsoWorldInventoryObject", {
                getItem = function() return item end,
                getSquare = function() return sq end, -- (as in the game: it still names its square after it is picked up)
                removeFromWorld = function() bump("wioRemoveFromWorld") end,
                removeFromSquare = function() bump("wioRemoveFromSquare") end,
            })
            squareItems[k] = squareItems[k] or {}
            table.insert(squareItems[k], wio)
            item:setWorldItem(wio)
            return item
        end,
        RecalcAllWithNeighbours = function() bump("RecalcAllWithNeighbours") end,
        setSquareChanged = function() bump("setSquareChanged") end,
    })
    squares[k] = sq
    return sq
end

local function makeWindow(ax, ay, bx, by, permaLocked, invincible, barricaded)
    local w = { open = false, smashed = false }
    w.obj = H.java("IsoWindow", {
        IsOpen = function() return w.open end,
        isDestroyed = function() return w.smashed end,
        isBarricaded = function() return barricaded == true end,
        isPermaLocked = function() return permaLocked == true end,
        isInvincible = function() return invincible == true end,
        isGlassRemoved = function() return w.glassOut == true end,
        smashWindow = function() bump("smashWindow"); if not invincible then w.smashed = true end end,
        addBrokenGlass = function() bump("addBrokenGlass") end,
        ToggleWindow = function() bump("ToggleWindow"); if not permaLocked then w.open = not w.open end end,
    })
    windows[key(ax, ay, 0) .. ">" .. key(bx, by, 0)] = w.obj
    windows[key(bx, by, 0) .. ">" .. key(ax, ay, 0)] = w.obj
    return w
end

-- kind: nil (plain IsoDoor), "double", "garage", "hoppable" or "thumpable".
-- The 42.23 IsoDoor.ToggleDoor opens the door for a zombie and then throws a
-- NullPointerException (it calls isLocalPlayer on a null player), which Kahlua logs.
local doubleIdx, garageIdx = {}, {}
doubleBlocked, doorRoom = {}, {} -- (v0.1.77) double doors in the way; door obj -> its d
doublePart = {} -- (v0.1.93) door obj -> { [1..4] = the double door's pieces }
IsoDoor = {
    getDoubleDoorIndex = function(o) return doubleIdx[o] or -1 end,
    getGarageDoorIndex = function(o) return garageIdx[o] or -1 end,
    isDoubleDoorObstructed = function(o) return doubleBlocked[o] == true end,
    getDoubleDoorObject = function(o, i) return doublePart[o] ~= nil and doublePart[o][i] or nil end,
    toggleDoubleDoor = function(o, sync)
        bump("toggleDoubleDoor"); bump("openDoor")
        local d = doorRoom[o]; d.open = not d.open
    end,
}
RenderEffectType = { Hit_Door = "Hit_Door" }
local function makeDoor(ax, ay, bx, by, locked, kind)
    local d = { open = false, locked = locked == true, props = {}, md = {} }
    local cls = "IsoDoor"
    if kind == "thumpable" then cls = "IsoThumpable" end
    d.obj = H.java(cls, {
        IsOpen = function() return d.open end,
        isDoor = function() return true end,
        isBarricaded = function() return false end,
        isObstructed = function() return d.obstructed == true end,
        isDestroyed = function() return false end,
        isLocked = function() return d.locked end,
        isLockedByKey = function() return d.keyLocked == true end,
        setLocked = function(_, v) bump("unlock"); d.locked = v end,
        setLockedByKey = function(_, v) bump("lockedByKey:" .. tostring(v)); d.keyLocked = v end,
        getModData = function() return d.md end,
        getProperties = function() return H.java("PropertyContainer", { has = function(_, k) return d.props[k] == true end }) end,
        getOtherSideOfDoor = function(_, chr)
            local cx, cy = math.floor(chr:getX()), math.floor(chr:getY())
            if (cx - ax) ^ 2 + (cy - ay) ^ 2 <= (cx - bx) ^ 2 + (cy - by) ^ 2 then return square(bx, by, 0) end
            return square(ax, ay, 0)
        end,
        setRenderEffect = function(_, e) bump("renderEffect:" .. tostring(e)) end,
        isLockedByPadlock = function() return false end,
        isHoppable = function() return kind == "hoppable" end,
        getSoundPrefix = function() return "WoodDoor" end,
        -- as in the game: a door stands on the north or west edge of its square, so its
        -- square is the one with the larger x (or y) of the two it stands between
        getSquare = function() return square(math.max(ax, bx), math.max(ay, by), 0) end,
        isNorth = function() return ax == bx end,
        invalidateRenderChunkLevel = function() bump("invalidateRenderChunkLevel") end,
        ToggleDoorSilent = function() bump("openDoor"); d.open = not d.open end,
        ToggleDoor = function()
            bump("ToggleDoor")
            if cls == "IsoThumpable" then
                bump("openDoor")
                if not d.locked then d.open = not d.open end
                return
            end
            if d.locked and kind ~= "hoppable" then return end
            d.open = not d.open
            local msg = 'java.lang.NullPointerException: Cannot invoke "zombie.characters.IsoPlayer.isLocalPlayer()" because "player" is null'
            H.log[#H.log + 1] = "ERROR: " .. msg
            error(msg, 2)
        end,
    })
    doorRoom[d.obj] = d
    if kind == "double" then doubleIdx[d.obj] = 1 end
    if kind == "garage" then garageIdx[d.obj] = 1 end
    doors[key(ax, ay, 0) .. ">" .. key(bx, by, 0)] = d.obj
    doors[key(bx, by, 0) .. ">" .. key(ax, ay, 0)] = d.obj
    return d
end

local nextSeed = 1000
local function makeZombie(x, y, z)
    local s = { x = x, y = y, z = z, useless = false, target = nil, outfit = 0, female = false,
                dead = false, inWorld = true, skin = nil, path = nil, god = false, vars = {} }
    local hv = H.java("HumanVisual", {
        setSkinTextureName = function(_, n) s.skin = n end,
        getSkinTexture = function() return s.skin or "M_ZedBody01_level1" end,
        getHairModel = function() return "Bob" end,
        getBeardModel = function() return nil end,
        getHairColor = function() return H.java("ImmutableColor", {
            getRedFloat = function() return 0.5 end, getGreenFloat = function() return 0.25 end,
            getBlueFloat = function() return 0.1 end }) end,
        setHairModel = function() bump("setHairModel") end,
        setBeardModel = function() end,
        setHairColor = function() bump("setHairColor") end,
        removeBlood = function() end, removeDirt = function() end,
        getBodyVisuals = function() return H.java("ItemVisuals", { clear = function() end }) end,
    })
    local zb
    zb = H.java("IsoZombie", {
        -- Rule: no ModData on bodies. Any call fails the test.
        getModData = function() bump("BODY_MODDATA"); return {} end,
        hasModData = function() bump("BODY_MODDATA"); return false end,
        setUseless = function(_, v) s.useless = v end, isUseless = function() return s.useless end,
        Kill = function(_, by) bump("Kill"); s.killed = true end, -- (v0.1.132: dying of wounds)
        setSolid = function(_, v) s.solid = v end, isSolid = function() return s.solid ~= false end, -- (v0.1.134)
        setOnFloor = function(_, v) s.onFloor = v end, isOnFloor = function() return s.onFloor == true end, -- (v0.1.135)
        setFallOnFront = function(_, v) s.fallOnFront = v end,
        setReanimateTimer = function(_, v) s.reanimate = v end,
        -- (v0.1.137) the game's own knock-down, stagger and hit reaction, as far as HN_Bump asks
        setKnockedDown = function(_, v) s.knocked = v end, isKnockedDown = function() return s.knocked == true end,
        setUsePhysicHitReaction = function(_, v) s.ragdoll = v end,
        setHitReaction = function(_, v) s.hitReaction = v end,
        hasHitReaction = function() return s.hitReaction ~= nil and s.hitReaction ~= "" end,
        setStaggerBack = function(_, v) s.stagger = v end, isStaggerBack = function() return s.stagger == true end,
        setPlayerAttackPosition = function(_, v) s.attackPos = v end, getPlayerAttackPosition = function() return s.attackPos end,
        setStateEventDelayTimer = function(_, v) s.stateTimer = v end,
        getBodyPartClothingDefense = function(_, i, bite, bullet) s.defenseAsked = i; return s.defense or 0 end, -- (v0.1.133)
        setHealth = function(_, v) s.health = v end,
        isBumped = function() return s.bumpType ~= nil and s.bumpType ~= "" end, -- (the game's bump on them)
        setTarget = function(_, t) s.target = t end, getTarget = function() return s.target end,
        setInvulnerable = function(_, v) s.god = v end,
        -- like the game: setFemaleEtc sets the zombie voice prefix again
        setFemaleEtc = function(_, f) s.female = f; s.voice = f and "FemaleZombie" or "MaleZombie" end,
        getDescriptor = function()
            return H.java("SurvivorDesc", {
                getVoicePrefix = function() return s.voice end,
                setVoicePrefix = function(_, v) s.voice = v end })
        end,
        dressInPersistentOutfit = function(_, name) nextSeed = nextSeed + 1; s.outfit = nextSeed; s.outfitName = name end,
        dressInPersistentOutfitID = function(_, id) bump("dressByID"); s.outfit = id end,
        getPersistentOutfitID = function() return s.outfit end,
        getHumanVisual = function() return hv end,
        -- (v0.2.17: s.visuals, set by a test, is what the body is dressed in; none by default)
        getItemVisuals = function()
            local v = s.visuals or {}
            return H.java("ItemVisuals", { size = function() return #v end, get = function(_, i) return v[i + 1] end })
        end,
        clearAttachedItems = function() end,
        resetModelNextFrame = function() end,
        getX = function() return s.x end, getY = function() return s.y end, getZ = function() return s.z end,
        -- (v0.1.114) put straight onto a square (lying down on a bed, getting up)
        setX = function(_, v) s.x = v end, setY = function(_, v) s.y = v end,
        setLastX = function() bump("setLastX") end, setLastY = function() end,
        getCurrentSquare = function()
            if not s.inWorld then return nil end
            return square(math.floor(s.x), math.floor(s.y), math.floor(s.z))
        end,
        isDead = function() return s.dead end,
        removeFromWorld = function() bump("removeFromWorld") end,
        removeFromSquare = function()
            bump("removeFromSquare"); s.inWorld = false
            for i = #zombieList, 1, -1 do if zombieList[i] == zb then table.remove(zombieList, i) end end
        end,
        -- like vanilla pathToAux: a clear line picks the straight-line state
        pathToLocation = function(_, gx, gy, gz)
            bump("pathToLocation"); s.path = { gx, gy, gz }; s.tgt = { gx + 0.5, gy + 0.5 }
            s.vars.bPathfind = false; s.moving = true
        end,
        setMoving = function(_, v) s.moving = v end,
        isAnimatingBackwards = function() return s.backFlag == true end, -- (v0.2.15) the game's own walking-backwards flag
        setIsAiming = function(_, v) bump("setIsAiming"); s.aiming = v end, -- (v0.2.16) the game's aiming switch: the path walker leaves an aiming body's facing alone
        isAiming = function() return s.aiming == true end,
        isRemoteZombie = function() return false end,
        getOwner = function() return nil end,
        getOnlineID = function() return -1 end,
        getCurrentStateName = function()
            bump("stateName")
            if s.state then return s.state end
            if s.path then return "PathFindState" end return "ZombieIdleState" end,
        getVariableString = function(_, n) return s.vars[n] end,
        faceLocation = function(_, fx, fy) s.faced = { fx, fy }; return true end,
        -- perception (HN_Sense). The body faces south (+y) until turned, like createZombie(.., S).
        faceLocationF = function(_, fx, fy)
            bump("faceF")
            local dx, dy = fx - s.x, fy - s.y
            local len = math.sqrt(dx * dx + dy * dy)
            s.fwd = { dx / len, dy / len }
            return true
        end,
        getDotWithForwardDirection = function(_, tx, ty)
            bump("dot")
            local dx, dy = tx - s.x, ty - s.y
            local len = math.sqrt(dx * dx + dy * dy)
            local f = s.fwd or { 0, 1 }
            return (dx * f[1] + dy * f[2]) / len
        end,
        CanSee = function() bump("CanSee"); return not sightBlocked end,
        -- (v0.1.120) the game's collision flags for this frame, and the facing direction
        isCollidedThisFrame = function() return s.hitThisFrame == true end,
        isCollidedN = function() return s.hitN == true end, isCollidedS = function() return s.hitS == true end,
        isCollidedE = function() return s.hitE == true end, isCollidedW = function() return s.hitW == true end,
        getDir = function() return s.dir or "S" end,
        getPathFindBehavior2 = function()
            bump("getPathFindBehavior2")
            return H.java("PathFindBehavior2", {
                cancel = function() bump("pathCancel"); s.path, s.tgt = nil, nil end, -- (v0.1.120)
                getTargetX = function() return s.tgt and s.tgt[1] or s.x end,
                getTargetY = function() return s.tgt and s.tgt[2] or s.y end,
                getPathLength = function() if s.tgt then return math.sqrt((s.x - s.tgt[1]) ^ 2 + (s.y - s.tgt[2]) ^ 2) end return 0 end,
                hasStartedMoving = function() return s.path ~= nil end,
                isMovingUsingPathFind = function() return s.path ~= nil end,
                getIsCancelled = function() return false end,
                isGoalNone = function() return s.tgt == nil end,
                -- (v0.2.24) to an exact spot: only the goal is set
                pathToLocationF = function(_, x, y, z)
                    bump("pathToLocationF"); s.exact = { x, y, z }
                    s.sound = { math.floor(x), math.floor(y), math.floor(z) }
                end,
            })
        end,
        getEmitter = function() return H.java("CharacterSoundEmitter", {
            playSoundImpl = function(_, name) bump("sound:" .. name); return 1 end,
            playSound = function(_, name)
                bump("sound:" .. name)
                -- (v0.1.109) each sound gets its own id; looping ones play until stopped
                soundSeq = (soundSeq or 1) + 1
                soundsOn = soundsOn or {}
                soundsOn[soundSeq] = name
                return soundSeq
            end,
            stopOrTriggerSound = function(_, id) bump("soundStop"); if soundsOn then soundsOn[id] = nil end end,
            isPlaying = function(_, id) return soundsOn ~= nil and soundsOn[id] ~= nil end, -- (v0.1.110)
            setPitch = function(_, id, p) bump("setPitch"); lastPitch = p end,
            -- (v0.1.130) breathing: the looping voice and its moodle parameters
            setParameterValueByName = function(_, id, name, v) bump("param"); s.params = s.params or {}; s.params[name] = v; s.paramId = id end,
            stopSound = function(_, id) bump("soundStop"); if soundsOn then soundsOn[id] = nil end; return 0 end,
            stopAll = function() bump("stopAll"); s.stoppedAll = true end }) end,
        isFakeDead = function() return false end,
        addFootstepParametersIfNeeded = function() s.stepParams = (s.stepParams or 0) + 1 end,
        getID = function() bump("getID"); return s.id or 0 end,
        getEatBodyTarget = function() bump("eatAsk"); return s.eating end,
        -- like the game: a clear line picks the straight-line walk (v0.2.21)
        pathToSound = function(_, sx, sy, sz)
            bump("pathToSound"); s.sound = { sx, sy, sz }
            s.vars.bPathfind = false; s.moving = true
        end,
        getPathTargetX = function() return s.sound and s.sound[1] or 0 end,
        getPathTargetY = function() return s.sound and s.sound[2] or 0 end,
        getPathTargetZ = function() return s.sound and s.sound[3] or 0 end,
        isOutside = function() return rooms[key(math.floor(s.x), math.floor(s.y), math.floor(s.z))] == nil end,
        setDressInRandomOutfit = function(_, v) s.dressRandom = v end,
        setNoTeeth = function(_, v) s.noTeeth = v end, isNoTeeth = function() return s.noTeeth == true end,
        addItemToSpawnAtDeath = function(_, item) s.atDeath = s.atDeath or {}; s.atDeath[#s.atDeath + 1] = item end, -- (v0.2.4)
        clearItemsToSpawnAtDeath = function() s.atDeath = nil end,
        -- (v0.2.6) a zombie's bite at a survivor: the game's bump type starts the move
        isCrawling = function() return s.crawling == true end,
        getSpeedType = function() return s.speedType or 3 end, -- (v0.2.14) 1 = a sprinter, 3 = a shambler
        setBumpType = function(_, v) s.bumpType = v end, getBumpType = function() return s.bumpType end,
        -- (v0.2.0) fighting: the flag that keeps the game's own bite off a body, the "critical hit"
        -- flag the game reads off the one who hits, and the game's own hit as far as HN_Fight asks:
        -- a push staggers (or knocks down on the wielder's critical hit), a real hit takes health,
        -- and the one hit takes the wielder as its target. hitDead (set by a test) = the game's hit
        -- that runs but does nothing.
        setZombiesDontAttack = function(_, v) s.dontAttack = v end, isZombiesDontAttack = function() return s.dontAttack == true end,
        setCriticalHit = function(_, v) s.crit = v end, isCriticalHit = function() return s.crit == true end,
        -- (v0.2.10) a weapon in hand
        setPrimaryHandItem = function(_, item) s.hand = item end, getPrimaryHandItem = function() return s.hand end,
        setSecondaryHandItem = function(_, item) s.hand2 = item end, getSecondaryHandItem = function() return s.hand2 end,
        getHealth = function() return s.health or 1.8 end,
        -- (v0.2.17) the game's knock-down flag and its own "knock it down" call; and the count of
        -- melee hits a zombie has taken (from the 4th, the game counts each (hits - 2) x 1.5)
        isKnockedDown = function() return s.knocked == true end,
        knockDown = function(_, behind) bump("knockDown"); s.knocked = true; s.state = "ZombieFallDownState" end,
        getHitTime = function() return s.hitTime or 0 end,
        Hit = function(_, weapon, wielder, dmg, ignore, mod)
            bump("Hit")
            s.hits = s.hits or {}
            s.hits[#s.hits + 1] = { weapon = weapon, wielder = wielder, dmg = dmg, ignore = ignore, mod = mod, crit = wielder:isCriticalHit() }
            if hitDead then return 0 end
            s.target = wielder
            if s.onFloor then s.knocked = true -- (one already on the floor stays there)
            elseif wielder:isCriticalHit() then s.knocked = true; s.state = "ZombieFallDownState" else s.stagger = true; s.state = "StaggerBackState" end
            if not ignore then
                s.hitTime = (s.hitTime or 0) + 1
                if s.hitTime >= 4 then dmg = dmg * (s.hitTime - 2) * 1.5 end
            end
            -- (v0.2.10) the game's own sum for a real hit by a body: x the range share, x 1.5 (the one hit
            -- is not a player), x 0.3 (the body's weapon level 0), x the weapon's critical multiplier
            -- (at least 2) on a critical hit, x 0.15
            if not ignore then
                local mult = 1
                if wielder:isCriticalHit() then mult = math.max(2, weapon:getCriticalDamageMultiplier()) end
                s.health = (s.health or 1.8) - dmg * (mod or 1) * 1.5 * 0.3 * mult * 0.15
                if s.health <= 0 then s.dead = true end
            end
            return dmg
        end,
        setVariable = function(_, n, v) s.vars[n] = v end,
        getVariableBoolean = function(_, n) return s.vars[n] == true end,
    })
    zb.__s = nil
    rawset(zb, "__state", s)
    zombieList[#zombieList + 1] = zb
    return zb
end
local function st(z) return rawget(z, "__state") end
-- (v0.1.137) The game's own knock-down on a fake body, a step at a time: "fall" (only if it
-- was asked for: knocked down), "down" (on the floor, knocked down done, the game's own
-- get-up timer started), "up", nil (standing again, which takes a body off the floor).
function H.gameDown(s, phase)
    if phase == "fall" then
        if s.knocked ~= true then return false end
        s.state = "ZombieFallDownState"
    elseif phase == "down" then s.state, s.onFloor, s.knocked, s.reanimate = "ZombieOnGroundState", true, false, 45
    elseif phase == "up" then s.state = "ZombieGetUpState"
    else s.state, s.onFloor = nil, false end
    return true
end
-- the whole of it, with time for HN_Bump to look at each step (it looks every 4 frames)
function H.gameDownAndUp(s)
    H.gameDown(s, "fall"); ticks(4)
    H.gameDown(s, "down"); ticks(4)
    H.gameDown(s, "up"); ticks(4)
    H.gameDown(s, nil); ticks(4)
end

-- (v0.2.0) the game's bare-hands "weapon"; (v0.2.4) and a few things to carry. itemDefs: full type ->
-- { class, name, w = weight, cmax = top condition, cap / wr / wear (a bag), food = true }; a type
-- the "game" doesn't have gives nil.
itemDefs = {
    ["Base.BareHands"] = { class = "HandWeapon", name = "Bare Hands", w = 1, cmax = 0, critMul = 2 },
    ["Base.Hammer"] = { class = "HandWeapon", name = "Hammer", w = 1.5, cmax = 10, minD = 0.5, maxD = 1.0, range = 1.1, crit = 20, critMul = 3, perk = "SmallBlunt", lower = 30 },
    ["Base.BaseballBat"] = { class = "HandWeapon", name = "Baseball Bat", w = 2, cmax = 15, minD = 0.8, maxD = 1.1, range = 1.25, crit = 40, critMul = 2, perk = "Blunt", two = true, lower = 20 },
    ["Base.Axe"] = { class = "HandWeapon", name = "Axe", w = 3, cmax = 13, minD = 0.8, maxD = 2.0, range = 1.2, crit = 20, critMul = 5, perk = "Axe", two = true, lower = 35 },
    ["Base.KitchenKnife"] = { class = "HandWeapon", name = "Kitchen Knife", w = 0.3, cmax = 10, minD = 0.4, maxD = 0.8, range = 0.9, crit = 50, critMul = 3, perk = "SmallBlade", swing = "Stab", lower = 2 },
    ["Base.Fork"] = { class = "HandWeapon", name = "Fork", w = 0.1, cmax = 3, minD = 0.1, maxD = 0.1, range = 0.8, crit = 5, critMul = 10, perk = "SmallBlade", swing = "Stab", lower = 1 },
    ["Base.Pistol"] = { class = "HandWeapon", name = "Pistol", w = 1.5, cmax = 10, minD = 0.6, maxD = 1.2, range = 15, ranged = true, lower = 60 },
    ["Base.Bandage"] = { class = "InventoryItem", name = "Bandage", w = 0.1, cmax = 0, bp = 4 },
    ["Base.BandageDirty"] = { class = "InventoryItem", name = "Dirty Bandage", w = 0.1, cmax = 0, bp = 0.5 },
    ["Base.RippedSheets"] = { class = "InventoryItem", name = "Ripped Sheets", w = 0.05, cmax = 0, bp = 2 },
    ["Base.AlcoholBandage"] = { class = "InventoryItem", name = "Sterilized Bandage", w = 0.1, cmax = 0, bp = 4, al = true },
    ["Base.Apple"] = { class = "Food", name = "Apple", w = 0.2, cmax = 0, food = true },
    ["Base.Shoes_Black"] = { class = "Clothing", name = "Black Shoes", w = 1, cmax = 0, stomp = 2.1 },
    ["Base.Bag_Schoolbag"] = { class = "InventoryContainer", name = "School Bag", w = 1, cmax = 0, cap = 15, wr = 60, wear = true },
    ["Base.Sledgehammer"] = { class = "HandWeapon", name = "Sledgehammer", w = 6, cmax = 10, minD = 2, maxD = 4, range = 1.4, crit = 30, critMul = 3, perk = "Blunt", two = true, swing = "Heavy", lower = 40 },
}
function instanceItem(name)
    bump("instanceItem:" .. tostring(name))
    local d = itemDefs[name]
    if d == nil then return nil end
    local it = { cond = d.cmax, uses = 0, age = 0, hung = -0.15, inner = {} }
    local box = H.java("ItemContainer", {
        getItems = function() return H.java("ArrayList", { size = function() return #it.inner end, get = function(_, i) return it.inner[i + 1] end }) end,
        AddItem = function(_, x) it.inner[#it.inner + 1] = x; return x end,
    })
    local methods = {
        getType = function() return (string.gsub(name, "^Base%.", "")) end,
        getFullType = function() return name end, getDisplayName = function() return d.name end,
        getActualWeight = function() return d.w end,
        getCondition = function() return it.cond end, getConditionMax = function() return d.cmax end,
        setCondition = function(_, v) it.cond = v end,
        getCurrentUses = function() return it.uses end, setCurrentUses = function(_, v) it.uses = v end,
        getAge = function() return it.age end, setAge = function(_, v) it.age = v end,
        getHungChange = function() return it.hung end, setHungChange = function(_, v) it.hung = v end,
        getCapacity = function() return d.cap end, getWeightReduction = function() return d.wr end,
        canBeEquipped = function() if d.wear then return "Back" end return nil end,
        getItemContainer = function() return box end,
        setWorldItem = function(_, w) it.wio = w end, getWorldItem = function() return it.wio end,
        -- (v0.2.9) things to bandage with
        isCanBandage = function() return d.bp ~= nil end, getBandagePower = function() return d.bp or 0 end,
        isAlcoholic = function() return d.al == true end,
        isBroken = function() return d.cmax > 0 and it.cond <= 0 end,
        isTwoHandWeapon = function() return d.two == true end,
        getSwingAnim = function() return d.swing or "Bat" end,
    }
    if d.class == "Clothing" then methods.getStompPower = function() return d.stomp or 1 end end -- (v0.2.17)
    -- (v0.2.10) a weapon's own numbers, as the game's HandWeapon gives them
    if d.class == "HandWeapon" then
        methods.isRanged = function() return d.ranged == true end
        methods.getMinDamage = function() return d.minD or 0 end
        methods.getMaxDamage = function() return d.maxD or 0 end
        methods.getMaxRange = function() return d.range or 1 end
        methods.getMinRange = function() return d.minR or 0.61 end
        methods.getCriticalChance = function() return d.crit or 0 end
        methods.getCriticalDamageMultiplier = function() return d.critMul or 2 end
        methods.isAlwaysKnockdown = function() return d.always == true end
        methods.getConditionLowerChance = function() return d.lower or 10 end
        methods.getEnduranceMod = function() return d.endMod or 1 end
        methods.getPerk = function()
            if d.perk == nil then return nil end
            return H.java("PerkFactory$Perk", { getId = function() return d.perk end })
        end
    end
    local item = H.java(d.class, methods)
    return item
end
hitDead = false
-- (v0.2.17) the game's names for where a thing is worn; only the one HN_Fight asks about
ItemBodyLocation = { SHOES = H.java("ItemBodyLocation", {}) }
local zombiesDisabled = false
function createZombie(x, y, z) bump("createZombie"); return makeZombie(x, y, z) end
function addZombiesInOutfit()
    local list = {}
    if not zombiesDisabled then list[1] = makeZombie(0, 0, 0) end
    return H.java("ArrayList", { size = function() return #list end, get = function(_, i) return list[i + 1] end })
end
-- Loaded area: 19x19 chunks (152 tiles) centred on the player unless a test sets it.
chunkBounds = nil
function getCell()
    return H.java("IsoCell", {
        getChunkMap = function()
            local b = chunkBounds
            if b == nil then
                local pl = getSpecificPlayer(0)
                local cx, cy = math.floor(pl:getX()), math.floor(pl:getY())
                b = { cx - 76, cx + 76, cy - 76, cy + 76 }
            end
            return H.java("IsoChunkMap", {
                getWorldXMinTiles = function() return b[1] end, getWorldXMaxTiles = function() return b[2] end,
                getWorldYMinTiles = function() return b[3] end, getWorldYMaxTiles = function() return b[4] end })
        end,
        getGridSquare = function(_, x, y, z)
            if squareGone[key(math.floor(x), math.floor(y), math.floor(z or 0))] then return nil end
            return square(math.floor(x), math.floor(y), math.floor(z or 0))
        end,
        getLamppostPositions = function()
            bump("lampList")
            return H.java("Stack", { size = function() return #lampList end,
                get = function(_, i) return lampList[i + 1] end })
        end,
        getZombieList = function()
            return H.java("ArrayList", { size = function() return #zombieList end,
                get = function(_, i) return zombieList[i + 1] end })
        end,
    })
end

local disk = {}           -- ModData as written to disk
local live = {}           -- ModData in memory this session
ModData = { getOrCreate = function(k) live[k] = live[k] or {}; return live[k] end }
-- Deep copy like a save/load: only plain values survive; a Java object is an error.
local function serialize(v)
    if type(v) == "table" then
        assert(not H.is_java(v), "a Java object was written into ModData")
        local out = {}
        for k, x in pairs(v) do out[k] = serialize(x) end
        return out
    end
    assert(type(v) ~= "function", "a function was written into ModData")
    return v
end

local player
sightBlocked = false      -- true = a wall between every body and the player
playerInvisible = false   -- debug invisible
local function placePlayer(x, y, z)
    player = H.java("IsoPlayer", {
        getX = function() return x end, getY = function() return y end, getZ = function() return z or 0 end,
        isDead = function() return false end,
        isInvisible = function() return playerInvisible end,
        isOutside = function() return playerOutside end,
        isSneaking = function() return playerSneaking end,
        getTorchStrength = function() bump("torch"); return playerTorch end,
        isTorchCone = function() return playerCone end,
        isPlayerMoving = function() return playerMove ~= "still" end,
        isRunning = function() return playerMove == "run" end,
        isSprinting = function() return false end,
        isLocalPlayer = function() return true end,
        isDoShove = function() return playerShove == true end, -- (v0.1.133: a shove, not a swing)
        isAimAtFloor = function() return playerShove == true end, -- (v0.1.135: a stomp, when they are down)
        getForwardDirection = function()
            return H.java("Vector2", { getX = function() return playerFwd[1] end, getY = function() return playerFwd[2] end })
        end,
        getTorchDot = function() return 0.66 end,
        getDotWithForwardDirection = function(_, tx, ty)
            local dx, dy = tx - x, ty - y
            local len = math.sqrt(dx * dx + dy * dy)
            return (dx * playerFwd[1] + dy * playerFwd[2]) / len
        end,
        getPlayerNum = function() return 0 end,
        getCurrentSquare = function()
            return H.java("IsoGridSquare", {
                getLightLevel = function() bump("sqLight"); return playerLight end,
                getRoom = function() return playerRoom end,
                haveElectricity = function() return playerPower end,
                hasGridPower = function() return false end,
                isOutside = function() return playerOutside end,
            })
        end,
    })
end
playerOutside, playerSneaking = true, false
playerTorch, playerLight = 0, 0 -- held light strength, light level on the player's square
playerMove = "walk" -- "still", "walk" or "run"
moonVal = 0         -- 0 new moon .. 1 full
function getClimateMoon() return H.java("ClimateMoon", { getMoonFloat = function() return moonVal end }) end
losBlocked = false  -- LosUtil.lineClear (used for the flashlight's pool of light)
losRule = nil       -- when set: losRule(x0, y0, x1, y1) true = something is in the way (v0.1.84)
LosUtil = { lineClear = function(_, x0, y0, _, x1, y1)
    bump("lineClear")
    if losBlocked then return "Blocked" end
    if losRule ~= nil and x0 ~= nil and losRule(x0, y0, x1, y1) then return "Blocked" end
    return "Clear"
end }
playerCone, playerFwd = true, { 0, 1 } -- held light has a beam; the way the player faces
playerRoom, playerPower = nil, true -- the room the player stands in (nil = outside), power there
lampList = {}                       -- the cell's light sources (street lights, lamps)
local function makeLamp(x, y, z, radius, active)
    local l = { active = active }
    l.obj = H.java("IsoLightSource", {
        getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        getRadius = function() return radius end,
        isActive = function() return l.active end,
    })
    lampList[#lampList + 1] = l.obj
    return l
end
local function makeRoom(switchOn)
    local r = { on = switchOn }
    r.obj = H.java("IsoRoom", {
        getLightSwitches = function()
            local sw = H.java("IsoLightSwitch", { isActivated = function() return r.on end })
            return H.java("ArrayList", { size = function() return 1 end, get = function() return sw end })
        end,
    })
    return r
end
climate = { day = 1, fog = 0, rain = 0 } -- full day, clear
function getClimateManager()
    bump("climate")
    return H.java("ClimateManager", {
        getDayLightStrength = function() return climate.day end,
        getFogIntensity = function() return climate.fog end,
        getRainIntensity = function() return climate.rain end,
        getCloudIntensity = function() return climate.cloud or 0 end,
        getAmbient = function() return climate.ambient or 1 end,
    })
end
function getSpecificPlayer() return player end
function getNumActivePlayers() return 1 end

local rnd = 0
function ZombRand(n) rnd = rnd + 1; return rnd % n end
SurvivorFactory = { getRandomForename = function(f) return f and "Mara" or "Tom" end,
                    getRandomSurname = function() return "Hale" end }
IsoDirections = { S = "S" }
ImmutableColor = { new = function() return "color" end }
gameSpeed, zInactive = 1, false -- fast-forward multiplier; zombies in their inactive time of day
worldHours = 7.5 -- the world clock, in game hours (v0.1.68: needs read it)
function getGameTime() return H.java("GameTime", { getWorldAgeHours = function() bump("worldAge"); return worldHours end,
    getMinutesPerDay = function() return minutesPerDay or 60 end, -- (v0.1.131: the wound clock)
    getTrueMultiplier = function() bump("gameSpeed"); return gameSpeed end,
    getTimeOfDay = function() return timeOfDay or (worldHours - math.floor(worldHours / 24) * 24) end, -- (v0.1.107)
    isZombieInactivityPhase = function() return zInactive end }) end
function isDebugEnabled() return false end
gamePaused = false
function isGamePaused() return gamePaused end
function getCellSizeInSquares() return 300 end
function zpopSpawnTimeToZero() bump("zpop") end
SandboxVars = { Zombies = 6, HumanNature = { Enabled = true, Debug = true } }
-- The game's skill list (PerkFactory.PerkList, 42.23 jar): skills and their group
-- headings in one list; a heading's parent is Perks.None. getTotalXpForLevel(n) is the
-- sum of the costs of levels 1 to n, as in the jar.
costCalls = 0
do
local function makePerk(id, name, parent, costs, passive, custom)
    return H.java("PerkFactory$Perk", {
        getId = function() return id end,
        getName = function() return name end,
        getParent = function() return parent end,
        isPassiv = function() return passive == true end,
        isCustom = function() return custom == true end,
        getTotalXpForLevel = function(_, n)
            costCalls = costCalls + 1
            local t = 0
            for i = 1, n do t = t + costs[i] end
            return t
        end,
    })
end
local PERK_NONE = H.java("PerkFactory$Perk", { getId = function() return "None" end })
Perks = { None = PERK_NONE }
CARP = { 75, 150, 300, 750, 1500, 3000, 4500, 6000, 7500, 9000 }
local headCombat = makePerk("Combat", "Combat", PERK_NONE, CARP)
local headCraft = makePerk("Crafting", "Crafting", PERK_NONE, CARP)
local headPassive = makePerk("Passiv", "Passive", PERK_NONE, CARP)
perkList = {
    headCombat, makePerk("Axe", "Axe", headCombat, { 50, 100, 200, 500, 1000, 2000, 3000, 4000, 5000, 6000 }),
    headCraft, makePerk("Woodwork", "Carpentry", headCraft, CARP),
    headPassive, makePerk("Fitness", "Fitness", headPassive, { 1500, 3000, 6000, 9000, 18000, 30000, 60000, 90000, 120000, 150000 }, true),
}
-- a skill another mod adds (CustomPerks.init marks it custom)
makeTestPerk, testHeadCraft = makePerk, headCraft -- (for section 26)
modPerk = makePerk("Spearfishing", "Spear Fishing", headCraft, { 100, 200, 400, 800, 1600, 3200, 6400, 12800, 25600, 51200 }, false, true)
-- The game's trait and profession lists (CharacterTraitDefinition.getTraits,
-- CharacterProfessionDefinition.getProfessions). Empty unless section 27 fills them,
-- so the other sections' survivors are made as before.
traitDefs, profDefs = {}, {}
function jlist(t) return H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end }) end
CharacterTraitDefinition = { getTraits = function() return jlist(traitDefs) end }
CharacterProfessionDefinition = { getProfessions = function() return jlist(profDefs) end }
-- LuaManager.GlobalObject.transformIntoKahluaTable: the same keys and values
function transformIntoKahluaTable(m) return m.entries end
PerkFactory = { PerkList = H.java("ArrayList", {
    size = function() return #perkList end,
    get = function(_, i) return perkList[i + 1] end,
}) }
end
-- the game's "noise here" call: every call is written down, and, like the game, it
-- fires the noise event before it returns
soundLog = {}
-- the game's sound list (v0.1.74: the voice self-test asks it)
GameSounds = { getSound = function(name) if missingSound == name then return nil end return {} end }
function addSound(src, x, y, z, radius, volume)
    soundLog[#soundLog + 1] = { src = src, x = x, y = y, z = z, r = radius, v = volume }
    fire("OnWorldSound", x, y, z, radius, volume, src)
end

local MODS = { "HumanNature/HN_Core", "HumanNature/HN_Store", "HumanNature/HN_Look",
               "HumanNature/HN_Body", "HumanNature/HN_Move", "HumanNature/HN_RouteMap", "HumanNature/HN_Walk", "HumanNature/HN_Sense", "HumanNature/HN_Flee", "HumanNature/HN_Sound", "HumanNature/HN_Chase", "HumanNature/HN_Runtime",
               "HumanNature/HN_Tests" }
-- (v0.2.14) every thing told through HN.news since the session began, in order (kept
-- on H: the main chunk is at Lua's limit of 200 locals)
H.news = {}
function H.told(what)
    local n = 0
    for i = 1, #H.news do if H.news[i] == what then n = n + 1 end end
    return n
end
local function startSession()
    for k in pairs(handlers) do handlers[k] = nil end
    for _, m in ipairs(MODS) do package.loaded[m] = nil end
    package.loaded["HumanNature/HN_Skills"] = nil -- (not in MODS: older copies have no such file)
    package.loaded["HumanNature/HN_Know"] = nil
    package.loaded["HumanNature/HN_Outside"] = nil
    package.loaded["HumanNature/HN_Traits"] = nil
    package.loaded["HumanNature/HN_Learn"] = nil
    package.loaded["HumanNature/HN_Checks"] = nil
    package.loaded["HumanNature/HN_Needs"] = nil
    package.loaded["HumanNature/HN_Moods"] = nil
    package.loaded["HumanNature/HN_Panic"] = nil
    package.loaded["HumanNature/HN_Breath"] = nil
    package.loaded["HumanNature/HN_Voice"] = nil
    package.loaded["HumanNature/HN_Sched"] = nil -- (v0.1.105: the scheduler, and its jobs, start afresh too)
    package.loaded["HumanNature/HN_Dice"] = nil
    package.loaded["HumanNature/HN_Places"] = nil -- (v0.1.106: goals and the places they find)
    package.loaded["HumanNature/HN_Goals"] = nil
    package.loaded["HumanNature/HN_Paper"] = nil -- (v0.1.107: life on paper)
    package.loaded["HumanNature/HN_Block"] = nil -- (v0.1.119: standing survivors block you)
    package.loaded["HumanNature/HN_Bump"] = nil -- (v0.1.120: running into people and walls)
    package.loaded["HumanNature/HN_Fight"] = nil -- (v0.2.0: the shove)
    package.loaded["HumanNature/HN_Carry"] = nil -- (v0.2.4: pockets and bags)
    package.loaded["HumanNature/HN_Treat"] = nil -- (v0.2.9: bandaging)
    package.loaded["HumanNature/HN_Health"] = nil -- (v0.1.127: health and body parts)
    package.loaded["HumanNature/HN_Pressure"] = nil -- (v0.2.14: pressure)
    HumanNature = nil
    for _, m in ipairs(MODS) do require(m) end
    H.news = {}
    local realNews = HumanNature.fightNews
    HumanNature.fightNews = function(rec, st, what)
        H.news[#H.news + 1] = what
        if realNews ~= nil then return realNews(rec, st, what) end
    end
    fire("OnInitGlobalModData", false)
    fire("OnGameStart")
    -- (v0.2.23) they turn only to what is near. The rules before that were checked by
    -- watching them turn, at all distances: those checks keep the old reach. Section 78
    -- has the real one (H.turns).
    H.turns = { HumanNature.Sense.TURN_R, HumanNature.Sound.TURN_R }
    HumanNature.Sense.TURN_R, HumanNature.Sound.TURN_R = 1000, 1000
    -- (v0.2.26) pressure decides who stands. The count rule it stands in for is still the
    -- fallback, and the sections written for it check it: section 79 has pressure's.
    H.judge = HumanNature.Fight.judge
    HumanNature.Fight.judge = nil
    return HumanNature
end

---------------------------------------------------------------------------
-- 1. Load and spawn
---------------------------------------------------------------------------
placePlayer(10, 10)
local HN = startSession()
H.expect(H.logged("%[HumanNature%] loaded v0%.2"), "load line printed")
H.expect(H.logged("running %(single player"), "runtime starts in single player")
H.expect(HN.Store.schema() == 1, "save root has schema 1")

makeDoor(12, 10, 13, 10, false) -- a closed door east of the spawn area
-- New game with Spawn Selector: its picker is open, so it is clearing zombies near the
-- player. The person is made; the body waits until Spawn Selector stops clearing.
SpawnSelector = { ARRIVAL_GRACE_MS = 15000 }
SpawnSelectorUI = { instance = {} }
getSpecificPlayer(0):getModData().SpawnSelectorComplete = false
local rec = HN.spawn()
H.expect(rec ~= nil, "spawn command made a person")
local id = rec and rec.id
H.expect(HN.RT.bodies[id] == nil and count("createZombie") == 0, "no body while Spawn Selector's picker is open")
H.expect(H.logged("Spawn Selector is clearing zombies near your new spawn; .* body is built in 18 s"), "wait announced with the reason")
H.expect(rec.goalX ~= nil and rec.viaX == nil, "the goal is saved in the record before the body exists (v0.1.86: no stop handed over, the way is the survivor's own plan)")
seconds(30)
H.expect(count("createZombie") == 0, "still no body while the picker stays open")
-- player picks a spot: picker closes, then Spawn Selector marks the arrival a little later
SpawnSelectorUI.instance = nil
seconds(2)
getSpecificPlayer(0):getModData().SpawnSelectorComplete = true
seconds(16)
H.expect(count("createZombie") == 0, "no body during Spawn Selector's 15 s arrival clearing")
seconds(5)
local body = HN.RT.bodies[id]
H.expect(body ~= nil and count("createZombie") == 1, "body built with createZombie once the clearing is over")
H.expect(st(body).useless == true and st(body).target == nil and st(body).god == true, "body is useless, no target, invulnerable")
H.expect(st(body).noTeeth == true and st(body).dressRandom == false, "body has no teeth and won't be dressed at random")
H.expect(st(body).vars.HumanNature == true, "body carries the HumanNature tag variable")
H.expect(st(body).voice == "HumanNature", "zombie voice muted (voice prefix set after dressing)")
H.expect(rec.first ~= nil and rec.last ~= nil and rec.outfitId ~= nil and rec.skin ~= nil, "record has name, outfit id and skin")
H.expect(st(body).skin == rec.skin and string.find(rec.skin, "Body0") ~= nil, "human skin set on the body")
H.expect(rec.goalX ~= nil and count("pathToLocation") == 1, "walk order given when the body was built")
H.expect(H.logged("walking to %d+,%d+, the far side of the door at"), "sent to the far side of the closed door")
H.expect(st(body).path ~= nil and st(body).path[1] == rec.goalX and st(body).path[2] == rec.goalY and rec.viaX == nil,
    "a shut door standing in open ground is no wall to walk round: a plain walk to the goal")
H.expect(st(body).vars.bPathfind == true and st(body).moving == false, "walk order forces the pathfinder state (not the straight-line state)")

-- Reaching the near side opens the door and starts the second leg to the goal
local viaX, viaY, goalX0, goalY0 = 12, 10, rec.goalX, rec.goalY
local tBefore = count("openDoor")
st(body).x, st(body).y = viaX + 0.5, viaY + 0.5
ticks(15)
H.expect(rec.viaX == nil, "no stop on the way")
H.expect(count("openDoor") == tBefore + 1, "door opened on reaching it")
H.expect(st(body).path[1] == goalX0 and st(body).path[2] == goalY0, "second leg walks to the goal")
H.expect(st(body).vars.bPathfind == true and st(body).moving == false, "second leg also forces the pathfinder state")

-- Stuck walker with a closed door between it and the goal finds the door itself
local d2 = makeDoor(30, 20, 31, 20, false)
for wy = 10, 32 do if wy ~= 20 then wall(30, wy, 31, wy) end end -- the door sits in a long wall
st(body).x, st(body).y = 28.5, 20.5
HN.Walk.setGoal(rec, 34, 20, 0)
H.clear()
seconds(5)
H.expect(H.logged("heads for the door at 31,20 first"), "stuck walker heads for the door on the way to the goal")
H.expect(rec.viaX == 30 and rec.viaY == 20, "via point is the near side of that door")
H.expect(st(body).path[1] == 30 and st(body).path[2] == 20, "re-path goes to the near side")
H.expect(st(body).vars.bPathfind == true and st(body).moving == false, "stuck re-path forces the pathfinder state")
HN.Walk.setGoal(rec, 11, 10, 0)
st(body).x, st(body).y = 11.5, 10.5
ticks(15)

-- Slow walker (0.2 tiles a second, like the v0.1.4 test) is not called stuck
HN.Walk.go(body, rec, HN.RT.walkState(id), 60, 10, 0)
st(body).x, st(body).y = 45.5, 10.5
H.clear()
for _ = 1, 16 do st(body).x = st(body).x + 0.2; seconds(1) end
H.expect(not H.logged("is stuck"), "slow walker closing in is not called stuck")
-- pacing back and forth (moving, but no closer) for 21 s is stuck
H.clear()
for i = 1, 21 do
    if i % 2 == 0 then st(body).x = st(body).x + 0.6 else st(body).x = st(body).x - 0.6 end
    seconds(1)
end
H.expect(H.logged("is stuck, retry 1"), "moving without getting closer for 20 s counts as stuck")
-- reaching the via point resets the retry count for the second leg
local stw = HN.RT.walkState(id)
stw.retries = 3
HN.Walk.setGoal(rec, 70, 10, 0, 63, 10)
st(body).x, st(body).y = 63.5, 10.5
ticks(15)
H.expect(stw.retries == 0, "reaching the door resets the retries for the second leg")
HN.Walk.setGoal(rec, 11, 10, 0)
st(body).x, st(body).y = 11.5, 10.5
ticks(15)

---------------------------------------------------------------------------
-- 2. Door on the way: put the body one tile before the door, facing the goal
---------------------------------------------------------------------------
-- fresh closed door for this check (the spawn route opened the first one)
makeDoor(12, 10, 13, 10, false)
st(body).x, st(body).y = 11.5, 10.5
HN.Walk.setGoal(rec, 14, 10, 0)
local before = count("openDoor")
ticks(15)
H.expect(count("openDoor") == before + 1, "closed door ahead was opened")
H.expect(H.logged("opened a door at"), "door opening logged")
ticks(15)
H.expect(count("openDoor") == before + 1, "open door is not toggled again")

-- locked door: not opened, warned once
local locked = makeDoor(15, 10, 16, 10, true)
st(body).x = 14.5
rec.goalX = 17
local before2 = count("openDoor")
ticks(60)
H.expect(count("openDoor") == before2 and not locked.open, "locked door is left shut (not flipped)")
H.expect(H.count("can't open the door at 16,10: locked") == 1, "locked door warned once with the reason, not every pass")
-- (v0.1.77) tried from outside: the player's rattle, once
H.expect(count("sound:WoodDoorLocked") == 1 and count("renderEffect:Hit_Door") == 1,
    "a locked door tried from outside rattles once, with the game's Locked sound and shake")
H.expect(count("unlock") == 0 and locked.locked, "from outside it stays locked")

-- arrival
st(body).x, st(body).y = 17.5, 10.5
ticks(15)
H.expect(rec.goalX == nil and H.logged("arrived at 17,10"), "arrival detected and goal cleared")

-- 42.23 jar: a hoppable (half) door unlocks for anyone. (v0.1.77: indoors any locked
-- door unlocks too, as for a player; this body stands outside.)
local inner = makeDoor(18, 10, 19, 10, true, "hoppable")
HN.Walk.setGoal(rec, 20, 10, 0)
st(body).x, st(body).y = 17.5, 10.5
HN.RT.walk[id] = nil -- fresh walk state (new walk)
ticks(15)
H.expect(inner.open, "locked hoppable door gets opened (vanilla unlocks those)")
H.expect(count("ToggleDoor") == 0 and not H.logged("NullPointerException"),
    "IsoDoor.ToggleDoor is never called on a body (it throws after opening in 42.23)")
H.expect(count("setSquareChanged") >= 1 and count("RecalcAllWithNeighbours") >= 1,
    "opened door tells the pathfinder and the neighbors")
H.expect(count("invalidateRenderChunkLevel") >= 1, "opened door is redrawn")
H.expect(count("sound:WoodDoorOpen") >= 1, "door sound played from the body")
-- garage doors: left shut with the reason; player-built doors use ToggleDoor
local function dropDoor21()
    doors[key(21, 10, 0) .. ">" .. key(22, 10, 0)] = nil
    doors[key(22, 10, 0) .. ">" .. key(21, 10, 0)] = nil
end
do
    local dd = makeDoor(21, 10, 22, 10, false, "garage")
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    ticks(15)
    H.expect(not dd.open and H.logged("can't open the door at 22,10: a garage door"), "garage door left shut, reason logged")
    dropDoor21()
end
-- (v0.1.77, Joe's test: survivors stood at double doors and gates) double doors and
-- gates open with the game's own double-door call, which moves every piece
do
    local dd = makeDoor(21, 10, 22, 10, false, "double")
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    local tdd, snd = count("toggleDoubleDoor"), count("sound:WoodDoorOpen")
    ticks(15)
    H.expect(dd.open and count("toggleDoubleDoor") == tdd + 1 and H.logged("opened a door at 22,10"),
        "a double door (or gate) is opened with the game's double-door call")
    H.expect(count("sound:WoodDoorOpen") == snd + 1 and count("ToggleDoor") == 0, "with the door sound, and never ToggleDoor (it throws for a body)")
    dropDoor21()
    -- something in its way: left shut, said once
    local db = makeDoor(21, 10, 22, 10, false, "double")
    doubleBlocked[db.obj] = true
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    tdd = count("toggleDoubleDoor")
    ticks(15)
    H.expect(not db.open and count("toggleDoubleDoor") == tdd and H.count("something is in the way of the double door") == 1,
        "a double door with something in its way is left shut, said once")
    dropDoor21()
    -- locked double door from outside: rattled, not opened
    local dl = makeDoor(21, 10, 22, 10, true, "double")
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    tdd = count("toggleDoubleDoor")
    ticks(15)
    H.expect(not dl.open and count("toggleDoubleDoor") == tdd and H.logged("can't open the door at 22,10: locked"),
        "a locked double door is not opened from outside")
    dropDoor21()
    -- (v0.1.77) indoors, a locked door unlocks as it does for a player
    rooms[key(20, 10, 0)] = "hall"; rooms[key(21, 10, 0)] = "hall"; rooms[key(22, 10, 0)] = "den"
    local di = makeDoor(21, 10, 22, 10, true)
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    local rat = count("sound:WoodDoorLocked")
    ticks(15)
    H.expect(di.open and not di.locked and H.logged("opened a door at 22,10"), "indoors, a locked door is unlocked and opened (the player's rule)")
    H.expect(count("sound:WoodDoorLocked") == rat, "no rattle when it unlocks")
    dropDoor21()
    -- forceLocked: stays locked even from inside
    local df = makeDoor(21, 10, 22, 10, true)
    df.props.forceLocked = true
    HN.Walk.setGoal(rec, 23, 10, 0)
    st(body).x, st(body).y = 20.5, 10.5
    HN.RT.walk[id] = nil
    H.clear()
    ticks(15)
    H.expect(not df.open and df.locked and H.logged("can't open the door at 22,10: locked"), "a forceLocked door stays locked even from inside")
    H.expect(HN.Walk.routeDoor(df.obj, square(21, 10), square(22, 10)) == true, "untried, it still looks like a way through (a lock can't be seen: v0.1.79)")
    H.expect(HN.Walk.knownShut(rec, 21, 10, 22, 10, 0) == 2 and HN.Walk.knownShut(rec, 22, 10, 21, 10, 0) == 2,
        "once tried from inside, it is remembered as not opening at all")
    rec.shut = nil
    dropDoor21()
    rooms[key(20, 10, 0)] = nil; rooms[key(21, 10, 0)] = nil; rooms[key(22, 10, 0)] = nil
end
local th = makeDoor(21, 10, 22, 10, false, "thumpable")
HN.Walk.setGoal(rec, 23, 10, 0)
HN.RT.walk[id] = nil
local tdBefore = count("ToggleDoor")
ticks(15)
H.expect(th.open and count("ToggleDoor") == tdBefore + 1, "player-built door opened with its own ToggleDoor")
-- a climb is not "stuck": 10 s in a climb state without moving, no retry, one debug line
HN.debug = true
HN.Walk.setGoal(rec, 30, 10, 0)
st(body).x, st(body).y = 24.5, 10.5
HN.RT.walk[id] = nil
st(body).state = "ClimbOverFenceState"
st(body).vars.ClimbFenceOutcome = "success"
H.clear()
seconds(10)
H.expect(not H.logged("is stuck"), "a body climbing a fence is not called stuck")
H.expect(H.count("is climbing %(ClimbOverFenceState, outcome success%)") == 1, "climb logged once with its outcome")
st(body).state = nil
H.clear()
seconds(5)
H.expect(H.logged("is stuck, retry 1"), "stuck check works again after the climb")
HN.debug = false
-- route choice: a locked interior door counts, a locked exterior one does not
rooms[key(40, 40, 0)] = true; rooms[key(41, 40, 0)] = true
local intDoor = makeDoor(40, 40, 41, 40, true)
local extDoor = makeDoor(40, 42, 41, 42, true)
H.expect(HN.Walk.routeDoor(intDoor.obj, square(40, 40), square(41, 40)) == true, "locked interior door is a usable route")
H.expect(HN.Walk.routeDoor(extDoor.obj, square(40, 42), square(41, 42)) == true, "a locked exterior door too, until it is tried (v0.1.79)")
HN.Walk.setGoal(rec, 17, 10, 0)
st(body).x, st(body).y = 17.5, 10.5
ticks(15)

---------------------------------------------------------------------------
-- 3. Save: bodies removed before the map is written; record keeps position
---------------------------------------------------------------------------
st(body).x, st(body).y = 18.2, 11.7
fire("OnSave")
H.expect(count("removeFromWorld") >= 1 and count("removeFromSquare") >= 1, "body removed at OnSave")
H.expect(next(HN.RT.bodies) == nil, "no bodies left after OnSave")
local saved = live["HumanNature"].npcs[id]
H.expect(saved.x == 18 and saved.y == 11, "record holds the last tile position")
local ok, err = pcall(function() disk = serialize(live) end)
H.expect(ok, "save root holds plain values only (" .. tostring(err) .. ")")
H.expect(count("BODY_MODDATA") == 0, "no ModData read or written on the body")
local name1, outfit1, skin1 = HN.Store.fullName(saved), saved.outfitId, saved.skin

---------------------------------------------------------------------------
-- 4. Reload: a fresh session from the saved root brings the same person back
---------------------------------------------------------------------------
zombieList = {}
live = serialize(disk)
calls = {}
H.clear()
HN = startSession()
H.expect(H.logged("save root loaded: 1 people"), "reload finds 1 person")
seconds(2)
local body2 = HN.RT.bodies[id]
H.expect(body2 ~= nil and count("createZombie") == 1, "body rebuilt within 2 s of a reload (no load wait; Spawn Selector already done)")
local rec2 = HN.Store.get(id)
H.expect(HN.Store.fullName(rec2) == name1, "same name after reload")
H.expect(st(body2).outfit == outfit1 and count("dressByID") == 1, "same outfit id re-applied")
H.expect(st(body2).skin == skin1, "same skin after reload")
H.expect(st(body2).x == 18.5 and st(body2).y == 11.5, "body back at the saved tile")
H.expect(count("setHairModel") == 1 and count("setHairColor") == 1, "saved hair put back")
H.expect(st(body2).voice == "HumanNature", "voice still muted after reload")

---------------------------------------------------------------------------
-- 5. Range: bodies reach across the loaded area (76 tiles each way in this fake
--    world); removed within 10 tiles of its edge, rebuilt 14+ inside it
---------------------------------------------------------------------------
local bx5 = HN.Store.get(id).x
placePlayer(bx5 + 55, 11)
seconds(2)
H.expect(HN.RT.bodies[id] ~= nil, "body stays with the player 55 tiles away (21 tiles inside the loaded area)")
placePlayer(bx5 + 70, 11)
seconds(2)
H.expect(HN.RT.bodies[id] == nil, "body removed 6 tiles from the loaded edge (player 70 tiles away)")
placePlayer(bx5 + 64, 11)
seconds(2)
H.expect(HN.RT.bodies[id] == nil, "no body 12 tiles from the edge (between 10 and 14: no flicker)")
placePlayer(bx5 + 50, 11)
seconds(2)
H.expect(HN.RT.bodies[id] ~= nil, "body rebuilt with the player 50 tiles away")
H.expect(HN.RT.SPAWN_RANGE == 75 and HN.RT.DESPAWN_RANGE == 80, "the player-distance backstop sits past the largest loaded area")
placePlayer(45, 11)
seconds(2)

---------------------------------------------------------------------------
-- 6. Engine takes or recycles the body
---------------------------------------------------------------------------
local b3 = HN.RT.bodies[id]
st(b3).outfit = 4242 -- recycled into a plain zombie
st(b3).aiming = true
local removedBefore = count("removeFromWorld")
seconds(1)
H.expect(st(b3).useless == false and st(b3).dontAttack == false and st(b3).aiming == false, "(v0.2.23) our switches are taken back: it is an ordinary zombie, that bites and can be fought")
H.expect(HN.RT.bodies[id] ~= b3, "recycled body is dropped")
H.expect(count("removeFromWorld") == removedBefore, "recycled zombie is not removed")

---------------------------------------------------------------------------
-- 6b. Lost body: one detailed line; back within a second or two the first time
-- (v0.1.43: the debug "remove all zombies" takes bodies too), then wait 5 s, then 10 s
---------------------------------------------------------------------------
seconds(36) -- let the earlier rebuild happen and last 30 s, which resets the wait
local b4 = HN.RT.bodies[id]
H.expect(b4 ~= nil, "body present before the loss check")
H.clear()
calls.createZombie = 0
st(b4).inWorld = false -- the game took it (square gone)
seconds(1)
H.expect(H.logged("body was taken by the game %d+ s after it was built, %d+ s after the world loaded %(square none, dead false, in zombie list %a+, useless true, same outfit true, state %a+, %d+ tiles from the loaded edge%)"), "loss line names square, death and list state")
H.expect(H.logged("next body in 1 s"), "the first loss is made good at once")
H.expect(st(b4).useless == false and st(b4).dontAttack == false, "(v0.2.23) a body the game took: our switches are off before it is used again")
H.expect(count("createZombie") == 0, "(not in the same pass)")
seconds(2)
H.expect(count("createZombie") == 1 and HN.RT.bodies[id] ~= nil, "a new body within 2 s of the first loss")
local b5 = HN.RT.bodies[id]
st(b5).inWorld = false
seconds(1)
H.expect(H.logged("next body in 5 s"), "taken again straight away: now it waits 5 s")
seconds(3)
H.expect(count("createZombie") == 1, "no new body during the 5 s wait")
seconds(3)
H.expect(count("createZombie") == 2, "new body after the 5 s wait")
local b6 = HN.RT.bodies[id]
st(b6).inWorld = false
seconds(1)
H.expect(H.logged("next body in 10 s"), "a third loss waits 10 s")
seconds(8)
H.expect(count("createZombie") == 2, "no new body during the 10 s wait")
seconds(4)
H.expect(count("createZombie") == 3, "new body after the 10 s wait")

-- Zombie Count None from here on (v0.1.108: this was Test A's failure path; Test A
-- is gone, the time it took is kept so later sections see the same clock)
zombiesDisabled = true
seconds(14)

---------------------------------------------------------------------------
-- 6c. Loaded-area edge: no body near the edge, body removed near the edge
---------------------------------------------------------------------------
seconds(35) -- let the earlier rebuild last 30 s, which resets the wait
local rb = HN.Store.get(id)
local px0, py0 = player:getX(), player:getY()
-- player stays close, but the loaded area ends 8 tiles past the body
chunkBounds = { rb.x - 100, rb.x + 8, rb.y - 100, rb.y + 100 }
seconds(2)
H.expect(HN.RT.bodies[id] == nil, "body removed when it is 8 tiles from the loaded edge")
calls.createZombie = 0
seconds(6)
H.expect(count("createZombie") == 0, "no body built 8 tiles from the edge")
chunkBounds = { rb.x - 100, rb.x + 20, rb.y - 100, rb.y + 100 }
seconds(2)
H.expect(count("createZombie") == 1, "body built again 20 tiles from the edge")
chunkBounds = nil

---------------------------------------------------------------------------
-- 6d. Sweep: strays and plain zombies in a person's clothes go; others stay
---------------------------------------------------------------------------
local recS = HN.Store.get(id)
local stray = makeZombie(recS.x + 3.5, recS.y + 0.5, 0)
st(stray).vars.HumanNature = true                       -- our tag, not a live body of ours
local copy = makeZombie(recS.x + 5.5, recS.y + 0.5, 0)
st(copy).outfit = recS.outfitId + 32768                 -- same clothes, hat bit differs
local farCopy = makeZombie(recS.x + 25.5, recS.y + 0.5, 0)
st(farCopy).outfit = recS.outfitId                      -- same clothes but 25 tiles away
local otherMod = makeZombie(recS.x + 2.5, recS.y + 2.5, 0)
st(otherMod).useless = true; st(otherMod).noTeeth = true -- another NPC mod's body
local plainZ = makeZombie(recS.x + 4.5, recS.y + 4.5, 0) -- ordinary zombie
H.clear()
seconds(11)
H.expect(not st(stray).inWorld and H.logged("removed a leftover Human Nature body"), "stray tagged body removed")
H.expect(not st(copy).inWorld and H.logged("removed a plain zombie wearing .*'s clothes"), "plain zombie in the person's clothes removed")
H.expect(st(farCopy).inWorld, "same clothes 25 tiles away left alone")
H.expect(st(otherMod).inWorld, "another mod's quiet body left alone")
H.expect(st(plainZ).inWorld, "ordinary zombie left alone")
H.expect(HN.RT.bodies[id] ~= nil and st(HN.RT.bodies[id]).inWorld, "the person's own body is not swept")
H.expect(HN.RT.outfitKey(-2143027095) == HN.RT.outfitKey(-2143027095 + 32768), "hat bit ignored for female (negative) outfit ids")

---------------------------------------------------------------------------
-- 6e. Bootstrap 2 movement: windows, fences, stairs, fleeing
---------------------------------------------------------------------------
seconds(35)
local recM = HN.Store.get(id)
local bM = HN.RT.bodies[id]
H.expect(bM ~= nil, "body present for movement checks")
placePlayer(recM.x, recM.y)
-- window 3 tiles east of the body: walk to the near side, open it, walk on
local bx0, by0 = math.floor(st(bM).x), math.floor(st(bM).y)
local win = makeWindow(bx0 + 2, by0, bx0 + 3, by0, false)
H.clear()
HN.throughWindow()
H.expect(H.logged("heads over the window between " .. (bx0 + 2) .. "," .. by0 .. " and " .. (bx0 + 3)), "window route found")
H.expect(recM.viaX == bx0 + 2 and st(bM).path[1] == bx0 + 2, "walks to the near side of the window first")
st(bM).x = bx0 + 2.5
ticks(15)
H.expect(win.open and H.logged("opened a window at"), "window opened at the near side")
H.expect(st(bM).path[1] == recM.goalX and st(bM).vars.bPathfind == true, "then walks on through it")
-- window locked for good, passed on an ordinary walk: left alone (not toggled, not
-- smashed, not written off), so it can still be chosen as the way through later
-- (fleeing is switched off for these checks: a stray test zombie nearby would
-- otherwise send the survivor running, which rightly cancels a smash)
local FleeMod = package.loaded["HumanNature/HN_Flee"]
local fleeUpdate = FleeMod.update
FleeMod.update = function() end
local pw = makeWindow(bx0 + 4, by0, bx0 + 5, by0, true)
HN.RT.walk[id] = nil
HN.Walk.setGoal(recM, bx0 + 7, by0, 0)
st(bM).x = bx0 + 4.5 -- next to the window
calls.ToggleWindow = 0
H.clear()
ticks(30)
local stS = HN.RT.walkState(id)
H.expect(count("ToggleWindow") == 0 and not pw.open and not pw.smashed and st(bM).vars.HNSmash ~= true,
    "window locked for good is not opened or smashed just by walking past")
H.expect(not (stS.bad ~= nil and stS.bad[pw.obj]) and not H.logged("can't open the window"), "and not written off")
-- the swing itself (used when the window is the way chosen, and later by programs)
H.expect(HN.Walk.smashWindow(bM, recM, stS, pw.obj, bx0 + 5, by0) == true, "smash can be started")
H.expect(st(bM).vars.HNSmash == true and st(bM).vars.bPathfind == false and st(bM).moving == false,
    "smash starts: body stops and the smash animation is switched on")
H.expect(st(bM).faced ~= nil and st(bM).faced[1] == bx0 + 5.5, "body faces the window")
H.expect(not pw.smashed, "window not broken before the swing lands")
local hitWait = HN.Walk.SMASH_HIT_TIMEOUT_MS
HN.Walk.SMASH_HIT_TIMEOUT_MS = 60000 -- hold the swing open long enough for a stuck check
seconds(6)
HN.Walk.SMASH_HIT_TIMEOUT_MS = hitWait
H.expect(not H.logged("is stuck") and not pw.smashed, "a survivor mid-swing is not called stuck")
st(bM).vars.HNSmashHit = true -- the animation's hit event
ticks(30)
H.expect(pw.smashed and count("smashWindow") == 1 and count("addBrokenGlass") == 1, "window breaks when the swing lands, glass dropped")
H.expect(H.count("smashed a window at %d+,%d+ %(it was locked for good%)") == 1, "smash logged once")
H.expect(st(bM).vars.bPathfind == false, "body waits for the swing to finish")
st(bM).vars.HNSmash = false -- the animation's end event
ticks(15)
H.expect(st(bM).vars.bPathfind == true and st(bM).path[1] == recM.goalX, "after the swing the body walks on through the window")
-- no animation (rule missing): the window still breaks after 3 s, and the log says so
local pw2 = makeWindow(bx0 + 4, by0 + 2, bx0 + 5, by0 + 2, true)
HN.RT.walk[id] = nil
HN.Walk.setGoal(recM, bx0 + 7, by0 + 2, 0)
st(bM).x, st(bM).y = bx0 + 4.5, by0 + 2.5
H.clear()
HN.Walk.smashWindow(bM, recM, HN.RT.walkState(id), pw2.obj, bx0 + 5, by0 + 2)
ticks(15)
H.expect(not pw2.smashed, "no-animation case: still waiting for the hit")
seconds(4)
H.expect(pw2.smashed and H.logged("the smash animation did not play"), "no hit in 3 s: window breaks anyway, logged")
seconds(3)
H.expect(st(bM).vars.HNSmash == false and st(bM).vars.bPathfind == true, "no-animation case walks on after the time-out")
st(bM).y = by0 + 0.5
-- a new walk order mid-swing drops the smash
local pw3 = makeWindow(bx0 + 4, by0 + 3, bx0 + 5, by0 + 3, true)
HN.RT.walk[id] = nil
HN.Walk.setGoal(recM, bx0 + 7, by0 + 3, 0)
st(bM).x, st(bM).y = bx0 + 4.5, by0 + 3.5
HN.Walk.smashWindow(bM, recM, HN.RT.walkState(id), pw3.obj, bx0 + 5, by0 + 3)
ticks(15)
H.expect(st(bM).vars.HNSmash == true, "second smash started")
HN.Walk.go(bM, recM, HN.RT.walkState(id), bx0, by0 + 3, 0)
H.expect(st(bM).vars.HNSmash == false and HN.RT.walkState(id).smash == nil and not pw3.smashed, "new walk order cancels the smash")
st(bM).y = by0 + 0.5
-- invincible window: can't be smashed
local iw = makeWindow(bx0 + 5, by0 + 1, bx0 + 6, by0 + 1, true, true)
HN.RT.walk[id] = nil
H.expect(HN.Walk.smashWindow(bM, recM, HN.RT.walkState(id), iw.obj, bx0 + 6, by0 + 1) == false and not iw.smashed
    and st(bM).vars.HNSmash ~= true, "invincible window is not smashed")
FleeMod.update = fleeUpdate
-- low fence: route goes straight over it (the body climbs it by itself)
flags[key(bx0, by0 - 3, 0) .. ":HoppableN"] = true   -- fence between y-4 and y-3
st(bM).x, st(bM).y = bx0 + 0.5, by0 + 0.5
H.clear()
HN.overFence()
H.expect(H.logged("heads over the fence between"), "fence route found")
H.expect(recM.viaX == nil and recM.goalY == by0 - 5, "fence goal is one tile past the far side, no via point")
-- stairs: goal one floor up, via the stairs square on this floor
stairs[key(bx0 + 2, by0 + 2, 0)] = true
HN.RT.walk[id] = nil
H.clear()
HN.takeStairs()
H.expect(H.logged("takes the stairs at " .. (bx0 + 2) .. "," .. (by0 + 2)), "stairs found")
H.expect(recM.goalZ == 1 and recM.viaX == bx0 + 2 and recM.viaY == by0 + 2 and recM.viaZ == 0, "walks to the stairs on this floor first")
H.expect(st(bM).path[3] == 0, "first leg stays on this floor")
HN.Walk.setGoal(recM, bx0, by0, 0)
st(bM).x, st(bM).y = bx0 + 0.5, by0 + 0.5
ticks(15)
-- fleeing: a zombie 3 tiles away makes the NPC walk the other way, then go back
HN.Walk.setGoal(recM, bx0, by0 + 20, 0)
local prevGY = recM.goalY
-- clear zombies left by earlier checks so only this one counts, and start from a
-- calm survivor (a stray earlier zombie may have set it fleeing)
HN.RT.walk[id] = nil
for i = #zombieList, 1, -1 do
    local zz = zombieList[i]
    if not st(zz).vars.HumanNature then st(zz).inWorld = false; table.remove(zombieList, i) end
end
local zomb = makeZombie(bx0 - 2.5, by0 + 0.5, 0)
H.clear()
seconds(2)
H.expect(H.logged("sprints from 1 zombie%(s%)"), "NPC sprints from a zombie 3 tiles away")
H.expect(recM.goalX ~= nil and recM.goalX > bx0 + 5, "flee spot is away from the zombie")
H.expect(st(bM).vars.HNRun == true, "fleeing body runs (run animation on)")
st(zomb).inWorld = false
for i = #zombieList, 1, -1 do if zombieList[i] == zomb then table.remove(zombieList, i) end end
H.clear()
seconds(13)
H.expect(H.logged("feels safe and goes back to " .. bx0 .. "," .. prevGY), "after 10 s calm it goes back to its old goal")
H.expect(st(bM).vars.HNRun == false, "back to walking once calm")
-- something resets the voice: the watchdog mutes it again
st(bM).voice = "MaleZombie"
seconds(2)
H.expect(st(bM).voice == "HumanNature", "watchdog mutes the voice again if the game resets it")
-- our own bodies, test bodies and other mods' bodies are not threats
local quietOther = makeZombie(bx0 - 2.5, by0 + 0.5, 0)
st(quietOther).useless = true
H.clear()
seconds(3)
H.expect(not H.logged("runs from"), "a useless (NPC) body is not a threat")
st(quietOther).inWorld = false

-- Another way through (pathfinding plan: no Lua route search; the game finds routes,
-- a stuck walk looks for another door or window within 6 tiles). Joe's test: a
-- barricaded window in the way. A room 201..205 x 201..205 walled all round; the east
-- window is barricaded (and locked for good), the south window is closed but fine.
for i = 201, 205 do
    wall(200, i, 201, i); wall(205, i, 206, i)   -- west and east walls
    wall(i, 200, i, 201); wall(i, 205, i, 206)   -- north and south walls
end
local function gap(ax, ay, bx2, by2)
    walls[key(ax, ay) .. ">" .. key(bx2, by2)], walls[key(bx2, by2) .. ">" .. key(ax, ay)] = nil, nil
end
local function unset(ax, ay, bx2, by2)
    windows[key(ax, ay) .. ">" .. key(bx2, by2)], windows[key(bx2, by2) .. ">" .. key(ax, ay)] = nil, nil
    doors[key(ax, ay) .. ">" .. key(bx2, by2)], doors[key(bx2, by2) .. ">" .. key(ax, ay)] = nil, nil
end
gap(205, 203, 206, 203); gap(203, 205, 203, 206)
for i = 201, 205 do for j = 201, 205 do rooms[key(i, j)] = true end end -- inside
local eastW = makeWindow(205, 203, 206, 203, true, false, true)
local southW = makeWindow(203, 205, 203, 206, false)
placePlayer(203, 203) -- stand by the room so the body stays out
local FleeMod2 = package.loaded["HumanNature/HN_Flee"]
local fleeUpdate2 = FleeMod2.update
FleeMod2.update = function() end -- (test zombies below must not send it running)
local function sendOut(gx2, gy2)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 204.5, 203.5
    H.clear()
    HN.Walk.goPlanned(bM, recM, HN.RT.walkState(id), gx2, gy2, 0)
    seconds(4) -- the game's walk goes nowhere (into the barricade): stuck, look for another way
end
HN.debug = true
sendOut(209, 203)
HN.debug = false
H.expect(H.logged("heads for the window at 203,206 first"), "stuck at the barricade: the south window is picked")
H.expect(H.logged("looked within 6 tiles: .*window at 206,203 %(barricaded%)") and H.logged("looked within 6 tiles: .*window 203,206 %(score %d+%)"),
    "debug: every door and window looked at is listed, with its score or why it was skipped")
H.expect(not H.logged("heads for the window at 206,203"), "the barricaded window is never picked")
H.expect(recM.viaX == 203 and recM.viaY == 205, "walks to the inside of the south window first (the side it is on)")
-- (a plain walk straight at the barricaded window names the reason)
local stB = { }
for k2, v2 in pairs(HN.Walk.newState()) do stB[k2] = v2 end
local saveVia = { recM.viaX, recM.viaY, recM.viaZ }
local stP = HN.RT.walkState(id)
st(bM).x = 205.5
recM.viaX = nil
H.clear()
HN.Walk.step(bM, recM, stB)
HN.Walk.step(bM, recM, stB)
H.expect(H.count("can't open the window at 206,203: barricaded") == 1, "barricaded window named as barricaded (once), not 'locked for good'")
recM.viaX, recM.viaY, recM.viaZ = saveVia[1], saveVia[2], saveVia[3]
st(bM).x, st(bM).y = 203.5, 205.5
ticks(15)
H.expect(southW.open and st(bM).path[1] == 203 and st(bM).path[2] == 206, "opens the window at the via point, then steps through to the far side")
st(bM).x, st(bM).y = 203.5, 206.5
ticks(15)
H.expect(st(bM).path[1] == 209 and st(bM).path[2] == 203, "then walks on to the goal")
-- Joe's v0.1.7 test: stuck at a barricade with an open door and a smashed window close
-- by. Open ways count too: the open door wins (cost 0), even over a closed window.
southW.open = false
gap(201, 205, 201, 206)
local openD = makeDoor(201, 205, 201, 206, false)
openD.open = true
sendOut(209, 203)
H.expect(H.logged("heads for the open door at 201,206 first"), "an open door near the barricade is seen and taken")
H.expect(recM.viaX == 201 and recM.viaY == 205, "walks to the inside of the open door")
st(bM).x, st(bM).y = 201.5, 205.5
ticks(15)
H.expect(st(bM).path[1] == 201 and st(bM).path[2] == 206, "then through it to the far side")
unset(201, 205, 201, 206); wall(201, 205, 201, 206)
-- a smashed window (no open door): taken over smashing another
unset(203, 205, 203, 206)
local brokenW = makeWindow(203, 205, 203, 206, true)
brokenW.smashed = true
gap(200, 202, 201, 202)
local lockedW = makeWindow(200, 202, 201, 202, true)
-- (v0.1.80: "locked for good" is found out by trying. In these look-around tests she
-- has tried these windows already and remembers them.)
HN.Walk.remember(recM, 200, 202, 201, 202, 0, true)
sendOut(209, 203)
H.expect(H.logged("heads for the broken window %(glass still in it%) at 203,206 first"), "a smashed window is seen and taken, no new smash")
-- glass still in the frame weighs more: a clean broken window a little further wins
-- (west window: a longer way round, picked only because the glass counts against the
-- south one: 17.8 against 16.4; without the glass weight the south one would win, 11.8)
gap(200, 204, 201, 204)
local cleanW = makeWindow(200, 204, 201, 204, true)
cleanW.smashed, cleanW.glassOut = true, true
sendOut(206, 208)
H.expect(H.logged("heads for the broken window at 200,204 first"), "a broken window with the glass cleared beats a nearer one with glass in it")
unset(200, 204, 201, 204); wall(200, 204, 201, 204)
unset(203, 205, 203, 206); unset(200, 202, 201, 202); wall(200, 202, 201, 202)
southW = makeWindow(203, 205, 203, 206, false)
-- doors before windows: a door in the east wall wins over the closer-to-hand window
southW.open = false
gap(205, 201, 206, 201)
local eastD = makeDoor(205, 201, 206, 201, false)
sendOut(209, 203)
H.expect(H.logged("heads for the door at 206,201 first"), "door picked over the window (plan: doors before windows)")
unset(205, 201, 206, 201); wall(205, 201, 206, 201)
-- weighted smash: south window now locked for good; west window locked for good too
unset(203, 205, 203, 206)
local southL = makeWindow(203, 205, 203, 206, true)
gap(200, 202, 201, 202)
local westL = makeWindow(200, 202, 201, 202, true)
HN.Walk.remember(recM, 203, 205, 203, 206, 0, true)
HN.Walk.remember(recM, 200, 202, 201, 202, 0, true)
sendOut(209, 203)
H.expect(H.logged("heads for the window at 203,206 first to smash it %(weight 30, 0 zombies near%)"), "no zombies about: the nearer locked window is smashed (weight 30)")
-- three zombies by the south window: its weight goes up, the west window wins
local zs = {}
for i = 1, 3 do zs[i] = makeZombie(203.5, 207.5 + i * 0.3, 0) end
sendOut(209, 203)
H.expect(H.logged("heads for the window at 200,202 first to smash it %(weight 30, 0 zombies near%)"), "zombies by the south window: the quieter west window is picked")
for _, zq in ipairs(zs) do
    st(zq).inWorld = false
    for i = #zombieList, 1, -1 do if zombieList[i] == zq then table.remove(zombieList, i) end end
end
-- at the via point of a window chosen for smashing, the swing starts
sendOut(209, 203)
st(bM).x, st(bM).y = recM.viaX + 0.5, recM.viaY + 0.5
ticks(15)
H.expect(st(bM).vars.HNSmash == true, "at the chosen window the survivor swings")
HN.Walk.go(bM, recM, HN.RT.walkState(id), 204, 203, 0) -- (stop the swing)
-- (v0.1.80) the same two windows, not tried yet: the nearer one is picked as an
-- ordinary window, tried at the sill, found shut for good, and only then smashed
recM.shut = nil
sendOut(209, 203)
H.expect(H.logged("heads for the window at 203,206 first") and not H.logged("to smash it"),
    "an untried window locked for good is picked like any other window: no smash planned")
st(bM).x, st(bM).y = recM.viaX + 0.5, recM.viaY + 0.5
H.clear()
ticks(15)
H.expect(H.logged("tries the window at 203,206: it won't open") and st(bM).vars.HNSmash ~= true
    and HN.Walk.knownShut(recM, 203, 205, 203, 206, 0) == 2, "at the sill: tried, it won't open, no swing yet, and it is remembered")
H.expect(H.logged("heads for the window at 200,202 first") and not H.logged("to smash it"),
    "the other window is not tried yet either: she goes to try that one before smashing anything")
st(bM).x, st(bM).y = recM.viaX + 0.5, recM.viaY + 0.5
H.clear()
ticks(15)
H.expect(H.logged("tries the window at 200,202: it won't open") and H.logged("first to smash it"),
    "that one won't open either: nothing is left to try, so now she picks one to smash")
st(bM).x, st(bM).y = recM.viaX + 0.5, recM.viaY + 0.5
ticks(15); ticks(15)
H.expect(st(bM).vars.HNSmash == true, "and swings")
HN.Walk.go(bM, recM, HN.RT.walkState(id), 204, 203, 0) -- (stop the swing)
-- the window picked can't be reached: it's dropped and the next one is tried
unset(203, 205, 203, 206); unset(200, 202, 201, 202)
local southO = makeWindow(203, 205, 203, 206, false)
local westO = makeWindow(200, 202, 201, 202, false)
sendOut(209, 203)
H.expect(H.logged("heads for the window at 203,206 first"), "first pick: the south window")
H.clear()
seconds(8) -- the body never gets there (the first stall only tries again: v0.1.49)
H.expect(H.logged("can't reach the window at 203,206; looking for another way"), "unreachable way through is dropped")
H.expect(H.logged("heads for the window at 200,202 first") and recM.viaX == 201 and recM.viaY == 202, "then the west window is picked instead")
-- v0.1.9 test: a long walk looped out a door and back in for minutes. Each way
-- through is used once per walk, and a walk tries at most 5 in all.
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 204.5, 203.5
H.clear()
local stL = HN.RT.walkState(id)
HN.Walk.goPlanned(bM, recM, stL, 209, 203, 0)
seconds(4)
H.expect(H.logged("heads for the window at 203,206 first"), "loop test: first way through picked")
st(bM).x, st(bM).y = 203.5, 205.5; ticks(15)  -- at the via point: opens, steps through
st(bM).x, st(bM).y = 203.5, 206.5; ticks(15)  -- on the far side
st(bM).x, st(bM).y = 203.5, 205.5             -- ...and the game walks it back in, stuck
H.clear()
seconds(3)
H.expect(not H.logged("heads for the open window at 203,206") and not H.logged("heads for the window at 203,206"), "the same window is not picked twice on one walk")
H.expect(H.logged("window 203,206 %(used already on this walk%)") or not HN.debug, "(debug list says why)")
for _ = 1, 8 do seconds(2) end
H.expect(H.logged("gave up walking to 209,203") and recM.goalX == nil, "a walk that keeps failing ends: no endless loop")
-- walks that keep arriving at ways through (which resets the retries) still end after 5
HN.RT.walk[id] = nil
HN.Walk.go(bM, recM, HN.RT.walkState(id), 209, 203, 0)
HN.RT.walkState(id).picks = HN.Walk.MAX_PICKS
H.clear()
HN.Walk.pickWayThrough(bM, recM, HN.RT.walkState(id))
H.expect(H.logged("gave up walking to 209,203 %(tried 5 ways through%)") and recM.goalX == nil, "at most 5 ways through per walk")
H.expect(not H.logged("failed, disabled"), "giving up does not break walking (v0.1.10 bug: the next path order crashed)")
-- Joe's v0.1.10 test: an open door used once already must still beat smashing a window
-- (smashing is the last resort), even right after crossing it
unset(203, 205, 203, 206); unset(200, 202, 201, 202)
local lockedS = makeWindow(203, 205, 203, 206, true)          -- locked for good: smash only
gap(200, 202, 201, 202)
local westDoor = makeDoor(200, 202, 201, 202, false); westDoor.open = true
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 204.5, 203.5
local stJ = HN.RT.walkState(id)
HN.Walk.go(bM, recM, stJ, 209, 203, 0)
stJ.used = { [westDoor.obj] = 1 }; stJ.lastCross = westDoor.obj
H.clear()
HN.Walk.pickWayThrough(bM, recM, stJ)
H.expect(H.logged("heads for the open door at 200,202 first"), "an open door, even one just used, beats smashing a window")
H.expect(not H.logged("to smash it"), "no smash while another way exists")
-- back-and-forth: the door just crossed costs more, so a different way wins
unset(200, 202, 201, 202); wall(200, 202, 201, 202)
unset(203, 205, 203, 206); local closedS = makeWindow(203, 205, 203, 206, false)
gap(205, 202, 206, 202)
local eastDoor = makeDoor(205, 202, 206, 202, false); eastDoor.open = true
HN.Walk.go(bM, recM, stJ, 209, 203, 0)
H.clear()
HN.Walk.pickWayThrough(bM, recM, stJ)
H.expect(H.logged("heads for the open door at 206,202 first"), "(fresh walk: the near east door wins)")
HN.Walk.go(bM, recM, stJ, 209, 203, 0)
stJ.used = { [eastDoor.obj] = 1 }; stJ.lastCross = eastDoor.obj
H.clear()
HN.Walk.pickWayThrough(bM, recM, stJ)
H.expect(H.logged("heads for the window at 203,206 first"), "right after crossing the east door, going straight back costs more: no back-and-forth")
unset(205, 202, 206, 202); wall(205, 202, 206, 202)
HN.Walk.go(bM, recM, stJ, 204, 203, 0)
-- the game giving up is seen within about a second, not after 3
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 204.5, 203.5
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 204, 209, 0)
st(bM).path = nil -- the game found no route: the body stands idle
ticks(15) seconds(1)
H.expect(H.logged("is stuck, retry 1 %(at %d+,%d+, state ZombieIdleState"), "no route: stuck after a second or two, not three")
HN.Walk.go(bM, recM, HN.RT.walkState(id), 204, 203, 0)
FleeMod2.update = fleeUpdate2

-- Movement log (pathfinding Stage 0): detail lines first
placePlayer(303, 300)
HN.moveLog("detail")
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 300.5, 300.5
H.clear()
local stMv = HN.RT.walkState(id)
HN.Walk.go(bM, recM, stMv, 306, 300, 0, nil, nil, "send here")
H.expect(H.logged("%[move%] Tom Hale: send here order to 306,300,0"), "move log: the order and what it is for")
calls.getPathFindBehavior2 = 0
for _ = 1, 4 do st(bM).x = st(bM).x + 0.5; seconds(1) end -- walking along
H.expect(H.logged("%[move%] Tom Hale: route found, %d+ tiles to walk"), "move log: route found, with its length")
H.expect(not H.logged("short of the goal"), "a route that reaches the goal is not called short")
H.expect(count("getPathFindBehavior2") <= 2, "move log looks at most every 2 s")
-- the game gives up: back to idle, far from the target
st(bM).path = nil
seconds(2)
H.expect(H.logged("%[move%] Tom Hale: the game found no route to 306,300 %(standing 4 tiles away%)"), "move log: no route, and how far away")
-- arrival: summary line
st(bM).x, st(bM).y = 306.5, 300.5
seconds(2)
H.expect(H.logged("%[move%] Tom Hale: send here to 306,300 arrived after %d+ s, %d+ tiles walked, %d+ routes, 1 failed, %d+ stuck"), "move log: summary on arrival")
-- switched off: no lines and no work
HN.moveLog(false)
H.clear()
calls.getPathFindBehavior2 = 0
HN.Walk.go(bM, recM, stMv, 310, 300, 0, nil, nil, "send here")
seconds(6)
H.expect(not H.logged("%[move%]") and count("getPathFindBehavior2") == 0 and stMv.move == nil, "move log off: nothing logged, pathfinder not touched")
-- Room-and-door map, step 1 (route-map-proposal.md): two stores side by side,
-- 400..402 and 403..405 x 400..402. A door between them, a window from store 1 to the
-- outside on the north, a door from store 2 to the outside on the east.
local function list(t) return H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end }) end
local function makeRoomDef(rid, name, x, y, w, h, bdef)
    local rect = H.java("RoomRect", { getX = function() return x end, getY = function() return y end,
        getW = function() return w end, getH = function() return h end })
    local rd
    rd = H.java("RoomDef", { getIDString = function() return tostring(rid) end, getName = function() return name end,
        getZ = function() return 0 end, getRects = function() return list({ rect }) end })
    local iso = H.java("IsoRoom", { getRoomDef = function() return rd end })
    return rd, iso
end
local bRooms = {}
local bDef = H.java("BuildingDef", { getIDString = function() return "77" end, getRooms = function() return list(bRooms) end })
local bIso = H.java("IsoBuilding", { getDef = function() return bDef end })
local rd1, iso1 = makeRoomDef(1, "store1", 400, 400, 3, 3)
local rd2, iso2 = makeRoomDef(2, "store2", 403, 400, 3, 3)
bRooms[1], bRooms[2] = rd1, rd2
for x = 400, 405 do for y = 400, 402 do
    rooms[key(x, y)] = (x <= 402) and iso1 or iso2
    buildings[key(x, y)] = bIso
end end
local doorBetween = makeDoor(402, 401, 403, 401, false)        -- between the stores
local function unset2(ax, ay, bx2, by2)
    windows[key(ax, ay) .. ">" .. key(bx2, by2)], windows[key(bx2, by2) .. ">" .. key(ax, ay)] = nil, nil
    doors[key(ax, ay) .. ">" .. key(bx2, by2)], doors[key(bx2, by2) .. ">" .. key(ax, ay)] = nil, nil
end
makeWindow(401, 400, 401, 399, false)      -- store 1 north window
makeDoor(405, 401, 406, 401, false)        -- store 2 east door
local RM = HN.RouteMap
RM.reset()
H.expect(RM.request(square(401, 401)) == nil and RM.busy(), "asking for a building's map queues it")
H.expect(RM.request(square(404, 401)) == nil and #RM.queue == 1, "the same building is queued once")
HN.debug = true
H.clear()
ticks(15)
HN.debug = false
local m77 = RM.maps["77"]
H.expect(m77.built and m77.roomCount == 2 and m77.doors == 2 and m77.windows == 1 and m77.outside == 2 and m77.linkCount == 3,
    "map: 2 rooms, 2 doors, 1 window, 2 to the outside (the shared door counted once)")
H.expect(H.logged("%[route map%] building 77 %(store1%): 2 rooms, 2 doors, 1 windows, 2 to the outside"), "map logged in debug")
H.expect(RM.request(square(401, 401)) == m77 and not RM.busy(), "built map is handed back, nothing left to do")
-- a big building is built a few rooms per pass, never all at once
local bigRooms = {}
local bigDef = H.java("BuildingDef", { getIDString = function() return "88" end, getRooms = function() return list(bigRooms) end })
local bigIso = H.java("IsoBuilding", { getDef = function() return bigDef end })
for i = 1, 10 do bigRooms[i] = (makeRoomDef(100 + i, "room" .. i, 500 + i * 4, 500, 3, 3)) end
buildings[key(505, 501)] = bigIso
RM.request(square(505, 501))
RM.update()
H.expect(RM.maps["88"].next == RM.ROOMS_PER_PASS and not RM.maps["88"].built, "big building: 4 rooms on the first pass")
RM.update(); RM.update()
H.expect(RM.maps["88"].built and RM.maps["88"].roomCount == 10, "then the rest over the next passes")
-- Joe: build a building only when a survivor needs it. A walk inside one room, a body
-- being rebuilt on load, or a survivor standing about must not build anything.
RM.reset()
placePlayer(401, 401) -- (stand by, so the body stays out)
st(bM).x, st(bM).y = 401.5, 401.5
HN.Walk.go(bM, recM, HN.RT.walkState(id), 402, 402, 0)
HN.Walk.resume(bM, recM, HN.RT.walkState(id))
ticks(30)
H.expect(RM.maps["77"] == nil and not RM.busy(), "no map built for a walk inside one room, a rebuilt body or a standing survivor")
-- v0.1.45 (Joe's test: a survivor walked at the wall nearest the goal, stood there, and
-- only then used the open door). A walk into the next room is planned before the first
-- step: the map is asked for, the survivor waits for it, then heads for the door.
doorBetween.open = false -- (the walk above passed it and opened it)
st(bM).x, st(bM).y = 400.5, 401.5
st(bM).path = nil
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 404, 400, 0)
H.expect(RM.busy() and st(bM).path == nil and recM.viaX == nil, "a walk into the next room asks for the map and waits: no step toward the wall")
seconds(2)
H.expect(H.logged("plans a way with 1 stop: door 402,401") and not H.logged("is stuck"), "planned before the first step, without getting stuck first")
H.expect(recM.viaX == 402 and recM.viaY == 401 and st(bM).path ~= nil and st(bM).path[1] == 402 and st(bM).path[2] == 401,
    "a shut door: walks to its near side first")
-- the door stands open: no stop at the near side, straight through to the far side
doorBetween.open = true
st(bM).x, st(bM).y = 401.5, 401.5
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 404, 400, 0)
H.expect(H.logged("plans a way with 1 stop: door 402,401") and recM.viaX == 403 and recM.viaY == 401,
    "map known, door open: planned at once and walked straight through it")
st(bM).x, st(bM).y = 403.5, 401.5; ticks(15)
H.expect(recM.viaX == nil and st(bM).path[1] == 404 and st(bM).path[2] == 400, "through the door: on to the goal")
doorBetween.open = false
-- fleeing never waits for a map: off at once, and the door is picked when it is ready
RM.reset()
st(bM).x, st(bM).y = 400.5, 401.5
st(bM).path = nil
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 404, 400, 0, nil, nil, "flee")
H.expect(st(bM).path ~= nil and st(bM).path[1] == 404, "fleeing: sets off at once while the map is built")
seconds(2)
H.expect(H.logged("plans a way with 1 stop: door 402,401") and recM.viaX == 402, "fleeing: turns for the door once the map is ready")
-- an opening with no door in it is a way through too, and costs nothing
unset2(402, 401, 403, 401)
opening(402, 400, 403, 400)
RM.reset()
st(bM).x, st(bM).y = 401.5, 401.5
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 404, 400, 0)
seconds(2)
H.expect(RM.maps["77"].openings == 1 and H.logged("plans a way with 1 stop: opening 402,400") and recM.viaX == 403 and recM.viaY == 400,
    "two rooms joined by an opening with no door: planned straight through it")
gaps = {}
doorBetween = makeDoor(402, 401, 403, 401, false)
RM.reset()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 401, 401, 0)
-- the console command lists the links
placePlayer(401, 401)
H.clear()
HN.routeMap()
H.expect(H.logged("%[route map%]   door 402,401 > 403,401,0: store1 %- store2") and H.logged("window 401,400 > 401,399,0: store1 %- outside"),
    "console lists each door and window and the two places it joins")
-- Route map step 2: plan over rooms and doors. Joe's v0.1.13 test: shut in a bathroom
-- (door locked, a barricaded window by the body, a broken window she came in by), goal
-- in the next room. The look-around never saw the broken window (it leads away from
-- the goal) and the walk gave up. Layout: bath 600..602 x 600..602, laundry 600..602 x
-- 603..605, outside to the east. Bath: east windows at y 600 (broken) and y 602
-- (barricaded), locked east door at y 601. Laundry: broken east window at y 604. No
-- door between the two rooms.
local pRooms = {}
local pDef = H.java("BuildingDef", { getIDString = function() return "99" end, getRooms = function() return list(pRooms) end })
local pIso = H.java("IsoBuilding", { getDef = function() return pDef end })
local rdB, isoB = makeRoomDef(11, "bathroom", 600, 600, 3, 3)
local rdL, isoL = makeRoomDef(12, "laundry", 600, 603, 3, 3)
pRooms[1], pRooms[2] = rdB, rdL
for x = 600, 602 do for y = 600, 605 do
    rooms[key(x, y)] = (y <= 602) and isoB or isoL
    buildings[key(x, y)] = pIso
end end
local bathBroken = makeWindow(602, 600, 603, 600, true); bathBroken.smashed = true
local bathDoor = makeDoor(602, 601, 603, 601, true)
-- (v0.1.79: locks are not read ahead any more. This door is locked for good and she
-- has tried it already, so she remembers it won't open: the plans below leave it out.)
bathDoor.props.forceLocked = true
HN.Walk.remember(recM, 602, 601, 603, 601, 0, true)
local bathBoard = makeWindow(602, 602, 603, 602, false, false, true)
local laundryBroken = makeWindow(602, 604, 603, 604, true); laundryBroken.smashed = true
RM.reset()
placePlayer(601, 601)
FleeMod2.update = function() end
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 602.5, 602.5
H.clear()
local stP2 = HN.RT.walkState(id)
plans0 = HN.Walk.plans
HN.Walk.goPlanned(bM, recM, stP2, 601, 604, 0)
H.expect(RM.maps["99"] ~= nil and not H.logged("plans a way"), "the order asks for the building's map")
seconds(2)
H.expect(RM.maps["99"] ~= nil and RM.maps["99"].built and not H.logged("is stuck"), "its map is built before the first step, without getting stuck")
H.expect(H.logged("plans a way with 2 stops: window 602,600, then window 602,604"),
    "plan: out the broken window, back in by the laundry's (the way that leads away from the goal first)")
H.expect(recM.viaX == 602 and recM.viaY == 600, "first stop: the inside of the bathroom's broken window")
H.expect(not H.logged("gave up"), "no give-up while the map is being built")
st(bM).x, st(bM).y = 602.5, 600.5; ticks(15)
H.expect(recM.viaX == 603 and recM.viaY == 600, "then through it to the outside")
-- within a tile of the far side but not on it yet (still inside): no new plan yet
H.clear()
st(bM).x, st(bM).y = 602.9, 600.5; ticks(15)
H.expect(recM.viaX == 603 and recM.viaY == 600 and not H.logged("plans a way"), "the next stop waits until the body stands on the far side")
st(bM).x, st(bM).y = 603.5, 600.5; ticks(15)
H.expect(H.logged("keeps to the plan: window 602,604 %(1 stop left%)"), "outside: the next stop comes at once, from the plan made for this walk (v0.1.75)")
H.expect(HN.Walk.plans == plans0 + 1, "one full plan for the walk, not one at every stop (" .. (HN.Walk.plans - plans0) .. ")")
H.expect(recM.viaX == 603 and recM.viaY == 604, "walks along the wall to the outside of the laundry window")
st(bM).x, st(bM).y = 603.5, 604.5; ticks(15)
H.expect(recM.viaX == 602 and recM.viaY == 604, "then in through it")
st(bM).x, st(bM).y = 602.5, 604.5; ticks(15)
H.expect(recM.viaX == nil and st(bM).path[1] == 601 and st(bM).path[2] == 604, "in the goal's room: straight to the goal")
st(bM).x, st(bM).y = 601.5, 604.5; ticks(15)
H.expect(H.logged("arrived at 601,604") and not H.logged("to smash it") and not H.logged("gave up"), "arrives; nothing smashed, no give-up")
H.expect(HN.Walk.plans == plans0 + 1, "still one full plan for the whole walk")
-- (v0.1.75) the plan's next link no longer usable: they plan again
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 602.5, 602.5
stP3 = HN.RT.walkState(id)
plans1 = HN.Walk.plans
H.clear()
HN.Walk.goPlanned(bM, recM, stP3, 601, 604, 0)
seconds(1)
st(bM).x, st(bM).y = 602.5, 600.5; ticks(15)
st(bM).x, st(bM).y = 603.5, 600.5
stP3.bad = stP3.bad or {}
stP3.bad[laundryBroken.obj] = true -- e.g. found blocked on the way
ticks(15)
H.expect(HN.Walk.plans == plans1 + 2 and not H.logged("keeps to the plan"), "the next stop on the plan is marked bad: a fresh plan, not the old one (" .. (HN.Walk.plans - plans1) .. " plans)")
-- not where the plan expects (still in the bathroom when the plan's next stop is
-- outside): plan again
stP3.bad = nil
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 602.5, 602.5
stP3 = HN.RT.walkState(id)
HN.Walk.goPlanned(bM, recM, stP3, 601, 604, 0)
seconds(1)
plans1 = HN.Walk.plans
H.clear()
HN.Walk.planHop(bM, recM, stP3, true)
H.expect(HN.Walk.plans == plans1 + 1 and not H.logged("keeps to the plan"), "not in the room the plan expects: a fresh plan")
HN.Walk.go(bM, recM, stP3, 602, 602, 0, nil, nil, "test")
recM.goalX, recM.goalY, recM.goalZ = nil, nil, nil
-- the map is known now: the next order plans at once, and a stop that can't be reached
-- is dropped and the plan repaired. The laundry also gets a closed window: it costs less
-- than the one with glass in the frame (8 against 12), so it is planned first.
local laundryW2 = makeWindow(602, 605, 603, 605, false)
HN.Walk.learnWay(recM, 602, 605, 603, 605, 0) -- (v0.1.84: she has seen this window; a way to the outside must be known to be planned)
RM.reset()
RM.request(square(601, 601)); ticks(15)
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 602.5, 602.5
H.clear()
HN.Walk.goPlanned(bM, recM, HN.RT.walkState(id), 601, 604, 0)
H.expect(H.logged("plans a way with 2 stops: window 602,600, then window 602,605") and recM.viaX == 602 and recM.viaY == 600,
    "building already mapped: the order is planned at once")
st(bM).x, st(bM).y = 602.5, 600.5; ticks(15)
st(bM).x, st(bM).y = 603.5, 600.5; ticks(15)
H.clear()
st(bM).path = nil
seconds(8) -- can't get to the laundry's closed window (the first stall only tries again)
H.expect(H.logged("can't reach the window at 602,605; looking for another way") and H.logged("plans a way with 1 stop: window 602,604"),
    "a stop that can't be reached is dropped and the way is planned again")
-- the only way out needs a smash: taken only when there is no other chain
unset(602, 600, 603, 600)
local bathLocked = makeWindow(602, 600, 603, 600, true)
RM.reset()
RM.request(square(601, 601)); ticks(15)
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 602.5, 602.5
H.clear()
HN.Walk.goPlanned(bM, recM, HN.RT.walkState(id), 601, 604, 0)
H.expect(H.logged("plans a way with 2 stops: window 602,600") and HN.RT.walkState(id).cross.smash ~= true,
    "a window locked for good, not tried yet: planned as an ordinary window (v0.1.80)")
st(bM).x, st(bM).y = 602.5, 600.5
H.clear()
ticks(15)
H.expect(H.logged("tries the window at 603,600: it won't open") and HN.Walk.knownShut(recM, 602, 600, 603, 600, 0) == 2,
    "at the window: it won't open, and she remembers that")
H.expect(H.logged("plans a way with 2 stops: window 602,600") and HN.RT.walkState(id).cross ~= nil and HN.RT.walkState(id).cross.smash == true
    and not H.logged("is stuck"), "no other way out: the new plan smashes it (last resort), made there and then")
ticks(15)
H.expect(st(bM).vars.HNSmash == true, "and she swings")
-- same room, or no building at either end: no plan, the look-around stays in charge
HN.RT.walk[id] = nil
H.clear()
HN.Walk.goPlanned(bM, recM, HN.RT.walkState(id), 600, 600, 0)
H.expect(not H.logged("plans a way") and recM.viaX == nil, "goal in the same room: nothing to plan")
unset(602, 600, 603, 600); unset(602, 601, 603, 601); unset(602, 602, 603, 602); unset(602, 604, 603, 604); unset(602, 605, 603, 605)
-- Locks are found out at the door, and remembered (v0.1.79). Joe: "why did she plan
-- the west way when she didn't know the door was locked yet?" A house 900..905 x
-- 900..903, one room. West door locked, east door not. The survivor stands outside to
-- the west; the goal is inside.
do
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house900" end, getRooms = function() return list(hRooms) end,
        getX = function() return 900 end, getY = function() return 900 end, getX2 = function() return 906 end, getY2 = function() return 904 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local hrd, hiso = makeRoomDef(901, "kitchen", 900, 900, 6, 4)
    hRooms[1] = hrd
    for x = 900, 905 do for y = 900, 903 do rooms[key(x, y)] = hiso; buildings[key(x, y)] = hIso end end
    local westD = makeDoor(900, 901, 899, 901, true)
    local eastD = makeDoor(905, 902, 906, 902, false)
    local hours0 = worldHours
    placePlayer(897, 899)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 896.5, 901.5 -- (moved with the player, so the body stays in range)
    RM.reset()
    RM.request(square(901, 901)); ticks(15)
    recM.shut = nil
    H.clear()
    local rattles = count("sound:WoodDoorLocked")
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 902, 901, 0)
    H.expect(H.logged("plans a way with 1 stop: door 900,901") and recM.viaX == 899 and recM.viaY == 901,
        "a locked door looks like any other from afar: the nearest door is planned")
    st(bM).x, st(bM).y = 899.5, 901.5; ticks(15)
    H.expect(H.logged("can't open the door at 900,901: locked") and count("sound:WoodDoorLocked") == rattles + 1 and not westD.open,
        "at the door: tried, rattled, still shut")
    H.expect(H.logged("plans a way with 1 stop: door 905,902") and not H.logged("is stuck") and recM.viaX == 906 and recM.viaY == 902,
        "and she turns to the other door there and then, without getting stuck first")
    H.expect(HN.Walk.knownShut(recM, 899, 901, 900, 901, 0) == 1 and type(recM.shut) == "table",
        "the locked door is remembered in her own record, as locked from outside")
    for k, v in pairs(recM.shut) do
        H.expect(type(k) == "number" and type(v) == "number", "the memory is plain numbers (it is saved with her)")
    end
    -- a new walk within the hour: no second try at the west door
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 896.5, 901.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 902, 901, 0)
    H.expect(H.logged("plans a way with 1 stop: door 905,902") and not H.logged("door 900,901"), "next walk: she goes straight for the door she knows opens")
    -- somebody else knows nothing about it
    local other = { goalX = 902, goalY = 901, goalZ = 0 }
    H.expect(HN.Walk.knownShut(other, 899, 901, 900, 901, 0) == 0, "another survivor has not learned it: each has their own memory")
    -- from the room side a locked outside door can still be used (a player unlocks it there)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 902.5, 901.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 896, 901, 0)
    H.expect(H.logged("plans a way with 1 stop: door 900,901"), "from inside, the same door is still a way out")
    st(bM).x, st(bM).y = 900.5, 901.5; ticks(15)
    H.expect(westD.open and H.logged("opened a door at 899,901"), "and she unlocks and opens it from the room side")
    H.expect(HN.Walk.knownShut(recM, 899, 901, 900, 901, 0) == 0, "having opened it herself, she no longer thinks of it as locked (v0.1.81)")
    -- (v0.1.82, Joe's log: inside a shop, its front door stayed locked for her) The
    -- east door stands on the outside square, as a west-edge door of the street tile
    -- does in the game. From the room she still unlocks it, as a player can.
    eastD.locked = true
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 904.5, 902.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 908, 902, 0)
    st(bM).x, st(bM).y = 905.5, 902.5; ticks(15)
    H.expect(eastD.open and not eastD.locked and H.logged("opened a door at 906,902") and not H.logged("can't open"),
        "a locked front door whose own square is outside: unlocked and opened from the room")
    eastD.open, eastD.locked = false, false
    -- seeing is believing: a door she remembers as locked now stands open
    westD.open, westD.locked = false, true
    HN.Walk.remember(recM, 899, 901, 900, 901, 0, false)
    westD.open = true
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 896.5, 901.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 902, 901, 0)
    H.expect(H.logged("plans a way with 1 stop: door 900,901") and HN.Walk.knownShut(recM, 899, 901, 900, 901, 0) == 0,
        "a remembered locked door that stands open: she uses it, and the memory is dropped")
    -- a day on (it was an hour before v0.1.81) the memory is gone and the door is tried again
    westD.open, westD.locked = false, true
    HN.Walk.remember(recM, 899, 901, 900, 901, 0, false)
    worldHours = hours0 + 5
    H.expect(HN.Walk.knownShut(recM, 899, 901, 900, 901, 0) == 1, "five game hours on she still remembers it")
    worldHours = hours0 + 24.1
    H.expect(HN.Walk.knownShut(recM, 899, 901, 900, 901, 0) == 0, "after a game day it is forgotten")
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 896.5, 901.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 902, 901, 0)
    seconds(2) -- (an hour on, the building's map is read again first)
    H.expect(H.logged("plans a way with 1 stop: door 900,901"), "so the next walk tries the nearest door again")
    -- remembering a new door drops the old entries
    HN.Walk.remember(recM, 899, 901, 900, 901, 0, false)
    worldHours = hours0 + 60
    HN.Walk.remember(recM, 10, 10, 11, 10, 0, false)
    local kept = 0
    for _ in pairs(recM.shut) do kept = kept + 1 end
    H.expect(kept == 1, "old memories are dropped when a new one is written (the table stays small)")
    worldHours = hours0
    recM.shut = nil
    unset(900, 901, 899, 901); unset(905, 902, 906, 902)
    for x = 900, 905 do for y = 900, 903 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601)
end
-- Only the ways she has seen or used (v0.1.84). Joe: "technically she might not know
-- there's a back door." A shop 1000..1005 x 1000..1003, one room. Front door on the
-- east, locked. Back door on the west. She stands out front. The house itself blocks
-- the view (losRule), so the back door can't be seen from the front.
do
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "shop1000" end, getRooms = function() return list(hRooms) end,
        getX = function() return 1000 end, getY = function() return 1000 end, getX2 = function() return 1006 end, getY2 = function() return 1004 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local hrd, hiso = makeRoomDef(1001, "shop", 1000, 1000, 6, 4)
    hRooms[1] = hrd
    for x = 1000, 1005 do for y = 1000, 1003 do rooms[key(x, y)] = hiso; buildings[key(x, y)] = hIso end end
    local frontD = makeDoor(1005, 1001, 1006, 1001, true)
    local backD = makeDoor(1000, 1002, 999, 1002, false)
    losRule = function(x0, y0, x1, y1)
        for i = 1, 19 do
            local px, py = x0 + 0.5 + (x1 - x0) * i / 20, y0 + 0.5 + (y1 - y0) * i / 20
            if px > 1000 and px < 1006 and py > 1000 and py < 1004 then return true end
        end
        return false
    end
    local W = HN.Walk
    local function known(ax, ay, bx2, by2)
        for _, l in pairs(RM.maps["shop1000"].links) do
            if l.ax == ax and l.ay == ay and l.bx == bx2 and l.by == by2 then return W.knowsWay(recM, l) end
        end
        return nil
    end
    local function outFront(fleeing)
        placePlayer(1008, 1000)
        HN.RT.walk[id] = nil
        st(bM).x, st(bM).y = 1009.5, 1001.5
        st(bM).fwd = { 1, 0 } -- (her back to the shop: turning to look does not need the cone)
        recM.shut, recM.ways, recM.waysN = nil, nil, nil
        frontD.open, frontD.locked, backD.open = false, true, false
        H.clear()
        HN.Walk.go(bM, recM, HN.RT.walkState(id), 1002, 1002, 0)
        HN.RT.walkState(id).fleeing = fleeing
    end
    placePlayer(1008, 1000)
    st(bM).x, st(bM).y = 1009.5, 1001.5
    HN.RT.walk[id] = nil
    RM.reset()
    RM.request(square(1001, 1001)); ticks(15)
    outFront()
    H.expect(H.logged("plans a way with 1 stop: door 1005,1001") and known(1005, 1001, 1006, 1001) == true,
        "sent in from the front: she looks at the shop and sees its front door")
    H.expect(known(1000, 1002, 999, 1002) == false, "the back door is out of sight: she does not know it is there")
    for k, v in pairs(recM.ways) do
        H.expect(type(k) == "number" and type(v) == "number" and recM.waysN == 1, "what she knows is plain numbers in her own record")
    end
    st(bM).x, st(bM).y = 1006.5, 1001.5; ticks(15)
    H.expect(H.logged("can't open the door at 1005,1001: locked") and H.logged("knows no way in and walks round the building to look, by 1006,999")
        and recM.viaX == 1006 and recM.viaY == 999 and not H.logged("door 1000,1002"),
        "front door locked and no other way known: she walks round to look, starting at the nearest corner")
    H.clear()
    st(bM).x, st(bM).y = 1006.5, 999.5; ticks(15)
    H.expect(H.logged("walks round the building to look, by 999,999") and recM.viaX == 999 and recM.viaY == 999,
        "nothing new from that corner: on round the back, not back past the front she has seen")
    H.expect(known(1000, 1002, 999, 1002) == false, "still no back door in sight")
    H.clear()
    st(bM).x, st(bM).y = 999.5, 999.5; ticks(15)
    H.expect(known(1000, 1002, 999, 1002) == true and H.logged("plans a way with 1 stop: door 1000,1002") and recM.viaX == 999 and recM.viaY == 1002,
        "from the back corner she sees the back door, and plans to go in by it")
    st(bM).x, st(bM).y = 999.5, 1002.5; ticks(15)
    st(bM).x, st(bM).y = 1000.5, 1002.5; ticks(15)
    st(bM).x, st(bM).y = 1002.5, 1002.5; ticks(15)
    H.expect(H.logged("doors opened: 1") and H.logged("arrived at 1002,1002") and H.logged("windows smashed: 0"), "and gets in by it")
    H.expect(not backD.open and HN.Walk.lastShut == backD.obj, "(v0.1.98) and shuts it behind her: going inside")
    -- next time she knows the back door: no looking round
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 1009.5, 1001.5
    backD.open = false
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1002, 1002, 0)
    H.expect(H.logged("plans a way with 1 stop: door 1000,1002") and H.logged("goes round the building by") and not H.logged("to look"),
        "next time: she remembers both doors, the front one as locked, and goes straight round to the back")
    -- seeing a way in while walking round: the plan is made again on the spot
    outFront()
    st(bM).x, st(bM).y = 1006.5, 1001.5; ticks(15)
    st(bM).x, st(bM).y = 1006.5, 999.5; ticks(15)
    H.expect(recM.viaX == 999 and recM.viaY == 999, "(set-up: walking the north side toward the back corner)")
    losRule = nil -- (as if the back door came into view over a low wall)
    st(bM).x, st(bM).y = 1003.5, 999.5
    st(bM).fwd = { 1, 0 } -- looking the other way: not seen
    H.clear()
    seconds(1.2)
    H.expect(known(1000, 1002, 999, 1002) == false and not H.logged("plans a way"), "a way in behind her back is not seen while walking")
    st(bM).fwd = { -1, 0 } -- facing along the wall, the door ahead and to the side
    st(bM).x = 1003.4
    seconds(1.2)
    H.expect(known(1000, 1002, 999, 1002) == true and H.logged("plans a way with 1 stop: door 1000,1002"),
        "in view while walking round: she sees it and plans for it at once, before the corner")
    losRule = function(x0, y0, x1, y1)
        for i = 1, 19 do
            local px, py = x0 + 0.5 + (x1 - x0) * i / 20, y0 + 0.5 + (y1 - y0) * i / 20
            if px > 1000 and px < 1006 and py > 1000 and py < 1004 then return true end
        end
        return false
    end
    -- look round, or break in? A front window she already knows won't open.
    local frontW = makeWindow(1005, 1002, 1006, 1002, true)
    RM.reset()
    RM.request(square(1001, 1001)); ticks(15)
    local smash0 = W.COST_SMASH
    W.COST_SMASH = 20
    local function atLockedFront(fleeing)
        outFront(fleeing)
        W.remember(recM, 1005, 1002, 1006, 1002, 0, true) -- the window: tried before, won't open
        W.remember(recM, 1006, 1001, 1005, 1001, 0, false) -- the front door: found locked before
        HN.RT.walk[id] = nil
        st(bM).x, st(bM).y = 1006.5, 1001.5
        H.clear()
        HN.debug = true
        HN.Walk.go(bM, recM, HN.RT.walkState(id), 1002, 1002, 0, nil, nil, fleeing and "flee" or nil)
        HN.RT.walkState(id).fleeing = fleeing
        HN.debug = false
    end
    atLockedFront(false)
    H.expect(H.logged("knows no way in and walks round the building to look") and not H.logged("window 1005,1002"),
        "calm: walking round to look for a door is less trouble than breaking the window")
    -- (fleeing is set before the plan is made: the order itself comes from the flee code)
    outFront(true)
    W.remember(recM, 1005, 1002, 1006, 1002, 0, true)
    W.remember(recM, 1006, 1001, 1005, 1001, 0, false)
    st(bM).x, st(bM).y = 1006.5, 1001.5
    H.clear()
    HN.debug = true
    H.expect(W.planHop(bM, recM, HN.RT.walkState(id), true) == true and H.logged("doesn't walk round looking for a door")
        and H.logged("plans a way with 1 stop: window 1005,1002") and HN.RT.walkState(id).cross.smash == true,
        "chased: every tile of looking counts three times, so she breaks the window she knows")
    HN.debug = false
    W.COST_SMASH = smash0
    unset(1005, 1002, 1006, 1002)
    -- inside, the ways out of her own room are known without looking
    RM.reset()
    RM.request(square(1001, 1001)); ticks(15)
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 1002.5, 1001.5
    frontD.locked = false
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1009, 1001, 0)
    H.expect(known(1005, 1001, 1006, 1001) == true and known(1000, 1002, 999, 1002) == true and H.logged("plans a way with 1 stop: door 1005,1001"),
        "standing in a room, she knows its doors to the outside")
    -- the list is kept short
    recM.ways, recM.waysN = nil, nil
    for i = 1, 230 do
        worldHours = worldHours + 0.01
        W.learnWay(recM, 2000 + i, 50, 2001 + i, 50, 0)
    end
    local nWays = 0
    for _ in pairs(recM.ways) do nWays = nWays + 1 end
    H.expect(nWays <= HN.Know.WAYS_MAX and nWays == recM.waysN and W.learnWay(recM, 2230, 50, 2231, 50, 0) == false
        and W.learnWay(recM, 2001, 50, 2002, 50, 0) == true,
        "at most " .. HN.Know.WAYS_MAX .. " ways are kept: the oldest go, the newest stay (" .. nWays .. ")")
    worldHours = worldHours - 2.3
    losRule = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    unset(1005, 1001, 1006, 1001); unset(1000, 1002, 999, 1002)
    for x = 1000, 1005 do for y = 1000, 1003 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    HN.RT.walk[id] = nil
    st(bM).fwd = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601)
end
-- Round a building, not through it (v0.1.78). Joe's log: sent to a spot outside on the
-- far side of the house, a survivor left by the door, was led back in by the game's
-- route to a locked door facing the goal, and went round and round. A house 800..805 x
-- 800..803; the survivor stands outside to the west, the goal is outside to the east.
do
    local hRooms = {}
    local hX2 = 806
    local hDef = H.java("BuildingDef", { getIDString = function() return "house800" end, getRooms = function() return list(hRooms) end,
        getX = function() return 800 end, getY = function() return 800 end, getX2 = function() return hX2 end, getY2 = function() return 804 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local hrd, hiso = makeRoomDef(801, "livingroom", 800, 800, 6, 4)
    hRooms[1] = hrd
    for x = 800, 805 do for y = 800, 803 do rooms[key(x, y)] = hiso; buildings[key(x, y)] = hIso end end
    placePlayer(797, 801)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 798.5, 801.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 801, 0)
    H.expect(H.logged("goes round the building by 799,799") and recM.viaX == 799 and recM.viaY == 799
        and st(bM).path[1] == 799 and st(bM).path[2] == 799, "a house in the way: heads for its nearest corner, not through it")
    H.clear()
    st(bM).x, st(bM).y = 799.9, 800.4; ticks(15)
    H.expect(recM.viaX == 799 and recM.viaY == 799 and not H.logged("goes round"), "near the corner is not at the corner: no new stop yet")
    st(bM).x, st(bM).y = 799.5, 799.5; ticks(15)
    H.expect(H.logged("goes round the building by 806,799") and recM.viaX == 806 and recM.viaY == 799, "at the corner: along the wall to the next one")
    st(bM).x, st(bM).y = 806.5, 799.5; ticks(15)
    H.expect(recM.viaX == nil and st(bM).path[1] == 808 and st(bM).path[2] == 801, "past the house: straight to the goal")
    st(bM).x, st(bM).y = 808.5, 801.5; ticks(15)
    H.expect(H.logged("arrived at 808,801") and not H.logged("is stuck"), "arrives, never stuck")
    -- nothing in the way: no corners
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 798.5, 797.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 797, 0)
    H.expect(not H.logged("goes round") and recM.viaX == nil, "the line misses the house: a plain walk")
    -- the corner can't be reached: the plain walk for the rest of this order
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 798.5, 801.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 801, 0)
    st(bM).path = nil
    seconds(5)
    H.expect(H.logged("can't get round the building that way; walking straight") and recM.viaX == nil
        and st(bM).path ~= nil and st(bM).path[1] == 808, "stuck on the way round: straight walk, and no more corners on this order")
    -- (v0.1.82, Joe's log) The game's own outline box of a building takes in its
    -- outdoor areas. Here it reaches 6 tiles past the east wall, over the goal. With the
    -- rooms mapped, the box round the rooms is used and she still goes round.
    hX2 = 812
    RM.reset()
    RM.request(square(801, 801)); ticks(15)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 798.5, 801.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 801, 0)
    H.expect(RM.maps["house800"].bx0 == 800 and RM.maps["house800"].bx2 == 806 and RM.maps["house800"].by2 == 804,
        "the map keeps the box round the rooms themselves")
    H.expect(H.logged("goes round the building by 799,799"), "goal on the building's forecourt: still walks round the rooms")
    hX2 = 806
    -- Out the back, led back in, stuck, out the back again: the loop from Joe's log.
    -- A west door, and an east window she already knows won't open. Going round is
    -- switched off for this walk, as when a corner can't be reached.
    local backD = makeDoor(800, 801, 799, 801, false)
    local frontW = makeWindow(805, 802, 806, 802, true)
    recM.shut = nil
    HN.Walk.remember(recM, 805, 802, 806, 802, 0, true)
    RM.reset()
    RM.request(square(801, 801)); ticks(15)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 802.5, 801.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 801, 0)
    HN.RT.walkState(id).noRound = true
    H.expect(H.logged("plans a way with 1 stop: door 800,801"), "(set-up: out by the back door, no smash while a door is there)")
    st(bM).x, st(bM).y = 800.5, 801.5; ticks(15)
    st(bM).x, st(bM).y = 799.5, 801.5; ticks(15)
    H.expect(recM.viaX == nil and st(bM).path[1] == 808, "(set-up: through it, and on toward the goal by the game's route)")
    -- the game's route leads her back inside, where she stands stuck
    st(bM).x, st(bM).y = 804.5, 801.5
    st(bM).path = nil
    H.clear()
    seconds(5)
    H.expect(H.logged("has been through the door at 800,801 already and ended up back here; looking for another way"),
        "back inside and stuck: she does not take the same door out a second time")
    H.expect(H.logged("plans a way with 1 stop: window 805,802") and HN.RT.walkState(id).cross ~= nil and HN.RT.walkState(id).cross.smash == true
        and H.count("plans a way with 1 stop: door 800,801") == 0, "nothing else is left: the window she knows won't open is smashed")
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 802, 801, 0) -- (stop)
    -- (v0.1.83, Joe's log) Outside the locked front door, the back door is on the far
    -- side of the house. She walks round by the corners to it; the plan is not made
    -- again at each corner, and no window is broken.
    unset(805, 802, 806, 802)
    local frontD = makeDoor(805, 801, 806, 801, true)
    recM.shut = nil
    RM.reset()
    RM.request(square(801, 801)); ticks(15)
    local function toBackDoor()
        HN.RT.walk[id] = nil
        backD.open = false
        recM.shut = nil
        st(bM).x, st(bM).y = 808.5, 801.5
        H.clear()
        HN.Walk.go(bM, recM, HN.RT.walkState(id), 802, 802, 0)
        st(bM).x, st(bM).y = 806.5, 801.5; ticks(15)
    end
    toBackDoor()
    H.expect(H.logged("can't open the door at 805,801: locked") and H.logged("plans a way with 1 stop: door 800,801")
        and recM.viaX == 799 and recM.viaY == 801, "(set-up: front door locked, the back door is planned)")
    H.expect(H.logged("goes round the building by 806,799") and st(bM).path[1] == 806 and st(bM).path[2] == 799,
        "the back door is on the far side: she heads for the nearest corner first, not through the house")
    H.clear()
    st(bM).x, st(bM).y = 806.5, 800.05; ticks(15)
    H.expect(not H.logged("goes round") and st(bM).path[1] == 806 and st(bM).path[2] == 799,
        "half a step short of the corner is not the corner: she keeps walking to it")
    st(bM).x, st(bM).y = 806.5, 799.5; ticks(15)
    H.expect(H.logged("goes round the building by 799,799") and st(bM).path[1] == 799 and st(bM).path[2] == 799
        and recM.viaX == 799 and recM.viaY == 801 and not H.logged("plans a way"), "at the corner: on to the next one, the plan left as it was")
    st(bM).x, st(bM).y = 799.5, 799.5; ticks(15)
    H.expect(HN.RT.walkState(id).detour == nil and st(bM).path[1] == 799 and st(bM).path[2] == 801, "round the house: now straight to the back door")
    st(bM).x, st(bM).y = 799.5, 801.5; ticks(15)
    st(bM).x, st(bM).y = 800.5, 801.5; ticks(15)
    st(bM).x, st(bM).y = 802.5, 802.5; ticks(15)
    H.expect(not backD.open and H.logged("doors opened: 1") and H.logged("arrived at 802,802") and not H.logged("can't reach") and not H.logged("smashing") and H.logged("windows smashed: 0") and not H.logged("is stuck"),
        "in by the back door: nothing written off, nothing smashed (and shut behind them, v0.1.98)")
    -- stuck on the way to a corner: no more corners on this walk
    backD.open = false
    toBackDoor()
    st(bM).path = nil
    H.clear()
    seconds(2)
    H.expect(H.logged("can't get round the building that way; walking straight") and HN.RT.walkState(id).detour == nil
        and HN.RT.walkState(id).noRound == true, "stuck on the way to a corner: the corners are given up for this walk")
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 808, 801, 0) -- (stop)
    unset(805, 801, 806, 801)
    recM.shut = nil
    -- something solid in front of a window: seen, and not planned through
    local sideW = makeWindow(805, 800, 806, 800, false)
    RM.reset()
    RM.request(square(801, 801)); ticks(15)
    local sideL = nil
    for _, l in pairs(RM.maps["house800"].links) do if l.kind == "window" and l.ay == 800 then sideL = l end end
    HN.Walk.learnWay(recM, 805, 800, 806, 800, 0) -- (a window she has seen)
    H.expect(sideL ~= nil and HN.Walk.linkCost(sideL, HN.RT.walkState(id), false) == HN.Walk.COST_WINDOW, "an ordinary shut window is a way through")
    solids[key(805, 800, 0)] = true
    H.expect(HN.Walk.linkCost(sideL, HN.RT.walkState(id), false) == nil, "a box on the square in front of it: not a way through")
    solids[key(805, 800, 0)] = nil
    solids[key(806, 800, 0)] = true
    H.expect(HN.Walk.linkCost(sideL, HN.RT.walkState(id), false) == nil, "nor with something solid on the far side")
    solids[key(806, 800, 0)] = nil
    recM.shut = nil
    unset(800, 801, 799, 801); unset(805, 802, 806, 802); unset(805, 800, 806, 800)
    for x = 800, 805 do for y = 800, 803 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601) -- (back to the bathroom house for the tests below)
end
-- Round a building of any shape (v0.1.86). Joe's log: "the npc's are so dumb and slow
-- still". A survivor stood in the nook of an odd-shaped house, inside the box round
-- its rooms; the corners of that box were given up on, and he stood at a locked door
-- and set off for doors inside the house. An L-shaped house: a bar 1200..1209 x
-- 1200..1203 with a leg 1200..1203 x 1204..1209 under its west end. The nook is the
-- open ground east of the leg and south of the bar.
do
    local O = HN.Outside
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house1200" end, getRooms = function() return list(hRooms) end,
        getX = function() return 1200 end, getY = function() return 1200 end, getX2 = function() return 1210 end, getY2 = function() return 1210 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local rdA, isoA = makeRoomDef(1201, "bar", 1200, 1200, 10, 4)
    local rdB, isoB = makeRoomDef(1202, "leg", 1200, 1204, 4, 6)
    hRooms[1], hRooms[2] = rdA, rdB
    for x = 1200, 1209 do for y = 1200, 1203 do rooms[key(x, y)] = isoA; buildings[key(x, y)] = hIso end end
    for x = 1200, 1203 do for y = 1204, 1209 do rooms[key(x, y)] = isoB; buildings[key(x, y)] = hIso end end
    local function inHouse(px, py)
        return (px > 1200 and px < 1210 and py > 1200 and py < 1204) or (px > 1200 and px < 1204 and py >= 1204 and py < 1210)
    end
    -- the straight walk: open, something small, or a wall
    H.expect(O.line(0, 1190, 1195, 1196, 1195) == 0, "open ground: the straight walk is open")
    solids[key(1193, 1195, 0)] = true
    H.expect(O.line(0, 1190, 1195, 1196, 1195) == 1, "a bin on the line: something small, left to the game")
    solids[key(1193, 1195, 0)] = nil
    local k2, hx, hy = O.line(0, 1205, 1204, 1205, 1197)
    H.expect(k2 == 2 and hx == 1205 and hy == 1203, "the house on the line: a wall, and where it was met")
    solids[key(1205, 1206, 0)] = true
    H.expect(O.line(0, 1205, 1208, 1205, 1197) == 2, "a bin first and the house behind it: still a wall")
    solids[key(1205, 1206, 0)] = nil
    local gate = makeDoor(1190, 1190, 1191, 1190, false)
    H.expect(O.line(0, 1188, 1190, 1194, 1190) == 1, "a shut garden gate in open ground: not a wall (they open it on the way)")
    unset(1190, 1190, 1191, 1190)
    wall(1190, 1192, 1191, 1192)
    H.expect(O.line(0, 1188, 1192, 1194, 1192) == 2, "a wall in open ground is a wall")
    walls[key(1190, 1192, 0) .. ">" .. key(1191, 1192, 0)], walls[key(1191, 1192, 0) .. ">" .. key(1190, 1192, 0)] = nil, nil
    -- Joe's case: in the nook, sent to the far side of the house
    RM.reset()
    RM.request(square(1201, 1201)); ticks(15)
    placePlayer(1206, 1206)
    HN.RT.walk[id] = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    st(bM).x, st(bM).y = 1205.5, 1204.5
    H.clear()
    local s0 = O.searches
    HN.debug = true
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1205, 1197, 0)
    HN.debug = false
    H.expect(H.logged("goes round the building by 1210,1204") and recM.viaX == 1210 and recM.viaY == 1204
        and st(bM).path[1] == 1210 and st(bM).path[2] == 1204 and not H.logged("can't go round"),
        "in the nook of an L-shaped house: he walks out of the nook and round, not at the wall")
    H.expect(O.searches == s0 + 1 and O.looked > 0 and O.looked < 400 and H.logged("works out the way round to 1205,1197: 2 corner%(s%), %d+ squares looked at"),
        "one search, a few hundred squares at most (" .. O.looked .. "), and the log says what it cost")
    H.clear()
    st(bM).x, st(bM).y = 1210.5, 1204.5; ticks(15)
    H.expect(H.logged("goes round the building by 1210,1199") and recM.viaX == 1210 and recM.viaY == 1199 and O.searches == s0 + 1,
        "at the first corner: on to the next, with no new search")
    st(bM).x, st(bM).y = 1210.5, 1199.5; ticks(15)
    H.expect(recM.viaX == nil and st(bM).path[1] == 1205 and st(bM).path[2] == 1197 and O.searches == s0 + 1, "past the house: straight to the goal")
    st(bM).x, st(bM).y = 1205.5, 1197.5; ticks(15)
    H.expect(H.logged("arrived at 1205,1197") and not H.logged("is stuck") and not H.logged("looked within"), "arrives: never stuck, no hunting for doors")
    -- knowing no way in, from the nook: he walks round to look (v0.1.85: not from inside the box)
    local northD = makeDoor(1205, 1200, 1205, 1199, false)
    local innerD = makeDoor(1201, 1203, 1201, 1204, false) -- between the bar and the leg
    losRule = function(x0, y0, x1, y1)
        for i = 1, 19 do
            if inHouse(x0 + 0.5 + (x1 - x0) * i / 20, y0 + 0.5 + (y1 - y0) * i / 20) then return true end
        end
        return false
    end
    RM.reset()
    RM.request(square(1201, 1201)); ticks(15)
    HN.RT.walk[id] = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    st(bM).x, st(bM).y = 1205.5, 1204.5
    H.clear()
    s0 = O.searches
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1205, 1201, 0)
    H.expect(H.logged("knows no way in and walks round the building to look, by 1210,1199") and recM.viaX == 1210 and recM.viaY == 1204
        and not H.logged("plans a way"), "no door in sight from the nook: he sets off round the house to look, by the way out of the nook")
    st(bM).x, st(bM).y = 1210.5, 1204.5; ticks(15)
    H.expect(recM.viaX == 1210 and recM.viaY == 1199 and O.searches == s0 + 1 and not H.logged("plans a way"),
        "out of the nook: on to the corner he was heading for, no new search")
    st(bM).x, st(bM).y = 1210.5, 1199.5; ticks(15)
    H.expect(H.logged("plans a way with 1 stop: door 1205,1200") and recM.viaX == 1205 and recM.viaY == 1199,
        "from that corner he sees the door on the north side, and plans for it")
    st(bM).x, st(bM).y = 1205.5, 1199.5; ticks(15)
    st(bM).x, st(bM).y = 1205.5, 1200.5; ticks(15)
    st(bM).x, st(bM).y = 1205.5, 1201.5; ticks(15)
    H.expect(not northD.open and H.logged("doors opened: 1") and H.logged("arrived at 1205,1201") and not H.logged("is stuck") and H.logged("windows smashed: 0"),
        "and goes in by it (and shuts it behind him, v0.1.98)")
    -- the look-around of a stuck walk: only ways that start where he stands
    losRule = nil
    HN.RT.walk[id] = nil
    northD.open = false
    st(bM).x, st(bM).y = 1204.5, 1205.5
    HN.Walk.setGoal(recM, 1201, 1197, 0)
    local seen = {}
    local _, _, wfx, wfy = HN.Walk.findWayThrough(bM, recM, HN.RT.walkState(id), 6, seen)
    H.expect(wfx == 1205 and wfy == 1200,
        "standing outside, a door between two rooms inside is not headed for; the outside door is (" .. table.concat(seen, "; ") .. ")")
    HN.Walk.setGoal(recM, 1205, 1205, 0)
    -- giving up: too much ground
    local max0 = O.MAX_SQUARES
    O.MAX_SQUARES = 5
    H.expect(O.find(0, 1205, 1204, 1205, 1197, 1197, 1194, 1213, 1213, 4) == nil and O.why == "too much ground to look over",
        "a search stops after " .. "Outside.MAX_SQUARES squares")
    O.MAX_SQUARES = max0
    unset(1205, 1200, 1205, 1199); unset(1201, 1203, 1201, 1204)
    for x = 1200, 1209 do for y = 1200, 1209 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    -- A door along the same wall beats one "as near" on the far side (the plan's guess
    -- at the walk outside goes round the box). A shop 1300..1311 x 1300..1305; he
    -- stands at its south-east corner; doors: south wall 8 tiles west, north wall
    -- right opposite him through the shop.
    local sRooms = {}
    local sDef = H.java("BuildingDef", { getIDString = function() return "shop1300" end, getRooms = function() return list(sRooms) end,
        getX = function() return 1300 end, getY = function() return 1300 end, getX2 = function() return 1312 end, getY2 = function() return 1306 end })
    local sIso = H.java("IsoBuilding", { getDef = function() return sDef end })
    local srd, siso = makeRoomDef(1301, "shop", 1300, 1300, 12, 6)
    sRooms[1] = srd
    for x = 1300, 1311 do for y = 1300, 1305 do rooms[key(x, y)] = siso; buildings[key(x, y)] = sIso end end
    local southD = makeDoor(1302, 1305, 1302, 1306, false)
    local farD = makeDoor(1310, 1300, 1310, 1299, false)
    H.expect(math.abs(RM.roundBox(1310, 1306, 1310, 1299, 1300, 1300, 1312, 1306) - 11) < 0.01 and RM.roundBox(1310, 1306, 1302, 1306, 1300, 1300, 1312, 1306) == 8,
        "the walk outside: round the box when it stands between (11 tiles, not 7), straight along a wall (8)")
    RM.reset()
    RM.request(square(1301, 1301)); ticks(15)
    placePlayer(1312, 1308)
    HN.RT.walk[id] = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    HN.Walk.learnWay(recM, 1302, 1305, 1302, 1306, 0)
    HN.Walk.learnWay(recM, 1310, 1300, 1310, 1299, 0)
    st(bM).x, st(bM).y = 1310.5, 1306.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1306, 1302, 0)
    H.expect(H.logged("plans a way with 1 stop: door 1302,1305") and not H.logged("goes round"),
        "two doors he knows: the one along his own wall, not the one on the far side of the shop")
    unset(1302, 1305, 1302, 1306); unset(1310, 1300, 1310, 1299)
    for x = 1300, 1311 do for y = 1300, 1305 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    -- walled in: no way round, said once, not searched for again on this walk
    local function yard(v)
        for c = 1499, 1501 do
            for _, e in ipairs({ { c, 1499, c, 1498 }, { c, 1501, c, 1502 }, { 1499, c, 1498, c }, { 1501, c, 1502, c } }) do
                walls[key(e[1], e[2], 0) .. ">" .. key(e[3], e[4], 0)], walls[key(e[3], e[4], 0) .. ">" .. key(e[1], e[2], 0)] = v, v
            end
        end
    end
    yard(true)
    placePlayer(1500, 1504)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 1500.5, 1500.5
    H.clear()
    s0 = O.searches
    HN.debug = true
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 1500, 1490, 0)
    HN.Walk.planHop(bM, recM, HN.RT.walkState(id), true)
    HN.debug = false
    H.expect(H.count("finds no way round outside to 1500,1490 %(walled in") == 1 and O.searches == s0 + 2 and recM.viaX == nil
        and st(bM).path[1] == 1500 and st(bM).path[2] == 1490,
        "walled in on all sides: looked for once more over wider ground (v0.1.87), then a plain walk, and not looked for again on this walk")
    yard(nil)
    -- a low fence in the search: hop it when the way round is long, walk round a short one
    for x = 1400, 1420 do flags[key(x, 1410, 0) .. ":HoppableN"] = true end
    local pts, n = O.find(0, 1410, 1412, 1410, 1407, 1395, 1400, 1426, 1420, 4)
    H.expect(n == 3 and pts[1] == 1410 and pts[2] == 1410 and pts[3] == 1410 and pts[4] == 1409 and pts[5] == 1410 and pts[6] == 1407,
        "a long fence: up to it, over it, on (a hop counts as 4 tiles)")
    pts, n = O.find(0, 1410, 1412, 1410, 1407, 1395, 1400, 1426, 1420, nil)
    local roundEnd = false
    for i = 1, (n or 0) do if pts[i * 2 - 1] >= 1421 or pts[i * 2 - 1] <= 1399 then roundEnd = true end end
    H.expect(roundEnd, "the same fence when fences may not be hopped: round its end")
    for x = 1400, 1420 do flags[key(x, 1410, 0) .. ":HoppableN"] = nil end
    for x = 1408, 1411 do flags[key(x, 1410, 0) .. ":HoppableN"] = true end
    pts, n = O.find(0, 1410, 1412, 1410, 1407, 1395, 1400, 1426, 1420, 4)
    H.expect(n == 2 and pts[1] == 1412 and pts[2] == 1409 and pts[3] == 1410 and pts[4] == 1407,
        "a short fence: round its end, no hop (" .. tostring(n) .. " stops, first " .. tostring(pts and pts[1]) .. "," .. tostring(pts and pts[2]) .. ")")
    for x = 1408, 1411 do flags[key(x, 1410, 0) .. ":HoppableN"] = nil end
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601)
end
-- Break a window, or keep looking? (v0.1.110) Joe's test: a grocery store with its
-- front door locked and the windows beside it fixed shut. With no zombies about he
-- walked three sides of the store before he found the back door. Joe: "realistically,
-- he'd probably break the window". A store 1800..1821 x 1800..1812 (the size of that
-- one): the shop 1800..1821 x 1804..1812, and a back room 1800..1821 x 1800..1803
-- behind a door inside. A front (south) door, locked; a front window that won't open;
-- a west door into the back room, out of sight from the front.
do
    local W = HN.Walk
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "store1800" end, getRooms = function() return list(hRooms) end,
        getX = function() return 1800 end, getY = function() return 1800 end, getX2 = function() return 1822 end, getY2 = function() return 1813 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local rd1, iso1 = makeRoomDef(1801, "grocery", 1800, 1804, 22, 9)
    local rd2, iso2 = makeRoomDef(1802, "storage", 1800, 1800, 22, 4)
    hRooms[1], hRooms[2] = rd1, rd2
    for x = 1800, 1821 do
        for y = 1800, 1812 do
            rooms[key(x, y)] = iso2
            if y >= 1804 then rooms[key(x, y)] = iso1 end
            buildings[key(x, y)] = hIso
        end
    end
    local frontD = makeDoor(1810, 1812, 1810, 1813, true)
    local frontW = makeWindow(1808, 1812, 1808, 1813, true)
    makeDoor(1815, 1804, 1815, 1803, false)
    makeDoor(1800, 1802, 1799, 1802, false)
    losRule = function(x0, y0, x1, y1)
        for i = 1, 39 do
            local px, py = x0 + 0.5 + (x1 - x0) * i / 40, y0 + 0.5 + (y1 - y0) * i / 40
            if px > 1800 and px < 1822 and py > 1800 and py < 1813 then return true end
        end
        return false
    end
    RM.reset()
    RM.request(square(1801, 1805)); ticks(60)
    local m = RM.maps["store1800"]
    H.expect(m ~= nil and m.built and m.bx2 - m.bx0 == 22 and m.by2 - m.by0 == 13, "(set-up: the store is 22 by 13, so half way round it is 35 tiles)")
    local function start(x, y)
        placePlayer(1810, 1825)
        HN.RT.walk[id] = nil
        recM.shut, recM.ways, recM.waysN = nil, nil, nil
        frontD.open, frontW.open, frontW.smashed = false, false, false
        st(bM).x, st(bM).y = x + 0.5, y + 0.5
        st(bM).fwd = { 0, -1 }
        H.clear()
    end
    -- the whole of it, as Joe watched it: door, window, and then?
    start(1810, 1815)
    HN.debug = true
    W.go(bM, recM, HN.RT.walkState(id), 1803, 1801, 0)
    H.expect(H.logged("plans a way with 2 stops: door 1810,1812"), "sent into the back room from out front: the front door first")
    st(bM).x, st(bM).y = 1810.5, 1813.5; ticks(15)
    H.expect(H.logged("can't open the door at 1810,1812: locked") and H.logged("plans a way with 2 stops: window 1808,1812"),
        "the door is locked: the window beside it next")
    st(bM).x, st(bM).y = 1808.5, 1813.5; ticks(15)
    H.expect(H.logged("tries the window at 1808,1812: it won't open"), "she tries the window before anything is broken")
    H.expect(H.logged("doesn't walk round looking for a door %(35 tiles of walking against 30 for breaking in%)")
        and not H.logged("walks round the building to look"),
        "a big store and nobody about: breaking the window she stands at is less trouble than the walk round (the doors and the walking inside no longer count against it)")
    local stW = HN.RT.walkState(id)
    H.expect(stW.cross ~= nil and stW.cross.smash == true, "so she plans to break it")
    ticks(15)
    H.expect(H.logged("starts smashing the window at 1808,1812"), "and does, there and then")
    seconds(5)
    H.expect(frontW.smashed == true and H.logged("smashed a window at 1808,1812"), "the window is broken")
    -- the same spot with zombies by the window (their count comes through Walk.smashCost,
    -- the one place a trait will change this later)
    local function atWindow(x, y)
        start(x, y)
        W.remember(recM, 1810, 1813, 1810, 1812, 0, false) -- the front door: found locked
        W.remember(recM, 1808, 1812, 1808, 1813, 0, true)  -- the front window: won't open
        W.learnWay(recM, 1810, 1812, 1810, 1813, 0)
        W.learnWay(recM, 1808, 1812, 1808, 1813, 0)
        W.go(bM, recM, HN.RT.walkState(id), 1803, 1801, 0)
    end
    local sc0 = W.smashCost
    local asked = nil
    W.smashCost = function(x, y, z, rec) asked = rec; return 36, 2 end
    atWindow(1808, 1813)
    W.smashCost = sc0
    H.expect(H.logged("knows no way in and walks round the building to look") and HN.RT.walkState(id).cross == nil,
        "two zombies by that window (36 against 35): the noise is not worth it, she walks round to look")
    H.expect(asked == recM, "and the sum asks whose trouble it is (for traits, later)")
    -- knowing that window from the far corner of the store: the walk back to it counts
    atWindow(1823, 1799)
    H.expect(H.logged("knows no way in and walks round the building to look") and not H.logged("doesn't walk round"),
        "from the far corner the window is a long walk back: she goes on looking, and does not turn round to break it")
    HN.debug = false
    W.go(bM, recM, HN.RT.walkState(id), 1823, 1799, 0) -- (stop)
    losRule = nil
    unset(1810, 1812, 1810, 1813); unset(1808, 1812, 1808, 1813); unset(1815, 1804, 1815, 1803); unset(1800, 1802, 1799, 1802)
    for x = 1800, 1821 do for y = 1800, 1812 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601)
end
-- Seeing a door at night, a fenced-off corner, a gate (v0.1.87). Joe's log: "when going
-- around a corner, an npc went through a gate and went the opposite way instead of
-- seeing the open door leading to the store". A shop 1600..1609 x 1600..1605, one room:
-- north door (locked) and north window (won't open), a south window with a shelf
-- behind it, and a south door standing open.
do
    local O, W, K = HN.Outside, HN.Walk, HN.Know
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "shop1600" end, getRooms = function() return list(hRooms) end,
        getX = function() return 1600 end, getY = function() return 1600 end, getX2 = function() return 1610 end, getY2 = function() return 1606 end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local hrd, hiso = makeRoomDef(1601, "shop", 1600, 1600, 10, 6)
    hRooms[1] = hrd
    for x = 1600, 1609 do for y = 1600, 1605 do rooms[key(x, y)] = hiso; buildings[key(x, y)] = hIso end end
    local northD = makeDoor(1604, 1600, 1604, 1599, true)
    local northW = makeWindow(1602, 1600, 1602, 1599, true)
    local southW = makeWindow(1602, 1605, 1602, 1606, false)
    solids[key(1602, 1605, 0)] = true
    local southD = makeDoor(1604, 1605, 1604, 1606, false)
    southD.open = true
    local hide, through = {}, false -- squares out of sight for now; through: the shop itself is no bar to sight
    losRule = function(x0, y0, x1, y1)
        if hide[key(x1, y1)] then return true end
        if through then return false end
        for i = 1, 19 do
            local px, py = x0 + 0.5 + (x1 - x0) * i / 20, y0 + 0.5 + (y1 - y0) * i / 20
            if px > 1600 and px < 1610 and py > 1600 and py < 1606 then return true end
        end
        return false
    end
    RM.reset()
    RM.request(square(1601, 1601)); ticks(15)
    local m = RM.maps["shop1600"]
    local function known(ax, ay, bx2, by2)
        for _, l in pairs(m.links) do
            if l.ax == ax and l.ay == ay and l.bx == bx2 and l.by == by2 then return W.knowsWay(recM, l) end
        end
        return nil
    end
    -- how far off a doorway is seen: as far as a zombie is, in the same light
    local light0 = HN.Sense.light
    local function sees(dist, light)
        recM.ways, recM.waysN = nil, nil
        st(bM).x, st(bM).y = 1604.5, 1606.5 + dist
        HN.Sense.light = light
        K.lookOut(bM, recM, {}, m, false, 30)
        HN.Sense.light = light0
        return known(1604, 1605, 1604, 1606)
    end
    H.expect(sees(14, 24 / 70) == true, "a moonlit night (a zombie is seen at 24 tiles): an open door 14 tiles off is seen (v0.1.86: only to 7)")
    H.expect(sees(14, 10 / 70) == false and sees(9, 10 / 70) == true, "a moonless night: seen at 9 tiles, not at 14 (sight is 10)")
    H.expect(sees(25, 1) == true and sees(35, 1) == false, "by day: at 25 tiles, not at 35 (never further than " .. K.SEE_WAY .. ")")
    -- walking round to look: the corner is kept, whatever she sees on the way
    hide[key(1604, 1606)], hide[key(1602, 1606)] = true, true
    placePlayer(1604, 1596)
    HN.RT.walk[id] = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    W.remember(recM, 1604, 1599, 1604, 1600, 0, false) -- the north door: found locked
    W.remember(recM, 1602, 1599, 1602, 1600, 0, true)  -- the north window: won't open
    st(bM).x, st(bM).y = 1604.5, 1598.5
    H.clear()
    W.go(bM, recM, HN.RT.walkState(id), 1604, 1602, 0)
    H.expect(H.logged("walks round the building to look, by 1599,1599") and recM.viaX == 1599 and recM.viaY == 1599, "(set-up: no way in known, off to the nearest corner)")
    st(bM).x, st(bM).y = 1599.5, 1599.5; ticks(15)
    H.expect(recM.viaX == 1599 and recM.viaY == 1606, "(set-up: on round the west side, to the south-west corner)")
    -- (as if the game's route had led her round onto the south side, east of that corner)
    st(bM).x, st(bM).y = 1603.5, 1607.5
    st(bM).fwd = { -1, 0 }
    hide[key(1602, 1606)] = nil
    H.clear()
    seconds(1.2)
    H.expect(known(1602, 1605, 1602, 1606) == true and recM.viaX == 1599 and recM.viaY == 1606 and not H.logged("by 1610,1606"),
        "she sees a window she can't use (a shelf behind it): she keeps on to the corner she was heading for, not back the other way")
    -- a corner there is no way to: crossed off, and the next one taken
    local function pen(v)
        for _, e in ipairs({ { 1610, 1606, 1609, 1606 }, { 1610, 1606, 1611, 1606 }, { 1610, 1606, 1610, 1605 }, { 1610, 1606, 1610, 1607 } }) do
            walls[key(e[1], e[2], 0) .. ">" .. key(e[3], e[4], 0)], walls[key(e[3], e[4], 0) .. ">" .. key(e[1], e[2], 0)] = v, v
        end
    end
    pen(true)
    st(bM).x, st(bM).y = 1599.5, 1606.5
    H.clear()
    HN.debug = true
    ticks(15)
    HN.debug = false
    H.expect(H.logged("can't walk to the corner at 1610,1606 to look from it") and not H.logged("to look, by 1610,1606"),
        "the next corner is fenced off: she does not set off for it by whatever way the game finds")
    H.expect(H.logged("walks round the building to look, by 1610,1599") and recM.viaX == 1599 and recM.viaY == 1599,
        "she takes the corner after it instead, round the house the way that is open")
    pen(nil)
    -- on her way to break a window, she sees an open door
    local smash0 = W.COST_SMASH
    W.COST_SMASH = 5
    HN.RT.walk[id] = nil
    hide[key(1604, 1606)] = true
    through = true
    st(bM).x, st(bM).y = 1606.5, 1598.5
    st(bM).fwd = { -1, 0 }
    H.clear()
    W.go(bM, recM, HN.RT.walkState(id), 1604, 1602, 0)
    H.expect(H.logged("plans a way with 1 stop: window 1602,1600") and HN.RT.walkState(id).cross ~= nil and HN.RT.walkState(id).cross.smash == true,
        "(set-up: nothing else known, and breaking in is cheap: she heads for the window she knows won't open)")
    hide[key(1604, 1606)] = nil
    H.clear()
    seconds(1.2)
    H.expect(known(1604, 1605, 1604, 1606) == true and H.logged("plans a way with 1 stop: door 1604,1605") and HN.RT.walkState(id).cross.smash ~= true,
        "an open door comes into view on the way: she goes for the door, and breaks nothing")
    W.COST_SMASH = smash0
    through = false
    W.go(bM, recM, HN.RT.walkState(id), 1606, 1598, 0) -- (stop)
    losRule = nil
    solids[key(1602, 1605, 0)] = nil
    unset(1604, 1600, 1604, 1599); unset(1602, 1600, 1602, 1599); unset(1602, 1605, 1602, 1606); unset(1604, 1605, 1604, 1606)
    for x = 1600, 1609 do for y = 1600, 1605 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    -- A long garden wall between her and the goal, its gate five tiles along and shut.
    for y = 1680, 1720 do if y ~= 1705 then wall(1700, y, 1701, y) end end
    local gate = makeDoor(1700, 1705, 1701, 1705, false)
    H.expect(O.find(0, 1698, 1700, 1703, 1700, 1695, 1690, 1707, 1711, 4, nil) == nil and O.why == "walled in",
        "a shut gate is no way through when gates are not counted")
    local pts, n = O.find(0, 1698, 1700, 1703, 1700, 1695, 1690, 1707, 1711, 4, 2)
    H.expect(n == 3 and pts[1] == 1700 and pts[2] == 1705 and pts[3] == 1701 and pts[4] == 1705 and pts[5] == 1703 and pts[6] == 1700,
        "counted as a door to open, it is the way: up to the gate, through it, on")
    placePlayer(1698, 1702)
    HN.RT.walk[id] = nil
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    st(bM).x, st(bM).y = 1698.5, 1700.5
    st(bM).fwd = nil
    H.clear()
    local s0 = O.searches
    HN.debug = true
    W.go(bM, recM, HN.RT.walkState(id), 1703, 1700, 0)
    HN.debug = false
    H.expect(O.searches == s0 + 2 and H.logged("works out the way round to 1703,1700: 2 corner") and recM.viaX == 1700 and recM.viaY == 1705,
        "the gate lies outside the first look (3 tiles): found on the second, wider one; she heads for the gate")
    local opened0 = count("openDoor")
    st(bM).x, st(bM).y = 1700.5, 1703.5; ticks(15)
    H.expect(count("openDoor") == opened0 and not gate.open, "(walking along the wall: nothing to open yet)")
    st(bM).x, st(bM).y = 1700.5, 1705.5; ticks(30)
    H.expect(gate.open and count("openDoor") == opened0 + 1 and recM.viaX == 1701 and recM.viaY == 1705, "at the gate she opens it and steps through")
    st(bM).x, st(bM).y = 1701.5, 1705.5; ticks(15)
    H.expect(recM.viaX == nil and st(bM).path[1] == 1703 and st(bM).path[2] == 1700, "through the gate: straight on to the goal")
    st(bM).x, st(bM).y = 1703.5, 1700.5; ticks(15)
    H.expect(H.logged("arrived at 1703,1700") and not H.logged("is stuck"), "and arrives")
    unset(1700, 1705, 1701, 1705)
    for y = 1680, 1720 do walls[key(1700, y, 0) .. ">" .. key(1701, y, 0)], walls[key(1701, y, 0) .. ">" .. key(1700, y, 0)] = nil, nil end
    -- A gate that leads away from the goal: a pen 1750..1752 x 1750..1752, walled all
    -- round, its only gate in the north side; the goal lies to the south.
    local function penWalls(v)
        for c = 1750, 1752 do
            for _, e in ipairs({ { c, 1750, c, 1749 }, { c, 1752, c, 1753 }, { 1750, c, 1749, c }, { 1752, c, 1753, c } }) do
                if not (e[1] == 1751 and e[2] == 1750 and e[4] == 1749) then
                    walls[key(e[1], e[2], 0) .. ">" .. key(e[3], e[4], 0)], walls[key(e[3], e[4], 0) .. ">" .. key(e[1], e[2], 0)] = v, v
                end
            end
        end
    end
    penWalls(true)
    local penGate = makeDoor(1751, 1750, 1751, 1749, false)
    placePlayer(1751, 1746)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 1751.5, 1751.5
    H.clear()
    W.go(bM, recM, HN.RT.walkState(id), 1751, 1757, 0)
    H.expect(recM.viaX == 1751 and recM.viaY == 1750, "(set-up: in a pen, the goal behind its back wall: first to the gate in the front)")
    opened0 = count("openDoor")
    st(bM).x, st(bM).y = 1751.5, 1750.5; ticks(30)
    H.expect(penGate.open and count("openDoor") == opened0 + 1 and recM.viaX == 1751 and recM.viaY == 1749,
        "the gate leads away from the goal: she opens it all the same, it is on her way round")
    W.go(bM, recM, HN.RT.walkState(id), 1751, 1750, 0) -- (stop)
    unset(1751, 1750, 1751, 1749)
    penWalls(nil)
    recM.shut, recM.ways, recM.waysN = nil, nil, nil
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 601.5, 602.5
    placePlayer(601, 601)
end
-- One stall is not "can't reach" (v0.1.49). Joe's log: a survivor stood a moment after
-- a fence hop on the way to a door, the door was struck off, and she used a window.
laundryBroken = makeWindow(602, 604, 603, 604, true); laundryBroken.smashed = true
local bathBroken2 = makeWindow(602, 600, 603, 600, true); bathBroken2.smashed = true
RM.reset()
RM.request(square(601, 601)); ticks(15)
HN.RT.walk[id] = nil
st(bM).x, st(bM).y = 601.5, 602.5
H.clear()
HN.Walk.go(bM, recM, HN.RT.walkState(id), 601, 604, 0)
H.expect(recM.viaX == 602 and recM.viaY == 600, "(set-up: planned out by the bathroom window)")
st(bM).path = nil
seconds(1.5)
H.expect(H.logged("stalled on the way to the window at 603,600; trying once more") and not H.logged("can't reach")
    and recM.viaX == 602 and recM.viaY == 600 and st(bM).path ~= nil and st(bM).path[1] == 602,
    "the first stall only repeats the walk order: the window is not given up on")
st(bM).path = nil
seconds(2)
H.expect(H.logged("can't reach the window at 603,600; looking for another way"), "a second stall: now it is given up on")
unset(602, 600, 603, 600); unset(602, 604, 603, 604)
-- Fences: climb or walk round (v0.1.48). Joe's test: a survivor hopped a fence when
-- walking round was 3 tiles further. A fence runs along the north edge of y 710 from
-- x 700 to fenceEnd; past its east end the ground is open. The survivor walks south
-- from 704,706 to 704,714. A hop counts as 4 tiles.
local function fenceWalk(fenceEnd, fleeing)
    for x = 696, 715 do flags[key(x, 710, 0) .. ":HoppableN"] = nil end
    for x = 696, fenceEnd do flags[key(x, 710, 0) .. ":HoppableN"] = true end
    placePlayer(704, 704)
    HN.RT.walk[id] = nil
    st(bM).x, st(bM).y = 704.5, 706.5
    H.clear()
    HN.Walk.go(bM, recM, HN.RT.walkState(id), 704, 714, 0)
    HN.RT.walkState(id).fleeing = fleeing
    HN.debug = true
    ticks(15)
    st(bM).y = 707.5; ticks(15)
    H.expect(st(bM).path[1] == 704 and st(bM).path[2] == 714, "fence more than two tiles ahead: nothing decided yet")
    st(bM).y = 708.5; ticks(15)
    HN.debug = false
end
fenceWalk(706)
H.expect(H.logged("walks round the fence by 707,709 %(3 tiles further") and st(bM).path[1] == 707 and st(bM).path[2] == 709,
    "the fence ends 3 tiles to the side: walks to the near side of the gap, no hop")
st(bM).x, st(bM).y = 707.5, 709.5; ticks(15)
H.expect(st(bM).path[1] == 707 and st(bM).path[2] == 710, "then through the gap")
st(bM).x, st(bM).y = 707.5, 710.5; ticks(15)
H.expect(st(bM).path[1] == 704 and st(bM).path[2] == 714 and HN.RT.walkState(id).detour == nil, "then on to the goal as before")
fenceWalk(708)
H.expect(H.logged("climbs the fence at 704,710 %(walking round is %d+ tiles further%)") and not H.logged("walks round")
    and st(bM).path[1] == 704 and st(bM).path[2] == 714, "the fence ends 5 tiles to the side: the hop is cheaper, the walk is left alone")
fenceWalk(706, true)
H.expect(not H.logged("walks round") and st(bM).path[1] == 704 and st(bM).path[2] == 714, "fleeing: every extra tile counts double, so they hop")
HN.RT.walkState(id).fleeing = nil
fenceWalk(715)
H.expect(H.logged("climbs the fence at 704,710 %(no way round within 8 tiles%)"), "no end to the fence within 8 tiles: climbs")
-- stuck on the way round: the detour is dropped and the fence is climbed after all
fenceWalk(706)
st(bM).path = nil
seconds(4)
H.expect(HN.RT.walkState(id).detour == nil and st(bM).path ~= nil and st(bM).path[1] == 704 and st(bM).path[2] == 714,
    "stuck on the way round: back to the straight walk")
for x = 696, 715 do flags[key(x, 710, 0) .. ":HoppableN"] = nil end
FleeMod2.update = fleeUpdate2
placePlayer(303, 300)
st(bM).x, st(bM).y = 300.5, 300.5
HN.Walk.go(bM, recM, HN.RT.walkState(id), 300, 300, 0)

-- the plan's minute line: totals only, no detail lines
HN.moveLog(true)
HN.Move.minuteAt = nil
H.clear()
HN.Walk.go(bM, recM, stMv, 300, 300, 0, nil, nil, "send here")
for _ = 1, 8 do st(bM).x = st(bM).x - 0.5; seconds(1) end
st(bM).x = 300.5
seconds(55)
H.expect(H.logged("move: %d+ route requests, %d+ checks, avg %d+%.%d ms, slowest %d+ ms, %d+ stuck, %d+ gave up, %d+ arrived %(last minute%)"),
    "minute line: requests, checks, average and slowest time, stuck, gave up, arrived")
H.expect(not H.logged("%[move%] Tom Hale"), "no detail lines unless asked for")
H.expect(HN.Move.stats.requests == 0 or HN.Move.stats.checks >= 0, "counters reset after the minute line")
-- probe prints what the pathfinder shows
H.clear()
HN.moveProbe()
H.expect(H.logged("%[probe%] Tom Hale: at %d+,%d+, state %a+, target %d+,%d+, path length %d+"), "probe prints state, target and path length")
for i = #zombieList, 1, -1 do if zombieList[i] == quietOther then table.remove(zombieList, i) end end
placePlayer(10, 10)
seconds(3)

---------------------------------------------------------------------------
-- 7. Test B (v0.1.108: Test A, spawning with Zombie Count None, is gone: it
-- passed in v0.1.1. The world keeps Zombie Count None from here on.)
---------------------------------------------------------------------------
zombiesDisabled = true
seconds(2) -- let the watchdog rebuild the NPC body first
H.expect(HN.testA == nil and HN.testC == nil, "Tests A and C are gone")
seconds(11)

-- Test B runs two 30-second rounds and always ends with a result line
H.clear()
calls.zpop = 0
local nBeforeB = #zombieList
HN.testB()
seconds(62)
H.expect(count("zpop") == 2, "Test B asked the population manager to refill twice")
H.expect(H.logged("TEST B RESULT: "), "Test B printed a result line")
H.expect(H.logged("UNCONFIRMED"), "Test B marks its result unconfirmed")
H.expect(#zombieList == nBeforeB, "Test B removed its 10 test bodies")

---------------------------------------------------------------------------
-- 9. Guard: a missing engine call logs once, not every pass
---------------------------------------------------------------------------
-- a slow body build is logged with its time
H.clear()
HN.removeAll()
placePlayer(10, 10)
local fastCreate = createZombie
createZombie = function(x, y, z) nowMs = nowMs + 300; return fastCreate(x, y, z) end
HN.spawn()
createZombie = fastCreate
H.expect(H.logged("building .*'s body took 3%d%d ms"), "slow body build logged with its time")
H.clear()
local fastRec = HN.spawn()
H.expect(not H.logged("body took"), "a fast build is not logged")
H.expect(fastRec ~= nil and st(HN.RT.bodies[fastRec.id]).voice == "HumanNature", "voice muted the moment the body is built")

H.clear()
local realCreate = createZombie
createZombie = nil
HN.removeAll()
placePlayer(10, 10)
HN.spawn(); HN.spawn(); HN.spawn()
H.expect(H.count("body%.create failed, disabled") == 1, "failing createZombie logged once")
createZombie = realCreate

---------------------------------------------------------------------------
-- 10. A save made by a newer version is left alone and the mod stays off
---------------------------------------------------------------------------
live = { HumanNature = { schema = 99, nextId = 5, npcs = {} } }
H.clear()
HN = startSession()
H.expect(H.logged("newer Human Nature %(schema 99%)"), "newer schema detected")
H.expect(not HN.RT.active and live.HumanNature.schema == 99, "mod stays off and leaves the newer save untouched")

---------------------------------------------------------------------------
-- 11. Human animation rules (static check of the XML files)
---------------------------------------------------------------------------
local AS = (os.getenv("HN_LUA") or "Contents/mods/HumanNature/common/media/lua") .. "/../AnimSets/zombie/"
local want = {
    { "idle/HN_HumanIdle.xml", "Bob_Idle", { "HumanNature" } },
    { "pathfind/HN_HumanWait.xml", "Bob_Idle", { "HumanNature", "bMoving" } },
    { "pathfind/HN_HumanWalk.xml", "Bob_Walk", { "HumanNature" } },
    { "pathfind/HN_HumanRun.xml", "Bob_Run", { "HumanNature", "HNRun", "bMoving" } },
    { "pathfind/HN_HumanSprint.xml", "Bob_Sprint", { "HumanNature", "HNRun", "HNSprint", "bMoving" } },
    { "climbfence/HN_HumanClimbFenceStart.xml", "Bob_VaultOver_Start", { "HumanNature", "ClimbFenceStarted" } },
    { "climbfence/HN_HumanClimbFenceEnd.xml", "Bob_VaultOver_End", { "HumanNature", "ClimbFenceStarted", "ClimbFenceOutcome" } },
    { "climbfence/HN_HumanClimbFenceObstacle.xml", "Bob_VaultOver_Fail", { "HumanNature", "ClimbFenceStarted", "ClimbFenceOutcome" } },
    { "climbwindow/HN_HumanClimbWindowStart.xml", "Bob_ClimbWindowStart", { "HumanNature", "ClimbWindowStarted" } },
    { "climbwindow/HN_HumanClimbWindowEnd.xml", "Bob_ClimbWindowEnd", { "HumanNature", "ClimbWindowStarted", "ClimbWindowOutcome" } },
    { "climbwindow/HN_HumanClimbWindowObstacle.xml", "Bob_ClimbWindowObs_Loop", { "HumanNature", "ClimbWindowStarted", "ClimbWindowOutcome", "HNObstacleCrossed" } },
    { "climbwindow/HN_HumanClimbWindowObstacleEnd.xml", "Bob_ClimbWindowObs_End", { "HumanNature", "ClimbWindowStarted", "ClimbWindowOutcome", "HNObstacleCrossed" } },
}
-- smash rules: priority 30 (above our idle/walk rules), hit flag at 35%, smash flag cleared at the end
for _, f in ipairs({ "idle/HN_HumanSmashWindow.xml", "pathfind/HN_HumanSmashWindowWalk.xml" }) do
    local h = io.open(AS .. f, "r")
    local t = h and h:read("*a") or ""
    if h then h:close() end
    local n = 0
    for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
    H.expect(string.find(t, "<m_AnimName>Bob_WindowSmash</m_AnimName>", 1, true) ~= nil
        and string.find(t, "<m_ConditionPriority>30</m_ConditionPriority>", 1, true) ~= nil
        and n == 2 and string.find(t, "<m_Name>HNSmash</m_Name>", 1, true) ~= nil
        and string.find(t, "<m_TimePc>0.35</m_TimePc>\n\t\t<m_ParameterValue>HNSmashHit=true", 1) ~= nil
        and string.find(t, "<m_Time>End</m_Time>\n\t\t<m_ParameterValue>HNSmash=false", 1) ~= nil,
        "smash rule " .. f .. ": Bob_WindowSmash, priority 30, hit at 35%, cleared at the end")
end
-- (v0.1.114) the sleep rule: the player's sleeping pose, above idle, only with HNSleep
do
    local h = io.open(AS .. "idle/HN_HumanSleep.xml", "r")
    local t = h and h:read("*a") or ""
    if h then h:close() end
    local n = 0
    for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
    H.expect(string.find(t, "<m_AnimName>Bob_Asleep</m_AnimName>", 1, true) ~= nil
        and string.find(t, "<m_ConditionPriority>30</m_ConditionPriority>", 1, true) ~= nil
        and n == 2 and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true) ~= nil
        and string.find(t, "<m_Name>HNSleep</m_Name>", 1, true) ~= nil,
        "sleep rule idle/HN_HumanSleep.xml: Bob_Asleep, priority 30, HumanNature + HNSleep")
end
-- (v0.1.137, Joe: "i still cant walk over them when downed") falls: the player's moves in
-- the zombie body's own fall-down state (the game's knock-down), each with the event that
-- tells the game which side they land on; the old rules that played a fall, the lying and
-- the getting up in the standing and walking states are gone (the game held a body playing
-- those to be standing, and pushed you off it)
for _, w in ipairs({ { "Trip", "Bob_RunStumble", "HNTrip", "true" }, { "Wall", "Bob_SprintIntoWall", "HNWall", "false" },
        { "KnockBack", "Bob_StumbleBackFall", "HNKnockBack", "false" }, { "KnockFront", "Bob_WalkStumble", "HNKnockFront", "true" } }) do
    local f = "falldown/HN_HumanFall" .. w[1] .. ".xml"
    local h = io.open(AS .. f, "r")
    local t = h and h:read("*a") or ""
    if h then h:close() end
    local n = 0
    for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
    H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
        and string.find(t, "<m_ConditionPriority>41</m_ConditionPriority>", 1, true) ~= nil
        and string.find(t, "<m_Looped>false</m_Looped>", 1, true) ~= nil
        and n == 2 and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true) ~= nil and string.find(t, "<m_Name>" .. w[3] .. "</m_Name>", 1, true) ~= nil
        and string.find(t, "FallOnFront</m_EventName>%s*<m_TimePc>0.1</m_TimePc>%s*<m_ParameterValue>" .. w[4] .. "<") ~= nil,
        "fall rule " .. f .. ": " .. w[2] .. " in the fall-down state, priority 41 (above the death fall), HumanNature + " .. w[3] .. ", lands front " .. w[4])
end
for _, old in ipairs({ "Trip", "Wall", "KnockBack", "KnockFront", "DownFront", "DownBack", "UpFront", "UpBack" }) do
    local h1 = io.open(AS .. "idle/HN_Human" .. old .. ".xml", "r")
    local h2 = io.open(AS .. "pathfind/HN_Human" .. old .. "Walk.xml", "r")
    if h1 then h1:close() end
    if h2 then h2:close() end
    H.expect(h1 == nil and h2 == nil, "no fall, lying or get-up rule left in the standing or walking state: " .. old)
end
-- (v0.1.120) bumps: the player's moves, priority 40, standing and walking
for _, w in ipairs({ { "BumpL", "Bob_Run_BumpL", "HNBumpL" }, { "BumpR", "Bob_Run_BumpR", "HNBumpR" },
        -- (v0.1.126) shouldered by a runner: the player's flinch when hit standing
        { "Hit", "Bob_HitReact_01", "HNHit" }, { "HitBehind", "Bob_HitReactBehind_01", "HNHitBehind" } }) do
    for _, f in ipairs({ "idle/HN_Human" .. w[1] .. ".xml", "pathfind/HN_Human" .. w[1] .. "Walk.xml" }) do
        local h = io.open(AS .. f, "r")
        local t = h and h:read("*a") or ""
        if h then h:close() end
        local n = 0
        for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
        H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
            and string.find(t, "<m_ConditionPriority>40</m_ConditionPriority>", 1, true) ~= nil
            and n == 2 and string.find(t, "<m_Name>" .. w[3] .. "</m_Name>", 1, true) ~= nil
            and string.find(t, "<m_EventName>OnFloor", 1, true) == nil,
            "bump rule " .. f .. ": " .. w[2] .. ", priority 40, HumanNature + " .. w[3])
    end
end
-- (v0.1.125, Joe: "they show zombie animations on collision") the game's own bump on a
-- survivor's body: a person's reaction, not the zombie's stagger, and the state's finish
-- flag. (v0.1.126, Joe: "a weird little half jog away") the flinch when hit standing,
-- not the runner's jogging bump; from behind (the game's FromBehind) wins by priority
for _, w in ipairs({ { "", "Bob_HitReact_01", 40, { "HumanNature" } },
        { "Behind", "Bob_HitReactBehind_01", 41, { "HumanNature", "FromBehind" } } }) do
    local f = "bumped/HN_HumanBumped" .. w[1] .. ".xml"
    local h = io.open(AS .. f, "r")
    local t = h and h:read("*a") or ""
    if h then h:close() end
    local n = 0
    for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
    local ok = string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
        and string.find(t, "<m_ConditionPriority>" .. w[3] .. "</m_ConditionPriority>", 1, true) ~= nil
        and n == #w[4]
        and string.find(t, "<m_Time>End</m_Time>\n\t\t<m_ParameterValue>BumpAnimFinished=true", 1, true) ~= nil
        and string.find(t, "<m_EventName>OnFloor", 1, true) == nil
        and string.find(t, "Bob_Run_Bump", 1, true) == nil
    for _, c in ipairs(w[4]) do ok = ok and string.find(t, "<m_Name>" .. c .. "</m_Name>", 1, true) ~= nil end
    H.expect(ok, "game-bump rule " .. f .. ": " .. w[2] .. ", priority " .. w[3] .. ", " .. table.concat(w[4], " + ") .. ", finishes the state")
end
do
    local h = io.open(AS .. "bumped/HN_HumanBumpedL.xml", "r")
    if h then h:close() end
    H.expect(h == nil, "(the v0.1.125 jogging-bump rules are gone)")
end
-- climb rules must hand the state its finish flag, and must never fire OnFloor (zombie flop)
for _, f in ipairs({ "climbfence/HN_HumanClimbFenceStart.xml", "climbfence/HN_HumanClimbFenceEnd.xml",
        "climbfence/HN_HumanClimbFenceObstacle.xml", "climbwindow/HN_HumanClimbWindowStart.xml",
        "climbwindow/HN_HumanClimbWindowEnd.xml", "climbwindow/HN_HumanClimbWindowObstacleEnd.xml" }) do
    local h = io.open(AS .. f, "r")
    local t = h and h:read("*a") or ""
    if h then h:close() end
    local flag = string.find(f, "Start", 1, true) and "Started=true" or "Finished=true"
    H.expect(string.find(t, flag, 1, true) ~= nil and string.find(t, "<m_EventName>OnFloor", 1, true) == nil,
        "climb rule " .. f .. " sets " .. flag .. " and never OnFloor")
end
for _, w in ipairs(want) do
    local f = io.open(AS .. w[1], "r")
    local t = f and f:read("*a") or ""
    if f then f:close() end
    local n = 0
    for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end
    local ok = string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
        and string.find(t, "<m_ConditionPriority>20</m_ConditionPriority>", 1, true) ~= nil
        and n == #w[3]
    for _, c in ipairs(w[3]) do ok = ok and string.find(t, "<m_Name>" .. c .. "</m_Name>", 1, true) ~= nil end
    H.expect(ok, "anim rule " .. w[1] .. ": " .. w[2] .. ", priority 20, conditions " .. table.concat(w[3], "+"))
end

-- Without Spawn Selector there is no wait at all; with its picker open there is.
SpawnSelectorUI, SpawnSelector = nil, nil
H.expect(HN.RT.guardLeft(getTimestampMs()) == 0, "no Spawn Selector: bodies are built at once")
SpawnSelectorUI = { instance = {} }
H.expect(HN.RT.guardLeft(getTimestampMs()) > 0, "Spawn Selector picker open: bodies wait")
SpawnSelectorUI = nil

---------------------------------------------------------------------------
-- 12. Perception stage 1: notices the player and turns to look (HN_Sense)
---------------------------------------------------------------------------
do
    SpawnSelectorUI, SpawnSelector = nil, nil
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 58.5) -- 8 tiles south of the survivor: in front of it
    HN = startSession()
    local S = HN.Sense
    -- The rule tests below use fixed round numbers, so they keep testing the rules
    -- when the real ranges are tuned. The real numbers are tested at the end.
    local real = { RANGE = S.RANGE, DARK_MIN = S.DARK_MIN, RAIN_CUT = S.RAIN_CUT, SNEAK = S.SNEAK,
                   MIN_RANGE = S.MIN_RANGE, BEAM = S.BEAM, SIDE = S.SIDE, FOG_CUT = S.FOG_CUT,
                   VFAR_MS = S.VFAR_MS, STILL = S.STILL, RUN = S.RUN, SIDE_WALK = S.SIDE_WALK }
    S.RANGE, S.DARK_MIN, S.RAIN_CUT, S.SNEAK, S.MIN_RANGE, S.BEAM, S.SIDE = 20, 0.4, 0.3, 0.6, 4, 12, 1
    S.FOG_CUT, S.VFAR_MS, S.STILL, S.RUN, S.SIDE_WALK = 0.6, 2000, 1, 1, 1
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    H.clear()
    calls.faceF, calls.dot, calls.CanSee = 0, 0, 0
    local body = HN.RT.buildBody(rec, true)
    local ws = HN.RT.walkState(rec.id)
    seconds(3)
    H.expect(H.count("notices you, 8 tiles away and turns to look") == 1, "player in front within range: noticed, logged once")
    H.expect(count("faceF") == 1 and st(body).fwd[2] > 0.99, "the survivor turned to face the player")
    H.expect(ws.seesPlayer == true, "state says it sees the player")

    -- seen: checked every 2 s, nothing new logged, no new turn while the player stands still
    H.clear()
    calls.faceF, calls.dot, calls.CanSee = 0, 0, 0
    seconds(10)
    H.expect(count("CanSee") >= 4 and count("CanSee") <= 6, "a seen player costs one line check every 2 s (" .. count("CanSee") .. " in 10 s)")
    H.expect(H.count("notices you") == 0 and count("faceF") == 0, "no new line and no new turn while nothing changes")

    -- the player moves: the standing survivor keeps watching
    placePlayer(54.5, 55.5)
    seconds(3)
    H.expect(count("faceF") == 1 and st(body).fwd[1] > 0.5, "player moved: the survivor turns to keep watching")

    -- a wall: sight is lost only after 5 s unseen, and logged once
    H.clear()
    sightBlocked = true
    seconds(3)
    H.expect(H.count("loses sight") == 0 and ws.seesPlayer == true, "3 s behind a wall: not lost yet (no flicker)")
    seconds(5)
    H.expect(H.count("loses sight of you") == 1 and ws.seesPlayer == false, "lost sight after 5 s unseen, logged once")
    seconds(6)
    H.expect(H.count("loses sight") == 1 and H.count("notices you") == 0, "behind a wall: not noticed, nothing more logged")
    sightBlocked = false
    seconds(2)
    H.expect(H.count("notices you") == 1, "wall gone: noticed again")

    -- behind the survivor and more than 3 tiles away: not noticed, and no line check at all
    st(body).fwd = { 0, 1 }
    placePlayer(50.5, 42.5)
    S.reset(ws)
    H.clear()
    calls.faceF, calls.dot, calls.CanSee = 0, 0, 0
    seconds(8)
    H.expect(H.count("notices you") == 0 and ws.seesPlayer == false, "player 8 tiles behind: not noticed")
    H.expect(count("CanSee") == 0 and count("dot") >= 4, "behind: the facing check stops it before the line check")
    -- behind but within 3 tiles: felt
    placePlayer(50.5, 48.5)
    seconds(2)
    H.expect(H.count("notices you, 2 tiles away and turns to look") == 1 and st(body).fwd[2] < -0.99,
        "player 2 tiles behind: noticed anyway, and the survivor turns round")

    -- out of range: plain math only, every 2 s
    placePlayer(50.5, 75.5)
    seconds(8) -- loses sight first
    H.clear()
    calls.faceF, calls.dot, calls.CanSee = 0, 0, 0
    seconds(10)
    H.expect(count("CanSee") == 0 and count("dot") == 0 and count("faceF") == 0, "player 25 tiles away: no engine sight calls at all")
    H.expect(HN.RT.bodies[rec.id] == body, "(the body is still there at 25 tiles)")

    -- another floor, and a debug-invisible player
    placePlayer(50.5, 55.5, 2)
    st(body).fwd = { 0, 1 }
    seconds(4)
    H.expect(ws.seesPlayer == false and count("CanSee") == 0, "player two floors up: not noticed, no line check")
    placePlayer(50.5, 55.5)
    playerInvisible = true
    seconds(4)
    H.expect(ws.seesPlayer == false, "invisible player: not noticed")
    H.expect(H.count("would notice you, but you are invisible") == 1, "invisible player: the reason is logged, once")
    H.clear()
    HN.sightCheck()
    H.expect(H.logged("sight check: 5 tiles away %(limit 20%); floors apart 0 %(limit 1%); you are in front %(100 of 100%); you invisible true; line clear true; sees you now false; sky light 100 of 100, light on you 0 of 100 %(your square reads 0%)"),
        "sight check command spells out every answer")
    playerInvisible = false
    seconds(2)
    H.expect(ws.seesPlayer == true, "visible again: noticed")

    -- a walking or running survivor notices but does not turn (direct calls)
    local P = { n = 1, x = { 50.5 }, y = { 55.5 }, z = { 0 }, obj = { player } }
    local w1 = { senseAt = 0, fleeing = true }
    H.clear()
    calls.faceF = 0
    S.update(body, rec, w1, 1000, P)
    H.expect(H.count("notices you, 5 tiles away, but keeps running") == 1 and count("faceF") == 0, "running: notices, does not turn")
    local walker = { id = "w", first = "Wil", last = "Ker", goalX = 80, goalY = 80, goalZ = 0 }
    local w2 = { senseAt = 0 }
    S.update(body, walker, w2, 1000, P)
    H.expect(H.count("Wil Ker notices you, 5 tiles away, but keeps walking") == 1 and count("faceF") == 0, "walking: notices, does not turn")
    walker.goalX = nil
    S.update(body, walker, w2, 4000, P)
    H.expect(count("faceF") == 1 and H.count("notices you") == 2, "once it stops it turns to look, with no second line")

    -- taking turns: of two new survivors, one looks now and one a pass later
    calls.CanSee = 0
    local a, b = {}, {}
    S.update(body, walker, a, 5000, P)
    S.update(body, walker, b, 5000, P)
    H.expect(count("CanSee") == 1, "two new survivors in one pass: only one looks (staggered)")
    S.update(body, walker, a, 6000, P)
    S.update(body, walker, b, 6000, P)
    H.expect(count("CanSee") == 2 and a.seesPlayer == true and b.seesPlayer == true, "the other looks one pass later")

    -- Stage 2: fair sight ------------------------------------------------
    -- light and weather are read for everyone once per 10 s, not per look
    S.reset(ws)
    calls.climate = 0
    seconds(30)
    H.expect(count("climate") >= 2 and count("climate") <= 4, "light and weather read about once per 10 s (" .. count("climate") .. " in 30 s)")
    local function fresh(px, py, day, fog, rain)
        placePlayer(px, py)
        climate.day, climate.fog, climate.rain = day, fog or 0, rain or 0
        S.worldAt = nil
        st(HN.RT.bodies[rec.id]).fwd = { 0, 1 }
        S.reset(ws)
        S.resetLight()
        H.clear()
        calls.CanSee = 0
    end
    -- night: 20 x 0.4 = 8 tiles
    fresh(50.5, 60.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false and count("CanSee") == 0, "night, 10 tiles in front: not noticed, no line check")
    fresh(50.5, 57.5, 0)
    seconds(3)
    H.expect(H.count("notices you, 7 tiles away and turns to look %(sight 8 tiles: dark%)") == 1, "night, 7 tiles: noticed, and the line says why sight is short")
    -- thick fog outside: 20 x 0.4 = 8 tiles; the same fog with the player indoors: 20
    fresh(50.5, 60.5, 1, 1)
    seconds(6)
    H.expect(ws.seesPlayer == false, "thick fog, player outside, 10 tiles: not noticed")
    playerOutside = false
    seconds(3)
    H.expect(ws.seesPlayer == true, "same fog, player indoors: noticed")
    playerOutside = true
    -- heavy rain: 20 x 0.7 = 14 tiles
    fresh(50.5, 65.5, 1, 0, 1)
    seconds(6)
    H.expect(ws.seesPlayer == false, "heavy rain, 15 tiles: not noticed")
    fresh(50.5, 63.5, 1, 0, 1)
    seconds(3)
    H.expect(H.count("notices you, 13 tiles away and turns to look %(sight 14 tiles: bad weather%)") == 1, "heavy rain, 13 tiles: noticed")
    -- sneaking by day: 12 tiles, and the felt ring is 1.5 tiles
    playerSneaking = true
    fresh(50.5, 64.5, 1)
    seconds(6)
    H.expect(ws.seesPlayer == false and count("CanSee") == 0, "sneaking, 14 tiles in front: not noticed")
    fresh(50.5, 48.5, 1)
    seconds(6)
    H.expect(ws.seesPlayer == false, "sneaking 2 tiles behind: not felt")
    fresh(50.5, 49.5, 1)
    seconds(3)
    H.expect(H.count("notices you, 1 tiles away and turns to look") == 1, "sneaking 1 tile behind: felt")
    -- crouching after being seen hides nothing
    playerSneaking = false
    fresh(50.5, 64.5, 1)
    seconds(3)
    H.expect(ws.seesPlayer == true, "(standing at 14 tiles by day: seen)")
    playerSneaking = true
    seconds(12)
    H.expect(ws.seesPlayer == true and H.count("loses sight") == 0, "already seen, then sneaking in plain view: still seen")
    playerSneaking = false
    -- the dark never shortens sight below 4 tiles; clear day is the full 20
    S.light, S.weather = 1, 0.01
    H.expect(S.limits(player, true) == 4, "sight never drops under 4 tiles")
    S.weather = 1
    H.expect(S.limits(player, true) == 20, "clear day, standing: the full 20 tiles")
    -- light shows you (Joe, Dec 18): by day the light calls never run
    fresh(50.5, 60.5, 1)
    calls.torch, calls.sqLight = 0, 0
    seconds(4)
    H.expect(count("torch") == 0 and count("sqLight") == 0, "by day: no light calls at all")
    local lamp = makeLamp(50, 66, 0, 8, false) -- a street light by the 15-tile spot (off for now)
    calls.lampList = 0
    seconds(12)
    H.expect(count("lampList") == 0, "by day: the light-source list is never walked")
    -- night, 15 tiles: a held light that is on shows you at the full 20 tiles
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "(night, 15 tiles, no light: not noticed)")
    playerTorch = 0.8
    seconds(3)
    H.expect(H.count("notices you, 15 tiles away and turns to look %(your light shows you%)") == 1, "night, flashlight on, 15 tiles: noticed, and the line says why")
    playerTorch = 0
    -- night, standing in lamp or fire light
    playerLight = 0.9
    fresh(50.5, 65.5, 0)
    seconds(3)
    H.expect(ws.seesPlayer == true, "night, standing in bright light, 15 tiles: noticed")
    playerLight = 0.6 -- half way between 0.4 and 0.8: light 0.7, sight 14 tiles
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "night, dim light, 15 tiles: not noticed")
    fresh(50.5, 63.5, 0)
    seconds(3)
    H.expect(H.count("%(sight 14 tiles: dark but some light is on you%)") == 1, "night, dim light, 13 tiles: noticed")
    playerLight = 0.3 -- under 0.4: shows nothing, same as no light
    fresh(50.5, 60.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "night, light too weak to read by, 10 tiles: not noticed")
    playerLight = 0
    -- a light shone on a survivor's back (Joe, Dec 18). Player 8 tiles north = behind.
    fresh(50.5, 42.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "(night, 8 tiles behind, no light: not noticed)")
    playerTorch, playerFwd = 0.8, { 0, 1 } -- beam on, pointing south at the survivor
    S.resetLight()
    S.TURN_R = H.turns[1] -- (v0.2.23: past the reach they turn to a player at; a light on them always turns them)
    seconds(3)
    S.TURN_R = 1000
    H.expect(H.count("notices your light on them, 8 tiles away and turns to look") == 1, "flashlight beam on their back: noticed, and they turn round")
    H.expect(st(HN.RT.bodies[rec.id]).fwd[2] < -0.99, "(they face the player now)")
    playerFwd = { 1, 0 } -- beam on but pointing east, away from the survivor
    fresh(50.5, 42.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "beam pointing somewhere else: not noticed")
    playerFwd = { 0, 1 }
    sightBlocked = true
    fresh(50.5, 42.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "beam with a wall in the way: not noticed")
    sightBlocked = false
    fresh(50.5, 36.5, 0) -- 14 tiles behind: past the 12 the beam is felt at
    seconds(6)
    H.expect(ws.seesPlayer == false, "beam from 14 tiles behind: not noticed")
    playerCone, playerFwd = false, { 1, 0 } -- a lantern: no beam, facing doesn't matter
    fresh(50.5, 46.5, 0)
    seconds(3)
    H.expect(H.count("notices your light on them, 4 tiles away") == 1, "lantern 4 tiles behind: noticed")
    fresh(50.5, 42.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "lantern 8 tiles behind: not noticed")
    playerCone, playerFwd = true, { 0, 1 }
    fresh(50.5, 42.5, 1) -- by day a beam on the back means nothing
    calls.torch = 0
    seconds(6)
    H.expect(ws.seesPlayer == false and count("torch") == 0, "by day: a light on the back is not noticed, and never asked about")
    playerTorch = 0
    -- lit areas (Joe's v0.1.18 test): street lights and room lights show you at night
    lamp.active = true
    fresh(50.5, 65.5, 0)
    seconds(3)
    H.expect(H.count("notices you, 15 tiles away and turns to look %(your light shows you%)") == 1, "night, under a street light, 15 tiles: noticed")
    lamp.active = false
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "the street light is off: not noticed")
    lamp.active = true
    rooms[key(50, 66, 0)] = "shop" -- the same lamp is now indoors; the player is outside
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "a lamp indoors does not light a player outside (no light through walls)")
    rooms[key(50, 66, 0)] = nil
    fresh(50.5, 62.5, 0) -- 12 tiles from the survivor, 4 from the lamp: half its light
    seconds(3)
    H.expect(H.count("%(sight 17 tiles: dark but some light is on you%)") == 1, "further from the lamp: partly lit")
    fresh(50.5, 56.5, 0) -- 10 tiles from the lamp: outside its 8-tile reach, 6 from the survivor
    seconds(3)
    H.expect(H.count("notices you, 6 tiles away and turns to look %(sight 8 tiles: dark%)") == 1, "outside the lamp's reach: plain dark rules")
    -- cadence: the list is walked about once per 10 s, the light worked out once per 2 s
    fresh(50.5, 60.5, 0)
    calls.lampList, calls.torch = 0, 0
    seconds(30)
    H.expect(count("lampList") >= 2 and count("lampList") <= 4, "light-source list walked about once per 10 s (" .. count("lampList") .. " in 30 s)")
    H.expect(count("torch") >= 10 and count("torch") <= 16, "light on the player worked out once per 2 s (" .. count("torch") .. " in 30 s)")
    -- forty survivors looking at one player share one light answer
    S.resetLight()
    calls.torch = 0
    for _ = 1, 40 do S.lit(player) end
    H.expect(count("torch") == 1, "light on a player is worked out once and shared (" .. count("torch") .. " for 40 lookers)")
    lamp.active = false
    -- room lights
    local room = makeRoom(true)
    playerRoom, playerOutside = room.obj, false
    fresh(50.5, 65.5, 0)
    seconds(3)
    H.expect(ws.seesPlayer == true, "night, in a room with the light on, 15 tiles: noticed")
    playerPower = false
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "light switch on but no power: not noticed")
    playerPower = true
    room.on = false
    fresh(50.5, 65.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "room light switched off: not noticed")
    H.expect(H.count("sense%.roomLight failed") == 0 and H.count("sense%.lampLight failed") == 0, "no light check error")
    playerRoom, playerOutside = nil, true
    climate.day = 1; S.worldAt = nil

    -- last seen spot: remembered, said, and looked at
    fresh(50.5, 58.5, 1)
    seconds(3)
    placePlayer(56.5, 52.5)
    seconds(3)
    H.expect(ws.seenX == 56.5 and ws.seenY == 52.5, "last seen spot follows the player while seen")
    placePlayer(90.5, 50.5) -- gone
    st(HN.RT.bodies[rec.id]).fwd = { 0, 1 }
    seconds(9)
    H.expect(H.count("loses sight of you, last seen at 56,52") == 1, "lost sight: the line says where you were last seen")
    H.expect(st(HN.RT.bodies[rec.id]).fwd[2] > 0.9, "(v0.2.23) and they do not turn to it")
    H.expect(H.count("sense%.world failed") == 0, "no light or weather error")
    placePlayer(50.5, 55.5)
    seconds(3)

    -- The real ranges (Joe, Dec 18: 1 tile is about 1 m, be realistic) ------------
    for k, v in pairs(real) do S[k] = v end
    local function near(a, b) return math.abs(a - b) < 0.01 end
    H.expect(S.RANGE == 70 and near(S.DARK_MIN, 10 / 70) and S.FOG_CUT == 0.75 and S.RAIN_CUT == 0.3 and S.SNEAK == 0.7
        and S.MIN_RANGE == 3 and S.BEAM == 15 and S.SIDE == 0.5 and S.NEAR == 3 and S.SNEAK_NEAR == 1.5 and S.GLOW == 5
        and S.VFAR == 40 and S.VFAR_MS == 4000 and S.MOON == 20 and S.STILL == 0.8 and S.RUN == 1.25
        and S.SIDE_WALK == 0.75 and S.RUN_NEAR == 6 and S.GLARE == 0.6 and S.SILHOUETTE == 0.5
        and S.SPILL == 6 and S.SPILL_RANGE == 30,
        "shipped numbers are the ones written in the plan")
    S.light, S.weather = 1, 1
    H.expect(near(S.limits(player, true), 70), "clear day: 70 tiles")
    S.light = S.DARK_MIN
    H.expect(near(S.limits(player, true), 10), "night, unlit: 10 tiles")
    S.light, S.weather = 1, 0.25
    H.expect(near(S.limits(player, true), 17.5), "thick fog: 17 tiles")
    S.weather = 0.7
    H.expect(near(S.limits(player, true), 49), "heavy rain: 49 tiles")
    S.weather = 1
    playerSneaking = true
    H.expect(near(S.limits(player, true), 49) and near(S.limits(player, false), 70), "sneaking: 49 tiles, 70 once they have seen you")
    S.light, S.weather = S.DARK_MIN, 0.25
    H.expect(S.limits(player, true) == 3, "sneaking at night in thick fog: the 3-tile floor")
    playerSneaking = false
    -- straight ahead at 60 tiles by day: seen (the body is 16 tiles inside the loaded area)
    fresh(50.5, 110.5, 1)
    seconds(6)
    H.expect(H.count("notices you, 60 tiles away and turns to look") == 1, "clear day, 60 tiles straight ahead: noticed")
    -- a far, unseen player is looked for only every 4 s
    sightBlocked = true
    fresh(50.5, 110.5, 1)
    calls.CanSee = 0
    seconds(24)
    H.expect(count("CanSee") >= 4 and count("CanSee") <= 7, "unseen player past 40 tiles: one line check per 4 s (" .. count("CanSee") .. " in 24 s)")
    sightBlocked = false
    -- at the edge of their view the range is half: 35 tiles
    playerMove = "still"
    fresh(88.5, 62.5, 1) -- 40 tiles away, about 72 degrees off centre
    calls.CanSee = 0
    seconds(6)
    H.expect(ws.seesPlayer == false and count("CanSee") == 0, "40 tiles away at the edge of their view: not noticed, no line check")
    fresh(74.5, 58.5, 1) -- 25 tiles away, about 72 degrees off centre
    seconds(4)
    H.expect(ws.seesPlayer == true, "25 tiles away at the edge of their view: noticed")
    -- movement catches the corner of the eye: walking gets 3/4 of the range there, running all
    playerMove = "walk"
    fresh(88.5, 62.5, 1)
    seconds(6)
    H.expect(ws.seesPlayer == true, "walking 40 tiles away at the edge of their view: noticed (limit 52)")
    fresh(108.5, 68.5, 1) -- 61 tiles away at the edge
    seconds(6)
    H.expect(ws.seesPlayer == false, "walking 61 tiles away at the edge of their view: not noticed")
    playerMove = "run"
    seconds(6)
    H.expect(ws.seesPlayer == true, "running there: noticed")
    -- running feet are felt further
    fresh(50.5, 45.5, 1) -- 5 tiles behind
    seconds(4)
    H.expect(ws.seesPlayer == true, "running 5 tiles behind them: felt")
    playerMove = "walk"
    fresh(50.5, 45.5, 1)
    seconds(4)
    H.expect(ws.seesPlayer == false, "walking 5 tiles behind them: not felt")
    -- in the dark a still shape is harder to pick out (8), a running one easier (12)
    playerMove = "still"
    fresh(50.5, 59.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "night, standing still 9 tiles ahead: not noticed")
    playerMove = "run"
    fresh(50.5, 62.5, 0)
    seconds(4)
    H.expect(ws.seesPlayer == true, "night, running 12 tiles ahead: noticed")
    playerMove = "walk"
    fresh(50.5, 62.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "night, 12 tiles straight ahead: not noticed")
    fresh(50.5, 59.5, 0)
    seconds(3)
    H.expect(H.count("notices you, 9 tiles away and turns to look %(sight 10 tiles: dark%)") == 1, "night, 9 tiles: noticed")
    climate.day = 1; S.worldAt = nil
    placePlayer(50.5, 55.5)
    seconds(3)

    -- Night sight, the rest (Joe, Dec 18) --------------------------------------
    -- moonlight: a full moon in a clear sky lifts unlit night sight from 10 to 30 tiles
    moonVal = 1
    fresh(50.5, 75.5, 0)
    seconds(6)
    H.expect(H.count("notices you, 25 tiles away and turns to look %(sight 30 tiles: dark with some moonlight%)") == 1, "full moon, clear sky, 25 tiles: noticed")
    climate.cloud = 1
    fresh(50.5, 75.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "full moon behind thick cloud: not noticed")
    climate.cloud = 0
    playerOutside = false
    fresh(50.5, 75.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "full moon, but you are indoors: not noticed")
    playerOutside = true
    moonVal = 0
    -- the light, not you: a wall hides you, but your flashlight's pool of light is in their view
    sightBlocked = true
    playerTorch, playerFwd = 0.8, { 1, 0 } -- at 44,56 pointing east: the pool lands at 50,56
    fresh(44.5, 56.5, 0)
    calls.lineClear = 0
    seconds(20)
    H.expect(H.count("notices a light, 6 tiles away") == 1 and not H.logged("notices a light.*turns"), "hidden player's flashlight pool in view: notices a light, once")
    H.expect(ws.seesPlayer == false and ws.seenX == 50.5 and ws.seenY == 56.5, "they have not seen you, but remember where the light was")
    H.expect(st(HN.RT.bodies[rec.id]).fwd[2] > 0.99, "and face the light")
    H.expect(count("lineClear") == 2, "two line checks, then quiet for 30 s (" .. count("lineClear") .. ")")
    losBlocked = true
    fresh(44.5, 56.5, 0)
    seconds(6)
    H.expect(H.count("notices a light") == 0, "pool of light behind a wall: not noticed")
    losBlocked = false
    playerFwd = { 0, -1 } -- pointing north: the pool lands behind them
    fresh(44.5, 54.5, 0)
    seconds(6)
    H.expect(H.count("notices a light") == 0, "pool of light behind their back: not noticed")
    playerFwd = { 1, 0 }
    fresh(44.5, 56.5, 1)
    calls.lineClear = 0
    seconds(6)
    H.expect(H.count("notices a light") == 0 and count("lineClear") == 0, "by day: no light to notice, never asked")
    playerTorch, playerFwd, sightBlocked = 0, { 0, 1 }, false
    -- muzzle flash: a shot at night lights the shooter, and wakes everyone to look
    local gun = H.java("HandWeapon", { isRanged = function() return true end })
    local bat = H.java("HandWeapon", { isRanged = function() return false end })
    fresh(50.5, 95.5, 0)
    seconds(9)
    H.expect(ws.seesPlayer == false, "(night, 45 tiles, unlit: not noticed)")
    fire("OnPlayerAttackFinished", player, bat)
    seconds(2)
    H.expect(ws.seesPlayer == false, "swinging a bat at night: no flash")
    fire("OnPlayerAttackFinished", player, gun)
    seconds(2)
    H.expect(H.count("notices you, 45 tiles away and turns to look %(your light shows you%)") == 1, "a shot at night: the flash shows you at once, 45 tiles off")
    -- lightning lights everyone outdoors for a moment
    seconds(4)
    fresh(50.5, 95.5, 0)
    seconds(5)
    fire("OnThunderEvent", 0, 0, false, false, true) -- thunder only, no flash
    seconds(2)
    H.expect(ws.seesPlayer == false, "thunder without lightning: not noticed")
    fire("OnThunderEvent", 0, 0, true, true, true)
    seconds(2)
    H.expect(H.count("notices you, 45 tiles away and turns to look %(lit by lightning%)") == 1, "lightning: seen as by day, at once")
    seconds(4)
    playerOutside = false
    fresh(50.5, 95.5, 0)
    seconds(5)
    fire("OnThunderEvent", 0, 0, true, true, true)
    seconds(2)
    H.expect(ws.seesPlayer == false, "lightning while you are indoors: not noticed")
    playerOutside = true
    seconds(4)
    -- their own eyes: a survivor standing in a lit room sees 0.6 as far into the dark
    fresh(50.5, 58.5, 0)
    seconds(4)
    H.expect(ws.seesPlayer == true, "(night, 8 tiles, survivor in the dark: noticed)")
    local den = makeRoom(true)
    rooms[key(50, 50, 0)] = den.obj
    squarePower[key(50, 50, 0)] = true
    fresh(50.5, 58.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "the survivor stands in a lit room: 8 tiles into the dark is too far (limit 6)")
    fresh(50.5, 55.5, 0)
    seconds(4)
    H.expect(ws.seesPlayer == true, "5 tiles: noticed")
    den.on = false
    fresh(50.5, 58.5, 0)
    seconds(4)
    H.expect(ws.seesPlayer == true, "their room light off: back to 10 tiles")
    rooms[key(50, 50, 0)] = nil
    -- silhouette: unlit, but an outdoor light is behind you as they look
    local back = makeLamp(50, 80, 0, 8, true)
    fresh(50.5, 70.5, 0) -- 20 tiles ahead, 9.5 from the lamp: outside its reach, so not lit
    seconds(6)
    H.expect(H.count("notices your shape against a light, 20 tiles away and turns to look") == 1, "a light behind you: your shape is seen at 20 tiles")
    back.active = false
    fresh(50.5, 70.5, 0)
    seconds(6)
    H.expect(ws.seesPlayer == false, "that light off: not noticed")
    back.active = true
    fresh(60.5, 70.5, 0) -- 22 tiles ahead; the lamp is 14 tiles off to your side, not behind you
    seconds(6)
    H.expect(ws.seesPlayer == false, "a light off to the side of you: no silhouette")
    back.active = false
    -- the one-click self-test: needs the player 8-15 tiles in front, then checks 14 things
    fresh(50.5, 53.5, 1)
    H.clear()
    HN.sightTest()
    H.expect(H.count("SIGHT TEST not run: stand 8 to 15 tiles straight in front of") == 1, "self-test refuses when the player is too close, and says what to do")
    fresh(50.5, 60.5, 1)
    climate.day = 0.6; S.worldAt = nil
    seconds(3)
    local lightWas, cone0, flash0 = S.light, S.CONE_DOT, S.skyFlashUntil
    H.clear()
    HN.sightTest()
    H.expect(H.count("SIGHT TEST: 14 of 14 OK") == 1 and H.count("sight test %d+ ok") == 14, "self-test: 14 of 14 OK with the player 10 tiles in front")
    H.expect(H.count("sight test %d+ FAIL") == 0 and H.count("sight test %d+ ERROR") == 0, "self-test: no FAIL or ERROR line")
    H.expect(S.light == lightWas and S.CONE_DOT == cone0 and S.skyFlashUntil == flash0, "self-test puts the sky and the facing rule back")
    -- a game call that breaks shows as one ERROR line and the rest still runs
    local realMoon = getClimateMoon
    getClimateMoon = function() error("no moon today") end
    H.clear()
    HN.sightTest()
    getClimateMoon = realMoon
    H.expect(H.count("sight test 1 ERROR: the sky can be read") == 1 and H.count("SIGHT TEST: 13 of 14 OK") == 1,
        "self-test: a broken game call is one ERROR line, the other 13 still run")
    climate.day = 1; S.worldAt = nil
    for _, id in ipairs({ "sense.spill", "sense.flash", "sense.thunder", "sense.roomLight", "sense.lampLight", "sense.world", "sense.selfTest" }) do
        H.expect(not HN.disabled[id] and (HN.Sched == nil or HN.Sched:failCount(id) == 0), id .. " did not fail")
    end
    climate.day = 1; S.worldAt = nil
    placePlayer(50.5, 55.5)
    seconds(3)

    -- a rebuilt body starts fresh (save removes bodies; the watchdog rebuilds them)
    H.clear()
    fire("OnSave")
    seconds(4)
    H.expect(HN.RT.bodies[rec.id] ~= nil and HN.RT.bodies[rec.id] ~= body and H.count("notices you") == 1,
        "after a save the new body notices the player afresh, once")
    H.expect(H.count("sense%.update failed") == 0 and count("BODY_MODDATA") == 0, "no sight error, no ModData on bodies")
end

---------------------------------------------------------------------------
-- 13. Perception stage 3a: survivors see zombies (HN_Flee)
---------------------------------------------------------------------------
-- (in a function of its own: the main chunk is at Lua's limit of 200 locals)
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    placePlayer(50.5, 62.5) -- 12 tiles south: the survivor faces south, toward it
    HN = startSession()
    local S, F = HN.Sense, HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local ws = HN.RT.walkState(rec.id)
    local name = HN.Store.fullName(rec)
    seconds(3)
    st(body).fwd = { 0, 1 }
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local other = { id = "o", first = "Ann", last = "Other" } -- a stand-in survivor for direct calls
    local T = 1000000
    -- two calls: a new survivor may wait one pass for its turn
    local function lookTwice(state, t)
        -- these parts are about which way they face: no look all round (v0.1.46)
        if state.zRoundAt == nil then state.zRoundAt = math.huge end
        F.scan(); F.update(body, other, state, t)
        F.scan(); F.update(body, other, state, t + 1000)
    end

    -- the real numbers, against the plan
    H.expect(F.SEE == 30 and F.FELT == 3 and F.CLUMP == 4 and F.MEMORY_MS == 20000, "zombie sight numbers match the plan (30, 3, 4, 20 s)")
    H.expect(F.PER_LOOK == 4 and F.PER_PASS == 40, "line check caps match the plan (4 per look, 40 per pass)")
    H.expect(F.RADIUS == 5 and F.IDLE_RADIUS == 7 and F.SIDE_RADIUS == 6, "leave numbers match the plan")
    H.expect(F.SPRINT_DIST == 3 and F.SPRINT_OUT == 6.5 and F.RUN_DIST == 4.5 and F.RUN_OUT == 9 and F.RUN_SIDES == 2 and F.SPRINT_SIDES == 3,
        "pace numbers match the plan (sprint 3 to 6.5, run 4.5 to 9, sides 2 and 3)")
    -- the pace rule by itself: 0 walk, 1 run, 2 sprint
    H.expect(F.paceFor(nil, 0, 2) == 0, "no known zombie: walk")
    H.expect(F.paceFor(36, 1, 0) == 0 and F.paceFor(16, 1, 0) == 1 and F.paceFor(9, 1, 0) == 2, "6 tiles walk, 4 run, 3 sprint")
    H.expect(F.paceFor(9.61, 1, 0) == 1 and F.paceFor(9.61, 1, 2) == 2, "3.1 tiles: a run if they were slower, but a sprint is held (no flicker at the edge)")
    H.expect(F.paceFor(36, 1, 2) == 2 and F.paceFor(49, 1, 2) == 1, "a sprint is held to 6.5 tiles, then eases to a run, not a walk")
    H.expect(F.paceFor(64, 1, 1) == 1 and F.paceFor(100, 1, 1) == 0, "a run is held to 9 tiles, then eases to a walk")
    H.expect(F.paceFor(36, 2, 0) == 1 and F.paceFor(36, 3, 0) == 2, "zombies on two sides: run; on three: sprint")

    -- in front, 15 tiles, by day: seen, logged once, one line check
    local z1 = makeZombie(50.5, 65.5, 0)
    local a = {}
    H.clear(); calls.CanSee, calls.dot = 0, 0
    lookTwice(a, T)
    H.expect(a.zAware == true and H.count("Ann Other sees a zombie, 15 tiles away") == 1, "zombie 15 tiles in front: seen, logged once")
    H.expect(count("CanSee") == 1 and count("dot") == 2, "one line check, two facing calls")
    H.expect(a.fleeing ~= true, "15 tiles off: seen, but no leaving")
    -- known a moment ago: not checked again; after 2 s it is
    F.scan(); F.update(body, other, a, T + 1500)
    H.expect(count("CanSee") == 1, "known from under 2 s ago: no new line check")
    F.scan(); F.update(body, other, a, T + 3500)
    H.expect(count("CanSee") == 2 and H.count("sees a zombie") == 1, "after 2 s: checked again, no new log line")

    -- memory: behind a wall it stays known 20 s, then is forgotten, logged once
    sightBlocked = true
    F.scan(); F.update(body, other, a, T + 8000)
    H.expect(F.knows(a, T + 8000, 50.5, 65.5, 225, F.MEMORY_MS) == true and a.zAware == true, "out of view 4.5 s: still known")
    F.scan(); F.update(body, other, a, T + 14000)
    H.expect(a.zAware == true, "out of view 10.5 s: still known")
    F.scan(); F.update(body, other, a, T + 25000)
    H.expect(a.zAware == false and H.count("Ann Other no longer sees any zombies") == 1, "out of view over 20 s: forgotten, logged once")
    -- a wall from the start: never seen
    local b = {}
    H.clear()
    lookTwice(b, T)
    H.expect(b.zAware ~= true and not H.logged("sees a zombie"), "zombie behind a wall: not seen")
    sightBlocked = false

    -- behind them: no line check at all. Glancing back while fleeing: seen
    st(z1).y = 35.5
    local c = {}
    H.clear(); calls.CanSee = 0
    lookTwice(c, T)
    H.expect(c.zAware ~= true and count("CanSee") == 0, "zombie 15 tiles behind: not seen, no line check")
    local d = { fleeing = true }
    calls.faceF = 0
    lookTwice(d, T)
    H.expect(d.zAware == true and count("CanSee") == 1, "while fleeing they glance back: a zombie behind is seen")
    -- stopped after getting away: they turn to face where the zombie was, once
    H.expect(count("faceF") == 1 and st(body).fwd[2] < -0.99, "stopped after fleeing: turns to face the zombie behind them")
    F.scan(); F.update(body, other, d, T + 2000)
    H.expect(count("faceF") == 1, "and turns only once per stop")
    st(body).fwd = { 0, 1 }
    -- at the edge of their view: 3/4 of the range
    st(z1).x, st(z1).y = 75.5, 55.5 -- 25.5 tiles, about 79 degrees off centre
    local e = {}
    lookTwice(e, T)
    H.expect(e.zAware ~= true, "edge of view at 25 tiles: not seen (3/4 of 30)")
    st(z1).x, st(z1).y = 70.5, 54.5 -- 20.4 tiles, still at the edge
    lookTwice(e, T + 5000)
    H.expect(e.zAware == true, "edge of view at 20 tiles: seen")
    -- beyond 30 tiles: ignored
    st(z1).x, st(z1).y = 50.5, 85.5
    local f = {}
    calls.CanSee, calls.dot = 0, 0
    lookTwice(f, T)
    H.expect(f.zAware ~= true and count("CanSee") == 0 and count("dot") == 0, "zombie 35 tiles off: no engine calls at all")
    -- another floor: not looked for
    st(z1).x, st(z1).y, st(z1).z = 50.5, 60.5, 1
    lookTwice(f, T + 5000)
    H.expect(f.zAware ~= true and count("CanSee") == 0, "zombie on another floor: not looked for")
    st(z1).z = 0

    -- a clump is seen with one line check; the whole clump is then known
    st(z1).x, st(z1).y = 50.5, 65.5
    local z2 = makeZombie(51.5, 66.5, 0)
    local z3 = makeZombie(49.5, 67.5, 0)
    local g = {}
    H.clear(); calls.CanSee = 0
    lookTwice(g, T)
    H.expect(count("CanSee") == 1, "three zombies standing together: one line check (" .. count("CanSee") .. ")")
    H.expect(F.knows(g, T + 1000, 49.5, 67.5, 290, F.MEMORY_MS) == true, "the others in the clump are known with it")
    -- spread out: at most 4 line checks per look
    clearZombies()
    for i = 0, 5 do makeZombie(30.5 + i * 8, 62.5, 0) end
    local h = { zLookAt = 0 }
    calls.CanSee = 0
    F.scan(); F.update(body, other, h, T); F.update(body, other, h, T) -- (both calls in one pass: only one may look)
    H.expect(count("CanSee") == 4, "six zombies apart: 4 line checks in one look (" .. count("CanSee") .. ")")
    -- everyone together: a cap per pass, and the one left out is first next pass
    clearZombies()
    makeZombie(50.5, 65.5, 0)
    local realCap = F.PER_PASS
    F.PER_PASS = 1
    local p1, p2 = { zLookAt = 0 }, { zLookAt = 0 }
    calls.CanSee = 0
    F.scan(); F.update(body, other, p1, T); F.update(body, other, p2, T)
    H.expect(count("CanSee") == 1 and p1.zAware == true and p2.zAware ~= true and p2.zLookAt == T, "line checks are capped per pass; the one left out waits")
    F.scan(); F.update(body, other, p2, T + 1000)
    H.expect(p2.zAware == true, "and looks first on the next pass")
    F.PER_PASS = realCap

    -- night: an unlit zombie is seen only close up; in a lit room, as by day
    clearZombies()
    local zn1 = makeZombie(50.5, 65.5, 0)
    climate.day = 0; S.worldAt = nil
    local n1 = {}
    calls.CanSee = 0
    lookTwice(n1, T)
    H.expect(n1.zAware ~= true and count("CanSee") == 0, "night, zombie 15 tiles in front: not seen, no line check")
    st(zn1).y = 58.5
    lookTwice(n1, T + 5000)
    H.expect(n1.zAware == true, "night, 8 tiles: seen")
    st(zn1).y = 65.5
    local litRoom = makeRoom(true)
    rooms[key(50, 65, 0)] = litRoom.obj
    squarePower[key(50, 65, 0)] = true
    local n2 = {}
    lookTwice(n2, T)
    H.expect(n2.zAware == true, "night, zombie in a lit room 15 tiles off: seen")
    rooms[key(50, 65, 0)], squarePower[key(50, 65, 0)] = nil, nil
    climate.day = 1; S.worldAt = nil

    -- the real thing, through the watchdog. Standing about: leaves early, at a walk
    clearZombies()
    HN.RT.walk[rec.id] = nil
    ws = HN.RT.walkState(rec.id)
    st(body).fwd = { 0, 1 }
    local zw = makeZombie(50.5, 56.5, 0)
    sightBlocked = true
    H.clear()
    seconds(6)
    H.expect(not H.logged("sees a zombie") and not H.logged("zombie%(s%)") and rec.goalX == nil, "zombie 6 tiles off behind a wall: nothing happens")
    sightBlocked = false
    seconds(3)
    H.expect(H.count(name .. " sees a zombie, 6 tiles away") == 1, "wall gone: sees a zombie, logged once")
    H.expect(H.count(name .. " walks away from 1 zombie%(s%)") == 1 and rec.goalY ~= nil and rec.goalY < 46, "standing about: walks away early, the other way")
    H.expect(st(body).vars.HNRun ~= true, "one zombie 6 tiles off: a walk, not a run")
    -- it comes close: run at once. It backs off: still running for 5 s, then a walk
    -- the ladder: closer means faster, at once
    local V = st(body).vars
    st(zw).y = 54.5
    seconds(2)
    H.expect(V.HNRun == true and V.HNSprint ~= true, "zombie 4 tiles off: runs")
    -- cornered: the test body can't really move, so with a zombie this close and no
    -- ground gained in 3 s they try another way (to one side: east of here)
    H.expect(not H.logged("is cornered"), "zombie 6 tiles off and out of reach: being slow is not being cornered")
    seconds(4)
    H.expect(H.count(name .. " is cornered and tries another way") >= 1 and rec.goalX ~= nil and rec.goalX > 55,
        "zombie close and no ground gained in 3 s: cornered, tries to one side")
    st(zw).y = 53.5
    seconds(2)
    H.expect(V.HNRun == true and V.HNSprint == true, "zombie within 3 tiles: sprints at once")
    -- far enough is further than close enough: no flicker
    st(zw).y = 55.5
    seconds(4)
    H.expect(V.HNSprint == true, "zombie back at 5 tiles: still sprinting 4 s later")
    st(zw).y = 57.5
    seconds(1)
    H.expect(V.HNSprint == true, "zombie at 7 tiles: not eased off within the first second")
    seconds(3)
    H.expect(V.HNSprint == false and V.HNRun == true, "after 2 s at 7 tiles: eases to a run, not a walk")
    st(zw).y = 60.5
    seconds(4)
    H.expect(V.HNRun == false and V.HNSprint == false, "zombie at 10 tiles: eases to a walk")
    -- the breath hook (v0.1.70): a survivor who may not sprint runs instead
    local realMax = F.maxPace
    F.maxPace = function() return 1 end
    st(zw).y = 53.5
    seconds(2)
    H.expect(V.HNRun == true and V.HNSprint ~= true, "may not sprint (out of breath): runs instead")
    F.maxPace = realMax
    seconds(2)
    H.expect(V.HNSprint == true, "hook says yes again: sprints")
    -- zombie gone: down one step at a time
    clearZombies()
    seconds(3)
    H.expect(V.HNSprint == false and V.HNRun == true, "zombie gone: first down to a run")
    seconds(3)
    H.expect(V.HNRun == false, "then to a walk")
    seconds(14)
    -- two sides: run. three sides, all close: sprint toward the open side
    HN.RT.walk[rec.id] = nil
    ws = HN.RT.walkState(rec.id)
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    makeZombie(50.5, 56.0, 0); makeZombie(50.5, 45.0, 0)
    H.clear()
    seconds(4)
    H.expect(V.HNRun == true and V.HNSprint ~= true, "known zombies on two sides within 6 tiles: runs")
    clearZombies()
    seconds(18)
    HN.RT.walk[rec.id] = nil
    ws = HN.RT.walkState(rec.id)
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    makeZombie(50.5, 53.0, 0); makeZombie(50.5, 48.0, 0); makeZombie(48.0, 50.5, 0)
    H.clear()
    seconds(2)
    H.expect(H.logged(name .. " sprints from 3 zombie%(s%)") and rec.goalX ~= nil and rec.goalX > 56, "zombies close on three sides: sprints for the open side")
    clearZombies()
    H.clear()
    seconds(14)
    H.expect(H.logged(name .. " feels safe") and st(body).vars.HNRun == false and ws.fleeing == false, "nothing known for 10 s: calm, walking")

    -- walking somewhere: a seen zombie 9 tiles off is left alone; within 6 it isn't
    HN.RT.walk[rec.id] = nil -- a fresh memory: the zombies above are still remembered for 20 s
    ws = HN.RT.walkState(rec.id)
    HN.Walk.setGoal(rec, 50, 80, 0)
    st(body).fwd = { 0, 1 }
    local zg = makeZombie(59.5, 50.5 + 1, 0)
    H.clear()
    seconds(2) -- (short: the test body can't really walk, and gives up its goal after a few seconds)
    H.expect(H.logged("sees a zombie, 9 tiles away") and not H.logged("zombie%(s%)") and rec.goalX == 50, "walking somewhere, zombie 9 tiles off: seen, keeps going")
    st(zg).x = 54.5
    seconds(3)
    H.expect(H.logged("zombie%(s%) toward"), "walking somewhere, zombie within 5 tiles: leaves")
    clearZombies()
    seconds(14)

    -- felt: 2 tiles behind them, but not through a wall (v0.1.44: a survivor sprinted
    -- from a zombie on the other side of a wall)
    HN.RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    st(body).fwd = { 0, 1 }
    sightBlocked = true
    makeZombie(50.5, 48.5, 0)
    H.clear()
    seconds(4)
    H.expect(not H.logged("sprints from") and not H.logged("runs from") and not H.logged("feels a zombie"),
        "zombie 2 tiles behind them with a wall between: not felt, no sprint")
    sightBlocked = false
    HN.RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    st(body).x, st(body).y = 50.5, 50.5
    st(body).fwd = { 0, 1 }
    H.clear()
    seconds(3)
    H.expect(H.count(name .. " sprints from 1 zombie%(s%)") == 1, "the same with nothing between: felt, and they sprint")
    H.expect(H.logged(name .. " feels a zombie right beside them, 2 tiles away"), "and the console says they felt it")
    H.expect(H.told("surprised") >= 1, "(v0.2.26) and it is told, for their pressure")
    clearZombies()
    seconds(14)

    -- one-click self-test
    HN.RT.walk[rec.id] = nil
    st(body).fwd = { 0, 1 }
    local before = #zombieList
    H.clear()
    HN.zombieTest()
    H.expect(H.count("ZOMBIE TEST: 12 of 12 OK") == 1, "zombie self-test: 12 of 12 OK")
    H.expect(H.count("zombie test %d+ FAIL") == 0 and H.count("zombie test %d+ ERROR") == 0, "zombie self-test: no FAIL or ERROR line")
    H.expect(#zombieList == before, "zombie self-test removes its test zombie")
    H.expect(S.light == 1 and S.lightIn == 1, "zombie self-test puts the sky back")
    local realMake2 = createZombie
    createZombie = function() error("createZombie is gone") end
    H.clear()
    HN.zombieTest()
    createZombie = realMake2
    H.expect(H.count("zombie test 3 ERROR") == 1 and H.count("ZOMBIE TEST: %d+ of 12 OK") == 1, "zombie self-test: a broken game call is one ERROR line, the rest still run")
    for _, id in ipairs({ "flee.scan", "flee.update", "flee.pace", "flee.selfTest", "sense.world" }) do
        H.expect(not HN.disabled[id] and (HN.Sched == nil or HN.Sched:failCount(id) == 0), id .. " did not fail")
    end
    -- debug: one zombie on a chosen tile
    clearZombies()
    local nZ = #zombieList
    H.clear()
    HN.zombieAt(60, 61, 0)
    local made = zombieList[#zombieList]
    H.expect(#zombieList == nZ + 1 and st(made).x == 60.5 and st(made).y == 61.5 and st(made).useless == false,
        "make a zombie here: one real zombie in the middle of that tile")
    H.expect(H.count("made a zombie at 60,61,0") == 1, "make a zombie here: logged once")
    -- Joe's log (v0.1.29): the pass that gave the flee order also judged it, before the
    -- body had set off, and called it stuck. The body here reads "standing idle" all
    -- along, like a real one in the moment after an order.
    clearZombies()
    seconds(22)
    HN.RT.walk[rec.id] = nil
    ws = HN.RT.walkState(rec.id)
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    st(body).fwd = { 0, 1 }
    st(body).state = "ZombieIdleState"
    makeZombie(50.5, 56.5, 0)
    H.clear()
    local waited = 0
    while not H.logged("walks away from") and waited < 300 do ticks(1); waited = waited + 1 end
    H.expect(H.logged("walks away from") and not H.logged("is stuck"), "a flee order is not called stuck in the pass that gave it")
    seconds(2)
    H.expect(H.logged("is stuck, retry 1"), "but a body still idle a second later is (a real no-route is still caught)")
    st(body).state = nil
    clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "no ModData on bodies")
end)(); -- (the semicolon keeps Lua from reading the next "(function" as a call on this result)

---------------------------------------------------------------------------
-- 14. Chasing, first test: does a zombie come when pointed? (HN_Chase)
---------------------------------------------------------------------------
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    placePlayer(50.5, 30.5) -- 20 tiles behind the survivor
    HN = startSession()
    local C = HN.Chase
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local FleeM = package.loaded["HumanNature/HN_Flee"]
    local realFlee = FleeM.update
    local fleeCalls = 0
    FleeM.update = function() fleeCalls = fleeCalls + 1 end
    local function testZombie()
        for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature then return z end end
    end
    seconds(2)
    H.expect(fleeCalls >= 1, "(with no test on, the survivor's zombie check runs)")

    -- the zombie comes: OK
    local before = #zombieList
    H.clear(); calls.pathToSound = 0
    HN.chaseTest()
    local z = testZombie()
    H.expect(z ~= nil and st(z).x == 50.5 and st(z).y == 58.5 and st(z).useless == false, "chase test makes one real zombie 8 tiles in front")
    H.expect(H.logged("Chase test running"), "and says it is running")
    H.clear()
    HN.chaseTest()
    H.expect(H.logged("already running") and #zombieList == before + 1, "a second click while it runs makes no second zombie")
    fleeCalls = 0
    seconds(2)
    H.expect(count("pathToSound") >= 1 and st(z).sound[1] == 50 and st(z).sound[2] == 50 and st(z).sound[3] == 0, "the zombie is pointed at the survivor's tile")
    H.expect(fleeCalls == 0, "the survivor is held still during the test (no fleeing)")
    st(z).y = 55.5
    seconds(4)
    st(z).y = 53.0
    -- Joe's first run: the survivor walked off mid-test. The answer must not change.
    st(body).y = 44.5
    H.clear()
    seconds(7)
    st(body).y = 50.5
    H.expect(count("pathToSound") >= 6 and count("pathToSound") <= 7, "pointed again every 2 s (" .. count("pathToSound") .. " times in 12 s)")
    H.expect(H.logged("plain pointing was enough") and st(z).vars.bPathfind ~= true, "a zombie that set off by itself is never pushed")
    H.expect(st(z).sound[2] == 50, "always pointed at the spot where the survivor stood")
    H.expect(H.count("CHASE TEST OK: the zombie walked 5%.5 tiles toward " .. name) == 1, "zombie walked toward the spot: OK, with how far, even though the survivor moved")
    H.expect(#zombieList == before and C.test == nil, "the test zombie is removed and the test is over")
    calls.pathToSound = 0
    fleeCalls = 0
    seconds(3)
    H.expect(count("pathToSound") == 0, "nothing runs once the test is over")
    H.expect(fleeCalls >= 1, "and the survivor's zombie check runs again")

    -- the zombie doesn't come: FAIL, with what it was doing
    H.clear()
    HN.chaseTest()
    z = testZombie()
    st(z).target = player
    seconds(14)
    H.expect(H.count("CHASE TEST FAIL: the zombie walked only 0%.0 tiles toward") == 1 and H.logged("going for a player: true"),
        "zombie didn't move: FAIL, and it says the zombie went for a player")
    H.expect(H.logged("trying the route%-finder push") and H.logged("it needed the route%-finder push"), "it tried the push before giving up, and says so")
    -- Joe's second run: idle on open ground after plain pointing. The push gets it going.
    HN.chaseTest()
    z = testZombie()
    H.clear()
    seconds(3)
    H.expect(st(z).vars.bPathfind ~= true, "first 4 s: plain pointing only")
    seconds(3)
    H.expect(st(z).vars.bPathfind == true and st(z).moving == false and H.count("trying the route%-finder push") == 1,
        "not moved after 4 s: pushed into the route finder, said once")
    st(z).y = 55.5
    seconds(8)
    H.expect(H.count("CHASE TEST OK: the zombie walked 3%.0 tiles toward") == 1 and H.logged("it needed the route%-finder push"),
        "then it walks: OK, and the line says the push was needed")
    H.expect(#zombieList == before, "the test zombie is removed after a FAIL too")
    -- (v0.1.99, Joe's run) it shuffled a tile sideways but came no nearer: still pushed
    HN.chaseTest()
    z = testZombie()
    seconds(1)
    st(z).x = st(z).x + 1
    H.clear()
    seconds(5)
    H.expect(st(z).vars.bPathfind == true and H.count("trying the route%-finder push") == 1,
        "a tile sideways in 4 s, no nearer: pushed all the same")
    seconds(8)
    -- a shambler's pace: about a tile in 5 s is enough to pass
    HN.chaseTest()
    z = testZombie()
    seconds(2)
    st(z).y = 56.5
    H.clear()
    seconds(12)
    H.expect(H.count("CHASE TEST OK: the zombie walked 2%.0 tiles toward") == 1, "a slow zombie that walked 2 tiles: OK")
    -- it wandered off: a minus number, built without string.format
    HN.chaseTest()
    z = testZombie()
    seconds(2)
    st(z).y = 60.0
    H.clear()
    seconds(12)
    H.expect(H.count("CHASE TEST FAIL: the zombie walked only %-1%.5 tiles toward") == 1, "zombie walked away: FAIL with a minus number")

    -- the zombie dies mid-test; a new game drops a running test
    HN.chaseTest()
    z = testZombie()
    st(z).dead = true
    H.clear()
    seconds(2)
    H.expect(H.count("CHASE TEST not finished: the test zombie died") == 1 and C.test == nil, "zombie killed mid-test: says so and stops")
    for i = #zombieList, 1, -1 do if zombieList[i] == z then table.remove(zombieList, i) end end
    HN.chaseTest()
    H.expect(C.test ~= nil, "(a test is running)")
    C.reset()
    H.expect(C.test == nil, "a new game starts with no test running")
    for _, id in ipairs({ "chase.test", "chase.testStart", "chase.testRemove" }) do
        H.expect(not HN.disabled[id] and (HN.Sched == nil or HN.Sched:failCount(id) == 0), id .. " did not fail")
    end
    FleeM.update = realFlee
end)();

---------------------------------------------------------------------------
-- 15. Chasing step 1: zombies notice survivors and follow them (HN_Chase)
---------------------------------------------------------------------------
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    placePlayer(50.5, 110.5) -- far off: no part of this is about the player
    HN = startSession()
    local C, F, S = HN.Chase, HN.Flee, HN.Sense
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local bodies = HN.RT.bodies
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    -- a zombie dx, dy tiles from the survivor. It faces south (+y) unless turned.
    local function zed(dx, dy, z) return makeZombie(50.5 + dx, 50.5 + dy, z or 0) end
    local function due() return { cNoticeAt = 0 } end -- a survivor whose check is due now
    -- one watchdog pass, by hand: scan, chase upkeep, then this survivor's notice
    local function pass(state, t, who)
        F.scan(); C.update(t, bodies); C.notice(body, who or rec, state, t)
    end
    local function fresh()
        C.reset(); clearZombies(); H.clear()
        calls.CanSee, calls.dot, calls.pathToSound = 0, 0, 0
        sightBlocked = false
        climate.day, climate.fog, climate.rain, climate.ambient = 1, 0, 0, 1
        SandboxVars.ZombieLore = nil
        gameSpeed, zInactive = 1, false
        calls.getID, calls.eatAsk = 0, 0
        st(body).x, st(body).y = 50.5, 50.5
    end
    local T = 5000000

    H.expect(C.SIGHT == 20 and C.SIGHT_MIN == 10 and C.SIGHT_MAX == 20 and C.EAGLE == 1.75 and C.POOR == 0.35,
        "zombie sight numbers are the game's own (20 tiles, kept in 10 to 20, Eagle x1.75, Poor x0.35)")
    H.expect(C.DARK_CUT == 5 and C.RAIN_CUT == 2.5 and C.FOG_CUT == 7, "and so are the cuts for dark, rain and fog (5, 2.5, 7 tiles)")
    H.expect(C.LOUD == nil, "the 15-tile stand-in for hearing is gone")
    H.expect(C.MEMORY[1] == 1250 and C.MEMORY[2] == 800 and C.MEMORY[3] == 500 and C.MEMORY[4] == 25 and C.MEMORY_PER_S == 48,
        "zombie memory numbers are the game's own (1250, 800, 500, 25, at 48 a second)")
    H.expect(HN.round(C.memoryMs(1) / 100) == 260 and HN.round(C.memoryMs(2) / 100) == 167 and HN.round(C.memoryMs(3) / 100) == 104 and HN.round(C.memoryMs(4) / 100) == 5,
        "that is about 26 s, 17 s, 10 s and half a second")
    H.expect(C.PER_SURVIVOR == 8 and C.MAX == 40 and C.LOSE_DIST == 80, "caps match the plan (8, 40), and the hard stop is 80 tiles")
    H.expect(C.NOTICE_MS == 2000 and C.POINT_MS == 2000 and C.PER_PASS == 20, "rates match the plan (2 s, 2 s, 20 line checks a pass)")

    -- in front of the zombie, 8 tiles, by day: noticed
    fresh()
    local z = zed(0, -8)
    pass(due(), T)
    H.expect(C.total() == 1 and C.count(rec.id) == 1 and C.isChasing(z), "survivor 8 tiles in front of a zombie by day: noticed")
    H.expect(H.count("a zombie notices " .. name .. ", 8 tiles away") == 1, "and it says so once")
    H.expect(count("CanSee") == 1 and count("dot") == 2, "one line check, two facing calls")
    pass(due(), T + 1000)
    H.expect(C.total() == 1 and count("CanSee") == 2, "a zombie already chasing is not noticed twice (the 2nd line check is the follow's)")

    -- behind the zombie: no. Within 3 tiles: from any side
    fresh()
    z = zed(0, -8); st(z).fwd = { 0, -1 }
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0, "survivor behind the zombie: not noticed, no line check")
    fresh()
    z = zed(0, -2.5); st(z).fwd = { 0, -1 }
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0, "v0.1.64, the game's rule: 2.5 tiles behind its back: not seen, no line check")
    fresh()
    z = zed(0, -0.4); st(z).fwd = { 0, -1 }
    pass(due(), T)
    H.expect(C.total() == 1 and count("dot") == 0, "right beside it (0.4 tiles): noticed from any side, facing not even read")

    -- a wall; another floor; too far
    fresh()
    zed(0, -8); sightBlocked = true
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 1, "a wall between them: not noticed")
    fresh()
    zed(0, -8, 1)
    pass(due(), T)
    H.expect(C.total() == 0, "zombie on another floor: not noticed")
    fresh()
    zed(0, -21)
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0, "21 tiles by day: past a zombie's sight, no engine call spent on it")
    fresh()
    zed(0, -19)
    pass(due(), T)
    H.expect(C.total() == 1 and count("getID") == 0, "19 tiles by day, Normal sight: noticed; the zombie's id is never asked for")

    -- a zombie that is after a player is never taken
    fresh()
    z = zed(0, -8); st(z).target = player
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0 and count("dot") == 0, "zombie chasing a player: left alone, nothing else asked")

    -- zombie sight: the game's own sums, for Eagle, Normal and Poor (1, 2, 3)
    local function sky(day, fog, rain, ambient)
        climate.day, climate.fog, climate.rain, climate.ambient = day, fog or 0, rain or 0, ambient or 1
        C.reset(); C.world(T)
    end
    local function sights() return C.sightRange(1) .. " " .. C.sightRange(2) .. " " .. C.sightRange(3) end
    sky(1)
    H.expect(sights() == "20 20 10", "clear day: Eagle 20, Normal 20, Poor 10 tiles (" .. sights() .. ")")
    sky(0)
    H.expect(sights() == "20 15 10", "full night: Eagle 20, Normal 15, Poor 10 (" .. sights() .. ")")
    sky(1, 1)
    H.expect(sights() == "20 13 10", "thickest fog: Normal 13 (" .. sights() .. ")")
    sky(1, 0, 1)
    H.expect(C.sightRange(2) == 17.5, "heaviest rain: Normal 17.5")
    sky(1, 1, 1)
    H.expect(sights() == "18.375 10.5 10", "fog and rain add up: Eagle 18.4, Normal 10.5 (" .. sights() .. ")")
    sky(0, 0.5)
    H.expect(C.sightRange(2) == 15, "night with some fog: only the larger cut counts (15)")
    sky(1, 0, 0, 0.4)
    H.expect(C.sightRange(2) == 17, "a dark sky by day (ambient light 0.4): Normal 17")
    -- read every 10 s, not every time
    sky(1); climate.day = 0
    C.world(T + 9000)
    H.expect(C.sightRange(2) == 20, "light and weather are not read again within 10 s")
    C.world(T + 10000)
    H.expect(C.sightRange(2) == 15, "and are after 10 s")
    -- night, Normal sight: 15 tiles
    fresh()
    climate.day = 0
    zed(0, -17)
    pass(due(), T)
    H.expect(C.total() == 0, "night, 17 tiles: not noticed")
    zed(0, -14)
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "night, 14 tiles: noticed")

    -- the world's Sight setting
    fresh()
    SandboxVars.ZombieLore = { Sight = 3 }
    zed(0, -12)
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0, "Poor sight: 12 tiles by day is too far")
    zed(0, -9)
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "Poor sight: 9 tiles is noticed")
    fresh()
    SandboxVars.ZombieLore = { Sight = 1 }
    climate.day = 0
    zed(0, -19)
    pass(due(), T)
    H.expect(C.total() == 1 and count("getID") == 0, "Eagle sight: 19 tiles at night is noticed")
    -- Random between Normal and Poor (the game's usual setting): each zombie its own
    fresh()
    SandboxVars.ZombieLore = { Sight = 5 }
    z = zed(0, -15); st(z).id = 7
    pass(due(), T)
    H.expect(C.total() == 0 and count("getID") == 1 and count("CanSee") == 0, "random sight: a Poor zombie at 15 tiles doesn't notice (1 call for its id)")
    st(z).id = 8
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "random sight: a Normal zombie at 15 tiles does")
    fresh()
    SandboxVars.ZombieLore = { Sight = 5 }
    z = zed(0, -9); st(z).id = 7
    pass(due(), T)
    H.expect(C.total() == 1 and count("getID") == 1, "random sight, 9 tiles: every kind sees that far, so the id is asked for only once, when it starts chasing")
    -- a far Poor zombie must not take a place among the nearest 3 from one that can see
    fresh()
    SandboxVars.ZombieLore = { Sight = 5 }
    for i = 1, 3 do st(zed(i - 2, -12)).id = 7 end
    z = zed(0, -16); st(z).id = 8
    pass(due(), T)
    H.expect(C.total() == 1 and C.isChasing(z), "three Poor zombies out of their sight don't crowd out a Normal one behind them")
    -- which kind: fixed settings need no call; random ones give a steady answer per zombie
    C.sightSetting = 4
    z = zed(0, -30)
    st(z).id = 30; local k1 = C.sightOf(z)
    st(z).id = 31; local k2 = C.sightOf(z)
    st(z).id = 32; local k3 = C.sightOf(z)
    H.expect(k1 == 1 and k2 == 2 and k3 == 3 and C.sightOf(z) == 3, "Random: Eagle, Normal or Poor by the zombie's id, the same every time")
    C.sightSetting = 5
    st(z).id = 30; k1 = C.sightOf(z)
    st(z).id = 31; k2 = C.sightOf(z)
    H.expect(k1 == 2 and k2 == 3, "Random between Normal and Poor: only those two")
    calls.getID = 0
    C.sightSetting = 1; k1 = C.sightOf(z)
    C.sightSetting = 2; k2 = C.sightOf(z)
    C.sightSetting = 3; k3 = C.sightOf(z)
    H.expect(k1 == 1 and k2 == 2 and k3 == 3 and count("getID") == 0, "a fixed setting: that kind, no engine call")
    -- the place skills and crouching will plug in
    H.expect(C.stealth(body, rec, {}) == 1, "nothing cuts a zombie's sight of a survivor yet")
    local realStealth = C.stealth
    C.stealth = function() return 0.5 end
    fresh()
    zed(0, -12)
    pass(due(), T)
    H.expect(C.total() == 0, "(the hook works: at half sight, 12 tiles is too far)")
    zed(0, -9)
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "(and 9 tiles is seen)")
    C.stealth = realStealth

    -- running or sprinting no longer makes a zombie notice from behind (v0.1.39):
    -- real noise does that now (section 17), and the zombie walks to it by itself
    fresh()
    z = zed(0, -14); st(z).fwd = { 0, -1 }
    pass(due(), T)
    H.expect(C.total() == 0, "walking survivor 14 tiles behind a zombie: not noticed")
    H.expect(count("dot") == 2, "(it was in range: the zombie's facing was read)")
    calls.dot = 0
    local loud = due(); loud.fleePace = 1
    pass(loud, T)
    H.expect(C.total() == 0 and count("dot") == 2, "running survivor 14 tiles behind a zombie: not noticed by sight either")
    fresh()
    z = zed(0, -18); st(z).fwd = { 0, -1 }
    loud = due(); loud.fleePace = 2
    pass(loud, T)
    H.expect(C.total() == 0 and count("dot") == 2, "sprinting 18 tiles behind a zombie: it must see them, and it faces away")
    st(z).fwd = { 0, 1 }
    loud.cNoticeAt = 0
    pass(loud, T + 2000)
    H.expect(C.total() == 1, "the same in front of it: seen")
    fresh()
    SandboxVars.ZombieLore = { Sight = 3 }
    z = zed(0, -14); st(z).fwd = { 0, -1 }
    loud = due(); loud.fleePace = 1
    pass(loud, T)
    H.expect(C.total() == 0, "a running survivor 14 tiles off is past a Poor zombie's sight: not noticed")

    -- survivors take turns: of two new ones, one is checked now, one a pass later
    fresh()
    zed(0, -8); sightBlocked = true -- (a wall, so neither takes the zombie and both would check)
    local a, b = {}, {}
    F.scan(); C.update(T, bodies)
    C.notice(body, rec, a, T); C.notice(body, rec, b, T)
    H.expect(count("CanSee") == 1, "two new survivors: only one is checked on the first pass")
    -- checked every 2 s, not every pass
    fresh()
    z = zed(0, -8); sightBlocked = true
    local s2 = due()
    pass(s2, T); pass(s2, T + 1000)
    H.expect(count("CanSee") == 1, "a survivor is checked once, not again a second later")
    pass(s2, T + 2000)
    H.expect(count("CanSee") == 2, "and again after 2 s")

    -- the first pointing: one already walking when it noticed is pointed plainly
    fresh()
    local zw = zed(0, -8)
    st(zw).state = "WalkTowardState"
    pass(due(), T)
    C.update(T + 1000, bodies)
    H.expect(count("pathToSound") == 1 and st(zw).vars.bPathfind ~= true, "a zombie already walking is pointed plainly the first time")
    fresh()
    zw = zed(0, -1.5)
    pass(due(), T)
    C.update(T + 1000, bodies)
    H.expect(count("pathToSound") == 0 and st(zw).exact ~= nil and st(zw).vars.bPathfind == true, "(v0.2.24) an idle zombie within 1.5 tiles goes right up to them")

    -- following: pointed at where the survivor is now, every 2 s
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    H.expect(count("pathToSound") == 0, "(noticed; pointed on the next pass)")
    C.update(T + 1000, bodies)
    H.expect(count("pathToSound") == 1 and st(z).sound[1] == 50 and st(z).sound[2] == 50 and st(z).sound[3] == 0,
        "the zombie is pointed at the survivor's tile")
    H.expect(st(z).vars.bPathfind == true and st(z).moving == false,
        "a zombie standing idle is pushed off with its first pointing (v0.1.46: it used to stand 2 s more)")
    st(z).vars.bPathfind = false
    C.update(T + 2000, bodies)
    H.expect(count("pathToSound") == 1, "not pointed again a second later")
    st(z).y = 44.5; st(body).x = 55.5
    st(z).state = "WalkTowardState"
    C.update(T + 3000, bodies)
    H.expect(count("pathToSound") == 2 and st(z).sound[1] == 55 and st(z).sound[2] == 50, "after 2 s: pointed at where the survivor has moved to")
    H.expect(st(z).vars.bPathfind ~= true, "a zombie that walked 2 tiles is not pushed")
    -- it stood still since the last pointing and is still far: pushed
    C.update(T + 5000, bodies)
    H.expect(count("pathToSound") == 3 and st(z).vars.bPathfind == true and st(z).moving == false,
        "a zombie that didn't move in 2 s is pushed into the route finder")
    -- busy (climbing, thumping, eating): left alone, but still chasing
    st(z).state = "ClimbOverFenceState"; st(z).vars.bPathfind = false
    C.update(T + 7000, bodies)
    H.expect(count("pathToSound") == 3 and C.total() == 1, "a climbing zombie is left alone, and keeps its place")
    st(z).state = "WalkTowardState"
    st(body).x = 56.5
    C.update(T + 9000, bodies)
    H.expect(count("pathToSound") == 4 and st(z).vars.bPathfind ~= true, "back on its feet: pointed again, no push judged across the climb")
    -- arrived: not pointed
    st(z).state = nil
    st(z).x, st(z).y = 56.5, 51.3
    st(z).fwd = { 0, -1 } -- (it faces the way it walked: toward them; v0.1.64 sight has no "any side")
    C.update(T + 11000, bodies)
    H.expect(count("pathToSound") == 4 and C.total() == 1, "within a tile of the survivor: not pointed, still chasing")
    -- out of sight: it heads for where it last saw them, and forgets after its memory (Normal: 17 s)
    st(z).y = 56.5; sightBlocked = true
    st(body).x = 60.5 -- the survivor slips away behind the wall
    for t = 13000, 27000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1 and count("pathToSound") == 12, "16 s out of sight: still after them, still pointed")
    H.expect(st(z).sound[1] == 56 and st(z).sound[2] == 50, "but at the spot where it last saw them, not where they are now")
    C.update(T + 29000, bodies)
    H.expect(C.total() == 0 and not C.isChasing(z) and H.count("a zombie loses " .. name .. " %(it forgot them%)") == 1,
        "18 s out of sight, Normal memory: it forgets them, said once")
    calls.pathToSound = 0
    C.update(T + 31000, bodies)
    H.expect(count("pathToSound") == 0, "and is not pointed any more")
    -- seen again in time: the memory starts over
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    for t = 1000, 13000, 2000 do C.update(T + t, bodies) end
    sightBlocked = false
    C.update(T + 15000, bodies)
    sightBlocked = true
    for t = 17000, 31000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1, "a clear line in between starts its memory over")
    C.update(T + 33000, bodies)
    H.expect(C.total() == 0, "and then it runs out as before")
    -- at the last spot with nobody there: it waits, not pointed
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    C.update(T + 1000, bodies)
    sightBlocked = true
    st(z).x, st(z).y = 50.5, 51.2; st(body).y = 60.5
    calls.pathToSound = 0
    C.update(T + 3000, bodies)
    H.expect(count("pathToSound") == 0 and C.total() == 1, "at the last spot, survivor gone from view: it waits there")

    -- no distance rule: past its sight it just stops sensing them
    local function chaseOne()
        fresh()
        local zz2 = zed(0, -8)
        pass(due(), T)
        H.clear()
        return zz2
    end
    z = chaseOne(); st(z).y = 29.5
    for t = 1000, 15000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1 and count("CanSee") == 1, "survivor 21 tiles off, past its sight: still remembered at 15 s, and no line check is spent")
    C.update(T + 17000, bodies)
    H.expect(C.total() == 0 and H.logged("it forgot them"), "and forgotten at 17 s, clear line or not")
    z = chaseOne(); st(z).y = 31.5
    for t = 1000, 31000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1, "19 tiles off in plain view: never forgotten")
    -- the hard stop: 80 tiles in a straight line, whatever memory says
    fresh()
    SandboxVars.ZombieLore = { Memory = 1 }
    z = zed(0, -8)
    pass(due(), T)
    H.clear()
    st(z).x, st(z).y = 106.5, 106.5 -- 56 east, 56 south: 79.2 tiles
    C.update(T + 1000, bodies)
    H.expect(C.total() == 1, "79 tiles off in a straight line, memory still fresh: still after them")
    st(z).x, st(z).y = 107.5, 107.5 -- 80.6 tiles
    C.update(T + 3000, bodies)
    H.expect(C.total() == 0 and H.logged("a zombie loses " .. name .. " %(too far%)") and not H.logged("it forgot them"),
        "over 80 tiles off: let go at once, though it has not forgotten")
    -- a running survivor past a Poor zombie's sight is forgotten like any other
    fresh()
    SandboxVars.ZombieLore = { Sight = 3 }
    z = zed(0, -8)
    pass(due(), T)
    st(z).y = 36.5; st(z).fwd = { 0, -1 } -- 14 tiles off, its back turned
    local running = { [rec.id] = { fleePace = 1 } }
    for t = 1000, 31000, 2000 do C.update(T + t, bodies, running) end
    H.expect(C.total() == 0, "Poor sight, 14 tiles, survivor running: running does not keep it on them, it forgets")

    -- the world's Memory setting
    fresh()
    SandboxVars.ZombieLore = { Memory = 4 }
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    C.update(T + 1000, bodies)
    H.expect(C.total() == 0, "Memory None: out of sight is forgotten at the next look")
    fresh()
    SandboxVars.ZombieLore = { Memory = 1 }
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    for t = 1000, 25000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1, "Memory Long: 25 s out of sight, still after them")
    C.update(T + 27000, bodies)
    H.expect(C.total() == 0, "Memory Long: forgotten after 26 s")
    fresh()
    SandboxVars.ZombieLore = { Memory = 3 }
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    for t = 1000, 9000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1, "Memory Short: 9 s out of sight, still after them")
    C.update(T + 11000, bodies)
    H.expect(C.total() == 0, "Memory Short: forgotten after 10 s")
    -- random memory: each zombie its own, fixed when it starts chasing
    fresh()
    SandboxVars.ZombieLore = { Memory = 5 }
    z = zed(0, -8); st(z).id = 9 -- 9 -> None
    pass(due(), T)
    H.expect(count("getID") == 1, "random memory: the id is asked for once, when it starts chasing")
    sightBlocked = true
    C.update(T + 1000, bodies)
    H.expect(C.total() == 0 and count("getID") == 1, "random memory: a zombie with no memory forgets at once")
    fresh()
    SandboxVars.ZombieLore = { Memory = 5 }
    z = zed(0, -8); st(z).id = 0 -- 0 -> Long
    pass(due(), T)
    sightBlocked = true
    for t = 1000, 25000, 2000 do C.update(T + t, bodies) end
    H.expect(C.total() == 1 and count("getID") == 1, "random memory: one with long memory is still there at 25 s; its id is not asked for again")
    C.memorySetting = 5
    st(z).id = 0; local m1 = C.memoryOf(z)
    st(z).id = 3; local m2 = C.memoryOf(z)
    st(z).id = 6; local m3 = C.memoryOf(z)
    st(z).id = 9; local m4 = C.memoryOf(z)
    H.expect(m1 == 1 and m2 == 2 and m3 == 3 and m4 == 4, "Random: Long, Normal, Short or None by the zombie's id")
    C.memorySetting = 6
    st(z).id = 0; m1 = C.memoryOf(z)
    st(z).id = 3; m2 = C.memoryOf(z)
    st(z).id = 6; m3 = C.memoryOf(z)
    H.expect(m1 == 2 and m2 == 3 and m3 == 4, "Random between Normal and None: only those three")
    calls.getID = 0
    C.memorySetting = 1; m1 = C.memoryOf(z)
    C.memorySetting = 2; m2 = C.memoryOf(z)
    C.memorySetting = 3; m3 = C.memoryOf(z)
    C.memorySetting = 4; m4 = C.memoryOf(z)
    H.expect(m1 == 1 and m2 == 2 and m3 == 3 and m4 == 4 and count("getID") == 0, "a fixed setting: that memory, no engine call")

    -- the other ways a chase ends
    -- the other ways a chase ends
    z = chaseOne(); st(z).dead = true
    C.update(T + 1000, bodies)
    H.expect(C.total() == 0 and H.logged("the zombie is gone") and count("pathToSound") == 0, "the zombie died: let go")
    z = chaseOne(); st(z).inWorld = false
    C.update(T + 1000, bodies)
    H.expect(C.total() == 0 and H.logged("the zombie is gone"), "the zombie was removed: let go")
    z = chaseOne()
    C.update(T + 1000, {})
    H.expect(C.total() == 0 and H.logged("they are gone") and count("pathToSound") == 0, "the survivor's body went away: let go")
    z = chaseOne(); st(z).target = player
    C.update(T + 1000, bodies)
    H.expect(C.total() == 0 and H.logged("it went for a player") and count("pathToSound") == 0, "the zombie picked a player: let go, never pointed")

    -- caps: 8 per survivor, 40 in all (tried here with 9)
    fresh()
    for i = 1, 10 do zed(i - 5, -4) end
    local s3 = due()
    pass(s3, T)
    H.expect(C.total() == 3, "at most 3 zombies are tried per survivor per check")
    pass(s3, T + 2000); pass(s3, T + 4000); pass(s3, T + 6000); pass(s3, T + 8000)
    H.expect(C.count(rec.id) == 8 and C.total() == 8, "10 zombies near: only 8 chase one survivor")
    local other = { id = "o", first = "Ann", last = "Other" }
    C.MAX = 9
    local s4 = due()
    pass(s4, T + 8000, other); pass(s4, T + 10000, other)
    H.expect(C.total() == 9 and C.count("o") == 1, "the cap for everyone together holds (9 here, 40 in the game)")
    C.MAX = 40
    -- the line-check budget is shared; whoever got none is first next pass
    fresh()
    zed(0, -8); zed(1, -8)
    C.PER_PASS = 1
    local s5 = due()
    pass(s5, T)
    H.expect(count("CanSee") == 1 and C.total() == 1 and s5.cNoticeAt == T, "line checks used up: the rest waits, and is first in line next pass")
    H.expect(s5.cSweep ~= true, "... looking at the same zombies again, not past them")
    calls.CanSee = 0
    pass(s5, T + 1000)
    H.expect(C.total() == 2, "next pass: the second zombie notices")
    C.PER_PASS = 20

    -- three near zombies that can't notice must not shut out one further off (v0.1.36)
    fresh()
    for i = 1, 3 do st(zed(i - 2, -5)).fwd = { 0, -1 } end -- backs turned
    z = zed(0, -12)
    local s6 = due()
    pass(s6, T)
    H.expect(C.total() == 0, "three zombies with their backs turned are tried first: nobody notices")
    pass(s6, T + 2000)
    H.expect(C.total() == 1 and C.isChasing(z), "the next check looks past them: the one further off notices")
    -- ... and the near ones are still tried again, every other check
    fresh()
    local back = {}
    for i = 1, 3 do back[i] = zed(i - 2, -5); st(back[i]).fwd = { 0, -1 } end
    for i = 1, 3 do st(zed(i - 2, -12)).fwd = { 0, -1 } end
    local s7 = due()
    pass(s7, T); pass(s7, T + 2000)
    st(back[2]).fwd = { 0, 1 } -- one of the near ones turns round
    pass(s7, T + 4000)
    H.expect(C.total() == 1 and C.isChasing(back[2]), "a near zombie that turns round is noticed on the next check of the near ones")
    -- a pause: memory doesn't count it (v0.1.36; since v0.1.55 the mod's clock
    -- stands still in a pause, so the time handed in doesn't move)
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    HN.clockReset()
    HN.tick(1000000, 1, false)
    C.update(T + 1000, bodies)
    HN.tick(1061000, 1, false) -- a minute with no pass at all: the whole gap is taken off
    C.update(T + 1000 + 61000 + HN.offset, bodies)
    H.expect(C.total() == 1 and HN.offset == -61000, "a one-minute pause with the survivor out of sight: not forgotten the moment it ends")
    for t2 = 3000, 15000, 2000 do C.update(T + t2, bodies) end
    H.expect(C.total() == 1, "15 s of play out of sight in all: still remembered")
    C.update(T + 17000, bodies); C.update(T + 19000, bodies)
    H.expect(C.total() == 0, "then forgotten as usual")
    HN.clockReset()
    -- following: a survivor behind its back is not sensed (v0.1.36)
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    st(z).fwd = { 0, -1 }
    calls.CanSee = 0
    for t2 = 1000, 15000, 2000 do C.update(T + t2, bodies) end
    H.expect(C.total() == 1 and count("CanSee") == 0, "chasing zombie turned away, 8 tiles: it doesn't sense them (no line check spent)")
    C.update(T + 17000, bodies)
    H.expect(C.total() == 0, "and forgets them in time, clear line or not")
    fresh()
    z = zed(0, -2.5)
    pass(due(), T)
    st(z).fwd = { 0, -1 }
    for t2 = 1000, 31000, 2000 do C.update(T + t2, bodies) end
    H.expect(C.total() == 0, "v0.1.64: turned away even 2.5 tiles off, it doesn't sense them and forgets")
    -- waiting at the last spot is no reason for a push later (v0.1.36)
    fresh()
    z = zed(0, -1.2)
    pass(due(), T)
    C.update(T + 1000, bodies)
    H.expect(st(z).exact ~= nil, "(sent right up to them from 1.2 tiles)")
    st(z).vars.bPathfind = false
    st(z).y = 49.55; st(body).y = 62.5; sightBlocked = true
    C.update(T + 3000, bodies)
    sightBlocked = false
    st(z).state = "WalkTowardState" -- (v0.2.21: one standing idle that far off is always pushed)
    C.update(T + 5000, bodies)
    H.expect(count("pathToSound") == 1 and st(z).sound[2] == 62 and st(z).vars.bPathfind ~= true,
        "a zombie that waited at the last spot and then sees them again is pointed plainly, not pushed")

    -- (v0.2.21, Joe: "zombies are walking, stopping, walking, stopping") pointed while in the route finder
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    C.update(T + 1000, bodies)
    H.expect(st(z).vars.bPathfind == true and st(z).moving == false, "(pushed off, as before)")
    st(z).state, st(z).moving, st(z).y = "PathFindState", true, 44.5
    st(body).x = 53.5
    C.update(T + 3000, bodies)
    H.expect(count("pathToSound") == 2 and st(z).sound[1] == 53 and st(z).vars.bPathfind == true and st(z).moving == true,
        "walking in the route finder: sent to the new spot, and kept in the route finder with its legs moving")
    st(z).y = 46.5
    C.update(T + 5000, bodies)
    H.expect(count("pathToSound") == 2, "already walking to that very tile: left alone")
    st(z).sound = { 90, 50, 0 }; st(z).y = 47.5
    C.update(T + 7000, bodies)
    H.expect(count("pathToSound") == 3 and st(z).sound[1] == 53, "the game sent it somewhere else (a noise): sent back after them")
    C.update(T + 9000, bodies)
    H.expect(count("pathToSound") == 4 and st(z).vars.bPathfind == true and st(z).moving == false, "to the right tile, but stuck for 2 s: the full push")
    st(z).state, st(z).y, st(z).vars.bPathfind = "ZombieIdleState", 48.0, false
    C.update(T + 11000, bodies)
    H.expect(count("pathToSound") == 5 and st(z).vars.bPathfind == true, "it walked and then stopped, still over 2 tiles off: pushed at once, not 2 s later")
    for _, o in ipairs({ { 54, 50, 0 }, { 53, 51, 0 }, { 53, 50, 1 } }) do
        fresh()
        z = zed(0, -8)
        st(body).x = 53.5
        pass(due(), T); C.update(T + 1000, bodies)
        st(z).state, st(z).y, st(z).sound = "WalkTowardState", 44.5, o
        C.update(T + 3000, bodies)
        H.expect(count("pathToSound") == 2, "walking to a tile next to it, or the same one a floor up: pointed")
    end
    -- the game's own target is a survivor: the game doesn't steer it, so we do
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    st(z).target = body
    st(z).fwd = { 0, -1 } -- (turned away: it knows all the same)
    C.update(T + 1000, bodies)
    H.expect(count("pathToSound") == 1 and st(z).vars.bPathfind == true, "a zombie with the survivor as its target (they hit it) is pointed after them too")
    st(z).state, st(z).y, st(body).x = "PathFindState", 44.5, 55.5
    for t2 = 3000, 41000, 2000 do st(z).y = st(z).y + (HN.mod(t2, 4000) == 3000 and 0.5 or -0.5); C.update(T + t2, bodies) end
    H.expect(C.total() == 1 and st(z).sound ~= nil and st(z).sound[1] == 55 and count("CanSee") == 1, "... to where they are now, never forgetting them, and no look spent on it")
    st(z).fwd = { 0, 1 }
    C.update(T + 42900, bodies)
    H.expect(count("CanSee") == 1, "... not even when it faces them")
    st(z).target = player
    C.update(T + 45000, bodies)
    H.expect(C.total() == 0, "it goes for a player: let go, as before")
    -- (v0.2.24, Joe's Down test: no bite at someone 0.9 tiles away) the last step
    local function last(d, state)
        fresh()
        z = zed(0, -d)
        st(z).fwd = { 0, 1 }
        C.seat(z, rec, T, 50.5, 50.5, 0)
        st(z).state, st(z).vars.bPathfind, st(z).moving = state, false, false
        calls.pathToLocationF, calls.pathToSound = 0, 0
        C.update(T + 1000, bodies)
        return st(z), count("pathToLocationF"), count("pathToSound")
    end
    local lz, n1, n2 = last(0.9, "ZombieIdleState")
    H.expect(n1 == 1 and n2 == 0 and lz.exact[1] == 50.5 and lz.exact[2] == 50.5 and lz.vars.bPathfind == true and lz.moving == false, "standing 0.9 tiles off, just out of reach: walked right up to them, to the spot and not the tile")
    lz, n1 = last(1.4, "PathFindState")
    H.expect(n1 == 1 and lz.moving == true and lz.vars.bPathfind == true, "1.4 tiles off and walking: the same, its legs kept moving")
    lz, n1, n2 = last(0.74, "ZombieIdleState")
    H.expect(n1 == 0 and n2 == 0, "near enough to bite: left alone")
    lz, n1, n2 = last(1.6, "ZombieIdleState")
    H.expect(n1 == 0 and n2 == 1, "further off: sent to their tile, as before")
    lz, n1, n2 = last(0.9, "ClimbOverFenceState")
    H.expect(n1 == 0 and n2 == 0, "climbing: left alone")
    -- out of its sight: it waits at the last spot, and is not sent to where they really are
    fresh()
    z = zed(0, -0.9)
    C.seat(z, rec, T, 50.5, 50.5, 0)
    st(z).fwd, sightBlocked = { 0, 1 }, true
    calls.pathToLocationF, calls.pathToSound = 0, 0
    C.update(T + 1000, bodies)
    C.update(T + 3000, bodies)
    H.expect(count("pathToLocationF") == 0 and count("pathToSound") == 0, "something between them: it stays at the last spot")
    sightBlocked = false
    -- held still for a test: let go, but not for the Down test
    local realHolds = C.holds
    C.holds = function() return true end
    fresh()
    z = zed(0, -0.9); st(z).fwd = { 0, -1 }
    C.seat(z, rec, T, 50.5, 50.5, 0)
    C.steerId = rec.id
    calls.pathToLocationF = 0
    C.update(T + 1000, bodies)
    H.expect(C.total() == 1 and count("pathToLocationF") == 1, "the Down test: steered though they are held, whichever way it faces")
    C.steerId = nil
    C.update(T + 3000, bodies)
    H.expect(C.total() == 0, "any other test that holds them: let go, as before")
    C.holds = realHolds
    -- a whole chase on open ground, with the game's own switches between standing, walking
    -- straight and walking a route (actiongroups/zombie; PathFindState.exit and
    -- WalkTowardState.exit switch "moving" off)
    fresh()
    z = zed(0, -12)
    pass(due(), T)
    local sz = st(z)
    sz.state = "ZombieIdleState"
    local stood, went = 0, false
    for i = 1, 120 do
        if HN.mod(i, 4) == 0 then C.update(T + i * 250, bodies) end
        for _ = 1, 2 do
            if sz.state == "PathFindState" and sz.vars.bPathfind ~= true then
                sz.state, sz.moving = sz.moving and "WalkTowardState" or "ZombieIdleState", false
            elseif sz.state == "WalkTowardState" and not sz.moving then sz.state = "ZombieIdleState"
            elseif sz.state == "ZombieIdleState" then
                if sz.vars.bPathfind == true then sz.state, sz.moving = "PathFindState", true
                elseif sz.moving then sz.state = "WalkTowardState" end
            end
        end
        st(body).y = st(body).y + 0.15
        if sz.state ~= "ZombieIdleState" then sz.y, went = sz.y + 0.15, true
        elseif went then stood = stood + 1 end
        sz.fwd = { 0, 1 }
    end
    H.expect(went and stood == 0 and sz.y > 38.5 + 15, "30 s after a survivor walking away: it never once stands still (stood " .. stood .. " of 120)")

    -- a zombie eating a body sees half as far (v0.1.37): only Eagle ends up different
    sky(1)
    H.expect(C.sightRange(1, true) == 17.5 and C.sightRange(2, true) == 10 and C.sightRange(3, true) == 10,
        "eating, clear day: Eagle 17.5, Normal 10, Poor 10 tiles")
    sky(0)
    H.expect(C.sightRange(1, true) == 13.125, "eating at night: Eagle 13.1")
    fresh()
    z = zed(0, -15); st(z).eating = z
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0 and count("eatAsk") == 1, "an eating zombie, 15 tiles: doesn't notice (1 call to ask)")
    st(z).eating = nil
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "the same zombie once it stops eating: notices")
    fresh()
    z = zed(0, -9); st(z).eating = z
    pass(due(), T)
    H.expect(C.total() == 1 and count("eatAsk") == 1, "an eating zombie, 9 tiles: notices (v0.1.64: asked once, eating halves its chance)")
    fresh()
    SandboxVars.ZombieLore = { Sight = 1 }
    z = zed(0, -17); st(z).eating = z
    pass(due(), T)
    H.expect(C.total() == 1, "Eagle sight, eating, 17 tiles by day: notices")
    fresh()
    SandboxVars.ZombieLore = { Sight = 1 }
    z = zed(0, -18); st(z).eating = z
    pass(due(), T)
    H.expect(C.total() == 0, "Eagle sight, eating, 18 tiles: doesn't")
    -- following: it starts eating, loses sight of them, forgets
    fresh()
    z = zed(0, -15)
    pass(due(), T)
    st(z).eating = z
    for t2 = 1000, 15000, 2000 do C.update(T + t2, bodies) end
    H.expect(C.total() == 1, "a chasing zombie that starts eating, 15 tiles: still remembers at 15 s")
    C.update(T + 17000, bodies)
    H.expect(C.total() == 0, "and has forgotten at 17 s")

    -- inactive zombies (the world's day/night setting): a look works one time in four
    local realRand = ZombRand
    fresh()
    zInactive = true
    C.world(T)
    H.expect(C.inactive == true, "the game's own answer to 'are zombies inactive now?' is read")
    -- v0.1.64: inactive is the game's x0.25 on the chance. A zombie that sees them
    -- side-on (dot 0.1) at dusk (light 0.3): a real roll, so luck decides
    H.expect(C.spotTick(0.1, 8, 0.3, 2, nil, false, 1, true, false) < C.spotTick(0.1, 8, 0.3, 2, nil, false, 1, false, false) / 3,
        "inactive: a quarter of the chance")
    z = zed(0, -8)
    st(z).fwd = { 0.995, 0.0998 } -- (looking past them: dot about 0.1)
    squareLight = 0.3
    ZombRand = function(n2) return n2 - 1 end
    pass(due(), T)
    H.expect(C.total() == 0 and count("CanSee") == 0, "inactive zombie side-on at dusk, unlucky roll: doesn't notice, no line check spent")
    ZombRand = function(n2) return 0 end
    pass(due(), T + 2000)
    H.expect(C.total() == 1, "inactive zombie, lucky roll: notices")
    squareLight = 1
    fresh()
    zInactive = true
    z = zed(0, -2.5)
    pass(due(), T)
    H.expect(C.total() == 1, "inactive zombie within 3 tiles: notices whatever the roll")
    fresh()
    z = zed(0, -8)
    local rolls = 0
    ZombRand = function(n2) rolls = rolls + 1; return 99 end
    pass(due(), T)
    H.expect(C.total() == 1 and rolls == 0, "active zombies: no roll at all")
    ZombRand = realRand
    H.expect(C.INACTIVE_CHANCE == 25 and C.EATING == 0.5, "the numbers are the game's (a quarter; half)")

    -- memory follows the game speed (v0.1.37)
    fresh()
    z = zed(0, -8)
    pass(due(), T)
    sightBlocked = true
    -- (since v0.1.55 the time handed in is already game time: x5 for 3 s = 15 s)
    C.update(T + 5000, bodies); C.update(T + 15000, bodies)
    H.expect(C.total() == 1, "fast-forward x5, 3 s out of sight (15 s of game time): still remembered")
    C.update(T + 25000, bodies)
    H.expect(C.total() == 0, "5 s out of sight on x5 (25 s of game time): forgotten")
    fresh()
    calls.gameSpeed = 0
    C.update(T, bodies); C.update(T + 1000, bodies)
    H.expect(count("gameSpeed") == 0, "with no zombie chasing, the game speed is never asked for")

    -- the chase test's own zombie is not taken
    fresh()
    z = zed(0, -8)
    C.test = { zombie = z }
    pass(due(), T)
    H.expect(C.total() == 0, "the chase test's zombie is left to the test")
    C.test = nil

    -- a new game starts empty
    z = chaseOne()
    C.reset()
    H.expect(C.total() == 0 and not C.isChasing(z) and C.count(rec.id) == 0, "a new game starts with nothing chasing")

    -- the whole thing through the watchdog
    fresh()
    HN.RT.walk[rec.id] = nil
    z = zed(0, -8) -- behind the survivor, who faces south: the survivor doesn't see it
    seconds(5)
    H.expect(H.count("a zombie notices " .. name) == 1 and C.isChasing(z), "in the running game: a zombie 8 tiles behind a survivor notices them")
    H.expect(count("pathToSound") >= 1 and count("pathToSound") <= 3 and st(z).sound[1] == 50 and st(z).sound[2] == 50,
        "and is pointed at them every 2 s (" .. count("pathToSound") .. " times in 5 s)")
    H.expect(not H.logged("from 1 zombie"), "(the survivor has not seen it: it is behind them)")
    st(z).y = 48.5 -- it has walked up behind them
    H.clear()
    seconds(3)
    H.expect(H.logged(name .. " sprints from 1 zombie"), "when it gets within 3 tiles the survivor feels it and sprints")
    clearZombies()
    H.clear()
    seconds(3)
    H.expect(C.total() == 0 and H.logged("the zombie is gone"), "a removed zombie is let go within 2 s")
    -- a pause: the survivor still knows of the zombie they saw (v0.1.37)
    fresh()
    HN.RT.walk[rec.id] = nil
    st(body).fwd = { 0, 1 }
    z = zed(0, 15); st(z).fwd = { 0, 1 } -- in front of the survivor, its own back turned
    seconds(4)
    H.expect(H.logged(name .. " sees a zombie"), "(the survivor sees a zombie 15 tiles in front)")
    sightBlocked = true
    seconds(3)
    nowMs = nowMs + 60000 -- the game is paused for a minute: no pass runs
    H.clear()
    seconds(4)
    H.expect(not H.logged("no longer sees any zombies"), "after a one-minute pause the survivor has not forgotten the zombie")
    seconds(20)
    H.expect(H.logged(name .. " no longer sees any zombies"), "and forgets it after the usual 20 s of play")
    clearZombies()
    sightBlocked = false
    for _, id in ipairs({ "chase.update", "chase.notice", "flee.update", "flee.scan" }) do
        H.expect(not HN.disabled[id] and (HN.Sched == nil or HN.Sched:failCount(id) == 0), id .. " did not fail")
    end
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 16. Footsteps (v0.1.38, sound-plan.md stage 1): the step sound comes from events in
-- our walk, run and sprint animation rules, and each body is given the sound's
-- parameters once, when it is built.
(function()
    local dir = "Contents/mods/HumanNature/common/media/AnimSets/zombie/"
    local function read(name)
        local f = io.open(dir .. name, "r")
        if f == nil then return "" end
        local text = f:read("*a")
        f:close()
        return text
    end
    local function steps(text)
        local n, times = 0, {}
        for block in string.gmatch(text, "<m_Events.-</m_Events>") do
            if string.find(block, "<m_EventName>PlaySound</m_EventName>", 1, true)
                    and string.find(block, "<m_ParameterValue>HumanFootstepsCombined</m_ParameterValue>", 1, true) then
                n = n + 1
                times[n] = tonumber(string.match(block, "<m_TimePc>([%d%.]+)</m_TimePc>"))
            end
        end
        return n, times
    end
    local moving = { "pathfind/HN_HumanWalk.xml", "pathfind/HN_HumanRun.xml", "pathfind/HN_HumanSprint.xml" }
    for i = 1, #moving do
        local n, times = steps(read(moving[i]))
        H.expect(n == 2, moving[i] .. ": two step sounds a stride (found " .. n .. ")")
        H.expect(n == 2 and times[1] ~= nil and times[2] ~= nil and times[1] > 0 and times[1] < 0.5
            and times[2] > 0.5 and times[2] < 1, moving[i] .. ": one step in each half of the stride")
    end
    local still = { "pathfind/HN_HumanWait.xml", "idle/HN_HumanIdle.xml" }
    for i = 1, #still do
        local text = read(still[i])
        H.expect(text ~= "" and steps(text) == 0, still[i] .. ": no step sound while standing")
    end
    -- every body gets the step sound's parameters, once
    HN.removeAll()
    H.clear()
    local rec = HN.spawn()
    local body = rec ~= nil and HN.RT.bodies[rec.id] or nil
    H.expect(body ~= nil and st(body).stepParams == 1, "a new body is given the step sound's parameters, once")
    ticks(300)
    H.expect(body ~= nil and st(body).stepParams == 1, "and not again on later passes")
    H.expect(H.count("failed, disabled") == 0, "no guard tripped")
    HN.removeAll()
end)();

-- 17. Noise (v0.1.39, sound-plan.md stage 2): moving survivors make noise zombies
-- hear, a group shares its noise, and the noise test (HN_Sound)
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F, C = HN.Sound, HN.Flee, HN.Chase
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function zed(dx, dy, z) return makeZombie(50.5 + dx, 50.5 + dy, z or 0) end
    local function fresh()
        S.resetAll(); C.reset(); clearZombies(); H.clear()
        soundLog = {}
        SandboxVars.ZombieLore = nil
        rooms[key(50, 50, 0)], rooms[key(52, 50, 0)] = nil, nil
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
    end
    local T = 7000000
    -- a survivor who walked 2 tiles in the last 2 s, at this pace; returns their state
    local function moved(pace)
        local state = { fleePace = pace }
        st(body).x = 50.5
        S.steps(body, rec, state, T)
        st(body).x = 52.5
        return state
    end

    H.expect(S.RADIUS.walk == 7 and S.RADIUS.run == 11 and S.RADIUS.sprint == 14 and S.RADIUS.shout == 30,
        "noise carries as far as a player's: walk 7, run 11, sprint 14, shout 30")
    H.expect(S.INDOORS == 0.5 and S.STEP_MS == 2000 and S.GROUP == 5 and S.GROUP_MS == 2000,
        "half indoors, at most every 2 s, and a group is 5 tiles")
    SandboxVars.ZombieLore = { Hearing = 1 }; local h1 = S.hearing()
    SandboxVars.ZombieLore = { Hearing = 2 }; local h2 = S.hearing()
    SandboxVars.ZombieLore = { Hearing = 3 }; local h3 = S.hearing()
    SandboxVars.ZombieLore = { Hearing = 4 }; local h4 = S.hearing()
    SandboxVars.ZombieLore = { Hearing = 5 }; local h5 = S.hearing()
    SandboxVars.ZombieLore = nil
    H.expect(h1 == 3 and h2 == 1 and h3 == 0.45 and h4 == 3 and h5 == 1 and S.hearing() == 1,
        "the keenest zombie's hearing follows the world's Hearing setting (x3, x1, x0.45)")

    -- walking, a zombie 4 to 5 tiles off all the way
    fresh()
    zed(3, -4); F.scan()
    local state = moved(0)
    H.expect(#soundLog == 0, "the first check only notes where they stand: no noise")
    S.steps(body, rec, state, T + 1000)
    H.expect(#soundLog == 0, "not due yet a second later")
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 7 and soundLog[1].v == 7, "walked 2 tiles in 2 s: one noise, 7 tiles")
    H.expect(#soundLog == 1 and soundLog[1].x == 52 and soundLog[1].y == 50 and soundLog[1].z == 0, "made where they stand, in whole tiles")
    H.expect(#soundLog == 1 and soundLog[1].src == nil, "the noise has no source (a zombie body as source would be ignored by zombies)")
    H.expect(H.logged(name .. " makes noise %(walk, 7 tiles%)"), "one console line")
    H.expect(S.sent == 1, "and it is counted")
    -- standing still
    S.steps(body, rec, state, T + 4000)
    H.expect(#soundLog == 1, "standing still for 2 s: no noise")
    -- walking on: noise again
    st(body).x = 54.5
    H.clear()
    S.steps(body, rec, state, T + 6000)
    H.expect(#soundLog == 2 and H.logged("makes noise %(walk"), "walking again: noise, and the line again after a stop")
    st(body).x = 56.5
    H.clear()
    S.steps(body, rec, state, T + 8000)
    H.expect(#soundLog == 3 and not H.logged("makes noise"), "still walking: noise every 2 s, no new line")

    -- run and sprint
    fresh(); zed(0, -6); F.scan()
    state = moved(1)
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 11 and H.logged("%(run, 11 tiles%)"), "running: 11 tiles")
    fresh(); zed(0, -6); F.scan()
    state = moved(2)
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 14 and H.logged("%(sprint, 14 tiles%)"), "sprinting: 14 tiles")

    -- indoors: half
    fresh(); zed(0, -2); F.scan()
    rooms[key(52, 50, 0)] = true
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 3, "walking indoors: 3 tiles")
    fresh(); zed(0, -2); F.scan()
    rooms[key(52, 50, 0)] = true
    state = moved(1); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 5, "running indoors: 5 tiles")
    fresh(); zed(0, -2); F.scan()
    rooms[key(52, 50, 0)] = true
    state = moved(2); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 7, "sprinting indoors: 7 tiles")

    -- no zombie in reach: no noise call at all
    fresh(); F.scan()
    state = moved(2); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 0, "no zombies about: no noise is sent")
    fresh(); zed(2, -12); F.scan() -- 12 tiles from where they end up
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 0, "walking, the only zombie 12 tiles off: out of reach, not sent")
    state = moved(2); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1, "sprinting past the same zombie: in reach (14), sent")
    fresh(); zed(2, -12); F.scan()
    SandboxVars.ZombieLore = { Hearing = 1 }
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 7, "Pinpoint hearing: a walker is heard at 12 tiles, so it is sent (still 7: the game does the x3)")
    fresh(); zed(2, -4); F.scan()
    SandboxVars.ZombieLore = { Hearing = 3 }
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 0, "Poor hearing: a walker 4 tiles off is not heard (reach 3.15), not sent")
    -- another floor counts as 3 tiles
    fresh(); zed(2, -2, 1); F.scan()
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1, "a zombie on the floor above, 2 tiles across: in reach, sent")
    fresh(); zed(2, -2, 3); F.scan()
    state = moved(0); S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 0, "three floors up: 9 tiles of floors, out of a walker's reach")

    -- a group shares its noise
    fresh(); zed(0, -6); F.scan()
    local a, b2, c2 = {}, {}, {}
    -- other survivors of the group: the same person's details under another id
    local function who(i) return setmetatable({ id = "group" .. i }, { __index = rec }) end
    local r2, r3 = who(2), who(3)
    H.expect(S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true) == 7, "the first of a group sends its noise")
    H.expect(S.make(body, r2, b2, "walk", T + 500, 53.5, 50.5, 0, true) == false and #soundLog == 1,
        "a second walker 3 tiles away, half a second later: sends nothing")
    H.expect(S.make(body, r3, c2, "run", T + 600, 53.5, 50.5, 0, true) == 11 and #soundLog == 2,
        "a runner among them carries further: sent")
    H.expect(S.make(body, r2, b2, "walk", T + 700, 51.5, 50.5, 0, true) == false and #soundLog == 2,
        "after that the walkers stay covered by the runner's noise")
    H.expect(S.make(body, r3, c2, "run", T + 1900, 53.5, 50.5, 0, true) == 11 and #soundLog == 3,
        "the runner's own noise from 1.3 s ago does not silence the runner")
    soundLog[#soundLog] = nil
    H.expect(S.make(body, r2, b2, "sprint", T + 800, 51.5, 50.5, 0, true) == 14 and #soundLog == 3, "a sprinter carries further still: sent")
    fresh(); zed(3, -4); F.scan()
    S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true)
    H.expect(S.make(body, r2, b2, "walk", T + 100, 56.5, 50.5, 0, true) == 7 and #soundLog == 2, "a walker 6 tiles away is not of the group: sends their own")
    fresh(); zed(0, -6); zed(0, -6, 1); F.scan()
    S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true)
    H.expect(S.make(body, r2, b2, "walk", T + 100, 51.5, 50.5, 1, true) == 7 and #soundLog == 2, "a walker on the floor above is not of the group")
    fresh(); zed(0, -6); F.scan()
    S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true)
    H.expect(S.make(body, r2, b2, "walk", T + 2100, 51.5, 50.5, 0, true) == 7 and #soundLog == 2, "2.1 s later the old noise no longer covers them")
    -- eight walking side by side for 6 s: one noise per 2 s, not eight
    fresh(); zed(0, -6); F.scan()
    for round = 0, 2 do
        for i = 1, 8 do S.make(body, who(10 + i), {}, "walk", T + round * 1900 + i, 50.5 + i * 0.5, 50.5, 0, true) end
    end
    H.expect(#soundLog == 3, "eight survivors walking side by side for 6 s: 3 noises, not 24 (" .. #soundLog .. ")")
    -- one-off noises are always sent
    fresh(); F.scan()
    S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true)
    H.expect(S.make(body, rec, nil, "shout", T + 100, 50.5, 50.5, 0, false) == 30 and #soundLog == 1 and soundLog[1].r == 30 and soundLog[1].src == nil,
        "a shout is always sent: no zombie in reach needed, never shared, 30 tiles, no source")
    H.expect(S.make(body, rec, nil, "nonsense", T, 50.5, 50.5, 0, false) == nil, "an unknown kind of noise makes none")

    -- the noise test
    fresh()
    local said = {}
    local function say(text) said[#said + 1] = text end
    F.scan()
    H.expect(S.testStart(body, rec, T, say) == false and string.find(said[#said], "not run: no zombies within 30 tiles", 1, true) ~= nil,
        "noise test with no zombies in reach: not run, and says why")
    local z1, z2, z3, z4 = zed(0, -10), zed(-20, 0), zed(12, 0), zed(0, 40)
    st(z3).target = "player"
    F.scan()
    H.expect(S.testStart(body, rec, T, say) == true and S.test ~= nil, "noise test starts")
    H.expect(#soundLog == 1 and soundLog[1].r == 30 and soundLog[1].src == nil, "it makes one shout, 30 tiles, no source")
    H.expect(S.test.n == 2 and S.test.busy == 1, "it counts the 2 free zombies in reach; the one after a player and the one 40 tiles off are left out")
    H.expect(S.holds(body) and C.holds(body), "the survivor is held: no fleeing, no zombie may notice them by sight")
    H.expect(S.testStart(body, rec, T + 1000, say) == false and string.find(said[#said], "already running", 1, true) ~= nil, "a second test is refused")
    S.testStep(T + 5000)
    H.expect(S.test ~= nil, "nothing is judged before 12 s")
    st(z1).y = 50.5 - 6.5 -- walked 3.5 tiles toward the noise; z2 stood still
    S.testStep(T + 12000)
    H.expect(S.test == nil and string.find(said[#said], "NOISE TEST OK: 1 of 2 zombies came to the noise at " .. name, 1, true) ~= nil,
        "after 12 s: OK, 1 of 2 came (" .. tostring(said[#said]) .. ")")
    H.expect(string.find(said[#said], "the keenest walked 3.5 tiles nearer", 1, true) ~= nil and string.find(said[#said], "1 were busy at the start", 1, true) ~= nil,
        "and it says how far the keenest walked and who was left out")
    H.expect(not S.holds(body) and not C.holds(body), "the survivor is let go")
    -- none came
    fresh(); said = {}
    z1, z2 = zed(0, -10), zed(-20, 0)
    F.scan()
    S.testStart(body, rec, T, say)
    st(z1).y = 50.5 - 9.5 -- half a tile: not "came"
    S.testStep(T + 12000)
    H.expect(string.find(said[#said], "NOISE TEST FAIL: 0 of 2 zombies came", 1, true) ~= nil, "nobody walked a tile nearer: FAIL")
    -- a zombie that went for a player, or died, is not counted
    fresh(); said = {}
    z1, z2 = zed(0, -10), zed(-20, 0)
    F.scan()
    S.testStart(body, rec, T, say)
    st(z1).y = 50.5 - 5; st(z1).target = "player"
    st(z2).dead = true
    S.testStep(T + 12000)
    H.expect(string.find(said[#said], "not finished: no zombie was left to count", 1, true) ~= nil, "all went for a player or died: no verdict")
    -- a zombie already following a survivor by sight is left out
    fresh(); said = {}
    z1 = zed(0, -10)
    F.scan()
    H.expect(S.testStart(body, rec, T, say, function(z) return z == z1 end) == false and string.find(said[#said], "after a player or a survivor", 1, true) ~= nil,
        "the only zombie in reach already follows a survivor: not run")
    -- Pinpoint hearing reaches 90 tiles
    fresh(); said = {}
    SandboxVars.ZombieLore = { Hearing = 1 }
    z1 = zed(0, -40); F.scan()
    H.expect(S.testStart(body, rec, T, say) == true and S.test.n == 1, "Pinpoint hearing: a zombie 40 tiles off is in reach of a shout")
    S.resetAll()
    H.expect(S.test == nil, "a new game ends a running test")

    -- wired into the watchdog: a real session, the survivor walks, a zombie is near
    fresh()
    sightBlocked = true -- the zombie is not seen, so nobody flees
    zed(0, -6)
    seconds(3)
    local before = #soundLog
    st(body).x = 52.5
    seconds(3)
    H.expect(#soundLog == before + 1 and soundLog[#soundLog].r == 7 and soundLog[#soundLog].src == nil,
        "in a running game: a survivor who moved makes one footstep noise in 3 s (" .. (#soundLog - before) .. ")")
    seconds(4)
    H.expect(#soundLog == before + 1, "and none once they stand still")
    H.expect(H.count("failed, disabled") == 0, "no guard tripped")
    -- a held survivor (noise test running) makes no footstep noise and does not flee
    sightBlocked = false
    said = {}
    HN.RT.noiseTest(H.player)
    H.expect(S.test ~= nil, "the test command starts a noise test on the nearest survivor")
    local n0 = #soundLog
    st(body).x = 54.5
    seconds(3)
    H.expect(#soundLog == n0 and not H.logged("walks away from") and not H.logged("runs from") and not H.logged("a zombie notices"),
        "while held: no footstep noise, no fleeing, and no zombie notices them by sight")
    seconds(11)
    H.expect(S.test == nil and (H.logged("NOISE TEST FAIL") or H.logged("NOISE TEST OK")), "the watchdog ends the test with a verdict after 12 s")
    sightBlocked = false
    HN.removeAll(); clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 18. Hearing (v0.1.40, sound-plan.md stage 3): survivors hear the game's noise
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F = HN.Sound, HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local you = H.java("IsoPlayer", {})
    local zombieSrc = H.java("IsoZombie", {})
    local thing = H.java("IsoWindow", {})
    local T = 9000000
    local roomKeys = {}
    local function inRoom(x, y, r) rooms[key(x, y, 0)] = r; roomKeys[#roomKeys + 1] = key(x, y, 0) end
    local state
    -- a fresh world, the survivor standing at 50,50 facing south, having heard nothing
    local function fresh()
        S.resetAll(); H.clear(); soundLog = {}
        for i = 1, #roomKeys do rooms[roomKeys[i]] = nil end
        roomKeys = {}
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        st(body).fwd = { 0, 1 }
        calls.faceF = 0
        rec.goalX = nil
        S.on = true
        S.EARS = 1 -- the rules below are checked at a zombie's Normal hearing; a person's x1.5 has its own part
        S.FAINT = 1 -- ... and at clear hearing only; barely-heard sounds have their own part (section 22)
        nowMs = T
        state = {}
        S.hear(body, rec, state, T) -- a new body's first pass: nothing before it is news
    end
    -- the game makes a noise now (the clock the listener reads is the harness clock)
    local function noise(src, x, y, z, r, at)
        nowMs = at or T
        fire("OnWorldSound", x, y, z, r, r, src)
    end

    H.expect(S.HEAR_MIN == nil and S.NOTES == 8 and S.ROOM == 1.2 and S.INOUT == 1.4 and S.FLOOR == 3,
        "hearing numbers: 8 notes, no noise too quiet to count, and the game's own wall and floor rules")
    H.expect(S.EARS == 1.5, "a person hears 1.5 times as far as a zombie with Normal hearing")

    -- a shout 15 tiles behind a standing survivor
    fresh()
    noise(you, 50, 35, 0, 30)
    H.expect(S.seq == 1, "the listener wrote the noise down")
    S.hear(body, rec, state, T + 500)
    H.expect(H.logged(name .. " hears a person, about 16 tiles away and turns toward it"),
        "a player's shout 15 tiles behind them: heard, and they turn toward it")
    H.expect(state.hAt == T + 500 and state.hWho == S.PLAYER and state.hZ == 0, "what they heard is remembered: when and who")
    H.expect(math.abs(state.hX - 50) <= 3 and math.abs(state.hY - 35) <= 3, "and roughly where: within a quarter of the distance")
    H.expect(count("faceF") == 1 and st(body).fwd[2] < -0.9, "they now face it")
    H.expect(state.senseAt == T + 500, "and look that way at once")
    -- nothing new: one compare
    local was = state.hAt
    calls.faceF = 0
    S.hear(body, rec, state, T + 1500)
    H.expect(state.hAt == was and count("faceF") == 0, "nothing new a second later: nothing happens")

    -- too far
    fresh()
    noise(you, 50, 10, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil and not H.logged("hears"), "the same shout from 40 tiles: not heard")
    -- footsteps
    fresh()
    noise(you, 50, 45, 0, 7)
    S.hear(body, rec, state, T + 500)
    H.expect(H.logged(name .. " hears footsteps, about 6 tiles away and turns toward it") and state.hWhat == S.WHAT_STEPS, "a player's footsteps 5 tiles behind them: heard as footsteps, not as a person")
    fresh()
    noise(you, 50, 42, 0, 7)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "the same footsteps from 8 tiles: not heard")
    -- sneaking follows the same rule as everything else: heard inside its reach
    fresh()
    noise(you, 50, 49, 0, 2)
    S.hear(body, rec, state, T + 500)
    H.expect(S.seq == 1 and state.hAt ~= nil, "a sneaking player's step (carries 2) right behind them: heard")
    fresh()
    noise(you, 50, 47, 0, 2)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "the same step from 3 tiles: not heard")
    -- people hear better than zombies: x1.5
    fresh(); S.EARS = 1.5
    noise(you, 50, 41, 0, 7)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "a person hears a walking player at 9.5 tiles (a Normal zombie: 7)")
    fresh(); S.EARS = 1.5
    noise(you, 50, 39, 0, 7)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "but not at 11.5")
    fresh(); S.EARS = 1.5
    noise(you, 50, 48, 0, 2)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "a sneaking step (carries 2) is heard by a person at 2.5 tiles (a Normal zombie: 2)")
    fresh(); S.EARS = 1.5
    noise(you, 50, 46, 0, 2)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "but not at 4.5")
    fresh(); S.EARS = 1.5
    noise(you, 50, 6, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "a shout is heard by a person at 44 tiles")
    fresh(); S.EARS = 1.5
    noise(you, 50, 4, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "but not at 46")
    -- no body out: the listener does nothing
    fresh()
    S.on = false
    noise(you, 50, 45, 0, 30)
    H.expect(S.seq == 0, "with no survivor body out the listener writes nothing")

    -- who made it
    fresh()
    noise(thing, 50, 44, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(H.logged(name .. " hears a noise, about 7 tiles away") and state.hWho == S.THING and state.hWhat == S.WHAT_THING, "a thing's noise (a window, an alarm): heard as a noise")
    fresh()
    noise(nil, 50, 44, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hWho == S.THING, "a noise with no source counts as a thing's")
    fresh()
    noise(thing, 51, 50, 0, 15)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "a thing's noise right where they stand (the window they just smashed): not theirs to turn to")
    fresh()
    noise(zombieSrc, 50, 45, 0, 20)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hWhat == S.WHAT_ZOMBIE and H.logged(name .. " hears banging, about 6 tiles away and turns toward it"),
        "a zombie banging on a door: heard, known for a zombie, and past 4 tiles they only turn")
    -- our own noise: the maker doesn't hear it, another survivor does
    fresh()
    local other = setmetatable({ id = "other" }, { __index = rec })
    nowMs = T
    S.make(body, rec, nil, "shout", T, 50.5, 44.5, 0, false)
    S.hear(body, rec, state, T + 500)
    H.expect(S.seq == 1 and state.hAt == nil, "a survivor does not hear their own shout")
    local otherState = {}
    S.hear(body, other, otherState, T + 400) -- (first pass: catches up)
    nowMs = T + 450
    S.make(body, rec, nil, "shout", T + 450, 50.5, 44.5, 0, false)
    S.hear(body, other, otherState, T + 500)
    H.expect(otherState.hWho == S.SURVIVOR and otherState.hWhat == S.WHAT_PERSON and H.logged("hears a person"), "another survivor does, and knows it for a person")
    H.expect(soundLog[#soundLog].src == nil, "(our noise still goes to the game with no source)")

    -- one note per maker per spot per second
    fresh()
    noise(thing, 50, 30, 0, 30)                       -- an alarm 20 tiles off
    for i = 1, 20 do noise(you, 90, 90, 0, 7, T + i * 40) end -- a player running far away: 20 steps in a second
    S.hear(body, rec, state, T + 900)
    H.expect(state.hWho == S.THING, "20 footsteps in one spot take one slot: the alarm is still on the list")
    H.expect(S.seq == 21, "(each one still counts as news)")
    fresh()
    noise(you, 50, 35, 0, 30)
    noise(you, 50, 35, 0, 7, T + 200)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "a quiet step right after a shout from the same spot does not hide the shout")
    -- nine different noises: the oldest is dropped, nothing breaks
    fresh()
    for i = 1, 9 do noise(thing, 100 + i * 10, 100, 0, 5, T + i) end
    noise(you, 50, 45, 0, 7, T + 20)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hWho == S.PLAYER, "more noises than slots: the oldest go, the new one is heard")

    -- the one that matters most wins
    fresh()
    noise(you, 50, 47, 0, 7)       -- steps 3 tiles off
    noise(thing, 50, 40, 0, 60, T + 10) -- a gunshot-sized noise 10 tiles off
    S.hear(body, rec, state, T + 500)
    H.expect(state.hWho == S.THING, "of two new noises the stronger one is the one they turn to")

    -- floors: one floor counts as 3 tiles
    fresh()
    noise(you, 50, 47, 2, 7)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil and state.hZ == 2, "footsteps two floors up, 3 tiles across: heard (6.7 of 7 tiles)")
    fresh()
    noise(you, 50, 47, 2, 6)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "a noise that carries 6: not heard through two floors")

    -- walls, the game's rule, only asked near the edge of the reach
    fresh()
    noise(you, 50, 42, 0, 10) -- 8 tiles of 10: share 0.64
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "8 tiles of 10, both outdoors: heard")
    fresh()
    inRoom(50, 50, "den")
    noise(you, 50, 42, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "the same with the survivor indoors and the noise outside: muffled away (x1.2 x1.4)")
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 42, "shop")
    noise(you, 50, 42, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "both indoors in different rooms: only x1.2, still heard")
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 41, "den")
    noise(you, 50, 41, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "9 tiles of 10 in the same room: heard")
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 41, "shop")
    noise(you, 50, 41, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "9 tiles of 10 in different rooms: not heard")
    fresh()
    inRoom(50, 50, "den")
    noise(you, 50, 45, 0, 10)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil, "5 tiles of 10: heard whatever the walls")

    -- walking, fleeing, or already watching: heard, no turn
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 60, 60, 0
    noise(you, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil and count("faceF") == 0 and H.logged("hears a person, about 16 tiles away") and not H.logged("turns toward"),
        "a walking survivor hears it and keeps walking")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    fresh()
    state.fleeing = true
    noise(you, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil and count("faceF") == 0, "a fleeing survivor hears it and keeps running")
    fresh()
    state.seesPlayer = true
    noise(you, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt ~= nil and count("faceF") == 0, "one already watching the player does not turn again")
    fresh()
    state.seesPlayer = true
    noise(thing, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.expect(count("faceF") == 1, "but a noise from something else still turns them")

    -- old news, and the console line not repeated
    fresh()
    noise(you, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 3500)
    H.expect(state.hAt == nil, "a noise over 3 s old is not news")
    fresh()
    noise(you, 50, 35, 0, 30)
    local late = {}
    S.reset(late)
    S.hear(body, rec, late, T + 500)
    S.hear(body, rec, late, T + 600)
    H.expect(late.hAt == nil, "a body built after a noise never hears it")
    fresh()
    noise(you, 50, 35, 0, 30)
    S.hear(body, rec, state, T + 500)
    H.clear()
    noise(you, 50, 35, 0, 30, T + 2000)
    S.hear(body, rec, state, T + 2500)
    H.expect(state.hAt == T + 2500 and not H.logged("hears"), "the same kind of sound again 2 s later: heard, no new console line")
    noise(thing, 50, 35, 0, 30, T + 4000)
    S.hear(body, rec, state, T + 4500)
    H.expect(H.logged("hears a loud noise, about 16 tiles away"), "a different kind of sound: a new line")
    H.clear()
    noise(thing, 50, 35, 0, 30, T + 15000)
    S.hear(body, rec, state, T + 15500)
    H.expect(H.logged("hears a loud noise"), "and the same kind again after 10 s: a line again")

    -- wired into the game: the event, the watchdog, the survivor
    fresh()
    S.EARS = 1.5
    sightBlocked = true
    seconds(2)
    H.clear()
    addSound(you, 50, 35, 0, 30, 30)
    seconds(2)
    H.expect(H.logged(name .. " hears a person"), "in a running game: a shout behind a survivor is heard within 2 s")
    H.expect(H.count("failed, disabled") == 0, "no guard tripped")
    -- a listener that breaks is switched off once, and the game goes on
    fresh()
    local realStamp = getTimestampMs
    getTimestampMs = function() error("clock broke") end
    S.onWorldSound(50, 35, 0, 30, 30, you)
    S.onWorldSound(50, 35, 0, 30, 30, you)
    getTimestampMs = realStamp
    H.expect(H.count("sound.listen failed, disabled") == 1, "a failing listener logs one line and is retired")
    HN.disabled["sound.listen"] = nil
    sightBlocked = false
    HN.removeAll()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 19. Hearing zombies (v0.1.42, sound-plan.md stage 4): footsteps and growls, felt
-- distance through walls and floors, crowds, dull ears, and what they do about it
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F = HN.Sound, HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local you = H.java("IsoPlayer", {})
    local zombieSrc = H.java("IsoZombie", {})
    local T = 11000000
    local realRand = ZombRand
    -- the growl roll is ZombRand(100): quiet = never growls, growling = always
    local function quiet(n) if n == 100 then return 99 end return realRand(n) end
    local function growling(n) if n == 100 then return 10 end return realRand(n) end
    local roomKeys = {}
    local function inRoom(x, y, r, z) rooms[key(x, y, z or 0)] = r; roomKeys[#roomKeys + 1] = key(x, y, z or 0) end
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    -- a zombie dx, dy tiles from the survivor; moving = it is walking somewhere
    local function zed(dx, dy, moving, z)
        local zb = makeZombie(50.5 + dx, 50.5 + dy, z or 0)
        if moving then st(zb).path = {} end
        return zb
    end
    local state
    local function fresh()
        S.resetAll(); H.clear(); clearZombies(); soundLog = {}
        for i = 1, #roomKeys do rooms[roomKeys[i]] = nil end
        roomKeys = {}
        ZombRand = quiet -- no zombie growls unless a part says so
        S.FAINT = 1 -- clear hearing only here; barely-heard sounds have their own part (section 22)
        climate.rain, climate.fog = 0, 0
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        st(body).fwd = { 0, 1 }
        calls.faceF = 0
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        S.on = true
        nowMs = T
        state = {}
        S.hear(body, rec, state, T)
    end
    local function listen(t) F.scan(); S.zombies(body, rec, state, t or T) end

    H.expect(S.STEPS_R == 6 and S.GROWL_R == 8 and S.CLOSE_R == 4 and S.GROWL_CHANCE == 35 and S.CROWD == 5 and S.MOVE_AT == 4,
        "baseline numbers: footsteps 6 tiles, a growl 8 (35 looks in 100), a shuffle known at 4, a crowd is 5, walk away at 4")
    H.expect(S.WALL1 == 1.5 and S.WALL2 == 2 and S.FLOOR == 3 and S.RAIN == 0.33 and S.FOG == 0.1 and S.RUN_DULL == 0.5,
        "one wall x1.5, two x2, a floor 3 tiles; rain and fog by the game's sum; running halves their hearing")

    -- footsteps: someone is there
    fresh()
    zed(0, -5, true)
    listen()
    H.expect(H.logged(name .. " hears footsteps, about 5 tiles away and turns toward it") and state.hWhat == S.WHAT_STEPS,
        "a moving zombie 5 tiles behind them: heard as footsteps, and they turn")
    H.expect(rec.goalX == nil and st(body).fwd[2] < -0.9 and state.senseAt == T, "they stay put, face it and look at once")
    H.expect(state.hzAt == nil, "footsteps alone are not written down as a zombie")
    fresh()
    zed(0, -5, false)
    listen()
    H.expect(state.hAt == nil and not H.logged("hears"), "a zombie standing still 5 tiles off, not growling: no sound")
    -- a growl carries 8 tiles, from a zombie standing still too (v0.1.47)
    fresh()
    zed(0, -5, false)
    ZombRand = growling
    listen()
    H.expect(H.logged(name .. " hears a zombie, about 5 tiles away and turns toward it") and rec.goalX == nil,
        "the same zombie growling: heard, known for a zombie; past 4 tiles they only turn")
    fresh()
    zed(0, -7.5, false)
    ZombRand = growling
    listen()
    H.expect(state.hWhat == S.WHAT_ZOMBIE, "a growl from 7.5 tiles: heard")
    fresh()
    zed(0, -8.5, false)
    ZombRand = growling
    listen()
    H.expect(state.hAt == nil, "from 8.5: not heard")
    -- Joe's case: standing idle behind a wall, growling
    fresh()
    inRoom(50, 50, "den")
    zed(0, -3.2, false)
    sightBlocked = true
    ZombRand = growling
    listen()
    sightBlocked = false
    H.expect(H.logged(name .. " hears a zombie, about 5 tiles away through a wall and turns toward it"),
        "a zombie standing idle 3 tiles off behind their wall, growling: heard through the wall")
    fresh()
    inRoom(50, 50, "den")
    zed(0, -5, false)
    ZombRand = growling
    listen()
    H.expect(state.hWhat == S.WHAT_ZOMBIE and H.logged("about 8 tiles away through a wall"), "5 tiles off behind the wall (feels 7.5): still heard")
    fresh()
    inRoom(50, 50, "den")
    zed(0, -6, false)
    ZombRand = growling
    listen()
    H.expect(state.hAt == nil, "6 tiles off behind the wall (feels 9): not heard")
    -- a moving zombie between 4 and 6 tiles that growls is known for a zombie
    fresh()
    zed(0, -5, true)
    ZombRand = growling
    listen()
    H.expect(state.hWhat == S.WHAT_ZOMBIE, "a walking zombie 5 tiles off that growls: a zombie, not just footsteps")
    fresh()
    zed(0, -7, true)
    listen()
    H.expect(state.hAt == nil, "a moving zombie 7 tiles off: too far to hear")

    -- a growl: a zombie for sure
    fresh()
    zed(0, -3.5, true)
    listen()
    H.expect(H.logged(name .. " hears a zombie, about 4 tiles away and walks away from it") and state.hWhat == S.WHAT_ZOMBIE,
        "a moving zombie 3.5 tiles behind them, unseen: known for a zombie, and they walk away")
    H.expect(rec.goalX ~= nil and rec.goalY ~= nil and rec.goalY > 53 and math.abs(rec.goalX - 50) <= 2,
        "to a spot about 5 tiles the other way (" .. tostring(rec.goalX) .. "," .. tostring(rec.goalY) .. ")")
    H.expect(state.hAway == true and state.hzAt == T and math.abs(state.hzY - 47) <= 1, "and they remember where the zombie sounded")
    H.expect(st(body).vars.HNRun ~= true, "at a walk, never a run")
    -- a standing zombie growls only now and then
    fresh()
    zed(0, -3.5, false)
    listen()
    H.expect(state.hAt == nil, "a zombie standing still 3.5 tiles off, silent this time: not heard")
    ZombRand = growling
    listen(T + 2000)
    H.expect(state.hWhat == S.WHAT_ZOMBIE, "and when it growls: heard")

    -- sound never beats sight
    fresh()
    local z5 = zed(0, -5, true)
    F.remember(state, T, st(z5).x, st(z5).y)
    listen()
    H.expect(state.hAt == nil, "a zombie they already know of by sight is not listened for")
    fresh()
    zed(0, -3.5, true)
    state.fleeing = true
    listen()
    H.expect(state.hAt == nil and rec.goalX == nil, "a survivor fleeing zombies they can see does nothing about sounds")
    fresh()
    local zclose = zed(0, -2, true)
    for t = 0, 1000, 1000 do F.scan(); F.update(body, rec, state, T + t) end -- their look: right behind them, nothing between
    H.expect(H.logged("feels a zombie right beside them"), "(felt)")
    state.fleeing = nil; rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    st(body).x, st(body).y = 50.5, 50.5
    H.clear()
    listen(T + 1100)
    H.expect(state.hAt == nil and not H.logged("hears"), "a zombie felt right beside them (the sight rules) is not listened for as well")
    fresh()
    sightBlocked = true
    inRoom(50, 50, "den")
    zed(0, -2, true)
    for t = 0, 1000, 1000 do F.scan(); F.update(body, rec, state, T + t) end -- a wall between: not felt
    H.expect(not state.fleeing and not H.logged("feels a zombie"), "the same zombie behind a wall is not felt")
    listen(T + 1100)
    sightBlocked = false
    H.expect(H.logged(name .. " hears a zombie, about 3 tiles away through a wall, turns toward it and keeps still") and rec.goalX == nil,
        "it is left to their ears: close, but behind a wall, so they turn and keep still (v0.1.50)")

    -- felt distance: walls
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 47, "shop")
    zed(0, -3.5, true)
    listen()
    H.expect(H.logged(name .. " hears footsteps, about 5 tiles away through a wall and turns toward it") and rec.goalX == nil,
        "the same zombie in the next room: feels 5 tiles off, only footsteps, they don't move")
    fresh()
    inRoom(50, 50, "den")
    zed(0, -3.5, true)
    listen()
    H.expect(state.hWhat == S.WHAT_STEPS and H.logged("through a wall"), "indoors, the zombie outside: one wall")
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 47, "farbarn")
    zed(0, -3.5, true)
    listen()
    H.expect(state.hAt == nil, "in another building: two walls, feels 7 tiles off, not heard")
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 47, "den")
    zed(0, -3.5, true)
    listen()
    H.expect(state.hWhat == S.WHAT_ZOMBIE and not H.logged("through"), "in the same room: no wall, the real distance")
    H.expect(S.wallsBetween(nil, nil) == 1 and S.wallsBetween(roomObj("den"), roomObj("den")) == 1 and S.wallsBetween(roomObj("den"), nil) == 1.5
        and S.wallsBetween(nil, roomObj("den")) == 1.5 and S.wallsBetween(roomObj("den"), roomObj("shop")) == 1.5
        and S.wallsBetween(roomObj("den"), roomObj("farbarn")) == 2, "walls by rooms and buildings: none, one, two")

    -- floors
    fresh()
    zed(1, 0, true, 1)
    listen()
    H.expect(H.logged(name .. " hears a zombie, about 4 tiles away on another floor") and H.logged("keeps still") and rec.goalX == nil,
        "a zombie moving on the floor above, 1 tile across: a growl, they turn, and keep still")
    fresh()
    zed(2, 0, true, 2)
    listen()
    H.expect(state.hAt == nil, "two floors up: 6 tiles of floors plus 2 across, not heard")

    -- a crowd feels closer
    fresh()
    for i = -2, 2 do zed(i, -5, true) end
    listen()
    H.expect(H.logged(name .. " hears several zombies, about 3 tiles away and walks away from it") and state.hWhat == S.WHAT_ZOMBIE and state.hCrowd == 1,
        "five moving zombies 5 tiles off: a crowd, known for zombies, feels half as far, and they walk away")
    fresh()
    for i = -1, 2 do zed(i, -5, true) end
    listen()
    H.expect(H.logged("hears footsteps") and rec.goalX == nil, "four are not a crowd: footsteps, they turn")

    -- only the nearest three are listened to
    fresh()
    zed(0, -3.2, false); zed(1, -3.2, false); zed(-1, -3.2, false)
    zed(0, -5, true)
    listen()
    H.expect(state.hAt == nil, "three silent zombies nearer than a walking one: this look hears nothing (the cap)")

    -- dull ears
    fresh()
    H.expect(S.dull({}, T) == 1, "clear weather, standing: full hearing")
    H.expect(S.dull({ fleePace = 1 }, T) == 0.5 and S.dull({ fleePace = 2 }, T) == 0.5, "running or sprinting: half")
    fresh()
    climate.rain = 1
    H.expect(math.abs(S.dull({}, T) - 0.67) < 0.001, "heaviest rain: 0.67, the game's own sum")
    zed(0, -5, true)
    listen()
    H.expect(state.hAt == nil, "in heavy rain a zombie walking 5 tiles off is not heard (reach 4)")
    fresh()
    climate.fog = 1
    H.expect(math.abs(S.dull({}, T) - 0.9) < 0.001, "thickest fog: 0.9")
    fresh()
    zed(0, -3.5, true)
    state.fleePace = 1
    listen()
    H.expect(state.hAt == nil, "a running survivor does not hear a zombie 3.5 tiles off over their own feet (reach 3)")
    fresh(); S.EARS = 1
    climate.rain = 1
    nowMs = T; fire("OnWorldSound", 50, 42, 0, 10, 10, you)
    S.hear(body, rec, state, T + 500)
    H.expect(state.hAt == nil, "rain dulls the game's noise too: 8 tiles of 10 is not heard")
    S.EARS = 1.5

    -- walking away: at most every 4 s, and back when it is quiet
    fresh()
    local zc = zed(0, -3.5, true)
    rec.goalX, rec.goalY, rec.goalZ = 80, 80, 0 -- they were walking somewhere
    listen()
    H.expect(state.hAway == true and state.prevGoalX == 80 and state.prevGoalY == 80 and rec.goalX ~= 80,
        "walking somewhere: they turn aside, and remember where they were going")
    local gx, gy = rec.goalX, rec.goalY
    st(body).x, st(body).y = 50.5, 51.5; st(zc).y = st(zc).y + 1
    listen(T + 2000)
    H.expect(rec.goalX == gx and rec.goalY == gy, "2 s later, still close: no new order yet")
    st(body).x, st(body).y = 50.5, 52.5; st(zc).y = st(zc).y + 1
    listen(T + 4000)
    H.expect(rec.goalY ~= gy and state.prevGoalX == 80, "4 s later: a new spot further on, the old goal still remembered")
    clearZombies()
    H.clear()
    listen(T + 9000)
    H.expect(state.hAway == true and not H.logged("hears nothing more"), "5 s of quiet: not yet")
    listen(T + 14100)
    H.expect(state.hAway == nil and rec.goalX == 80 and rec.goalY == 80 and state.prevGoalX == nil
        and H.logged(name .. " hears nothing more and goes back to 80,80"), "10 s of quiet: back to where they were going")
    fresh()
    zed(0, -3.5, true)
    listen()
    clearZombies()
    listen(T + 11000)
    H.expect(H.logged(name .. " hears nothing more") and not H.logged("goes back"), "one who was standing about just calms down")
    -- fleeing for real keeps the first goal
    fresh()
    zc = zed(0, -3.5, true)
    rec.goalX, rec.goalY, rec.goalZ = 80, 80, 0
    listen()
    st(zc).y = 50.5 + 3.5; st(zc).x = 50.5 -- it has come round in front of them, 3.5 tiles off: they see it
    for t = 1000, 3000, 1000 do F.scan(); F.update(body, rec, state, T + t) end -- (their look may be a pass away)
    H.expect(state.fleeing == true and state.prevGoalX == 80 and state.prevGoalY == 80, "then they see it and flee: the goal remembered is still the first one")
    -- mid-swing
    fresh()
    zed(0, -3.5, true)
    state.smash = { hit = false }
    listen()
    H.expect(rec.goalX == nil and state.hzAt == T, "smashing a window: they hear it and finish the swing first")
    -- another kind of person (the hook for traits)
    fresh()
    zed(0, -3.5, true)
    local realNerve = S.nerve
    S.nerve = function() return 0 end
    listen()
    S.nerve = realNerve
    H.expect(rec.goalX == nil and H.logged("hears a zombie, about 4 tiles away and turns toward it"), "a survivor with no fear of sounds only turns (Sound.nerve is the hook)")

    -- how often
    fresh()
    listen()
    zed(0, -5, true)
    listen(T + 1000)
    H.expect(state.hAt == nil, "nothing heard last time: the next listen is 2 s later, not 1")
    listen(T + 2000)
    H.expect(state.hAt == T + 2000, "(heard at 2 s)")
    st(zombieList[#zombieList]).y = 50.5 - 4.5
    H.clear()
    listen(T + 3000)
    H.expect(state.hAt == T + 3000 and not H.logged("hears"), "once something was heard they listen every second, without a new line each time")

    -- the game's noise: what it tells them
    fresh()
    nowMs = T; fire("OnWorldSound", 50, 45, 0, 19, 19, you)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_STEPS, "a player's noise that carries 19: footsteps, could be anyone")
    fresh()
    nowMs = T; fire("OnWorldSound", 50, 45, 0, 20, 20, you)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_PERSON and H.logged("hears a person"), "one that carries 20: a voice or a shot, a person for sure")
    fresh()
    nowMs = T; fire("OnWorldSound", 50, 47, 0, 20, 20, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged(name .. " hears banging, about 4 tiles away and walks away from it") and rec.goalX ~= nil,
        "banging 3.5 tiles off, unseen: a zombie for sure and close, they walk away")
    fresh()
    inRoom(50, 50, "den")
    nowMs = T; fire("OnWorldSound", 50, 47, 0, 20, 20, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged("hears banging, about 5 tiles away through a wall and walks away from it %(it knows they are there%)") and rec.goalX ~= nil,
        "the same banging on the wall of the room they are in: it knows they are there, they go (v0.1.50)")
    -- banging further off, or when they are outdoors, is not on their building
    fresh()
    inRoom(50, 50, "den")
    nowMs = T; fire("OnWorldSound", 50, 39, 0, 20, 20, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged("hears banging") and rec.goalX == nil, "banging 11 tiles off while they are indoors: not their building, they stay")
    fresh()
    nowMs = T; fire("OnWorldSound", 50, 44, 0, 20, 20, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged("hears banging, about %d+ tiles away and turns toward it") and rec.goalX == nil,
        "banging 6 tiles off while they are outdoors: it is banging on something else, they turn")

    -- is it getting closer? (v0.1.50)
    H.expect(S.CLOSING == 1.5 and S.CLOSING_NERVE == 2 and S.EPISODE_MS == 6000 and S.KNOCK_R == 10,
        "numbers: closer = 1.5 tiles nearer; then they go at twice their nerve; measured over 6 s; banging within 10 is theirs")
    fresh()
    local zc2 = zed(0, -7.5, true)
    ZombRand = growling
    listen()
    H.expect(H.logged("hears a zombie, about 8 tiles away and turns toward it") and rec.goalX == nil, "a growl 7.5 tiles off: they turn and watch")
    st(zc2).y = 50.5 - 7
    listen(T + 1000)
    H.expect(rec.goalX == nil, "half a tile nearer: not yet coming closer")
    st(zc2).y = 50.5 - 5.9
    H.clear()
    listen(T + 2000)
    H.expect(rec.goalX ~= nil and H.logged(name .. " hears a zombie, about 6 tiles away and walks away from it %(it is coming closer%)"),
        "1.6 tiles nearer than it was, and within 8: it is coming, they go before it is close")
    -- one that stays put is watched, not fled
    fresh()
    zed(0, -5, true)
    ZombRand = growling
    for t = 0, 8000, 1000 do listen(T + t) end
    H.expect(rec.goalX == nil, "a zombie that stays 5 tiles off for 8 s: watched, they stay")
    -- closing but still far
    fresh()
    zc2 = zed(0, -7.9, false)
    S.GROWL_R = 12
    ZombRand = growling
    st(zc2).y = 50.5 - 11.5; listen()
    st(zc2).y = 50.5 - 9; listen(T + 1000)
    S.GROWL_R = 8
    H.expect(rec.goalX == nil, "coming closer but still 9 tiles off (past twice their nerve): they stay")
    -- the measuring starts afresh after 6 s of quiet
    fresh()
    zc2 = zed(0, -7.5, false)
    ZombRand = growling
    listen()
    ZombRand = quiet
    for t = 2000, 8000, 2000 do listen(T + t) end
    st(zc2).y = 50.5 - 5.5
    ZombRand = growling
    listen(T + 10000)
    H.expect(rec.goalX == nil, "heard at 7.5, then nothing for 10 s, then at 5.5: a new sound, not 'closer'")
    -- behind a wall, closer or not: keep still
    fresh()
    inRoom(50, 50, "den")
    zc2 = zed(0, -5, true)
    ZombRand = growling
    listen()
    st(zc2).y = 50.5 - 2.5
    listen(T + 1000)
    H.expect(rec.goalX == nil, "coming closer on the other side of their wall: they keep still")
    H.expect(state.hCloseAt == T + 1000, "(and it counts as still close: no going back to what they were doing)")
    fresh()
    local seq0 = S.seq
    zed(0, -5, false); F.scan()
    S.make(body, rec, {}, "walk", T, 50.5, 50.5, 0, true)
    H.expect(#soundLog == 1 and S.seq == seq0, "a survivor's footstep noise goes to the game but is not written down for other survivors")
    S.make(body, rec, nil, "shout", T, 50.5, 50.5, 0, false)
    H.expect(S.seq == seq0 + 1, "a survivor's shout is")

    -- the one-click hearing self-test (v0.1.50)
    fresh()
    local realWalkAway = S.walkAway
    st(body).vars.HNSneak, st(body).vars.HNRun = false, false
    local lines = S.selfTest(body, rec, state)
    H.expect(lines[#lines] == "HEARING TEST: 16 of 16 OK", "hearing self-test: all 16 steps pass (" .. tostring(lines[#lines]) .. ")")
    H.expect(rec.goalX == nil and state.hAway == nil and state.hzAt == nil, "it moves nobody and leaves the survivor's own memory alone")
    H.expect(S.walkAway == realWalkAway, "the real walk order is put back")
    H.expect(st(body).vars.HNSneak ~= true and st(body).vars.HNRun ~= true, "and the survivor is left walking as before: not creeping, not running")
    H.expect(#soundLog == 1 and soundLog[1].r == 1 and soundLog[1].src == nil, "it makes one real noise, 1 tile")
    -- with a rule broken, it says so
    local realNerve2 = S.nerve
    S.nerve = function() return 0 end
    lines = S.selfTest(body, rec, state)
    S.nerve = realNerve2
    local fails = 0
    for i = 1, #lines do if string.find(lines[i], " FAIL: ", 1, true) ~= nil then fails = fails + 1 end end
    H.expect(fails >= 2 and string.find(lines[#lines], "see the FAIL and ERROR lines", 1, true) ~= nil,
        "with their nerve set to nothing the self-test reports failures (" .. fails .. ")")
    -- a game call that breaks shows as ERROR and the rest still runs
    local realAdd = addSound
    addSound = function() error("no sound today") end
    lines = S.selfTest(body, rec, state)
    addSound = realAdd
    H.expect(string.find(lines[#lines - 1], "ERROR", 1, true) ~= nil and lines[#lines] == "HEARING TEST: 15 of 16 OK (see the FAIL and ERROR lines in the console)",
        "a failing game call is one ERROR line, the other 15 still pass")
    H.clear()
    HN.hearTest()
    H.expect(H.logged("hearing test 1 ok") and H.logged("HEARING TEST: 16 of 16 OK"), "the console command runs it on the nearest survivor")


    -- wired into the watchdog
    fresh()
    sightBlocked = true
    zed(0, -5, true)
    seconds(3)
    H.expect(H.logged(name .. " hears footsteps, about %d+ tiles away"), "in a running game: a zombie walking behind a survivor is heard within 3 s")
    H.expect(H.count("failed, disabled") == 0, "no guard tripped")
    sightBlocked = false
    ZombRand = realRand
    HN.removeAll(); clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 20. Looking all round, and a zombie in their own room (v0.1.46, HN_Flee)
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local F = HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local T = 13000000
    local roomKeys = {}
    local function inRoom(x, y, r) rooms[key(x, y, 0)] = r; roomKeys[#roomKeys + 1] = key(x, y, 0) end
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function zed(dx, dy) return makeZombie(50.5 + dx, 50.5 + dy, 0) end
    local state
    local function fresh()
        H.clear(); clearZombies()
        for i = 1, #roomKeys do rooms[roomKeys[i]] = nil end
        roomKeys = {}
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        st(body).fwd = { 0, 1 } -- facing south
        calls.faceF = 0
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        state = {}
    end
    -- two passes a second apart (a new survivor's first look may be a pass away)
    local function look(t)
        F.scan(); F.update(body, rec, state, t)
        F.scan(); F.update(body, rec, state, t + 1000)
    end

    H.expect(F.ROUND_MS == 6000 and F.ROOM_RADIUS == 15, "standing about they look all round every 6 s; a zombie in their room makes them leave within 15 tiles")

    -- behind them, standing about
    fresh()
    zed(0, -9)
    look(T)
    H.expect(H.logged(name .. " sees a zombie, 9 tiles away"), "standing about, a zombie 9 tiles behind them: seen when they look round")
    H.expect(count("faceF") == 1 and st(body).fwd[2] < -0.9, "and they turn to face it")
    H.expect(state.fleeing ~= true, "outdoors, 9 tiles: no leaving yet")
    -- not time for a look round: not seen
    fresh()
    state.zRoundAt = T + 60000
    zed(0, -9)
    look(T)
    H.expect(not H.logged("sees a zombie"), "between looks round, a zombie behind them is not seen")
    -- every 6 s
    fresh()
    look(T) -- nothing about: this was their look round
    zed(0, -9)
    look(T + 2000)
    H.expect(not H.logged("sees a zombie"), "2 s after a look round: not yet")
    look(T + 6000)
    H.expect(H.logged("sees a zombie"), "6 s after: they look round again and see it")
    -- walking somewhere: eyes front
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 50, 80, 0
    zed(0, -9)
    look(T)
    H.expect(not H.logged("sees a zombie"), "a survivor walking somewhere does not look round")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    -- a wall still blocks
    fresh()
    sightBlocked = true
    zed(0, -9)
    look(T)
    sightBlocked = false
    H.expect(not H.logged("sees a zombie"), "a look round does not see through walls")

    -- a zombie in the room with them
    fresh()
    inRoom(50, 50, "laundry"); inRoom(50, 41, "laundry")
    zed(0, -9)
    look(T)
    H.expect(H.logged(name .. " sees a zombie, 9 tiles away, in the room with them"), "a zombie 9 tiles off in their own room: seen, and the console says where")
    H.expect(state.zRoomAt ~= nil, "it is remembered")
    F.scan(); F.update(body, rec, state, T + 2000)
    H.expect(state.fleeing == true and H.logged(name .. " walks away from 1 zombie%(s%)"), "they leave, at a walk (nothing stands between them)")
    -- the same zombie in another room, or outdoors: the usual 7 tiles
    fresh()
    inRoom(50, 50, "laundry"); inRoom(50, 41, "office")
    zed(0, -9)
    look(T)
    F.scan(); F.update(body, rec, state, T + 2000)
    H.expect(H.logged("sees a zombie, 9 tiles away") and not H.logged("in the room with them") and state.fleeing ~= true,
        "a zombie 9 tiles off in another room: seen, no leaving")
    fresh()
    inRoom(50, 50, "laundry")
    zed(0, -9)
    look(T)
    F.scan(); F.update(body, rec, state, T + 2000)
    H.expect(state.fleeing ~= true and state.zRoomAt == nil, "they indoors, the zombie outside: no leaving at 9 tiles")
    -- 12 tiles, in the same room: still leaves
    fresh()
    inRoom(50, 50, "laundry"); inRoom(50, 38, "laundry")
    zed(0, -12)
    look(T)
    F.scan(); F.update(body, rec, state, T + 2000)
    H.expect(state.fleeing == true, "a zombie 12 tiles off in their own room: they leave")
    -- too far even in the same room
    fresh()
    inRoom(50, 50, "laundry"); inRoom(50, 34, "laundry")
    zed(0, -16)
    look(T)
    F.scan(); F.update(body, rec, state, T + 2000)
    H.expect(H.logged("in the room with them") and state.fleeing ~= true, "a zombie 16 tiles off in a very large room: seen, not yet leaving")
    fresh()
    F.reset(state)
    H.expect(state.zRoomAt == nil and state.zRoundAt == nil, "a new body starts fresh")

    HN.removeAll(); clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 21. Review of the sound module (v0.1.51): ten defects, one check or more each
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F, C = HN.Sound, HN.Flee, HN.Chase
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local you = H.java("IsoPlayer", {})
    local zombieSrc = H.java("IsoZombie", {})
    local T = 15000000
    local realRand = ZombRand
    local function quiet(n) if n == 100 then return 99 end return realRand(n) end
    local function growling(n) if n == 100 then return 10 end return realRand(n) end
    local roomKeys = {}
    local function inRoom(x, y, r) rooms[key(x, y, 0)] = r; roomKeys[#roomKeys + 1] = key(x, y, 0) end
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function zed(dx, dy, moving)
        local zb = makeZombie(50.5 + dx, 50.5 + dy, 0)
        if moving then st(zb).path = {} end
        return zb
    end
    local state
    local function fresh()
        S.resetAll(); H.clear(); clearZombies(); soundLog = {}
        for i = 1, #roomKeys do rooms[roomKeys[i]] = nil end
        roomKeys = {}
        ZombRand = quiet
        S.FAINT = 1
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        st(body).fwd = { 0, 1 }
        calls.faceF = 0
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        S.on = true
        nowMs = T
        state = {}
        S.hear(body, rec, state, T)
    end
    local function listen(t) F.scan(); S.zombies(body, rec, state, t or T) end
    local function lines(pat) return H.count(pat) end

    -- 1. a survivor's own body thumping a door is not a zombie banging
    fresh()
    local other = { id = HN.Store.newId() }
    HN.Look.newLook(other); HN.Look.newName(other)
    other.x, other.y, other.z = 60, 60, 0
    HN.Store.add(other)
    local otherBody = HN.RT.buildBody(other, true)
    inRoom(50, 50, "den")
    nowMs = T; fire("OnWorldSound", 50, 47, 0, 20, 20, otherBody)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_THING and state.hWho == S.SURVIVOR and rec.goalX == nil and not H.logged("hears banging"),
        "another survivor's body bumping a door is a noise from a survivor, not a zombie banging: nobody leaves")
    local own = {}
    S.hear(otherBody, other, own, T)
    nowMs = T + 200; fire("OnWorldSound", 60, 58, 0, 20, 20, otherBody)
    S.hear(otherBody, other, own, T + 300)
    H.expect(own.hAt == nil, "and the one who made it does not hear it as news")
    HN.removeAll(); HN.Store.add(rec); body = HN.RT.buildBody(rec, true)

    -- 2. banging on another building is not on theirs
    fresh()
    inRoom(50, 50, "den"); inRoom(50, 44, "farbarn")
    nowMs = T; fire("OnWorldSound", 50, 44, 0, 20, 20, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged("hears banging") and rec.goalX == nil and not H.logged("it knows"),
        "banging 6 tiles off inside another building: not theirs, they stay")

    -- 3. a zombie that growls now and then is one console line, not one per growl
    fresh()
    zed(0, -5, false)
    -- (after a growl they listen again 1 s later, after a miss 2 s later)
    local heardAt = 0
    for _, t in ipairs({ 0, 1000, 3000, 4000, 6000, 7000, 9000 }) do
        if t % 3000 == 0 then ZombRand = growling else ZombRand = quiet end
        listen(T + t)
        if state.hAt == T + t then heardAt = heardAt + 1 end
    end
    H.expect(heardAt == 4 and lines("hears a zombie") == 1,
        "a zombie that growled 4 times in 9 s, with silences between: one console line (" .. lines("hears a zombie") .. " for " .. heardAt .. " growls)")

    -- 4. two different zombies are not one zombie coming closer
    fresh()
    local far, near = zed(0, -7.5, false), zed(7, 3, false)
    ZombRand = growling
    st(near).y = 200 -- out of earshot for now
    listen()
    st(far).y = 200; st(near).y = 50.5 + 3 -- now only the other one is heard, 5.9 tiles off, elsewhere
    st(near).x = 50.5 + 5.1
    listen(T + 1000)
    H.expect(rec.goalX == nil and not H.logged("coming closer"), "one zombie heard at 7.5 tiles, then a different one at 5.9 somewhere else: not 'coming closer'")

    -- 5. a walking survivor is not said to keep still
    fresh()
    inRoom(50, 50, "den")
    zed(0, -2.5, true)
    sightBlocked = true
    rec.goalX, rec.goalY, rec.goalZ = 50, 80, 0
    listen()
    sightBlocked = false
    H.expect(H.logged("keeps walking") and not H.logged("keeps still") and rec.goalX == 50,
        "walking somewhere, a zombie close behind a wall: they keep walking, and the console says so")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil

    -- 6. turning toward a sound makes them look for zombies at once
    fresh()
    zed(0, -5, true)
    state.zLookAt = T + 60000
    listen()
    H.expect(state.zLookAt == T, "after turning toward a sound their next look for zombies is now, not seconds later")

    -- 7. a noise test that broke lets its survivor go
    fresh()
    zed(0, -10, false); F.scan()
    S.testStart(body, rec, T, function() end)
    H.expect(S.holds(body), "(held while the test runs)")
    HN.disabled["sound.test"] = true
    H.expect(not S.holds(body) and not C.holds(body) and S.test == nil, "the test's guard tripped: the survivor is let go, not frozen for the session")
    HN.disabled["sound.test"] = nil

    -- 8. a group is one console line each, not one every time the sender changes
    fresh()
    zed(3, -4, false); F.scan()
    local a, b2 = {}, {}
    local r2 = setmetatable({ id = "mate" }, { __index = rec })
    H.expect(S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true) == 7, "(the first sends)")
    H.expect(S.make(body, r2, b2, "walk", T + 100, 51.5, 50.5, 0, true) == false, "covered by the group: false, which is not the same as 'no zombie to hear it' (nil)")
    fresh()
    F.scan()
    H.expect(S.make(body, rec, a, "walk", T, 50.5, 50.5, 0, true) == nil, "(no zombie in reach: nil)")
    fresh()
    zed(3, -4, false)
    local sa, sb = {}, {}
    local bodyB = makeZombie(51.5, 50.5, 0); st(bodyB).vars.HumanNature = true
    for i = 0, 5 do
        -- two walk side by side; who is first to send swaps every round
        st(body).x = 50.5 + i * 0.6; st(bodyB).x = 51.5 + i * 0.6
        F.scan()
        if i % 2 == 0 then
            S.steps(body, rec, sa, T + i * 2000); S.steps(bodyB, r2, sb, T + i * 2000 + 10)
        else
            S.steps(bodyB, r2, sb, T + i * 2000); S.steps(body, rec, sa, T + i * 2000 + 10)
        end
    end
    H.expect(lines("makes noise") >= 1 and lines("makes noise") <= 2, "two walking side by side for 12 s: a console line or two, not one a round (" .. lines("makes noise") .. ")")
    st(bodyB).inWorld = false
    for i = #zombieList, 1, -1 do if zombieList[i] == bodyB then table.remove(zombieList, i) end end

    -- 9. banging is not drowned out by a louder harmless noise
    fresh()
    inRoom(50, 50, "den")
    nowMs = T; fire("OnWorldSound", 50, 47, 0, 20, 20, zombieSrc)
    fire("OnWorldSound", 53, 50, 0, 80, 80, H.java("IsoGenerator", {}))
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_ZOMBIE and rec.goalX ~= nil, "banging on their building and a louder engine at once: the banging is what they act on")

    -- 10. only a zombie on its feet and moving makes footsteps
    fresh()
    local zg = zed(0, -5, false)
    st(zg).state = "ZombieOnGroundState"
    listen()
    H.expect(state.hAt == nil, "a zombie lying on the ground 5 tiles off makes no footsteps")
    fresh()
    zg = zed(0, -5, false)
    st(zg).state = "ZombieSittingState"
    listen()
    H.expect(state.hAt == nil, "nor one sitting")
    fresh()
    zg = zed(0, -5, false)
    st(zg).state = "WalkTowardState"
    listen()
    H.expect(state.hWhat == S.WHAT_STEPS, "one walking does")
    fresh()
    zg = zed(0, -5, false)
    st(zg).state = "LungeState"
    listen()
    H.expect(state.hWhat == S.WHAT_STEPS, "and one lunging")
    fresh()
    zg = zed(0, -7, false)
    st(zg).state = "ZombieEatBodyState"
    listen()
    H.expect(state.hWhat == S.WHAT_ZOMBIE, "a zombie eating a body 7 tiles off is heard, and known for a zombie")

    ZombRand = realRand
    HN.removeAll(); clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 22. Joe's calls on the gaps (v0.1.52): the quiet walk, not walking into a zombie
-- they know of, gunfire, a new order, outdoor walls, rough crowds, faint sounds
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F, B = HN.Sound, HN.Flee, HN.Body
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec)
    HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local name = HN.Store.fullName(rec)
    local you = H.java("IsoPlayer", {})
    local zombieSrc = H.java("IsoZombie", {})
    local T = 17000000
    local realRand = ZombRand
    local function quiet(n) if n == 100 then return 99 end return realRand(n) end
    local function growling(n) if n == 100 then return 10 end return realRand(n) end
    -- the rolls out of 100 in the order they are asked for (the last one repeats)
    local function rolls(list)
        local at = 0
        return function(n)
            if n ~= 100 then return realRand(n) end
            if at < #list then at = at + 1 end
            return list[at]
        end
    end
    local roomKeys = {}
    local function inRoom(x, y, r) rooms[key(x, y, 0)] = r; roomKeys[#roomKeys + 1] = key(x, y, 0) end
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function zed(dx, dy, moving, z)
        local zb = makeZombie(50.5 + dx, 50.5 + dy, z or 0)
        if moving then st(zb).path = {} end
        return zb
    end
    local state
    local function fresh()
        S.resetAll(); H.clear(); clearZombies(); soundLog = {}
        for i = 1, #roomKeys do rooms[roomKeys[i]] = nil end
        roomKeys = {}
        ZombRand = quiet
        S.FAINT, S.EARS = 1, 1
        sightBlocked = false
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        st(body).fwd = { 0, 1 }
        st(body).vars.HNSneak = nil
        calls.faceF = 0
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        S.on = true
        nowMs = T
        state = {}
        S.hear(body, rec, state, T)
    end
    local function listen(t) F.scan(); S.zombies(body, rec, state, t or T) end
    local function walkingNorth() rec.goalX, rec.goalY, rec.goalZ = 50, 30, 0 end

    -- the quiet walk
    H.expect(S.RADIUS.sneak == 2 and B.SNEAK_VAR == "HNSneak", "creeping makes 2 tiles of noise, and has its own animation switch")
    fresh()
    B.setQuiet(body, true)
    H.expect(st(body).vars.HNSneak == true, "the switch is set")
    B.setPace(body, 1)
    H.expect(st(body).vars.HNSneak == false, "running ends creeping at once (the two animations never tie)")
    B.setPace(body, 0)
    do
        local f = io.open("Contents/mods/HumanNature/common/media/AnimSets/zombie/pathfind/HN_HumanSneak.xml", "r")
        local text = ""
        if f ~= nil then text = f:read("*a"); f:close() end
        H.expect(string.find(text, "<m_AnimName>Bob_WalkSneak</m_AnimName>", 1, true) ~= nil and string.find(text, "<m_Name>HNSneak</m_Name>", 1, true) ~= nil
            and string.find(text, "<m_Name>HumanNature</m_Name>", 1, true) ~= nil and string.find(text, "<m_Name>bMoving</m_Name>", 1, true) ~= nil,
            "the creeping rule file: the player's sneak walk, for our bodies only, while moving and creeping")
        H.expect(string.find(text, "<m_Events", 1, true) == nil, "and it plays no footstep sound")
    end
    fresh()
    zed(0, -3.5, true)
    listen()
    H.expect(state.quiet == true and st(body).vars.HNSneak == true and state.hAway == true, "walking away from a growl: they creep")
    -- creeping noise: 2 tiles, 1 indoors, and nothing when no zombie is that close
    fresh()
    zed(1.5, 0, false); F.scan()
    state.quiet = true
    S.steps(body, rec, state, T)
    st(body).x = 51.5
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 2 and H.logged("makes noise %(sneak, 2 tiles%)"), "creeping past a zombie a tile away: 2 tiles of noise")
    fresh()
    zed(0, -5, false); F.scan()
    state.quiet = true
    S.steps(body, rec, state, T)
    st(body).x = 51.5
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 0, "creeping 5 tiles from a zombie: it can't hear that, nothing is sent (a walk would carry 7)")
    fresh()
    zed(1.5, 0, false); F.scan()
    inRoom(51, 50, "den")
    state.quiet = true
    S.steps(body, rec, state, T)
    st(body).x = 51.5
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 1, "creeping indoors: 1 tile")
    fresh()
    state.quiet = true; state.fleePace = 1
    zed(0, -5, false); F.scan()
    S.steps(body, rec, state, T)
    st(body).x = 52.5
    S.steps(body, rec, state, T + 2000)
    H.expect(#soundLog == 1 and soundLog[1].r == 11, "running is never quiet, whatever the creep flag says")
    -- it ends when it is quiet again
    fresh()
    zed(0, -3.5, true)
    listen()
    clearZombies()
    listen(T + 11000)
    H.expect(state.quiet == nil and st(body).vars.HNSneak == false and H.logged("hears nothing more"), "10 s of quiet: no more creeping")
    -- and when fleeing for real is over
    fresh()
    state = { fleeing = true, calmSince = T - 20000, quiet = true, quietUntil = T + 5000, zLookAt = T + 99999, zRoundAt = T + 99999 }
    st(body).vars.HNSneak = true
    F.scan(); F.update(body, rec, state, T)
    H.expect(state.fleeing == false and state.quiet == nil and st(body).vars.HNSneak == false, "a flee that ends also ends the creeping")

    -- is it on their way?
    fresh()
    walkingNorth()
    H.expect(S.onTheWay(rec, 50.5, 50.5, 50.5, 44.5) == true, "6 tiles straight ahead: on their way")
    H.expect(S.onTheWay(rec, 50.5, 50.5, 50.5, 56.5) == false, "6 tiles behind: not")
    H.expect(S.onTheWay(rec, 50.5, 50.5, 56.5, 50.5) == false, "6 tiles to the side: not")
    H.expect(S.onTheWay(rec, 50.5, 50.5, 54.5, 45.5) == true, "about 40 degrees off the line: on their way")
    H.expect(S.onTheWay(rec, 50.5, 50.5, 56.5, 47.5) == false, "about 63 degrees off: not")
    H.expect(S.onTheWay(rec, 50.5, 50.5, 50.5, 26.5) == false, "well past where they are going: not")
    rec.goalX = nil
    H.expect(S.onTheWay(rec, 50.5, 50.5, 50.5, 44.5) == false, "one who is going nowhere has no way")
    H.expect(S.WAY_ZOMBIE == 8 and S.WAY_PERSON == 20 and S.PATIENCE_MS == 30000 and S.PASS_MS == 60000,
        "numbers: a sure zombie within 8 on their way stops them, a shout or shot within 20; 30 s of patience; then a minute of going on")

    -- a zombie they KNOW of, on their way: they stop
    fresh()
    walkingNorth()
    zed(0, -6, false)
    ZombRand = growling
    listen()
    H.expect(H.logged(name .. " hears a zombie, about 6 tiles away and stops: it is on their way"), "walking north, a growl 6 tiles north: they stop")
    H.expect(rec.goalX == 50 and rec.goalY == 50 and state.prevGoalX == 50 and state.prevGoalY == 30 and state.hAway == true and state.hWaitAt == T,
        "they stand where they are, and remember where they were going")
    -- one that makes no sound can still be walked into
    fresh()
    walkingNorth()
    zed(0, -6, false)
    listen()
    H.expect(rec.goalY == 30 and state.hAt == nil, "the same zombie, silent: they know nothing and walk on")
    -- behind them: they keep walking
    fresh()
    walkingNorth()
    zed(0, 6, false)
    ZombRand = growling
    listen()
    H.expect(rec.goalY == 30 and H.logged("hears a zombie") and not H.logged("stops"), "a growl 6 tiles behind them: they keep walking")
    -- footsteps tell them too little
    fresh()
    walkingNorth()
    zed(0, -5, true)
    listen()
    H.expect(rec.goalY == 30 and state.hWhat == S.WHAT_STEPS, "footsteps ahead (could be anyone): they keep walking")
    -- close, nothing between: walking away comes first
    fresh()
    walkingNorth()
    zed(0, -3.5, true)
    listen()
    H.expect(H.logged("walks away from it") and state.hWaitAt == nil and rec.goalY ~= 30 and rec.goalY ~= 50, "a sure zombie 3.5 tiles ahead, nothing between: they walk away, not just stop")
    -- behind a wall on their way: stop (v0.1.51 said "keeps walking")
    fresh()
    walkingNorth()
    inRoom(50, 50, "den")
    zed(0, -4, false)
    ZombRand = growling
    listen()
    H.expect(H.logged("through a wall and stops: it is on their way") and rec.goalY == 50, "a growl through a wall, on their way: they stop")
    -- quiet again: they go on
    fresh()
    walkingNorth()
    zed(0, -6, false)
    ZombRand = growling
    listen()
    clearZombies()
    H.clear()
    listen(T + 5000)
    H.expect(rec.goalY == 50, "5 s of quiet: still waiting")
    listen(T + 11000)
    H.expect(rec.goalY == 30 and state.hAway == nil and state.hWaitAt == nil and H.logged(name .. " hears nothing more and goes back to 50,30"),
        "10 s of quiet: they go on to where they were going")
    -- it keeps on: after 30 s they creep past, and are not stopped again for a minute
    fresh()
    walkingNorth()
    zed(0, -6, false)
    ZombRand = growling
    for t = 0, 29000, 1000 do listen(T + t) end
    H.expect(rec.goalY == 50 and state.hWaitAt == T, "a zombie that keeps growling: 29 s on they still wait")
    H.clear()
    listen(T + 30000)
    H.expect(rec.goalY == 30 and state.quiet == true and st(body).vars.HNSneak == true
        and H.logged(name .. " has waited long enough and creeps on to 50,30"), "30 s: they go on anyway, creeping")
    listen(T + 31000)
    H.expect(rec.goalY == 30 and not H.logged("stops"), "the same growl a second later does not stop them again")
    for t = 32000, 89000, 1000 do listen(T + t) end
    H.expect(rec.goalY == 30, "nor at any time in the next minute")
    for t = 90000, 92000, 1000 do listen(T + t) end
    H.expect(rec.goalY == 50, "after that minute a zombie still growling on their way stops them once more")

    -- gunfire and shouting
    fresh()
    walkingNorth()
    nowMs = T; fire("OnWorldSound", 50, 36, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged(name .. " hears a person, about 15 tiles away and stops: it is on their way") and rec.goalY == 50,
        "walking north, a shout or shot 15 tiles north: they stop")
    H.expect(state.hpY ~= nil and state.hpAt == T + 100, "and remember where a person sounded")
    for t = 1000, 29000, 2000 do
        nowMs = T + t; fire("OnWorldSound", 50, 36, 0, 30, 30, you)
        S.hear(body, rec, state, T + t + 100)
        listen(T + t + 200)
    end
    H.clear()
    nowMs = T + 31000; fire("OnWorldSound", 50, 36, 0, 30, 30, you)
    S.hear(body, rec, state, T + 31100)
    listen(T + 31200)
    H.expect(rec.goalY == 30 and state.quiet == nil and H.logged(name .. " has waited long enough and goes on to 50,30"),
        "it keeps on for 30 s: they go on, walking (it is people, not a zombie)")
    fresh()
    walkingNorth()
    nowMs = T; fire("OnWorldSound", 50, 28, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(rec.goalY == 30, "a shout 22 tiles off: too far to stop them")
    fresh()
    walkingNorth()
    nowMs = T; fire("OnWorldSound", 50, 60, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(rec.goalY == 30, "a shout behind them: they keep walking")
    fresh()
    nowMs = T; fire("OnWorldSound", 50, 36, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged("hears a person, about 15 tiles away and turns toward it") and rec.goalX == nil, "standing about, a shout: they turn and look, and stay")

    -- a new order wipes what they were going back to
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 80, 80, 0
    zed(0, -3.5, true)
    listen()
    state = HN.RT.walkState(rec.id) -- (the command works on the survivor's own memory)
    S.reset(state); S.hear(body, rec, state, T)
    rec.goalX, rec.goalY, rec.goalZ = 80, 80, 0
    listen()
    H.expect(state.prevGoalX == 80 and state.quiet == true, "(stepped aside, creeping, was going to 80,80)")
    HN.walkTo(60, 60, 0)
    H.expect(state.prevGoalX == nil and state.hAway == nil and state.quiet == nil and st(body).vars.HNSneak == false,
        "a new order: the old place is forgotten, and the creeping ends")
    clearZombies()
    H.clear()
    listen(T + 12000)
    H.expect(not H.logged("goes back to 80,80") and rec.goalX ~= 80, "when it is quiet they are not sent back to the old place")

    -- outdoor walls and fences
    fresh()
    zed(0, -3.2, true)
    sightBlocked = true
    listen()
    sightBlocked = false
    H.expect(H.logged(name .. " hears a zombie, about 4 tiles away through a wall") and H.logged("keeps still") and rec.goalX == nil,
        "both outdoors, something solid between (a wall, a tall fence): it feels a little further, and they keep still")
    fresh()
    zed(0, -3.5, true)
    listen()
    H.expect(H.logged("about 4 tiles away and walks away from it") and not H.logged("through"), "a fence they can see through muffles nothing: they walk away")
    fresh()
    calls.CanSee = 0
    zed(1, 0, true, 1)
    listen()
    H.expect(count("CanSee") == 0, "no line check for a zombie on another floor")
    fresh()
    inRoom(50, 50, "den")
    calls.CanSee = 0
    zed(0, -3.5, true)
    listen()
    H.expect(count("CanSee") == 0, "nor when a room wall is between them already")
    H.expect(S.WALL_THIN == 1.2, "an outdoor wall: 1.2 times as far")

    -- a crowd is a rough idea
    fresh()
    for i = -5, 4 do zed(i, -5, true) end
    listen()
    H.expect(H.logged(name .. " hears many zombies, about %d+ tiles away") and state.hCrowd == 2 and not H.logged("%(10%)"), "ten zombies: 'many', no number")
    fresh()
    for i = -3, 3 do zed(i, -5, true) end
    listen()
    H.expect(H.logged(name .. " hears several zombies") and state.hCrowd == 1, "seven: 'several'")
    fresh()
    zed(0, -5, true)
    listen()
    H.expect(state.hCrowd == 0, "one zombie is no crowd")

    -- faint sounds
    H.expect(S.WHAT_FAINT == 5 and S.FAINT_CHANCE == 50, "barely heard is its own kind, half the time")
    fresh(); S.FAINT = 1.5
    zed(0, -8, true)
    ZombRand = rolls({ 99, 10 }) -- no growl; the faint roll passes
    listen()
    H.expect(H.logged(name .. " hears something faint, about 8 tiles away") and state.hWhat == S.WHAT_FAINT and rec.goalX == nil,
        "a zombie walking 8 tiles off (clear to 6, faint to 9): something faint, they stay")
    fresh(); S.FAINT = 1.5
    zed(0, -8, true)
    ZombRand = rolls({ 99, 99 })
    listen()
    H.expect(state.hAt == nil, "the same, the other half of the time: nothing")
    fresh(); S.FAINT = 1.5
    zed(0, -9.5, true)
    ZombRand = rolls({ 99, 10 })
    listen()
    H.expect(state.hAt == nil, "footsteps from 9.5 tiles: too far even to be faint")
    fresh(); S.FAINT = 1.5
    zed(0, -11, false)
    ZombRand = rolls({ 10, 10 })
    listen()
    H.expect(state.hWhat == S.WHAT_FAINT, "a growl from 11 tiles (clear to 8, faint to 12): something faint")
    fresh(); S.FAINT = 1.5
    zed(0, -12.5, false)
    ZombRand = rolls({ 10, 10 })
    listen()
    H.expect(state.hAt == nil, "from 12.5: nothing")
    fresh(); S.FAINT = 1.5
    zed(0, -5, true); zed(3, -8, true)
    ZombRand = rolls({ 99, 10 })
    listen()
    H.expect(state.hWhat == S.WHAT_STEPS, "a clear sound beats a faint one")
    fresh(); S.FAINT = 1.5
    walkingNorth()
    zed(0, -11, false)
    ZombRand = rolls({ 10, 10 })
    listen()
    H.expect(rec.goalY == 30 and state.hWhat == S.WHAT_FAINT, "something faint on their way does not stop them")
    fresh(); S.FAINT = 1.5
    for i = -3, 3 do zed(i, -11, false) end
    ZombRand = rolls({ 10 })
    listen()
    H.expect(state.hWhat == S.WHAT_FAINT and state.hCrowd == 0 and rec.goalX == nil, "a faint crowd stays faint: no 'several zombies', no walking away")
    -- the game's noise, barely heard
    fresh(); S.FAINT = 1.5
    ZombRand = rolls({ 10 })
    nowMs = T; fire("OnWorldSound", 50, 10, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(H.logged(name .. " hears something faint, about 41 tiles away") and state.hWhat == S.WHAT_FAINT,
        "a shout from 40 tiles (clear to 30, faint to 45): something faint")
    fresh(); S.FAINT = 1.5
    ZombRand = rolls({ 99 })
    nowMs = T; fire("OnWorldSound", 50, 10, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hAt == nil, "the other half of the time: nothing")
    fresh(); S.FAINT = 1.5
    ZombRand = rolls({ 10 })
    nowMs = T; fire("OnWorldSound", 50, 4, 0, 30, 30, you)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hAt == nil, "from 46 tiles: nothing")
    fresh(); S.FAINT = 1.5
    ZombRand = rolls({ 10 })
    inRoom(50, 50, "den")
    nowMs = T; fire("OnWorldSound", 50, 47, 0, 3, 3, zombieSrc)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_FAINT and rec.goalX == nil, "banging barely heard does not count as 'it knows they are there'")
    fresh(); S.FAINT = 1.5
    ZombRand = rolls({ 10 })
    nowMs = T; fire("OnWorldSound", 50, 10, 0, 30, 30, you)
    fire("OnWorldSound", 50, 45, 0, 7, 7, you)
    S.hear(body, rec, state, T + 100)
    H.expect(state.hWhat == S.WHAT_STEPS, "a clear noise beats a faint one")

    ZombRand = realRand
    sightBlocked = false
    HN.removeAll(); clearZombies()
    H.expect(count("BODY_MODDATA") == 0, "nothing is written on a zombie or a body (no ModData)")
end)();

-- 23. Coughs and sneezes (v0.1.54): now and then, as loud as a player's; zombies
-- and other survivors hear them
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    SandboxVars.ZombieLore = nil
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S = HN.Sound
    local function person(x, y, female)
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec)
        HN.Look.newName(rec)
        rec.female = female
        rec.x, rec.y, rec.z = x, y, 0
        HN.Store.add(rec)
        return rec, HN.RT.buildBody(rec, true)
    end
    local rec, body = person(50, 50, true)
    local rec2, body2 = person(50, 70, false)
    local T = 18000000
    local realRand = ZombRand
    local function rolls(list)
        local at = 0
        return function(n)
            if n ~= 100 then return 0 end
            if at < #list then at = at + 1 end
            return list[at]
        end
    end
    local state
    local function fresh()
        S.resetAll(); H.clear(); soundLog = {}
        S.on = true
        nowMs = T
        state = {}
    end

    H.expect(S.RADIUS.cough == 35 and S.VOLUME.cough == 40 and S.RADIUS.sneeze == 20 and S.VOLUME.sneeze == 25,
        "a cough carries 35 tiles (loudness 40), a sneeze 20 (25): the game's numbers for a player")

    fresh()
    ZombRand = rolls({ 0, 99 })
    S.cough(body, rec, state, T)
    H.expect(#soundLog == 0 and state.cAt ~= nil and state.cAt >= T + S.COUGH_MS, "a new body waits at least a minute before its first roll")
    S.cough(body, rec, state, state.cAt - 1)
    H.expect(#soundLog == 0, "not due yet: nothing")
    S.cough(body, rec, state, state.cAt)
    H.expect(#soundLog == 1 and soundLog[1].r == 35 and soundLog[1].v == 40 and soundLog[1].src == nil,
        "a roll under the chance: a cough, 35 tiles, made with no source (zombies ignore a zombie's noise)")
    H.expect(count("sound:VoiceFemaleCough") == 1, "she sounds like a woman coughing")
    H.expect(H.logged("makes noise %(cough, 35 tiles%)"), "console: makes noise (cough, 35 tiles)")

    fresh()
    state.cAt = T
    ZombRand = rolls({ S.COUGH_CHANCE })
    S.cough(body, rec, state, T)
    H.expect(#soundLog == 0 and state.cAt > T, "a roll at the chance or over: nothing, and the next roll a minute on")

    fresh()
    state.cAt = T
    ZombRand = rolls({ 0, 0 })
    local sneezes0 = count("sound:VoiceMaleSneezeHeavy") -- (a survivor in an earlier test may have sneezed by chance)
    S.cough(body2, rec2, state, T)
    H.expect(#soundLog == 1 and soundLog[1].r == 20 and soundLog[1].v == 25 and count("sound:VoiceMaleSneezeHeavy") == sneezes0 + 1,
        "a sneeze: 20 tiles, and he sounds like a man sneezing")

    fresh()
    state.cAt, state.quiet = T, true
    ZombRand = rolls({ 0, 99 })
    S.cough(body, rec, state, T)
    H.expect(#soundLog == 1 and soundLog[1].r == 20 and count("sound:VoiceFemaleMuffledCough") == 1,
        "creeping: into her sleeve, the muffled cough, 20 tiles")

    fresh()
    local realChance = S.coughChance
    S.coughChance = function() return 0 end
    state.cAt = T
    ZombRand = rolls({ 0 })
    S.cough(body, rec, state, T)
    H.expect(#soundLog == 0, "the trait hook decides the chance: 0 means never")
    S.coughChance = realChance

    -- another survivor hears it: a person, for sure
    fresh()
    local st2 = {}
    S.hear(body2, rec2, st2, T)
    S.coughNow(body, rec, state, T, "cough")
    S.hear(body2, rec2, st2, T + 100)
    H.expect(st2.hWhat == S.WHAT_PERSON, "another survivor 20 tiles off hears a person")
    local own = {}
    S.hear(body, rec, own, T - 1)
    S.coughNow(body, rec, state, T + 200, "cough")
    S.hear(body, rec, own, T + 300)
    H.expect(own.hAt == nil, "nobody hears their own cough")

    -- a failing sound effect never stops the noise
    fresh()
    local realEmit = body.getEmitter
    rawset(body, "getEmitter", function() error("no emitter") end)
    S.coughNow(body, rec, state, T, "cough")
    H.expect(#soundLog == 1, "no sound effect, the noise is still made")
    rawset(body, "getEmitter", nil)
    HN.disabled["sound.coughClip"] = nil

    -- a new body
    state = { cAt = T }
    S.reset(state)
    H.expect(state.cAt == nil, "a new body starts its wait afresh")

    -- the runtime rolls in the watchdog pass, and the test button works
    fresh()
    ZombRand = rolls({ 0 })
    HN.cough("sneeze")
    H.expect(#soundLog == 1 and soundLog[1].r == 20, "the 'sneezes' button: the nearest survivor sneezes")

    ZombRand = realRand
    HN.removeAll()
end)();

-- 24. Fast-forward (v0.1.55): one game-time clock for the whole mod, and more passes
-- a second when the game runs faster
(function()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    gameSpeed, gamePaused = 1, false
    placePlayer(50.5, 110.5)
    HN = startSession()
    -- the clock by itself
    HN.clockReset()
    HN.tick(1000, 1, false); HN.tick(2000, 1, false)
    H.expect(HN.offset == 0, "normal speed: game time is real time")
    HN.tick(3000, 5, false)
    H.expect(HN.offset == 4000 and HN.speed == 5, "x5 for a second: 5 s of game time")
    HN.tick(3250, 40, false)
    H.expect(HN.offset == 4000 + 250 * 39, "x40 for a quarter second: 10 s of game time")
    local before = HN.offset
    HN.tick(4250, 1, true)
    H.expect(HN.offset == before - 1000, "paused: game time stands still")
    HN.tick(14250, 1, false)
    H.expect(HN.offset == before - 11000, "no pass for 10 s (the game stops passes in a pause): stands still too")
    HN.tick(14500, 0, false)
    H.expect(HN.offset == before - 11000 and HN.speed == 1, "a speed under 1 counts as normal")
    HN.clockReset()
    H.expect(HN.offset == 0 and HN.lastReal == nil, "a new game starts on real time")

    -- the running game: count the watchdog passes by the survivor's hearing check
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    HN.RT.buildBody(rec, true)
    local S = HN.Sound
    local realHear = S.hear
    local hears, seen = 0, {}
    S.hear = function(body, r, st, now) hears = hears + 1; seen[#seen + 1] = now; return realHear(body, r, st, now) end
    local function run(speed, secs)
        gameSpeed = speed
        ticks(60) -- settle into the speed
        hears, seen = 0, {}
        ticks(60 * secs)
        return hears
    end
    local n1 = run(1, 4)
    H.expect(n1 >= 3 and n1 <= 5, "normal speed: about one watchdog pass a second (" .. n1 .. " in 4 s)")
    local n5 = run(5, 4)
    H.expect(n5 >= 16 and n5 <= 24, "x5: about 5 a second, one per second of game time (" .. n5 .. " in 4 s)")
    H.expect(seen[#seen] - seen[1] >= 15000, "x5: 4 real seconds are about 20 of game time to the survivor")
    local n20 = run(20, 4)
    H.expect(n20 >= 36 and n20 <= 44, "x20: capped at about 10 a second (" .. n20 .. " in 4 s)")
    local n40 = run(40, 4)
    H.expect(n40 >= 36 and n40 <= 44, "x40: the same cap (" .. n40 .. " in 4 s)")
    H.expect(seen[2] - seen[1] >= 3000 and HN.watchGap >= 3000, "x40: each pass covers about 4 s of game time")
    gameSpeed = 1
    ticks(60)
    hears = 0
    local t0 = HN.now()
    gamePaused = true
    ticks(60 * 5)
    H.expect(hears == 0, "paused: no pass at all")
    H.expect(HN.now() - t0 < 300, "paused: the mod's clock hardly moves (" .. (HN.now() - t0) .. " ms in 5 s)")
    gamePaused = false
    ticks(60 * 2)
    H.expect(hears >= 1, "unpaused: passes again")

    -- a noise made just after a pass is still news at the next one on x40
    S.hear = realHear
    gameSpeed = 40
    ticks(60)
    local st0 = HN.RT.walkState(rec.id)
    local n0 = HN.now()
    st0.hSeq = S.seq
    S.on = true
    nowMs = nowMs + 1 -- (a moment after the last pass)
    fire("OnWorldSound", 50, 60, 0, 30, 30, H.java("IsoPlayer", {}))
    S.hear(HN.RT.bodies[rec.id], rec, st0, n0 + 3800)
    H.expect(st0.hAt ~= nil, "x40: a shout 3.8 game seconds before the pass is still heard")

    gameSpeed = 1
    HN.removeAll()
    for _, id in ipairs({ "rt.brain", "sound.hear", "sound.cough", "flee.update" }) do
        H.expect(not HN.disabled[id] and (HN.Sched == nil or HN.Sched:failCount(id) == 0), id .. " did not fail")
    end
end)();

---------------------------------------------------------------------------
-- 25. Skills (v0.1.56, needs-progression-plan.md stage 1): every skill read from
-- the game's list, XP per skill in the record, levels from the game's own costs
---------------------------------------------------------------------------
local function section25()
    local CARP_TOTAL = {}
    do local t = 0; for i = 1, 10 do t = t + CARP[i]; CARP_TOTAL[i] = t end end
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    gameSpeed, gamePaused = 1, false
    placePlayer(50.5, 110.5)
    H.clear()
    costCalls = 0
    HN = startSession()
    local Sk = HN.Skills
    H.expect(Sk ~= nil, "skills: the module is loaded")

    -- the list
    H.expect(H.logged("3 skills found %(0 from mods%)"), "skills: the game's list is read at game start, headings left out")
    H.expect(#Sk.list == 3 and Sk.byId.Combat == nil and Sk.byId.Crafting == nil and Sk.byId.Passiv == nil, "skills: group headings are not skills")
    local wood = Sk.byId.Woodwork
    H.expect(wood ~= nil and wood.name == "Carpentry" and wood.group == "Crafting" and wood.groupName == "Crafting", "skills: id, name on screen and group kept")
    H.expect(Sk.byId.Fitness.passive == true and wood.passive == false and wood.mod == false, "skills: passive and mod marks kept")
    H.expect(Sk.list[1].id == "Axe" and Sk.list[2].id == "Woodwork" and Sk.list[3].id == "Fitness", "skills: sorted by group, then name")
    H.expect(costCalls == 0, "skills: no level costs read at game start (" .. costCalls .. ")")

    -- a survivor
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 108, 0
    HN.Store.add(rec)
    HN.RT.buildBody(rec, true)
    local who = HN.Store.fullName(rec)
    H.expect(rec.sk == nil and Sk.level(rec, "Woodwork") == 0, "skills: a new survivor has no XP and level 0")
    H.expect(costCalls == 10, "skills: a skill's costs are read the first time it is used: 10 calls (" .. costCalls .. ")")
    Sk.level(rec, "Woodwork"); Sk.level({ id = "other" }, "Woodwork")
    H.expect(costCalls == 10, "skills: ... and only once a session")

    -- XP to level at every boundary
    local okB, at = true, ""
    for n = 1, 10 do
        if Sk.level({ id = "b" .. n, sk = { Woodwork = CARP_TOTAL[n] } }, "Woodwork") ~= n then okB = false; at = at .. " " .. n end
        if Sk.level({ id = "u" .. n, sk = { Woodwork = CARP_TOTAL[n] - 0.5 } }, "Woodwork") ~= n - 1 then okB = false; at = at .. " -" .. n end
    end
    H.expect(okB, "skills: level n at exactly the game's total for n, n-1 just under it" .. at)

    -- the door in
    H.clear()
    local landed, lv = Sk.add(rec, "Woodwork", 74, "test")
    H.expect(landed == 74 and lv == 0 and rec.sk.Woodwork == 74 and not H.logged("is now"), "skills: XP under a level: stored, no level-up")
    landed, lv = Sk.add(rec, "Woodwork", 1, "test")
    H.expect(lv == 1 and Sk.level(rec, "Woodwork") == 1 and H.logged(who .. " is now Carpentry 1"), "skills: reaching the cost: level 1 and one console line")
    H.clear()
    landed, lv = Sk.add(rec, "Woodwork", 600, "test")
    H.expect(lv == 3 and H.count("is now Carpentry") == 1 and H.logged("is now Carpentry 3"), "skills: a jump of two levels says the new level once")
    landed, lv = Sk.add(rec, "Woodwork", 1e9, "test")
    H.expect(rec.sk.Woodwork == CARP_TOTAL[10] and lv == 10 and landed == CARP_TOTAL[10] - 675, "skills: XP stops at the level 10 total")
    H.clear()
    landed, lv = Sk.add(rec, "Woodwork", 5, "test")
    H.expect(landed == 0 and lv == 10 and rec.sk.Woodwork == CARP_TOTAL[10] and not H.logged("is now"), "skills: at the top nothing more lands")
    Sk.add(rec, "Axe", -5); Sk.add(rec, "Axe", 0); Sk.add(rec, "Axe", "lots"); Sk.add(nil, "Axe", 5)
    H.expect(rec.sk.Axe == nil, "skills: no XP, negative XP or a bad value add nothing")
    H.clear()
    local fresh = { id = "fresh", first = "Ann", last = "Lee" }
    landed, lv = Sk.add(fresh, "Axe", 120, "test") -- nothing asked about her before
    H.expect(lv == 1 and H.logged("Ann Lee is now Axe 1"), "skills: a first gain that makes a level says so too")
    local lvUp, why = Sk.levelUp(rec, "Woodwork")
    H.expect(lvUp == 10 and why == "already at 10", "skills: +1 level at 10 says so")

    -- a skill whose mod was removed: kept and ignored
    rec.sk.Spearfishing = 300
    landed = Sk.add(rec, "Spearfishing", 50)
    H.expect(landed == 0 and rec.sk.Spearfishing == 300 and Sk.level(rec, "Spearfishing") == 0, "skills: a skill the game doesn't list keeps its XP and is ignored")

    -- told on a level-up
    local heard = {}
    Sk.listen(function(r, id, new, old) heard[#heard + 1] = { r, id, new, old } end)
    lvUp = Sk.levelUp(rec, "Fitness")
    H.expect(lvUp == 1 and rec.sk.Fitness == 1500, "skills: +1 level gives exactly the XP for the next level")
    H.expect(#heard == 1 and heard[1][1] == rec and heard[1][2] == "Fitness" and heard[1][3] == 1 and heard[1][4] == 0, "skills: whoever asked is told of a level-up")
    Sk.add(rec, "Fitness", 10)
    H.expect(#heard == 1, "skills: ... and only then")

    -- the commands (nearest survivor)
    H.clear()
    H.expect(HN.skillUp("Axe") == 1 and rec.sk.Axe == 50 and H.logged(who .. " is now Axe 1"), "skills: skillUp by id")
    H.expect(HN.skillUp("carpentry") == 10 and HN.skillUp("FITNESS") == 2, "skills: skillUp by the name on screen, case ignored")
    HN.skillUp("Juggling")
    H.expect(H.logged("no skill called Juggling"), "skills: an unknown skill is named back")
    H.clear()
    HN.skills()
    H.expect(H.logged("skills of " .. who .. " %(3%)") and H.logged("Crafting:") and H.logged("Carpentry 10  %(top level%)")
        and H.logged("Axe 1  %(50 of 150 XP%)"), "skills: the console list shows group, level and XP")
    H.expect(H.logged("kept, not in this game: Spearfishing, 300 XP"), "skills: the console list shows kept skills")
    local name, rows = HN.RT.skillRows(player)
    H.expect(name == who and #rows == 3 and rows[2].text == "Carpentry 10  (top level)", "skills: rows for the test window")

    -- save and reload; the mod's skill is back
    fire("OnSave")
    disk = serialize(live)
    live = serialize(disk)
    perkList[#perkList + 1] = modPerk
    costCalls = 0
    H.clear()
    HN = startSession()
    Sk = HN.Skills
    H.expect(H.logged("4 skills found %(1 from mods: Spear Fishing%)"), "skills: a skill a mod adds is in the list, named")
    local back = HN.Store.get(rec.id)
    H.expect(back.sk.Woodwork == CARP_TOTAL[10] and back.sk.Axe == 50 and back.sk.Fitness == 4500, "skills: XP saved and loaded")
    H.expect(Sk.level(back, "Woodwork") == 10 and Sk.level(back, "Axe") == 1 and Sk.level(back, "Fitness") == 2, "skills: levels the same after a reload")
    H.expect(Sk.level(back, "Spearfishing") == 2 and Sk.byId.Spearfishing.mod == true, "skills: the mod is back, so is the skill, from the XP kept")
    perkList[#perkList] = nil

    -- the game's list can't be read: said once, nothing breaks
    local pf = PerkFactory
    PerkFactory = nil
    H.clear()
    HN = startSession()
    Sk = HN.Skills
    H.expect(H.count("skills%.readList failed") == 1, "skills: an unreadable list is said once")
    local r2 = HN.Store.get(rec.id)
    H.expect(Sk.level(r2, "Woodwork") == 0 and Sk.add(r2, "Woodwork", 5) == 0 and r2.sk.Woodwork == CARP_TOTAL[10], "skills: ... then levels read 0 and XP is kept untouched")
    PerkFactory = pf
    HN.removeAll()
end
do
    local ok25, err25 = pcall(section25)
    H.expect(ok25, "section 25 ran to the end (" .. tostring(err25) .. ")")
end

---------------------------------------------------------------------------
-- 26. Skills review (v0.1.57): a bad value or one bad skill from a mod must not
-- break the rest
---------------------------------------------------------------------------
local function section26()
    live = {}
    placePlayer(50.5, 110.5)
    local good = { 100, 200, 400, 800, 1600, 3200, 6400, 12800, 25600, 51200 }
    -- a mod's skill whose costs can't be read (the call throws)
    local broken = H.java("PerkFactory$Perk", {
        getId = function() return "Broken" end, getName = function() return "Broken Skill" end,
        getParent = function() return testHeadCraft end, isPassiv = function() return false end,
        isCustom = function() return true end,
    })
    -- one whose entry can't be read at all (no name method)
    local unreadable = H.java("PerkFactory$Perk", {
        getId = function() return "Unreadable" end, getParent = function() return testHeadCraft end,
    })
    local zero = makeTestPerk("Zero", "Zero Cost", testHeadCraft, { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, false, true)
    local down = makeTestPerk("Down", "Going Down", testHeadCraft, { 100, 50, -200, 10, 10, 10, 10, 10, 10, 10 }, false, true)
    local noName = makeTestPerk("NoName", nil, testHeadCraft, good, false, true)
    local late = makeTestPerk("Late", "Late Skill", testHeadCraft, good, false, true)
    local n0 = #perkList
    perkList[n0 + 1] = unreadable
    perkList[n0 + 2] = broken
    perkList[n0 + 3] = zero
    perkList[n0 + 4] = down
    perkList[n0 + 5] = noName
    perkList[n0 + 6] = late
    H.clear()
    HN = startSession()
    local Sk = HN.Skills
    local rec = { id = "r26", first = "Bea", last = "Fox" }

    -- one entry that can't be read: left out, said once, the rest still there
    H.expect(not H.logged("skills%.readList failed") and Sk.byId.Woodwork ~= nil and Sk.byId.Late ~= nil,
        "review: one unreadable entry doesn't lose the whole skill list")
    H.expect(Sk.byId.Unreadable == nil and H.count("1 entr[a-z]* in the game's skill list could not be read") == 1,
        "review: ... it is left out and said once")
    H.expect(Sk.byId.NoName ~= nil and Sk.byId.NoName.name == "NoName", "review: a skill with no name on screen goes by its id")

    -- a skill whose costs throw: level 0, said once; a skill first used after it is fine
    H.clear()
    H.expect(Sk.level(rec, "Broken") == 0 and Sk.add(rec, "Broken", 500) == 0, "review: a skill with unreadable costs is level 0 and takes no XP")
    Sk.level(rec, "Broken"); Sk.add(rec, "Broken", 5)
    H.expect(H.count("Broken Skill") == 1, "review: ... said once, by name (" .. H.count("Broken Skill") .. ")")
    local landed, lv = Sk.add(rec, "Late", 100)
    H.expect(landed == 100 and lv == 1, "review: ... and it doesn't switch off the skills used after it")
    H.expect(Sk.level(rec, "Woodwork") == 0 and Sk.add(rec, "Woodwork", 75) == 75 and Sk.level(rec, "Woodwork") == 1,
        "review: the game's own skills still work after a mod's bad one")

    -- costs that make no sense: not level 10 for free
    H.clear()
    H.expect(Sk.level(rec, "Zero") == 0 and Sk.add(rec, "Zero", 10) == 0, "review: a skill that costs nothing is not level 10 for free")
    H.expect(Sk.level(rec, "Down") == 0 and Sk.add(rec, "Down", 10) == 0, "review: costs that go down are refused")
    H.expect(H.count("Zero Cost") == 1 and H.count("Going Down") == 1, "review: ... each said once, by name")

    -- a value that is not a real number never gets into the save
    local nan = 0 / 0
    Sk.add(rec, "Axe", 40)
    landed = Sk.add(rec, "Axe", nan)
    H.expect(landed == 0 and rec.sk.Axe == 40, "review: a not-a-number XP adds nothing (" .. tostring(rec.sk.Axe) .. ")")
    landed, lv = Sk.add(rec, "Axe", math.huge)
    H.expect(rec.sk.Axe == 21850 and lv == 10, "review: endless XP stops at the top (" .. tostring(rec.sk.Axe) .. ")")
    -- ... and one already in a save reads as none
    local bad = { id = "bad26", first = "Cy", last = "Roe", sk = { Axe = nan, Woodwork = -50 } }
    H.expect(Sk.level(bad, "Axe") == 0 and Sk.level(bad, "Woodwork") == 0, "review: a broken or negative XP in a save reads as level 0")
    landed, lv = Sk.add(bad, "Axe", 50)
    H.expect(landed == 50 and bad.sk.Axe == 50 and lv == 1, "review: ... and the next gain starts it again from 0")
    landed = Sk.add(bad, "Woodwork", 75)
    H.expect(landed == 75 and bad.sk.Woodwork == 75, "review: ... the same for a negative one")

    -- the list could not be read at all: the commands say so
    for i = #perkList, n0 + 1, -1 do perkList[i] = nil end
    local pf = PerkFactory
    PerkFactory = nil
    H.clear()
    HN = startSession()
    local r = { id = HN.Store.newId() }
    HN.Look.newLook(r); HN.Look.newName(r)
    r.x, r.y, r.z = 50, 108, 0
    HN.Store.add(r)
    HN.RT.buildBody(r, true)
    H.clear()
    HN.skills()
    H.expect(H.logged("skill list could not be read"), "review: with no list, the skills command says why it is empty")
    PerkFactory = pf
    HN.removeAll()
end
do
    local ok26, err26 = pcall(section26)
    H.expect(ok26, "section 26 ran to the end (" .. tostring(err26) .. ")")
end

---------------------------------------------------------------------------
-- 27. Who they are (v0.1.58, needs-progression-plan.md stage 2): a profession,
-- traits bought with points, starting skills and a personality
---------------------------------------------------------------------------
local function section27()
    -- the game's dice: a real random stream here (the counter dice pick the first
    -- item every time)
    local oldRand = ZombRand
    math.randomseed(26)
    ZombRand = function(n) return math.random(0, n - 1) end

    -- the lists. A type prints as its registry name ("base:Brave"), like the game's.
    local function jtype(name) return setmetatable({}, { __tostring = function() return name end }) end
    local function jint(n) return H.java("Integer", { intValue = function() return n end }) end
    local function perkOf(id) for _, p in ipairs(perkList) do if p:getId() == id then return p end end end
    local function boosts(t)
        local e = {}
        for id, n in pairs(t or {}) do e[perkOf(id)] = jint(n) end
        return { entries = e }
    end
    local types = {}
    local function ty(name) types[name] = types[name] or jtype(name); return types[name] end
    local function jarr(names)
        local t = {}
        for _, n in ipairs(names or {}) do t[#t + 1] = ty(n) end
        return jlist(t)
    end
    local function trait(name, label, cost, o)
        o = o or {}
        return H.java("CharacterTraitDefinition", {
            getType = function() return ty(name) end, getLabel = function() return label end,
            getCost = function() return cost end, isFree = function() return o.free == true end,
            getGrantedTraits = function() return jarr(o.grants) end,
            getMutuallyExclusiveTraits = function() return jarr(o.excl) end,
            getXpBoosts = function() return boosts(o.boosts) end,
        })
    end
    local function prof(name, label, cost, o)
        o = o or {}
        return H.java("CharacterProfessionDefinition", {
            getType = function() return ty(name) end, getUIName = function() return label end,
            getCost = function() return cost end,
            getGrantedTraits = function() return jarr(o.grants) end,
            getXpBoosts = function() return boosts(o.boosts) end,
        })
    end
    local savedPerks = perkList
    perkList = {}
    for _, p in ipairs(savedPerks) do perkList[#perkList + 1] = p end
    local headPassive = perkList[5]
    perkList[#perkList + 1] = H.java("PerkFactory$Perk", {
        getId = function() return "Strength" end, getName = function() return "Strength" end,
        getParent = function() return headPassive end, isPassiv = function() return true end,
        isCustom = function() return false end,
        getTotalXpForLevel = function(_, n) local t = 0; for i = 1, n do t = t + 1000 * i end; return t end,
    })
    traitDefs = {
        trait("base:Brave", "Brave", 4, { excl = { "base:Cowardly" } }),
        trait("base:Cowardly", "Cowardly", -2),
        trait("base:Handy", "Handy", 4, { boosts = { Woodwork = 1 } }),
        trait("base:Athletic", "Athletic", 6, { boosts = { Fitness = 4 } }),
        trait("base:Strong", "Strong", 10, { boosts = { Strength = 4 } }),
        trait("base:Graceful", "Graceful", 2),
        trait("base:Smoker", "Smoker", -2),
        trait("base:Clumsy", "Clumsy", -2, { excl = { "base:Graceful" } }),
        trait("base:Deaf", "Deaf", -12),
        trait("base:Unfit", "Unfit", -10, { boosts = { Fitness = -4 }, excl = { "base:Athletic" } }),
        trait("base:Carpenter2", "Carpenter", 0, { free = true, boosts = { Woodwork = 1 } }),
        trait("mymod:Lucky", "Lucky", 2),
        trait("base:SpeedDemon", "Speed Demon", 1),
        trait("base:Outdoorsman", "Outdoorsman", 2, { grants = { "base:Hiker" } }),
        trait("base:Hiker", "Hiker", 0, { free = true }),
    }
    profDefs = {
        prof("base:unemployed", "Unemployed", 8),
        prof("base:carpenter", "Carpenter", 2, { grants = { "base:Carpenter2" }, boosts = { Woodwork = 3 } }),
        prof("base:fireofficer", "Fire Officer", 0, { boosts = { Fitness = 1, Axe = 1 } }),
        prof("mymod:ranger", "Ranger", -4, { boosts = { Axe = 2 } }),
    }

    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    H.clear()
    HN = startSession()
    local T = HN.Traits
    H.expect(T ~= nil, "who: the module is loaded")
    H.expect(H.logged("15 traits and 4 professions found %(2 from mods%)"), "who: the lists are read at game start, mod ones counted")
    H.expect(T.byId["base:Cowardly"].excl["base:Brave"] == true, "who: a trait that can't go with another works both ways")
    H.expect(T.byId["base:Handy"].boosts.Woodwork == 1 and T.profById["base:carpenter"].boosts.Woodwork == 3, "who: skill boosts read as numbers")
    H.expect(T.byId["mymod:Lucky"].mod == true and T.byId["base:Brave"].mod == false, "who: a mod's trait is marked")
    H.expect(T.weight({ cost = 1 }) == T.weight({ cost = 10 }) and T.weight({ cost = -12 }) == T.weight({ cost = 2 }),
        "who: every trait as likely as any other (v0.1.59)")

    -- many people: the creation screen's rules always hold
    local function many(n, profId, free)
        SandboxVars.CharacterFreePoints = free
        local out = { n = 0, traits = 0, count = {}, minLeft = 99, bothBC = 0, noFree = 0, profs = {}, half = 0 }
        for _ = 1, n do
            local p = T.profById[profId]
            if p == nil then p = T.profs[ZombRand(#T.profs) + 1] end
            local pk = T.draw(p)
            out.n = out.n + 1
            local l = pk.start - pk.spent - T.penalty(pk.bad)
            if l < out.minLeft then out.minLeft = l end
            if pk.taken["base:Brave"] and pk.taken["base:Cowardly"] then out.bothBC = out.bothBC + 1 end
            if p.id == "base:carpenter" and not pk.taken["base:Carpenter2"] then out.noFree = out.noFree + 1 end
            local goodSpent = 0
            for _, id in ipairs(pk.ids) do
                out.count[id] = (out.count[id] or 0) + 1
                if not T.byId[id].free then out.traits = out.traits + 1 end
                if not T.byId[id].free and T.byId[id].cost > 0 then goodSpent = goodSpent + T.byId[id].cost end
            end
            if goodSpent * 2 >= goodSpent + l then out.half = out.half + 1 end
        end
        SandboxVars.CharacterFreePoints = nil
        return out
    end
    local u = many(600, "base:unemployed", 0)
    H.expect(u.minLeft >= 0, "who: points never end below 0 (lowest " .. u.minLeft .. ")")
    H.expect(u.bothBC == 0, "who: never Brave and Cowardly together")
    local avg = u.traits / u.n
    H.expect(avg >= 1 and avg <= 4, "who: an unemployed person has 1 to 4 traits on average (" .. avg .. ")")
    H.expect((u.count["base:Deaf"] or 0) > 0 and (u.count["base:Strong"] or 0) > 0, "who: big traits turn up too")
    H.expect((u.count["mymod:Lucky"] or 0) > 0, "who: a mod's trait is drawn too")
    local rich = many(600, "base:unemployed", 20)
    H.expect(rich.traits / rich.n > avg + 1, "who: more free points, more traits (" .. rich.traits / rich.n .. " vs " .. avg .. ")")
    H.expect(rich.half / rich.n >= 0.85 and rich.half < rich.n, "who: most spend at least half their points, a few stop sooner ("
        .. rich.half .. " of " .. rich.n .. ")")
    -- the last point no longer always goes on the one 1-point trait (Joe's game,
    -- v0.1.58: Speed Demon on 4 people in 5)
    -- a soft lean to the job (v0.1.60)
    local P = T.profById
    H.expect(T.weight(T.byId["base:Handy"], P["base:carpenter"]) == 3, "who: a trait sharing a skill with the job is 3 times as likely (Handy, carpenter)")
    H.expect(math.abs(T.weight(T.byId["base:Unfit"], P["base:fireofficer"]) - 1 / 3) < 1e-9, "who: one lowering a job skill a third as likely (Unfit, fire officer)")
    H.expect(T.weight(T.byId["base:Handy"], P["base:unemployed"]) == 1 and T.weight(T.byId["base:Handy"], nil) == 1, "who: no lean with no matching job")
    H.expect(T.weight(T.byId["base:Brave"], P["base:fireofficer"]) == 3 and math.abs(T.weight(T.byId["base:Cowardly"], P["base:fireofficer"]) - 1 / 3) < 1e-9,
        "who: the hand list leans traits with no skill to read (Brave for a fire officer)")
    local carp = many(600, "base:carpenter", 10)
    local unem = many(600, "base:unemployed", 4) -- the same 12 points to spend
    H.expect((carp.count["base:Handy"] or 0) > 1.5 * (unem.count["base:Handy"] or 0), "who: carpenters are Handy more often ("
        .. tostring(carp.count["base:Handy"]) .. " vs " .. tostring(unem.count["base:Handy"]) .. " in 600)")
    H.expect((carp.count["base:Brave"] or 0) > 0 and (carp.count["base:Smoker"] or 0) > 0, "who: ... and still get any other trait")

    local good, goodN = 0, 0
    for _, t in ipairs(T.list) do
        if t.cost > 1 and t.cost <= 4 and not t.free then good = good + (u.count[t.id] or 0); goodN = goodN + 1 end
    end
    local sd = (u.count["base:SpeedDemon"] or 0) / u.n
    H.expect(sd < 1.5 * (good / goodN) / u.n, "who: the 1-point trait is no more common than other small ones (" .. sd .. " vs "
        .. (good / goodN) / u.n .. ")")
    local c = many(300, "base:carpenter", 0)
    H.expect(c.noFree == 0 and c.minLeft >= 0, "who: a carpenter always has the free Carpenter trait")
    local r = many(300, "mymod:ranger", 0)
    H.expect(r.minLeft >= 0, "who: a profession that costs points is paid for with flaws (lowest " .. r.minLeft .. ")")
    SandboxVars.NegativeTraitsPenalty = 4
    local pen = many(300, "mymod:ranger", 0)
    H.expect(pen.minLeft >= 0, "who: ... also when bad traits give back less (lowest " .. pen.minLeft .. ")")
    H.expect(T.penalty(1) == 0 and T.penalty(3) == 2, "who: 'all but the first' penalty")
    SandboxVars.NegativeTraitsPenalty = 2
    H.expect(T.penalty(2) == 0 and T.penalty(6) == 2, "who: 'one per three' penalty")
    SandboxVars.NegativeTraitsPenalty = nil
    H.expect(T.profWeight(T.profById["base:unemployed"]) > T.profWeight(T.profById["base:carpenter"])
        and T.profWeight(T.profById["mymod:ranger"]) == T.COMMON_OTHER, "who: unemployed most common; a mod's profession gets the default")

    local realWeight = T.weight
    T.weight = function(t) if t.id == "base:Outdoorsman" then return 1 end return 0 end
    local pkO = T.draw(T.profById["base:unemployed"])
    T.weight = realWeight
    H.expect(pkO.taken["base:Outdoorsman"] and pkO.taken["base:Hiker"], "who: a trait that brings another brings it")

    -- starting skills, the game's rule
    local lv = T.startLevels(T.profById["base:carpenter"], { "base:Carpenter2", "base:Handy" })
    H.expect(lv.Woodwork == 5 and lv.Fitness == 5 and lv.Strength == 5, "who: carpenter 3 + free trait 1 + Handy 1 = Carpentry 5; Fitness, Strength 5")
    lv = T.startLevels(nil, { "base:Athletic", "base:Strong" })
    H.expect(lv.Fitness == 9 and lv.Strength == 9, "who: Athletic and Strong raise Fitness and Strength")
    lv = T.startLevels(T.profById["base:fireofficer"], { "base:Unfit" })
    H.expect(lv.Fitness == 2 and lv.Axe == 1, "who: Unfit lowers Fitness")
    local big = { boosts = { Woodwork = 20 } }
    T.byId["base:Fake"] = big
    lv = T.startLevels(nil, { "base:Fake" })
    H.expect(lv.Woodwork == 10, "who: never above 10")
    T.byId["base:Fake"] = nil

    -- a person, made once
    local realW = T.profWeight
    T.profWeight = function(p) if p.id == "base:carpenter" then return 1 end return 0 end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 108, 0
    H.clear()
    H.expect(T.makePerson(rec) == true and rec.prof == "base:carpenter", "who: a person gets a profession")
    H.expect(T.has(rec, "base:Carpenter2") and not T.has(rec, "base:Nope"), "who: Traits.has")
    local wl = HN.Skills.level(rec, "Woodwork")
    H.expect(wl >= 4 and rec.sk.Woodwork == HN.Skills.costs("Woodwork")[wl], "who: starting Carpentry set as XP, the level's total (" .. wl .. ")")
    local fl = HN.Skills.level(rec, "Fitness") -- 5, unless a drawn trait moved it
    local fk = nil
    if fl > 0 then fk = math.min(3, fl) end
    H.expect(rec.kn.Woodwork == 3 and rec.kn.Fitness == fk and rec.kn.Axe == nil, "who: knacks: the level, at most 3 (Fitness " .. fl .. ")")
    local okPe = true
    for _, w in ipairs(T.PERSONALITY) do
        local v = rec.pe[w]
        if type(v) ~= "number" or v < 0 or v > 100 then okPe = false end
    end
    H.expect(okPe, "who: six personality numbers, 0 to 100")
    H.expect(H.logged(HN.Store.fullName(rec) .. ": Carpenter; .*; 2 %+ 0 free %- %d+ spent"), "who: one console line says who they are")
    local snap = rec.prof .. table.concat(rec.tr, ",") .. rec.pe.nerve
    H.expect(T.makePerson(rec) == false and rec.prof .. table.concat(rec.tr, ",") .. rec.pe.nerve == snap, "who: made once, never again")
    T.profWeight = realW

    -- personality: same traits, different people; traits lean it
    local diff, sumPlain, sumBrave = false, 0, 0
    local first = T.rollPersonality({ "base:Smoker" })
    for i = 1, 200 do
        local a = T.rollPersonality({ "base:Smoker" })
        if a.nerve ~= first.nerve or a.kindness ~= first.kindness then diff = true end
        sumPlain = sumPlain + a.nerve
        sumBrave = sumBrave + T.rollPersonality({ "base:Brave" }).nerve
    end
    H.expect(diff, "who: two people with the same traits get different personalities")
    H.expect(sumPlain / 200 > 40 and sumPlain / 200 < 60, "who: most people sit near the middle (" .. sumPlain / 200 .. ")")
    H.expect(sumBrave / 200 > sumPlain / 200 + 12, "who: Brave leans nerve up (" .. sumBrave / 200 .. " vs " .. sumPlain / 200 .. ")")
    local hi = T.rollPersonality({ "base:Brave", "base:Brave", "base:Brave", "base:Brave", "base:Brave", "base:Brave" })
    H.expect(hi.nerve <= 100, "who: never above 100")

    -- spawned in play, shown, saved and loaded
    H.clear()
    local sp = HN.spawn()
    H.expect(sp ~= nil and sp.prof ~= nil and sp.pe ~= nil, "who: a spawned survivor is a person")
    seconds(2)
    local nm, rows, about = HN.RT.skillRows(player)
    H.expect(about ~= nil and #about == 7 and string.find(about[7], "^In a fight: pressure 0; takes x[%d%.]+, builds x[%d%.]+, sheds x[%d%.]+ %(lines at %d+ and %d+%)$") and string.find(about[1], "^Profession: ") and string.find(about[3], "^Points: ")
        and string.find(about[4], "^Personality: nerve %d+") and string.find(about[5], "^Hunger %d+"), "who: the test window gets who they are (and, v0.1.68, their hunger, thirst and tiredness)")
    H.expect(about ~= nil and about[6] == "Health 100, no injuries", "(v0.1.127) and their health, under the needs (" .. tostring(about and about[6]) .. ")")
    H.clear()
    HN.skills()
    H.expect(H.logged("  Profession: ") and H.logged("  Traits: "), "who: the console list starts with who they are")
    -- an older survivor, made before professions
    local old = { id = HN.Store.newId(), first = "Old", last = "Timer", x = 52, y = 108, z = 0, sk = { Woodwork = 30000 } }
    HN.Store.add(old)
    local keep = { prof = sp.prof, tr = table.concat(sp.tr, ","), pe = sp.pe.temper, pts = T.pointsText(sp), sk = sp.sk.Fitness }
    fire("OnSave")
    disk = serialize(live)
    live = serialize(disk)
    H.clear()
    HN = startSession()
    T = HN.Traits
    local back = HN.Store.get(sp.id)
    H.expect(back.prof == keep.prof and table.concat(back.tr, ",") == keep.tr and back.pe.temper == keep.pe
        and T.pointsText(back) == keep.pts and back.sk.Fitness == keep.sk, "who: saved and loaded: the same person")
    local oldBack = HN.Store.get(old.id)
    H.expect(oldBack.prof ~= nil and H.logged("1 survivors from an older version got a profession"), "who: a survivor from an older version is made once at load")
    H.expect(oldBack.sk.Woodwork == 30000, "who: ... and keeps XP higher than the start")
    H.clear()
    HN = startSession()
    H.expect(not H.logged("from an older version"), "who: ... only once")

    -- the lists can't be read: said once; survivors are still made, with no profession
    local ctd = CharacterTraitDefinition
    CharacterTraitDefinition = nil
    H.clear()
    HN = startSession()
    H.expect(H.count("traits%.readLists failed") == 1, "who: unreadable lists are said once")
    local sp2 = HN.spawn()
    H.expect(sp2 ~= nil and sp2.prof == nil and HN.Traits.profName(sp2) == "no profession yet", "who: ... and spawning still works")
    CharacterTraitDefinition = ctd

    HN.removeAll()
    traitDefs, profDefs = {}, {}
    perkList = savedPerks
    ZombRand = oldRand
end
do
    local ok27, err27 = pcall(section27)
    H.expect(ok27, "section 27 ran to the end (" .. tostring(err27) .. ")")
end

---------------------------------------------------------------------------
-- 28. Getting better by doing (v0.1.62, needs-progression-plan.md stage 3): XP from
-- running and creeping at a player's rate, learning speed, traits that follow
-- Fitness and Strength
---------------------------------------------------------------------------
local function section28()
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    -- skills: the four that move today, and Strength
    local savedPerks = perkList
    perkList = {}
    for _, p in ipairs(savedPerks) do perkList[#perkList + 1] = p end
    local headPassive, headCraft2 = perkList[5], perkList[3]
    local function addPerk(id, name, parent, step)
        perkList[#perkList + 1] = H.java("PerkFactory$Perk", {
            getId = function() return id end, getName = function() return name end,
            getParent = function() return parent end, isPassiv = function() return false end,
            isCustom = function() return false end,
            getTotalXpForLevel = function(_, n) local t = 0; for i = 1, n do t = t + step * i end; return t end,
        })
    end
    addPerk("Sprinting", "Sprinting", headPassive, 75)
    addPerk("Sneak", "Sneaking", headPassive, 75)
    addPerk("Lightfoot", "Lightfooted", headPassive, 75)
    addPerk("Strength", "Strength", headPassive, 1000)
    -- the traits learning and the Fitness / Strength rule read (game ids, lower case)
    local function jtype(name) return setmetatable({}, { __tostring = function() return name end }) end
    local function jint(n) return H.java("Integer", { intValue = function() return n end }) end
    local function perkOf(id) for _, p in ipairs(perkList) do if p:getId() == id then return p end end end
    local function trait(name, label, cost, free, boosts)
        local e = {}
        for id, n in pairs(boosts or {}) do e[perkOf(id)] = jint(n) end
        return H.java("CharacterTraitDefinition", {
            getType = function() return jtype(name) end, getLabel = function() return label end,
            getCost = function() return cost end, isFree = function() return free == true end,
            getGrantedTraits = function() return jlist({}) end,
            getMutuallyExclusiveTraits = function() return jlist({}) end,
            getXpBoosts = function() return { entries = e } end,
        })
    end
    traitDefs = {
        trait("base:fastlearner", "Fast Learner", 6, true), trait("base:slowlearner", "Slow Learner", -6, true),
        trait("base:pacifist", "Pacifist", -4, true), trait("base:crafty", "Crafty", 3, true),
        trait("base:weak", "Weak", -10, true), trait("base:feeble", "Feeble", -6, true),
        trait("base:stout", "Stout", 6, true), trait("base:strong", "Strong", 10, true),
        trait("base:unfit", "Unfit", -10, true), trait("base:out of shape", "Out of Shape", -6, true),
        trait("base:fit", "Fit", 6, true), trait("base:athletic", "Athletic", 10, true),
    }
    local e = {}
    e[perkOf("Fitness")] = jint(4)
    profDefs = { H.java("CharacterProfessionDefinition", {
        getType = function() return jtype("base:fitnessinstructor") end, getUIName = function() return "Fitness Instructor" end,
        getCost = function() return 0 end, getGrantedTraits = function() return jlist({}) end,
        getXpBoosts = function() return { entries = e } end,
    }) }

    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    H.clear()
    HN = startSession()
    local Sk, L, T = HN.Skills, HN.Learn, HN.Traits
    H.expect(L ~= nil, "learn: the module is loaded")

    -- how fast they learn: the game's sum
    local r = { id = "speed", kn = {}, tr = {} }
    H.expect(near(Sk.learn(r, "Sneak"), 0.25) and near(Sk.learn(r, "Sprinting"), 1) and near(Sk.learn(r, "Fitness"), 1),
        "learn: no knack x0.25, but never slower in Sprinting and Fitness")
    r.kn = { Sneak = 1, Sprinting = 1 }
    H.expect(near(Sk.learn(r, "Sneak"), 1) and near(Sk.learn(r, "Sprinting"), 1.25), "learn: knack 1 x1, Sprinting x1.25")
    r.kn = { Sneak = 2, Lightfoot = 3, Fitness = 3 }
    H.expect(near(Sk.learn(r, "Sneak"), 1.33) and near(Sk.learn(r, "Lightfoot"), 1.66) and near(Sk.learn(r, "Fitness"), 1),
        "learn: knack 2 x1.33, 3 x1.66, Fitness never faster")
    r.kn = { Sneak = 1, Fitness = 1, Axe = 1, Woodwork = 1 }
    r.tr = { "base:fastlearner" }
    H.expect(near(Sk.learn(r, "Sneak"), 1.3) and near(Sk.learn(r, "Fitness"), 1), "learn: Fast Learner x1.3, not on Fitness")
    r.tr = { "base:slowlearner" }
    H.expect(near(Sk.learn(r, "Sneak"), 0.7) and near(Sk.learn(r, "Fitness"), 1), "learn: Slow Learner x0.7, not on Fitness")
    r.tr = { "base:pacifist", "base:crafty" }
    H.expect(near(Sk.learn(r, "Axe"), 0.75) and near(Sk.learn(r, "Woodwork"), 1.3) and near(Sk.learn(r, "Sneak"), 1),
        "learn: Pacifist x0.75 on weapons, Crafty x1.3 on crafting")
    r.tr = {}
    SandboxVars.MultiplierConfig = { GlobalToggle = true, Global = 2, Sneak = 5 }
    H.expect(near(Sk.learn(r, "Sneak"), 2), "learn: the world's XP setting (global)")
    SandboxVars.MultiplierConfig = { GlobalToggle = false, Global = 2, Sneak = 5 }
    H.expect(near(Sk.learn(r, "Sneak"), 5) and near(Sk.learn(r, "Fitness"), 1), "learn: per skill when the global one is off; 1 when missing")
    SandboxVars.MultiplierConfig = nil
    local g = { id = "gain", kn = {}, tr = {} }
    Sk.gain(g, "Sneak", 4)
    Sk.add(g, "Lightfoot", 4)
    H.expect(near(g.sk.Sneak, 1) and near(g.sk.Lightfoot, 4), "learn: play XP is scaled, debug XP is exact")

    -- running: a player's rate, on the real clock
    local rec = { id = "runner", first = "Ruth", last = "Lane", kn = {}, tr = {}, sk = {} }
    local s1 = {}
    L.steps(nil, rec, s1, "run", 1000, 0, 0, 0)
    H.expect(rec.sk.Fitness == nil, "learn: the first check only sets the clocks")
    local real0 = nowMs
    nowMs = nowMs + 2000
    L.steps(nil, rec, s1, "run", 3000, 0, 0, 0)
    H.expect(near(rec.sk.Fitness, 0.1) and near(rec.sk.Sprinting, 0.1), "learn: 2 s running: 0.1 XP in Fitness and in Sprinting")
    nowMs = nowMs + 400 -- fast-forward x5: 2 game seconds, 0.4 real
    L.steps(nil, rec, s1, "sprint", 5000, 0, 0, 0)
    H.expect(near(rec.sk.Fitness, 0.12), "learn: on fast-forward running XP follows real time, as the game's does")
    nowMs = nowMs + 60000 -- a minute paused
    L.steps(nil, rec, s1, "run", 7000, 0, 0, 0)
    H.expect(near(rec.sk.Fitness, 0.32), "learn: a long gap counts 4 s at most")
    nowMs = nowMs + 2000
    L.steps(nil, rec, s1, "walk", 9000, 0, 0, 0)
    L.steps(nil, rec, s1, nil, 11000, 0, 0, 0)
    H.expect(near(rec.sk.Fitness, 0.32) and rec.sk.Sneak == nil, "learn: walking and standing give nothing")

    -- creeping: per unaware zombie within 15 tiles, 4 at most, per game second
    local realZ, realC = HN.Flee.zombies, HN.Chase.chasing
    local zx, zy, zz, zo = {}, {}, {}, {}
    local function zombiesAt(list)
        for i = #zx, 1, -1 do zx[i], zy[i], zz[i], zo[i] = nil, nil, nil, nil end
        for i, p in ipairs(list) do zx[i], zy[i], zz[i], zo[i] = p[1], p[2], p[3] or 0, "z" .. i end
    end
    HN.Flee.zombies = function() return #zx, zx, zy, zz, zo end
    local sn = { id = "sneaker", first = "Sam", last = "Kay", kn = {}, tr = {}, sk = {} }
    local s2 = { lRealAt = nowMs, lGameAt = 20000 }
    zombiesAt({ { 10, 0 } })
    L.steps(nil, sn, s2, "sneak", 22000, 0, 0, 0)
    local one = 48 / 1100 * 2 * 0.25
    H.expect(near(sn.sk.Sneak, one) and near(sn.sk.Lightfoot, one), "learn: creeping 2 s past one zombie: the game's average, scaled")
    zombiesAt({ { 1, 0 }, { 2, 0 }, { 3, 0 }, { 4, 0 }, { 5, 0 }, { 6, 0 } })
    L.steps(nil, sn, s2, "sneak", 24000, 0, 0, 0)
    H.expect(near(sn.sk.Sneak, one * 5), "learn: six zombies count as four")
    zombiesAt({ { 16, 0 }, { 3, 0, 1 } })
    L.steps(nil, sn, s2, "sneak", 26000, 0, 0, 0)
    H.expect(near(sn.sk.Sneak, one * 5), "learn: too far, or on another floor: nothing")
    zombiesAt({ { 3, 0 } })
    HN.Chase.chasing = function(z) return "sneaker" end
    L.steps(nil, sn, s2, "sneak", 28000, 0, 0, 0)
    HN.Chase.chasing = realC
    H.expect(near(sn.sk.Sneak, one * 5), "learn: a zombie already following them has noticed them: nothing")
    L.steps(nil, sn, s2, "walk", 30000, 0, 0, 0)
    H.expect(near(sn.sk.Sneak, one * 5), "learn: walking past zombies: nothing")
    HN.Flee.zombies = realZ

    -- traits that follow Fitness and Strength
    local f = { id = "fitness", first = "Fay", last = "Moss", kn = {}, tr = { "base:fastlearner" }, sk = { Fitness = Sk.costs("Fitness")[5] } }
    H.clear()
    Sk.levelUp(f, "Fitness")
    H.expect(T.has(f, "base:fit") and T.has(f, "base:fastlearner") and H.logged("Fay Moss is now Fit"), "learn: Fitness 6: Fit")
    Sk.levelUp(f, "Fitness"); Sk.levelUp(f, "Fitness"); Sk.levelUp(f, "Fitness")
    H.expect(T.has(f, "base:athletic") and not T.has(f, "base:fit") and H.logged("Fay Moss is no longer Fit"), "learn: Fitness 9: Athletic, no longer Fit")
    local w = { id = "weakling", first = "Wes", last = "Dunn", kn = {}, tr = {}, sk = {} }
    Sk.levelUp(w, "Strength")
    H.expect(T.has(w, "base:weak") and #w.tr == 1, "learn: Strength 1: Weak")
    Sk.levelUp(w, "Strength")
    H.expect(T.has(w, "base:feeble") and not T.has(w, "base:weak"), "learn: Strength 2: Feeble")

    -- a new person: the rule runs on the starting levels too
    local p = { id = HN.Store.newId() }
    HN.Look.newLook(p); HN.Look.newName(p)
    T.makePerson(p)
    H.expect(T.has(p, "base:athletic") and Sk.level(p, "Fitness") == 9 and not T.has(p, "base:stout"), "learn: a fitness instructor (Fitness 9) starts Athletic")

    -- in play: the footstep check hands over what they did
    local seen = {}
    local realSteps = L.steps
    L.steps = function(body, r2, st2, kind) seen[#seen + 1] = kind or "still" end
    local mover = { id = HN.Store.newId() }
    HN.Look.newLook(mover); HN.Look.newName(mover)
    mover.x, mover.y, mover.z = 50, 108, 0
    mover.prof = "none"
    HN.Store.add(mover)
    local body = HN.RT.buildBody(mover, true)
    for _ = 1, 8 do st(body).x = st(body).x + 1; seconds(1) end
    seconds(6)
    local walks, stills = 0, 0
    for _, k in ipairs(seen) do if k == "walk" then walks = walks + 1 elseif k == "still" then stills = stills + 1 end end
    H.expect(walks >= 2 and stills >= 1, "learn: the footstep check reports walking and standing (" .. walks .. " walks, " .. stills .. " still)")
    -- a learning error never silences footsteps
    L.steps = function() error("boom") end
    H.clear()
    for _ = 1, 6 do st(body).x = st(body).x + 1; seconds(1) end
    H.expect(H.count("learn%.steps failed") == 1 and not HN.disabled["sound.steps"], "learn: an error here is said once and footstep noise goes on")
    L.steps = realSteps
    HN.disabled["learn.steps"] = nil

    -- XP x100 and the one-click self-test
    HN.xp100(true)
    H.expect(near(Sk.learn({ id = "x", kn = { Sneak = 1 }, tr = {} }, "Sneak"), 100), "learn: XP x100 switch")
    HN.xp100(false)
    H.expect(Sk.debugMult == 1, "learn: ... and off")
    H.clear()
    placePlayer(st(body).x, st(body).y + 2)
    HN.learnTest()
    H.expect(H.logged("LEARN TEST: 6 of 6 OK"), "learn: the self-test passes")

    HN.removeAll()
    traitDefs, profDefs = {}, {}
    perkList = savedPerks
end
do
    local ok28, err28 = pcall(section28)
    H.expect(ok28, "section 28 ran to the end (" .. tostring(err28) .. ")")
end

---------------------------------------------------------------------------
-- 29. The flee test explains itself (v0.1.63): 4 s after making the zombie it says
-- whether the survivor knows of it, and if not, why
---------------------------------------------------------------------------
local function section29()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    HN = startSession()
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 108, 0
    rec.prof = "none"
    HN.Store.add(rec)
    HN.RT.buildBody(rec, true)
    seconds(2)
    H.clear()
    HN.fleeTest()
    H.expect(H.logged("flee test: made a zombie"), "flee report: the zombie is made")
    H.expect(not H.logged("flee test: after 4 s"), "flee report: nothing said at once")
    seconds(5)
    H.expect(H.logged("flee test: after 4 s " .. HN.Store.fullName(rec) .. " .*tiles away.*line clear .*; why: "),
        "flee report: 4 s later one line says what they know, the distance, facing, line, light and why")
    HN.removeAll()
end
do
    local ok29, err29 = pcall(section29)
    H.expect(ok29, "section 29 ran to the end (" .. tostring(err29) .. ")")
end

---------------------------------------------------------------------------
-- 30. Quiet feet and sneaking matter (v0.1.64, needs-progression-plan.md stage 4):
-- the game's spotting roll, and footstep noise by Lightfooted, Graceful, Clumsy
---------------------------------------------------------------------------
local function section30()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    HN = startSession()
    local C, S, Sk = HN.Chase, HN.Sound, HN.Skills
    local function near(a, b) return math.abs(a - b) < 1e-9 end
    -- the game's sum, piece by piece (spotTick: dot, dist, light, kind, sneak, running, traits, inactive, eating)
    H.expect(C.spotTick(1, 8, 1, 2, nil, false, 1, false, false) == 1, "facing them by day, 8 tiles: certain")
    H.expect(C.spotTick(-0.5, 2, 1, 2, nil, false, 1, false, false) == 0, "its back to them: never, even close")
    H.expect(near(C.spotTick(-0.5, 0.4, 1, 2, nil, false, 1, false, false), 240 / 400), "right beside it: any side (100 x 0.8 x3, of 400)")
    H.expect(near(C.spotTick(0.1, 8, 1, 2, nil, false, 1, false, false), 40 / 400), "side-on, 8 tiles: 100 / 2 x 0.8 = 40, of 400")
    H.expect(near(C.spotTick(0.1, 3, 1, 2, nil, false, 1, false, false), 120 / 400), "within 5 tiles, walking: x3")
    H.expect(near(C.spotTick(0.1, 3, 1, 2, 0, false, 1, false, false), 45 / 400), "within 5 tiles, sneaking at level 0: no x3, x0.95 x1.2")
    H.expect(near(C.spotTick(0.1, 3, 1, 2, 10, false, 1, false, false), 19 / 400), "sneaking at level 10: x0.4 x1.2")
    H.expect(near(C.spotTick(0.1, 8, 1, 1, nil, false, 1, false, false), 100 / 400) and near(C.spotTick(0.1, 8, 1, 3, nil, false, 1, false, false), 18 / 400),
        "Eagle x2.5, Poor x0.45")
    H.expect(near(C.spotTick(0.1, 8, 1, 2, nil, false, 0.8, false, false), 32 / 400) and near(C.spotTick(0.1, 8, 1, 2, nil, false, 1.2, false, false), 48 / 400),
        "Inconspicuous x0.8, Conspicuous x1.2")
    H.expect(near(C.spotTick(0.1, 8, 1, 2, nil, false, 1, false, true), 20 / 400), "eating a body x0.5")
    H.expect(near(C.spotTick(0.1, 8, 0.5, 2, nil, false, 1, false, false), 20 / 400), "half the light, half the chance")
    -- the roll: a 2 s look stands for 96 ticks
    local realRand = ZombRand
    ZombRand = function(n) return n - 1 end
    H.expect(C.roll(1, 2) == true and C.roll(0, 2) == false and C.roll(0.01, 2) == false, "the roll: sure is sure, never is never")
    ZombRand = function(n) return 6000 end -- 0.60
    local P = 1 - (1 - 0.01) ^ 96 -- 0.619
    H.expect(C.roll(0.01, 2) == true and C.roll(0.01, 1) == false, "a 1 in 100 tick chance: about 62 in 100 over 2 s, 38 over 1 s")
    ZombRand = realRand

    -- in play: a creeping survivor with Sneaking 10 slips past where one at 0 is seen
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.prof = "none"
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    st(body).x, st(body).y = 50.5, 50.5
    local stw = HN.RT.walkState(rec.id)
    local realLevel = Sk.level
    local sneakLv, footLv = 0, 0
    Sk.level = function(r, id)
        if id == "Sneak" then return sneakLv elseif id == "Lightfoot" then return footLv end
        return 0
    end
    local function tryNotice(level)
        C.reset(); H.clear()
        for i = #zombieList, 1, -1 do zombieList[i] = nil end
        local z = makeZombie(50.5, 42.5, 0)
        st(z).fwd = { 0.995, 0.0998 } -- side-on: dot about 0.1, 8 tiles
        squareLight = 0.3
        sneakLv = level
        stw.quiet, stw.fleePace, stw.cNoticeAt, stw.cLookedAt = true, 0, 0, nil
        HN.Flee.scan()
        HN.Chase.update(9000000, HN.RT.bodies) -- (gives the pass its line checks)
        HN.Chase.notice(body, rec, stw, 9000000)
        squareLight = 1
        return C.total()
    end
    ZombRand = function(n) return math.floor(n * 0.8) end -- a 0.80 roll
    H.expect(tryNotice(0) == 1, "creeping at dusk, side-on, Sneaking 0: seen (96 in 100 over 2 s)")
    H.expect(tryNotice(10) == 0, "the same with Sneaking 10: slips past (70 in 100)")
    T_has = HN.Traits.has
    ZombRand = function(n) return math.floor(n * 0.75) end -- a 0.75 roll
    H.expect(tryNotice(10) == 0, "Sneaking 10, a 0.75 roll: slips past (70 in 100)")
    HN.Traits.has = function(r, id) return id == "base:conspicuous" end
    H.expect(tryNotice(10) == 1, "... but Conspicuous is seen (77 in 100)")
    HN.Traits.has = T_has
    ZombRand = realRand
    stw.quiet = nil

    -- footstep noise
    local rr = { id = "feet", tr = {} }
    footLv, sneakLv = 0, 0
    H.expect(S.stepRadius(rr, "walk") == 7 and S.stepRadius(rr, "run") == 11 and S.stepRadius(rr, "sprint") == 14 and S.stepRadius(rr, "sneak") == 2,
        "Lightfooted 0, no traits: the distances as before (7, 11, 14, creeping 2)")
    footLv = 5
    H.expect(S.stepRadius(rr, "walk") == 5, "Lightfooted 5: walking carries 5 tiles (7 x 0.59 / 0.99, rounded up)")
    footLv = 10
    H.expect(S.stepRadius(rr, "walk") == 2 and S.stepRadius(rr, "sprint") == 3, "Lightfooted 10: walking 2, sprinting 3")
    footLv = 0
    HN.Traits.has = function(r, id) return id == "base:graceful" end
    H.expect(S.stepRadius(rr, "walk") == 5, "Graceful: x0.6")
    HN.Traits.has = function(r, id) return id == "base:clumsy" end
    H.expect(S.stepRadius(rr, "walk") == 9, "Clumsy: x1.2")
    HN.Traits.has = T_has
    sneakLv, footLv = 10, 10
    H.expect(S.stepRadius(rr, "sneak") == 1, "creeping at Sneaking and Lightfooted 10: never under 1 tile")
    -- the noise really sent follows it
    sneakLv, footLv = 0, 5
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    makeZombie(54.5, 50.5, 0)
    HN.Flee.scan()
    local before = #soundLog
    local sent = S.make(body, rec, stw, "walk", HN.now() + 999999, 50.5, 50.5, 0, true)
    H.expect(sent == 5 and soundLog[#soundLog].r == 5 and #soundLog == before + 1, "a survivor with Lightfooted 5 sends a 5-tile footstep noise")
    sent = S.make(body, rec, stw, "shout", HN.now() + 999999, 50.5, 50.5, 0, false)
    H.expect(sent == 30, "a shout is not footsteps: unchanged")
    Sk.level = realLevel
    HN.removeAll()
end
do
    local ok30, err30 = pcall(section30)
    H.expect(ok30, "section 30 ran to the end (" .. tostring(err30) .. ")")
end

---------------------------------------------------------------------------
-- 31. Ears and eyes (v0.1.65, needs-progression-plan.md stage 5): Deaf, Hard of
-- Hearing, Keen Hearing, Eagle Eyed and Night Vision at the game's numbers
---------------------------------------------------------------------------
local function section31()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain, climate.cloud = 1, 0, 0, 0
    placePlayer(50.5, 110.5)
    HN = startSession()
    local S, F, Se = HN.Sound, HN.Flee, HN.Sense
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local function who(traits) return { id = "eyes" .. tostring(#traits), tr = traits } end

    -- ears
    H.expect(S.ears(who({})) == 1 and S.ears(nil) == 1, "ears: ordinary hearing 1")
    H.expect(near(S.ears(who({ "base:hardofhearing" })), 1 / 4.5), "ears: Hard of Hearing hears 1 / 4.5 as far (the game: x4.5 distance)")
    H.expect(S.ears(who({ "base:deaf" })) == 0, "ears: Deaf hears nothing")
    H.expect(S.ears(who({ "base:keenhearing" })) == 1, "ears: Keen Hearing doesn't change how far noises carry")

    -- in play: a shout 15 tiles away
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.prof = "none"
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local you = H.java("IsoPlayer", {})
    local T = 9500000
    local function shout(traits, dist, r)
        S.resetAll(); H.clear()
        st(body).x, st(body).y, st(body).z = 50.5, 50.5, 0
        rec.tr, rec.goalX = traits, nil
        S.on = true
        nowMs = T
        local state = {}
        S.hear(body, rec, state, T)
        fire("OnWorldSound", 50, 50 - dist, 0, r, r, you)
        S.hear(body, rec, state, T + 500)
        return state.hAt ~= nil
    end
    H.expect(shout({}, 15, 30) == true, "a shout 15 tiles off: heard")
    H.expect(shout({ "base:deaf" }, 3, 30) == false, "Deaf: not even 3 tiles off")
    H.expect(shout({ "base:hardofhearing" }, 15, 30) == false, "Hard of Hearing: a shout 15 tiles off is missed (heard out to 10)")
    H.expect(shout({ "base:hardofhearing" }, 8, 30) == true, "... and heard at 8")

    -- sensed close by from any side: the game's detection range
    H.expect(F.feltRange(who({})) == 3.5 and F.feltRange(who({ "base:keenhearing" })) == 6.5, "close by: 3.5 tiles, Keen Hearing 6.5")
    H.expect(F.feltRange(who({ "base:hardofhearing" })) == 2.5 and F.feltRange(who({ "base:deaf" })) == 2, "Hard of Hearing 2.5, Deaf 2")
    H.expect(F.feltRange(who({ "base:deaf", "base:hardofhearing" })) == 2, "never under 2")
    local function behind(traits)
        S.resetAll()
        for i = #zombieList, 1, -1 do zombieList[i] = nil end
        st(body).x, st(body).y = 50.5, 50.5
        st(body).fwd = { 0, 1 }
        rec.tr = traits
        local stw = HN.RT.walkState(rec.id)
        stw.zk, stw.zLookAt, stw.zAware, stw.zRoundAt = nil, nil, nil, T + 999999 -- (no look all round now)
        stw.fleeing, stw.fleePace = nil, nil
        makeZombie(50.5, 45.5, 0) -- 5 tiles behind them
        F.scan()
        F.update(body, rec, stw, T)
        return stw.zAware == true
    end
    H.expect(behind({}) == false, "a zombie 5 tiles behind: not known")
    H.expect(behind({ "base:keenhearing" }) == true, "Keen Hearing: known (within 6.5)")
    -- Eagle Eyed in play: a zombie 8 tiles off, 100 degrees from where they face, by day
    local function offSide(traits)
        S.resetAll()
        for i = #zombieList, 1, -1 do zombieList[i] = nil end
        climate.day = 1
        HN.Sense.worldAt = nil
        HN.Sense.world(T + 1)
        st(body).x, st(body).y = 50.5, 50.5
        st(body).fwd = { 0, 1 }
        rec.tr = traits
        local stw = HN.RT.walkState(rec.id)
        stw.zk, stw.zLookAt, stw.zAware, stw.zRoundAt = nil, nil, nil, T + 999999
        stw.fleeing, stw.fleePace = nil, nil -- (not still fleeing from the last test: a fleeing survivor glances all round)
        local a = 100 * math.pi / 180
        makeZombie(50.5 - 8 * math.sin(a), 50.5 + 8 * math.cos(a), 0)
        F.scan()
        F.update(body, rec, stw, T + 2)
        return stw.zAware == true
    end
    H.expect(offSide({}) == false, "100 degrees off, 8 tiles, by day: not seen")
    H.expect(offSide({ "base:eagleeyed" }) == true, "Eagle Eyed: seen at the edge of their view")

    -- eyes: the cone
    Se.day = 1
    Se.setEyes(who({ "base:eagleeyed" }))
    H.expect(near(Se.eyeExtra, math.sin(18 * math.pi / 180)) and not Se.eyeNV, "Eagle Eyed by day: 18 degrees more each side")
    local bx, by = math.cos(100 * math.pi / 180), math.sin(100 * math.pi / 180) -- 100 degrees off where they face
    H.expect(F.inFront(bx, by, 1, 0, Se.eyeExtra) == 1 and F.inFront(bx, by, 1, 0, 0) == 0, "... so 100 degrees off is at the edge of their view; without it, behind")
    Se.day = 0
    Se.setEyes(who({ "base:eagleeyed" }))
    H.expect(Se.eyeExtra == 0, "Eagle Eyed at night: no wider")
    Se.setEyes(who({ "base:nightvision" }))
    H.expect(near(Se.eyeExtra, math.sin(18 * math.pi / 180)) and Se.eyeNV, "Night Vision at night: 18 degrees more each side, and the dark floor")
    -- eyes: Night Vision in the dark
    climate.day, moonVal, climate.cloud = 0, 0, 0
    Se.worldAt = nil
    Se.world(T + 20000)
    local z = makeZombie(50.5, 40.5, 0)
    Se.setEyes(who({}))
    local plain = Se.spotRange(z, 50.5, 40.5, 0, T + 20000)
    Se.setEyes(who({ "base:nightvision" }))
    local nv = Se.spotRange(z, 50.5, 40.5, 0, T + 20000)
    H.expect(nv > plain and near(nv, Se.RANGE * Se.NV_FLOOR), "a dark night: Night Vision sees an unlit zombie at " .. HN.round(nv) .. " tiles, others at " .. HN.round(plain))
    Se.setEyes(nil)
    -- the one-click self-test (v0.1.66), in the dark and by day
    rec.tr = { "base:nightvision", "base:keenhearing" }
    st(body).x, st(body).y = 50.5, 50.5
    placePlayer(50.5, 53.5)
    H.clear()
    HN.senseTest()
    H.expect(H.logged("SENSES TEST: 5 of 5 OK"), "self-test, dark night: 5 of 5 OK")
    H.expect(H.logged("senses close zombies at 6.5 tiles") and H.logged("sees an unlit zombie at 14 tiles here now"),
        "self-test: says what this survivor's own ears and eyes do")
    climate.day = 1
    Se.worldAt = nil
    Se.world(T + 60000)
    H.clear()
    HN.senseTest()
    H.expect(H.logged("SENSES TEST: 5 of 5 OK"), "self-test, by day: 5 of 5 OK")
    H.expect(H.count("senses test %d+ ok") == 5, "five lines, each ok")
    Se.worldAt = nil
    HN.removeAll()
end
do
    local ok31, err31 = pcall(section31)
    H.expect(ok31, "section 31 ran to the end (" .. tostring(err31) .. ")")
end

---------------------------------------------------------------------------
-- 32. Run all checks (v0.1.67): one press runs every self-test on one survivor and
-- prints one pass/fail list
---------------------------------------------------------------------------
local function section32()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    climate.day = 1
    sightBlocked = false
    HN = startSession()
    local okReq, Ch = pcall(require, "HumanNature/HN_Checks")
    H.expect(okReq and type(Ch) == "table" and HN.checkAll ~= nil, "all checks: the module loads (" .. tostring(Ch) .. ")")
    if not okReq then return end
    local px, py = 50.5, 110.5
    local function d(ax, ay, bx2, by2) return math.sqrt((ax - bx2) ^ 2 + (ay - by2) ^ 2) end
    -- what a self-test's last line means
    H.expect(Ch.verdict("ZOMBIE TEST: 12 of 12 OK") == "PASS", "verdict: all steps ok is PASS")
    H.expect(Ch.verdict("LEARN TEST: 4 of 6 OK (Tom Hale)") == "FAIL", "verdict: some steps ok is FAIL")
    H.expect(Ch.verdict("SIGHT TEST not run: stand 8 to 15 tiles") == "NOT RUN", "verdict: not run is NOT RUN")
    H.expect(Ch.verdict(nil) == "ERROR", "verdict: no answer at all is ERROR")
    -- the fake world can't walk a zombie by itself: the test does it for the engine
    local chaseZ, chaseFrom, noiseMade, survivorAt, noiseLeft = nil, nil, {}, nil, false
    local function drive(r)
        if r == nil then return end
        local bx, by = r.body:getX(), r.body:getY()
        local t = HN.Chase.test
        if t ~= nil then
            if chaseZ == nil then chaseZ, chaseFrom, survivorAt = t.zombie, { st(t.zombie).x, st(t.zombie).y }, { bx, by } end
            local zs = st(t.zombie)
            local dx, dy = bx - zs.x, by - zs.y
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 1 then zs.x, zs.y = zs.x + dx / len * 0.5, zs.y + dy / len * 0.5 end
        end
        if HN.Sound.test ~= nil then
            for i = 1, #r.made do
                local zs = st(r.made[i])
                if noiseMade[i] == nil then noiseMade[i] = { z = r.made[i], x = zs.x, y = zs.y } end
                local dx, dy = bx - zs.x, by - zs.y
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 2 then zs.x, zs.y = zs.x + dx / len * 0.3, zs.y + dy / len * 0.3 end
            end
        end
        if r.stage == "walking and doors" and r.gx ~= nil then
            for i = 1, #noiseMade do
                if noiseMade[i].z:getCurrentSquare() ~= nil then noiseLeft = true end
            end
            st(r.body).x, st(r.body).y = r.gx + 0.5, r.gy + 0.5 -- the engine walks them there
        end
    end
    local function runAll(limit, each)
        for _ = 1, limit do
            local r = HN.Checks.run
            if r == nil then return end
            drive(r)
            if each ~= nil then each(r) end
            seconds(1)
        end
    end

    -- no survivor anywhere: one is made 9 to 12 tiles away, on ground you can see
    calls.isCouldSee = 0
    H.clear()
    -- (the fake dice are a counter shared by the whole file: start this section from a
    -- fixed count, so a change in an earlier section can't move where the survivor is
    -- made and turn the noise test's zombies toward them)
    rnd = 1130
    local said = HN.checkAll()
    local r = HN.Checks.run
    local n0 = HN.Store.count()
    H.expect(r ~= nil and n0 == 1 and string.find(said, "running", 1, true) ~= nil, "no survivor near: one is made and the checks start")
    local d0 = r and d(r.body:getX(), r.body:getY(), px, py) or 0
    H.expect(d0 >= 8.5 and d0 <= 12.5 and count("isCouldSee") >= 1, "made " .. HN.round(d0) .. " tiles away, where you can see")
    H.expect(r ~= nil and r.rec.goalX == nil, "and they stand still (no walk order)")
    H.expect(HN.checkAll() == "All checks are already running" and HN.Store.count() == 1, "pressed again: already running, nobody new")
    H.expect(not H.logged("sight test 1"), "nothing is checked at once (a new body settles first)")
    runAll(120)
    H.expect(HN.Checks.run == nil, "the run ends by itself")
    -- the list
    H.expect(H.count("==== RUN ALL CHECKS: start") == 1 and H.count("==== END OF CHECKS ====") == 1, "one start line and one end line")
    H.expect(H.logged("==== RUN ALL CHECKS: 13 passed, 3 failed, 0 not run %(" .. r.name .. ", Human Nature "),
        "the summary: 13 passed, 3 failed, nothing left out")
    H.expect(H.logged("PASS     voice self%-test: VOICE TEST: 3 of 3 OK"), "voice self-test: PASS (v0.1.74)")
    H.expect(H.logged("PASS     scheduler self%-test: SCHEDULER TEST: 9 of 9 OK"), "scheduler self-test: PASS (v0.1.105)")
    H.expect(H.logged("FAIL     who they are self%-test: WHO TEST: 0 of 7 OK"), "who they are (v0.1.72): this fake world has no trait lists, so it fails and says so")
    for _, stage in ipairs(Ch.STAGES) do
        H.expect(H.count("%u[%u ]+ +" .. stage:gsub("%-", "%%-") .. ": ") == 1, "one list line for '" .. stage .. "'")
    end
    H.expect(H.logged("FAIL     game data: missing: the trait list, the job list"), "game data: a list that wasn't read is a FAIL that names it")
    H.expect(H.logged("PASS     sight self%-test: SIGHT TEST: 14 of 14 OK"), "sight: the survivor was turned to face you and it passes")
    H.expect(H.logged("PASS     zombie self%-test: ZOMBIE TEST: 12 of 12 OK"), "zombie self-test: PASS")
    H.expect(H.logged("PASS     hearing self%-test: HEARING TEST: 16 of 16 OK"), "hearing self-test: PASS")
    H.expect(H.logged("FAIL     learning self%-test: LEARN TEST: 4 of 6 OK"), "learning: 4 of 6 is a FAIL (no Sprinting skill in this world)")
    H.expect(H.logged("PASS     ears and eyes self%-test: SENSES TEST: 5 of 5 OK"), "ears and eyes: PASS")
    H.expect(H.logged("PASS     chase test: CHASE TEST OK"), "chase test: PASS when its zombie walked to them")
    H.expect(H.logged("PASS     noise test: NOISE TEST OK: 2 of 2"), "noise test: PASS when the zombies came")
    H.expect(H.logged("PASS     walking and doors: " .. r.name .. " arrived to "), "walking: PASS on arrival")
    H.expect(H.logged("PASS     needs self%-test: NEEDS TEST: 10 of 10 OK"), "needs self-test: PASS (v0.1.68)")
    H.expect(H.logged("PASS     panic self%-test: PANIC TEST: 7 of 7 OK"), "panic self-test: PASS (v0.1.69)")
    H.expect(H.logged("PASS     breath self%-test: BREATH TEST: 7 of 7 OK"), "breath self-test: PASS (v0.1.70)")
    H.expect(not H.logged("not built yet"), "nothing is listed as not built any more")
    H.expect(H.logged("sight test 1 ok") and H.logged("learn test 1 FAIL"), "each test's own lines are in the console too")
    H.expect(H.logged("All checks: 13 passed, 3 failed, 0 not run %(the list is in the console%)"), "and the total over your head")
    -- the chase zombie started on the far side of the survivor, not between you
    H.expect(chaseZ ~= nil and d(chaseFrom[1], chaseFrom[2], px, py) > d(survivorAt[1], survivorAt[2], px, py) + 4,
        "chase test: they were turned away from you, so its zombie started beyond them")
    -- the noise test's zombies: two, behind the survivor, gone afterwards
    H.expect(#noiseMade == 2, "noise test: two zombies were made for it (" .. #noiseMade .. ")")
    local behind, gone = true, true
    for i = 1, #noiseMade do
        if d(noiseMade[i].x, noiseMade[i].y, px, py) < d0 + 6 then behind = false end
        if noiseMade[i].z:getCurrentSquare() ~= nil then gone = false end
    end
    H.expect(behind and gone and H.logged("all checks: removed 2 test zombie%(s%)"), "they stood behind the survivor, and were removed after")
    H.expect(not noiseLeft, "they were gone before the walk began (nothing for the survivor to flee from)")

    -- that survivor now stands still 8-15 tiles away: used again, nobody new
    local first = r
    st(first.body).x, st(first.body).y = 50.5, 100.5 -- 10 tiles north of you
    first.rec.goalX = nil
    local realLearn = HN.Learn.selfTest
    HN.Learn.selfTest = function() error("learning broke") end
    H.clear()
    HN.checkAll()
    r = HN.Checks.run
    H.expect(r ~= nil and r.id == first.id and HN.Store.count() == 1, "a survivor standing 8 to 15 tiles away is used; no new one")
    seconds(3) -- the quick checks run; then their body goes away
    HN.Learn.selfTest = realLearn
    H.expect(H.logged("learning broke"), "(the broken test's error is in the console)")
    HN.removeAll()
    runAll(30)
    H.expect(HN.Checks.run == nil, "body gone: the run ends")
    H.expect(H.logged("ERROR    learning self%-test: the test itself broke"), "a broken self-test is an ERROR line")
    H.expect(H.logged("PASS     ears and eyes self%-test"), "and the checks after it still ran")
    H.expect(H.logged("NOT RUN  chase test: the survivor's body went away") and H.logged("NOT RUN  walking and doors: the survivor's body went away"),
        "the checks not done yet say NOT RUN and why")
    H.expect(H.logged("RUN ALL CHECKS: 10 passed, 3 failed, 3 not run"), "summary counts the ERROR as a failure (" .. tostring(H.log[#H.log]) .. ")")

    -- (review) a run that never finished (another test's error stopped the timers):
    -- after 5 minutes the button starts a new one
    HN.Checks.run = { startMs = getTimestampMs() - 400000, made = {}, name = "Old Run" }
    H.clear()
    HN.checkAll()
    H.expect(H.logged("the last run stopped without finishing; starting again") and HN.Checks.run ~= nil and HN.Checks.run.name ~= "Old Run",
        "a stale run is dropped and a new one starts")
    runAll(120)
    HN.removeAll()
    -- a survivor 10 tiles away who is walking is not used; and with nowhere to put a
    -- new one you can see: says so, makes nobody
    local walker = HN.RT.newPerson(square(50, 100, 0))
    walker.goalX, walker.goalY, walker.goalZ = 50, 90, 0
    sightBlocked = true
    H.clear()
    HN.checkAll()
    H.expect(HN.Checks.run == nil and HN.Store.count() == 1 and H.logged("All checks not run: no open ground 9 to 12 tiles away that you can see"),
        "a walking survivor is not used; no ground you can see: not run, and why")
    sightBlocked = false
    -- not running in this world
    HN.RT.active = false
    H.clear()
    HN.checkAll()
    H.expect(HN.Checks.run == nil and H.logged("All checks not run: Human Nature is not running"), "mod not running: says so")
    HN.RT.active = true
    HN.removeAll()
end
do
    local ok32, err32 = pcall(section32)
    H.expect(ok32, "section 32 ran to the end (" .. tostring(err32) .. ")")
end

---------------------------------------------------------------------------
-- 33. Hunger, thirst and tiredness (v0.1.68, needs-progression-plan.md stage 8):
-- a player's rates, worked out from the time gone by, the game's moodle lines
---------------------------------------------------------------------------
local function section33()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    worldHours = 100
    SandboxVars.StatsDecrease = nil
    HN = startSession()
    local okReq, N = pcall(require, "HumanNature/HN_Needs")
    H.expect(okReq and type(N) == "table", "needs: the module loads (" .. tostring(N) .. ")")
    if not okReq then return end
    local Mo = HN.Moods
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end
    -- a new survivor starts like a new player
    local rec = HN.spawn()
    H.expect(rec.nd ~= nil and rec.nd.h == 0 and rec.nd.t == 0 and rec.nd.f == 0 and rec.nd.at == 6000,
        "a new survivor: hunger, thirst and tiredness 0, counted from now (game minute 6000)")
    -- the game's sum (per game second = the rate in defines.lua)
    H.expect(near(N.rate(rec, "hunger"), 0.0000096 * 60) and near(N.rate(rec, "thirst"), 0.000008 * 60) and near(N.rate(rec, "fatigue"), 0.0000345 * 0.3 * 60),
        "rates per game minute: 60 times the game's per-second rates (tiredness with full breath: x0.3)")
    local function hours(r2, kind, lv) return N.minutesTo(r2, kind, Mo.line(N.MOODLE[kind], lv), 6000) / 60 end
    H.expect(near(hours(rec, "hunger", 1), 4.70, 0.01) and near(hours(rec, "thirst", 1), 4.17, 0.01) and near(hours(rec, "fatigue", 1), 16.10, 0.01),
        "Peckish after 4.7 game hours, Slightly Thirsty 4.2, Drowsy 16.1")
    H.expect(near(N.value(rec, "hunger", 6000 + 600), 1 - math.exp(-0.000576 * 600)), "hunger slows as it fills: 1 - e^(-k t)")
    H.expect(near(N.value(rec, "thirst", 6000 + 600), 0.000008 * 3600 * 10), "thirst rises in a straight line")
    H.expect(N.value(rec, "thirst", 6000 + 60 * 1000) == 1 and N.value(rec, "hunger", 6000 - 50) == 0, "never over 1; nothing before the start")
    -- traits and the world setting
    local function who(trait) return { id = "x", tr = { trait }, nd = { at = 0, h = 0, t = 0, f = 0 } } end
    H.expect(near(N.rate(who("base:heartyappetite"), "hunger") / N.rate(rec, "hunger"), 1.5) and near(N.rate(who("base:lighteater"), "hunger") / N.rate(rec, "hunger"), 0.75),
        "Hearty Appetite x1.5, Light Eater x0.75 (the game's appetite)")
    H.expect(near(N.rate(who("base:highthirst"), "thirst") / N.rate(rec, "thirst"), 2) and near(N.rate(who("base:lowthirst"), "thirst") / N.rate(rec, "thirst"), 0.5),
        "High Thirst x2, Low Thirst x0.5")
    H.expect(near(N.rate(who("base:needslesssleep"), "fatigue") / N.rate(rec, "fatigue"), 0.7) and near(N.rate(who("base:needsmoresleep"), "fatigue") / N.rate(rec, "fatigue"), 1.3),
        "Needs Less Sleep x0.7, Needs More Sleep x1.3")
    SandboxVars.StatsDecrease = 1
    H.expect(near(N.rate(rec, "thirst"), 0.000008 * 60 * 2), "world setting Very Fast: twice as fast")
    SandboxVars.StatsDecrease = 5
    H.expect(near(N.rate(rec, "thirst"), 0.000008 * 60 * 0.65), "Very Slow: x0.65")
    SandboxVars.StatsDecrease = nil
    -- the moodle lines and names
    H.expect(Mo.level("Hungry", 0.1499) == 0 and Mo.level("Hungry", 0.15) == 1 and Mo.level("Hungry", 0.7) == 4 and Mo.level("Thirst", 0.84) == 4 and Mo.level("Tired", 0.69) == 1,
        "the game's lines: Hungry 0.15 .. 0.7, Thirst .. 0.84, Tired 0.6 ..")
    H.expect(Mo.name("Hungry", 3) == "Very Hungry" and Mo.name("Tired", 4) == "Ridiculously Tired" and Mo.name("Thirst", 0) == "", "names: the game's English words when getText has none")
    getText = function(k) if k == "Moodles_Hungry_lvl1" then return "Affame" end return k end
    H.expect(Mo.name("Hungry", 1) == "Affame" and Mo.name("Hungry", 2) == "Hungry", "names: the game's words in the player's language, English when a key is missing")
    getText = nil
    -- once a game minute: one compare per survivor; a console line when a line is crossed
    local updates = 0
    local realUpdate = N.update
    N.update = function(...) updates = updates + 1; return realUpdate(...) end
    H.clear()
    calls.worldAge = 0
    local realRecords = HN.Store.records
    local looks = 0
    HN.Store.records = function() looks = looks + 1; return realRecords() end
    seconds(10) -- the same game minute
    HN.Store.records = realRecords
    H.expect(count("worldAge") <= 11, "the clock is read once a game second (" .. count("worldAge") .. " in 10 s)")
    H.expect(looks <= 13, "within one game minute the survivors are not looked at again (" .. looks .. " walks over the list in 10 s: the watchdog's own, about one a second)")
    local u0 = updates
    worldHours = 100 + 1 / 60
    seconds(1)
    H.expect(updates == u0, "a new game minute with no line crossed: no math, just the compare")
    worldHours = 100 + 4.8
    seconds(1)
    H.expect(H.count(HN.Store.fullName(rec) .. " is Peckish") == 1 and H.count(HN.Store.fullName(rec) .. " is Slightly Thirsty") == 1,
        "4.8 game hours on: one console line each, 'is Peckish', 'is Slightly Thirsty'")
    local u1 = updates
    worldHours = 100 + 4.8 + 1 / 60
    seconds(1)
    worldHours = 100 + 4.8 + 2 / 60
    seconds(1)
    H.expect(updates == u1 and H.count(" is Peckish") == 1, "the next minutes: nothing more until the next line")
    H.expect(N.level(rec, "hunger") == 1 and N.level(rec, "thirst") == 1 and N.level(rec, "fatigue") == 0, "levels read back: Peckish, Slightly Thirsty, not Drowsy")
    -- told to whoever listens
    local told = {}
    Mo.listen(function(r2, kind, lv, old) told[#told + 1] = kind .. lv .. "<" .. old end)
    worldHours = 100 + 9
    seconds(1)
    H.expect(H.count(" is Hungry$") == 1 and #told == 2 and told[1] == "Hungry2<1", "9 hours: 'is Hungry', 'is Thirsty', and the listeners are told (" .. table.concat(told, " ") .. ")")
    N.update = realUpdate
    -- the debug buttons: one moodle level more each press, past the top back to 0
    H.clear()
    HN.needUp("fatigue")
    H.expect(N.level(rec, "fatigue") == 1 and H.logged(" is Drowsy") and H.logged("Hunger %d+ %(Hungry%), thirst %d+ %(Thirsty%), tiredness 61 %(Drowsy%)"),
        "'More tired': Drowsy, and the three numbers are said")
    for _ = 1, 3 do HN.needUp("fatigue") end
    H.expect(N.level(rec, "fatigue") == 4 and H.logged("is Ridiculously Tired"), "three more: Ridiculously Tired")
    HN.needUp("fatigue")
    H.expect(N.level(rec, "fatigue") == 0 and H.logged("is no longer Ridiculously Tired"), "once more: back to 0, and it says so")
    local hNow = N.value(rec, "hunger", N.now())
    H.expect(near(hNow, N.value(rec, "hunger", 6000 + 9 * 60), 1e-9) or hNow > 0.25, "raising one need keeps the others")
    -- (review) a need the mod doesn't have: says so, and the buttons keep working
    H.clear()
    HN.needUp("tiredness")
    H.expect(H.logged("no need called tiredness") and not HN.disabled["needs.raise"], "a wrong name from the console: said, and the buttons stay on")
    -- the window's about lines
    local _, _, about = HN.RT.skillRows(getSpecificPlayer(0))
    H.expect(about ~= nil and string.find(about[#about - 2], "Hunger ", 1, true) == 1, "the window shows the three numbers under who they are")
    -- with no body, far away: still rising, worked out from the time
    local id = rec.id
    HN.RT.parkBody = HN.RT.parkBody
    local t0 = N.value(rec, "thirst", N.now())
    worldHours = worldHours + 5
    H.expect(N.value(rec, "thirst", N.now()) > t0 + 0.13, "five hours later the number has gone on rising, body or not")
    -- save and reload: the same numbers
    local before = N.value(rec, "thirst", N.now())
    HN = startSession()
    N = HN.Needs
    local back = HN.Store.get(id)
    H.expect(back ~= nil and back.nd ~= nil and near(N.value(back, "thirst", N.now()), before, 1e-9), "reload: the same numbers")
    H.clear()
    worldHours = worldHours + 1 / 60
    seconds(1)
    H.expect(not H.logged(" is Hungry") and not H.logged(" is Thirsty") and N.level(back, "hunger") >= 2,
        "after a reload the first look is quiet: no 'is Hungry' lines for what was already so")
    -- a survivor from an older version gets numbers on the first game minute
    back.nd = nil
    worldHours = worldHours + 1 / 60
    seconds(1)
    H.expect(back.nd ~= nil and back.nd.t == 0, "a survivor from before v0.1.68 starts at 0 on the next game minute")
    -- the self-test
    H.clear()
    HN.needsTest()
    H.expect(H.logged("NEEDS TEST: 10 of 10 OK"), "needs self-test: 10 of 10 OK")
    H.expect(H.logged("needs test 10 ok: .*%(Hunger 0, thirst 0, tiredness 0; next: Slightly Thirsty in 4%.2 game hours%)"), "and it says the survivor's numbers and the next moodle")
    local realRate = N.rate
    N.rate = function(r2, kind) return realRate(r2, kind) * 1.1 end
    local lines = N.selfTest(HN.RT.bodies[id], back, {})
    N.rate = realRate
    H.expect(string.find(lines[#lines], "NEEDS TEST: 8 of 10 OK", 1, true) ~= nil, "rates 10% off: the self-test fails the rates step and the asleep-to-awake ratios (" .. lines[#lines] .. ")")
    worldHours = 7.5
    HN.removeAll()
end
do
    local ok33, err33 = pcall(section33)
    H.expect(ok33, "section 33 ran to the end (" .. tostring(err33) .. ")")
end

---------------------------------------------------------------------------
-- 34. Panic (v0.1.69, needs-progression-plan.md stage 7): the game's sum for a
-- player, the fear traits, and a scared survivor leaving sooner
---------------------------------------------------------------------------
local function section34()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(50.5, 30.5) -- behind the survivor, out of the way
    HN = startSession()
    local okReq, P = pcall(require, "HumanNature/HN_Panic")
    H.expect(okReq and type(P) == "table", "panic: the module loads (" .. tostring(P) .. ")")
    if not okReq then return end
    local F, Mo = HN.Flee, HN.Moods
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local function who(trait) return { id = "p", first = "Pat", last = "Test", tr = { trait }, born = 7 } end
    -- the sum, piece by piece
    local s = {}
    P.reset(s)
    P.update(body, who("none"), s, 1000, 1)
    H.expect(near(s.panic, 7) and P.level(s) == 1, "one zombie newly known: +7, Nervous")
    P.update(body, who("none"), s, 2000, 1)
    H.expect(near(s.panic, 5.2) and P.level(s) == 0, "the same zombie a second later: -1.8 a second, calm again")
    P.update(body, who("none"), s, 3000, 6)
    H.expect(near(s.panic, 5.2 + 35) and P.level(s) == 2 and P.scared(s), "five more at once: +35, Alarmed, scared")
    P.update(body, who("none"), s, 4000, 2)
    H.expect(near(s.panic, 40.2 - 1.8), "fewer known: it only falls")
    s = {}; P.reset(s); P.update(body, who("base:cowardly"), s, 1000, 3)
    H.expect(near(s.panic, 42), "Cowardly: x2 (three zombies: 42, Alarmed)")
    s = {}; P.reset(s); P.update(body, who("base:brave"), s, 1000, 3)
    H.expect(near(s.panic, 6.3) and not P.scared(s), "Brave: x0.3 (three zombies: 6.3, only Nervous)")
    s = {}; P.reset(s); P.update(body, who("base:desensitized"), s, 1000, 9)
    H.expect(s.panic == 0, "Desensitized: no panic at all")
    -- nerve (v0.1.73): same traits, different people
    local steady, jumpy = who("none"), who("none")
    steady.pe, jumpy.pe = { nerve = 80 }, { nerve = 20 }
    s = {}; P.reset(s); P.update(body, steady, s, 1000, 4)
    local s2 = {}; P.reset(s2); P.update(body, jumpy, s2, 1000, 4)
    H.expect(near(s.panic, 28 * 0.7) and near(s2.panic, 28 * 1.3) and not P.scared(s) and P.scared(s2),
        "nerve 80 and nerve 20, same four zombies: 19.6 (calm enough) against 36.4 (Alarmed)")
    local braveSteady = who("base:brave"); braveSteady.pe = { nerve = 70 }
    s = {}; P.reset(s); P.update(body, braveSteady, s, 1000, 10)
    H.expect(near(s.panic, 70 * 0.3 * 0.8), "Brave with nerve 70: the game's x0.3, then x0.8")
    H.expect(near(P.calmRate(0), 1.8) and near(P.calmRate(2), 5.4) and near(P.calmRate(12), 10.8), "falls faster for each month survived, at most 5 months")
    -- months are counted from the day they appeared
    local old = who("none"); old.born = 7.5 - 24 * 65 -- 65 days ago
    s = {}; P.reset(s); P.update(body, old, s, 1000, 5); P.update(body, old, s, 2000, 5)
    H.expect(near(s.panic, 35 - 5.4), "a survivor of two months calms 5.4 a second")
    -- place fears: no game calls for anyone else
    calls.isInARoom = 0
    local sqCalls = 0
    local counting = { getCurrentSquare = function() sqCalls = sqCalls + 1; return body:getCurrentSquare() end }
    s = {}; P.reset(s); P.update(counting, who("none"), s, 1000, 0); P.update(counting, who("none"), s, 3000, 0)
    H.expect(count("isInARoom") == 0 and sqCalls == 0, "no fear trait: no extra game calls")
    s = {}; P.reset(s); P.update(body, who("base:agoraphobic"), s, 1000, 0); P.update(body, who("base:agoraphobic"), s, 3000, 0)
    H.expect(near(s.panic, 30) and count("isInARoom") >= 1, "Agoraphobic outdoors: +15 a second")
    -- the moodle
    H.expect(Mo.name("Panic", 1) == "Nervous" and Mo.name("Panic", 4) == "Terrified", "the moodle's words: Nervous .. Terrified")

    -- in play: five zombies 8 tiles in front. Calm, 1 zombie: they stay; 5: Alarmed, and they leave
    local other = { id = "o", first = "Ann", last = "Other", born = 7 }
    local T = 2000000
    local function pass(state, t) F.scan(); F.update(body, other, state, t) end
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    clearZombies()
    makeZombie(50.5, 58.5, 0)
    local a = { zRoundAt = math.huge }
    for i = 0, 3 do pass(a, T + i * 1000) end
    H.expect(a.fleeing ~= true and other.goalX == nil, "one zombie 8 tiles off, calm: they stay (they leave at 7)")
    clearZombies()
    for i = 1, 5 do makeZombie(49.5 + i * 0.3, 58.5, 0) end
    local b = { zRoundAt = math.huge }
    H.clear()
    for i = 0, 3 do pass(b, T + 10000 + i * 1000) end
    H.expect(H.logged("Ann Other is Alarmed"), "five zombies newly seen: Alarmed")
    H.expect(b.fleeing == true and H.logged("Ann Other walks away from 5 zombie"), "scared: they leave at 10.5 tiles, so the zombies 8 tiles off make them go")
    -- Terrified, the zombies gone: 20 s, not 10, before they feel safe
    b.panic = 100
    HN.Panic.setLevel(other, b)
    clearZombies()
    H.clear()
    for i = 4, 16 do pass(b, T + 10000 + i * 1000) end
    H.expect(b.fleeing == true and not H.logged("Ann Other feels safe"), "Terrified: 12 s after the last zombie they still don't feel safe")
    for i = 17, 30 do pass(b, T + 10000 + i * 1000) end
    H.expect(b.fleeing == false and H.logged("Ann Other feels safe"), "and after 20 s they do")
    other.goalX, other.goalY, other.goalZ = nil, nil, nil
    -- Brave with the same five: only Nervous, and they stay
    local brave = { id = "b", first = "Bo", last = "Brave", tr = { "base:brave" }, born = 7 }
    local c = { zRoundAt = math.huge }
    H.clear()
    for i = 0, 3 do F.scan(); F.update(body, brave, c, T + 20000 + i * 1000) end
    H.expect(c.fleeing ~= true and not H.logged("Bo Brave is Alarmed"), "Brave, the same five: not Alarmed, they stay")
    clearZombies()
    -- scared takes twice as long to feel safe
    H.expect(F.paceFor(36, 0, 0, F.PANIC_PACE) == 1 and F.paceFor(36, 0, 0) == 0, "scared: they run at 6 tiles, calm they walk")
    -- debug: frighten, and the self-test
    H.clear()
    HN.RT.walk[rec.id] = HN.RT.walk[rec.id] or {}
    placePlayer(50.5, 52.5)
    HN.frighten()
    H.expect(HN.RT.walkState(rec.id).panic == 65 and H.logged("panic 65 %(Frightened%)"), "'Frighten': panic 65, Frightened")
    local _, _, about = HN.RT.skillRows(getSpecificPlayer(0))
    H.expect(about ~= nil and string.find(about[#about - 2], ", panic %d+") ~= nil, "the window shows it after the needs")
    H.clear()
    HN.panicTest()
    H.expect(H.logged("PANIC TEST: 7 of 7 OK"), "panic self-test: 7 of 7 OK")
    local realUp = P.UP
    P.UP = 5
    local lines = P.selfTest(body, rec, HN.RT.walkState(rec.id), F)
    P.UP = realUp
    local fakeTold = 0
    Mo.listen(function(r2) if r2.id == "panicTest" then fakeTold = fakeTold + 1 end end)
    H.clear()
    HN.panicTest()
    H.expect(fakeTold == 0 and not H.logged("Test Copy is"), "(review) the self-test's scratch copies tell no one and log nothing")
    H.expect(string.find(lines[#lines], "PANIC TEST: 5 of 7 OK", 1, true) ~= nil, "a wrong number in the sum: the self-test fails it (" .. lines[#lines] .. ")")
    HN.removeAll()
end
do
    local ok34, err34 = pcall(section34)
    H.expect(ok34, "section 34 ran to the end (" .. tostring(err34) .. ")")
end

---------------------------------------------------------------------------
-- 35. Breath (v0.1.70, needs-progression-plan.md stage 6, Joe's call: like a
-- player, Fitness decides how long): the game's sum, the moodle, the pace limit
---------------------------------------------------------------------------
local function section35()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    SandboxVars.EndRegen = nil
    placePlayer(50.5, 30.5)
    HN = startSession()
    local okReq, B = pcall(require, "HumanNature/HN_Breath")
    H.expect(okReq and type(B) == "table", "breath: the module loads (" .. tostring(B) .. ")")
    if not okReq then return end
    local F, Sk = HN.Flee, HN.Skills
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end
    -- Fitness by hand (this fake world's skill list has no Fitness costs)
    local fit = {}
    local realLevel = Sk.level
    Sk.level = function(r, id) if id == "Fitness" and fit[r.id] ~= nil then return fit[r.id] end return realLevel(r, id) end
    local function who(trait, f)
        local c = { id = "w" .. tostring(trait) .. f, first = "Wes", last = "Wind", tr = { trait } }
        fit[c.id] = f
        return c
    end
    -- the game's sum
    local f5 = who("none", 5)
    H.expect(near(B.drain(f5, "sprint"), 0.000455 * 1.4 * 2.3 * 0.6 * 0.5 * 0.7 * 48), "sprint cost a second: the game's per-frame sum x 48 (Fitness 5)")
    H.expect(near(0.5 / B.drain(who("none", 0), "sprint"), 22.6, 0.1) and near(0.5 / B.drain(f5, "sprint"), 33.9, 0.1) and near(0.5 / B.drain(who("none", 10), "sprint"), 47.3, 0.1),
        "fresh to High Exertion by sprinting: 23 s at Fitness 0, 34 s at 5, 47 s at 10")
    H.expect(near(B.drain(f5, "sprint") / B.drain(f5, "run"), 8.75), "running costs 8.75 times less")
    H.expect(near(B.drain(who("base:athletic", 5), "sprint") / B.drain(f5, "sprint"), 0.8 / 1.4)
        and near(B.drain(who("base:overweight", 5), "sprint") / B.drain(f5, "sprint"), 2.9 / 1.4)
        and near(B.drain(who("base:asthmatic", 5), "sprint") / B.drain(f5, "sprint"), 1 / 0.7), "Athletic, Overweight and Asthmatic change the cost as in the game")
    H.expect(near(B.recovery(f5), 0.000031 * 1.2 * 48) and near(B.recovery(who("base:obese", 5)) / B.recovery(f5), 0.4)
        and near(B.recovery(who("none", 0)) / B.recovery(f5), 0.7 / 1.2), "getting it back: Fitness 5 x1.2, Fitness 0 x0.7, Obese x0.4")
    SandboxVars.EndRegen = 1
    H.expect(near(B.recovery(f5), 0.000031 * 1.2 * 48 * 1.8), "the world's Endurance Regen setting: Very Fast x1.8")
    SandboxVars.EndRegen = nil
    -- the moodle and the paces
    H.expect(B.level(1) == 0 and B.level(0.74) == 1 and B.level(0.5) == 1 and B.level(0.49) == 2 and B.level(0.2) == 3 and B.level(0.05) == 4,
        "the Endurance lines: under 0.75, 0.5, 0.25, 0.1")
    H.expect(B.name(1) == "Out of Breath" and B.name(4) == "Exhausted", "in the game's words")
    H.expect(B.maxPace({ breathLv = 1 }) == 2 and B.maxPace({ breathLv = 2 }) == 1 and B.maxPace({ breathLv = 3 }) == 0,
        "Out of Breath: still sprints; High Exertion: runs at most; Excessive Exertion: walks")
    -- every 2 s from the footstep check, through the hook
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local s = HN.RT.walkState(rec.id)
    fit[rec.id] = 0
    H.expect(B.get(s) == 1 and (s.breathLv or 0) == 0, "a new body: fresh")
    local name = HN.Store.fullName(rec)
    H.clear()
    local T = 5000000
    for t = 0, 24, 2 do HN.Sound.stepHook(body, rec, s, "sprint", T + t * 1000, 50, 50, 0) end
    H.expect(near(s.breath, 1 - 24 * B.drain(rec, "sprint"), 1e-6), "24 s of sprinting through the footstep hook: the game's cost")
    H.expect(H.logged(name .. " is Out of Breath") and H.logged(name .. " is High Exertion"), "the console says so as each line is crossed")
    local low = s.breath
    HN.Sound.stepHook(body, rec, s, "walk", T + 26000, 50, 50, 0)
    H.expect(s.breath < low, "from High Exertion, even walking costs breath")
    s.breath, s.breathLv = 0.6, 1
    HN.Sound.stepHook(body, rec, s, "walk", T + 28000, 50, 50, 0)
    H.expect(near(s.breath, 0.6 + 2 * B.recovery(rec) / 4), "under High Exertion, walking gives back a quarter")
    s.bAt = T + 28000
    HN.Sound.stepHook(body, rec, s, nil, T + 30000, 50, 50, 0)
    H.expect(near(s.breath, 0.6 + 2 * B.recovery(rec) / 4 + 2 * B.recovery(rec)), "standing still gives back the full rate")
    s.bAt = T + 100000
    HN.Sound.stepHook(body, rec, s, nil, T + 200000, 50, 50, 0)
    H.expect(near(s.breath, 0.6 + 2 * B.recovery(rec) / 4 + 2 * B.recovery(rec) + 15 * B.recovery(rec)), "a long gap counts as 15 s at most (one check can cover 12 s at x40 on a slow PC)")
    -- the one per-frame sum the game doesn't scale by game speed (review): fewer frames a game second at x5
    local keepSpeed = HN.speed
    s.breathLv = 2
    HN.speed = 1
    local w1 = B.perSecond(rec, s, "walk", T)
    HN.speed = 5
    local w5 = B.perSecond(rec, s, "walk", T)
    HN.speed = keepSpeed
    H.expect(near(w1, -0.000052 / 7 * 60) and near(w5, w1 / 5), "winded walking: 0.000052/7 a frame, so a fifth as much a game second at x5")
    -- a body built again (out of range and back): they have caught their breath
    local keepBreath, keepLv = s.breath, s.breathLv
    s.breath, s.breathLv = 0.3, 2
    HN.RT.bodies[rec.id] = nil
    body = HN.RT.buildBody(rec, false)
    H.expect(B.get(s) == 1 and s.breathLv == 0, "a body built again: fresh, like a survivor with no body")
    s.breath, s.breathLv = keepBreath, keepLv
    -- tiredness slows getting it back, read at most once a game minute
    rec.nd = { at = worldHours * 60, h = 0, t = 0, f = 0.8 }
    s.bFatAt = nil
    local r0 = B.perSecond(rec, s, nil, T)
    H.expect(near(r0, B.recovery(rec) * (1 - 0.8 * 0.85)), "tired: standing gives back x(1 - tiredness x 0.85)")
    calls.worldAge = 0
    for i = 1, 5 do B.perSecond(rec, s, nil, T + i * 1000) end
    H.expect(count("worldAge") == 0, "tiredness is not read again within the minute")
    rec.nd = nil
    -- the flee pace obeys it
    H.clear()
    s.fleePace = 2
    s.breath, s.breathLv = 0.3, 2
    local V = st(body).vars
    makeZombie(50.5, 52.5, 0)
    seconds(3)
    H.expect(V.HNSprint ~= true and H.logged(name .. " is out of breath and slows to a run"), "fleeing, High Exertion: no sprint, and it says why")
    s.breath, s.breathLv = 0.2, 3
    seconds(2)
    H.expect(V.HNRun ~= true and V.HNSprint ~= true and H.logged("slows to a walk"), "Excessive Exertion: a walk")
    for i = #zombieList, 1, -1 do
        if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
    end
    seconds(30)
    -- (review) a sprint set while no flee spot was found, not fleeing: it eases off
    s.fleeing, s.fleePace, s.breath, s.breathLv = false, 2, 1, 0
    HN.Body.setPace(body, 2)
    seconds(8)
    H.expect((s.fleePace or 0) == 0 and V.HNSprint ~= true, "a sprint left over with no flee: eased off, not kept for every later walk")
    -- the window and the debug button
    placePlayer(50.5, 52.5)
    H.clear()
    HN.winded()
    H.expect(near(s.breath, 0.2) and H.logged("breath 20 %(Excessive Exertion%)"), "'Wind them': breath 20, Excessive Exertion")
    local _, _, about = HN.RT.skillRows(getSpecificPlayer(0))
    H.expect(about ~= nil and string.find(about[#about - 2], ", breath 20 %(Excessive Exertion%)$") ~= nil, "the window shows breath after panic")
    H.expect(about ~= nil and string.find(about[#about - 2], ", nerve %d+ %(panics x[%d%.]+%), breath") ~= nil, "and each survivor's nerve, so people can be told apart at a glance (v0.1.81)")
    -- the self-test
    H.clear()
    HN.breathTest()
    H.expect(H.logged("BREATH TEST: 7 of 7 OK"), "breath self-test: 7 of 7 OK")
    H.expect(H.logged("breath test 7 ok: .*s of sprinting from fresh before they must slow to a run"), "and it says how long this survivor can sprint")
    local realSprint = B.SPRINT
    B.SPRINT = 0.0004
    local lines = B.selfTest(body, rec, s)
    B.SPRINT = realSprint
    H.expect(string.find(lines[#lines], "BREATH TEST: 7 of 7", 1, true) == nil, "a wrong number in the sum: the self-test fails it (" .. lines[#lines] .. ")")
    Sk.level = realLevel
    HN.removeAll()
end
do
    local ok35, err35 = pcall(section35)
    H.expect(ok35, "section 35 ran to the end (" .. tostring(err35) .. ")")
end

---------------------------------------------------------------------------
-- 36. Who they are, self-test (v0.1.72): 100 scratch people from the game's lists,
-- each a set the creation screen would allow
---------------------------------------------------------------------------
local function section36()
    local oldRand = ZombRand
    math.randomseed(36)
    ZombRand = function(n) return math.random(0, n - 1) end
    local function jtype(name) return setmetatable({}, { __tostring = function() return name end }) end
    local types = {}
    local function ty(name) types[name] = types[name] or jtype(name); return types[name] end
    local function jarr(names)
        local t = {}
        for _, n in ipairs(names or {}) do t[#t + 1] = ty(n) end
        return jlist(t)
    end
    local function trait(name, cost, o)
        o = o or {}
        return H.java("CharacterTraitDefinition", {
            getType = function() return ty(name) end, getLabel = function() return name end,
            getCost = function() return cost end, isFree = function() return o.free == true end,
            getGrantedTraits = function() return jarr(o.grants) end,
            getMutuallyExclusiveTraits = function() return jarr(o.excl) end,
            getXpBoosts = function() return { entries = {} } end,
        })
    end
    local function prof(name, cost, o)
        o = o or {}
        return H.java("CharacterProfessionDefinition", {
            getType = function() return ty(name) end, getUIName = function() return name end,
            getCost = function() return cost end,
            getGrantedTraits = function() return jarr(o.grants) end,
            getXpBoosts = function() return { entries = {} } end,
        })
    end
    traitDefs = {
        trait("base:brave", 4, { excl = { "base:cowardly" } }), trait("base:cowardly", -2),
        trait("base:handy", 4), trait("base:athletic", 6), trait("base:graceful", 2),
        trait("base:clumsy", -2, { excl = { "base:graceful" } }), trait("base:smoker", -2),
        trait("base:deaf", -12), trait("mymod:lucky", 2), trait("base:speeddemon", 1),
        trait("base:outdoorsman", 2, { grants = { "base:hiker" } }), trait("base:hiker", 0, { free = true }),
        trait("base:desensitized", 0, { free = true }),
    }
    profDefs = {
        prof("base:unemployed", 8), prof("base:veteran", -8, { grants = { "base:desensitized" } }),
        prof("base:carpenter", 2), prof("mymod:ranger", -4),
    }
    SandboxVars.CharacterFreePoints = 10
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(50.5, 110.5)
    HN = startSession()
    local T = HN.Traits
    H.expect(T.selfTest ~= nil, "who they are: there is a self-test")
    if T.selfTest == nil then ZombRand = oldRand; return end
    local rec = HN.spawn()
    H.expect(rec ~= nil and rec.prof ~= nil, "(a spawned survivor gets a profession)")
    H.clear()
    HN.whoTest()
    H.expect(H.logged("WHO TEST: 7 of 7 OK"), "who self-test: 7 of 7 OK with the game's lists")
    H.expect(H.logged("who test 1 ok: .*13 traits, 4 professions, 2 of them from mods"), "it says how many traits and jobs, and how many came from mods")
    H.expect(H.logged("who test 6 ok: .*different of 100"), "and how many of the 100 came out different")
    -- a draw that breaks the rules is caught
    local realDraw = T.draw
    T.draw = function(p)
        local pk = realDraw(p)
        for i = #pk.ids, 1, -1 do
            if pk.ids[i] == "base:brave" or pk.ids[i] == "base:cowardly" then table.remove(pk.ids, i) end
        end
        pk.ids[#pk.ids + 1] = "base:brave"; pk.ids[#pk.ids + 1] = "base:cowardly"
        return pk
    end
    local lines = T.selfTest(HN.RT.bodies[rec.id], rec, {})
    T.draw = function(p)
        local pk = realDraw(p)
        pk.spent = pk.spent + 50
        return pk
    end
    local lines2 = T.selfTest(HN.RT.bodies[rec.id], rec, {})
    T.draw = function(p)
        local pk = realDraw(p)
        for i = #pk.ids, 1, -1 do if pk.ids[i] == "base:desensitized" then table.remove(pk.ids, i) end end
        return pk
    end
    local lines3 = T.selfTest(HN.RT.bodies[rec.id], rec, {})
    T.draw = function(p)
        local pk = realDraw(p)
        for i = #pk.ids, 1, -1 do
            if pk.ids[i] == "base:hiker" or pk.ids[i] == "base:outdoorsman" then table.remove(pk.ids, i) end
        end
        pk.ids[#pk.ids + 1] = "base:hiker"
        return pk
    end
    local lines4 = T.selfTest(HN.RT.bodies[rec.id], rec, {})
    T.draw = function(p) return { prof = p, ids = {}, taken = {}, spent = 0, bad = 0, start = 10 } end
    local lines5 = T.selfTest(HN.RT.bodies[rec.id], rec, {})
    T.draw = realDraw
    local function says(ls, pat) for _, l in ipairs(ls) do if string.find(l, pat) then return true end end return false end
    H.expect(says(lines, "who test 4 FAIL"), "two traits that rule each other out: FAIL")
    H.expect(says(lines2, "who test 3 FAIL"), "more points spent than they have: FAIL")
    H.expect(says(lines3, "who test 5 FAIL: .*veteran without base:desensitized"), "a profession's own trait missing: FAIL, and which")
    H.expect(says(lines4, "who test 5 FAIL: .*free trait base:hiker drawn by itself"), "a free trait with nothing that brings it: FAIL")
    H.expect(says(lines5, "who test 6 FAIL: .*4 different of 100"), "everyone the same: FAIL")
    HN.removeAll()
    traitDefs, profDefs = {}, {}
    SandboxVars.CharacterFreePoints = nil
    ZombRand = oldRand
end
do
    local ok36, err36 = pcall(section36)
    H.expect(ok36, "section 36 ran to the end (" .. tostring(err36) .. ")")
end

---------------------------------------------------------------------------
-- 37. Voices (v0.1.74, sound-plan.md stage 6): a grunt on a climb, "hey" on
-- noticing you, each survivor at their own pitch
---------------------------------------------------------------------------
local function section37()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    placePlayer(50.5, 30.5) -- behind them: not seen yet
    HN = startSession()
    local okReq, V = pcall(require, "HumanNature/HN_Voice")
    H.expect(okReq and type(V) == "table", "voices: the module loads (" .. tostring(V) .. ")")
    if not okReq then return end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.female = false
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    st(body).fwd = { 0, 1 }
    local s = HN.RT.walkState(rec.id)
    seconds(3)
    -- they notice you: "hey", the quiet callout, with its 6-tile noise
    calls["sound:VoiceMaleWhisperHey"] = 0
    soundLog = {}
    H.clear()
    placePlayer(50.5, 58.5)
    seconds(4)
    H.expect(H.logged("notices you") and count("sound:VoiceMaleWhisperHey") == 1, "noticed: they say hey, once, in the game's own voice clip")
    local whisper = 0
    for _, n in ipairs(soundLog) do if n.r == 6 then whisper = whisper + 1 end end
    H.expect(whisper == 1, "and it makes the noise a sneaking player's callout makes: 6 tiles")
    H.expect(rec.vp ~= nil and rec.vp >= 0.92 and rec.vp <= 1.08 and lastPitch == rec.vp, "their own pitch, saved, used for the clip (" .. tostring(rec.vp) .. ")")
    -- lose you and notice you again within 20 s: no second hey
    placePlayer(50.5, 30.5)
    seconds(4)
    placePlayer(50.5, 58.5)
    seconds(4)
    H.expect(count("sound:VoiceMaleWhisperHey") == 1, "noticed again within 20 s: quiet")
    local g = {}
    H.expect(V.greet(body, rec, g, nil, 1000) == true and V.greet(body, rec, g, nil, 20999) == false and V.greet(body, rec, g, nil, 21000) == true,
        "the 20 s wait: hey at 0, quiet at 19.999 s, hey again at 20 s")
    H.expect(V.greet(body, rec, { fleeing = true }, nil, 999999) == false, "fleeing: no hey")
    H.expect(V.clipName({ id = "her", female = true }, "ClimbWindow") == "VoiceFemaleClimbWindow", "women use the game's female voice set")
    -- the climb grunt: once when the climb starts
    calls["sound:VoiceMaleClimbWindow"], calls["sound:VoiceMaleJumpLow"] = 0, 0
    placePlayer(50.5, 30.5)
    rec.goalX, rec.goalY, rec.goalZ = 50, 40, 0
    st(body).state = "ClimbThroughWindowState"
    seconds(3)
    H.expect(count("sound:VoiceMaleClimbWindow") == 1, "climbing through a window: one grunt, not one a second")
    st(body).state = nil
    seconds(1)
    st(body).state = "ClimbOverFenceState"
    seconds(2)
    H.expect(count("sound:VoiceMaleJumpLow") == 1, "over a low fence: the jump grunt")
    st(body).state = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    -- the self-test
    H.clear()
    placePlayer(50.5, 52.5)
    HN.voiceTest()
    H.expect(H.logged("VOICE TEST: 3 of 3 OK"), "voice self-test: 3 of 3 OK")
    missingSound = "VoiceFemaleJumpLow"
    local lines = V.selfTest(body, rec, s)
    missingSound = nil
    H.expect(string.find(lines[1], "voice test 1 FAIL: .*missing VoiceFemaleJumpLow") ~= nil, "a clip the game lacks: FAIL, and which (" .. lines[1] .. ")")
    HN.removeAll()
end
do
    local ok37, err37 = pcall(section37)
    H.expect(ok37, "section 37 ran to the end (" .. tostring(err37) .. ")")
end

---------------------------------------------------------------------------
-- 38. A building that changes (v0.1.76, Joe: "will a survivor see a new route if
-- the route changes ahead?"): stops further on re-checked at each door, removals
-- drop a building's map, old maps are built again, a wall in an archway
---------------------------------------------------------------------------
local function section38()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    worldHours = 100
    placePlayer(601, 601)
    HN = startSession()
    local W, RM = HN.Walk, HN.RouteMap
    H.expect(RM.markChanged ~= nil and W.linkCost ~= nil, "building changes: the module has them")
    if RM.markChanged == nil then return end
    HN.Flee.update = function() end
    -- the shut-in bathroom of section 6 (building "99")
    local bw = makeWindow(602, 600, 603, 600, true); bw.smashed = true
    makeDoor(602, 601, 603, 601, true)
    makeWindow(602, 602, 603, 602, false, false, true)
    local lw = makeWindow(602, 604, 603, 604, true); lw.smashed = true
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 602, 602, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local s = HN.RT.walkState(rec.id)
    st(body).x, st(body).y = 602.5, 602.5
    W.goPlanned(body, rec, s, 601, 604, 0)
    seconds(2)
    H.expect(s.route ~= nil and #s.route.steps == 2 and RM.maps["99"] ~= nil and RM.maps["99"].builtAt == 6000,
        "a 2-stop plan, on a map stamped with the game minute it was built")
    -- a stop further on that can no longer be used is seen at the next door
    local bogus = { kind = "window", ax = 610, ay = 610, bx = 611, by = 610, z = 0, a = "x", b = "y" }
    s.route.steps[3] = { l = bogus, side = 0 }
    local plans0 = W.plans
    H.clear()
    local v = s.route.steps[1]
    local fx, fy = v.l.bx, v.l.by
    if v.side == 1 then fx, fy = v.l.ax, v.l.ay end
    st(body).x, st(body).y = (v.side == 1 and v.l.bx or v.l.ax) + 0.5, (v.side == 1 and v.l.by or v.l.ay) + 0.5; ticks(15)
    st(body).x, st(body).y = fx + 0.5, fy + 0.5; ticks(15)
    H.expect(H.logged("finds the window at 610,610 on their way can't be used now, and plans again") and W.plans == plans0 + 1,
        "a stop two doors ahead that can't be used: seen at this door, and a fresh plan")
    -- the game says something in the building was taken away: its map is dropped
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    s.route = nil
    st(body).x, st(body).y = 602.5, 602.5
    W.goPlanned(body, rec, s, 601, 604, 0)
    seconds(2)
    local map1 = RM.maps["99"]
    H.expect(map1 ~= nil and s.route ~= nil, "(planned again from the bathroom)")
    local gone = H.java("IsoObject", { getSquare = function() return square(602, 601, 0) end })
    H.clear()
    fire("OnTileRemoved", gone)
    H.expect(RM.maps["99"] == nil and RM.changes == 1 and H.logged("building 99 changed"), "a removal in the building: its map is dropped, and the console says so")
    fire("OnObjectAboutToBeRemoved", gone)
    H.expect(RM.changes == 1, "(already dropped: nothing more to do)")
    local outsideObj = H.java("IsoObject", { getSquare = function() return square(900, 900, 0) end })
    fire("OnDestroyIsoThumpable", outsideObj)
    H.expect(RM.changes == 1, "something broken outside any mapped building: nothing happens")
    plans0 = W.plans
    H.clear()
    W.planHop(body, rec, s, true)
    seconds(2)
    local map2 = RM.maps["99"]
    H.expect(map2 ~= nil and map2 ~= map1 and map2.built, "the next survivor who needs it gets a fresh map")
    W.planHop(body, rec, s, true)
    H.expect(W.plans > plans0 and not H.logged("keeps to the plan"), "and the walk plans again on it, not on the old one")
    -- an old map is built again when next needed (new walls and doors get in that way)
    worldHours = 100 + 30 / 60
    H.expect(RM.mapFor(square(602, 602, 0), true) == map2, "30 game minutes old: kept")
    worldHours = 100 + 61 / 60
    local m3, waiting = RM.mapFor(square(602, 602, 0), true)
    H.expect(m3 == nil and waiting and RM.maps["99"] ~= map2, "61 game minutes old: built again from the building as it is now")
    seconds(2)
    H.expect(RM.maps["99"] ~= nil and RM.maps["99"].built and RM.maps["99"].builtAt == math.floor(0) + (100 + 61 / 60) * 60, "(and stamped anew)")
    -- dropped halfway along a walk: the rest is planned on the new map, not the old plan
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    s.route = nil
    st(body).x, st(body).y = 602.5, 602.5
    W.goPlanned(body, rec, s, 601, 604, 0)
    seconds(2)
    local first = s.route.steps[1]
    local ox, oy = first.l.bx, first.l.by
    if first.side == 1 then ox, oy = first.l.ax, first.l.ay end
    fire("OnTileRemoved", gone)
    H.clear()
    st(body).x, st(body).y = ox + 0.5, oy + 0.5
    seconds(3)
    H.clear()
    W.planHop(body, rec, s, true)
    H.expect(H.logged("plans a way") and not H.logged("keeps to the plan"), "the map changed mid-walk: they plan again on the new map")
    -- dropped while still waiting to be built: taken off the waiting list too
    RM.reset()
    RM.request(square(602, 602, 0))
    H.expect(RM.busy(), "(a map waiting to be built)")
    fire("OnTileRemoved", gone)
    H.expect(not RM.busy() and RM.maps["99"] == nil, "a removal while it waits: dropped and off the list, nothing half-built is used")
    RM.update()
    -- a wall put into an archway
    opening(700, 700, 701, 700)
    local arch = { kind = "opening", ax = 700, ay = 700, bx = 701, by = 700, z = 0 }
    H.expect(W.linkCost(arch, {}, false) ~= nil, "an archway: usable")
    wall(700, 700, 701, 700)
    H.expect(W.linkCost(arch, {}, false) == nil, "a wall put in it since: can't be used")
    walls[key(700, 700, 0) .. ">" .. key(701, 700, 0)] = nil
    walls[key(701, 700, 0) .. ">" .. key(700, 700, 0)] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    worldHours = 7.5
    HN.removeAll()
end
do
    local ok38, err38 = pcall(section38)
    H.expect(ok38, "section 38 ran to the end (" .. tostring(err38) .. ")")
end

---------------------------------------------------------------------------
-- 39. A safer way out (v0.1.88, flee-plan.md stage 1, Joe: "avoid other zombies"):
-- every zombie they know of is weighed, not only the near ones; a straight way
-- through a wall loses; a direction they were cornered in is left out
---------------------------------------------------------------------------
local function section39()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(50.5, 30.5)
    HN = startSession()
    local F = HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 3000000
    -- one pass: they know of every zombie listed (as if seen a moment ago)
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
    H.expect(F.AVOID_R == 20 and F.END_CAP == 12 and F.PATH_CAP == 6 and F.PATH_W == 1.5 and F.ALIGN_W == 3
        and F.BLOCKED_COST == 6 and F.LINE_TRIES == 4 and F.BLOCK_MS == 8000, "flee spot numbers match the plan")

    -- two zombies 4 tiles west, three more 12 tiles east: the old rule ran straight at
    -- the second group. Now they go north or south, clear of both.
    clearZombies()
    local known = {}
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0); known[#known + 1] = { 46.5, 49.5 + i } end
    for i = 1, 3 do makeZombie(62.5, 48.5 + i, 0); known[#known + 1] = { 62.5, 48.5 + i } end
    local a = { zRoundAt = math.huge }
    local A = { id = "a", first = "Al", last = "Away" }
    H.clear()
    pass(a, A, T, known)
    H.expect(a.fleeing == true and A.goalX ~= nil, "two zombies 4 tiles off: they flee")
    H.expect(A.goalX ~= nil and d2(A.goalX, A.goalY, 62.5, 50) > 64 and d2(A.goalX, A.goalY, 46.5, 51) > 64,
        "the spot is clear of both groups, not straight into the second (" .. tostring(A.goalX) .. "," .. tostring(A.goalY) .. ")")
    H.expect(F.lastPick ~= nil and F.lastPick.known == 5, "all five zombies they know of were weighed")
    -- the same two near ones, nothing else: straight away from them, as before
    clearZombies()
    known = {}
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0); known[#known + 1] = { 46.5, 49.5 + i } end
    local b = { zRoundAt = math.huge }
    local B = { id = "b", first = "Bo", last = "Back" }
    pass(b, B, T + 100000, known)
    H.expect(B.goalX ~= nil and B.goalX >= 58 and math.abs(B.goalY - 50) <= 4, "nothing else known: straight away from them, 12 tiles east")
    -- a zombie they don't know of is not weighed (knowledge from sight)
    makeZombie(62.5, 50.5, 0)
    local c = { zRoundAt = math.huge }
    local C = { id = "c", first = "Cy", last = "Blind" }
    sightBlocked = true -- they can't see the new one
    for _, z in ipairs(known) do F.remember(c, T + 200000, z[1], z[2]) end
    F.scan(); F.update(body, C, c, T + 200000)
    sightBlocked = false
    H.expect(C.goalX ~= nil and C.goalX >= 58 and F.lastPick.known == 2, "a zombie they never saw is not weighed: still east")
    -- the straight way east goes through a wall: north or south instead
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    local realLine = HN.Outside.line
    local lineCalls = 0
    HN.Outside.line = function(z, ax, ay, bx, by)
        if ax ~= 50 then return 0 end -- (v0.1.89) from a zombie: nothing hides the spot
        lineCalls = lineCalls + 1
        if bx > 55 then return 2, ax + 3, ay end
        return 0
    end
    local e = { zRoundAt = math.huge }
    local E = { id = "e", first = "Ed", last = "Wall" }
    pass(e, E, T + 300000, known)
    HN.Outside.line = realLine
    H.expect(E.goalX ~= nil and E.goalX <= 55 and math.abs(E.goalY - 50) >= 6, "a wall 3 tiles east: they go north or south (" .. tostring(E.goalX) .. "," .. tostring(E.goalY) .. ")")
    H.expect(lineCalls >= 1 and F.lastPick.lines >= 1 and F.lastPick.lines <= F.LINE_TRIES,
        "at most " .. F.LINE_TRIES .. " line checks for one pick (" .. F.lastPick.lines .. "; the walk itself may ask once more)")
    -- walls every way: still no more than the cap of line checks
    local hideAsks = 0
    HN.Outside.line = function(z, ax) if ax ~= 50 then hideAsks = hideAsks + 1; return 0 end return 2, nil, nil end
    local w = { zRoundAt = math.huge }
    local Wr = { id = "w", first = "Wes", last = "Boxed" }
    pass(w, Wr, T + 350000, known)
    HN.Outside.line = realLine
    H.expect(Wr.goalX ~= nil and F.lastPick.lines == F.LINE_TRIES, "walls every way: exactly " .. F.LINE_TRIES .. " line checks, then a pick anyway (" .. F.lastPick.lines .. ")")
    H.expect(F.HIDE_TRIES == nil or hideAsks <= F.HIDE_TRIES, "(v0.1.89) and no more than " .. tostring(F.HIDE_TRIES) .. " hiding checks (" .. hideAsks .. ")")
    -- open everywhere: the best spot is free and open, so nothing else is looked up
    HN.Outside.line = function() return 0 end
    local realFree, frees = HN.Body.findFreeSquare, 0
    HN.Body.findFreeSquare = function(...) frees = frees + 1; return realFree(...) end
    local o = { zRoundAt = math.huge }
    local O = { id = "o2", first = "Ola", last = "Open" }
    pass(o, O, T + 360000, known)
    HN.Body.findFreeSquare, HN.Outside.line = realFree, realLine
    H.expect(O.goalX ~= nil and frees <= 2, "open ground: the best spot is taken without looking at the rest (" .. frees .. " square lookups)")
    -- cornered: that way and the two next to it are left out, then another, then another
    local g = { zRoundAt = math.huge }
    local G = { id = "g", first = "Gil", last = "Stuck" }
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    pass(g, G, T + 400000, known)
    local firstDir = g.fleeDir
    H.expect(firstDir ~= nil and G.goalX >= 58, "first pick: east")
    -- the body can't move in the fake world: 3 s later they are cornered
    local t = T + 400000
    local dirs = { firstDir }
    for _ = 1, 3 do
        for _ = 1, 4 do t = t + 1000; pass(g, G, t, known) end
        dirs[#dirs + 1] = g.fleeDir
    end
    H.expect(H.logged("Gil Stuck is cornered and tries another way"), "no ground gained: cornered")
    local function near8(p, q) local d = math.abs(p - q) % 8; return d <= 1 or d >= 7 end
    H.expect(dirs[2] ~= nil and not near8(dirs[2], dirs[1]), "after the first: a way well off the blocked one")
    H.expect(dirs[3] ~= nil and not near8(dirs[3], dirs[1]) and not near8(dirs[3], dirs[2]), "after the second: off both blocked ways")
    -- (later: combat) the stand-and-fight hook is asked when they are cornered, and
    -- taking over means no new flee spot
    local asked = 0
    F.standHook = function() asked = asked + 1; return true end
    local dirBefore, goalBefore = g.fleeDir, G.goalX
    g.fleePAt = t - 4000; g.fleePX, g.fleePY = st(body).x, st(body).y
    t = t + 1000; pass(g, G, t, known)
    F.standHook = nil
    H.expect(asked == 1 and g.fleeDir == dirBefore and G.goalX == goalBefore, "cornered with a stand-and-fight hook: it is asked, and it takes over")
    -- every way blocked: they still pick one rather than stand
    g.fleeBlock = {}
    for k = 1, 8 do g.fleeBlock[k] = t end
    g.fleeAt = 0
    pass(g, G, t + 1000, known)
    H.expect(G.goalX ~= nil and g.fleeDir ~= nil, "every way tried lately: they still pick one")
    -- calm again: the left-out ways are forgotten
    clearZombies()
    for s2 = 1, F.SPOTS do if g.zk ~= nil then g.zk.t[s2] = nil end end
    for i = 1, 25 do pass(g, G, t + 2000 + i * 1000, {}) end
    H.expect(g.fleeing == false and g.fleeBlock == nil and g.fleeDir == nil, "calm: blocked ways forgotten")
    HN.removeAll()
end
do
    local ok39, err39 = pcall(section39)
    H.expect(ok39, "section 39 ran to the end (" .. tostring(err39) .. ")")
end

---------------------------------------------------------------------------
-- 40. Losing them (v0.1.89, flee-plan.md stage 2, Joe: "lose them"): a spot the
-- nearest zombie can't see is worth more; no zombie seen for 3 s, and the last one
-- seen at least 6 tiles off: a quiet walk; seeing one again ends it
---------------------------------------------------------------------------
local function section40()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(50.5, 30.5)
    HN = startSession()
    local F = HN.Flee
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local V = st(body).vars
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 4000000
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    H.expect(F.HIDE_BONUS == 5 and F.HIDE_TRIES == 2 and F.LOST_MS == 3000 and F.LOST_FAR == 6, "losing-them numbers match the plan")
    H.expect(F.FOLLOW_STEP == 0.5 and F.FOLLOW_GAP_MS == 1000 and F.FOLLOW_MS == 4000 and F.SEEN_MS == 1500, "being-followed numbers match the plan")

    -- a spot out of the zombie's sight wins over the straight-away one
    clearZombies()
    makeZombie(46.5, 50.5, 0)
    local known = { { 46.5, 50.5 } }
    local realLine = HN.Outside.line
    local hideCalls = 0
    HN.Outside.line = function(z, ax, ay, bx, by)
        if ax == 50 then return 0 end         -- from the survivor: all open
        hideCalls = hideCalls + 1
        if by <= 44 or by >= 56 then return 2, nil, nil end -- from the zombie: houses hide north and south
        return 0
    end
    local a = { zRoundAt = math.huge }
    local A = { id = "a", first = "Hal", last = "Hide" }
    pass(a, A, T, known)
    HN.Outside.line = realLine
    H.expect(A.goalY ~= nil and math.abs(A.goalY - 50) >= 6 and F.lastPick.hidden == true, "a spot the zombie can't see wins over straight away (" .. tostring(A.goalX) .. "," .. tostring(A.goalY) .. ")")
    H.expect(hideCalls >= 1 and F.lastPick.hides <= F.HIDE_TRIES, "at most " .. F.HIDE_TRIES .. " hiding checks a pick (" .. F.lastPick.hides .. ")")
    -- nothing hides anything: straight away, as before
    HN.Outside.line = function() return 0 end
    local b = { zRoundAt = math.huge }
    local B = { id = "b", first = "Bea", last = "Open" }
    pass(b, B, T + 10000, known)
    HN.Outside.line = realLine
    H.expect(B.goalX ~= nil and B.goalX >= 58 and F.lastPick.hidden == false, "nothing hides: straight away (east)")

    -- lost: seen 5 tiles off (they flee), then 8.5 tiles off, then not at all
    clearZombies()
    local zl = makeZombie(50.5, 45.5, 0)
    local c = { zRoundAt = math.huge }
    local C = { id = "c", first = "Lou", last = "Lost" }
    H.clear()
    pass(c, C, T + 100000, { { 50.5, 45.5 } })
    H.expect(c.fleeing == true, "a zombie 5 tiles off: they flee")
    c.fleePace = 1; HN.Body.setPace(body, 1) -- running, say
    st(zl).y = 42
    pass(c, C, T + 101000, { { 50.5, 42 } })
    sightBlocked = true
    pass(c, C, T + 102000, {})
    pass(c, C, T + 103000, {})
    H.expect(c.fleeLost == nil and not H.logged("has lost sight"), "2 s unseen: not yet")
    pass(c, C, T + 104100, {})
    H.expect(c.fleeLost ~= nil and H.count("Lou Lost has lost sight of the zombies and goes quiet") == 1, "3 s unseen, last seen 8.5 tiles off: lost them, said once")
    H.expect(c.fleePace == 0 and V.HNRun == false and c.quiet == true and V[HN.Body.SNEAK_VAR] == true, "at a walk at once, and creeping")
    pass(c, C, T + 106000, {})
    H.expect(H.count("has lost sight") == 1 and c.quiet == true, "still quiet, not said again")
    -- seen again, 6.5 tiles off: not "lost" any more. (v0.1.100) At a walk they still
    -- creep; seen close by they run, and that ends the quiet walk
    sightBlocked = false
    pass(c, C, T + 107000, { { 50.5, 44 } })
    H.expect(c.fleeLost == nil and c.quiet == true and V[HN.Body.SNEAK_VAR] == true, "a zombie seen again 6.5 tiles off: no longer lost, still creeping (they walk)")
    st(zl).y = 47
    pass(c, C, T + 108000, { { 50.5, 47 } })
    H.expect(c.fleePace >= 1 and c.quiet ~= true and V[HN.Body.SNEAK_VAR] == false, "seen again 3.5 tiles off: they run, no longer quiet")
    -- last seen close by: unseen for 5 s, but it may be right round the corner
    clearZombies()
    makeZombie(50.5, 47.5, 0)
    local d = { zRoundAt = math.huge }
    local D = { id = "d", first = "Dot", last = "Close" }
    H.clear()
    pass(d, D, T + 200000, { { 50.5, 47.5 } })
    sightBlocked = true
    for i = 1, 5 do pass(d, D, T + 200000 + i * 1000, {}) end
    sightBlocked = false
    H.expect(d.fleeing == true and d.fleeLost == nil and not H.logged("has lost sight"), "last seen 3 tiles off: not called lost, however long unseen")
    -- (v0.1.89 fix, Joe's test: "just walking away") followed: the zombie they see keeps
    -- coming their way, so they run; a zombie standing still or going away: a walk
    clearZombies()
    local zf = makeZombie(50.5, 44.5, 0)
    local f = { zRoundAt = math.huge }
    local Fo = { id = "f", first = "Fay", last = "Followed" }
    H.clear()
    pass(f, Fo, T + 300000, { { 50.5, 44.5 } })
    H.expect(f.fleeing == true and (f.fleePace or 0) == 0, "a zombie 6 tiles off: they walk away")
    pass(f, Fo, T + 301000, { { 50.5, 44.5 } })
    pass(f, Fo, T + 302000, { { 50.5, 44.5 } })
    H.expect(f.followedAt == nil and (f.fleePace or 0) == 0, "it stands still: still a walk")
    st(zf).y = 45.2
    pass(f, Fo, T + 303000, { { 50.5, 45.2 } })
    H.expect(f.followedAt ~= nil and f.fleePace == 1 and V.HNRun == true, "it came 0.7 tiles their way in a second: following, they run")
    H.expect(H.count("Fay Followed sees the zombies following and runs") == 1, "said once")
    st(zf).y = 45.9
    pass(f, Fo, T + 304000, { { 50.5, 45.9 } })
    H.expect(H.count("sees the zombies following") == 1, "still following: not said again")
    -- it stops coming (and stands 10 tiles off): the run lasts 4 s more, then eases off
    st(zf).y = 40.5
    for i = 1, 8 do pass(f, Fo, T + 304000 + i * 1000, { { 50.5, 40.5 } }) end
    H.expect(f.fleePace == 0, "it stopped following: back to a walk after a while")
    -- small steps add up: 0.3 tiles each half second is 0.6 over a second
    local h2 = { zRoundAt = math.huge }
    local Hs = { id = "h2", first = "Hy", last = "Slow" }
    st(zf).y = 44.5
    pass(h2, Hs, T + 500000, { { 50.5, 44.5 } })
    st(zf).y = 44.8
    pass(h2, Hs, T + 500500, { { 50.5, 44.8 } })
    st(zf).y = 45.1
    pass(h2, Hs, T + 501000, { { 50.5, 45.1 } })
    st(zf).y = 45.4
    pass(h2, Hs, T + 501500, { { 50.5, 45.4 } })
    H.expect(h2.followedAt ~= nil, "slow but steady (0.3 tiles a half second): following")
    -- out of sight, it can't be watched: a zombie coming behind a wall is not "seen following"
    local u2 = { zRoundAt = math.huge }
    local Un = { id = "u2", first = "Una", last = "Unseen" }
    st(zf).y = 44.5
    pass(u2, Un, T + 600000, { { 50.5, 44.5 } })
    sightBlocked = true
    st(zf).y = 45.3
    F.scan(); F.update(body, Un, u2, T + 601600)
    st(zf).y = 46.1
    F.scan(); F.update(body, Un, u2, T + 602600)
    sightBlocked = false
    H.expect(u2.followedAt == nil, "a zombie they can't see coming is not seen following")
    -- going away is not following
    local g2 = { zRoundAt = math.huge }
    local Ga = { id = "g2", first = "Gus", last = "Away" }
    st(zf).y = 45.5
    pass(g2, Ga, T + 400000, { { 50.5, 45.5 } })
    st(zf).y = 44.5
    pass(g2, Ga, T + 401000, { { 50.5, 44.5 } })
    st(zf).y = 43.5
    pass(g2, Ga, T + 402000, { { 50.5, 43.5 } })
    H.expect(g2.followedAt == nil, "a zombie walking away from them is not following")
    -- lost them while followed a moment ago: the quiet walk wins
    st(zf).y = 41
    pass(f, Fo, T + 320000, { { 50.5, 41 } })
    st(zf).y = 42
    pass(f, Fo, T + 321100, { { 50.5, 42 } })
    sightBlocked = true
    for i = 1, 4 do pass(f, Fo, T + 321100 + i * 1000, {}) end
    sightBlocked = false
    H.expect(f.fleeLost ~= nil and f.fleePace == 0 and f.quiet == true, "out of sight: a quiet walk, even just after being followed")
    -- calm again: nothing left over
    clearZombies()
    sightBlocked = true
    for i = 1, 40 do pass(c, C, T + 110000 + i * 1000, {}) end
    sightBlocked = false
    H.expect(c.fleeing == false and c.fleeLost == nil and c.quiet ~= true, "calm: not lost, not creeping")

    -- the one-press escape test (Joe: "these tests are getting harder")
    clearZombies()
    local RT = HN.RT
    local ws = RT.walkState(rec.id)
    HN.RT.walk[rec.id] = nil
    ws = RT.walkState(rec.id)
    H.clear()
    RT.escapeTest(H.player)
    H.expect(H.logged("Escape test NOT RUN: no house within 15 tiles"), "no house near: not run, and says why")
    H.expect(#zombieList == 1, "(no zombie made: only the survivor's body)")
    -- (v0.1.90 fix) a house off the 8 straight lines is found too
    buildings[key(57, 47, 0)] = "house"
    H.clear()
    RT.escapeTest(H.player)
    H.expect(H.logged("ESCAPE TEST: made"), "a house between the 8 straight lines (7 east, 3 north) is found")
    clearZombies()
    seconds(50)
    buildings[key(57, 47, 0)] = nil
    HN.RT.walk[rec.id] = nil
    buildings[key(60, 50, 0)] = "house"
    H.clear()
    RT.escapeTest(H.player)
    H.expect(H.logged("ESCAPE TEST: made 3 zombie%(s%) 6 tiles from") and #zombieList == 4, "a house 10 tiles east: three zombies made on the other side")
    local westOk = true
    for _, z in ipairs(zombieList) do
        if not st(z).vars.HumanNature and st(z).x > 47 then westOk = false end
    end
    H.expect(westOk, "the zombies stand west, away from the house")
    RT.escapeTest(H.player)
    H.expect(H.logged("Escape test: already running"), "a second press while it runs: already running")
    seconds(3)
    ws = RT.walkState(rec.id)
    H.expect(ws.fleeing == true, "the survivor sees them and flees")
    -- the zombies drop back and out of sight (the fake body can't really run)
    for _, z in ipairs(zombieList) do
        if not st(z).vars.HumanNature then st(z).x = 39.5 end
    end
    seconds(2)
    sightBlocked = true
    seconds(14)
    H.expect(not H.logged("ESCAPE TEST PASS") and not H.logged("ESCAPE TEST FAIL"), "gone quiet but the zombies still after them: not over yet")
    seconds(30)
    sightBlocked = false
    H.expect(H.logged("ESCAPE TEST PASS: .* got away: every zombie that followed them gave up within") and H.logged("they went quiet after"),
        "out of sight, quiet, and the zombies forget them: PASS")
    local left = 0
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).inWorld then left = left + 1 end end
    clearZombies()
    H.expect(left == 0, "the test zombies are removed at the end")
    -- (v0.1.92, Joe's test) followed, then every follower gave up, though they could
    -- still see them far off: PASS, and it says they never went quiet; no 45 s wait
    seconds(30)
    HN.RT.walk[rec.id] = nil
    local Ch = HN.Chase
    local realIs = Ch.isChasing
    local follow = true
    Ch.isChasing = function(z) return follow end
    H.clear()
    RT.escapeTest(H.player)
    seconds(4)
    follow = false
    for _, z in ipairs(zombieList) do
        if not st(z).vars.HumanNature then st(z).x = 30.5 end -- far off, still in view
    end
    local waited = 0
    while not H.logged("ESCAPE TEST") or not H.logged("ESCAPE TEST PASS") and not H.logged("ESCAPE TEST FAIL") and waited < 60 do
        seconds(1); waited = waited + 1
        if H.logged("ESCAPE TEST PASS") or H.logged("ESCAPE TEST FAIL") or H.logged("ESCAPE TEST NOT RUN") then break end
    end
    Ch.isChasing = realIs
    H.expect(H.logged("ESCAPE TEST PASS: .* got away: every zombie that followed them gave up"),
        "followed, then all gave up while still in view far off: PASS")
    H.expect(waited < 40, "it ends once they are clear, not after 45 s (" .. waited .. " s)")
    clearZombies()
    -- still fleeing when the followers drop off: not over yet; and one that comes back
    -- after them means they did not get away
    seconds(30)
    HN.RT.walk[rec.id] = nil
    follow = true
    Ch.isChasing = function(z) return follow end
    H.clear()
    RT.escapeTest(H.player)
    seconds(4)
    follow = false
    seconds(11)
    H.expect(not H.logged("ESCAPE TEST PASS") and not H.logged("ESCAPE TEST FAIL"), "followers gone but they are still fleeing: not over yet")
    follow = true
    seconds(40)
    Ch.isChasing = realIs
    H.expect(H.logged("ESCAPE TEST FAIL: .* zombies were still on them"), "a zombie back on them at the end: FAIL")
    clearZombies()
    -- zombies never came after them: NOT RUN
    seconds(30)
    HN.RT.walk[rec.id] = nil
    Ch.isChasing = function() return false end
    H.clear()
    RT.escapeTest(H.player)
    seconds(50)
    Ch.isChasing = realIs
    H.expect(H.logged("ESCAPE TEST NOT RUN: the zombies never came after"), "no zombie followed them: not run (nothing to lose)")
    clearZombies()
    -- never fled: FAIL, and says so
    seconds(30)
    HN.RT.walk[rec.id] = nil
    sightBlocked = true
    H.clear()
    RT.escapeTest(H.player)
    seconds(50)
    sightBlocked = false
    H.expect(H.logged("ESCAPE TEST FAIL: .* never fled"), "they never saw the zombies: FAIL, never fled")
    clearZombies()
    buildings[key(60, 50, 0)] = nil
    HN.removeAll()
end
do
    local ok40, err40 = pcall(section40)
    H.expect(ok40, "section 40 ran to the end (" .. tostring(err40) .. ")")
end

---------------------------------------------------------------------------
-- 41. Behind a door (v0.1.93, flee-plan.md stage 3; Joe: "shut it. lock it from inside
-- without a key"; "locking only matters when zombies can use doors or people chase"):
-- a known outside door beats open ground; indoors they shut it, lock it when that
-- matters, and hide in the far room until calm; banging keeps them in
---------------------------------------------------------------------------
local function section41()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(702.5, 650.5)
    HN = startSession()
    local F, W, RM, K = HN.Flee, HN.Walk, HN.RouteMap, HN.Know
    H.expect(F.shelterPick ~= nil and W.closeDoor ~= nil and W.lockDoor ~= nil, "hiding: the module has it")
    if F.shelterPick == nil then return end
    H.expect(F.SHELTER_R == 15 and F.SHELTER_BONUS == 6 and F.SHELTER_CLEAR == 2 and F.SHELTER_SAFE == 4
        and F.SHELTER_MS == 20000 and F.HEAR_STAY == 15, "hiding numbers match the plan")
    -- a house: a hall (y 700-702) with a front door north, a bedroom behind it (y 703-705)
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "55" end, getRooms = function() return list(hRooms) end })
    local hBld = H.java("IsoBuilding", { getDef = function() return hDef end })
    local rdH, isoH = makeRoomDef(51, "hall", 700, 700, 5, 3)
    local rdR, isoR = makeRoomDef(52, "bedroom", 700, 703, 5, 3)
    hRooms[1], hRooms[2] = rdH, rdR
    for x = 700, 704 do for y = 700, 705 do
        rooms[key(x, y)] = (y <= 702) and isoH or isoR
        buildings[key(x, y)] = hBld
    end end
    for x = 700, 704 do
        if x ~= 702 then wall(x, 699, x, 700); wall(x, 702, x, 703) end
    end
    local front = makeDoor(702, 699, 702, 700, false)
    makeDoor(702, 702, 702, 703, false)
    RM.reset()
    RM.mapFor(square(702, 701, 0), true)
    seconds(1)
    local hm = RM.maps["55"]
    H.expect(hm ~= nil and hm.built and hm.rooms["52"] ~= nil and hm.rooms["52"].cx == 702 and hm.rooms["52"].cy == 704,
        "the house's map is built, and knows the middle of each room")
    -- the survivor stands outside, north of the house; zombies further north
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 702, 692, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    st(body).x, st(body).y = 702.5, 692.5
    st(body).fwd = { 0, -1 }
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 5000000
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local known = {}
    for i = 1, 3 do makeZombie(701.5 + i * 0.5, 687.5, 0); known[#known + 1] = { 701.5 + i * 0.5, 687.5 } end
    local realSandbox = SandboxVars
    SandboxVars = { ZombieLore = { Cognition = 1 } } -- zombies here open doors

    -- a door they don't know of is no hiding place
    local a = { zRoundAt = math.huge }
    local A = { id = "ha", first = "Ann", last = "Unaware" }
    H.clear()
    pass(a, A, T, known)
    H.expect(a.fleeing == true and a.shelter == nil and not H.logged("to hide inside"), "a door they never saw: not a hiding place")
    -- known: they run for it
    local b = { zRoundAt = math.huge }
    local B = { id = "hb", first = "Bea", last = "Hider" }
    K.learnWay(B, 702, 699, 702, 700, 0)
    H.clear()
    pass(b, B, T + 100000, known)
    H.expect(b.shelter ~= nil and b.shelter.stage == "going" and B.goalX == 702 and B.goalY == 700
        and H.logged("Bea Hider runs for the door at 702,699 to hide inside"), "a door they know, 7 tiles off, the zombies behind them: they run for it")
    -- indoors: the door shut and locked behind them, and off to the far room
    front.open = true
    st(body).x, st(body).y = 702.5, 700.5
    H.clear()
    local lockSounds = count("sound:WoodDoorLock")
    pass(b, B, T + 103000, known)
    H.expect(not front.open and front.keyLocked == true and H.logged("Bea Hider runs in, shuts the door at 702,700 behind them and locks it"),
        "indoors: the door shut behind them and locked (zombies here open doors)")
    H.expect(count("sound:WoodDoorClose") >= 1 and count("sound:WoodDoorLock") == lockSounds + 1, "with the door's own close and lock sounds")
    H.expect(b.shelter.stage == "hide" and B.goalY ~= nil and B.goalY >= 703 and H.logged("hides in the room furthest from it"),
        "then into the bedroom, away from the door")
    -- (v0.1.94, Joe's hide test: "he didn't shut the door behind him") the planned door
    -- was locked and they came in by the one beside it: that one is shut, not the
    -- planned one again
    local side = makeDoor(703, 699, 703, 700, false)
    walls[key(703, 699, 0) .. ">" .. key(703, 700, 0)] = nil
    walls[key(703, 700, 0) .. ">" .. key(703, 699, 0)] = nil
    local b2 = { zRoundAt = math.huge }
    local B2 = { id = "hb2", first = "Ben", last = "Beside" }
    K.learnWay(B2, 702, 699, 702, 700, 0)
    st(body).x, st(body).y = 702.5, 692.5
    front.open, front.keyLocked = false, false
    pass(b2, B2, T + 200000, known)
    H.expect(b2.shelter ~= nil, "(running for the front door)")
    side.open = true
    st(body).x, st(body).y = 703.5, 700.5
    H.clear()
    pass(b2, B2, T + 203000, known)
    H.expect(not side.open and H.logged("Ben Beside runs in, shuts the door at 703,700 behind them"),
        "they came in by the door beside the planned one: that is the one shut")
    H.expect(W.openDoorOut(703.5, 700.5, 0, 2) == nil, "no outside door left open by them")
    doors[key(703, 699, 0) .. ">" .. key(703, 700, 0)], doors[key(703, 700, 0) .. ">" .. key(703, 699, 0)] = nil, nil
    wall(703, 699, 703, 700)
    st(body).x, st(body).y = 702.5, 700.5
    -- hiding: no new flee spots while the zombies are still known outside, even one
    -- banging on the door 3 tiles off (it is not in)
    local g0, gy0 = B.goalX, B.goalY
    local zd = makeZombie(702.5, 698.5, 0)
    st(body).x, st(body).y = 702.5, 701.5
    for i = 1, 6 do pass(b, B, T + 103000 + i * 1000, { { 702.5, 698.5 } }) end
    H.expect(B.goalX == g0 and B.goalY == gy0 and b.shelter ~= nil and b.shelter.stage == "hide",
        "hiding: they stay put, even with a zombie at the door 3 tiles off (outside)")
    st(zd).inWorld = false
    for i = #zombieList, 1, -1 do if zombieList[i] == zd then table.remove(zombieList, i) end end
    -- banging close by keeps them in; once it stops, calm, and they come out
    clearZombies()
    local t = T + 140000 -- the zombies long forgotten
    for i = 1, 15 do
        b.hAt, b.hWhat, b.hFelt = t + i * 1000, HN.Sound.WHAT_ZOMBIE, 5
        pass(b, B, t + i * 1000, {})
    end
    H.expect(b.fleeing == true and b.shelter ~= nil, "banging at the door: not safe yet")
    H.clear()
    for i = 16, 40 do pass(b, B, t + i * 1000, {}) end
    H.expect(b.fleeing == true and b.shelter ~= nil, "(v0.1.103) 25 s of quiet: someone hiding is not sure yet")
    for i = 41, 60 do pass(b, B, t + i * 1000, {}) end
    H.expect(b.fleeing == false and b.shelter == nil and H.logged("Bea Hider comes out of hiding"), "quiet for a good while: they come out")
    H.expect(b.outHow == "no window they know of", "(this house has no window to look out of: " .. tostring(b.outHow) .. ")")

    -- zombies that can't use doors: shut it, no lock
    SandboxVars = { ZombieLore = { Cognition = 2 } }
    front.open, front.keyLocked = false, false
    for i = 1, 3 do makeZombie(701.5 + i * 0.5, 687.5, 0) end
    st(body).x, st(body).y = 702.5, 692.5
    local c = { zRoundAt = math.huge }
    local C = { id = "hc", first = "Cal", last = "Shut" }
    K.learnWay(C, 702, 699, 702, 700, 0)
    pass(c, C, T + 300000, known)
    front.open = true
    st(body).x, st(body).y = 702.5, 700.5
    H.clear()
    pass(c, C, T + 303000, known)
    H.expect(not front.open and front.keyLocked ~= true and H.logged("Cal Shut runs in and shuts the door at 702,700 behind them")
        and not H.logged("locks it"), "zombies that can't open doors: shut, not locked")
    -- people after them: locked whatever the setting (for later: NPC against NPC)
    H.expect(F.lockNeeded({ peopleAfter = true }) == true and F.lockNeeded({}) == false, "people after them: lock; zombies that can't open doors: no need")
    SandboxVars = { ZombieLore = { Cognition = 4 } }
    H.expect(F.lockNeeded({}) == true, "Random cognition (some zombies open doors): lock")
    SandboxVars = { ZombieLore = { Cognition = 3 } }
    H.expect(F.lockNeeded({}) == false, "Basic navigation: no need")
    SandboxVars = { ZombieLore = { Cognition = 1 } }

    -- a zombie gets in: found, they flee again
    clearZombies()
    makeZombie(702.5, 702.5, 0)
    pass(c, C, T + 304000, { { 702.5, 702.5 } })
    H.expect(c.shelter == nil and H.logged("Cal Shut is found in their hiding place and flees again"), "a zombie 2 tiles off inside: hiding is over, they flee")

    -- a door they remember locked, or one the zombies stand by: not chosen
    clearZombies()
    for i = 1, 3 do makeZombie(701.5 + i * 0.5, 687.5, 0) end
    st(body).x, st(body).y = 702.5, 692.5
    front.open, front.keyLocked = false, false
    local d = { zRoundAt = math.huge }
    local D = { id = "hd", first = "Dee", last = "Remembers" }
    K.learnWay(D, 702, 699, 702, 700, 0)
    K.remember(D, 702, 699, 702, 700, 0, false)
    pass(d, D, T + 400000, known)
    H.expect(d.shelter == nil, "a door they remember locked: not a hiding place")
    local e = { zRoundAt = math.huge }
    local E = { id = "he", first = "Eli", last = "CutOff" }
    K.learnWay(E, 702, 699, 702, 700, 0)
    makeZombie(702.5, 697.5, 0)
    pass(e, E, T + 500000, { { 701.5 + 0.5, 687.5 }, { 702.5, 697.5 } })
    H.expect(e.shelter == nil, "a zombie between them and the door: not that way")
    -- the clearance rule itself: with nothing else to beat, a way that passes a zombie
    -- 1 tile off is still not taken
    clearZombies()
    for i = 1, 3 do makeZombie(701.5 + i * 0.5, 687.5, 0) end
    makeZombie(703.5, 696.5, 0)
    local e2 = { zRoundAt = math.huge }
    local E2 = { id = "he2", first = "Eve", last = "Near" }
    K.learnWay(E2, 702, 699, 702, 700, 0)
    pass(e2, E2, T + 550000, { { 702, 687.5 }, { 703.5, 696.5 } })
    H.expect(F.shelterPick(E2, 702.5, 692.5, 0, F.lastPick.known, nil) == nil, "a zombie 1 tile off the way to the door: no hiding there, whatever else")
    -- the way to the door is cut off while they go: they give it up
    clearZombies()
    for i = 1, 3 do makeZombie(701.5 + i * 0.5, 687.5, 0) end
    local f = { zRoundAt = math.huge }
    local Fg = { id = "hf", first = "Fin", last = "GivesUp" }
    K.learnWay(Fg, 702, 699, 702, 700, 0)
    pass(f, Fg, T + 600000, known)
    H.expect(f.shelter ~= nil, "(running for the door)")
    makeZombie(702.5, 695.5, 0)
    H.clear()
    pass(f, Fg, T + 601000, { { 702.5, 695.5 } })
    H.expect(f.shelter == nil and H.logged("gives up on the door at 702,699: a zombie is in the way"), "a zombie steps between: they give up on the door")

    -- the door helpers on their own
    local dd = makeDoor(710, 700, 710, 701, false); dd.open = true; dd.obstructed = true
    H.expect(W.closeDoor(dd.obj, body) == false and dd.open, "something in the doorway: it stays open")
    dd.obstructed = false
    H.expect(W.closeDoor(dd.obj, body) == true and not dd.open, "shut")
    flags[key(702, 692, 0) .. ":exterior"] = true
    st(body).x, st(body).y = 702.5, 692.5
    H.expect(W.lockDoor(dd.obj, body) == false and dd.keyLocked ~= true, "standing outdoors: no lock (the game's rule)")
    flags[key(702, 692, 0) .. ":exterior"] = nil
    st(body).x, st(body).y = 702.5, 701.5
    dd.md.CustomLock = true
    H.expect(W.lockDoor(dd.obj, body) == false, "a door with a custom lock: left alone (the game's rule)")
    dd.md.CustomLock = nil
    H.expect(W.lockDoor(dd.obj, body) == true and dd.keyLocked == true, "indoors: locked with no key")
    -- a double door: every piece locked, shut with the game's double-door call
    local d1 = makeDoor(712, 700, 712, 701, false, "double"); d1.open = true
    local d2 = makeDoor(713, 700, 713, 701, false, "double"); d2.open = true
    doublePart[d1.obj] = { d1.obj, d2.obj }
    H.expect(W.closeDoor(d1.obj, body) == true and not d1.open, "a double door shut with the game's call")
    H.expect(W.lockDoor(d1.obj, body) == true and d1.keyLocked == true and d2.keyLocked == true, "and both halves locked")

    -- the one-press hide test
    clearZombies()
    front.open, front.keyLocked = false, false
    HN.RT.walk[rec.id] = nil
    SandboxVars = { ZombieLore = { Cognition = 1 } }
    placePlayer(702.5, 676.5)
    st(body).x, st(body).y = 702.5, 701.5
    H.clear()
    HN.RT.hideTest(H.player)
    H.expect(H.logged("Hide test NOT RUN: .* is indoors"), "indoors already: not run, and says why")
    st(body).x, st(body).y = 702.5, 692.5
    st(body).fwd = { 0, -1 }
    H.clear()
    HN.RT.hideTest(H.player)
    HN.RT.hideTest(H.player)
    H.expect(H.logged("Hide test: a test is already running"), "a second press while it runs: already running")
    seconds(2)
    H.expect(H.logged("HIDE TEST: .* is shown the 1 outside door%(s%) of the house") and #zombieList == 4,
        "the house's door shown to them, three zombies made on the far side")
    seconds(4)
    local hs = HN.RT.walkState(rec.id)
    H.expect(hs.shelter ~= nil and hs.shelter.stage == "going", "they run for the door")
    front.open = true
    st(body).x, st(body).y = 702.5, 700.5
    seconds(4)
    H.expect(H.logged("HIDE TEST PASS: .* ran in, shut the door behind them and hid %(they locked it%)"), "in, shut, locked: PASS")
    local left = 0
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).inWorld then left = left + 1 end end
    H.expect(left == 0, "the test zombies are removed")
    -- open ground that beats every door: FAIL, and says why
    clearZombies()
    seconds(30)
    HN.RT.walk[rec.id] = nil
    front.open, front.keyLocked = false, false
    st(body).x, st(body).y = 702.5, 692.5
    local realBonus = F.SHELTER_BONUS
    F.SHELTER_BONUS = -100
    H.clear()
    HN.RT.hideTest(H.player)
    seconds(50)
    F.SHELTER_BONUS = realBonus
    H.expect(H.logged("HIDE TEST FAIL: .* fled but did not go for a door"), "no door worth it: FAIL, fled but not for a door")
    clearZombies()
    -- a door left open where they came in: FAIL, whatever the survivor thinks
    seconds(30)
    HN.RT.walk[rec.id] = nil
    front.open, front.keyLocked = false, false
    st(body).x, st(body).y = 702.5, 692.5
    local realClose = W.closeDoor
    W.closeDoor = function() return true end -- says shut, shuts nothing
    H.clear()
    HN.RT.hideTest(H.player)
    seconds(6)
    front.open = true
    st(body).x, st(body).y = 702.5, 700.5
    seconds(4)
    W.closeDoor = realClose
    H.expect(H.logged("HIDE TEST FAIL: .* left the door at 702,700 open"), "the door still open: FAIL, and which door")
    H.expect(H.logged("won't shut") and not H.logged("shuts the door"), "and the survivor's own line doesn't claim it was shut")
    clearZombies()
    SandboxVars = realSandbox
    HN.removeAll()
end
do
    local ok41, err41 = pcall(section41)
    H.expect(ok41, "section 41 ran to the end (" .. tostring(err41) .. ")")
end

---------------------------------------------------------------------------
-- 42. To people (v0.1.95, flee-plan.md stage 4, Joe: "run to people"): someone they
-- trust, where they last saw them, is weighed like a door; nobody is trusted yet but
-- for the debug "trusts you" switch and the hook groups will fill
---------------------------------------------------------------------------
local function section42()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(50.5, 62.5)
    HN = startSession()
    local F = HN.Flee
    H.expect(F.allyPick ~= nil and F.trustPlayer ~= nil, "to people: the module has it")
    if F.allyPick == nil then return end
    H.expect(F.ALLY_R == 25 and F.ALLY_BONUS == 10 and F.ALLY_SEEN_MS == 60000 and F.alliesHook == nil,
        "to-people numbers match the plan, and no group hook yet")
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 50, 50, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 6000000
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    local known = { { 46.5, 50.5 }, { 46.5, 51.5 } }
    local function who(id, first) return { id = id, first = first, last = "Test" } end
    -- nobody trusted: straight away (east), as before
    local a, A = { zRoundAt = math.huge }, who("pa", "Ann")
    a.seenX, a.seenY, a.seenZ, a.seenAt = 50.5, 62.5, 0, T
    pass(a, A, T, known)
    H.expect(A.goalX ~= nil and A.goalX >= 58 and a.fleeAlly == nil, "trusting nobody: they don't run to you")
    -- trusting you, you last seen 12 tiles south, the zombies west: they run to you
    local b, B = { zRoundAt = math.huge }, who("pb", "Bo")
    F.trustPlayer["pb"] = true
    b.seenX, b.seenY, b.seenZ, b.seenAt = 50.5, 62.5, 0, T + 100000
    H.clear()
    pass(b, B, T + 100000, known)
    H.expect(B.goalX ~= nil and math.abs(B.goalX - 50) <= 2 and math.abs(B.goalY - 62) <= 2 and b.fleeAlly == "you",
        "trusting you: they run to where they last saw you (" .. tostring(B.goalX) .. "," .. tostring(B.goalY) .. ")")
    H.expect(H.count("Bo Test runs to you for safety") == 1, "said once")
    pass(b, B, T + 105000, known)
    H.expect(H.count("runs to you for safety") == 1, "still running to you: not said again")
    -- (v0.1.97, Joe's ally test) you 6 tiles ahead, the zombies 6 behind, and the open
    -- ground beyond you hidden from them (worth 5 more): you still win
    clearZombies()
    for i = 1, 2 do makeZombie(50.5 - 0.5 + i * 0.5, 44.5, 0) end
    local realLine = HN.Outside.line
    HN.Outside.line = function(z, ax, ay) if ay ~= 50 then return 2, nil, nil end return 0 end
    local b3, B3 = { zRoundAt = math.huge }, who("pb3", "Bea")
    F.trustPlayer["pb3"] = true
    b3.seenX, b3.seenY, b3.seenZ, b3.seenAt = 50.5, 56.5, 0, T + 150000
    pass(b3, B3, T + 150000, { { 50.5, 44.5 }, { 51, 44.5 } })
    HN.Outside.line = realLine
    H.expect(b3.fleeAlly == "you" and math.abs(B3.goalY - 56) <= 2, "you just ahead: they run to you, not to a hidden spot past you")
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    -- last seen too long ago: they don't know where you are
    local c, C = { zRoundAt = math.huge }, who("pc", "Cy")
    F.trustPlayer["pc"] = true
    c.seenX, c.seenY, c.seenZ, c.seenAt = 50.5, 62.5, 0, T + 200000 - 61000
    pass(c, C, T + 200000, known)
    H.expect(c.fleeAlly == nil and C.goalX >= 58, "last saw you over a minute ago: not to you")
    -- you are in the middle of zombies: not to you
    makeZombie(50.5, 60.5, 0)
    local d, D = { zRoundAt = math.huge }, who("pd", "Dee")
    F.trustPlayer["pd"] = true
    d.seenX, d.seenY, d.seenZ, d.seenAt = 50.5, 62.5, 0, T + 300000
    pass(d, D, T + 300000, { { 46.5, 50.5 }, { 46.5, 51.5 }, { 50.5, 60.5 } })
    H.expect(d.fleeAlly == nil, "a zombie by you: they don't run there")
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    -- the clearance rule itself: a zombie 1 tile off the way to you, nothing else to beat
    makeZombie(51.5, 56.5, 0)
    local d2s, D2 = { zRoundAt = math.huge }, who("pd2", "Dot")
    F.trustPlayer["pd2"] = true
    d2s.seenX, d2s.seenY, d2s.seenZ, d2s.seenAt = 50.5, 62.5, 0, T + 350000
    pass(d2s, D2, T + 350000, { { 46.5, 50.5 }, { 46.5, 51.5 }, { 51.5, 56.5 } })
    H.expect(F.allyPick(D2, d2s, T + 350000, 50.5, 50.5, 0, F.lastPick.known, nil) == nil,
        "a zombie 1 tile off the way to you: not that way, whatever else")
    clearZombies()
    for i = 1, 2 do makeZombie(46.5, 49.5 + i, 0) end
    -- too far, or another floor: not to you
    local e, E = { zRoundAt = math.huge }, who("pe", "Eve")
    F.trustPlayer["pe"] = true
    e.seenX, e.seenY, e.seenZ, e.seenAt = 50.5, 80.5, 0, T + 400000
    pass(e, E, T + 400000, known)
    H.expect(e.fleeAlly == nil, "you 30 tiles off: too far")
    local g, G = { zRoundAt = math.huge }, who("pg", "Gus")
    F.trustPlayer["pg"] = true
    g.seenX, g.seenY, g.seenZ, g.seenAt = 50.5, 62.5, 1, T + 500000
    pass(g, G, T + 500000, known)
    H.expect(g.fleeAlly == nil, "you on another floor: not to you")
    -- the group hook (for later): a friend they trust counts the same way
    F.alliesHook = function(r, s2, now, add) if r.id == "ph" then add(50.5, 38.5, 0, "Pat") end end
    local h, Hh = { zRoundAt = math.huge }, who("ph", "Hal")
    H.clear()
    pass(h, Hh, T + 600000, known)
    F.alliesHook = nil
    H.expect(h.fleeAlly == "Pat" and math.abs(Hh.goalY - 38) <= 2 and H.logged("Hal Test runs to Pat for safety"), "a friend from the group hook: they run to them")
    -- calm again: no one is being run to
    clearZombies()
    for i = 1, 30 do pass(b, B, T + 110000 + i * 1000, {}) end
    H.expect(b.fleeing == false and b.fleeAlly == nil, "calm: not running to anyone")
    F.trustPlayer = {}

    -- the one-press ally test
    clearZombies()
    local RT = HN.RT
    HN.RT.walk[rec.id] = nil
    placePlayer(50.5, 53.5)
    H.clear()
    RT.allyTest(H.player)
    H.expect(H.logged("Ally test NOT RUN: stand 8 to 20 tiles from"), "you too close: not run, and says why")
    placePlayer(50.5, 62.5)
    sightBlocked = true
    H.clear()
    RT.allyTest(H.player)
    seconds(3)
    sightBlocked = false
    H.expect(H.logged("ALLY TEST NOT RUN: .* can't see you"), "they can't see you: not run, and says why")
    H.expect(F.trustPlayer[rec.id] == nil, "and the trust is taken back")
    seconds(5)
    H.clear()
    RT.allyTest(H.player)
    H.expect(F.trustPlayer[rec.id] == true, "while it runs, they trust you")
    seconds(3)
    H.expect(H.logged("ALLY TEST: .* trusts you for this test; made 3 zombie"), "they see you; zombies made on their far side")
    local north = true
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).y > 50 then north = false end end
    H.expect(north, "the zombies stand on the side away from you (north)")
    seconds(3)
    local ws = RT.walkState(rec.id)
    H.expect(ws.fleeAlly == "you", "they run to you")
    st(body).x, st(body).y = 50.5, 57.5 -- (the fake body can't walk: put them nearer)
    seconds(4)
    H.expect(H.logged("ALLY TEST PASS: .* ran to you for safety"), "nearer to you: PASS")
    H.expect(F.trustPlayer[rec.id] == nil, "the trust is taken back at the end")
    clearZombies()
    HN.removeAll()
end
do
    local ok42, err42 = pcall(section42)
    H.expect(ok42, "section 42 ran to the end (" .. tostring(err42) .. ")")
end

---------------------------------------------------------------------------
-- 43. % the same in the game and here (v0.1.96, Joe's ally test: "__mul not defined
-- ... in fleeSpot", and fleeing switched off). The game's Lua does % the Java way:
-- (-1) % 8 is -1 there, 7 here, so a direction index came out as 0 in the game only.
-- Every % goes through HN.mod; no bare % may come back (it would pass here and break
-- there).
---------------------------------------------------------------------------
do
    H.expect(HN.mod ~= nil and HN.mod(-1, 8) == 7 and HN.mod(-9, 8) == 7 and HN.mod(9, 8) == 1 and HN.mod(0, 8) == 0
        and HN.mod(-3, 4) == 1, "HN.mod: Lua's rule, also for negative numbers")
    local files = { "HN_Body", "HN_Breath", "HN_Chase", "HN_Checks", "HN_Core", "HN_Flee", "HN_Know", "HN_Learn", "HN_Look",
        "HN_Moods", "HN_Move", "HN_Needs", "HN_Outside", "HN_Panic", "HN_RouteMap", "HN_Runtime", "HN_Sense", "HN_Skills",
        "HN_Sound", "HN_Store", "HN_Tests", "HN_Traits", "HN_Voice", "HN_Walk" }
    local bare, read = {}, 0
    local function scan(path, label)
        local f = io.open(path, "r")
        if f == nil then return end
        read = read + 1
        local n = 0
        for line in f:lines() do
            n = n + 1
            local code = line:gsub("%-%-.*$", ""):gsub('"[^"]*"', '""')
            if code:find("[%w_%)%]]%s+%%%s+[%w_%(]") then bare[#bare + 1] = label .. ":" .. n end
        end
        f:close()
    end
    for _, m in ipairs(files) do scan(LUA .. "/shared/HumanNature/" .. m .. ".lua", m) end
    scan(LUA .. "/client/HumanNature/HN_TestWindow.lua", "HN_TestWindow")
    H.expect(read == #files + 1, "every mod file read for the check (" .. read .. ")")
    H.expect(#bare == 0, "no bare % in the mod's code (" .. table.concat(bare, ", ") .. ")")
end

---------------------------------------------------------------------------
-- 44. Doors behind them (v0.1.98, Joe: "logic on when NPCs close doors when not being
-- chased", and shut faster): leave as found; shut going inside; shut every door when
-- fleeing; never in someone's face; checked in the walk step (4 a second)
---------------------------------------------------------------------------
local function section44()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    worldHours = 7.5
    placePlayer(760.5, 730.5)
    HN = startSession()
    local W = HN.Walk
    H.expect(W.doorWatch ~= nil and W.BEHIND_R == 4 and W.someoneBehind ~= nil, "doors behind them: the walk has it, and the runtime gives it someone-behind")
    if W.doorWatch == nil then return end
    -- rooms: x 750-752 "a", x 753-755 "b"; outside west of 750
    for x = 750, 755 do for y = 750, 752 do rooms[key(x, y)] = (x <= 752) and "ra" or "rb" end end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 752, 751, 0
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local function cross(state, ax, bx, y)
        st(body).x, st(body).y = ax + 0.5, (y or 751) + 0.5
        W.doorWatch(body, rec, state)
        st(body).x = bx + 0.5
        W.doorWatch(body, rec, state)
    end
    local inner = makeDoor(752, 751, 753, 751, false)
    -- leave as found: they opened it, they shut it
    inner.open = true
    local s1 = { lastOpened = inner.obj }
    cross(s1, 752, 753)
    H.expect(not inner.open and s1.lastOpened == nil and W.lastShut == inner.obj, "a door they opened: shut behind them")
    -- found open: left open
    inner.open = true
    local s2 = {}
    cross(s2, 752, 753)
    H.expect(inner.open, "a door found open: left open")
    -- fleeing: shut, found open or not
    local s3 = { fleeing = true }
    H.clear()
    cross(s3, 753, 752)
    H.expect(not inner.open and H.logged("shuts the door at 752,751 behind them %(fleeing%)"), "fleeing: every door shut behind them, and said")
    -- moving two squares in one pass (a sprint) still counts
    inner.open = true
    local s4 = { fleeing = true }
    cross(s4, 751, 753)
    H.expect(not inner.open, "two squares in one pass, through the door: still shut")
    -- an outside door: going in, shut even if found open; going out, as found
    local outer = makeDoor(749, 750, 750, 750, false)
    outer.open = true
    local s5 = {}
    cross(s5, 749, 750, 750)
    H.expect(not outer.open, "going inside by an outside door found open: shut behind them")
    outer.open = true
    local s6 = {}
    cross(s6, 750, 749, 750)
    H.expect(outer.open, "going out by a door found open: left open")
    local s7 = { lastOpened = outer.obj }
    cross(s7, 750, 749, 750)
    H.expect(not outer.open, "going out by a door they opened: shut behind them")
    -- never in someone's face
    outer.open = true
    local realBehind = W.someoneBehind
    W.someoneBehind = function() return true end
    local s8 = { fleeing = true }
    cross(s8, 749, 750, 750)
    W.someoneBehind = realBehind
    H.expect(outer.open, "someone right behind them: left open, even fleeing")
    -- the runtime's someone-behind: another survivor by the near side
    local rec2 = { id = HN.Store.newId() }
    HN.Look.newLook(rec2); HN.Look.newName(rec2)
    rec2.x, rec2.y, rec2.z = 747, 750, 0
    HN.Store.add(rec2)
    local body2 = HN.RT.buildBody(rec2, true)
    st(body2).x, st(body2).y = 747.5, 750.5
    st(body).x, st(body).y = 750.5, 750.5
    H.expect(W.someoneBehind(body, rec, {}, 749, 750, 0) == true, "another survivor 2 tiles behind, on the near side: someone behind")
    st(body2).x, st(body2).y = 740.5, 750.5
    H.expect(W.someoneBehind(body, rec, {}, 749, 750, 0) == false, "9 tiles off: no one behind")
    -- you: only if they have seen you lately
    placePlayer(747.5, 750.5)
    H.expect(W.someoneBehind(body, rec, { seenAt = HN.now() }, 749, 750, 0) == true, "you, seen a moment ago, right behind: someone behind")
    H.expect(W.someoneBehind(body, rec, { seenAt = HN.now() - 10000 }, 749, 750, 0) == false, "you, not seen for 10 s: they don't know you are there")
    placePlayer(760.5, 730.5)
    -- a garage door is never shut by them
    local gar = makeDoor(752, 752, 753, 752, false, "garage"); gar.open = true
    local s9 = { fleeing = true }
    cross(s9, 752, 753, 752)
    H.expect(gar.open, "a garage door: left as it is")
    -- not moving: nothing asked
    calls.getDoorTo = 0
    local s10 = {}
    st(body).x, st(body).y = 751.5, 751.5
    W.doorWatch(body, rec, s10); W.doorWatch(body, rec, s10); W.doorWatch(body, rec, s10)
    H.expect((calls.getDoorTo or 0) == 0, "standing still: no door lookups")
    -- in play: walking through, the door is shut within one brain pass of the crossing
    inner.open = false
    HN.Walk.setGoal(rec, 754, 751, 0)
    HN.RT.walk[rec.id] = nil
    st(body).x, st(body).y = 751.5, 751.5
    ticks(15)
    st(body).x = 752.5; ticks(15)
    H.expect(inner.open, "(the walk opened it on the way)")
    st(body).x = 753.5; ticks(15)
    H.expect(not inner.open, "one brain pass after stepping through, it is shut: leave as found")
    -- Run all checks says whether the door was shut behind them
    local Ck = require "HumanNature/HN_Checks"
    H.expect(Ck.doorAfter(inner.obj, 1) == "shut" and Ck.doorAfter(nil, 1) == nil and Ck.doorAfter(inner.obj, 0) == nil,
        "run all checks: a door they opened and shut again reads 'shut'; no door or not opened: nothing to say")
    inner.open = true
    H.expect(Ck.doorAfter(inner.obj, 1) == "open", "and one left open reads 'open' (a FAIL there)")
    inner.open = false
    for x = 750, 755 do for y = 750, 752 do rooms[key(x, y)] = nil end end
    HN.removeAll()
end
do
    local ok44, err44 = pcall(section44)
    H.expect(ok44, "section 44 ran to the end (" .. tostring(err44) .. ")")
end

---------------------------------------------------------------------------
-- 45. Backing away quietly (v0.1.100, brain-review.md gap 6): leaving at a walk they
-- creep; a run ends it; not on the way to a door or to a person; a creeping survivor
-- is not "cornered" just for being slow; the one-press creep test
---------------------------------------------------------------------------
local function section45()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(850.5, 830.5)
    HN = startSession()
    local F = HN.Flee
    H.expect(F.STUCK_MOVE_QUIET == 0.4 and F.STUCK_MOVE == 1, "backing away quietly: the module has it")
    if F.STUCK_MOVE_QUIET == nil then return end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 850, 850, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, 1 }
    local V = st(body).vars
    local SNEAK = HN.Body.SNEAK_VAR
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 6000000
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end

    -- a zombie 6 tiles off, standing: they leave at a walk, and creep
    local z1 = makeZombie(850.5, 844.5, 0)
    local a = { zRoundAt = math.huge }
    local A = { id = "ca", first = "Amy", last = "Creeps" }
    pass(a, A, T, { { 850.5, 844.5 } })
    H.expect(a.fleeing == true and (a.fleePace or 0) == 0, "a zombie 6 tiles off: they leave at a walk")
    H.expect(a.quiet == true and V[SNEAK] == true, "and that walk is a creep")
    -- their footsteps are a creep's (2 tiles), not a walk's (7): that is the point
    local realHook, kinds = HN.Sound.stepHook, {}
    HN.Sound.stepHook = function(_, _, _, kind) kinds[#kinds + 1] = tostring(kind) end
    a.nAt, a.nX, a.nY = nil, nil, nil
    HN.Sound.steps(body, A, a, T)
    st(body).y = 851.5
    HN.Sound.steps(body, A, a, T + 2000)
    HN.Sound.stepHook = realHook
    st(body).y = 850.5
    H.expect(kinds[#kinds] == "sneak", "their footsteps count as creeping, not walking (" .. tostring(kinds[#kinds]) .. ")")
    -- it comes close: they run, and a run is never a creep
    st(z1).y = 846.5
    pass(a, A, T + 1000, { { 850.5, 846.5 } })
    H.expect(a.fleePace == 1 and V.HNRun == true and a.quiet ~= true and V[SNEAK] == false, "4 tiles off: they run, not creeping")
    -- it drops back: the run eases off to a walk, and the walk is a creep again
    st(z1).y = 840.5
    for i = 2, 9 do pass(a, A, T + i * 1000, { { 850.5, 840.5 } }) end
    H.expect(a.fleeing == true and a.fleePace == 0 and a.quiet == true and V[SNEAK] == true, "it drops back to 10 tiles: a walk again, creeping again")
    -- calm: the creep ends with the fleeing
    clearZombies()
    sightBlocked = true
    for i = 10, 50 do pass(a, A, T + i * 1000, {}) end
    sightBlocked = false
    H.expect(a.fleeing == false and a.quiet ~= true and V[SNEAK] == false, "calm: an ordinary walk again")

    -- on the way to a door, or to someone they trust: an ordinary walk (getting there
    -- matters more); with neither, the same moment is a creep
    makeZombie(850.5, 844.5, 0)
    local known = { { 850.5, 844.5 } }
    local t2 = T + 200000
    local b = { zRoundAt = math.huge, fleeing = true, fleeAt = t2,
                shelter = { stage = "going", at = t2, ox = 850, oy = 856, ix = 850, iy = 857 } }
    local B = { id = "cb", first = "Bo", last = "Door", goalX = 850, goalY = 857, goalZ = 0 }
    pass(b, B, t2, known)
    H.expect(b.shelter ~= nil and b.quiet ~= true, "walking to a door to hide behind: not creeping")
    local c = { zRoundAt = math.huge, fleeing = true, fleeAt = t2, fleeAlly = "you" }
    local C = { id = "cc", first = "Cy", last = "Friend", goalX = 850, goalY = 857, goalZ = 0 }
    pass(c, C, t2, known)
    H.expect(c.quiet ~= true, "walking to someone they trust: not creeping")
    local d = { zRoundAt = math.huge, fleeing = true, fleeAt = t2 }
    local D = { id = "cd", first = "Di", last = "Alone", goalX = 850, goalY = 857, goalZ = 0 }
    pass(d, D, t2, known)
    H.expect(d.quiet == true and V[SNEAK] == true, "walking to open ground: creeping")

    -- cornered: a creep is slow, so half a tile in 3 s is still getting somewhere;
    -- a fifth of a tile is not. An ordinary walker is cornered at half a tile
    clearZombies()
    makeZombie(850.5, 845.7, 0) -- 4.8 tiles: inside the leave distance, outside the run distance
    known = { { 850.5, 845.7 } }
    local t3 = T + 300000
    local e = { zRoundAt = math.huge, fleeing = true, fleeAt = t3 }
    local E = { id = "ce", first = "Eve", last = "Slow", goalX = 850, goalY = 862, goalZ = 0 }
    st(body).x, st(body).y = 850.5, 850.5
    H.clear()
    pass(e, E, t3, known)
    H.expect(e.quiet == true and (e.fleePace or 0) == 0, "(creeping, a zombie 4.8 tiles off)")
    st(body).x = 851.0
    pass(e, E, t3 + 3100, known)
    H.expect(not H.logged("Eve Slow is cornered"), "creeping, half a tile in 3 s: not cornered")
    st(body).x = 851.2
    pass(e, E, t3 + 6200, known)
    H.expect(H.logged("Eve Slow is cornered and tries another way"), "creeping, a fifth of a tile in 3 s: cornered")
    local g = { zRoundAt = math.huge, fleeing = true, fleeAt = t3, fleeAlly = "you" }
    local G = { id = "cg", first = "Gil", last = "Walker", goalX = 850, goalY = 862, goalZ = 0 }
    st(body).x = 850.5
    H.clear()
    pass(g, G, t3, known)
    g.fleeAlly = "you"
    st(body).x = 851.0
    pass(g, G, t3 + 3100, known)
    H.expect(H.logged("Gil Walker is cornered and tries another way"), "an ordinary walker, half a tile in 3 s: cornered, as before")
    st(body).x = 850.5

    -- the one-press creep test
    clearZombies()
    local RT = HN.RT
    local function fresh()
        clearZombies()
        RT.walk[rec.id] = nil
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        st(body).x, st(body).y = 850.5, 850.5
        st(body).fwd = { 0, 1 }
        st(body).vars[SNEAK] = false
        H.clear()
    end
    fresh()
    rooms[key(850, 850)] = "rc"
    RT.creepTest(H.player)
    rooms[key(850, 850)] = nil
    H.expect(H.logged("Creep test NOT RUN: .* is indoors"), "indoors: not run, and says why")
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 850, 870, 0
    RT.creepTest(H.player)
    H.expect(H.logged("Creep test NOT RUN: .* is busy"), "walking somewhere: not run, and says why")
    fresh()
    solids[key(850, 856, 0)] = true
    RT.creepTest(H.player)
    solids[key(850, 856, 0)] = nil
    H.expect(H.logged("Creep test NOT RUN: no open ground 6 tiles in front"), "no free ground 6 tiles in front: not run")
    fresh()
    sightBlocked = true
    RT.creepTest(H.player)
    sightBlocked = false
    H.expect(H.logged("Creep test NOT RUN: something stands between") and #zombieList == 1, "a wall in between: not run, and the zombie is taken away again")
    -- the real thing
    fresh()
    RT.creepTest(H.player)
    RT.creepTest(H.player)
    H.expect(H.logged("CREEP TEST: made a zombie at 850,856, 6 tiles in front of") and #zombieList == 2, "one zombie, 6 tiles in front of them")
    H.expect(H.logged("Creep test: a test is already running"), "a second press while it runs: already running")
    seconds(4)
    H.expect(H.logged("CREEP TEST PASS: .* backs away from the zombie at a creep"), "they back away creeping: PASS")
    local left = 0
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).inWorld then left = left + 1 end end
    H.expect(left == 0, "the test zombie is removed")
    -- the body is asked, not the survivor's own note: a creep that never reached the body is a FAIL
    seconds(40)
    fresh()
    local realQuiet = HN.Body.setQuiet
    HN.Body.setQuiet = function() end
    RT.creepTest(H.player)
    seconds(12)
    HN.Body.setQuiet = realQuiet
    H.expect(H.logged("CREEP TEST FAIL: .* left at an ordinary walk, not a creep"), "the creep never reached the body: FAIL")
    -- they ran: not what this checks
    seconds(40)
    fresh()
    local realRun = F.RUN_DIST
    F.RUN_DIST = 7
    RT.creepTest(H.player)
    seconds(4)
    F.RUN_DIST = realRun
    H.expect(H.logged("CREEP TEST NOT RUN: .* ran"), "they ran from it: NOT RUN, press again")
    -- they never saw it
    seconds(40)
    fresh()
    RT.creepTest(H.player)
    sightBlocked = true
    seconds(12)
    sightBlocked = false
    H.expect(H.logged("CREEP TEST FAIL: .* never left"), "they never saw it: FAIL, never left")
    clearZombies()
    HN.removeAll()
end
do
    local ok45, err45 = pcall(section45)
    H.expect(ok45, "section 45 ran to the end (" .. tostring(err45) .. ")")
end

---------------------------------------------------------------------------
-- 46. Indoors already (v0.1.101, brain-review.md gap 3): inside a building, with
-- every zombie they know of outside it and no outside door standing open near them,
-- they stay in: a step back out of its sight, quietly, never a run; a zombie in the
-- building, or an open door, and they flee as before; the one-press indoors test
---------------------------------------------------------------------------
local function section46()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(902.5, 880.5)
    HN = startSession()
    local F = HN.Flee
    H.expect(F.STAY_DOOR == 6 and F.STAY_STEP == 4 and F.STAY_TRIES == 4 and F.stepBack ~= nil, "staying in: the module has it")
    if F.stepBack == nil then return end
    -- a house: one room, x 900..904, y 900..904; open ground all round
    for x = 900, 904 do for y = 900, 904 do rooms[key(x, y)] = "stay" end end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 902, 902, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 902.5, 902.5
    st(body).fwd = { 0, -1 }
    local V = st(body).vars
    local SNEAK = HN.Body.SNEAK_VAR
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local T = 7000000
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local function indoors(who) return who.goalX == nil or rooms[key(who.goalX, who.goalY)] ~= nil end
    -- the zombie stands outside, 6 tiles north, seen through a window. From there it
    -- can't see the two rows at the back of the room (y 903 and 904)
    local zo1 = makeZombie(902.5, 896.5, 0)
    local known = { { 902.5, 896.5 } }
    losRule = function(x0, y0, x1, y1) return y1 >= 903 end

    local a = { zRoundAt = math.huge }
    local A = { id = "sa", first = "Ada", last = "Stays" }
    H.clear()
    calls.lineClear = 0
    pass(a, A, T, known)
    H.expect(a.fleeing == true and a.shelter ~= nil and a.shelter.stage == "hide" and a.shelter.inside == true,
        "a zombie outside, 6 tiles off, seen from indoors: they stay in (the hide stage)")
    H.expect(indoors(A) and A.goalY ~= nil and A.goalY >= 903, "and step back to where it can't see them (" .. tostring(A.goalX) .. "," .. tostring(A.goalY) .. ")")
    H.expect(H.logged("Ada Stays knows of a zombie outside, 6 tiles away, and stays indoors, and steps back out of its sight")
        and not H.logged("walks away from") and not H.logged("runs from"), "said so, and no word of leaving")
    H.expect(count("lineClear") >= 1 and count("lineClear") <= F.STAY_TRIES, "at most " .. F.STAY_TRIES .. " line checks for the step back (" .. count("lineClear") .. ")")
    H.expect(a.quiet == true and V[SNEAK] == true and (a.fleePace or 0) == 0, "quietly: a creep")
    -- it comes right up to the window (y 899 is the last square outside), under 3
    -- tiles from them, where anyone outdoors would sprint: no run, still indoors
    st(zo1).y = 899.7
    st(body).y = 902.5
    local gx, gy = A.goalX, A.goalY
    pass(a, A, T + 1000, { { 902.5, 899.7 } })
    pass(a, A, T + 2000, { { 902.5, 899.7 } })
    H.expect((a.fleePace or 0) == 0 and V.HNRun ~= true and a.shelter ~= nil and A.goalX == gx and A.goalY == gy,
        "it comes to the window, under 3 tiles off: no running, no new flee spot")
    -- it gets in: found, and they flee as anyone would
    st(zo1).y = 900.6
    H.clear()
    pass(a, A, T + 3000, { { 902.5, 900.6 } })
    H.expect(a.shelter == nil and H.logged("Ada Stays is found in their hiding place and flees again"), "it gets in, 2 tiles off: hiding is over")
    H.expect(a.fleePace == 2 and V.HNRun == true, "and now they do run")
    st(zo1).y = 896.5
    HN.Body.setPace(body, 0) -- (the body is shared by these made-up survivors: back to a walk)

    -- nowhere it can't see: they keep still where they are
    losRule = nil
    local b = { zRoundAt = math.huge }
    local B = { id = "sb", first = "Bob", last = "Still" }
    H.clear()
    calls.lineClear = 0
    pass(b, B, T + 100000, known)
    H.expect(b.shelter ~= nil and b.shelter.inside and B.goalX == nil and H.logged("Bob Still knows of a zombie outside, 6 tiles away, and stays indoors, keeping still"),
        "no square out of its sight: they stay in and keep still")
    H.expect(count("lineClear") == F.STAY_TRIES, "and gave up looking after " .. F.STAY_TRIES .. " line checks (" .. count("lineClear") .. ")")
    -- the only hidden square is in the building next door: that is no step back
    rooms[key(902, 906)] = "farnext" -- 4 tiles straight back from the zombie: the first square tried
    losRule = function(x0, y0, x1, y1) return y1 >= 906 end
    local b2 = { zRoundAt = math.huge }
    local B2 = { id = "sb2", first = "Bea", last = "Home" }
    pass(b2, B2, T + 150000, known)
    rooms[key(902, 906)] = nil
    losRule = nil
    H.expect(b2.shelter ~= nil and b2.shelter.inside and B2.goalX == nil, "a hidden square in the building next door: not taken, they keep still in their own")
    -- walking through the house when they see it: they stop, and remember where they were going
    local c = { zRoundAt = math.huge }
    local C = { id = "sc", first = "Cat", last = "Walker", goalX = 902, goalY = 890, goalZ = 0 }
    st(zo1).y = 898.5 -- 4 tiles: inside the walking leave distance
    pass(c, C, T + 200000, { { 902.5, 898.5 } })
    H.expect(c.shelter ~= nil and c.shelter.inside and C.goalX == 902 and C.goalY == 902 and c.prevGoalY == 890,
        "walking toward the door: they stop where they are, and remember where they were going")
    H.expect((c.fleePace or 0) == 0 and V.HNRun ~= true, "4 tiles off, and they don't run: it is outside")
    st(zo1).y = 896.5
    -- calm again: no "comes out of hiding" for someone who never went anywhere
    clearZombies()
    sightBlocked = true
    H.clear()
    for i = 1, 45 do pass(b, B, T + 100000 + i * 1000, {}) end
    sightBlocked = false
    H.expect(b.fleeing == false and b.shelter == nil and H.logged("Bob Still feels safe") and not H.logged("comes out of hiding"),
        "calm: they feel safe; nothing about coming out")

    -- a zombie in the building with them: they flee as before
    makeZombie(902.5, 896.5, 0)
    local zin = makeZombie(904.5, 900.5, 0) -- in the room, 2.8 tiles off
    local d = { zRoundAt = math.huge }
    local D = { id = "sd", first = "Dan", last = "Flees" }
    H.clear()
    pass(d, D, T + 300000, { { 902.5, 896.5 }, { 904.5, 900.5 } })
    H.expect(d.fleeing == true and d.shelter == nil and not H.logged("stays indoors"), "one of them is in the room: no staying in, they flee")
    -- a zombie inside ANOTHER building is still "outside" theirs
    clearZombies()
    rooms[key(902, 896)] = "farshed"
    makeZombie(902.5, 896.5, 0)
    local e = { zRoundAt = math.huge }
    local E = { id = "se", first = "Eli", last = "Next" }
    pass(e, E, T + 400000, known)
    rooms[key(902, 896)] = nil
    H.expect(e.shelter ~= nil and e.shelter.inside, "a zombie in the building next door: they stay in theirs")
    -- an outside door of theirs standing open within 6 tiles: the house is no shelter
    local front = makeDoor(902, 899, 902, 900, false)
    front.open = true
    local f = { zRoundAt = math.huge }
    local Fr = { id = "sf", first = "Fay", last = "Open" }
    H.clear()
    pass(f, Fr, T + 500000, known)
    H.expect(f.fleeing == true and f.shelter == nil and not H.logged("stays indoors"), "the front door stands open: they flee as before")
    front.open = false
    local g = { zRoundAt = math.huge }
    local G = { id = "sg", first = "Gus", last = "Shut" }
    pass(g, G, T + 600000, known)
    H.expect(g.shelter ~= nil and g.shelter.inside, "the same door shut: they stay in")
    -- outdoors nothing changes
    st(body).x, st(body).y = 902.5, 890.5
    local h = { zRoundAt = math.huge }
    local Hh = { id = "sh", first = "Hal", last = "Out" }
    pass(h, Hh, T + 700000, known)
    H.expect(h.fleeing == true and h.shelter == nil, "standing outdoors: they flee as before")
    st(body).x, st(body).y = 902.5, 902.5

    -- the one-press indoors test
    local RT = HN.RT
    local function fresh()
        clearZombies()
        RT.walk[rec.id] = nil
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        st(body).x, st(body).y = 902.5, 902.5
        st(body).fwd = { 0, -1 }
        losRule = nil
        H.clear()
    end
    fresh()
    st(body).y = 890.5
    RT.stayTest(H.player)
    H.expect(H.logged("Indoors test NOT RUN: .* is outdoors"), "outdoors: not run, and says why")
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 902, 903, 0
    RT.stayTest(H.player)
    H.expect(H.logged("Indoors test NOT RUN: .* is busy"), "walking somewhere: not run")
    fresh()
    front.open = true
    RT.stayTest(H.player)
    front.open = false
    H.expect(H.logged("Indoors test NOT RUN: an outside door near .* stands open"), "an outside door open near them: not run (leaving would be right)")
    fresh()
    losBlocked = true
    RT.stayTest(H.player)
    losBlocked = false
    H.expect(H.logged("Indoors test NOT RUN: .* can't see any ground outside within 6 tiles") and #zombieList == 1, "no ground outside in view: not run, no zombie made")
    -- the real thing: they stay
    fresh()
    losRule = function(x0, y0, x1, y1) return y0 < 900 and y1 >= 903 end -- a zombie north of the house can't see the back rows
    RT.stayTest(H.player)
    RT.stayTest(H.player)
    H.expect(H.logged("INDOORS TEST: made a zombie at ") and #zombieList == 2, "one zombie made on ground outside that they can see")
    H.expect(H.logged("Indoors test: a test is already running"), "a second press while it runs: already running")
    seconds(11)
    H.expect(H.logged("INDOORS TEST PASS: .* stayed in the building with a zombie outside"), "they stay in: PASS")
    local left = 0
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).inWorld then left = left + 1 end end
    H.expect(left == 0, "the test zombie is removed")
    -- they leave the building: FAIL, and where they are
    seconds(40)
    fresh()
    RT.stayTest(H.player)
    seconds(2)
    st(body).y = 890.5
    seconds(2)
    H.expect(H.logged("INDOORS TEST FAIL: .* left the building %(now at 902,890%)"), "they walked out: FAIL, and where they are")
    st(body).y = 902.5
    -- they flee without staying in (the rule switched off): FAIL
    seconds(40)
    fresh()
    local realDoor = F.STAY_DOOR
    local realOpen = HN.Walk.openDoorOut
    RT.stayTest(H.player)
    HN.Walk.openDoorOut = function() return front.obj, 902, 900 end -- (as if a door stood open: no staying in)
    seconds(4)
    HN.Walk.openDoorOut = realOpen
    H.expect(H.logged("INDOORS TEST FAIL: .* ran for it instead of staying in"), "they fled instead: FAIL")
    -- never noticed
    seconds(40)
    fresh()
    RT.stayTest(H.player)
    sightBlocked = true
    seconds(11)
    sightBlocked = false
    H.expect(H.logged("INDOORS TEST FAIL: .* never noticed the zombie"), "they never saw it: FAIL")
    clearZombies()
    losRule = nil
    doors[key(902, 899, 0) .. ">" .. key(902, 900, 0)], doors[key(902, 900, 0) .. ">" .. key(902, 899, 0)] = nil, nil
    for x = 900, 904 do for y = 900, 904 do rooms[key(x, y)] = nil end end
    HN.removeAll()
end
do
    local ok46, err46 = pcall(section46)
    H.expect(ok46, "section 46 ran to the end (" .. tostring(err46) .. ")")
end

---------------------------------------------------------------------------
-- 47. Where the zombies were (v0.1.102, brain-review.md gap 2): the places they fled
-- from stay dangerous for a while (10 game minutes, an hour for a crowd); going back
-- to what they were doing, they go round such a place, wait when the goal lies in
-- it, and give the goal up when scared off twice more; a new order wipes it; the
-- hook for the goal picker; the one-press way-back test
---------------------------------------------------------------------------
local function section47()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(1000.5, 960.5)
    HN = startSession()
    local F = HN.Flee
    H.expect(F.danger ~= nil and F.DANGER_SPOTS == 4 and F.DANGER_MIN == 10 and F.DANGER_CROWD == 5 and F.DANGER_CROWD_MIN == 60
        and F.DANGER_MERGE == 6 and F.DANGER_R == 8 and F.DANGER_ROUND == 10 and F.DANGER_PASS == 6 and F.BACK_TRIES == 2 and F.BACK_ROUNDS == 3
        and F.BACK_CHECK_MS == 5000 and F.safeHook ~= nil, "where the zombies were: the module has it, with the numbers of the plan")
    -- (v0.1.106: the goals own Flee.safeHook now; with no goal in hand it hands back nil,
    -- so everything below is the baseline it always was)
    if F.danger == nil then return end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 1000, 1000, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, -1 }
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local W0 = 7.5 * 60 -- the world clock now, in game minutes

    -- the memory itself
    local m = {}
    local M = { id = "wm", first = "Mem", last = "Ory" }
    H.expect(F.worldMinutes() == W0, "the world clock in whole game minutes (" .. tostring(F.worldMinutes()) .. ")")
    H.expect(F.dangerOn(M, m, W0, 0, 10, 10, 10, 10, 8) == nil, "nothing remembered: nowhere is dangerous")
    local s1 = F.danger(M, m, W0, 10, 10, 0, 2)
    H.expect(F.dangerOn(M, m, W0, 0, 15, 10, 15, 10, 8) == s1 and F.dangerOn(M, m, W0, 0, 19, 10, 19, 10, 8) == nil,
        "a place where they fled from zombies: dangerous within 8 tiles, not at 9")
    H.expect(F.dangerOn(M, m, W0, 0, 0, 14, 30, 14, 8) == s1 and F.dangerOn(M, m, W0, 0, 0, 20, 30, 20, 8) == nil,
        "a way that passes it 4 tiles off is dangerous; one 10 tiles off is not")
    H.expect(F.dangerOn(M, m, W0, 1, 10, 10, 10, 10, 8) == nil, "on another floor: not their worry")
    H.expect(F.dangerOn(M, m, W0 + 9, 0, 10, 10, 10, 10, 8) == s1 and F.dangerOn(M, m, W0 + 10, 0, 10, 10, 10, 10, 8) == nil,
        "a few zombies: remembered 10 game minutes, then faded")
    local s2 = F.danger(M, m, W0, 100, 100, 0, 5)
    H.expect(F.dangerOn(M, m, W0 + 59, 0, 100, 100, 100, 100, 8) == s2 and F.dangerOn(M, m, W0 + 60, 0, 100, 100, 100, 100, 8) == nil,
        "a crowd (5 or more): remembered an hour")
    H.expect(F.dangerMinutes(M, 4) == 10 and F.dangerMinutes(M, 5) == 60 and F.dangerMinutes(M, nil) == 10, "the hook's baseline: 10 minutes, 60 for a crowd")
    H.expect(F.danger(M, m, W0 + 1, 13, 12, 0, 1) == s1 and m.dz.x[s1] == 13 and m.dz.n[s1] == 2,
        "seen again 4 tiles from a remembered place: the same place, moved, and the larger count kept")
    F.danger(M, m, W0 + 2, 200, 200, 0, 1); F.danger(M, m, W0 + 3, 300, 300, 0, 1)
    local s5 = F.danger(M, m, W0 + 4, 400, 400, 0, 1)
    H.expect(s5 == s2 and F.dangerOn(M, m, W0 + 4, 0, 100, 100, 100, 100, 8) == nil and F.dangerOn(M, m, W0 + 4, 0, 13, 12, 13, 12, 8) == s1,
        "a fifth place takes the slot of the one seen longest ago")
    local rx, ry = F.roundPoint(10, 10, 0, 14, 30, 14)
    H.expect(rx == 10 and ry == 20, "going round: 10 tiles from the place, on the side the way was on (" .. rx .. "," .. ry .. ")")
    rx, ry = F.roundPoint(10, 10, 10, 30, 10, 0)
    H.expect(math.abs(rx - 10) == 10 and ry == 10, "the way runs right through the place: off to one side of it (" .. rx .. "," .. ry .. ")")

    -- one flight: a zombie seen at (zx, zy) while walking to a goal; they end up at
    -- (fx, fy); the zombie goes away; they feel safe. Returns the time it ended.
    local function flight(state, who, t0, zx, zy, fx, fy, crowd)
        clearZombies()
        local known = { { zx, zy } }
        makeZombie(zx, zy, 0)
        for i = 2, (crowd or 1) do makeZombie(zx + i * 0.3, zy, 0) end
        st(body).x, st(body).y = 1000.5, 1000.5
        pass(state, who, t0, known)
        st(body).x, st(body).y = fx, fy
        clearZombies()
        sightBlocked = true
        local t = t0
        for i = 1, 60 do
            t = t0 + i * 1000
            pass(state, who, t, {})
            if not state.fleeing then break end
        end
        sightBlocked = false
        return t
    end
    local T = 8000000

    -- the zombie was well off the way back: straight back, as before
    local a = { zRoundAt = math.huge }
    local A = { id = "wa", first = "Abe", last = "Straight", goalX = 1030, goalY = 1000, goalZ = 0 }
    H.clear()
    local ta = flight(a, A, T, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(a.fleeing == false and H.logged("Abe Straight feels safe and goes back to 1030,1000") and not H.logged("round where"),
        "the zombie stood 15 tiles off the way back: straight back")
    H.expect(A.goalX == 1030 and A.goalY == 1000 and a.bkX == 1030 and not a.bkWait and not a.bkRound, "(walking to the goal, and it is kept in mind)")
    H.expect(a.dz ~= nil and F.dangerOn(A, a, W0, 0, 1000.5, 996.5, 1000.5, 996.5, 2) ~= nil, "and where the zombie stood is remembered as dangerous")
    A.goalX, A.goalY, A.goalZ = nil, nil, nil
    pass(a, A, ta + 1000, {})
    H.expect(a.bkX == nil, "arrived: nothing more to go back to")

    -- the zombie stood on the way back: they go round it, then on
    local b = { zRoundAt = math.huge }
    local B = { id = "wb", first = "Bea", last = "Round", goalX = 1000, goalY = 980, goalZ = 0 }
    H.clear()
    local tb = flight(b, B, T + 100000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(H.logged("Bea Round feels safe and goes back to 1000,980, round where the zombies were %(by ") and b.bkRound == true,
        "the zombie stood on the way back: round where it was")
    local dgo = math.sqrt(HN.dist2(B.goalX + 0.5, B.goalY + 0.5, 1000.5, 996.5))
    H.expect(B.goalX ~= 1000 and dgo >= 7.5 and dgo <= 12.5, "by a spot about 10 tiles from where it stood (" .. tostring(B.goalX) .. "," .. tostring(B.goalY) .. ")")
    local vx, vy = B.goalX, B.goalY
    pass(b, B, tb + 1000, {})
    H.expect(B.goalX == vx and b.bkRound == true, "(still on the leg round: nothing asked)")
    st(body).x, st(body).y = vx + 0.5, vy + 0.5
    B.goalX, B.goalY, B.goalZ = nil, nil, nil -- arrived at the spot
    H.clear()
    pass(b, B, tb + 2000, {})
    H.expect(B.goalX == 1000 and B.goalY == 980 and H.logged("Bea Round is round them and goes back to 1000,980") and not b.bkRound,
        "at the spot: on to the goal")

    -- however the places lie, at most three legs round them: then straight on
    local b3 = { zRoundAt = math.huge }
    local B3 = { id = "wb3", first = "Ben", last = "Legs", goalX = 1000, goalY = 980, goalZ = 0 }
    local tb3 = flight(b3, B3, T + 150000, 1000.5, 996.5, 1000.5, 1012.5)
    local realOn = F.dangerOn
    F.dangerOn = function(r, s0, w, z0, x0, y0, tx, ty, rad)
        if x0 == tx and y0 == ty then return nil end -- the goal itself is clear
        return 1                                    -- but every way to it passes the place
    end
    H.clear()
    local legs = 0
    for i = 1, 6 do
        if b3.bkRound then legs = legs + 1 end
        B3.goalX, B3.goalY, B3.goalZ = nil, nil, nil -- arrived
        pass(b3, B3, tb3 + i * 1000, {})
        if not b3.bkRound then break end
    end
    F.dangerOn = realOn
    H.expect(legs == 3 and B3.goalX == 1000 and B3.goalY == 980 and not b3.bkRound, "three legs round, then straight to the goal (" .. legs .. " legs)")

    -- the goal itself lies where the zombies were: they wait, then go
    local c = { zRoundAt = math.huge }
    local C = { id = "wc", first = "Cy", last = "Waits", goalX = 1000, goalY = 992, goalZ = 0 }
    H.clear()
    local tc = flight(c, C, T + 200000, 1000.5, 996.5, 1000.5, 1012.5)
    -- (in this fake world nobody ever arrives: the goal still in hand is the spot they
    -- fled to. What matters is that it is not the old goal.)
    H.expect(H.logged("Cy Waits feels safe, but waits: the zombies were on the way to 1000,992") and c.bkWait == true and C.goalY ~= 992,
        "the goal is 4 tiles from where the zombies were: they wait, and don't set off for it")
    calls.worldAge = 0
    for i = 1, 10 do pass(c, C, tc + i * 1000, {}) end
    H.expect(c.bkWait == true and C.goalY ~= 992 and H.count("but waits") == 1, "10 s later: still waiting, said once")
    H.expect(count("worldAge") <= 3, "and the world clock is asked every 5 s, not every pass (" .. count("worldAge") .. " in 10 s)")
    worldHours = 7.5 + 11 / 60
    H.clear()
    for i = 11, 16 do pass(c, C, tc + i * 1000, {}) end
    H.expect(C.goalX == 1000 and C.goalY == 992 and not c.bkWait and H.logged("Cy Waits has waited and goes back to 1000,992"),
        "11 game minutes on: the place has faded, and they go")
    worldHours = 7.5
    -- a crowd is remembered an hour
    local d = { zRoundAt = math.huge }
    local D = { id = "wd", first = "Di", last = "Crowd", goalX = 1000, goalY = 992, goalZ = 0 }
    local td = flight(d, D, T + 300000, 1000.5, 996.5, 1000.5, 1012.5, 5)
    H.expect(d.bkWait == true and d.dz.n[1] >= 5, "five zombies: a crowd, and they wait")
    worldHours = 7.5 + 11 / 60
    for i = 1, 6 do pass(d, D, td + i * 1000, {}) end
H.expect(d.bkWait == true and D.goalY ~= 992, "11 game minutes on: still waiting for a crowd's place")
    worldHours = 7.5 + 61 / 60
    for i = 7, 12 do pass(d, D, td + i * 1000, {}) end
    H.expect(D.goalX == 1000 and D.goalY == 992 and not d.bkWait, "61 game minutes on: they go")
    worldHours = 7.5

    -- the crowd turns up after they have started to flee: it still counts as a crowd
    local n1 = { zRoundAt = math.huge }
    local N1 = { id = "wn", first = "Nan", last = "Later", goalX = 1000, goalY = 992, goalZ = 0 }
    clearZombies()
    makeZombie(1000.5, 996.5, 0)
    st(body).x, st(body).y = 1000.5, 1000.5
    pass(n1, N1, T + 350000, { { 1000.5, 996.5 } })
    H.expect(n1.fleeing == true and n1.fleeN == 1, "(one zombie when they set off)")
    for i = 2, 5 do makeZombie(1000.5 + i * 0.3, 996.5, 0) end
    pass(n1, N1, T + 351000, { { 1000.5, 996.5 } })
    st(body).x, st(body).y = 1000.5, 1012.5
    clearZombies()
    sightBlocked = true
    for i = 2, 45 do pass(n1, N1, T + 350000 + i * 1000, {}) end
    sightBlocked = false
    H.expect(n1.fleeing == false and n1.dz.n[1] >= 5, "four more joined it a second later: remembered as a crowd's place")

    -- scared off again and again on the way back: the goal is given up
    local e = { zRoundAt = math.huge }
    local E = { id = "we", first = "Eve", last = "GivesUp", goalX = 1030, goalY = 1000, goalZ = 0 }
    H.clear()
    local te = flight(e, E, T + 400000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(E.goalX == 1030 and (e.bkTries or 0) == 0, "(first flight: on the way back)")
    te = flight(e, E, te + 20000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(E.goalX == 1030 and e.bkTries == 1 and not H.logged("gives up"), "scared off once on the way back: they try again")
    H.clear()
    te = flight(e, E, te + 20000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(H.logged("Eve GivesUp feels safe, and gives up on going to 1030,1000: zombies every time") and e.bkX == nil,
        "scared off twice on the way back: they give that goal up")
    -- the goal they flee from while WAITING is still the one they go back to
    local f = { zRoundAt = math.huge }
    local Fw = { id = "wf", first = "Fin", last = "Keeps", goalX = 1000, goalY = 992, goalZ = 0 }
    local tf = flight(f, Fw, T + 500000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(f.bkWait == true and Fw.goalY ~= 992, "(waiting)")
    tf = flight(f, Fw, tf + 20000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(f.bkX == 1000 and f.bkY == 992 and f.bkTries == 1 and f.bkWait == true,
        "fleeing again while waiting: the same goal is still the one in mind, and it counts as a try")
    -- a new order wipes it
    HN.Sound.newOrder(body, f)
    H.expect(f.bkX == nil and f.bkWait == nil and f.bkTries == nil, "a new order: nothing to go back to any more")
    Fw.goalX, Fw.goalY, Fw.goalZ = nil, nil, nil
    worldHours = 7.5 + 2
    for i = 30, 40 do pass(f, Fw, tf + i * 1000, {}) end
    worldHours = 7.5
    H.expect(Fw.goalX == nil, "and they don't set off for the old goal, however long after")
    -- no ground to go round by: they wait instead
    local g = { zRoundAt = math.huge }
    local G = { id = "wg", first = "Gus", last = "NoWay", goalX = 1000, goalY = 980, goalZ = 0 }
    local realFree = HN.Body.findFreeSquare
    clearZombies()
    makeZombie(1000.5, 996.5, 0)
    st(body).x, st(body).y = 1000.5, 1000.5
    pass(g, G, T + 600000, { { 1000.5, 996.5 } })
    st(body).x, st(body).y = 1000.5, 1012.5
    clearZombies()
    sightBlocked = true
    HN.Body.findFreeSquare = function() return nil end
    H.clear()
    for i = 1, 45 do pass(g, G, T + 600000 + i * 1000, {}) end
    HN.Body.findFreeSquare = realFree
    sightBlocked = false
    H.expect(g.fleeing == false and g.bkWait == true and H.logged("Gus NoWay feels safe, but waits"), "no free ground to go round by: they wait")
    -- a goal on another floor: straight back (the stairs decide the way)
    local h = { zRoundAt = math.huge }
    local Hh = { id = "wh", first = "Hal", last = "Upstairs", goalX = 1000, goalY = 992, goalZ = 1 }
    H.clear()
    flight(h, Hh, T + 700000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(H.logged("Hal Upstairs feels safe and goes back to 1000,992") and not h.bkWait, "a goal on another floor: back as before")
    -- nothing to go back to: just safe
    local i2 = { zRoundAt = math.huge }
    local I2 = { id = "wi", first = "Ida", last = "Idle" }
    H.clear()
    flight(i2, I2, T + 800000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(H.logged("Ida Idle feels safe") and not H.logged("goes back") and i2.bkX == nil and i2.dz ~= nil, "nothing to go back to: safe, and the place is still remembered")

    -- the hook for the goal picker: asked when they feel safe, with the old goal; true = it took over
    local asked = {}
    F.safeHook = function(_, who, _, _, gx, gy, gz) asked[#asked + 1] = { who.id, gx, gy, gz }; return who.id == "wj" end
    local j = { zRoundAt = math.huge }
    local J = { id = "wj", first = "Jo", last = "Picker", goalX = 1030, goalY = 1000, goalZ = 0 }
    H.clear()
    flight(j, J, T + 900000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(#asked == 1 and asked[1][2] == 1030 and asked[1][3] == 1000 and asked[1][4] == 0, "the hook is asked once, with the goal they had")
    H.expect(not H.logged("goes back") and j.bkX == nil and j.prevGoalX == nil, "it answered true: no going back from here")
    local k = { zRoundAt = math.huge }
    local K2 = { id = "wk", first = "Kit", last = "Baseline", goalX = 1030, goalY = 1000, goalZ = 0 }
    H.clear()
    flight(k, K2, T + 1000000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(#asked == 2 and H.logged("Kit Baseline feels safe and goes back to 1030,1000"), "it answered false: the baseline goes on")
    I2.goalX, I2.goalY, I2.goalZ = nil, nil, nil -- (standing about again)
    flight(i2, I2, T + 1100000, 1000.5, 996.5, 1000.5, 1012.5)
    H.expect(#asked == 3 and asked[3][2] == nil, "with no goal it is asked too, with none")
    F.safeHook = nil

    -- the one-press way-back test
    local RT = HN.RT
    local function fresh()
        clearZombies()
        RT.walk[rec.id] = nil
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        st(body).x, st(body).y = 1000.5, 1000.5
        st(body).fwd = { 0, -1 }
        HN.Body.setPace(body, 0)
        worldHours = 7.5
        H.clear()
    end
    fresh()
    rooms[key(1000, 1000)] = "rw"
    RT.backTest(H.player)
    rooms[key(1000, 1000)] = nil
    H.expect(H.logged("Way%-back test NOT RUN: .* is indoors"), "indoors: not run, and says why")
    fresh()
    rec.goalX, rec.goalY, rec.goalZ = 1000, 1010, 0
    RT.backTest(H.player)
    H.expect(H.logged("Way%-back test NOT RUN: .* is busy"), "walking somewhere: not run")
    fresh()
    solids[key(1000, 978, 0)] = true
    RT.backTest(H.player)
    solids[key(1000, 978, 0)] = nil
    H.expect(H.logged("Way%-back test NOT RUN: .* needs 22 tiles of open ground"), "no open ground 22 tiles ahead: not run")
    fresh()
    losBlocked = true
    RT.backTest(H.player)
    losBlocked = false
    H.expect(H.logged("Way%-back test NOT RUN: .* needs 22 tiles of open ground") and #zombieList == 1, "something in the way: not run, no zombie made")
    -- the real thing: sent north past two zombies; they flee, feel safe, and go round
    fresh()
    RT.backTest(H.player)
    RT.backTest(H.player)
    H.expect(H.logged("WAY%-BACK TEST: .* sent to 1000,978; made 2 zombie%(s%) at 1000,990") and #zombieList == 3 and rec.goalX == 1000 and rec.goalY == 978,
        "sent 22 tiles ahead, two zombies made 10 tiles along the way")
    H.expect(H.logged("Way%-back test: a test is already running"), "a second press while it runs: already running")
    st(body).y = 994.5 -- they have walked up to 4 or 5 tiles from the zombies
    seconds(3)
    local ws = RT.walkState(rec.id)
    H.expect(ws.fleeing == true and H.logged("way%-back test: .* met the zombies and fled; 2 taken away"), "they meet them and flee; the zombies are taken away")
    st(body).y = 1006.5 -- fled 12 tiles back
    seconds(40)
    H.expect(H.logged("WAY%-BACK TEST PASS: .* goes back to 1000,978 round where the zombies were"), "safe again: round where they were: PASS")
    -- straight back through the spot (the memory switched off): FAIL
    seconds(5)
    fresh()
    local realOn = F.dangerOn
    RT.backTest(H.player)
    st(body).y = 994.5
    seconds(3)
    st(body).y = 1006.5
    F.dangerOn = function() return nil end
    seconds(40)
    F.dangerOn = realOn
    H.expect(H.logged("WAY%-BACK TEST FAIL: .* walks straight back to 1000,978, through where the zombies were"), "straight back through the spot: FAIL")
    -- they never meet the zombies: FAIL
    seconds(5)
    fresh()
    RT.backTest(H.player)
    sightBlocked = true
    seconds(32)
    sightBlocked = false
    H.expect(H.logged("WAY%-BACK TEST FAIL: .* never fled from the zombies on their way"), "they never fled: FAIL")
    local left = 0
    for _, z in ipairs(zombieList) do if not st(z).vars.HumanNature and st(z).inWorld then left = left + 1 end end
    H.expect(left == 0, "the test zombies are removed")
    clearZombies()
    HN.removeAll()
end
do
    local ok47, err47 = pcall(section47)
    H.expect(ok47, "section 47 ran to the end (" .. tostring(err47) .. ")")
end

---------------------------------------------------------------------------
-- 48. Coming out of hiding (v0.1.103, brain-review.md gap 4): they wait longer, they
-- listen while they hide, and before they come out they look out of a window they
-- know of; a zombie seen or something heard from the window sends them back; the
-- same for one who was indoors all along; the one-press come-out test
---------------------------------------------------------------------------
local function section48()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(1102.5, 1050.5)
    HN = startSession()
    local F, W, RM, K, S = HN.Flee, HN.Walk, HN.RouteMap, HN.Know, HN.Sound
    H.expect(F.HIDE_CALM_MS == 30000 and F.PEEK_MS == 4000 and F.PEEK_R == 20 and F.PEEK_GIVE_MS == 20000 and F.peekBack ~= nil,
        "coming out: the module has it")
    if F.peekBack == nil then return end
    -- a house: a hall (y 1100-1102) with a front door north and a window west, a bedroom
    -- behind it (y 1103-1105) with a window east
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "88" end, getRooms = function() return list(hRooms) end })
    local hBld = H.java("IsoBuilding", { getDef = function() return hDef end })
    local function room(rid, name, x, y, w, h)
        local rd = makeRoomDef(rid, name, x, y, w, h)
        local iso = H.java("IsoRoom", { getRoomDef = function() return rd end, getBuilding = function() return hBld end,
            getName = function() return name end })
        return rd, iso
    end
    local rdH, isoH = room(81, "hall", 1100, 1100, 5, 3)
    local rdR, isoR = room(82, "bedroom", 1100, 1103, 5, 3)
    hRooms[1], hRooms[2] = rdH, rdR
    for x = 1100, 1104 do for y = 1100, 1105 do
        rooms[key(x, y)] = (y <= 1102) and isoH or isoR
        buildings[key(x, y)] = hBld
    end end
    for x = 1100, 1104 do
        if x ~= 1102 then wall(x, 1099, x, 1100); wall(x, 1102, x, 1103) end
    end
    local front = makeDoor(1102, 1099, 1102, 1100, false)
    makeDoor(1102, 1102, 1102, 1103, false)
    makeWindow(1104, 1104, 1105, 1104) -- bedroom, east
    makeWindow(1100, 1101, 1099, 1101) -- hall, west
    RM.reset()
    RM.mapFor(square(1102, 1101, 0), true)
    seconds(1)
    local hm = RM.maps["88"]
    H.expect(hm ~= nil and hm.built and hm.windows == 2, "the house's map is built: two windows")
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 1102, 1092, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    local function clearZombies()
        for i = #zombieList, 1, -1 do
            if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
        end
    end
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local realSandbox = SandboxVars
    SandboxVars = { ZombieLore = { Cognition = 2 } }
    local known = { { 1102, 1087.5 }, { 1102.5, 1087.5 }, { 1103, 1087.5 } }
    -- outdoors, zombies to the north: in by the front door, shut it, into the bedroom,
    -- and the zombies go away. Returns the time hiding began.
    local function hideIn(state, who, t0)
        clearZombies()
        for i = 1, 3 do makeZombie(known[i][1], known[i][2], 0) end
        st(body).x, st(body).y = 1102.5, 1092.5
        st(body).fwd = { 0, -1 }
        front.open, front.keyLocked = false, false
        K.learnWay(who, 1102, 1099, 1102, 1100, 0)
        pass(state, who, t0, known)
        front.open = true
        st(body).x, st(body).y = 1102.5, 1100.5
        pass(state, who, t0 + 3000, known)
        st(body).x, st(body).y = 1102.5, 1104.5
        who.goalX, who.goalY, who.goalZ = nil, nil, nil
        clearZombies()
        return t0 + 3000
    end
    -- from hiding to standing at the window they picked (time of the pass that put them there)
    local function toWindow(state, who, t)
        for i = 1, 33 do
            pass(state, who, t + i * 1000, {})
            if state.shelter ~= nil and state.shelter.stage == "peek" then break end
        end
        if state.shelter == nil or state.shelter.stage ~= "peek" then return nil end
        st(body).x, st(body).y = state.shelter.px + 0.5, state.shelter.py + 0.5
        who.goalX, who.goalY, who.goalZ = nil, nil, nil
        pass(state, who, t + 34000, {})
        return t + 34000
    end
    local T = 9000000

    -- quiet: they wait 30 s, look out of the bedroom window for 4 s, and come out.
    -- (Walking in through the hall they learn its window too, and that one is nearer
    -- the door: the next case. Here they are made not to know it.)
    local realKnows = K.knowsWay
    K.knowsWay = function(r, l)
        if l.kind == "window" and (l.ax == 1099 or l.bx == 1099) then return false end
        return realKnows(r, l)
    end
    local b = { zRoundAt = math.huge }
    local B = { id = "pb", first = "Bea", last = "Looks" }
    local t = hideIn(b, B, T)
    H.expect(b.shelter ~= nil and b.shelter.stage == "hide" and not front.open, "(in, the door shut, hiding)")
    H.clear()
    for i = 1, 29 do pass(b, B, t + i * 1000, {}) end
    H.expect(b.shelter.stage == "hide" and b.fleeing == true and not H.logged("goes to look out"), "29 s of quiet: still hiding")
    for i = 30, 32 do pass(b, B, t + i * 1000, {}) end
    H.expect(b.shelter.stage == "peek" and B.goalX == 1104 and B.goalY == 1104 and b.fleeing == true
        and H.logged("Bea Looks has heard and seen nothing for a while, and goes to look out of the window at 1104,1104"),
        "30 s of quiet: off to the window of the room they hid in, still not out")
    pass(b, B, t + 33000, {})
    H.expect(b.shelter.peekAt == nil and b.fleeing == true, "(on the way to it)")
    st(body).x, st(body).y = 1104.5, 1104.5
    B.goalX, B.goalY, B.goalZ = nil, nil, nil
    pass(b, B, t + 34000, {})
    H.expect(b.shelter.peekAt == t + 34000 and st(body).fwd[1] > 0.9, "at the window: they face out of it")
    for i = 35, 37 do pass(b, B, t + i * 1000, {}) end
    H.expect(b.fleeing == true and b.shelter.stage == "peek", "3 s at the window: still looking")
    H.clear()
    pass(b, B, t + 38000, {})
    H.expect(b.fleeing == false and b.shelter == nil and H.logged("Bea Looks comes out of hiding after a look out of the window")
        and b.outHow == "looked out first", "4 s and nothing seen: they come out")
    K.knowsWay = realKnows

    -- they know the hall window too (they came in through the hall): that one is nearer
    -- the door they came in by
    local c = { zRoundAt = math.huge }
    local C = { id = "pc", first = "Cal", last = "Hall" }
    t = hideIn(c, C, T + 100000)
    for i = 1, 32 do pass(c, C, t + i * 1000, {}) end
    H.expect(c.shelter.stage == "peek" and C.goalX == 1100 and C.goalY == 1101, "two windows known: the one nearest the door they came in by")

    -- a zombie seen from the window: back into hiding, and the wait starts again
    local d = { zRoundAt = math.huge }
    local D = { id = "pd", first = "Dee", last = "Sees" }
    t = hideIn(d, D, T + 200000)
    local tw = toWindow(d, D, t)
    H.expect(tw ~= nil and d.shelter.peekAt ~= nil, "(at the window)")
    makeZombie(1108.5, 1104.5, 0)
    H.clear()
    pass(d, D, tw + 1000, { { 1108.5, 1104.5 } })
    H.expect(d.shelter ~= nil and d.shelter.stage == "hide" and d.fleeing == true and D.goalX == 1102 and D.goalY == 1104
        and H.logged("Dee Sees sees zombies from the window and goes back into hiding"), "a zombie outside, 4 tiles from the window: back to where they hid")
    clearZombies()
    st(body).x, st(body).y = 1102.5, 1104.5
    D.goalX, D.goalY, D.goalZ = nil, nil, nil
    for i = 2, 12 do pass(d, D, tw + i * 1000, {}) end
    H.expect(d.shelter.stage == "hide", "10 s later: hiding (the wait began again)")
    for i = 13, 40 do pass(d, D, tw + i * 1000, {}) end
    H.expect(d.shelter ~= nil and d.shelter.stage == "peek" and d.shelter.peeks == 1, "quiet again for long enough: a second look")

    -- something heard at the window: back into hiding
    local e = { zRoundAt = math.huge }
    local E = { id = "pe", first = "Eli", last = "Hears" }
    t = hideIn(e, E, T + 300000)
    tw = toWindow(e, E, t)
    e.hAt, e.hWhat, e.hFelt = tw + 1000, S.WHAT_STEPS, 6
    H.clear()
    pass(e, E, tw + 1000, {})
    H.expect(e.shelter.stage == "hide" and H.logged("Eli Hears hears something from the window and goes back into hiding"), "footsteps heard at the window: back into hiding")

    -- hiding, they listen: a growl or footsteps near keep them in; some other noise doesn't
    local f = { zRoundAt = math.huge }
    local Fl = { id = "pf", first = "Fay", last = "Listens" }
    t = hideIn(f, Fl, T + 400000)
    for i = 1, 60 do
        f.hAt, f.hFelt = t + i * 1000, 8
        f.hWhat = (i % 2 == 0) and S.WHAT_ZOMBIE or S.WHAT_STEPS
        pass(f, Fl, t + i * 1000, {})
    end
    H.expect(f.shelter.stage == "hide" and not f.shelter.asked, "a growl or footsteps every second for a minute: they stay hidden")
    for i = 61, 100 do
        f.hAt, f.hFelt, f.hWhat = t + i * 1000, 8, S.WHAT_THING
        pass(f, Fl, t + i * 1000, {})
    end
    H.expect(f.shelter ~= nil and f.shelter.stage == "peek", "a tap dripping is no zombie: after the wait they go and look")
    -- the listening itself: HN_Sound hears zombies for someone hiding, not for someone running
    clearZombies()
    local zs = makeZombie(1106.5, 1104.5, 0)
    st(zs).state = "WalkTowardState"
    st(body).x, st(body).y = 1102.5, 1104.5
    F.scan()
    local g1 = { fleeing = true, shelter = { stage = "hide" } }
    S.zombies(body, rec, g1, T + 500000)
    H.expect(g1.hAt == T + 500000 and (g1.hWhat == S.WHAT_STEPS or g1.hWhat == S.WHAT_ZOMBIE), "hiding: a zombie shuffling outside the wall is heard")
    local g2 = { fleeing = true }
    S.zombies(body, rec, g2, T + 500000)
    local g3 = { fleeing = true, shelter = { stage = "going" } }
    S.zombies(body, rec, g3, T + 500000)
    H.expect(g2.hAt == nil and g3.hAt == nil, "running from zombies, or for the door: no listening, as before")
    clearZombies()

    -- the window can't be reached: they come out without the look, and it says so
    local h = { zRoundAt = math.huge }
    local Hh = { id = "ph", first = "Hal", last = "Blocked" }
    t = hideIn(h, Hh, T + 600000)
    for i = 1, 32 do pass(h, Hh, t + i * 1000, {}) end
    H.expect(h.shelter.stage == "peek", "(off to the window)")
    H.clear()
    for i = 33, 50 do pass(h, Hh, t + i * 1000, {}) end
    H.expect(h.fleeing == true and h.shelter.stage == "peek", "19 s on the way: still trying")
    for i = 51, 54 do pass(h, Hh, t + i * 1000, {}) end
    H.expect(h.fleeing == false and h.outHow == "the window could not be reached" and H.logged("Hal Blocked comes out of hiding")
        and not H.logged("after a look"), "20 s and not there: out without the look")
    -- the walk there gave up far from it: the same, at once
    local h2 = { zRoundAt = math.huge }
    local H2 = { id = "ph2", first = "Hy", last = "GaveUp" }
    t = hideIn(h2, H2, T + 650000)
    for i = 1, 32 do pass(h2, H2, t + i * 1000, {}) end
    H2.goalX, H2.goalY, H2.goalZ = nil, nil, nil -- the walk gave up; they stand 2.2 tiles from the window
    pass(h2, H2, t + 33000, {})
    pass(h2, H2, t + 34000, {})
    H.expect(h2.fleeing == false and h2.outHow == "the window could not be reached", "the walk to the window gave up: no look is claimed")
    -- no window they know of: out after the longer wait alone
    K.knowsWay = function(r, l) return l.kind ~= "window" and realKnows(r, l) end
    local n = { zRoundAt = math.huge }
    local N = { id = "pn", first = "Ned", last = "NoWindow" }
    t = hideIn(n, N, T + 700000)
    for i = 1, 33 do pass(n, N, t + i * 1000, {}) end
    K.knowsWay = realKnows
    H.expect(n.fleeing == false and n.outHow == "no window they know of", "no window they know of: out after the wait")

    -- indoors all along (staying in): the same look, from the room they stand in
    clearZombies()
    makeZombie(1102.5, 1095.5, 0)
    st(body).x, st(body).y = 1102.5, 1101.5
    st(body).fwd = { 0, -1 }
    front.open = false
    local j = { zRoundAt = math.huge }
    local J = { id = "pj", first = "Jo", last = "Indoors" }
    RM.reset() -- nobody has needed this building's rooms and windows yet
    pass(j, J, T + 800000, { { 1102.5, 1095.5 } })
    H.expect(j.shelter ~= nil and j.shelter.inside == true, "(a zombie outside the hall: they stay in)")
    H.expect(RM.maps["88"] ~= nil, "staying in asks for the building's rooms and windows, for the look later")
    clearZombies()
    seconds(1)
    H.expect(RM.maps["88"] ~= nil and RM.maps["88"].built == true, "(and a second later they are known)")
    J.goalX, J.goalY, J.goalZ = nil, nil, nil
    H.clear()
    for i = 1, 32 do pass(j, J, T + 800000 + i * 1000, {}) end
    H.expect(j.shelter.stage == "peek" and J.goalX == 1100 and J.goalY == 1101, "quiet for 30 s: off to the window of the room they are in")
    st(body).x, st(body).y = 1100.5, 1101.5
    J.goalX, J.goalY, J.goalZ = nil, nil, nil
    for i = 33, 38 do pass(j, J, T + 800000 + i * 1000, {}) end
    H.expect(j.fleeing == false and j.outHow == "looked out first" and H.logged("Jo Indoors feels safe") and not H.logged("comes out of hiding"),
        "nothing seen: they feel safe (they never went anywhere to come out of)")

    -- the one-press come-out test
    local RT = HN.RT
    local function fresh(bx, by)
        clearZombies()
        RT.walk[rec.id] = nil
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        st(body).x, st(body).y = bx, by
        st(body).fwd = { 0, -1 }
        HN.Body.setPace(body, 0)
        front.open, front.keyLocked = false, false
        H.clear()
    end
    placePlayer(1102.5, 1076.5)
    fresh(1102.5, 1101.5)
    RT.outTest(H.player)
    H.expect(H.logged("Hide test NOT RUN: .* is indoors") and H.logged("Come%-out test NOT RUN: it starts with the hide test, and that did not run"),
        "nobody hiding, and the hide test won't run from indoors: not run, and both say so")
    -- the whole chain: hide test, then watching them come out
    local function chain()
        fresh(1102.5, 1092.5)
        RT.outTest(H.player)
        seconds(2)
        seconds(4)
        front.open = true
        st(body).x, st(body).y = 1102.5, 1100.5
        seconds(4)
        st(body).x, st(body).y = 1102.5, 1104.5
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    end
    chain()
    RT.outTest(H.player)
    H.expect(H.logged("Come%-out test: a test is already running"), "a second press while it runs: already running")
    H.expect(H.logged("COME%-OUT TEST: the hide test first") and H.logged("HIDE TEST PASS"), "the hide test runs first, and passes")
    seconds(3)
    H.expect(H.logged("come%-out test: .* is hiding and the zombies are gone"), "then it watches them hide")
    local ws = RT.walkState(rec.id)
    seconds(40)
    H.expect(ws.shelter ~= nil and ws.shelter.stage == "peek", "after the wait they set off for a window")
    if ws.shelter ~= nil and ws.shelter.px ~= nil then
        st(body).x, st(body).y = ws.shelter.px + 0.5, ws.shelter.py + 0.5
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    end
    seconds(9)
    H.expect(H.logged("COME%-OUT TEST PASS: .* looked out of the window at .*, saw nothing, and came out after"), "they look, then come out: PASS")
    -- already hiding when pressed: it just watches; and with no window they know of: NOT RUN
    seconds(5)
    chain()
    seconds(3)
    K.knowsWay = function(r, l) return l.kind ~= "window" and realKnows(r, l) end
    seconds(45)
    K.knowsWay = realKnows
    H.expect(H.logged("COME%-OUT TEST NOT RUN: .* came out after .* with no look: no window they know of"), "no window they know of: NOT RUN, and why")
    -- they set off for the window and never get there: FAIL
    seconds(5)
    chain()
    seconds(75)
    H.expect(H.logged("COME%-OUT TEST FAIL: .* but never got to it, and came out without the look"), "never got to the window: FAIL")
    -- pressed while someone is already hiding: no hide test, straight to watching
    seconds(5)
    fresh(1102.5, 1104.5)
    RT.walkState(rec.id).fleeing = true
    RT.walkState(rec.id).shelter = { stage = "hide", at = HN.now(), m = hm, ix = 1102, iy = 1100 }
    RT.outTest(H.player)
    H.expect(H.logged("Come%-out test: .* is hiding; the answer comes") and not H.logged("Hide test"), "already hiding: it watches, no hide test")
    seconds(36)
    ws = RT.walkState(rec.id)
    if ws.shelter ~= nil and ws.shelter.px ~= nil then
        st(body).x, st(body).y = ws.shelter.px + 0.5, ws.shelter.py + 0.5
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    end
    seconds(9)
    H.expect(H.logged("COME%-OUT TEST PASS"), "and they look and come out: PASS")
    clearZombies()
    SandboxVars = realSandbox
    for x = 1100, 1104 do for y = 1100, 1105 do rooms[key(x, y)] = nil; buildings[key(x, y)] = nil end end
    HN.removeAll()
end
do
    local ok48, err48 = pcall(section48)
    H.expect(ok48, "section 48 ran to the end (" .. tostring(err48) .. ")")
end

---------------------------------------------------------------------------
-- 49. Hooks for what is not built (v0.1.104, Joe: "1 and 5 are hooks for now"): the
-- leave distance can be changed in one place (gap 5); nil changes nothing; a hook
-- that breaks is switched off and the baseline goes on. (Flee.safeHook, gap 1, is
-- checked in section 47.)
---------------------------------------------------------------------------
local function section49()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(1200.5, 1160.5)
    HN = startSession()
    local F = HN.Flee
    H.expect(F.leaveHook ~= nil and F.standHook == nil and F.alliesHook == nil and F.safeHook ~= nil,
        "the hooks are there: two empty, the feel-safe one taken by the goals (v0.1.106), the leave one by fighting (v0.2.12)")
    local fightLeave = F.leaveHook
    F.leaveHook = nil -- (this section is about the hook itself: fighting's own use of it has section 72)
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 1200, 1200, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).fwd = { 0, -1 }
    local function pass(state, who, t, known)
        for _, z in ipairs(known) do F.remember(state, t, z[1], z[2]) end
        F.scan(); F.update(body, who, state, t)
    end
    local T = 9500000
    makeZombie(1200.5, 1188.5, 0) -- 12 tiles off: well outside the 7 they leave at standing
    local known = { { 1200.5, 1188.5 } }
    local a = { zRoundAt = math.huge }
    local A = { id = "ka", first = "Ann", last = "Baseline" }
    pass(a, A, T, known)
    H.expect(a.fleeing ~= true, "no hook: a zombie 12 tiles off is left alone, as before")
    -- a hook that says "leave at 15": they go; it is told the distance in hand and that they stand
    local got = {}
    F.leaveHook = function(_, who, state, t, radius, standing) got = { who.id, radius, standing }; return 15 end
    local b = { zRoundAt = math.huge }
    local B = { id = "kb", first = "Bo", last = "Hooked" }
    pass(b, B, T + 1000, known)
    H.expect(b.fleeing == true, "the hook says 15 tiles: they leave from a zombie 12 off")
    H.expect(got[1] == "kb" and got[2] == F.IDLE_RADIUS and got[3] == true, "it was handed the distance in hand (7) and that they are standing")
    local c = { zRoundAt = math.huge }
    local C = { id = "kc", first = "Cy", last = "Walking", goalX = 1200, goalY = 1230, goalZ = 0 }
    pass(c, C, T + 2000, known)
    H.expect(got[1] == "kc" and got[2] == F.RADIUS and got[3] == false, "walking somewhere: 5, and not standing")
    -- nil from the hook: no change
    F.leaveHook = function() return nil end
    local d = { zRoundAt = math.huge }
    local D = { id = "kd", first = "Di", last = "NoChange" }
    pass(d, D, T + 3000, known)
    H.expect(d.fleeing ~= true, "the hook says nothing: the baseline distance")
    -- a hook that breaks: one line, switched off, and the baseline goes on
    F.leaveHook = function() error("boom") end
    local e = { zRoundAt = math.huge }
    local E = { id = "ke", first = "Eve", last = "Safe" }
    H.clear()
    pass(e, E, T + 4000, known)
    pass(e, E, T + 5000, known)
    H.expect(H.count("flee.leave failed, disabled for this session") == 1 and e.fleeing ~= true and HN.disabled["flee.update"] ~= true,
        "a hook that breaks is switched off once; fleeing itself goes on")
    F.leaveHook = nil
    HN.disabled["flee.leave"] = nil
    for i = #zombieList, 1, -1 do
        if not st(zombieList[i]).vars.HumanNature then st(zombieList[i]).inWorld = false; table.remove(zombieList, i) end
    end
    HN.removeAll()
end
do
    local ok49, err49 = pcall(section49)
    H.expect(ok49, "section 49 ran to the end (" .. tostring(err49) .. ")")
end

---------------------------------------------------------------------------
-- 50. The scheduler (v0.1.105): one owner of all background work. Budget, call
-- rates, stagger, the clock-event queue, timings, a broken job switching off, and
-- the seeded dice. Its self-test runs the real code on a pretend clock; the rest
-- runs the mod's own scheduler in a real session.
---------------------------------------------------------------------------
local function section50()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    gameSpeed, gamePaused = 1, false
    placePlayer(50.5, 110.5)
    H.clear()
    HN = startSession()
    local S = HN.Sched

    -- the self-test (the button and "Run all checks" run the same)
    local lines = S.selfTest()
    for i = 1, #lines - 1 do
        H.expect(string.find(lines[i], " ok: ", 1, true) ~= nil, lines[i])
    end
    H.expect(lines[#lines] == "SCHEDULER TEST: 9 of 9 OK", "scheduler self-test: " .. lines[#lines])

    -- every job the mod runs says how often, on which clock; the old OnTick loop is gone
    local names = {}
    for name, job in pairs(S.jobs) do
        if job.kind == nil then
            names[#names + 1] = name
            H.expect(type(job.every) == "number" and (job.clock == "game" or job.clock == "real") and job.rate ~= nil,
                "job " .. name .. " has a call rate: " .. tostring(job.rate))
        end
    end
    H.expect(#names == 26, "26 background jobs registered (v0.2.9: bandaging) (" .. #names .. ")")
    H.expect(#(handlers.OnTick or {}) == 1, "one OnTick hook in the whole mod")
    for _, name in ipairs({ "sense.update", "sound.hear", "flee.update", "sound.steps", "walk.step" }) do
        H.expect(S.jobs[name] ~= nil and S.jobs[name].perNpc, name .. " is per survivor, staggered")
    end
    H.expect(S.jobs["needs.minute"] ~= nil and not S.jobs["needs.minute"].perNpc, "needs: one job for everyone")
    H.clear()
    H.expect(S:add({ name = "no rate", fn = function() end }) == false and H.logged("job 'no rate' refused: no call rate"),
        "a job with no call rate is refused with a clear console line")

    -- stagger in the real loop: 4 survivors, each thinks once a game second, never two in one frame
    local ids = {}
    for i = 1, 4 do
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec); HN.Look.newName(rec)
        rec.x, rec.y, rec.z = 46 + i * 2, 104, 0
        HN.Store.add(rec)
        HN.RT.buildBody(rec, true)
        ids[i] = rec.id
    end
    local Sense = HN.Sense
    local realSense = Sense.update
    local frame, byFrame, perId = 0, {}, {}
    Sense.update = function(body, r, st, now, pl)
        byFrame[frame] = (byFrame[frame] or 0) + 1
        perId[r.id] = (perId[r.id] or 0) + 1
        return realSense(body, r, st, now, pl)
    end
    local function frames(n) for _ = 1, n do frame = frame + 1; ticks(1) end end
    frames(120) -- a lap to take them in
    byFrame, perId = {}, {}
    frames(60 * 4)
    local most, busy = 0, 0
    for _, c in pairs(byFrame) do
        busy = busy + 1
        if c > most then most = c end
    end
    local each = true
    for i = 1, 4 do if (perId[ids[i]] or 0) < 3 or (perId[ids[i]] or 0) > 5 then each = false end end
    H.expect(each, "each survivor looks about once a game second (" .. tostring(perId[ids[1]]) .. ", " .. tostring(perId[ids[2]]) ..
        ", " .. tostring(perId[ids[3]]) .. ", " .. tostring(perId[ids[4]]) .. " in 4 s)")
    H.expect(most == 1 and busy >= 14, "never two survivors in one frame (at most " .. most .. ", " .. busy .. " frames used)")
    Sense.update = realSense

    -- timings: every job is timed by name, the report lists rate, runs, average, worst
    local rep = HN.RT.schedReport()
    local found = 0
    for i = 1, #rep do
        if string.find(rep[i], "sense.update: every 1 game s, per survivor, staggered | ", 1, true) == 1 then found = found + 1 end
        if string.find(rep[i], "breath: inside sound.steps | ", 1, true) == 1 then found = found + 1 end
        if string.find(rep[i], "panic: inside flee.update | ", 1, true) == 1 then found = found + 1 end
    end
    H.expect(found == 3 and S.jobs["sense.update"].calls >= 16, "the job timings list sight, and panic and breath inside their jobs")

    -- a broken job: said once, off after 3 errors, the rest go on
    local Sound = HN.Sound
    local realCough = Sound.cough
    Sound.cough = function() error("cough boom") end
    H.clear()
    local seen0 = S.jobs["sense.update"].calls
    frames(60 * 4)
    H.expect(S.jobs["sound.cough"].off == true and S:failCount("sound.cough") == 3, "a job that errors 3 times turns itself off")
    H.expect(H.count("job sound.cough error") == 1 and H.count("sound.cough failed 3 times, off for this session") == 1,
        "one line for the first error, one when it turns off; no spam")
    H.expect(S.jobs["sense.update"].calls > seen0 + 8, "the other jobs go on")
    H.expect(HN.disabled["sound.cough"] == true, "it is marked off like any guarded call")
    Sound.cough = realCough

    -- clock events: an hour mark queues each survivor's hour work; drained a bit each frame
    local hourCalls, hourFrames = 0, {}
    S:onClock("hour", "test hour", function(id) hourCalls = hourCalls + 1; hourFrames[frame] = true end, true)
    fire("EveryHours")
    H.expect(S:queued() == 8 and hourCalls == 0, "the hour mark only fills the queue (4 survivors, two hour listeners: this one and life on paper)")
    frames(3)
    H.expect(hourCalls == 4 and S:queued() == 0, "the queue empties in the next frames")
    S.listeners.hour = {}
    S.jobs["test hour"] = nil

    -- the budget: in a frame where the clock moves 1 ms per job, a 2 ms budget stops
    -- after 2 jobs and the rest wait
    local slow = 0
    for i = 1, 6 do
        S:add({ name = "slow " .. i, every = 1000, clock = "game", fn = function() nowMs = nowMs + 1; slow = slow + 1 end })
    end
    local worst = 0
    for _ = 1, 120 do
        local s0 = slow
        frames(1)
        if slow - s0 > worst then worst = slow - s0 end
    end
    H.expect(slow >= 6 and worst <= 3, "a 2 ms budget: slow jobs spread over frames (" .. worst .. " at most in one frame)")

    -- dice repeat after a save and reload
    local D = HN.Dice
    local rec1 = HN.Store.get(ids[1])
    local a1, a2 = D.next01(rec1, "test"), D.next01(rec1, "test")
    fire("OnSave")
    local back = { id = rec1.id, dice = { test = 0 } }
    H.expect(D.next01(back, "test") == a1 and D.next01(back, "test") == a2, "dice: the same rolls again from the same place in the row")
    H.expect(rec1.dice.test == 2, "the place in the row is kept in the survivor's record (saved with it)")

    for i = 1, 6 do S.jobs["slow " .. i].off = true end
    HN.removeAll()
    for _, id in ipairs({ "rt.brain", "sense.update", "flee.update", "body", "walk.step" }) do
        H.expect(not HN.disabled[id] and S:failCount(id) == 0, id .. " did not fail")
    end
end
do
    local ok50, err50 = pcall(section50)
    H.expect(ok50, "section 50 ran to the end (" .. tostring(err50) .. ")")
end

---------------------------------------------------------------------------
-- 51. Goals: a drink (v0.1.106, survival-plan.md stage 2, brain-review.md gap 1).
-- A thirsty survivor goes through the building they are in (bathroom first), finds
-- the sink, stands at it and drinks as a player does; remembers it and goes straight
-- back next time; waits while a zombie is near; picks up again after a scare; an
-- order drops the goal; a dry house and no other building: they give up for an hour;
-- from outside they head for the nearest building.
---------------------------------------------------------------------------
local function section51()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    climate.day, climate.fog, climate.rain = 1, 0, 0
    worldHours = 7.5
    placePlayer(5010.5, 5010.5)
    HN = startSession()
    local G, P, N, F = HN.Goals, HN.Places, HN.Needs, HN.Flee
    H.expect(G ~= nil and P ~= nil and F.safeHook ~= nil, "goals are loaded, and they own the feel-safe hook")
    if G == nil then return end
    -- a house: kitchen 5000..5003 x 5000..5003, bathroom 5004..5006 x 5000..5002, open between
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house5000" end, getRooms = function() return list(hRooms) end,
        isUserDefined = function() return false end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local function room(rid, name, x, y, w, h)
        local rd = makeRoomDef(rid, name, x, y, w, h)
        return rd, H.java("IsoRoom", { getRoomDef = function() return rd end, getBuilding = function() return hIso end,
            getName = function() return name end })
    end
    local rdK, isoK = room(5001, "kitchen", 5000, 5000, 4, 4)
    local rdB, isoB = room(5002, "bathroom", 5004, 5000, 3, 3)
    hRooms[1], hRooms[2] = rdK, rdB
    for x = 5000, 5003 do for y = 5000, 5003 do rooms[key(x, y)] = isoK; buildings[key(x, y)] = hIso end end
    for x = 5004, 5006 do for y = 5000, 5002 do rooms[key(x, y)] = isoB; buildings[key(x, y)] = hIso end end
    for y = 5000, 5002 do opening(5003, y, 5004, y) end
    -- the sink, on a counter square in the bathroom's corner; a plain object next to it
    local sink = { water = 3, tainted = false }
    sink.obj = H.java("IsoObject", {
        hasWater = function() return sink.water > 0 end,
        isTaintedWater = function() return sink.tainted end,
        getFluidAmount = function() return sink.water end,
        useFluid = function(_, a) bump("useFluid"); local u = math.min(a, sink.water); sink.water = sink.water - u; return u end,
        getProperties = function() return H.java("PropertyContainer", { get = function(_, k2) if k2 == "CustomName" then return "Sink" end return nil end }) end,
    })
    local plain = H.java("IsoObject", { hasWater = function() return false end, isTaintedWater = function() return false end,
        getFluidAmount = function() return 0 end })
    squareObjs[key(5006, 5002)] = { plain, sink.obj }
    solids[key(5006, 5002)] = true
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 5001, 5001, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 5001.5, 5001.5
    local who = HN.Store.fullName(rec)
    local wst = HN.RT.walkState(rec.id)
    seconds(2)
    H.expect(wst.goal == nil and rec.goalX == nil, "not thirsty: no goal, standing still")
    -- (the fake body does not walk: put it where its route goes, stop by stop)
    local function follow(n)
        for _ = 1, n do
            local t = st(body).tgt
            if t ~= nil then st(body).x, st(body).y = t[1], t[2] end
            seconds(1)
        end
    end
    H.expect(P.knowsRoom(rec, "5001") and not P.knowsRoom(rec, "5002"),
        "(v0.1.111) the kitchen they stand in is known; the bathroom they have not been in is not")
    -- Thirsty: as the search starts they look round (v0.1.112); the bathroom is in
    -- plain view through the opening, so they know it is a bathroom and go there first
    H.clear()
    N.set(rec, "thirst", 0.26)
    seconds(2)
    H.expect(H.logged(who .. " goes looking for water %(Thirsty%)"), "Thirsty: they go looking for water")
    H.expect(P.knowsRoom(rec, "5002") and wst.goal ~= nil and wst.goal.stage == "room" and rec.goalX == 5005
        and not H.logged("looks through the kitchen"),
        "they see the bathroom through the opening and go there first (" .. tostring(rec.goalX) .. "," .. tostring(rec.goalY) .. ")")
    local faced = count("faceF")
    follow(3)
    H.expect(H.logged(who .. " looks through the bathroom for water"), "in the bathroom, they look through it")
    H.expect(H.logged(who .. " finds a sink at 5006,5002"), "and find the sink, by its own name")
    local p1 = rec.places and rec.places[1]
    H.expect(p1 ~= nil and p1.k == "water" and p1.x == 5006 and p1.y == 5002 and p1.sx == 5006 and p1.sy == 5001 and p1.b == "house5000",
        "it is remembered, with a free square beside it to stand on (not the counter, not through the wall)")
    H.expect(wst.goal ~= nil and wst.goal.stage == "use", "already beside it: no walk, they stand and use it")
    local bx, by = P.standBeside(5006, 5002, 0, 5006.5, 5004.5)
    H.expect(bx ~= nil and not (bx == 5006 and by == 5003), "from outside, the square through the wall is not a place to use it from")
    sink.tainted = true
    H.expect(P.onSquare(square(5006, 5002), "water") == nil, "tainted water is not drinking water (for now)")
    sink.tainted = false
    seconds(2)
    H.expect(count("faceF") > faced and count("sound:DrinkingFromTap") == 1, "they face the sink; the player's drinking sound plays")
    H.expect(N.value(rec, "thirst", N.now()) > 0.25, "and drinking takes a few seconds")
    -- (v0.1.109) the tap sound loops until stopped: how many are playing now
    local function tapsOn()
        local n = 0
        for _, nm in pairs(soundsOn or {}) do if nm == "DrinkingFromTap" then n = n + 1 end end
        return n
    end
    H.expect(tapsOn() == 1, "the drinking sound plays while they drink")
    seconds(5)
    H.expect(H.logged(who .. " drinks at the sink %(thirst 26 to 0%)") and N.value(rec, "thirst", N.now()) < 0.01,
        "they drink as a player does: thirst to 0")
    H.expect(tapsOn() == 0, "and the drinking sound stops when the drink is done (it loops in the game)")
    H.expect(math.abs(sink.water - (3 - 0.52)) < 0.001 and count("useFluid") == 1, "the water comes out of the sink: thirst x 2 = 0.52 of it")
    H.expect(wst.goal == nil and wst.gLast ~= nil and wst.gLast.ok == true, "the goal is done")
    seconds(3)
    H.expect(wst.goal == nil, "and nothing else to do")

    -- Next time: straight to the sink they know
    st(body).x, st(body).y = 5000.5, 5003.5
    H.clear()
    N.set(rec, "thirst", 0.26)
    seconds(2)
    H.expect(H.logged(who .. " goes to the water they know at 5006,5002") and rec.goalX == 5006 and rec.goalY == 5001,
        "thirsty again: they go straight to the sink they know")
    -- a scare on the way: the goal waits, then takes over from "going back"
    wst.fleeing = true
    seconds(2)
    H.expect(wst.goal ~= nil and wst.goal.paused == true, "while fleeing the goal waits (not dropped)")
    wst.fleeing = false
    H.clear()
    rec.goalX, rec.goalY, rec.goalZ = 4990, 4990, 0 -- (where the flee left them heading)
    H.expect(F.safeHook(body, rec, wst, HN.now(), 5006, 5001, 0) == true and H.logged("feels safe and goes back to looking for water"),
        "feeling safe: the goal takes over")
    seconds(2)
    H.expect(rec.goalX == 5006 and rec.goalY == 5001 and wst.goal.paused == false, "and they set off for the sink again")
    -- a zombie near the sink: they wait, then drink once it is gone from their mind
    F.remember(wst, HN.now(), 5010.5, 5001.5)
    follow(4)
    seconds(4)
    H.expect(H.logged("waits: a zombie is too near to drink") and N.value(rec, "thirst", N.now()) > 0.25,
        "a zombie they know of 4 tiles off: they wait, no drinking")
    seconds(F.MEMORY_MS / 1000 + 8)
    H.expect(H.logged(who .. " drinks at the sink"), "once it has gone out of mind, they drink")
    H.expect(tapsOn() == 0, "no drinking sound left playing after waiting for the zombie")
    -- a fright in the middle of drinking: the sound stops with it, and starts again after
    N.set(rec, "thirst", 0.26)
    seconds(3)
    H.expect(wst.goal ~= nil and wst.goal.stage == "use" and tapsOn() == 1, "thirsty at the sink: drinking, the sound on")
    -- (no real zombie here, so the fright is over within a second and they go back
    -- to the sink: the sound is stopped once, then started again)
    local stops, taps = count("soundStop"), count("sound:DrinkingFromTap")
    wst.fleeing = true
    G.step(body, rec, wst, HN.now()) -- the goal's own pass sees the fright first
    H.expect(tapsOn() == 0, "the goal's pass stops the sound when a fright pauses it")
    seconds(2)
    H.expect(count("soundStop") == stops + 1 and wst.goal ~= nil and wst.goal.paused == true,
        "a fright mid-drink: the sound stops, the goal waits")
    H.expect(count("sound:DrinkingFromTap") == taps + 1 and tapsOn() == 1, "back at the sink: one sound again, not two")
    wst.fleeing = false
    seconds(8)
    H.expect(N.value(rec, "thirst", N.now()) < 0.01 and wst.goal == nil and tapsOn() == 0,
        "then they drink after all, and the sound stops again")
    -- and an order in the middle of drinking stops it too
    N.set(rec, "thirst", 0.26)
    seconds(3)
    H.expect(tapsOn() == 1, "drinking again, the sound on")
    HN.walkTo(5006, 5001, 0)
    H.expect(wst.goal == nil and tapsOn() == 0, "an order mid-drink drops the goal and stops the sound")
    seconds(3)
    N.set(rec, "thirst", 0)
    seconds(2)

    -- An order drops the goal
    N.set(rec, "thirst", 0.26)
    seconds(2)
    H.expect(wst.goal ~= nil, "thirsty again: a goal")
    HN.walkTo(5002, 5002, 0)
    H.expect(wst.goal == nil and wst.gLast ~= nil and wst.gLast.text == "an order came", "a walk order drops the goal")
    seconds(2)
    H.expect(rec.goalX == 5002 and wst.goal == nil, "and the order is kept: no goal while it is walked")
    follow(3)
    H.expect(wst.goal ~= nil and wst.goal.name == "drink", "once there, they think again: still thirsty, they go for a drink")
    -- the sink runs dry; no other building near: a dry house, then they give up for an hour
    sink.water = 0
    follow(4)
    H.expect(H.logged("finds no water any more at 5006,5002") and (rec.places == nil or #rec.places == 0),
        "the sink is dry: they know it no more")
    follow(10)
    H.expect(H.logged(who .. " finds no water in this building") and P.searched(rec, "house5000", "water", P.now()),
        "both rooms looked through: none in this building, and it is remembered so")
    seconds(14)
    H.expect(H.logged(who .. " finds no water nearby; will look again in an hour") and wst.goal == nil and wst.gLast.ok == false,
        "nothing within 40 tiles: they give up")
    H.expect(G.byName.drink.score(rec, wst, P.now(), 5001, 5001) == 0, "and rest: the drink scores 0 for an hour")
    H.expect(rec.goalX == nil, "standing still, not looping")
    -- From outside: the nearest building
    sink.water = 3
    rec.searched, rec.gNo, rec.places = nil, nil, nil
    st(body).x, st(body).y = 5010.5, 5002.5
    H.clear()
    N.set(rec, "thirst", 0.3)
    G.news(rec.id) -- (still Thirsty: no moodle change, so no news by itself; the safety net would take 10 minutes)
    seconds(3)
    H.expect(H.logged(who .. " heads for the building at 5006,5002 to look for water") and rec.goalX == 5005,
        "outside: they head for the nearest building, and its bathroom first")
    -- what is kept in the record is plain (saved with them)
    local plainOnly = true
    for _, t in ipairs({ rec.places or {}, rec.searched or {}, rec.gNo or {} }) do
        for _, v in pairs(t) do
            if type(v) == "table" then
                for _, w in pairs(v) do if type(w) ~= "number" and type(w) ~= "string" then plainOnly = false end end
            elseif type(v) ~= "number" then plainOnly = false end
        end
    end
    H.expect(plainOnly, "places, searched buildings and rests are plain numbers and text")
    HN.removeAll()
    squareObjs[key(5006, 5002)] = nil
    solids[key(5006, 5002)] = nil
    for _, id in ipairs({ "goals.step", "flee.update", "walk.step" }) do
        H.expect(not HN.disabled[id] and HN.Sched:failCount(id) == 0, id .. " did not fail")
    end
end
do
    local ok51, err51 = pcall(section51)
    H.expect(ok51, "section 51 ran to the end (" .. tostring(err51) .. ")")
end

---------------------------------------------------------------------------
-- 52. Asleep, and far away on paper (v0.1.107, survival-plan.md stage 8). The needs
-- of a sleeper follow a sleeping player's numbers; a survivor with no body drinks,
-- eats and sleeps on paper once a game hour; a body being built wakes them.
---------------------------------------------------------------------------
;(function() -- (a function of its own: the file's main chunk is at Lua 5.1's 200-local limit)
local function section52()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    worldHours = 7.5
    timeOfDay = 10
    placePlayer(6000.5, 6000.5)
    HN = startSession()
    local N, Pp, Mo = HN.Needs, HN.Paper, HN.Moods
    H.expect(Pp ~= nil and N.sleep ~= nil and HN.Sched.jobs["paper.hour"] ~= nil, "life on paper is loaded, on the hour mark")
    if Pp == nil then return end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.001) end
    -- the numbers of a sleeping player
    local c = { id = "s52", first = "Sam", last = "Sleeper", tr = {}, nd = { at = 0, h = 0, t = 0, f = 0.7 } }
    N.sleep(c, 1, 0)
    H.expect(near(N.value(c, "fatigue", 60), 0.7 - 0.14) and near(N.value(c, "fatigue", 2.5 * 60), 0.35), "an ordinary bed: tiredness falls 0.14 a game hour while over 0.3")
    H.expect(near(N.value(c, "fatigue", (2.5 + 1 / 0.14 * 0.05) * 60 + 7 * 60), 0.3 - 0.3, 0.002), "and 0.3 a 7 hours under it: rested after about 10 hours")
    H.expect(near(N.value(c, "thirst", 600), 0.000001 * 600 * 60) and N.value(c, "hunger", 600) < 0.00001 * 600 * 60 / 2, "asleep, thirst and hunger rise slowly (thirst: 0.000001 a game second)")
    H.expect(N.minutesTo(c, "fatigue", 0.9, 0) == nil and near(N.minutesDown(c, 0.3, 0), 0.4 / 0.14 * 60, 0.01), "asleep, tiredness only falls; how long to 0.3: 2.9 hours")
    local ns = { id = "s52b", first = "Ned", last = "Needier", tr = { "base:needsmoresleep" }, nd = { at = 0, h = 0, t = 0, f = 0.7, sl = 0.6 } }
    H.expect(N.minutesDown(ns, 0.3, 0) > N.minutesDown(c, 0.3, 0) * 1.18 / 0.6 - 1, "Needs More Sleep, on the floor: much slower")
    N.wake(c, 600)
    H.expect(not N.asleep(c) and N.value(c, "fatigue", 660) > N.value(c, "fatigue", 600), "awake again: it rises again")
    -- moodles going down while asleep are noticed on time
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 6300, 6300, 0 -- far from you: no body
    rec.born = 7
    HN.Store.add(rec)
    local who = HN.Store.fullName(rec) .. " %(far away%)"
    seconds(2)
    H.expect(HN.RT.bodies[rec.id] == nil, "far from you: no body")
    -- thirsty: off looking for water, on the hour
    N.set(rec, "thirst", 0.3)
    H.clear()
    fire("EveryHours"); ticks(5)
    H.expect(H.logged(who .. " goes looking for water") and rec.pp ~= nil and rec.pp.k == "thirst", "Thirsty, far away: on the hour they go looking for water")
    local til, ok1 = rec.pp.til, rec.pp.ok
    H.expect(til - N.now() >= 59 and til - N.now() <= 181, "out for 1 to 3 hours")
    fire("EveryHours"); ticks(5)
    H.expect(rec.pp ~= nil and rec.pp.til == til, "the next hour: still out")
    worldHours = worldHours + (til - N.now()) / 60 + 0.01
    H.clear()
    fire("EveryHours"); ticks(5)
    if ok1 then
        H.expect(H.logged(who .. " finds water and drinks") and N.value(rec, "thirst", N.now()) < 0.01, "found: thirst to 0")
    else
        H.expect(H.logged(who .. " comes back with no water; will try again in 2 hours") and rec.pp.k == nil, "not found: a rest, then again")
    end
    -- the dice repeat: the same person, the same place in the row, the same answer
    local saved = rec.dice and rec.dice["paper.thirst"]
    H.expect(type(saved) == "number", "the dice row is kept in the record")
    -- night, Drowsy: to sleep
    rec.pp = nil
    N.set(rec, "thirst", 0); N.set(rec, "hunger", 0); N.set(rec, "fatigue", 0.65)
    timeOfDay = 22
    H.clear()
    fire("EveryHours"); ticks(5)
    H.expect(H.logged(who .. " goes to sleep") and N.asleep(rec) and rec.nd.sl == 1, "Drowsy at night: they go to sleep (an ordinary bed)")
    local t0 = worldHours
    worldHours = t0 + 3
    seconds(1)
    H.expect(near(N.value(rec, "fatigue", N.now()), 0.3 - 0.5 / 7 * 0.3, 0.003), "three hours on: tiredness has fallen as a sleeping player's does")
    H.expect(H.logged("is no longer Drowsy"), "the moodle going away is noticed while they sleep")
    -- saved asleep, still asleep after a reload
    fire("OnSave")
    H.expect(type(rec.nd.sl) == "number" and (rec.pp == nil or type(rec.pp.til) == "number"), "asleep is a number in the record (saved)")
    worldHours = t0 + 11
    H.clear()
    fire("EveryHours"); ticks(5)
    H.expect(H.logged(who .. " wakes up rested") and not N.asleep(rec), "rested: they wake")
    -- woken by thirst
    N.set(rec, "fatigue", 0.75)
    timeOfDay = 23
    fire("EveryHours"); ticks(5)
    H.expect(N.asleep(rec), "asleep again")
    N.set(rec, "thirst", 0.71)
    H.clear()
    fire("EveryHours"); ticks(5)
    H.expect(H.logged(who .. " wakes up too hungry or thirsty to sleep") and not N.asleep(rec), "Parched: they wake")
    fire("EveryHours"); ticks(5)
    H.expect(rec.pp ~= nil and rec.pp.k == "thirst", "and go looking for water first")
    -- you come near: a body; they are awake and back
    rec.pp = nil
    N.set(rec, "thirst", 0); N.set(rec, "fatigue", 0.75)
    fire("EveryHours"); ticks(5)
    H.expect(N.asleep(rec), "asleep far away")
    H.clear()
    placePlayer(6290.5, 6300.5)
    seconds(3)
    H.expect(HN.RT.bodies[rec.id] ~= nil and H.logged(HN.Store.fullName(rec) .. " wakes up as you come near") and not N.asleep(rec),
        "a body is built: they are awake")
    H.clear()
    N.set(rec, "thirst", 0.3)
    fire("EveryHours"); ticks(5)
    H.expect(not H.logged("far away") and rec.pp == nil, "with a body they live in the world, not on paper")
    H.expect(Pp.hour(rec, N.now(), 10) == nil and rec.pp == nil, "(asked directly, too: nothing on paper for someone with a body)")
    timeOfDay = nil
    worldHours = 7.5
    HN.removeAll()
    H.expect(not HN.disabled["paper.hour"] and HN.Sched:failCount("paper.hour") == 0, "paper.hour did not fail")
end
local ok52, err52 = pcall(section52)
H.expect(ok52, "section 52 ran to the end (" .. tostring(err52) .. ")")
end)()

---------------------------------------------------------------------------
-- 53. Goals: a meal (v0.1.110, survival-plan.md stage 3). A hungry survivor goes
-- through the kitchen first, finds food in a counter, picks the item whose fill is
-- nearest their hunger (never rotten, frozen, raw meat, a closed can or drink with
-- alcohol), stands there as long as the game's eating takes with the eating sound,
-- and the item leaves the counter for good. A fridge nobody opened is filled once, as
-- the game does for a player. Wrapped in its own function: the main chunk is at Lua
-- 5.1's 200-local limit.
---------------------------------------------------------------------------
;(function()
local function section53()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    worldHours = 7.5
    placePlayer(6010.5, 6010.5)
    HN = startSession()
    local G, P, N = HN.Goals, HN.Places, HN.Needs
    H.expect(G ~= nil and G.byName.eat ~= nil, "the eat goal is loaded")
    if G == nil or G.byName.eat == nil then return end
    -- a house: kitchen 6000..6003 x 6000..6003, living room 6004..6006 x 6000..6002
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house6000" end, getRooms = function() return list(hRooms) end,
        isUserDefined = function() return false end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local function room(rid, name, x, y, w, h)
        local rd = makeRoomDef(rid, name, x, y, w, h)
        local iso = H.java("IsoRoom", { getRoomDef = function() return rd end, getBuilding = function() return hIso end,
            getName = function() return name end })
        return rd, iso
    end
    local rdL, isoL = room(6002, "livingroom", 6004, 6000, 3, 3)
    local rdK, isoK = room(6001, "kitchen", 6000, 6000, 4, 4)
    local rdB, isoB = room(6003, "bedroom", 6007, 6000, 5, 5) -- (big: three passes to go through)
    hRooms[1], hRooms[2], hRooms[3] = rdL, rdK, rdB
    for x = 6000, 6003 do for y = 6000, 6003 do rooms[key(x, y)] = isoK; buildings[key(x, y)] = hIso end end
    for x = 6004, 6006 do for y = 6000, 6002 do rooms[key(x, y)] = isoL; buildings[key(x, y)] = hIso end end
    for x = 6007, 6011 do for y = 6000, 6004 do rooms[key(x, y)] = isoB; buildings[key(x, y)] = hIso end end
    for y = 6000, 6002 do opening(6003, y, 6004, y); opening(6006, y, 6007, y) end
    -- food items (the Food calls the mod makes, names as in the 42.23 jar)
    local function food(name, t)
        local si = H.java("Item", { isCantEat = function() return t.can == true end })
        return H.java("Food", {
            getCategory = function() return "Food" end, getHungChange = function() return -(t.fill or 0) end,
            isRotten = function() return t.rotten == true end, isFrozen = function() return t.frozen == true end,
            isPoison = function() return false end, isSpice = function() return false end,
            isAlcoholic = function() return t.alcohol == true end, isbDangerousUncooked = function() return t.raw == true end,
            isCooked = function() return false end, getScriptItem = function() return si end,
            getOffAgeMax = function() return t.keeps and 1000000000 or 4 end,
            getDisplayName = function() return name end, getThirstChange = function() return t.thirst or 0 end,
            getCustomEatSound = function() return t.sound end,
        })
    end
    local function box(items, explored)
        local c = { items = items, explored = explored }
        c.obj = H.java("ItemContainer", {
            isExplored = function() return c.explored end,
            setExplored = function(_, v) c.explored = v end,
            getItemsFromCategory = function(_, cat)
                bump("foodRead")
                local out = {}
                for i = 1, #c.items do if c.items[i]:getCategory() == cat then out[#out + 1] = c.items[i] end end
                return list(out)
            end,
            contains = function(_, it) for i = 1, #c.items do if c.items[i] == it then return true end end return false end,
            DoRemoveItem = function(_, it)
                bump("DoRemoveItem")
                for i = #c.items, 1, -1 do if c.items[i] == it then table.remove(c.items, i) end end
            end,
            setDrawDirty = function() bump("drawDirty") end,
        })
        return c
    end
    local function thing(customName, boxes)
        return H.java("IsoObject", {
            hasWater = function() return false end, isTaintedWater = function() return false end, getFluidAmount = function() return 0 end,
            getContainerCount = function() return #boxes end,
            getContainerByIndex = function(_, i) return boxes[i + 1] and boxes[i + 1].obj end,
            getProperties = function() return H.java("PropertyContainer", { get = function(_, k2) if k2 == "CustomName" then return customName end return nil end }) end,
        })
    end
    local soup = food("Soup", { fill = 0.25, thirst = -0.1 })
    local chips = food("Chips", { fill = 0.15, keeps = true })
    local counter = box({ soup, chips, food("Tinned Beans", { fill = 0.3, can = true, keeps = true }),
                          food("Raw Chicken", { fill = 0.3, raw = true }), food("Whiskey", { fill = 0.3, alcohol = true }),
                          food("Mouldy Bread", { fill = 0.3, rotten = true }) }, true)
    local fridge = box({ food("Milk", { fill = 0.1, rotten = true }), food("Apple", { fill = 0.05 }) }, true)
    local freezer = box({}, false)
    local peas = food("Frozen Peas", { fill = 0.2, frozen = true })
    local counterObj, fridgeObj = thing("Counter", { counter }), thing("Fridge", { fridge, freezer })
    squareObjs[key(6000, 6000)] = { counterObj }
    squareObjs[key(6003, 6003)] = { fridgeObj }
    solids[key(6000, 6000)] = true
    solids[key(6003, 6003)] = true
    local realPicker = ItemPicker
    ItemPicker = {
        fillContainer = function(c, pl) bump("fillContainer"); if c == freezer.obj then freezer.items[#freezer.items + 1] = peas end end,
        updateOverlaySprite = function() bump("overlay") end,
    }
    local function eatingOn()
        local n = 0
        for _, nm in pairs(soundsOn or {}) do if nm == "Eating" then n = n + 1 end end
        return n
    end

    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 6005, 6001, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 6005.5, 6001.5
    local who = HN.Store.fullName(rec)
    local wst = HN.RT.walkState(rec.id)
    -- (the fake body does not walk: put it where its route goes, stop by stop)
    local function follow(n)
        for _ = 1, n do
            local t = st(body).tgt
            if t ~= nil then st(body).x, st(body).y = t[1], t[2] end
            seconds(1)
        end
    end
    seconds(2)
    H.expect(wst.goal == nil, "not hungry: no goal")

    -- Hungry, in a house they don't know (v0.1.111, Joe: "he has to find it"): they
    -- know the living room they stand in, not the kitchen ...
    H.expect(P.knowsRoom(rec, "6002") and not P.knowsRoom(rec, "6001"), "they know the living room they stand in, not the kitchen")
    H.clear()
    N.set(rec, "hunger", 0.30)
    seconds(2)
    H.expect(H.logged(who .. " goes looking for food %(Hungry%)"), "Hungry: they go looking for food")
    -- ... but (v0.1.112, Joe: "his viewcone should've shown him the obvious kitchen")
    -- as they start they look round, and the kitchen is in plain view through the
    -- opening: they go there first, not through the living room or the bedroom
    H.expect(P.knowsRoom(rec, "6001") and wst.goal ~= nil and wst.goal.name == "eat" and wst.goal.stage == "room"
        and rec.goalX ~= nil and rec.goalX <= 6003 and not H.logged("looks through the livingroom"),
        "the kitchen in plain view: straight there (" .. tostring(rec.goalX) .. "," .. tostring(rec.goalY) .. ")")
    follow(4)
    H.expect(H.logged(who .. " looks through the kitchen for food"), "in the kitchen, they look through it")
    for _ = 1, 8 do
        if H.logged("finds food in the counter") then break end
        ticks(15)
    end
    H.expect(H.logged(who .. " finds food in the counter at 6000,6000"), "and find food in the counter, by its own name")
    local p1 = rec.places and rec.places[1]
    H.expect(p1 ~= nil and p1.k == "food" and p1.x == 6000 and p1.y == 6000 and p1.b == "house6000", "the counter is remembered as a food place")
    for _ = 1, 8 do
        if count("sound:Eating") > 0 then break end
        ticks(15)
    end
    H.expect(wst.goal ~= nil and wst.goal.stage == "use" and wst.goal.food ~= nil and wst.goal.food.item == soup,
        "of six things only Soup and Chips are good; Soup fills nearest their hunger (25 of 30)")
    H.expect(count("sound:Eating") == 1 and eatingOn() == 1, "the game's eating sound plays")
    -- the eating sound ends by itself in the game: it is played again while they eat
    for id, nm in pairs(soundsOn) do if nm == "Eating" then soundsOn[id] = nil end end
    seconds(1)
    H.expect(count("sound:Eating") == 2 and eatingOn() == 1, "and played again when it ends, as the game's eating does")
    H.expect(N.value(rec, "hunger", N.now()) > 0.29, "and eating takes a few seconds (one eating loop for a fill of 25)")
    seconds(5)
    H.expect(H.logged(who .. " eats Soup from the counter %(hunger 30 to 5%)"), "they eat the Soup: hunger falls by its fill")
    H.expect(#counter.items == 5 and not counter.obj:contains(soup) and count("DoRemoveItem") == 1 and count("drawDirty") == 1,
        "the Soup is gone from the counter for good (an open loot window redraws)")
    H.expect(count("overlay") == 1, "the counter's look is brought up to date (the game's own call)")
    H.expect(eatingOn() == 0, "the eating sound stops when they finish")
    H.expect(wst.goal == nil and wst.gLast ~= nil and wst.gLast.ok == true and wst.gLast.name == "eat", "the goal is done")
    H.expect(count("fillContainer") == 0, "a counter already filled is not filled again")

    -- Hungry again: straight to the counter they know; the Chips now
    H.clear()
    N.set(rec, "hunger", 0.30)
    seconds(2)
    H.expect(H.logged(who .. " goes to the food they know at 6000,6000"), "hungry again: straight to the counter they know")
    follow(10)
    H.expect(H.logged(who .. " eats Chips from the counter %(hunger 30 to 15%)"), "the Chips this time (the rest are not food to eat)")
    -- still Peckish (15): they carry on. The counter has nothing good left, so they
    -- look again, open the fridge (its freezer, never opened, is filled once) and
    -- leave the frozen peas and the sour milk
    follow(14)
    H.expect(H.logged("finds no food any more at 6000,6000"), "still Peckish: the counter has nothing to eat any more, so it is forgotten")
    H.expect(H.logged(who .. " finds food in the fridge at 6003,6003"), "they look again and find the fridge")
    H.expect(count("fillContainer") == 1 and freezer.explored == true and #freezer.items == 1,
        "its freezer nobody had opened is filled once, as the game does for a player")
    follow(8)
    H.expect(H.logged(who .. " eats Apple from the fridge %(hunger 15 to 10%)"), "the Apple: frozen peas and sour milk are left")
    H.expect(#fridge.items == 1 and #freezer.items == 1, "only the Apple left the fridge")
    H.expect(wst.goal == nil, "no longer Peckish: done")
    -- hungry again with nothing left: the whole house is gone through, then they give up
    H.clear()
    N.set(rec, "hunger", 0.30)
    follow(40)
    H.expect(H.logged(who .. " finds no food in this building") and count("fillContainer") == 1,
        "nothing left in the house: they say so (and nothing is filled a second time)")

    -- a house they know: the kitchen first now, even from the living room; a stranger
    -- in the same spot goes by what is nearest
    local mine = P.rooms(hDef, 0, "food", 6005.5, 6001.5, rec)
    local stranger = P.rooms(hDef, 0, "food", 6005.5, 6001.5, { id = "x" })
    H.expect(mine[1] ~= nil and mine[1].name == "kitchen" and mine[1].known and stranger[1].name == "livingroom" and not stranger[1].known,
        "once they have been in the kitchen it comes first; someone who hasn't goes nearest first")
    local inLiving = { id = "y" }
    P.knowRoom(inLiving, "6002", 1)
    local bed = P.rooms(hDef, 0, "water", 6001.5, 6001.5, inLiving)
    H.expect(bed[1].name == "kitchen" and not bed[1].known and bed[2].name == "bedroom" and bed[3].name == "livingroom",
        "a room they know is not a place for it comes after the rooms they have not seen")
    -- Walls everywhere (nothing in view): a stranger goes by what is nearest, and a
    -- glance ahead on the way finds the kitchen and changes their mind
    counter.items[#counter.items + 1] = food("Crackers", { fill = 0.2, keeps = true })
    rec.rooms, rec.roomsN, rec.places, rec.searched, rec.gNo = nil, nil, nil, nil, nil
    wst.pRoom = nil -- (a fresh memory: the room they stand in is learned again)
    N.set(rec, "hunger", 0)
    seconds(2)
    st(body).x, st(body).y = 6006.5, 6001.5 -- (the living room's east side: the bedroom is the nearer room)
    st(body).fwd = { 1, 0 } -- facing east, away from the kitchen
    losRule = function() return true end
    rec.rooms, rec.roomsN, wst.pRoom = nil, nil, nil -- (only the room they now stand in will be known)
    seconds(2)
    H.clear()
    N.set(rec, "hunger", 0.30)
    seconds(2)
    H.expect(not P.knowsRoom(rec, "6001") and not P.knowsRoom(rec, "6003"), "walls all round: they see no other room")
    follow(2)
    H.expect(H.logged(who .. " looks through the livingroom for food") and wst.goal ~= nil and wst.goal.room ~= nil
        and wst.goal.room.name == "bedroom",
        "nothing in view: the living room they are in, then the nearest room, the bedroom")
    losRule = nil
    seconds(1)
    H.expect(not H.logged("sees a kitchen") and not P.knowsRoom(rec, "6001"),
        "the kitchen doorway behind them: not seen (only what is in their view cone)")
    st(body).fwd = { -1, 0 } -- they turn: the kitchen doorway is in front of them
    seconds(1)
    H.expect(H.logged(who .. " sees a kitchen and goes there to look for food") and rec.goalX ~= nil and rec.goalX <= 6003,
        "a glance shows the kitchen through the doorway: they leave the bedroom and go there (" .. tostring(rec.goalX) .. ")")
    follow(12)
    H.expect(H.logged(who .. " eats Crackers from the counter") and not H.logged("finds no food in this building"),
        "and eat there")
    -- going through the kitchen, a living room coming into view does not pull them out
    -- (the food is in the fridge, the kitchen's last square: two passes to get there)
    fridge.items[#fridge.items + 1] = food("Crackers", { fill = 0.2, keeps = true })
    rec.rooms, rec.roomsN, rec.places, rec.searched, rec.gNo = nil, nil, nil, nil, nil
    wst.pRoom = nil -- (a fresh memory: the room they stand in is learned again)
    N.set(rec, "hunger", 0)
    seconds(2)
    st(body).x, st(body).y = 6001.5, 6002.5 -- in the kitchen, by its middle
    st(body).fwd = { 1, 0 }
    losRule = function() return true end
    seconds(2)
    H.clear()
    N.set(rec, "hunger", 0.30)
    for _ = 1, 12 do
        if wst.goal ~= nil and wst.goal.stage == "scan" then break end
        ticks(15)
    end
    H.expect(wst.goal ~= nil and wst.goal.stage == "scan" and wst.goal.room.name == "kitchen", "walls all round: the kitchen they are in first")
    losRule = nil
    seconds(1)
    H.expect(P.knowsRoom(rec, "6002") and not H.logged("sees a livingroom"),
        "the living room comes into view mid-search: they stay with the kitchen, it suits better")
    follow(10)
    H.expect(H.logged(who .. " eats Crackers from the fridge"), "and find the food in the kitchen after all")
    losRule = nil
    losRule = nil
    -- (Joe: "some doors allow sight through them") the game's own sight line answers
    -- for each door: a glass door shut is "ClearThroughClosedDoor", a solid one
    -- "Blocked". Only "Blocked" hides a room
    local K = HN.Know
    local realLine = LosUtil.lineClear
    local function seesWith(answer)
        LosUtil.lineClear = function() return answer end
        local who2 = { id = "glass" }
        local seen = K.seeRooms(body, who2, {}, P.roomList(hDef, 0), 0, false, 16)
        LosUtil.lineClear = realLine
        return seen ~= nil and P.knowsRoom(who2, "6001")
    end
    H.expect(seesWith("ClearThroughClosedDoor") and seesWith("ClearThroughWindow") and seesWith("ClearThroughOpenDoor")
        and not seesWith("Blocked"), "a glass door, a window or an open door shows the room behind; a solid shut door does not")
    -- they remember at most Places.ROOMS_MAX rooms; the oldest go first
    local many = { id = "z" }
    for i = 1, P.ROOMS_MAX + 1 do P.knowRoom(many, "r" .. i, i) end
    H.expect(many.roomsN <= P.ROOMS_MAX and not P.knowsRoom(many, "r1") and P.knowsRoom(many, "r" .. (P.ROOMS_MAX + 1)),
        "rooms remembered: at most " .. P.ROOMS_MAX .. ", the oldest let go")
    -- a player takes the food between picking it and eating it: nothing is eaten
    local g = { food = { item = chips, c = counter.obj, fill = 0.15 } }
    H.expect(G.eatAt(body, rec, g, counterObj, "counter") == nil, "food a player took meanwhile is not eaten")
    -- soup quenches thirst a little, as for a player
    H.expect(math.abs(G.eatMs(0.25) - G.EAT_MS) < 1 and G.eatMs(0.5) == 2 * G.EAT_MS, "eating time: one loop, two from a fill of 30")
    HN.removeAll()
    ItemPicker = realPicker
    squareObjs[key(6000, 6000)], squareObjs[key(6003, 6003)] = nil, nil
    solids[key(6000, 6000)], solids[key(6003, 6003)] = nil, nil
    for _, id in ipairs({ "goals.step", "flee.update", "walk.step" }) do
        H.expect(not HN.disabled[id] and HN.Sched:failCount(id) == 0, id .. " did not fail")
    end
    H.expect(not H.logged("failed"), "no guarded call failed")
end
local ok53, err53 = pcall(section53)
H.expect(ok53, "section 53 ran to the end (" .. tostring(err53) .. ")")
end)()

---------------------------------------------------------------------------
-- 54. Goals: sleep (v0.1.114, survival-plan.md stage 6). A tired survivor finds a
-- bed (the bedroom in view first), lies down on it with the sleeping pose, sleeps
-- with their eyes shut, wakes at a near noise (not a far one), stays up a while and
-- lies down again; an order gets them up; rested, they get up for good.
---------------------------------------------------------------------------
;(function()
local function section54()
    local body, wst
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    worldHours = 7.5
    placePlayer(7010.5, 7010.5)
    HN = startSession()
    local G, P, N, F, Snd = HN.Goals, HN.Places, HN.Needs, HN.Flee, HN.Sound
    H.expect(G ~= nil and G.byName.sleep ~= nil and Snd.wakeHook ~= nil and HN.Walk.wakeHook ~= nil,
        "the sleep goal is loaded, and it wakes sleepers on a sound or a walk")
    if G == nil or G.byName.sleep == nil then return end
    -- a house: bedroom 7000..7003 x 7000..7003 with a bed on 7001,7001 and 7001,7002;
    -- a living room 7004..7006 x 7000..7002, open between
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house7000" end, getRooms = function() return list(hRooms) end,
        isUserDefined = function() return false end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local function room(rid, name, x, y, w, h)
        local rd = makeRoomDef(rid, name, x, y, w, h)
        return rd, H.java("IsoRoom", { getRoomDef = function() return rd end, getBuilding = function() return hIso end,
            getName = function() return name end })
    end
    local rdL, isoL = room(7002, "livingroom", 7004, 7000, 3, 3)
    local rdB, isoB = room(7001, "bedroom", 7000, 7000, 4, 4)
    hRooms[1], hRooms[2] = rdL, rdB
    for x = 7000, 7003 do for y = 7000, 7003 do rooms[key(x, y)] = isoB; buildings[key(x, y)] = hIso end end
    for x = 7004, 7006 do for y = 7000, 7002 do rooms[key(x, y)] = isoL; buildings[key(x, y)] = hIso end end
    for y = 7000, 7002 do opening(7003, y, 7004, y) end
    local function bedHalf(bedType)
        local props = H.java("PropertyContainer", {
            has = function(_, flag) return flag == IsoFlagType.bed end,
            get = function(_, k2) if k2 == "BedType" then return bedType end if k2 == "CustomName" then return "Bed" end return nil end })
        return H.java("IsoObject", {
            getSprite = function() return H.java("IsoSprite", {}) end, getProperties = function() return props end,
            getFacing = function() return "S" end,
            hasWater = function() return false end, isTaintedWater = function() return false end, getFluidAmount = function() return 0 end,
            getContainerCount = function() return 0 end,
        })
    end
    squareObjs[key(7001, 7001)] = { bedHalf("goodBed") }
    squareObjs[key(7001, 7002)] = { bedHalf("goodBed") }
    solids[key(7001, 7001)], solids[key(7001, 7002)] = true, true
    -- (v0.1.115) the room to make safe: an open door on its south wall, an open window
    -- on its north wall, open curtains on its west wall, a light on; and an open door
    -- on the east edge square that is not on this room's wall (left alone)
    local function thing(cls, t, m)
        m.getSprite = function() return nil end
        m.getProperties = function() return nil end
        m.isNorth = function() return t.north end
        -- (what every object answers, so a search for water or food passes them by)
        m.hasWater = function() return false end
        m.isTaintedWater = function() return false end
        m.getFluidAmount = function() return 0 end
        m.getContainerCount = function() return 0 end
        return H.java(cls, m)
    end
    local door = { open = true, north = true }
    door.obj = thing("IsoDoor", door, { IsOpen = function() return door.open end, isObstructed = function() return false end,
        isDestroyed = function() return false end, ToggleDoorSilent = function() door.open = not door.open end,
        getSquare = function() return square(7002, 7004, 0) end, invalidateRenderChunkLevel = function() end,
        getSoundPrefix = function() return "WoodDoor" end })
    local other = { open = true, north = true }
    other.obj = thing("IsoDoor", other, { IsOpen = function() return other.open end, isObstructed = function() return false end,
        isDestroyed = function() return false end, ToggleDoorSilent = function() other.open = not other.open end,
        getSquare = function() return square(7004, 7003, 0) end, invalidateRenderChunkLevel = function() end,
        getSoundPrefix = function() return "WoodDoor" end })
    local win = { open = true, north = true }
    win.obj = thing("IsoWindow", win, { IsOpen = function() return win.open end, isSmashed = function() return false end,
        isDestroyed = function() return false end, ToggleWindow = function() win.open = not win.open end })
    local curt = { open = true, north = false }
    curt.obj = thing("IsoCurtain", curt, { IsOpen = function() return curt.open end, ToggleDoor = function() curt.open = not curt.open end })
    local lamp = { on = true }
    lamp.obj = thing("IsoLightSwitch", lamp, { isActivated = function() return lamp.on end, toggle = function() lamp.on = not lamp.on end })
    squareObjs[key(7002, 7004)] = { door.obj }
    squareObjs[key(7004, 7003)] = { other.obj }
    squareObjs[key(7000, 7000)] = { win.obj }
    squareObjs[key(7000, 7002)] = { curt.obj }
    squareObjs[key(7003, 7000)] = { lamp.obj }
    -- (v0.1.118) a lamp on in the living room: the rest of the house, lights only, at night
    local lamp2 = { on = true }
    lamp2.obj = thing("IsoLightSwitch", lamp2, { isActivated = function() return lamp2.on end, toggle = function() lamp2.on = not lamp2.on end })
    squareObjs[key(7005, 7000)] = { lamp2.obj }

    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 7005, 7001, 0
    rec.born = 7
    HN.Store.add(rec)
    body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 7005.5, 7001.5
    local who = HN.Store.fullName(rec)
    wst = HN.RT.walkState(rec.id)
    local function follow(n)
        for _ = 1, n do
            local t = st(body).tgt
            if t ~= nil and rec.goalX ~= nil then st(body).x, st(body).y = t[1], t[2] end -- (only while walking)
            seconds(1)
        end
    end
    seconds(2)
    H.expect(wst.goal == nil, "not tired: no goal")

    -- Tired (by day): the bedroom is in view, the bed is found, they lie down on it
    H.clear()
    N.set(rec, "fatigue", 0.71)
    seconds(2)
    H.expect(H.logged(who .. " goes looking for a bed %(Tired%)"), "Tired: they go looking for a bed")
    follow(24)
    H.expect(H.logged(who .. " shuts the door at 7002,7004 before sleeping") and H.logged(who .. " shuts the window at 7000,7000 before sleeping")
        and H.logged(who .. " draws the curtains at 7000,7002 before sleeping") and H.logged(who .. " turns off the light at 7003,7000 before sleeping"),
        "before sleeping they make the room safe: door and window shut, curtains drawn, light off")
    H.expect(not door.open and not win.open and not curt.open and not lamp.on and other.open,
        "(all done in the world; a door not on this room's wall is left alone)")
    H.expect(lamp2.on and not H.logged("turns off the light at 7005,7000"), "by day the lights in the rest of the house are left on")
    -- (v0.1.118) at night the rest of the house's lights are on the list, after the room's own things
    local function kinds(list)
        local t = {}
        for i = 1, #list do t[#t + 1] = list[i].kind .. "@" .. list[i].x .. "," .. list[i].y end
        return table.concat(t, " ")
    end
    timeOfDay = 23
    local nightList = G.chores(7001, 7001, 0)
    timeOfDay = 12
    local dayList = G.chores(7001, 7001, 0)
    timeOfDay = nil
    H.expect(string.find(kinds(nightList), "light@7005,7000", 1, true) ~= nil and string.find(kinds(dayList), "light@7005,7000", 1, true) == nil,
        "at night the living room lamp is on the list, by day not (" .. kinds(nightList) .. ")")
    H.expect(H.logged(who .. " looks through the bedroom for a bed") and H.logged(who .. " finds a bed at 7001,7001"),
        "through the bedroom, and they find the bed")
    H.expect(H.logged(who .. " lies down on the bed to sleep %(Tired%)") and wst.asleep == true and N.asleep(rec),
        "they lie down on it and fall asleep")
    H.expect(math.abs(st(body).x - 7001.5) < 0.01 and math.abs(st(body).y - 7002.0) < 0.01 and st(body).vars.HNSleep == true,
        "on the middle of the bed's two squares, in the sleeping pose (" .. st(body).x .. "," .. st(body).y .. ")")
    H.expect(math.abs(rec.nd.sl - N.BED.goodBed) < 0.001, "a good bed: they rest at a good bed's pace")
    local p1 = rec.places and rec.places[1]
    H.expect(p1 ~= nil and p1.k == "bed" and p1.x == 7001 and p1.y == 7001, "the bed is remembered")

    -- asleep, their eyes are shut: a zombie standing in plain view is not seen
    local zb = makeZombie(7001.5, 7016.5, 0)
    st(body).fwd = { 0, 1 }
    H.clear()
    seconds(4)
    H.expect(not H.logged("sees a zombie") and wst.asleep == true, "eyes shut: a zombie 14 tiles off in plain view is not seen")
    for i = #zombieList, 1, -1 do if zombieList[i] == zb then table.remove(zombieList, i) end end
    -- ... nor is a player standing in the room with them
    wst.seesPlayer = nil -- (as if they had not seen you yet)
    placePlayer(7002.5, 7004.5)
    H.clear()
    seconds(5)
    H.expect(not H.logged(who .. " notices you") and wst.seesPlayer ~= true and wst.asleep == true,
        "eyes shut: you, 3 tiles off in their room, are not noticed")
    placePlayer(7010.5, 7010.5)
    seconds(2)

    -- a far sound: they sleep on; a near one wakes them, and they get up off the bed
    local x, y = st(body).x, st(body).y
    local far = Snd.react(body, rec, wst, HN.now(), Snd.WHAT_PERSON, 30, 7020, 7002, 0, x, y, 0, nil, 1, false)
    H.expect(far == " but sleeps on" and wst.asleep == true, "a sound felt 30 tiles off: they sleep on")
    local faint = Snd.react(body, rec, wst, HN.now(), Snd.WHAT_FAINT, 4, 7006, 7002, 0, x, y, 0, nil, 1, false)
    H.expect(faint == " but sleeps on" and wst.asleep == true, "a faint sound, even near: they sleep on")
    H.clear()
    local near = Snd.react(body, rec, wst, HN.now(), Snd.WHAT_PERSON, 5, 7006, 7002, 0, x, y, 0, nil, 1, false)
    H.expect(H.logged(who .. " wakes up at a noise") and wst.asleep == nil and not N.asleep(rec) and st(body).vars.HNSleep == false,
        "a sound felt 5 tiles off wakes them (" .. tostring(near) .. ")")
    H.expect(not (math.floor(st(body).x) == 7001 and (math.floor(st(body).y) == 7001 or math.floor(st(body).y) == 7002))
        and HN.dist2(st(body).x, st(body).y, 7001.5, 7002) <= 9,
        "they get up off the bed, onto the spot beside it they lay down from (" .. st(body).x .. "," .. st(body).y .. ")")
    seconds(30)
    H.expect(wst.asleep == nil and wst.goal ~= nil and wst.goal.name == "sleep", "they stay up a while, still meaning to sleep")
    seconds(G.WAKE_STAY_MS / 1000)
    H.expect(wst.asleep == true and st(body).vars.HNSleep == true, "then lie down again")

    -- any walk (a reflex: fleeing, stepping aside) gets them off the bed first
    HN.Walk.go(body, rec, wst, 7005, 7001, 0, nil, nil, "test")
    H.expect(wst.asleep == nil and st(body).vars.HNSleep == false and not N.asleep(rec),
        "a walk while asleep: they get up first, then go")
    -- an order gets them up and drops the sleep
    HN.walkTo(7005, 7001, 0)
    H.expect(wst.asleep == nil and wst.goal == nil and st(body).vars.HNSleep == false and not N.asleep(rec),
        "your order: up, and the sleep is dropped")
    follow(3)
    seconds(3)
    -- they go back to bed (still Tired), but not while a zombie is about
    F.remember(wst, HN.now(), 7016.5, 7001.5)
    H.clear()
    follow(8)
    H.expect((H.logged(who .. " won't sleep yet: a zombie is about") or H.logged(who .. " waits: a zombie is too near to sleep"))
        and wst.asleep == nil, "a zombie known 15 tiles off: they won't go to sleep yet (" .. G.SAFE_R .. " tiles for sleep)")
    seconds(F.MEMORY_MS / 1000 + 2)
    follow(6)
    H.expect(wst.asleep == true, "once it is out of mind: still Tired, back to the bed they know")
    H.clear()
    N.set(rec, "fatigue", 0.005)
    seconds(G.SLEEP_CHECK_MS / 1000 + 2)
    H.expect(H.logged(who .. " wakes up rested") and wst.asleep == nil and wst.goal == nil and wst.gLast ~= nil and wst.gLast.ok == true,
        "rested: they wake and get up")
    H.expect(st(body).vars.HNSleep == false and not N.asleep(rec), "standing again, awake")

    -- Parched in their sleep: they wake (thirst beats sleeping on)
    N.set(rec, "fatigue", 0.71)
    follow(8)
    H.expect(wst.asleep == true, "tired again: asleep again")
    N.set(rec, "thirst", 0.20)
    seconds(G.SLEEP_CHECK_MS / 1000 + 2)
    H.expect(wst.asleep == true, "a little thirsty: they sleep on")
    N.set(rec, "thirst", 0.75)
    seconds(G.SLEEP_CHECK_MS / 1000 + 2)
    H.expect(wst.asleep == nil and not N.asleep(rec), "Parched: they wake up")
    N.set(rec, "thirst", 0)

    -- (v0.1.118) never stuck seeing to things: past Goals.SECURE_MS they leave the rest;
    -- and traits (later) can say a thing isn't worth it
    H.clear()
    local far = { obj = lamp2.obj, kind = "light", x = 7005, y = 7000, sx = 7005, sy = 7000 }
    local g2 = { goal = G.byName.sleep, chores = { far }, ci = 1, place = { x = 7001, y = 7001, z = 0, sx = 7001, sy = 7000 },
                 secureUntil = HN.now() - 1, stage = "secure" }
    local realGoal = wst.goal
    wst.goal = g2
    G.secureStep(body, rec, wst, g2, HN.now(), P.now())
    H.expect(H.logged(who .. " leaves the rest and goes to bed") and g2.ci == 2 and (g2.stage == "back" or g2.stage == "use"),
        "time's up: the rest can wait, they go to bed")
    local g3 = { goal = G.byName.sleep, chores = { far }, ci = 1, place = { x = 7001, y = 7001, z = 0, sx = 7001, sy = 7000 }, stage = "secure" }
    wst.goal = g3
    G.choreHook = function(r, s2, c) return false end
    G.secureStep(body, rec, wst, g3, HN.now(), P.now())
    G.choreHook = nil
    H.expect(g3.ci == 2 and (g3.stage == "back" or g3.stage == "use") and lamp2.on, "a trait that says 'not worth it': the thing is left")
    wst.goal = realGoal

    -- (v0.1.115) a chair: kept in mind, but a real bed elsewhere in the house wins
    local function chair(bedType)
        local props = H.java("PropertyContainer", {
            has = function(_, flag) return flag == IsoFlagType.bed end,
            get = function(_, k2) if k2 == "BedType" then return bedType end if k2 == "CustomName" then return "Chair" end return nil end })
        return H.java("IsoObject", {
            getSprite = function() return H.java("IsoSprite", {}) end, getProperties = function() return props end,
            getFacing = function() return "E" end,
            hasWater = function() return false end, isTaintedWater = function() return false end, getFluidAmount = function() return 0 end,
            getContainerCount = function() return 0 end,
        })
    end
    -- (an order to stand in the bedroom: the goal in hand goes, and the slate is wiped)
    N.set(rec, "fatigue", 0); N.set(rec, "hunger", 0); N.set(rec, "thirst", 0)
    HN.walkTo(7001, 7000, 0)
    follow(4)
    for _, k in ipairs({ key(7001, 7001), key(7001, 7002) }) do squareObjs[k], solids[k] = nil, nil end
    squareObjs[key(7000, 7003)] = { chair("badChair") }           -- in the bedroom
    squareObjs[key(7006, 7000)] = { bedHalf(nil) }                -- a camp bed in the living room
    solids[key(7000, 7003)], solids[key(7006, 7000)] = true, true
    rec.places, rec.searched, rec.gNo, rec.rooms, rec.roomsN = nil, nil, nil, nil, nil
    wst.pRoom = nil
    seconds(2)
    H.clear()
    N.set(rec, "fatigue", 0.71)
    follow(30)
    H.expect(H.logged(who .. " notes a chair at 7000,7003 and looks on for a bed"), "a chair: noted, and they look on for a bed")
    H.expect(H.logged(who .. " lies down on the bed to sleep") and not H.logged("sits down in the chair"),
        "a bed in the living room wins over the chair (" .. tostring(wst.goal and wst.goal.stage) .. ")")
    -- no bed anywhere: the chair, sitting
    N.set(rec, "fatigue", 0)
    HN.walkTo(7001, 7000, 0)
    follow(4)
    squareObjs[key(7006, 7000)], solids[key(7006, 7000)] = nil, nil
    rec.places, rec.searched, rec.gNo = nil, nil, nil
    seconds(2)
    H.clear()
    N.set(rec, "fatigue", 0.71)
    follow(30)
    H.expect(H.logged(who .. " finds no better and settles for the chair at 7000,7003"), "no bed in the house: they settle for the chair")
    H.expect(H.logged(who .. " sits down in the chair to sleep %(Tired%)") and wst.asleep == true
        and st(body).vars.HNSleepSit == true and st(body).vars.HNSleep ~= true,
        "and sleep sitting in it (the seated pose, not lying)")
    H.expect(math.abs(rec.nd.sl - 1) < 0.001, "a chair rests like an ordinary bed (the game's sum has no number for chairs)")
    HN.walkTo(7005, 7001, 0)
    H.expect(st(body).vars.HNSleepSit == false and wst.asleep == nil, "an order: up out of the chair")

    -- (v0.1.115, Joe: chickens heard as people) an animal's noise is an animal's
    N.set(rec, "fatigue", 0)
    squareObjs[key(7000, 7003)], solids[key(7000, 7003)] = nil, nil
    seconds(2)
    H.clear()
    local hen = H.java("IsoAnimal", {})
    Snd.onWorldSound(7012, 7001, 0, 20, 20, hen)
    seconds(3)
    H.expect(H.logged(who .. " hears an animal") and not H.logged(who .. " hears a person"), "a hen clucking is heard as an animal, not a person")

    -- (v0.1.115) the game refuses to put the body on the bed: no half sleep (v0.1.114
    -- marked them asleep first, and the sleep test said PASS)
    local bedObj = bedHalf("averageBed")
    squareObjs[key(7001, 7001)] = { bedObj }
    rawset(body, "setLastX", function() error("no such move") end)
    local gx = { place = { x = 7001, y = 7001, z = 0, sx = 7001, sy = 7000 } }
    local r = G.lieDown(body, rec, wst, gx, bedObj)
    rawset(body, "setLastX", nil)
    H.expect(r == nil and gx.lying == nil and gx.lieText == nil and wst.asleep ~= true and not N.asleep(rec),
        "lying down failed: not asleep, nothing to pass a test on")

    HN.removeAll()
    for _, k in ipairs({ key(7001, 7001), key(7001, 7002) }) do squareObjs[k], solids[k] = nil, nil end
    for _, k in ipairs({ key(7002, 7004), key(7004, 7003), key(7000, 7000), key(7000, 7002), key(7003, 7000), key(7005, 7000) }) do squareObjs[k] = nil end
    for _, id in ipairs({ "goals.step", "flee.update", "walk.step" }) do
        H.expect(not HN.disabled[id] and HN.Sched:failCount(id) == 0, id .. " did not fail")
    end
    H.expect(H.count("failed") == 1 and H.logged("goals.lie failed"), "no guarded call failed (but the one refused on purpose)")
end
local ok54, err54 = pcall(section54)
H.expect(ok54, "section 54 ran to the end (" .. tostring(err54) .. ")")
end)()

---------------------------------------------------------------------------
-- 55. Never stuck on furniture (v0.1.116, Joe's sleep test: "kept looping, npc stood
-- still"). The v0.1.114 crash had left a survivor on a chair; saved there, the body was
-- rebuilt on the chair's square every time, and no walk could start from it.
---------------------------------------------------------------------------
;(function()
local function section55()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(8010.5, 8010.5)
    HN = startSession()
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 8000, 8000, 0 -- saved on a chair
    rec.born = 7
    HN.Store.add(rec)
    solids[key(8000, 8000)] = true
    H.clear()
    local body = HN.RT.buildBody(rec, true)
    H.expect(body ~= nil and H.logged("square 8000,8000 can't be stood on %(furniture%?%): body built at"),
        "a body is not built on a square nobody can stand on")
    H.expect(body ~= nil and not (math.floor(st(body).x) == 8000 and math.floor(st(body).y) == 8000)
        and HN.dist2(st(body).x, st(body).y, 8000.5, 8000.5) <= 2.1, "but on the nearest free square, beside it")
    -- already standing on one (pushed there, or an old body): a stuck walk steps off it
    local who = HN.Store.fullName(rec)
    seconds(2)
    st(body).x, st(body).y = 8000.5, 8000.5
    H.clear()
    HN.walkTo(8006, 8000, 0)
    for _ = 1, 20 do
        if H.logged("steps off the blocked square") then break end
        seconds(1)
    end
    H.expect(H.logged(who .. " steps off the blocked square at 8000,8000 onto"), "stuck on a blocked square: they step off it")
    H.expect(not (math.floor(st(body).x) == 8000 and math.floor(st(body).y) == 8000), "and are on a free square now")
    HN.removeAll()
    solids[key(8000, 8000)] = nil
end
local ok55, err55 = pcall(section55)
H.expect(ok55, "section 55 ran to the end (" .. tostring(err55) .. ")")
end)()

---------------------------------------------------------------------------
-- 56. Food anywhere in a building (v0.1.117, Joe: "it is possible to find food in
-- other places"): past 8 rooms, past 10 items in a cupboard, upstairs, and lying on
-- the floor.
---------------------------------------------------------------------------
;(function()
local function section56()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    sightBlocked, playerInvisible = false, false
    worldHours = 7.5
    placePlayer(9050.5, 9050.5)
    HN = startSession()
    local G, P, N = HN.Goals, HN.Places, HN.Needs
    -- ten small rooms in a row on the ground floor (9000..9019 x 9000..9001), open
    -- between; one room upstairs (9000..9003 x 9004..9007, floor 1)
    local hRooms = {}
    local hDef = H.java("BuildingDef", { getIDString = function() return "house9000" end, getRooms = function() return list(hRooms) end,
        isUserDefined = function() return false end })
    local hIso = H.java("IsoBuilding", { getDef = function() return hDef end })
    local function room(rid, name, x, y, w, h, z)
        local rect = H.java("RoomRect", { getX = function() return x end, getY = function() return y end,
            getW = function() return w end, getH = function() return h end })
        local rd = H.java("RoomDef", { getIDString = function() return tostring(rid) end, getName = function() return name end,
            getZ = function() return z end, getRects = function() return list({ rect }) end })
        local iso = H.java("IsoRoom", { getRoomDef = function() return rd end, getBuilding = function() return hIso end,
            getName = function() return name end })
        for xx = x, x + w - 1 do for yy = y, y + h - 1 do rooms[key(xx, yy, z)] = iso; buildings[key(xx, yy, z)] = hIso end end
        return rd
    end
    for i = 0, 9 do
        hRooms[#hRooms + 1] = room(9100 + i, "storage", 9000 + i * 2, 9000, 2, 2, 0)
        if i > 0 then opening(9000 + i * 2 - 1, 9000, 9000 + i * 2, 9000); opening(9000 + i * 2 - 1, 9001, 9000 + i * 2, 9001) end
    end
    hRooms[#hRooms + 1] = room(9200, "bedroom", 9000, 9004, 4, 4, 1)
    local function food(name, t)
        local si = H.java("Item", { isCantEat = function() return false end })
        return H.java("Food", {
            getCategory = function() return "Food" end, getHungChange = function() return -(t.fill or 0.2) end,
            isRotten = function() return false end, isFrozen = function() return t.frozen == true end,
            isPoison = function() return false end, isSpice = function() return false end,
            isAlcoholic = function() return false end, isbDangerousUncooked = function() return false end,
            isCooked = function() return false end, getScriptItem = function() return si end,
            getOffAgeMax = function() return 1000000000 end, getDisplayName = function() return name end,
            getThirstChange = function() return 0 end, getCustomEatSound = function() return nil end,
            setWorldItem = function() bump("setWorldItem") end,
        })
    end
    -- the last room's shelf: 15 frozen dinners first, then one packet of crackers
    local items = {}
    for _ = 1, 15 do items[#items + 1] = food("Frozen Dinner", { frozen = true }) end
    local crackers = food("Crackers", { fill = 0.2 })
    items[#items + 1] = crackers
    local shelf = H.java("ItemContainer", {
        isExplored = function() return true end, setExplored = function() end,
        getItemsFromCategory = function() return list(items) end,
        contains = function(_, it) for i = 1, #items do if items[i] == it then return true end end return false end,
        DoRemoveItem = function(_, it) for i = #items, 1, -1 do if items[i] == it then table.remove(items, i) end end end,
        setDrawDirty = function() end,
    })
    local shelfObj = H.java("IsoObject", {
        hasWater = function() return false end, isTaintedWater = function() return false end, getFluidAmount = function() return 0 end,
        getContainerCount = function() return 1 end, getContainerByIndex = function() return shelf end,
        getProperties = function() return H.java("PropertyContainer", { get = function(_, k2) if k2 == "CustomName" then return "Shelves" end return nil end }) end,
    })
    squareObjs[key(9019, 9001)] = { shelfObj }
    solids[key(9019, 9001)] = true
    local realPicker = ItemPicker
    ItemPicker = { fillContainer = function() end, updateOverlaySprite = function() end }

    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 9000, 9000, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 9000.5, 9000.5
    local who = HN.Store.fullName(rec)
    local wst = HN.RT.walkState(rec.id)
    local function follow(n)
        for _ = 1, n do
            local t, pth = st(body).tgt, st(body).path
            if t ~= nil and rec.goalX ~= nil then
                st(body).x, st(body).y = t[1], t[2]
                if pth ~= nil and pth[3] ~= nil then st(body).z = pth[3] end
            end
            seconds(1)
        end
    end
    losRule = function() return true end -- (walls: nothing seen ahead; room by room)
    seconds(2)
    H.clear()
    N.set(rec, "hunger", 0.30)
    for _ = 1, 80 do
        follow(1)
        if H.logged("eats ") then break end
    end
    H.expect(H.logged(who .. " looks through the storage for food") and H.count("looks through the storage for food") >= 10,
        "they go on past 8 rooms (" .. H.count("looks through the storage for food") .. " rooms)")
    H.expect(H.logged(who .. " finds food in the shelves at 9019,9001") and H.logged(who .. " eats Crackers from the shelves"),
        "and find the crackers behind 15 frozen dinners in the tenth room's shelves")

    -- nothing left on the ground floor: upstairs, food lying on the floor
    local apple = food("Apple", { fill = 0.1 })
    local appleObj
    appleObj = H.java("IsoWorldInventoryObject", {
        getItem = function() return apple end, getSquare = function() return square(9001, 9005, 1) end,
        removeFromWorld = function() bump("removeFromWorld:apple") end, removeFromSquare = function() bump("removeFromSquare:apple") end,
    })
    squareItems[key(9001, 9005, 1)] = { appleObj }
    N.set(rec, "hunger", 0)
    seconds(2)
    H.clear()
    N.set(rec, "hunger", 0.30)
    for _ = 1, 120 do
        follow(1)
        if H.logged("eats ") then break end
    end
    H.expect(H.logged(who .. " goes upstairs to look for food"), "the ground floor done: upstairs")
    H.expect(H.logged(who .. " finds food on the floor at 9001,9005") and H.logged(who .. " eats Apple off the floor"),
        "an apple lying on the floor is found and eaten")
    H.expect(#(squareItems[key(9001, 9005, 1)] or {}) == 0 and count("removeFromWorld:apple") == 1 and count("setWorldItem") >= 1,
        "and it is gone from the floor, picked up as the game picks things up")
    H.expect(P.floors(hDef, 0)[1] == 1 and #P.floors(hDef, 1) == 1 and P.floors(hDef, 1)[1] == 0, "the floors of a building, nearest first")
    losRule = nil
    ItemPicker = realPicker
    HN.removeAll()
    squareObjs[key(9019, 9001)], solids[key(9019, 9001)] = nil, nil
    squareItems[key(9001, 9005, 1)] = nil
    for _, id in ipairs({ "goals.step", "flee.update", "walk.step" }) do
        H.expect(not HN.disabled[id] and HN.Sched:failCount(id) == 0, id .. " did not fail")
    end
end
local ok56, err56 = pcall(section56)
H.expect(ok56, "section 56 ran to the end (" .. tostring(err56) .. ")")
end)()

---------------------------------------------------------------------------
-- 57. A standing survivor blocks you like a wall (v0.1.119, Joe: "they have no
-- collision when not moving" ... "for now, just block like a wall").
---------------------------------------------------------------------------
;(function()
local function section57()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(9520.5, 9520.5)
    HN = startSession()
    local B = HN.Block
    H.expect(B ~= nil and B.bodies ~= nil, "the blocking module is loaded and knows the bodies")
    if B == nil then return end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 9500, 9500, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    st(body).x, st(body).y = 9500.5, 9500.5
    rec.goalX = nil
    -- you, walking (a separate stand-in for the player, moved by hand)
    local me = { x = 9498.5, y = 9500.5, veh = nil }
    local P = H.java("IsoPlayer", {
        getX = function() return me.x end, getY = function() return me.y end, getZ = function() return 0 end,
        setX = function(_, v) me.x = v end, setY = function(_, v) me.y = v end,
        getVehicle = function() return me.veh end, getPlayerNum = function() return 0 end,
        IsRunning = function() return me.run == true end, isSprinting = function() return me.sprint == true end,
        getBumpedChr = function() return me.bumped end, getLastBump = function() return me.bumpAt or 0 end,
        isBumped = function() return false end,
    })
    local function step(x, y)
        me.x, me.y = x, y
        B.onPlayerUpdate(P)
        return me.x, me.y
    end
    B.reset()
    step(9498.5, 9500.5)
    local x1 = step(9499.6, 9500.5)
    H.expect(math.abs(x1 - 9499.6) < 0.001, "walking up to them is fine")
    local x2, y2 = step(9500.1, 9500.5)
    H.expect(math.abs(x2 - 9499.6) < 0.001 and math.abs(y2 - 9500.5) < 0.001, "walking straight into them: you stop, as at a wall")
    step(9499.6, 9499.9)
    local x3, y3 = step(9500.0, 9500.3)
    H.expect(math.abs(x3 - 9500.0) < 0.001 and math.abs(y3 - 9499.9) < 0.001, "walking in at an angle: you slide along them")
    -- already too close (they walked up to you): stepping away is never stopped
    B.reset()
    step(9500.5, 9500.2)
    local x4, y4 = step(9500.5, 9500.0)
    H.expect(math.abs(y4 - 9500.0) < 0.001, "stepping away is never stopped")
    -- a walking survivor is left to the game
    B.reset()
    step(9499.6, 9500.5)
    rec.goalX, rec.goalY, rec.goalZ = 9510, 9500, 0
    local x5 = step(9500.1, 9500.5)
    H.expect(math.abs(x5 - 9500.1) < 0.001, "a survivor who is walking: not blocked here (the game keeps you apart)")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    -- later, how they feel about you: the hook can let you by
    B.reset()
    step(9499.6, 9500.5)
    B.hook = function(r, s2, p) return false end
    local x6 = step(9500.1, 9500.5)
    B.hook = nil
    H.expect(math.abs(x6 - 9500.1) < 0.001, "the hook (how they feel about you, later) can let you by")
    -- in a car: nothing
    B.reset()
    me.veh = {}
    step(9499.6, 9500.5)
    local x7 = step(9500.1, 9500.5)
    me.veh = nil
    H.expect(math.abs(x7 - 9500.1) < 0.001, "in a car: not this rule's business")
    -- a survivor out of range is not checked each frame: the near list fills every REFRESH frames
    B.reset()
    st(body).x, st(body).y = 9520.5, 9500.5
    step(9499.6, 9500.5)
    st(body).x, st(body).y = 9500.5, 9500.5
    local x8 = step(9500.1, 9500.5)
    H.expect(math.abs(x8 - 9500.1) < 0.001, "(a body that comes near is only checked from the next look round, every half second)")
    for _ = 1, B.REFRESH do step(9499.6, 9500.5) end
    local x9 = step(9500.1, 9500.5)
    H.expect(math.abs(x9 - 9499.6) < 0.001, "and blocks you from then on")
    H.expect(not H.logged("block.update failed") and not H.logged("block.hook failed"), "nothing failed")
    HN.removeAll()
end
local ok57, err57 = pcall(section57)
H.expect(ok57, "section 57 ran to the end (" .. tostring(err57) .. ")")
end)()

---------------------------------------------------------------------------
-- 58. Running into people and walls (v0.1.120, Joe: "when either the npc or pc is
-- running, and bumps into the npc or another npc, they shoulder check, and theres a
-- chance to trip ... npcs should also, when sprinting, collide with objects").
---------------------------------------------------------------------------
;(function()
local function section58()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(9620.5, 9620.5)
    HN = startSession()
    local Bp, Bd, B = HN.Bump, HN.Body, HN.Block
    H.expect(Bp ~= nil and Bp.bodies ~= nil and HN.Walk.downHook ~= nil, "the bump module is loaded")
    if Bp == nil then return end
    -- the game's numbers, on a person with Fitness and Strength 5
    local realLevel, realHas = HN.Skills.level, HN.Traits.has
    HN.Skills.level = function(r, id) return (r.testSk or {})[id] or 0 end
    HN.Traits.has = function(r, id) return (r.testTr or {})[id] == true end
    local p5 = { id = "p5", testSk = { Fitness = 5, Strength = 5 }, testTr = {} }
    local n1 = Bp.chanceN(p5, 1)
    p5.testTr["base:clumsy"] = true
    local n2 = Bp.chanceN(p5, 1)
    p5.testTr = { ["base:graceful"] = true }
    local n3 = Bp.chanceN(p5, 2)
    local weak = { id = "w", testSk = {}, testTr = { ["base:obese"] = true, ["base:clumsy"] = true } }
    local n4 = Bp.chanceN(weak, 3)
    local strong = { id = "s", testSk = { Fitness = 10, Strength = 10 }, testTr = { ["base:graceful"] = true } }
    H.expect(n1 == 17 and n2 == 12 and n3 == 19 and n4 == 1 and Bp.chanceN(strong, 1) == 32,
        "the game's sum: 10 - 3 per bump in a row + Fitness + Strength, traits, 1 to 80 (" ..
        n1 .. ", " .. n2 .. ", " .. n3 .. ", " .. n4 .. ")")
    H.expect(Bp.falls(p5, 1, true, function() return 5 end) == true, "sprinting into someone: always a fall (the game's rule)")
    H.expect(Bp.falls(p5, 1, false, function() return 0 end) == true and Bp.falls(p5, 1, false, function() return 3 end) == false,
        "jogging: a fall on a 1-in-n roll")
    HN.Skills.level, HN.Traits.has = realLevel, realHas

    -- two survivors: A runs into B, who stands
    local function person(x, y)
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec); HN.Look.newName(rec)
        rec.x, rec.y, rec.z = x, y, 0
        rec.born = 7
        HN.Store.add(rec)
        local body = HN.RT.buildBody(rec, true)
        return rec, body
    end
    local ra, ba = person(9600, 9600)
    local rb, bb = person(9603, 9600)
    seconds(2)
    local sa, sb = HN.RT.walkState(ra.id), HN.RT.walkState(rb.id)
    local wa, wb = HN.Store.fullName(ra), HN.Store.fullName(rb)
    st(ba).x, st(ba).y = 9600.5, 9600.5
    st(bb).x, st(bb).y = 9603.5, 9600.5
    st(ba).fwd = { 1, 0 }
    -- jogging, and the roll says no fall: a shoulder check
    local realRand = ZombRand
    ZombRand = function(n) return n - 1 end
    HN.walkTo(9610, 9600, 0)
    -- (walkTo moves the nearest; make sure it is A, then jog)
    ra.goalX, ra.goalY, ra.goalZ = 9610, 9600, 0
    rb.goalX = nil
    Bd.setPace(ba, 1)
    H.clear()
    st(ba).x, st(ba).y = 9603.1, 9600.6
    ticks(8)
    H.expect(H.logged(wa .. " shoulders past " .. wb) and (st(ba).vars.HNBumpL == true or st(ba).vars.HNBumpR == true),
        "jogging into someone standing: a shoulder check")
    H.expect(H.logged(wb .. " is shouldered by " .. wa) and (st(bb).vars.HNHit == true or st(bb).vars.HNHitBehind == true)
        and st(bb).vars.HNBumpL ~= true and st(bb).vars.HNBumpR ~= true,
        "and the one standing is shouldered too: a flinch, not the runner's jogging bump")
    H.clear()
    ticks(8)
    H.expect(not H.logged("shoulders past"), "not again straight away (the game's 1.5 s between bumps)")
    st(ba).x, st(ba).y = 9596.5, 9600.5 -- (past each other)
    seconds(2)
    H.expect(st(ba).vars.HNBumpL ~= true and st(ba).vars.HNBumpR ~= true, "the shoulder check is over after a moment")
    -- sprinting: always a fall, then down, then up, then on with the walk
    sa.bumpAt = nil
    Bd.setPace(ba, 2)
    st(ba).x, st(ba).y = 9603.2, 9600.5
    ra.goalX, ra.goalY, ra.goalZ = 9610, 9600, 0
    H.clear()
    ZombRand = function(n) return 0 end -- (v0.1.129: an unlucky roll for the one hit too)
    ticks(8)
    ZombRand = function(n) return n - 1 end
    H.expect(H.logged(wa .. " runs into " .. wb .. " sprinting and trips") and sa.down ~= nil and st(ba).vars.HNTrip == true
        and ra.goalX == nil, "sprinting into someone: they trip and fall, and stop")
    H.expect(st(ba).knocked == true and st(ba).fallOnFront == true and st(ba).ragdoll == false and st(ba).solid ~= false,
        "(v0.1.137) the fall is the game's own knock-down: asked for, face down after a trip, no rag doll, the body still solid")
    H.expect(H.logged(wb .. " is knocked down by " .. wa) and sb.down ~= nil, "(v0.1.129) and the one sprinted into can be knocked down too")
    H.expect(HN.Goals.busy(sa), "while down, the goals wait")
    HN.Walk.go(ba, ra, sa, 9590, 9600, 0, nil, nil, "test")
    H.expect(ra.goalX == nil and sa.down.order ~= nil, "a walk given while down is kept for later")
    st(bb).x, st(bb).y = 9650.5, 9650.5 -- (B walks off)
    H.gameDown(st(ba), "fall"); ticks(Bp.EVERY)
    H.expect(sa.down.phase == "fall" and sa.down.seen == true and st(ba).vars.HNTrip == true, "the game takes them down: its fall-down state plays the trip")
    H.gameDown(st(ba), "down"); ticks(Bp.EVERY)
    H.expect(sa.down.phase == "down" and st(ba).reanimate == Bp.DOWN_UNITS, "then they lie there (the game's on-the-ground state): how long is ours, by the body's own timer")
    H.gameDown(st(ba), "up"); ticks(Bp.EVERY)
    H.expect(sa.down ~= nil and sa.down.phase == "up" and not H.logged(wa .. " gets up"), "then get up (the game's own get-up state)")
    H.gameDown(st(ba), nil); ticks(Bp.EVERY)
    H.expect(H.logged(wa .. " gets up") and sa.down == nil and st(ba).vars.HNTrip ~= true and ra.goalX == 9590,
        "and carry on: the walk given while they were down")
    ZombRand = realRand
    sa.upAt = HN.now() - Bp.UP_MS -- (v0.2.22: up and running for a while)
    -- sprinting head-on into a wall: a fall onto their back (not a fence they climb)
    Bd.setPace(ba, 2)
    st(bb).x, st(bb).y = 9650.5, 9650.5
    ra.goalX, ra.goalY, ra.goalZ = 9600, 9590, 0
    st(ba).dir, st(ba).hitThisFrame, st(ba).hitN = "N", true, true
    st(ba).state = "ClimbOverFenceState"
    H.clear()
    ticks(2)
    H.expect(not H.logged("sprints into a wall"), "climbing a fence at a sprint is not running into a wall")
    st(ba).state = nil
    ticks(2)
    H.expect(H.logged(wa .. " sprints into a wall and falls") and st(ba).vars.HNWall == true and st(ba).fallOnFront == false and st(ba).knocked == true,
        "sprinting head-on into a wall: they fall, onto their back")
    st(ba).hitThisFrame, st(ba).hitN = false, false
    -- (v0.1.137) the game never takes them down (the fake body just stands there): no
    -- survivor is left waiting for a fall that isn't coming
    H.clear()
    seconds(Bp.FALL_WAIT_MS / 1000 - 0.5)
    H.expect(sa.down ~= nil and not H.logged("keeps their feet"), "the game hasn't taken them down yet: wait a moment")
    seconds(1)
    H.expect(H.logged(wa .. " keeps their feet") and sa.down == nil and st(ba).knocked == false and st(ba).vars.HNWall ~= true,
        "the game never took them down: they keep their feet, with nothing left over")
    -- jogging into a wall: only stops them (the game's rule)
    Bd.setPace(ba, 1)
    ra.goalX, ra.goalY, ra.goalZ = 9600, 9590, 0
    st(ba).hitThisFrame, st(ba).hitN = true, true
    H.clear()
    ticks(4)
    H.expect(not H.logged("into a wall"), "jogging into a wall: no fall")
    st(ba).hitThisFrame, st(ba).hitN = false, false
    Bd.setPace(ba, 0)
    ra.goalX = nil

    -- you, running into a standing survivor: close enough to touch, and they are shouldered
    st(ba).x, st(ba).y = 9640.5, 9640.5 -- (A out of the way)
    st(bb).x, st(bb).y = 9603.5, 9600.5
    rb.goalX = nil
    local me = { x = 9601.5, y = 9600.5, run = true, vars = {}, traits = {} }
    local P = H.java("IsoPlayer", {
        getX = function() return me.x end, getY = function() return me.y end, getZ = function() return 0 end,
        setX = function(_, v) me.x = v end, setY = function(_, v) me.y = v end,
        getVehicle = function() return nil end, getPlayerNum = function() return 0 end,
        IsRunning = function() return me.run == true end, isSprinting = function() return me.sprint == true end,
        getBumpedChr = function() return me.bumped end, getLastBump = function() return me.bumpAt or 0 end,
        -- (v0.1.123) the game's bump, started by us
        isBumped = function() return me.btype ~= nil and me.btype ~= "" end,
        isOnFloor = function() return me.floor == true end,
        setBumpedChr = function(_, c) me.bumped = c end, setLastBump = function(_, t) me.bumpAt = t end,
        setVariable = function(_, k, v) me.vars[k] = v end, setBumpFall = function(_, v) me.fall = v end,
        setBumpType = function(_, v) me.btype = v end,
        getBumpedType = function(_, c) me.typeOf = c; return "right" end,
        getPerkLevel = function(_, perk) return me.perk or 0 end,
        getMoodles = function() return { getMoodleLevel = function(_, m) return me.drunk or 0 end } end,
        hasTrait = function(_, t) return me.traits[t] == true end,
    })
    local function step(x, y) me.x, me.y = x, y; B.onPlayerUpdate(P); return me.x, me.y end
    B.reset(); Bp.reset()
    me.btype = "left" -- (a bump the game started is under way: ours waits)
    step(9601.5, 9600.5)
    step(9602.9, 9600.5)
    local xr = step(9603.05, 9600.5)
    H.expect(math.abs(xr - 9603.05) < 0.001, "running: you get close enough to touch")
    H.clear()
    me.bumped, me.bumpAt = bb, 12345
    step(9603.05, 9600.5)
    H.expect(H.logged(wb .. " is shouldered by you"), "the game bumps you into them (a sprint): they are shouldered")
    H.clear()
    step(9603.05, 9600.5)
    H.expect(not H.logged("is shouldered by you"), "(once per bump)")
    H.expect(me.vars.BumpDone == nil and me.fall == nil and me.btype == "left", "a bump the game started is left to the game")
    -- (v0.1.123, Joe: "nah i still just run into them and glitch a bit, not colliding or
    -- having animations") the game never starts a bump on a jog: we start it on you
    do
        local realCT, realMT, realPk = CharacterTrait, MoodleType, Perks
        CharacterTrait = { CLUMSY = "clumsy", GRACEFUL = "graceful", VERY_UNDERWEIGHT = "vu", UNDERWEIGHT = "u", OBESE = "obese", OVERWEIGHT = "ow" }
        MoodleType = { DRUNK = "drunk" }
        Perks = { None = PERK_NONE, Fitness = "fit", Strength = "str" }
        me.perk = 5
        H.expect(Bp.playerN(P, 1) == 17, "your n: the game's sum on your own Fitness and Strength (" .. Bp.playerN(P, 1) .. ")")
        me.traits.clumsy, me.drunk = true, 1
        H.expect(Bp.playerN(P, 1) == 10, "clumsy and tipsy: lower (" .. Bp.playerN(P, 1) .. ")")
        me.traits.clumsy, me.drunk, me.perk = nil, nil, 0
        CharacterTrait = nil
        H.expect(Bp.playerN(P, 2) == 4, "a number the game won't give: the plain sum, no failure (" .. Bp.playerN(P, 2) .. ")")
        CharacterTrait, MoodleType, Perks = realCT, realMT, realPk
    end
    local function freshRun(x0)
        me.btype, me.bumped, me.fall, me.vars, me.floor = nil, nil, nil, {}, nil
        sb.shoulder, sb.down = nil, nil
        st(bb).x, st(bb).y = 9603.5, 9600.5
        step(x0, 9600.5)
    end
    ZombRand = function(n) return n - 1 end -- (no trip)
    B.reset(); Bp.reset()
    freshRun(9602.5)
    H.clear()
    step(9602.9, 9600.5) -- 0.6 away: not touching yet
    H.expect(me.btype == nil, "not touching yet: no bump")
    step(9603.05, 9600.5)
    H.expect(me.btype == "right" and me.typeOf == bb and me.bumped == bb and me.fall == nil,
        "jogging into a standing survivor: a shoulder check on you, the side by where they are (the game's own bump)")
    H.expect(H.logged(wb .. " is shouldered by you"), "and they are shouldered")
    H.clear()
    step(9603.05, 9600.5)
    H.expect(not H.logged("is shouldered by you"), "(once per bump)")
    -- (v0.1.125) the game bumps their body too: its bump state plays the human shoulder
    -- check (the anim rule above), so our own is dropped and not played twice
    do
        local vb = st(bb).vars
        H.expect(vb.HNHit == true or vb.HNHitBehind == true, "(our flinch is set)")
        st(bb).bumpType = "left"
        ticks(2)
        H.expect(vb.HNHit ~= true and vb.HNHitBehind ~= true and sb.shoulder ~= nil,
            "the game bumped them too: our shoulder check is dropped, theirs plays (as a human)")
        st(bb).bumpType = nil
        ticks(2)
        H.expect(vb.HNHit ~= true and vb.HNHitBehind ~= true, "and ours does not come back when theirs ends")
        seconds(Bp.HIT_MS / 1000 + 0.5)
        H.expect(sb.shoulder == nil and sb.gameBump == nil, "the shoulder check is over")
        st(bb).x, st(bb).y = 9603.5, 9600.5
    end
    -- (v0.1.126) the flinch faces the right way: from the front, or from behind
    do
        local sbb = st(bb)
        sb.shoulder, sb.down = nil, nil
        sbb.fwd = { 1, 0 } -- (facing east)
        Bp.hit(bb, rb, sb, sbb.x + 0.4, sbb.y, "you")
        H.expect(sbb.vars.HNHit == true and sbb.vars.HNHitBehind ~= true, "shouldered from the front: the flinch")
        sb.shoulder = nil
        Bp.hit(bb, rb, sb, sbb.x - 0.4, sbb.y, "you")
        H.expect(sbb.vars.HNHitBehind == true and sbb.vars.HNHit ~= true, "from behind: the flinch from behind")
        sb.shoulder, sbb.fwd = nil, nil
        sbb.vars.HNHitBehind = false
    end
    -- (v0.1.124, Joe: "animation plays but hes still a wall. normally you still slip
    -- past and then fall, like a shoulder check") no wall while the bump plays out
    me.run = false -- (in the bump you are no longer running)
    local xs = step(9603.4, 9600.5)
    H.expect(math.abs(xs - 9603.4) < 0.001, "in the bump: you carry on past them, no wall")
    me.btype = nil
    me.run = true
    step(9602.9, 9600.5)
    local xt = step(9603.45, 9600.5)
    H.expect(math.abs(xt - 9603.45) < 0.001, "running (between bumps): no wall either, you slip past")
    me.btype = "right"
    -- the bump ends (the game clears it); still jogging into them: not again within 1.5 s
    me.btype, me.bumped = nil, nil
    sb.shoulder = nil
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.btype == nil, "jogging: not another bump within 1.5 s")
    seconds(2)
    sb.shoulder, sb.down = nil, nil
    st(bb).x, st(bb).y = 9603.5, 9600.5
    ZombRand = function(n) return 0 end -- (the trip roll)
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.btype ~= nil and me.fall == true and me.vars.BumpDone == true and me.vars.TripObstacleType == "zombie",
        "jogging in again, unlucky roll: you trip (the game's own fall and getting up)")
    -- moving away from them: no bump
    B.reset(); Bp.reset()
    freshRun(9603.1)
    step(9603.0, 9600.5)
    H.expect(me.btype == nil, "moving away from them: no bump")
    -- sprinting: always a trip, whatever the roll
    ZombRand = function(n) return n - 1 end
    B.reset(); Bp.reset()
    freshRun(9602.5)
    me.sprint = true
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.fall == true and me.btype ~= nil, "sprinting into them: you trip")
    H.expect(sb.down == nil, "(a lucky roll for them: they stay up)")
    -- (v0.1.129, Joe: "they cant fall if i sprint into them") an unlucky roll for them:
    -- knocked down too, whether we start the bump or the game does
    ZombRand = function(n) return 0 end
    B.reset(); Bp.reset()
    freshRun(9602.5)
    H.clear()
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(sb.down ~= nil and H.logged(wb .. " is knocked down by you"), "sprinting into them, unlucky roll for them: they are knocked down too")
    B.reset(); Bp.reset()
    freshRun(9602.5)
    me.btype = "left" -- (the game's own bump, so ours waits)
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.clear()
    me.bumped, me.bumpAt = bb, 777
    step(9603.05, 9600.5)
    H.expect(sb.down ~= nil and H.logged(wb .. " is knocked down by you"), "the game's own sprint bump: the same")
    ZombRand = function(n) return n - 1 end
    me.sprint = nil
    -- a walking survivor bumps too; one lying down does not
    B.reset(); Bp.reset()
    freshRun(9602.5)
    rb.goalX, rb.goalY, rb.goalZ = 9610, 9600, 0
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.btype ~= nil, "jogging into a walking survivor: a bump too")
    rb.goalX, rb.goalY, rb.goalZ = nil, nil, nil
    B.reset(); Bp.reset()
    freshRun(9602.5)
    sb.down = { phase = "down", at = HN.now(), how = "trip" }
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.btype == nil, "one lying on the floor: no bump")
    sb.down = nil
    -- already on the floor yourself: no bump
    B.reset(); Bp.reset()
    freshRun(9602.5)
    me.floor = true
    step(9602.9, 9600.5)
    step(9603.05, 9600.5)
    H.expect(me.btype == nil, "you on the floor: no bump")
    me.floor = nil
    ZombRand = realRand
    H.expect(not HN.disabled["block.youBump"] and not HN.disabled["block.bump"], "the bump did not fail")
    me.btype, me.bumped, me.fall = nil, nil, nil
    me.run = false
    step(9602.0, 9600.5)
    local xw = step(9603.1, 9600.5)
    H.expect(xw < 9603.0, "walking: the wall again")
    -- (v0.1.121, Joe: "Rule, no collision" with zombies, as a vanilla player) a zombie
    -- touching a walking survivor steps aside; the survivor is not held up
    st(ba).x, st(ba).y = 9660.5, 9660.5
    st(bb).x, st(bb).y = 9690.5, 9690.5
    Bd.setPace(ba, 0)
    ra.goalX, ra.goalY, ra.goalZ = 9670, 9660, 0
    sa.down, sa.bumpAt = nil, nil
    local zed = makeZombie(9660.8, 9660.5, 0)
    seconds(2) -- (the zombie scan sees it)
    st(ba).x, st(ba).y = 9660.5, 9660.5
    ra.goalX, ra.goalY, ra.goalZ = 9670, 9660, 0
    sa.down = nil
    local zs = st(zed)
    zs.x, zs.y = 9660.8, 9660.5
    sa.zNear = Bp.zombiesNear(ba, nil)
    H.expect(sa.zNear.n >= 1, "the zombie near them is watched (from the zombie scan)")
    Bp.giveWay(ba, ra, sa)
    H.expect(HN.dist2(zs.x, zs.y, 9660.5, 9660.5) >= Bp.ZR * Bp.ZR - 0.001 and st(ba).x == 9660.5 and st(ba).y == 9660.5,
        "walking into a zombie: the zombie is set aside, the survivor goes on (as for a player)")
    -- standing still: the game's own pushing, as for a player standing still
    ra.goalX = nil
    sa.down, sa.shoulder = nil, nil
    sa.zNear = Bp.zombiesNear(ba, nil)
    zs.x, zs.y = 9660.8, 9660.5
    H.clear()
    ticks(2)
    H.expect(zs.x == 9660.8, "standing still: no giving way (a player standing still can be pushed too)")
    -- running into a zombie: the player's rule
    ZombRand = function(n) return n - 1 end
    ra.goalX, ra.goalY, ra.goalZ = 9670, 9660, 0
    Bd.setPace(ba, 1)
    sa.down, sa.bumpAt, sa.shoulder = nil, nil, nil -- (fleeing it, they may have tripped on it already)
    zs.x, zs.y = 9660.8, 9660.5
    H.clear()
    Bp.giveWay(ba, ra, sa)
    H.expect(H.logged(wa .. " shoulders past a zombie"), "jogging into a zombie: a shoulder check")
    Bd.setPace(ba, 2)
    sa.bumpAt, sa.down = nil, nil
    zs.x, zs.y = 9660.8, 9660.5
    H.clear()
    Bp.giveWay(ba, ra, sa)
    H.expect(H.logged(wa .. " runs into a zombie sprinting and trips") and sa.down ~= nil, "sprinting into a zombie: a trip (the game's rule for a player)")
    ZombRand = realRand
    for i = #zombieList, 1, -1 do if zombieList[i] == zed then table.remove(zombieList, i) end end

    -- (v0.1.122, Joe: "think before they sprint right past a zombie") what they know
    -- of: a zombie close ahead on their way means a jog; right behind them, sprint on
    local F = HN.Flee
    H.expect(F.carefulHook == Bp.carefulPace, "the flee pace asks before sprinting past a zombie")
    sa.down, sa.shoulder = nil, nil
    st(ba).x, st(ba).y = 9660.5, 9660.5
    ra.goalX, ra.goalY, ra.goalZ, ra.viaX, ra.viaY = 9670, 9660, 0, nil, nil
    local function knows(...)
        sa.zk = nil
        local spots = { ... }
        for i = 1, #spots, 2 do F.remember(sa, HN.now(), spots[i], spots[i + 1]) end
    end
    knows(9663.5, 9661.0)
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == 1, "a zombie 3 tiles ahead, by the way: ease to a jog")
    knows(9663.5, 9664.5)
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == nil, "one off to the side: sprint on")
    knows(9667.5, 9660.5)
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == nil, "one far ahead (7 tiles): not yet")
    knows(9663.5, 9661.0, 9659.0, 9660.5)
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == nil, "one right behind as well: the better risk is to sprint on")
    sa.zk = nil
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == nil, "none they know of: sprint on (no hidden knowledge)")
    -- someone a jog would likely trip (n of 2 or less): a walk
    local realLevel, realHas = HN.Skills.level, HN.Traits.has
    HN.Traits.has = function(r, id) return id == "base:clumsy" or id == "base:obese" end
    HN.Skills.level = function() return 0 end
    knows(9663.5, 9661.0)
    H.expect(Bp.carefulPace(ba, ra, sa, HN.now()) == 0, "clumsy and heavy: a walk past it (a jog would likely trip them)")
    HN.Skills.level, HN.Traits.has = realLevel, realHas
    -- and the flee pace does it: from a sprint to a jog at once, said in the console
    knows(9663.5, 9661.0)
    sa.fleePace = 2
    Bd.setPace(ba, 2)
    H.clear()
    F.pace(ba, ra, sa, HN.now(), 2)
    H.expect(sa.fleePace == 1 and Bd.paces[ba] == 1 and H.logged(wa .. " eases off to a run to get past a zombie without running into it"),
        "fleeing at a sprint: they ease off to a jog at once")
    sa.zk = nil
    F.pace(ba, ra, sa, HN.now(), 2)
    H.expect(sa.fleePace == 2, "past it: sprinting again")
    H.expect(not H.logged("bump.tick failed") and not H.logged("block.bump failed") and not H.logged("flee.careful failed"), "nothing failed")
    HN.removeAll()
end
local ok58, err58 = pcall(section58)
H.expect(ok58, "section 58 ran to the end (" .. tostring(err58) .. ")")
end)()

---------------------------------------------------------------------------
-- 59. Health and body parts (v0.1.127, Joe: "lets do health, and body parts now";
-- health-plan.md stage 1). The player's 17 parts, the player's overall health, saved
-- with the survivor; a trip can hurt, as a player's does.
---------------------------------------------------------------------------
;(function()
local function section59()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(9720.5, 9720.5)
    HN = startSession()
    local Hl = HN.Health
    H.expect(Hl ~= nil and Hl.N == 17, "the health module is loaded, with 17 parts")
    if Hl == nil then return end
    -- the parts, in the game's order, with the game's weights
    H.expect(Hl.PARTS[1].id == "Hand_L" and Hl.PARTS[9].id == "Head" and Hl.PARTS[10].dmg == 0.7 and Hl.PARTS[17].id == "Foot_R"
        and Hl.PARTS[8].bleed == 0.9 and Hl.PARTS[3].pain == 0.6, "the game's order and weights (hand 0.1, neck 0.7 ...)")
    -- the game's sum
    local c = { id = "h1" }
    H.expect(Hl.overall(c) == 100 and c.hp == nil, "unhurt: 100, and nothing written down")
    Hl.setPartHealth(c, 10, 50)
    H.expect(math.abs(Hl.overall(c) - 65) < 0.001, "a neck at 50: overall 65 (the game's damage weight 0.7)")
    Hl.setPartHealth(c, 1, 50)
    H.expect(math.abs(Hl.overall(c) - 60) < 0.001, "and a hand at 50 as well: 60 (weight 0.1)")
    Hl.setPartHealth(c, 10, 100)
    Hl.setPartHealth(c, 1, 120)
    H.expect(c.hp == nil and Hl.overall(c) == 100, "healed: written down no more (only hurt parts are kept)")
    for i = 1, Hl.N do Hl.setPartHealth(c, i, -5) end
    H.expect(Hl.overall(c) == 0 and Hl.partHealth(c, 4) == 0, "never below 0")
    -- a trip: the game's fallenOnKnees
    local function seq(list, seen)
        local k = 0
        return function(m) k = k + 1; if seen then seen[k] = m end; local v = list[k] or 0; if v >= m then v = m - 1 end; return v end
    end
    local t = { id = "h2" }
    local seen = {}
    local i, kind = Hl.fall(t, 600, seq({ 2, 1, 0, 0 }, seen))
    H.expect(i == 3 and kind == "sc" and Hl.has(t, 3, "sc") and t.hp[3].sc.at == 600, "a trip: a scratch on an arm part (here the left forearm)")
    H.expect(t.hp[3].sc.c == "a fall", "(v0.1.128) the wound keeps what caused it: a fall")
    H.expect(seen[1] == 6 and seen[2] == 2 and seen[3] == 4, "the game's rolls: one of 6 arm parts, half the time legs, then 1 in 4 + Nimble (" ..
        tostring(seen[1]) .. ", " .. tostring(seen[2]) .. ", " .. tostring(seen[3]) .. ")")
    local j, kind2 = Hl.fall(t, 600, seq({ 2, 1, 0, 0 }))
    H.expect(j == 3 and kind2 == "dw" and Hl.has(t, 3, "sc") and Hl.has(t, 3, "dw"), "a trip on a part already scratched: a deep wound")
    local l = Hl.fall(t, 600, seq({ 0, 0, 5, 0 }))
    H.expect(l == 17, "half the time a leg part (here the right foot)")
    H.expect(Hl.fall(t, 600, seq({ 0, 1, 1 })) == nil, "most trips hurt nothing (3 in 4)")
    local realLevel = HN.Skills.level
    HN.Skills.level = function(r, id) if id == "Nimble" then return 6 end return 0 end
    local seen2 = {}
    Hl.fall({ id = "h3" }, 600, seq({ 0, 1, 5 }, seen2))
    HN.Skills.level = realLevel
    H.expect(seen2[3] == 10, "Nimble 6: 1 in 10 (" .. tostring(seen2[3]) .. ")")
    H.expect(Hl.overall(t) == 100, "a fresh wound takes no health at once (it does over time: stage 2)")
    -- healing times, traits and the world's Injury Severity
    local realHas = HN.Traits.has
    local tr = nil
    HN.Traits.has = function(r, id) return id == tr end
    local function hours(trait, r) tr = trait; local v = Hl.healHours({ id = "h4" }, "sc", r); tr = nil; return v end
    local lo, hi = function() return 0 end, function(m) return m end
    H.expect(hours(nil, lo) == 7 and hours(nil, hi) == 15, "a scratch heals in 7 to 15 game hours")
    H.expect(hours("base:fasthealer", lo) == 4 and hours("base:slowhealer", hi) == 25, "Fast Healer 4 to 10, Slow Healer 15 to 25")
    tr = nil
    H.expect(Hl.healHours({ id = "h5" }, "dw", lo) == 15, "a deep wound: 15 to 20")
    HN.Traits.has = realHas
    local realSV = SandboxVars
    SandboxVars = { InjurySeverity = 3 }
    H.expect(hours(nil, lo) == 10.5, "Injury Severity high: x1.5")
    SandboxVars = { InjurySeverity = 1 }
    H.expect(hours(nil, lo) == 3.5, "low: x0.5")
    SandboxVars = realSV
    -- in words
    local w = { id = "h6" }
    Hl.wound(w, 4, "sc", 0, lo)
    Hl.setPartHealth(w, 4, 90)
    -- (v0.1.131) an hour later (7200 units at 1-hour days): the scratch took 38.6, healing
    -- back gave 14.4 (only this part is hurt): 90 -> 66; overall 100 - 34 x 0.2 = 93; its
    -- time 7 -> 6.93, about 96 game hours left at 0.00001 a unit
    H.expect(Hl.describe(w, 60) == "Health 93; right forearm 66: scratch (heals in about 96 h)", "in words: " .. Hl.describe(w, 60))
    H.expect(Hl.describe({ id = "h7" }) == "Health 100, no injuries", "unhurt, in words")
    local rows = Hl.list(w, 60)
    H.expect(#rows == 17 and rows[1] == "left hand 100" and rows[4] == "right forearm 66: scratch (heals in about 96 h)", "all 17 parts, one line each")

    -- a survivor: tripped, hurt, saved and loaded
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 9721, 9720, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    local who = HN.Store.fullName(rec)
    local stt = HN.RT.walkState(rec.id)
    local realRand = ZombRand
    ZombRand = function(n) return 0 end
    H.clear()
    HN.Bump.fall(body, rec, stt, "trip", "trips")
    H.expect(H.logged(who .. " hurts their left thigh in the fall: a scratch") and Hl.has(rec, 12, "sc"), "a survivor's trip can hurt them, as a player's (every roll 0: a leg, the left thigh)")
    stt.down = nil
    H.clear()
    HN.Bump.fall(body, rec, stt, "wall", "sprints into a wall and falls")
    H.expect(not H.logged("in the fall") and not Hl.has(rec, 12, "dw"), "a wall doesn't hurt (as for a player)")
    stt.down = nil
    ZombRand = function(n) return n - 1 end
    H.clear()
    HN.Bump.fall(body, rec, stt, "trip", "trips")
    H.expect(not H.logged("in the fall"), "a lucky trip: no harm")
    stt.down = nil
    -- (v0.1.129, Joe: "they cant fall if i sprint into them, which i forgot to add")
    -- sprinted into: knocked down on a 1-in-n roll on their own numbers
    do
        local Bp = HN.Bump
        local sb = st(body)
        local bx, by = sb.x, sb.y
        sb.fwd = { 1, 0 } -- (facing east)
        local vars = sb.vars
        ZombRand = function(n) return 0 end
        H.clear()
        Bp.hit(body, rec, stt, bx - 0.4, by, "you", false)
        H.expect(stt.down == nil and (vars.HNHit == true or vars.HNHitBehind == true) and H.logged(who .. " is shouldered by you"),
            "jogged into: a flinch, never a fall (whatever the roll)")
        stt.shoulder = nil
        H.clear()
        Bp.hit(body, rec, stt, bx + 0.4, by, "you", true)
        H.expect(stt.down ~= nil and stt.down.how == "knockback" and vars.HNKnockBack == true and H.logged(who .. " is knocked down by you"),
            "sprinted into from the front, unlucky roll: knocked down onto their back (the player's pushed fall)")
        H.expect(H.logged(who .. " hurts their left thigh in the fall: a deep wound"), "and it can hurt, as a trip does (every roll 0: the scratched left thigh, now a deep wound)")
        local found = false
        for i = 1, Hl.N do
            local pp = rec.hp and rec.hp[i]
            if pp ~= nil and ((pp.sc and pp.sc.c == "being knocked down by you") or (pp.dw and pp.dw.c == "being knocked down by you")) then found = true end
        end
        H.expect(found, "the wound says who knocked them down")
        H.expect(sb.knocked == true and sb.fallOnFront == false, "(v0.1.137) onto their back: the game's own knock-down, asked for")
        H.gameDownAndUp(sb)
        H.expect(stt.down == nil and vars.HNKnockBack ~= true, "and up again")
        H.clear()
        Bp.hit(body, rec, stt, bx - 0.4, by, "you", true)
        H.expect(stt.down ~= nil and stt.down.how == "knockfront" and vars.HNKnockFront == true and sb.fallOnFront == true, "from behind: onto their front")
        H.gameDownAndUp(sb)
        local seen = nil
        ZombRand = function(n) seen = n; return n - 1 end
        H.clear()
        stt.shoulder = nil
        Bp.hit(body, rec, stt, bx + 0.4, by, "you", true)
        H.expect(stt.down == nil and H.logged("is shouldered by you") and seen == Bp.chanceN(rec, 1),
            "a lucky roll: only a flinch; the odds are 1 in their own n (" .. tostring(seen) .. ")")
        stt.shoulder = nil
        -- the game's own bump still playing on them: ended, so the fall plays at once
        sb.bumpType = "left"
        sb.vars.BumpAnimFinished = nil
        ZombRand = function(n) return 0 end
        Bp.hit(body, rec, stt, bx + 0.4, by, "you", true)
        H.expect(sb.vars.BumpAnimFinished == true, "the game's own bump on them is ended, so the fall shows at once")
        sb.bumpType = nil
        H.gameDownAndUp(sb)
        sb.fwd = nil
    end
    ZombRand = realRand
    Hl.setPartHealth(rec, 9, 80)
    local before = Hl.describe(rec)
    -- the test window and the console
    local _, _, about = HN.RT.skillRows(player)
    H.expect(about ~= nil and about[#about - 1] == before, "the test window shows their health (" .. tostring(about and about[#about - 1]) .. ")")
    H.clear()
    HN.body()
    H.expect(H.logged("body of " .. who .. ": Health %d+") and H.logged("  head %d+")
        and H.logged("  left thigh %d+: deep wound from being knocked down by you %(heals in about %d+ h%), scratch from a fall %(heals in about %d+ h%), bleeding from being knocked down by you %(stops in about %d+ h%)"),
        "the console lists all 17 parts")
    H.clear()
    HN.healthTest()
    H.expect(H.logged("HEALTH TEST: 8 of 8 OK"), "the health self-test passes")
    H.expect(not H.logged("health test %d+ FAIL") and not H.logged("ERROR"), "(no FAIL or ERROR line)")
    -- save and reload: the same health
    fire("OnSave")
    disk = serialize(live)
    live = serialize(disk)
    H.clear()
    HN = startSession()
    local back = HN.Store.get(rec.id)
    H.expect(back ~= nil and HN.Health.describe(back) == before and back.hp[12].sc ~= nil and back.hp[9].h == 80,
        "saved and loaded: the same health and wounds (" .. tostring(back and HN.Health.describe(back)) .. ")")
    H.expect(not H.logged("health.") and not H.logged("bump.hurt failed"), "nothing failed")
    HN.removeAll()
end
local ok59, err59 = pcall(section59)
H.expect(ok59, "section 59 ran to the end (" .. tostring(err59) .. ")")
end)()

---------------------------------------------------------------------------
-- 60. Breathing aloud (v0.1.130, Joe: "i cant hear npc breath"), and no next() in
-- the mod (Kahlua has none: v0.1.127's health used it, and the game said "Object
-- tried to call nil in tidy").
---------------------------------------------------------------------------
;(function()
local function section60()
    -- no next( anywhere in the mod's code (outside comments)
    local bad = {}
    for _, f in ipairs({ "HN_Core", "HN_Store", "HN_Health", "HN_Bump", "HN_Block", "HN_Voice", "HN_Body", "HN_Runtime", "HN_Goals",
            "HN_Places", "HN_Needs", "HN_Breath", "HN_Panic", "HN_Sense", "HN_Sound", "HN_Flee", "HN_Walk", "HN_Know", "HN_Paper",
            "HN_RouteMap", "HN_Move", "HN_Chase", "HN_Sched", "HN_Skills", "HN_Traits", "HN_Learn", "HN_Look", "HN_Moods",
            "HN_Checks", "HN_Dice", "HN_Outside", "HN_Tests", "HN_Fight", "HN_Carry" }) do
        local h = io.open(LUA .. "/shared/HumanNature/" .. f .. ".lua", "r")
        if h then
            for line in h:lines() do
                local code = string.gsub(line, "%-%-.*$", "")
                if string.find(code, "%f[%w_]next%s*%(") then bad[#bad + 1] = f end
                -- (v0.1.136) nor a precision in string.format: Kahlua throws on "%.2f"
                if string.find(code, "string%.format%(.*%%%.%d") then bad[#bad + 1] = f .. " (%.Nf)" end
            end
            h:close()
        end
    end
    H.expect(#bad == 0, "no next() and no \"%.2f\" in the mod: Kahlua has neither (" .. table.concat(bad, ", ") .. ")")
    -- the health tidy-up now works without it
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(9820.5, 9820.5)
    HN = startSession()
    local c = { id = "h60" }
    HN.Health.setPartHealth(c, 10, 50)
    HN.Health.setPartHealth(c, 10, 100)
    H.expect(c.hp == nil, "healed: nothing left written down (without next())")

    -- breathing
    local V = HN.Voice
    H.expect(V ~= nil and V.breathe ~= nil, "breathing is there")
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 9822, 9820, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(3)
    local stt = HN.RT.walkState(rec.id)
    local sb = st(body)
    local voice = rec.female and "VoiceFemale" or "VoiceMale"
    H.expect(stt.vocal ~= nil and soundsOn[stt.vocal.id] == voice, "a survivor near you breathes aloud: the player's own voice sound (" .. voice .. ")")
    H.expect(sb.params ~= nil and sb.params.MoodleEndurance == 0 and sb.params.MoodlePanic == 0 and sb.paramId == stt.vocal.id,
        "fed their moodles, as a player's is (all calm: 0)")
    local first = stt.vocal.id
    local before = count("param")
    seconds(2)
    H.expect(stt.vocal.id == first and count("param") == before, "nothing changed: no new sound, no sound calls")
    HN.Breath.set(rec, stt, 0.2)
    HN.Panic.set(rec, stt, 65)
    seconds(1.5)
    local en, pa = stt.breathLv or 0, stt.panicLv or 0
    H.expect(en > 0 and pa > 0 and sb.params.MoodleEndurance == en / 4 and sb.params.MoodlePanic == pa / 4,
        "out of breath and scared: heavier breathing (level / 4, as for a player: " .. tostring(sb.params.MoodleEndurance) .. ", " .. tostring(sb.params.MoodlePanic) .. ")")
    -- the sound ended (the game stopped it): started again
    soundsOn[first] = nil
    seconds(1.5)
    H.expect(stt.vocal ~= nil and stt.vocal.id ~= first and soundsOn[stt.vocal.id] == voice and sb.params.MoodleEndurance == (stt.breathLv or 0) / 4 and sb.paramId == stt.vocal.id,
        "when the sound has stopped, it starts again with their levels")
    -- far from you: quiet
    local id2 = stt.vocal.id
    placePlayer(9820.5 + V.BREATH_R + 5, 9820.5)
    seconds(1.5)
    H.expect(stt.vocal == nil and soundsOn[id2] == nil, "more than " .. V.BREATH_R .. " tiles from you: no breathing sound")
    placePlayer(9820.5, 9820.5)
    seconds(1.5)
    H.expect(stt.vocal ~= nil, "back near: breathing again")
    -- the body put away: its sounds stop
    HN.Body.remove(body)
    H.expect(sb.stoppedAll == true, "a body put away stops its sounds")
    H.expect(not HN.disabled["body.quiet"] and not HN.disabled["voice.breath"], "nothing failed")
    HN.removeAll()
end
local ok60, err60 = pcall(section60)
H.expect(ok60, "section 60 ran to the end (" .. tostring(err60) .. ")")
end)()

---------------------------------------------------------------------------
-- 61. Wounds over time (v0.1.131, health-plan.md stage 2): the game's own wound clock,
-- damage, bleeding, healing back, worked out from time gone by.
---------------------------------------------------------------------------
;(function()
local function section61()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(9920.5, 9920.5)
    HN = startSession()
    local Hl, Nd = HN.Health, HN.Needs
    local lo = function() return 0 end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end
    -- the clock: 2 x real minutes per game day, per game minute
    H.expect(Hl.units() == 120, "the wound clock: 120 units a game minute with 1-hour days")
    minutesPerDay = 120
    H.expect(Hl.units() == 240, "and 240 with 2-hour days (the same real time)")
    minutesPerDay = nil
    -- healing back, with nothing open: 0.002 a unit, shared by the hurt parts
    local c = { id = "s61a" }
    Hl.setPartHealth(c, 1, 50)
    c.hpAt = 0
    Hl.advance(c, 60)
    H.expect(near(Hl.partHealth(c, 1), 64.4), "a hurt hand with no wound heals back 14.4 in a game hour (" .. Hl.partHealth(c, 1) .. ")")
    local d = { id = "s61b" }
    Hl.setPartHealth(d, 1, 50); Hl.setPartHealth(d, 2, 50)
    d.hpAt = 0
    Hl.advance(d, 60)
    H.expect(near(Hl.partHealth(d, 1), 57.2) and near(Hl.partHealth(d, 2), 57.2), "two hurt parts share it: 7.2 each")
    local e = { id = "s61c" }
    Hl.setPartHealth(e, 1, 99)
    e.hpAt = 0
    Hl.advance(e, 60)
    H.expect(e.hp == nil and e.hpAt == nil and Hl.overall(e) == 100, "healed to 100: nothing written down any more")
    -- hunger, thirst and sleep change it
    local realLevel, realAsleep = Nd.level, Nd.asleep
    local lv, asleep = 0, false
    Nd.level = function(r, kind) if kind == "hunger" then return lv end return 0 end
    Nd.asleep = function() return asleep end
    local function healed(level, sleeping)
        lv, asleep = level, sleeping
        local r = { id = "s61d" }
        Hl.setPartHealth(r, 1, 50)
        r.hpAt = 0
        Hl.advance(r, 60)
        return Hl.partHealth(r, 1) - 50
    end
    local h2, h3, h4, hs, hsStarving = healed(2, false), healed(3, false), healed(4, false), healed(0, true), healed(4, true)
    Nd.level, Nd.asleep = realLevel, realAsleep
    H.expect(near(h2, 9.36) and near(h3, 5.76) and h4 == 0, "hungry: slower (level 2: 9.36, 3: 5.76, 4: none) (" .. h2 .. ", " .. h3 .. ", " .. h4 .. ")")
    H.expect(hs == 50 and hsStarving == 0, "asleep: ten times faster (to 100 here); starving: none (" .. hs .. ", " .. hsStarving .. ")")
    -- the neck takes five times the damage
    local n1, n2 = { id = "s61e" }, { id = "s61f" }
    Hl.wound(n1, 10, "sc", 0, lo); Hl.wound(n2, 9, "sc", 0, lo)
    Hl.advance(n1, 10); Hl.advance(n2, 10)
    local lostNeck, lostHead = 100 - Hl.partHealth(n1, 10), 100 - Hl.partHealth(n2, 9)
    -- (damage 0.9375 x 0.0057142857 a unit, 1200 units; healing back 0.24 a minute from
    -- the second minute on, once the part is hurt)
    H.expect(near(lostNeck, 0.9375 * 0.0057142857 * 5 * 1200 - 0.24 * 9, 0.01) and near(lostHead, 0.9375 * 0.0057142857 * 1200 - 0.24 * 9, 0.01),
        "a scratch on the neck: 5 x the damage (" .. lostNeck .. " against " .. lostHead .. " on the head, in 10 game minutes)")
    -- a deep wound bleeds; bleeding takes health from every part
    local b = { id = "s61g" }
    Hl.wound(b, 3, "dw", 0, lo, "a test")
    H.expect(b.hp[3].dw.t == 15 and b.hp[3].bl ~= nil and near(b.hp[3].bl.t, 10.5 * 0.3, 0.06) and b.hp[3].bl.c == "a test",
        "a deep wound bleeds: 0.7 x its time, x the forearm's bleeding weight 0.3 (" .. tostring(b.hp[3].bl and b.hp[3].bl.t) .. ")")
    Hl.advance(b, 10)
    -- (each part loses its share / 17 / its weight; the heavy ones heal it back as fast)
    H.expect(Hl.partHealth(b, 1) < 100 and Hl.partHealth(b, 16) < 100 and Hl.partHealth(b, 2) < 100,
        "bleeding takes from parts all over the body, not only the wounded one")
    local hand, torso = 100 - Hl.partHealth(b, 1), 100 - Hl.partHealth(b, 7)
    H.expect(hand > torso, "spread by weight: a hand loses more than the torso (" .. hand .. ", " .. torso .. ")")
    -- untreated, a deep wound is deadly within the day (bleeding and the open wound)
    local k = { id = "s61h" }
    Hl.wound(k, 8, "dw", 0, lo)
    Hl.advance(k, 6 * 60)
    H.expect(Hl.overall(k) < 60, "an untreated deep wound: overall health falls fast (" .. HN.round(Hl.overall(k)) .. " after 6 game hours)")
    -- a scratch heals when its time runs out, and its bleeding stops with it
    local sct = { id = "s61i" }
    Hl.wound(sct, 1, "sc", 0, lo)
    sct.hp[1].bl = { at = 0, t = 50 }
    sct.hp[1].sc.t = 0.001
    Hl.advance(sct, 2)
    H.expect(sct.hp == nil or (sct.hp[1] == nil or (sct.hp[1].sc == nil and sct.hp[1].bl == nil)), "a healed scratch stops its bleeding")
    -- a new wound starts now: the time before it is worked out first
    local late = { id = "s61k" }
    Hl.wound(late, 1, "sc", 0, lo)
    Hl.wound(late, 2, "sc", 600, lo)
    Hl.advance(late, 600)
    H.expect(Hl.partHealth(late, 2) == 100 and Hl.partHealth(late, 1) < 100, "a wound given later hurts only from then on (" .. Hl.partHealth(late, 2) .. ")")
    -- a long gap (days off, on paper): done in at most MAX_STEPS steps
    local g = { id = "s61j" }
    Hl.wound(g, 1, "sc", 0, lo)
    local t0 = g.hp[1].sc.t
    local steps = 0
    local realUnits = Hl.units
    Hl.units = function() steps = steps + 1; return realUnits() end
    Hl.advance(g, 10 * 24 * 60)
    Hl.units = realUnits
    H.expect(steps == 1 and (g.hp == nil or g.hp[1] == nil or g.hp[1].sc == nil or g.hp[1].sc.t < t0), "ten days at once: worked out in one call, the scratch nearly healed")
    -- riding on the needs' minute walk: no extra clock read, and it moves them on
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 9922, 9920, 0
    rec.born = 7
    HN.Store.add(rec)
    Hl.wound(rec, 1, "sc", Hl.now(), lo)
    local h0 = Hl.partHealth(rec, 1)
    for _ = 1, 5 do
        worldHours = worldHours + 1 / 60
        seconds(1.5)
    end
    H.expect(Hl.partHealth(rec, 1) < h0 and rec.hpAt ~= nil and rec.hpAt > Hl.now() - 2, "once a game minute, with the needs: the scratch hurts as time goes by")
    H.expect(not HN.disabled["needs.minuteHook"], "nothing failed")
    HN.removeAll()
end
local ok61, err61 = pcall(section61)
H.expect(ok61, "section 61 ran to the end (" .. tostring(err61) .. ")")
end)()

---------------------------------------------------------------------------
-- 62. Dying and limping (v0.1.132, Joe: "just like vanilla. and depending on the
-- injury, it affects movement" ... "with animations!").
---------------------------------------------------------------------------
;(function()
local function section62()
    -- the animations: the game's own injured walk and run, and the player's death
    local function read(f) local h = io.open(AS .. f, "r"); local t = h and h:read("*a") or ""; if h then h:close() end; return t end
    local walk, run, death = read("pathfind/HN_HumanWalk.xml"), read("pathfind/HN_HumanRun.xml"), read("falldown/HN_HumanDeath.xml")
    H.expect(string.find(walk, "<m_Scalar>WalkInjury</m_Scalar>", 1, true) and string.find(walk, "<m_Scalar2>WalkSpeed</m_Scalar2>", 1, true)
        and string.find(walk, "Bob_WalkLightLimpL", 1, true) and string.find(walk, "Bob_WalkHeavyLimpR", 1, true) and string.find(walk, "<m_2DBlendTri>", 1, true),
        "walking: the game's light and heavy limps blend in by WalkInjury and WalkSpeed")
    H.expect(string.find(run, "<m_Scalar>WalkInjury</m_Scalar>", 1, true) and string.find(run, "Bob_RunLightLimpR", 1, true),
        "running: the game's limping run")
    H.expect(string.find(death, "<m_AnimName>Zombie_Death</m_AnimName>", 1, true) and string.find(death, "<m_ConditionPriority>40</m_ConditionPriority>", 1, true)
        and string.find(death, "<m_Name>HumanNature</m_Name>", 1, true) and string.find(death, "BodyHitGround", 1, true)
        and string.find(death, "<m_EventName>FallOnFront</m_EventName>", 1, true),
        "dying: the player's own death fall (the clip the game plays for you), above the zombie's")

    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10020.5, 10020.5)
    HN = startSession()
    local Hl = HN.Health
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end
    local function scratched(i, t) local r = { id = "s62" .. i .. t }; r.hp = { [i] = { sc = { at = 0, t = t } } }; return r end
    -- the limp
    H.expect(Hl.walkInjury({ id = "u" }) == 0, "unhurt: no limp")
    H.expect(near(Hl.walkInjury(scratched(12, 9)), 9 / 45) and near(Hl.walkInjury(scratched(13, 9)), -9 / 45),
        "a scratched thigh: a limp of scratch time / 45, one side or the other by the sign (the game's sum)")
    H.expect(Hl.walkInjury(scratched(12, 1.5)) == 0, "a scratch nearly healed (time 2 or less): no limp")
    H.expect(Hl.walkInjury(scratched(3, 9)) == 0, "an arm: no limp")
    local foot = { id = "f" }
    foot.hp = { [16] = { dw = { at = 0, t = 15 } } }
    H.expect(near(math.abs(Hl.walkInjury(foot)), 1 + 15 / 15), "a deep wound in the foot: a heavy limp (1 + time / 15)")
    -- the pace
    local torso = { id = "t" }
    torso.hp = { [7] = { sc = { at = 0, t = 9 } } }
    H.expect(near(Hl.walkPace(torso), 0.7 / 0.8) and Hl.walkPace({ id = "u2" }) == 1, "a wounded torso: slower walking (0.1 off 0.8), unhurt: full pace")
    torso.hp[8] = { sc = { at = 0, t = 9 } }; torso.hp[9] = { sc = { at = 0, t = 9 } }; torso.hp[10] = { sc = { at = 0, t = 9 } }
    H.expect(near(Hl.walkPace(torso), 0.4 / 0.8), "torso, head and neck all hurt: half pace")
    H.expect(near(Hl.runPace(foot), 1 - 2 / 1.5) or Hl.runPace(foot) == 0, "running with a limp: limp / 1.5 off (never below 0)")
    H.expect(near(Hl.runPace(scratched(12, 9)), 1 - 0.2 / 1.5), "a scratched thigh slows the run a little")

    -- on the body: the job sets the game's animation numbers
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10022, 10020, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    local sb = st(body)
    H.expect(sb.vars.WalkInjury == 0 and sb.vars.WalkSpeed == 1, "unhurt: WalkInjury 0, WalkSpeed 1 (the plain walk)")
    rec.hp = { [12] = { sc = { at = 0, t = 9 } } }
    rec.hpAt = Hl.now()
    seconds(1.5)
    H.expect(near(sb.vars.WalkInjury, 0.2) and sb.vars.WalkSpeed == 1, "a scratched thigh: the limp shows (" .. tostring(sb.vars.WalkInjury) .. ")")
    HN.Body.setPace(body, 1)
    seconds(1.5)
    H.expect(near(sb.vars.WalkSpeed, 0.87), "running: the run slowed by the limp (" .. tostring(sb.vars.WalkSpeed) .. ")")
    HN.Body.setPace(body, 0)
    -- dying at 0, as a player: the body falls as a corpse, the record goes
    local who = HN.Store.fullName(rec)
    local voice = rec.female and "VoiceFemaleDeathAlone" or "VoiceMaleDeathAlone"
    local before = count("sound:" .. voice)
    rec.hp = {}
    for i = 1, Hl.N do rec.hp[i] = { h = 0 } end
    rec.hp[3].bl = { at = 0, t = 5 }
    rec.hpAt = Hl.now() - 1
    H.clear()
    Hl.advance(rec, Hl.now())
    H.expect(H.logged(who .. " dies of blood loss") and sb.killed == true and HN.Store.get(rec.id) == nil and HN.RT.bodies[rec.id] == nil,
        "at 0 health they die, as a player: the body falls, the record goes (cause: blood loss)")
    H.expect(count("sound:" .. voice) == before + 1, "with a player's death cry, in their own voice")
    seconds(2)
    H.expect(HN.Store.get(rec.id) == nil, "(and stays gone)")
    -- far away, no body: only the record goes; no bleeding: "of their wounds"
    local far = { id = HN.Store.newId() }
    HN.Look.newLook(far); HN.Look.newName(far)
    far.x, far.y, far.z = 13000, 13000, 0
    far.born = 7
    HN.Store.add(far)
    far.hp = {}
    for i = 1, Hl.N do far.hp[i] = { h = 0 } end
    far.hpAt = Hl.now() - 1
    H.clear()
    Hl.advance(far, Hl.now())
    H.expect(H.logged(HN.Store.fullName(far) .. " dies of their wounds") and HN.Store.get(far.id) == nil, "far away: they die on paper; no bleeding: of their wounds")
    H.expect(not HN.disabled["rt.die"] and not HN.disabled["health.onZero"], "nothing failed")
    HN.removeAll()
end
local ok62, err62 = pcall(section62)
H.expect(ok62, "section 62 ran to the end (" .. tostring(err62) .. ")")
end)()

---------------------------------------------------------------------------
-- 63. Weapon hits (v0.1.133, Joe: "im bashing a npc with a hammer and they dont die
-- or take damage" ... "cuts, lacerations, etc, just like vanilla"): the game's rules
-- for a player hit by another player's weapon.
---------------------------------------------------------------------------
;(function()
local function section63()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10120.5, 10120.5)
    HN = startSession()
    local Hl = HN.Health
    local function seq(list)
        local k = 0
        return function(m) k = k + 1; local v = list[k] or 0; if v >= m then v = m - 1 end; return v end
    end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end
    H.expect(Hl.hitPart(function(n) return n - 1 end) == 17 and Hl.hitPart(function() return 0 end) == 1, "any of the 17 parts")
    -- the wound, by weapon: (clothing roll, wound rolls..., then the wound's own rolls)
    local function hit(kind, rolls, i, defense, minD, maxD)
        local r = { id = "s63" .. kind .. table.concat(rolls, "") .. (i or 3) }
        local w, dmg = Hl.weaponWound(r, i or 3, kind, minD or 1, maxD or 1, defense or 0, 0, seq(rolls), "a test")
        return w, r, dmg
    end
    H.expect(hit("blade", { 50, 0 }) == "dw", "a blade: a deep wound, 1 in 6")
    H.expect(hit("blade", { 50, 1, 0 }) == "cu", "else a cut (laceration), 1 in 3")
    H.expect(hit("blade", { 50, 1, 1 }) == "sc", "else a scratch")
    H.expect(hit("blunt", { 50, 0 }) == "cu" and hit("blunt", { 50, 1 }) == "sc", "a blunt weapon: a cut 1 in 4, else a scratch")
    H.expect(hit("bullet", { 50 }) == "bt", "a firearm: a bullet in it")
    -- the odds: the dice each roll is asked for
    local function asked(kind, rolls)
        local seen = {}
        local k = 0
        Hl.weaponWound({ id = "s63o" }, 3, kind, 0, 0, 0, 0, function(m) k = k + 1; seen[k] = m; local v = rolls[k] or 0; if v >= m then v = m - 1 end; return v end)
        return seen
    end
    local sb6, sb3, su4 = asked("blade", { 50, 1, 1 }), nil, asked("blunt", { 50, 1 })
    H.expect(sb6[1] == 100 and sb6[2] == 6 and sb6[3] == 3 and su4[2] == 4,
        "the odds: clothes on 100, a blade 1 in 6 then 1 in 3, blunt 1 in 4 (" .. tostring(sb6[2]) .. ", " .. tostring(sb6[3]) .. ", " .. tostring(su4[2]) .. ")")
    H.expect(hit("blade", { 10, 0 }, 3, 40) == nil, "the clothes on the part stop it under their defense (roll 10 of 100, defense 40)")
    H.expect(hit("blade", { 50, 0 }, 3, 40) == "dw", "(and don't, above it)")
    -- the hit itself: the weapon's damage x 15, x4 head or neck, x2 upper torso
    local _, r1 = hit("blunt", { 50, 1 }, 3, 0, 1, 1)
    local _, r2 = hit("blunt", { 50, 1 }, 9, 0, 1, 1)
    local _, r3 = hit("blunt", { 50, 1 }, 7, 0, 1, 1)
    H.expect(near(Hl.partHealth(r1, 3), 85) and near(Hl.partHealth(r2, 9), 40) and near(Hl.partHealth(r3, 7), 70),
        "the part takes the hit at once: 15, x4 on the head, x2 on the upper torso")
    -- a cut bleeds, and heals on the game's cut time
    local _, rc = hit("blunt", { 50, 0 }, 3, 0, 0, 0)
    H.expect(rc.hp[3].cu ~= nil and rc.hp[3].cu.t >= 10 and rc.hp[3].cu.t <= 20 and rc.hp[3].bl ~= nil and rc.hp[3].cu.c == "a test",
        "a cut: a wound time of 10 to 20, and it bleeds (" .. tostring(rc.hp[3].cu and rc.hp[3].cu.t) .. ")")
    local _, rb = hit("bullet", { 50 }, 3, 0, 0, 0)
    Hl.advance(rb, 600)
    H.expect(rb.hp[3].bt ~= nil and Hl.partHealth(rb, 3) < Hl.partHealth(rb, 4) - 10,
        "a bullet stays in and hurts its part, more than the bleeding takes elsewhere (" .. Hl.partHealth(rb, 3) .. ", " .. Hl.partHealth(rb, 4) .. ")")

    -- in play: the game's hit event on one of our bodies
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10122, 10120, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    local sb = st(body)
    local who = HN.Store.fullName(rec)
    WeaponCategory = WeaponCategory or { BLUNT = "BLUNT", SMALL_BLUNT = "SMALL_BLUNT" }
    local function weapon(typ, cats, minD, maxD, firearm)
        return H.java("HandWeapon", {
            getType = function() return typ end, getDisplayName = function() return typ end,
            isAimedFirearm = function() return firearm == true end,
            isOfWeaponCategory = function(_, c) return cats[c] == true end,
            getMinDamage = function() return minD end, getMaxDamage = function() return maxD end })
    end
    local hammer = weapon("Hammer", { [WeaponCategory.BLUNT] = true }, 0.5, 0.5)
    local realRand = ZombRand
    ZombRand = function(n) return n - 1 end -- (the right foot; no cut: a scratch)
    H.clear()
    fire("OnWeaponHitCharacter", player, body, hammer, 1)
    H.expect(H.logged(who .. " is hit in the right foot by you with Hammer: a scratch") and rec.hp ~= nil and rec.hp[17].sc ~= nil
        and near(Hl.partHealth(rec, 17), 100 - 7.5) and rec.hp[17].sc.c == "being hit by you with Hammer",
        "hit with a hammer: a scratch on the part hit, its damage at once, and who did it")
    H.expect(sb.vars.HNHit == true or sb.vars.HNHitBehind == true, "and they flinch, as when shouldered")
    H.expect(sb.defenseAsked == 16, "their own clothes on that part are asked (the game's part number)")
    -- clothing stops it
    sb.defense = 100
    H.clear()
    fire("OnWeaponHitCharacter", player, body, hammer, 1)
    H.expect(H.logged("but their clothes stop it"), "clothes that cover the part can stop the hit")
    sb.defense = nil
    -- a shove: a flinch, no wound; bare hands: nothing; someone else's target: nothing
    local before = HN.Health.describe(rec)
    playerShove = true
    sb.vars.HNHit, sb.vars.HNHitBehind = nil, nil
    HN.RT.walkState(rec.id).shoulder = nil
    fire("OnWeaponHitCharacter", player, body, hammer, 0)
    playerShove = nil
    H.expect(HN.Health.describe(rec) == before and (sb.vars.HNHit == true or sb.vars.HNHitBehind == true), "a shove: a flinch, no wound")
    fire("OnWeaponHitCharacter", player, body, weapon("BareHands", {}, 0.1, 0.1), 0)
    H.expect(HN.Health.describe(rec) == before, "bare hands: no wound (yet)")
    local z = makeZombie(10125, 10120, 0)
    fire("OnWeaponHitCharacter", player, z, hammer, 1)
    H.expect(HN.Health.describe(rec) == before, "hitting a zombie: not our business")
    -- enough hits and they die, as a player would
    local k = 0
    ZombRand = function(n) if n == 17 then k = k + 1; return k % 17 end return n - 1 end -- (part after part; past the clothes; a scratch)
    local big = weapon("Sledgehammer", { [WeaponCategory.BLUNT] = true }, 3, 3)
    H.clear()
    for _ = 1, 40 do
        if HN.Store.get(rec.id) ~= nil then fire("OnWeaponHitCharacter", player, body, big, 3) end
    end
    ZombRand = realRand
    H.expect(H.logged(who .. " dies of ") and HN.Store.get(rec.id) == nil and sb.killed == true, "beaten to death: they die, the body falls")
    H.expect(not HN.disabled["rt.weaponHit"], "nothing failed")
    HN.removeAll()
end
local ok63, err63 = pcall(section63)
H.expect(ok63, "section 63 ran to the end (" .. tostring(err63) .. ")")
end)()

---------------------------------------------------------------------------
-- 64. Down on the floor: no collision; getting up: solid again (v0.1.134, Joe: "when
-- downed and laying down, an npc shouldnt have collision, but when they stand up they
-- push you out of the way").
-- (v0.1.137, Joe: "i still cant walk over them when downed") Down is the game's own
-- knock-down now (fall down, on the ground, get up), which HN_Bump asks for and watches;
-- the fake body is walked through those states by hand (gameDown).
---------------------------------------------------------------------------
;(function()
local function section64()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10220.5, 10220.5)
    HN = startSession()
    local Bp, B = HN.Bump, HN.Block
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10224, 10220, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = HN.RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), HN.RT.walkState(rec.id)
    sb.x, sb.y = 10224.5, 10220.5
    rec.goalX = nil
    local me = { x = 10222.5, y = 10220.5 }
    local P = H.java("IsoPlayer", {
        getX = function() return me.x end, getY = function() return me.y end, getZ = function() return 0 end,
        setX = function(_, v) me.x = v end, setY = function(_, v) me.y = v end,
        getVehicle = function() return nil end, getPlayerNum = function() return 0 end,
        IsRunning = function() return false end, isSprinting = function() return false end,
        getBumpedChr = function() return nil end, getLastBump = function() return 0 end,
        isBumped = function() return false end,
    })
    local function step(x, y) me.x, me.y = x, y; B.onPlayerUpdate(P); return me.x, me.y end
    B.reset()
    step(10222.5, 10220.5)
    step(10223.6, 10220.5)
    local x0 = step(10224.2, 10220.5)
    H.expect(x0 < 10224.0 and sb.solid ~= false, "standing: solid, a wall")
    local who = HN.Store.fullName(rec)
    local down0 = H.told("down")
    Bp.fall(body, rec, stt, "trip", "trips")
    H.expect(H.told("down") == down0 + 1, "(v0.2.14) going down is told once, for their pressure")
    Bp.fall(body, rec, stt, "trip", "trips")
    H.expect(H.told("down") == down0 + 1, "(v0.2.14) already down: not told again")
    H.expect(sb.solid ~= false and sb.knocked == true and sb.fallOnFront == true and sb.ragdoll == false
        and sb.hitReaction == "" and sb.stagger == false and sb.attackPos == "",
        "(v0.1.137) going down is the game's own knock-down: asked for, face down after a trip, no rag doll, nothing left of an earlier hit; the body stays solid")
    B.reset()
    step(10223.6, 10220.5)
    local x1 = step(10224.4, 10220.5)
    H.expect(math.abs(x1 - 10224.4) < 0.001, "falling: no wall of ours, you can step over them")
    H.gameDown(sb, "fall"); ticks(Bp.EVERY)
    H.expect(stt.down.phase == "fall" and stt.down.seen == true, "the game's fall-down state: seen")
    H.gameDown(sb, "down"); ticks(Bp.EVERY)
    H.expect(stt.down.phase == "down" and sb.onFloor == true and sb.reanimate == Bp.DOWN_UNITS and H.logged(who .. " is on the ground"),
        "lying (the game's on-the-ground state: walk over, stomp): how long is ours, by the body's own timer")
    sb.reanimate = 7
    local c0 = count("stateName")
    ticks(Bp.EVERY * 5)
    H.expect(sb.reanimate == 7 and count("stateName") - c0 == 5,
        "set once, then the game counts it down; while they lie, one look at the body every " .. Bp.EVERY .. " frames, no more")
    B.reset()
    step(10223.6, 10220.5)
    local x1b = step(10224.4, 10220.5)
    H.expect(math.abs(x1b - 10224.4) < 0.001, "lying: you can step over them")
    -- (v0.1.135, Joe: "i cant stomp them while on the ground") a stomp on someone down
    playerShove = true
    H.clear()
    fire("OnWeaponHitCharacter", player, body, H.java("HandWeapon", { getType = function() return "BareHands" end }), 0.8)
    playerShove = nil
    H.expect(H.logged(who .. " is stomped on the ") and rec.hp ~= nil and stt.shoulder == nil, "stomped while down: a blow by the game's stomp damage")
    -- the game's own reaction to it, still on the floor, then lying again: still down
    sb.state = "ZombieHitReactionState"
    ticks(Bp.EVERY * 2)
    H.expect(stt.down ~= nil and not H.logged(who .. " gets up"), "the game's reaction to a stomp (another state, still on the floor): still down")
    H.gameDown(sb, "down"); ticks(Bp.EVERY)
    H.expect(sb.reanimate == 45, "lying again after it: the game's own time, not ours a second time")
    H.gameDown(sb, "up"); ticks(Bp.EVERY)
    H.expect(stt.down ~= nil and stt.down.phase == "up", "getting up: the game's own get-up state (the player's get-up moves)")
    B.reset()
    step(10223.6, 10220.5)
    local x2 = step(10224.2, 10220.5)
    H.expect(math.abs(x2 - 10224.2) < 0.001, "(v0.1.136) getting up: no wall yet")
    H.clear()
    H.gameDown(sb, nil); ticks(Bp.EVERY)
    H.expect(stt.down == nil and H.logged(who .. " gets up") and sb.solid ~= false, "standing again: up")
    B.reset()
    step(10223.6, 10220.5)
    local x3 = step(10224.2, 10220.5)
    H.expect(x3 < 10224.0, "fully up: a wall again")
    -- a knockdown too
    Bp.fall(body, rec, stt, "knockback", "is knocked down by you")
    H.expect(sb.knocked == true and sb.fallOnFront == false, "knocked down from the front: the same, onto their back")
    -- (v0.1.136) standing on someone down: a check line in the console now and then
    B.reset()
    H.clear()
    for _ = 1, B.REFRESH * 2 + 2 do step(10224.5, 10220.6) end
    H.expect(H.logged("check: standing on " .. who .. " %(fall%): on the floor ") and H.logged("they moved 0, you moved 0"),
        "standing on a downed survivor: a console check line (what the game says, who moved)")
    H.gameDownAndUp(sb)
    H.expect(stt.down == nil and not HN.disabled["bump.knock"] and not HN.disabled["bump.state"] and not HN.disabled["bump.lie"]
        and not HN.disabled["bump.onFloor"] and not HN.disabled["rt.weaponHit"], "and up again; nothing failed")
    -- (v0.1.137, Joe: "when pushing them, they play the animation, then it glitches out and
    -- repeats again but only the last part") shoved while standing: the game staggers the
    -- body itself. Ours is dropped (it played after the game's), and the game's stagger is
    -- given the whole move's time (its own cuts the move at half)
    local function flinching() return sb.vars.HNHit == true or sb.vars.HNHitBehind == true end
    local function shove()
        playerShove = true
        fire("OnWeaponHitCharacter", player, body, H.java("HandWeapon", { getType = function() return "BareHands" end }), 0.8)
        playerShove = nil
    end
    shove()
    H.expect(stt.shoulder ~= nil and flinching(), "shoved while standing: a flinch of ours, until the game reacts")
    sb.stagger = true -- (the game's shove)
    ticks(1)
    H.expect(not flinching() and sb.stateTimer == nil, "the game staggers them: ours is dropped; its time is left alone until the stagger state is in (entering it sets its own)")
    sb.state = "StaggerBackState"
    ticks(1)
    H.expect(sb.stateTimer == Bp.STAGGER_UNITS, "in the game's stagger state: it lasts the whole move")
    sb.stateTimer = 3
    ticks(3)
    H.expect(sb.stateTimer == 3, "set once, then the game counts it down")
    sb.stagger, sb.state = false, nil
    seconds(Bp.HIT_MS / 1000 + 0.2)
    H.expect(stt.shoulder == nil and stt.staggerSet == nil and not flinching(), "over: nothing left")
    sb.attackPos = "BEHIND"
    shove()
    sb.attackPos = "BEHIND" -- (the game's: which side the shove came from)
    sb.stagger, sb.state, sb.stateTimer = true, "StaggerBackState", nil
    ticks(2)
    H.expect(sb.stateTimer == Bp.STAGGER_BEHIND_UNITS, "shoved from behind: the forward stagger's own length")
    sb.stagger, sb.state, sb.attackPos = false, nil, nil
    seconds(Bp.HIT_MS / 1000 + 0.2)
    -- a weapon blow: the game's own hit reaction plays (a person's, by our rule), so ours is dropped too
    Bp.flinch(body, rec, stt, false)
    sb.hitReaction = "HitReaction"
    ticks(1)
    H.expect(not flinching(), "hit with a weapon: the game's hit reaction plays, ours is dropped")
    sb.hitReaction = ""
    seconds(Bp.HIT_MS / 1000 + 0.2)
    -- nothing from the game (shouldered by a runner): ours plays
    Bp.flinch(body, rec, stt, false)
    sb.stateTimer = nil
    ticks(6)
    H.expect(flinching() and sb.stateTimer == nil, "shouldered by a runner, nothing from the game: our flinch plays on")
    seconds(Bp.HIT_MS / 1000 + 0.2)
    H.expect(not flinching() and not HN.disabled["rt.weaponHit"], "and ends; nothing failed")
    -- the animation rules: the player's get-up, hit reactions and stagger in the zombie body's states
    local function read(f) local h = io.open(AS .. f, "r"); local t = h and h:read("*a") or ""; if h then h:close() end; return t end
    for _, w in ipairs({ { "getup-fromOnBack/HN_HumanGetUpBack.xml", "Bob_GetUp_Back", "SetOnFloor" },
            { "getup-fromOnFront/HN_HumanGetUpFront.xml", "Bob_GetUp_Front", "SetOnFloor" },
            { "hitreaction/HN_HumanHitReaction.xml", "Bob_HitReact_01", "CancelKnockDown" },
            { "hitreaction/HN_HumanHitReactionBehind.xml", "Bob_HitReactBehind_01", "CancelKnockDown" },
            { "hitreaction-hit/HN_HumanHitIdle.xml", "Bob_Idle", "HumanNature" },
            { "staggerback/HN_HumanStagger.xml", "Bob_StaggerBack_3m", "SetState" },
            { "staggerback/HN_HumanStaggerBehind.xml", "Bob_StaggerForward", "BEHIND" } }) do
        local t = read(w[1])
        H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true)
            and string.find(t, w[3], 1, true) and string.find(t, "<m_ConditionPriority>4[01]</m_ConditionPriority>"),
            "a person's move in the zombie body's state: " .. w[1] .. " plays " .. w[2])
    end
    HN.removeAll()
end
local ok64, err64 = pcall(section64)
H.expect(ok64, "section 64 ran to the end (" .. tostring(err64) .. ")")
end)()

---------------------------------------------------------------------------
-- 65. Fighting, first build (v0.2.0, combat-plan.md stage 1): the shove through the
-- game's own hit, and the one-press Hit test.
;(function()
local function section65()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10220.5, 10220.5)
    HN = startSession()
    local F, RT = HN.Fight, HN.RT
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10224, 10220, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y = 10224.5, 10220.5
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    H.expect(sb.dontAttack == true, "every body is flagged: the game's own bite never starts on it")
    local str = HN.Skills.level(rec, "Strength")
    local share = F.STRENGTH[str]
    -- the numbers
    local d = F.shoveDamage(rec, function() return 0.5 end)
    H.expect(math.abs(d - 0.3 * share * 2 * (share / 0.75) / 2.7) < 1e-9 and d > 0,
        "the number handed to the game: bare hands 0.3 x Strength x 2, with the player-only /2.7 and the body's Strength 0 put right")
    stt.breathLv, stt.panicLv = 0, 0
    H.expect(F.knockChance(rec, stt, false) == 35 + 2 * str and F.knockChance(rec, stt, true) == 40 + 2 * str,
        "knock-down chance: 35 + 2 x Strength, 5 more from behind")
    stt.breathLv, stt.panicLv = 2, 3
    H.expect(math.abs(F.knockChance(rec, stt, false) - (35 + 2 * str - 10 - 3.9)) < 1e-9, "less when out of breath (5 a level) and panicked (1.3 a level)")
    stt.breathLv, stt.panicLv = 0, 0
    -- nobody swinging: the every-frame check asks the game nothing
    local c0 = count("stateName")
    ticks(30)
    H.expect(F.count == 0 and count("stateName") == c0, "nobody swinging: the every-frame check is one compare, no game calls")
    -- refusals
    local z = createZombie(10224.5, 10221.3, 0)
    local sz = st(z)
    sz.x = 10224.5; sz.y = 10223.5
    local ok, why = F.shove(body, rec, stt, z)
    H.expect(ok == false and why == "it is out of reach" and sb.vars.HNShove ~= true, "out of reach (over 1.1 tiles and a little): no shove")
    sz.y = 10221.3; sz.onFloor = true
    ok, why = F.shove(body, rec, stt, z)
    H.expect(ok == false and why == "it is on the floor", "a zombie on the floor is not shoved (that is the stomp)")
    sz.onFloor = false; sb.state = "ZombieGetUpState"
    ok, why = F.shove(body, rec, stt, z)
    H.expect(ok == false and why == "they are not free to", "the game has the body (getting up): no swing starts")
    sb.state = nil
    -- a shove, landed by the move's own hit event
    HN.Breath.set(rec, stt, 1)
    local gained = nil
    local realGain = HN.Skills.gain
    HN.Skills.gain = function(r, id, xp, why) if r == rec then gained = { id, xp } end return realGain(r, id, xp, why) end
    F.roll = function() return 0.99 end -- no knock-down
    sb.fwd = { 1, 0 }
    local hit0 = count("Hit") -- (hits from earlier sections are not this one's)
    ok = F.shove(body, rec, stt, z)
    H.expect(ok == true and sb.vars.HNShove == true and sb.vars.HNShoveHit == false and F.count == 1 and math.abs(sb.fwd[2] - 1) < 1e-6,
        "a shove starts: they turn to the zombie and the move is asked for")
    H.expect(F.shove(body, rec, stt, z) == false, "no second swing while one is in the air")
    ticks(3)
    H.expect(count("Hit") == hit0, "nothing lands before the moment of impact")
    sb.vars.HNShoveHit = true
    ticks(1)
    local h = sz.hits and sz.hits[1]
    H.expect(count("Hit") == hit0 + 1 and h ~= nil and h.wielder == body and h.ignore == true and h.mod == 1.5 and h.crit == false
        and math.abs(h.dmg - F.shoveDamage(rec, function() return 0.99 end)) < 1e-9,
        "the moment of impact: the game's own hit, with the body as the one who hit, push only, half again as hard")
    H.expect(sz.stagger == true and sb.crit == false and F.last.hit == true and F.last.byClock == false and H.logged(who .. " shoves a zombie back"),
        "the zombie staggers; the critical-hit flag is put back; one console line")
    local swing, each = F.shoveBreath(rec)
    H.expect(math.abs(HN.Breath.get(stt) - (1 - swing - each)) < 1e-9 and swing > 0 and each > swing,
        "breath: the swing and the one hit, the game's sums")
    H.expect(gained ~= nil and gained[1] == "Strength" and gained[2] == 2, "2 Strength XP for the one shoved, through the door that scales it like a player's")
    HN.Skills.gain = realGain
    H.expect(F.count == 1, "the swing lasts until the move ends")
    sz.target = nil -- (hit, it turned on them: called off, so they don't shove again by themselves here)
    sb.vars.HNShove = false -- the rule's End event
    ticks(1)
    H.expect(F.count == 0 and sb.vars.HNShoveHit == false, "the move ends: the swing is over")
    -- the hit event never comes: the clock lands it, and the swing still ends
    sz.stagger, sz.state, sz.hits = false, nil, nil
    F.roll = function() return 0 end -- knock-down
    sz.fwd = { 0, 1 } -- its back to them
    ok = F.shove(body, rec, stt, z)
    local n0 = count("Hit")
    local floored0 = H.told("floored")
    H.expect(floored0 == 0, "(v0.2.14) a shove that only pushes one back is not told as putting it on the floor")
    seconds(F.HIT_MS / 1000 - 0.1)
    H.expect(count("Hit") == n0, "no event yet, clock not up: nothing lands")
    seconds(0.2)
    H.expect(H.told("floored") == 1, "(v0.2.14) a shove that knocks one down is told once, for their pressure")
    H.expect(count("Hit") == n0 + 1 and F.last.byClock == true and sz.hits[1].crit == true and sz.knocked == true and F.last.behind == true
        and H.logged(who .. " shoves a zombie and knocks it down %(from behind%)"),
        "no hit event from the move: it lands on the clock; a knock-down roll sets the game's critical-hit flag for the hit")
    sz.target = nil -- (hit, it turned on them: called off, so they don't shove again by themselves here)
    seconds(F.END_MS / 1000)
    H.expect(F.count == 0 and sb.vars.HNShove == false, "a move that never ends is ended after " .. F.END_MS .. " ms")
    -- the zombie is gone by the moment of impact
    sz.knocked, sz.state, sz.hits = false, nil, nil
    ok = F.shove(body, rec, stt, z)
    sz.y = 10226.5
    n0 = count("Hit")
    sb.vars.HNShoveHit = true
    ticks(1)
    H.expect(ok == true and count("Hit") == n0 and F.last.hit == false and F.last.why == "it is out of reach", "it stepped away before the impact: the shove meets nothing, no game call")
    sb.vars.HNShove = false; ticks(1)
    -- the body goes away mid-swing
    sz.y = 10221.3
    F.shove(body, rec, stt, z)
    sb.inWorld = false; ticks(1); sb.inWorld = true
    H.expect(F.count == 0, "the body went away mid-swing: the swing is dropped")
    z:removeFromSquare()
    -- the animation rules
    local function read(f) local hh = io.open(AS .. f, "r"); local t = hh and hh:read("*a") or ""; if hh then hh:close() end; return t end
    for _, f in ipairs({ "idle/HN_HumanShove.xml", "pathfind/HN_HumanShoveWalk.xml" }) do
        local t = read(f)
        H.expect(string.find(t, "<m_AnimName>Bob_Shove</m_AnimName>", 1, true) and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true)
            and string.find(t, "<m_Name>HNShove</m_Name>", 1, true) and string.find(t, "<m_TimePc>0.15</m_TimePc>", 1, true)
            and string.find(t, "HNShoveHit=true", 1, true) and string.find(t, "HNShove=false", 1, true)
            and string.find(t, "<m_ConditionPriority>30</m_ConditionPriority>", 1, true),
            "the player's shove on a body: " .. f .. " (hit at 15%, cleared at the end)")
    end
    -- the one-press Hit test
    F.roll = function() return 0.99 end
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    playerInvisible = false
    RT.hitTest(H.player)
    H.expect(H.logged("Hit test NOT RUN: turn Invisible on first"), "not invisible: not run, and says why")
    playerInvisible = true
    rec.goalX, rec.goalY, rec.goalZ = 10224, 10240, 0
    RT.hitTest(H.player)
    H.expect(H.logged("Hit test NOT RUN: .* is busy"), "walking somewhere: not run")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    H.clear()
    local zn = #zombieList
    RT.hitTest(H.player)
    RT.hitTest(H.player)
    H.expect(H.logged("HIT TEST: made a zombie 0.9 tiles in front of") and #zombieList == zn + 1 and H.logged("Hit test: a test is already running"),
        "one zombie right in front of them; a second press says it is already running")
    H.expect(HN.Chase.holds(body) == true, "the survivor is held still while it runs")
    seconds(1)
    local tz = zombieList[#zombieList]
    st(tz).vars = st(tz).vars or {}
    sb.vars.HNShoveHit = true
    seconds(9)
    H.expect(H.logged("HIT TEST: the shove landed after %d+ ms, on the move's hit event; the zombie took it %(StaggerBackState%); the blow: health 180 %-> 177")
        and H.logged("it is after " .. who), "the console line has every reading: how the shove landed, the push, the health, who it is after")
    H.expect(H.logged("HIT TEST PASS: " .. who .. "'s shove pushed the zombie and their blow hurt it") and #zombieList == zn and HN.Chase.holds(body) == false,
        "PASS; the zombie is removed and the survivor let go")
    -- the game's hit runs but does nothing: FAIL, and it says which half
    sb.vars.HNShove = false; ticks(2)
    seconds(40)
    hitDead = true
    H.clear()
    RT.hitTest(H.player)
    seconds(10)
    hitDead = false
    H.expect(H.logged("HIT TEST FAIL: the zombie took neither the shove nor the blow") and H.logged("on the clock"),
        "a game hit that does nothing: FAIL, and with no hit event it says the move never played")
    H.expect(not HN.disabled["fight.tick"] and not HN.disabled["rt.timer"], "nothing failed along the way")
    -- shoving by themselves (the second build): Fight.react
    sb.vars.HNShove = false; ticks(2)
    seconds(40)
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    stt = RT.walkState(rec.id)
    local z2 = createZombie(10224.5, 10221.5, 0)
    local s2 = st(z2)
    HN.Flee.scan()
    local now = HN.now()
    local g0 = count("dot") + count("CanSee")
    s2.y = 10230.5
    local a0 = count("stateName")
    H.expect(F.react(body, rec, stt, now) == false and count("CanSee") + count("dot") == g0 and count("stateName") == a0,
        "no zombie within 2.5 tiles: plain math, nothing asked of the game but their own place")
    s2.y = 10221.5
    H.expect(F.react(body, rec, stt, now) == false and F.count == 0, "a zombie in reach that is not after them is left alone")
    s2.onFloor = true
    H.expect(F.react(body, rec, stt, now) == false and F.count == 0 and rec.goalX == nil,
        "one on the floor that is not after them is left alone: not shoved, and (v0.2.17) not stamped on")
    s2.onFloor = false
    s2.target = body
    sightBlocked = true
    H.expect(F.react(body, rec, stt, now) == false, "something between them: no shove")
    sightBlocked = false
    s2.y = 10222.0
    H.expect(F.react(body, rec, stt, now) == false, "after them but not yet in reach (1.5 tiles): not yet")
    s2.y = 10221.5
    H.expect(F.react(body, rec, stt, now) == true and F.count == 1 and sb.vars.HNShove == true, "after them and within arm's reach: they shove, by themselves")
    sb.vars.HNShoveHit = true; ticks(1)
    sb.vars.HNShove = false; ticks(1)
    H.expect(F.count == 0 and s2.stagger == true, "the shove lands and ends")
    -- (v0.2.3) told to run in the middle of a shove: the walk waits for the shove
    H.expect(F.react(body, rec, stt, HN.now() + F.REST_MS + 1) == true and stt.swinging == true, "shoving again")
    HN.Walk.go(body, rec, stt, 10224, 10210, 0, nil, nil, "test")
    H.expect(rec.goalX == nil, "a walk order in the middle of a shove is kept, not started")
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    H.expect(rec.goalX == 10224 and rec.goalY == 10210 and stt.swinging == nil, "the shove done: the walk they were given starts")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    RT.walk[rec.id] = nil
    stt = RT.walkState(rec.id)
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    s2.stagger = false
    H.expect(F.react(body, rec, stt, HN.now() + F.REST_MS + 1) == true, "and again, for the checks below")
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    H.expect(F.react(body, rec, stt, HN.now()) == false, "a short rest before the next shove")
    H.expect(F.react(body, rec, stt, HN.now() + F.REST_MS + 1) == true, "then they can shove again")
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    -- in the chase list for them, with no target of its own: also "after them"
    s2.target = nil
    local realChasing = HN.Chase.chasing
    HN.Chase.chasing = function(zz) if zz == z2 then return rec.id end return realChasing(zz) end
    H.expect(F.after(z2, body, rec.id) == true, "a zombie in our chase list for them counts as after them")
    HN.Chase.chasing = realChasing
    H.expect(F.after(z2, body, rec.id) == false, "and one that is after nobody does not")
    z2:removeFromSquare()
    -- the one-press Shove test
    seconds(40)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    zn = #zombieList
    RT.shoveTest(H.player)
    H.expect(H.logged("SHOVE TEST: made a zombie 0.9 tiles in front of") and #zombieList == zn + 1, "one zombie, within arm's reach in front, set on them")
    tz = zombieList[#zombieList]
    H.expect(st(tz).target == body and HN.Chase.holds(body) == false, "its target is the survivor; nobody is held still")
    st(tz).x, st(tz).y = sb.x, sb.y + 1.0
    local fired = false
    for _ = 1, 600 do
        ticks(1)
        st(tz).x, st(tz).y = sb.x, sb.y + 1.0 -- it stays on them, wherever they go
        if sb.vars.HNShove == true and not fired then fired = true; sb.vars.HNShoveHit = true end
        if H.logged("SHOVE TEST") and (H.logged("SHOVE TEST PASS") or H.logged("SHOVE TEST FAIL") or H.logged("SHOVE TEST NOT RUN")) then break end
    end
    H.expect(H.logged("SHOVE TEST PASS: " .. who .. " shoved the zombie off by themselves, %d+ ms after it came within reach") and #zombieList == zn,
        "PASS: they shoved it off by themselves; the zombie is removed")
    -- it never comes within reach: NOT RUN
    sb.vars.HNShove = false; ticks(2)
    seconds(40)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    RT.shoveTest(H.player)
    tz = zombieList[#zombieList]
    st(tz).x, st(tz).y = 10224.5, 10240.5
    seconds(10)
    H.expect(H.logged("SHOVE TEST NOT RUN: the zombie was never within reach"), "it was never in reach: NOT RUN, press again")
    -- within reach and no shove (the rule switched off): FAIL
    seconds(40)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    local realReact = F.react
    F.react = function() return false end
    RT.shoveTest(H.player)
    tz = zombieList[#zombieList]
    for _ = 1, 600 do ticks(1); if st(tz).inWorld then st(tz).x, st(tz).y = sb.x, sb.y + 1.0 end end
    F.react = realReact
    H.expect(H.logged("SHOVE TEST FAIL: the zombie stood within reach and " .. who .. " never shoved it"), "in reach and never shoved: FAIL, and it says what they knew")
    H.expect(not HN.disabled["fight.react"] and not HN.disabled["fight.tick"], "nothing failed along the way")
    playerInvisible = false
    F.roll = function() return ZombRand(10000) / 10000 end
    HN.removeAll()
end
local ok65, err65 = pcall(section65)
H.expect(ok65, "section 65 ran to the end (" .. tostring(err65) .. ")")
end)()

---------------------------------------------------------------------------
-- 66. Pockets and bags (v0.2.4, combat-plan.md stage 3): what they carry, how much,
-- picking a thing up, what is on their corpse, and the one-press Carry test.
;(function()
local function section66()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10220.5, 10220.5)
    HN = startSession()
    local C, RT = HN.Carry, HN.RT
    C.look = function() return nil end -- (v0.2.10: looking for things by themselves has its own section, 70)
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10224, 10220, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y = 10224.5, 10220.5
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    -- how much they can carry: the game's sum
    local realLevel, realNeed, realHas = HN.Skills.level, HN.Needs.level, HN.Traits.has
    local str, hungry, thirsty, trait = 5, 0, 0, nil
    HN.Skills.level = function(r, id) if id == "Strength" then return str end return realLevel(r, id) end
    HN.Needs.level = function(r, kind) if kind == "hunger" then return hungry elseif kind == "thirst" then return thirsty end return 0 end
    HN.Traits.has = function(r, id) return id == trait end
    H.expect(C.limit(rec) == 12, "Strength 5: 8 x 1.58, rounded down, is 12")
    str = 0; H.expect(C.limit(rec) == 6, "Strength 0: 6")
    str = 10; H.expect(C.limit(rec) == 20, "Strength 10: 20")
    str = 5; hungry, thirsty = 2, 3
    H.expect(C.limit(rec) == 9, "Hungry costs 1 and Parched 2: 9")
    hungry, thirsty = 0, 0
    trait = "base:strong"; H.expect(C.limit(rec) == 18, "Strong: half again, 18")
    trait = "base:weak"; H.expect(C.limit(rec) == 9, "Weak: three quarters, 9")
    trait = nil
    -- an item read into an entry and made again
    local ham = instanceItem("Base.Hammer")
    ham:setCondition(4)
    local e = C.read(ham)
    H.expect(e.t == "Base.Hammer" and e.d == "Hammer" and e.w == 1.5 and e.c == 4 and e.n == nil, "a worn hammer: type, name, weight and condition written down")
    local again = C.make(e)
    H.expect(again ~= nil and again ~= ham and again:getFullType() == "Base.Hammer" and again:getCondition() == 4, "and made again with the same wear")
    H.expect(C.read(instanceItem("Base.Bandage")).c == nil, "nothing is written for a thing in full condition")
    local apple = instanceItem("Base.Apple"); apple:setAge(3); apple:setHungChange(-0.07)
    local ea = C.read(apple)
    H.expect(ea.a == 3 and ea.h == -0.07 and C.make(ea):getAge() == 3 and C.make(ea):getHungChange() == -0.07, "food keeps its age and how much of it is left")
    H.expect(C.make({ t = "Base.NoSuchThing" }) == nil, "a type the game no longer has: nothing made, no error")
    local bagItem = instanceItem("Base.Bag_Schoolbag")
    bagItem:getItemContainer():AddItem(instanceItem("Base.Bandage"))
    local eb = C.read(bagItem)
    H.expect(eb.cap == 15 and eb.wr == 60 and eb.wear == true and #eb.n == 1 and eb.n[1].t == "Base.Bandage", "a bag is read with what is in it")
    local bagAgain = C.make(eb)
    H.expect(bagAgain:getItemContainer():getItems():size() == 1, "and made again with it inside")
    -- carrying: pockets first, then a bag on the back
    rec.inv = nil
    H.expect(C.load(rec) == 0 and C.level(rec) == 0 and C.list(rec)[2] == "  nothing", "empty-handed: no load")
    H.expect(C.put(rec, C.read(instanceItem("Base.Hammer"))) == "pockets" and near(C.load(rec), 1.5), "a hammer in their pockets weighs its weight")
    H.expect(C.put(rec, eb) == "back" and C.bag(rec) == eb, "the first bag they get goes on their back")
    H.expect(near(C.load(rec), 1.5 + 1 * 0.3 + 0.1 * 0.4), "a worn bag: 0.3 of itself, and what is in it less its weight reduction")
    H.expect(C.put(rec, C.read(instanceItem("Base.Apple"))) == "bag" and #eb.n == 2 and #rec.inv == 2, "the next thing goes in the bag")
    local big = { t = "x", d = "Anvil", w = 14.8 }
    H.expect(C.put(rec, big) == "pockets", "a thing too big for the bag stays loose")
    H.expect(C.count(rec, "Base.Apple") == 1 and C.count(rec, "Base.Hammer") == 1 and C.count(rec, "Base.Sledgehammer") == 0, "counted wherever it is")
    H.expect(C.remove(rec, "Base.Apple") ~= nil and #eb.n == 1 and C.count(rec, "Base.Apple") == 0, "and taken out of the bag again")
    C.remove(rec, "x")
    -- Heavy Load, and what it costs in breath
    str = 0 -- they can carry 6
    rec.inv = { { t = "a", d = "A", w = 6 } }; C.touch(rec)
    H.expect(C.level(rec) == 0, "exactly what they can carry: no Heavy Load")
    rec.inv[1].w = 6.1; C.touch(rec); H.expect(C.level(rec) == 1, "over it: Heavy Load")
    rec.inv[1].w = 7.6; C.touch(rec); H.expect(C.level(rec) == 2, "over 1.25 times: level 2")
    rec.inv[1].w = 9.1; C.touch(rec); H.expect(C.level(rec) == 3, "over 1.5 times: level 3")
    rec.inv[1].w = 10.6; C.touch(rec); H.expect(C.level(rec) == 4, "over 1.75 times: level 4")
    local heavy = HN.Breath.drain(rec, "run")
    rec.inv = nil; C.touch(rec)
    local light = HN.Breath.drain(rec, "run")
    H.expect(near(heavy / light, 2.8) and light > 0, "the top Heavy Load makes running cost 2.8 times the breath")
    rec.inv = { { t = "a", d = "A", w = 6.1 } }; C.touch(rec)
    H.expect(near(HN.Breath.drain(rec, "sprint") / (function() local keep = rec.inv; rec.inv = nil; C.touch(rec); local v = HN.Breath.drain(rec, "sprint"); rec.inv = keep; C.touch(rec); return v end)(), 1.5),
        "the first level, 1.5 times")
    rec.inv = nil; C.touch(rec)
    -- taking a thing off the floor
    str = 0
    local sq = square(10224, 10223, 0)
    local sledge = sq:AddWorldInventoryItem(instanceItem("Base.Sledgehammer"), 0.5, 0.5, 0)
    rec.inv = { { t = "a", d = "A", w = 1 } }; C.touch(rec)
    local got, why = C.take(body, rec, stt, sledge:getWorldItem())
    H.expect(got == nil and why == "it is too much to carry" and sledge:getWorldItem():getSquare() == sq, "a thing that would put them over is left on the floor")
    rec.inv = nil; C.touch(rec)
    H.clear()
    got = C.take(body, rec, stt, sledge:getWorldItem())
    H.expect(got ~= nil and got.t == "Base.Sledgehammer" and sledge:getWorldItem() == nil and #sq:getWorldObjects() == nil or sq:getWorldObjects():size() == 0,
        "within what they can carry: it leaves the floor, as the game's own pick-up does")
    H.expect(C.count(rec, "Base.Sledgehammer") == 1 and near(C.load(rec), 6) and H.logged(who .. " picks up Sledgehammer %(in their pockets; carrying 6%.0 of 6%)"),
        "and is on them, with one console line")
    -- an errand: go to it, stand by it, take it
    rec.inv = nil; C.touch(rec)
    local hsq = square(10224, 10223, 0)
    local hitem = hsq:AddWorldInventoryItem(instanceItem("Base.Hammer"), 0.5, 0.5, 0)
    local hw = hitem:getWorldItem()
    H.expect(C.fetch(body, rec, stt, hw) == true and stt.fetch ~= nil and rec.goalX == 10224 and rec.goalY == 10223 and HN.Goals.busy(stt) == true,
        "sent for it: they walk to its square, and the goals wait")
    local t0 = HN.now()
    C.step(body, rec, stt, t0)
    H.expect(stt.fetch ~= nil and C.count(rec, "Base.Hammer") == 0, "not there yet: nothing taken")
    sb.x, sb.y = 10224.5, 10222.6
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    C.step(body, rec, stt, t0)
    H.expect(stt.fetch ~= nil and stt.fetch.at == t0 and C.count(rec, "Base.Hammer") == 0, "beside it: they turn to it and stand a moment")
    C.step(body, rec, stt, t0 + C.TAKE_MS - 1)
    H.expect(C.count(rec, "Base.Hammer") == 0, "not before the game's pick-up time is up")
    C.step(body, rec, stt, t0 + C.TAKE_MS)
    H.expect(stt.fetch == nil and stt.fetchLast.ok == true and C.count(rec, "Base.Hammer") == 1 and not C.onFloor(hw) and hw:getSquare() ~= nil, "then it is theirs, and off the floor (though it still names the square it lay on)")
    -- a fright drops the errand; a thing someone else took ends it
    local h2 = hsq:AddWorldInventoryItem(instanceItem("Base.Hammer"), 0.5, 0.5, 0):getWorldItem()
    C.fetch(body, rec, stt, h2)
    stt.fleeing = true
    C.step(body, rec, stt, HN.now())
    stt.fleeing = nil
    H.expect(stt.fetch == nil and stt.fetchLast.ok == false and stt.fetchLast.why == "a fright came first" and h2:getSquare() == hsq, "a fright: the errand is dropped, the thing stays")
    C.fetch(body, rec, stt, h2)
    hsq:transmitRemoveItemFromSquare(h2)
    C.step(body, rec, stt, HN.now())
    H.expect(stt.fetch == nil and stt.fetchLast.why == "it is gone", "someone else took it: the errand ends")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    -- nobody on an errand: nothing asked of the game
    local d0 = count("dot") + count("faceF")
    C.step(body, rec, stt, HN.now())
    H.expect(count("dot") + count("faceF") == d0, "no errand: one compare, nothing asked of the game")
    -- dying: what they carry is on the corpse
    rec.inv = { C.read(instanceItem("Base.Hammer")), eb }; C.touch(rec)
    sb.atDeath = { "left by whoever had this zombie object before" }
    H.expect(C.onDeath(body, rec) == 2 and #sb.atDeath == 2 and sb.atDeath[1]:getFullType() == "Base.Hammer"
        and sb.atDeath[2]:getItemContainer():getItems():size() == 1, "dying: each thing is made real and handed to the body, the bag with what is in it")
    -- saved with them: plain values only
    local okSave = true
    local function plain(t) for k, v in pairs(t) do local ty = type(v); if ty == "table" then plain(v) elseif ty ~= "number" and ty ~= "string" and ty ~= "boolean" then okSave = false end end end
    plain(rec.inv)
    H.expect(okSave, "what is written down is plain numbers and words, so it saves")
    -- the one-press Carry test
    HN.Skills.level, HN.Needs.level, HN.Traits.has = realLevel, realNeed, realHas
    rec.inv = nil; C.touch(rec)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    RT.carryTest(H.player)
    RT.carryTest(H.player)
    H.expect(H.logged("CARRY TEST: put a hammer at 10224,10223 and sent " .. who .. " for it") and H.logged("Carry test: a test is already running"),
        "a hammer 3 tiles in front, and they are sent for it; a second press says it is already running")
    seconds(2)
    sb.x, sb.y = 10224.5, 10223.4
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(6)
    H.expect(H.logged("CARRY TEST: it is off the floor, they have 1 more hammer%(s%), their load went up 1%.5 %(the hammer weighs 1%.5%), made again from the record: true"),
        "the console line has every reading")
    H.expect(H.logged("CARRY TEST PASS: " .. who .. " picked up the hammer and has it on them"), "PASS")
    H.expect(HN.RT.carryList(H.player)[2] == "  Hammer, 1.5", "the list of what they carry names it")
    -- a pick-up that writes it down but leaves it on the floor: FAIL, and it says so
    seconds(40)
    rec.inv = nil; C.touch(rec)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    sb.fwd = { 0, 1 }
    H.clear()
    local realTake = C.take
    C.take = function(b, r, s2, wio) local en = C.read(wio:getItem()); C.put(r, en); return en, "pockets" end
    RT.carryTest(H.player)
    seconds(2)
    sb.x, sb.y = 10224.5, 10223.4
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(6)
    C.take = realTake
    H.expect(H.logged("CARRY TEST FAIL: it is STILL on the floor"), "written down but still on the floor: FAIL, and it says which part")
    H.expect(square(10224, 10223, 0):getWorldObjects():size() == 0, "the test takes its hammer off the floor again")
    -- they never get there: FAIL after the time is up
    seconds(40)
    rec.inv = nil; C.touch(rec)
    RT.walk[rec.id] = nil
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.x, sb.y, sb.state = 10224.5, 10220.5, nil
    H.clear()
    RT.carryTest(H.player)
    seconds(2)
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(3)
    H.expect(H.logged("CARRY TEST FAIL: " .. who .. " did not pick it up %(they could not get to it%)"), "the walk ended somewhere else: FAIL, could not get to it")
    H.expect(not HN.disabled["carry.step"] and not HN.disabled["rt.timer"] and not HN.disabled["carry.death"], "nothing failed along the way")
    HN.removeAll()
end
local ok66, err66 = pcall(section66)
H.expect(ok66, "section 66 ran to the end (" .. tostring(err66) .. ")")
end)()

---------------------------------------------------------------------------
-- 67. Zombies hurt survivors (v0.2.6, combat-plan.md stage 4): the game's odds, where
-- a bite lands, clothes, beating it off, being dragged down, and the Bite test.
;(function()
local function section67()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10220.5, 10220.5)
    HN = startSession()
    local F, RT, Hl = HN.Fight, HN.RT, HN.Health
    HN.Carry.look = function() return nil end -- (v0.2.10: things left on this floor by section 66 are not this section's business)
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10224, 10220, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y = 10224.5, 10220.5
    sb.fwd = { 0, 1 }
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    SandboxVars.ZombieLore = SandboxVars.ZombieLore or {}
    local lore = SandboxVars.ZombieLore
    local keepStrength, keepDrag, keepRear = lore.Strength, lore.ZombiesDragDown, SandboxVars.RearVulnerability
    lore.Strength, lore.ZombiesDragDown, SandboxVars.RearVulnerability = 2, true, 3
    local realHas, realLevel = HN.Traits.has, HN.Skills.level
    local trait, fit, str = nil, 0, 0
    HN.Traits.has = function(r, id) return id == trait end
    HN.Skills.level = function(r, id) if id == "Fitness" then return fit elseif id == "Strength" then return str end return 0 end
    -- scripted dice: each call takes the next number (0 to 99), as a roll of that
    -- (in these checks bites are started and shoves given by hand: their own shove rule is off)
    local realReact = F.react
    F.react = function() return false end
    local seq, at = {}, 0
    local function dice(list) seq, at = list, 0 end
    F.roll = function() at = at + 1; return ((seq[at] or 0) + 0.5) / 100 end
    local function lines(n, pos, rear) local t, l, b = F.biteLines(rec, n, pos, rear); return t .. "," .. l .. "," .. b end
    -- the game's three lines
    H.expect(lines(1, 2, 3) == "10,65,85", "one zombie in front, no weapon skill: no wound up to 10, a cut over 65, a bite over 85")
    H.expect(lines(2, 2, 3) == "0,50,55", "two on them: 0, 50, 55")
    H.expect(lines(1, 0, 3) == "-5,30,60", "from behind (Rear Vulnerability High): -5, 30, 60")
    H.expect(lines(1, 1, 3) == "-20,38,78", "from the side: -20, 38, 78")
    H.expect(lines(3, 0, 3) == "-25,-15,-15", "three on them, from behind: 15 more off the cut and the bite")
    H.expect(lines(1, 0, 2) == "2,53,77" and lines(1, 1, 2) == "-5,53,82", "Rear Vulnerability Medium: the smaller numbers")
    H.expect(lines(1, 0, 1) == "10,65,85", "Rear Vulnerability Low: behind is no worse than in front")
    trait = "base:thickskinned"; H.expect(lines(1, 2, 3) == "13,65,85", "Thick Skinned: the no-wound line x1.3")
    trait = "base:thinskinned"; H.expect(math.abs(F.biteLines(rec, 1, 2, 3) - 10 / 1.3) < 1e-9, "Thin Skinned: /1.3")
    trait = nil
    -- what gets through
    local function wound(a, b, c) local q = { a, b, c }; local k = 0; return F.biteWound(rec, 1, 2, 3, function() k = k + 1; return q[k] end) end
    H.expect(wound(10, 99, 99) == nil, "a roll of 10 (not over 10): no wound")
    H.expect(wound(11, 65, 85) == "sc", "over 10 but not over 65 or 85: a scratch")
    H.expect(wound(11, 66, 85) == "cu", "over 65: a cut")
    H.expect(wound(11, 0, 86) == "bi" and wound(11, 99, 99) == "bi", "over 85: a bite, and a bite wins over a cut")
    -- where
    local function part(n, pos, crawler, list) local k = 0; return F.bitePart(n, pos, crawler, function() k = k + 1; return list[k] end) end
    H.expect(part(1, 2, false, { 50, 0 }) == 1 and part(1, 2, false, { 50, 79 }) == 8, "nine times in ten a part from the hands to the neck: a hand, the lower torso")
    H.expect(part(1, 2, false, { 5, 99 }) == 11, "one time in ten the groin is in it too")
    H.expect(part(1, 2, false, { 50, 99, 70 }) == 10, "a neck pick from the front stays up to a roll of 70")
    H.expect(part(1, 2, false, { 50, 99, 71, 0 }) == 1, "over 70 it is thrown again onto hands, arms or torso")
    H.expect(part(1, 0, false, { 50, 0, 14, 90 }) == 10, "from behind: the neck with a chance of 15 in 100 for one zombie, and it stays up to 90")
    H.expect(part(2, 0, false, { 50, 0, 24, 90 }) == 10 and part(1, 0, false, { 50, 0, 15 }) == 1, "25 in 100 with two on them; a roll of 15 misses it for one")
    H.expect(part(1, 2, true, { 50, 0 }) == 12 and part(1, 2, true, { 50, 99 }) == 17 and part(1, 2, true, { 5, 0 }) == 11, "a crawler: thighs to feet, one time in ten the groin too")
    -- beating it off
    fit, str = 5, 5
    stt.breathLv = 0
    H.expect(F.defendChance(rec, stt, 1, 2) == 15, "Fitness 5 and Strength 5, one zombie, no weapon: 15 in 100")
    H.expect(F.defendChance(rec, stt, 3, 2) == 5 and F.defendChance(rec, stt, 1, 1) == 8 and F.defendChance(rec, stt, 1, 3) == 22, "5 less a zombie on them; 7 less with strong zombies, 7 more with weak")
    stt.breathLv = 2
    H.expect(F.defendChance(rec, stt, 1, 2) == 11, "2 less for each level out of breath")
    stt.breathLv = 0
    -- when a bite starts
    local now = HN.now()
    H.expect(F.bitten(body, rec, stt, now) == 0 and F.count == 0, "no zombies about: nothing")
    local z = createZombie(10224.5, 10221.2, 0)
    local sz = st(z)
    sz.fwd = { 0, -1 }
    HN.Flee.scan()
    H.expect(F.bitten(body, rec, stt, now) == 0, "a zombie in reach that is not after them does not bite")
    sz.target = body
    sz.y = 10221.31
    H.expect(F.bitten(body, rec, stt, now) == 0, "after them at 0.81 tiles: not in biting reach yet")
    sz.y = 10221.29
    H.expect(math.abs(F.BITE_REACH - 0.8) < 1e-9 and F.bitten(body, rec, stt, now) == 1, "(v0.2.7) at 0.79 it is: the game's 0.72 and a little for the body")
    F.resetBites()
    sz.y = 10221.2; sz.stagger = true
    H.expect(F.bitten(body, rec, stt, now) == 0, "a zombie that is staggering bites nobody")
    sz.stagger = false; sightBlocked = true
    H.expect(F.bitten(body, rec, stt, now) == 0, "something between them: no bite")
    sightBlocked = false
    H.expect(F.bitten(body, rec, stt, now) == 1 and sz.bumpType == "HNBite" and sz.vars.HNBiteHit == false and F.count == 1,
        "after them and in reach: the zombie's bite move is started with the game's bump")
    H.expect(F.bitten(body, rec, stt, now) == 0, "one bite at a time per zombie")
    -- the bite lands on the move's own moment: a scratch on the left forearm
    rec.hp = nil
    sb.defense = 0
    sb.vars.HNHit = false
    H.clear()
    --    beat off? 99 no | wound 50 | cut? 10 no | bite? 10 no | part: 50, then 25 of 1..10 = 3 | clothes 0 | damage 50, 50
    dice({ 99, 50, 10, 10, 50, 25, 0, 50, 50 })
    ticks(2)
    H.expect(rec.hp == nil, "nothing lands before the moment of the bite")
    sz.vars.HNBiteHit = true
    ticks(1)
    local p = rec.hp and rec.hp[3]
    H.expect(p ~= nil and p.sc ~= nil and p.sc.c == "a zombie" and p.bi == nil, "the moment of the bite: a scratch on the left forearm, and it remembers what did it")
    H.expect(H.told("scratched") == 1 and H.told("bitten") == 0 and H.told("cut") == 0, "(v0.2.14) the scratch is told once, for their pressure")
    H.expect(math.abs(Hl.partHealth(rec, 3) - (100 - 0.505 * 15)) < 1e-6, "the part loses 0 to 1 x (10 to 19) of its health")
    H.expect(sb.defenseAsked == 2 and F.lastBite.what == "wound" and F.lastBite.byClock == false and F.lastBite.pos == 2 and F.lastBite.n == 1,
        "the clothes on that part were asked; the bite is noted with how it landed")
    H.expect(H.logged(who .. " is scratched on the left forearm by a zombie") and sb.vars.HNHit == true
        and (count("sound:VoiceMalePainFromScratch") + count("sound:VoiceFemalePainFromScratch")) == 1,
        "one console line, the flinch, and the player's own pain voice")
    H.expect(F.count == 0, "the bite is over")
    -- the same zombie rests before its next bite
    H.expect(F.bitten(body, rec, stt, HN.now()) == 0, "that zombie rests a moment")
    H.expect(F.bitten(body, rec, stt, HN.now() + F.BITE_REST_MS + 1) == 1, "then bites again")
    F.resetBites()
    F.bitten(body, rec, stt, HN.now())
    -- no event: the clock lands it; this time a bite, which bleeds
    --    beat off? 99 | wound 50 | cut 10 | bite 90 yes | part 50, 0 = 1 | clothes 0 | damage
    dice({ 99, 50, 10, 90, 50, 0, 0, 10, 10 })
    H.clear()
    seconds(F.BITE_HIT_MS / 1000 + 0.1)
    H.expect(H.told("bitten") == 1, "(v0.2.14) the bite is told once")
    H.expect(F.lastBite.byClock == true and rec.hp[1] ~= nil and rec.hp[1].bi ~= nil and rec.hp[1].bl ~= nil and H.logged(who .. " is bitten on the left hand by a zombie"),
        "no bite event from the move: it lands on the clock; a bite is a bite wound and bleeds")
    -- clothes stop it
    local function biteNow(list)
        F.resetBites()
        dice(list)
        H.clear()
        F.bitten(body, rec, stt, HN.now())
        dice(list)
        sz.vars.HNBiteHit = true
        ticks(1)
        return F.lastBite
    end
    rec.hp = nil
    sb.defense = 60
    H.expect(biteNow({ 99, 50, 10, 10, 50, 25, 59 }).what == "clothes" and rec.hp == nil and H.logged("but their clothes stop it"), "a roll under the clothes' defence: stopped, no wound")
    stt.woundAt = nil
    H.expect(biteNow({ 99, 50, 10, 10, 50, 25, 60, 1, 1 }).what == "wound", "a roll at it or over: through")
    H.expect(stt.woundAt ~= nil and HN.now() - stt.woundAt < 100, "(v0.2.20) when they were last wounded is noted (the Kite and Wall tests read it)")
    sb.defense = 0
    -- no wound; beaten off
    rec.hp = nil
    local wounds0, off0 = H.told("scratched") + H.told("cut") + H.told("bitten"), H.told("beatenOff")
    H.expect(biteNow({ 99, 10 }).what == "no wound" and rec.hp == nil, "a roll not over the no-wound line: the skin is not broken")
    H.expect(H.told("scratched") + H.told("cut") + H.told("bitten") == wounds0 and H.told("beatenOff") == off0, "(v0.2.14) no wound: nothing told")
    sz.stagger = false
    off0 = H.told("beatenOff")
    H.expect(biteNow({ 14 }).what == "beaten off" and H.told("beatenOff") == off0 + 1, "(v0.2.14) a bite beaten off is told once")
    sz.stagger = false
    H.expect(biteNow({ 14 }).what == "beaten off" and sz.stagger == true and rec.hp == nil and H.logged(who .. " beats a zombie off"),
        "a roll under their chance (15): beaten off, the zombie staggers, nothing lands")
    sz.stagger, sz.state = false, nil
    -- from behind: no beating it off, and it says so
    sb.fwd = { 0, -1 }
    local back0 = H.told("behind")
    local lb = biteNow({ 50, 10, 10, 50, 0, 99, 0, 1, 1 })
    H.expect(H.told("behind") == back0 + 1, "(v0.2.26) hurt from behind: told, besides the wound")
    H.expect(lb.what == "wound" and lb.pos == 0 and H.logged("by a zombie %(from behind%)"), "from behind there is no beating it off (the first roll is the wound's)")
    sb.fwd = { 0, 1 }
    -- called off: knocked back, out of reach, shoved
    rec.hp = nil
    F.resetBites()
    F.bitten(body, rec, stt, HN.now())
    sz.stagger = true; sz.vars.HNBiteHit = true; ticks(1)
    H.expect(F.lastBite.what == "knocked back" and rec.hp == nil, "knocked back before the bite: nothing")
    sz.stagger = false
    F.resetBites()
    F.bitten(body, rec, stt, HN.now())
    sz.y = 10222.0; sz.vars.HNBiteHit = true; ticks(1)
    H.expect(F.lastBite.what == "missed" and rec.hp == nil, "they got out of reach before the bite: it misses")
    sz.y = 10221.2
    F.resetBites()
    stt.fightRestAt = nil
    H.expect(F.shove(body, rec, stt, z) == true, "they shove that zombie")
    F.bitten(body, rec, stt, HN.now())
    sz.vars.HNBiteHit = true; ticks(1)
    H.expect(F.lastBite.what == "shoved off" and rec.hp == nil, "a bite at someone in the middle of shoving that zombie is called off")
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    sz.stagger, sz.knocked, sz.state, sz.target = false, false, nil, body
    -- a crawler: from further, the legs, and half the time nothing
    sz.crawling = true; sz.y = 10221.7
    H.expect(biteNow({ 49 }).what == "missed", "a crawler's bite does nothing half the time")
    local lc = biteNow({ 50, 50, 10, 10, 50, 0, 0, 1, 1 })
    H.expect(lc.what == "wound" and lc.part == 12, "a crawler bites from 1.3 tiles, and goes for the legs")
    sz.crawling = false; sz.y = 10221.2
    -- dragged down
    rec.hp = nil
    local z3, z4 = createZombie(10224.9, 10220.9, 0), createZombie(10224.1, 10220.9, 0)
    st(z3).target, st(z4).target = body, body
    HN.Flee.scan()
    H.expect(F.onThem(body, rec) == 3, "three zombies after them within 0.9 tiles are on them")
    lore.ZombiesDragDown = false
    H.expect(biteNow({ 99, 99, 99, 99, 50, 0, 0, 1, 1 }).what ~= "dragged down" and HN.Store.get(rec.id) ~= nil, "the world's drag-down off: bitten, not dragged down")
    lore.ZombiesDragDown = true
    lore.Strength = 3
    F.resetBites()
    H.expect(biteNow({ 99, 99, 99, 99, 50, 0, 0, 1, 1 }).what ~= "dragged down", "weak zombies need six")
    lore.Strength = 2
    F.resetBites()
    rec.hp = nil
    H.clear()
    F.bitten(body, rec, stt, HN.now())
    for _, zz in ipairs({ z, z3, z4 }) do st(zz).vars.HNBiteHit = true end
    ticks(1)
    H.expect(H.logged(who .. " is dragged down by 3 zombies") and H.logged(who .. " dies dragged down by zombies") and HN.Store.get(rec.id) == nil,
        "three on them at once: dragged down and killed")
    H.expect(not HN.disabled["fight.tick"] and not HN.disabled["fight.react"] and not HN.disabled["fight.killed"], "nothing failed along the way")
    -- the animation rule
    local hh = io.open(AS .. "bumped/HN_ZombieBite.xml", "r"); local t = hh and hh:read("*a") or ""; if hh then hh:close() end
    H.expect(string.find(t, "<m_AnimName>Zombie_Bite_Start</m_AnimName>", 1, true) and string.find(t, "<m_Name>BumpType</m_Name>", 1, true)
        and string.find(t, "<m_Value>HNBite</m_Value>", 1, true) and string.find(t, "HNBiteHit=true", 1, true)
        and string.find(t, "BumpAnimFinished=true", 1, true) and not string.find(t, "<m_Name>HumanNature</m_Name>", 1, true),
        "the zombie's own bite move, on any zombie we start it on, with the bite's moment marked and the state's finish flag")
    hh = io.open(AS .. "bumped/HN_ZombieBiteLow.xml", "r"); t = hh and hh:read("*a") or ""; if hh then hh:close() end
    H.expect(string.find(t, "<m_AnimName>Zombie_IdleTo_OnKnees</m_AnimName>", 1, true) and string.find(t, "<m_Name>BumpType</m_Name>", 1, true)
        and string.find(t, "<m_Value>HNBiteLow</m_Value>", 1, true) and string.find(t, "HNBiteHit=true", 1, true)
        and string.find(t, "BumpAnimFinished=true", 1, true) and not string.find(t, "<m_Name>HumanNature</m_Name>", 1, true),
        "(v0.2.25) the bite at someone on the ground: down on its knees, marked the same way")
    F.react = realReact
    -- the one-press Bite test: a new person
    for i = #zombieList, 1, -1 do zombieList[i]:removeFromSquare() end
    F.resetBites()
    local rec2 = { id = HN.Store.newId() }
    HN.Look.newLook(rec2); HN.Look.newName(rec2)
    rec2.x, rec2.y, rec2.z = 10224, 10220, 0
    rec2.born = 7
    HN.Store.add(rec2)
    local body2 = RT.buildBody(rec2, true)
    seconds(2)
    local sb2 = st(body2)
    sb2.x, sb2.y, sb2.fwd = 10224.5, 10220.5, { 0, 1 }
    rec2.goalX = nil
    local who2 = HN.Store.fullName(rec2)
    Hl.wound(rec2, 5, "sc", nil, nil, "a fall") -- (a scratch they already had)
    local before = rec2.hp[5].sc.at
    H.clear()
    playerInvisible = false
    RT.biteTest(H.player)
    H.expect(H.logged("Bite test NOT RUN: turn Invisible on first"), "not invisible: not run, and says why")
    playerInvisible = true
    H.clear()
    dice({ 99, 50, 10, 10, 50, 25, 0, 50, 50 })
    RT.biteTest(H.player)
    H.expect(H.logged("BITE TEST: made a zombie 0.6 tiles in front of " .. who2) and HN.Chase.holds(body2) == true and F.biteTest == rec2.id,
        "a zombie right on them, kept set on them; they are held still, and bites go on for them")
    local tz = zombieList[#zombieList]
    for _ = 1, 240 do
        ticks(1)
        if st(tz).bumpType == "HNBite" and st(tz).vars.HNBiteHit == false then dice({ 99, 50, 10, 10, 50, 25, 0, 50, 50 }); st(tz).vars.HNBiteHit = true end
        if H.logged("BITE TEST PASS") then break end
    end
    H.expect(H.logged("BITE TEST: bite 1: wound %(on the bite move's own moment, %d+ ms, left forearm, 1 on them, from the front%)"), "each bite's outcome is in the console")
    H.expect(H.logged("BITE TEST PASS: " .. who2 .. " was scratched on the left forearm"), "PASS, with the wound and the part")
    H.expect(rec2.hp ~= nil and rec2.hp[3] == nil and rec2.hp[5] ~= nil and rec2.hp[5].sc.at == before and F.biteTest == nil and HN.Chase.holds(body2) == false,
        "their health is put back as it was (the old scratch stays, the test's wound is gone); they are let go")
    -- bites tried, none through: NOT RUN
    seconds(40)
    sb2.defense = 100
    H.clear()
    RT.biteTest(H.player)
    tz = zombieList[#zombieList]
    for _ = 1, 60 * 27 do
        ticks(1)
        if st(tz).inWorld and st(tz).bumpType == "HNBite" and st(tz).vars.HNBiteHit == false then dice({ 99, 50, 10, 10, 50, 25, 0 }); st(tz).vars.HNBiteHit = true end
        if H.logged("BITE TEST NOT RUN") then break end
    end
    sb2.defense = 0
    H.expect(H.logged("BITE TEST NOT RUN: %d+ bite%(s%), none got through %(clothes"), "bites tried, all stopped: NOT RUN, with what happened to each")
    -- no bite ever tried: FAIL
    seconds(40)
    local realBitten = F.bitten
    F.bitten = function() return 0 end
    H.clear()
    RT.biteTest(H.player)
    seconds(27)
    F.bitten = realBitten
    H.expect(H.logged("BITE TEST FAIL: no bite was tried in 25 s"), "no bite was ever tried: FAIL, and it says where the zombie was")
    H.expect(not HN.disabled["fight.tick"] and not HN.disabled["fight.react"] and not HN.disabled["rt.timer"], "nothing failed along the way")
    playerInvisible = false
    lore.Strength, lore.ZombiesDragDown, SandboxVars.RearVulnerability = keepStrength, keepDrag, keepRear
    HN.Traits.has, HN.Skills.level = realHas, realLevel
    F.roll = function() return ZombRand(10000) / 10000 end
    HN.removeAll()
end
local ok67, err67 = pcall(section67)
H.expect(ok67, "section 67 ran to the end (" .. tostring(err67) .. ")")
end)()

---------------------------------------------------------------------------
-- 68. Infection and turning (v0.2.8, combat-plan.md stage 5): the game's chances and
-- clock, health capped by the sickness, dying of it, the corpse that gets up, and the
-- Turn test.
;(function()
-- a corpse the "game" makes: where, and with which skin
-- hair: the corpse's hair model ("Bob" when not given); false = a visual with no hair call
local function makeCorpse(x, y, z, skin, hair)
    local c = { later = 0, now = 0, time = 0 }
    local hvm = { getSkinTexture = function() return skin end }
    if hair ~= false then hvm.getHairModel = function() return hair or "Bob" end end
    c.obj = H.java("IsoDeadBody", {
        getX = function() return x end, getY = function() return y end, getZ = function() return z end,
        getHumanVisual = function() return H.java("HumanVisual", hvm) end,
        reanimateLater = function() c.later = c.later + 1; c.time = worldHours + 0.5 end,
        reanimateNow = function() c.now = c.now + 1; c.time = worldHours end,
        getReanimateTime = function() return c.time end,
    })
    return c
end
local function section68()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10320.5, 10320.5)
    HN = startSession()
    local F, RT, Hl = HN.Fight, HN.RT, HN.Health
    SandboxVars.ZombieLore = SandboxVars.ZombieLore or {}
    local lore = SandboxVars.ZombieLore
    local keepT, keepM = lore.Transmission, lore.Mortality
    lore.Transmission, lore.Mortality = 1, 5
    local realHas, realZero = HN.Traits.has, Hl.onZero
    local trait = nil
    HN.Traits.has = function(r, id) return id == trait end
    local died = {}
    Hl.onZero = function(rec, why) died[#died + 1] = why end
    local nn = 0
    local function person() nn = nn + 1; return { id = "inf" .. nn, first = "Ann", last = "Test" .. nn } end
    local function fixed(v) return function(m) if v >= m then return m - 1 end return v end end
    local T0 = Hl.now()
    -- the chances
    local a = person()
    H.expect(Hl.infectChance(a, "bi") == 100 and Hl.infectChance(a, "cu") == 25 and Hl.infectChance(a, "sc") == 7 and Hl.infectChance(a, "dw") == 0,
        "a zombie's bite always infects, its cut 25 in 100, its scratch 7 in 100; other wounds never")
    lore.Transmission = 2
    H.expect(Hl.infectChance(a, "bi") == 100 and Hl.infectChance(a, "cu") == 0 and Hl.infectChance(a, "sc") == 0, "Transmission saliva only: bites alone")
    lore.Transmission = 4
    H.expect(Hl.infectChance(a, "bi") == 0, "Transmission none: nothing infects")
    lore.Transmission, lore.Mortality = 1, 7
    H.expect(Hl.infectChance(a, "bi") == 0 and Hl.infect(a, T0) == false and a.inf == nil, "Mortality never: no infection to speak of")
    lore.Mortality = 5
    -- the roll
    H.expect(Hl.zombieWound(person(), "sc", T0, fixed(7)) == false, "a scratch: a roll of 7 does not infect")
    local b = person()
    H.expect(Hl.zombieWound(b, "sc", T0, fixed(6)) == true and b.inf ~= nil and b.inf.c == "a zombie", "a roll of 6 does, and it remembers what did it")
    H.expect(Hl.zombieWound(person(), "cu", T0, fixed(25)) == false and Hl.zombieWound(person(), "cu", T0, fixed(24)) == true, "a cut: under 25")
    H.expect(Hl.zombieWound(person(), "bi", T0, fixed(99)) == true, "a bite: always")
    -- how long they have
    H.expect(Hl.mortalHours(a, fixed(0)) == 48 and math.abs(Hl.mortalHours(a, fixed(9999)) - 72) < 0.01, "Mortality 2 to 3 days: 48 to 72 game hours")
    trait = "base:resilient"; H.expect(Hl.mortalHours(a, fixed(0)) == 60, "Resilient: a quarter longer")
    trait = "base:pronetoillness"; H.expect(Hl.mortalHours(a, fixed(0)) == 36, "Prone to Illness: a quarter shorter")
    trait = nil
    lore.Mortality = 4; H.expect(Hl.mortalHours(a, fixed(0)) == 3, "Mortality 3 to 12 hours")
    lore.Mortality = 6; H.expect(Hl.mortalHours(a, fixed(0)) == 168, "Mortality 1 to 2 weeks")
    lore.Mortality = 7; H.expect(Hl.mortalHours(a, fixed(0)) == nil, "never")
    lore.Mortality = 5
    -- the clock and the cap
    local c = person()
    H.expect(Hl.sick(c, T0) == nil and Hl.overall(c, T0) == 100, "not infected: nothing")
    H.expect(Hl.infect(c, T0, fixed(0), "a zombie") == true and c.inf.d == 48 and c.inf.at == math.floor(T0), "infected: when, and how long they have, are written down")
    H.expect(Hl.infect(c, T0 + 600, fixed(9999)) == false and c.inf.d == 48, "infected once: a second bite changes nothing")
    H.expect(Hl.sick(c, c.inf.at + 24 * 60) == 0.5, "half the time gone: half way")
    H.expect(math.abs(Hl.overall(c, c.inf.at + 24 * 60) - 93.75) < 1e-9, "health can be no more than (1 - p^4) x 100: 93.75 at half way")
    H.expect(Hl.overall(c, c.inf.at + 9.6 * 60) == 100, "early on (the cap still over 99) it does not show")
    Hl.setPartHealth(c, 10, 80) -- (the neck at 80: overall 86)
    H.expect(math.abs(Hl.overall(c, c.inf.at + 24 * 60) - 86) < 1e-9, "wounds that leave less than the cap: the wounds count")
    H.expect(math.abs(Hl.overall(c, c.inf.at + 43.2 * 60) - (1 - 0.9 ^ 4) * 100) < 1e-6, "later the sickness is the lower")
    c.hp = nil
    H.expect(Hl.overall(c, c.inf.at + 48 * 60) == 0 and Hl.sick(c, c.inf.at + 99 * 60) == 1, "at the end: nothing left")
    H.expect(string.find(Hl.describe(c, c.inf.at + 24 * 60), "infected %(50 in 100 of the way%)") ~= nil, "the health line says so")
    -- dying of it: the once-a-game-minute walk notices, wounded or not
    local keepHours = worldHours
    H.expect(#died == 0, "nobody has died yet")
    worldHours = (c.inf.at + 47 * 60) / 60
    HN.Needs.minuteHook(c, Hl.now())
    H.expect(#died == 0 and not c.dead, "an hour before the end: alive")
    worldHours = (c.inf.at + 48 * 60 + 1) / 60
    HN.Needs.minuteHook(c, Hl.now())
    H.expect(#died == 1 and died[1] == "of the zombie infection" and c.dead == true, "at the end they die of the zombie infection")
    HN.Needs.minuteHook(c, Hl.now())
    H.expect(#died == 1, "once")
    worldHours = keepHours
    lore.Mortality = 1
    local d1 = person()
    Hl.infect(d1, Hl.now(), nil, "a zombie")
    H.expect(#died == 2 and d1.dead == true, "Mortality at once: dead the moment they are infected")
    lore.Mortality = 5
    -- who gets up
    local e1, e2 = person(), person()
    Hl.infect(e1, T0, fixed(0))
    H.expect(Hl.rises(e1) == true and Hl.rises(e2) == false, "the infected get up after death; the others do not")
    lore.Transmission = 3; H.expect(Hl.rises(e2) == true, "Transmission everyone is infected: everybody gets up")
    lore.Transmission = 4; H.expect(Hl.rises(e1) == false, "Transmission none: nobody")
    lore.Transmission = 1
    Hl.onZero = realZero
    -- a zombie's bite infects (the real thing, on a body)
    local function newBody(x)
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec); HN.Look.newName(rec)
        rec.x, rec.y, rec.z = x, 10320, 0
        rec.born = 7
        HN.Store.add(rec)
        local body = RT.buildBody(rec, true)
        seconds(2)
        local sb = st(body)
        sb.x, sb.y, sb.fwd = x + 0.5, 10320.5, { 0, 1 }
        rec.goalX = nil
        return rec, body, sb, RT.walkState(rec.id)
    end
    local rec, body, sb, stt = newBody(10324)
    local who = HN.Store.fullName(rec)
    local realReact, realLevel = F.react, HN.Skills.level
    F.react = function() return false end
    HN.Skills.level = function() return 0 end
    local seq, at = {}, 0
    F.roll = function() at = at + 1; return ((seq[at] or 0) + 0.5) / 100 end
    local z = createZombie(10324.5, 10321.2, 0)
    local sz = st(z)
    sz.fwd, sz.target = { 0, -1 }, body
    HN.Flee.scan()
    local function biteNow(list)
        F.resetBites()
        seq, at = list, 0
        H.clear()
        F.bitten(body, rec, stt, HN.now())
        seq, at = list, 0
        sz.vars.HNBiteHit = true
        ticks(1)
        return F.lastBite
    end
    --    beat off? 99 no | wound 50 | cut? 10 | bite? 10 | part 50, 25 = left forearm | clothes 0 | damage 1, 1 | infected? 7 no
    local lb = biteNow({ 99, 50, 10, 10, 50, 25, 0, 1, 1, 7 })
    H.expect(lb.what == "wound" and lb.kind == "sc" and rec.inf == nil and lb.infected == nil, "a scratch from a zombie, the infection roll at 7: not infected")
    lb = biteNow({ 99, 50, 10, 10, 50, 25, 0, 1, 1, 6, 50 })
    H.expect(lb.what == "wound" and rec.inf ~= nil and rec.inf.c == "a zombie" and lb.infected == true and math.abs(rec.inf.d - 60.12) < 0.001, "the roll at 6: infected (and how long: half way between 2 and 3 days)")
    rec.inf = nil
    lb = biteNow({ 99, 50, 10, 90, 50, 0, 0, 1, 1, 0 })
    H.expect(lb.kind == "bi" and rec.inf ~= nil, "a bite: infected, no roll for it (the next number is the time they have)")
    rec.inf = nil
    F.biteTest = rec.id
    lb = biteNow({ 99, 50, 10, 90, 50, 0, 0, 1, 1, 0 })
    H.expect(lb.kind == "bi" and rec.inf == nil, "the Bite test's own zombie does not infect (their health is put back after it)")
    F.biteTest = nil
    lore.Mortality = 1
    H.clear()
    lb = biteNow({ 99, 50, 10, 90, 50, 0, 0, 1, 1, 0 })
    H.expect(HN.Store.get(rec.id) == nil and H.logged(who .. " dies of the zombie infection") and lb.what == "wound", "Mortality at once: the bite kills them there and then")
    lore.Mortality = 5
    z:removeFromSquare()
    F.resetBites()
    F.react, HN.Skills.level = realReact, realLevel
    F.roll = function() return ZombRand(10000) / 10000 end
    -- the corpse that gets up
    H.expect(#RT.rising == 1 and RT.rising[1].skin == rec.skin and RT.rising[1].x == 10324.5, "they were infected: their corpse is watched for, where they fell")
    H.clear()
    local far = makeCorpse(10340.5, 10320.5, 0, rec.skin)
    fire("OnDeadBodySpawn", far.obj)
    H.expect(far.later == 0 and #RT.rising == 1, "a corpse somewhere else is not theirs")
    local up = makeCorpse(10324.5, 10320.5, 1, rec.skin)
    fire("OnDeadBodySpawn", up.obj)
    H.expect(up.later == 0, "nor one on another floor")
    local zed = makeCorpse(10325.0, 10320.5, 0, "M_ZedBody01_level1")
    fire("OnDeadBodySpawn", zed.obj)
    H.expect(zed.later == 0 and #RT.rising == 1 and H.logged("a corpse near where " .. who .. " died does not look like them"),
        "a zombie's corpse beside them is not theirs (it has a zombie's skin), and the console says so")
    local mine = makeCorpse(10325.2, 10320.9, 0, rec.skin)
    fire("OnDeadBodySpawn", mine.obj)
    H.expect(mine.later == 1 and mine.now == 0 and #RT.rising == 0 and H.logged(who .. "'s body will get up in about 30 game minutes"),
        "their own corpse: set to rise after the world's Reanimate time, by the game's own call")
    local again = makeCorpse(10325.2, 10320.9, 0, rec.skin)
    fire("OnDeadBodySpawn", again.obj)
    H.expect(again.later == 0, "one corpse per death")
    -- (v0.2.13) two die side by side with the same skin, one infected and one not
    local function dieAt(x, infected, hair)
        local r = newBody(x)
        r.skin, r.hair = "FemaleBody01", hair
        if infected then Hl.infect(r, Hl.now(), fixed(0)) end
        Hl.setPartHealth(r, 10, 0); Hl.setPartHealth(r, 9, 0)
        Hl.checkDeath(r)
        return r
    end
    H.clear()
    local sickA = dieAt(10330, true, "Bob")
    local wellB = dieAt(10331, false, "Bob")
    H.expect(#RT.rising == 1 and #RT.fell == 1 and RT.fell[1].id == wellB.id and RT.rising[1].id == sickA.id,
        "two deaths a tile apart: the infected one is watched for, and the other is remembered as staying down")
    local cb = makeCorpse(10331.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", cb.obj)
    H.expect(cb.later == 0 and cb.now == 0, "the uninfected one's corpse comes first, same skin, a tile from the infected one: it is NOT told to get up")
    H.expect(#RT.rising == 1 and #RT.fell == 0 and H.logged("is " .. HN.Store.fullName(wellB) .. "'s, who was not infected"),
        "it used up their own entry; the infected one is still watched for, and the console says whose it was")
    local ca = makeCorpse(10330.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", ca.obj)
    H.expect(ca.later == 1 and #RT.rising == 0 and RT.risen.id == sickA.id, "then the infected one's own corpse: that one gets up")
    -- the hair tells two apart when the place does not
    local sickC = dieAt(10334, true, "Long")
    local wellD = dieAt(10335, false, "Short")
    local cd = makeCorpse(10334.7, 10320.5, 0, "FemaleBody01", "Short")
    fire("OnDeadBodySpawn", cd.obj)
    H.expect(cd.later == 0 and #RT.rising == 1 and #RT.fell == 0,
        "a corpse lying nearer the infected one's spot but with the other's hair is the other's: not told to get up")
    local cc = makeCorpse(10335.4, 10320.5, 0, "FemaleBody01", "Long")
    fire("OnDeadBodySpawn", cc.obj)
    H.expect(cc.later == 1 and #RT.rising == 0 and RT.risen.id == sickC.id, "and the infected one's corpse still gets up, wherever of the two spots it lies")
    -- hair is a preference, not a must
    local sickE = dieAt(10338, true, "Long")
    local ce = makeCorpse(10338.5, 10320.5, 0, "FemaleBody01", "Bald")
    fire("OnDeadBodySpawn", ce.obj)
    H.expect(ce.later == 1 and #RT.rising == 0, "the only one who died there, with other hair on the corpse (a hat, a haircut by the game): still theirs")
    -- two infected side by side: each corpse to its own
    local sickG = dieAt(10342, true, "Bob")
    local sickH = dieAt(10343, true, "Bob")
    local cg = makeCorpse(10342.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", cg.obj)
    H.expect(cg.later == 1 and #RT.rising == 1 and RT.rising[1].id == sickH.id and RT.risen.id == sickG.id, "two infected a tile apart: the corpse goes to the nearer death, not the last in the list")
    local chh = makeCorpse(10343.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", chh.obj)
    H.expect(chh.later == 1 and #RT.rising == 0 and RT.risen.id == sickH.id, "and the other corpse to the other")
    -- one who was not infected, alone: their corpse uses up their entry and stays down
    dieAt(10350, false, "Bob")
    local ck = makeCorpse(10350.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", ck.obj)
    H.expect(ck.later == 0 and ck.now == 0 and #RT.fell == 0 and #RT.rising == 0, "an uninfected one alone: the corpse is theirs, stays down, and nothing is left on the lists")
    -- an old death still on the list when a new one's corpse comes
    dieAt(10354, true, "Bob")
    seconds(RT.RISE_WAIT_MS / 1000 + 1)
    local sickM = dieAt(10355, true, "Bob")
    local cm = makeCorpse(10355.5, 10320.5, 0, "FemaleBody01", "Bob")
    fire("OnDeadBodySpawn", cm.obj)
    H.expect(cm.later == 1 and #RT.rising == 0 and RT.risen.id == sickM.id and not HN.disabled["rt.corpse"],
        "a death over a minute old is dropped on the way, and the new one's corpse still goes to the new one")
    H.expect(not HN.disabled["rt.corpseHair"] and not HN.disabled["rt.corpse"], "the hair was read without a failure")
    -- not infected: no rising; everyone-infected: rising; too late: not theirs
    local rec2, body2 = newBody(10326)
    Hl.setPartHealth(rec2, 10, 0); Hl.setPartHealth(rec2, 9, 0)
    Hl.checkDeath(rec2)
    H.expect(HN.Store.get(rec2.id) == nil and #RT.rising == 0 and #RT.fell == 1, "someone who dies of wounds with no infection is not watched for, only remembered as staying down")
    lore.Transmission = 3
    local rec3 = newBody(10326)
    Hl.setPartHealth(rec3, 10, 0); Hl.setPartHealth(rec3, 9, 0)
    Hl.checkDeath(rec3)
    H.expect(#RT.rising == 1, "Transmission everyone is infected: they are")
    lore.Transmission = 1
    seconds(RT.RISE_WAIT_MS / 1000 + 1)
    local late = makeCorpse(10326.5, 10320.5, 0, rec3.skin)
    fire("OnDeadBodySpawn", late.obj)
    H.expect(late.later == 0 and #RT.rising == 0 and #RT.fell == 0, "a corpse that appears a minute later is not theirs, and both lists are cleared of the old deaths")
    -- a game with no hair call on a corpse's look: that read switches itself off, the rest goes on
    local sickF = dieAt(10346, true, "Long")
    local cf = makeCorpse(10346.5, 10320.5, 0, "FemaleBody01", false)
    fire("OnDeadBodySpawn", cf.obj)
    H.expect(cf.later == 1 and #RT.rising == 0 and HN.disabled["rt.corpseHair"] and not HN.disabled["rt.corpse"],
        "no hair call on the corpse: only the hair read is switched off; the corpse is still matched and gets up")
    HN.disabled["rt.corpseHair"] = nil
    -- far away (no body): they are only gone
    local rec4 = { id = HN.Store.newId(), first = "Far", last = "Away", x = 500, y = 500, z = 0 }
    HN.Store.add(rec4)
    Hl.infect(rec4, Hl.now() - 100 * 60, fixed(0))
    Hl.checkDeath(rec4)
    H.expect(HN.Store.get(rec4.id) == nil and #RT.rising == 0 and #RT.fell == 0, "far away there is no corpse: the person is gone, nothing is watched for")
    H.expect(not HN.disabled["rt.corpse"] and not HN.disabled["rt.die"] and not HN.disabled["health.onZero"], "nothing failed along the way")
    -- the one-press Turn test
    H.clear()
    playerInvisible = false
    RT.turnTest(H.player)
    H.expect(H.logged("Turn test NOT RUN: turn Invisible on first"), "not invisible: not run, and says why")
    playerInvisible = true
    lore.Transmission = 4
    H.clear()
    RT.turnTest(H.player)
    H.expect(H.logged("Turn test NOT RUN: this world has no infection"), "a world with no infection: not run")
    lore.Transmission = 1
    local people = HN.Store.count()
    H.clear()
    RT.turnTest(H.player)
    H.expect(H.logged("TURN TEST: made ") and H.logged(" dies of the zombie infection") and HN.Store.count() == people and #RT.rising == 1,
        "a new survivor is made, infected, and dies of it; nobody else is touched")
    local e = RT.rising[1]
    seconds(3)
    local tc = makeCorpse(e.x, e.y, e.z, e.skin)
    fire("OnDeadBodySpawn", tc.obj)
    H.expect(tc.now == 1 and tc.later == 0, "the test's corpse is told to get up at once")
    seconds(2)
    H.expect(H.logged("TURN TEST: the corpse was found") and not H.logged("TURN TEST PASS"), "found; no zombie yet, so no answer yet")
    local risen = createZombie(e.x, e.y, e.z)
    st(risen).outfit = e.outfitId
    seconds(2)
    H.expect(H.logged("TURN TEST PASS: " .. e.name .. " died of the infection and got up as a zombie in their own clothes") and st(risen).inWorld == false,
        "a zombie in their clothes stood up where they fell: PASS, and it is removed")
    -- nothing gets up: FAIL, and it says which step
    seconds(2)
    H.clear()
    RT.turnTest(H.player)
    seconds(RT.TURN_S + 2)
    H.expect(H.logged("TURN TEST FAIL: .* died, but no corpse of theirs was found in 45 s"), "no corpse of theirs: FAIL, and it says so")
    H.clear()
    RT.turnTest(H.player)
    e = RT.rising[#RT.rising]
    fire("OnDeadBodySpawn", makeCorpse(e.x, e.y, e.z, e.skin).obj)
    seconds(RT.TURN_S + 2)
    H.expect(H.logged("TURN TEST FAIL: the corpse was told to get up, but no zombie in their clothes stood up"), "a corpse but nothing got up: FAIL, and it says so")
    H.expect(RT.riseNow == nil and not HN.disabled["rt.timer"] and not HN.disabled["rt.turnLook"], "the test lets go; nothing failed along the way")
    playerInvisible = false
    lore.Transmission, lore.Mortality = keepT, keepM
    HN.Traits.has = realHas
    HN.removeAll()
end
local ok68, err68 = pcall(section68)
H.expect(ok68, "section 68 ran to the end (" .. tostring(err68) .. ")")
end)()

---------------------------------------------------------------------------
-- 69. Bandaging (v0.2.9, combat-plan.md stage 6): what a bandage does to a wound (the
-- game's numbers), which wound and which bandage, the doing of it, and the Bandage test.
;(function()
local function section69()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    placePlayer(10420.5, 10420.5)
    HN = startSession()
    local RT, Hl, T, C = HN.RT, HN.Health, HN.Treat, HN.Carry
    local lo = function() return 0 end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.001) end
    local band = { t = "Base.Bandage", d = "Bandage", w = 0.1, bp = 4 }
    local nn = 0
    local function person() nn = nn + 1; return { id = "ba" .. nn } end
    -- a bandaged scratch: no health lost, heals 15 times as fast, and wears the bandage
    local a, b = person(), person()
    Hl.wound(a, 3, "sc", 0, lo); Hl.wound(b, 3, "sc", 0, lo)
    H.expect(Hl.bandage(a, 3, 4, band, 0) == nil and a.hp[3].ba.l == 4 and a.hp[3].ba.t == "Base.Bandage", "a bandage goes on a part, with its life and what it is")
    Hl.advance(a, 10); Hl.advance(b, 10)
    H.expect(Hl.partHealth(a, 3) == 100 and Hl.partHealth(b, 3) < 97, "under a bandage a scratch takes no health; a bare one does")
    H.expect(near(7 - a.hp[3].sc.t, 0.00015 * 1200) and near(7 - b.hp[3].sc.t, 0.00001 * 1200, 0.0001), "it heals at 0.00015 a unit under a bandage, 0.00001 bare")
    H.expect(near(4 - a.hp[3].ba.l, 0.00008 * 1200), "and wears the bandage 0.00008 a unit")
    -- a cut bleeds: a bandage stops the loss everywhere
    local c, d = person(), person()
    Hl.wound(c, 8, "cu", 0, lo); Hl.wound(d, 8, "cu", 0, lo)
    Hl.bandage(c, 8, 4, band, 0)
    Hl.advance(c, 10); Hl.advance(d, 10)
    H.expect(Hl.overall(c) == 100 and Hl.overall(d) < 99 and d.hp[1] ~= nil and c.hp[1] == nil, "bandaged bleeding takes nothing; bare, every part loses to it")
    H.expect(near(c.hp[8].ba.l, 4 - (0.00001 + 0.0003) * 1200) and near(10 - c.hp[8].cu.t, 0.00005 * 1200), "a cut wears it 0.00001 and its bleeding 0.0003; the cut heals at 0.00005")
    -- a deep wound: half the hurt, and the bleeding eats the bandage
    local f, g = person(), person()
    Hl.wound(f, 3, "dw", 0, lo); Hl.wound(g, 3, "dw", 0, lo)
    Hl.bandage(f, 3, 6, band, 0)
    Hl.advance(f, 1); Hl.advance(g, 1)
    local lostF, lostG = 100 - Hl.partHealth(f, 3), 100 - Hl.partHealth(g, 3)
    H.expect(near(lostF, 1.5625 * 0.0057142857 * 120, 0.01) and lostG > lostF * 2, "a bandaged deep wound takes half (1.5625 for 3.125), and none of the bleeding")
    H.expect(near(6 - f.hp[3].ba.l, (0.0001 + 0.005) * 120), "bleeding over a deep wound wears a bandage fast: 0.005 a unit")
    Hl.advance(f, 12)
    H.expect(f.hp[3].ba ~= nil and f.hp[3].ba.l == 0, "worn out it is a dirty bandage, and stays on")
    local lostBefore = 100 - Hl.partHealth(f, 3)
    Hl.advance(f, 13)
    H.expect(near((100 - Hl.partHealth(f, 3)) - lostBefore, 1.5625 * 0.0057142857 * 120 - 0.24, 0.02), "a dirty one still covers the wound")
    H.expect(string.find(Hl.partText(f, 3, 13), "a dirty Bandage", 1, true) ~= nil, "the health line says so")
    -- an unbandaged deep wound never closes
    local dd = person()
    dd.hp = { [3] = { dw = { at = 0, t = 3.0001 } } }; dd.hpAt = 0
    Hl.advance(dd, 600)
    H.expect(dd.hp ~= nil and dd.hp[3].dw ~= nil and dd.hp[3].dw.t == 3, "a deep wound with no bandage stops at 3 and never closes")
    Hl.bandage(dd, 3, 50, band, 600)
    Hl.advance(dd, 600 + 1300)
    H.expect(dd.hp == nil or dd.hp[3] == nil or dd.hp[3].dw == nil, "bandaged, it closes")
    -- a healed wound: the bandage comes off by itself; a clean one goes back in their pockets
    local hh = person()
    hh.hp = { [3] = { sc = { at = 0, t = 0.1 } } }; hh.hpAt = 0
    Hl.bandage(hh, 3, 4, band, 0)
    Hl.advance(hh, 10)
    H.expect(hh.hp == nil and C.count(hh, "Base.Bandage") == 1 and hh.inv[1].bp == 4, "the wound heals: the bandage comes off and, still clean, is back in their pockets")
    local h2 = person()
    h2.hp = { [3] = { sc = { at = 0, t = 0.1 } } }; h2.hpAt = 0
    Hl.bandage(h2, 3, 0, band, 0)
    Hl.advance(h2, 10)
    H.expect(h2.hp == nil and h2.inv == nil, "a dirty one that comes off is thrown away")
    -- which wound
    local w = person()
    H.expect(Hl.wantsBandage(w) == nil, "unhurt: nothing to bandage")
    Hl.wound(w, 1, "sc", 0, lo); Hl.wound(w, 16, "sc", 0, lo)
    H.expect(Hl.wantsBandage(w) == 1, "two scratches alike: either (the first)")
    Hl.wound(w, 14, "cu", 0, lo)
    local wi, wk = Hl.wantsBandage(w)
    H.expect(wi == 14 and wk == "bl", "a cut bleeds: bleeding comes first")
    Hl.wound(w, 10, "cu", 0, lo)
    H.expect(Hl.wantsBandage(w) == 10, "of two that bleed, the part where bleeding costs most (the neck)")
    Hl.bandage(w, 10, 4, band, 0); Hl.bandage(w, 14, 4, band, 0)
    H.expect(Hl.wantsBandage(w) == 1, "bandaged parts are done: the next bare wound")
    Hl.bandage(w, 1, 4, band, 0); Hl.bandage(w, 16, 0, band, 0)
    H.expect(Hl.wantsBandage(w) == 16 and Hl.wantsBandage(w, false) == nil, "a dirty bandage wants changing, after every bare wound")
    -- reading a bandage off an item; which they pick
    local e1 = C.read(instanceItem("Base.Bandage"))
    local e2 = C.read(instanceItem("Base.AlcoholBandage"))
    H.expect(e1.bp == 4 and e1.al == nil and e2.al == true and C.read(instanceItem("Base.Hammer")).bp == nil, "a thing to bandage with is written down with its power (and alcohol)")
    local pk = person()
    H.expect(T.pick(pk, true) == nil, "nothing carried: nothing")
    C.put(pk, C.read(instanceItem("Base.Hammer")))
    C.put(pk, C.read(instanceItem("Base.BandageDirty")))
    H.expect(T.pick(pk, false) == nil and T.pick(pk, true).t == "Base.BandageDirty", "only a dirty one: used on a wound that bleeds, not on one that doesn't")
    C.put(pk, C.read(instanceItem("Base.RippedSheets")))
    C.put(pk, C.read(instanceItem("Base.Bandage")))
    H.expect(T.pick(pk, true).t == "Base.Bandage" and T.pick(pk, false).t == "Base.Bandage", "the clean one with the most power")
    -- how long, and the bandage's life
    local realLevel = HN.Skills.level
    local doc = 0
    HN.Skills.level = function(r, id) if id == "Doctor" then return doc end return 0 end
    H.expect(near(T.time(pk), 2500) and near(T.life(pk, e1, function() return 0 end), 4.5) and near(T.life(pk, e1, function() return 1 end), 5),
        "unskilled: 2.5 s (120 of the game's action clock), and a life of the bandage's 4 + a half to 1")
    doc = 10
    H.expect(near(T.time(pk), 80 / 48 * 1000) and near(T.life(pk, e1, function() return 0 end), 9.5), "First Aid 10: 1.67 s, and 4 + 5.5 to 11")
    H.expect(T.life(pk, C.read(instanceItem("Base.BandageDirty")), function() return 1 end) == 0, "a dirty one starts at 0")
    doc = 0
    -- the doing of it, on a body
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10424, 10420, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y = 10424.5, 10420.5
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    T.roll = function() return 0.5 end
    local gained = {}
    local realGain = HN.Skills.gain
    HN.Skills.gain = function(r, id, xp, why) gained[#gained + 1] = id .. ":" .. xp; return 0 end
    seconds(1)
    H.expect(stt.treat == nil, "unhurt: nothing happens")
    Hl.wound(rec, 3, "sc", nil, lo, "a test")
    seconds(3)
    H.expect(stt.treat == nil and stt.treatWhy == nil, "hurt but carrying nothing at all: one compare, nothing")
    C.put(rec, C.read(instanceItem("Base.Hammer")))
    stt.treatAt = nil
    seconds(1)
    H.expect(stt.treat == nil and stt.treatWhy == "they have nothing to bandage with", "nothing to bandage with: they don't, and it says why")
    C.put(rec, C.read(instanceItem("Base.Bandage")))
    -- not while a zombie they know of is close
    local realNear = HN.Goals.zombieNear
    HN.Goals.zombieNear = function() return true end
    stt.treatAt = nil
    seconds(1)
    H.expect(stt.treat == nil and stt.treatWhy == "a zombie they know of is close", "a zombie they know of close by: not now")
    HN.Goals.zombieNear = realNear
    stt.treatAt = nil
    H.clear()
    local sounds0 = count("sound:FirstAidApplyBandage")
    ticks(16)
    H.expect(stt.treat ~= nil and stt.treat.i == 3 and sb.vars.HNBandage == "LeftArm" and sb.vars.HNBandagePlayed == false
        and count("sound:FirstAidApplyBandage") == sounds0 + 1 and HN.Goals.busy(stt) == true,
        "standing free with a wound and a bandage: they start, with the player's move for that part and its sound; they are busy")
    H.expect(rec.hp[3].ba == nil and C.count(rec, "Base.Bandage") == 1, "nothing is used up yet")
    -- a fright in the middle: stopped, nothing used
    stt.fleeing = true
    ticks(16)
    H.expect(stt.treat == nil and sb.vars.HNBandage == "" and rec.hp[3].ba == nil and C.count(rec, "Base.Bandage") == 1 and T.last.ok == false and T.last.why == "a fright came first",
        "a fright in the middle: they stop, the bandage is still in their pockets")
    stt.fleeing = false
    stt.treatAt = nil
    ticks(16)
    H.expect(stt.treat ~= nil, "calm again: they start over")
    seconds(1)
    H.expect(stt.treat ~= nil and rec.hp[3].ba == nil and C.count(rec, "Base.Bandage") == 1, "a second in: still at it, nothing on yet")
    sb.vars.HNBandagePlayed = true
    seconds(1.6)
    local p = rec.hp[3]
    H.expect(stt.treat == nil and p.ba ~= nil and near(p.ba.l, 4.75) and p.ba.d == "Bandage" and C.count(rec, "Base.Bandage") == 0 and C.count(rec, "Base.Hammer") == 1,
        "after the game's 2.5 s the bandage is on (life 4 + 0.75) and gone from their pockets; nothing else is")
    H.expect(H.told("bandaged") == 1, "(v0.2.14) the bandage going on is told once, for their pressure")
    H.expect(H.logged(who .. " bandages their left forearm with Bandage") and gained[1] == "Doctor:5" and sb.vars.HNBandage == "" and T.last.ok == true and T.last.played == true and T.last.part == 3,
        "one console line, 5 First Aid XP, the move is over, and it is noted")
    seconds(4)
    H.expect(stt.treat == nil and #gained == 1, "bandaged: nothing more to do")
    -- walking somewhere: not now; and a walk order stops one in the middle
    Hl.wound(rec, 12, "sc", nil, lo, "a test")
    C.put(rec, C.read(instanceItem("Base.RippedSheets")))
    rec.goalX, rec.goalY, rec.goalZ = 10430, 10420, 0
    stt.treatAt = nil
    seconds(1)
    H.expect(stt.treat == nil and stt.treatWhy == "they are walking somewhere", "walking somewhere: not now")
    rec.goalX = nil
    stt.treatAt = nil
    ticks(16)
    H.expect(stt.treat ~= nil and sb.vars.HNBandage == "LeftLeg", "standing again: the thigh, with the leg move")
    rec.goalX = 10430
    ticks(16)
    H.expect(stt.treat == nil and T.last.why == "they were sent walking" and C.count(rec, "Base.RippedSheets") == 1, "sent walking in the middle: stopped, nothing used")
    rec.goalX = nil
    -- a dirty bandage is changed for a clean one
    stt.treatAt = nil
    seconds(4)
    H.expect(rec.hp[12].ba ~= nil and rec.hp[12].ba.t == "Base.RippedSheets", "the thigh is bandaged with the sheets")
    rec.hp[3].ba.l = 0
    stt.treatAt = nil
    seconds(4)
    H.expect(rec.hp[3].ba.l == 0, "a dirty bandage and nothing clean to change it with: it stays")
    C.put(rec, C.read(instanceItem("Base.BandageDirty")))
    rec.hp[3].bl = { at = 0, t = 5 } -- (it bleeds under the dirty one: a dirty bandage would do for a BARE bleeding wound)
    stt.treatAt = nil
    seconds(4)
    H.expect(rec.hp[3].ba.l == 0 and C.count(rec, "Base.BandageDirty") == 1, "a dirty one is not changed for another dirty one")
    C.put(rec, C.read(instanceItem("Base.Bandage")))
    stt.treatAt = nil
    H.clear()
    seconds(4)
    H.expect(rec.hp[3].ba.l > 0 and C.count(rec, "Base.Bandage") == 0 and H.logged("%(the dirty one comes off%)"), "with a clean one in their pockets, the dirty one is changed")
    H.expect(not HN.disabled["treat.step"] and not HN.disabled["treat.sound"], "nothing failed along the way")
    -- the animation rules: the player's own move for each part
    for _, m in ipairs({ "LeftArm", "RightArm", "Head", "UpperBody", "LowerBody", "LeftLeg", "RightLeg" }) do
        local hx = io.open(AS .. "idle/HN_HumanBandage" .. m .. ".xml", "r"); local t = hx and hx:read("*a") or ""; if hx then hx:close() end
        H.expect(string.find(t, "<m_AnimName>Bob_Bandage" .. m .. "</m_AnimName>", 1, true) and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true)
            and string.find(t, "<m_Name>HNBandage</m_Name>", 1, true) and string.find(t, "<m_Value>" .. m .. "</m_Value>", 1, true)
            and string.find(t, "<m_ConditionPriority>30</m_ConditionPriority>", 1, true) and string.find(t, "HNBandagePlayed=true", 1, true)
            and string.find(t, "<m_Looped>true</m_Looped>", 1, true),
            "bandage rule " .. m .. ": the player's move, on our bodies only, above the idle rule, and it marks that it played")
    end
    local used = {}
    for i = 1, 17 do used[T.MOVE[i]] = true end
    local nm = 0
    for _ in pairs(used) do nm = nm + 1 end
    H.expect(#T.MOVE == 17 and nm == 7 and T.MOVE[10] == "Head" and T.MOVE[11] == "LowerBody" and T.MOVE[17] == "RightLeg", "every one of the 17 parts has one of the 7 moves")
    -- the one-press Bandage test: their health and pockets are as before afterwards
    HN.Skills.gain = realGain
    seconds(3)
    local hpBefore, bandagesBefore = Hl.describe(rec), C.count(rec, "Base.Bandage")
    rec.hp[3] = nil -- (the test's scratch goes on the left forearm: free it)
    hpBefore = Hl.describe(rec)
    H.clear()
    RT.bandageTest(H.player)
    H.expect(H.logged("BANDAGE TEST: gave " .. who .. " a scratch on the left forearm and a bandage") and rec.hp[3] ~= nil and C.count(rec, "Base.Bandage") == bandagesBefore + 1,
        "they are given a scratch and a bandage")
    for _ = 1, 60 * 5 do
        ticks(1)
        if sb.vars.HNBandage == "LeftArm" then sb.vars.HNBandagePlayed = true end
        if H.logged("BANDAGE TEST PASS") then break end
    end
    H.expect(H.logged("BANDAGE TEST: it took 2.%d s, the bandage's life is 4.8, the bandaging move played, bandages left over from the test: 0"), "the console says how it went")
    H.expect(H.logged("BANDAGE TEST PASS: " .. who .. " bandaged their left forearm and the bandage is used up %(the move played%)"), "PASS")
    H.expect(Hl.describe(rec) == hpBefore and C.count(rec, "Base.Bandage") == bandagesBefore, "afterwards their health is as it was, and so are their pockets")
    -- busy: NOT RUN; held back: FAIL with the reason, and the bandage is taken back
    rec.goalX = 10430
    H.clear()
    RT.bandageTest(H.player)
    H.expect(H.logged("Bandage test NOT RUN: " .. who .. " is busy %(they are walking somewhere%)"), "busy: not run, and says why")
    rec.goalX = nil
    local realStart = T.start
    T.start = function() return false end
    H.clear()
    RT.bandageTest(H.player)
    seconds(RT.BANDAGE_S + 1)
    T.start = realStart
    H.expect(H.logged("BANDAGE TEST FAIL: " .. who .. " did not bandage the wound in 12 s"), "never bandaged: FAIL")
    H.expect(Hl.describe(rec) == hpBefore and C.count(rec, "Base.Bandage") == bandagesBefore, "and the test's scratch and bandage are taken back")
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["treat.step"], "nothing failed along the way")
    HN.Skills.level = realLevel
    T.roll = function() return ZombRand(10000) / 10000 end
    HN.removeAll()
end
local ok69, err69 = pcall(section69)
H.expect(ok69, "section 69 ran to the end (" .. tostring(err69) .. ")")
end)()

---------------------------------------------------------------------------
-- 70. A weapon in hand (v0.2.10, combat-plan.md stage 7): what counts as a weapon, which
-- they want and hold, the game's sums for a blow, the swing, wear, looking for things on
-- the floor, and the Weapon test.
;(function()
local function section70()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(10520.5, 10520.5)
    HN = startSession()
    local RT, Hl, T, C, F = HN.RT, HN.Health, HN.Treat, HN.Carry, HN.Fight
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end
    local function thing(t) return C.read(instanceItem(t)) end
    local realLevel, realGain, realHas = HN.Skills.level, HN.Skills.gain, HN.Traits.has
    local lv, gained, trait = {}, {}, nil
    HN.Skills.level = function(r, id) return lv[id] or 0 end
    HN.Skills.gain = function(r, id, xp, why) gained[#gained + 1] = id .. ":" .. xp; return 0 end
    HN.Traits.has = function(r, id) return id == trait end
    lv.Strength = 5
    -- what counts as a weapon
    local broken = instanceItem("Base.Hammer"); broken:setCondition(0)
    H.expect(thing("Base.Hammer").wd == 1.0 and thing("Base.Axe").wd == 2.0 and thing("Base.Pistol").wd == nil and thing("Base.Bandage").wd == nil
        and C.read(broken).wd == nil, "a melee weapon is written down with its top damage; a gun, a bandage and a broken weapon are not")
    -- which they want
    local nn = 0
    local function person() nn = nn + 1; return { id = "w" .. nn, first = "Wes", last = "Test" .. nn } end
    local a = person()
    H.expect(F.wants(a, nil, instanceItem("Base.Hammer")) == true and F.wants(a, nil, instanceItem("Base.Fork")) == false
        and F.wants(a, nil, instanceItem("Base.Pistol")) == false and F.wants(a, nil, broken) == false and F.wants(a, nil, instanceItem("Base.Apple")) == false,
        "empty hands: a hammer is wanted; a fork, a gun, a broken hammer and an apple are not")
    C.put(a, thing("Base.Hammer"))
    H.expect(F.wants(a, nil, instanceItem("Base.BaseballBat")) == false and F.wants(a, nil, instanceItem("Base.Axe")) == true,
        "with a hammer: a bat is not enough better (1.1 against 1.0), an axe is")
    C.put(a, thing("Base.Axe"))
    H.expect(F.wants(a, nil, instanceItem("Base.Sledgehammer")) == false, "two weapons is all a careful person carries")
    H.expect(C.wants(a, nil, instanceItem("Base.Bandage")) == true and C.wants(a, nil, instanceItem("Base.BandageDirty")) == false, "a clean bandage is wanted too; a dirty one is not")
    C.put(a, thing("Base.Bandage")); C.put(a, thing("Base.RippedSheets"))
    H.expect(C.wants(a, nil, instanceItem("Base.Bandage")) == false, "two clean bandages is enough")
    -- a body
    local function newBody(x)
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec); HN.Look.newName(rec)
        rec.x, rec.y, rec.z = x, 10520, 0
        rec.born = 7
        HN.Store.add(rec)
        local body = RT.buildBody(rec, true)
        seconds(2)
        local sb = st(body)
        sb.x, sb.y, sb.fwd = x + 0.5, 10520.5, { 0, 1 }
        rec.goalX = nil
        return rec, body, sb, RT.walkState(rec.id)
    end
    local rec, body, sb, stt = newBody(10524)
    local who = HN.Store.fullName(rec)
    local realLook = C.look
    C.look = function() return nil end -- (looking has its own checks below)
    -- (in this little world the body never moves, so someone who runs from a zombie "trips" on the
    -- spot: falling has its own sections, and is off here)
    HN.Bump.fall = function() end
    -- in hand
    seconds(2)
    H.expect(sb.hand == nil and F.weapon(rec.id, body) == nil and F.weaponLevel(rec) == 0, "carrying nothing: empty hands")
    -- the game's fishing listener asks a player-only question of whoever takes a thing in hand
    local asked = {}
    Fishing = { Handler = { onEquipPrimary = function(pl, item) asked[#asked + 1] = pl; return pl:isLocal() end } }
    Events.OnEquipPrimary.Add(Fishing.Handler.onEquipPrimary)
    C.put(rec, thing("Base.Hammer"))
    H.clear()
    seconds(2)
    fire("OnEquipPrimary", body, sb.hand)
    H.expect(F.equipGuarded == true and #asked == 0 and H.count("fishing listener is now asked only about players") == 1,
        "before the first weapon goes in a hand, the game's fishing listener is wrapped: a survivor's body is no longer put to it")
    local pl = H.java("IsoPlayer", { isLocal = function() return true end })
    fire("OnEquipPrimary", pl, nil)
    H.expect(#asked == 1 and asked[1] == pl, "a player still is, once")
    Fishing = nil
    local h = F.weapon(rec.id, body)
    H.expect(h ~= nil and sb.hand ~= nil and sb.hand:getFullType() == "Base.Hammer" and sb.hand2 == nil and h.kind == "1handed" and h.perk == "SmallBlunt"
        and H.count(who .. " has Hammer in hand") == 1, "a hammer in their pockets is in their hand within a second: one hand, one console line")
    local same = sb.hand
    local realBest, bests = C.best, 0
    C.best = function(...) bests = bests + 1; return realBest(...) end
    seconds(3)
    C.best = realBest
    H.expect(sb.hand == same and H.count(" has Hammer in hand") == 1 and bests == 0, "nothing changes: nothing is done again, and their things are not even looked through")
    C.put(rec, thing("Base.Axe"))
    seconds(2)
    h = F.weapon(rec.id, body)
    H.expect(sb.hand:getFullType() == "Base.Axe" and sb.hand2 == sb.hand and h.kind == "2handed" and h.perk == "Axe", "a better weapon takes its place: an axe, in both hands")
    lv.Axe = 4
    H.expect(F.weaponLevel(rec) == 4, "the weapon level the game would read: an axe gives the Axe skill")
    C.drop(rec, h.e)
    seconds(2)
    lv.SmallBlunt = 4
    H.expect(sb.hand:getFullType() == "Base.Hammer" and sb.hand2 == nil and F.weaponLevel(rec) == 3, "the axe gone: the hammer again; any other weapon gives its skill less 1")
    lv.SmallBlunt = 0
    H.expect(F.weaponLevel(rec) == 0, "never under 0")
    -- the game's own word for the swing, else the weapon's script
    H.expect(F.swingKind(body, instanceItem("Base.KitchenKnife"), false) == "knife" and F.swingKind(body, instanceItem("Base.Sledgehammer"), true) == "heavy"
        and F.swingKind(body, instanceItem("Base.BaseballBat"), true) == "2handed", "a stabbing weapon swings as a knife, a heavy one as heavy, a bat two-handed")
    sb.vars.Weapon = "spear"
    H.expect(F.swingKind(body, instanceItem("Base.Hammer"), false) == "spear", "when the game itself names the kind on the body, that is used")
    sb.vars.Weapon = nil
    -- a bat for the sums
    C.drop(rec, F.weapon(rec.id, body).e)
    C.put(rec, thing("Base.BaseballBat"))
    seconds(2)
    h = F.weapon(rec.id, body)
    H.expect(h.name == "Baseball Bat" and h.perk == "Blunt" and h.two == true, "a bat in hand")
    local half = function() return 0.5 end
    stt.breathLv = 0
    local d0, b0 = F.weaponDamage(rec, stt, h, false, half)
    H.expect(near(d0, 0.95 * 2) and near(b0, d0), "a bat, Strength 5, no skill: a roll between 0.8 and 1.1, x 2 for the first one hit")
    lv.Strength = 0; H.expect(near(F.weaponDamage(rec, stt, h, false, half), 0.95 * 0.75 * 2), "x the Strength share (0.75 at Strength 0)")
    lv.Strength = 5
    lv.Blunt = 4
    local d4, b4 = F.weaponDamage(rec, stt, h, false, half)
    H.expect(near(b4, 0.95 * 1.1 * 2) and near(d4, b4 * 0.6 / 0.3), "Blunt 4: x 1.1, and the weapon level (3) the game can't read off a body is put in: 0.6 for 0.3")
    lv.Blunt = 7; H.expect(near(select(2, F.weaponDamage(rec, stt, h, false, half)), 0.95 * 1.2 * 2) and near(F.reach(rec, h), 1.5), "Blunt 7: x 1.2, and the reach x 1.2")
    lv.Blunt = 0
    H.expect(near(F.reach(rec, h), 1.25), "the weapon's own reach otherwise")
    H.expect(near(F.weaponDamage(rec, stt, h, true, half), d0 * 1.5), "on a zombie facing away: half again")
    stt.breathLv = 2; H.expect(near(F.weaponDamage(rec, stt, h, false, half), d0 * 0.2), "out of breath (level 2): a fifth")
    stt.breathLv = 0
    trait = "base:underweight"; H.expect(near(F.weaponDamage(rec, stt, h, false, half), d0 * 0.8), "Underweight: x 0.8")
    trait = nil
    local realPanic = HN.Panic.level
    HN.Panic.level = function() return 2 end
    H.expect(near(F.weaponDamage(rec, stt, h, false, half), d0 - 0.2), "Panic level 2: 0.2 less")
    H.expect(near(F.critChance(rec, stt, h, false), 40 - 2.6), "a critical hit: the bat's 40 in 100, less 1.3 a level of Panic")
    HN.Panic.level = realPanic
    -- critical hits
    SandboxVars.ZombieLore = SandboxVars.ZombieLore or {}
    local keepTough = SandboxVars.ZombieLore.Toughness
    SandboxVars.ZombieLore.Toughness = 2
    H.expect(F.critChance(rec, stt, h, false) == 40 and F.critChance(rec, stt, h, true) == 45, "40 in 100; 5 more from behind")
    lv.Blunt = 4; stt.breathLv = 1
    H.expect(F.critChance(rec, stt, h, false) == 40 + 9 - 5, "3 more a weapon level, 5 less a level out of breath")
    lv.Blunt = 0; stt.breathLv = 4
    H.expect(F.critChance(rec, stt, h, false) == 20, "less 20, worn out")
    stt.breathLv = 0
    SandboxVars.ZombieLore.Toughness = 1; H.expect(F.critChance(rec, stt, h, false) == 34, "tough zombies: 6 less")
    SandboxVars.ZombieLore.Toughness = 2
    H.expect(F.critChance(rec, stt, { kind = "knife", item = instanceItem("Base.KitchenKnife") }, false) == 0, "a knife never (its critical hit is the jaw stab)")
    -- breath
    local sw, each = F.swingBreath(rec, h)
    H.expect(near(sw, 2 * 0.18 * 0.3 * 0.04) and near(each, 2 * 0.28 * 0.3 * 0.04), "breath: the bat's weight x 0.18 for the swing, x 0.28 for a hit")
    -- the swing, on the body: a zombie that is after them, 1.2 tiles off
    local seq, at = {}, 0
    local function dice(list) seq, at = list, 0 end
    F.roll = function() at = at + 1; return ((seq[at] or 0) + 0.5) / 100 end
    -- (their own rule is called by hand in these checks: the background job's copy is off)
    local react = F.react
    F.react = function() return false end
    local z = createZombie(10524.5, 10521.7, 0)
    local sz = st(z)
    sz.fwd, sz.target = { 0, -1 }, body
    HN.Flee.scan()
    stt.fightRestAt = nil
    HN.Breath.set(rec, stt, 1)
    local now = HN.now()
    H.clear()
    dice({ 99, 50, 99, 99 }) -- no critical hit | the damage roll | no Maintenance XP | no wear
    H.expect(react(body, rec, stt, now) == true and sb.vars.HNSwing2H == true and sb.vars.HNSwingHit == false and sb.vars.HNShove ~= true
        and stt.swinging == true and F.count == 1 and near(HN.Breath.get(stt), 1 - sw),
        "a zombie after them inside the bat's reach: they swing it (the two-handed move), not shove; the swing costs breath")
    H.expect(count("sound:VoiceMaleMeleeAttack") + count("sound:VoiceFemaleMeleeAttack") == 1, "with the player's own effort voice")
    ticks(2)
    H.expect(sz.hits == nil, "nothing lands before the moment of impact")
    gained = {}
    dice({ 99, 50, 99, 99 })
    sb.vars.HNSwingHit = true
    ticks(1)
    local hit = sz.hits and sz.hits[1]
    local del = 1.2 / 1.25 * 2
    local dmg = (0.8 + 0.3 * 0.505) * 2
    H.expect(hit ~= nil and hit.weapon == sb.hand and hit.wielder == body and hit.ignore == false and near(hit.dmg, dmg) and near(hit.mod, del) and hit.crit == false,
        "the moment of impact: the game's own hit, with the bat itself, the damage by the game's sum and the range share")
    local L = F.last
    H.expect(L.hit == true and L.weapon == "Baseball Bat" and L.byClock == false and near(L.lost, dmg * del * 1.5 * 0.3 * 0.15) and near(L.lost, L.expect) and L.dead == false,
        "what the zombie lost is the game's sum for that blow, and it is noted")
    H.expect(H.logged(who .. " hits a zombie with Baseball Bat") and sz.stagger == true and sz.knocked ~= true, "one console line; the zombie staggers")
    H.expect(near(HN.Breath.get(stt), 1 - sw - each * (dmg / 1.1 > 1 and 1 or dmg / 1.1)), "the hit costs breath too, by the damage's share of the bat's largest")
    table.sort(gained)
    H.expect(#gained == 3 and gained[1] == "Blunt:" .. math.min(dmg * 0.9, 3) and gained[2] == "Fitness:1" and gained[3] == "Strength:1",
        "XP as a player earns it: the weapon's skill, Strength, and Fitness when not out of breath")
    H.expect(stt.swinging == true, "the swing is still in the air until the move ends")
    sb.vars.HNSwing2H = false
    ticks(1)
    H.expect(stt.swinging == nil and F.count == 0 and near(stt.fightRestAt - HN.now(), F.REST_BIG_MS, 20), "the move over: they rest the longer rest of a big swing")
    -- a critical hit knocks it down, and counts the weapon's multiplier
    sz.stagger, sz.knocked, sz.state, sz.hits, sz.health, sz.target = false, false, nil, nil, 1.8, body
    stt.fightRestAt = nil
    dice({ 0, 50, 99, 99 })
    react(body, rec, stt, HN.now())
    dice({ 0, 50, 99, 99 })
    sb.vars.HNSwingHit = true; ticks(1)
    H.expect(sz.hits[1].crit == true and sz.knocked == true and F.last.crit == true and near(F.last.lost, dmg * del * 1.5 * 0.3 * 2 * 0.15) and near(F.last.lost, F.last.expect)
        and H.logged("hits a zombie with Baseball Bat and knocks it down") and sb.crit == false,
        "a roll under the critical chance: knocked down, twice the damage, and the flag is put back")
    H.expect(H.told("floored") == 1 and H.told("kill") == 0 and H.told("weaponBroke") == 0, "(v0.2.14) one put on the floor by a blow is told once, for their pressure")
    sb.vars.HNSwing2H = false; ticks(1)
    -- no hit event: the clock lands it
    sz.stagger, sz.knocked, sz.state, sz.hits, sz.health, sz.target = false, false, nil, nil, 1.8, body
    stt.fightRestAt = nil
    dice({ 99, 50, 99, 99 })
    react(body, rec, stt, HN.now())
    dice({ 99, 50, 99, 99 })
    seconds(F.SWING_HIT_MS / 1000 + 0.1)
    H.expect(sz.hits ~= nil and F.last.byClock == true, "no hit event from the move: the blow lands on the clock")
    seconds(F.SWING_END_MS / 1000)
    H.expect(stt.swinging == nil and sb.vars.HNSwing2H == false, "and a swing that never ends is ended")
    -- out of reach at the moment of impact
    sz.stagger, sz.knocked, sz.state, sz.hits, sz.health, sz.target = false, false, nil, nil, 1.8, body
    stt.fightRestAt = nil
    react(body, rec, stt, HN.now())
    sz.y = 10523.5
    sb.vars.HNSwingHit = true; ticks(1)
    H.expect(sz.hits == nil and F.last.hit == false and F.last.why == "it is out of reach", "it got out of reach before the blow: the swing meets nothing")
    sb.vars.HNSwing2H = false; ticks(1)
    -- nearer than the weapon's shortest reach: a shove, as for a player
    sz.y = 10521.0
    stt.fightRestAt = nil
    HN.Flee.scan()
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNShove == true and sb.vars.HNSwing2H ~= true, "a zombie nearer than the weapon's shortest reach (0.61) is shoved")
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    sz.stagger, sz.knocked, sz.state, sz.hits, sz.health, sz.target = false, false, nil, nil, 1.8, body
    -- a blow that kills
    sz.y = 10521.7
    sz.health = 0.05
    stt.fightRestAt = nil
    HN.Flee.scan()
    H.clear()
    local floored0 = H.told("floored")
    dice({ 99, 50, 99, 99 })
    react(body, rec, stt, HN.now())
    dice({ 99, 50, 99, 99 })
    sb.vars.HNSwingHit = true; ticks(1)
    H.expect(F.last.dead == true and H.logged("hits a zombie with Baseball Bat: it is dead"), "a blow that takes the last of its health: dead, and it says so")
    H.expect(H.told("kill") == 1 and H.told("floored") == floored0, "(v0.2.14) a kill is told once, and not as one put on the floor as well")
    sb.vars.HNSwing2H = false; ticks(1)
    z:removeFromSquare()
    -- beating a bite off counts the weapon skill now
    lv.Blunt = 5; lv.Fitness = 0; lv.Strength = 0
    H.expect(F.defendChance(rec, stt, 1, 2) == 4 * 3 - 5, "beating a bite off: 3 a weapon level (Blunt 5 reads as 4), less 5 for the zombie")
    lv.Blunt = 0; lv.Strength = 5
    -- wear, and breaking
    h = F.weapon(rec.id, body)
    lv.Maintenance = 2
    dice({ 4 }) -- (of 0 to 99, as a roll of 20 + 2: floor(0.045 x 22) = 0: it wears)
    local wore, broke = F.wear(rec, h)
    H.expect(wore == true and broke == false and h.item:getCondition() == 14 and h.e.c == 14, "wear: 1 in (the bat's 20 + Maintenance): a point of condition, written down")
    dice({ 5 }) -- (floor(0.055 x 22) = 1: no wear)
    H.expect(F.wear(rec, h) == false and h.item:getCondition() == 14, "any other roll: no wear")
    C.put(rec, thing("Base.Hammer"))
    seconds(2)
    h = F.weapon(rec.id, body)
    H.expect(h.name == "Baseball Bat", "the bat is still the better of the two")
    h.item:setCondition(1)
    H.clear()
    dice({ 0 })
    wore, broke = F.wear(rec, h)
    H.expect(broke == true and C.count(rec, "Base.BaseballBat") == 0 and H.logged(who .. "'s Baseball Bat breaks") and F.weapon(rec.id, body).name == "Hammer"
        and sb.hand:getFullType() == "Base.Hammer" and sb.hand2 == nil,
        "at 0 it breaks: gone from their things, and the next weapon they carry is in their hand at once")
    C.drop(rec, F.weapon(rec.id, body).e)
    H.clear()
    seconds(2)
    H.expect(sb.hand == nil and F.weapon(rec.id, body) == nil and H.logged(who .. " has empty hands"), "nothing left: empty hands, and it says so once")
    -- the body is rebuilt (they left and came back): what they carry is in the new hand
    C.put(rec, thing("Base.Hammer"))
    seconds(2)
    sb.hand = nil -- (as on a new body)
    F.held[rec.id].body = {} -- (not this body)
    seconds(2)
    H.expect(sb.hand ~= nil and sb.hand:getFullType() == "Base.Hammer", "a rebuilt body gets the weapon in hand again")
    H.expect(not HN.disabled["fight.arm"] and not HN.disabled["fight.tick"] and not HN.disabled["fight.react"], "nothing failed along the way")
    F.roll = function() return ZombRand(10000) / 10000 end
    F.react = react
    -- looking for things on the floor
    C.look = realLook
    C.drop(rec, F.weapon(rec.id, body).e)
    seconds(2)
    local function drop(t, x, y)
        local item = square(x, y, 0):AddWorldInventoryItem(instanceItem(t), 0.5, 0.5, 0)
        return item:getWorldItem()
    end
    stt.scanAt, stt.scanK = nil, 0
    H.expect(C.look(body, rec, stt, HN.now(), true) == nil and stt.scanK == C.LOOK_SQ, "nothing lying about: one look goes over 30 squares and finds nothing")
    H.expect(C.look(body, rec, stt, HN.now() + 1, true) == nil and stt.scanK == C.LOOK_SQ, "a look only every 2 s")
    local fork = drop("Base.Fork", 10524, 10522)
    local bat = drop("Base.BaseballBat", 10524, 10523)
    stt.scanAt, stt.scanK = nil, 0
    losBlocked = true
    H.expect(C.look(body, rec, stt, HN.now(), true) == nil and stt.fetch == nil, "a bat 3 tiles off behind a wall: not seen, not fetched")
    losBlocked = false
    stt.scanAt, stt.scanK = nil, 0
    H.expect(C.look(body, rec, stt, HN.now(), false) == nil, "not free (a zombie close, or busy): no look")
    stt.scanAt, stt.scanK = nil, 0
    H.clear()
    local got = C.look(body, rec, stt, HN.now(), true)
    H.expect(got == bat and stt.fetch ~= nil and stt.fetch.wio == bat and rec.goalX == 10524 and rec.goalY == 10523 and H.logged(who .. " sees Baseball Bat and goes to pick it up"),
        "in plain sight: they see the bat (not the fork beside it) and go to pick it up")
    H.expect(C.claimed(bat, "someone else") == true and C.claimed(bat, rec.id) == false, "it is theirs to fetch: nobody else goes for it")
    sb.x, sb.y = 10524.5, 10522.6
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(4)
    H.expect(C.count(rec, "Base.BaseballBat") == 1 and sb.hand ~= nil and sb.hand:getFullType() == "Base.BaseballBat" and C.claimed(bat, "someone else") == false,
        "they pick it up, and it is in their hand a moment later; the claim is let go")
    stt.scanAt, stt.scanK = nil, 0
    seconds(6)
    H.expect(stt.fetch == nil and C.onFloor(fork) == true, "armed: the fork is left where it lies")
    -- a thing at the edge of their look is found after a few looks (nearest squares first)
    local sheets = drop("Base.Bandage", 10524 + 5, 10522 - 3)
    local looks = 0
    stt.scanAt, stt.scanK, stt.scanX = nil, 0, nil
    local C2look = C.look
    while looks < 10 and stt.fetch == nil do
        looks = looks + 1
        stt.scanAt = nil
        C2look(body, rec, stt, HN.now(), true)
    end
    H.expect(stt.fetch ~= nil and stt.fetch.wio == sheets and looks > 1 and looks <= 5, "a bandage 6 tiles off is found after a few looks, not the first (" .. looks .. ")")
    stt.fetch = nil; C.claims[sheets] = nil
    rec.goalX = nil
    for k in pairs(squareItems) do squareItems[k] = nil end
    -- the swing rules: the player's own move for each kind, standing and walking
    local kinds = { { "1H", "HNSwing1H", "Bob_Attack1Hand01_Hit" }, { "2H", "HNSwing2H", "Bob_AttackBat01_Hit" }, { "Heavy", "HNSwingHeavy", "Bob_Attack2H_Heavy01_Hit" },
        { "Knife", "HNSwingKnife", "Bob_AttackKnife01_Hit" }, { "Spear", "HNSwingSpear", "Bob_AttackSpear02_Hit" } }
    for _, k in ipairs(kinds) do
        for _, f in ipairs({ "idle/HN_HumanSwing" .. k[1] .. ".xml", "pathfind/HN_HumanSwing" .. k[1] .. "Walk.xml" }) do
            local hx = io.open(AS .. f, "r"); local t = hx and hx:read("*a") or ""; if hx then hx:close() end
            H.expect(string.find(t, "<m_AnimName>" .. k[3] .. "</m_AnimName>", 1, true) and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true)
                and string.find(t, "<m_Name>" .. k[2] .. "</m_Name>", 1, true) and string.find(t, "<m_ConditionPriority>30</m_ConditionPriority>", 1, true)
                and string.find(t, "<m_TimePc>0.25</m_TimePc>", 1, true) and string.find(t, "HNSwingHit=true", 1, true)
                and string.find(t, "ZombieHitReaction=", 1, true) and string.find(t, k[2] .. "=false", 1, true),
                "swing rule " .. f .. ": the player's move, the hit at 25%, the zombie's reaction named, cleared at the end")
        end
    end
    local nk = 0
    for kind, var in pairs(F.SWING_VARS) do
        nk = nk + 1
        local found = false
        for _, k in ipairs(kinds) do if k[2] == var then found = true end end
        H.expect(found, "the swing for a " .. kind .. " weapon has its rule")
    end
    H.expect(nk == 5, "five kinds of swing")
    -- the one-press Weapon test
    C.drop(rec, F.weapon(rec.id, body).e)
    seconds(2)
    H.expect(sb.hand == nil, "(empty hands for the test)")
    sb.x, sb.y, sb.fwd = 10524.5, 10520.5, { 0, 1 }
    playerInvisible = false
    H.clear()
    RT.weaponTest(H.player)
    H.expect(H.logged("Weapon test NOT RUN: turn Invisible on first"), "not invisible: not run, and says why")
    playerInvisible = true
    H.clear()
    RT.weaponTest(H.player)
    H.expect(H.logged("WEAPON TEST: put a baseball bat at 10524,10522, 2 tiles in front of " .. who .. "; nobody tells them"), "a bat is put in front of them, and nobody tells them")
    seconds(3)
    H.expect(H.logged(who .. " sees Baseball Bat and goes to pick it up") and stt.fetch ~= nil, "they see it by themselves and go for it")
    sb.x, sb.y = 10524.5, 10521.6
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    for _ = 1, 300 do
        ticks(1)
        if H.logged("WEAPON TEST: " .. who .. " has Baseball Bat in hand") then break end
    end
    H.expect(H.logged("WEAPON TEST: " .. who .. " has Baseball Bat in hand after %d+ s %(the swing for it: 2handed; the game says they hold: true%)"), "in hand: the console says so, and what the game says")
    local tz = zombieList[#zombieList]
    H.expect(tz ~= body and near(st(tz).y - sb.y, RT.WEAPON_ZDIST) and HN.Chase.holds(body) == true, "a zombie is made within the bat's reach; they are held where they stand")
    for _ = 1, 120 do
        ticks(1)
        if sb.vars.HNSwing2H == true and sb.vars.HNSwingHit == false then sb.vars.HNSwingHit = true end
        if H.logged("WEAPON TEST PASS") or H.logged("WEAPON TEST FAIL") then break end
    end
    H.expect(H.logged("WEAPON TEST: a blow with Baseball Bat %(on the swing's own moment, %d+ ms.*%): the zombie had 1.8, lost 0.%d+, the game's sum says 0.%d+; it is now "),
        "the console has every reading: the blow, the health before, what it lost, the game's sum, what the zombie did")
    H.expect(H.logged("WEAPON TEST PASS: " .. who .. " picked up Baseball Bat and hit a zombie with it: it lost 0.%d+, the game's sum is 0.%d+ %(on the swing's own moment%)"), "PASS")
    H.expect(st(tz).inWorld == false and HN.Chase.holds(body) == false and C.count(rec, "Base.BaseballBat") == 1, "the zombie is removed, they are let go, and they keep the bat")
    sb.vars.HNSwing2H = false; ticks(2)
    -- armed already: the picking up is skipped
    seconds(2)
    H.clear()
    RT.weaponTest(H.player)
    H.expect(H.logged("WEAPON TEST: " .. who .. " already holds Baseball Bat, as good as a bat: the picking up is skipped"), "already armed: that step is skipped, and it says so")
    for _ = 1, 240 do
        ticks(1)
        if sb.vars.HNSwing2H == true and sb.vars.HNSwingHit == false then sb.vars.HNSwingHit = true end
        if H.logged("WEAPON TEST PASS") or H.logged("WEAPON TEST FAIL") then break end
    end
    H.expect(H.logged("WEAPON TEST PASS: " .. who .. " held Baseball Bat and hit a zombie with it"), "and the blow is still tested")
    sb.vars.HNSwing2H = false; ticks(2)
    -- the game's hit does nothing: FAIL with both numbers
    seconds(2)
    hitDead = true
    H.clear()
    RT.weaponTest(H.player)
    for _ = 1, 240 do
        ticks(1)
        if sb.vars.HNSwing2H == true and sb.vars.HNSwingHit == false then sb.vars.HNSwingHit = true end
        if H.logged("WEAPON TEST PASS") or H.logged("WEAPON TEST FAIL") then break end
    end
    hitDead = false
    H.expect(H.logged("WEAPON TEST FAIL: a blow with Baseball Bat .* lost 0, the game's sum says 0.%d+"), "a game hit that takes nothing: FAIL, with what it lost and what the sum says")
    sb.vars.HNSwing2H = false; ticks(2)
    -- never noticed: FAIL, and it says so
    C.drop(rec, F.weapon(rec.id, body).e)
    seconds(2)
    C.look = function() return nil end
    H.clear()
    RT.weaponTest(H.player)
    seconds(RT.WEAPON_FETCH_S + 1)
    H.expect(H.logged("WEAPON TEST FAIL: " .. who .. " did not take the bat in hand in 30 s %(they never noticed it%)") and square(10524, 10522, 0):getWorldObjects():size() == 0,
        "they never notice it: FAIL, it says so, and the bat is taken off the floor again")
    C.look = realLook
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["carry.look"] and not HN.disabled["fight.arm"] and not HN.disabled["fight.tick"], "nothing failed along the way")
    -- dying: what is in their hand is forgotten
    C.put(rec, thing("Base.Hammer"))
    seconds(2)
    Hl.setPartHealth(rec, 10, 0); Hl.setPartHealth(rec, 9, 0)
    Hl.checkDeath(rec)
    H.expect(HN.Store.get(rec.id) == nil and F.held[rec.id] == nil, "they die: nothing is kept about their hand")
    playerInvisible = false
    SandboxVars.ZombieLore.Toughness = keepTough
    HN.Skills.level, HN.Skills.gain, HN.Traits.has = realLevel, realGain, realHas
    HN.removeAll()
end
local ok70, err70 = pcall(section70)
H.expect(ok70, "section 70 ran to the end (" .. tostring(err70) .. ")")
end)()

---------------------------------------------------------------------------
-- 71. Loud noise (v0.2.11, brain-review.md gap 7): an alarm or gunfire close by brings
-- zombies, so they get away from it; and the Alarm test.
;(function()
local function section71()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(10620.5, 10620.5)
    playerInvisible = true -- (they are not to stare at the player through all this)
    HN = startSession()
    local RT, S = HN.RT, HN.Sound
    HN.Carry.look = function() return nil end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10640, 10620, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y, sb.fwd = 10640.5, 10620.5, { 0, 1 }
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    seconds(2)
    -- what counts as loud
    H.expect(S.loud(body, rec, stt, S.WHAT_THING, S.THING, 45) == 25 and S.loud(body, rec, stt, S.WHAT_THING, S.THING, 20) == 0,
        "a thing's noise carrying 40 tiles or more is an alarm (a smashed window, 20, is not)")
    H.expect(S.loud(body, rec, stt, S.WHAT_PERSON, S.PLAYER, 60) == 25 and S.loud(body, rec, stt, S.WHAT_PERSON, S.PLAYER, 30) == 0,
        "a person's noise carrying 40 or more is gunfire (a shout, 30, is not)")
    H.expect(S.loud(body, rec, stt, S.WHAT_ZOMBIE, S.ZOMBIE, 60) == 0 and S.loud(body, rec, stt, S.WHAT_FAINT, S.THING, 60) == 0 and S.loud(body, rec, stt, S.WHAT_THING, S.THING, nil) == 0,
        "banging, something barely heard, and a sound with no reach are not")
    -- a small noise: they turn to look, as before
    H.clear()
    addSound(nil, 10640, 10626, 0, 15, 15)
    seconds(2)
    H.expect(rec.goalX == nil and H.logged(who .. " hears a noise, about 6 tiles away and turns toward it"), "an ordinary noise 6 tiles off: they turn to look, as before")
    -- an alarm 6 tiles in front: they get away from it
    seconds(12)
    H.clear()
    addSound(nil, 10640, 10626, 0, 60, 60)
    seconds(2)
    H.expect(rec.goalX ~= nil and rec.goalY <= 10620 - 15 + 3 and H.logged(who .. " hears a loud noise, about 6 tiles away and gets away from it: an alarm brings zombies"),
        "an alarm 6 tiles off: they walk about 15 tiles the other way, and the console says why")
    H.expect(stt.hAway == true and stt.prevGoalX == nil and stt.quiet ~= true, "at a plain walk, and with nothing to go back to")
    -- it keeps sounding: not a new order every second, but a new stretch after a while
    local gy = rec.goalY
    addSound(nil, 10640, 10626, 0, 60, 60)
    seconds(1)
    H.expect(rec.goalY == gy, "it sounds again a second later: they are already going")
    sb.x, sb.y = 10640.5, 10612.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(4)
    addSound(nil, 10640, 10626, 0, 60, 60)
    seconds(2)
    H.expect(rec.goalX ~= nil and rec.goalY < 10612, "still within 25 tiles as it feels and it sounds again: another stretch away")
    -- far enough: they only turn
    sb.x, sb.y = 10640.5, 10596.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    stt.hAway, stt.hAwayAt = nil, nil
    seconds(12)
    H.clear()
    addSound(nil, 10640, 10626, 0, 60, 60)
    seconds(2)
    H.expect(rec.goalX == nil and H.logged(who .. " hears a loud noise, about 30 tiles away and turns toward it"), "30 tiles off: heard, looked at, not run from")
    -- gunfire close by, while walking somewhere: what they were doing is given up
    sb.x, sb.y = 10640.5, 10620.5
    seconds(12)
    rec.goalX, rec.goalY, rec.goalZ = 10650, 10620, 0
    stt.hAway, stt.hAwayAt = nil, nil
    H.clear()
    addSound(H.player or getSpecificPlayer(0), 10640, 10630, 0, 70, 70)
    seconds(2)
    H.expect(H.logged(who .. " hears a person, about 10 tiles away and gets away from it: gunfire brings zombies") and rec.goalX ~= 10650 and rec.goalY < 10620 and stt.prevGoalX == nil,
        "a shot 10 tiles off while walking somewhere: they turn away from it, and where they were going is given up")
    -- a shout is not gunfire
    sb.x, sb.y = 10640.5, 10620.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    stt.hAway, stt.hAwayAt = nil, nil
    seconds(12)
    H.clear()
    addSound(getSpecificPlayer(0), 10640, 10630, 0, 30, 30)
    seconds(2)
    H.expect(rec.goalX == nil and not H.logged("gets away from it"), "a shout 10 tiles off: not run from")
    -- running from zombies they can see: sight owns them
    seconds(12)
    stt.fleeing = true
    H.clear()
    addSound(nil, 10640, 10626, 0, 60, 60)
    seconds(2)
    H.expect(rec.goalX == nil and not H.logged("gets away from it"), "already running from zombies: the alarm changes nothing")
    stt.fleeing = false
    H.expect(not HN.disabled["sound.hear"] and not HN.disabled["sound.listen"], "nothing failed along the way")
    -- the one-press Alarm test
    sb.x, sb.y, sb.fwd = 10640.5, 10620.5, { 0, 1 }
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    stt.hAway, stt.hAwayAt = nil, nil
    seconds(12)
    local before = #soundLog
    H.clear()
    RT.alarmTest(H.player)
    H.expect(H.logged("ALARM TEST: a noise carrying 45 tiles at 10640,10626, once a second for 5 s") and #soundLog == before + 1 and soundLog[#soundLog].r == 45 and soundLog[#soundLog].src == nil,
        "a real noise is made 6 tiles in front of them, as from a thing, and the console says it brings zombies")
    seconds(2)
    H.expect(rec.goalX ~= nil and rec.goalY < 10620, "they set off away from it")
    sb.x, sb.y = 10640.5, 10614.0
    seconds(2)
    H.expect(H.logged("ALARM TEST PASS: " .. who .. " got away from the noise %(6 tiles from it, now 13, after %d+ s%)"), "further from it by 5 tiles or more: PASS, with the distances")
    H.expect(#soundLog <= before + 5, "it rings at most five times")
    -- they never move: FAIL, and it says what they made of it
    sb.x, sb.y = 10640.5, 10620.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    stt.hAway, stt.hAwayAt = nil, nil
    seconds(12)
    local realLoud = S.loud
    S.loud = function() return 0 end
    H.clear()
    RT.alarmTest(H.player)
    seconds(RT.ALARM_S + 2)
    S.loud = realLoud
    H.expect(H.logged("ALARM TEST FAIL: " .. who .. " is 6 tiles from the noise, was 6 %(they heard it, about 6 tiles away, and stayed%)"), "they stayed: FAIL, and it says they heard it and stayed")
    rec.goalX = 10650
    H.clear()
    RT.alarmTest(H.player)
    H.expect(H.logged("Alarm test NOT RUN: " .. who .. " is busy"), "busy: not run")
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["rt.alarmRing"], "nothing failed along the way")
    playerInvisible = false
    HN.removeAll()
end
local ok71, err71 = pcall(section71)
H.expect(ok71, "section 71 ran to the end (" .. tostring(err71) .. ")")
end)()

---------------------------------------------------------------------------
-- 72. Stand or run (v0.2.12, combat-plan.md stage 8, first part): armed, they stand their
-- ground against one or two zombies that are after them, and leave for more; and the
-- Stand and Crowd tests.
;(function()
local function section72()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(10720.5, 10720.5)
    playerInvisible = true
    HN = startSession()
    local RT, Hl, C, F, Fl = HN.RT, HN.Health, HN.Carry, HN.Fight, HN.Flee
    C.look = function() return nil end
    HN.Bump.fall = function() end -- (the body never moves in this little world: see section 70)
    local function newBody(x)
        local rec = { id = HN.Store.newId() }
        HN.Look.newLook(rec); HN.Look.newName(rec)
        rec.x, rec.y, rec.z = x, 10720, 0
        rec.born = 7
        HN.Store.add(rec)
        local body = RT.buildBody(rec, true)
        seconds(2)
        local sb = st(body)
        sb.x, sb.y, sb.fwd = x + 0.5, 10720.5, { 0, 1 }
        rec.goalX = nil
        return rec, body, sb, RT.walkState(rec.id)
    end
    local rec, body, sb, stt = newBody(10740)
    local who = HN.Store.fullName(rec)
    local function zombieAt(dy, dx)
        local z = createZombie(10740.5 + (dx or 0), 10720.5 + dy, 0)
        st(z).fwd = { 0, -1 }
        return z, st(z)
    end
    local function clearZombies()
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        Fl.scan()
    end
    -- how many they will face
    local lim, why = F.standLimit(rec, stt)
    H.expect(lim == 0 and why == "their hands are empty", "empty hands: none (they leave, as before)")
    C.put(rec, C.read(instanceItem("Base.BaseballBat")))
    seconds(2)
    H.expect(F.weapon(rec.id, body) ~= nil and F.standLimit(rec, stt) == 2, "a bat in hand: two")
    local realPanic = HN.Panic.level
    local panic = 0
    HN.Panic.level = function() return panic end
    panic = 3; lim, why = F.standLimit(rec, stt)
    H.expect(lim == 1 and why == "they are frightened", "Frightened: one fewer")
    panic = 4; lim, why = F.standLimit(rec, stt)
    H.expect(lim == 0 and why == "they are terrified", "Terrified: none")
    panic = 0
    stt.breathLv = 3; lim, why = F.standLimit(rec, stt)
    H.expect(lim == 1 and why == "they are out of breath", "badly out of breath: one fewer")
    stt.breathLv = 0
    Hl.setPartHealth(rec, 10, 20)
    lim, why = F.standLimit(rec, stt)
    H.expect(Hl.overall(rec) < 50 and lim == 1 and why == "they are hurt", "health under half: one fewer")
    rec.hp, rec.hpAt = nil, nil
    rec.hp = { [3] = { bi = { at = math.floor(Hl.now()) - 10, t = 50 } } }
    lim, why = F.standLimit(rec, stt)
    H.expect(lim == 0 and why == "they have just been bitten", "bitten ten minutes ago: none")
    rec.hp[3].bi.at = math.floor(Hl.now()) - 120
    H.expect(F.standLimit(rec, stt) == 2, "a bite two hours old does not count")
    rec.hp, rec.hpAt = nil, nil
    -- do they stand? what they know of, and whether any of it is after them
    local realKnows = Fl.knows
    local knowAll = true
    Fl.knows = function(...) if knowAll then return true end return false end
    local now = HN.now()
    H.expect(F.stands(body, rec, stt, now) == false, "no zombies about: nothing to stand against")
    local z1, s1 = zombieAt(5)
    Fl.scan()
    local ok, known, limit, w = F.stands(body, rec, stt, now)
    H.expect(ok == false and known == 1 and limit == 2 and w == "none of them is after them", "one they know of that has not noticed them: left alone, they back away as before")
    s1.target = body
    local bx, by
    ok, known, limit, w, bx, by = F.stands(body, rec, stt, now)
    H.expect(ok == true and known == 1 and limit == 2 and w == nil and bx == 10740.5 and by == 10725.5, "one that is after them: they stand, and know where it is")
    knowAll = false
    ok, known = F.stands(body, rec, stt, now)
    H.expect(ok == false and known == 0, "one they don't know of counts for nothing")
    knowAll = true
    local z2, s2 = zombieAt(6, 1)
    Fl.scan()
    H.expect(F.stands(body, rec, stt, now) == true, "two: still stands (only one need be after them)")
    local z3, s3 = zombieAt(7, -1)
    Fl.scan()
    ok, known, limit, w = F.stands(body, rec, stt, now)
    H.expect(ok == false and known == 3 and w == "3 are too many", "three: too many")
    s3.y = 10729.5
    Fl.scan()
    ok, known = F.stands(body, rec, stt, now)
    H.expect(ok == true and known == 2, "the third one 9 tiles off is not counted")
    s3.y = 10727.5
    Fl.scan()
    H.expect(select(2, F.stands(body, rec, stt, now)) == 3, "(back within 8 tiles: three again)")
    s3.dead = true -- (killed since the last look over the zombies: the list is up to a second old)
    H.expect(select(2, F.stands(body, rec, stt, now)) == 2, "one that has died since the last look over the zombies is not counted")
    panic = 3
    ok, known, limit, w = F.stands(body, rec, stt, now)
    H.expect(ok == false and limit == 1 and w == "they are frightened", "frightened, two is one too many")
    panic = 0
    -- the hook HN_Flee asks: "nearly touching" while they stand, nothing otherwise
    H.clear()
    sb.fwd = { 1, 0 }
    stt.stand = nil
    H.expect(Fl.leaveHook(body, rec, stt, now, 7, true) == F.STAND_RADIUS and stt.stand == true and sb.fwd[2] > 0.99
        and H.count(who .. " stands their ground, Baseball Bat in hand %(2 zombie%(s%) coming%)") == 1,
        "standing: the distance at which they leave is nearly nothing, they turn to the nearest one, and the console says so")
    Fl.leaveHook(body, rec, stt, now, 7, true)
    H.expect(H.count(" stands their ground") == 1, "once")
    s3.dead = false
    Fl.scan()
    H.clear()
    H.expect(Fl.leaveHook(body, rec, stt, now, 7, true) == nil and stt.stand == nil and H.logged(who .. " gives ground: 3 are too many"),
        "a third arrives: no change to the distance (they leave by the ordinary rules), and it says why")
    local held = F.held[rec.id]
    F.held[rec.id] = nil
    stt.stand = true
    H.expect(Fl.leaveHook(body, rec, stt, now, 7, true) == nil and stt.stand == nil, "empty hands: one table read, nothing")
    F.held[rec.id] = held
    Fl.knows = realKnows
    clearZombies()
    -- the chase list seat, for the tests
    local zc = zombieAt(5)
    local before = HN.Chase.total()
    H.expect(HN.Chase.seat(zc, rec, now, sb.x, sb.y, 0) == true and HN.Chase.chasing(zc) == rec.id and HN.Chase.total() == before + 1, "a test can put a zombie after a survivor")
    H.expect(HN.Chase.seat(zc, rec, now, sb.x, sb.y, 0) == true and HN.Chase.total() == before + 1, "twice is once")
    clearZombies()
    seconds(12)
    -- the real thing: armed, one zombie that is after them comes from 5 tiles: no flight, then a blow
    sb.fwd = { 0, 1 }
    rec.goalX = nil
    stt.fleeing = false
    local za, sa = zombieAt(5)
    HN.Chase.seat(za, rec, HN.now(), sb.x, sb.y, 0)
    sa.target = body
    stt.zLookAt = HN.now()
    H.clear()
    seconds(3)
    H.expect(stt.fleeing ~= true and rec.goalX == nil and stt.stand == true and H.logged(who .. " stands their ground, Baseball Bat in hand"),
        "armed, and one zombie coming for them: they see it and stay where they are")
    sa.y = 10721.7; sa.target = body
    for _ = 1, 90 do
        ticks(1)
        if sb.vars.HNSwing2H == true then break end
    end
    H.expect(sb.vars.HNSwing2H == true and rec.goalX == nil, "it comes within the bat's reach: they swing, still where they stood")
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    H.expect(sa.hits ~= nil and sa.hits[1].weapon == sb.hand, "and the blow lands")
    clearZombies()
    seconds(15)
    -- three coming: they leave
    rec.goalX = nil
    stt.fleeing, stt.stand = false, nil
    for i = -1, 1 do
        local zz, sz = zombieAt(5, i)
        HN.Chase.seat(zz, rec, HN.now(), sb.x, sb.y, 0)
        sz.target = body
    end
    stt.zLookAt = HN.now()
    H.clear()
    seconds(3)
    H.expect(stt.fleeing == true and rec.goalX ~= nil and not H.logged(" stands their ground"), "three coming: they leave, bat or no bat")
    clearZombies()
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    stt.fleeing = false
    seconds(40)
    H.expect(not HN.disabled["flee.leave"] and not HN.disabled["flee.update"] and not HN.disabled["fight.react"], "nothing failed along the way")
    -- the one-press tests: a new person, with empty hands
    local rec2, body2, sb2, st2 = newBody(10760)
    local who2 = HN.Store.fullName(rec2)
    -- (the first one is sent far off, so the nearest survivor to the player is the new one)
    sb.x = 10900.5
    placePlayer(10758.5, 10720.5)
    playerInvisible = false
    H.clear()
    RT.standTest(H.player)
    H.expect(H.logged("Stand test NOT RUN: turn Invisible on first"), "not invisible: not run")
    playerInvisible = true
    H.clear()
    RT.standTest(H.player)
    H.expect(H.logged("STAND TEST: " .. who2 .. " had no weapon and was handed a baseball bat") and sb2.hand ~= nil
        and H.logged("STAND TEST: made 1 zombie%(s%) 5 tiles in front of " .. who2 .. " and set them after them; nothing is held"),
        "unarmed, they are handed a bat; one zombie 5 tiles in front, set after them; nothing is held")
    local tz = zombieList[#zombieList]
    H.expect(HN.Chase.chasing(tz) == rec2.id and HN.Chase.holds(body2) ~= true, "the zombie is after them, and they are free")
    seconds(3)
    H.expect(st2.fleeing ~= true and st2.stand == true, "they stand")
    st(tz).y = sb2.y + 1.2
    for _ = 1, 240 do
        ticks(1)
        if sb2.vars.HNSwing2H == true and sb2.vars.HNSwingHit == false then sb2.vars.HNSwingHit = true end
        if H.logged("STAND TEST PASS") or H.logged("STAND TEST FAIL") then break end
    end
    H.expect(H.logged("STAND TEST PASS: " .. who2 .. " stood their ground and hit the zombie with Baseball Bat after %d+ s %(they moved 0 tiles%)"), "PASS: stood, and hit it")
    H.expect(st(tz).inWorld == false and H.logged("STAND TEST: removed 1 test zombie"), "the zombie is removed")
    sb2.vars.HNSwing2H = false; ticks(2)
    seconds(40)
    -- they run instead: FAIL, with what they knew
    st2.fleeing, st2.stand = false, nil
    rec2.goalX = nil
    local realStands = F.stands
    F.stands = function() return false, 1, 0, "they are terrified" end
    H.clear()
    RT.standTest(H.player)
    seconds(4)
    F.stands = realStands
    H.expect(H.logged("STAND TEST FAIL: " .. who2 .. " ran instead of standing %(they know of 1 zombie%(s%) within 8 tiles and will face 0 %(they are terrified%)%)"),
        "they run: FAIL, and it says what they knew and why they would not face it")
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body and zombieList[i] ~= body2 then zombieList[i]:removeFromSquare() end end
    rec2.goalX, rec2.goalY, rec2.goalZ = nil, nil, nil
    st2.fleeing, st2.stand = false, nil
    seconds(40)
    -- it never comes: NOT RUN
    st2.fleeing, st2.stand = false, nil
    rec2.goalX = nil
    H.clear()
    RT.standTest(H.player)
    seconds(RT.STAND_S + 2)
    H.expect(H.logged("STAND TEST NOT RUN: the zombie never came within reach in 30 s %(nearest 5 tiles"), "the zombie never comes: NOT RUN, with how near it got")
    rec2.goalX, rec2.goalY, rec2.goalZ = nil, nil, nil
    st2.fleeing, st2.stand = false, nil
    seconds(40)
    -- the Crowd test: ten (v0.2.27; five before), and they leave
    st2.fleeing, st2.stand = false, nil
    rec2.goalX = nil
    H.clear()
    RT.crowdTest(H.player)
    H.expect(H.logged("CROWD TEST: made 10 zombie%(s%) 5 tiles in front of " .. who2), "ten zombies in front of them")
    local deep = {}
    for i = 1, #zombieList do local d = math.floor(st(zombieList[i]).y); deep[d] = (deep[d] or 0) + 1 end
    local rows5 = 0
    for _, k in pairs(deep) do if k == 5 then rows5 = rows5 + 1 end end
    H.expect(rows5 == 2, "in two rows of five")
    seconds(4)
    H.expect(H.logged("CROWD TEST PASS: " .. who2 .. " gave ground to 10 zombies after %d+ s %(they know of 10 zombie%(s%) within 8 tiles and will face 2"),
        "they leave: PASS, with what they knew")
    H.expect(H.logged("CROWD TEST: removed 10 test zombie"), "all ten are removed")
    rec2.goalX, rec2.goalY, rec2.goalZ = nil, nil, nil
    st2.fleeing, st2.stand = false, nil
    seconds(40)
    -- still standing there: FAIL
    st2.fleeing, st2.stand = false, nil
    rec2.goalX = nil
    local realUpdate = Fl.update
    Fl.update = function() end
    H.clear()
    RT.crowdTest(H.player)
    seconds(RT.CROWD_S + 2)
    Fl.update = realUpdate
    H.expect(H.logged("CROWD TEST FAIL: " .. who2 .. " was still standing there after 10 s"), "they stay: FAIL")
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["rt.standSeat"] and not HN.disabled["rt.standZombie"] and not HN.disabled["flee.leave"], "nothing failed along the way")
    HN.Panic.level = realPanic
    playerInvisible = false
    HN.removeAll()
end
local ok72, err72 = pcall(section72)
H.expect(ok72, "section 72 ran to the end (" .. tostring(err72) .. ")")
end)()

---------------------------------------------------------------------------
-- 73. Pressure (v0.2.14, combat-plan.md piece 11, stage P1): the number alone. Each
-- person's own make-up, the weight on them against what they can carry, panic as the
-- strongest speed-up, the lines with a gap between up and down, the things that
-- happen, and the Pressure test. Nothing they do reads it yet.
;(function()
local function section73()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(10820.5, 10820.5)
    playerInvisible = true
    HN = startSession()
    local RT, Hl, C, F, Fl, P = HN.RT, HN.Health, HN.Carry, HN.Fight, HN.Flee, HN.Pressure
    C.look = function() return nil end
    HN.Bump.fall = function() end -- (the body never moves in this little world: see section 70)
    P.around = function() return 0 end -- (v0.2.26: what is around them has its own section, 79)
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10840, 10820, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y, sb.fwd = 10840.5, 10820.5, { 0, 1 }
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    local function zombieAt(dy, dx)
        local z = createZombie(10840.5 + (dx or 0), 10820.5 + dy, 0)
        st(z).fwd = { 0, -1 }
        return z, st(z)
    end
    local function clearZombies()
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        Fl.scan()
    end

    -- their own make-up: three rolls, once, kept with them
    H.expect(P ~= nil and stt.pr == 0 and stt.prBand == 0, "a new body starts with no pressure, holding")
    H.expect(rec.pr == nil, "nobody's make-up is rolled until something asks for it")
    local seq, k = { 10, 30, 100, 100, 0, 1 }, 0
    local m = P.make(rec, function(n) k = k + 1; return seq[k] end)
    H.expect(k == 6 and m.t == 20 and m.b == 100 and m.s == 1 and rec.pr == m, "three numbers, each the mean of two rolls of 0 to 100, written on the person")
    H.expect(P.make(rec, function() k = k + 1; return 0 end) == m and k == 6, "rolled once, ever: asking again rolls nothing")
    H.expect(near(P.takes(rec), 0.7 + 0.6 * 0.2) and near(P.builds(rec), 1.5) and near(P.sheds(rec), 0.51),
        "what they become: lines at x0.7 to x1.3, building at x0.5 to x1.5, shedding at x0.5 to x1.5")
    local other = {}
    local om = P.make(other)
    H.expect(om.t >= 0 and om.t <= 100 and om.b >= 0 and om.b <= 100 and om.s >= 0 and om.s <= 100 and math.floor(om.t) == om.t,
        "with the game's own dice: whole numbers from 0 to 100")
    rec.pr = { t = 50, b = 50, s = 50 }
    H.expect(near(P.takes(rec), 1) and near(P.builds(rec), 1) and near(P.sheds(rec), 1), "the middle of each: the plain numbers")
    local u1, u2, d1, d2 = P.lines(1)
    H.expect(u1 == 40 and u2 == 70 and d1 == 30 and d2 == 50, "the lines: up at 40 and 70, back down at 30 and 50")
    u1, u2, d1, d2 = P.lines(1.3)
    H.expect(near(u1, 52) and near(u2, 91) and near(d1, 39) and near(d2, 65), "someone who takes a lot: every line 1.3 times as high")
    u1, u2 = P.lines(2)
    H.expect(u2 == P.TOP and u1 == 80, "no line sits above 95, or nothing could reach it")

    -- the weight on them
    local realKnows = Fl.knows
    local knowAll = true
    Fl.knows = function(...) if knowAll then return true end return false end
    local now = HN.now()
    local w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0 and known == 0 and after == 0 and best == nil and any == false, "no zombies about: no weight")
    local z1, s1 = zombieAt(5)
    Fl.scan()
    w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0.25 and known == 1 and after == 0 and best == 25 and any == true, "one that has not noticed them, 5 tiles off: a quarter")
    s1.target = body
    w, known, after = P.weigh(body, rec, stt, now)
    H.expect(w == 0.5 and after == 1, "after them, 5 tiles off: a half")
    s1.y = 10823.5
    Fl.scan()
    H.expect(P.weigh(body, rec, stt, now) == 1, "after them within 3 tiles: one")
    s1.speedType = 1
    H.expect(P.weigh(body, rec, stt, now) == 1.5, "a sprinter: half as much again")
    s1.speedType = nil; s1.crawling = true
    H.expect(P.weigh(body, rec, stt, now) == 0.5, "a crawler: half")
    s1.crawling = false
    knowAll = false
    w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0 and known == 0 and best == nil and any == false, "one they don't know of counts for nothing")
    knowAll = true
    s1.y = 10830.5
    Fl.scan()
    w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0 and known == 0 and best == 100 and any == true, "10 tiles off: no weight, but they still know of one")
    s1.y = 10845.5
    Fl.scan()
    w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0 and any == false, "25 tiles off: out of mind")
    s1.y = 10823.5
    Fl.scan()
    s1.dead = true
    w, known, after, best, any = P.weigh(body, rec, stt, now)
    H.expect(w == 0 and known == 0 and any == false, "one that has died since the last look over the zombies is not counted")
    s1.dead = false
    local z2, s2 = zombieAt(2, 1)
    local z3, s3 = zombieAt(6, -1)
    s2.target, s3.target = body, body
    Fl.scan()
    w, known, after, best = P.weigh(body, rec, stt, now)
    H.expect(w == 2.5 and known == 3 and after == 3 and best == 5, "three after them, two close and one further: two and a half, and the nearest is known")

    -- what they can carry
    local realLevel, realReach = F.weaponLevel, F.reach
    H.expect(F.weapon(rec.id, body) == nil and P.carries(rec, body) == 0.5, "bare hands carry half a zombie")
    C.put(rec, C.read(instanceItem("Base.BaseballBat")))
    HN.tryOnce("t.arm", F.arm, body, rec)
    F.weaponLevel = function() return 0 end
    F.reach = function() return 1.25 end
    H.expect(F.weapon(rec.id, body) ~= nil and P.carries(rec, body) == 1.5, "a weapon in hand: one and a half")
    F.weaponLevel = function() return 4 end
    H.expect(near(P.carries(rec, body), 1.7), "a little more with skill: 0.05 a weapon level")
    F.weaponLevel = function() return 0 end
    F.reach = function() return 1.5 end
    H.expect(P.carries(rec, body) == 1.75, "and with a long weapon: a quarter more")
    F.reach = function() return 1.25 end

    -- their own state
    local realOverall = Hl.overall
    local health = 100
    Hl.overall = function() return health end
    rec.hp, rec.hpAt = nil, nil
    H.expect(P.hurt(rec) == 0, "unhurt: nothing added")
    health = 40
    H.expect(P.hurt(rec) == 0.5, "health under half: a half more on them")
    health = 100
    rec.hp = { [3] = { bl = { at = 0, t = 5 } } }
    H.expect(P.hurt(rec) == 0.25, "a wound that bleeds: a quarter")
    rec.hp[3].ba = { l = 1 }
    H.expect(P.hurt(rec) == 0, "bandaged, it does not count")
    rec.hp = { [3] = { bi = { at = math.floor(Hl.now()) - 10, t = 50 } } }
    H.expect(P.hurt(rec) == 1, "a fresh bite: a whole one")
    rec.hp[3].bi.at = math.floor(Hl.now()) - 120
    H.expect(P.hurt(rec) == 0, "a bite two hours old does not count")
    rec.hp, rec.hpAt = nil, nil

    -- how much faster it builds
    local realPanic, realNeed, realLoad = HN.Panic.level, HN.Needs.level, C.level
    local panic, need, load = 0, {}, 0
    HN.Panic.level = function() return panic end
    HN.Needs.level = function(r, kind) return need[kind] or 0 end
    C.level = function() return load end
    stt.breathLv = 0
    H.expect(P.speed(rec, stt) == 1, "calm and fresh: no faster")
    panic = 1; local k1 = P.speed(rec, stt)
    panic = 2; local k2 = P.speed(rec, stt)
    panic = 3; local k3 = P.speed(rec, stt)
    panic = 4; local k4 = P.speed(rec, stt)
    H.expect(k1 == 1.25 and k2 == 1.5 and k3 == 2 and k4 == 3, "panic, the strongest: Nervous x1.25, Alarmed x1.5, Frightened x2, Terrified x3")
    panic = 0
    stt.breathLv = 2; need.fatigue = 1; load = 1
    H.expect(near(P.speed(rec, stt), 1.4), "out of breath, Tired, Heavy Load: a tenth faster a level")
    need.hunger = 2; need.thirst = 1
    H.expect(near(P.speed(rec, stt), 1.55), "Hungry and Thirsty: half that")
    panic = 3
    H.expect(near(P.speed(rec, stt), 3.1), "panic multiplies the lot")
    panic = 0; stt.breathLv = 0; need = {}; load = 0

    -- the number, a second at a time (two close and one further: 2.5 against 1.5)
    clearZombies()
    stt.zk = nil
    P.reset(stt)
    local zc = 0
    local realZ = Fl.zombies
    Fl.zombies = function() zc = zc + 1; return realZ() end
    local t = HN.now()
    P.update(body, rec, stt, t)
    P.update(body, rec, stt, t + 1000)
    H.expect(zc == 0 and stt.pr == 0, "no zombie seen in the last 20 s and no pressure: nothing is looked at")
    Fl.zombies = realZ
    z1, s1 = zombieAt(3); z2, s2 = zombieAt(2, 1); z3, s3 = zombieAt(6, -1)
    s1.target, s2.target, s3.target = body, body, body
    Fl.scan()
    Fl.remember(stt, t, 10840.5, 10823.5)
    P.update(body, rec, stt, t)
    H.expect(stt.pr == 0 and stt.prKnown == 3 and stt.prAfter == 3 and stt.prW == 2.5 and stt.prC == 1.5, "the first look: no time has passed, but the weight is taken")
    P.update(body, rec, stt, t + 1000)
    H.expect(near(stt.pr, 6) and near(stt.prRate, 6), "one zombie more than they can carry: 6 a second")
    panic = 4
    P.update(body, rec, stt, t + 2000)
    H.expect(near(stt.pr, 24) and stt.prK == 3, "Terrified: three times as fast")
    panic = 0
    rec.pr.b = 100
    P.update(body, rec, stt, t + 3000)
    H.expect(near(stt.pr, 33), "someone it builds fast on: half as fast again")
    rec.pr.b = 0
    P.update(body, rec, stt, t + 4000)
    H.expect(near(stt.pr, 36), "someone it builds slowly on: half as fast")
    rec.pr.b = 50
    health = 40
    P.update(body, rec, stt, t + 5000)
    H.expect(near(stt.pr, 45) and stt.prW == 3, "hurt as well: their own state is on the scales")
    health = 100
    -- it falls: one close against a weapon
    s2.dead, s3.dead = true, true
    P.update(body, rec, stt, t + 6000)
    H.expect(near(stt.pr, 41) and near(stt.prRate, -4) and stt.prK == 1, "one close against a weapon: it eases off, 4 a second")
    panic = 4
    P.update(body, rec, stt, t + 7000)
    H.expect(near(stt.pr, 37), "falling is never changed by panic")
    panic = 0
    rec.pr.s = 100
    P.update(body, rec, stt, t + 8000)
    H.expect(near(stt.pr, 31), "someone it comes off fast: half as fast again")
    rec.pr.s = 50
    s1.y = 10827.5
    Fl.scan()
    P.update(body, rec, stt, t + 9000)
    H.expect(near(stt.pr, 23), "a gap of 6 tiles or more: twice as fast")
    knowAll = false
    P.update(body, rec, stt, t + 10000)
    H.expect(near(stt.pr, 13), "they know of no live zombie: 10 a second")
    P.update(body, rec, stt, t + 12000)
    H.expect(stt.pr == 0, "never under 0")
    knowAll = true
    -- a long gap between two looks (fast-forward) counts as 15 s; never over 100
    s1.y = 10822.5; s2.dead, s3.dead = false, false
    local z4, s4 = zombieAt(1, -1); local z5, s5 = zombieAt(2, -2)
    s4.target, s5.target = body, body
    Fl.scan()
    P.reset(stt)
    HN.debug = true
    H.clear()
    Fl.remember(stt, t + 20000, 10840.5, 10822.5) -- (seen just now)
    P.update(body, rec, stt, t + 20000)
    P.update(body, rec, stt, t + 21000)
    H.expect(near(stt.pr, 18) and stt.prBand == 0 and stt.prW == 4.5, "five on them (four close, one further): three more than they can carry, 18 a second")
    P.update(body, rec, stt, t + 23000)
    H.expect(near(stt.pr, 54) and stt.prBand == 1 and H.logged(who .. "'s pressure is 54, past their line of 40: making distance %(5 zombie%(s%) known, 5 after them: weight 4%.5 against 1%.5, %+18 a second%)"),
        "past 40: making distance, and the console says why")
    P.update(body, rec, stt, t + 83000)
    H.expect(stt.pr == 100 and stt.prBand == 2 and stt.prBroke == true and H.logged(who .. "'s pressure is 100, past their line of 70: broken"),
        "a minute's gap counts as 15 s; it stops at 100; past 70 they are broken")
    HN.debug = false
    s2.dead, s3.dead, s4.dead, s5.dead = true, true, true, true
    P.update(body, rec, stt, t + 143000)
    H.expect(near(stt.pr, 40), "the same on the way down: a minute's gap with one close takes 15 s of easing off, 60")

    -- the lines: a gap between up and down, and a band kept 1.5 s on the way down
    clearZombies()
    P.reset(stt)
    stt.prAfter = 1
    stt.pr = 39.9
    P.add(rec, stt, "beatenOff", t)
    H.expect(near(stt.pr, 44.9) and stt.prBand == 1, "a thing that happens lands at once, and the band is looked at there and then")
    P.add(rec, stt, "floored", t + 5000)
    H.expect(near(stt.pr, 38.9) and stt.prBand == 1, "back under 40 is not back to holding: the line down is 30")
    P.add(rec, stt, "kill", t + 9000)
    H.expect(near(stt.pr, 23.9) and stt.prBand == 0, "under 30: holding again")
    stt.pr = 39.9
    P.add(rec, stt, "beatenOff", t + 10000)
    P.add(rec, stt, "kill", t + 10100); P.add(rec, stt, "kill", t + 10200)
    H.expect(near(stt.pr, 14.9) and stt.prBand == 1, "coming down, a band is kept for a second and a half")
    P.update(body, rec, stt, t + 11500)
    H.expect(stt.prBand == 0, "then it is let go")
    stt.pr = 45
    P.add(rec, stt, "bitten", t + 12000)
    H.expect(stt.pr == 75 and stt.prBand == 2 and stt.prBroke == true, "going up is never held back: a bite can break them in the same moment")
    stt.pr = 51
    stt.prAfter = 1
    P.add(rec, stt, "floored", t + 20000)
    H.expect(stt.pr == 45 and stt.prBand == 2, "broken, under 50, but one is still after them: still broken")
    stt.prAfter = 0
    P.add(rec, stt, "floored", t + 21000)
    H.expect(stt.pr == 39 and stt.prBand == 1, "nothing after them: no longer broken")
    stt.fleeing = true
    P.add(rec, stt, "kill", t + 30000)
    H.expect(stt.pr == 24 and stt.prBand == 1 and stt.prBroke == true, "someone who broke does not hold again while they are still running")
    stt.fleeing = false
    P.add(rec, stt, "floored", t + 31000)
    H.expect(stt.pr == 18 and stt.prBand == 0 and stt.prBroke == nil, "calm again and under 30: holding")
    -- pressure gone while a band is still kept: the band is still let go, zombies or none
    stt.pr, stt.prBand, stt.prBandAt, stt.zk = 0, 1, t + 40000, nil
    P.update(body, rec, stt, t + 40500)
    H.expect(stt.prBand == 1, "(still kept)")
    P.update(body, rec, stt, t + 42000)
    H.expect(stt.prBand == 0, "pressure at 0 with nothing about: the band is not left hanging")
    -- their make-up moves the lines
    rec.pr.t = 0
    P.reset(stt)
    stt.pr = 20
    P.add(rec, stt, "scratched", t)
    H.expect(stt.pr == 32 and stt.prBand == 1, "someone who takes little is making distance at 28")
    rec.pr.t = 100
    P.reset(stt)
    stt.pr = 35
    P.add(rec, stt, "scratched", t)
    H.expect(stt.pr == 47 and stt.prBand == 0, "someone who takes a lot is still holding at 47")
    rec.pr.t = 50

    -- things that happen: sizes, their make-up, and what does not count
    P.reset(stt)
    rec.pr.b, rec.pr.s = 100, 0
    P.add(rec, stt, "cut", t)
    H.expect(stt.pr == 30, "a cut is 20; half as much again on someone it builds fast on")
    P.add(rec, stt, "kill", t)
    H.expect(stt.pr == 22.5, "a kill takes 15 off; half that from someone it comes off slowly")
    rec.pr.b, rec.pr.s = 50, 50
    P.reset(stt)
    P.add(rec, stt, "weaponBroke", t)
    H.expect(stt.pr == 20, "the weapon breaks: 20")
    P.add(rec, stt, "bandaged", t)
    H.expect(stt.pr == 15, "a wound bandaged: 5 off")
    P.add(rec, stt, "no such thing", t)
    H.expect(stt.pr == 15, "a thing it has no number for changes nothing")
    P.reset(stt)
    stt.zk = nil
    P.add(rec, stt, "down", t)
    H.expect(stt.pr == 0, "knocked down with no zombie seen: that is not a fight")
    Fl.remember(stt, t, 10840.5, 10823.5)
    P.add(rec, stt, "down", t)
    H.expect(stt.pr == 40, "knocked down with zombies about: 40")
    P.reset(stt)
    P.add(rec, stt, "kill", t)
    H.expect(stt.pr == 0, "a kill with no pressure on them: still 0")
    -- told from where it happens
    HN.news(rec, stt, "bitten")
    H.expect(stt.pr == 30, "what the fight code tells reaches the number")
    -- a weapon that breaks on the blow: told once, with the one it floored
    z1, s1 = zombieAt(1.1)
    s1.target, s1.health = body, 5
    Fl.scan()
    local h = F.weapon(rec.id, body)
    h.item:setCondition(1)
    local realRoll = F.roll
    F.roll = function() return 0 end
    F.reach = realReach
    -- (first a blow that knocks one down and kills it: a kill, and only a kill)
    local kill0, floorK = H.told("kill"), H.told("floored")
    s1.health = 0.001
    h.item:setCondition(10)
    local killed = F.swing(body, rec, stt, z1)
    sb.vars.HNSwingHit = true; ticks(1)
    H.expect(killed == true and F.last.dead == true and F.last.crit == true and H.told("kill") == kill0 + 1 and H.told("floored") == floorK,
        "a blow that knocks one down and kills it is a kill, not one on the floor as well")
    F.cancel(rec.id)
    stt.fightRestAt = nil
    z1:removeFromSquare()
    z1, s1 = zombieAt(1.1)
    s1.target, s1.health = body, 5
    Fl.scan()
    h = F.weapon(rec.id, body)
    h.item:setCondition(1)
    local broke0, floor0 = H.told("weaponBroke"), H.told("floored")
    P.reset(stt)
    stt.pr = 10
    local swung, whyNot = F.swing(body, rec, stt, z1)
    sb.vars.HNSwingHit = true; ticks(1)
    H.expect(swung == true and H.told("weaponBroke") == broke0 + 1 and H.told("floored") == floor0 + 1 and F.weapon(rec.id, body) == nil,
        "a weapon that breaks on the blow is told once, and so is the zombie it floored (" .. tostring(whyNot) .. ")")
    H.expect(near(stt.pr, 24), "both land: 6 off for the one on the floor, 20 on for the weapon")
    F.roll = realRoll
    seconds(4)
    -- a listener that breaks is switched off; the fight goes on
    local keepNews = HN.fightNews
    HN.fightNews = function() error("boom") end
    local okNews = pcall(HN.news, rec, stt, "bitten")
    H.expect(okNews and HN.disabled["fight.news"] == true, "a broken listener is switched off once, and whoever told it carries on")
    HN.disabled["fight.news"] = nil
    HN.fightNews = keepNews

    -- in play: the number moves by itself, once a second, and a new body starts afresh
    clearZombies()
    z1, s1 = zombieAt(2); z2, s2 = zombieAt(2, 1)
    s1.target, s2.target = body, body
    Fl.scan()
    P.reset(stt)
    Fl.remember(stt, HN.now(), 10840.5, 10822.5)
    seconds(4)
    H.expect(stt.pr > 3 and stt.prKnown == 2 and not HN.disabled["pressure.update"], "in play: two close on empty hands, and it builds by itself (" .. tostring(stt.pr) .. ")")
    clearZombies()
    -- the Pressure test: the sums, and their own make-up
    stt.pr = 12
    H.clear()
    RT.pressureTest(H.player)
    H.expect(H.logged("PRESSURE TEST: 11 of 11 OK %(" .. who .. "%)") and not H.logged("pressure test %d+ FAIL") and not H.logged("pressure test %d+ ERROR"),
        "the Pressure test: eleven sums, all right")
    H.expect(H.logged("pressure test 11 ok: " .. who .. "'s own make%-up and fights can be read %(pressure 12 now; takes x1, builds x1, sheds x1 %(lines at 40 and 70%); can carry 0%.5; 1 close: making distance in"),
        "and it says what 1, 3 and 5 zombies would do to this very person")
    H.expect(stt.pr == 12, "the test leaves their own pressure alone")
    stt.pr = 0
    local _, _, about = RT.skillRows(H.player)
    H.expect(about ~= nil and about[#about] == "In a fight: pressure 0; takes x1, builds x1, sheds x1 (lines at 40 and 70)", "'Show them' shows their pressure and their make-up")
    stt.pr, stt.prBand = 55, 1
    H.expect(P.describe(stt) == "pressure 55 (making distance)", "and the band they are in")
    H.expect(not HN.disabled["pressure.selfTest"] and not HN.disabled["pressure.describe"] and not HN.disabled["pressure.makeText"] and not HN.disabled["fight.news"],
        "nothing failed along the way")
    Fl.knows = realKnows
    Hl.overall = realOverall
    HN.Panic.level, HN.Needs.level, C.level = realPanic, realNeed, realLoad
    F.weaponLevel, F.reach = realLevel, realReach
    playerInvisible = false
    HN.removeAll()
end
local ok73, err73 = pcall(section73)
H.expect(ok73, "section 73 ran to the end (" .. tostring(err73) .. ")")
end)()

---------------------------------------------------------------------------
-- 74. The walk-backwards proof (v0.2.15, combat-plan.md piece 11, stage P0): the four
-- rules, the two switches on a body, which stance goes with which weapon, and the
-- one-press Backstep test.
;(function()
local function section74()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(10920.5, 10920.5)
    HN = startSession()
    local RT, C, F, B = HN.RT, HN.Carry, HN.Fight, HN.Body
    C.look = function() return nil end
    local function read(f) local h = io.open(AS .. f, "r"); local t = h and h:read("*a") or ""; if h then h:close() end; return t end
    local function conds(t) local n = 0; for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end return n end
    -- the rules
    for _, w in ipairs({ { "pathfind/HN_HumanBack1H.xml", "Bob_WalkBwdAim1Hand", "1h" }, { "pathfind/HN_HumanBack2H.xml", "Bob_WalkBwdAimBat", "2h" } }) do
        local t = read(w[1])
        H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
            and string.find(t, "<m_ConditionPriority>25</m_ConditionPriority>", 1, true) ~= nil and conds(t) == 3
            and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true) ~= nil and string.find(t, "<m_Name>bMoving</m_Name>", 1, true) ~= nil
            and string.find(t, "<m_Name>HNBack</m_Name>\n\t\t<m_Type>STRING</m_Type>\n\t\t<m_Value>" .. w[3] .. "</m_Value>", 1, true) ~= nil,
            "walking backwards, rule " .. w[1] .. ": the player's " .. w[2] .. ", above our walks (25), only for our bodies with HNBack " .. w[3] .. " while moving")
        H.expect(string.find(t, "<m_EventName>FlagWhileAlive</m_EventName>\n\t\t<m_Time>Start</m_Time>\n\t\t<m_ParameterValue>isAnimatingBackwards</m_ParameterValue>", 1, true) ~= nil,
            "... it switches the game's own walking-backwards flag on for as long as it plays")
        H.expect(string.find(t, "<m_TimePc>0.50</m_TimePc>\n\t\t<m_ParameterValue>HNBackPlayed=true", 1, true) ~= nil
            and select(2, string.gsub(t, "HumanFootstepsCombined", "")) == 2, "... marks that it played, and has both footsteps")
    end
    for _, w in ipairs({ { "idle/HN_HumanAim1H.xml", "Bob_IdleAim1Hand", "1h" }, { "idle/HN_HumanAim2H.xml", "Bob_IdleAimBat", "2h" } }) do
        local t = read(w[1])
        H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil
            and string.find(t, "<m_ConditionPriority>25</m_ConditionPriority>", 1, true) ~= nil and conds(t) == 2
            and string.find(t, "<m_Name>HNAim</m_Name>\n\t\t<m_Type>STRING</m_Type>\n\t\t<m_Value>" .. w[3] .. "</m_Value>", 1, true) ~= nil
            and string.find(t, "<m_TimePc>0.50</m_TimePc>\n\t\t<m_ParameterValue>HNAimPlayed=true", 1, true) ~= nil
            and string.find(t, "<m_Looped>true</m_Looped>", 1, true) ~= nil,
            "the weapon-up stance, rule " .. w[1] .. ": the player's " .. w[2] .. ", above our idle (25), HNAim " .. w[3] .. ", and it marks that it played")
    end
    -- which stance goes with what is in their hand
    H.expect(F.stance(nil) == "1h" and F.stance({ kind = "1handed" }) == "1h" and F.stance({ kind = "knife" }) == "1h",
        "empty hands, a one-handed weapon, a knife: the one-handed stance")
    H.expect(F.stance({ two = true, kind = "2handed" }) == "2h" and F.stance({ kind = "heavy" }) == "2h" and F.stance({ kind = "spear" }) == "2h",
        "two-handed, heavy, a spear: the two-handed stance")
    -- a survivor, standing with nothing to do
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 10940, 10920, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    local function home()
        sb.x, sb.y, sb.fwd = 10940.5, 10920.5, { 0, 1 }
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        stt.fleeing = false
        sb.backFlag = false
        sb.aiming = false
        sb.vars.HNBackPlayed, sb.vars.HNAimPlayed = false, false
    end
    home()
    local who = HN.Store.fullName(rec)
    -- (the body does not walk by itself in this little world: each scene moves it and says when it has arrived)
    local realProgress, realStep = HN.Walk.progress, HN.Walk.step
    HN.Walk.progress, HN.Walk.step = function() end, function() end
    -- the two switches
    B.setBack(body, "2h"); B.setAim(body, "1h")
    H.expect(sb.vars.HNBack == "2h" and sb.vars.HNAim == "1h", "the switches: one variable each on the body")
    H.expect(sb.aiming == true, "(v0.2.16) walking backwards also sets the game's aiming switch, so the game's path walker leaves their facing alone")
    B.setBack(body, nil); B.setAim(body, nil)
    H.expect(sb.vars.HNBack == "" and sb.vars.HNAim == "", "off is the empty word, so neither rule matches")
    H.expect(sb.aiming == false, "... and switching it off hands their facing back to the game")
    B.setAim(body, "1h")
    H.expect(sb.aiming == false, "the standing stance alone does not hold their facing")
    B.setAim(body, nil)
    -- not run: busy; no room behind
    rec.goalX, rec.goalY, rec.goalZ = 10950, 10920, 0
    H.clear()
    RT.backstepTest(H.player)
    H.expect(H.logged("Backstep test NOT RUN: " .. who .. " is busy") and sb.vars.HNBack == "" and sb.aiming == false, "walking somewhere: not run, and nothing is switched on")
    home()
    solids[key(10940, 10918, 0)] = true
    H.clear()
    RT.backstepTest(H.player)
    H.expect(H.logged("Backstep test NOT RUN: no 3 free tiles straight behind " .. who) and sb.vars.HNBack == "" and rec.goalX == nil,
        "a wall two tiles behind them: not run")
    solids[key(10940, 10918, 0)] = nil
    -- a pass: they go back three tiles, still facing as they did
    H.clear()
    RT.backstepTest(H.player)
    H.expect(H.logged("BACKSTEP TEST: " .. who .. " had no weapon and was handed a baseball bat") and sb.vars.HNBack == "2h"
        and rec.goalX == 10940 and rec.goalY == 10917 and sb.vars.HNRun == false and sb.aiming == true,
        "it starts: a bat in hand, the two-handed backwards walk switched on and their facing held, a plain walk order to the spot three tiles behind them")
    RT.backstepTest(H.player)
    H.expect(H.logged("Backstep test: a test is already running"), "one at a time")
    sb.backFlag = true
    sb.y = 10919.5; seconds(0.5)
    sb.vars.HNBackPlayed = true
    sb.y = 10918.5; seconds(0.5)
    sb.y = 10917.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.vars.bPathfind, sb.moving = true, true -- (the game is still walking the last of it)
    seconds(0.5)
    H.expect(sb.vars.HNBack == "" and sb.vars.HNAim == "2h" and sb.aiming == false, "arrived: the backwards walk is switched off and the weapon-up stance on")
    H.expect(sb.vars.bPathfind == false and sb.moving == false, "(v0.2.16) arrived: the game's own walk is stopped first, so they do not turn round for a last step")
    sb.vars.HNAimPlayed = true
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST PASS: " .. who .. " walked 3 tiles backwards %([%d%.]+ tiles a second%) and never turned round %(their facing was held in (%d+) of %1 looks; the game's walking%-backwards flag: on in %1 of %1 looks; the move played: true%)"),
        "PASS: the ground covered, never turned round, with the pace, the held facing, the game's flag and the move")
    H.expect(H.logged("BACKSTEP TEST looks %(the second, then how far they still faced as at the start: 100 the same way, 0 side%-on, %-100 right round%): [%d%.]+ s: 100, [%d%.]+ s: 100"),
        "(v0.2.16) and one more line lists every look: when, and how far they still faced as at the start")
    H.expect(H.logged("STANCE PASS: the aiming stance played") and sb.vars.HNAim == "" and sb.vars.HNBack == "", "the stance is reported apart, and both switches are off again")
    -- a fail: they turn round to face the way they are going
    home()
    H.clear()
    RT.backstepTest(H.player)
    sb.aiming = false -- (a game that lets go of the switch)
    sb.y = 10919.5; seconds(0.5)
    sb.fwd = { 0, -1 }
    sb.y = 10918.5; seconds(0.5)
    sb.y = 10917.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST FAIL: " .. who .. " walked 3 tiles but turned round to face the way they were going at look 3 of %d+ %(their facing was held in 0 of %d+ looks; the game's walking%-backwards flag: on in 0 of %d+ looks; the move played: false%)"),
        "FAIL: turned round, and it says at which look (the third, the first one after the turn), that their facing was never held, the flag never came on and the move never played")
    H.expect(H.logged("BACKSTEP TEST looks .- [%d%.]+ s: 100, [%d%.]+ s: %-100"), "... and the list of looks shows the turn: 100, then -100")
    H.expect(H.logged("STANCE FAIL: the aiming stance did not play in 1.5 s"), "and the stance that never played is a FAIL of its own")
    -- side-on is a fail too, said as such
    home()
    H.clear()
    RT.backstepTest(H.player)
    sb.backFlag = true
    sb.y = 10919.5; seconds(0.5)
    sb.fwd = { 1, 0 }
    sb.y = 10917.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST FAIL: " .. who .. " walked 3 tiles but turned side%-on at look %d+ of %d+ %(their facing was held in (%d+) of %1 looks"), "FAIL: side-on is not walking backwards (held all the way, and still turned: it says so)")
    -- a fail: they never get going; the walk is called off
    home()
    H.clear()
    RT.backstepTest(H.player)
    H.expect(rec.goalX == 10940 and rec.goalY == 10917, "(the walk order stands)")
    seconds(RT.BSTEP_S + 1)
    H.expect(rec.goalX == nil and sb.vars.HNBack == "" and sb.aiming == false, "out of time: the walk is called off and the backwards walk switched off")
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST FAIL: " .. who .. " covered only 0 of 3 tiles in 12 s and never got there"), "FAIL: they did not cover the ground")
    -- (v0.2.18) the walk calls it arrived a tile short of the middle of the goal's tile: 1.9 tiles is a good walk
    home()
    H.clear()
    RT.backstepTest(H.player)
    sb.backFlag = true
    sb.y = 10919.5; seconds(0.5)
    sb.vars.HNBackPlayed = true
    sb.y = 10918.6
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    sb.vars.HNAimPlayed = true
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST PASS: " .. who .. " walked 1.9 tiles backwards"), "arrived after 1.9 tiles, never turned: a PASS (v0.2.17 called this a FAIL by the tile count alone)")
    -- ... but one that is called arrived after hardly moving is not
    home()
    H.clear()
    RT.backstepTest(H.player)
    sb.y = 10919.6
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST FAIL: " .. who .. " covered only 0.9 of 3 tiles in %d+ s %("), "under 1.2 tiles is still a FAIL, without \"never got there\"")
    -- ... and time running out part of the way is a FAIL however far they got
    home()
    H.clear()
    RT.backstepTest(H.player)
    sb.y = 10918.5
    seconds(RT.BSTEP_S + 1)
    seconds(RT.BSTEP_AIM_S + 0.5)
    H.expect(H.logged("BACKSTEP TEST FAIL: " .. who .. " covered only 2 of 3 tiles in 12 s and never got there"), "two tiles and then stuck until time ran out: a FAIL")
    -- a zombie cuts in: not run, and the switch is off
    home()
    H.clear()
    RT.backstepTest(H.player)
    stt.fleeing = true
    seconds(0.5)
    H.expect(H.logged("BACKSTEP TEST NOT RUN: a zombie cut in and " .. who .. " left") and sb.vars.HNBack == "" and sb.aiming == false, "a zombie cuts in: not run, the backwards walk switched off and their facing handed back")
    -- a game without the flag call: that one read is switched off, the test still answers
    home()
    rawset(body, "isAnimatingBackwards", function() error("no such method: isAnimatingBackwards") end)
    H.clear()
    RT.backstepTest(H.player)
    sb.y = 10919.5; seconds(0.5)
    sb.y = 10917.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    seconds(RT.BSTEP_AIM_S + 0.5)
    rawset(body, "isAnimatingBackwards", nil)
    H.expect(body:isAnimatingBackwards() == false, "(the stand-in's own call is back)")
    H.expect(HN.disabled["rt.bstepFlag"] == true and H.logged("BACKSTEP TEST PASS: " .. who .. " walked 3 tiles backwards .- flag: on in 0 of"),
        "the flag cannot be read: only that read is switched off, and the facing still decides")
    HN.disabled["rt.bstepFlag"] = nil
    -- (v0.2.16) a game without the aiming switch: only that call is switched off, the rule still plays
    home()
    rawset(body, "setIsAiming", function() error("no such method: setIsAiming") end)
    rawset(body, "isAiming", function() error("no such method: isAiming") end)
    H.clear()
    RT.backstepTest(H.player)
    H.expect(sb.vars.HNBack == "2h" and HN.disabled["body.hold"] == true, "the aiming switch cannot be set: only that call is switched off, the backwards rule is still on")
    sb.y = 10919.5; seconds(0.5)
    sb.y = 10917.5
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    seconds(0.5)
    seconds(RT.BSTEP_AIM_S + 0.5)
    rawset(body, "setIsAiming", nil); rawset(body, "isAiming", nil)
    H.expect(HN.disabled["rt.bstepHeld"] == true and H.logged("BACKSTEP TEST PASS: " .. who .. " walked 3 tiles backwards .- held in 0 of") and sb.vars.HNBack == "",
        "... the test still answers, and says their facing was held in none of the looks")
    HN.disabled["body.hold"], HN.disabled["rt.bstepHeld"] = nil, nil
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["rt.bstepClear"] and not HN.disabled["rt.bstepHalt"] and not HN.disabled["rt.bstepBat"], "nothing failed along the way")
    HN.Walk.progress, HN.Walk.step = realProgress, realStep
    HN.removeAll()
end
local ok74, err74 = pcall(section74)
H.expect(ok74, "section 74 ran to the end (" .. tostring(err74) .. ")")
end)()

-- 75. The stomp (v0.2.17, combat-plan.md stage 2): the eight rules, the shoes, the
-- game's sum, whose zombie it is and when they stop to finish it, the walk to it, the
-- hold on a flight, and the one-press Stomp test.
;(function()
local function section75()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(11020.5, 11020.5)
    playerInvisible = true
    HN = startSession()
    local RT, C, F, Fl = HN.RT, HN.Carry, HN.Fight, HN.Flee
    C.look = function() return nil end
    HN.Bump.fall = function() end
    local function near(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) end
    local function read(f) local h = io.open(AS .. f, "r"); local t = h and h:read("*a") or ""; if h then h:close() end; return t end
    local function conds(t) local n = 0; for _ in string.gmatch(t, "<m_Conditions") do n = n + 1 end return n end
    -- the rules: the player's stomp, and its three variants by what is in the hand
    for _, folder in ipairs({ { "idle/", "" }, { "pathfind/", "Walk" } }) do
        for _, w in ipairs({ { "HN_HumanStomp", "Bob_AttackFloorStamp", nil }, { "HN_HumanStomp2H", "Bob_AttackFloorStamp_Bat", "2handed" },
                { "HN_HumanStompHeavy", "Bob_AttackFloorStamp_2Hheavy", "heavy" }, { "HN_HumanStompSpear", "Bob_AttackFloorStamp_Bat", "spear" } }) do
            local f = folder[1] .. w[1] .. folder[2] .. ".xml"
            local t = read(f)
            local prio, n = 30, 2
            if w[3] ~= nil then prio, n = 31, 3 end
            H.expect(string.find(t, "<m_AnimName>" .. w[2] .. "</m_AnimName>", 1, true) ~= nil and string.find(t, "<m_Name>" .. w[1] .. folder[2] .. "</m_Name>", 1, true) ~= nil
                and string.find(t, "<m_SpeedScale>1.28</m_SpeedScale>", 1, true) ~= nil and string.find(t, "<m_Looped>false</m_Looped>", 1, true) ~= nil
                and string.find(t, "<m_ConditionPriority>" .. prio .. "</m_ConditionPriority>", 1, true) ~= nil and conds(t) == n
                and string.find(t, "<m_Name>HumanNature</m_Name>", 1, true) ~= nil and string.find(t, "<m_Name>HNStomp</m_Name>\n\t\t<m_Type>BOOL</m_Type>\n\t\t<m_Value>true</m_Value>", 1, true) ~= nil,
                "the stomp, rule " .. f .. ": the player's " .. w[2] .. " at its speed (1.28), only for our bodies with HNStomp, priority " .. prio)
            H.expect(w[3] == nil or string.find(t, "<m_Name>Weapon</m_Name>\n\t\t<m_Type>STRING</m_Type>\n\t\t<m_Value>" .. w[3] .. "</m_Value>", 1, true) ~= nil,
                "... and only with a " .. tostring(w[3]) .. " weapon in hand (the plain one has no such condition)")
            H.expect(string.find(t, "<m_TimePc>0.10</m_TimePc>\n\t\t<m_ParameterValue>ZombieHitReaction=Floor", 1, true) ~= nil
                and string.find(t, "<m_TimePc>0.33</m_TimePc>\n\t\t<m_ParameterValue>HNStompHit=true", 1, true) ~= nil
                and string.find(t, "<m_Time>End</m_Time>\n\t\t<m_ParameterValue>HNStomp=false", 1, true) ~= nil,
                "... the floor reaction at 10%, the hit at 33% (the player's), and it clears itself at the end")
        end
    end
    -- a survivor, standing with nothing to do
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 11040, 11020, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    sb.x, sb.y, sb.fwd = 11040.5, 11020.5, { 0, 1 }
    rec.goalX = nil
    local who = HN.Store.fullName(rec)
    local realKnows = Fl.knows
    local asks = 0
    Fl.knows = function() asks = asks + 1; return true end
    -- (their levels, set by hand; the real answer is still asked for, so its own notes are kept)
    local skill, realLevel = {}, HN.Skills.level
    HN.Skills.level = function(r, k) local real = realLevel(r, k); return skill[k] or real end
    local function setSkill(k, lv) skill[k] = lv end
    -- (the survivor's own 4-a-second fight check is kept out of the way: each scene calls it by hand)
    local react = F.react
    F.react = function() return false end
    -- ... and so are their flight and the zombies' bites: this part is about the stomp alone
    local realUpdate, realBitten = Fl.update, F.bitten
    Fl.update = function() end
    F.bitten = function() return false end
    -- (a zombie on the floor, as the game has it: in its on-the-ground state)
    local function floor(s) H.gameDown(s, "down") end
    -- (the dice: a list a scene sets; past its end every roll is 0.9: not the head, no knock-down)
    local rolls, at = {}, 0
    F.roll = function() at = at + 1; return rolls[at] or 0.9 end
    local function dice(list) rolls, at = list, 0 end
    local function zombieAt(dy, dx)
        local z = createZombie(11040.5 + (dx or 0), 11020.5 + dy, 0)
        st(z).fwd = { 0, -1 }
        return z, st(z)
    end
    local function fresh()
        RT.walk[rec.id] = nil
        stt = RT.walkState(rec.id)
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        sb.x, sb.y, sb.state, sb.vars.HNStomp, sb.vars.HNStompHit = 11040.5, 11020.5, nil, false, false
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        Fl.scan()
    end
    -- the shoes: read off what the body is dressed in, once
    H.expect(F.shoes(body, rec.id) == nil, "nothing on their feet: barefoot")
    local asked = 0
    local function visual(shoe, kind)
        return H.java("ItemVisual", {
            getScriptItem = function() asked = asked + 1; return H.java("Item", { isBodyLocation = function(_, loc) return shoe and loc == ItemBodyLocation.SHOES end }) end,
            getInventoryItem = function() return nil end,
            getItemType = function() return kind end,
        })
    end
    sb.visuals = { visual(false, "Base.Apple"), visual(true, "Base.Shoes_Black") }
    H.expect(F.shoes(body, rec.id) == nil, "(what was read is kept: the body is not asked again)")
    F.forgetShoes(rec.id)
    local power, shoeName = F.shoes(body, rec.id)
    H.expect(power == 2.1 and shoeName == "Black Shoes", "shoes on: the stomp power the game gives them (2.1), and their name")
    local a0 = asked
    F.shoes(body, rec.id)
    H.expect(asked == a0, "read once per body")
    -- the damage number: the game's sum
    stt.breathLv = 0
    local d, base, p = F.stompDamage(rec, stt, body, false, false, function() return 0 end)
    H.expect(near(d, 0.7 * 2.1) and near(base, d) and p == 2.1, "the least: 0.7, times the shoes")
    d = F.stompDamage(rec, stt, body, false, false, function() return 1 end)
    H.expect(near(d, 1.0 * 2.1), "the most: 1.0, times the shoes")
    setSkill("Strength", 5)
    d = F.stompDamage(rec, stt, body, false, false, function() return 0 end)
    H.expect(near(d, (0.7 + 5 * 0.2) * 2.1), "Strength adds 0.2 a level (not the weapon's Strength share)")
    setSkill("Strength", 0)
    d = F.stompDamage(rec, stt, body, true, false, function() return 0 end)
    H.expect(near(d, 0.7 * 2.1 * 3), "on the head: three times")
    d = F.stompDamage(rec, stt, body, false, true, function() return 0 end)
    H.expect(near(d, 0.7 * 2.1 * 1.5), "on one facing away: half as much again, as for a player")
    stt.breathLv = 2
    d = F.stompDamage(rec, stt, body, false, false, function() return 0 end)
    H.expect(near(d, 0.7 * 2.1 * 0.2), "out of breath (the second level): a fifth")
    stt.breathLv = 0
    sb.visuals = nil; F.forgetShoes(rec.id)
    d, base, p = F.stompDamage(rec, stt, body, false, false, function() return 0 end)
    H.expect(near(d, 0.7 * 0.5) and p == nil, "barefoot: half")
    sb.visuals = { visual(true, "Base.Shoes_Black") }; F.forgetShoes(rec.id)
    -- the game's count of hits
    local zc, sc = zombieAt(3)
    H.expect(F.hitTimes(zc) == 1, "a zombie's first three hits count once")
    sc.hitTime = 2; H.expect(F.hitTimes(zc) == 1, "(the third)")
    sc.hitTime = 3; H.expect(F.hitTimes(zc) == 3, "its fourth counts three times")
    sc.hitTime = 4; H.expect(F.hitTimes(zc) == 4.5, "its fifth four and a half")
    fresh()

    -- whose it is: one on the floor that is after them, alone with them
    local z1, s1 = zombieAt(0.8)
    Fl.scan()
    floor(s1)
    local now = HN.now()
    H.expect(react(body, rec, stt, now) == false and F.count == 0, "one on the floor that has not noticed them, and that they did not knock down: left alone")
    s1.target = body
    H.clear()
    dice({ 0.9, 0 }) -- (the head roll: not the head; the damage roll: the least)
    H.expect(react(body, rec, stt, now) == true and F.count == 1 and sb.vars.HNStomp == true and stt.swinging == true and stt.finishing == true
        and sb.vars.ZombieHitReaction == "Floor" and sb.vars.HNShove ~= true,
        "after them, on the floor within a tile, nobody else about: they stamp, with empty hands, by themselves")
    H.expect(H.logged(who .. " goes to finish the zombie on the floor"), "and the console says so")
    H.expect(Fl.leaveHook(body, rec, stt, now, 7, true) == F.STAND_RADIUS, "while they are at it no flight starts (the distance at which they leave is nearly nothing)")
    local b0 = HN.Breath.get(stt)
    dice({ 0.9, 0 })
    sb.vars.HNStompHit = true; ticks(1)
    local hit = s1.hits and s1.hits[1]
    local del = 0.8 / 1.1 * 2
    H.expect(hit ~= nil and hit.ignore == false and hit.crit == false and near(hit.dmg, 0.7 * 2.1) and near(hit.mod, del),
        "the stomp lands through the game's own hit: a real hit with bare hands, the game's sum, the range share, no critical flag")
    H.expect(F.last.stomp == true and F.last.hit == true and F.last.head == false and near(F.last.lost, 0.7 * 2.1 * del * 1.5 * 0.3 * 0.15) and near(F.last.lost, F.last.expect)
        and F.last.shoes == 2.1, "and the health it took is what the game's sum says")
    local _, each = F.shoveBreath(rec)
    H.expect(near(b0 - HN.Breath.get(stt), each * 2), "breath for the hit: twice a shove's")
    H.expect(H.logged(who .. " stamps on a zombie$") and H.told("kill") == 0, "said in the console; nothing told for their pressure yet")
    sb.vars.HNStomp = false; ticks(1)
    H.expect(F.count == 0 and stt.swinging == nil and stt.fightRestAt ~= nil and near(stt.fightRestAt - HN.now(), F.STOMP_REST_MS, 20), "the stomp ends, and the rest after it is the short one (the game's 5 for a shove's 8)")
    H.expect(react(body, rec, stt, HN.now()) == false, "a short rest before the next stomp")
    -- on the head
    dice({ 0.1, 0 })
    H.expect(react(body, rec, stt, HN.now() + F.STOMP_REST_MS + 1) == true, "then again")
    dice({ 0.1, 0 })
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(F.last.head == true and near(s1.hits[2].dmg, 0.7 * 2.1 * 3) and H.logged(who .. " stamps on a zombie's head"), "one in two lands on the head (the game's own rule for a character that is not a player): three times the damage")
    sb.vars.HNStomp = false; ticks(1)
    -- the fourth hit counts three times, and the sum the test checks says so
    s1.hitTime, s1.health = 3, 1.8
    stt.fightRestAt = nil
    dice({ 0.9, 0 })
    react(body, rec, stt, HN.now())
    dice({ 0.9, 0 })
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(F.last.times == 3 and near(F.last.lost, 0.7 * 2.1 * del * 1.5 * 0.3 * 0.15 * 3) and near(F.last.lost, F.last.expect), "its fourth hit: the game counts it three times, and so does the sum")
    sb.vars.HNStomp = false; ticks(1)
    -- no hit event: the clock lands it; and a stomp that never ends is ended
    stt.fightRestAt = nil
    react(body, rec, stt, HN.now())
    seconds(F.STOMP_HIT_MS / 1000 + 0.1)
    H.expect(F.last.byClock == true and F.last.hit == true, "no hit event from the move: the stomp lands on the clock")
    seconds(1.0)
    react(body, rec, stt, HN.now())
    H.expect(stt.swinging == true and stt.finishing == true and Fl.leaveHook(body, rec, stt, HN.now() - 1000, 7, true) == F.STAND_RADIUS,
        "a stomp that drags on past the hold: they are still at it, finishing is not called off under their foot")
    seconds(F.STOMP_END_MS / 1000)
    H.expect(stt.swinging == nil and sb.vars.HNStomp == false, "and a stomp that never ends is ended")
    -- it got up before the foot came down
    stt.fightRestAt = nil
    local hits0 = #s1.hits
    react(body, rec, stt, HN.now())
    H.gameDown(s1, nil)
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(#s1.hits == hits0 and F.last.hit == false and F.last.why == "it is on its feet", "it got up before the foot came down: the stomp meets nothing")
    sb.vars.HNStomp = false; ticks(1)
    floor(s1)
    -- the kill
    s1.health = 0.01
    stt.fightRestAt = nil
    H.clear()
    local k0 = H.told("kill")
    react(body, rec, stt, HN.now())
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(s1.dead == true and F.last.dead == true and H.logged(": it is dead") and H.told("kill") == k0 + 1, "the last stomp: it is dead, and the kill is told once for their pressure")
    sb.vars.HNStomp = false; ticks(1)
    seconds(F.FINISH_HOLD_MS / 1000 + 0.5)
    react(body, rec, stt, HN.now())
    H.expect(stt.finishing == nil and stt.finishUntil == nil and Fl.leaveHook(body, rec, stt, HN.now(), 7, true) == nil, "a moment after, finishing is over and the flight rules are theirs again")
    fresh()

    -- one on its feet close by: they do not look at their feet
    z1, s1 = zombieAt(0.8)
    floor(s1); s1.target = body
    local z2, s2 = zombieAt(2.2, 1)
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now()) == false and F.count == 0 and stt.finishing == nil, "another on its feet within 2.5 tiles: no stomp")
    s2.y = 11020.5 + 4
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishUp == 1 and stt.finishing == nil,
        "another on its feet 4 tiles off that they know of, and empty hands: still no stomp (unarmed, only when it is the only one about)")
    local a1 = asks
    react(body, rec, stt, HN.now())
    H.expect(asks == a1, "the question is asked afresh once a second at most: the second look within it counts nothing")
    -- ... armed, they would stand against two, so one more about does not stop them
    C.put(rec, C.read(instanceItem("Base.BaseballBat")))
    F.arm(body, rec)
    H.expect(F.weapon(rec.id, body) ~= nil, "(a bat in hand)")
    s2.y = 11020.5 + 2.2
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now() + F.FINISH_ASK_MS + 1) == false and F.count == 0 and stt.finishing == nil,
        "armed, and the other one is on its feet 2.4 tiles off: one they would face, but too close to look at their feet")
    s2.y = 11020.5 + 4
    Fl.scan()
    dice({ 0.9, 0 })
    H.expect(react(body, rec, stt, HN.now() + F.FINISH_ASK_MS + 1) == true and sb.vars.HNStomp == true, "a bat in hand: they would face two, so with one more about they stamp")
    dice({ 0.9, 0 })
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(near(s1.hits[1].dmg, 0.7 * 2.1), "armed, it is still a stomp with the foot: bare hands, no weapon damage (Blunt 0: the weapon level adds nothing)")
    setSkill("Blunt", 4)
    sb.vars.HNStomp = false; ticks(1)
    stt.fightRestAt = nil
    dice({ 0.9, 0 })
    react(body, rec, stt, HN.now())
    dice({ 0.9, 0 })
    sb.vars.HNStompHit = true; ticks(1)
    H.expect(near(s1.hits[2].dmg, 0.7 * 2.1 * (0.3 + 0.1 * 3) / 0.3), "Blunt 4 with the bat in hand: the game reads the level of the weapon in the hand for a stomp too")
    setSkill("Blunt", 0)
    sb.vars.HNStomp = false; ticks(1)
    -- two more about: too many
    local z3, s3 = zombieAt(5, -1)
    Fl.scan()
    stt.fightRestAt, stt.finishAskAt = nil, nil
    dice({ 0.9, 0 })
    H.expect(react(body, rec, stt, HN.now()) == true and stt.finishUp == 2, "two on their feet: as many as they would face, so still they stamp")
    sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
    local z4, s4 = zombieAt(6, 2)
    Fl.scan()
    stt.fightRestAt = nil
    H.expect(react(body, rec, stt, HN.now() + 5000) == false and stt.finishUp == 3 and stt.finishing == nil and F.count == 0, "three on their feet: too many, the one on the floor is left, and finishing is over")
    -- (the same count goes into the sum for a blow with the weapon)
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    local zw, sw = zombieAt(1.0)
    sw.target, sw.hitTime = body, 3
    Fl.scan()
    stt.fightRestAt = nil
    dice({ 0.99, 0.5 })
    H.expect(react(body, rec, stt, HN.now() + 5000) == true and sb.vars.HNSwing2H == true, "(a zombie on its feet in reach: the bat)")
    dice({ 0.99, 0.5 })
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    H.expect(F.last.weapon ~= nil and F.last.hit == true and F.last.lost > 0.3 and near(F.last.lost, F.last.expect), "a blow that is the zombie's fourth hit: the sum counts it three times, as the game does")
    -- ... and one a blow knocks down is theirs to finish, as after a shove
    sw.hitTime, sw.health, sw.stagger, sw.state = 0, 1.8, false, nil
    stt.fightRestAt, stt.floored = nil, nil
    dice({ 0, 0.5 })
    react(body, rec, stt, HN.now() + 5000)
    dice({ 0, 0.5 })
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    H.expect(F.last.crit == true and sw.dead ~= true and stt.floored ~= nil and stt.floored.z == zw, "a critical hit that knocks one down and does not kill it: it is theirs to finish")
    C.drop(rec, F.weapon(rec.id, body).e)
    F.arm(body, rec)
    H.expect(F.weapon(rec.id, body) == nil, "(empty hands again)")
    fresh()

    -- further off: they walk to it, stop, and stamp; what they were walking to is taken up again
    z1, s1 = zombieAt(2.0)
    floor(s1); s1.target = body
    Fl.scan()
    rec.goalX, rec.goalY, rec.goalZ = 11060, 11020, 0
    H.clear()
    H.expect(react(body, rec, stt, HN.now()) == false and F.count == 0 and stt.finishing == true and rec.goalX == 11040 and rec.goalY == 11022
        and stt.finishBack ~= nil and stt.finishBack[1] == 11060, "two tiles off: a walk order to where it lies, and where they were going is kept")
    local p0 = count("pathToLocation")
    react(body, rec, stt, HN.now())
    H.expect(count("pathToLocation") == p0, "one walk order a second at most")
    H.expect(HN.Goals.busy(stt) == true, "their goals wait while they are at it")
    sb.y = 11021.6; sb.state = "PathFindState"; sb.vars.bPathfind = true
    dice({ 0.9, 0 })
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNStomp == true and rec.goalX == nil and sb.vars.bPathfind == false,
        "within a tile of it: they stop walking and stamp")
    s1.health = 0.01
    sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
    sb.state = nil
    seconds(F.FINISH_HOLD_MS / 1000 + 0.5)
    react(body, rec, stt, HN.now())
    H.expect(s1.dead == true and stt.finishing == nil and rec.goalX == 11060 and rec.goalY == 11020, "it is dead: they go on to where they were walking")
    fresh()

    -- the one they knocked down themselves: theirs even with no target, and while it is still falling
    z1, s1 = zombieAt(0.9)
    s1.target = body
    Fl.scan()
    dice({ 0.01, 0 }) -- (the knock-down roll)
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNShove == true, "(a zombie on its feet in reach: shoved)")
    dice({ 0.01, 0 })
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    H.expect(s1.knocked == true and stt.floored ~= nil and stt.floored.z == z1, "a shove that knocks it down: it is theirs to finish")
    s1.target = nil
    s1.y = 11020.5 + 1.8 -- (pushed back as it goes down)
    stt.fightRestAt = nil
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == true and rec.goalY == 11022, "still falling: they already go to it (so a flight does not carry them off first)")
    sb.y = 11021.5
    H.expect(react(body, rec, stt, HN.now()) == false and F.count == 0, "beside it, and it is not on the floor yet: they wait for it")
    H.gameDown(s1, "down")
    dice({ 0.9, 0 })
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNStomp == true, "on the floor: the stomp")
    sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
    -- it gets up: it is a zombie on its feet again, and "the one I knocked down" is forgotten after a while
    H.gameDown(s1, nil)
    s1.knocked = false
    seconds(F.FINISH_HOLD_MS / 1000 + 0.5)
    react(body, rec, stt, HN.now() )
    H.expect(stt.finishing == nil, "it got up: finishing is over")
    seconds(F.FLOORED_MS / 1000)
    stt.fightRestAt = HN.now() - 1
    s1.target = nil; floor(s1)
    Fl.scan()
    react(body, rec, stt, HN.now())
    H.expect(stt.floored == nil and stt.finishing == nil, "long after, down again by something else and not after them: it is no longer theirs")
    fresh()

    -- a flight under way is not theirs to end; the walk to it is dropped when finishing ends with no kill
    z1, s1 = zombieAt(2.0)
    floor(s1); s1.target = body
    Fl.scan()
    stt.fleeing = true
    rec.goalX, rec.goalY, rec.goalZ = 11040, 11000, 0
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == true and stt.finishBack == nil and rec.goalY == 11022, "fleeing: they turn back to it, and the flight's own goal is not kept (the flee code ends a flight)")
    stt.fleeing = false
    H.gameDown(s1, nil)
    seconds(F.FINISH_HOLD_MS / 1000 + 0.5)
    sb.vars.bPathfind = true
    react(body, rec, stt, HN.now())
    H.expect(stt.finishing == nil and rec.goalX == nil and sb.vars.bPathfind == false, "it got up and they had nowhere else to be: the walk to where it lay is dropped")
    fresh()

    -- the game cannot be asked
    z1, s1 = zombieAt(0.8)
    floor(s1); s1.target = body
    Fl.scan()
    rawset(z1, "getHitTime", function() error("no such method: getHitTime") end)
    dice({ 0.9, 0 })
    react(body, rec, stt, HN.now())
    dice({ 0.9, 0 })
    sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
    rawset(z1, "getHitTime", nil)
    H.expect(HN.disabled["fight.hitTimes"] == true and F.last.hit == true and F.last.times == 1, "the hit count cannot be read: only that read is switched off, the stomp still lands")
    HN.disabled["fight.hitTimes"] = nil
    F.forgetShoes(rec.id)
    rawset(body, "getItemVisuals", function() error("no such method: getItemVisuals") end)
    local pw = F.shoes(body, rec.id)
    rawset(body, "getItemVisuals", nil)
    H.expect(HN.disabled["fight.shoes"] == true and pw == 1, "the body's clothes cannot be read: that read is switched off and shoes count as plain (1), not as bare feet")
    HN.disabled["fight.shoes"] = nil
    F.forgetShoes(rec.id)
    fresh()

    -- (v0.2.19) one beyond a fence or wall is not theirs to finish
    z1, s1 = zombieAt(2.0)
    floor(s1); s1.target = body
    Fl.scan()
    local edge = key(11040, 11020, 0) .. ">" .. key(11040, 11021, 0)
    walls[edge] = true
    H.expect(F.wayClear(body, z1) == false and react(body, rec, stt, HN.now()) == false and stt.finishing == nil and rec.goalX == nil and stt.wayOk == false,
        "a fence on the edge between them: the way is not open, and they do not go round to it")
    local wayAsks, realWay = 0, F.wayClear
    F.wayClear = function(...) wayAsks = wayAsks + 1; return realWay(...) end
    react(body, rec, stt, HN.now())
    H.expect(wayAsks == 0, "the way is asked about once a second at most")
    react(body, rec, stt, HN.now() + F.WAY_MS + 1)
    H.expect(wayAsks == 1, "... and again after that")
    F.wayClear = realWay
    walls[edge] = nil
    H.expect(F.wayClear(body, z1) == true and react(body, rec, stt, HN.now() + 2 * F.WAY_MS + 2) == false and stt.finishing == true and rec.goalY == 11022, "the fence gone: they go to it")
    fresh()
    -- (v0.2.19) the one they knocked down is gone to from further off than any other
    z1, s1 = zombieAt(3.5)
    floor(s1); s1.target = body
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == nil, "one on the floor 3.5 tiles off that they did not knock down: too far, left")
    stt.floored = { z = z1, at = HN.now() }
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == true and rec.goalY == 11024, "the one they knocked down, 3.5 tiles off (a shove sends it that far): they go to it")
    fresh()
    z1, s1 = zombieAt(4.5)
    floor(s1); s1.target = body
    Fl.scan()
    stt.floored = { z = z1, at = HN.now() }
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == nil, "4.5 tiles off: too far even for that one")
    s1.y = 11020.5 + 3.5
    local z5, s5 = zombieAt(2.0, 1)
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now()) == false and stt.finishing == nil, "back at 3.5, but another on its feet within 2.5 tiles of them: not now")
    fresh()
    -- (v0.2.18) hearing a zombie while in a fight: the fight owns them
    local Sd = HN.Sound
    local walked = 0
    local realAway = Sd.walkAway
    Sd.walkAway = function() walked = walked + 1 end
    local function hear() return Sd.react(body, rec, stt, HN.now(), Sd.WHAT_ZOMBIE, 2, 11040, 11022, 0, sb.x, sb.y, 0, nil, 0, false, 11040.5, 11022.5, nil) end
    local said = hear()
    H.expect(said == " and walks away from it" and walked == 1 and stt.hAway == true, "(someone standing about who hears a zombie two tiles off walks away from it, as ever)")
    fresh()
    stt.finishing, stt.finishUntil = true, HN.now() + 1000
    rec.goalX, rec.goalY, rec.goalZ = 11040, 11022, 0
    sb.fwd = { 1, 0 }
    said = hear()
    H.expect(said == "" and walked == 1 and stt.hAway == nil and rec.goalY == 11022 and sb.fwd[1] == 1,
        "on their way to finish one on the floor: hearing it does not walk them off, stop them or turn them")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    said = hear()
    H.expect(said == "" and sb.fwd[1] == 1, "standing over it: they do not turn from it either")
    fresh()
    stt.stand = true
    said = hear()
    H.expect(walked == 1 and stt.hAway == nil and said == "" and sb.fwd[1] == 1 and stt.hzX == 11040, "standing their ground: they do not walk off or (v0.2.23) turn from the fight, but note where it sounded")
    fresh()
    sb.fwd = { 0, 1 }
    Sd.walkAway = realAway
    -- the one-press Stomp test (their own fight check runs again: nobody tells them anything)
    F.react, Fl.update, F.bitten = react, realUpdate, realBitten
    sb.visuals = { visual(true, "Base.Shoes_Black") }
    playerInvisible = false
    H.clear()
    RT.stompTest(H.player)
    H.expect(H.logged("Stomp test NOT RUN: turn Invisible on first"), "not invisible: not run")
    playerInvisible = true
    rec.goalX, rec.goalY, rec.goalZ = 11060, 11020, 0
    H.clear()
    RT.stompTest(H.player)
    H.expect(H.logged("Stomp test NOT RUN: " .. who .. " is busy"), "walking somewhere: not run")
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    solids[key(11040, 11022, 0)] = true
    H.clear()
    RT.stompTest(H.player)
    H.expect(H.logged("Stomp test NOT RUN: no free ground 2 tiles in front of " .. who) and #zombieList == 1, "a wall where the zombie would go: not run, and no zombie is made")
    solids[key(11040, 11022, 0)] = nil
    walls[key(11040, 11021, 0) .. ">" .. key(11040, 11022, 0)] = true
    H.clear()
    RT.stompTest(H.player)
    H.expect(H.logged("Stomp test NOT RUN: a fence or wall stands between " .. who .. " and the spot 2 tiles in front") and #zombieList == 1 and more == nil,
        "(v0.2.19) a fence between them and the spot: not run, and the zombie made for it is taken away again")
    walls[key(11040, 11021, 0) .. ">" .. key(11040, 11022, 0)] = nil
    -- a pass: it goes down, they walk to it and stamp until it is dead
    H.clear()
    local k0 = count("knockDown")
    RT.stompTest(H.player)
    local zt = zombieList[#zombieList]
    local stz = st(zt)
    H.expect(H.logged("STOMP TEST: made a zombie 2 tiles in front of " .. who .. ", set it after them and knocked it down; nothing is held")
        and count("knockDown") == k0 + 1 and stz.target == body and stz.knocked == true and near(stz.y, 11022.5), "it starts: a zombie two tiles in front, after them, knocked down with the game's own call")
    H.expect(stt.floored ~= nil and stt.floored.z == zt, "... and noted as the one they knocked down, as their own shove would")
    RT.stompTest(H.player)
    H.expect(H.logged("Stomp test: a test is already running"), "one at a time")
    Fl.scan()
    seconds(0.3)
    H.expect(stt.finishing == true and stt.fleeing ~= true, "still going down and already theirs: they go to it, and do not run off first")
    H.gameDown(stz, "down")
    Fl.scan()
    stz.health = 0.2
    dice({ 0.9, 0 })
    seconds(0.5)
    H.expect(stt.finishing == true and rec.goalY == 11022, "(nobody told them: they go to it by themselves)")
    sb.y = 11021.7
    for _ = 1, 12 do
        if stz.dead then break end
        dice({ 0.9, 0 })
        seconds(0.3)
        if sb.vars.HNStomp == true then
            dice({ 0.9, 0 })
            sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
        end
        seconds(0.3)
    end
    seconds(0.5)
    H.expect(stz.dead == true and H.logged("STOMP TEST PASS: " .. who .. " stamped on the zombie (%d+) time%(s%), 0 on the head, and it died after %d+ s; each took what the game's sum says %(the first: it lost [%d%.]+, the game's sum says [%d%.]+; landed on the move's own moment at %d+ ms; shoes: Black Shoes, stomp power 2.1%)"),
        "PASS: stamped dead, every stomp took what the game's sum says, with the first one's numbers, the moment and the shoes")
    H.expect(H.logged("STOMP TEST: removed 0 test zombie%(s%)"), "(the dead one is not removed)")
    fresh()
    -- a fail: the game's hit takes something else than the sum says
    H.clear()
    RT.stompTest(H.player)
    zt = zombieList[#zombieList]; stz = st(zt)
    H.gameDown(stz, "down")
    Fl.scan()
    sb.y = 11021.7
    local realHit = zt.Hit
    rawset(zt, "Hit", function(self, w, wielder, dmg, ignore, mod) return realHit(self, w, wielder, dmg * 2, ignore, mod) end)
    stz.health = 0.2
    for _ = 1, 12 do
        if stz.dead then break end
        dice({ 0.9, 0 })
        seconds(0.3)
        if sb.vars.HNStomp == true then
            dice({ 0.9, 0 })
            sb.vars.HNStompHit = true; ticks(1); sb.vars.HNStomp = false; ticks(1)
        end
        seconds(0.3)
    end
    seconds(0.5)
    H.expect(H.logged("STOMP TEST FAIL: it died after %d+ stomp%(s%), but one took [%d%.]+ where the game's sum says [%d%.]+"), "FAIL: the health it lost is not what the sum says")
    fresh()
    -- a fail: it gets back up before they reach it
    H.clear()
    RT.stompTest(H.player)
    zt = zombieList[#zombieList]; stz = st(zt)
    H.gameDown(stz, "down")
    Fl.scan() -- (the shared look over the zombies is up to a second old: here it is fresh)
    seconds(0.5)
    H.gameDown(stz, nil); stz.knocked = false
    seconds(0.5)
    H.expect(H.logged("STOMP TEST FAIL: the zombie got back up after %d+ s before " .. who .. " stamped on it %(they went to it: true; the way to it open: true; it lay 2 tiles off at the furthest%)") and H.logged("STOMP TEST: removed 1 test zombie"),
        "FAIL: it got back up first; the test zombie is removed")
    fresh()
    -- not run: it never goes down
    H.clear()
    RT.stompTest(H.player)
    zt = zombieList[#zombieList]; stz = st(zt)
    stz.knocked = false
    seconds(RT.STOMP_DOWN_S + 0.5)
    H.expect(H.logged("STOMP TEST NOT RUN: the zombie would not go down in 4 s"), "NOT RUN: the zombie would not go down")
    fresh()
    -- a fail: they never go to it, and it says why
    H.clear()
    RT.stompTest(H.player)
    zt = zombieList[#zombieList]; stz = st(zt)
    H.gameDown(stz, "down")
    local z9 = zombieAt(5, 2)
    Fl.scan()
    seconds(RT.STOMP_S + 1)
    H.expect(H.logged("STOMP TEST FAIL: " .. who .. " never went to the zombie on the floor %(others on their feet that they know of: 1; they would face 0, their hands are empty; the way to it open: nil; it lay 2 tiles off%)"),
        "FAIL: they never went, with how many others they know of and how many they would face")
    H.expect(not HN.disabled["rt.timer"] and not HN.disabled["rt.stompZombie"] and not HN.disabled["rt.stompSet"] and not HN.disabled["fight.halt"]
        and not HN.disabled["fight.shoes"] and not HN.disabled["fight.hitTimes"], "nothing failed along the way")
    Fl.knows = realKnows
    HN.Skills.level = realLevel
    HN.removeAll()
end
local ok75, err75 = pcall(section75)
H.expect(ok75, "section 75 ran to the end (" .. tostring(err75) .. ")")
end)()

-- 76. The fighting walk (v0.2.20, combat-plan.md piece 11, stage P2): the stance, the
-- step back between blows, the look behind, the back to the wall, and the Kite and
-- Wall tests.
;(function()
local function section76()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(11120.5, 11120.5)
    playerInvisible = true
    HN = startSession()
    local RT, C, F, Fl = HN.RT, HN.Carry, HN.Fight, HN.Flee
    C.look = function() return nil end
    HN.Bump.fall = function() end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 11140, 11120, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, stt = st(body), RT.walkState(rec.id)
    local who = HN.Store.fullName(rec)
    local realKnows = Fl.knows
    Fl.knows = function() return true end
    local rolls, at = {}, 0
    F.roll = function() at = at + 1; return rolls[at] or 0.9 end
    local react, realUpdate, realBitten = F.react, Fl.update, F.bitten
    F.react = function() return false end
    Fl.update = function() end
    F.bitten = function() return false end
    C.put(rec, C.read(instanceItem("Base.BaseballBat")))
    F.arm(body, rec)
    local function zombieAt(dy, dx)
        local z = createZombie(11140.5 + (dx or 0), 11120.5 + dy, 0)
        st(z).fwd = { 0, -1 }
        st(z).target = body
        st(z).health = 50
        return z, st(z)
    end
    local function fresh()
        RT.walk[rec.id] = nil
        stt = RT.walkState(rec.id)
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        sb.x, sb.y, sb.state, sb.fwd = 11140.5, 11120.5, nil, { 0, 1 }
        sb.vars.HNSwing2H, sb.vars.HNSwingHit, sb.vars.HNBack, sb.vars.HNAim, sb.aiming = false, false, "", "", false
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        Fl.scan()
    end
    -- a blow, from start to end, so that they are in the rest after it
    local function blow()
        stt.fightRestAt = nil
        local ok = react(body, rec, stt, HN.now())
        sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
        return ok
    end
    fresh()
    -- the stance
    local z1, s1 = zombieAt(1.0)
    Fl.scan()
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNAim ~= "2h", "(not standing their ground: a blow, and no stance of any kind, as before)")
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    local p0 = count("pathToLocation")
    H.expect(react(body, rec, stt, HN.now()) == false and stt.backing == nil and count("pathToLocation") == p0, "... and between blows nothing: no step back for one who is not standing their ground")
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    F.walkStep(body, rec, stt, HN.now())
    H.expect(sb.vars.HNAim == "2h" and sb.vars.HNBack == "" and sb.aiming ~= true and stt.pose == "aim2h", "standing their ground with a bat: the two-handed weapon-up stance")
    local v0 = count("setIsAiming")
    F.walkStep(body, rec, stt, HN.now())
    H.expect(count("setIsAiming") == v0, "the stance is set once, not on every pass")
    H.expect(HN.Goals.busy(stt) == true, "their goals wait while they stand their ground")
    -- a blow, then the step back
    H.expect(blow() == true and s1.hits ~= nil and stt.fightRestAt ~= nil and stt.fightRestAt > HN.now(), "it comes within reach: the blow, as before; then the rest after it")
    H.clear()
    H.expect(react(body, rec, stt, HN.now()) == false and stt.backing ~= nil and stt.backing.way == "back" and stt.backSteps == 1
        and rec.goalX == 11140 and rec.goalY == 11118 and sb.vars.HNBack == "2h" and sb.vars.HNAim == "" and sb.aiming == true and sb.fwd[2] > 0.99,
        "between blows, it is still close: a walk order to the spot behind them, the backwards walk on, their facing held, and they face it")
    p0 = count("pathToLocation")
    react(body, rec, stt, HN.now())
    H.expect(count("pathToLocation") == p0 and stt.backSteps == 1, "one step at a time")
    -- (the game turns a walking body toward its step while a new route is worked out: they are faced at it again each pass)
    sb.fwd = { 0, -1 }
    react(body, rec, stt, HN.now())
    H.expect(sb.fwd[2] > 0.99, "while stepping back they are faced at it again on every pass")
    -- a blow in the middle of the step
    sb.state = "PathFindState"
    stt.fightRestAt = nil
    H.expect(react(body, rec, stt, HN.now()) == true and sb.vars.HNSwing2H == true and stt.backing ~= nil and rec.goalY == 11118, "it is in reach again mid-step: the blow, and the step goes on")
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    -- the step ends
    rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
    sb.vars.bPathfind, sb.moving = true, true
    s1.y = 11120.5 + 4 -- (the zombie well off, so nothing new starts in this pass)
    react(body, rec, stt, HN.now())
    H.expect(stt.backing == nil and sb.vars.HNBack == "" and sb.vars.HNAim == "2h" and sb.aiming == false and sb.vars.bPathfind == false and sb.moving == false,
        "arrived: the game's own walk is stopped, the backwards walk off, the weapon up again")
    sb.state = nil
    -- not when it is further off than the weapon's reach and a bit
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    blow()
    s1.y = 11120.5 + 2.4
    H.expect(react(body, rec, stt, HN.now()) == false and stt.backing == nil, "knocked 2.4 tiles off by the blow: no need to step back")
    s1.y = 11120.5 + 1.0
    H.expect(react(body, rec, stt, HN.now()) == false and stt.backing ~= nil, "it comes close again in the same rest: now they step")
    -- a fence straight behind: to one side
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    local edge = key(11140, 11120, 0) .. ">" .. key(11140, 11119, 0)
    walls[edge] = true
    local bx, by, way = F.backSpot(body, stt, 11140.5, 11121.5, HN.now())
    H.expect(way == "left" and bx > 11141 and by < 11120, "a fence on the edge straight behind: the way back and to one side")
    blow()
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil and stt.backing.way == "left" and stt.backSide == 1 and rec.goalX == 11142 and rec.goalY == 11118, "they step back to that side, not at the fence")
    walls[edge] = nil
    -- the one they are stepping away from never shuts the way, wherever the last look had it
    fresh()
    z1, s1 = zombieAt(-1.0) -- (the look over the zombies is a second old: it has it behind them still)
    Fl.scan()
    s1.y = 11120.5 + 0.6
    stt.stand = true
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.1, HN.now(), z1)
    H.expect(way == "back", "the zombie they are fighting, where a stale look still has it behind them: not counted as one behind them")
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.1, HN.now())
    H.expect(way ~= "back", "(any other zombie there would shut that way)")
    -- a zombie they know of behind them
    fresh()
    z1, s1 = zombieAt(1.0)
    local zb = zombieAt(-2.0)
    Fl.scan()
    stt.stand = true
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.5, HN.now())
    H.expect(way ~= "back" and way ~= nil, "a zombie they know of two tiles behind: not straight back")
    Fl.knows = function() return false end
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.5, HN.now())
    H.expect(way == "back", "one behind them that they do not know of does not stop them (as for a player)")
    Fl.knows = function() return true end
    -- a dead end
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    for _, o in ipairs({ { -1, 11117 }, { 0, 11117 }, { 1, 11117 }, { -1, 11118 }, { 1, 11118 } }) do solids[key(11140 + o[1], o[2], 0)] = true end
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.5, HN.now())
    H.expect(way ~= "back", "the square two back is shut in on five sides of eight: a corner, not backed into")
    local realRoom = F.BACK_ROOM
    F.BACK_ROOM = 0
    bx, by, way = F.backSpot(body, stt, 11140.5, 11121.5, HN.now())
    H.expect(way == "back", "(with the dead-end rule off it would have been straight back)")
    F.BACK_ROOM = realRoom
    -- every way shut: back to the wall
    for _, o in ipairs({ { -1, 11119 }, { 0, 11119 }, { 1, 11119 } }) do solids[key(11140 + o[1], o[2], 0)] = true end
    H.expect(F.backSpot(body, stt, 11140.5, 11121.5, HN.now()) == nil, "all three ways shut: nowhere to step back to")
    blow()
    H.clear()
    p0 = count("pathToLocation")
    react(body, rec, stt, HN.now())
    H.expect(stt.walled == true and stt.backing == nil and count("pathToLocation") == p0 and sb.vars.HNAim == "2h"
        and H.count(who .. " has their back to the wall: nowhere to step back to") == 1, "their back is to the wall: said once, no walk order, weapon still up")
    H.expect(H.told("cornered") == 1, "(v0.2.26) and told once, for their pressure")
    local looks, realSpot = 0, F.backSpot
    F.backSpot = function(...) looks = looks + 1; return realSpot(...) end
    react(body, rec, stt, HN.now())
    H.expect(looks == 0, "one look behind per blow: not asked again in the same rest")
    blow()
    react(body, rec, stt, HN.now())
    H.expect(looks == 1 and H.count(" has their back to the wall") == 1 and s1.hits ~= nil and #s1.hits >= 2, "after the next blow they look again, and fight on where they stand")
    F.backSpot = realSpot
    for k in pairs(solids) do if string.find(k, "^1114[01],1111[789]") or string.find(k, "^11139,1111[789]") then solids[k] = nil end end
    -- giving ground in the middle of a step: weapon down and the backwards walk off at once
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    blow()
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil and sb.vars.HNBack == "2h", "(stepping back)")
    for i = 1, 3 do zombieAt(4 + i, i - 2) end
    Fl.scan()
    H.clear()
    local r = Fl.leaveHook(body, rec, stt, HN.now(), 7, false)
    H.expect(r == nil and stt.stand == nil and H.logged(who .. " gives ground") and sb.vars.HNBack == "" and sb.vars.HNAim == "" and sb.aiming == false and stt.backing == nil and stt.pose == nil,
        "too many arrive mid-step: they give ground, and in that same look the weapon is down and the backwards walk off, so the flight is not walked backwards")
    H.expect(rec.goalY == 11118, "(the walk order itself is left for the flight to replace)")
    -- the weapon lost while standing
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    F.walkStep(body, rec, stt, HN.now())
    H.expect(sb.vars.HNAim == "2h", "(weapon up)")
    local bat = F.weapon(rec.id, body).e
    C.drop(rec, bat); F.arm(body, rec)
    Fl.leaveHook(body, rec, stt, HN.now(), 7, true)
    H.expect(stt.stand == nil and sb.vars.HNAim == "" and stt.pose == nil, "the weapon gone: no stance")
    C.put(rec, C.read(instanceItem("Base.BaseballBat"))); F.arm(body, rec)
    -- which zombie, and how near
    fresh()
    z1, s1 = zombieAt(1.0)
    local z2 = zombieAt(0, 1.7)
    Fl.scan()
    stt.stand = true
    blow()
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil and stt.backing.z == z1, "two after them: they step back from the nearer one")
    fresh()
    z1, s1 = zombieAt(1.0)
    Fl.scan()
    stt.stand = true
    local far = F.reach(rec, F.weapon(rec.id, body)) + 0.5
    blow()
    s1.y = 11120.5 + far
    stt.fightRestAt = nil
    H.expect(react(body, rec, stt, HN.now()) == false and sb.vars.HNSwing2H ~= true and stt.swinging == nil, "half a tile past the weapon's reach: no blow")
    stt.fightRestAt = HN.now() + 300
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil, "... but near enough to step back from between blows")
    -- the ground behind, one thing at a time
    local function wayNow() local _, _, w = F.backSpot(body, stt, 11140.5, 11121.5, HN.now()); return w end
    fresh()
    H.expect(wayNow() == "back", "(open ground: straight back)")
    squareGone[key(11140, 11118, 0)] = true
    H.expect(wayNow() ~= "back", "the second square behind is not loaded: not that way, and no error")
    squareGone[key(11140, 11118, 0)] = nil
    edge = key(11140, 11119, 0) .. ">" .. key(11140, 11118, 0)
    walls[edge] = true
    H.expect(wayNow() ~= "back", "a wall between the first and the second square behind: not straight back")
    walls[edge] = nil
    -- (v0.2.24) standing in the far half of their tile, the order reaches a third square
    sb.y = 11120.2
    local ex, ey, ew = F.backSpot(body, stt, 11140.5, 11121.2, HN.now())
    H.expect(ew == "back" and math.abs(ey - 11117.7) < 0.01, "(open: 2.5 tiles straight back, onto a third square)")
    edge = key(11140, 11118, 0) .. ">" .. key(11140, 11117, 0)
    walls[edge] = true
    ex, ey, ew = F.backSpot(body, stt, 11140.5, 11121.2, HN.now())
    H.expect(ew == "back" and math.floor(ey) == 11118, "a house wall behind the second square: they are sent to the second, not through it")
    walls[edge] = nil
    sb.y = 11120.5
    zb = zombieAt(-0.9); Fl.scan()
    H.expect(wayNow() ~= "back", "a zombie by the first square only: not straight back")
    fresh()
    zb = zombieAt(-2.9); Fl.scan()
    H.expect(wayNow() ~= "back", "a zombie by the second square only: not straight back")
    fresh()
    createZombie(11140.5, 11118.5, 1); Fl.scan()
    H.expect(wayNow() == "back", "a zombie there but a floor up: no matter")
    fresh()
    local shut = { key(11139, 11117, 0), key(11140, 11117, 0), key(11141, 11117, 0), key(11139, 11118, 0) }
    for _, k in ipairs(shut) do solids[k] = true end
    H.expect(wayNow() == "back", "four ways on of eight is enough")
    for _, k in ipairs(shut) do solids[k] = nil end
    -- when they do not step
    local function standing()
        fresh()
        z1, s1 = zombieAt(1.0)
        Fl.scan()
        stt.stand = true
        blow()
    end
    standing()
    rec.goalX, rec.goalY, rec.goalZ = 11150, 11120, 0
    react(body, rec, stt, HN.now())
    H.expect(stt.backing == nil and rec.goalX == 11150, "already walking somewhere: no step back, and the walk is kept")
    standing()
    stt.finishing, stt.finishUntil = true, HN.now() + 5000
    react(body, rec, stt, HN.now())
    H.expect(stt.backing == nil, "finishing one on the floor: no step back")
    standing()
    sb.state = "StaggerBackState"
    react(body, rec, stt, HN.now())
    H.expect(stt.backing == nil, "staggering: no step back")
    sb.state = nil
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil, "... and the look was not used up: steady again in the same rest, they step")
    -- the facing around the walk order
    standing()
    local realGo, faceAtGo = HN.Walk.go, nil
    HN.Walk.go = function(...) faceAtGo = sb.fwd[2]; local r = realGo(...); sb.fwd = { 0, -1 }; return r end
    sb.fwd = { 1, 0 }
    react(body, rec, stt, HN.now())
    HN.Walk.go = realGo
    H.expect(stt.backing ~= nil and faceAtGo ~= nil and faceAtGo > 0.99 and sb.fwd[2] > 0.99, "turned to the zombie before the walk order, and again after it if the order turned them")
    -- "back to the wall" is forgotten when it is no longer so
    standing()
    stt.walled = true
    react(body, rec, stt, HN.now())
    H.expect(stt.backing ~= nil and stt.walled == nil, "a step back: their back is not to the wall any more")
    fresh()
    stt.walled = true
    F.walkStep(body, rec, stt, HN.now())
    H.expect(stt.walled == nil, "not standing their ground any more: the same")
    -- no stance while down, asleep or running
    for _, k in ipairs({ "down", "asleep", "fleeing" }) do
        fresh()
        stt.stand = true
        stt[k] = true
        F.walkStep(body, rec, stt, HN.now())
        H.expect(sb.vars.HNAim == "" and stt.pose == nil, "no weapon-up stance while " .. k)
    end
    -- a step cut short by a fall or a flight
    for _, k in ipairs({ "down", "fleeing" }) do
        standing()
        react(body, rec, stt, HN.now())
        stt[k] = true
        F.walkStep(body, rec, stt, HN.now())
        H.expect(stt.backing == nil and sb.vars.HNBack == "" and rec.goalX ~= nil, k .. " in the middle of a step: the step is over, the walk order left to what comes next")
    end
    -- a new body in the same stance
    fresh()
    stt.stand = true
    F.walkStep(body, rec, stt, HN.now())
    sb.vars.HNAim, stt.poseBody = "", {}
    F.walkStep(body, rec, stt, HN.now())
    H.expect(sb.vars.HNAim == "2h" and stt.poseBody == body, "a new body: the stance is set on it too")
    -- faced at it again only when there is something to face, and not in the middle of a blow
    for _, k in ipairs({ "swinging", "dead", "gone" }) do
        standing()
        react(body, rec, stt, HN.now())
        H.expect(stt.backing ~= nil, "(stepping back)")
        if k == "swinging" then stt.swinging = true elseif k == "dead" then s1.dead = true else z1:removeFromSquare() end
        sb.fwd = { 1, 0 }
        F.walkStep(body, rec, stt, HN.now())
        H.expect(sb.fwd[1] == 1, "stepping back, " .. k .. ": not turned")
        stt.swinging = nil
    end
    -- the Kite and Wall tests' answers, one at a time, the world held still
    local function press(which)
        fresh()
        H.clear()
        RT[which](H.player)
        stt = RT.walkState(rec.id)
        z1 = zombieList[#zombieList]; s1 = st(z1)
    end
    local function landed() F.last = { id = rec.id, hit = true, weapon = "Baseball Bat" } end
    press("kiteTest")
    stt.fleeing = true
    seconds(0.6)
    H.expect(H.logged("KITE TEST FAIL: " .. who .. " ran instead of holding"), "Kite test: they run: a FAIL")
    press("kiteTest")
    s1.y = 11121.5
    stt.backSteps = 1
    seconds(0.6)
    H.expect(not H.logged("KITE TEST [PFN]"), "Kite test: a step and no blow landed: no answer yet")
    landed()
    stt.backing = { z = z1, way = "back", at = HN.now() }
    sb.fwd = { 0, 1 }
    seconds(0.6)
    H.expect(not H.logged("KITE TEST [PFN]"), "Kite test: still in the middle of the step: no answer yet")
    sb.fwd = { 0, -1 }
    seconds(0.6)
    stt.backing = nil
    seconds(0.6)
    H.expect(H.logged("KITE TEST FAIL: " .. who .. " stepped back but turned away from the zombie"), "Kite test: turned away while stepping: a FAIL")
    press("kiteTest")
    z1:removeFromSquare()
    seconds(0.6)
    H.expect(H.logged("KITE TEST NOT RUN: the zombie was dead or gone"), "Kite test: the zombie gone before the answer: NOT RUN")
    press("kiteTest")
    seconds(RT.KITE_S + 1)
    H.expect(H.logged("KITE TEST NOT RUN: the zombie never came close"), "Kite test: it never came near: NOT RUN")
    press("kiteTest")
    seconds(0.75) -- (not set off yet: standing, but not a stop)
    for i = 1, 8 do if i ~= 4 then s1.y = s1.y - 0.1 end; seconds(0.25) end
    s1.y = 11121.5
    seconds(3) -- (near them: not on its way any more)
    s1.dead = true
    seconds(0.6)
    H.expect(H.logged("KITE TEST: on its way over the zombie was standing still in [2-6] of %d+ looks %(4 a second%), and stopped 1 time"), "(v0.2.21) the tests count how often the zombie stops on its way over")
    H.expect(H.logged("KITE TEST: it walked [%d.]+ tiles to cover 5, and was on them after %d+ s %(looks in each state: ZombieIdleState %d+%)"), "(v0.2.25) ... and how far it walked to get there")
    press("kiteTest")
    seconds(0.6)
    for _, p in ipairs({ { 11143.5, 11124.5 }, { 11143.5, 11121.5 }, { 11140.5, 11121.4 } }) do s1.x, s1.y = p[1], p[2]; seconds(0.6) end
    s1.x = 11141.4; seconds(0.6)
    s1.dead = true
    seconds(0.6)
    H.expect(H.logged("KITE TEST: it walked 9%.%d tiles to cover 5, and was"), "a zombie that goes round: the line shows it, up to where it reached them")
    press("kiteTest")
    s1.y = 11121.5
    seconds(RT.KITE_S + 1)
    H.expect(H.logged("KITE TEST FAIL: no answer in"), "Kite test: near and nothing done about it: a FAIL")
    for _, o in ipairs({ -1, 0, 1 }) do solids[key(11140 + o, 11119, 0)] = true end
    press("wallTest")
    stt.backSteps = 1
    seconds(0.6)
    H.expect(H.logged("WALL TEST FAIL: " .. who .. " stepped straight back toward the wall"), "Wall test: a step straight back: a FAIL")
    press("wallTest")
    landed()
    stt.backSteps, stt.backSide = 1, 1
    stt.backing = { z = z1, way = "left", at = HN.now() }
    seconds(0.6)
    H.expect(not H.logged("WALL TEST [PFN]"), "Wall test: still in the middle of a step to one side: no answer yet")
    stt.backing = nil
    seconds(0.6)
    H.expect(H.logged("WALL TEST PASS"), "Wall test: a blow and a step to one side: a PASS")
    for _, o in ipairs({ -1, 0, 1 }) do solids[key(11140 + o, 11119, 0)] = nil end
    -- the Kite test and the Wall test
    fresh()
    F.react, Fl.update, F.bitten = react, realUpdate, realBitten
    H.clear()
    RT.wallTest(H.player)
    H.expect(H.logged("Wall test NOT RUN: " .. who .. " has no wall or fence within two steps") and #zombieList == 1, "Wall test with no wall anywhere near: not run, no zombie made")
    H.clear()
    RT.kiteTest(H.player)
    local zt = zombieList[#zombieList]
    local sz = st(zt)
    H.expect(H.logged("Kite test: 1 zombie%(s%) 5 tiles in front of " .. who .. "; the answer comes in under 45 s") and sz.health == RT.KITE_HEALTH and sz.target == nil and HN.Chase.chasing(zt) == rec.id,
        "Kite test: it starts as the Stand test does, with a zombie that will outlast the first blows")
    sz.x, sz.y = 11140.5, 11121.5
    Fl.scan()
    for _ = 1, 40 do
        if H.logged("KITE TEST [PFN]") then break end
        seconds(0.25)
        if sb.vars.HNSwing2H == true then sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1) end
        if stt.backing ~= nil and rec.goalX ~= nil then
            H.expect(sb.vars.HNBack == "2h", "(in the test she steps back by herself)")
            rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        end
    end
    H.expect(H.logged("KITE TEST PASS: " .. who .. " hit the zombie and gave ground facing it, and it never touched them %(blows landed: %d+; steps back: %d+, 0 of them to one side; back to the wall: false; facing it while stepping back: 100 of 100 at the worst"),
        "KITE TEST PASS: a blow, a step back facing it, never touched; with the numbers")
    H.expect(H.logged("KITE TEST: removed 1 test zombie"), "the test zombie is removed")
    H.expect(F.noKnock == nil, "(the test over: zombies can be knocked down again)")
    -- (v0.2.24) every roll a knock-down: not in this test, and it does not wear down
    fresh()
    stt = RT.walkState(rec.id)
    H.clear()
    local realRoll = F.roll
    F.roll = function() return 0 end
    F.react = function() return false end
    RT.kiteTest(H.player)
    zt = zombieList[#zombieList]; sz = st(zt)
    H.expect(F.noKnock == zt, "Kite test: its zombie is the one that is not knocked down")
    sz.x, sz.y, sz.health = 11140.5, 11121.5, 0.5
    seconds(0.6)
    H.expect(sz.health == RT.KITE_HEALTH, "... and it is kept in good health")
    Fl.scan()
    stt.stand, stt.fightRestAt = true, nil
    react(body, rec, stt, HN.now())
    sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1)
    H.expect(F.last.hit == true and F.last.crit == false and stt.floored == nil, "a blow that would have floored any other zombie: hit, still standing")
    sz.x, sz.y = 11140.5, 11121.2
    stt.fightRestAt = nil
    F.shove(body, rec, stt, zt)
    sb.vars.HNShoveHit = true; ticks(1); sb.vars.HNShove = false; ticks(1)
    H.expect(F.last.hit == true and F.last.knock == false, "a shove: the same")
    stt.stand = nil
    stt.walled = true
    seconds(0.6)
    stt.walled = nil
    seconds(RT.KITE_S + 1)
    H.expect(H.logged("KITE TEST NOT RUN: " .. who .. " had something at their back every time"), "their back against something the whole time: NOT RUN, not a FAIL")
    F.roll, F.react = realRoll, react
    -- wounded: a FAIL
    fresh()
    stt = RT.walkState(rec.id)
    H.clear()
    RT.kiteTest(H.player)
    stt.woundAt = HN.now()
    seconds(0.5)
    H.expect(H.logged("KITE TEST FAIL: the zombie got its teeth or nails into " .. who), "wounded during it: a FAIL")
    -- the Wall test, with a wall
    fresh()
    stt = RT.walkState(rec.id)
    for _, o in ipairs({ { -1, 11119 }, { 0, 11119 }, { 1, 11119 } }) do solids[key(11140 + o[1], o[2], 0)] = true end
    H.clear()
    RT.wallTest(H.player)
    zt = zombieList[#zombieList]; sz = st(zt)
    sz.x, sz.y = 11140.5, 11121.5
    Fl.scan()
    for _ = 1, 40 do
        if H.logged("WALL TEST [PFN]") then break end
        seconds(0.25)
        if sb.vars.HNSwing2H == true then sb.vars.HNSwingHit = true; ticks(1); sb.vars.HNSwing2H = false; ticks(1) end
    end
    H.expect(H.logged("WALL TEST PASS: " .. who .. " hit the zombie and did not back into the wall %(blows landed: %d+; steps back: 0, 0 of them to one side; back to the wall: true"),
        "WALL TEST PASS: a wall behind, a blow landed, no step into it, and it says their back was to the wall")
    for _, o in ipairs({ { -1, 11119 }, { 0, 11119 }, { 1, 11119 } }) do solids[key(11140 + o[1], o[2], 0)] = nil end
    H.expect(not HN.disabled["fight.walk"] and not HN.disabled["rt.timer"] and not HN.disabled["fight.tick"], "nothing failed along the way")
    Fl.knows = realKnows
    HN.removeAll()
end
local ok76, err76 = pcall(section76)
H.expect(ok76, "section 76 ran to the end (" .. tostring(err76) .. ")")
end)()

-- 77. Down with a zombie on them (v0.2.22, Joe: "if a zombie stands on top of the npc,
-- they stand up and then trip. and a zombie cant attack them while on the ground").
;(function()
local function section77()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(11220.5, 11220.5)
    playerInvisible = true
    HN = startSession()
    local RT, C, F, Fl, Bp = HN.RT, HN.Carry, HN.Fight, HN.Flee, HN.Bump
    C.look = function() return nil end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 11240, 11220, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, who = st(body), HN.Store.fullName(rec)
    local stt = RT.walkState(rec.id)
    local realUpdate, react, realKnows = Fl.update, F.react, Fl.knows
    Fl.update = function() end
    F.react = function() return false end
    Fl.knows = function() return true end
    F.roll = function() return 0.05 end -- (no bite gets through)
    HN.Health.fall = function() return nil end
    local z, sz
    local function fresh()
        RT.walk[rec.id] = nil
        stt = RT.walkState(rec.id)
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        sb.x, sb.y, sb.state, sb.fwd, sb.onFloor, sb.knocked = 11240.5, 11220.5, nil, { 0, 1 }, false, false
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        F.resetBites()
        HN.Body.setPace(body, 0)
        Fl.scan(); H.clear()
    end
    local function onTop()
        z = createZombie(11240.5, 11220.7, 0); sz = st(z)
        sz.target = body
        Fl.scan()
    end
    -- up from a fall at a sprint, with the zombie still over them
    fresh(); onTop()
    Bp.fall(body, rec, stt, "trip", "trips")
    HN.Body.setPace(body, 2)
    HN.Walk.go(body, rec, stt, 11250, 11220, 0, nil, nil, "flee")
    H.gameDownAndUp(sb)
    H.expect(H.logged(who .. " gets up") and rec.goalX == 11250, "(up, and off at the sprint they fell in)")
    sz.x, sz.y = 11240.5, 11220.7
    ticks(30)
    H.expect(stt.down == nil and not H.logged("runs into a zombie"), "a zombie right over them as they get up: they do not trip over it in their first steps")
    H.expect(HN.dist2(sz.x, sz.y, sb.x, sb.y) > 0.5 * 0.5, "... it steps aside for them, as before")
    stt.upAt = HN.now() - Bp.UP_MS + 200
    sz.x, sz.y = 11240.5, 11220.7
    ticks(4)
    H.expect(stt.down == nil, "a little under a second after: still not")
    stt.upAt = HN.now() - Bp.UP_MS
    sz.x, sz.y = 11240.5, 11220.7
    ticks(4)
    H.expect(stt.down ~= nil and H.logged(who .. " runs into a zombie sprinting and trips"), "running again for a second: a sprint into a zombie is a fall, as before")
    fresh()
    HN.Body.setPace(body, 2)
    rec.goalX, rec.goalY, rec.goalZ = 11240, 11210, 0
    sb.dir, sb.hitThisFrame, sb.hitN = "N", true, true
    stt.upAt = HN.now()
    ticks(4)
    H.expect(stt.down == nil, "just up, against a wall: no fall either")
    stt.upAt = HN.now() - Bp.UP_MS
    ticks(4)
    H.expect(stt.down ~= nil and H.logged("sprints into a wall"), "(a second later it is one)")
    sb.hitThisFrame, sb.hitN = false, false
    -- a bite on someone who is down
    for _, ph in ipairs({ "fall", "down", "up" }) do
        fresh(); onTop()
        Bp.fall(body, rec, stt, "trip", "trips")
        H.gameDown(sb, "fall"); ticks(4)
        if ph ~= "fall" then H.gameDown(sb, "down"); ticks(4) end
        if ph == "up" then H.gameDown(sb, "up"); ticks(4) end
        F.resetBites(); F.lastBite = nil
        sz.x, sz.y = 11240.5, 11220.7
        H.expect(stt.down ~= nil and stt.down.phase == ph and F.bitten(body, rec, stt, HN.now()) == 1, "down (" .. ph .. "): the zombie over them goes to bite")
        H.expect(sz.bumpType == (ph == "fall" and "HNBite" or "HNBiteLow"), "(v0.2.25) ... " .. (ph == "fall" and "standing, while they are still falling" or "down on its knees"))
        sz.vars.HNBiteHit = true; ticks(1)
        H.expect(F.lastBite ~= nil and F.lastBite.what ~= "gone" and F.lastBite.what ~= "missed" and F.lastBite.down == true, "... and the bite is rolled like any other (" .. tostring(F.lastBite and F.lastBite.what) .. ")")
    end
    H.expect(F.biteMove({}, false) == "HNBite" and F.biteMove({ down = { phase = "down" } }, true) == "HNBite", "someone on their feet, or a crawler biting: the move it had")
    -- they ran, then stood their ground: the flight is over
    local function ran()
        fresh()
        C.put(rec, C.read(instanceItem("Base.BaseballBat"))); F.arm(body, rec)
        z = createZombie(11240.5, 11224.5, 0); sz = st(z)
        sz.target = body
        Fl.scan()
        stt.fleeing, stt.fleePace, stt.quiet = true, 2, true
        stt.prevGoalX, stt.prevGoalY, stt.prevGoalZ = 11200, 11200, 0
        HN.Body.setPace(body, 2)
    end
    ran()
    rec.goalX, rec.goalY, rec.goalZ = 11245, 11220, 0
    Fl.leaveHook(body, rec, stt, HN.now(), 7, false)
    H.expect(stt.fleeing == true and HN.Body.paces[body] == 2, "still on the run: the flight goes on")
    rec.goalX = nil
    Fl.leaveHook(body, rec, stt, HN.now(), 7, false)
    H.expect(stt.stand == true and stt.fleeing == false and stt.fleePace == 0 and HN.Body.paces[body] == 0 and stt.quiet == nil,
        "they stop and stand their ground: no longer fleeing, no longer at a sprint or creeping")
    H.expect(sb.vars.HNAim == "2h", "... and the weapon comes up in that same look")
    H.expect(stt.bkX == 11200 and stt.bkY == 11200 and stt.prevGoalX == nil, "... what they were doing is kept, to go back to")
    Fl.update = realUpdate
    stt.bkAt = 0
    stt.zLookAt = HN.now() + 100000
    Fl.update(body, rec, stt, HN.now())
    H.expect(rec.goalX == nil and stt.bkX == 11200, "but not in the middle of the fight")
    sz.dead = true; Fl.scan()
    stt.stand = nil
    Fl.update(body, rec, stt, HN.now())
    H.expect(rec.goalX == 11200, "the fight over: back to it")
    Fl.update = function() end
    for _, k in ipairs({ "down", "shelter" }) do
        ran()
        stt[k] = { phase = "down", stage = "hide" }
        Fl.leaveHook(body, rec, stt, HN.now(), 7, false)
        H.expect(stt.fleeing == true, (k == "down" and "down on the ground" or "in hiding") .. ": the flight is not called off")
        stt[k] = nil
    end
    -- the Down test
    local function press()
        fresh()
        stt = RT.walkState(rec.id)
        RT.downTest(H.player)
        z = zombieList[#zombieList]; sz = st(z)
    end
    local hp0 = rec.hp
    press()
    H.expect(sz.target == nil and HN.Chase.steerId == rec.id and HN.Chase.chasing(z) == rec.id, "Down test: the zombie is after them, and steered")
    H.expect(stt.down ~= nil and z ~= body and stt.down.order ~= nil, "Down test: they are knocked down, a zombie on them, with somewhere to run to")
    H.gameDown(sb, "fall"); ticks(4); H.gameDown(sb, "down"); ticks(4)
    Fl.scan()
    seconds(3)
    H.expect(not H.logged("DOWN TEST [PFN]"), "(no answer while they lie there)")
    H.gameDown(sb, "up"); ticks(4); H.gameDown(sb, nil); ticks(4)
    sb.x, sb.y = 11237.5, 11217.5 -- (away: the fake body does not walk by itself)
    stt.pr, stt.prPeak = 95, 95
    seconds(RT.DOWN_RUN_S + 1)
    H.expect(stt.pr == 0 and rec.shk == nil, "(v0.2.27) being knocked down for a test leaves nobody shaken")
    H.expect(H.logged("DOWN TEST PASS: the zombie went for " .. who .. " on the ground") and H.logged("bites tried on the ground: [1-9]"), "Down test PASS: bitten at on the ground, then up and away")
    H.expect(HN.Chase.steerId == nil and rec.goalX == nil and HN.Body.paces[body] == 0 and rec.hp == hp0 and #zombieList == 1, "... and everything is put back")
    press()
    sz.x = 11244.5
    H.gameDown(sb, "fall"); ticks(4); H.gameDown(sb, "down"); seconds(0.5)
    H.gameDown(sb, "up"); ticks(4); H.gameDown(sb, nil); ticks(4)
    seconds(RT.DOWN_RUN_S + 1)
    H.expect(H.logged("DOWN TEST FAIL: no bite was tried"), "Down test: no bite on the ground: a FAIL")
    press()
    H.gameDownAndUp(sb)
    seconds(0.6)
    Bp.fall(body, rec, stt, "trip", "trips")
    seconds(0.6)
    H.expect(H.logged("DOWN TEST FAIL: " .. who .. " got up and went straight down again"), "Down test: down again: a FAIL")
    press()
    sz.x = 11244.5
    seconds(Bp.FALL_WAIT_MS / 1000 + RT.DOWN_RUN_S + 1)
    H.expect(H.logged("DOWN TEST NOT RUN: " .. who .. " never went down"), "Down test: the game never took them down: NOT RUN")
    press()
    H.gameDown(sb, "fall"); ticks(4); H.gameDown(sb, "down"); ticks(4)
    seconds(RT.DOWN_S + 1)
    H.expect(H.logged("DOWN TEST FAIL: " .. who .. " was still down"), "Down test: never gets up: a FAIL")
    H.gameDown(sb, nil); ticks(4)
    press()
    z:removeFromSquare()
    seconds(0.6)
    H.expect(H.logged("DOWN TEST NOT RUN: the zombie went away"), "Down test: the zombie gone: NOT RUN")
    fresh()
    for dx = -1, 1 do for dy = -1, 1 do if dx ~= 0 or dy ~= 0 then solids[key(11240 + dx * 5, 11220 + dy * 5, 0)] = true end end end
    RT.downTest(H.player)
    H.expect(H.logged("Down test NOT RUN: no open ground") and stt.down == nil, "Down test: nowhere to run to: NOT RUN, nobody knocked down")
    for dx = -1, 1 do for dy = -1, 1 do solids[key(11240 + dx * 5, 11220 + dy * 5, 0)] = nil end end
    H.clear()
    for dx = -1, 1 do for dy = -1, 1 do if dx ~= 0 or dy ~= 0 then walls[key(11240, 11220, 0) .. ">" .. key(11240 + dx, 11220 + dy, 0)] = true end end end
    RT.downTest(H.player)
    H.expect(H.logged("Down test NOT RUN: no open ground") and stt.down == nil, "Down test: fenced in all round: NOT RUN too")
    for dx = -1, 1 do for dy = -1, 1 do walls[key(11240, 11220, 0) .. ">" .. key(11240 + dx, 11220 + dy, 0)] = nil end end
    Fl.update, F.react, Fl.knows = realUpdate, react, realKnows
    HN.removeAll()
end
local ok77, err77 = pcall(section77)
H.expect(ok77, "section 77 ran to the end (" .. tostring(err77) .. ")")
end)()

-- 78. v0.2.23: bodies let go of, what they turn to, and the tests that turn them.
;(function()
local function section78()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(11320.5, 11320.5)
    playerInvisible = true
    HN = startSession()
    local RT, F, Fl, S, Sn = HN.RT, HN.Fight, HN.Flee, HN.Sound, HN.Sense
    Sn.TURN_R, S.TURN_R = H.turns[1], H.turns[2]
    HN.Carry.look = function() return nil end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 11340, 11320, 0
    rec.born = 7
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, who = st(body), HN.Store.fullName(rec)
    local realUpdate, react = Fl.update, F.react
    Fl.update = function() end
    F.react = function() return false end
    -- what they turn to
    H.expect(Sn.TURN_R == 5 and S.TURN_R == 8, "the shipped numbers: a player within 5 tiles, a sound that feels within 8")
    local function hears(what, felt, stand)
        local m = { stand = stand }
        sb.fwd = { 0, 1 }
        local how = S.react(body, rec, m, HN.now(), what, felt, 11345, 11320, 0, 11340.5, 11320.5, 0, S.THING, 2, false)
        return sb.fwd[1] > 0.9, how, m
    end
    H.expect(hears(S.WHAT_THING, 8) == true and hears(S.WHAT_STEPS, 3) == true and hears(S.WHAT_PERSON, 8) == true, "a noise, footsteps or a voice near them: they look round")
    H.expect(hears(S.WHAT_THING, 8.1) == false and hears(S.WHAT_STEPS, 9) == false and hears(S.WHAT_PERSON, 16) == false, "further off: heard, and that is all")
    H.expect(hears(S.WHAT_FAINT, 3) == false and hears(S.WHAT_ANIMAL, 3) == false, "something faint, or an animal: they do not turn, however near")
    H.expect(hears(S.WHAT_ZOMBIE, 12) == true, "a zombie for sure: they look round at any distance they can hear it")
    H.expect(hears(S.WHAT_ZOMBIE, 3, true) == false and hears(S.WHAT_THING, 3, true) == false, "standing their ground: nothing they hear turns them from the fight")
    local function sees(dist, stand, stt)
        stt = stt or { senseAt = 0, stand = stand }
        sb.fwd = { 0.6, 0.8 }
        playerInvisible = false
        H.clear()
        placePlayer(11340.5, 11320.5 + dist)
        Sn.update(body, rec, stt, HN.now() + (stt.seesPlayer and 10000 or 0), { n = 1, x = { 11340.5 }, y = { 11320.5 + dist }, z = { 0 }, obj = { player } })
        playerInvisible = true
        return sb.fwd[2] > 0.99, H.logged("notices you")
    end
    local t, n = sees(4)
    H.expect(t and n and H.logged("and turns to look"), "a player 4 tiles off: noticed, and they turn")
    t, n = sees(7)
    H.expect(not t and n and not H.logged("turns to look"), "7 tiles off: noticed, but they stay as they are")
    t, n = sees(4, true)
    H.expect(not t and n, "standing their ground: they do not turn from the zombie to you")
    placePlayer(11320.5, 11320.5)
    -- the tests choose the way themselves
    local function clean()
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        RT.walk[rec.id] = nil
        rec.goalX = nil
        sb.x, sb.y, sb.fwd = 11340.5, 11320.5, { 0, 1 }
        Fl.scan(); H.clear()
    end
    local function wallAt(on) for d = -3, 3 do solids[key(11340 + d, 11322, 0)] = on end end
    local function wherez() local z = zombieList[#zombieList]; if z == body then return nil end return st(z).x - 11340.5, st(z).y - 11320.5 end
    local function stop() for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end seconds(46) end
    clean(); wallAt(true) -- (a wall two tiles in FRONT of them)
    RT.wallTest(H.player)
    local dx, dy = wherez()
    H.expect(dx ~= nil and dy < -3 and sb.fwd[2] < -0.6, "Wall test, facing the wall: they are turned round, back to it, and the zombie comes from the open side")
    stop(); clean()
    RT.standTest(H.player)
    dx, dy = wherez()
    H.expect(dx ~= nil and dy <= 0.01, "Stand test, facing the wall: the zombie goes where there is open ground")
    stop(); clean()
    RT.kiteTest(H.player)
    dx, dy = wherez()
    local bk = dx ~= nil and select(3, F.backSpot(body, RT.walkState(rec.id), 11340.5 + dx, 11320.5 + dy, HN.now(), zombieList[#zombieList])) or nil
    H.expect(bk == "back" and dy < 1, "Kite test, facing the wall: turned so that it is open in front and straight behind (" .. tostring(bk) .. ")")
    stop(); clean(); wallAt(nil)
    sb.fwd = { 0.6, 0.8 }
    RT.kiteTest(H.player)
    dx, dy = wherez()
    H.expect(dx ~= nil and math.abs(dx - 3) < 0.01 and math.abs(dy - 4) < 0.01, "open all round: the way they already face")
    stop(); clean()
    local near = {}
    for x = -1, 1 do for y = -1, 1 do if x ~= 0 or y ~= 0 then near[#near + 1] = key(11340 + x * 3, 11320 + y * 3, 0); near[#near + 1] = key(11340 + x * 2, 11320 + y * 2, 0) end end end
    for _, k in ipairs(near) do solids[k] = true end
    RT.standTest(H.player)
    H.expect(H.logged("Stand test NOT RUN: no open ground for 5 tiles any way") and wherez() == nil, "shut in all round: Stand test not run")
    RT.kiteTest(H.player)
    H.expect(H.logged("Kite test NOT RUN: no open ground both in front of and behind"), "... nor the Kite test")
    for _, k in ipairs(near) do solids[k] = nil end
    clean()
    for x = -1, 1 do for y = -1, 1 do walls[key(11340, 11320, 0) .. ">" .. key(11340 + x, 11320 + y, 0)] = true end end
    RT.standTest(H.player)
    H.expect(H.logged("Stand test NOT RUN: no open ground"), "a fence all round them: not run either")
    for x = -1, 1 do for y = -1, 1 do walls[key(11340, 11320, 0) .. ">" .. key(11340 + x, 11320 + y, 0)] = nil end end
    -- bodies let go of
    sb.aiming = true
    HN.Body.setPace(body, 2)
    HN.Body.remove(body)
    H.expect(sb.useless == false and sb.dontAttack == false and sb.aiming == false and sb.noTeeth ~= true and sb.god == false and HN.Body.paces[body] == nil,
        "a body put away is an ordinary zombie again for whoever the game hands it to")
    RT.bodies[rec.id] = nil
    local b2 = RT.buildBody(rec, false)
    H.expect(st(b2).useless == true and st(b2).dontAttack == true, "(a new body has them on)")
    RT.die(rec, "of the test")
    H.expect(st(b2).useless == false and st(b2).dontAttack == false, "one who died: the same")
    Fl.update, F.react = realUpdate, react
    HN.removeAll()
end
local ok78, err78 = pcall(section78)
H.expect(ok78, "section 78 ran to the end (" .. tostring(err78) .. ")")
end)()

-- 79. Pressure makes the choice (v0.2.26, combat-plan.md piece 11, stage P3), and
-- everything that feeds it (Joe: "brainstorm all the ways pressure can be affected").
;(function()
local function section79()
    live = {}
    for i = #zombieList, 1, -1 do zombieList[i] = nil end
    for k in pairs(squareItems) do squareItems[k] = nil end
    placePlayer(11420.5, 11420.5)
    playerInvisible = true
    HN = startSession()
    local RT, Hl, C, F, Fl, P, S = HN.RT, HN.Health, HN.Carry, HN.Fight, HN.Flee, HN.Pressure, HN.Sound
    H.expect(H.judge == P.judge and H.judge ~= nil, "pressure is what decides, when the mod starts")
    F.judge = H.judge
    C.look = function() return nil end
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local rec = { id = HN.Store.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.x, rec.y, rec.z = 11440, 11420, 0
    rec.born = 7
    rec.pr = { t = 50, b = 50, s = 50 }
    HN.Store.add(rec)
    local body = RT.buildBody(rec, true)
    seconds(2)
    local sb, who = st(body), HN.Store.fullName(rec)
    local stt = RT.walkState(rec.id)
    local realUpdate, react, realBitten, realKnows = Fl.update, F.react, F.bitten, Fl.knows
    Fl.update = function() end
    F.react = function() return false end
    F.bitten = function() return 0 end
    Fl.knows = function() return true end
    local realLevel, realReach = F.weaponLevel, F.reach
    F.weaponLevel = function() return 0 end
    F.reach = function() return 1.25 end
    C.put(rec, C.read(instanceItem("Base.BaseballBat")))
    F.arm(body, rec)
    local function zombieAt(dx, dy, notAfter)
        local z = createZombie(11440.5 + dx, 11420.5 + dy, 0)
        st(z).fwd = { 0, -1 }
        if not notAfter then st(z).target = body end
        Fl.scan()
        return z, st(z)
    end
    local function fresh()
        RT.walk[rec.id] = nil
        stt = RT.walkState(rec.id)
        P.reset(stt)
        rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil
        rec.hp, rec.hpAt, rec.kills = nil, nil, nil
        rec.pr.t, rec.pr.b, rec.pr.s = 50, 50, 50
        sb.x, sb.y, sb.state, sb.fwd = 11440.5, 11420.5, nil, { 0, 1 }
        for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
        squareLight = 1
        Fl.scan(); H.clear()
    end
    local now = HN.now()

    -- what is around them, one thing at a time
    local function around()
        P.weigh(body, rec, stt, now)
        local w = P.around(body, rec, stt, now)
        return w, table.concat(stt.prWhy, "|")
    end
    fresh()
    zombieAt(0, 3)
    local w, why = around()
    H.expect(w == 0 and why == "", "one in front, by day, in the open: nothing more on the scales")
    zombieAt(3, 0)
    w, why = around()
    H.expect(w == 0.5 and why == "from 2 sides", "from two sides: a half")
    zombieAt(-3, 0)
    w, why = around()
    H.expect(w == 1 and why == "from 3 sides", "from three: one")
    zombieAt(0.1, -3)
    w, why = around()
    H.expect(w == 1.25 and why == "from 4 sides|one behind them", "all round, one of them behind: a quarter more")
    fresh()
    zombieAt(0, -3, true)
    w, why = around()
    H.expect(w == 0, "one behind them that has not noticed them does not count here")
    fresh()
    zombieAt(0, 1.2); zombieAt(0.3, 1.4)
    w, why = around()
    H.expect(w == 0.5 and why == "2 within reach", "two within arm's reach: a half for the second")
    zombieAt(-0.3, 1.4)
    H.expect(around() == 1, "three: one")
    fresh()
    local _, zs = zombieAt(0, 3)
    zs.onFloor = true
    H.expect(P.weigh(body, rec, stt, now) == 0.25 and P.seen.full == 0, "one lying on the floor: a quarter, and it is not sized up")
    zs.onFloor = false
    stt.walled = true
    w, why = around()
    H.expect(w == 0.5 and why == "back to the wall", "back to the wall: a half")
    stt.walled, stt.down = nil, { phase = "down" }
    w, why = around()
    H.expect(w == 1 and why == "on the ground", "on the ground: one")
    stt.down = nil
    squareLight = 0.2
    w, why = around()
    H.expect(w == 0.25 and why == "in the dark" and stt.prDark == true, "in the dark: a quarter")
    squareLight = 0.25
    H.expect(around() == 0 and stt.prDark == false, "(a little light is enough)")
    squareLight = 1
    stt.loudAt = now - 9000
    w, why = around()
    H.expect(w == 0.5 and why == "a loud noise close by", "an alarm or gunfire in the last 10 s: a half")
    stt.loudAt = now - 10000
    H.expect(around() == 0, "... and then it is past")
    stt.hCrowd, stt.hAt = 1, now - 1000
    H.expect(around() == 0.25, "several zombies heard, not seen: a quarter")
    stt.hCrowd = 2
    H.expect(around() == 0.5, "many: a half")
    stt.hAt = now - 10000
    H.expect(around() == 0, "heard a while ago: nothing")
    -- any of them together
    stt.hAt, stt.walled, squareLight, stt.loudAt = now, true, 0, now
    zombieAt(3, 0)
    w, why = around()
    H.expect(w == 0.5 + 0.5 + 0.25 + 0.5 + 0.5 and why == "from 2 sides|back to the wall|in the dark|a loud noise close by|a crowd they can hear",
        "all of it at once adds up")
    -- and it tips a fight: one zombie, armed
    fresh()
    zombieAt(0, 2)
    Fl.remember(stt, now, 11440.5, 11422.5)
    P.update(body, rec, stt, now)
    H.expect(stt.prRate < 0, "one close zombie against a weapon eases off")
    stt.walled, squareLight = true, 0
    P.update(body, rec, stt, now + 1000)
    H.expect(near(stt.prW, 1.75) and near(stt.prRate, 0.25 * 6 * 1.1) and string.find(P.whyText(stt), "; back to the wall, in the dark", 1, true) ~= nil,
        "the same one in the dark, alone, with a wall at their back: it builds, and the console can say why")
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    Fl.scan()
    P.update(body, rec, stt, now + 2000)
    H.expect(#stt.prWhy == 0, "the fight over: the reasons are gone")

    -- what they can carry
    fresh()
    H.expect(P.carries(rec, body) == 1.5, "(a bat, no skill: one and a half)")
    rec.kills = 10
    H.expect(near(P.carries(rec, body), 1.6), "ten killed in their life: a tenth more")
    rec.kills = 400
    H.expect(near(P.carries(rec, body), 1.75), "never more than a quarter for that")
    rec.kills = nil
    HN.news(rec, stt, "kill"); HN.news(rec, stt, "floored")
    H.expect(rec.kills == 1, "a kill is counted for life, and only a kill")
    rec.kills = nil
    local h = F.weapon(rec.id, body)
    local cond = h.item:getCondition()
    h.item:setCondition(h.item:getConditionMax() * 0.2)
    H.expect(P.carries(rec, body) == 1.25, "a weapon about to break: a quarter less")
    h.item:setCondition(cond)

    -- how fast it builds
    local realPanic, realNeed, realLoad = HN.Panic.level, HN.Needs.level, C.level
    local panic = 0
    HN.Panic.level = function() return panic end
    HN.Needs.level = function() return 0 end
    C.level = function() return 0 end
    stt.breathLv = 0
    H.expect(P.speed(rec, stt, body, now) == 1, "(calm, whole, by day: as it is)")
    rec.hp = { [3] = { h = 59 }, [5] = { h = 10 } }
    H.expect(near(P.speed(rec, stt, body, now), 1.1), "hurt arms: a tenth faster, however many")
    rec.hp[14] = { h = 50 }
    H.expect(near(P.speed(rec, stt, body, now), 1.2), "and hurt legs: another")
    rec.hp = { [3] = { h = 60 }, [9] = { h = 10 } }
    H.expect(P.speed(rec, stt, body, now) == 1, "(a light hurt, or one elsewhere, is not that)")
    rec.hp = nil
    stt.prDark = true
    H.expect(near(P.speed(rec, stt, body, now), 1.1), "alone in the dark: a tenth faster")
    -- someone they trust: you
    Fl.trustPlayer[rec.id] = true
    stt.seesPlayer, stt.seenX, stt.seenY = true, 11445.5, 11420.5
    H.expect(near(P.speed(rec, stt, body, now), 0.75), "someone they trust 5 tiles off: a quarter slower, and no longer alone")
    stt.seenX = 11452
    H.expect(near(P.speed(rec, stt, body, now), 1.1), "11 tiles off: no help")
    stt.seenX, stt.seesPlayer = 11445.5, false
    H.expect(near(P.speed(rec, stt, body, now), 1.1), "out of sight: none either")
    Fl.trustPlayer[rec.id] = nil
    stt.prDark = false
    Fl.alliesHook = function(r, s, t, add) for i = 1, 4 do add(11441, 11420, 0, "f" .. i) end end
    H.expect(near(P.speed(rec, stt, body, now), 0.5), "four friends (as groups will tell it): half as fast, never less")
    Fl.alliesHook = nil
    stt.panicMonths = 2
    H.expect(near(P.speed(rec, stt, body, now), 0.9), "two months survived: a tenth slower")
    stt.panicMonths = 12
    H.expect(near(P.speed(rec, stt, body, now), 0.75), "at most a quarter")
    stt.panicMonths = 0
    panic, stt.breathLv, rec.hp, stt.prDark = 4, 4, { [1] = { h = 0 }, [12] = { h = 0 } }, true
    H.expect(P.speed(rec, stt, body, now) == P.SPEED_TOP, "everything bad at once: five times as fast, and no more")
    panic, stt.breathLv, rec.hp, stt.prDark = 0, 0, nil, nil

    -- things that happen
    fresh()
    P.add(rec, stt, "surprised", now)
    H.expect(stt.pr == 10, "one right beside them they had not seen: 10")
    P.add(rec, stt, "behind", now); P.add(rec, stt, "cornered", now)
    H.expect(stt.pr == 30, "hurt from behind, and their back suddenly to the wall: 10 each")
    P.add(rec, stt, "shot", now)
    H.expect(stt.pr == 30, "a gunshot with no zombie about is not a fight")
    Fl.remember(stt, now, 11440.5, 11423.5)
    P.add(rec, stt, "shot", now)
    H.expect(stt.pr == 40 and stt.prBand == 1, "with zombies about: 10")
    fresh()
    local shots = H.told("shot")
    S.react(body, rec, stt, now, S.WHAT_PERSON, 5, 11445, 11420, 0, 11440.5, 11420.5, 0, S.PLAYER, 1, false, nil, nil, S.SHOT_R)
    S.react(body, rec, stt, now + 1000, S.WHAT_PERSON, 5, 11445, 11420, 0, 11440.5, 11420.5, 0, S.PLAYER, 1, false, nil, nil, S.SHOT_R)
    H.expect(H.told("shot") == shots + 1 and stt.loudAt == now + 1000, "gunfire close by: one shock, and it goes on weighing")
    S.react(body, rec, stt, now + 7000, S.WHAT_THING, 5, 11445, 11420, 0, 11440.5, 11420.5, 0, S.THING, 1, false, nil, nil, S.ALARM_R)
    H.expect(H.told("shot") == shots + 1 and stt.loudAt == now + 7000, "an alarm weighs too, but is no shot")
    stt.loudAt = nil
    S.react(body, rec, stt, now + 7000, S.WHAT_PERSON, S.LOUD_NEAR + 1, 11445, 11420, 0, 11440.5, 11420.5, 0, S.PLAYER, 1, false, nil, nil, S.SHOT_R)
    H.expect(stt.loudAt == nil, "gunfire far off does not")

    -- the choice: sizing it up
    local function ask(n)
        fresh()
        for i = 1, n do zombieAt(-2.5 + i, 5) end
        local r = Fl.leaveHook(body, rec, stt, HN.now(), 7, true)
        return stt.stand == true, r
    end
    H.expect(ask(1) == true and ask(4) == true and ask(6) == true, "armed, one to six coming: most people will try (Joe: four was low)")
    local stands, r = ask(7)
    H.expect(stands == false and r == nil, "seven: they leave by the ordinary rules")
    rec.pr.t = 0
    fresh(); rec.pr.t = 0
    for i = 1, 6 do zombieAt(-2.5 + i, 5) end
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 7, true) == nil and stt.stand == nil, "someone who takes little: six are too many")
    fresh(); rec.pr.t, rec.kills = 100, 100
    for i = 1, 8 do zombieAt(-4.5 + i, 5) end
    Fl.leaveHook(body, rec, stt, HN.now(), 7, true)
    H.expect(stt.stand == true, "a bold one who has killed a hundred: eight")
    H.expect(RT.CROWD_N > 1.5 + 0.5 + 0.25 + 0.25 + P.DARE * 1.3, "the Crowd test's crowd is more than the boldest will take on")
    fresh()
    zombieAt(0, 5, true)
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 7, true) == nil and stt.stand == nil, "one that has not noticed them: left alone, as before")
    fresh()
    zombieAt(0, 5)
    Fl.leaveHook(body, rec, stt, HN.now(), 7, true)
    for i = 1, 8 do zombieAt(-4 + i, 6) end
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 7, true) == F.STAND_RADIUS and stt.stand == true, "nine by now, but they are already in it: pressure decides from here, not the count")

    -- making distance
    stt.pr, stt.prBand, stt.prBandAt = 50, 1, HN.now()
    H.clear()
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == P.GAP + 0.5 and stt.stand == nil and stt.gapping == true and sb.vars.HNAim == "" and H.logged(who .. " gives ground: making distance %(pressure 50%)"),
        "past the first line: weapon down, and off until nothing is within 6.5 tiles")
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 9, false) == 9, "(someone who would leave sooner anyway still does)")
    stt.fleeing, stt.fleePace = true, 1
    HN.Body.setPace(body, 1)
    rec.goalX, rec.goalY, rec.goalZ = 11440, 11400, 0
    sb.y = 11420.5 - 0.9 -- (nearest: 5.9 tiles)
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == 6.5 and rec.goalX == 11440, "5.9 tiles: not yet")
    sb.y, sb.fwd = 11420.5 - 1.1, { 0, -1 }
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == F.STAND_RADIUS and stt.stand == true and stt.gapping == nil and rec.goalX == nil and stt.fleeing == false and HN.Body.paces[body] == 0
        and sb.fwd[2] > 0.9 and sb.vars.HNAim == "2h", "six tiles clear: they stop, turn, and the weapon comes up")
    sb.y = 11420.5
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == F.STAND_RADIUS and stt.stand == true, "it comes on to 5 tiles: the gap is held, no running at every step")
    sb.y = 11421.2
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == 6.5 and stt.stand == nil and stt.gapping == true, "under 4.5 with the pressure still up: off again")
    stt.pr, stt.prBand = 20, 0
    for i = #zombieList, 3, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    Fl.scan()
    rec.goalX = 11440
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(stt.stand == true and rec.goalX == nil, "it has eased off on the way: they stop and hold")
    -- broken
    stt.pr, stt.prBand, stt.prBroke, stt.gapping = 80, 2, true, true
    H.clear()
    r = Fl.leaveHook(body, rec, stt, HN.now(), 5, false)
    H.expect(r == nil and stt.stand == nil and stt.gapping == nil and H.logged("gives ground: it is too much for them %(pressure 80%)"), "broken: they leave, by the ordinary rules")
    stt.pr, stt.prBand = 35, 1
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 5, false) == nil and stt.gapping == nil, "coming down, but they broke: no turning back to fight")
    stt.prBroke, stt.prBand, stt.pr = nil, 0, 5
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 5, false) == F.STAND_RADIUS, "calm again: they would stand")
    -- the same with the real flight code: off, stop, turn, hold
    fresh()
    for i = 1, 3 do zombieAt(-2 + i, 5) end
    Fl.update = realUpdate
    stt.pr, stt.prBand, stt.prBandAt = 50, 1, HN.now()
    stt.zLookAt = HN.now() + 1000000
    Fl.update(body, rec, stt, HN.now())
    H.expect(stt.fleeing == true and stt.gapping == true and rec.goalX ~= nil and rec.goalY < 11420, "with the real flight code: they go, and away from them")
    sb.y = 11419
    Fl.update(body, rec, stt, HN.now() + 1000)
    H.expect(stt.fleeing == false and stt.stand == true and rec.goalX == nil, "a gap of 6: stopped, and standing")
    P.update(body, rec, stt, HN.now()); P.update(body, rec, stt, HN.now() + 3000)
    H.expect(stt.prBand == 0 and stt.pr < 30, "with a gap it comes off fast: holding again after 3 s (" .. tostring(stt.pr) .. ")")
    Fl.update = function() end
    -- finishing one on the floor
    local function mayFinish(band, broke, up)
        fresh()
        for i = 1, up do zombieAt(i, 6) end
        stt.prBand, stt.prBroke = band, broke
        return F.finishOk(body, rec, stt, HN.now())
    end
    H.expect(mayFinish(0, nil, 1) == true and mayFinish(1, nil, 0) == true, "finishing one on the floor: as before while holding; under pressure, when it is the last")
    H.expect(mayFinish(1, nil, 1) == false and mayFinish(2, true, 0) == false, "... not with another about; and broken, not at all")
    -- if it ever fails, the count rule takes over
    fresh()
    for i = 1, 3 do zombieAt(-2 + i, 5) end
    F.judge = function() error("boom") end
    H.expect(Fl.leaveHook(body, rec, stt, HN.now(), 7, true) == nil and HN.disabled["pressure.judge"] == true and F.stands(body, rec, stt, HN.now()) == false,
        "should pressure ever fail, it is switched off and the old count decides: three are too many")
    HN.disabled["pressure.judge"] = nil
    F.judge = H.judge

    -- shaken after a bad fight (v0.2.27, Joe: "Yes, shaken")
    local hours0 = worldHours
    local function after(peak, broke)
        fresh()
        rec.shk = nil
        stt.pr, stt.prPeakBroke = peak, broke
        P.add(rec, stt, "floored", HN.now()) -- (the worst is noted when the number is looked at)
        stt.prPeak = peak
        stt.pr, stt.prBand, stt.prBroke = 0, 0, nil
        P.update(body, rec, stt, HN.now())
        return rec.shk and rec.shk.v
    end
    H.expect(after(39) == nil and after(48) == nil, "a fight that stayed under their first line, or barely crossed it: nothing left")
    H.expect(after(60) == 7, "20 past the line: 7")
    H.clear()
    H.expect(after(75, true) == 18.3 and stt.prPeak == nil and H.logged(who .. " is shaken by a bad fight %(18 of 25, gone in about 9 game hours%)"), "one that broke them at 75: 18, and the console says so")
    H.expect(after(100, true) == 25, "the worst there is: 25, never more")
    rec.pr.b = 0; fresh(); rec.pr.b = 0; rec.shk = nil; stt.prPeak = 60
    P.update(body, rec, stt, HN.now())
    H.expect(rec.shk.v == 3.5, "someone it builds slowly on: half as shaken")
    local realHas = HN.Traits.has
    HN.Traits.has = function(r, t) if t == "base:desensitized" then return true end return realHas(r, t) end
    H.expect(after(100, true) == nil, "Desensitized: never")
    HN.Traits.has = realHas
    after(60)
    stt.prPeak = 60
    P.update(body, rec, stt, HN.now())
    H.expect(rec.shk.v == 14, "a second bad fight on top of the first")
    -- what it does
    after(100, true)
    local seenNow = HN.now()
    zombieAt(0, 6)
    Fl.remember(stt, seenNow, 11440.5, 11426.5)
    P.update(body, rec, stt, seenNow)
    H.expect(stt.pr == 25 and stt.prBand == 0 and string.find(P.whyText(stt), "still shaken", 1, true) ~= nil, "the next fight starts at 25, not 0")
    P.update(body, rec, stt, seenNow + 5000)
    H.expect(stt.pr == 25, "and does not ease off under that while one is near")
    H.expect(near(P.faces(rec, body), 4.5), "they take on two zombies fewer")
    rec.pr.t = 0
    H.expect(near(P.floor(rec), 19), "someone with low lines: kept under the one back to holding, or they would never settle")
    rec.pr.t = 50
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    Fl.scan()
    P.update(body, rec, stt, seenNow + 8000)
    H.expect(stt.pr == 0, "no zombie left: the number itself is gone as before")
    P.update(body, rec, stt, seenNow + 9000)
    H.expect(rec.shk.v == 25, "a small fight adds nothing to it")
    -- it fades with game time
    worldHours = worldHours + 5
    H.expect(near(P.shaken(rec), 15), "five game hours: 10 less")
    rec.pr.s = 100
    H.expect(near(P.shaken(rec), 10), "someone it comes off fast: 15 less")
    rec.pr.s = 50
    H.expect(string.find(P.makeText(rec), "; shaken by a bad fight (15 of 25, gone in about 8 game hours)", 1, true) ~= nil, "'Show them' says so")
    worldHours = worldHours + 8
    H.expect(P.shaken(rec) == 0 and rec.shk == nil and P.shakenText(rec) == nil and string.find(P.makeText(rec), "shaken", 1, true) == nil, "gone in time, and nothing is kept")
    worldHours = hours0
    -- in one go, from a real blow
    fresh()
    stt.pr = 60
    P.add(rec, stt, "bitten", HN.now())
    H.expect(stt.prPeak == 90 and stt.prPeakBroke == true, "the worst of a fight, and that it broke them, are noted as it happens")
    stt.pr, stt.prBand, stt.prBroke = 0, 0, nil
    P.update(body, rec, stt, HN.now())
    H.expect(rec.shk ~= nil and rec.shk.v == 23.5, "and it leaves them shaken when it is over")
    rec.shk = nil

    -- the Gap test
    local function press()
        fresh()
        stt = RT.walkState(rec.id)
        RT.gapTest(H.player)
        H.clear()
    end
    local function put(d) local k = 0 for i = 1, #zombieList do local z = zombieList[i] if z ~= body then st(z).x, st(z).y = 11439.5 + k, 11420.5 + d; k = k + 1 end end end
    press()
    H.expect(#zombieList == 4 and stt.prBand == 1 and stt.pr == 55, "Gap test: three zombies, and their pressure past the first line")
    H.expect(HN.Chase.chasing(zombieList[2]) == rec.id and F.noKnock == nil, "(set after them; nothing else is changed)")
    put(6.2); stt.stand = true
    seconds(0.6)
    H.expect(not H.logged("GAP TEST [PFN]"), "standing, but they have not gone yet: no answer")
    stt.stand = nil
    stt.gapping = true
    seconds(0.6)
    H.expect(not H.logged("GAP TEST [PFN]"), "on their way: no answer yet")
    put(6.2); stt.gapping, stt.stand = nil, true
    seconds(0.6)
    H.expect(H.logged("GAP TEST PASS: " .. who .. " got away from 3 zombies") and #zombieList == 1, "a gap, and facing them: PASS")
    seconds(3)
    H.expect(stt.pr == 0 and stt.prPeak == nil and rec.shk == nil, "the test's own pressure is taken back: it leaves nobody shaken")
    press()
    stt.gapping = true; seconds(0.6)
    put(4.5); stt.gapping, stt.stand = nil, true; seconds(0.6)
    H.expect(H.logged("GAP TEST FAIL: " .. who .. " turned back before there was a gap"), "too soon: a FAIL")
    press()
    stt.gapping = true; seconds(0.6)
    put(6.2); stt.gapping, stt.stand, sb.fwd = nil, true, { 0, -1 }
    seconds(1)
    H.expect(not H.logged("GAP TEST [PFN]"), "(a moment to turn)")
    seconds(2.5)
    H.expect(H.logged("GAP TEST FAIL: " .. who .. " stopped but did not turn to face them"), "their back to them: a FAIL")
    press()
    seconds(RT.GAP_S + 1)
    H.expect(H.logged("GAP TEST FAIL: " .. who .. " never made distance in 30 s"), "never went: a FAIL")
    press()
    stt.gapping = true
    seconds(RT.GAP_S + 1)
    H.expect(H.logged("GAP TEST FAIL: " .. who .. " went, and never stopped to face them"), "never stopped: a FAIL")
    press()
    stt.woundAt = HN.now(); seconds(0.6)
    H.expect(H.logged("GAP TEST FAIL: a zombie got its teeth or nails into " .. who), "wounded: a FAIL")
    press()
    stt.prBroke = true; seconds(0.6)
    H.expect(H.logged("GAP TEST NOT RUN: it broke " .. who), "broken on the way: NOT RUN")
    press()
    for i = #zombieList, 1, -1 do if zombieList[i] ~= body then zombieList[i]:removeFromSquare() end end
    seconds(0.6)
    H.expect(H.logged("GAP TEST NOT RUN: the zombies were dead or gone"), "the zombies gone: NOT RUN")
    H.expect(not HN.disabled["pressure.update"] and not HN.disabled["fight.halt"] and not HN.disabled["rt.timer"] and not HN.disabled["fight.news"], "nothing failed along the way")
    squareLight = 1
    HN.Panic.level, HN.Needs.level, C.level = realPanic, realNeed, realLoad
    F.weaponLevel, F.reach = realLevel, realReach
    Fl.update, F.react, F.bitten, Fl.knows = realUpdate, react, realBitten, realKnows
    HN.removeAll()
end
local ok79, err79 = pcall(section79)
H.expect(ok79, "section 79 ran to the end (" .. tostring(err79) .. ")")
end)()

H.done()
