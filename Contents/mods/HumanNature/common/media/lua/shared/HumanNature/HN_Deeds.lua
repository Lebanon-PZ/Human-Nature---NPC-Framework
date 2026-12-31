local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Yield"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Meet = require "HumanNature/HN_Meet"
local Feud = require "HumanNature/HN_Feud"
local Defend = require "HumanNature/HN_Defend"
local News = require "HumanNature/HN_News"
local Folk = require "HumanNature/HN_Folk"

local Deeds = {}
HN.Deeds = Deeds

Deeds.ON = true
Deeds.DAYS, Deeds.MOST = 40, 60
Deeds.HEARD, Deeds.HEARD_CLOSE = 14, 28
Deeds.began = {}

local floor, min = math.floor, math.min

function Deeds.all() return Store.houses("deeds") end
function Deeds.get(vic) return Deeds.all()[vic] end

News.kinds.killed = { stale = 60 * 1440, worth = 11, bend = "why" }
News.words.killed = function(p, place, ago)
    local who = p.who ~= nil and Store.get(p.who) == nil and p.wn == "you" and "You" or tostring(p.wn or "Somebody")
    return who .. " killed " .. tostring(p.vn or "somebody") .. (p.j == "first" and ", who started it" or "") .. ". It was " .. place .. ", " .. ago .. "."
end

local started = Bond.started
Bond.started = function(id)
    Deeds.began[id] = HN.now()
    return started(id)
end
Defend.startHook = Bond.started

function Deeds.note(rec, by, byName, x, y, saw)
    if not Deeds.ON or rec == nil or by == nil then return 0 end
    local at = Deeds.began[rec.id]
    local vn, n = Store.fullName(rec), 0
    Deeds.all()[rec.id] = { by = by, n = byName, vn = vn, grp = rec.grp, hh = rec.hh, at = Places.now(), x = floor(x), y = floor(y),
        first = at ~= nil and HN.now() - at <= Bond.STARTED_MS or nil }
    for id in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walk[id]
        if r ~= nil and st ~= nil and id ~= rec.id and id ~= by and not st.asleep and saw(id, st) then
            News.note(r, "killed", x, y, { who = by, wn = byName, vic = rec.id, vn = vn, j = Bond.sawStart(st, rec.id) and "first" or nil })
            n = n + 1
        end
    end
    HN.log(vn .. " was killed by " .. byName .. ": " .. n .. " saw it")
    if HN.proof ~= nil and n > 0 then HN.proof("a killing was seen", rec, byName .. ", seen by " .. n) end
    return n
end

local byOne = Feud.struckBy
Feud.struckBy = function(id, rec, body, aid, w, dmg, part, fell, killed, words)
    local out = byOne(id, rec, body, aid, w, dmg, part, fell, killed, words)
    local a = killed and Store.get(aid) or nil
    if a ~= nil then
        HN.tryOnce("deeds.note", Deeds.note, rec, aid, Store.fullName(a), body:getX(), body:getY(), function(_, st) return Meet.sees(st, aid, HN.now()) end)
    end
    return out
end
local byYou = HN.RT.struckBy
HN.RT.struckBy = function(id, rec, body, wielder, w, dmg, part, fell, killed, words)
    local out = byYou(id, rec, body, wielder, w, dmg, part, fell, killed, words)
    if killed and rec ~= nil and wielder ~= nil and instanceof(wielder, "IsoPlayer") then
        HN.tryOnce("deeds.note", Deeds.note, rec, Grudge.key(wielder), "you", body:getX(), body:getY(), function(_, st) return st.seesPlayer == true end)
    end
    return out
end

function Deeds.learnt(rec, p)
    if p.k ~= "killed" or p.by == nil or p.who == nil or p.who == rec.id then return end
    if p.vic ~= nil then HN.tryOnce("deeds.folk", Folk.learns, rec, p.vic, p.vn, false, nil) end
    if p.j == "first" then return end
    local most = Deeds.HEARD
    for _, g in ipairs(rec.gone or {}) do if g.id == p.vic and g.close then most = Deeds.HEARD_CLOSE end end
    local v = min(most * News.belief(p) * Bond.forgive(rec, p.who), most - Grudge.level(rec, p.who))
    if v < 0.5 then return end
    Grudge.add(rec, p.who, v, nil, { k = "told", what = "killing " .. tostring(p.vn) })
    Grudge.scare(rec, p.who, v * 0.5)
end
local learned = News.learnHook
News.learnHook = function(rec, p)
    if learned ~= nil then learned(rec, p) end
    if Deeds.ON then HN.tryOnce("deeds.learnt", Deeds.learnt, rec, p) end
end

function Deeds.knows(rec, vic)
    for _, p in ipairs(rec.news or {}) do
        if p.k == "killed" and p.vic == vic and not p.f and News.belief(p) >= News.LEAST then return p end
    end
    return nil
end

function Deeds.tidy()
    local old, n, first, fid = {}, 0, nil, nil
    for id, d in pairs(Deeds.all()) do
        n = n + 1
        if Places.now() - d.at > Deeds.DAYS * 1440 then old[#old + 1] = id end
        if first == nil or d.at < first then first, fid = d.at, id end
    end
    if #old == 0 and n > Deeds.MOST then old[1] = fid end
    for i = 1, #old do Deeds.all()[old[i]] = nil end
end
HN.Sched:onClock("day", "deeds.day", function() if Store.ready() then Deeds.tidy() end end, false)
Events.OnGameStart.Add(function() Deeds.began = {} end)

return Deeds
