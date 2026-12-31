require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Bump, Limbs = HN.RT, HN.Store, HN.Bump, HN.Limbs

local LT = {}
HN.LimbsTest = LT
LT.EVERY = 0.1
LT.UP_S = 20
LT.CORPSE_S = 40
local busy = RT.testBusy
RT.testBusy = function() return LT.on or busy() end

local function shot(n) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_limbs" .. n .. ".png") end end

function LT.run(player)
    player = player or getSpecificPlayer(0)
    if RT.testBusy() then return RT.say(player, "LIMBS TEST NOT RUN: a test is already running") end
    if not Limbs.on() then return RT.say(player, "LIMBS TEST NOT RUN: Project Real Limbs is not on") end
    local sq = HN.Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), 2, 5)
    local bat = instanceItem(RT.WEAPON_ITEM)
    if sq == nil or bat == nil then return RT.say(player, "LIMBS TEST NOT RUN: no free ground, or no bat could be made") end
    local rec, body = RT.newPerson(sq)
    if body == nil then return RT.say(player, "LIMBS TEST NOT RUN: nobody could be made there") end
    local st, z = RT.walkState(rec.id), nil
    LT.on = true
    st.gThinkAt = HN.now() + 9e9
    local bad = {}
    local function finish()
        LT.on = nil
        RT.dropPeople({ rec.id })
        if z ~= nil then HN.tryOnce("limbstest.z", function() z:removeFromWorld() z:removeFromSquare() end) end
        RT.say(player, #bad == 0 and "LIMBS TEST PASS: struck, floored, tripped and killed, each with a physics body; a zombie too"
            or "LIMBS TEST FAIL: " .. table.concat(bad, "; "))
    end
    local function watch(who, seconds, over, done)
        local from, seen, order = getTimestampMs(), {}, {}
        local function look()
            local s, t = RealLimbs_state(who), (getTimestampMs() - from) / 1000
            if not seen[s] then seen[s] = true order[#order + 1] = s end
            if over(seen, t, s) or t > seconds then
                HN.log("limbs test: " .. table.concat(order, ", ") .. " in " .. HN.round(t * 10) / 10 .. " s")
                return done(seen, table.concat(order, ", "), t)
            end
            RT.after(LT.EVERY, look)
        end
        look()
    end
    local function free(_, t, s) return t > 0.5 and s == "none" and st.down == nil and (st.shoulder == nil or HN.now() >= st.shoulder) end
    local function blow(crit)
        st.guardAt, st.shoulder, st.upAt = nil, nil, nil
        player:setCriticalHit(crit)
        local ok, err = pcall(function() body:Hit(bat, player, 1, false, 1) end)
        player:setCriticalHit(false)
        if not ok then bad[#bad + 1] = "the blow: " .. tostring(err) end
    end
    local death, floorZombie, trip, crit, light
    light = function()
        blow(false)
        RT.after(0.3, function() shot(1) end)
        watch(body, LT.UP_S, free, function(seen, all, t)
            if not seen.standing then bad[#bad + 1] = "1 a blow: no physics body took it (" .. all .. ")" end
            if seen.lying or st.down ~= nil then bad[#bad + 1] = "1 a blow: it put them on the floor (" .. all .. ")" end
            if t > LT.UP_S then bad[#bad + 1] = "1 a blow: still not free of it after " .. LT.UP_S .. " s" end
            RT.after(1, crit)
        end)
    end
    local function fall(n, what, start, nxt)
        start()
        if st.down == nil then bad[#bad + 1] = n .. " " .. what .. ": they were not floored" end
        RT.after(0.6, function() shot(n) end)
        watch(body, LT.UP_S, free, function(seen, all, t)
            if not (seen.falling or seen.lying) then bad[#bad + 1] = n .. " " .. what .. ": no physics body took the fall (" .. all .. ")" end
            if t > LT.UP_S then bad[#bad + 1] = n .. " " .. what .. ": not up after " .. LT.UP_S .. " s (" .. all .. ")" end
            RT.after(1, nxt)
        end)
    end
    crit = function() fall(2, "a critical blow", function() blow(true) end, trip) end
    trip = function() fall(3, "a trip", function() Bump.fall(body, rec, st, "trip", "trips for the test") end, floorZombie) end
    floorZombie = function()
        z = createZombie(body:getX() + 1.5, body:getY(), body:getZ(), nil, 0, IsoDirections.S)
        if z == nil then bad[#bad + 1] = "4 no zombie could be made" return death() end
        RT.after(1, function()
            RealLimbs_hit(z, body, "blunt", "chest", 0, 0, 1.5, true)
            RT.after(0.6, function() shot(4) end)
            local knew, onFloor, states = false, false, {}
            watch(z, 12, function(_, t, s)
                if s == "falling" or s == "lying" then knew = knew or Limbs.floored(z) end
                if s == "lying" then onFloor = onFloor or z:isOnFloor() == true end
                states[tostring(z:getCurrentStateName())] = true
                return t > 1 and (onFloor or s == "none")
            end, function(_, all)
                local names = {}
                for k in pairs(states) do names[#names + 1] = k end
                HN.log("limbs test: the zombie's states: " .. table.concat(names, ", "))
                if not knew then bad[#bad + 1] = "4 the zombie never went down in a physics body (" .. all .. ")"
                elseif not onFloor then bad[#bad + 1] = "4 the zombie lies there, but the game does not call it on the floor" end
                death()
            end)
        end)
    end
    death = function()
        local name, corpse = Store.fullName(rec), false
        local function onCorpse() corpse = true end
        Events.OnDeadBodySpawn.Add(onCorpse)
        RT.die(rec, "for the Limbs test")
        RT.after(1.5, function() shot(5) end)
        watch(body, LT.CORPSE_S, function() return corpse end, function(seen, all)
            Events.OnDeadBodySpawn.Remove(onCorpse)
            if not seen.dead then bad[#bad + 1] = "5 " .. name .. "'s death: no physics body (" .. all .. ")" end
            if not corpse then bad[#bad + 1] = "5 " .. name .. "'s death: no corpse after " .. LT.CORPSE_S .. " s" end
            finish()
        end)
    end
    RT.say(player, "Limbs test: started; the answer comes in under a minute and a half")
    RT.after(1.5, light)
end
