local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Paper = require "HumanNature/HN_Paper"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local News = require "HumanNature/HN_News"
local Happen = require "HumanNature/HN_Happen"
local Scout = require "HumanNature/HN_Scout"
local Mission = require "HumanNature/HN_Mission"
local Missions = require "HumanNature/HN_Missions"

local Recon = {}
HN.Recon = Recon

local DAY = 1440
Recon.ON = true
Recon.SEE = 34
Recon.NIGHT, Recon.FOG, Recon.RUN = 0.35, 0.65, 0.45
Recon.EAGLE, Recon.SHORT = 1.3, 0.55
Recon.PLAIN = { house = true, building = true, office = true, motel = false }
Recon.MOST = 5
Recon.TOP = 0.75
Recon.STEADY = 45
Recon.MOVE = { 0.45, 1 }
Recon.SIDE = 0.6
Recon.STALE = 4 * DAY
Recon.rollHook = nil
Recon.count = { seen = 0, close = 0 }

News.kinds.place = { stale = 12 * DAY, worth = 2.5, bend = "none" }
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function roll()
    if Recon.rollHook ~= nil then return Recon.rollHook() end
    return ZombRand(10000) / 10000
end

function Recon.skill(rec)
    local lv = ((Skills.level(rec, "PlantScavenging") or 0) + (Skills.level(rec, "Sneak") or 0) + (Skills.level(rec, "Lightfoot") or 0)) / 3
    local v = 0.42 + lv * 0.06 + (Traits.personality(rec, "nerve") - 50) * 0.002 + (Traits.personality(rec, "caution") - 50) * 0.001
    if Traits.has(rec, "base:eagleeyed") then v = v + 0.15 end
    if Traits.has(rec, "base:shortsighted") then v = v - 0.15 end
    return max(0.05, min(0.95, v))
end
function Recon.light(rec, m)
    local v = 1
    if Paper.isNight(HN.hourOfDay()) then v = v * (Traits.has(rec, "base:nightvision") and (1 + Recon.NIGHT) / 2 or Recon.NIGHT) end
    local fog = HN.tryOnce("recon.fog", function() return getClimateManager():getFogIntensity() end)
    if type(fog) == "number" then v = v * (1 - Recon.FOG * max(0, min(1, fog))) end
    local tv = rec.tv
    if m ~= nil and m.early == "danger" or tv ~= nil and tv.why == "danger" then v = v * Recon.RUN end
    return v
end
function Recon.eyes(rec, m)
    local v = Recon.light(rec, m)
    if Traits.has(rec, "base:eagleeyed") then v = v * Recon.EAGLE elseif Traits.has(rec, "base:shortsighted") then v = v * Recon.SHORT end
    return v
end

local facts = {}
function Recon.forget() facts = {} end
local function fact(def)
    local f = facts[def]
    if f == nil then
        f = { b = def:getIDString(), x0 = def:getX(), y0 = def:getY(), x1 = def:getX2(), y1 = def:getY2(), def = def }
        facts[def] = f
    end
    return f
end
local function kind(f)
    if f.k == nil then f.k = Scout.kind(f.def) end
    return f.k
