local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Dice = require "HumanNature/HN_Dice"

local Traits = {}
HN.Traits = Traits

Traits.list = {}
Traits.byId = {}
Traits.profs = {}
Traits.profById = {}
Traits.ready = false

Traits.COMMON = {
    unemployed = 30, burgerflipper = 8, securityguard = 6, constructionworker = 6,
    repairman = 5, mechanics = 5, chef = 4, carpenter = 4, farmer = 4, electrician = 4,
    nurse = 4, fisherman = 3, lumberjack = 3, metalworker = 3, policeofficer = 3,
    tailor = 3, parkranger = 2, fireofficer = 2, doctor = 2, engineer = 2,
    fitnessinstructor = 2, burglar = 2, rancher = 2, veteran = 2, smither = 1,
}
Traits.COMMON_OTHER = 3

Traits.LEAN = 3
local BRAVE_JOB = { brave = 3, cowardly = 1 / 3, hemophobic = 1 / 3 }
Traits.JOB_LEAN = {
    policeofficer = BRAVE_JOB, fireofficer = BRAVE_JOB, securityguard = BRAVE_JOB,
    veteran = BRAVE_JOB, parkranger = BRAVE_JOB,
    doctor = { hemophobic = 1 / 6, fasthealer = 2 },
    nurse = { hemophobic = 1 / 6 },
    fitnessinstructor = { obese = 1 / 6, overweight = 1 / 3, smoker = 1 / 3 },
    burglar = { inconspicuous = 3, conspicuous = 1 / 3 },
}

Traits.STOP_CHANCE = 10
Traits.STOP_CHANCE_EARLY = 2
Traits.FLAW_CHANCE = 30
Traits.MISSES = 3
Traits.MAX_DRAWS = 30

Traits.PERSONALITY = { "nerve", "caution", "kindness", "trust", "temper", "ambition" }
Traits.PERSONALITY_MORE = { "loner", "loyalty", "pride", "honesty" }
Traits.JOB_NUDGE = {
    parkranger = { loner = 15 }, lumberjack = { loner = 10 }, fisherman = { loner = 10 },
    policeofficer = { honesty = 10, loyalty = 5 }, fireofficer = { loyalty = 10 }, veteran = { loyalty = 10, pride = 5 },
    burglar = { honesty = -20 },
}
Traits.NUDGE = {
    brave = { nerve = 20 },
    cowardly = { nerve = -20 },
    desensitized = { nerve = 25 },
    adrenalinejunkie = { nerve = 10, caution = -15 },
    agoraphobic = { nerve = -5 },
    claustrophobic = { nerve = -5 },
    hemophobic = { nerve = -10 },
    pacifist = { temper = -15, kindness = 10 },
    brawler = { temper = 15 },
    organized = { caution = 10 },
    disorganized = { caution = -10 },
    speeddemon = { caution = -15 },
    sundaydriver = { caution = 10 },
}

local function int(v)
    if type(v) == "number" then return v end
    return v:intValue()
end

local function isMod(id)
    return string.sub(id, 1, 5) ~= "base:"
end

function Traits.short(id)
    local s = tostring(id)
    local c = string.find(s, ":", 1, true)
    if c ~= nil then s = string.sub(s, c + 1) end
    return string.lower(s)
end

