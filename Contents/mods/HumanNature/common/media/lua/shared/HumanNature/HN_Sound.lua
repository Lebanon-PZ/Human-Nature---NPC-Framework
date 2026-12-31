local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"

local Sound = {}
HN.Sound = Sound

Sound.RADIUS = { walk = 7, run = 11, sprint = 14, shout = 30, sneak = 2,
                 cough = 35, sneeze = 20, muffled = 20 }
Sound.VOLUME = { cough = 40, sneeze = 25, muffled = 20 }
Sound.INDOORS = 0.5
Sound.STEP_MS = 2000
Sound.MOVED = 0.5
Sound.GROUP = 5
Sound.GROUP_MS = 2000
Sound.SLOTS = 8
Sound.PINPOINT = 3
Sound.POOR = 0.45
Sound.FLOOR = 3
local SLACK = 100

Sound.EARS = 1.5
Sound.NOTES = 8
Sound.MERGE = 3
Sound.MERGE_MS = 1000
Sound.NOTE_MS = 3000
Sound.OWN = 2
Sound.LOUD = 20
Sound.ROOM = 1.2
Sound.INOUT = 1.4
Sound.MISS = 4
Sound.COUGH_MS = 60000
Sound.COUGH_CHANCE = 2
Sound.SNEEZE_SHARE = 35
Sound.HEAR_LOG_MS = 10000
Sound.PLAYER, Sound.SURVIVOR, Sound.THING, Sound.ZOMBIE = 1, 2, 3, 4
Sound.WHAT_STEPS, Sound.WHAT_ZOMBIE, Sound.WHAT_PERSON, Sound.WHAT_THING = 1, 2, 3, 4
Sound.JOLT_MS = 5000
Sound.TURN_R = 8
Sound.WHAT_FAINT = 5
Sound.WHAT_ENGINE = 7
Sound.WHAT_ANIMAL = 6
Sound.FAINT = 1.5
Sound.FAINT_CHANCE = 50
Sound.WALL_THIN = 1.2
Sound.MANY = 10
Sound.WAY_ZOMBIE = 8
Sound.WAY_PERSON = 20
Sound.WAY_COS = 0.5
Sound.PATIENCE_MS = 30000
Sound.PASS_MS = 60000
Sound.PERSON_R = 20
Sound.STEPS_R = 6
Sound.GROWL_R = 8
Sound.GROWL_CHANCE = 35
Sound.CLOSE_R = 4
Sound.PER_HEAR = 3
Sound.WALL1 = 1.5
Sound.WALL2 = 2
Sound.CROWD = 5
Sound.CROWD_FELT = 0.5
Sound.RAIN = 0.33
Sound.FOG = 0.1
Sound.RUN_DULL = 0.5
Sound.WEATHER_MS = 10000
Sound.ZHEAR_MS = 2000
Sound.ZHEAR_NEAR_MS = 1000
Sound.MOVE_AT = 4
Sound.CLOSING = 1.5
Sound.CLOSING_NERVE = 2
Sound.EPISODE_MS = 6000
Sound.SAME = 3
Sound.KNOCK_R = 10
Sound.ALARM_R = 40
Sound.SHOT_R = 40
Sound.LOUD_NEAR = 25
Sound.LOUD_AWAY = 15
Sound.DANGER = 1000000
Sound.AWAY = 5
Sound.AWAY_MS = 4000
Sound.HEARD_MS = 20000
Sound.CALM_MS = 10000
Sound.on = false
Sound.bodies = nil
Sound.seq = 0

Sound.TEST_MS = 12000
Sound.TEST_CAME = 1
Sound.TEST_MAX = 40
Sound.test = nil
Sound.sent = 0

local gX, gY, gZ, gR, gT, gId = {}, {}, {}, {}, {}, {}
local tZ, tD = {}, {}
local nX, nY, nZ, nR, nV, nT, nWho, nId, nSeq = {}, {}, {}, {}, {}, {}, {}, {}, {}
local nWhat = {}
local making = nil
local makingSteps = false
local MOVING = { WalkTowardState = true, WalkTowardNetworkState = true, PathFindState = true,
                 LungeState = true, LungeNetworkState = true, ThumpState = true,
                 AttackState = true, AttackNetworkState = true, StaggerBackState = true,
                 ClimbOverFenceState = true, ClimbOverWallState = true, ClimbThroughWindowState = true,
                 BumpedState = true, ZombieGetUpState = true,
                 BodyState = true }
local hI, hD, hF = {}, {}, {}
local earWeather, earWeatherAt = 1, nil

function Sound.hearing()
    local lore = SandboxVars.ZombieLore
    local s = 2
    if lore ~= nil and type(lore.Hearing) == "number" then s = lore.Hearing end
    if s == 1 or s == 4 then return Sound.PINPOINT end
    if s == 3 then return Sound.POOR end
    return 1
end

function Sound.zombieWithin(x, y, z, r)
    local zn, zx, zy, zz = Flee.zombies()
    local r2 = r * r
    for i = 1, zn do
        local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
        if dx * dx + dy * dy + dz * dz <= r2 then return true end
    end
    return false
end

local function groupMade(now, x, y, z, radius, id)
    local g2 = Sound.GROUP * Sound.GROUP
    for s = 1, Sound.SLOTS do
        local t = gT[s]
        if t ~= nil and gId[s] ~= id and now - t <= Sound.GROUP_MS and now >= t and gZ[s] == z and gR[s] >= radius then
            local dx, dy = x - gX[s], y - gY[s]
            if dx * dx + dy * dy <= g2 then return true end
        end
    end
    return false
end

local function groupNote(now, x, y, z, radius, id)
    local at, oldest = nil, nil
    for s = 1, Sound.SLOTS do
        if gT[s] ~= nil and gId[s] == id then at = s break end
    end
    for s = 1, Sound.SLOTS do
        if at ~= nil then break end
        local t = gT[s]
        if t == nil or now - t > Sound.GROUP_MS or now < t then at = s break end
        if oldest == nil or t < gT[oldest] then oldest = s end
    end
    at = at or oldest
    gX[at], gY[at], gZ[at], gR[at], gT[at], gId[at] = x, y, z, radius, now, id
end

