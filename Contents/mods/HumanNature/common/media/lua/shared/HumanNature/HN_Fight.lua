local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Breath = require "HumanNature/HN_Breath"
local Panic = require "HumanNature/HN_Panic"
local Flee = require "HumanNature/HN_Flee"
local Voice = require "HumanNature/HN_Voice"
local Chase = require "HumanNature/HN_Chase"
local Grey = require "HumanNature/HN_Grey"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Bump = require "HumanNature/HN_Bump"
local Carry = require "HumanNature/HN_Carry"
local Body = require "HumanNature/HN_Body"

local Fight = {}
HN.Fight = Fight

Fight.SHOVE_VAR = "HNShove"
Fight.SHOVE_HIT_VAR = "HNShoveHit"
Fight.REACH = 1.1
Fight.REACH_SLACK = 0.3
Fight.HIT_MS = 600
Fight.END_MS = 2500
Fight.SHOVE_MIN, Fight.SHOVE_MAX = 0.2, 0.4
Fight.SHOVE_MOD = 1.5
Fight.SHOVE_DIV = 2.7
Fight.BODY_STRENGTH = 0.75
Fight.START_REACH = 1.2
Fight.LOOK_R = 2.5
Fight.REST_MS = 350
Fight.KNOCK = 35
Fight.XP_SHOVE = 2
Fight.STRENGTH = { [0] = 0.75, 0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.15, 1.2, 1.25 }
Fight.FITNESS = { [0] = 1, 0.95, 0.92, 0.89, 0.87, 0.85, 0.83, 0.81, 0.79, 0.77, 0.75 }
Fight.FREE = { ZombieIdleState = true, WalkTowardState = true, PathFindState = true }
Fight.PUSHED = { StaggerBackState = true, ZombieFallDownState = true, ZombieOnGroundState = true,
                 ZombieHitReactionState = true, ZombieGetUpState = true,
                 BodyState = true, FallState = true }
local function goingDown(z) return z:isKnockedDown() or (HN.Limbs ~= nil and HN.Limbs.floored(z)) end

Fight.REACTION_VAR = "ZombieHitReaction"
Fight.SWING_VARS = { ["1handed"] = "HNSwing1H", ["2handed"] = "HNSwing2H", heavy = "HNSwingHeavy",
    knife = "HNSwingKnife", spear = "HNSwingSpear" }
Fight.SWING_HIT_VAR = "HNSwingHit"
Fight.SWING_HIT_MS = 700
Fight.SWING_END_MS = 3000
Fight.REST_BIG_MS = 525
Fight.SKILL_DMG = { Blunt = true, Axe = true, Spear = true }
Fight.TIRED = { [0] = 1, 0.5, 0.2, 0.1, 0.05 }
Fight.BODY_LEVEL = 0.3
Fight.NOT_PLAYER = 1.5
Fight.GLOBAL = 0.15
Fight.KEEP = 2
Fight.BETTER = 1.25
Fight.WORTH = 0.6

Fight.STOMP_VAR = "HNStomp"
Fight.STOMP_HIT_VAR = "HNStompHit"
Fight.STOMP_HIT_MS = 700
Fight.STOMP_END_MS = 2500
Fight.STOMP_REST_MS = 220
Fight.STOMP_MIN, Fight.STOMP_MAX = 0.7, 1.0
Fight.STOMP_STRENGTH = 0.2
Fight.STOMP_BAREFOOT = 0.5
Fight.STOMP_HEAD_IN = 2
Fight.STOMP_HEAD = 3
Fight.STOMP_START = 1.0
Fight.STOMP_CLEAR = 2.5
Fight.FLOORED_MS = 8000
Fight.FINISH_HOLD_MS = 1500
Fight.FINISH_ASK_MS = 1000
Fight.FINISH_GO_MS = 1000
Fight.FINISH_R = 4
Fight.WAY_MS = 1000

Fight.BACK_GAP = 0.8
Fight.BACK_STEP = 2.5
Fight.BACK_ROOM = 4

Fight.count = 0
local swings = {}
Fight.swings = swings
Fight.last = nil
Fight.roll = function() return ZombRand(10000) / 10000 end

local hands = nil
function Fight.hands()
    if hands == nil then hands = instanceItem("Base.BareHands") end
    return hands
end

local function strengthShare(rec)
    return Fight.STRENGTH[Skills.level(rec, "Strength")] or 1
end

function Fight.shoveDamage(rec, r)
    local s = strengthShare(rec)
    local base = Fight.SHOVE_MIN + (Fight.SHOVE_MAX - Fight.SHOVE_MIN) * (r or Fight.roll)()
    return base * s * 2 * (s / Fight.BODY_STRENGTH) / Fight.SHOVE_DIV * Health.painFactor(Health.armPain(rec))
end

function Fight.knockChance(rec, st, behind)
    local c = Fight.KNOCK - 5 * (st.breathLv or 0) - 1.3 * Panic.level(st) + 2 * Skills.level(rec, "Strength")
    if behind then c = c + 5 end
    return c
end

function Fight.shoveBreath(rec)
    local f = (Fight.FITNESS[Skills.level(rec, "Fitness")] or 1) * 1.7 * 0.3 * 0.04
    if Traits.has(rec, "base:asthmatic") then f = f * 1.2 end
    return 0.18 * f, 0.28 * f
end

function Fight.free(body, st, id)
    if st.down ~= nil or st.asleep or swings[id] ~= nil then return false end
    if st.shoulder ~= nil and HN.now() < st.shoulder then return false end
    return Fight.FREE[tostring(body:getCurrentStateName())] == true
end

function Fight.inReach(body, z, weaponReach)
    if z == nil or z:isDead() or z:getCurrentSquare() == nil then return false, "it is gone" end
    if z:isOnFloor() then return false, "it is on the floor" end
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) then return false, "it is on another floor" end
    local reach = (weaponReach or Fight.REACH) + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > reach * reach then return false, "it is out of reach" end
    return true
end

