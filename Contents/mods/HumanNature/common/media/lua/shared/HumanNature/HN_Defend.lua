local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Panic = require "HumanNature/HN_Panic"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Dice = require "HumanNature/HN_Dice"
local Outside = require "HumanNature/HN_Outside"

local Defend = {}
HN.Defend = Defend

Defend.TEMPER = 0.4
Defend.NERVE = 0.4
Defend.ARMS = 15
Defend.ARMS_MOST = 20
Defend.UNARMED = -30
Defend.HEALTH = 0.3
Defend.BODY = 3
Defend.ANGER = 0.2
Defend.ANGER_MOST = 15
Defend.FEAR = -15
Defend.GREY = 10
Defend.ARRIVE = 0.5
Defend.IN_REACH = 0.2
Defend.AGAIN_MS = 1000
Defend.CAUGHT = 10

Defend.STEP = 10
Defend.RUN_R = 14
Defend.KEEP_R = 7
Defend.NEAR = 4
Defend.LEG_MS = 4000
Defend.LOST_MS = 15000
Defend.HID_MS = 4000
Defend.HID_R = 6
Defend.BACK_R = 6
Defend.BACK_MS = 3000
Defend.CLOSE_RUN = 4
Defend.testBackedOff = nil
Defend.BACK_HURT = 0.1
Defend.BACK_STEP = 2.5
Defend.HURT_ASK = 25
Defend.testHurt = nil
Defend.CROWD = 0.45
Defend.HOSTILE = 4 / 30
Defend.KILLS = 0.25
Defend.KILLS_R = 12
Defend.testKills = nil
Defend.HOSTILE_R = 7
Defend.ZOMBIE_R = 8
Defend.WARN_MS = 5000
Defend.COOL_MIN = 24 * 60
Defend.KIND_STOP = 25
Defend.startHook = nil
Defend.heldHook = nil
Defend.giveHook = nil
Defend.testHostile = nil
Defend.KIND = 0.4
Defend.NOT_MINE = 15
Defend.SEEN_HARM = 0.5
Defend.SEEN_MOST = 15
Defend.SEEN_KILL = 20
Defend.LEAVE_BAR = 10
Defend.GUARD_MS = 10000

Defend.testInputs = nil
Defend.AIM_COS = 0.94
Defend.MELEE_R = 2.5
Defend.THREAT_MS = 1000
Defend.THREAT_COOL_MS = 8000
Defend.testAim = nil
Defend.lastThreat = nil
Defend.GUN_WD = 3
Defend.gunArms = nil
Defend.gunHook = nil
Defend.gunEnd = nil
Defend.gunThreat = nil

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function Defend.read(body, rec, st, player)
    local inp = {
        temper = Traits.personality(rec, "temper"), nerve = Traits.personality(rec, "nerve"),
        kindness = Traits.personality(rec, "kindness"),
        armed = false, theirWd = 0, yourWd = 0, theirHp = Health.overall(rec), yourHp = 100,
        theirBody = (Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5) / 2, yourBody = 7.5,
        anger = Grudge.level(rec, Grudge.key(player)), scared = Panic.scared(st),
    }
    local h = Fight.weapon(rec.id, body)
    if h ~= nil then
        inp.armed = true
        pcall(function() inp.theirWd = h.item:getMaxDamage() end)
    end
    pcall(function()
        local w = player:getPrimaryHandItem()
        if w ~= nil and instanceof(w, "HandWeapon") and w:getType() ~= "BareHands" then inp.yourWd = w:getMaxDamage() end
        if w ~= nil and instanceof(w, "HandWeapon") and w:isRanged() then
            local n = w:getCurrentAmmoCount()
            if w:haveChamber() and w:isRoundChambered() then n = n + 1 end
            if n > 0 and inp.yourWd < Defend.GUN_WD then inp.yourWd = Defend.GUN_WD end
        end
    end)
    if Defend.gunArms ~= nil then
        local wd = HN.tryOnce("defend.gunArms", Defend.gunArms, rec)
        if wd ~= nil and wd > inp.theirWd then inp.armed, inp.theirWd = true, wd end
    end
    pcall(function() inp.yourHp = player:getBodyDamage():getOverallBodyHealth() end)
    pcall(function() inp.yourBody = player:getPerkLevel(Perks.Strength) + player:getPerkLevel(Perks.Fitness) / 2 end)
    local t = Defend.testInputs
    if t ~= nil then
        for k, v in pairs(t) do inp[k] = v end
    end
    return inp
end

