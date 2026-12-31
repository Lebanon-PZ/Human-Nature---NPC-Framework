local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Needs = require "HumanNature/HN_Needs"
local Roads = require "HumanNature/HN_Roads"
local News = require "HumanNature/HN_News"
local Clear = require "HumanNature/HN_Clear"

local Happen = {}
HN.Happen = Happen

Happen.ON = true
Happen.RISK = 0.05
Happen.EXPOSE = { road = 1, rough = 0.7, house = 0.5, inside = 0.15, home = 0.08 }
Happen.CROWD = 8
Happen.EACH = 0.9
Happen.RUN = 0.6
Happen.CAUGHT = 0.12
Happen.AREA = 128
Happen.COOL = 2 * 1440
Happen.SHOT, Happen.DEATH, Happen.FIGHT = 0.35, 0.25, 0.04
Happen.HOT = 0.6
Happen.FALL = 0.004
Happen.riskHook, Happen.heatHook = nil, nil
Happen.rollHook = nil
Happen.count = { met = 0, away = 0, ran = 0, caught = 0, stood = 0, won = 0, hurt = 0, dragged = 0, falls = 0 }

local floor, max, min = math.floor, math.max, math.min
local function roll()
    if Happen.rollHook ~= nil then return Happen.rollHook() end
    return ZombRand(10000) / 10000
end
local function r100() return roll() * 100 end
local function rN(n) return floor(roll() * n) end
local function pe(rec, k) return Traits.personality(rec, k) end
local function name(rec) return Store.fullName(rec) .. " (far away)" end
local WORD = { sc = "scratch", cu = "cut", bi = "bite", dw = "deep wound" }

local function key(x, y) return floor(x / Happen.AREA) * 4096 + floor(y / Happen.AREA) end
function Happen.heat(x, y, now)
    local t = Store.houses("heat")
    local e = t[key(x, y)]
    if e == nil then return 0 end
    local v = e.v * 0.5 ^ (max(0, (now or Health.now()) - e.at) / Happen.COOL)
    if v < 0.02 then
        t[key(x, y)] = nil
        return 0
    end
    return v
end
function Happen.warm(x, y, by, now)
    now = now or Health.now()
    local t, k = Store.houses("heat"), key(x, y)
    t[k] = { v = Happen.heat(x, y, now) + by, at = floor(now) }
    if Happen.heatHook ~= nil then HN.tryOnce("happen.heatHook", Happen.heatHook, x, y, by) end
    Clear.noise(x, y, by, now)