function Fight.shove(body, rec, st, z, led)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local ok, why = Fight.inReach(body, z, led ~= nil and (Fight.REACH + led) or nil)
    if not ok then return false, why end
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.REACTION_VAR, "")
    body:setVariable(Fight.SHOVE_HIT_VAR, false)
    body:setVariable(Fight.SHOVE_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false,
        onVar = Fight.SHOVE_VAR, hitVar = Fight.SHOVE_HIT_VAR, hitMs = Fight.HIT_MS, endMs = Fight.END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeShove")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " shoves a zombie")
    return true
end

Fight.AXEMAN = 0.8
Fight.REST_BREATH = 0.15

function Fight.rest(rec, s, st)
    local ms = Fight.REST_MS
    if s ~= nil and s.stomp then
        ms = Fight.STOMP_REST_MS
    else
        local kind = s ~= nil and s.w ~= nil and s.w.kind or nil
        if kind == "1handed" or kind == "2handed" or kind == "heavy" then ms = Fight.REST_BIG_MS end
        ms = ms / Health.armSpeed(rec)
        if s ~= nil and s.w ~= nil and s.w.perk == "Axe" and Traits.has(rec, "base:axeman") then ms = ms * Fight.AXEMAN end
    end
    if st == nil then return ms end
    return ms * (1 + Fight.REST_BREATH * (st.breathLv or 0))
end

function Fight.after(z, body, id)
    return Chase.chasing(z) == id or z:getTarget() == body
end
Fight.onto = Fight.after
Flee.afterHook = Fight.after
Flee.huntHook = function(z) return Chase.isChasing(z) or z:getTarget() ~= nil end

Fight.LEAD_ON = false
Fight.LEAD_R = 4.5
Fight.LEAD_MIN = 1
Fight.LEAD_MAX = 8
Fight.LEAD_OLD_MS = 600
Fight.LEAD_ARM_MS = 300
Fight.LEAD_HOLD_MS = 600
Fight.LEAD_RE_MS = 80
Fight.leadMs = { shove = 320, swing = 140 }
local arms = {}
Fight.arms = arms

local function leadLearn(kind, s, byClock)
    if byClock then return end
    local ms = s.hitAt - s.t
    if ms < 50 or ms > 900 then return end
    Fight.leadMs[kind] = Fight.leadMs[kind] * 0.7 + ms * 0.3
end

local function disarm(id)
    if arms[id] ~= nil then
        arms[id] = nil
        Fight.count = Fight.count - 1
    end
end

local function shoveIt(rec, st, h, z, now)
    if h == nil then return true end
    return Fight.shoveFirst ~= nil and HN.tryOnce("fight.shoveFirst", Fight.shoveFirst, rec, st, z, now) == true
        and Grey.over(rec, st, "fight.floor", Fight.knockChance(rec, st, false) - Fight.critChance(rec, st, h, false), Fight.FLOOR_GREY, now)
end

Fight.footHook, Fight.guardHook = nil, nil
function Fight.react(body, rec, st, now)
    if st.finishing and not st.swinging and now >= (st.finishUntil or 0) then Fight.finishEnd(body, rec, st) end
    if st.stand or st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
    if (Flee.zombies() or 0) == 0 then return false end
    local n, zx, zy, zz, zo = Flee.nearby(st, body:getX(), body:getY())
    if n == 0 then return false end
    local resting = st.fightRestAt ~= nil and now < st.fightRestAt
    if resting and not st.stand then return false end
    if st.swinging or st.down ~= nil or st.asleep then return false end
    if st.stand and Fight.footHook ~= nil and HN.tryOnce("fight.foot", Fight.footHook, body, rec, st, now) == true then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, reach2 = Fight.LOOK_R * Fight.LOOK_R, Fight.START_REACH * Fight.START_REACH
    local h = Fight.weapon(rec.id, body)
    if h ~= nil and h.gun then h = nil end
    if h ~= nil then
        local wr = Fight.reach(rec, h)
        if wr * wr > reach2 then reach2 = wr * wr end
    end
    local best, bestD = nil, nil
    local floorZ, floorD, clear, mine = nil, nil, true, st.floored
    if mine ~= nil and not st.finishing and now - mine.at > Fight.FLOORED_MS then
        st.floored, mine = nil, nil
    end
    local clear2 = Fight.STOMP_CLEAR * Fight.STOMP_CLEAR
    local nearZ, nearD = nil, nil
    local nextZ, nextD, afterN = nil, nil, 0
    local scan2 = look2
    if Fight.LEAD_ON and st.stand and Fight.LEAD_R * Fight.LEAD_R > scan2 then scan2 = Fight.LEAD_R * Fight.LEAD_R end
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= scan2 then
            local zom = zo[i]
            if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                local d2 = HN.dist2(x, y, zom:getX(), zom:getY())
                if zom:isOnFloor() or (mine ~= nil and mine.z == zom and goingDown(zom)) then
                    if d2 <= look2 and (floorD == nil or d2 < floorD) and ((mine ~= nil and mine.z == zom) or Fight.after(zom, body, rec.id)) then
                        floorZ, floorD = zom, d2
                    end
                else
                    if d2 <= clear2 then clear = false end
                    if (d2 <= reach2 or st.stand) and Fight.after(zom, body, rec.id) then
                        afterN = afterN + 1
                        if d2 <= reach2 then
                            if bestD == nil or d2 < bestD then
                                nextZ, nextD = best, bestD
                                best, bestD = zom, d2
                            elseif nextD == nil or d2 < nextD then
                                nextZ, nextD = zom, d2
                            end
                        end
                        if nearD == nil or d2 < nearD then nearZ, nearD = zom, d2 end
                    end
                end
            end
        end
    end
    local closing = 0
    if Fight.LEAD_ON and st.stand and nearZ ~= nil then
        local d = math.sqrt(nearD)
        if st.clZ == nearZ and st.clAt ~= nil and now > st.clAt and now - st.clAt <= Fight.LEAD_OLD_MS then
            local c = (st.clD - d) * 1000 / (now - st.clAt)
            if c >= Fight.LEAD_MIN and c <= Fight.LEAD_MAX then closing = c end
        end
        st.clZ, st.clD, st.clAt = nearZ, d, now
    else
        st.clZ = nil
    end
    if resting then
        if nearZ ~= nil then Fight.backOff(body, rec, st, nearZ, nearD, now, h, afterN - 1) end
        return false
    end
    if best == nil and closing > 0 and not st.finishing and arms[rec.id] == nil
            and Fight.free(body, st, rec.id) and body:CanSee(nearZ) == true then
        local shove = shoveIt(rec, st, h, nearZ, now)
        local reach, ms = Fight.REACH, Fight.leadMs.shove
        if not shove then reach, ms = Fight.reach(rec, h), Fight.leadMs.swing end
        local startD = reach + closing * ms / 1000
        local waitMs = (st.clD - startD) * 1000 / closing
        if waitMs <= 0 then
            local led = st.clD - reach
            if led < 0 then led = 0 end
            if shove then return Fight.shove(body, rec, st, nearZ, led) == true end
            return Fight.swing(body, rec, st, nearZ, led) == true
        elseif waitMs <= Fight.LEAD_ARM_MS then
            arms[rec.id] = { body = body, rec = rec, st = st, z = nearZ, startD = startD, reach = reach, shove = shove,
                d0 = st.clD, t0 = HN.now(), untilMs = HN.now() + Fight.LEAD_HOLD_MS }
            Fight.count = Fight.count + 1
            return false
        end
    end
    if best == nil then
        if floorZ == nil and mine ~= nil and clear then
            local zom = mine.z
            if not zom:isDead() and zom:getCurrentSquare() ~= nil and math.floor(zom:getZ()) == z
                    and (zom:isOnFloor() or goingDown(zom)) then
                local d2 = HN.dist2(x, y, zom:getX(), zom:getY())
                if d2 <= Fight.FINISH_R * Fight.FINISH_R then floorZ, floorD = zom, d2 end
            end
        end
        if floorZ ~= nil and clear then return Fight.finishOff(body, rec, st, floorZ, floorD, now) end
        return false
    end
    if not Fight.free(body, st, rec.id) then return false end
    if nextZ ~= nil then best, bestD = Fight.pick(rec, st, best, bestD, nextZ, nextD) end
    if body:CanSee(best) ~= true then return false end
    st.fightSeenAt = now
    if h ~= nil then
        local minR = h.item:getMinRange()
        local floorIt = bestD <= Fight.START_REACH * Fight.START_REACH and shoveIt(rec, st, h, best, now)
        if bestD >= minR * minR and not floorIt then return Fight.swing(body, rec, st, best) == true end
    end
    if bestD > Fight.START_REACH * Fight.START_REACH then return false end
    return Fight.shove(body, rec, st, best) == true
end

Fight.PICK_GREY = 0.35
Fight.PICK_SAME = 0.25
function Fight.pick(rec, st, a, a2, b, b2)
    local da, db = math.sqrt(a2), math.sqrt(b2)
    if st.lastHit == a then da = da - Fight.PICK_SAME elseif st.lastHit == b then db = db - Fight.PICK_SAME end
    st.pickN = (st.pickN or 0) + 1
    if db - da < Grey.once(rec, st, "fight.pick", Fight.PICK_GREY, st.pickN) then return b, b2 end
    return a, a2
end


Fight.noKnock = nil

Fight.onBlow = nil
Fight.shoveFirst = nil
Fight.FLOOR_GREY = 8
local function blowTold(rec, st, z, last, now)
    st.lastHit = nil
    if not last.dead then st.lastHit = z end
    if Fight.onBlow == nil then return end
    local lost = last.lost
    if last.dead then lost = last.before end
    HN.tryOnce("fight.onBlow", Fight.onBlow, rec, st, z, lost, last.dead, now)
end

local landWeapon
local landStomp
local landPerson
local landShovePerson

local function land(id, s, byClock)
    if s.onLand ~= nil then
        s.hit = true
        s.hitAt = HN.now()
        HN.tryOnce("fight.moveLand", s.onLand, id, s, byClock)
        return
    end
    if s.shot then
        s.hit = true
        s.hitAt = HN.now()
        if Fight.onShot ~= nil then HN.tryOnce("fight.onShot", Fight.onShot, id, s, byClock) end
        return
    end
    if s.personShove then return landShovePerson(id, s, byClock) end
    if s.person then return landPerson(id, s, byClock) end
    if s.stomp then return landStomp(id, s, byClock) end
    if s.w ~= nil then return landWeapon(id, s, byClock) end
    s.hit = true
    s.hitAt = HN.now()
    leadLearn("shove", s, byClock)
    local body, rec, st, z = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t }
    Fight.last = last
    local ok, why = Fight.inReach(body, z)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s shove meets nothing: " .. why)
        return
    end
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local knock = Fight.roll() * 100 < Fight.knockChance(rec, st, behind) and z ~= Fight.noKnock
    body:setCriticalHit(knock)
    z:Hit(Fight.hands(), body, Fight.shoveDamage(rec), true, Fight.SHOVE_MOD)
    HN.tryOnce("chase.afterHit", Chase.afterHit, z)
    body:setCriticalHit(false)
    last.hit, last.knock, last.behind = true, knock, behind
    st.lastHit = z
    if knock then
        HN.news(rec, st, "floored")
        st.floored = { z = z, at = s.hitAt }
    end
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each)
    Skills.gain(rec, "Strength", Fight.XP_SHOVE, "shoving")
    local how = knock and "and knocks it down" or "back"
    HN.log(name .. " shoves a zombie " .. how .. (behind and " (from behind)" or ""))
end

local function finish(id, s)
    swings[id] = nil
    Fight.count = Fight.count - 1
    s.st.fightRestAt = HN.now() + (s.restMs or Fight.rest(s.rec, s, s.st))
    s.st.swinging = nil
    local o = s.order
    if o ~= nil and s.body:getCurrentSquare() ~= nil then
        s.order = nil
        Walk.go(s.body, s.rec, s.st, o[1], o[2], o[3], o[4], o[5], o[6])
    end
    if s.body:getCurrentSquare() ~= nil then
        s.body:setVariable(s.onVar, false)
        s.body:setVariable(s.hitVar, false)
    end
    if s.onEnd ~= nil then HN.tryOnce("fight.moveEnd", s.onEnd, id, s) end
end

function Fight.cut(id)
    local s = swings[id]
    if s == nil then return false end
    s.cut = true
    finish(id, s)
    return true
end
Bump.cutHook = Fight.cut

Fight.onShot = nil
Fight.pickHook = nil
function Fight.startMove(body, rec, st, o)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if st.meal ~= nil then HN.Meal.stop(st) end
    body:setVariable(o.hitVar, false)
    body:setVariable(o.onVar, true)
    o.body, o.rec, o.st, o.t, o.hit = body, rec, st, HN.now(), false
    swings[rec.id] = o
    st.swinging = true
    Fight.count = Fight.count + 1
    return true
end

function Fight.cancel(id)
    disarm(id)
    local s = swings[id]
    if s ~= nil then
        s.cut = true
        finish(id, s)
    end
end

function Fight.swinging(id) return swings[id] ~= nil end

Walk.swingHook = function(body, rec, st, x, y, z, viaX, viaY, why)
    local s = swings[rec.id]
    if s == nil then st.swinging = nil return false end
    if s.swap then
        s.cut = true
        finish(rec.id, s)
        return false
    end
    s.order = { x, y, z, viaX, viaY, why }
    return true
end

local held = {}
Fight.held = held

function Fight.weapon(id, body)
    local h = held[id]
    if h == nil or h.item == nil or (body ~= nil and h.body ~= body) then return nil end
    return h
end
function Fight.forgetHeld(id) held[id] = nil end

function Fight.swingKind(body, item, two)
    local v = tostring(body:getVariableString("Weapon"))
    if Fight.SWING_VARS[v] ~= nil then return v end
    local anim = tostring(item:getSwingAnim())
    if anim == "Stab" then return "knife" end
    if anim == "Heavy" then return "heavy" end
    if anim == "Spear" then return "spear" end
    if two then return "2handed" end
    return "1handed"
end

