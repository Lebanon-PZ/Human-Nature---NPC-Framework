local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Needs = require "HumanNature/HN_Needs"

local Health = {}
HN.Health = Health

Health.PARTS = {
    { id = "Hand_L", name = "left hand", pain = 0.5, dmg = 0.1, bleed = 0.2 },
    { id = "Hand_R", name = "right hand", pain = 0.5, dmg = 0.1, bleed = 0.2 },
    { id = "ForeArm_L", name = "left forearm", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "ForeArm_R", name = "right forearm", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "UpperArm_L", name = "left upper arm", pain = 0.6, dmg = 0.3, bleed = 0.4 },
    { id = "UpperArm_R", name = "right upper arm", pain = 0.6, dmg = 0.3, bleed = 0.4 },
    { id = "Torso_Upper", name = "upper torso", pain = 0.7, dmg = 0.35, bleed = 0.5 },
    { id = "Torso_Lower", name = "lower torso", pain = 0.78, dmg = 0.4, bleed = 0.9 },
    { id = "Head", name = "head", pain = 0.8, dmg = 0.6, bleed = 1.0 },
    { id = "Neck", name = "neck", pain = 0.8, dmg = 0.7, bleed = 1.5 },
    { id = "Groin", name = "groin", pain = 0.7, dmg = 0.4, bleed = 0.5 },
    { id = "UpperLeg_L", name = "left thigh", pain = 0.7, dmg = 0.3, bleed = 0.4 },
    { id = "UpperLeg_R", name = "right thigh", pain = 0.7, dmg = 0.3, bleed = 0.4 },
    { id = "LowerLeg_L", name = "left shin", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "LowerLeg_R", name = "right shin", pain = 0.6, dmg = 0.2, bleed = 0.3 },
    { id = "Foot_L", name = "left foot", pain = 0.5, dmg = 0.2, bleed = 0.2 },
    { id = "Foot_R", name = "right foot", pain = 0.5, dmg = 0.2, bleed = 0.2 },
}
Health.N = #Health.PARTS

Health.WOUNDS = {
    { "dw", "deep wound" }, { "bi", "bite" }, { "cu", "cut" }, { "sc", "scratch" },
    { "bu", "burn" }, { "fr", "fracture" }, { "gl", "glass in it" }, { "bt", "bullet in it" },
    { "bl", "bleeding" }, { "st", "stitches in it" },
}
Health.ARMS = { 1, 6 }
Health.LEGS = { 12, 17 }
Health.TRIP_N = 4
Health.SEVERITY = { 0.5, 1.0, 1.5 }
Health.HEAL = {
    sc = { { 7, 15 }, { 4, 10 }, { 15, 25 } },
    dw = { { 15, 20 }, { 11, 15 }, { 20, 32 } },
    cu = { { 10, 20 }, { 5, 10 }, { 20, 30 } },
    bi = { { 50, 80 }, { 30, 50 }, { 80, 150 } },
}

Health.SCALER = 0.0057142857
Health.NECK = 10
Health.HURT = { sc = 0.9375, cu = 1.875, dw = 3.125, bi = 2.1875, bu = 3.75, fr = 3.125, bt = 3.125 }
Health.MEND = { sc = 0.00001, cu = 0.000001, dw = 0.000002, bi = 0.000005, bu = 0.000005, fr = 0.000005, bl = 0.00002 }
Health.BLEED = 0.2857143
Health.HURT_BANDAGED = { dw = 1.5625, bt = 1.5625 }
Health.MEND_BANDAGED = { sc = 0.00015, cu = 0.00005, dw = 0.00002, bi = 0.0001, bu = 0.0001, fr = 0.000005, bl = 0.0002 }
Health.WEAR = { sc = 0.00008, cu = 0.00001, dw = 0.0001, bi = 0.0001, bu = 0.0001, bl = 0.0003 }
Health.WEAR_BLEED_DEEP = 0.005
Health.DEEP_OPEN = 3
Health.BANDAGE_FOR = { "bl", "dw", "bi", "bt", "cu", "bu", "sc", "st" }
Health.BAD_ON = true
Health.BAD_RATE = 30 / 48
Health.BAD_N, Health.BAD_LEAST = 40000, 5000
Health.BAD_BARE, Health.BAD_DIRTY = 10000, 35000
Health.BAD_LESS = { sc = 20000, cu = 25000, dw = 30000, gl = 24000, bu = 23000 }
Health.BAD_STITCH, Health.BAD_STITCH_BA = 20000, 80000
Health.BAD_GROWS, Health.BAD_GROWS_GLASS, Health.BAD_MOST = 0.00001, 0.0001, 10
Health.ALCOHOL, Health.ALCOHOL_BANDAGE, Health.BAD_WEAR = 0.0002, 0.0006, 0.0002
Health.STITCH, Health.STITCH_BA, Health.STITCH_WEAR = 0.0002, 0.0005, 0.0001
Health.STITCH_DONE, Health.STITCH_MOST, Health.STITCH_PAIN = 40, 50, 35
Health.SPLINT = 0.00005
Health.PAIN_GONE = 0.005
Health.AFTER_BULLET = { { 17, 23 }, { 12, 18 }, { 22, 28 } }
Health.roll01 = function() return ZombRand(1000000) / 1000000 end
Health.REGEN = { 0.002, 0.0013, 0.0008, 0 }
Health.REGEN_ASLEEP = 0.02
Health.STARVE = 0.0165 / 50
Health.PARCH = 0.0165 / 10
Health.WARN = { 75, 50, 25 }
Health.STEP_MIN = 1
Health.MAX_STEPS = 600

