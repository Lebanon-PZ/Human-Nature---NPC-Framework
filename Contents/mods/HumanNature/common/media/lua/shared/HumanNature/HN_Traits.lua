-- Human Nature: who a survivor is (needs-progression-plan.md, stage 2, v0.1.58).
--
-- Made once, when a survivor is made, the way a player is made at character
-- creation (CharacterCreationProfession.lua, read in the 42.23 game files):
--  1. A profession from the game's list. Which ones are common is one table
--     (Traits.COMMON: most people are not surgeons). Joe's call 1, 2026-12-18.
--  2. Points = the profession's points + the world's free points
--     (SandboxVars.CharacterFreePoints), less what the traits cost, less the
--     world's "bad traits give back less" setting (SandboxVars.NegativeTraitsPenalty:
--     1 none, 2 one point per 3 bad traits, 3 per 2, 4 all but the first). Never
--     below 0 at the end, as on the creation screen.
--  3. Traits drawn from the game's list as far as the points go. A trait that can't
--     go with one they have is skipped; traits that come with the profession are
--     free and taken first. Every trait is as likely as any other (Joe, 2026-12-18,
--     v0.1.59: "as randomized as possible"; this replaces "big traits rarer").
--     A good trait is drawn from all of them, not only the ones the points still
--     cover; one that doesn't fit is a miss, and after Traits.MISSES misses in a row
--     they stop. Before v0.1.59 only affordable ones were drawn, so the last point
--     always went on the one 1-point trait and Speed Demon was on 4 people in 5.
--     Traits from mods are drawn like any other, cost their points and give their
--     skill boosts (call 6).
--     v0.1.60, a soft lean to the job (Joe: "traits should follow a soft pattern on
--     the profession"): a trait that boosts a skill the job boosts is Traits.LEAN
--     times as likely (a police officer is more often a Marksman); one that lowers
--     such a skill is that much less likely (a fitness instructor is seldom Unfit).
--     Read from the game's own boost lists, so mod jobs and mod traits lean too.
--     Traits.JOB_LEAN adds a few the boost lists can't show (Brave for police).
--     Nothing is ruled out: every trait can still come up with every job.
--  4. Starting skills, by the game's own rule (IsoGameCharacter.applyTraits, 42.23
--     jar): Fitness and Strength start at 5; each boost from the profession and every
--     trait is added; the level is kept between 0 and 10; XP is set to that level's
--     total. The "knack" (how fast the skill is learned later) is the level, at most
--     3 (the game stores min(3, level) in the descriptor's XP boost map). Saved in
--     rec.kn; it is first used when XP gains come (stage 3).
--  5. Personality (Joe, 2026-12-18: two people with the same traits must still be
--     different people): six hidden numbers, 0 to 100, rolled so most people sit near
--     the middle: nerve, caution, kindness, trust, temper, ambition. Some traits nudge
--     them (Traits.NUDGE: Brave raises nerve). Nothing reads them yet: panic,
--     fighting, talk and groups will, through Traits.personality(rec, what).
--
-- Traits that follow Fitness and Strength (v0.1.62, the game's own rule,
-- XpUpdate.levelPerk): when either changes level, its four traits are taken away and
-- the one for the new level is given: Strength 0-1 Weak, 2-4 Feeble, 5 none, 6-8
-- Stout, 9-10 Strong; Fitness the same with Unfit, Out of Shape, Fit, Athletic. The
-- game also runs it while a new character's starting levels are set, so we do too.
-- Called by HN_Learn on a level change (rare) and once in makePerson.
--
-- Saved in the record: rec.prof (profession id), rec.tr (trait ids), rec.pts (the
-- points sum, for showing), rec.kn (knacks), rec.pe (personality), starting XP in
-- rec.sk. A record that has rec.prof is never made again.
--
-- Game facts (42.23 jar, javap):
--  * CharacterTraitDefinition.getTraits() and CharacterProfessionDefinition
--    .getProfessions() are static ArrayLists (the creation screen walks them).
--  * A definition: getType() (a CharacterTrait / CharacterProfession), getLabel() /
--    getUIName() (the name on screen), getCost(), getGrantedTraits() (ArrayList of
--    types), getXpBoosts() (HashMap Perk -> Integer). A trait also: isFree() (it only
--    comes with a profession), getMutuallyExclusiveTraits() (ArrayList of types).
--  * A type's toString() is its registry name, "base:brave"; Kahlua's tostring()
--    calls toString() on a Java object (KahluaUtil.tostring). A name not starting
--    with "base:" comes from a mod.
--  * transformIntoKahluaTable(map) turns a HashMap into a Lua table with the same
--    keys and values (values stay Java Integers: the game's own Lua calls
--    intValue() on them, and so do we).
--
-- Call rates:
--  * Traits.readLists: once per world load (OnGameStart, from HN_Runtime): the lists
--    can't change in play. About 10 game calls per trait and per profession.
--  * Traits.makePerson: once per survivor, ever (on spawn, or at load for a record
--    made before v0.1.58). Table math and ZombRand only, no other game call.
--  * Traits.has, Traits.personality: whenever asked; a short loop or a table read.
--  * Traits.describe: on command only (test window, console).
-- Nothing here runs on a timer or every frame.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Skills = require "HumanNature/HN_Skills"
local Dice = require "HumanNature/HN_Dice"

local Traits = {}
HN.Traits = Traits

Traits.list = {}         -- every trait: { id, name, cost, free, mod, excl = {id=true}, grants = {ids}, boosts = {skillId = n} }
Traits.byId = {}
Traits.profs = {}        -- every profession: { id, name, cost, mod, grants, boosts }
Traits.profById = {}
Traits.ready = false

-- How common each profession is, by the end of its id (the part after "base:").
-- Most people did ordinary jobs. A profession not named here (from a mod) gets
-- Traits.COMMON_OTHER. Only the ratios matter.
Traits.COMMON = {
    unemployed = 30, burgerflipper = 8, securityguard = 6, constructionworker = 6,
    repairman = 5, mechanics = 5, chef = 4, carpenter = 4, farmer = 4, electrician = 4,
    nurse = 4, fisherman = 3, lumberjack = 3, metalworker = 3, policeofficer = 3,
    tailor = 3, parkranger = 2, fireofficer = 2, doctor = 2, engineer = 2,
    fitnessinstructor = 2, burglar = 2, rancher = 2, veteran = 2, smither = 1,
}
Traits.COMMON_OTHER = 3

-- The lean to the job (v0.1.60). LEAN: how much more likely a trait that shares a
-- skill with the job is. JOB_LEAN: by job, then trait (ends of ids, lower case), for
-- traits with no skill boost to read; above 1 more likely, below 1 less.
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

-- Some people stop before every point is spent, as some players do. Joe, v0.1.61:
-- "randomized but slightly weighted to at least half": before half the points they
-- have to spend are spent, the chance to stop is much smaller.
Traits.STOP_CHANCE = 10        -- in 100, before each good trait, once half is spent
Traits.STOP_CHANCE_EARLY = 2   -- in 100, before each good trait, before that
-- Some people have a flaw or two whatever their points (a few in 100 each time).
Traits.FLAW_CHANCE = 30        -- in 100, asked again after each flaw taken
Traits.MISSES = 3              -- good traits drawn in a row that don't fit: they stop
Traits.MAX_DRAWS = 30          -- safety cap on every draw loop

-- Personality: the six numbers, and how traits nudge them (by the end of the trait
-- id, lower case). Small on purpose: the roll makes the person, a trait leans it.
Traits.PERSONALITY = { "nerve", "caution", "kindness", "trust", "temper", "ambition" }
-- (v0.2.107, interaction-plan.md P2; Joe, 2026-12-23: "YES") four more: how much they keep to
-- themselves, how hard their ties are to break, how they take a slight, how truthful they are.
-- Rolled from their id (HN_Dice), leaned a little by the job. loner is read by HN_Stance; the
-- other three wait for the stages that need them (P3, P7 to P9, dialogue).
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

---------------------------------------------------------------------------
-- Reading the game's lists (once per world load)
---------------------------------------------------------------------------

local function int(v)
    if type(v) == "number" then return v end
    return v:intValue()
end

local function isMod(id)
    return string.sub(id, 1, 5) ~= "base:"
end

-- The end of an id, lower case: "base:Brave" -> "brave".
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
    -- exclusion works both ways, whichever side the game wrote it on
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

---------------------------------------------------------------------------
-- Hooks: how likely a trait or a profession is
---------------------------------------------------------------------------

-- How likely a trait is to be drawn for someone with this job (prof may be nil).
-- 1 for most traits (Joe, v0.1.59: "as randomized as possible"); leaned softly
-- toward the job (v0.1.60). A hook: later systems or add-ons can lean it more.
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

-- A number in [0, 1) from the game's dice.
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

---------------------------------------------------------------------------
-- The points sum, as on the creation screen
---------------------------------------------------------------------------

-- How many points the bad traits fail to give back (NegativeTraitsPenalty).
function Traits.penalty(bad)
    local p = SandboxVars and SandboxVars.NegativeTraitsPenalty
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

-- A person being made: the profession, what is taken, and the sum.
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

-- Takes a trait and whatever traits it brings with it (as the creation screen does).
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

-- What a bad trait really gives back once the penalty is counted.
local function gain(pk, t)
    return -t.cost - (Traits.penalty(pk.bad + 1) - Traits.penalty(pk.bad))
end

-- good: every good trait they could still have, whatever it costs (a miss is decided
-- by the caller). Bad: only those that give points back once the penalty is counted.
local function candidates(pk, good)
    local out = {}
    for i = 1, #Traits.list do
        local t = Traits.list[i]
        if not t.free and not excluded(pk, t) then
            if good and t.cost > 0 then
                out[#out + 1] = t
            elseif not good and t.cost < 0 and gain(pk, t) > 0 then
                out[#out + 1] = t
            end
        end
    end
    return out
end

-- Draws the traits for a profession. Returns the pick (see newPick).
function Traits.draw(prof)
    local pk = newPick(prof)
    local function weight(t) return Traits.weight(t, prof) end
    -- 1. what comes with the profession, free
    for i = 1, #prof.grants do
        local t = Traits.byId[prof.grants[i]]
        if t ~= nil and not pk.taken[t.id] then take(pk, t) end
    end
    -- 2. in debt (a profession that costs points): flaws until the sum is 0 or more
    local n = 0
    while left(pk) < 0 and n < Traits.MAX_DRAWS do
        n = n + 1
        local t = pick(candidates(pk, false), weight)
        if t == nil then break end
        take(pk, t)
    end
    -- 3. a flaw or two anyway, now and then
    n = 0
    while ZombRand(100) < Traits.FLAW_CHANCE and n < Traits.MAX_DRAWS do
        n = n + 1
        local t = pick(candidates(pk, false), weight)
        if t == nil then break end
        take(pk, t)
    end
    -- 4. spend the points on good traits: any of them can come up; one that costs
    --    more than is left is a miss, and a few misses in a row end it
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

---------------------------------------------------------------------------
-- Making the person
---------------------------------------------------------------------------

-- Starting skill levels from the profession and the traits (the game's rule).
-- Returns { skillId = level } for every skill with a boost, plus Fitness and Strength.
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

-- 0 to 100, most people near 50: the mean of three rolls.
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

-- (v0.2.107) The four that came later, for somebody who has none: when they are made, and at
-- load for people from before. Twelve seeded rolls, once per person.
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

-- Once per survivor, ever. Returns true if the person was made now.
function Traits.makePerson(rec)
    if rec.prof ~= nil or not Traits.ready or #Traits.profs == 0 then return false end
    local prof = pick(Traits.profs, Traits.profWeight)
    local pk = Traits.draw(prof)
    rec.prof = prof.id
    rec.tr = pk.ids
    rec.pts = { p = prof.cost, f = Traits.freePoints(), s = pk.spent, o = Traits.penalty(pk.bad) }
    rec.pe = Traits.rollPersonality(pk.ids)
    Traits.morePersonality(rec)
    -- starting skills; XP already in the record (debug, older saves) is kept if higher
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
    Skills.forget(rec.id) -- levels are worked out again from the new XP
    -- the game sets Weak ... Strong and Unfit ... Athletic from the starting levels too
    -- (only for a skill whose costs can be read: an unreadable one reads as level 0)
    for _, sid in ipairs({ "Strength", "Fitness" }) do
        if Skills.costs(sid) ~= nil then Traits.follow(rec, sid, Skills.level(rec, sid)) end
    end
    HN.dlog(Store.fullName(rec) .. ": " .. prof.name .. "; " .. Traits.traitNames(rec) .. "; " .. Traits.pointsText(rec))
    return true
end

---------------------------------------------------------------------------
-- Traits that follow Fitness and Strength (see the header)
---------------------------------------------------------------------------

Traits.FOLLOW = {
    Strength = { { 0, 1, "base:weak" }, { 2, 4, "base:feeble" }, { 6, 8, "base:stout" }, { 9, 10, "base:strong" } },
    Fitness = { { 0, 1, "base:unfit" }, { 2, 4, "base:out of shape" }, { 6, 8, "base:fit" }, { 9, 10, "base:athletic" } },
}

-- Sets the trait that goes with this level. Returns the trait id gained (or nil) and
-- a list of those lost (empty if none), so the caller can say so.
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

---------------------------------------------------------------------------
-- Reading a person (whenever asked)
---------------------------------------------------------------------------

function Traits.has(rec, id)
    local tr = rec.tr
    if tr == nil then return false end
    for i = 1, #tr do
        if tr[i] == id then return true end
    end
    return false
end

-- 0 to 100 (50 when the person has none yet).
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

-- "8 + 0 free - 6 spent = 2 left" (and "- 1 for bad traits" when the world's
-- penalty took some).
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

-- Lines for the test window and the console. On command only.
function Traits.describe(rec)
    return {
        "Profession: " .. Traits.profName(rec),
        "Traits: " .. Traits.traitNames(rec),
        "Points: " .. Traits.pointsText(rec),
        "Personality: " .. Traits.personalityText(rec),
    }
end

---------------------------------------------------------------------------
-- One-click self-test (v0.1.72, on command only): draws Traits.TEST_PEOPLE scratch
-- people from this game's own lists (mods included), going through every
-- profession in turn, and checks each set is one the creation screen would allow.
-- Nobody real is changed. Returns lines; the last is the summary. Cost: up to a
-- few hundred thousand table reads, once per click.
---------------------------------------------------------------------------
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
