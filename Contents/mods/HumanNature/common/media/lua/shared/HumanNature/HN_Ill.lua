local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Sound = require "HumanNature/HN_Sound"
local Walk = require "HumanNature/HN_Walk"

local Ill = {}
HN.Ill = Ill

Moods.LINES.Sick = { 25, 50, 75, 90 }
Moods.EN.Sick = { "Queasy", "Nauseous", "Sick", "Fever" }

Ill.ON = true
Ill.FALLS = 0.001
Ill.GROWS = 0.001
Ill.EASES = 0.0015
Ill.TAKES = 0.0035
Ill.FEVER = 0.0165
Ill.WATER = 14 * 0.75
Ill.RAW = 15
Ill.UNLUCKY, Ill.LUCKY = 50, 20
Ill.CARRY = { 0, 1, 2, 3 }
Ill.LINE = { thirst = 0.70, hunger = 0.70 }
Ill.CARE = 0.1
Ill.GUT = { 0.25, 0.05 }
Ill.VAR = "HNSick"
Ill.PLAYED_VAR = "HNSickPlayed"
Ill.SHOW_MS = 60000
Ill.SHOW_N = 7
Ill.MS = { vomit = 2700, stomach = 4000, stomach2 = 3400, cough = 2900 }
Ill.seen = nil

Ill.roll = function(n) return ZombRand(n) end

local levels = {}

local function name(rec) return Store.fullName(rec) end

function Ill.run(p, f, u)
    while u > 0 and p > 0 do
        local k = math.floor(p / 10 + 0.5)
        local edge = k * 10 - 5
        if edge < 0 then edge = 0 end
        if p <= edge then
            k = k - 1
            edge = math.max(0, k * 10 - 5)
        end
        local d = (p - edge) / Ill.FALLS
        if d >= u then
            p, d = p - Ill.FALLS * u, u
        else
            p = edge
        end
        f = math.min(100, f + Ill.GROWS * (2 + k) * d)
        u = u - d
    end
    if u > 0 then f = math.max(0, f - Ill.EASES * u) end
    return p, f
end

function Ill.value(rec, now)
    local il = rec.il
    if il == nil then return 0, 0 end
    local dt = now - il.at
    if dt <= 0 then return il.p, il.f end
    return Ill.run(il.p, il.f, dt * Health.units())
end

function Ill.how(rec, now)
    if rec.il == nil and rec.inf == nil then return 0, 0 end
    now = now or Needs.now()
    local _, f = Ill.value(rec, now)
    local z = (Health.sick(rec, now) or 0) * 100
    if z > f then f = z end
    return f, Moods.level("Sick", f)
end
function Ill.level(rec, now)
    local _, lv = Ill.how(rec, now)
    return lv
end

Health.illHook = function(rec, t)
    local p, f = Ill.value(rec, t)
    local z = (Health.sick(rec, t) or 0) * 100
    local lv = Moods.level("Sick", math.max(f, z))
    local loss = 0
    if p > 10 and lv >= 1 then loss = Ill.TAKES * math.min(p / 10, 3) end
    if lv >= 4 and f > z then loss = loss + Ill.FEVER end
    return loss, lv
end

function Ill.read(item)
    return { hung = item:getHungChange(), age = item:getAge(), of = item:getOffAge(), om = item:getOffAgeMax(),
             raw = item:isbDangerousUncooked() and not item:isCooked() and not item:isBurnt(), egg = item:hasTag(ItemTag.EGG) }
end

function Ill.odds(rec, b)
    if b.om == nil or b.age == nil or b.age < b.om then return nil end
    local days = b.age - b.om
    if days == 0 then days = 1 end
    if days > 5 then days = 5 end
    local n = 100
    if b.om > b.of then n = math.floor(days / (b.om - b.of) * 100) end
    if Traits.has(rec, "base:irongut") then n = math.floor(n / 2) end
    if Traits.has(rec, "base:weakstomach") then n = n * 2 end
    return n
end

function Ill.inFood(rec, b, luck)
    if rec.inf ~= nil then return 0 end
    local v = 0
    if b.raw and not (b.egg and Traits.has(rec, "base:irongut")) then v = Ill.RAW end
    local odds = Ill.odds(rec, b)
    if odds ~= nil then
        local h = math.abs(b.hung or 0)
        if luck == nil then
            local o = math.min(100, odds) / 100
            v = v + h * (Ill.UNLUCKY * o + Ill.LUCKY * (1 - o))
        elseif luck < odds then v = v + h * Ill.UNLUCKY
        else v = v + h * Ill.LUCKY end
    end
    return v
end

function Ill.inWater(rec, litres)
    if Traits.has(rec, "base:irongut") then return 0 end
    local v = Ill.WATER * litres
    if Traits.has(rec, "base:weakstomach") then v = v * 1.2 end
    return v
end

function Ill.poison(rec, n, now)
    if n <= 0 or not Ill.ON then return end
    now = now or Needs.now()
    if rec.il ~= nil then Health.advance(rec, now) end
    if levels[rec.id] == nil then levels[rec.id] = Ill.level(rec, now) end
    local p, f = Ill.value(rec, now)
    rec.il = { at = now, p = math.min(100, p + n), f = f }
end