function Defend.weigh(inp)
    local parts = {}
    local function add(v, fight, away) parts[#parts + 1] = { v = v, fight = fight, away = away } end
    add((inp.temper - 50) * Defend.TEMPER, "a hot temper (" .. HN.round(inp.temper) .. ")", "a mild temper (" .. HN.round(inp.temper) .. ")")
    add((inp.nerve - 50) * Defend.NERVE, "steady nerve (" .. HN.round(inp.nerve) .. ")", "little nerve (" .. HN.round(inp.nerve) .. ")")
    if inp.armed then
        add(clamp((inp.theirWd - inp.yourWd) * Defend.ARMS, -Defend.ARMS_MOST, Defend.ARMS_MOST), "the better weapon", "the worse weapon")
    else
        add(Defend.UNARMED, "", "empty hands")
    end
    add((inp.theirHp - inp.yourHp) * Defend.HEALTH, "in better shape than you (" .. HN.round(inp.theirHp) .. " against " .. HN.round(inp.yourHp) .. ")",
        "hurt worse than you (" .. HN.round(inp.theirHp) .. " against " .. HN.round(inp.yourHp) .. ")")
    add((inp.theirBody - inp.yourBody) * Defend.BODY, "the stronger of you two", "the weaker of you two")
    add(clamp(inp.anger * Defend.ANGER, 0, Defend.ANGER_MOST), "angry at you", "")
    if inp.scared then add(Defend.FEAR, "", "already frightened") end
    if (inp.caught or 0) > 0 then add(inp.caught * Defend.CAUGHT, "they cannot get clear of you", "") end
    local score = 0
    for i = 1, #parts do score = score + parts[i].v end
    return score, parts
end

function Defend.reason(parts, fight)
    local a, b = nil, nil
    for i = 1, #parts do
        local p = parts[i]
        local v = fight and p.v or -p.v
        local words = fight and p.fight or p.away
        if v > 0 and words ~= "" then
            if a == nil or v > a.v then
                b = a
                a = { v = v, w = words }
            elseif b == nil or v > b.v then
                b = { v = v, w = words }
            end
        end
    end
    if a == nil then return "it could have gone either way" end
    if b == nil then return a.w end
    return a.w .. ", " .. b.w
end

function Defend.hostile(rec)
    local ag = rec.mk ~= nil and rec.mk.ag or nil
    if ag ~= nil then return ag ~= "never" end
    local t, k = Traits.personality(rec, "temper"), Traits.personality(rec, "kindness")
    local share = Defend.HOSTILE * clamp(1 + (t - k) / 50, 0, 3)
    return Dice.for01(rec, "hostile", 0) < share
end
function Defend.kills(rec)
    if Defend.testKills ~= nil then return Defend.testKills == true end
    if Defend.testHostile ~= nil then return false end
    if rec.mk ~= nil and rec.mk.ag ~= nil then return rec.mk.ag == "sight" and Defend.KILLS > 0 end
    return Defend.hostile(rec) and Dice.for01(rec, "kills", 0) < Defend.KILLS
end
local function isHostile(rec, st)
    if Defend.testHostile ~= nil then return Defend.testHostile == true end
    if st.hos == nil then st.hos = Defend.hostile(rec) end
    return st.hos
end
Defend.isHostile = isHostile

function Defend.choose(body, rec, st, player, now, inp)
    local score, parts = Defend.weigh(inp or Defend.read(body, rec, st, player))
    local fight = Grey.over(rec, st, "defend.fight", score, Defend.GREY, now)
    local why = Defend.reason(parts, fight)
    if Grey.close(score, Defend.GREY) then why = why .. "; a close call" end
    return fight and "fight" or "away", why, score
end

Defend.AWAY_W = 1
Defend.HID_W = 0.8
Defend.SHUT_W = 0.5
local TURNS = { 0, 0.7, -0.7, 1.4, -1.4 }
function Defend.startAway(body, rec, st, px, py, now, pace)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = x - px, y - py
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    dx, dy = dx / d, dy / d
    local best, bestScore, bestHid = nil, nil, false
    for i = 1, #TURNS do
        local c, s = math.cos(TURNS[i]), math.sin(TURNS[i])
        local tx, ty = x + (dx * c - dy * s) * Defend.STEP, y + (dx * s + dy * c) * Defend.STEP
        local sq = Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 2) or Body.findFreeSquare(math.floor(tx), math.floor(ty), z, 0, 4)
        if sq ~= nil then
            local score, hid = c * Defend.AWAY_W, false
            local ok, seen = pcall(Outside.line, z, math.floor(px), math.floor(py), sq:getX(), sq:getY())
            if ok and seen == 2 then
                hid = true
                score = score + Defend.HID_W
            end
            local ok2, way = pcall(Outside.line, z, math.floor(x), math.floor(y), sq:getX(), sq:getY())
            if ok2 and way == 2 then score = score - Defend.SHUT_W end
            if bestScore == nil or score > bestScore then best, bestScore, bestHid = sq, score, hid end
        end
    end
    if best == nil then return false end
    Walk.go(body, rec, st, best:getX(), best:getY(), z, nil, nil, "away from you")
    HN.tryOnce("defend.pace", Body.setPace, body, pace or 1)
    if st.away ~= nil then
        st.away.legAt = now
        st.away.hid = bestHid
    end
    return true
