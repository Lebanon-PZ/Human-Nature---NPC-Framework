-- HN_WalkUp.lua (v0.2.119, dialogue-plan.md D7): they come to you, and others join in.
--
-- Joe, 2026-12-24: yes, with a reason; and "they can also start conversations with you". The reason is
-- a thread they would bring up themselves (raise <facts> in the writing: a promise of yours that is
-- overdue, a wound of yours they see, hunger, a warning, a question). (v0.3.0) Whether they come is
-- weighed, not timed: how much it presses, and how much they would like to be with you rather than do
-- anything else (HN_Flow.margin: what they hold for you, who they are, boredom, loneliness, their own
-- needs and errands), together over Up.DRIVE. Something small brings over only somebody glad of your
-- company; something grave nearly anybody. One who sees you within Up.R tiles walks over, stops a step
-- away and says so ("Got a minute?", over their head). Press the Talk key and they begin with it. They
-- wait Up.WAIT_MS; not answered, they let it go, remember that you turned away, and are less keen on
-- company for a while.
--
-- Not while you talk, fight, run or lie down, nor with a zombie about, nor right after another came.
--
-- Joining in (Up.chime): as a talk of yours comes to the end of something, somebody who lives or
-- travels with them and stands by may put a word in: for you when they think well of you, against
-- you when they don't. Once a talk, by chance.
--
-- All numbers are Joe's to change. Hook: Up.mayHook, fn(rec, st, thread) -> false: not now.
-- Call rate: Up.think once a second per survivor (HN_Runtime): two compares; the threads are gone
-- through every Up.LOOK_MS for one who sees you near and is free. While one comes: a step with the
-- tend job, four times a second.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Stance = require "HumanNature/HN_Stance"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Word = require "HumanNature/HN_Word"

local Up = {}
HN.WalkUp = Up

Up.ON = true
Up.R = 12
Up.DRIVE = 45                 -- (v0.3.0) how much it presses, and how much they would like to be with you, together
Up.COST, Up.SNUB = 12, 22     -- coming over takes something out of them; being ignored more (HN_Flow: talked out)
Up.ROOM = 10                  -- game minutes: somebody has just been: they give you room
Up.LOOK_MS = 10000
Up.GO_MS, Up.WAIT_MS = 20000, 14000
Up.NEAR = 2.2
Up.CHIME, Up.CHIME_R = 3, 5   -- one talk in so many
Up.mayHook = nil
Up.at = nil                   -- game minute of the last one
Up.testing = false
Up.last = nil                 -- for tests: { id, thread, how }

local function free(body, rec, st, now)
    local g = st.goal
    if Goals.busy(st) or st.asleep or st.swinging or st.meal ~= nil or st.climbing ~= nil or st.smash ~= nil or st.chat ~= nil then return false end
    if g ~= nil and (g.useAt ~= nil or g.lying ~= nil or g.stage == "pack") or Goals.fixed(st) then return false end
    return not Goals.zombieNear(st, now, body:getX(), body:getY(), 15)
end
local function talking() for _ in pairs(Talk.held) do return true end return false end
local function ready(player)
    return not (player:isDead() or player:isOnFloor() or player:isRunning() or player:isSprinting() or player:isAiming() or player:isAsleep() or player:getVehicle() ~= nil) and HN.speed <= 1 and not talking()
end

-- What would they come over for? The thread, or nil.
function Up.reason(body, rec, st, player)
    local c = Thread.context(rec.id, rec, st, body, player)
    c.known["in.reach"] = true -- (they will be)
    local id, press = Thread.raise(c)
    if id == nil then return nil end
    -- (what they came over for already is not brought up again till it would be anyway)
    local had = rec.upFor
    if had ~= nil and had.id == id and Places.now() - had.at < math.max(60, Thread.data.threads[id] ~= nil and Thread.data.threads[id].again or 240) then return nil end
    if press + HN.Flow.margin(body, rec, st, c.who) < Up.DRIVE then return nil end
    if Up.mayHook ~= nil and HN.tryOnce("walkup.may", Up.mayHook, rec, st, id) == false then return nil end
    return id
end

function Up.think(body, rec, st, now)
    if not Up.ON or not st.seesPlayer or st.toYou ~= nil or (st.upAt ~= nil and now < st.upAt) then return end
    st.upAt = now + Up.LOOK_MS
    if Stance.quiet() and not Up.testing then return end
    local nowMin = Places.now()
    if not Up.testing and Up.at ~= nil and nowMin - Up.at < Up.ROOM then return end
    local player = getSpecificPlayer(0)
    if player == nil or math.floor(player:getZ()) ~= math.floor(body:getZ()) or HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) > Up.R * Up.R then return end
    if not free(body, rec, st, now) or not ready(player) or Talk.can(body, rec, st, player, now) ~= nil and Talk.can(body, rec, st, player, now) ~= "far" then return end
    if not Party.kin(rec, Grudge.key(player)) and Stance.toward(st, Grudge.key(player)) ~= "ease" and Stance.test ~= "ease" then return end
    local id = Up.reason(body, rec, st, player)
    if id == nil then return end
    if st.goal ~= nil then
        st.goal.paused = true
        Goals.stopUse(st.goal)
        if rec.goalX ~= nil then Walk.halt(body, rec) end
    end
    st.toYou = { thread = id, at = now, player = player }
    rec.upFor, Up.at = { id = id, at = nowMin }, nowMin
    HN.Flow.fill(rec, Up.COST)
    Up.last = { id = rec.id, thread = id, how = "comes" }
    HN.log(Store.fullName(rec) .. " comes over to you: something to say (" .. id .. ")")