Sound.LIGHTFOOT = { [0] = 0.99, 0.9, 0.79, 0.71, 0.65, 0.59, 0.52, 0.45, 0.37, 0.3, 0.2 }
Sound.NIMBLE = { [0] = 1, 1.1, 1.14, 1.18, 1.22, 1.26, 1.3, 1.34, 1.38, 1.42, 1.5 }
Sound.SNEAK = { [0] = 0.95, 0.9, 0.8, 0.75, 0.7, 0.65, 0.6, 0.55, 0.5, 0.45, 0.4 }
Sound.STEP_KINDS = { walk = true, run = true, sprint = true, sneak = true }

local function lv(rec, id)
    local S = HN.Skills
    if S == nil or rec == nil then return 0 end
    local l = S.level(rec, id)
    if l < 0 then return 0 elseif l > 10 then return 10 end
    return l
end

function Sound.stepShare(rec, kind)
    local m = Sound.LIGHTFOOT[lv(rec, "Lightfoot")] / Sound.LIGHTFOOT[0]
    local T = HN.Traits
    if T ~= nil and rec ~= nil then
        if T.has(rec, "base:graceful") then m = m * 0.6 end
        if T.has(rec, "base:clumsy") then m = m * 1.2 end
    end
    m = m * (2 - Sound.NIMBLE[lv(rec, "Nimble")])
    if kind == "sneak" then m = m * Sound.SNEAK[lv(rec, "Sneak")] / Sound.SNEAK[0] end
    return m
end

function Sound.stepRadius(rec, kind)
    local r = math.ceil(Sound.RADIUS[kind] * Sound.stepShare(rec, kind) - 0.0001)
    if kind == "sneak" and r < 1 then r = 1 end
    return r
end

function Sound.make(body, rec, st, kind, now, x, y, z, shared)
    local radius = Sound.RADIUS[kind]
    if radius == nil then return nil end
    if shared and Sound.STEP_KINDS[kind] then radius = Sound.stepRadius(rec, kind) end
    if shared then
        if not Sound.zombieWithin(x, y, z, radius * Sound.hearing()) then return nil end
        if body:isOutside() ~= true then radius = math.floor(radius * Sound.INDOORS) end
        if radius <= 0 then return nil end
        if groupMade(now, x, y, z, radius, rec.id) then return false end
        groupNote(now, x, y, z, radius, rec.id)
    end
    making, makingSteps = rec.id, shared == true
    local volume = Sound.VOLUME[kind] or radius
    local ok, err = pcall(addSound, nil, math.floor(x), math.floor(y), math.floor(z), radius, volume)
    making = nil
    if not ok then error(err, 0) end
    Sound.sent = Sound.sent + 1
    if st == nil or st.nKind ~= kind or st.nRadius ~= radius or not shared then
        if st ~= nil and shared then st.nKind, st.nRadius = kind, radius end
        HN.log(Store.fullName(rec) .. " makes noise (" .. kind .. ", " .. radius .. " tiles)")
    end
    return radius
end

function Sound.shot(body, rec, st, radius, volume)
    if radius == nil or radius <= 0 then return nil end
    making, makingSteps = rec.id, false
    local ok, err = pcall(function()
        getWorldSoundManager():addSound(nil, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), radius, volume or radius, true)
    end)
    making = nil
    if not ok then error(err, 0) end
    Sound.sent = Sound.sent + 1
    Sound.lastShot = { id = rec.id, radius = radius, volume = volume }
    return radius
end

function Sound.steps(body, rec, st, now)
    if st.nAt ~= nil and now < st.nAt then return end
    st.nAt = now + Sound.STEP_MS - SLACK
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local px, py = st.nX, st.nY
    st.nX, st.nY = x, y
    if px == nil then return end
    local dx, dy = x - px, y - py
    if dx * dx + dy * dy < Sound.MOVED * Sound.MOVED then
        st.nKind = nil
        if Sound.stepHook ~= nil then Sound.stepHook(body, rec, st, nil, now, x, y, z) end
        return
    end
    local pace = st.fleePace or 0
    local kind = "walk"
    if pace >= 2 then kind = "sprint" elseif pace == 1 then kind = "run"
    elseif st.quiet then kind = "sneak" end
    if Sound.stepHook ~= nil then Sound.stepHook(body, rec, st, kind, now, x, y, z) end
    if Sound.make(body, rec, st, kind, now, x, y, z, true) == nil then st.nKind = nil end
end

function Sound.coughChance(body, rec, st)
    return Sound.COUGH_CHANCE
end

local CLIP = { cough = "Cough", sneeze = "SneezeHeavy", muffled = "MuffledCough" }

function Sound.coughNow(body, rec, st, now, kind)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local sent = Sound.make(body, rec, st, kind, now, x, y, z, false)
    local voice = "VoiceMale"
    if rec.female then voice = "VoiceFemale" end
    HN.tryOnce("sound.coughClip", function()
        body:getEmitter():playSound(voice .. CLIP[kind])
    end)
    return sent
end

function Sound.cough(body, rec, st, now)
    if st.cAt == nil then
        st.cAt = now + Sound.COUGH_MS + ZombRand(Sound.COUGH_MS)
        return
    end
    if now < st.cAt then return end
    st.cAt = now + Sound.COUGH_MS - SLACK
    if ZombRand(100) >= Sound.coughChance(body, rec, st) then return end
    local kind = "cough"
    if ZombRand(100) < Sound.SNEEZE_SHARE then kind = "sneeze" end
    if st.quiet then kind = "muffled" end
    Sound.coughNow(body, rec, st, now, kind)
end