function Fight.guardEquip()
    if Fight.equipGuarded then return true end
    if Fishing == nil or Fishing.Handler == nil or Fishing.Handler.onEquipPrimary == nil then return false end
    local old = Fishing.Handler.onEquipPrimary
    local wrapped = function(player, item)
        if player ~= nil and instanceof(player, "IsoPlayer") then return old(player, item) end
    end
    Events.OnEquipPrimary.Remove(old)
    Events.OnEquipPrimary.Add(wrapped)
    Fishing.Handler.onEquipPrimary = wrapped
    Fight.equipGuarded = true
    HN.log("the game's fishing listener is now asked only about players (a survivor taking a weapon in hand made it log an error)")
    return true
end

function Fight.stance(h)
    if h ~= nil and (h.two or h.kind == "2handed" or h.kind == "heavy" or h.kind == "spear") then return "2h" end
    return "1h"
end

function Fight.arm(body, rec)
    local h = held[rec.id]
    local ver = Carry.version(rec)
    if h ~= nil and h.body == body and h.ver == ver then return h end
    local e = Fight.pickHook ~= nil and HN.tryOnce("fight.pick", Fight.pickHook, rec, body) or nil
    if e == nil then e = Carry.best(rec, function(x) return x.wd end) end
    if h ~= nil and h.body == body and h.e == e then
        h.ver = ver
        return h
    end
    local item = nil
    if e ~= nil then item = Carry.make(e) end
    if item == nil then e = nil end
    if not Fight.equipGuarded then HN.tryOnce("fight.guardEquip", Fight.guardEquip) end
    body:setPrimaryHandItem(item)
    local two = item ~= nil and item:isTwoHandWeapon() == true
    if two then body:setSecondaryHandItem(item) else body:setSecondaryHandItem(nil) end
    local had = h ~= nil and h.item ~= nil
    h = { body = body, ver = ver, e = e, item = item, two = two }
    held[rec.id] = h
    if item ~= nil then
        h.kind = Fight.swingKind(body, item, two)
        if item:isRanged() then
            h.gun = true
            h.kind = tostring(item:getSwingAnim()) == "Handgun" and "handgun" or "rifle"
        end
        local p = item:getPerk()
        if p ~= nil then h.perk = tostring(p:getId()) end
        h.name = tostring(e.d)
        HN.log(Store.fullName(rec) .. " has " .. h.name .. " in hand")
    elseif had then
        HN.log(Store.fullName(rec) .. " has empty hands")
    end
    return h
end

Fight.SWAP_ON = true
Fight.SWAP_MS = 500
Fight.SWAP_VAR, Fight.SWAP_HIT_VAR, Fight.SWAP_DO = "HNSwap", "HNSwapHit", "HNSwapDo"
Fight.PLACES = { ["back"] = "back", ["holster right"] = "holsterright", ["holster left"] = "holsterleft", ["belt left"] = "beltleft", ["belt right"] = "beltright" }
Fight.lastSwap = nil

local carried = nil
local function carryPlaces()
    carried = {}
    local defs = ISHotbarAttachDefinition
    if defs == nil then return end
    for i = 1, #defs do
        local d = defs[i]
        if d ~= nil and d.attachments ~= nil and d.animset ~= nil then
            for kind in pairs(d.attachments) do
                if carried[kind] == nil then carried[kind] = d.animset end
            end
        end
    end
end
function Fight.place(h)
    if carried == nil then HN.tryOnce("fight.carryPlaces", carryPlaces) end
    local kind = nil
    pcall(function() kind = h.item:getAttachmentType() end)
    local p = kind ~= nil and carried ~= nil and Fight.PLACES[carried[kind]] or nil
    if p ~= nil then return p end
    if h.gun then return h.kind == "handgun" and "holsterright" or "back" end
    return h.two and "back" or "beltleft"
end

local function showHands(body, h)
    if body:getCurrentSquare() == nil then return end
    local item = h ~= nil and h.item or nil
    body:setPrimaryHandItem(item)
    body:setSecondaryHandItem(item ~= nil and h.two and item or nil)
end

function Fight.showHeld(body, id) showHands(body, held[id]) end

function Fight.showSwap(body, rec, st, old, done)
    local id = rec.id
    local new = held[id]
    local hadOld, hasNew = old ~= nil and old.item ~= nil, new ~= nil and new.item ~= nil
    if not Fight.SWAP_ON or (not hadOld and not hasNew) or (hadOld and hasNew and old.e == new.e)
            or rec.goalX ~= nil or st.fleeing or not Fight.free(body, st, id) then
        if done ~= nil then done() end
        return false
    end
    local last = { id = id }
    Fight.lastSwap = last
    local function half(way, h, onLand, onEnd)
        local pose = way .. Fight.place(h)
        last[way] = pose
        body:setVariable(Fight.SWAP_DO, pose)
        local ok = Fight.startMove(body, rec, st, { swap = true, onVar = Fight.SWAP_VAR, hitVar = Fight.SWAP_HIT_VAR,
            hitMs = Fight.SWAP_MS / 2, endMs = Fight.SWAP_MS, restMs = 0, onLand = onLand, onEnd = onEnd })
        return ok
    end
    local function over()
        showHands(body, held[id])
        if done ~= nil then done() end
    end
    local function out()
        local now = held[id]
        if now == nil or now.item == nil then return over() end
        showHands(body, nil)
        if not half("out", now, function() showHands(body, held[id]) end, over) then over() end
    end
    if hadOld then
        showHands(body, old)
        if not half("away", old, function() showHands(body, nil) end, function(_, s) if s.cut then over() else out() end end) then over() end
    else
        out()
    end
    return true
end

function Fight.reach(rec, h)
    local r = h.item:getMaxRange()
    if Fight.SKILL_DMG[h.perk] and (Skills.level(rec, h.perk) or 0) >= 7 then r = r * 1.2 end
    return r
end

function Fight.weaponDamage(rec, st, h, behind, r)
    local item = h.item
    local lo, hi = item:getMinDamage(), item:getMaxDamage()
    local d = lo + (hi - lo) * (r or Fight.roll)()
    local lv = h.perk ~= nil and Skills.level(rec, h.perk) or 0
    if Fight.SKILL_DMG[h.perk] then
        if lv >= 7 then d = d * 1.2 elseif lv >= 3 then d = d * 1.1 end
    end
    d = d * strengthShare(rec)
    d = d * Health.painFactor(Health.armPain(rec))
    if Traits.has(rec, "base:emaciated") then d = d * 0.4
    elseif Traits.has(rec, "base:very underweight") then d = d * 0.6
    elseif Traits.has(rec, "base:underweight") then d = d * 0.8 end
    d = d * 2
    local panic = Panic.level(st)
    if panic > 1 then d = d - 0.1 * panic end
    if d < 0.1 then d = 0.1 end
    d = d * (Fight.TIRED[st.breathLv or 0] or 1) * (Fight.TIRED[Needs.level(rec, "fatigue")] or 1)
    local base = d
    d = d * (Fight.BODY_LEVEL + 0.1 * Fight.weaponLevel(rec)) / Fight.BODY_LEVEL
    if behind then d = d * 1.5 end
    return d, base
end

function Fight.critChance(rec, st, h, behind)
    if h.kind == "knife" then return 0 end
    local c = h.item:getCriticalChance()
    if h.item:isAlwaysKnockdown() then c = 100 end
    c = c + 3 * Fight.weaponLevel(rec) - 5 * (st.breathLv or 0) - 5 * Carry.level(rec) - 1.3 * Panic.level(st)
    local tough = ((SandboxVars or {}).ZombieLore or {}).Toughness
    if tough == 1 then c = c - 6 elseif tough == 3 then c = c + 6 end
    if c < 10 then c = 10 end
    if c > 90 then c = 90 end
    if behind then c = c + 5 end
    return c
end

function Fight.swingBreath(rec, h)
    local w = h.item:getActualWeight()
    if w < 1 then w = 1 end
    local f = (Fight.FITNESS[Skills.level(rec, "Fitness")] or 1) * h.item:getEnduranceMod() * 0.3 * 0.04
    if Fight.SKILL_DMG[h.perk] and (Skills.level(rec, h.perk) or 0) >= 8 then f = f * 0.8 end
    if Traits.has(rec, "base:asthmatic") then f = f * 1.2 end
    return w * 0.18 * f, w * 0.28 * f
end

Bump.holdHook = function(rec, body)
    local h = Fight.weapon(rec.id, body)
    return h ~= nil and h.kind or nil
end

function Fight.swingSound(body, item)
    HN.tryOnce("fight.swingSound", function()
        local n = item:getSwingSound()
        if n ~= nil and n ~= "" then body:getEmitter():playSound(n) end
    end)
end
function Fight.hitSound(body, item)
    HN.tryOnce("fight.hitSound", function()
        local em = body:getEmitter()
        local sw = item:getSwingSound()
        if sw ~= nil and sw ~= "" then em:stopSoundByName(sw) end
        local n = item:getZombieHitSound()
        if n ~= nil and n ~= "" then em:playSoundImpl(n, nil) end
    end)
end

local function isBlunt(item)
    return item:isOfWeaponCategory(WeaponCategory.BLUNT) or item:isOfWeaponCategory(WeaponCategory.SMALL_BLUNT)
end
local function skinRead(p)
    local parts = p:getBodyDamage():getBodyParts()
    local t = {}
    for i = 0, parts:size() - 1 do
        local q = parts:get(i)
        t[i + 1] = { sc = q:scratched(), cu = q:isCut(), bl = q:bleeding(), bt = q:getBleedingTime() }
    end
    return t
end
local function skinMend(p, before)
    local parts = p:getBodyDamage():getBodyParts()
    local n = 0
    for i = 0, parts:size() - 1 do
        local q, b = parts:get(i), before[i + 1]
        if b ~= nil then
            local mended = false
            if q:isCut() and not b.cu then
                q:setCut(false); q:setCutTime(0); mended = true
            end
            if q:scratched() and not b.sc then
                q:setScratched(false, false); q:setScratchTime(0); mended = true
            end
            if mended then
                q:setBleeding(b.bl == true)
                q:setBleedingTime(b.bt or 0)
                n = n + 1
            end
        end
    end
    return n
end