end

local function stopAway(body, rec, st, who, why)
    st.away = nil
    HN.tryOnce("defend.pace", Body.setPace, body, 0)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g ~= nil then g.shy = true end
    HN.log(Store.fullName(rec) .. " " .. why)
end

function Defend.struck(body, rec, st, player, now)
    local who = Grudge.key(player)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if st.foe ~= nil and st.foe.who == who then return "fight", g ~= nil and g.why or nil end
    local a, inp = st.away, nil
    if a ~= nil and a.who == who and not a.keep then
        a.hits = (a.hits or 0) + 1
        a.pace = 2
        local turn = false
        if not a.broke then
            inp = Defend.read(body, rec, st, player)
            inp.caught = a.hits
            turn = Defend.choose(body, rec, st, player, now, inp) == "fight"
        end
        if not turn then
            a.legAt = now
            if st.down == nil then Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 2) end
            HN.dlog(Store.fullName(rec) .. " is hit again as they get away, and runs flat out")
            return "away", g ~= nil and g.why or nil
        end
    end
    local did, why, score = Defend.choose(body, rec, st, player, now, inp)
    if g ~= nil then g.did, g.why = did, why end
    st.warn = nil
    if HN.Word ~= nil then HN.Word.mark(rec, who, "struck") end
    if did == "fight" then
        st.away = nil
        st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil }
        if st.down == nil then HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end) end
        HN.log(Store.fullName(rec) .. " turns on you: " .. why .. " (" .. HN.round(score) .. ")")
    elseif Defend.giveHook ~= nil and HN.tryOnce("defend.give", Defend.giveHook, body, rec, st, who, now) == true then
        did = "gives up"
        if g ~= nil then g.did = did end
    else
        st.foe = nil
        st.away = { who = who, at = now, legAt = now }
        if st.down == nil then Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1) end
        HN.log(Store.fullName(rec) .. " gets away from you: " .. why .. " (" .. HN.round(score) .. ")")
    end
    return did, why
end

function Defend.witness(body, rec, st, player, now, harm, killed)
    if st.away ~= nil or st.foe ~= nil or st.fleeing or st.down ~= nil or st.asleep then return nil end
    local who = Grudge.key(player)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if st.warn ~= nil and st.warn.guard then
        st.warn = nil
        st.foe = { who = who, at = now, armed = true, guard = true }
        if g ~= nil then g.did, g.why = "came at you", "you struck again after they stepped in" end
        HN.log(Store.fullName(rec) .. " comes at you: you struck again after they stepped in")
        return "came at you"
    end
    if st.warn ~= nil then return nil end
    local inp = Defend.read(body, rec, st, player)
    local score, parts = Defend.weigh(inp)
    parts[#parts + 1] = { v = (inp.kindness - 50) * Defend.KIND, fight = "a kind heart (" .. HN.round(inp.kindness) .. ")", away = "" }
    local step = score + (inp.kindness - 50) * Defend.KIND - Defend.NOT_MINE
    if inp.armed and Grey.over(rec, st, "defend.stepIn", step, Defend.GREY, now) then
        local why = Defend.reason(parts, true)
        if g ~= nil then g.did, g.why = "stepped in", why end
        st.warn = { who = who, at = now, guard = true }
        if body ~= nil then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
            local text = Store.fullName(rec) .. " steps in. Leave them alone."
            if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
        end
        HN.log(Store.fullName(rec) .. " steps in: " .. why .. " (" .. HN.round(step) .. ")")
        return "stepped in"
    end
    local seen = (harm or 0) * Defend.SEEN_HARM
    if seen > Defend.SEEN_MOST then seen = Defend.SEEN_MOST end
    local leave = (50 - inp.nerve) * Defend.NERVE + seen + (killed and Defend.SEEN_KILL or 0) + (inp.scared and -Defend.FEAR or 0) - Defend.LEAVE_BAR
    if Grey.over(rec, st, "defend.leave", leave, Defend.GREY, now) then
        local why = killed and "they saw a killing" or (inp.nerve < 50 and ("little nerve (" .. HN.round(inp.nerve) .. ")") or "what they saw")
        if g ~= nil then g.did, g.why = "left", why end
        st.away = { who = who, at = now, legAt = now }
        if body ~= nil then Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1) end
        HN.log(Store.fullName(rec) .. " leaves at once: " .. why .. " (" .. HN.round(leave) .. ")")
        return "left"
    end
    if g ~= nil then
        g.shy = true
        if g.did == nil then g.did, g.why = "clear", "not their fight" end
    end
    HN.log(Store.fullName(rec) .. " will keep clear of you")
    return "clear"