local function listen(x, y, z, radius, volume, source)
    if not Sound.on then return end
    local who, id, what = Sound.THING, nil, Sound.WHAT_THING
    if making ~= nil then
        if makingSteps then return end
        who, id, what = Sound.SURVIVOR, making, Sound.WHAT_PERSON
    elseif source ~= nil then
        if instanceof(source, "IsoAnimal") then
            who, what = Sound.THING, Sound.WHAT_ANIMAL
        elseif instanceof(source, "BaseVehicle") then
            who, what, id = Sound.THING, Sound.WHAT_ENGINE, source:getSqlId()
        elseif instanceof(source, "IsoPlayer") then
            who, what = Sound.PLAYER, Sound.WHAT_STEPS
            if radius >= Sound.PERSON_R then what = Sound.WHAT_PERSON end
        elseif instanceof(source, "IsoZombie") then
            who, what = Sound.ZOMBIE, Sound.WHAT_ZOMBIE
            if Sound.bodies ~= nil then
                for rid, b in pairs(Sound.bodies) do
                    if b == source then
                        who, id, what = Sound.SURVIVOR, rid, Sound.WHAT_THING
                        break
                    end
                end
            end
        end
    end
    local now = HN.now()
    local at, free, oldest = nil, nil, nil
    local m2 = Sound.MERGE * Sound.MERGE
    for s = 1, Sound.NOTES do
        local t = nT[s]
        if t == nil then
            if free == nil then free = s end
        else
            if nWho[s] == who and nId[s] == id and nZ[s] == z and now - t <= Sound.MERGE_MS and now >= t then
                local dx, dy = x - nX[s], y - nY[s]
                if dx * dx + dy * dy <= m2 then at = s break end
            end
            if oldest == nil or t < nT[oldest] then oldest = s end
        end
    end
    if at ~= nil then
        if nR[at] > radius then radius, what = nR[at], nWhat[at] end
        if nV[at] > volume then volume = nV[at] end
    else
        at = free or oldest
    end
    Sound.seq = Sound.seq + 1
    nX[at], nY[at], nZ[at], nR[at], nV[at], nT[at] = x, y, z, radius, volume, now
    nWho[at], nId[at], nSeq[at], nWhat[at] = who, id, Sound.seq, what
end

Sound.onWorldSound = function(x, y, z, radius, volume, source)
    HN.tryOnce("sound.listen", listen, x, y, z, radius, volume, source)
end
Events.OnWorldSound.Add(Sound.onWorldSound)

