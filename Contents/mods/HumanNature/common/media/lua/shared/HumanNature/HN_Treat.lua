local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Panic = require "HumanNature/HN_Panic"
local Traits = require "HumanNature/HN_Traits"

local Treat = {}
HN.Treat = Treat

Treat.VAR = "HNBandage"
Treat.PLAYED_VAR = "HNBandagePlayed"
Treat.TICKS = 120
Treat.TICKS_SKILL = 4
Treat.TICKS_PER_S = 48
Treat.LOOK_MS = 2000
Treat.XP = 5
Treat.SOUND = "FirstAidApplyBandage"
Treat.BLOOD_PANIC = 50
Treat.SKILL = "Doctor"
Treat.MOVE = { "LeftArm", "RightArm", "LeftArm", "RightArm", "LeftArm", "RightArm", "UpperBody", "LowerBody",
    "Head", "Head", "LowerBody", "LeftLeg", "RightLeg", "LeftLeg", "RightLeg", "LeftLeg", "RightLeg" }

Treat.roll = function() return ZombRand(10000) / 10000 end
Treat.last = nil

Treat.TIMES = { bandage = { 120, 4 }, unbandage = { 120, 4 }, disinfect = { 120, 4 }, stitch = { 200, 4 }, suture = { 150, 4 }, unstitch = { 200, 4 },
    bullet = { 250, 6 }, glass = { 150, 4 }, glasshand = { 300, 4 }, splint = { 140, 4 } }
Treat.GAIN = { bullet = 20, glass = 15, splint = 15, stitch = 15 }
Treat.SOUNDS = { bandage = "FirstAidApplyBandage", unbandage = "FirstAidApplyBandage", disinfect = "FirstAidApplyAlcohol", stitch = "FirstAidApplyStitch",
    unstitch = "FirstAidApplyStitch", bullet = "FirstAidRemoveFromWound", glass = "FirstAidRemoveFromWound", splint = "FirstAidApplySplint" }
Treat.FAINT = 40
Treat.SPIRITS = 0.15
Treat.NO_SPLINT = { [7] = true, [8] = true, [9] = true }
Treat.STICKS = { Plank = true, TreeBranch = true, TreeBranch2 = true, WoodenStick = true, WoodenStick2 = true }

local function isDirty(e) return string.find(e.t, "Dirty", 1, true) ~= nil end

function Treat.time(rec, kind)
    local t = Treat.TIMES[kind or "bandage"]
    local ticks = t[1] - t[2] * (rec.doc or Skills.level(rec, Treat.SKILL) or 0)
    if ticks < 1 then ticks = 1 end
    return ticks / Treat.TICKS_PER_S * 1000
end

function Treat.life(rec, e, r)
    if isDirty(e) then return 0 end
    local doc = (rec.doc or Skills.level(rec, Treat.SKILL) or 0) + 1
    return doc * 0.5 + doc * 0.5 * (r or Treat.roll)() + (e.bp or 0)
end

function Treat.hands(rec, st)
    return {
        doc = Skills.level(rec, Treat.SKILL) or 0,
        best = function(score) return Carry.best(rec, score) end,
        has = function(e) return Treat.has(rec, e) end,
        drop = function(e) return Carry.drop(rec, e) end,
        put = function(e) return Carry.put(rec, e) end,
        touch = function() Carry.touch(rec) end,
        useOne = function(e) return Treat.useOne(rec, e) end,
        sick = function()
            if st ~= nil and Traits.has(rec, "base:hemophobic") then Panic.set(rec, st, math.min(100, (st.panic or 0) + Treat.BLOOD_PANIC)) end
        end,
        gain = function(xp, why) Skills.gain(rec, Treat.SKILL, xp, why) end,
    }
end
local function handsOf(x) return x.best ~= nil and x or Treat.hands(x) end

function Treat.pick(rec, bleeding)
    return handsOf(rec).best(function(e)
        if e.bp == nil then return nil end
        if isDirty(e) then
            if not bleeding then return nil end
            return e.bp
        end
        return 100 + e.bp
    end)
end

function Treat.read(item, e)
    if instanceof(item, "Food") or instanceof(item, "Clothing") then return end
    local t = item:getType()
    if t == "Needle" or item:hasTag(ItemTag.SEWING_NEEDLE) then e.mn = true end
    if t == "Thread" or item:hasTag(ItemTag.THREAD) then e.mt = true end
    if t == "SutureNeedle" then e.ms = true end
    local pull = t == "Tweezers" or t == "SutureNeedleHolder"
    if pull or item:hasTag(ItemTag.REMOVE_BULLET) then e.mb = true end
    if pull or item:hasTag(ItemTag.REMOVE_GLASS) then e.mg = true end
    if t == "Splint" then e.mp = true elseif Treat.STICKS[t] then e.mk = true end
    local fc = item:getFluidContainer()
    if fc ~= nil then
        if not fc:isEmpty() then
            local a = fc:getProperties():getAlcohol() / fc:getAmount()
            if a + 0.001 >= 0.4 then e.ma = 4 * a end
        end
    elseif item:IsDrainable() and item:getAlcoholPower() == 4 then
        e.ma = 4
        if t == "AlcoholWipes" then e.mw = true end
    end