end
function Happen.tidy(now)
    local t = Store.houses("heat")
    local cold = {}
    for k, e in pairs(t) do
        if e.v * 0.5 ^ (max(0, now - e.at) / Happen.COOL) < 0.02 then cold[#cold + 1] = k end
    end
    for i = 1, #cold do t[cold[i]] = nil end
    Clear.tidy(now)
end
function Happen.thick(x, y, now)
    return Roads.dead(x, y) * (1 - Clear.share(x, y, now)) + Happen.heat(x, y, now)
end

function Happen.might(rec)
    local wd, gun = 0, false
    Carry.best(rec, function(x)
        if x.wd ~= nil and x.wd > wd then wd = x.wd end
        if x.g then gun = true end
        return nil
    end)
    local m = 1 + wd * 0.8 + (gun and 1.5 or 0)
    m = m + ((Skills.level(rec, "Strength") or 5) - 5) * 0.1 + ((Skills.level(rec, "Fitness") or 5) - 5) * 0.05
    m = m * (0.4 + 0.6 * Health.overall(rec) / 100)
    if Needs.level(rec, "fatigue") >= 3 then m = m * 0.7 end
    return max(0.3, m), gun
end
function Happen.care(rec, n)
    local c = 0.55 + (pe(rec, "caution") - 50) / 200 + ((Skills.level(rec, "Sneak") or 0) + (Skills.level(rec, "Lightfoot") or 0)) * 0.02 - (n - 1) * 0.03
    return max(0.1, min(0.9, c))
end

local LEVEL = { 3, 6, 10 }
local function sees(rec, x, y, n)
    local lv = n >= LEVEL[3] and 3 or n >= LEVEL[2] and 2 or n >= LEVEL[1] and 1 or nil
    if lv ~= nil then News.note(rec, "thick", x, y, { n = lv }) end
end
local function wound(rec, on, now, cause)
    local kind = HN.Fight ~= nil and HN.Fight.biteWound(rec, min(3, on), 2, nil, r100) or "sc"
    if kind == nil or HN.Armor ~= nil and HN.Armor.stops(rec, kind) then return nil end
    local part = Health.hitPart(rN)
    Health.wound(rec, part, kind, now, rN, cause)
    Health.zombieWound(rec, kind, now, rN)
    if HN.Moment ~= nil then HN.Moment.note(rec, "fought") end
    return kind
end

function Happen.meetDead(rec, x, y, n, now)
    local c = Happen.count
    c.met = c.met + 1
    if roll() < Happen.care(rec, n) then
        c.away = c.away + 1
        sees(rec, x, y, n)
        return "away"
    end
    sees(rec, x, y, n)
    if HN.Mood ~= nil then HN.Mood.strain(rec, 4 + n) end
    local might, gun = Happen.might(rec)
    local stands = n * Happen.EACH < might * Happen.RUN * (0.6 + pe(rec, "nerve") / 125)
    if not stands then
        c.ran = c.ran + 1
        local slow = 1 - Health.walkPace(rec) * max(0.4, 1 - math.abs(Health.walkInjury(rec)) / 3) + max(0, Carry.load(rec) / max(1, Carry.limit(rec)) - 0.6)
        if roll() < Happen.CAUGHT * (1 + slow * 4) * min(2, n / 3) then
            c.caught = c.caught + 1
            local kind = wound(rec, 1, now, "the dead, running from them")
            if kind ~= nil then HN.log(name(rec) .. " runs from " .. n .. " of the dead and is caught: " .. (WORD[kind] or "wound")) end
            return "caught"
        end
        return "ran"
    end
    c.stood = c.stood + 1
    Happen.warm(x, y, n * Happen.FIGHT + (gun and Happen.SHOT or 0), now)
    if roll() < might / (might + n * Happen.EACH) then
        c.won = c.won + 1
        if HN.Moment ~= nil then HN.Moment.note(rec, "killed") end
        HN.dlog(name(rec) .. " puts down " .. n .. " of the dead")
        Clear.won(rec, x, y, n, now)
        return "won"
    end
    local on = min(n, 1 + rN(max(1, floor(n / 2))))
    local strength, _, drags = 2, nil, true
    if HN.Fight ~= nil then strength, _, drags = HN.Fight.lore() end
    local drag = HN.Fight ~= nil and HN.Fight.DRAG[strength] or 3
    if drags and on >= drag then
        c.dragged = c.dragged + 1
        Happen.warm(x, y, Happen.DEATH, now)
        HN.log(name(rec) .. " is dragged down by " .. on .. " of the dead")
        if Health.onZero ~= nil then Health.onZero(rec, "dragged down by zombies") end
        return "dragged"
    end
    c.hurt = c.hurt + 1
    Clear.won(rec, x, y, floor(n * Clear.HURT), now)
    local kind = wound(rec, on, now, "the dead")
    HN.log(name(rec) .. " fights " .. n .. " of the dead" .. (kind ~= nil and " and comes out of it with a " .. (WORD[kind] or "wound") or " and gets away with it"))
    return "hurt"
end

function Happen.hour(rec, where, now)
    if not Happen.ON or rec.x == nil then return nil end
    local thick = Happen.thick(rec.x, rec.y, now)
    if thick <= 0 then return nil end
    local risk = Happen.RISK * thick * (Happen.EXPOSE[where] or 1) * (1.45 - Happen.care(rec, 1))
    if Happen.riskHook ~= nil then risk = HN.tryOnce("happen.riskHook", Happen.riskHook, rec, rec.x, rec.y, risk) or risk end
    if roll() >= risk then return nil end
    local r = roll()
    local n = 1 + floor(min(2, thick) * Happen.CROWD * r * r)
    return Happen.meetDead(rec, rec.x, rec.y, n, now), n
end

function Happen.walked(rec, now, night)
    if not Happen.ON then return nil end
    local chance = Happen.FALL * (1 + Needs.level(rec, "fatigue")) * (night and 2.5 or 1)
        * (1 + max(0, Carry.load(rec) / max(1, Carry.limit(rec)) - 0.5) * 2)
    if roll() >= chance then return nil end
    Happen.count.falls = Happen.count.falls + 1
    local part, kind = Health.fall(rec, now, rN, "a fall on the road")
    if part ~= nil then HN.log(name(rec) .. " falls on the road: " .. (WORD[kind] or "wound")) end
    return kind
end

return Happen
