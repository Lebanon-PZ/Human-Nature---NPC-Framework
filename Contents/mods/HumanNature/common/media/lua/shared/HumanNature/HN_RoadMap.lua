local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Sched"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Radio = require "HumanNature/HN_Radio"
local Air = require "HumanNature/HN_Air"
local Marks = require "HumanNature/HN_Marks"

local RM = {}
HN.RoadMap = RM

RM.ON = true
RM.STEP = 40
RM.LOOK = 90
RM.SEES = 45
RM.MOST = 160
RM.NEAR = 9
RM.EACH, RM.EACH_HERE = 2, 5
RM.POOR, RM.POOR_ODDS = 0.75, 0.5
RM.TRY = 12
RM.telling = {}
RM.last = nil
RM.count = { went = 0, told = 0, lost = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function T(k, ...) return getText("IGUI_HNM_" .. k, ...) end
local function you() return getSpecificPlayer(0) end
local function did(what, id, n) RM.last = { what = what, id = id, n = n } end

function RM.mine(rec, key)
    if rec.grp ~= nil and HN.Group ~= nil and HN.Group.isYours(rec.grp) then return true end
    if HN.House ~= nil and HN.House.with(rec, key) then return true end
    return rec.party ~= nil and rec.party.w == key
end

function RM.went(rec, x, y)
    if not RM.ON then return end
    local r = rec.road
    if r ~= nil and r.lx ~= nil and HN.dist2(x, y, r.lx, r.ly) < RM.STEP * RM.STEP then return end
    local p = you()
    if p == nil or not RM.mine(rec, Grudge.key(p)) then return end
    if r == nil then r = { p = {}, at = Places.now(), sx = x, sy = y } rec.road = r end
    if r.lx ~= nil and HN.dist2(x, y, r.lx, r.ly) > 400 * 400 then r.sx, r.sy = x, y end
    r.lx, r.ly = floor(x), floor(y)
    r.p[#r.p + 1], r.p[#r.p + 2] = r.lx, r.ly
    while #r.p > RM.MOST * 2 do table.remove(r.p, 1) table.remove(r.p, 1) end
    RM.count.went = RM.count.went + 1
    if HN.dist2(x, y, r.sx, r.sy) >= RM.LOOK * RM.LOOK then
        if HN.Missions ~= nil and HN.Missions.look ~= nil then HN.tryOnce("roadmap.look", HN.Missions.look, { k = "scout", how = "pass" }, rec, r.sx, r.sy, x, y, Places.now()) end
        r.sx, r.sy = r.lx, r.ly
    end
end
function RM.has(rec) return rec.road ~= nil and floor(#rec.road.p / 2) or 0 end

function RM.finds(rec)
    local out, from = {}, rec.road ~= nil and rec.road.at or 0
    for i = 1, rec.news ~= nil and #rec.news or 0 do
        local q = rec.news[i]
        if q.by == nil and not q.f and (q.at or 0) >= from and Marks.KINDS[q.k] and q.k ~= "dead" and q.k ~= "seen" then out[#out + 1] = q end
    end
    return out
end
function RM.words(finds)
    local names, had, homes, dead = {}, {}, 0, false
    for i = 1, #finds do
        local q = finds[i]
        if q.k == "lives" then homes = homes + 1
        elseif q.k == "thick" then dead = dead or (q.n or 1) >= 2
        elseif q.k == "food" and not had.food then had.food = true names[#names + 1] = T("found_food")
        elseif q.k == "place" then
            local w = HN.Recon ~= nil and HN.Recon.called ~= nil and HN.Recon.called(q) or nil
            if w ~= nil and not had[w] then had[w] = true names[#names + 1] = w end
        end
    end
    if homes > 0 then table.insert(names, min(2, #names + 1), T(homes == 1 and "found_home" or "found_homes")) end
    while #names > 2 do table.remove(names) end
    if #names == 0 then return nil, dead end
    if #names == 1 then return names[1], dead end
    return T("found_two", names[1], names[2]), dead
end

function RM.show(x, y)
    if WorldMapVisited == nil then return end
    local r = RM.SEES
    HN.tryOnce("roadmap.show", function() WorldMapVisited.getInstance():setKnownInSquares(floor(x - r), floor(y - r), floor(x + r), floor(y + r)) end)
end
function RM.reach(rec)
    local s = Air.yourSet()
    local p = you()
    if s == nil or p == nil then return nil end
    local rd = Air.hears(rec, { by = Grudge.key(p), x = s.x, y = s.y, ch = s.ch, r = s.r })
    if rd == nil then return nil end
    local d = sqrt(HN.dist2(rec.x, rec.y, s.x, s.y))
    if d > rd.r then return nil end
    return d / max(1, min(rd.r, s.r))
end
local function finish(rec, t, player)
    local now, n = Places.now(), 0
    local finds = RM.finds(rec)
    for i = 1, #finds do if Marks.add(t.key, finds[i], Store.fullName(rec), now) ~= nil then n = n + 1 end end
    rec.road.p, rec.road.at = {}, now + 1
    RM.telling[rec.id] = nil
    RM.count.told = RM.count.told + 1
    did("told", rec.id, t.n)
    HN.log(Store.fullName(rec) .. " has put " .. t.n .. " stretches of road and " .. n .. " finds on your map (" .. t.how .. ")")
    if HN.proof ~= nil then HN.proof("told you the roads they drove", rec, t.n .. " stretches, " .. n .. " finds, " .. t.how) end
    HN.RT.say(player, T(n > 0 and "road_told_more" or "road_told", rec.first or Store.fullName(rec)))
end
function RM.tell(rec, how)
    local p = you()
    if not RM.ON or p == nil or RM.has(rec) == 0 or RM.telling[rec.id] ~= nil then return false end
    RM.telling[rec.id] = { how = how, key = Grudge.key(p), n = 0, bad = 0 }
    did("begins", rec.id, RM.has(rec))
    return true
end
RM.GAP = 2600
local function says(rec, l, i)
    local thought, things = l[i][1], l[i][2]
    return thought, things, { kind = "map", tells = function()
        if l[i + 1] == nil then RM.tell(rec, "air") return end
        Air.soon_(RM.GAP, function()
            if Store.get(rec.id) == nil or rec.dead or Air.danger(rec) then return end
            Air.speak(rec, says(rec, l, i + 1))
        end)
    end }
end
function RM.answer(rec)
    if RM.has(rec) == 0 or RM.telling[rec.id] ~= nil then return nil end
    local found, dead = RM.words(RM.finds(rec))
    local l = { { "air.mapme", { name = rec.first or Store.fullName(rec), spot = Air.spot(rec.x, rec.y) } } }
    if found ~= nil then l[#l + 1] = { "air.mapfound", { found = found } } end
    if dead then l[#l + 1] = { "air.mapbad" } end
    if #l == 1 then l[2] = { "air.maproads" } end
    l[#l + 1] = { "air.mapsend" }
    did("answers", rec.id, #l)
    return says(rec, l, 1)
end
function RM.ask()
    local p = you()
    if not RM.ON or p == nil then return false end
    local key = Grudge.key(p)
    for id in pairs(RM.who()) do
        local r = Store.get(id)
        if r ~= nil and RM.telling[id] == nil and RM.mine(r, key) and HN.dist2(r.x, r.y, p:getX(), p:getY()) > Air.BESIDE * Air.BESIDE then return true end
    end
    return false
end
local held, heldAt = {}, nil
function RM.who()
    local now = HN.now()
    if heldAt == nil or now - heldAt > 4000 or now < heldAt then
        held, heldAt = {}, now
        for id, r in pairs(Store.records()) do if r.road ~= nil and #r.road.p > 0 and not r.dead and r.x ~= nil then held[id] = true end end
    end
    return held
end

function RM.step(now)
    if not RM.ON or not Store.ready() then return end
    local p = you()
    if p == nil or p:isDead() then return end
    local key = Grudge.key(p)
    for id in pairs(RM.who()) do
        local r, b = Store.get(id), HN.RT.bodies[id]
        if r ~= nil and b ~= nil and RM.telling[id] == nil and r.ride == nil and not Needs.asleep(r) and (r.tv == nil or r.tv.st ~= "go" or r.tv.parked) and RM.has(r) > 0
            and HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) <= RM.NEAR * RM.NEAR and floor(b:getZ()) == floor(p:getZ()) and RM.mine(r, key) and not Air.danger(r) then
            if RM.tell(r, "here") then HN.tryOnce("roadmap.words", function() HN.Talk.say(id, b, HN.Talk.wording("road.back", HN.Talk.manner(r, HN.RT.walkState(id)))) end) end
        end
    end
    for id, t in pairs(RM.telling) do
        local r = Store.get(id)
        if r == nil or r.dead or RM.has(r) == 0 and t.n == 0 then RM.telling[id] = nil
        elseif RM.has(r) == 0 then finish(r, t, p)
        else
            local through = 0
            if t.how == "here" then
                local b = HN.RT.bodies[id]
                if b ~= nil and HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) <= RM.NEAR * RM.NEAR * 4 then through = RM.EACH_HERE end
            else
                local far = not Air.danger(r) and RM.reach(r) or nil
                if far ~= nil and (far < RM.POOR or ZombRand(1000) < RM.POOR_ODDS * 1000) then through = RM.EACH end
            end
            if through == 0 then
                t.bad = t.bad + 1
                if t.bad >= RM.TRY then
                    RM.telling[id] = nil
                    RM.count.lost = RM.count.lost + 1
                    did("lost", id, t.n)
                    HN.log(Store.fullName(r) .. " is not to be heard any more: " .. RM.has(r) .. " stretches of road untold")
                    if t.how == "air" then HN.RT.say(p, T("road_lost", r.first or Store.fullName(r))) end
                end
            else
                t.bad = 0
                for _ = 1, min(through, RM.has(r)) do
                    RM.show(r.road.p[1], r.road.p[2])
                    table.remove(r.road.p, 1) table.remove(r.road.p, 1)
                    t.n = t.n + 1
                end
            end
        end
    end
end
function RM.reset() RM.telling, held, heldAt, RM.last = {}, {}, nil, nil end

if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(RM.reset) end
HN.Sched:add({ name = "roadmap.step", every = 1000, clock = "game", perNpc = false, minRealMs = HN.RT ~= nil and HN.RT.FAST_CAP_MS or nil, fn = function(now) HN.tryOnce("roadmap.step", RM.step, now) end, why = "your people tell you the roads they drove" })

return RM