end

local function guarding(body, rec, st, player, who, px, py, now)
    local w = st.warn
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(body:getX(), body:getY(), px, py) end
    local gone = not st.seesPlayer or d2 == nil or d2 > Defend.HOSTILE_R * Defend.HOSTILE_R
    if gone or now - w.at >= Defend.GUARD_MS then
        st.warn = nil
        local g = rec.gr ~= nil and rec.gr[who] or nil
        if g ~= nil then g.shy = true end
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
        HN.log(Store.fullName(rec) .. " stands easy: " .. (gone and "you left" or "you struck nobody else"))
        return true
    end
    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    return true
end

local function yourSpot(st, player)
    if st.seesPlayer then return player:getX(), player:getY() end
    return st.seenX, st.seenY
end

Defend.PAST = 6
function Defend.pastThem(body, player)
    local n, zx, zy, zz = Flee.zombies()
    local px, py, z = player:getX(), player:getY(), math.floor(player:getZ())
    local far = math.sqrt(HN.dist2(body:getX(), body:getY(), px, py)) + Defend.PAST
    for i = 1, n or 0 do
        if zz[i] == z and HN.dist2(px, py, zx[i], zy[i]) <= far * far and player:getDotWithForwardDirection(zx[i], zy[i]) >= Defend.AIM_COS then return true end
    end
    return false
end

function Defend.aimedAt(body, st, player)
    if not st.seesPlayer then return nil end
    if Defend.testAim ~= nil then return Defend.testAim end
    if not player:isAiming() then return nil end
    local w = player:getPrimaryHandItem()
    if w == nil or not instanceof(w, "HandWeapon") or w:getType() == "BareHands" then return nil end
    local bx, by = body:getX(), body:getY()
    if player:getDotWithForwardDirection(bx, by) < Defend.AIM_COS then return nil end
    local d2 = HN.dist2(bx, by, player:getX(), player:getY())
    if w:isRanged() then
        local r = w:getMaxRange()
        if d2 <= r * r then return "gun" end
        return nil
    end
    if d2 <= Defend.MELEE_R * Defend.MELEE_R then return "melee" end
    return nil
end

function Defend.threatened(body, rec, st, player, now)
    local kind = Defend.aimedAt(body, st, player)
    local t = st.threat
    if kind == nil then
        if t ~= nil then
            t.offAt = t.offAt or now
            if now - t.offAt >= Defend.THREAT_MS then
                st.threat = nil
                st.threatEnd = now
            end
        end
        return false
    end
    if t == nil then
        if st.threatEnd ~= nil and now - st.threatEnd < Defend.THREAT_COOL_MS then return false end
        st.threat = { at = now, kind = kind }
        return false
    end
    t.offAt, t.kind = nil, kind
    if t.done or now - t.at < Defend.THREAT_MS then return false end
    t.done = true
    if Defend.testAim == nil and Defend.pastThem(body, player) then
        HN.dlog(Store.fullName(rec) .. " sees that you are aiming at a zombie, not at them")
        return false
    end
    if st.foe ~= nil or st.away ~= nil or st.warn ~= nil then return false end
    local who = Grudge.key(player)
    local name = Store.fullName(rec)
    local inp = Defend.read(body, rec, st, player)
    if kind == "gun" and Defend.testInputs == nil and inp.yourWd < Defend.GUN_WD then inp.yourWd = Defend.GUN_WD end
    local did, why, score = Defend.choose(body, rec, st, player, now, inp)
    local what = kind == "gun" and "a gun pointed at them" or "a weapon raised at them"
    if did == "fight" then
        st.warn = { who = who, at = now, threat = true, melee = kind ~= "gun" }
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
        local text = name .. ": lower it."
        if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
        HN.log(name .. " warns you to lower it: " .. what .. ", and " .. why .. " (" .. HN.round(score) .. ")")
    else
        st.away = { who = who, at = now, legAt = now, gun = kind == "gun" }
        Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1)
        HN.log(name .. " backs away from you: " .. what .. ", and " .. why .. " (" .. HN.round(score) .. ")")
    end
    Defend.lastThreat = { id = rec.id, kind = kind, did = did == "fight" and "warned" or "away", why = why }
    return true
end