function Fight.swing(body, rec, st, z, led)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return false, "they hold no weapon" end
    if h.gun then return false, "they hold a gun" end
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local reach = Fight.reach(rec, h)
    local ok, why = Fight.inReach(body, z, reach + (led or 0))
    if not ok then return false, why end
    local var = Fight.SWING_VARS[h.kind] or Fight.SWING_VARS["1handed"]
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.SWING_HIT_VAR, false)
    body:setVariable(var, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false, w = h, reach = reach,
        onVar = var, hitVar = Fight.SWING_HIT_VAR, hitMs = Fight.SWING_HIT_MS, endMs = Fight.SWING_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeAttack")
    Fight.swingSound(body, h.item)
    local cost = Fight.swingBreath(rec, h)
    Breath.set(rec, st, Breath.get(st) - cost)
    HN.dlog(Store.fullName(rec) .. " swings " .. h.name .. " at a zombie")
    return true
end

function Fight.wear(rec, h)
    local n = h.item:getConditionLowerChance() + (Skills.level(rec, "Maintenance") or 0) + math.floor(Fight.weaponLevel(rec) / 2)
    if n < 1 then n = 1 end
    if math.floor(Fight.roll() * n) ~= 0 then return false, false end
    local c = h.item:getCondition() - 1
    h.item:setCondition(c)
    h.e.c = c
    if c > 0 then return true, false end
    Carry.drop(rec, h.e)
    HN.log(Store.fullName(rec) .. "'s " .. h.name .. " breaks")
    if h.body:getCurrentSquare() ~= nil then Fight.arm(h.body, rec) end
    return true, true
end

landWeapon = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    leadLearn("swing", s, byClock)
    local body, rec, st, z, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = h.name }
    Fight.last = last
    local ok, why = Fight.inReach(body, z, s.reach)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s swing meets nothing: " .. why)
        return
    end
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local crit = Fight.roll() * 100 < Fight.critChance(rec, st, h, behind) and z ~= Fight.noKnock
    local dmg, base = Fight.weaponDamage(rec, st, h, behind)
    local del = math.sqrt(HN.dist2(body:getX(), body:getY(), zx, zy)) / item:getMaxRange() * 2
    if del < 0.3 then del = 1 end
    local before = z:getHealth()
    local times = HN.tryOnce("fight.hitTimes", Fight.hitTimes, z) or 1
    body:setCriticalHit(crit)
    z:Hit(item, body, dmg, false, del)
    HN.tryOnce("chase.afterHit", Chase.afterHit, z)
    body:setCriticalHit(false)
    Fight.hitSound(body, item)
    local mult = 1
    if crit then mult = math.max(2, item:getCriticalDamageMultiplier()) end
    last.hit, last.crit, last.behind, last.dmg, last.del = true, crit, behind, dmg, del
    last.before, last.lost = before, before - z:getHealth()
    last.expect = dmg * times * del * Fight.NOT_PLAYER * Fight.BODY_LEVEL * mult * Fight.GLOBAL
    last.dead = z:isDead() == true
    blowTold(rec, st, z, last, s.hitAt)
    if crit and not last.dead then st.floored = { z = z, at = s.hitAt } end
    local _, each = Fight.swingBreath(rec, h)
    local share = base / item:getMaxDamage()
    if share > 1 then share = 1 end
    Breath.set(rec, st, Breath.get(st) - each * share)
    if h.perk ~= nil then Skills.gain(rec, h.perk, math.min(base * 0.9, 3), "fighting") end
    Skills.gain(rec, "Strength", 1, "fighting")
    if (st.breathLv or 0) == 0 then Skills.gain(rec, "Fitness", 1, "fighting") end
    if math.floor(Fight.roll() * 2) == 0 then Skills.gain(rec, "Maintenance", 2, "fighting") end
    HN.log(name .. " hits a zombie with " .. h.name .. (crit and " and knocks it down" or "") ..
        (behind and " (from behind)" or "") .. (last.dead and ": it is dead" or ""))
    if last.dead then HN.news(rec, st, "kill") elseif crit then HN.news(rec, st, "floored") end
    local _, broke = Fight.wear(rec, h)
    last.broke = broke
    if broke then HN.news(rec, st, "weaponBroke") end
end

Fight.oursHook = nil
Fight.struckYouHook = nil
Fight.shovedHook = nil
Fight.lastStrike = nil

function Fight.strike(body, rec, st, target)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return false, "they hold no weapon" end
    if h.gun then return false, "they hold a gun" end
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    if math.floor(target:getZ()) ~= math.floor(body:getZ()) then return false, "they are on another floor" end
    local reach = Fight.reach(rec, h)
    local r = reach + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()) > r * r then return false, "they are out of reach" end
    local var = Fight.SWING_VARS[h.kind] or Fight.SWING_VARS["1handed"]
    body:faceLocationF(target:getX(), target:getY())
    body:setVariable(Fight.SWING_HIT_VAR, false)
    body:setVariable(var, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = target, person = true, t = HN.now(), hit = false, w = h, reach = reach,
        onVar = var, hitVar = Fight.SWING_HIT_VAR, hitMs = Fight.SWING_HIT_MS, endMs = Fight.SWING_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeAttack")
    Fight.swingSound(body, h.item)
    local cost = Fight.swingBreath(rec, h)
    Breath.set(rec, st, Breath.get(st) - cost)
    HN.dlog(Store.fullName(rec) .. " swings " .. h.name .. " at a person")
    return true
end

landPerson = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, p, h = s.body, s.rec, s.st, s.target, s.w
    local item = h.item
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = h.name, person = true }
    Fight.lastStrike = last
    if p:isDead() or p:getCurrentSquare() == nil then
        last.why = "they are gone"
    elseif math.floor(p:getZ()) ~= math.floor(body:getZ()) then
        last.why = "they are on another floor"
    else
        local r = s.reach + Fight.REACH_SLACK
        if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > r * r then last.why = "they are out of reach" end
    end
    if last.why ~= nil then
        HN.dlog(name .. "'s swing at a person meets nothing: " .. last.why)
        return
    end
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local behind = Flee.inFront(body:getX() - px, body:getY() - py, fx, fy) == 0
    local crit = Fight.roll() * 100 < Fight.critChance(rec, st, h, behind)
    local dmg, base = Fight.weaponDamage(rec, st, h, behind)
    if body:getVariableString(Fight.REACTION_VAR) == "Bite" then body:setVariable(Fight.REACTION_VAR, "") end
    local skinWas = nil
    local ours = Fight.oursHook ~= nil and Fight.oursHook(p) or nil
    if ours == nil and HN.tryOnce("fight.blunt", isBlunt, item) == true then
        last.skin = Health.bluntKind(item:getType())
        if not Health.breaksSkin(item:getType()) then skinWas = HN.tryOnce("fight.skinRead", skinRead, p) end
    end
    p:setHitFromBehind(behind)
    HN.tryOnce("fight.hitpvp", function() p:setVariable("hitpvp", false) end)
    body:setCriticalHit(crit)
    local ok, err = pcall(function() p:Hit(item, body, dmg, false, 1) end)
    body:setCriticalHit(false)
    last.how = "the game's own hit"
    if not ok then
        last.err = tostring(err)
        local ok2, err2 = pcall(function()
            p:getBodyDamage():DamageFromWeapon(item, -1)
            p:setHitReaction("HitReaction")
        end)
        last.how = "the wound roll alone"
        if not ok2 then
            last.how, last.err2 = "nothing", tostring(err2)
        end
        HN.log(name .. "'s blow at a person: the game's own hit failed (" .. last.err .. "); used " .. last.how)
    end
    last.hit = last.how ~= "nothing"
    if skinWas ~= nil then
        last.mended = HN.tryOnce("fight.skinMend", skinMend, p, skinWas)
        last.bruise = last.mended ~= nil
    end
    if last.hit then Fight.hitSound(body, item) end
    if last.hit and ours == nil and Fight.struckYouHook ~= nil then HN.tryOnce("fight.struckYou", Fight.struckYouHook, id, p) end
    last.crit, last.behind, last.dmg = crit, behind, dmg
    last.reaction, last.down = tostring(p:getHitReaction()), p:isKnockedDown() == true
    local _, each = Fight.swingBreath(rec, h)
    local share = base / item:getMaxDamage()
    if share > 1 then share = 1 end
    Breath.set(rec, st, Breath.get(st) - each * share)
    HN.log(name .. " hits a person with " .. h.name .. (crit and " and knocks them down" or "") .. (behind and " (from behind)" or ""))
    local _, broke = Fight.wear(rec, h)
    last.broke = broke
end

Fight.SHOVE_DOWN = 20
function Fight.shovePersonChance(rec, st, p, behind)
    local c = Fight.SHOVE_DOWN
        + 2 * ((Skills.level(rec, "Strength") or 5) - Bump.strengthOf(p))
        + 1 * ((Skills.level(rec, "Fitness") or 5) - Bump.fitnessOf(p))
        - 5 * (st.breathLv or 0) - 5 * Carry.level(rec) - 1.3 * Panic.level(st)
    if behind then c = c + 5 end
    if c < 0 then c = 0 end
    return c
end

