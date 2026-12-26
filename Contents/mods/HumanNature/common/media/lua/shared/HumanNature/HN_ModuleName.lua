-- HN_ModuleName.lua (v0.3.49, bases-plan.md B14): modules that survivors build by themselves.
--
-- (Joe, 2026-12-25: "make a naming rule system for custom modules if they plan to get them enabled in the mod,
-- so NPCs can properly use them as each tier".) A module of HN_Copy whose id says what it is:
--   t<tier>_<job>_<maker>_<title>      t2_guard_spiff_watchtower
--   tier   Name.TIERS: by the highest skill anything in it takes. It may be named higher, never lower
--   job    Name.JOBS: what it is for. One fixed list
--   maker  a short name: small letters and figures, 2 to 16. Nobody's modules clash, and one sees whose it is
--   title  its name in small letters and figures, words joined by _
-- Nobody types it: the base mode writes it (HN_BaseCopy). The same is in the file as fields (tier, job, maker);
-- the name has to match them.
--
-- Name.check says why one is not ready, one word for each miss; an empty list: ready. Only what is ready is
-- used by survivors who make their own place better (HN_Settle), anything else is for you to place:
--   "nojob", "maker", "title"   something of the name is missing
--   "tier"                      named lower than what it takes to build
--   "left"                      something of it has no recipe
--   "point_<kind>"              its job needs this point
--   "need_bed", "need_rain"     ... or this thing
--   "noway"                     one of its points can't be walked to from outside
--   "stairs"                    there are points upstairs, and no staircase
--   "clash"                     another module has this name already
--
-- Which one they take (Name.pick): what somebody of them can build all of; the higher the tier the better, the
-- more hours its materials take the worse, and a little by the place, so two houses do not look the same.
--
-- Call rate: the check once when a module is read or kept, and while you work on one each time the dock is
-- filled (twice a second). Picking: when a house that is loaded thinks of its next wish. All numbers are Joe's.

local HN = require "HumanNature/HN_Core"
local Build = require "HumanNature/HN_Build"
local Base = require "HumanNature/HN_Base"
local Copy = require "HumanNature/HN_Copy"
local Module = require "HumanNature/HN_Module"

local Name = {}
HN.ModuleName = Name

Name.TIERS = { 0, 3, 5, 7 }  -- the skill each begins at
Name.JOBS = { "sleep", "water", "store", "cook", "guard", "farm", "sit", "care", "work", "wall", "gate" }
Name.POINT = { guard = "guard", cook = "cook", farm = "farm", store = "store", sit = "sit" }
Name.THING = { sleep = { "bed", { "bed", "shelter" } }, care = { "bed", { "bed", "shelter" } }, water = { "rain", { "raincollector" } } }
Name.BETTER = 0.6            -- a tier more is worth this much more
Name.HOURS = 40              -- hours of looking for materials a head that halve what one is worth to them
Name.CHANCE = 0.25           -- by the place: up to so much less

local function has(l, v) for i = 1, #l do if l[i] == v then return true end end return false end
local function I(n) return string.format("%d", n) end

function Name.word(s) return (string.gsub(string.gsub(string.gsub(string.lower(tostring(s or "")), "[^%w]+", "_"), "^_+", ""), "_+$", "")) end
-- The tier it takes, and the thing in it that says so: tier, skill's name, level, thing.
function Name.tier(raw)
    local lv, skill, by = 0, nil, nil
    for i = 1, #raw.steps do
        local t = Build.get(raw.steps[i].e)
        for k = 1, t ~= nil and #t.skills or 0 do if t.skills[k].level > lv then lv, skill, by = t.skills[k].level, t.skills[k], t end end
    end
    local tier = 1
    for i = 1, #Name.TIERS do if lv >= Name.TIERS[i] then tier = i end end
    return tier, skill, lv, by
end
-- The name it should have, or nil: something is missing.
function Name.make(raw)
    local title, maker = string.sub(Name.word(raw.name), 1, 24), raw.maker
    title = string.gsub(title, "_+$", "")
    if not has(Name.JOBS, raw.job) or maker == nil or string.match(maker, "^%w%w+$") == nil or string.lower(maker) ~= maker or string.len(maker) > 16 or string.len(title) < 2 then return nil end
    return "t" .. I(raw.tier or Name.tier(raw)) .. "_" .. raw.job .. "_" .. maker .. "_" .. title
end

-- Can every point of it on the ground be walked to from outside? Its own walls and things are in the way.
function Name.reach(raw)
    local wall, solid = {}, {}
    local function k(x, y) return x .. " " .. y end
    for i = 1, #raw.steps do
        local s = raw.steps[i]
        local t = Build.get(s.e)
        local f = t ~= nil and t.faces[s.f] or nil
        for j = 1, f ~= nil and s.z == 0 and t.kind ~= "floor" and t.kind ~= "door" and t.kind ~= "board" and #f.tiles or 0 do
            local q = f.tiles[j]
            if q.z == 0 then if Build.EDGE[t.kind] then wall[s.f .. k(s.x + q.x, s.y + q.y)] = true else solid[k(s.x + q.x, s.y + q.y)] = true end end
        end
    end
    local todo, seen = { { -1, -1 } }, { [k(-1, -1)] = true }
    while #todo > 0 do
        local c = table.remove(todo)
        local x, y = c[1], c[2]
        for d = 1, 4 do
            local nx, ny = x + (d == 1 and 1 or d == 2 and -1 or 0), y + (d == 3 and 1 or d == 4 and -1 or 0)
            local e = d <= 2 and "w" .. k(math.max(x, nx), y) or "n" .. k(x, math.max(y, ny))
            if nx >= -1 and ny >= -1 and nx <= raw.w and ny <= raw.h and not seen[k(nx, ny)] and not wall[e] and not solid[k(nx, ny)] then seen[k(nx, ny)] = true todo[#todo + 1] = { nx, ny } end
        end
    end
    for i = 1, #raw.stand do
        local p = raw.stand[i]
        if p.z == 0 then
            local ok = seen[k(p.x, p.y)]
            -- (a cupboard, a stove or a chair is stood beside)
            if not ok and solid[k(p.x, p.y)] then
                ok = seen[k(p.x + 1, p.y)] and not wall["w" .. k(p.x + 1, p.y)] or seen[k(p.x - 1, p.y)] and not wall["w" .. k(p.x, p.y)]
                    or seen[k(p.x, p.y + 1)] and not wall["n" .. k(p.x, p.y + 1)] or seen[k(p.x, p.y - 1)] and not wall["n" .. k(p.x, p.y)]
            end
            if not ok then return false end
        end
    end
    return true
end

-- Why it is not ready for survivors; nothing in it: it is.
function Name.check(raw)
    local out = {}
    if not has(Name.JOBS, raw.job) then return { "nojob" } end
    if raw.maker == nil or string.match(raw.maker, "^%w%w+$") == nil or string.lower(raw.maker) ~= raw.maker or string.len(raw.maker) > 16 then out[#out + 1] = "maker" end
    if string.len(Name.word(raw.name)) < 2 then out[#out + 1] = "title" end
    local takes = Name.tier(raw)
    if raw.tier ~= nil and (raw.tier < takes or raw.tier > #Name.TIERS) then out[#out + 1] = "tier" end
    local left = raw.left > 0
    for i = 1, #raw.steps do if Build.get(raw.steps[i].e) == nil then left = true end end
    if left then out[#out + 1] = "left" end
    local want = Name.POINT[raw.job]
    if want ~= nil then
        local there = false
        for i = 1, #raw.stand do if raw.stand[i].action == want then there = true end end
        if not there then out[#out + 1] = "point_" .. want end
    end
    local need = Name.THING[raw.job]
    if need ~= nil then
        local there = false
        for i = 1, #raw.steps do for k = 1, #need[2] do if string.find(string.lower(raw.steps[i].e), need[2][k], 1, true) ~= nil then there = true end end end
        if not there then out[#out + 1] = "need_" .. need[1] end
    end
    if not Name.reach(raw) then out[#out + 1] = "noway" end
    local up, stairs = false, false
    for i = 1, #raw.stand do if raw.stand[i].z > 0 then up = true end end
    for i = 1, #raw.steps do local t = Build.get(raw.steps[i].e) if t ~= nil and t.kind == "stairs" then stairs = true end end
    if up and not stairs then out[#out + 1] = "stairs" end
    local id = Name.make(raw)
    if id ~= nil and id ~= raw.id and Copy.mine ~= nil and Copy.mine[id] ~= nil then out[#out + 1] = "clash" end
    return out
end
-- Ready, and called what it is?
function Name.ready(raw) return raw.job ~= nil and raw.id ~= nil and raw.id == Name.make(raw) and #Name.check(raw) == 0 end

-- Another id for one that is kept: whatever goes by the old one goes by the new one.
function Name.moved(from, to)
    for _, raw in pairs(Copy.all()) do
        local any = false
        for i = 1, #raw.sockets do local w = raw.sockets[i].with for k = 1, w ~= nil and #w or 0 do if w[k] == from then w[k] = to any = true end end end
        if any and not raw.fixed then Copy.file2(raw) end
    end
    for _, base in pairs(Base.all()) do for i = 1, base.mods ~= nil and #base.mods or 0 do if base.mods[i].k == from then base.mods[i].k = to end end end
end

---------------------------------------------------------------------------
-- Which one survivors take
---------------------------------------------------------------------------

-- A number of its own for a place and a name, 0 to 1: always the same.
local function chance(a, b)
    local s, n = a .. "/" .. b, 7
    for i = 1, string.len(s) do n = HN.mod(n * 31 + string.byte(s, i), 10007) end
    return n / 10007
end
function Name.hours(m)
    local h, S = 0, HN.Settle
    for i = 1, #m.one.order do local q = m.one.need[m.one.order[i]] if not q.keep then h = h + q.n * (S.HOURS[m.one.order[i]] or S.OTHER) end end
    return h
end
function Name.worth(m, place, people)
    local tier = m.tier or m.one ~= nil and Name.tierOf(m.lv or 0) or 1
    return (1 + Name.BETTER * (tier - 1)) / (1 + Name.hours(m) / (math.max(1, people) * Name.HOURS)) * (1 - Name.CHANCE * chance(place, m.key))
end
function Name.tierOf(lv) local t = 1 for i = 1, #Name.TIERS do if lv >= Name.TIERS[i] then t = i end end return t end
-- For this job, the best first. can(m): does somebody of them know how to build it?
-- also: the key of the ready-made one for it, or nil.
function Name.pick(job, place, people, can, also)
    local out = {}
    for _, m in ipairs(Module.all()) do
        if (m.mine and m.job == job or also ~= nil and m.key == also) and can(m) then out[#out + 1] = { m = m, v = Name.worth(m, place, people) } end
    end
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.m.key < b.m.key end)
    local l = {}
    for i = 1, #out do l[i] = out[i].m end
    return l
end
-- A whole little house goes into the yard; what has no walls of its own into a room.
function Name.walled(m)
    for i = 1, #m.one.steps do if m.one.steps[i].thing.kind == "wall" then return true end end
    return false
end

return Name