local EMPTY = {}

local function roll(n) return ZombRand(n) end
local function rollFloat(from, to, r)
    return from + (to - from) * (r or roll)(10000) / 10000
end

function Health.now() return HN.worldMinutes() end

function Health.units()
    local mpd = getGameTime():getMinutesPerDay()
    if type(mpd) ~= "number" or mpd <= 0 then mpd = 60 end
    return 2 * mpd
end

function Health.severity()
    local v = SandboxVars and SandboxVars.InjurySeverity
    return Health.SEVERITY[v] or 1.0
end

function Health.part(rec, i)
    local hp = rec.hp
    return hp ~= nil and hp[i] or EMPTY
end

function Health.partHealth(rec, i)
    return Health.part(rec, i).h or 100
end

Health.INFECT = { bi = 100, cu = 25, sc = 7 }
Health.MORTALITY = { [1] = { 0, 0 }, [2] = { 0, 30 / 3600 }, [3] = { 0.5 / 60, 1 / 60 }, [4] = { 3, 12 },
    [5] = { 48, 72 }, [6] = { 168, 336 } }

function Health.lore()
    local lore = (SandboxVars or {}).ZombieLore or {}
    local tr, mo = lore.Transmission, lore.Mortality
    if tr ~= 2 and tr ~= 3 and tr ~= 4 then tr = 1 end
    if type(mo) ~= "number" or mo < 1 or mo > 7 then mo = 5 end
    return tr, mo
end

function Health.infectChance(rec, kind)
    local tr, mo = Health.lore()
    if tr == 4 or mo == 7 then return 0 end
    if kind ~= "bi" and tr == 2 then return 0 end
    return Health.INFECT[kind] or 0
end

function Health.mortalHours(rec, r)
    local _, mo = Health.lore()
    local range = Health.MORTALITY[mo]
    if range == nil then return nil end
    local h = rollFloat(range[1], range[2], r)
    if Traits.has(rec, "base:resilient") then h = h * 1.25 end
    if Traits.has(rec, "base:pronetoillness") then h = h * 0.75 end
    return h
end

function Health.infect(rec, now, r, cause)
    if rec.inf ~= nil then return false end
    local h = Health.mortalHours(rec, r)
    if h == nil then return false end
    now = now or Health.now()
    rec.inf = { at = math.floor(now), d = HN.round(h * 1000) / 1000, c = cause }
    Health.checkDeath(rec)
    return true
end

function Health.zombieWound(rec, kind, now, r)
    local chance = Health.infectChance(rec, kind)
    if chance <= 0 or rec.inf ~= nil then return false end
    if chance < 100 and not ((r or roll)(100) < chance) then return false end
    return Health.infect(rec, now, r, "a zombie")
end

function Health.sick(rec, now)
    local inf = rec.inf
    if inf == nil then return nil end
    if inf.d <= 0 then return 1 end
    local p = ((now or Health.now()) - inf.at) / 60 / inf.d
    if p < 0 then p = 0 end
    if p > 1 then p = 1 end
    return p
end

function Health.rises(rec)
    local tr = Health.lore()
    if tr == 4 then return false end
    if tr == 3 then return true end
    return rec.inf ~= nil
end

function Health.overall(rec, now)
    local v = 100
    local hp = rec.hp
    if hp ~= nil then
        local lost = 0
        for i = 1, Health.N do
            local p = hp[i]
            if p ~= nil and p.h ~= nil then lost = lost + (100 - p.h) * Health.PARTS[i].dmg end
        end
        if lost > 100 then lost = 100 end
        v = 100 - lost
    end
    if rec.inf ~= nil then
        local p = Health.sick(rec, now)
        local cap = (1 - p * p * p * p) * 100
        if cap <= 99 and cap < v then v = cap end
    end
    return v
end

local function writable(rec, i)
    rec.hp = rec.hp or {}
    local p = rec.hp[i]
    if p == nil then
        p = {}
        rec.hp[i] = p
    end
    return p
end

local function isEmpty(t)
    for _ in pairs(t) do return false end
    return true
end

local function tidy(rec, i)
    local p = rec.hp and rec.hp[i]
    if p == nil or not isEmpty(p) then return end
    rec.hp[i] = nil
    if isEmpty(rec.hp) then rec.hp = nil end
end

function Health.setPartHealth(rec, i, v)
    if v > 100 then v = 100 end
    if v < 0 then v = 0 end
    local p = writable(rec, i)
    if v >= 100 then p.h = nil else p.h = v end
    tidy(rec, i)
end

function Health.has(rec, i, kind) return Health.part(rec, i)[kind] ~= nil end

function Health.healHours(rec, kind, r)
    local h = Health.HEAL[kind]
    local range = h[1]
    if Traits.has(rec, "base:fasthealer") then range = h[2]
    elseif Traits.has(rec, "base:slowhealer") then range = h[3] end
    return rollFloat(range[1], range[2], r) * Health.severity()
end