end
Carry.medHook = Treat.read
function Treat.isTool(e) return e.mn or e.mt or e.ms or e.mb or e.mg or e.ma ~= nil or e.mp or false end

local function enough(e) return e.ma ~= nil and (e.fl == nil or e.fl > Treat.SPIRITS) end

function Treat.kit(rec)
    local k = {}
    handsOf(rec).best(function(x)
        if x.ms then k.suture = x end
        if x.mn then k.needle = x end
        if x.mt then k.thread = x end
        if x.mb then k.pull = x end
        if x.mg then k.pick = x end
        if x.mp then k.splint = x elseif x.mk then k.stick = x end
        if x.t == "Base.RippedSheets" then k.sheets = x end
        if enough(x) and (k.alcohol == nil or x.ma > k.alcohol.ma or (x.ma == k.alcohol.ma and x.fl == nil)) then k.alcohol = x end
        return nil
    end)
    return k
end

function Treat.forPart(rec, i, k, weak, by)
    by = by or rec
    local p = rec.hp[i]
    local bare = p.ba == nil
    local open = Health.open(p)
    local function bandage()
        if open == nil or not (bare or p.ba.l <= 0) then return nil end
        local e = Treat.pick(by, p.bl ~= nil)
        if e ~= nil and not bare and isDirty(e) then e = nil end
        if e == nil then return nil, "they have nothing to bandage with" end
        return { kind = "bandage", e = e }
    end
    if weak and p.bl ~= nil then
        if not bare and p.ba.l > 0 then return nil end
        local b = bandage()
        if b ~= nil then return b end
    end
    local a = nil
    if p.bt ~= nil and k.pull ~= nil then a = { kind = "bullet", tool = k.pull }
    elseif p.gl ~= nil then a = { kind = "glass", tool = k.pick }
    elseif p.fr ~= nil and p.sp == nil and not Treat.NO_SPLINT[i] and (k.splint ~= nil or (k.stick ~= nil and k.sheets ~= nil)) then
        return { kind = "splint", e = k.splint or k.stick, e2 = k.splint == nil and k.sheets or nil }
    elseif k.alcohol ~= nil and p.al == nil and (p.wi ~= nil or (bare and (p.dw ~= nil or p.bi ~= nil or p.cu ~= nil))) then a = { kind = "disinfect", e = k.alcohol }
    elseif p.dw ~= nil and p.bt == nil and (k.suture ~= nil or (k.needle ~= nil and k.thread ~= nil)) then a = { kind = "stitch", e = k.suture or k.thread, tool = k.suture == nil and k.needle or nil }
    elseif p.st ~= nil and p.st.t >= Health.STITCH_DONE then a = { kind = "unstitch" } end
    if a ~= nil and not bare then
        if p.ba.l <= 0 and open ~= nil and Treat.pick(by, false) == nil then a = nil else a = { kind = "unbandage", why = a.kind } end
    end
    if a ~= nil then return a end
    return bandage()
end

function Treat.choose(rec, by)
    local hp = rec.hp
    if hp == nil then return nil end
    by = handsOf(by or rec)
    local k, best, bestRank, why = nil, nil, nil, nil
    local weak = Health.overall(rec) < Treat.FAINT
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil then
            k = k or Treat.kit(by)
            local a, w = Treat.forPart(rec, i, k, weak, by)
            if a ~= nil then
                local _, n = Health.open(p)
                local rank = (n or 20) * 10 - Health.PARTS[i].bleed + (p.ba ~= nil and 300 or 0)
                if bestRank == nil or rank < bestRank then
                    a.i = i
                    best, bestRank = a, rank
                end
            end
            why = why or w
        end
    end
    return best, why
end

function Treat.free(body, rec, st, now)
    if Goals.busy(st) then return false, "they are running, hiding, down or on an errand" end
    if st.asleep or Needs.asleep(rec) then return false, "they are asleep" end
    if st.swinging then return false, "they are fighting" end
    if st.meal ~= nil then return false, "they are eating or drinking" end
    if rec.goalX ~= nil then return false, "they are walking somewhere" end
    if tostring(body:getCurrentStateName()) ~= "ZombieIdleState" then return false, "they are not standing still" end
    if Goals.zombieNear(st, now, body:getX(), body:getY()) then return false, "a zombie they know of is close" end
    return true
end