function Defend.update(body, rec, st, now)
    local busy = st.away ~= nil or st.foe ~= nil or st.warn ~= nil or rec.gr ~= nil or (st.seesPlayer and isHostile(rec, st))
    if not busy and not st.seesPlayer and st.threat == nil then return end
    if st.fleeing or st.down ~= nil or st.asleep then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    if Defend.threatened(body, rec, st, player, now) then return end
    if not busy and st.warn == nil and st.away == nil then return end
    local who = Grudge.key(player)
    local px, py = yourSpot(st, player)
    local a = st.away
    if a ~= nil and a.gun and now - a.at >= Defend.WARN_MS then
        a.gun = nil
        if Defend.heldHook ~= nil and Defend.aimedAt(body, st, player) == "gun" then HN.tryOnce("defend.held", Defend.heldHook, rec, who) end
    end
    if a ~= nil then
        if px == nil then
            stopAway(body, rec, st, who, "has got away from you")
            return
        end
        local d2 = HN.dist2(body:getX(), body:getY(), px, py)
        local unseen = now - (st.seenAt or 0)
        if not st.seesPlayer and unseen > Defend.HID_MS and d2 >= Defend.HID_R * Defend.HID_R then
            a.how = (st.shutDoor ~= nil and (st.shutAt or 0) >= a.at) and "behind a shut door" or "out of your sight"
            st.awayHow = a.how
            stopAway(body, rec, st, who, "has got " .. a.how .. ", " .. HN.round(math.sqrt(d2)) .. " tiles off")
        elseif d2 >= Defend.RUN_R * Defend.RUN_R or (not st.seesPlayer and unseen > Defend.LOST_MS) then
            st.awayHow = "by distance"
            stopAway(body, rec, st, who, "has got away from you")
        elseif rec.goalX == nil or now - (a.legAt or 0) > Defend.LEG_MS then
            if not Defend.startAway(body, rec, st, px, py, now, a.pace or 1) then a.legAt = now end
        end
        return
    end
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if st.foe ~= nil then return end
    if st.warn ~= nil or (st.seesPlayer and isHostile(rec, st)) then
        if Defend.hostility(body, rec, st, player, who, px, py, now) then return end
    end
    if g ~= nil and g.shy and st.seesPlayer and px ~= nil then
        local d2 = HN.dist2(body:getX(), body:getY(), px, py)
        if d2 < Defend.KEEP_R * Defend.KEEP_R then
            if not Grudge.holds(rec, who) then
                g.shy = nil
                return
            end
            st.away = { who = who, at = now, legAt = now, keep = true }
            local pace = 0
            if d2 < Defend.NEAR * Defend.NEAR then pace = 1 end
            if Defend.startAway(body, rec, st, px, py, now, pace) then
                HN.log(Store.fullName(rec) .. " keeps clear of you")
            else
                st.away = nil
            end
        end
    end
end

local function standDown(body, rec, st, why)
    if Defend.gunEnd ~= nil then HN.tryOnce("defend.gunEnd", Defend.gunEnd, body, rec, st) end
    if st.foe ~= nil and st.foe.hostile then rec.hosAt = Grudge.now() end
    if st.foe ~= nil and st.foe.backing then HN.tryOnce("defend.backEnd", Body.setBack, body, nil) end
    st.foe = nil
    HN.tryOnce("defend.pace", Body.setPace, body, 0)
    if rec.goalX ~= nil and st.swinging ~= true then
        HN.tryOnce("defend.halt", function()
            rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
            body:getPathFindBehavior2():cancel()
            body:setVariable("bPathfind", false)
            body:setMoving(false)
        end)
    end
    HN.log(Store.fullName(rec) .. " stands down: " .. why)
end

function Defend.yield(body, rec, st, why)
    local hostile = st.warn ~= nil and not st.warn.guard and not st.warn.threat
    if st.foe ~= nil then standDown(body, rec, st, why) end
    if st.warn ~= nil then
        st.warn = nil
        if hostile then rec.hosAt = Grudge.now() end
        if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
        HN.log(Store.fullName(rec) .. " stands easy: " .. why)
    end
end

function Defend.fightStep(body, rec, st, now)
    if st.foe == nil then return end
    if st.fleeing or st.down ~= nil or st.asleep then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local who = Grudge.key(player)
    local px, py = yourSpot(st, player)
    Defend.fight(body, rec, st, player, who, rec.gr ~= nil and rec.gr[who] or nil, px, py, now)
end

local function breakOff(body, rec, st, who, g, px, py, now, why)
    if Defend.giveHook ~= nil and HN.tryOnce("defend.give", Defend.giveHook, body, rec, st, who, now) == true then return end
    if Defend.gunEnd ~= nil then HN.tryOnce("defend.gunEnd", Defend.gunEnd, body, rec, st) end
    local f = st.foe
    if f ~= nil and f.hostile then rec.hosAt = Grudge.now() end
    if f ~= nil and f.backing then HN.tryOnce("defend.backEnd", Body.setBack, body, nil) end
    st.foe = nil
    st.away = { who = who, at = now, legAt = now, broke = true }
    if g ~= nil then g.did, g.why = "away", why end
    if px ~= nil then Defend.startAway(body, rec, st, px, py, now, 1) end
    HN.log(Store.fullName(rec) .. " breaks off and gets away from you: " .. why)