function Fight.shoveAt(body, rec, st, target)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    if target == nil or target:isDead() or target:getCurrentSquare() == nil then return false, "they are gone" end
    if math.floor(target:getZ()) ~= math.floor(body:getZ()) then return false, "they are on another floor" end
    local r = Fight.REACH + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), target:getX(), target:getY()) > r * r then return false, "they are out of reach" end
    body:faceLocationF(target:getX(), target:getY())
    body:setVariable(Fight.REACTION_VAR, "")
    body:setVariable(Fight.SHOVE_HIT_VAR, false)
    body:setVariable(Fight.SHOVE_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = target, personShove = true, t = HN.now(), hit = false,
        onVar = Fight.SHOVE_VAR, hitVar = Fight.SHOVE_HIT_VAR, hitMs = Fight.HIT_MS, endMs = Fight.END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeShove")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " shoves at a person")
    return true
end

landShovePerson = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, p = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, weapon = "a shove", person = true, shove = true }
    Fight.lastStrike = last
    if p:isDead() or p:getCurrentSquare() == nil then
        last.why = "they are gone"
    elseif math.floor(p:getZ()) ~= math.floor(body:getZ()) then
        last.why = "they are on another floor"
    else
        local r = Fight.REACH + Fight.REACH_SLACK
        if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > r * r then last.why = "they are out of reach" end
    end
    if last.why ~= nil then
        HN.dlog(name .. "'s shove at a person meets nothing: " .. last.why)
        return
    end
    local px, py = p:getX(), p:getY()
    local fx, fy = p:getDotWithForwardDirection(px + 1, py), p:getDotWithForwardDirection(px, py + 1)
    local behind = Flee.inFront(body:getX() - px, body:getY() - py, fx, fy) == 0
    local chance = Fight.shovePersonChance(rec, st, p, behind)
    local down = Fight.roll() * 100 < chance
    local already = false
    pcall(function() already = p:isBumped() or p:isOnFloor() end)
    local ours = Fight.oursHook ~= nil and Fight.oursHook(p) or nil
    if ours ~= nil then
        last.how = HN.tryOnce("fight.shovedOurs", Fight.shovedHook, ours, p, behind, down, rec, body) or "nothing"
    elseif already then
        last.how = "nothing (you were already reeling)"
    elseif down then
        local ok = pcall(function()
            p:setHitFromBehind(behind)
            p:setKnockedDown(true)
        end)
        last.how = ok and "a knock-down" or "nothing"
    else
        last.how = HN.tryOnce("fight.shovedYou", function() Bump.throwOff(p, body); return "a stagger" end) or "nothing"
    end
    last.hit = last.how == "a knock-down" or last.how == "a stagger"
    last.down, last.behind, last.chance = last.how == "a knock-down", behind, chance
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each)
    HN.log(name .. " shoves " .. (ours ~= nil and "somebody" or "you") .. " " .. (last.down and "over" or "back") .. (behind and " (from behind)" or "") .. " (" .. HN.round(chance) .. " in 100 to floor you)" ..
        (last.hit and "" or ": " .. tostring(last.how)))
end

function Fight.wants(rec, st, item)
    if not instanceof(item, "HandWeapon") or item:isRanged() or item:isBroken() then return false end
    local top = item:getMaxDamage()
    if top < Fight.WORTH then return false end
    local best, n = nil, 0
    Carry.best(rec, function(e)
        if e.wd ~= nil then
            n = n + 1
            if best == nil or e.wd > best then best = e.wd end
        end
        return nil
    end)
    if n == 0 then return true end
    if n >= Fight.KEEP then return false end
    return top > best * Fight.BETTER
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Fight.wants(rec, st, item) end

local shoes = {}
Fight.shoesOf = shoes

local function readShoes(body)
    local iv = body:getItemVisuals()
    if iv == nil then return nil end
    for i = 0, iv:size() - 1 do
        local v = iv:get(i)
        local si = v ~= nil and v:getScriptItem() or nil
        if si ~= nil and si:isBodyLocation(ItemBodyLocation.SHOES) then
            local item = v:getInventoryItem() or instanceItem(v:getItemType())
            if item ~= nil and instanceof(item, "Clothing") then return item:getStompPower(), tostring(item:getDisplayName()) end
        end
    end
    return nil
end

function Fight.shoes(body, id)
    local s = shoes[id]
    if s == nil or s.body ~= body then
        s = { body = body }
        s.power, s.name = HN.tryOnce("fight.shoes", readShoes, body)
        if s.power == nil and HN.disabled["fight.shoes"] then s.power, s.name = 1, "shoes" end
        shoes[id] = s
    end
    return s.power, s.name
end
function Fight.forgetShoes(id) shoes[id] = nil end

function Fight.hitTimes(z)
    local n = (z:getHitTime() or 0) + 1
    if n >= 4 then return (n - 2) * 1.5 end
    return 1
end

function Fight.stompDamage(rec, st, body, head, behind, r)
    local d = Fight.STOMP_MIN + (Fight.STOMP_MAX - Fight.STOMP_MIN) * (r or Fight.roll)()
    d = d + Fight.STOMP_STRENGTH * (Skills.level(rec, "Strength") or 0)
    local power = Fight.shoes(body, rec.id)
    d = d * (power or Fight.STOMP_BAREFOOT)
    d = d * Health.painFactor(Health.legPain(rec))
    d = d * (Fight.TIRED[st.breathLv or 0] or 1) * (Fight.TIRED[Needs.level(rec, "fatigue")] or 1)
    if head then d = d * Fight.STOMP_HEAD end
    local base = d
    d = d * (Fight.BODY_LEVEL + 0.1 * Fight.weaponLevel(rec)) / Fight.BODY_LEVEL
    if behind then d = d * 1.5 end
    return d, base, power
end

function Fight.onFloor(body, z)
    if z == nil or z:isDead() or z:getCurrentSquare() == nil then return false, "it is gone" end
    if not z:isOnFloor() then return false, "it is on its feet" end
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) then return false, "it is on another floor" end
    local reach = Fight.REACH + Fight.REACH_SLACK
    if HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()) > reach * reach then return false, "it is out of reach" end
    return true
end

local function halt(body, rec)
    rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
    body:getPathFindBehavior2():cancel()
    body:setVariable("bPathfind", false)
    body:setMoving(false)
end

function Fight.stomp(body, rec, st, z)
    if not Fight.free(body, st, rec.id) then return false, "they are not free to" end
    local ok, why = Fight.onFloor(body, z)
    if not ok then return false, why end
    if rec.goalX ~= nil then HN.tryOnce("fight.halt", halt, body, rec) end
    body:faceLocationF(z:getX(), z:getY())
    body:setVariable(Fight.REACTION_VAR, "Floor")
    body:setVariable(Fight.STOMP_HIT_VAR, false)
    body:setVariable(Fight.STOMP_VAR, true)
    swings[rec.id] = { body = body, rec = rec, st = st, target = z, t = HN.now(), hit = false, stomp = true,
        onVar = Fight.STOMP_VAR, hitVar = Fight.STOMP_HIT_VAR, hitMs = Fight.STOMP_HIT_MS, endMs = Fight.STOMP_END_MS }
    st.swinging = true
    Fight.count = Fight.count + 1
    HN.tryOnce("fight.voice", Voice.say, body, rec, "MeleeStomp")
    local swing = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - swing)
    HN.dlog(Store.fullName(rec) .. " stamps at a zombie on the floor")
    return true
end

landStomp = function(id, s, byClock)
    s.hit = true
    s.hitAt = HN.now()
    local body, rec, st, z = s.body, s.rec, s.st, s.target
    local name = Store.fullName(rec)
    local last = { id = id, hit = false, byClock = byClock, ms = s.hitAt - s.t, stomp = true }
    Fight.last = last
    local ok, why = Fight.onFloor(body, z)
    if not ok then
        last.why = why
        HN.dlog(name .. "'s stomp meets nothing: " .. why)
        return
    end
    local zx, zy = z:getX(), z:getY()
    local fx, fy = z:getDotWithForwardDirection(zx + 1, zy), z:getDotWithForwardDirection(zx, zy + 1)
    local behind = Flee.inFront(body:getX() - zx, body:getY() - zy, fx, fy) == 0
    local head = math.floor(Fight.roll() * Fight.STOMP_HEAD_IN) == 0
    local dmg, base, power = Fight.stompDamage(rec, st, body, head, behind)
    local del = math.sqrt(HN.dist2(body:getX(), body:getY(), zx, zy)) / Fight.REACH * 2
    if del < 0.3 then del = 1 end
    local before = z:getHealth()
    local times = HN.tryOnce("fight.hitTimes", Fight.hitTimes, z) or 1
    body:setCriticalHit(false)
    z:Hit(Fight.hands(), body, dmg, false, del)
    HN.tryOnce("chase.afterHit", Chase.afterHit, z)
    last.hit, last.head, last.behind, last.dmg, last.del, last.times, last.shoes = true, head, behind, dmg, del, times, power
    last.before, last.lost = before, before - z:getHealth()
    last.expect = dmg * times * del * Fight.NOT_PLAYER * Fight.BODY_LEVEL * Fight.GLOBAL
    last.dead = z:isDead() == true
    blowTold(rec, st, z, last, s.hitAt)
    local _, each = Fight.shoveBreath(rec)
    Breath.set(rec, st, Breath.get(st) - each * 2)
    Skills.gain(rec, "Strength", 1, "fighting")
    if (st.breathLv or 0) == 0 then Skills.gain(rec, "Fitness", 1, "fighting") end
    HN.log(name .. " stamps on a zombie" .. (head and "'s head" or "") .. (last.dead and ": it is dead" or ""))
    if last.dead then
        HN.news(rec, st, "kill")
        if st.floored ~= nil and st.floored.z == z then st.floored = nil end
    end
end

function Fight.finishOk(body, rec, st, now)
    if st.finishAskAt ~= nil and now - st.finishAskAt < Fight.FINISH_ASK_MS then return st.finishAsk == true end
    local up = 0
    local n, zx, zy, zz, zo = Flee.zombies()
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r2 = Fight.STAND_R * Fight.STAND_R
    for i = 1, n or 0 do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil and not zom:isOnFloor()
                        and not (st.floored ~= nil and st.floored.z == zom) then
                    up = up + 1
                end
            end
        end
    end
    local may = up <= Fight.standLimit(rec, st)
    if (st.prBand or 0) > 0 and (up > 0 or st.prBroke) then may = false end
    st.finishAskAt, st.finishAsk, st.finishUp = now, may, up
    return st.finishAsk
end

function Fight.wayClear(body, z)
    local a, b = body:getCurrentSquare(), z:getCurrentSquare()
    if a == nil or b == nil then return false end
    local cell = getCell()
    local x, y, zf = a:getX(), a:getY(), a:getZ()
    local tx, ty = b:getX(), b:getY()
    for _ = 1, 5 do
        if x == tx and y == ty then return true end
        local nx, ny = x, y
        if tx > x then nx = x + 1 elseif tx < x then nx = x - 1 end
        if ty > y then ny = y + 1 elseif ty < y then ny = y - 1 end
        local n = cell:getGridSquare(nx, ny, zf)
        if n == nil or a:isBlockedTo(n) then return false end
        a, x, y = n, nx, ny
    end
    return x == tx and y == ty