local function roomAt(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    return sq:getRoom()
end

local function wallsBetween(myRoom, room)
    if room == myRoom then return 1 end
    if room == nil or myRoom == nil then return Sound.WALL1 end
    if room:getBuilding() == myRoom:getBuilding() then return Sound.WALL1 end
    return Sound.WALL2
end
Sound.wallsBetween = wallsBetween

function Sound.weather(now)
    if earWeatherAt ~= nil and now < earWeatherAt then return earWeather end
    earWeatherAt = now + Sound.WEATHER_MS
    local cm = getClimateManager()
    local w = 1 - cm:getRainIntensity() * Sound.RAIN - cm:getFogIntensity() * Sound.FOG
    if w < 0.1 then w = 0.1 end
    earWeather = w
    return w
end

function Sound.dull(st, now, rec)
    local share = Sound.weather(now)
    if (st.fleePace or 0) >= 1 then share = share * Sound.RUN_DULL end
    return share * Sound.ears(rec)
end

Sound.HARD_OF_HEARING = 4.5
function Sound.ears(rec)
    local T = HN.Traits
    if T == nil or rec == nil then return 1 end
    if T.has(rec, "base:deaf") then return 0 end
    if T.has(rec, "base:hardofhearing") then return 1 / Sound.HARD_OF_HEARING end
    return 1
end

function Sound.nerve(body, rec, st)
    return Sound.MOVE_AT
end

function Sound.quiet(body, st, on)
    on = on == true
    if (st.quiet == true) == on then return end
    if on then st.quiet = true else st.quiet, st.quietUntil = nil, nil end
    HN.tryOnce("sound.quiet", Body.setQuiet, body, on)
end

function Sound.walkAway(body, rec, st, gx, gy, gz)
    Sound.quiet(body, st, true)
    Walk.go(body, rec, st, gx, gy, gz, nil, nil, "heard a zombie")
end

function Sound.halt(body, rec, st, x, y, z)
    Walk.go(body, rec, st, math.floor(x), math.floor(y), z, nil, nil, "waits for a sound")
end

function Sound.wary(body, rec, st, what)
    if what == Sound.WHAT_ZOMBIE then return Sound.WAY_ZOMBIE end
    if what == Sound.WHAT_PERSON then return Sound.WAY_PERSON end
    return 0
end

function Sound.onTheWay(rec, x, y, sx, sy)
    if rec.goalX == nil then return false end
    local gx, gy = rec.goalX + 0.5 - x, rec.goalY + 0.5 - y
    local tx, ty = sx - x, sy - y
    local g2, t2 = gx * gx + gy * gy, tx * tx + ty * ty
    if g2 < 1 or t2 < 0.01 then return false end
    local dot = gx * tx + gy * ty
    if dot <= 0 then return false end
    if dot * dot < Sound.WAY_COS * Sound.WAY_COS * g2 * t2 then return false end
    local reach = math.sqrt(g2) + 2
    return t2 <= reach * reach
end

function Sound.newOrder(body, st)
    st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    st.hAway, st.hWaitAt, st.hPassUntil = nil, nil, nil
    if Flee.forgetBack ~= nil then Flee.forgetBack(st) end
    Sound.quiet(body, st, false)
end

function Sound.loud(body, rec, st, what, who, r)
    if r == nil then return 0 end
    if what == Sound.WHAT_PERSON and r >= Sound.SHOT_R then return Sound.LOUD_NEAR, "gunfire" end
    if what == Sound.WHAT_THING and r >= Sound.ALARM_R then return Sound.LOUD_NEAR, "an alarm" end
    return 0
end

function Sound.turnTo(body, rec, st, what, felt)
    if st.stand or what == Sound.WHAT_FAINT or what == Sound.WHAT_ANIMAL then return false end
    return what == Sound.WHAT_ZOMBIE or felt <= Sound.TURN_R
end

Sound.wakeHook = nil
Sound.callHook = nil
Sound.engineHook = nil
Sound.heardId = nil
function Sound.react(body, rec, st, now, what, felt, hx, hy, hz, x, y, z, who, wall, knows, sx, sy, loud)
    if st.asleep then
        local woke = Sound.wakeHook ~= nil and HN.tryOnce("sound.wake", Sound.wakeHook, body, rec, st, now, felt, what) == true
        if not woke then return " but sleeps on" end
    end
    local din, dinWord = Sound.loud(body, rec, st, what, who, loud)
    if din > 0 and felt <= din then
        if dinWord == "gunfire" and (st.loudAt == nil or now - st.loudAt >= Sound.JOLT_MS) then HN.news(rec, st, "shot") end
        st.loudAt = now
    end
    if st.fleeing then return "" end
    if what == Sound.WHAT_ENGINE and Sound.engineHook ~= nil then
        local how = HN.tryOnce("sound.engine", Sound.engineHook, body, rec, st, now, hx, hy, hz, felt, Sound.heardId, loud)
        if how ~= nil then return how end
    end
    local still = false
    if what == Sound.WHAT_PERSON then
        st.hpX, st.hpY, st.hpZ, st.hpAt = hx, hy, hz, now
        if who == Sound.PLAYER and (loud or 0) < Sound.SHOT_R and Sound.callHook ~= nil then
            local how = HN.tryOnce("sound.call", Sound.callHook, body, rec, st, now, hx, hy, hz, felt)
            if how ~= nil then return how end
        end
    end
    local loudNear, loudWord = Sound.loud(body, rec, st, what, who, loud)
    if loudNear > 0 and felt <= loudNear then
        st.hCloseAt = now
        if HN.Skirmish ~= nil and HN.Skirmish.ON and (st.feud ~= nil and st.feud.mode == "fight" or st.foe ~= nil or st.part ~= nil and st.part.plan ~= nil or HN.Skirmish.mateFights(rec, st, now)) then return "" end
        if st.smash ~= nil then return "" end
        if now - (st.hAwayAt or -Sound.AWAY_MS) < Sound.AWAY_MS then return "" end
        local ax, ay = x - (hx + 0.5), y - (hy + 0.5)
        local len = math.sqrt(ax * ax + ay * ay)
        if len < 0.1 then ax, ay, len = 1, 0, 1 end
        local sq = Body.findFreeSquare(math.floor(x + ax / len * Sound.LOUD_AWAY), math.floor(y + ay / len * Sound.LOUD_AWAY), z, 0, 3)
        if sq == nil then return " and finds no way to get away from it" end
        st.hAway, st.hAwayAt, st.hWaitAt = true, now, nil
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
        Sound.quiet(body, st, false)
        Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, "away from a loud noise")
        return " and gets away from it: " .. loudWord .. " brings zombies"
    end
    if st.finishing then return "" end
    local wary = Sound.wary(body, rec, st, what)
    if st.hWaitAt ~= nil and felt <= wary then st.hCloseAt = now end
    if what == Sound.WHAT_ZOMBIE then
        local closing = false
        sx, sy = sx or hx, sy or hy
        local same = st.hzSX ~= nil and HN.dist2(sx, sy, st.hzSX, st.hzSY) <= Sound.SAME * Sound.SAME
        if same and st.hzAt ~= nil and st.hzFar ~= nil and now - st.hzAt <= Sound.EPISODE_MS then
            if felt > st.hzFar then st.hzFar = felt end
            closing = st.hzFar - felt >= Sound.CLOSING
        else
            st.hzFar = felt
        end
        st.hzSX, st.hzSY = sx, sy
        st.hzX, st.hzY, st.hzZ, st.hzAt, st.hzFelt = hx, hy, hz, now, felt
        local nerve = Sound.nerve(body, rec, st)
        local go = false
        local why = ""
        if knows then
            go, why = true, " (it knows they are there)"
        elseif hz == z and (wall or 1) <= 1 then
            if felt <= nerve then
                go = true
            elseif closing and felt <= nerve * Sound.CLOSING_NERVE then
                go, why = true, " (it is coming closer)"
            end
        elseif felt <= nerve then
            still = true
        end
        local asked = HN.Ask ~= nil and HN.Ask.helping(st) or st.part ~= nil
        if go and (st.stand or asked) then go = false end
        if go and HN.Skirmish ~= nil and HN.Skirmish.mateFights(rec, st, now) then go = false end
        if go then
            st.hCloseAt = now
            if st.smash ~= nil then
                return ""
            elseif now - (st.hAwayAt or -Sound.AWAY_MS) >= Sound.AWAY_MS then
                local ax, ay = x - (hx + 0.5), y - (hy + 0.5)
                local len = math.sqrt(ax * ax + ay * ay)
                if len < 0.1 then ax, ay, len = 1, 0, 1 end
                local sq = Body.findFreeSquare(math.floor(x + ax / len * Sound.AWAY), math.floor(y + ay / len * Sound.AWAY), z, 0, 2)
                if sq ~= nil then
                    if not st.hAway then
                        st.hAway = true
                        if st.prevGoalX == nil then st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ end
                    end
                    st.hAwayAt = now
                    st.hWaitAt = nil
                    st.hzFar = felt
                    Sound.walkAway(body, rec, st, sq:getX(), sq:getY(), z)
                    return " and walks away from it" .. why
                end
            elseif st.hAway then
                return ""
            end
        elseif still then
            st.hCloseAt = now
        end
    end
    if rec.goalX ~= nil and not st.hAway and st.smash == nil and felt <= wary and (what ~= Sound.WHAT_ZOMBIE or (wall or 1) <= 1) and not (HN.Ask ~= nil and HN.Ask.helping(st))
            and now >= (st.hPassUntil or 0) and Sound.onTheWay(rec, x, y, sx or hx + 0.5, sy or hy + 0.5) then
        st.hAway, st.hWaitAt, st.hCloseAt = true, now, now
        if st.prevGoalX == nil then st.prevGoalX, st.prevGoalY, st.prevGoalZ = rec.goalX, rec.goalY, rec.goalZ end
        Sound.halt(body, rec, st, x, y, z)
        return " and stops: it is on their way"
    end
    if rec.goalX == nil and Sound.turnTo(body, rec, st, what, felt, who) and not (who == Sound.PLAYER and st.seesPlayer == true)
            and HN.dist2(x, y, hx + 0.5, hy + 0.5) > 0.25 then
        if HN.Goals ~= nil and HN.Goals.fixed(st) and (what ~= Sound.WHAT_ZOMBIE or not HN.Goals.startled(st)) then
            return ", but stays at the tap"
        end
        body:faceLocationF(hx + 0.5, hy + 0.5)
        st.senseAt = now
        if who ~= Sound.PLAYER then st.zLookAt = now end
        if still then return ", turns toward it and keeps still" end
        return " and turns toward it"
    end
    if still then
        if rec.goalX ~= nil then return " and keeps walking" end
        return " and keeps still"
    end
    return ""
end

local function howFar(felt, wall, floors)
    local out = ", about " .. HN.round(felt) .. " tiles away"
    if floors > 0 then out = out .. " on another floor"
    elseif wall >= Sound.WALL2 then out = out .. " through walls"
    elseif wall > 1 then out = out .. " through a wall" end
    return out