end

Defend.breakOff = breakOff
Defend.tactic = nil

function Defend.fight(body, rec, st, player, who, g, px, py, now)
    local f = st.foe
    if not f.hostile and (g == nil or not Grudge.holds(rec, who)) then
        standDown(body, rec, st, "they hold nothing against you any more")
        return
    end
    local down, dead = false, false
    pcall(function() dead = player:isDead() end)
    pcall(function() down = dead or player:isOnFloor() or player:isKnockedDown() end)
    if down then
        if dead or not f.hostile or Traits.personality(rec, "kindness") >= Defend.KIND_STOP then
            standDown(body, rec, st, "you are down")
            return
        end
        if not f.cruelSaid then
            f.cruelSaid = true
            HN.log(Store.fullName(rec) .. " does not stop though you are down (kindness " .. HN.round(Traits.personality(rec, "kindness")) .. ")")
        end
    end
    local x, y = body:getX(), body:getY()
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(x, y, px, py) end
    local far, long = Defend.testBackedOff == true or d2 == nil or not st.seesPlayer or d2 > Defend.BACK_R * Defend.BACK_R, Defend.BACK_MS
    if f.hostile then far, long = Defend.testBackedOff == true or not st.seesPlayer, Defend.LOST_MS end
    if far and Defend.testBackedOff ~= true and HN.Skirmish ~= nil and HN.Skirmish.stillOn(st, f, now) then far = false end
    if far then
        if f.farAt == nil then f.farAt = now end
        if now - f.farAt >= long then
            standDown(body, rec, st, f.hostile and "they have lost you" or "you backed off")
            return
        end
    else
        f.farAt = nil
    end
    if st.swinging then return end
    if f.backing then
        if rec.goalX ~= nil and now - f.backAt < 3000 then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            return
        end
        f.backing = nil
        HN.tryOnce("defend.backEnd", Body.setBack, body, nil)
    end
    local h = Fight.weapon(rec.id, body)
    if h == nil and f.armed ~= false then
        f.armed = false
        local did, why = Defend.choose(body, rec, st, player, now)
        if did ~= "fight" then breakOff(body, rec, st, who, g, px, py, now, why) end
        return
    end
    local hp = Health.overall(rec)
    if f.hpAsk == nil then f.hpAsk = hp end
    if Defend.testHurt == true or f.hpAsk - hp >= Defend.HURT_ASK then
        f.hpAsk = hp
        local did, why = Defend.choose(body, rec, st, player, now)
        if did ~= "fight" then
            breakOff(body, rec, st, who, g, px, py, now, why)
            return
        end
    end
    if d2 == nil or math.floor(player:getZ()) ~= math.floor(body:getZ()) then return end
    if Defend.tactic ~= nil and HN.tryOnce("skirmish.look", Defend.tactic, body, rec, st, player, f, who, math.sqrt(d2), st.seesPlayer == true, now) == true then return end
    if st.foe ~= f then return end
    if Defend.gunHook ~= nil then
        if HN.tryOnce("defend.gun", Defend.gunHook, body, rec, st, player, f, d2, now) == true then return end
        h = Fight.weapon(rec.id, body)
    end
    local gunUp = h ~= nil and h.gun == true
    local shove = h == nil or gunUp or d2 < Defend.CROWD * Defend.CROWD
    local reach = Fight.REACH
    if h ~= nil and not gunUp then reach = math.max(Fight.REACH, Fight.reach(rec, h)) end
    reach = reach + Defend.IN_REACH
    if d2 <= reach * reach then
        if rec.goalX ~= nil then
            HN.tryOnce("defend.halt", function()
                rec.goalX, rec.goalY, rec.goalZ, rec.viaX, rec.viaY, rec.viaZ = nil, nil, nil, nil, nil, nil
                body:getPathFindBehavior2():cancel()
                body:setVariable("bPathfind", false)
                body:setMoving(false)
            end)
            HN.tryOnce("defend.pace", Body.setPace, body, 0)
        end
        if h ~= nil and not gunUp and st.fightRestAt ~= nil and f.backTried ~= st.fightRestAt and st.seesPlayer then
            f.backTried = st.fightRestAt
            f.backAsk = (f.backAsk or 0) + 1
            local want = Fight.roomWanted(rec, st, 0) + Defend.BACK_HURT * (100 - hp) / 10
            local over = want - Grey.once(rec, st, "defend.back", Fight.BACK_GREY, f.backAsk)
            if over > 0 then
                local step = Defend.BACK_STEP
                if over < Fight.BACK_SHORT then step = Fight.BACK_SHORT_STEP end
                local dx, dy = x - px, y - py
                local d = math.sqrt(d2)
                if d < 0.01 then dx, dy, d = 1, 0, 1 end
                local tx, ty = math.floor(x + dx / d * step), math.floor(y + dy / d * step)
                local sq = getCell():getGridSquare(tx, ty, math.floor(body:getZ()))
                if sq == nil or not sq:isFree(false) then sq = Body.findFreeSquare(tx, ty, math.floor(body:getZ()), 0, 1) end
                if sq ~= nil and HN.dist2(sq:getX() + 0.5, sq:getY() + 0.5, px, py) > d2 then
                    f.backing, f.backAt = true, now
                    f.backs = (f.backs or 0) + 1
                    HN.tryOnce("defend.backPose", Body.setBack, body, Fight.stance(h))
                    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
                    Walk.go(body, rec, st, sq:getX(), sq:getY(), math.floor(body:getZ()), nil, nil, "backstep from you")
                    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
                    HN.dlog(Store.fullName(rec) .. " gives ground to you, weapon up")
                    return
                end
            end
        end
        if st.fightRestAt ~= nil and now < st.fightRestAt then
            HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
            return
        end
        if st.seesPlayer then
            if shove then HN.tryOnce("defend.shove", Fight.shoveAt, body, rec, st, player)
            else HN.tryOnce("defend.strike", Fight.strike, body, rec, st, player) end
        end
        return
    end
    if not far and ((rec.goalX == nil and now - (f.goAt or 0) >= Defend.AGAIN_MS) or f.gx == nil or HN.dist2(px, py, f.gx, f.gy) > 1) then
        f.gx, f.gy, f.goAt = px, py, now
        Walk.go(body, rec, st, math.floor(px), math.floor(py), math.floor(body:getZ()), nil, nil, "at you")
        st.arriveD2 = Defend.ARRIVE * Defend.ARRIVE
        local pace = 0
        if d2 > Defend.CLOSE_RUN * Defend.CLOSE_RUN then pace = 1 end
        HN.tryOnce("defend.pace", Body.setPace, body, pace)
    end