function Health.bleedTime(rec, i, r)
    local p = Health.part(rec, i)
    local t = 0
    if p.sc ~= nil then t = t + rollFloat(p.sc.t * 0.3, p.sc.t * 0.6, r) end
    if p.cu ~= nil then t = t + rollFloat(p.cu.t * 0.7, p.cu.t, r) end
    if p.bu ~= nil then t = t + rollFloat(p.bu.t * 0.3, p.bu.t * 0.6, r) end
    if p.dw ~= nil then t = t + rollFloat(p.dw.t * 0.7, p.dw.t, r) end
    if p.bt ~= nil then t = t + rollFloat(5, 10, r) end
    if p.bi ~= nil then t = t + rollFloat(7.5, 15, r) end
    return t * Health.severity() * Health.PARTS[i].bleed
end

function Health.wound(rec, i, kind, now, r, cause)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    local time = 1
    if Health.HEAL[kind] ~= nil then time = HN.round(Health.healHours(rec, kind, r) * 10) / 10 end
    p[kind] = { at = math.floor(now), t = time, c = cause }
    if kind == "dw" or kind == "cu" or kind == "bt" or kind == "bi" then
        p.bl = { at = math.floor(now), t = HN.round(Health.bleedTime(rec, i, r) * 10) / 10, c = cause }
    end
    if rec.hpAt == nil then rec.hpAt = now end
    return p[kind]
end

Health.illHook = nil
Health.illTick = nil

function Health.regenRate(rec, ill)
    local worst = math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"))
    if ill == 2 or ill == 3 then worst = math.max(worst, ill) end
    if Needs.asleep(rec) then
        if worst >= 4 then return 0 end
        return Health.REGEN_ASLEEP
    end
    if worst >= 4 then return Health.REGEN[4] end
    if worst >= 3 then return Health.REGEN[3] end
    if worst >= 2 then return Health.REGEN[2] end
    return Health.REGEN[1]
end

local function scaler(i)
    if i == Health.NECK then return Health.SCALER * 5 end
    return Health.SCALER
end

function Health.badN(p)
    local ba = p.ba
    local n = Health.BAD_N
    if ba == nil then n = n - Health.BAD_BARE elseif ba.l <= 0 then n = n - Health.BAD_DIRTY end
    for kind, less in pairs(Health.BAD_LESS) do if p[kind] ~= nil then n = n - less end end
    if n < Health.BAD_LEAST then n = Health.BAD_LEAST end
    return n
end
local function goesBad(n, u) return Health.roll01() < 1 - math.exp(-Health.BAD_RATE / n * u) end
local function nurse(rec, i, p, u)
    local ba = p.ba
    if Health.BAD_ON and p.wi == nil and rec.inf == nil and (p.sc ~= nil or p.cu ~= nil or p.dw ~= nil or p.st ~= nil) then
        local soaked = ba ~= nil and ba.al == true and ba.l > 0
        if not soaked and goesBad(Health.badN(p), u) then p.wi = 0 end
        if p.wi == nil and p.st ~= nil and not (ba ~= nil and ba.al == true) and goesBad(ba ~= nil and Health.BAD_STITCH_BA or Health.BAD_STITCH, u) then p.wi = 0 end
    end
    if p.wi ~= nil then
        local was = p.wi
        if (p.al or 0) > 0 then p.wi = p.wi - Health.ALCOHOL * u
        elseif p.gl ~= nil then p.wi = p.wi + Health.BAD_GROWS_GLASS * u
        else p.wi = p.wi + Health.BAD_GROWS * u end
        if ba ~= nil and ba.l > 0 then
            if ba.al == true then p.wi = p.wi - Health.ALCOHOL_BANDAGE * u end
            ba.l = ba.l - Health.BAD_WEAR * u
        end
        if p.wi > Health.BAD_MOST then p.wi = Health.BAD_MOST end
        if p.wi <= 0 then p.wi = nil
        elseif was == 0 and Health.onBad ~= nil then HN.tryOnce("health.onBad", Health.onBad, rec, i) end
    end
    if p.al ~= nil then
        p.al = p.al - Health.ALCOHOL * u
        if p.al <= 0 then p.al = nil end
    end
    if p.st ~= nil then
        p.st.t = math.min(Health.STITCH_MOST, p.st.t + (ba ~= nil and Health.STITCH_BA or Health.STITCH) * u)
        if ba ~= nil then ba.l = ba.l - Health.STITCH_WEAR * u end
    end
    if p.ap ~= nil then
        p.ap = p.ap - Health.PAIN_GONE * u
        if p.ap <= 0 then p.ap = nil end
    end
end
local function mended(p)
    if p.wi == nil and p.al == nil and p.ap == nil and p.sp == nil then return end
    for k = 1, #Health.WOUNDS do if p[Health.WOUNDS[k][1]] ~= nil then return end end
    p.wi, p.al, p.ap, p.sp = nil, nil, nil, nil
end
Health.onBad = nil

