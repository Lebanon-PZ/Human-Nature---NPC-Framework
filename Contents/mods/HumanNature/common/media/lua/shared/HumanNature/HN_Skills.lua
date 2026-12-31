local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"

local Skills = {}
HN.Skills = Skills

Skills.MAX_LEVEL = 10
Skills.EPS = 0.0001

Skills.list = {}
Skills.byId = {}
Skills.modCount = 0
Skills.ready = false

local levels = {}
local listeners = {}

local function real(v)
    return type(v) == "number" and v - v == 0
end

local function nameOr(v, fallback)
    if v == nil then return fallback end
    v = tostring(v)
    if v == "" then return fallback end
    return v
end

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
        cost = nil,
    }
end

local function byGroupThenName(a, b)
    if a.groupName ~= b.groupName then return a.groupName < b.groupName end
    return a.name < b.name
end

function Skills.readList()
    Skills.list, Skills.byId, Skills.modCount, Skills.ready = {}, {}, 0, false
    levels = {}
    local none = Perks.None
    local all = PerkFactory.PerkList
    local modNames = {}
    local skipped = 0
    for i = 0, all:size() - 1 do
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

local function readCosts(perk)
    local t = {}
    for n = 1, Skills.MAX_LEVEL do t[n] = perk:getTotalXpForLevel(n) end
    return t
end

local function costsMakeSense(t)
    local last = 0
    for n = 1, Skills.MAX_LEVEL do
        local v = t[n]
        if not real(v) or v <= last then return false end
        last = v
    end
    return true
end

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

local function levelFor(cost, xp)
    local n = 0
    while n < Skills.MAX_LEVEL and xp + Skills.EPS >= cost[n + 1] do n = n + 1 end
    return n
end

local function xpOf(rec, id)
    local sk = rec.sk
    if sk == nil then return 0 end
    local v = sk[id]
    if not real(v) or v < 0 then return 0 end
    return v
end

function Skills.xp(rec, id)
    return xpOf(rec, id)
end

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

function Skills.listen(fn)
    listeners[#listeners + 1] = fn
end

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

function Skills.worldMult(id)
    local mc = SandboxVars and SandboxVars.MultiplierConfig
    if mc == nil then return 1 end
    local v
    if mc.GlobalToggle == false then v = mc[id] else v = mc.Global end
    if type(v) ~= "number" or v ~= v or v < 0 then return 1 end
    return v
end

function Skills.gain(rec, id, xp, why)
    if rec == nil or type(xp) ~= "number" or xp ~= xp or xp <= 0 then return 0, nil end
    return Skills.add(rec, id, xp * Skills.learn(rec, id), why)
end

function Skills.add(rec, id, xp, why)
    if rec == nil or type(xp) ~= "number" or xp ~= xp or xp <= 0 then return 0, nil end
    local cost = Skills.costs(id)
    if cost == nil then return 0, nil end
    local before = Skills.level(rec, id)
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

function Skills.levelUp(rec, id, why)
    local cost = Skills.costs(id)
    if cost == nil then return nil, "not a skill in this game" end
    local lv = Skills.level(rec, id)
    if lv >= Skills.MAX_LEVEL then return lv, "already at 10" end
    local _, after = Skills.add(rec, id, cost[lv + 1] - xpOf(rec, id), why or "debug")
    return after
end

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

function Skills.reset()
    levels = {}
end

function Skills.forget(recId)
    levels[recId] = nil
end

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
