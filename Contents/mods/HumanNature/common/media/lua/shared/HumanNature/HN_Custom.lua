local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Look = require "HumanNature/HN_Look"
local Traits = require "HumanNature/HN_Traits"
local Manner = require "HumanNature/HN_Manner"
local Past = require "HumanNature/HN_Past"
local Thread = require "HumanNature/HN_Thread"
local Wardrobe = require "HumanNature/HN_Wardrobe"

local Custom = {}
HN.Custom = Custom

Custom.DIR = "people"
Custom.ON = "people_on.txt"
Custom.HEAD = "Human Nature people 1"
Custom.TOGETHER = 4
Custom.PASSES = 40
Custom.WALK = 40
Custom.LINES = 400
Custom.MOST = { first = 14, last = 16, town = 18, lostname = 14, usedto = 28, keepsake = 24, someday = 28, ownwords = 50, jobname = 30 }
Custom.CHOICES = {
    sex = { "m", "f" },
    ag = { "never", "warns", "sight" },
    lost = { "partner", "parent", "sibling", "friend", "nobody" },
    got = { "woods", "hid", "people", "alone", "fought" },
    secret = { "left", "killed", "stole", "lied" },
    voice = { "terse", "warm", "dry", "nervous", "blunt", "careful", "talkative", "cold" },
}
Custom.KEYS = { "first", "last", "sex", "job", "jobname", "ag", "voice", "town", "lost", "lostname", "got", "secret", "usedto", "keepsake", "someday", "ownwords" }
Custom.LOOK = { "skin", "hair", "beard", "haircolor" }
Custom.TYPED = { "usedto", "keepsake", "someday", "ownwords" }
Custom.testStore = nil

local function has(l, v) for i = 1, l ~= nil and #l or 0 do if l[i] == v then return true end end return false end
local function I(n) return string.format("%d", math.floor(n)) end

local CHILD = {}
for w in string.gmatch("child children kid kids baby babies infant infants toddler toddlers teen teens teenager teenagers schoolgirl schoolboy son sons daughter daughters", "%S+") do CHILD[w] = true end
function Custom.child(s)
    local before = nil
    for w in string.gmatch(string.lower(s), "%a+") do
        if CHILD[w] or (before == "little" and (w == "boy" or w == "girl" or w == "boys" or w == "girls")) then return true end
        before = w
    end
    return false
end
function Custom.clean(k, s)
    s = string.gsub(tostring(s or ""), "%c", " ")
    s = string.gsub(s, "[<>%[%]{}\\%$%%|%*]", "")
    s = string.gsub(string.gsub(string.gsub(s, "%s+", " "), "^ ", ""), " $", "")
    if k ~= "ownwords" and k ~= "first" and k ~= "last" then s = string.gsub(s, "[%.!%?,;: ]+$", "") end
    if k == "usedto" then s = string.gsub(string.gsub(s, "^[Ii] [Uu]sed [Tt]o ", ""), "^[Uu]sed [Tt]o ", "") end
    if k == "someday" then s = string.gsub(s, "^[Ii]'?[mM] going ", "") end
    if k == "usedto" or k == "someday" then s = string.gsub(s, "^[Tt]o ", "") end
    if k == "keepsake" then s = string.gsub(s, "^[Mm]y ", "") end
    if s == "" then return nil, "empty" end
    if string.len(s) > (Custom.MOST[k] or 40) then return nil, "long" end
    if has(Custom.TYPED, k) and Custom.child(s) then return nil, "child" end
    return s
end