end

Sound.OURS_R, Sound.OURS_YOU = 39, 15
Sound.oursHook = nil
function Sound.hear(body, rec, st, now)
    local last = st.hSeq
    if last == Sound.seq then return end
    st.hSeq = Sound.seq
    if last == nil then return end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local own2 = Sound.OWN * Sound.OWN
    local edge = Sound.ROOM * Sound.INOUT
    local ears = Sound.EARS * Sound.dull(st, now, rec)
    if ears <= 0 then return end
    local myRoom, asked = nil, false
    local best, bestW, bestD2 = nil, 0, 0
    local faint, faintShare, faintD2 = nil, 0, 0
    local faint2 = Sound.FAINT * Sound.FAINT
    local news = Sound.NOTE_MS
    if HN.watchGap + 1000 > news then news = HN.watchGap + 1000 end
    for s = 1, Sound.NOTES do
        local who = nWho[s]
        if nT[s] ~= nil and nSeq[s] > last and now - nT[s] <= news
                and not (who == Sound.SURVIVOR and nId[s] == rec.id)
                and not (Sound.oursHook ~= nil and nR[s] <= (who == Sound.PLAYER and Sound.OURS_YOU or Sound.OURS_R) and (who == Sound.SURVIVOR or who == Sound.PLAYER) and HN.tryOnce("sound.ours", Sound.oursHook, rec, who, nId[s]) == true) then
            local dx, dy, dz = x - nX[s], y - nY[s], (z - nZ[s]) * Sound.FLOOR
            local flat2 = dx * dx + dy * dy
            local d2 = flat2 + dz * dz
            local r2 = nR[s] * ears
            r2 = r2 * r2
            if d2 <= r2 and not (who == Sound.THING and d2 <= own2) then
                local share = d2 / r2
                if share * edge >= 1 then
                    if not asked then
                        asked = true
                        local sq = body:getCurrentSquare()
                        if sq ~= nil then myRoom = sq:getRoom() end
                    end
                    local room = roomAt(nX[s], nY[s], nZ[s])
                    if room ~= myRoom then
                        share = share * Sound.ROOM
                        if room == nil or myRoom == nil then share = share * Sound.INOUT end
                    end
                end
                if share < 1 then
                    local w = nV[s] * (1 - share)
                    if nWhat[s] == Sound.WHAT_ZOMBIE then w = w + Sound.DANGER end
                    if best == nil or w > bestW then best, bestW, bestD2 = s, w, flat2 end
                elseif faint == nil or share < faintShare then
                    faint, faintShare, faintD2 = s, share, flat2
                end
            elseif d2 > r2 and d2 <= r2 * faint2 and not (who == Sound.THING and d2 <= own2) then
                local share = d2 / r2
                if faint == nil or share < faintShare then faint, faintShare, faintD2 = s, share, flat2 end
            end
        end
    end
    local isFaint = false
    if best == nil and faint ~= nil and Sound.FAINT > 1 and ZombRand(100) < Sound.FAINT_CHANCE then
        best, bestD2, isFaint = faint, faintD2, true
    end
    if best == nil then return end

    local who, what = nWho[best], nWhat[best]
    if isFaint then what = Sound.WHAT_FAINT end
    if not asked then
        local sq = body:getCurrentSquare()
        if sq ~= nil then myRoom = sq:getRoom() end
    end
    local wall = wallsBetween(myRoom, roomAt(nX[best], nY[best], nZ[best]))
    local floors = math.abs(z - nZ[best])
    local felt = math.sqrt(bestD2) * wall + floors * Sound.FLOOR
    local hx, hy = nX[best], nY[best]
    local off = math.floor(felt / Sound.MISS)
    if isFaint then off = off * 2 end
    if off > 0 then
        hx = hx + ZombRand(off * 2 + 1) - off
        hy = hy + ZombRand(off * 2 + 1) - off
    end
    st.hAt, st.hWho, st.hWhat, st.hFelt, st.hX, st.hY, st.hZ = now, who, what, felt, hx, hy, nZ[best]
    local knows = not isFaint and who == Sound.ZOMBIE and myRoom ~= nil and wall < Sound.WALL2 and bestD2 <= Sound.KNOCK_R * Sound.KNOCK_R
    Sound.heardId = nId[best]
    local how = Sound.react(body, rec, st, now, what, felt, hx, hy, nZ[best], x, y, z, who, wall, knows, nX[best], nY[best], nR[best])
    if st.hLogWhat ~= what or now - (st.hLogAt or 0) >= Sound.HEAR_LOG_MS then
        st.hLogWhat, st.hLogAt = what, now
        local name = "a noise"
        if what == Sound.WHAT_STEPS then name = "footsteps"
        elseif what == Sound.WHAT_ZOMBIE then name = "banging"
        elseif what == Sound.WHAT_PERSON then name = "a person"
        elseif what == Sound.WHAT_FAINT then name = "something faint"
        elseif what == Sound.WHAT_ANIMAL then name = "an animal"
        elseif what == Sound.WHAT_ENGINE then name = "an engine"
        elseif nR[best] >= Sound.LOUD then name = "a loud noise" end
        HN.log(Store.fullName(rec) .. " hears " .. name .. howFar(felt, wall, floors) .. how)
    end
end