end

Defend.HOME_HELD = 10
function Defend.inHome(rec, player)
    if rec.home == nil then return false end
    local _, b = HN.Places.buildingOf(player:getCurrentSquare())
    return b == rec.home.b
end

function Defend.hostility(body, rec, st, player, who, px, py, now)
    local w = st.warn
    if w ~= nil and st.talk ~= nil then w.at = now return true end
    if w ~= nil and w.guard then return guarding(body, rec, st, player, who, px, py, now) end
    local d2 = nil
    if px ~= nil then d2 = HN.dist2(body:getX(), body:getY(), px, py) end
    if w ~= nil and w.threat then
        local on = Defend.aimedAt(body, st, player) ~= nil
        if on then w.offAt = nil else w.offAt = w.offAt or now end
        local gone = not st.seesPlayer
        if gone or (w.offAt ~= nil and now - w.offAt >= Defend.THREAT_MS) then
            st.warn = nil
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            HN.log(Store.fullName(rec) .. " stands easy: " .. (gone and "you are out of their sight" or "you lowered it"))
            return true
        end
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if on and now - w.at >= Defend.WARN_MS and w.melee then
            st.warn = nil
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            st.away = { who = who, at = now, legAt = now }
            Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 0)
            HN.log(Store.fullName(rec) .. " has had enough of your raised weapon, and gives you room")
            return true
        end
        if on and now - w.at >= Defend.WARN_MS then
            st.warn = nil
            if Defend.heldHook ~= nil then HN.tryOnce("defend.held", Defend.heldHook, rec, who) end
            st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil, threat = true }
            HN.log(Store.fullName(rec) .. " comes at you: you kept it on them when warned")
        end
        return true
    end
    if w ~= nil then
        if not st.seesPlayer or d2 == nil or d2 > Defend.HOSTILE_R * Defend.HOSTILE_R or (w.home and not Defend.inHome(rec, player)) then
            st.warn = nil
            if not w.home then rec.hosAt = Grudge.now() end
            if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
            HN.log(Store.fullName(rec) .. " lets you go: you left when warned")
            return true
        end
        HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
        if now - w.at >= Defend.WARN_MS and w.home then
            st.warn = nil
            Grudge.add(rec, who, Defend.HOME_HELD, nil, { k = "struck", what = "not leaving their home" })
            local did, why = Defend.choose(body, rec, st, player, now)
            if did == "fight" then
                st.foe = { who = who, at = now, armed = Fight.weapon(rec.id, body) ~= nil }
                HN.log(Store.fullName(rec) .. " comes at you: you would not leave their home; " .. why)
            else
                if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, false) end
                st.away = { who = who, at = now, legAt = now }
                Defend.startAway(body, rec, st, player:getX(), player:getY(), now, 1)
                HN.log(Store.fullName(rec) .. " leaves their home to you: " .. why)
            end
            return true
        end
        if now - w.at >= Defend.WARN_MS then
            st.warn = nil
            st.foe = { who = who, at = now, hostile = true, armed = true }
            if Defend.startHook ~= nil then HN.tryOnce("defend.start", Defend.startHook, rec.id) end
            HN.log(Store.fullName(rec) .. " comes at you: you did not leave when warned")
        end
        return true
    end
    local start = Defend.HOSTILE_R
    if d2 ~= nil and d2 > start * start and d2 <= Defend.KILLS_R * Defend.KILLS_R and Defend.kills(rec) then start = Defend.KILLS_R end
    if d2 == nil or d2 > start * start then return false end
    if rec.hosAt ~= nil and Grudge.now() - rec.hosAt < Defend.COOL_MIN then return false end
    if Fight.weapon(rec.id, body) == nil or st.swinging or rec.goalX ~= nil then return false end
    if Flee.trustPlayer[rec.id] or HN.Bond.friend(rec, who) or HN.Party ~= nil and HN.Party.kin(rec, who) then return false end
    local dead = false
    pcall(function() dead = player:isDead() or player:isOnFloor() end)
    if dead then return false end
    if Flee.countNear(body:getX(), body:getY(), math.floor(body:getZ()), Defend.ZOMBIE_R) > 0 then return false end
    local score, parts = Defend.weigh(Defend.read(body, rec, st, player))
    if not Grey.over(rec, st, "defend.hostile", score, Defend.GREY, now) then return false end
    if Defend.kills(rec) then
        st.foe = { who = who, at = now, hostile = true, armed = true }
        if Defend.startHook ~= nil then HN.tryOnce("defend.start", Defend.startHook, rec.id) end
        HN.log(Store.fullName(rec) .. " comes at you without a word: they kill on sight, and " .. Defend.reason(parts, true) .. " (" .. HN.round(score) .. ")")
        return true
    end
    st.warn = { who = who, at = now }
    HN.tryOnce("defend.face", function() body:faceLocationF(player:getX(), player:getY()) end)
    if Defend.gunThreat ~= nil then HN.tryOnce("defend.gunThreat", Defend.gunThreat, body, rec, st, true) end
    local text = Store.fullName(rec) .. " squares up to you. Back off."
    if HaloTextHelper ~= nil then HN.tryOnce("defend.warnText", function() HaloTextHelper.addText(player, text) end) end
    HN.log(Store.fullName(rec) .. " warns you off: hostile by nature, and " .. Defend.reason(parts, true) .. " (" .. HN.round(score) .. ")")
    return true