end

local function over(body, rec, st, how)
    st.toYou = nil
    Up.last = { id = rec.id, thread = Up.last ~= nil and Up.last.thread or nil, how = how }
    HN.dlog(Store.fullName(rec) .. " lets it go: " .. how)
    if rec.goalX ~= nil and how ~= "talk" then Walk.halt(body, rec) end
    Goals.news(rec.id)
end

-- On their way, or waiting for you. Four times a second for the one who is.
function Up.step(body, rec, st, now)
    local h = st.toYou
    if h == nil then return end
    local p = h.player
    if st.talk ~= nil then return over(body, rec, st, "talk") end
    if Goals.urgent(st) or st.swinging or p:isDead() or Goals.zombieNear(st, now, body:getX(), body:getY(), 12) then return over(body, rec, st, "something else came first") end
    -- (v0.2.124: you can't answer from a car, nor on fast-forward: no harm done)
    if p:getVehicle() ~= nil or HN.speed > 1 then return over(body, rec, st, "you can't answer now") end
    local x, y, px, py = body:getX(), body:getY(), p:getX(), p:getY()
    local d2 = HN.dist2(x, y, px, py)
    if h.saidAt ~= nil then
        if d2 > (Up.R + 4) * (Up.R + 4) or now - h.saidAt > Up.WAIT_MS then
            Talk.say(rec.id, body, Talk.wording("upgone", Talk.manner(rec, st)))
            Word.mark(rec, Grudge.key(p), "left")
            HN.Flow.fill(rec, Up.SNUB)
            return over(body, rec, st, "you did not answer")
        end
        if h.faceAt == nil or now - h.faceAt > 1000 then
            h.faceAt = now
            HN.tryOnce("walkup.face", function() body:faceLocationF(px, py) end)
        end
        return
    end
    if now - h.at > Up.GO_MS then return over(body, rec, st, "could not get to you") end
    if d2 > Up.NEAR * Up.NEAR or math.floor(p:getZ()) ~= math.floor(body:getZ()) then
        if (h.x == nil or HN.dist2(h.x, h.y, px, py) > 2.25 or rec.goalX == nil) and (h.goAt == nil or now - h.goAt > 1000) then
            local d = math.max(0.1, math.sqrt(d2))
            local sq = Body.findFreeSquare(math.floor(px + (x - px) / d * 1.5), math.floor(py + (y - py) / d * 1.5), math.floor(p:getZ()), 0, 1)
            h.goAt = now
            if sq == nil then return end
            h.x, h.y = px, py
            Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to talk to you")
        end
        return
    end
    if rec.goalX ~= nil then
        Walk.halt(body, rec)
        HN.tryOnce("walkup.stop", function() body:setMoving(false) end)
    end
    HN.tryOnce("walkup.face", function() body:faceLocationF(px, py) end)
    h.saidAt = now
    Talk.say(rec.id, body, Talk.wording("upcall", Talk.manner(rec, st)))
    Up.last.how = "waits"
end

---------------------------------------------------------------------------
-- Joining in
---------------------------------------------------------------------------

function Up.chime(id, t)
    if t.chimed or not Up.testing and ZombRand(Up.CHIME) ~= 0 then return nil end
    local rec, body = Store.get(id), HN.RT.bodies[id]
    if rec == nil or body == nil then return nil end
    local who, now = Grudge.key(t.player), HN.now()
    for oid, ob in pairs(HN.RT.bodies) do
        local o, ost = Store.get(oid), HN.RT.walk[oid]
        if oid ~= id and o ~= nil and ost ~= nil and Party.kin(o, id) and not ost.asleep and not Goals.busy(ost) and ost.chat == nil
            and HN.dist2(body:getX(), body:getY(), ob:getX(), ob:getY()) <= Up.CHIME_R * Up.CHIME_R and math.floor(ob:getZ()) == math.floor(body:getZ()) then
            local v = Bond.trust(o, who)
            local word = v >= 5 and "chimeyes" or v <= -5 and "chimeno" or "chime"
            t.chimed = oid
            Talk.say(oid, ob, Talk.wording(word, Talk.manner(o, ost)))
            if rec.goalX == nil and o.goalX == nil then HN.tryOnce("walkup.face", function() ob:faceLocationF(t.player:getX(), t.player:getY()) end) end
            Up.last = { id = oid, how = word }
            HN.dlog(Store.fullName(o) .. " puts a word in (" .. word .. ")")
            return oid, now
        end
    end
    return nil
end
Talk.chimeHook = Up.chime

function Up.reset() Up.at, Up.last = nil, nil end

return Up