function Sound.zombies(body, rec, st, now)
    if st.fleeing and not (st.shelter ~= nil and st.shelter.stage ~= "going") then return end
    if st.zhAt ~= nil and now < st.zhAt then return end
    st.zhAt = now + Sound.ZHEAR_MS - SLACK
    local zn, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = nil, nil, nil
    local best, bestFelt, bestWhat, bestWall, count = nil, 0, nil, 1, 0
    local faint, faintFelt, faintWall = nil, 0, 1
    if zn > 0 then
        x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
        local dull = Sound.dull(st, now, rec)
        local far = Sound.STEPS_R
        if Sound.GROWL_R > far then far = Sound.GROWL_R end
        far = far * dull * Sound.FAINT
        local far2, n, want = far * far, 0, Sound.PER_HEAR
        for i = 1, zn do
            local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
            local flat2 = dx * dx + dy * dy
            local d2 = flat2 + dz * dz
            if d2 <= far2 and not (zz[i] == z and Flee.knows(st, now, zx[i], zy[i], flat2, Flee.MEMORY_MS)) then
                count = count + 1
                if n < want or d2 < hD[n] then
                    local at = n + 1
                    if at > want then at = want end
                    while at > 1 and hD[at - 1] > d2 do
                        hI[at], hD[at], hF[at] = hI[at - 1], hD[at - 1], hF[at - 1]
                        at = at - 1
                    end
                    hI[at], hD[at], hF[at] = i, d2, flat2
                    if n < want then n = n + 1 end
                end
            end
        end
        if n > 0 then
            local myRoom = nil
            local mySq = body:getCurrentSquare()
            if mySq ~= nil then myRoom = mySq:getRoom() end
            local growl, close, steps = Sound.GROWL_R * dull, Sound.CLOSE_R * dull, Sound.STEPS_R * dull
            for c = 1, n do
                local i = hI[c]
                local zombie = zo[i]
                local room = nil
                local sq = zombie:getCurrentSquare()
                if sq ~= nil then room = sq:getRoom() end
                local wall = wallsBetween(myRoom, room)
                if wall <= 1 and zz[i] == z and body:CanSee(zombie) ~= true then wall = Sound.WALL_THIN end
                local felt = math.sqrt(hF[c]) * wall + math.abs(z - zz[i]) * Sound.FLOOR
                if felt <= far then
                    local state = zombie:getCurrentStateName()
                    local moving = state ~= nil and MOVING[state] == true
                    local eating = state == "ZombieEatBodyState"
                    local growls = eating or ZombRand(100) < Sound.GROWL_CHANCE
                    local what = nil
                    if felt <= growl and growls then
                        what = Sound.WHAT_ZOMBIE
                    elseif moving and felt <= close then
                        what = Sound.WHAT_ZOMBIE
                    elseif moving and felt <= steps then
                        what = Sound.WHAT_STEPS
                    elseif (growls or moving) and ZombRand(100) < Sound.FAINT_CHANCE then
                        if growls or felt <= steps * Sound.FAINT then
                            if faint == nil or felt < faintFelt then faint, faintFelt, faintWall = i, felt, wall end
                        end
                    end
                    if what ~= nil and (best == nil or felt < bestFelt) then
                        best, bestFelt, bestWhat, bestWall = i, felt, what, wall
                    end
                end
            end
        end
    end
    if best == nil and faint ~= nil then
        best, bestFelt, bestWhat, bestWall = faint, faintFelt, Sound.WHAT_FAINT, faintWall
    end
    if best ~= nil then
        st.zhAt = now + Sound.ZHEAR_NEAR_MS - SLACK
        local isFaint = bestWhat == Sound.WHAT_FAINT
        local crowd = count >= Sound.CROWD and not isFaint
        st.hCrowd = 0
        if crowd then
            bestFelt, bestWhat = bestFelt * Sound.CROWD_FELT, Sound.WHAT_ZOMBIE
            st.hCrowd = 1
            if count >= Sound.MANY then st.hCrowd = 2 end
        end
        local floors = math.abs(z - zz[best])
        local hx, hy = math.floor(zx[best]), math.floor(zy[best])
        local off = math.floor(bestFelt / Sound.MISS)
        if isFaint then off = off * 2 end
        if off > 0 then
            hx = hx + ZombRand(off * 2 + 1) - off
            hy = hy + ZombRand(off * 2 + 1) - off
        end
        st.hAt, st.hWho, st.hWhat, st.hFelt, st.hX, st.hY, st.hZ = now, Sound.ZOMBIE, bestWhat, bestFelt, hx, hy, zz[best]
        local how = Sound.react(body, rec, st, now, bestWhat, bestFelt, hx, hy, zz[best], x, y, z, nil, bestWall, false, zx[best], zy[best])
        if st.zLogWhat ~= bestWhat or string.find(how, "walks away", 1, true) ~= nil or now - (st.zLogAt or 0) >= Sound.HEAR_LOG_MS then
            st.zLogWhat, st.zLogAt = bestWhat, now
            local name = "footsteps"
            if st.hCrowd == 2 then name = "many zombies"
            elseif st.hCrowd == 1 then name = "several zombies"
            elseif isFaint then name = "something faint"
            elseif bestWhat == Sound.WHAT_ZOMBIE then name = "a zombie" end
            HN.log(Store.fullName(rec) .. " hears " .. name .. howFar(bestFelt, bestWall, floors) .. how)
        end
    end
    if st.hAway and st.hWaitAt ~= nil and now - st.hWaitAt >= Sound.PATIENCE_MS
            and now - (st.hCloseAt or 0) < Sound.CALM_MS then
        st.hAway, st.hWaitAt = nil, nil
        st.hPassUntil = now + Sound.PASS_MS
        if st.prevGoalX ~= nil then
            local how = "goes on"
            if st.hzAt ~= nil and now - st.hzAt <= Sound.HEARD_MS then
                Sound.quiet(body, st, true)
                st.quietUntil = now + Sound.PASS_MS
                how = "creeps on"
            end
            HN.log(Store.fullName(rec) .. " has waited long enough and " .. how .. " to " .. st.prevGoalX .. "," .. st.prevGoalY)
            Walk.go(body, rec, st, st.prevGoalX, st.prevGoalY, st.prevGoalZ, nil, nil, "on past a sound")
        end
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    elseif st.hAway and now - (st.hCloseAt or 0) >= Sound.CALM_MS then
        st.hAway, st.hWaitAt = nil, nil
        Sound.quiet(body, st, false)
        if st.prevGoalX ~= nil then
            HN.log(Store.fullName(rec) .. " hears nothing more and goes back to " .. st.prevGoalX .. "," .. st.prevGoalY)
            Walk.go(body, rec, st, st.prevGoalX, st.prevGoalY, st.prevGoalZ, nil, nil, "back after a sound")
        else
            HN.log(Store.fullName(rec) .. " hears nothing more")
        end
        st.prevGoalX, st.prevGoalY, st.prevGoalZ = nil, nil, nil
    elseif st.quiet and not st.hAway and st.quietUntil ~= nil and now >= st.quietUntil then
        Sound.quiet(body, st, false)
    end
end