local function step(rec, u, drain, loss, ill)
    local hp = rec.hp
    local regen = Health.regenRate(rec, ill) * u
    if drain > 0 then regen = 0 end
    local hurt, bleedLoss = 0, drain + (loss or 0)
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil then
            if p.h ~= nil and p.h < 100 then hurt = hurt + 1 end
            if p.bl ~= nil and p.ba == nil then bleedLoss = bleedLoss + Health.BLEED * scaler(i) * (p.bl.t / 10) * u end
        end
    end
    local share = 0
    if hurt > 0 then share = regen / hurt end
    for i = 1, Health.N do
        local p = hp[i]
        if p == nil and bleedLoss > 0 then p = writable(rec, i) end
        if p ~= nil then
            local h = p.h or 100
            local wasHurt = h < 100
            local ba = p.ba
            for kind, rate in pairs(Health.HURT) do
                if p[kind] ~= nil and not (kind == "fr" and p.sp ~= nil) then
                    if ba ~= nil then rate = Health.HURT_BANDAGED[kind] or 0 end
                    h = h - rate * scaler(i) * u
                end
            end
            if bleedLoss > 0 then h = h - bleedLoss / Health.N / Health.PARTS[i].dmg end
            if wasHurt then h = h + share end
            local deep = p.dw ~= nil
            nurse(rec, i, p, u)
            for kind, rate in pairs(Health.MEND) do
                local w = p[kind]
                if w ~= nil then
                    if ba ~= nil then
                        rate = Health.MEND_BANDAGED[kind] or rate
                        local wear = Health.WEAR[kind] or 0
                        if kind == "bl" and deep then wear = Health.WEAR_BLEED_DEEP end
                        ba.l = ba.l - wear * u
                    end
                    if kind == "fr" and p.sp ~= nil then rate = Health.SPLINT * p.sp.f end
                    w.t = w.t - rate * u
                    if kind == "dw" and ba == nil and w.t < Health.DEEP_OPEN then w.t = Health.DEEP_OPEN end
                    if w.t <= 0 then
                        p[kind] = nil
                        if kind == "sc" or kind == "cu" then p.bl = nil end
                    end
                end
            end
            if ba ~= nil then
                if ba.l < 0 then ba.l = 0 end
                if not Health.open(p) then
                    p.ba = nil
                    if Health.onBandageOff ~= nil then Health.onBandageOff(rec, i, ba) end
                end
            end
            mended(p)
            if p.ss ~= nil then
                p.ss = p.ss - Health.STIFF_GONE * u
                if p.ss <= 0 then p.ss = nil end
            end
            if h >= 100 then p.h = nil elseif h <= 0 then p.h = 0 else p.h = h end
            tidy(rec, i)
            if rec.hp == nil then return end
        end
    end
end

function Health.open(p)
    for k = 1, #Health.BANDAGE_FOR do
        local kind = Health.BANDAGE_FOR[k]
        if p[kind] ~= nil and not (kind == "st" and p.st.t >= Health.STITCH_DONE) then return kind, k end
    end
    return nil
end
Health.onBandageOff = nil

function Health.wantsBandage(rec, dirtyToo)
    local hp = rec.hp
    if hp == nil then return nil end
    local best, bestRank, bestKind = nil, nil, nil
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and (p.ba == nil or (dirtyToo ~= false and p.ba.l <= 0)) then
            local kind, k = Health.open(p)
            if kind ~= nil then
                local rank = k * 10 - Health.PARTS[i].bleed
                if p.ba ~= nil then rank = rank + 100 end
                if bestRank == nil or rank < bestRank then best, bestRank, bestKind = i, rank, kind end
            end
        end
    end
    return best, bestKind
end