function Ill.eat(rec, b, now)
    local n = Ill.inFood(rec, b, Ill.odds(rec, b) ~= nil and Ill.roll(100) or 0)
    Ill.poison(rec, n, now)
    HN.dlog(name(rec) .. " has " .. HN.round(n) .. " more poison in them")
    return n
end
function Ill.drink(rec, litres, now)
    local n = Ill.inWater(rec, litres)
    Ill.poison(rec, n, now)
    HN.dlog(name(rec) .. " has " .. HN.round(n) .. " more poison in them")
    return n
end

function Ill.dares(rec, kind, now)
    if not Ill.ON or rec == nil or rec.nd == nil then return false end
    local line = Ill.LINE[kind] + Ill.CARE * (Traits.personality(rec, "caution") - 50) / 100
    if Traits.has(rec, "base:irongut") then line = line - Ill.GUT[1] end
    if Traits.has(rec, "base:weakstomach") then line = line + Ill.GUT[2] end
    return Needs.value(rec, kind, now or Needs.now()) >= line
end
Places.daresHook = function(rec, k) return Ill.dares(rec, k == "water" and "thirst" or "hunger") end
Places.riskHook = function(rec, item) return Ill.inFood(rec, Ill.read(item)) end

Ill.sudden = {}

function Ill.tick(rec, now)
    local _, lv = Ill.how(rec, now)
    local old = levels[rec.id]
    levels[rec.id] = lv
    if rec.il ~= nil then
        local p, f = Ill.value(rec, now)
        if p <= 0 and f <= 0 then rec.il = nil else rec.il = { at = now, p = p, f = f } end
    end
    if old == nil or lv == old then return end
    HN.log(name(rec) .. (lv > 0 and " is " .. Moods.name("Sick", lv) or " is no longer " .. Moods.name("Sick", old)))
    if lv > old and lv >= 2 and HN.RT.bodies[rec.id] ~= nil then Ill.sudden[rec.id] = true end
    Moods.tell(rec, "Sick", lv, old)
end
Health.illTick = function(rec, now) Ill.tick(rec, now) end

function Ill.describe(rec, now)
    now = now or Needs.now()
    local f, lv = Ill.how(rec, now)
    if f <= 0 and rec.il == nil then return nil end
    local p = Ill.value(rec, now)
    return (lv > 0 and Moods.name("Sick", lv) or "a little unwell") .. " (sickness " .. HN.round(f) .. ", poison " .. HN.round(p) .. ")"
end

function Ill.stopShow(st)
    local s = st.ill
    if s == nil or s.till == nil then return end
    s.till = nil
    if s.body:getCurrentSquare() == nil then return end
    HN.tryOnce("ill.stop", function()
        if Ill.seen ~= nil then Ill.seen[#Ill.seen + 1] = { id = s.id, move = s.move, played = s.body:getVariableBoolean(Ill.PLAYED_VAR) == true } end
        s.body:setVariable(Ill.VAR, "")
    end)
end

function Ill.start(body, rec, st, move, now)
    local s = st.ill
    s.body, s.id, s.move = body, rec.id, move
    local ok = HN.tryOnce("ill.show", function()
        body:setVariable(Ill.PLAYED_VAR, false)
        body:setVariable(Ill.VAR, move)
        return true
    end)
    if ok ~= true then return false end
    s.till = now + Ill.MS[move]
    if move == "vomit" then
        Sound.make(body, rec, st, "muffled", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
        HN.tryOnce("ill.sound", function() body:getEmitter():playSound((rec.female and "VoiceFemale" or "VoiceMale") .. "Vomit") end)
        HN.log(name(rec) .. " throws up")
    elseif move == "cough" then
        Sound.coughNow(body, rec, st, now, "muffled")
    end
    return true
end

function Ill.show(body, rec, st, now)
    local s = st.ill
    if s ~= nil and s.till ~= nil then
        if now < s.till then return true end
        Ill.stopShow(st)
        return false
    end
    if rec.il == nil and rec.inf == nil then return false end
    if s == nil or s.at == nil then
        s = { at = now + Ill.SHOW_MS }
        st.ill = s
    end
    local bad = Ill.sudden[rec.id] == true
    if now < s.at and not bad then return false end
    local g = st.goal
    if st.asleep or st.meal ~= nil or (g ~= nil and (g.lying ~= nil or g.useAt ~= nil)) then
        Ill.sudden[rec.id] = nil
        return false
    end
    if rec.goalX ~= nil and not bad then return false end
    s.at = now + Ill.SHOW_MS
    Ill.sudden[rec.id] = nil
    if Ill.level(rec) <= 0 then return false end
    if HN.Goals.zombieNear(st, now, body:getX(), body:getY()) then return false end
    local move = "vomit"
    if not bad then
        if Ill.roll(Ill.SHOW_N) ~= 0 then return false end
        move = Ill.roll(4) == 0 and "cough" or (Ill.roll(2) == 0 and "stomach" or "stomach2")
    end
    if rec.goalX ~= nil then
        if g == nil or not g.walking or rec.goalX ~= g.tx or rec.goalY ~= g.ty then return false end
        g.paused = true
        Walk.halt(body, rec)
    end
    return Ill.start(body, rec, st, move, now)
end

function Ill.reset()
    levels, Ill.sudden = {}, {}
end

return Ill