function Custom.write(e)
    local l = { Custom.HEAD }
    for i = 1, e.other ~= nil and #e.other or 0 do l[#l + 1] = e.other[i] end
    for i = 1, #e.people do
        local p = e.people[i]
        l[#l + 1] = "[person]"
        for _, k in ipairs(Custom.KEYS) do if p[k] ~= nil then l[#l + 1] = k .. " = " .. p[k] end end
        for j = 1, p.traits ~= nil and #p.traits or 0 do l[#l + 1] = "trait = " .. p.traits[j] end
        for _, k in ipairs(Custom.LOOK) do if p[k] ~= nil then l[#l + 1] = k .. " = " .. p[k] end end
        for j = 1, p.wear ~= nil and #p.wear or 0 do l[#l + 1] = "wear = " .. Wardrobe.line(p.wear[j]) end
        for j = 1, p.other ~= nil and #p.other or 0 do l[#l + 1] = p.other[j] end
    end
    return table.concat(l, "\n") .. "\n"
end
function Custom.parse(text)
    if type(text) ~= "string" then return nil end
    local e, p, head, n = { people = {}, other = {} }, nil, false, 0
    for line in string.gmatch(text, "[^\r\n]+") do
        n = n + 1
        if n > Custom.LINES then break end
        if not head then
            if string.find(line, Custom.HEAD, 1, true) == nil then return nil end
            head = true
        elseif string.find(line, "^%s*%[person%]") ~= nil then
            if #e.people >= Custom.TOGETHER then break end
            p = { traits = {}, other = {} }
            e.people[#e.people + 1] = p
        else
            local k, v = string.match(line, "^%s*(%a+) = (.-)%s*$")
            if p ~= nil and k == "trait" then
                if string.len(v) <= 80 and #p.traits < 60 and v ~= "" and not has(p.traits, v) then p.traits[#p.traits + 1] = v end
            elseif p ~= nil and k == "job" then
                if string.len(v) <= 80 and v ~= "" then p.job = v end
            elseif p ~= nil and k == "skin" then if Wardrobe.skin(v) then p.skin = v end
            elseif p ~= nil and (k == "hair" or k == "beard") then
                if string.find(v, "^[%w_%- ]*$") ~= nil and string.len(v) <= 60 then p[k] = v end
            elseif p ~= nil and k == "haircolor" then p.haircolor = Wardrobe.color(v)
            elseif p ~= nil and k == "wear" then
                local w = Wardrobe.parse(v)
                p.wear = p.wear or {}
                if w ~= nil and #p.wear < Wardrobe.MOST then p.wear[#p.wear + 1] = w end
            elseif p ~= nil and has(Custom.KEYS, k) then
                if Custom.CHOICES[k] ~= nil then
                    if has(Custom.CHOICES[k], v) then p[k] = v end
                else p[k] = Custom.clean(k, v) end
            elseif string.len(line) <= 200 then
                local o = p ~= nil and p.other or e.other
                o[#o + 1] = line
            end
        end
    end
    if #e.people == 0 then return nil end
    for i = 1, #e.people do local q = e.people[i] if q.skin ~= nil and q.wear == nil then q.wear = {} end end
    return e
end
function Custom.twin(e)
    local r = Custom.parse(Custom.write(e))
    if r ~= nil then r.id, r.from = e.id, e.from end
    return r
end

local all = nil
local on, form = nil, nil
local function files()
    if Custom.testStore ~= nil then return Custom.testStore end
    return getModStorage ~= nil and getModStorage() or nil
end
local said = {}
local function try(what, fn)
    local ok, a = pcall(fn)
    if ok then return a, true end
    if not said[what] then said[what] = true HN.log("your people: " .. what .. " failed: " .. tostring(a)) end
    return nil, false
end
local function readText(path, most)
    local r = files():reader(path)
    if r == nil then return nil end
    local l, line = {}, r:readLine()
    while line ~= nil and #l < most do l[#l + 1] = line line = r:readLine() end
    r:close()
    return table.concat(l, "\n")
end
local function writeText(path, text)
    local w = files():writer(path)
    w:write(text)
    w:close()
    return true
end
local function safe(id) return type(id) == "string" and string.len(id) <= 60 and string.find(id, "^[%w_%-]+$") ~= nil end
local function readEntry(id)
    if files() == nil or not safe(id) then return nil end
    return try("reading " .. id, function()
        local path = Custom.DIR .. "/" .. id .. ".txt"
        if not files():exists(path) then return nil end
        local e = Custom.parse(readText(path, Custom.LINES))
        if e == nil then HN.log("your people: not a person, or a broken file: " .. id .. ".txt") return nil end
        e.id = id
        return e
    end)
end
Custom.read = readEntry

local function readOn()
    if on ~= nil then return end
    on, form = {}, { free = 0, pen = 1 }
    if files() == nil then return end
    try("reading who is on", function()
        if not files():exists(Custom.ON) then return end
        for line in string.gmatch(readText(Custom.ON, 2000) or "", "[^\r\n]+") do
            local id, n = string.match(line, "^on = ([%w_%-]+) (%d+)")
            if id ~= nil and safe(id) then on[id] = math.max(1, math.min(Custom.TOGETHER, tonumber(n))) end
            local k, v = string.match(line, "^(%a+) = (%-?%d+)$")
            if k == "free" then form.free = math.max(-100, math.min(100, tonumber(v))) elseif k == "pen" then form.pen = math.max(1, math.min(4, tonumber(v))) end
        end
    end)
end
function Custom.saveOn()
    readOn()
    if files() == nil then return false end
    local ids, l = {}, { "Human Nature: who starts in a new world", "free = " .. I(form.free), "pen = " .. I(form.pen) }
    for id in pairs(on) do ids[#ids + 1] = id end
    table.sort(ids)
    for i = 1, #ids do l[#l + 1] = "on = " .. ids[i] .. " " .. I(on[ids[i]]) end
    local _, ok = try("keeping who is on", function() return writeText(Custom.ON, table.concat(l, "\n") .. "\n") end)
    return ok
end
function Custom.form() readOn() return form end
function Custom.isOn(id) readOn() return on[id] ~= nil end
function Custom.count() readOn() local n = 0 for _, k in pairs(on) do n = n + k end return n end
local function cap() return HN.Spawn ~= nil and HN.Spawn.MOST or 450 end
function Custom.switch(id, yes, quiet)
    readOn()
    local e = Custom.all()[id]
    if yes and e ~= nil then
        if on[id] == nil and Custom.count() + #e.people > cap() then return false end
        on[id] = #e.people
    else on[id] = nil end
    if not quiet then Custom.saveOn() end
    return true
end
function Custom.all(again)
    if all ~= nil and not again then return all end
    all = {}
    if files() ~= nil then
        local names = try("looking for files", function()
            local out, l = {}, files():list(Custom.DIR)
            for i = 0, l ~= nil and l:size() - 1 or -1 do
                local id = string.match(l:get(i), "^(.+)%.txt$")
                if id ~= nil then out[#out + 1] = id end
            end
            return out
        end) or {}
        for i = 1, #names do
            if safe(names[i]) then all[names[i]] = readEntry(names[i])
            else HN.log("your people: a file's name may have only letters, digits, _ and -: " .. names[i]) end
        end
        readOn()
        if #names > 0 then
            local gone = {}
            for id in pairs(on) do if all[id] == nil then gone[#gone + 1] = id end end
            for i = 1, #gone do on[gone[i]] = nil end
        end
    end
    return all
end
function Custom.save(e)
    local list = Custom.all()
    if e.id == nil then
        local p, A = e.people[1], "abcdefghijkmnpqrstuvwxyz23456789"
        local base = string.lower(string.gsub((p.first or "") .. "_" .. (p.last or ""), "[^%w]+", "_"))
        base = string.gsub(string.gsub(string.gsub(base, "[^a-z0-9_]", ""), "^_+", ""), "_+$", "")
        if base == "" then base = "somebody" end
        repeat
            e.id = string.sub(base, 1, 30) .. "_"
            for _ = 1, 5 do local i = ZombRand(string.len(A)) + 1 e.id = e.id .. string.sub(A, i, i) end
        until list[e.id] == nil
    end
    if files() == nil then return false end
    local _, ok = try("keeping " .. e.id, function() return writeText(Custom.DIR .. "/" .. e.id .. ".txt", Custom.write(e)) end)
    if not ok then return false end
    list[e.id] = e
    if on[e.id] ~= nil then on[e.id] = #e.people end
    return true
end
function Custom.drop(id)
    local list = Custom.all()
    if list[id] == nil then return false end
    local _, ok = try("deleting " .. id, function() files():delete(Custom.DIR .. "/" .. id .. ".txt") return true end)
    if not ok then return false end
    list[id] = nil
    Custom.switch(id, false)
    return true
end
function Custom.forget() all, on, form, said = nil, nil, nil, {} end

function Custom.job(p)
    if p.job == nil then return nil, false end
    if Traits.profById[p.job] ~= nil then return Traits.profById[p.job], false end
    return Traits.profById["base:unemployed"] or Traits.profs[1], true
end
function Custom.mark(p, id)
    local mk = { id = id }
    for _, k in ipairs({ "ag", "lost", "got", "secret", "usedto", "keepsake", "someday", "ownwords" }) do mk[k] = p[k] end
    local _, gone = Custom.job(p)
    if gone then mk.job, mk.jobname = p.job, p.jobname or "drifter" end
    return mk
end
Custom.trimmed = 0
local function names(rec, p)
    local Names = HN.Names
    if p.first ~= nil and p.last ~= nil then rec.first, rec.last = p.first, p.last
    elseif p.first == nil and p.last == nil then Look.newName(rec)
    else
        Look.newName(rec)
        if p.last ~= nil then
            rec.last = p.last
            if Names ~= nil and Names.ON then Names.freshFirst(rec) end
        else
            rec.first = p.first
            for _ = 1, 20 do
                if Names == nil or not Names.ON or not Names.used(rec) then break end
                rec.last = Names.last()
            end
        end
    end
    if Names ~= nil then Names.note(rec) end
end
function Custom.apply(rec, p, id)
    if p.sex ~= nil then
        for _ = 1, 60 do
            if rec.female == (p.sex == "f") then break end
            Look.newLook(rec)
        end
    end
    names(rec, p)
    rec.mk = Custom.mark(p, id)
    HN.tryOnce("wardrobe.apply", Wardrobe.apply, rec, p)
    rec.town = p.town
    if p.lost ~= "nobody" then rec.lost = p.lostname end
    if Traits.ready and #Traits.profs > 0 and (p.job ~= nil or #p.traits > 0) then
        local prof = Custom.job(p)
        local ids, gone = {}, {}
        for i = 1, #p.traits do if Traits.byId[p.traits[i]] ~= nil then ids[#ids + 1] = p.traits[i] else gone[#gone + 1] = p.traits[i] end end
        if prof == nil then
            for i = 1, 12 do
                local q = Traits.drawJob()
                if prof == nil or Traits.over(Traits.choose(q, ids)) >= 0 then prof = q end
                if Traits.over(Traits.choose(prof, ids)) >= 0 then break end
            end
        end
        local pk, off, add, short = Traits.settle(prof, ids)
        Traits.makePerson(rec, pk)
        if #off > 0 or #add > 0 then Custom.trimmed = Custom.trimmed + 1 end
        local name = Store.fullName(rec)
        if #gone > 0 then HN.log("your people: " .. name .. ": not in this game: " .. table.concat(gone, ", ")) end
        if #off > 0 then HN.log("your people: " .. name .. ": this world gives fewer points, left out: " .. table.concat(off, ", ")) end
        if #add > 0 then HN.log("your people: " .. name .. ": and to make up for the job: " .. table.concat(add, ", ")) end
        if short > 0 then HN.log("your people: " .. name .. ": still " .. I(short) .. " points over, and let be") end
    else Traits.makePerson(rec) end
    if p.voice ~= nil and rec.pe ~= nil then
        for _ = 1, 40 do
            rec.voice = nil
            if Manner.voice(rec) == p.voice then break end
            rec.pe = Traits.rollPersonality(rec.tr)
            Traits.morePersonality(rec)
        end
    end
    if p.voice ~= nil then rec.voice = p.voice end
    if rec.lost ~= nil and p.lost == nil and Past.lost(rec) == "nobody" then rec.mk.lost = "friend" end
end

local todo = nil
local at = nil
local full = false

function Custom.number(s) return type(s.own) == "number" and s.own or 0 end
function Custom.owed(s) return s.late ~= nil and #s.late or 0 end

local function begin(s)
    readOn()
    local ids = {}
    for id in pairs(on) do ids[#ids + 1] = id end
    table.sort(ids)
    s.ownIds, s.own = {}, 0
    local room = math.max(0, HN.Spawn.MOST - Store.count())
    for i = 1, #ids do
        if s.own + on[ids[i]] <= room then
            s.ownIds[#s.ownIds + 1] = ids[i]
            s.own = s.own + on[ids[i]]
        end
    end
    s.custom = {}
    if s.own > s.want then s.want = s.own end
    local others = math.floor((s.want - s.own) / 1.7)
    s.ownNear = math.max(0, HN.Spawn.nearFor(s.want) - others)
end
local function list(s)
    readOn()
    todo = {}
    for i = 1, #s.ownIds do todo[#todo + 1] = s.ownIds[i] end
end

local function place(s, h, now)
    local Spawn = HN.Spawn
    local p, key = at.p, at.key
    local rec = Spawn.person(h.x, h.y, h.z, "start", function(rec) Custom.apply(rec, p, at.id) end)
    s.custom[key] = rec.id
    Spawn.settle(rec, h, now)
    Spawn.stock(rec, h, now, false)
    s.houses, s.made = (s.houses or 0) + 1, s.made + 1
    if at.near then s.near = (s.near or 0) + 1 end
end
local function look(s)
    local Spawn = HN.Spawn
    local you = getSpecificPlayer(0)
    local px, py = math.floor(you:getX()), math.floor(you:getY())
    at.passes = at.passes + 1
    if at.near then
        local next = (s.near or 0) < Spawn.nextFor(s.want) and at.passes <= 5
        local h = Spawn.pick(px, py, s.sx, s.sy, next)
        if h == nil and at.passes >= 10 then at.near, at.passes = false, 0 end
        return h, false
    end
    if full then return nil, true end
    if at.passes <= Custom.PASSES * 2 then return Spawn.pick(px, py, nil, nil, nil, at.passes > Custom.PASSES), false end
    local g = Spawn.grid()
    local l = g ~= nil and g:getBuildings() or nil
    local n = l ~= nil and l:size() or 0
    if n == 0 then return nil, true end
    at.walk = at.walk or ZombRand(n)
    at.i = at.i or 0
    for _ = 1, Custom.WALK do
        if at.i >= n then full = true return nil, true end
        local h = Spawn.fit(l:get(HN.mod(at.walk + at.i, n)), px, py)
        at.i = at.i + 1
        if h ~= nil then return h, false end
    end
    return nil, false
end
local function lose(s, why)
    HN.log("your people: " .. tostring(at.key) .. " could not be made: " .. tostring(why))
    if s.custom[at.key] == nil then s.custom[at.key] = 0 end
end
local function step(s, now, t0)
    if todo == nil then list(s) end
    while true do
        if at == nil or at.k > #at.e.people then
            local id = table.remove(todo)
            if id == nil then return true end
            local e = readEntry(id)
            at = e ~= nil and { id = id, e = e, k = 1 } or nil
            if e == nil then HN.log("your people: " .. id .. " has no file any more") end
        elseif at.p == nil then
            at.key = at.id .. "#" .. I(at.k)
            if s.custom[at.key] ~= nil then at.k = at.k + 1
            else
                at.p, at.passes, at.walk, at.i = at.e.people[at.k], 0, nil, nil
                local rest = 0
                for i = 1, #todo do rest = rest + (on[todo[i]] or 1) end
                rest = rest + #at.e.people - at.k + 1
                at.near = (s.ownNear or 0) > 0 and ZombRand(math.max(1, rest)) < s.ownNear
                if at.near then s.ownNear = s.ownNear - 1 end
            end
        else
            local ok, h, none = pcall(look, s)
            if not ok then lose(s, h) at.p, at.k = nil, at.k + 1
            elseif h ~= nil then
                local fine, why = pcall(place, s, h, now)
                if not fine then lose(s, why) end
                at.p, at.k = nil, at.k + 1
            elseif none then
                s.late = s.late or {}
                s.late[#s.late + 1] = at.key
                s.custom[at.key] = 0
                s.made = s.made + 1
                at.p, at.k = nil, at.k + 1
            end
        end
        if getTimestampMs() - t0 >= HN.Spawn.SLICE_MS then return false end
    end
end
function Custom.start(s, now, t0)
    if s.asked or s.ownDone then return true end
    local ok, done = pcall(function()
        if s.own == nil then
            begin(s)
            if s.own > 0 then HN.log("your people: " .. s.own .. " to be put into this world of " .. s.want) end
        end
        return step(s, now, t0)
    end)
    if not ok then
        HN.log("your people could not be put into this world: " .. tostring(done))
        done = true
    end
    if done then
        s.ownDone, s.ownIds, s.ownNear, at, todo = true, nil, nil, nil, nil
        s.ownTrim = Custom.trimmed > 0 and Custom.trimmed or nil
        if s.own ~= nil and s.own > 0 then HN.log("your people: " .. s.made .. " have a home, or are on their way (" .. Custom.owed(s) .. ")") end
    end
    return done
end
function Custom.tell(s)
    local n = 0
    for _, v in pairs(s.custom or {}) do if v ~= 0 then n = n + 1 end end
    n = n + Custom.owed(s)
    if n == 0 then return end
    local you = getSpecificPlayer(0)
    if you == nil or HaloTextHelper == nil then return end
    HaloTextHelper.addText(you, n == 1 and getText("IGUI_HNB_own_out1") or getText("IGUI_HNB_own_out", I(n)))
    if s.ownTrim ~= nil then HaloTextHelper.addText(you, getText("IGUI_HNB_own_trim", I(s.ownTrim))) end
end
function Custom.hour(s, now)
    if s.late == nil or #s.late == 0 then return end
    local key = s.late[1]
    local id, k = string.match(key, "^(.*)#(%d+)$")
    local e = readEntry(id)
    local p = e ~= nil and e.people[tonumber(k)] or nil
    if p == nil then
        HN.log("your people: " .. key .. " has no file any more")
        table.remove(s.late, 1)
    else
        local before, made = Store.count(), nil
        local ok, n = pcall(HN.Spawn.arrive, now, function(rec) made = rec Custom.apply(rec, p, id) end)
        if Store.count() > before and made ~= nil then
            s.custom[key] = made.id
            table.remove(s.late, 1)
        elseif not ok then
            table.remove(s.late, 1)
            s.late[#s.late + 1] = key
        end
        if not ok then HN.log("your people: " .. key .. " could not come: " .. tostring(n)) end
    end
    if #s.late == 0 then s.late = nil end
end
Events.OnGameStart.Add(function() todo, at, full, on, form, Custom.trimmed = nil, nil, false, nil, nil, 0 end)

local LOST = { partner = "lostpartner", parent = "lostparent", sibling = "lostsibling", friend = "lostfriend", nobody = "lostnobody" }
local GOT = { woods = "gotwoods", hid = "gothid", people = "gotpeople", alone = "gotalone", fought = "gotfought" }
local SECRET = { left = "secretleft", killed = "secretkilled", stole = "secretstole", lied = "secretlied" }
function Custom.preview(p, turn)
    local rec = { id = 1, first = p.first or "Sam", last = p.last or "Doe", female = p.sex == "f", tr = {}, voice = p.voice or "careful", town = p.town, lost = p.lostname or "Terry", mk = Custom.mark(p, "preview"), pe = {} }
    for i = 1, #Traits.PERSONALITY do rec.pe[Traits.PERSONALITY[i]] = 50 end
    for i = 1, #Traits.PERSONALITY_MORE do rec.pe[Traits.PERSONALITY_MORE[i]] = 50 end
    rec.prof = p.job
    local c = { id = 1, rec = rec, known = {} }
    local out = {}
    local function add(about, thought)
        local n = Thread.data.count[thought]
        if n == nil then return end
        local v = Thread.voiceOf(n, rec.voice)
        local most = n[v] or 0
        local what = string.gsub(thought, "%.", "_") .. "_" .. v .. "_"
        for i = 1, most do
            local key = "IGUI_HNT_" .. what .. I(HN.mod(i - 1 + (turn or 0), most) + 1)
            local args = Thread.args(c, key)
            if args ~= nil then out[#out + 1] = { about = about, text = HN.Talk.text(key, args or nil) } return end
        end
    end
    if p.job ~= nil then add("job", "before.job" .. Past.work(rec)) end
    if p.town ~= nil then add("town", "before.town") end
    if p.lost ~= nil then add("lost", "before." .. LOST[p.lost]) end
    if p.got ~= nil then add("got", "before." .. GOT[p.got]) end
    if p.secret ~= nil then add("secret", "before." .. SECRET[p.secret]) end
    for _, k in ipairs(Custom.TYPED) do if p[k] ~= nil then add(k, "custom." .. k) end end
    return out
end
function Custom.surprise(free, pen)
    local rec = { id = ZombRand(1000000) + 1 }
    Look.newLook(rec)
    Look.newName(rec)
    local p = { traits = {}, other = {}, first = string.sub(rec.first, 1, Custom.MOST.first), last = string.sub(rec.last, 1, Custom.MOST.last), sex = rec.female and "f" or "m" }
    local function oneOf(l) return l[ZombRand(#l) + 1] end
    if Traits.ready and #Traits.profs > 0 then
        local prof = Traits.drawJob()
        p.job, p.jobname = prof.id, Custom.clean("jobname", prof.name)
        local ids = {}
        local pk = Traits.draw(prof)
        for i = 1, #pk.ids do if not has(prof.grants, pk.ids[i]) then ids[#ids + 1] = pk.ids[i] end end
        pk = Traits.settle(prof, ids, free, pen)
        for i = 1, #pk.ids do if not has(prof.grants, pk.ids[i]) then p.traits[#p.traits + 1] = pk.ids[i] end end
    end
    Wardrobe.roll(p)
    p.voice, p.town = oneOf(Custom.CHOICES.voice), oneOf(Past.TOWNS)
    p.lost, p.got, p.secret = oneOf(Custom.CHOICES.lost), oneOf(Custom.CHOICES.got), oneOf(Custom.CHOICES.secret)
    for _, k in ipairs(Custom.TYPED) do
        local l = {}
        for one in string.gmatch(getText("IGUI_HNB_own_eg_" .. k), "[^/]+") do l[#l + 1] = Custom.clean(k, one) end
        if #l > 0 then p[k] = oneOf(l) end
    end
    return p
end

local function blank(k) return function(c) return c.rec.mk ~= nil and c.rec.mk[k] or nil end end
local function filled(k) return function(c) return c.rec.mk ~= nil and c.rec.mk[k] ~= nil end end
Thread.facts["custom.usedto"] = filled("usedto")
Thread.facts["custom.keepsake"] = filled("keepsake")
Thread.facts["custom.someday"] = filled("someday")
Thread.facts["custom.ownwords"] = filled("ownwords")
Thread.slots["usedto"] = blank("usedto")
Thread.slots["keepsake"] = blank("keepsake")
Thread.slots["someday"] = blank("someday")
Thread.slots["ownwords"] = blank("ownwords")

return Custom