function Health.bandage(rec, i, life, e, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    local old = p.ba
    if life < 0 then life = 0 end
    p.ba = { l = HN.round(life * 1000) / 1000, t = e.t, d = e.d, w = e.w, bp = e.bp, al = e.al, at = math.floor(now) }
    if rec.hpAt == nil then rec.hpAt = now end
    return old
end

function Health.unbandage(rec, i)
    local p = rec.hp and rec.hp[i]
    if p == nil or p.ba == nil then return nil end
    local old = p.ba
    p.ba = nil
    tidy(rec, i)
    return old
end

local function treated(rec, i, pain, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local p = writable(rec, i)
    if pain > 0 then p.ap = (p.ap or 0) + pain end
    if rec.hpAt == nil then rec.hpAt = now end
    return p, math.floor(now)
end
function Health.takeBullet(rec, i, doc, pain, now, r)
    local p, at = treated(rec, i, pain, now)
    if p.bt == nil then return false end
    local cause = p.bt.c
    p.bt = nil
    local h = Health.AFTER_BULLET
    local range = h[1]
    if Traits.has(rec, "base:fasthealer") then range = h[2] elseif Traits.has(rec, "base:slowhealer") then range = h[3] end
    local t = (rollFloat(range[1], range[2], r) - math.floor(doc / 2)) * Health.severity()
    p.dw = { at = at, t = HN.round(t * 10) / 10, c = cause }
    p.bl = { at = at, t = HN.round(Health.bleedTime(rec, i, r) * 10) / 10, c = cause }
    return true
end
function Health.takeGlass(rec, i, pain, now)
    local p = treated(rec, i, pain, now)
    if p.gl == nil then return false end
    p.gl = nil
    tidy(rec, i)
    return true
end
function Health.disinfect(rec, i, power, pain, now)
    local p = treated(rec, i, pain, now)
    p.al = (p.al or 0) + power
end
function Health.stitch(rec, i, time, bad, pain, now)
    local p, at = treated(rec, i, pain, now)
    if p.dw == nil then return false end
    p.st = { at = at, t = time, c = p.dw.c }
    p.dw, p.bl = nil, nil
    if bad and Health.BAD_ON and p.wi == nil and rec.inf == nil then p.wi = 0 end
    return true
end
function Health.unstitch(rec, i, pain, now, r)
    local p, at = treated(rec, i, pain, now)
    local s = p.st
    if s == nil then return false end
    p.st = nil
    if s.t < Health.STITCH_DONE then
        p.dw = { at = at, t = rollFloat(math.min(10, s.t), math.max(10, s.t), r), c = s.c }
        p.bl = { at = at, t = rollFloat(math.min(10, s.t), math.max(10, s.t), r), c = s.c }
    else
        p.sc = { at = at, t = rollFloat(math.min(2, s.t - Health.STITCH_DONE), math.max(2, s.t - Health.STITCH_DONE), r), c = s.c }
    end
    return true
end
function Health.splint(rec, i, factor, e, now)
    local p = treated(rec, i, 0, now)
    if p.fr == nil then return false end
    p.sp = { f = factor, t = e.t, d = e.d, w = e.w }
    return true
end

function Health.causeOfDeath(rec, now)
    if rec.inf ~= nil and Health.sick(rec) >= 1 then return "of the zombie infection" end
    local hp = rec.hp or EMPTY
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bl ~= nil and p.ba == nil then return "of blood loss" end
    end
    now = now or Health.now()
    if rec.il ~= nil and Health.illHook ~= nil and Health.illHook(rec, now) > 0 then return "of food poisoning" end
    if Needs.over(rec, "thirst", now) > 0 then return "of thirst" end
    if Needs.over(rec, "hunger", now) > 0 then return "of hunger" end
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and p.bl ~= nil then return "of blood loss" end
    end
    return "of their wounds"
end
Health.onZero = nil

local warned = {}
local function warn(rec, what)
    local v = Health.overall(rec)
    for i = #Health.WARN, 1, -1 do
        local line = Health.WARN[i]
        if v < line then
            if warned[rec.id] == nil or line < warned[rec.id] then
                warned[rec.id] = line
                HN.log(Store.fullName(rec) .. " is dying of " .. what .. ": health " .. HN.round(v) .. " of 100")
            end
            return
        end
    end
end

function Health.advance(rec, now)
    now = now or Health.now()
    local dry, starved = Needs.over(rec, "thirst", now), Needs.over(rec, "hunger", now)
    local short = dry > 0 or starved > 0
    local ill = rec.il ~= nil and Health.illHook ~= nil
    if not short and not ill then warned[rec.id or ""] = nil end
    if rec.hp == nil and not short and not ill then
        rec.hpAt = nil
        if rec.inf ~= nil then Health.checkDeath(rec) end
        return
    end
    local last = rec.hpAt
    rec.hpAt = now
    if last == nil and rec.hp == nil then last = now - math.min(Health.STEP_MIN, math.max(dry, starved, ill and Health.STEP_MIN or 0)) end
    if last == nil or now <= last then return end
    local minutes = now - last
    local steps = math.ceil(minutes / Health.STEP_MIN)
    if steps > Health.MAX_STEPS then steps = Health.MAX_STEPS end
    local units = Health.units()
    local each = minutes / steps
    local u = each * units
    if short then rec.hp = rec.hp or {} end
    local sickly = false
    for k = 1, steps do
        if rec.hp == nil and not short and not ill then break end
        local drain = 0
        local loss, lv = 0, 0
        if ill or (rec.inf ~= nil and Health.illHook ~= nil) then loss, lv = Health.illHook(rec, last + (k - 0.5) * each) end
        sickly = loss > 0
        if sickly then rec.hp = rec.hp or {} end
        if short then
            local left = (steps - k) * each
            rec.hp = rec.hp or {}
            drain = (math.max(0, math.min(each, dry - left)) * Health.PARCH + math.max(0, math.min(each, starved - left)) * Health.STARVE) * units
        end
        if rec.hp ~= nil then step(rec, u, drain, loss * u, lv) end
    end
    if rec.hp == nil then
        if not ill then rec.hpAt = nil end
        if rec.inf ~= nil then Health.checkDeath(rec) end
        return
    end
    if not Health.checkDeath(rec, now) and (short or sickly) and not Health.quiet then
        warn(rec, dry > 0 and "thirst" or starved > 0 and "hunger" or "food poisoning")
    end
end
Health.quiet = nil

Health.STIFF_PAIN, Health.STIFF_GONE = 3.5, 0.002
function Health.wearDown(rec, loss, stiff)
    for i = 1, Health.N do
        local p = writable(rec, i)
        p.h = math.max(0, (p.h or 100) - loss / Health.N / Health.PARTS[i].dmg)
    end
    if stiff > 0 then for i = 7, 8 do rec.hp[i].ss = math.min(100, (rec.hp[i].ss or 0) + stiff) end end
    if rec.hpAt == nil then rec.hpAt = math.floor(Health.now()) end
end

function Health.checkDeath(rec, now)
    if not rec.dead and (rec.hp ~= nil or rec.inf ~= nil) and Health.overall(rec) <= 0 then
        rec.dead = true
        if Health.onZero ~= nil then HN.tryOnce("health.onZero", Health.onZero, rec, Health.causeOfDeath(rec, now)) end
        return true
    end
    return false
end

function Health.hitPart(r) return 1 + (r or roll)(Health.N) end
Health.WOUND_WORDS = { sc = "a scratch", cu = "a cut", dw = "a deep wound", bt = "a bullet", br = "a bruise" }

Health.SKIN_CHANCE = { smooth = 0, slight = 0.2, edged = 0.35, spiked = 0.8 }
Health.SKIN = {
    RailroadSpikePuller = "edged", RailroadSpikePullerOld = "edged",
    TireIron = "edged", BoltCutters = "edged", SheetMetalSnips = "edged", File = "edged",
    FireplacePoker = "edged", MetalworkingPunch = "edged", LeafRake = "edged",
    HammerStone = "edged", BrassNameplate = "edged",
    Hammer = "slight", HammerForged = "slight", PipeWrench = "slight",
    Rake = "spiked",
}
Health.SKIN_WORDS = {
    { "nails", "spiked" }, { "spike", "spiked" }, { "barbedwire", "spiked" }, { "rakehead", "spiked" },
    { "gardenforkhead", "spiked" }, { "bolts", "spiked" }, { "morningstar", "spiked" }, { "_saw", "spiked" },
    { "hook", "spiked" },
    { "_broken", "edged" }, { "_can", "edged" }, { "scrapsheet", "edged" }, { "chisel", "edged" },
    { "crowbar", "edged" }, { "shovel", "edged" }, { "spade", "edged" }, { "gardenhoe", "edged" },
    { "mace", "edged" }, { "jawbone", "edged" }, { "_brake", "edged" }, { "_chain", "edged" },
}
function Health.bluntKind(typeName)
    if typeName == nil then return "smooth" end
    local k = Health.SKIN[typeName]
    if k ~= nil then return k end
    local low = string.lower(typeName)
    for i = 1, #Health.SKIN_WORDS do
        local w = Health.SKIN_WORDS[i]
        if string.find(low, w[1], 1, true) ~= nil then return w[2] end
    end
    return "smooth"
end
function Health.skinChance(typeName) return Health.SKIN_CHANCE[Health.bluntKind(typeName)] or 0 end
function Health.breaksSkin(typeName, r)
    local c = Health.skinChance(typeName)
    if c <= 0 then return false end
    if c >= 1 then return true end
    return (r or roll)(100) < c * 100
end

function Health.weaponWound(rec, i, kind, minD, maxD, defense, now, r, cause)
    r = r or roll
    if r(100) < (defense or 0) then return nil end
    local w = "sc"
    if kind == "blade" then
        if r(6) == 0 then w = "dw" elseif r(3) == 0 then w = "cu" end
    elseif kind == "blunt" then
        if r(4) == 0 then w = "cu" end
    elseif kind == "bruise" then
        w = "br"
    else
        w = "bt"
    end
    now = now or Health.now()
    if w ~= "br" then Health.wound(rec, i, w, now, r, cause) end
    local dmg = rollFloat(minD or 0, maxD or 0, r) * 15
    if i == 9 or i == 10 then dmg = dmg * 4 elseif i == 7 then dmg = dmg * 2 end
    Health.setPartHealth(rec, i, Health.partHealth(rec, i) - dmg)
    if rec.hp ~= nil and rec.hpAt == nil then rec.hpAt = now end
    Health.checkDeath(rec)
    return w, dmg
end

Health.LIMP = { [11] = { 45, 55, 15, 20 }, [12] = { 45, 55, 15, 20 }, [13] = { 45, 55, 15, 20 },
    [14] = { 45, 55, 15, 20 }, [15] = { 45, 55, 15, 20 }, [16] = { 35, 45, 10, 15 }, [17] = { 35, 45, 10, 15 } }
local function t(w) return w ~= nil and w.t or 0 end
function Health.partLimp(rec, i)
    local p = Health.part(rec, i)
    local m = Health.LIMP[i]
    local v = 0
    if (i == 16 or i == 17) and (t(p.bu) > 5 or p.bi ~= nil or p.dw ~= nil or p.fr ~= nil or p.gl ~= nil) then
        v = 1
        if p.ba ~= nil then v = v * 0.7 end
    end
    if p.bt ~= nil then return 1 end
    if t(p.sc) > 2 or t(p.cu) > 5 or t(p.bu) > 0 or t(p.dw) > 0 or t(p.fr) > 0 or t(p.bi) > 0 then
        v = v + t(p.sc) / m[1] + t(p.cu) / m[2] + t(p.bu) / m[3] + t(p.dw) / m[4]
        v = v + t(p.bi) / 20
        if p.ba ~= nil then v = v / 2 end
    end
    return v
end
function Health.walkInjury(rec)
    if rec.hp == nil then return 0 end
    local a, b = 0, 0
    local first = true
    for i = 11, 17 do
        if first then a = a + Health.partLimp(rec, i) else b = b + Health.partLimp(rec, i) end
        first = not first
    end
    if a > b then return -(a + b) end
    return a + b
end

Health.PAIN_SC, Health.PAIN_CU, Health.PAIN_DW = 1.7, 2.5, 3.7
Health.PAIN_BITE, Health.PAIN_BITE_BA, Health.PAIN_BULLET, Health.PAIN_GLASS = 50, 30, 50, 10
Health.PAIN_BA = 1.5
Health.PAIN_OVER, Health.PAIN_MOST = 10, 30
Health.ARM_SLOW = { [2] = { 85, 95, 45, 60 }, [4] = { 85, 95, 45, 60 }, [6] = { 65, 75, 35, 40 } }
Health.ARM_FLOOR = 0.8
function Health.partPain(rec, i)
    local p = rec.hp ~= nil and rec.hp[i] or nil
    if p == nil then return 0 end
    local v = t(p.sc) * Health.PAIN_SC + t(p.cu) * Health.PAIN_CU + t(p.dw) * Health.PAIN_DW
    if t(p.bi) > 0 then v = v + (p.ba ~= nil and Health.PAIN_BITE_BA or Health.PAIN_BITE) end
    if p.st ~= nil and p.st.t < Health.STITCH_PAIN then v = v + (Health.STITCH_PAIN - p.st.t) / (p.ba ~= nil and 2 or 1) end
    v = v + (p.sp ~= nil and t(p.fr) / 2 or t(p.fr)) + t(p.bu)
    if p.bt ~= nil then v = v + Health.PAIN_BULLET end
    if p.gl ~= nil then v = v + Health.PAIN_GLASS end
    if p.ba ~= nil then v = v / Health.PAIN_BA end
    return v + (p.wi or 0) + (p.ap or 0) + (p.ss or 0) / Health.STIFF_PAIN
end
function Health.armPain(rec)
    if rec.hp == nil then return 0 end
    local v = 0
    for i = 1, 6 do v = v + Health.partPain(rec, i) end
    return v
end
function Health.legPain(rec)
    if rec.hp == nil then return 0 end
    local v = 0
    for i = 12, 17 do v = v + Health.partPain(rec, i) end
    return v
end
function Health.painFactor(pain)
    if pain <= Health.PAIN_OVER then return 1 end
    local f = pain / 10
    if f > Health.PAIN_MOST then f = Health.PAIN_MOST end
    return 1 / f
end
function Health.partSlow(rec, i)
    local p = rec.hp ~= nil and rec.hp[i] or nil
    local m = Health.ARM_SLOW[i]
    if p == nil or m == nil then return 0 end
    if p.bt ~= nil then return 1 end
    local v = 0
    if t(p.sc) > 2 or t(p.cu) > 5 or t(p.bu) > 0 or t(p.dw) > 0 or t(p.fr) > 0 or t(p.bi) > 0 then
        v = t(p.sc) / m[1] + t(p.cu) / m[2] + t(p.bu) / m[3] + t(p.dw) / m[4] + t(p.bi) / 20
        if p.ba ~= nil then v = v / 2 end
    end
    local pain = Health.partPain(rec, i)
    if pain > 20 then v = v + pain / 10 end
    return v
end
function Health.armSpeed(rec)
    if rec.hp == nil then return 1 end
    local v = 1
    for i = 2, 6, 2 do
        local s = Health.partSlow(rec, i)
        if s > 0 then v = v - s end
    end
    if v < Health.ARM_FLOOR then v = Health.ARM_FLOOR end
    return v
end

Health.TORSO = { 7, 8, 9, 10 }
Health.BASE = 0.8
local function injured(p)
    return p ~= nil and (p.sc ~= nil or p.cu ~= nil or p.dw ~= nil or p.bi ~= nil or p.bu ~= nil or p.fr ~= nil or p.bl ~= nil or p.gl ~= nil or p.bt ~= nil)
end
function Health.walkPace(rec, lift)
    local hp = rec.hp
    if hp == nil then return 1 end
    local v = Health.BASE + (lift or 0)
    for k = 1, #Health.TORSO do
        if injured(hp[Health.TORSO[k]]) then v = v - 0.1 end
    end
    v = v / Health.BASE
    if v < 0 then v = 0 end
    if v > 1 then v = 1 end
    return v
end
function Health.runPace(rec)
    local v = 1 - math.abs(Health.walkInjury(rec)) / 1.5
    if v < 0 then v = 0 end
    return v
end

Needs.minuteHook = function(rec, now)
    Health.advance(rec, now)
    if (rec.il ~= nil or rec.inf ~= nil) and Health.illTick ~= nil and Store.get(rec.id) ~= nil then HN.tryOnce("health.illTick", Health.illTick, rec, now) end
end

function Health.fall(rec, now, r, cause)
    r = r or roll
    local range = Health.ARMS
    local i = range[1] + r(range[2] - range[1] + 1)
    if r(2) == 0 then
        range = Health.LEGS
        i = range[1] + r(range[2] - range[1] + 1)
    end
    local nimble = Skills.level(rec, "Nimble") or 0
    if r(Health.TRIP_N + nimble) ~= 0 then return nil end
    local kind = "sc"
    if Health.has(rec, i, "sc") then kind = "dw" end
    Health.wound(rec, i, kind, now, r, cause or "a fall")
    return i, kind
end

local function hoursLeft(w, kind)
    local rate = Health.MEND[kind]
    if rate == nil then return nil end
    local left = w.t / (rate * Health.units() * 60)
    if left < 0 then left = 0 end
    return left
end

function Health.partText(rec, i, now)
    now = now or Health.now()
    local p = Health.part(rec, i)
    local bits = {}
    for k = 1, #Health.WOUNDS do
        local w = p[Health.WOUNDS[k][1]]
        if w ~= nil then
            local b = Health.WOUNDS[k][2]
            if type(w) == "table" and w.c ~= nil then b = b .. " from " .. w.c end
            local kind = Health.WOUNDS[k][1]
            local left = type(w) == "table" and w.t ~= nil and hoursLeft(w, kind) or nil
            if left ~= nil then
                local verb = "heals"
                if kind == "bl" then verb = "stops" end
                b = b .. " (" .. verb .. " in about " .. HN.round(left) .. " h)"
            end
            bits[#bits + 1] = b
        end
    end
    if p.wi ~= nil then bits[#bits + 1] = "gone bad (" .. HN.round(p.wi * 10) / 10 .. " of 10)" end
    if p.al ~= nil then bits[#bits + 1] = "disinfected" end
    if (p.ss or 0) >= 1 then bits[#bits + 1] = "strained (" .. HN.round(p.ss) .. " of 100)" end
    if p.sp ~= nil then bits[#bits + 1] = "in a splint" end
    if p.ba ~= nil then
        bits[#bits + 1] = (p.ba.l <= 0 and "a dirty " or "bandaged with ") .. tostring(p.ba.d)
    end
    local text = Health.PARTS[i].name .. " " .. HN.round(Health.partHealth(rec, i))
    if #bits > 0 then text = text .. ": " .. table.concat(bits, ", ") end
    return text
end

function Health.describe(rec, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local text = "Health " .. HN.round(Health.overall(rec, now))
    if rec.inf ~= nil then
        text = text .. ", infected (" .. HN.round(Health.sick(rec, now) * 100) .. " in 100 of the way)"
    end
    local how = HN.Ill ~= nil and HN.Ill.describe(rec, now) or nil
    if how ~= nil then text = text .. ", " .. how end
    if rec.hp == nil then return text .. ", no injuries" end
    local hurt = {}
    for i = 1, Health.N do
        if rec.hp[i] ~= nil then hurt[#hurt + 1] = Health.partText(rec, i, now) end
    end
    return text .. "; " .. table.concat(hurt, "; ")
end

function Health.list(rec, now)
    now = now or Health.now()
    Health.advance(rec, now)
    local out = {}
    for i = 1, Health.N do out[i] = Health.partText(rec, i, now) end
    return out
end

function Health.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "health test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "health test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "health test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function copy(trait) return { id = "healthTest", tr = { trait } } end
    local function seq(list)
        local k = 0
        return function(m) k = k + 1; local v = list[k] or 0; if v >= m then v = m - 1 end; return v end
    end
    step("the 17 parts, with the game's damage weights", function()
        local sum = 0
        for i = 1, Health.N do sum = sum + Health.PARTS[i].dmg end
        if Health.N ~= 17 or math.abs(sum - 5.05) > 0.001 then return Health.N .. " parts, weights " .. sum end
        return true
    end)
    step("unhurt: health 100, and nothing written down", function()
        local c = copy("none")
        if Health.overall(c) ~= 100 or c.hp ~= nil then return Health.overall(c) end
        return true
    end)
    step("the game's sum: neck at 50 costs 35, a hand at 50 costs 5", function()
        local c = copy("none")
        Health.setPartHealth(c, 10, 50)
        local a = Health.overall(c)
        Health.setPartHealth(c, 10, 100)
        Health.setPartHealth(c, 1, 50)
        local b = Health.overall(c)
        if math.abs(a - 65) > 0.001 or math.abs(b - 95) > 0.001 then return a .. ", " .. b end
        return true, "65 and 95"
    end)
    step("never below 0", function()
        local c = copy("none")
        for i = 1, Health.N do Health.setPartHealth(c, i, 0) end
        if Health.overall(c) ~= 0 then return Health.overall(c) end
        return true
    end)
    step("a trip: a scratch on an arm part, then a deep wound on the same part", function()
        local c = copy("none")
        local i, k = Health.fall(c, 0, seq({ 2, 1, 0, 0 }))
        local j, k2 = Health.fall(c, 0, seq({ 2, 1, 0, 0 }))
        if i ~= 3 or k ~= "sc" or j ~= 3 or k2 ~= "dw" then return tostring(i) .. tostring(k) .. tostring(j) .. tostring(k2) end
        return true, Health.describe(c, 0)
    end)
    step("a trip: half the time a leg part; most trips hurt nothing", function()
        local c = copy("none")
        local i = Health.fall(c, 0, seq({ 0, 0, 3, 0 }))
        local none = Health.fall(c, 0, seq({ 0, 1, 1 }))
        if i ~= 15 or none ~= nil then return tostring(i) .. ", " .. tostring(none) end
        return true
    end)
    step("healing times: scratch 7 to 15 h, Fast Healer 4 to 10, Slow Healer 15 to 25 (x Injury Severity)", function()
        local s = Health.severity()
        local lo = Health.healHours(copy("none"), "sc", function() return 0 end) / s
        local fast = Health.healHours(copy("base:fasthealer"), "sc", function() return 0 end) / s
        local slow = Health.healHours(copy("base:slowhealer"), "sc", function(m) return m end) / s
        if math.abs(lo - 7) > 0.01 or math.abs(fast - 4) > 0.01 or math.abs(slow - 25) > 0.01 then return lo .. ", " .. fast .. ", " .. slow end
        return true, "Injury Severity x" .. s
    end)
    step(Store.fullName(rec) .. "'s own health can be read", function()
        return true, Health.describe(rec)
    end)
    lines[#lines + 1] = "HEALTH TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Health
