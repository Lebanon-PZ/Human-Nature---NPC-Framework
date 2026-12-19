-- Human Nature: skills (needs-progression-plan.md, stage 1, v0.1.56).
--
-- Survivors have every skill a player has, skills added by other mods included.
--  * The list comes from the game when a world starts: PerkFactory.PerkList, walked
--    the way the game's own skills window walks it (ISCharacterInfo.lua, loadPerk).
--    An entry whose parent is Perks.None is a group heading (Combat, Crafting ...),
--    not a skill. We keep no list of our own.
--  * A survivor's record holds XP per skill and nothing else: rec.sk = { Woodwork = 75 }.
--    A skill with no XP has no entry. The level is worked out from the XP with the
--    game's own costs, so a survivor's Carpentry 3 is the same thing as a player's.
--  * A skill in the record that the game no longer lists (its mod was removed) keeps
--    its XP untouched. It is ignored: level 0, no XP added. If the mod comes back, so
--    does the skill.
--  * One door out: Skills.level(rec, id), 0 to 10. One door in: Skills.add(rec, id,
--    xp, why). Stage 1 adds XP as given: no knacks, no world XP setting, no traits
--    yet (stage 2 and 3). Nothing gives XP by itself yet either (stage 3).
--  * A level-up writes one console line (debug on): "<name> is now Carpentry 2", and
--    tells anyone who asked (Skills.listen).
--
-- Game facts (42.23 jar, read with javap):
--  * PerkFactory.PerkList is a public static ArrayList of PerkFactory$Perk (the
--    game's own Lua reads it the same way). PerkFactory.init puts the skills and the
--    group headings in it; Perks.None and Perks.MAX are not in it.
--  * Perk: getId() (fixed name, "Woodwork"), getName() (the name on screen),
--    getParent(), isPassiv() (Fitness, Strength), isCustom() (set by
--    CustomPerks.init for a skill a mod adds), getTotalXpForLevel(n).
--  * getTotalXpForLevel(n) is the sum of the costs of levels 1 to n: the total XP at
--    which level n is reached. The player's XP code works the same way: it caps XP
--    at getTotalXpForLevel(10), levels up when XP reaches getTotalXpForLevel(level + 1),
--    and setXPToLevel(perk, n) sets XP to getTotalXpForLevel(n)
--    (IsoGameCharacter$XP.AddXP and setXPToLevel).
--
-- Review, v0.1.57: with some 300 mods in a game, one mod's skill must not be able to
-- break the others, and nothing that is not a real number may reach the save.
--  * The list is read one entry at a time, each on its own: an entry that throws is
--    left out and counted, and the rest are still read.
--  * Level costs are checked: ten real numbers, each above 0 and above the one
--    before. Anything else (a call that throws, costs of 0, costs that go down) and
--    that one skill is level 0 and takes no XP, with one console line naming it.
--    Costs of 0 would otherwise have made everyone level 10 in it.
--  * Each skill has its own "costs can't be read" mark. Before, the first skill
--    that failed switched cost reading off for every skill used after it.
--  * XP that is not a real number (0/0 from a sum gone wrong, in a later system) adds
--    nothing. XP in a save that is not a real number, or is below 0, reads as 0.
--
-- Call rates:
--  * Skills.readList: once per world load (OnGameStart, from HN_Runtime), because the
--    list can't change in play. 4 to 6 game calls per entry in the list.
--  * A skill's costs: read the first time that skill is used in a session, then kept.
--    10 game calls per skill, once. Most skills are never used in a session.
--  * Skills.level: whenever anything asks. A table read after the first ask for that
--    survivor and skill (the first ask is a short loop over the 10 costs, no game
--    call once the costs are read).
--  * Skills.add: whenever something gives XP (stage 1: only the debug commands). A
--    few adds and one compare; one console line on a level-up, which is rare.
--  * Skills.gain / Skills.learn (v0.1.62): whenever play gives XP (HN_Learn: every 2 s
--    per moving survivor at most). A short loop over their traits and a few table
--    reads; no game call.
--
-- How fast they learn (stage 3, v0.1.62; Joe's call 3: exactly a player's rate).
-- Skills.gain(rec, id, xp, why) is the door play uses; it multiplies by
-- Skills.learn(rec, id) and hands the result to Skills.add, which stores XP as given
-- (the debug "+1 level" uses Skills.add directly, so it is exact). Skills.learn is the
-- game's own sum (IsoGameCharacter$XP.AddXP, 42.23 jar):
--  * the knack (rec.kn, from the job and traits): none or 0 x0.25, 1 x1 (Sprinting
--    x1.25), 2 x1.33, 3 x1.66. Sprinting, Fitness and Strength are never slowed
--    (no x0.25); Fitness and Strength are never sped up (no x1.33 or x1.66).
--  * Fast Learner x1.3 (not Fitness, Strength), Slow Learner x0.7 (not Sprinting,
--    Fitness, Strength), Pacifist x0.75 on weapon skills and Aiming, Crafty x1.3 on
--    the Crafting group.
--  * the world's XP setting: SandboxVars.MultiplierConfig.Global when GlobalToggle
--    is on, else that skill's own entry (MultiplierConfig.Woodwork ...), 1 if missing.
--  * Left out, because a survivor has no such thing yet: skill books and the
--    protein bonus on Strength. No XP while asleep comes with sleep (stage 8).
--  * Skills.debugMult: the test window's "XP x100" switch (1 normally).
--  * Skills.rows / describe: on command only (test window, console).
-- Nothing here runs on a timer or every frame.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Skills = {}
HN.Skills = Skills

Skills.MAX_LEVEL = 10
-- XP is a float; a total that lands a hair under a level's cost still counts
Skills.EPS = 0.0001

Skills.list = {}        -- the skills, sorted by group then name
Skills.byId = {}        -- id -> entry { id, name, group, groupName, passive, mod, perk, cost }
Skills.modCount = 0
Skills.ready = false    -- the list was read this session

local levels = {}       -- record id -> { skill id -> level } (this session only, never saved)
local listeners = {}

-- A real number: not nil, not text, not 0/0, not endless (for both of those,
-- v - v is not 0; no math.huge needed).
local function real(v)
    return type(v) == "number" and v - v == 0
end

-- A name from the game, or the fallback when it gives none.
local function nameOr(v, fallback)
    if v == nil then return fallback end
    v = tostring(v)
    if v == "" then return fallback end
    return v
end

-- One entry of the game's list: a table for a skill, false for a group heading.
local function readEntry(perk, none)
    local parent = perk:getParent()
    if parent == nil or parent == none then return false end
    local id = tostring(perk:getId())
    local group = tostring(parent:getId())
    return {
        id = id,
        name = nameOr(perk:getName(), id),
        group = group,
        groupName = nameOr(parent:getName(), group),
        passive = perk:isPassiv() == true,
        mod = perk:isCustom() == true,
        perk = perk,
        cost = nil,     -- read on first use
    }
end

local function byGroupThenName(a, b)
    if a.groupName ~= b.groupName then return a.groupName < b.groupName end
    return a.name < b.name
end

-- Once per world load. Returns how many skills were found.
function Skills.readList()
    Skills.list, Skills.byId, Skills.modCount, Skills.ready = {}, {}, 0, false
    levels = {}
    local none = Perks.None
    local all = PerkFactory.PerkList
    local modNames = {}
    local skipped = 0
    for i = 0, all:size() - 1 do
        -- each entry on its own: one that throws must not lose the others
        local ok, e = pcall(readEntry, all:get(i), none)
        if not ok then
            skipped = skipped + 1
        elseif e ~= false and Skills.byId[e.id] == nil then
            Skills.byId[e.id] = e
            Skills.list[#Skills.list + 1] = e
            if e.mod then
                Skills.modCount = Skills.modCount + 1
                modNames[#modNames + 1] = e.name
            end
        end
    end
    if skipped > 0 then
        local word = "entries"
        if skipped == 1 then word = "entry" end
        HN.log(skipped .. " " .. word .. " in the game's skill list could not be read and " ..
            "were left out (a skill from a mod, most likely)")
    end
    table.sort(Skills.list, byGroupThenName)
    Skills.ready = true
    local line = #Skills.list .. " skills found (" .. Skills.modCount .. " from mods"
    if #modNames > 0 then line = line .. ": " .. table.concat(modNames, ", ") end
    HN.log(line .. ")")
    return #Skills.list
end

-- Ten game calls, for one skill. Throws if the game does.
local function readCosts(perk)
    local t = {}
    for n = 1, Skills.MAX_LEVEL do t[n] = perk:getTotalXpForLevel(n) end
    return t
end

-- Ten real numbers, each above 0 and above the one before.
local function costsMakeSense(t)
    local last = 0
    for n = 1, Skills.MAX_LEVEL do
        local v = t[n]
        if not real(v) or v <= last then return false end
        last = v
    end
    return true
end

-- The total XP for levels 1 to 10, read from the game the first time a skill is used.
-- nil for a skill the game doesn't list, or if its costs can't be read or make no
-- sense: that skill is then level 0 for the session, said once by name. Each skill
-- on its own: one mod's bad skill doesn't touch the others.
function Skills.costs(id)
    local e = Skills.byId[id]
    if e == nil then return nil end
    if e.cost == nil then
        local ok, c = pcall(readCosts, e.perk)
        if ok and costsMakeSense(c) then
            e.cost = c
        else
            e.cost = false
            local why = "its level costs make no sense"
            if not ok then why = "its level costs can't be read" end
            HN.log(e.name .. ": " .. why .. "; it stays at level 0 this session")
        end
    end
    if e.cost == false then return nil end
    return e.cost
end

-- Level for an XP total, against the costs (plain math).
local function levelFor(cost, xp)
    local n = 0
    while n < Skills.MAX_LEVEL and xp + Skills.EPS >= cost[n + 1] do n = n + 1 end
    return n
end

local function xpOf(rec, id)
    local sk = rec.sk
    if sk == nil then return 0 end
    local v = sk[id]
    if not real(v) or v < 0 then return 0 end -- (a broken value in a save reads as none)
    return v
end

function Skills.xp(rec, id)
    return xpOf(rec, id)
end

-- 0 to 10. A skill the game doesn't list (or one with no costs) is 0.
function Skills.level(rec, id)
    local lv = levels[rec.id]
    if lv == nil then
        lv = {}
        levels[rec.id] = lv
    end
    local v = lv[id]
    if v ~= nil then return v end
    local cost = Skills.costs(id)
    if cost == nil then
        v = 0
    else
        v = levelFor(cost, xpOf(rec, id))
    end
    lv[id] = v
    return v
end

-- fn(rec, id, newLevel, oldLevel), called on every level-up.
function Skills.listen(fn)
    listeners[#listeners + 1] = fn
end

-- How fast this survivor learns this skill: the game's sum (see the header).
local NO_SLOWER = { Sprinting = true, Fitness = true, Strength = true }
local NO_FASTER = { Fitness = true, Strength = true }
local WEAPON = { SmallBlade = true, LongBlade = true, SmallBlunt = true, Spear = true, Blunt = true, Axe = true, Aiming = true }
Skills.debugMult = 1

local function has(rec, trait)
    local T = HN.Traits
    if T == nil then return false end
    return T.has(rec, trait)
end

function Skills.learn(rec, id)
    local k = 0
    if rec.kn ~= nil and type(rec.kn[id]) == "number" then k = rec.kn[id] end
    local m = 1
    if k <= 0 then
        if not NO_SLOWER[id] then m = 0.25 end
    elseif k == 1 then
        if id == "Sprinting" then m = 1.25 end
    elseif not NO_FASTER[id] then
        if k == 2 then m = 1.33 else m = 1.66 end
    end
    if has(rec, "base:fastlearner") and not NO_FASTER[id] then m = m * 1.3 end
    if has(rec, "base:slowlearner") and not NO_SLOWER[id] then m = m * 0.7 end
    if has(rec, "base:pacifist") and WEAPON[id] then m = m * 0.75 end
    local e = Skills.byId[id]
    if e ~= nil and e.group == "Crafting" and has(rec, "base:crafty") then m = m * 1.3 end
    m = m * Skills.worldMult(id) * Skills.debugMult
    return m
end

-- The world's XP setting (see the header). Explicit nil checks: a false toggle must
-- not become the default.
function Skills.worldMult(id)
    local mc = SandboxVars and SandboxVars.MultiplierConfig
    if mc == nil then return 1 end
    local v
    if mc.GlobalToggle == false then v = mc[id] else v = mc.Global end
    if type(v) ~= "number" or v ~= v or v < 0 then return 1 end
    return v
end

-- What play uses to give XP: scaled the way a player's is, then stored.
function Skills.gain(rec, id, xp, why)
    if rec == nil or type(xp) ~= "number" or xp ~= xp or xp <= 0 then return 0, nil end
    return Skills.add(rec, id, xp * Skills.learn(rec, id), why)
end

-- The only way XP goes in. Returns the XP that landed (0 if none) and the level.
-- why: a short word for logs and later systems ("debug", "barricade" ...).
function Skills.add(rec, id, xp, why)
    if rec == nil or type(xp) ~= "number" or xp ~= xp or xp <= 0 then return 0, nil end
    local cost = Skills.costs(id)
    if cost == nil then return 0, nil end
    local before = Skills.level(rec, id) -- (before the XP is written: the cache may be empty)
    local old = xpOf(rec, id)
    local new = old + xp
    local cap = cost[Skills.MAX_LEVEL]
    if new > cap then new = cap end
    local landed = new - old
    if landed <= 0 then return 0, before end
    if rec.sk == nil then rec.sk = {} end
    rec.sk[id] = new
    local after = levelFor(cost, new)
    levels[rec.id][id] = after
    if after > before then
        local e = Skills.byId[id]
        HN.dlog(Store.fullName(rec) .. " is now " .. e.name .. " " .. after)
        for i = 1, #listeners do
            HN.tryOnce("skills.listener" .. i, listeners[i], rec, id, after, before)
        end
    end
    return landed, after
end

-- Exactly enough XP for the next level (debug). Returns the new level, or nil and why.
function Skills.levelUp(rec, id, why)
    local cost = Skills.costs(id)
    if cost == nil then return nil, "not a skill in this game" end
    local lv = Skills.level(rec, id)
    if lv >= Skills.MAX_LEVEL then return lv, "already at 10" end
    local _, after = Skills.add(rec, id, cost[lv + 1] - xpOf(rec, id), why or "debug")
    return after
end

-- A skill by id ("Woodwork") or by its name on screen ("carpentry"), case ignored.
function Skills.find(key)
    if key == nil then return nil end
    key = tostring(key)
    if Skills.byId[key] ~= nil then return key end
    local low = string.lower(key)
    for i = 1, #Skills.list do
        local e = Skills.list[i]
        if string.lower(e.id) == low or string.lower(e.name) == low then return e.id end
    end
    return nil
end

-- A new world session: levels are worked out again from the saved XP.
function Skills.reset()
    levels = {}
end

-- A survivor is gone for good.
function Skills.forget(recId)
    levels[recId] = nil
end

-- "Carpentry 1  (75 of 150 XP)". No %.Nf: Kahlua's format can't do it.
function Skills.rowText(r)
    local t = r.name .. " " .. r.level
    if r.nextXp ~= nil then
        t = t .. "  (" .. math.floor(r.xp) .. " of " .. math.floor(r.nextXp) .. " XP)"
    elseif r.level >= Skills.MAX_LEVEL then
        t = t .. "  (top level)"
    else
        t = t .. "  (level costs not readable)"
    end
    if r.mod then t = t .. "  [mod]" end
    return t
end

-- One row per skill the game lists, in list order: { id, name, groupName, level, xp,
-- nextXp (nil at 10), mod, text }. On command only.
function Skills.rows(rec)
    local out = {}
    for i = 1, #Skills.list do
        local e = Skills.list[i]
        local lv = Skills.level(rec, e.id)
        local cost = Skills.costs(e.id)
        local nextXp = nil
        if cost ~= nil and lv < Skills.MAX_LEVEL then nextXp = cost[lv + 1] end
        local r = { id = e.id, name = e.name, groupName = e.groupName, level = lv,
                    xp = xpOf(rec, e.id), nextXp = nextXp, mod = e.mod }
        r.text = Skills.rowText(r)
        out[#out + 1] = r
    end
    return out
end

-- Skills in the record that the game doesn't list (kept, unused). On command only.
function Skills.kept(rec)
    local out = {}
    if rec.sk == nil then return out end
    for id, v in pairs(rec.sk) do
        if Skills.byId[id] == nil then
            if not real(v) then v = 0 end
            out[#out + 1] = { id = tostring(id), xp = v }
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

return Skills
