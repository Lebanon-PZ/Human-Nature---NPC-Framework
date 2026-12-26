-- HN_Band.lua (spawning-plan.md S6): people who are together for a reason, and the story of it.
--
-- Joe, 2026-12-25: "A-life had factions. Which was garbage. Groups should have a backstory, and a
-- reason why they are together at spawn. Like family, coworkers, friends, whatever. They can talk
-- about it." So nobody here belongs to a faction. A band is two to four people who were already
-- together when you first hear of them, and what they share is one story:
--   k       why they are together: "family", "friends", "work" or "neighbors"
--   at      where they were when it started ("at a cookout", "at the diner": Band.AT, Band.WORK_AT)
--   town    the Knox town they are from (family and neighbors: the same for all of them)
--   lost    whom they lost together, if anybody: { w = "mother", n = "Ruth" }
-- It is kept once, in the save (the root's "bands": id -> story), and each member has rec.band.
-- What each is to each other is theirs (rec.kin[id]: "sibling", "cousin", "partner", "friend",
-- "coworker", "neighbor"). Each tells it in their own voice (writing/kin.txt), and always the same way.
--
-- It matters: kin trust each other for good, by how near they are (Band.TRUST, on top of whatever
-- happens between them: HN_Bond.more). Everything that reads trust follows: who shares food, who
-- comes along, who moves out after a quarrel (HN_House.check). So a family holds together through
-- a hungry week that parts people who only worked together.
--
-- Later groups have no story written for them. Theirs is what really happened: when they first
-- met (HN_Meet), and what the other did for them that counts most (HN_Bond.reason: saved them,
-- treated them, fed them, fought beside them). Band.with picks whom they would speak of.
--
-- Call rate: Band.make when a band is made (the start of a world, an arrival). The rest when a
-- talk asks: a handful of table reads.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Past = require "HumanNature/HN_Past"
local Thread = require "HumanNature/HN_Thread"

local Band = {}
HN.Band = Band

Band.TRUST = { partner = 30, sibling = 25, cousin = 18, friend = 15, neighbor = 9, coworker = 7 }
Band.KNOWN_DAYS = { family = 4000, friends = 1500, neighbors = 900, work = 600 } -- how long they have known each other
Band.AT = {
    family = { "at home", "at a family cookout", "at the lake", "in church", "on the road to Louisville" },
    friends = { "at a bar", "at a ball game", "at the lake", "at a cookout", "on a hunting trip" },
    neighbors = { "out in our yards", "at a block party", "in our driveways" },
}
Band.WORK_AT = { builder = "on a building site", care = "at the clinic", law = "at the station", army = "on base", fire = "at the firehouse",
    land = "out on the farm", kitchen = "at the diner", thief = "on a job", nothing = "at the job center", other = "at work" }
Band.LOST = { family = { "mother", "father", "brother", "sister", "aunt", "uncle" }, friends = { "friend" }, neighbors = { "neighbor" }, work = { "boss", "workmate" } }
Band.LOST_CHANCE = 0.7
Band.rollHook = nil -- fn() -> 0 to 1: a test's dice

local floor = math.floor
local function roll()
    if Band.rollHook ~= nil then return Band.rollHook() end
    return ZombRand(10000) / 10000
end
local function oneOf(list) return list[math.min(#list, 1 + floor(roll() * #list))] end
local function all() return Store.houses("bands") end

function Band.of(rec) return rec ~= nil and rec.band ~= nil and all()[rec.band] or nil end

-- What b is to a, by the band's kind and who they are.
local function tie(kind, a, b, n)
    if kind == "work" then return "coworker" end
    if kind == "neighbors" then return "neighbor" end
    if kind == "friends" then return "friend" end
    if n == 2 and a.female ~= b.female and roll() < 0.55 then return "partner" end
    return roll() < 0.7 and "sibling" or "cousin"
end

-- These people are a band. kind: "family", "friends", "work", "neighbors". Returns its story.
function Band.make(list, kind, now)
    now = now or Places.now()
    local t = all()
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    local id = "b" .. tostring(list[1].id) .. "_" .. n
    local s = { k = kind, made = floor(now), who = {} }
    s.at = kind == "work" and (Band.WORK_AT[Past.work(list[1])] or Band.WORK_AT.other) or oneOf(Band.AT[kind] or Band.AT.friends)
    if kind == "family" or kind == "neighbors" then s.town = Past.town(list[1]) end
    if roll() < Band.LOST_CHANCE then
        s.lost = { w = oneOf(Band.LOST[kind] or Band.LOST.friends) }
        local woman = s.lost.w == "mother" or s.lost.w == "sister" or s.lost.w == "aunt" or (s.lost.w ~= "father" and s.lost.w ~= "brother" and s.lost.w ~= "uncle" and roll() < 0.5)
        s.lost.n = HN.tryOnce("band.name", function() return SurvivorFactory.getRandomForename(woman) end) or (woman and "Ruth" or "Earl")
    end
    t[id] = s
    for i = 1, #list do
        local a = list[i]
        s.who[i] = a.id
        a.band, a.kin = id, a.kin or {}
        if s.town ~= nil and a.from == nil then a.town = s.town end
        for j = 1, #list do
            local b = list[j]
            if j > i then
                local k = tie(kind, a, b, #list)
                a.kin[b.id] = k
                b.kin = b.kin or {}
                b.kin[a.id] = k
                -- (a family has one surname; a partner took it more often than not)
                if k == "sibling" or k == "cousin" or (k == "partner" and roll() < 0.6) then b.last = list[1].last end
            end
            if j ~= i then -- (they have known each other for years)
                local m = Meet.face(a, b.id, now)
                m.n, m.f = 30, now - (Band.KNOWN_DAYS[kind] or 600) * 1440
            end
        end
    end
    return s, id
end
function Band.kin(rec, id) return rec.kin ~= nil and rec.kin[id] or nil end

-- Kin trust each other, whatever else has happened between them (on top of the rest: HN_Bond).
local more = Bond.more
Bond.more = function(rec, who, now)
    local v = more ~= nil and more(rec, who, now) or 0
    local k = rec.kin ~= nil and rec.kin[who] or nil
    if k ~= nil then v = v + (Band.TRUST[k] or 0) end
    return v
end
-- Somebody from a family or a street says the town they share; somebody from outside says theirs.
local town = Past.townHook
Past.townHook = function(rec)
    if rec.from ~= nil then return rec.from end
    if rec.town ~= nil then return rec.town end
    if town ~= nil then return town(rec) end
    return nil
end

---------------------------------------------------------------------------
-- For the talk
---------------------------------------------------------------------------

-- Those of their band who are alive, not counting themselves.
function Band.mates(rec)
    local s, out = Band.of(rec), {}
    for i = 1, s ~= nil and #s.who or 0 do
        local o = Store.get(s.who[i])
        if o ~= nil and o.id ~= rec.id then out[#out + 1] = o end
    end
    return out
end
-- Somebody they live or travel with who is not of their band: the one they hold most for. For
-- people who came together later: their story is what happened.
function Band.with(rec)
    local best, bv = nil, nil
    local function look(id)
        local o = Store.get(id)
        if o ~= nil and id ~= rec.id and (rec.kin == nil or rec.kin[id] == nil) then
            local v = Bond.trust(rec, id)
            if bv == nil or v > bv then best, bv = o, v end
        end
    end
    if rec.party ~= nil and rec.party.lost == nil then look(rec.party.w) end
    local l = HN.Party ~= nil and HN.Party.of(rec.id) or nil
    for i = 1, l ~= nil and #l or 0 do look(l[i]) end
    if rec.hh ~= nil and HN.House ~= nil then
        local m = HN.House.members(rec.hh)
        for i = 1, #m do look(m[i]) end
    end
    return best
end

local WORD = { sibling = { "my sister", "my brother" }, cousin = { "my cousin", "my cousin" }, partner = { "my wife", "my husband" },
    friend = { "my friend", "my friend" }, neighbor = { "my neighbor", "my neighbor" }, coworker = { "", "" } }
-- "my sister Anna", "Tom", "my wife Ann and my cousin Joe".
function Band.names(rec, list)
    local out = {}
    for i = 1, #list do
        local o = list[i]
        local w = WORD[rec.kin ~= nil and rec.kin[o.id] or ""]
        local word = w ~= nil and w[o.female and 1 or 2] or ""
        if word == "my wife" and o.last ~= rec.last then word = "my girl" elseif word == "my husband" and o.last ~= rec.last then word = "my man" end
        out[i] = (word ~= "" and word .. " " or "") .. tostring(o.first)
    end
    -- (it opens a sentence wherever it is used with a word like "my sister": writing/kin.txt)
    local text = #out <= 1 and out[1] or table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
    return text ~= nil and string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2) or nil
end
function Band.ago(mins)
    local d = floor(mins / 1440)
    if d < 1 then return "today" end
    if d == 1 then return "yesterday" end
    if d < 14 then return d .. " days ago" end
    if d < 60 then return floor(d / 7) .. " weeks ago" end
    return "months ago"
end

local function story(c) return Band.of(c.rec) end
local function kind(k) return function(c) local s = story(c) return s ~= nil and s.k == k and #Band.mates(c.rec) > 0 end end
Thread.facts["band.family"] = kind("family")
Thread.facts["band.friends"] = kind("friends")
Thread.facts["band.work"] = kind("work")
Thread.facts["band.neighbors"] = kind("neighbors")
Thread.facts["band.lost"] = function(c) local s = story(c) return s ~= nil and s.lost ~= nil end
Thread.facts["band.alone"] = function(c) return story(c) ~= nil and #Band.mates(c.rec) == 0 end
-- (came together later: no story written, only what happened)
local function later(c)
    local s = story(c)
    if s ~= nil and #Band.mates(c.rec) > 0 then return nil end
    return Band.with(c.rec)
end
Thread.facts["band.met"] = function(c) return later(c) ~= nil end
Thread.facts["band.has"] = function(c) return story(c) ~= nil or later(c) ~= nil end
local DEED = { ["killed a zombie that was after them"] = "saved", ["treated their wound"] = "treated", ["gave them something they needed"] = "fed", ["fought beside them"] = "beside" }
local function deed(c)
    local o = later(c)
    if o == nil then return nil end
    return DEED[Bond.reason(c.rec, o.id) or ""]
end
Thread.facts["band.saved"] = function(c) return deed(c) == "saved" end
Thread.facts["band.treated"] = function(c) return deed(c) == "treated" end
Thread.facts["band.fed"] = function(c) return deed(c) == "fed" end
Thread.facts["band.beside"] = function(c) return deed(c) == "beside" end
Thread.slots["mates"] = function(c)
    local l = Band.mates(c.rec)
    if #l > 0 then return Band.names(c.rec, l) end
    local o = later(c)
    return o ~= nil and tostring(o.first) or nil
end
Thread.slots["bandat"] = function(c) local s = story(c) return s ~= nil and s.at or nil end
Thread.slots["bandlost"] = function(c)
    local s = story(c)
    if s == nil or s.lost == nil then return nil end
    if s.k == "family" then return "our " .. s.lost.w .. ", " .. tostring(s.lost.n) end
    if s.k == "work" then return (s.lost.w == "boss" and "the boss, " or "one of us, ") .. tostring(s.lost.n) end
    return "a " .. s.lost.w .. " of ours, " .. tostring(s.lost.n)
end
Thread.slots["metago"] = function(c)
    local o = later(c)
    local m = o ~= nil and Meet.met(c.rec, o.id) or nil
    return m ~= nil and Band.ago(c.min - m.f) or "a while back"
end

return Band