local function stop(body, st, ok, why)
    local t = st.treat
    st.treat = nil
    if body:getCurrentSquare() ~= nil then
        body:setVariable(Treat.VAR, "")
        if t.sound ~= nil then HN.tryOnce("treat.soundStop", function() body:getEmitter():stopOrTriggerSound(t.sound) end) end
    end
    Treat.last = { id = t.id, ok = ok, why = why, part = t.i, life = t.life, ms = HN.now() - t.at, kind = t.kind,
        played = body:getCurrentSquare() ~= nil and body:getVariableBoolean(Treat.PLAYED_VAR) == true }
    if Treat.log ~= nil then Treat.log[#Treat.log + 1] = Treat.last end
end
Treat.log = nil

local DOING = { bandage = "to bandage their ", unbandage = "to take the bandage off their ", disinfect = "to disinfect their ", stitch = "to stitch their ", unstitch = "to take the stitches out of their ",
    bullet = "to get the bullet out of their ", glass = "to get the glass out of their ", splint = "to splint their " }

function Treat.start(body, rec, st, i, a, now)
    if a.kind == nil then a = { kind = "bandage", e = a } end
    local time = a.kind
    if time == "stitch" and a.tool == nil then time = "suture" elseif time == "glass" and a.tool == nil then time = "glasshand" end
    st.treat = { id = rec.id, i = i, e = a.e, e2 = a.e2, tool = a.tool, kind = a.kind, at = now, ms = Treat.time(rec, time) }
    body:setVariable(Treat.PLAYED_VAR, false)
    body:setVariable(Treat.VAR, Treat.MOVE[i])
    local snd = Treat.SOUNDS[a.kind]
    if a.kind == "disinfect" and a.e.mw then snd = "FirstAidApplyAlcoholWipes" end
    st.treat.sound = HN.tryOnce("treat.sound", function() return body:getEmitter():playSound(snd) end)
    HN.dlog(Store.fullName(rec) .. " starts " .. DOING[a.kind] .. Health.PARTS[i].name .. (a.e ~= nil and " with " .. tostring(a.e.d) or ""))
    return true
end

local DO = {}
function DO.bandage(rec, st, t, p, H)
    if Health.open(p) == nil then return nil, "the wound closed first" end
    if not H.drop(t.e) then return nil, "the bandage is gone" end
    if p.bl ~= nil then H.sick() end
    local life = Treat.life(H, t.e)
    t.life = life
    local old = Health.bandage(rec, t.i, life, t.e)
    if life > 0 then H.gain(Treat.XP, "bandaging") end
    if st ~= nil then HN.news(rec, st, "bandaged") end
    return "bandages %s with " .. tostring(t.e.d) .. (old ~= nil and " (the dirty one comes off)" or "")
end
function DO.unbandage(rec, st, t, p, H)
    local ba = Health.unbandage(rec, t.i)
    if ba == nil then return nil, "it had come off" end
    if ba.l > 0 and ba.t ~= nil then H.put({ t = ba.t, d = ba.d, w = ba.w, bp = ba.bp, al = ba.al }) end
    return "takes the bandage off %s"
end
function DO.disinfect(rec, st, t, p, H)
    local e = t.e
    if not H.has(e) or not enough(e) then return nil, "there is none left" end
    if e.fl ~= nil then
        e.fl = e.fl - Treat.SPIRITS
        H.touch(e)
    else
        H.useOne(e)
    end
    Health.disinfect(rec, t.i, e.ma, math.max(0, e.ma * 13 - H.doc / 2))
    return "disinfects %s with " .. tostring(e.d)
end
function DO.stitch(rec, st, t, p, H)
    if p.dw == nil then return nil, "the wound closed first" end
    if not H.has(t.e) or (t.tool ~= nil and not H.has(t.tool)) then return nil, "the needle is gone" end
    local d = H.doc
    H.useOne(t.e)
    H.sick()
    local time = (1 + d) / 2 * (2 + 3 * Treat.roll())
    Health.stitch(rec, t.i, time, Treat.roll() * math.floor(5 + d * 2.5) < 1, math.max(0, (t.tool == nil and 10 or 20) - d))
    return "stitches %s with " .. tostring(t.e.d)
end
function DO.unstitch(rec, st, t, p, H)
    if p.st == nil then return nil, "there are none" end
    H.sick()
    local early = p.st.t < Health.STITCH_DONE
    Health.unstitch(rec, t.i, math.max(0, 5 - H.doc))
    return "takes the stitches out of %s: it has " .. (early and "opened again" or "healed")
end
function DO.bullet(rec, st, t, p, H)
    if p.bt == nil then return nil, "there is none" end
    if not H.has(t.tool) then return nil, "the " .. tostring(t.tool.d) .. " are gone" end
    H.sick()
    Health.takeBullet(rec, t.i, H.doc, 80 - H.doc)
    return "gets the bullet out of %s with " .. tostring(t.tool.d)
end
function DO.glass(rec, st, t, p, H)
    if p.gl == nil then return nil, "there is none" end
    H.sick()
    Health.takeGlass(rec, t.i, 30 - H.doc + (t.tool == nil and 30 or 0))
    return "gets the glass out of %s" .. (t.tool ~= nil and " with " .. tostring(t.tool.d) or " with their fingers")
end
function DO.splint(rec, st, t, p, H)
    if p.fr == nil then return nil, "it has healed" end
    if not H.has(t.e) or (t.e2 ~= nil and not H.has(t.e2)) then return nil, "the splint is gone" end
    H.drop(t.e)
    if t.e2 ~= nil then H.drop(t.e2) end
    Health.splint(rec, t.i, (H.doc + 1) / 2, t.e)
    return "splints %s with " .. tostring(t.e.d)
end
Treat.DO = DO

function Treat.has(rec, e) return Carry.best(rec, function(x) if x == e then return 1 end return nil end) ~= nil end
function Treat.useOne(rec, e)
    if e.u ~= nil and e.u > 1 then
        e.u = e.u - 1
        Carry.touch(rec)
        return
    end
    Carry.drop(rec, e)
end

function Treat.apply(rec, st, t, H, doctor, whose)
    local p = rec.hp and rec.hp[t.i]
    if p == nil then return nil, "the wound closed first" end
    local text, why = DO[t.kind](rec, st, t, p, H)
    if text == nil then return nil, why end
    local xp = Treat.GAIN[t.kind]
    if xp ~= nil then H.gain(xp, "treating a wound") end
    text = doctor .. " " .. string.gsub(text, "%%s", function() return whose .. " " .. Health.PARTS[t.i].name end, 1)
    HN.log(text)
    return text
end

local function finish(body, rec, st, now)
    local t = st.treat
    local text, why = Treat.apply(rec, st, t, Treat.hands(rec, st), Store.fullName(rec), "their")
    if text == nil then return stop(body, st, false, why) end
    stop(body, st, true, nil)
    st.treatAt = nil
end

function Treat.step(body, rec, st, now)
    local t = st.treat
    if t ~= nil then
        local ok, why = true, nil
        if st.fleeing or st.down ~= nil or st.asleep or st.swinging or st.away ~= nil or st.foe ~= nil then ok, why = false, "a fright came first"
        elseif rec.goalX ~= nil then ok, why = false, "they were sent walking"
        elseif tostring(body:getCurrentStateName()) ~= "ZombieIdleState" then ok, why = false, "they were knocked about" end
        if not ok then
            stop(body, st, false, why)
            st.treatAt = now + Treat.LOOK_MS
            return
        end
        if now - t.at >= t.ms then finish(body, rec, st, now) end
        return
    end
    if rec.hp == nil then return end
    if st.treatAt ~= nil and now < st.treatAt then return end
    st.treatAt = now + Treat.LOOK_MS
    st.treatWhy = nil
    local a, none = Treat.choose(rec)
    if a == nil then
        st.treatWhy = none
        return
    end
    local ok, why = Treat.free(body, rec, st, now)
    if not ok then
        st.treatWhy = why
        return
    end
    Treat.start(body, rec, st, a.i, a, now)
end

Health.onBad = function(rec, i) HN.log(Store.fullName(rec) .. "'s wound has gone bad: " .. Health.PARTS[i].name) end

Health.onBandageOff = function(rec, i, ba)
    if ba.l <= 0 or ba.t == nil then return end
    Carry.put(rec, { t = ba.t, d = ba.d, w = ba.w, bp = ba.bp, al = ba.al })
end

Treat.KEEP = 2
function Treat.wantsTool(rec, item)
    if item:isCanBandage() then return false end
    local e = {}
    Treat.read(item, e)
    if not Treat.isTool(e) then return false end
    local k = Treat.kit(rec)
    if e.ms then return k.suture == nil and (k.needle == nil or k.thread == nil) end
    if e.mn and k.needle == nil and k.suture == nil then return true end
    if e.mt and k.thread == nil and k.suture == nil then return true end
    if e.mb and k.pull == nil and not instanceof(item, "HandWeapon") then return true end
    return e.ma ~= nil and e.ma >= 3.9 and k.alcohol == nil
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Treat.wantsTool(rec, item) end

function Treat.wants(rec, st, item)
    if not item:isCanBandage() or string.find(item:getFullType(), "Dirty", 1, true) ~= nil then return false end
    local n = 0
    Carry.best(rec, function(e)
        if e.bp ~= nil and not isDirty(e) then n = n + 1 end
        return nil
    end)
    return n < Treat.KEEP
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Treat.wants(rec, st, item) end

function Treat.cancel(body, st)
    if st ~= nil and st.treat ~= nil then stop(body, st, false, "their body went away") end
end

return Treat