end
local function buildings(x0, y0, x1, y1)
    local w = getWorld ~= nil and getWorld() or nil
    local g = w ~= nil and w:getMetaGrid() or nil
    local out = {}
    if g == nil then return out end
    local all = ArrayList.new()
    g:getBuildingsIntersecting(floor(x0), floor(y0), max(1, floor(x1 - x0)), max(1, floor(y1 - y0)), all)
    for i = 0, all:size() - 1 do
        local def = all:get(i)
        if not def:isUserDefined() then out[#out + 1] = fact(def) end
    end
    return out
end
local function wall(f, x, y)
    local wx, wy = max(f.x0, min(f.x1, x)), max(f.y0, min(f.y1, y))
    return wx, wy, sqrt(HN.dist2(x, y, wx, wy))
end
local function hides(f, ax, ay, bx, by)
    local t0, t1 = 0, 1
    local dx, dy = bx - ax, by - ay
    local function clip(p, q)
        if p == 0 then return q >= 0 end
        local r = q / p
        if p < 0 then if r > t1 then return false end if r > t0 then t0 = r end
        else if r < t0 then return false end if r < t1 then t1 = r end end
        return true
    end
    return clip(-dx, ax - f.x0) and clip(dx, f.x1 - ax) and clip(-dy, ay - f.y0) and clip(dy, f.y1 - ay) and t0 < t1
end
local function middle(f) return floor((f.x0 + f.x1) / 2), floor((f.y0 + f.y1) / 2) end

local function outside(f)
    local cell, smashed, boarded, side = getCell(), 0, 0, 0
    if cell:getGridSquare(floor(f.x0), floor(f.y0), 0) == nil or cell:getGridSquare(floor(f.x1), floor(f.y1), 0) == nil then return nil end
    local doors = {}
    local function at(x, y, dx, dy, s)
        local a, b = cell:getGridSquare(x, y, 0), cell:getGridSquare(x + dx, y + dy, 0)
        if a == nil or b == nil then return end
        local w = a:getWindowTo(b)
        if w ~= nil and instanceof(w, "IsoWindow") then
            if w:isBarricaded() then boarded = boarded + 1 elseif w:isSmashed() then smashed = smashed + 1 end
        end
        if a:getDoorTo(b) ~= nil then doors[s] = true end
    end
    local x0, y0, x1, y1 = floor(f.x0), floor(f.y0), floor(f.x1) - 1, floor(f.y1) - 1
    for x = x0, x1 do at(x, y0, 0, -1, "n") at(x, y1, 0, 1, "s") end
    for y = y0, y1 do at(x0, y, -1, 0, "w") at(x1, y, 1, 0, "e") end
    for _ in pairs(doors) do side = side + 1 end
    return { smashed = smashed >= 2 or nil, boarded = boarded >= 2 or nil }, side >= 2
end

local function known(rec, b)
    for i = 1, rec.news ~= nil and #rec.news or 0 do local p = rec.news[i] if p.k == "place" and p.b == b and not p.f then return p end end
    return nil
end
Recon.known = known
function Recon.fade(p, now) return p.rat ~= nil and (p.rsure or 0) * 0.5 ^ (max(0, now - p.rat) / Recon.STALE) or 0 end

function Recon.note(rec, f, now, more)
    local x, y = middle(f)
    local old = known(rec, f.b)
    local p = { b = f.b, w = kind(f), tier = 1 }
    if old ~= nil and old.by == nil then for _, k in ipairs({ "tier", "read", "move", "rat", "rsure", "back", "smashed", "boarded" }) do p[k] = old[k] end end
    for k, v in pairs(more or {}) do p[k] = v end
    if more ~= nil and more.tier == 2 then p.read, p.move, p.back = more.read, more.move, more.back or p.back end
    local out = HN.tryOnce("recon.outside", outside, f)
    if out ~= nil then p.smashed, p.boarded = out.smashed, out.boarded end
    if old == nil then
        local n, last, li = 0, nil, nil
        for i = 1, rec.news ~= nil and #rec.news or 0 do
            local q = rec.news[i]
            if q.k == "place" then n = n + 1 if last == nil or q.at < last then last, li = q.at, i end end
        end
        if n >= Recon.MOST then table.remove(rec.news, li) end
    end
    return News.note(rec, "place", x, y, p)
end

function Recon.pass(m, rec, ax, ay, bx, by, now)
    if not Recon.ON then return end
    local R = Recon.SEE * Recon.eyes(rec, m)
    if R < 4 then return end
    local l = buildings(min(ax, bx) - R, min(ay, by) - R, max(ax, bx) + R, max(ay, by) + R)
    local dx, dy = bx - ax, by - ay
    local len2, skill = dx * dx + dy * dy, nil
    for i = 1, #l do
        local f = l[i]
        local x, y = middle(f)
        local t = len2 > 0 and max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / len2)) or 0
        local px, py = ax + dx * t, ay + dy * t
        local wx, wy, d = wall(f, px, py)
        if d <= R and not Recon.PLAIN[kind(f)] then
            local seen = true
            for j = 1, #l do if j ~= i and seen and hides(l[j], px, py, wx, wy) then seen = false end end
            skill = skill or Recon.skill(rec)
            if seen and roll() < min(0.97, 1 - (d / R) * (1 - skill)) then
                Recon.count.seen = Recon.count.seen + 1
                Recon.note(rec, f, now)
            end
        end
    end
end