end

function Fight.finishOff(body, rec, st, z, d2, now)
    if not Fight.finishOk(body, rec, st, now) then return false end
    if st.wayZ ~= z or st.wayAt == nil or now - st.wayAt >= Fight.WAY_MS then
        st.wayZ, st.wayAt = z, now
        st.wayOk = HN.tryOnce("fight.way", Fight.wayClear, body, z) == true
    end
    if not st.wayOk then return false end
    if not Fight.free(body, st, rec.id) then return false end
    st.finishUntil = now + Fight.FINISH_HOLD_MS
    if not st.finishing then
        st.finishing = true
        if rec.goalX ~= nil and not st.fleeing then st.finishBack = { rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY } end
        HN.log(Store.fullName(rec) .. " goes to finish the zombie on the floor")
    end
    if d2 <= Fight.STOMP_START * Fight.STOMP_START then
        if body:CanSee(z) ~= true then return false end
        return Fight.stomp(body, rec, st, z) == true
    end
    if st.finishZ ~= z or st.finishGoAt == nil or now - st.finishGoAt >= Fight.FINISH_GO_MS then
        st.finishZ, st.finishGoAt = z, now
        Walk.go(body, rec, st, z:getX(), z:getY(), math.floor(z:getZ()), nil, nil, "finish")
    end
    return false
end

function Fight.finishEnd(body, rec, st)
    st.finishing, st.finishUntil, st.finishZ, st.finishGoAt, st.finishAskAt = nil, nil, nil, nil, nil
    st.wayZ, st.wayAt, st.wayOk = nil, nil, nil
    local f = st.floored
    if f ~= nil and (f.z:isDead() or f.z:getCurrentSquare() == nil or HN.now() - f.at > Fight.FLOORED_MS) then st.floored = nil end
    local b = st.finishBack
    st.finishBack = nil
    if not st.fleeing and st.down == nil then
        if b ~= nil then
            Walk.go(body, rec, st, b[1], b[2], b[3], b[4], b[5], "back from a stomp")
        elseif rec.goalX ~= nil then
            HN.tryOnce("fight.halt", halt, body, rec)
        end
    end
end

local function stepOk(cell, from, x, y, z)
    local sq = cell:getGridSquare(x, y, z)
    if sq == nil or not sq:isFree(false) or from:isBlockedTo(sq) then return nil end
    return sq
end

local function zombieAt(st, now, x, y, z, px, py, skip)
    local n, zx, zy, zz, zo = Flee.nearby(st, px, py)
    for i = 1, n or 0 do
        if zz[i] == z and zo[i] ~= skip and HN.dist2(x, y, zx[i], zy[i]) <= 1 then
            if Flee.knows(st, now, zx[i], zy[i], HN.dist2(px, py, zx[i], zy[i]), Flee.MEMORY_MS) then return true end
        end
    end
    return false
end

function Fight.backSpot(body, st, zx, zy, now, skip, step, rightFirst)
    step = step or Fight.BACK_STEP
    local here = body:getCurrentSquare()
    if here == nil then return nil end
    local x, y, z = body:getX(), body:getY(), here:getZ()
    local dx, dy = x - zx, y - zy
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.05 then return nil end
    dx, dy = dx / len, dy / len
    local cell = getCell()
    local k = 0.70710678
    local ways = { { dx, dy, "back" }, { (dx - dy) * k, (dx + dy) * k, "left" }, { (dx + dy) * k, (dy - dx) * k, "right" } }
    if rightFirst then ways[2], ways[3] = ways[3], ways[2] end
    for w = 1, 3 do
        local ux, uy = ways[w][1], ways[w][2]
        local x1, y1 = math.floor(x + ux), math.floor(y + uy)
        local x2, y2 = math.floor(x + ux * 2), math.floor(y + uy * 2)
        local s1 = here
        if x1 ~= here:getX() or y1 ~= here:getY() then s1 = stepOk(cell, here, x1, y1, z) end
        local s2 = s1
        if s1 ~= nil and (x2 ~= x1 or y2 ~= y1) then s2 = stepOk(cell, s1, x2, y2, z) end
        if s1 ~= nil and s2 ~= nil and s2 ~= here
                and not zombieAt(st, now, x1 + 0.5, y1 + 0.5, z, x, y, skip) and not zombieAt(st, now, x2 + 0.5, y2 + 0.5, z, x, y, skip) then
            local room = 0
            for ox = -1, 1 do
                for oy = -1, 1 do
                    if (ox ~= 0 or oy ~= 0) and stepOk(cell, s2, x2 + ox, y2 + oy, z) ~= nil then room = room + 1 end
                end
            end
            if room >= Fight.BACK_ROOM then
                local x3, y3 = math.floor(x + ux * step), math.floor(y + uy * step)
                local r = step
                if (x3 ~= x2 or y3 ~= y2) and stepOk(cell, s2, x3, y3, z) == nil then r = 2 end
                if r > step then r = step end
                return x + ux * r, y + uy * r, ways[w][3]
            end
        end
    end
    return nil
end

Fight.BACK_ONE = 0.5
Fight.BACK_MORE = 0.5
Fight.BACK_BREATH = 0.25
Fight.BACK_PR = 40
Fight.BACK_GREY = 0.75
Fight.BACK_SHORT = 0.25
Fight.BACK_SHORT_STEP = 1.5
function Fight.roomWanted(rec, st, others)
    local w = Fight.BACK_ONE + Fight.BACK_BREATH * (st.breathLv or 0) + (st.pr or 0) / Fight.BACK_PR
    if (others or 0) > 0 then w = w + Fight.BACK_MORE end
    return w
end

function Fight.backOff(body, rec, st, z, d2, now, h, others)
    if h == nil or st.backing ~= nil or st.finishing or rec.goalX ~= nil then return false end
    if st.backTried == st.fightRestAt then return false end
    local reach = Fight.reach(rec, h) + Fight.BACK_GAP
    if d2 > reach * reach then return false end
    if not Fight.free(body, st, rec.id) then return false end
    st.backTried = st.fightRestAt
    st.backAsk = (st.backAsk or 0) + 1
    local over = Fight.roomWanted(rec, st, others) - Grey.once(rec, st, "fight.back", Fight.BACK_GREY, st.backAsk)
    if over <= 0 then
        st.backHeld = (st.backHeld or 0) + 1
        HN.dlog(Store.fullName(rec) .. " holds their feet for the next blow")
        return false
    end
    local step = nil
    if over < Fight.BACK_SHORT then step = Fight.BACK_SHORT_STEP end
    local zx, zy = z:getX(), z:getY()
    local bx, by, way = Fight.backSpot(body, st, zx, zy, now, z, step, Grey.own(rec, st, "fight.backSide") > 0)
    if bx == nil then
        if not st.walled then
            st.walled = true
            HN.log(Store.fullName(rec) .. " has their back to the wall: nowhere to step back to")
            HN.news(rec, st, "cornered")
        end
        return false
    end
    st.walled = nil
    st.backing = { z = z, way = way, at = now }
    st.backSteps = (st.backSteps or 0) + 1
    if way ~= "back" then st.backSide = (st.backSide or 0) + 1 end
    if step ~= nil then st.backShort = (st.backShort or 0) + 1 end
    Fight.pose(body, rec, st)
    body:faceLocationF(zx, zy)
    Walk.go(body, rec, st, bx, by, math.floor(body:getZ()), nil, nil, "backstep")
    body:faceLocationF(zx, zy)
    HN.dlog(Store.fullName(rec) .. " takes " .. (step ~= nil and "a short step " or "a step ") .. (way == "back" and "back" or ("back and to the " .. way)) .. " from a zombie, weapon up")
    return true
end

function Fight.pose(body, rec, st)
    local want, kind = nil, nil
    if st.stand and st.down == nil and not st.asleep and not st.fleeing then
        local h = Fight.weapon(rec.id, body)
        if h ~= nil then
            kind = Fight.stance(h)
            want = st.backing ~= nil and "back" or "aim"
            if st.backing ~= nil and st.backing.turned then want = nil end
            if h.gun and want == "aim" then
                if st.pose ~= nil then
                    if body:getCurrentSquare() ~= nil then Body.setBack(body, nil) end
                    st.pose, st.poseBody = nil, nil
                end
                return
            end
        end
    end
    if want == nil then kind = nil end
    local key = want and (want .. kind) or nil
    if st.pose == key and st.poseBody == body then return end
    if body:getCurrentSquare() == nil then return end
    Body.setBack(body, want == "back" and kind or nil)
    Body.setAim(body, want == "aim" and kind or nil)
    st.pose, st.poseBody = key, body
    if key == nil then st.poseBody = nil end
end

function Fight.walkStep(body, rec, st, now)
    local b = st.backing
    if b ~= nil then
        local over = rec.goalX == nil or not st.stand or st.down ~= nil or st.fleeing
        if over then
            st.backing = nil
            if st.stand and st.down == nil and not st.fleeing then
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
                body:setMoving(false)
                if b.turned and Fight.guardHook ~= nil then
                    local gx, gy = HN.tryOnce("fight.guard", Fight.guardHook, body, rec, st, 0, 0)
                    if gy ~= nil then body:faceLocationF(gx, gy) end
                end
            end
        elseif not b.turned and not st.swinging and not b.z:isDead() and b.z:getCurrentSquare() ~= nil then
            body:faceLocationF(b.z:getX(), b.z:getY())
        end
    end
    if not st.stand then st.walled = nil end
    Fight.pose(body, rec, st)
end

Fight.STAND_R = 8
Fight.GAP_LOOK_R = 20
Fight.STAND_MAX = 2
Fight.STAND_RADIUS = 0.01
Fight.BITE_FRESH_MIN = 60

function Fight.freshBite(rec)
    local hp = rec.hp
    if hp == nil then return false end
    local now = nil
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bi ~= nil then
            now = now or Health.now()
            if now - p.bi.at <= Fight.BITE_FRESH_MIN then return true end
        end
    end
    return false