function Sound.reset(st)
    st.nAt, st.nX, st.nY, st.nKind, st.nRadius = nil, nil, nil, nil, nil
    st.hSeq, st.hAt, st.hWho, st.hX, st.hY, st.hZ, st.hLogWhat, st.hLogAt = nil, nil, nil, nil, nil, nil, nil, nil
    st.hWhat, st.hFelt, st.zhAt, st.zLogWhat, st.zLogAt = nil, nil, nil, nil, nil
    st.hzX, st.hzY, st.hzZ, st.hzAt, st.hzFelt = nil, nil, nil, nil, nil
    st.hAway, st.hAwayAt, st.hCloseAt, st.hzFar, st.hzSX, st.hzSY = nil, nil, nil, nil, nil, nil
    st.hWaitAt, st.hPassUntil, st.quiet, st.quietUntil, st.hCrowd = nil, nil, nil, nil, nil
    st.hpX, st.hpY, st.hpZ, st.hpAt = nil, nil, nil, nil
    st.cAt = nil
end

function Sound.resetAll()
    Sound.test = nil
    Sound.sent = 0
    for s = 1, Sound.SLOTS do gT[s] = nil end
    for s = 1, Sound.NOTES do nT[s], nSeq[s] = nil, nil end
    Sound.seq, Sound.on, making, makingSteps = 0, false, nil, false
    earWeatherAt = nil
    for i = 1, Sound.TEST_MAX do tZ[i] = nil end
end