function Recon.close(m, rec, f, now)
    local s, light = Recon.skill(rec), min(1, Recon.light(rec, m))
    local clear = s * (0.4 + 0.6 * light)
    local x, y = middle(f)
    local more = { tier = 2, rat = floor(now) }
    local gone = Paper.gone()[f.b] ~= nil or Store.houses("real")[f.b] ~= nil or f.def:isHasBeenVisited()
    if roll() < 0.45 + clear * 0.55 then
        if roll() > 0.55 + clear * 0.45 then gone = not gone end
        more.read = gone and "looted" or "undisturbed"
    end
    local v, n = Happen.thick(x, y, now), 0
    for i = 1, #Recon.MOVE do if v >= Recon.MOVE[i] then n = i end end
    local nerve = Traits.personality(rec, "nerve")
    if nerve < Recon.STEADY and roll() < (Recon.STEADY - nerve) / Recon.STEADY then n = min(2, n + 1)
    elseif n > 0 and roll() > 0.6 + clear * 0.4 then n = n - 1 end
    more.move = n > 0 and n or nil
    more.rsure = floor(min(Recon.TOP, 0.25 + clear * 0.6) * 100) / 100
    if s >= Recon.SIDE and roll() < s then
        local _, side = HN.tryOnce("recon.side", outside, f)
        if side then more.back = true end
    end
    Recon.count.close = Recon.count.close + 1
    return Recon.note(rec, f, now, more)
end
function Recon.look(m, rec, x, y, r, now)
    if not Recon.ON then return 0 end
    local l, near = buildings(x - r, y - r, x + r, y + r), {}
    for i = 1, #l do
        local _, _, d = wall(l[i], x, y)
        if d <= r and not Recon.PLAIN[kind(l[i])] then near[#near + 1] = { f = l[i], d = d } end
    end
    table.sort(near, function(a, b) if a.d ~= b.d then return a.d < b.d end return tostring(a.f.b) < tostring(b.f.b) end)
    local n = min(#near, Recon.skill(rec) >= 0.5 and 2 or 1)
    for i = 1, n do Recon.close(m, rec, near[i].f, now) end
    return n
end

local look = Missions.look
Missions.look = function(m, rec, ax, ay, bx, by, now)
    look(m, rec, ax, ay, bx, by, now)
    HN.tryOnce("recon.pass", Recon.pass, m, rec, ax, ay, bx, by, now)
end
for _, k in ipairs({ "patrol", "scout", "visit", "scavenge" }) do Mission.kinds[k].along = function(...) return Missions.look(...) end end
Missions.eyesHook = function(rec, m) return Recon.ON and Recon.eyes(rec, m) or 1 end
Missions.thickHook = function(rec, n)
    local nerve = Traits.personality(rec, "nerve")
    if nerve < Recon.STEADY and roll() < (Recon.STEADY - nerve) / Recon.STEADY then return min(3, n + 1) end
    return n
end
local S = Mission.kinds.scout
local there = S.there
S.there = function(m, recs, now)
    there(m, recs, now)
    if recs[1] ~= nil and m.how ~= "pass" then HN.tryOnce("recon.look", Recon.look, m, recs[1], m.x, m.y, m.r or Recon.R, now) end
end
Recon.R = 70
function Recon.words(p)
    local l = {}
    local function add(w, on) if on and #l < 3 then l[#l + 1] = w end end
    add("looted", p.read == "looted") add("still", p.read == "undisturbed")
    add("busy", p.move == 2) add("dead", p.move == 1)
    add("back", p.back) add("boarded", p.boarded) add("broken", p.smashed)
    return l
end
local learned = News.learnHook
News.learnHook = function(rec, p)
    if learned ~= nil then learned(rec, p) end
    local m = p.k == "place" and p.by == nil and rec.mis ~= nil and Mission.of(rec) or nil
    if m == nil or m.tell == nil then return end
    for i = #m.tell, 1, -1 do
        local q = m.tell[i]
        if q.b == p.b then
            q.lk, q.rd, q.nv = p.tier, Recon.words(p), Traits.personality(rec, "nerve") < Recon.STEADY or nil
            q.sure = p.tier == 2 and p.rsure or floor((0.5 + Recon.skill(rec) * 0.5) * 100) / 100
            return
        end
    end
end
local NAMES = { gas = "a gas station", gun = "a gun store", tools = "a tool store", eat = "a place to eat", police = "a police station", army = "an army post", hospital = "a clinic", fire = "a fire station",
    garage = "a car workshop", grocery = "a grocery", store = "a store" }
function Recon.called(p) return NAMES[p.w] end
News.words.place = function(p, place)
    local s = "There is " .. (NAMES[p.w] or "a " .. tostring(p.w)) .. " " .. place .. "."
    if p.read ~= nil then s = s .. (p.read == "looted" and " It looks looted." or " It looks undisturbed.") end
    if p.move ~= nil then s = s .. (p.move >= 2 and " A lot is moving about there." or " Something is moving about there.") end
    return s
end

function Recon.reset()
    Recon.forget()
    for k in pairs(Recon.count) do Recon.count[k] = 0 end
end
Events.OnGameStart.Add(function() HN.tryOnce("recon.reset", Recon.reset) end)

return Recon