end

function Fight.standLimit(rec, st)
    if Fight.weapon(rec.id) == nil then return 0, "their hands are empty" end
    local panic = Panic.level(st)
    if panic >= 4 then return 0, "they are terrified" end
    if Fight.freshBite(rec) then return 0, "they have just been bitten" end
    local lim = Fight.STAND_MAX
    if Health.overall(rec) < 50 then return lim - 1, "they are hurt" end
    if panic >= 3 then return lim - 1, "they are frightened" end
    if (st.breathLv or 0) >= 3 then return lim - 1, "they are out of breath" end
    return lim, nil
end

Fight.judge = nil

function Fight.stands(body, rec, st, now)
    if Fight.weapon(rec.id, body) == nil then return false end
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return false end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local r = Fight.STAND_R
    if st.gapping or st.prGap or st.prRest ~= nil then r = Fight.GAP_LOOK_R end
    local r2 = r * r
    local known, after, bestD, bx, by = 0, 0, nil, nil, nil
    local aft2 = nil
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= r2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    known = known + 1
                    if bestD == nil or d2 < bestD then bestD, bx, by = d2, zx[i], zy[i] end
                    if Fight.after(zom, body, rec.id) then
                        after = after + 1
                        if st.gapping then d2 = HN.dist2(x, y, zom:getX(), zom:getY()) end
                        if aft2 == nil or d2 < aft2 then aft2 = d2 end
                    end
                end
            end
        end
    end
    if known == 0 then return false, 0 end
    if Fight.judge ~= nil then
        local yes, many, no, far = HN.tryOnce("pressure.judge", Fight.judge, body, rec, st, now, after, aft2)
        if yes ~= nil then return yes, known, many, no, bx, by, far end
    end
    local limit, why = Fight.standLimit(rec, st)
    if after == 0 then return false, known, limit, "none of them is after them", bx, by end
    if known > limit then return false, known, limit, why or (known .. " are too many"), bx, by end
    return true, known, limit, nil, bx, by
end

Flee.leaveHook = function(body, rec, st, now, radius, standing)
    if st.finishing and now < (st.finishUntil or 0) then return Fight.STAND_RADIUS end
    if Fight.weapon(rec.id, body) == nil then
        st.stand, st.gapping = nil, nil
        if st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
        return nil
    end
    local stand, known, limit, why, bx, by, far = Fight.stands(body, rec, st, now)
    if stand then
        if st.gapping then
            st.gapping = nil
            if rec.goalX ~= nil and st.down == nil and st.shelter == nil then HN.tryOnce("fight.halt", halt, body, rec) end
            HN.dlog(Store.fullName(rec) .. " has made some distance and turns to face them")
        end
        if not st.stand then
            st.stand = true
            HN.log(Store.fullName(rec) .. " stands their ground, " .. Fight.weapon(rec.id).name .. " in hand (" .. known .. " zombie(s) coming" ..
                (st.prCost ~= nil and HN.Pressure ~= nil and ("; " .. HN.Pressure.worthText(st)) or "") .. ")")
        end
        if st.fleeing and rec.goalX == nil and st.shelter == nil and st.down == nil then Flee.standDown(body, st, now) end
        if rec.goalX == nil and not st.swinging and st.down == nil and bx ~= nil then
            if Fight.guardHook ~= nil then
                local gx, gy = HN.tryOnce("fight.guard", Fight.guardHook, body, rec, st, bx, by)
                if gx == false then bx = nil elseif gy ~= nil then bx, by = gx, gy end
            end
            if bx ~= nil then body:faceLocationF(bx, by) end
        end
        if st.pose == nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
        return Fight.STAND_RADIUS
    end
    if st.stand then
        st.stand = nil
        if (known or 0) > 0 then HN.log(Store.fullName(rec) .. " gives ground: " .. tostring(why)) end
        if st.pose ~= nil then HN.tryOnce("fight.walk", Fight.walkStep, body, rec, st, now) end
    end
    if far ~= nil then
        st.gapping = true
        return math.max(radius, far)
    end
    st.gapping = nil
    return nil
end

Fight.BITE_VAR = "HNBite"
Fight.BITE_LOW_VAR = "HNBiteLow"
Fight.BITE_HIT_VAR = "HNBiteHit"
Fight.BODY_GAP = 0.08
Fight.BITE_REACH = 0.72 + Fight.BODY_GAP
Fight.CRAWL_REACH = 1.3
Fight.BITE_LAND = 1.0
Fight.ON_THEM = 0.9
Fight.BITE_HIT_MS = 900
Fight.BITE_END_MS = 2500
Fight.BITE_REST_MS = 1500
Fight.BITE_LINES = 3
Fight.DRAG = { 2, 3, 6 }
Fight.DEFEND_LORE = { -7, 0, 7 }
Fight.MELEE_SHARE = { [0] = -5, -2, 0, 1, 2, 3, 4, 5, 5, 6, 7 }
Fight.REAR_T = { { 0, 0 }, { -8, -15 }, { -15, -30 } }
Fight.REAR_L = { { 0, 0 }, { -12, -12 }, { -35, -27 } }
Fight.REAR_B = { { 0, 0 }, { -8, -3 }, { -25, -7 } }
Fight.REROLL = { [2] = 70, [1] = 80, [0] = 90 }
Fight.WOUND_WORDS = { sc = "scratched", cu = "cut", bi = "bitten" }
Fight.WOUND_NEWS = { sc = "scratched", cu = "cut", bi = "bitten" }
Fight.BITE_SOUND = { sc = "ZombieScratch", cu = "ZombieScratch", bi = "ZombieBite", cloth = "ZombieRipClothing", neck = "NeckBite" }
Fight.NECK = 10
Fight.FEED_R, Fight.FEED_N = 8, 3
Fight.PAIN_CLIP = { sc = "PainFromScratch", cu = "PainFromLacerate", bi = "PainFromBite" }

local bites = {}
Fight.bites = bites
Fight.lastBite = nil
Fight.biteTest = nil

local function r100() return math.floor(Fight.roll() * 100) end

function Fight.lore()
    local sv = SandboxVars or {}
    local lore = sv.ZombieLore or {}
    local s = lore.Strength
    if s ~= 1 and s ~= 3 then s = 2 end
    local rear = sv.RearVulnerability
    if rear ~= 1 and rear ~= 2 then rear = 3 end
    return s, rear, lore.ZombiesDragDown ~= false
end

function Fight.weaponLevel(rec)
    local h = Fight.held[rec.id]
    if h == nil or h.item == nil or h.perk == nil then return 0 end
    local lv = Skills.level(rec, h.perk) or 0
    if h.perk == "Axe" then return lv end
    if lv < 1 then return 0 end
    return lv - 1
end

function Fight.defendChance(rec, st, n, strength)
    return Fight.weaponLevel(rec) * 3 + Skills.level(rec, "Fitness") * 2 + Skills.level(rec, "Strength") * 2
        - n * 5 - (st.breathLv or 0) * 2 - Carry.level(rec) * 2 - Needs.level(rec, "fatigue") * 3
        + (Fight.DEFEND_LORE[strength] or 0)
end

function Fight.biteLines(rec, n, pos, rear)
    if n < 1 then n = 1 end
    local t = 15 + (Fight.MELEE_SHARE[Fight.weaponLevel(rec)] or -5) - 10 * (n - 1)
    if Traits.has(rec, "base:thickskinned") then t = t * 1.3 end
    if Traits.has(rec, "base:thinskinned") then t = t / 1.3 end
    local l, b = 65 - 15 * (n - 1), 85 - 30 * (n - 1)
    if pos ~= 2 then
        local k = (pos == 0) and 1 or 2
        t = t + Fight.REAR_T[rear][k]
        l = l + Fight.REAR_L[rear][k]
        b = b + Fight.REAR_B[rear][k]
        if pos == 0 and n > 2 then l, b = l - 15, b - 15 end
    end
    return t, l, b
end

function Fight.biteWound(rec, n, pos, rear, r)
    r = r or r100
    local t, l, b = Fight.biteLines(rec, n, pos, rear)
    if not (r() > t) then return nil end
    local kind = "sc"
    if r() > l then kind = "cu" end
    if r() > b then kind = "bi" end
    return kind
end

function Fight.bitePart(n, pos, crawler, r)
    r = r or r100
    local function pick(lo, hi) return lo + math.floor(r() * (hi - lo + 1) / 100) end
    if crawler then
        if r() < 10 then return pick(11, 17) end
        return pick(12, 17)
    end
    local i
    if r() < 10 then i = pick(1, 11) else i = pick(1, 10) end
    if pos == 0 and r() < 10 * n + 5 then i = 10 end
    if (i == 9 or i == 10) and r() > (Fight.REROLL[pos] or 70) then i = pick(1, 8) end
    return i
end

function Fight.onThem(body, rec)
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local look2, on2, k = Fight.LOOK_R * Fight.LOOK_R, Fight.ON_THEM * Fight.ON_THEM, 0
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then
            local zom = zo[i]
            if not zom:isDead() and zom:getCurrentSquare() ~= nil
                and HN.dist2(x, y, zom:getX(), zom:getY()) <= on2 and Fight.onto(zom, body, rec.id) then
                k = k + 1
            end
        end
    end
    return k
end

local function biteEnd(z, b, what, extra)
    b.hit = true
    b.endAt = HN.now()
    local last = { id = b.id, what = what, byClock = b.byClock, ms = b.endAt - b.t }
    if extra ~= nil then
        for k, v in pairs(extra) do last[k] = v end
    end
    Fight.lastBite = last
    return last
end

Fight.onKilled = nil

local function crunch(z, body, kind, i)
    HN.tryOnce("fight.biteSound", function()
        local name = Fight.BITE_SOUND[kind]
        if kind == "bi" then name = i == Fight.NECK and Fight.BITE_SOUND.neck or z:getBiteSoundName() or name end
        HN.dlog("bite sound " .. tostring(name) .. ": " .. tostring(body:getEmitter():playSound(name)))
    end)
end