function Sound.selfTest(body, rec, st)
    local out, okCount, total = {}, 0, 0
    local name = Store.fullName(rec)
    local now = HN.now()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local tx, ty = math.floor(x), math.floor(y)
    local realWalk, went = Sound.walkAway, false
    Sound.walkAway = function() went = true end
    local realHalt, stopped = Sound.halt, false
    Sound.halt = function() stopped = true end
    local who = { id = rec.id }
    local walker = { id = rec.id, goalX = tx, goalY = ty - 20, goalZ = z }
    local function hear(mem, t, what, felt, north, up, wall, knows, src)
        went = false
        local how = Sound.react(body, who, mem, t, what, felt, tx, ty - north, z + up, x, y, z, src, wall, knows)
        return went, how
    end
    local function step(what, fn)
        total = total + 1
        local ok, pass, detail = pcall(fn)
        local word = "FAIL"
        if not ok then word, detail = "ERROR", tostring(pass)
        elseif pass then word = "ok"; okCount = okCount + 1 end
        out[#out + 1] = "hearing test " .. total .. " " .. word .. ": " .. what .. " (" .. tostring(detail) .. ")"
    end
    local Z, STEPS = Sound.WHAT_ZOMBIE, Sound.WHAT_STEPS

    step("a growl 3 tiles off, nothing between: " .. name .. " walks away", function()
        local w, how = hear({}, now, Z, 3, 3, 0, 1, false, nil)
        return w == true, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("a growl 6 tiles off that stays put: they turn and watch", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 6, 6, 0, 1, false, nil)
        local w2 = hear(mem, now + 1000, Z, 6, 6, 0, 1, false, nil)
        local w3, how = hear(mem, now + 2000, Z, 6, 6, 0, 1, false, nil)
        return not w1 and not w2 and not w3, "walked away " .. tostring(w1 or w2 or w3) .. "; '" .. how .. "'"
    end)
    step("a growl coming closer, 7.5 then 5.9 tiles: they go before it is close", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 7.5, 7, 0, 1, false, nil)
        local w2, how = hear(mem, now + 1000, Z, 5.9, 6, 0, 1, false, nil)
        return not w1 and w2 == true, "at 7.5: " .. tostring(w1) .. ", at 5.9: " .. tostring(w2) .. "; '" .. how .. "'"
    end)
    step("a growl 2 tiles off behind a wall (feels 3): they keep still", function()
        local w, how = hear({}, now, Z, 3, 2, 0, Sound.WALL1, false, nil)
        return not w and string.find(how, "keeps still", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("a growl on the floor above: they keep still", function()
        local w, how = hear({}, now, Z, 4, 1, 1, 1, false, nil)
        return not w and string.find(how, "keeps still", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("banging on the building they are in: it knows, they go, wall or not", function()
        local w, how = hear({}, now, Z, 6, 4, 0, Sound.WALL1, true, Sound.ZOMBIE)
        return w == true and string.find(how, "it knows", 1, true) ~= nil, "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("footsteps 3 tiles off (could be anyone): they turn, they don't go", function()
        local w, how = hear({}, now, STEPS, 3, 3, 0, 1, false, nil)
        return not w and how == " and turns toward it", "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("already fleeing zombies they can see: sounds change nothing", function()
        local w, how = hear({ fleeing = true }, now, Z, 3, 3, 0, 1, false, nil)
        return not w and how == "", "walked away " .. tostring(w) .. "; '" .. how .. "'"
    end)
    step("walking away again only after 4 s", function()
        local mem = {}
        local w1 = hear(mem, now, Z, 3, 3, 0, 1, false, nil)
        local w2 = hear(mem, now + 2000, Z, 3, 3, 0, 1, false, nil)
        local w3 = hear(mem, now + 4000, Z, 3, 3, 0, 1, false, nil)
        return w1 and not w2 and w3, "at 0 s " .. tostring(w1) .. ", 2 s " .. tostring(w2) .. ", 4 s " .. tostring(w3)
    end)
    local function hearWalking(mem, t, what, felt, north, wall)
        went, stopped = false, false
        local how = Sound.react(body, walker, mem, t, what, felt, tx, ty - north, z, x, y, z, nil, wall, false)
        return stopped, went, how
    end
    step("walking north, a zombie they know of 6 tiles north behind a wall: they walk on", function()
        local s1, w1, how = hearWalking({}, now, Z, 6, 4, Sound.WALL1)
        return not s1 and not w1, "stopped " .. tostring(s1) .. "; '" .. how .. "'"
    end)
    step("walking north, a zombie they know of 6 tiles south: they keep walking", function()
        local s1, w1, how = hearWalking({}, now, Z, 6, -4, Sound.WALL1)
        return not s1 and not w1, "stopped " .. tostring(s1) .. ", walked away " .. tostring(w1) .. "; '" .. how .. "'"
    end)
    step("something faint: they don't turn, go or stop", function()
        local w, how = hear({}, now, Sound.WHAT_FAINT, 3, 3, 0, 1, false, nil)
        local s1, w1 = hearWalking({}, now, Sound.WHAT_FAINT, 3, 3, 1)
        return not w and not s1 and not w1 and how == "", "walked away " .. tostring(w) .. ", stopped " .. tostring(s1) .. "; '" .. how .. "'"
    end)
    step("the creeping walk can be switched on and off", function()
        local was = body:getVariableBoolean(Body.SNEAK_VAR) == true
        Body.setQuiet(body, true)
        local on = body:getVariableBoolean(Body.SNEAK_VAR) == true
        Body.setPace(body, 1)
        local ranOff = body:getVariableBoolean(Body.SNEAK_VAR) ~= true
        Body.setPace(body, (st and st.fleePace) or 0)
        Body.setQuiet(body, was)
        return on and ranOff, "on " .. tostring(on) .. ", ended by running " .. tostring(ranOff)
    end)
    step("a new order wipes the place they were going back to", function()
        local mem = { prevGoalX = 1, prevGoalY = 2, prevGoalZ = 0, hAway = true, hWaitAt = now }
        local realQuiet = Body.setQuiet
        Body.setQuiet = function() end
        Sound.newOrder(body, mem)
        Body.setQuiet = realQuiet
        return mem.prevGoalX == nil and mem.hAway == nil and mem.hWaitAt == nil, "old place forgotten " .. tostring(mem.prevGoalX == nil)
    end)
    step("the game answers: their room, the weather, the zombie list", function()
        local room = nil
        local sq = body:getCurrentSquare()
        if sq ~= nil then room = sq:getRoom() end
        local wall = wallsBetween(room, room)
        local ears = Sound.dull({}, now)
        local zn = Flee.zombies()
        local where = "outdoors"
        if room ~= nil then where = "indoors" end
        return wall == 1 and ears > 0 and ears <= 1, where .. ", hearing at " .. math.floor(ears * 100 + 0.5) .. " in 100, " .. zn .. " zombies in the last scan"
    end)
    step("the game tells us about a real noise (one tiny 1-tile noise is made)", function()
        local before, wasOn = Sound.seq, Sound.on
        Sound.on = true
        addSound(nil, tx, ty, z, 1, 1)
        Sound.on = wasOn
        return Sound.seq == before + 1, "noises written down: " .. before .. " before, " .. Sound.seq .. " after"
    end)

    Sound.walkAway, Sound.halt = realWalk, realHalt
    local verdict = "HEARING TEST: " .. okCount .. " of " .. total .. " OK"
    if okCount < total then verdict = verdict .. " (see the FAIL and ERROR lines in the console)" end
    out[#out + 1] = verdict
    return out
end

function Sound.holds(body)
    if Sound.test == nil then return false end
    if HN.disabled["sound.test"] then
        Sound.test = nil
        return false
    end
    return Sound.test.body == body
end

function Sound.testStart(body, rec, now, say, isFollowing)
    if Sound.test ~= nil then
        say("Noise test is already running")
        return false
    end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local radius = Sound.RADIUS.shout
    local reach = radius * Sound.hearing()
    local zn, zx, zy, zz, zo = Flee.zombies()
    local r2, n, busy = reach * reach, 0, 0
    for i = 1, zn do
        local dx, dy, dz = x - zx[i], y - zy[i], (z - zz[i]) * Sound.FLOOR
        local d2 = dx * dx + dy * dy + dz * dz
        if d2 <= r2 and n < Sound.TEST_MAX then
            local zombie = zo[i]
            if zombie:getTarget() ~= nil or (isFollowing ~= nil and isFollowing(zombie)) then
                busy = busy + 1
            else
                n = n + 1
                tZ[n], tD[n] = zombie, math.sqrt(dx * dx + dy * dy)
            end
        end
    end
    if n == 0 then
        local why = "no zombies within " .. HN.round(reach) .. " tiles of " .. Store.fullName(rec)
        if busy > 0 then why = "the " .. busy .. " zombie(s) in reach are after a player or a survivor" end
        say("Noise test not run: " .. why)
        return false
    end
    Sound.test = { body = body, name = Store.fullName(rec), say = say, startAt = now,
                   x = x, y = y, n = n, busy = busy, reach = reach }
    Sound.make(body, rec, nil, "shout", now, x, y, z, false)
    HN.log("noise test: a shout at " .. Sound.test.name .. ", " .. n .. " zombie(s) within " .. HN.round(reach) .. " tiles")
    say("Noise test running: 12 seconds. Stay out of the zombies' sight")
    return true
end

function Sound.testStep(now)
    local t = Sound.test
    if t == nil then return end
    if t.body:getCurrentSquare() == nil then
        Sound.test = nil
        for i = 1, t.n do tZ[i] = nil end
        t.say("NOISE TEST not finished: the survivor's body went away")
        return
    end
    if now - t.startAt < Sound.TEST_MS then return end
    Sound.test = nil
    local came, gone, player, best = 0, 0, 0, 0
    for i = 1, t.n do
        local zombie = tZ[i]
        tZ[i] = nil
        if zombie:isDead() or zombie:getCurrentSquare() == nil then
            gone = gone + 1
        elseif zombie:getTarget() ~= nil then
            player = player + 1
        else
            local closer = tD[i] - math.sqrt(HN.dist2(t.x, t.y, zombie:getX(), zombie:getY()))
            if closer >= Sound.TEST_CAME then came = came + 1 end
            if closer > best then best = closer end
        end
    end
    local counted = t.n - gone - player
    local tenths = math.floor(best * 10 + 0.5)
    local detail = " (within " .. HN.round(t.reach) .. " tiles; the keenest walked " ..
        math.floor(tenths / 10) .. "." .. HN.mod(tenths, 10) .. " tiles nearer"
    if player > 0 then detail = detail .. "; " .. player .. " went for a player and are not counted" end
    if gone > 0 then detail = detail .. "; " .. gone .. " died or left" end
    if t.busy > 0 then detail = detail .. "; " .. t.busy .. " were busy at the start and left out" end
    detail = detail .. ")"
    if counted == 0 then
        t.say("NOISE TEST not finished: no zombie was left to count" .. detail)
    elseif came > 0 then
        t.say("NOISE TEST OK: " .. came .. " of " .. counted .. " zombies came to the noise at " .. t.name .. detail)
    else
        t.say("NOISE TEST FAIL: 0 of " .. counted .. " zombies came to the noise at " .. t.name .. detail)
    end
end

return Sound