end

function Defend.describe(rec, st, who)
    local g = rec.gr ~= nil and rec.gr[who] or nil
    if g == nil or g.did == nil then return nil end
    local now = ""
    if st ~= nil and st.away ~= nil then now = "; getting away from you now" elseif st ~= nil and st.foe ~= nil then now = "; turned on you now"
    elseif st ~= nil and st.warn ~= nil and st.warn.guard then now = "; standing guard now"
    elseif g.shy then now = "; keeps clear of you" end
    if g.did == "stepped in" then return "When they saw you strike someone they stepped in: " .. tostring(g.why) .. now end
    if g.did == "came at you" then return "They stepped in, and came at you: " .. tostring(g.why) .. now end
    if g.did == "left" then return "When they saw you strike someone they left at once: " .. tostring(g.why) .. now end
    if g.did == "clear" then return "They saw you strike someone" .. now end
    if g.did == "fight" then return "When you struck them they turned on you: " .. tostring(g.why) .. now end
    return "When you struck them they got away from you: " .. tostring(g.why) .. now
end

function Defend.describeNature(rec, st)
    if st == nil or not isHostile(rec, st) then return nil end
    local t = Defend.kills(rec) and "Kills on sight (about 1 in 30 do): armed and thinking they would win, they come at you without a word" or "Hostile by nature (about 1 in 10 are): armed and seeing you near, they warn you off, then come at you"
    if st.warn ~= nil then t = t .. "; warning you now" elseif st.foe ~= nil and st.foe.hostile then t = t .. "; coming at you now" end
    return t
end

function Defend.reset(st) if HN.Skirmish ~= nil then HN.Skirmish.clear(st) end st.away, st.foe, st.warn, st.hos, st.threat, st.threatEnd = nil, nil, nil, nil, nil, nil end

return Defend