function Fight.feed(corpse)
    local function call()
        if corpse:getStaticMovingObjectIndex() == -1 then return 0 end
        local n, zx, zy, zz, zo = Flee.zombies()
        local x, y, z, sent = corpse:getX(), corpse:getY(), math.floor(corpse:getZ()), corpse:getEatingZombies():size()
        for i = 1, n or 0 do
            local q = zo[i]
            if sent < Fight.FEED_N and zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= Fight.FEED_R * Fight.FEED_R and not q:isDead() and q:getCurrentSquare() ~= nil
                and q:getTarget() == nil and not Chase.isChasing(q) and q:getEatBodyTarget() == nil then
                q:setBodyToEat(corpse)
                sent = sent + 1
                HN.dlog("a zombie comes to eat, " .. HN.round(math.sqrt(HN.dist2(x, y, zx[i], zy[i]))) .. " tiles off")
            end
        end
        return sent
    end
    HN.RT.after(1.5, function() HN.tryOnce("fight.feedCall", call) end)
    HN.RT.after(8, function() HN.tryOnce("fight.feedCall", call) end)
end

local function biteLand(z, b, byClock)
    b.byClock = byClock
    local body, rec, st = b.body, b.rec, b.st
    local name = Store.fullName(rec)
    if body:getCurrentSquare() == nil or Store.get(b.id) == nil then return biteEnd(z, b, "gone") end
    if z:isDead() or z:getCurrentSquare() == nil then return biteEnd(z, b, "gone") end
    local state = tostring(z:getCurrentStateName())
    if z:isStaggerBack() or z:isKnockedDown() or Fight.PUSHED[state] then return biteEnd(z, b, "knocked back") end
    local crawler = z:isCrawling()
    local land = crawler and Fight.CRAWL_REACH or Fight.BITE_LAND
    local bx, by = body:getX(), body:getY()
    local zx, zy = z:getX(), z:getY()
    if math.floor(z:getZ()) ~= math.floor(body:getZ()) or HN.dist2(bx, by, zx, zy) > land * land or body:CanSee(z) ~= true then
        HN.dlog("a zombie snaps at " .. name .. " and misses")
        return biteEnd(z, b, "missed")
    end
    local s = swings[b.id]
    if s ~= nil and s.target == z then
        HN.dlog(name .. "'s shove stops a zombie's bite")
        return biteEnd(z, b, "shoved off")
    end
    local strength, rear, drag = Fight.lore()
    local n = Fight.onThem(body, rec)
    if n < 1 then n = 1 end
    local fx, fy = body:getDotWithForwardDirection(bx + 1, by), body:getDotWithForwardDirection(bx, by + 1)
    local pos = Flee.inFront(zx - bx, zy - by, fx, fy)
    local extra = { n = n, pos = pos, down = st.down ~= nil }
    if drag and n >= (Fight.DRAG[strength] or 3) then
        HN.log(name .. " is dragged down by " .. n .. " zombies")
        crunch(z, body, "bi", Fight.NECK)
        biteEnd(z, b, "dragged down", extra)
        if Fight.onKilled ~= nil then HN.tryOnce("fight.killed", Fight.onKilled, rec, "dragged down by zombies") end
        return
    end
    if pos == 2 and not crawler and n <= 3 and r100() < Fight.defendChance(rec, st, n, strength) then
        z:setStaggerBack(true)
        HN.log(name .. " beats a zombie off")
        HN.news(rec, st, "beatenOff")
        return biteEnd(z, b, "beaten off", extra)
    end
    if crawler and r100() < 50 then return biteEnd(z, b, "missed", extra) end
    local kind = Fight.biteWound(rec, n, pos, rear)
    local i = Fight.bitePart(n, pos, crawler)
    extra.part, extra.kind = i, kind
    local part = Health.PARTS[i].name
    if kind == nil then
        HN.dlog("a zombie claws at " .. name .. "'s " .. part .. " and does not break the skin")
        return biteEnd(z, b, "no wound", extra)
    end
    local defense = body:getBodyPartClothingDefense(i - 1, kind == "bi", false)
    if r100() < defense then
        HN.log("a zombie goes for " .. name .. "'s " .. part .. ", but their clothes stop it")
        crunch(z, body, "cloth", i)
        return biteEnd(z, b, "clothes", extra)
    end
    crunch(z, body, kind, i)
    Health.wound(rec, i, kind, nil, nil, "a zombie")
    local dmg = (math.floor(Fight.roll() * 1000) / 1000) * (10 + math.floor(Fight.roll() * 10))
    Health.setPartHealth(rec, i, Health.partHealth(rec, i) - dmg)
    if Fight.biteTest ~= b.id and Health.zombieWound(rec, kind, nil, function(m) return math.floor(Fight.roll() * m) end) then
        extra.infected = true
        HN.dlog(name .. " is infected")
    end
    if Store.get(b.id) == nil then return biteEnd(z, b, "wound", extra) end
    HN.log(name .. " is " .. Fight.WOUND_WORDS[kind] .. " on the " .. part .. " by a zombie" ..
        (pos == 0 and " (from behind)" or "") .. (n > 1 and (" (" .. n .. " on them)") or ""))
    HN.tryOnce("fight.pain", Voice.say, body, rec, Fight.PAIN_CLIP[kind])
    if not Bump.guarded(st) then HN.tryOnce("fight.flinch", Bump.flinch, body, rec, st, pos == 0) end
    biteEnd(z, b, "wound", extra)
    HN.news(rec, st, Fight.WOUND_NEWS[kind])
    if pos == 0 then HN.news(rec, st, "behind") end
    st.woundAt = HN.now()
    Health.checkDeath(rec)
end

function Fight.bitten(body, rec, st, now)
    if (Flee.zombies() or 0) == 0 then return 0 end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local n, zx, zy, zz, zo = Flee.nearby(st, x, y)
    if n == 0 then return 0 end
    local look2, lines, started = Fight.LOOK_R * Fight.LOOK_R, Fight.BITE_LINES, 0
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= look2 then
            local zom = zo[i]
            local b = bites[zom]
            if b ~= nil and b.hit and now >= b.restAt then
                bites[zom] = nil
                b = nil
            end
            if b == nil and lines > 0 and not zom:isDead() and zom:getCurrentSquare() ~= nil then
                local reach = zom:isCrawling() and Fight.CRAWL_REACH or Fight.BITE_REACH
                if HN.dist2(x, y, zom:getX(), zom:getY()) <= reach * reach and Fight.onto(zom, body, rec.id)
                    and not zom:isStaggerBack() and not zom:isKnockedDown()
                    and Fight.PUSHED[tostring(zom:getCurrentStateName())] == nil then
                    lines = lines - 1
                    if body:CanSee(zom) == true then
                        zom:setVariable(Fight.BITE_HIT_VAR, false)
                        zom:setBumpType(Fight.biteMove(st, zom:isCrawling()))
                        bites[zom] = { z = zom, id = rec.id, body = body, rec = rec, st = st, t = now, hit = false, restAt = 0 }
                        Fight.count = Fight.count + 1
                        started = started + 1
                        HN.dlog("a zombie goes to bite " .. Store.fullName(rec))
                    end
                end
            end
        end
    end
    return started
end

function Fight.biteMove(st, crawler)
    local d = st.down
    if d ~= nil and d.phase ~= "fall" and not crawler then return Fight.BITE_LOW_VAR end
    return Fight.BITE_VAR
end

local function biteTick(now)
    for z, b in pairs(bites) do
        if not b.hit then
            local gone = z:isDead() or z:getCurrentSquare() == nil
            if gone or z:getVariableBoolean(Fight.BITE_HIT_VAR) then
                biteLand(z, b, false)
            elseif now - b.t >= Fight.BITE_HIT_MS then
                biteLand(z, b, true)
            end
            if b.hit then
                Fight.count = Fight.count - 1
                b.restAt = HN.now() + Fight.BITE_REST_MS
            end
        end
    end
end

function Fight.resetBites()
    for z, b in pairs(bites) do
        if not b.hit then Fight.count = Fight.count - 1 end
        bites[z] = nil
    end
end

local turn = {}
function Fight.onTick()
    if Fight.count <= 0 then return end
    local now = HN.now()
    biteTick(now)
    local n = 0
    for id in pairs(arms) do
        n = n + 1
        turn[n] = id
    end
    for i = 1, n do
        local id = turn[i]
        local a = arms[id]
        if a ~= nil then
            local body, z = a.body, a.z
            if body:getCurrentSquare() == nil or z:isDead() or z:getCurrentSquare() == nil or now > a.untilMs
                    or a.st.swinging or a.st.down ~= nil or not a.st.stand then
                disarm(id)
            else
                local d = math.sqrt(HN.dist2(body:getX(), body:getY(), z:getX(), z:getY()))
                local startD, dt = a.startD, now - a.t0
                if dt >= Fight.LEAD_RE_MS then
                    local c = (a.d0 - d) * 1000 / dt
                    if c < 0 then c = 0 elseif c > Fight.LEAD_MAX then c = Fight.LEAD_MAX end
                    startD = a.reach + c * (a.shove and Fight.leadMs.shove or Fight.leadMs.swing) / 1000
                end
                if d <= startD then
                    disarm(id)
                    local led = d - a.reach
                    if led < 0 then led = 0 end
                    if a.shove then
                        HN.tryOnce("fight.ledShove", Fight.shove, body, a.rec, a.st, z, led)
                    else
                        HN.tryOnce("fight.ledSwing", Fight.swing, body, a.rec, a.st, z, led)
                    end
                end
            end
        end
    end
    n = 0
    for id in pairs(swings) do
        n = n + 1
        turn[n] = id
    end
    for i = 1, n do
        local id = turn[i]
        local s = swings[id]
        if s ~= nil then
            local body = s.body
            if body:getCurrentSquare() == nil then
                finish(id, s)
            elseif not s.hit then
                if body:getVariableBoolean(s.hitVar) then
                    land(id, s, false)
                elseif now - s.t >= s.hitMs then
                    land(id, s, true)
                end
            elseif not body:getVariableBoolean(s.onVar) or now - s.t >= s.endMs then
                finish(id, s)
            end
        end
    end
end

return Fight