local function idList(arr)
    local out = {}
    if arr == nil then return out end
    for i = 0, arr:size() - 1 do out[#out + 1] = tostring(arr:get(i)) end
    return out
end

local function boostsOf(def)
    local out = {}
    local map = def:getXpBoosts()
    if map == nil then return out end
    local t = transformIntoKahluaTable(map)
    for perk, n in pairs(t) do
        out[tostring(perk:getId())] = int(n)
    end
    return out
end

function Traits.readLists()
    Traits.list, Traits.byId, Traits.profs, Traits.profById, Traits.ready = {}, {}, {}, {}, false
    local mods = 0
    local all = CharacterTraitDefinition.getTraits()
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        local t = {
            id = tostring(def:getType()),
            name = tostring(def:getLabel()),
            cost = int(def:getCost()),
            free = def:isFree() == true,
            grants = idList(def:getGrantedTraits()),
            boosts = boostsOf(def),
            excl = {},
        }
        t.mod = isMod(t.id)
        local ex = idList(def:getMutuallyExclusiveTraits())
        for j = 1, #ex do t.excl[ex[j]] = true end
        if Traits.byId[t.id] == nil then
            Traits.byId[t.id] = t
            Traits.list[#Traits.list + 1] = t
            if t.mod then mods = mods + 1 end
        end
    end
    for i = 1, #Traits.list do
        local t = Traits.list[i]
        for other, _ in pairs(t.excl) do
            local o = Traits.byId[other]
            if o ~= nil then o.excl[t.id] = true end
        end
    end
    local profs = CharacterProfessionDefinition.getProfessions()
    for i = 0, profs:size() - 1 do
        local def = profs:get(i)
        local p = {
            id = tostring(def:getType()),
            name = tostring(def:getUIName()),
            cost = int(def:getCost()),
            grants = idList(def:getGrantedTraits()),
            boosts = boostsOf(def),
        }
        p.mod = isMod(p.id)
        if Traits.profById[p.id] == nil then
            Traits.profById[p.id] = p
            Traits.profs[#Traits.profs + 1] = p
            if p.mod then mods = mods + 1 end
        end
    end
    Traits.ready = true
    HN.log(#Traits.list .. " traits and " .. #Traits.profs .. " professions found (" .. mods .. " from mods)")
    return #Traits.list, #Traits.profs
end

function Traits.weight(t, prof)
    if prof == nil then return 1 end
    local w = 1
    local up, down = false, false
    for skill, v in pairs(t.boosts) do
        local pv = prof.boosts[skill]
        if pv ~= nil and pv > 0 then
            if v > 0 then up = true elseif v < 0 then down = true end
        end
    end
    if up then w = w * Traits.LEAN end
    if down then w = w / Traits.LEAN end
    local hand = Traits.JOB_LEAN[Traits.short(prof.id)]
    if hand ~= nil then
        local f = hand[Traits.short(t.id)]
        if f ~= nil then w = w * f end
    end
    return w
end

function Traits.profWeight(p)
    local w = Traits.COMMON[Traits.short(p.id)]
    if w == nil then return Traits.COMMON_OTHER end
    return w
end

local function roll()
    return ZombRand(1000000) / 1000000
end

local function pick(items, weightFn)
    local total = 0
    for i = 1, #items do total = total + weightFn(items[i]) end
    if total <= 0 then return nil end
    local r = roll() * total
    for i = 1, #items do
        r = r - weightFn(items[i])
        if r < 0 then return items[i] end
    end
    return items[#items]
end

function Traits.penalty(bad, p)
    if p == nil then p = SandboxVars and SandboxVars.NegativeTraitsPenalty end
    if p == nil or p == 1 or bad <= 0 then return 0 end
    if p == 2 then return math.floor(bad / 3) end
    if p == 3 then return math.floor(bad / 2) end
    if p == 4 then return bad - 1 end
    return 0
end

function Traits.freePoints()
    local f = SandboxVars and SandboxVars.CharacterFreePoints
    if type(f) ~= "number" then return 0 end
    return f
end

local function newPick(prof)
    return { prof = prof, taken = {}, ids = {}, spent = 0, bad = 0, start = prof.cost + Traits.freePoints() }
end

local function left(pk)
    return pk.start - pk.spent - Traits.penalty(pk.bad)
end

local function excluded(pk, t)
    if pk.taken[t.id] then return true end
    for id, _ in pairs(t.excl) do
        if pk.taken[id] then return true end
    end
    return false
end

local function take(pk, t)
    pk.taken[t.id] = true
    pk.ids[#pk.ids + 1] = t.id
    pk.spent = pk.spent + t.cost
    if t.cost < 0 then pk.bad = pk.bad + 1 end
    for i = 1, #t.grants do
        local g = Traits.byId[t.grants[i]]
        if g ~= nil and not pk.taken[g.id] then take(pk, g) end
    end
end

local function gain(pk, t, pen)
    return -t.cost - (Traits.penalty(pk.bad + 1, pen) - Traits.penalty(pk.bad, pen))
end

local function candidates(pk, good, pen)
    local out = {}
    for i = 1, #Traits.list do
        local t = Traits.list[i]
        if not t.free and not excluded(pk, t) then
            if good and t.cost > 0 then
                out[#out + 1] = t
            elseif not good and t.cost < 0 and gain(pk, t, pen) > 0 then
                out[#out + 1] = t
            end
        end
    end
    return out
end

function Traits.draw(prof)
    local pk = newPick(prof)
    local function weight(t) return Traits.weight(t, prof) end
    for i = 1, #prof.grants do
        local t = Traits.byId[prof.grants[i]]
        if t ~= nil and not pk.taken[t.id] then take(pk, t) end
    end
    local n = 0
    while left(pk) < 0 and n < Traits.MAX_DRAWS do
        n = n + 1
        local t = pick(candidates(pk, false), weight)
        if t == nil then break end
        take(pk, t)
    end
    n = 0
    while ZombRand(100) < Traits.FLAW_CHANCE and n < Traits.MAX_DRAWS do
        n = n + 1
        local t = pick(candidates(pk, false), weight)
        if t == nil then break end
        take(pk, t)
    end
    n = 0
    local misses = 0
    local budget = left(pk)
    while left(pk) > 0 and n < Traits.MAX_DRAWS do
        n = n + 1
        local stop = Traits.STOP_CHANCE
        if left(pk) * 2 > budget then stop = Traits.STOP_CHANCE_EARLY end
        if ZombRand(100) < stop then break end
        local t = pick(candidates(pk, true), weight)
        if t == nil then break end
        if t.cost <= left(pk) then
            take(pk, t)
            misses = 0
        else
            misses = misses + 1
            if misses >= Traits.MISSES then break end
        end
    end
    return pk
end

function Traits.drawJob() return pick(Traits.profs, Traits.profWeight) end
function Traits.choose(prof, ids)
    local pk, no = newPick(prof), {}
    for i = 1, #prof.grants do
        local t = Traits.byId[prof.grants[i]]
        if t ~= nil and not pk.taken[t.id] then take(pk, t) end
    end
    for i = 1, #ids do
        local t = Traits.byId[ids[i]]
        if t == nil then no[#no + 1] = { ids[i], "gone" }
        elseif not pk.taken[t.id] then
            if t.free or excluded(pk, t) then no[#no + 1] = { t.id, "clash" } else take(pk, t) end
        end
    end
    return pk, no
end
function Traits.over(pk, free, pen)
    return pk.prof.cost + (free or Traits.freePoints()) - pk.spent - Traits.penalty(pk.bad, pen)
end
function Traits.fits(pk, t, free, pen)
    if t.free or excluded(pk, t) then return false, "clash" end
    if t.cost > 0 and t.cost > Traits.over(pk, free, pen) then return false, "points" end
    return true
end
function Traits.firstOff(costs, short)
    local n = #costs
    if n == 0 then return nil end
    local best = nil
    for i = n, math.floor(n / 2) + 1, -1 do
        if costs[i] >= short and (best == nil or costs[i] < costs[best]) then best = i end
    end
    return best or n
end
function Traits.settle(prof, ids, free, pen)
    local gone, off, on, own = {}, {}, {}, {}
    for i = 1, #prof.grants do own[prof.grants[i]] = true end
    local function now()
        local keep = {}
        for i = 1, #ids do if not gone[ids[i]] then keep[#keep + 1] = ids[i] end end
        return Traits.choose(prof, keep)
    end
    local pk = now()
    while Traits.over(pk, free, pen) < 0 do
        local which, costs = {}, {}
        for i = 1, #ids do
            local t = Traits.byId[ids[i]]
            if t ~= nil and t.cost > 0 and not own[t.id] and not gone[t.id] and pk.taken[t.id] then which[#which + 1], costs[#costs + 1] = t.id, t.cost end
        end
        local i = Traits.firstOff(costs, -Traits.over(pk, free, pen))
        if i == nil then break end
        gone[which[i]] = true
        pk = now()
    end
    for i = 1, #ids do
        if gone[ids[i]] then
            gone[ids[i]] = nil
            local back = now()
            if Traits.over(back, free, pen) >= 0 then pk = back else gone[ids[i]] = true off[#off + 1] = ids[i] end
        end
    end
    for _ = 1, Traits.MAX_DRAWS do
        local short = -Traits.over(pk, free, pen)
        if short <= 0 then break end
        local best, g = nil, nil
        local list = candidates(pk, false, pen)
        for i = 1, #list do
            local v = gain(pk, list[i], pen)
            if best == nil or (v <= short and (g > short or v > g)) or (v > short and g > short and v < g) then best, g = list[i], v end
        end
        if best == nil then break end
        take(pk, best)
        on[#on + 1] = best.id
    end
    return pk, off, on, math.max(0, -Traits.over(pk, free, pen))
end

function Traits.startLevels(prof, traitIds)
    local sum = { Fitness = 5, Strength = 5 }
    local function add(boosts)
        for id, v in pairs(boosts) do sum[id] = (sum[id] or 0) + v end
    end
    for i = 1, #traitIds do
        local t = Traits.byId[traitIds[i]]
        if t ~= nil then add(t.boosts) end
    end
    if prof ~= nil then add(prof.boosts) end
    for id, v in pairs(sum) do
        if v < 0 then v = 0 end
        if v > Skills.MAX_LEVEL then v = Skills.MAX_LEVEL end
        sum[id] = v
    end
    return sum
end

local function rollTrait()
    return math.floor((ZombRand(101) + ZombRand(101) + ZombRand(101)) / 3 + 0.5)
end

function Traits.rollPersonality(traitIds)
    local pe = {}
    for i = 1, #Traits.PERSONALITY do pe[Traits.PERSONALITY[i]] = rollTrait() end
    for i = 1, #traitIds do
        local nudge = Traits.NUDGE[Traits.short(traitIds[i])]
        if nudge ~= nil then
            for what, d in pairs(nudge) do
                if pe[what] ~= nil then pe[what] = pe[what] + d end
            end
        end
    end
    for what, v in pairs(pe) do
        if v < 0 then pe[what] = 0 elseif v > 100 then pe[what] = 100 end
    end
    return pe
end

function Traits.morePersonality(rec)
    if rec.pe == nil then rec.pe = {} end
    local nudge = rec.prof ~= nil and Traits.JOB_NUDGE[Traits.short(rec.prof)] or nil
    for i = 1, #Traits.PERSONALITY_MORE do
        local what = Traits.PERSONALITY_MORE[i]
        if rec.pe[what] == nil then
            local v = 0
            for k = 0, 2 do v = v + Dice.range(0, 100, Dice.for01(rec, "pe." .. what, k)) end
            v = math.floor(v / 3 + 0.5) + (nudge ~= nil and nudge[what] or 0)
            if v < 0 then v = 0 elseif v > 100 then v = 100 end
            rec.pe[what] = v
        end
    end
end

function Traits.makePerson(rec, pk)
    if rec.prof ~= nil or not Traits.ready or #Traits.profs == 0 then return false end
    local prof = pk ~= nil and pk.prof or pick(Traits.profs, Traits.profWeight)
    pk = pk or Traits.draw(prof)
    rec.prof = prof.id
    rec.tr = pk.ids
    rec.pts = { p = prof.cost, f = Traits.freePoints(), s = pk.spent, o = Traits.penalty(pk.bad) }
    rec.pe = Traits.rollPersonality(pk.ids)
    Traits.morePersonality(rec)
    rec.kn = {}
    local start = Traits.startLevels(prof, pk.ids)
    if rec.sk == nil then rec.sk = {} end
    for id, lv in pairs(start) do
        local cost = Skills.costs(id)
        if cost ~= nil then
            if lv > 0 then
                local xp = cost[lv]
                if (rec.sk[id] or 0) < xp then rec.sk[id] = xp end
                if lv > 3 then rec.kn[id] = 3 else rec.kn[id] = lv end
            end
        end
    end
    Skills.forget(rec.id)
    for _, sid in ipairs({ "Strength", "Fitness" }) do
        if Skills.costs(sid) ~= nil then Traits.follow(rec, sid, Skills.level(rec, sid)) end
    end
    HN.dlog(Store.fullName(rec) .. ": " .. prof.name .. "; " .. Traits.traitNames(rec) .. "; " .. Traits.pointsText(rec))
    return true
end

Traits.FOLLOW = {
    Strength = { { 0, 1, "base:weak" }, { 2, 4, "base:feeble" }, { 6, 8, "base:stout" }, { 9, 10, "base:strong" } },
    Fitness = { { 0, 1, "base:unfit" }, { 2, 4, "base:out of shape" }, { 6, 8, "base:fit" }, { 9, 10, "base:athletic" } },
}

function Traits.follow(rec, skillId, level)
    local rules = Traits.FOLLOW[skillId]
    if rules == nil then return nil, {} end
    if rec.tr == nil then rec.tr = {} end
    local want = nil
    for i = 1, #rules do
        if level >= rules[i][1] and level <= rules[i][2] then want = rules[i][3] end
    end
    local lost, keep, had = {}, {}, false
    for i = 1, #rec.tr do
        local id = rec.tr[i]
        local mine = false
        for j = 1, #rules do if rules[j][3] == id then mine = true end end
        if mine and id ~= want then
            lost[#lost + 1] = id
        else
            keep[#keep + 1] = id
            if id == want then had = true end
        end
    end
    local gained = nil
    if want ~= nil and not had then
        keep[#keep + 1] = want
        gained = want
    end
    rec.tr = keep
    return gained, lost
end

function Traits.nameOf(id)
    local t = Traits.byId[id]
    if t ~= nil then return t.name end
    return tostring(id)
end

function Traits.has(rec, id)
    local tr = rec.tr
    if tr == nil then return false end
    for i = 1, #tr do
        if tr[i] == id then return true end
    end
    return false
end

function Traits.personality(rec, what)
    local pe = rec.pe
    if pe == nil or pe[what] == nil then return 50 end
    return pe[what]
end

function Traits.profName(rec)
    local p = Traits.profById[rec.prof or ""]
    if p ~= nil then return p.name end
    if rec.prof == nil then return "no profession yet" end
    return tostring(rec.prof) .. " (not in this game)"
end

function Traits.traitNames(rec)
    local tr = rec.tr
    if tr == nil or #tr == 0 then return "no traits" end
    local names = {}
    for i = 1, #tr do
        local t = Traits.byId[tr[i]]
        if t ~= nil then names[#names + 1] = t.name else names[#names + 1] = tostring(tr[i]) end
    end
    return table.concat(names, ", ")
end

function Traits.pointsText(rec)
    local s = rec.pts
    if s == nil then return "no points sum" end
    local t = s.p .. " + " .. s.f .. " free - " .. s.s .. " spent"
    if s.o > 0 then t = t .. " - " .. s.o .. " for bad traits" end
    return t .. " = " .. (s.p + s.f - s.s - s.o) .. " left"
end

function Traits.personalityText(rec)
    local parts = {}
    for i = 1, #Traits.PERSONALITY do
        local w = Traits.PERSONALITY[i]
        parts[#parts + 1] = w .. " " .. Traits.personality(rec, w)
    end
    for i = 1, #Traits.PERSONALITY_MORE do
        local w = Traits.PERSONALITY_MORE[i]
        parts[#parts + 1] = w .. " " .. Traits.personality(rec, w)
    end
    return table.concat(parts, ", ")
end

function Traits.describe(rec)
    return {
        "Profession: " .. Traits.profName(rec),
        "Traits: " .. Traits.traitNames(rec),
        "Points: " .. Traits.pointsText(rec),
        "Personality: " .. Traits.personalityText(rec),
    }
end

Traits.TEST_PEOPLE = 100

function Traits.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "who test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "who test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "who test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local picks = {}
    step("the game's trait and profession lists were read", function()
        if not Traits.ready or #Traits.list == 0 or #Traits.profs == 0 then
            return #Traits.list .. " traits, " .. #Traits.profs .. " professions"
        end
        local mods = 0
        for i = 1, #Traits.list do if Traits.list[i].mod then mods = mods + 1 end end
        for i = 1, #Traits.profs do if Traits.profs[i].mod then mods = mods + 1 end end
        return true, #Traits.list .. " traits, " .. #Traits.profs .. " professions, " .. mods .. " of them from mods"
    end)
    step(Traits.TEST_PEOPLE .. " people drawn, every profession in turn", function()
        if #Traits.profs == 0 then return "no professions" end
        for i = 1, Traits.TEST_PEOPLE do
            local prof = Traits.profs[(i - 1) % #Traits.profs + 1]
            picks[#picks + 1] = Traits.draw(prof)
        end
        return true
    end)
    step("points: nobody spends more than they have (as on the creation screen)", function()
        if #picks == 0 then return "nobody drawn" end
        for i = 1, #picks do
            local pk = picks[i]
            local left = pk.start - pk.spent - Traits.penalty(pk.bad)
            if left < 0 then return pk.prof.name .. ": " .. left .. " points left with " .. table.concat(pk.ids, ", ") end
        end
        return true
    end)
    step("no trait twice, no two that rule each other out", function()
        if #picks == 0 then return "nobody drawn" end
        for i = 1, #picks do
            local seen = {}
            local ids = picks[i].ids
            for j = 1, #ids do
                if seen[ids[j]] then return "twice: " .. ids[j] end
                seen[ids[j]] = true
            end
            for j = 1, #ids do
                local t = Traits.byId[ids[j]]
                if t ~= nil then
                    for other, _ in pairs(t.excl) do
                        if seen[other] then return ids[j] .. " with " .. other end
                    end
                end
            end
        end
        return true
    end)
    step("what a profession or trait brings with it is always there; free traits only that way", function()
        if #picks == 0 then return "nobody drawn" end
        for i = 1, #picks do
            local pk = picks[i]
            local has, given = {}, {}
            for j = 1, #pk.ids do has[pk.ids[j]] = true end
            for j = 1, #pk.prof.grants do
                local g = pk.prof.grants[j]
                if Traits.byId[g] ~= nil and not has[g] then return pk.prof.name .. " without " .. g end
                given[g] = true
            end
            for j = 1, #pk.ids do
                local t = Traits.byId[pk.ids[j]]
                if t ~= nil then for k = 1, #t.grants do given[t.grants[k]] = true end end
            end
            for j = 1, #pk.ids do
                local t = Traits.byId[pk.ids[j]]
                if t ~= nil and t.free and not given[t.id] then return "free trait " .. t.id .. " drawn by itself" end
            end
        end
        return true
    end)
    step("people come out different: most trait lists are unlike any other", function()
        if #picks == 0 then return "nobody drawn" end
        local sets, distinct = {}, 0
        for i = 1, #picks do
            local ids = {}
            for j = 1, #picks[i].ids do ids[j] = picks[i].ids[j] end
            table.sort(ids)
            local key = picks[i].prof.id .. ":" .. table.concat(ids, ",")
            if not sets[key] then sets[key] = true; distinct = distinct + 1 end
        end
        if distinct * 2 < #picks then return distinct .. " different of " .. #picks end
        return true, distinct .. " different of " .. #picks
    end)
    step(Store.fullName(rec) .. " has a profession and traits", function()
        if rec.prof == nil then return "no profession" end
        return true, Traits.profName(rec) .. "; " .. Traits.traitNames(rec) .. "; " .. Traits.pointsText(rec)
    end)
    lines[#lines + 1] = "WHO TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Traits
