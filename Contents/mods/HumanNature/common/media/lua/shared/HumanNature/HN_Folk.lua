-- HN_Folk.lua (v0.2.120, dialogue-plan.md section 7, "Other people"): the people they know, for
-- the talk: a friend, somebody they can't stand, somebody they fear, somebody who is dead, and
-- whoever is standing here.
--
-- All of it is what they really hold (HN_Grudge, HN_Bond): the one they trust most, the one they
-- hold most against, the one they fear most. Of a third person they know what they have seen
-- (Folk.saw: that one killed somebody, stole, helped them).
-- The dead: when a survivor dies, everybody who knew them (a friend, somebody they lived or
-- travelled with, or met often) keeps the name, when, and whether they were close (rec.gone).
-- Did they see it? Those who saw them a moment before.
--
-- You can speak for or against somebody (vouch, smear): it counts a little, by how far they trust
-- you, as hearsay does (HN_Chat). And it is remembered who said it (rec.heard).
--
-- Call rate: when a talk asks: one pass over whom they hold something about (a handful). A death:
-- one pass over everybody.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"

local Folk = {}
HN.Folk = Folk

Folk.FRIEND, Folk.RIVAL, Folk.FEARED = 10, 6, 10
Folk.NEAR = 8
Folk.LIKED = 5
Folk.FRESH = 6 * 1440          -- a death is fresh for so many game minutes
Folk.GONE_MOST = 5
Folk.missHook = nil             -- fn(r, rec, close, met) -> true: r does not know yet (HN_Air)
Folk.WORD = 12                 -- what you say of somebody weighs as much as a tale of this

-- What they saw a third person do: "killed", "stole" or "helped".
function Folk.saw(rec, oid, what)
    rec.seen = rec.seen or {}
    rec.seen[oid] = rec.seen[oid] or {}
    rec.seen[oid][what] = Places.now()
end
function Folk.knows(rec, oid, what) return rec.seen ~= nil and rec.seen[oid] ~= nil and rec.seen[oid][what] ~= nil end

-- One of them learns that somebody is dead (did: the dead one's id; sees: they saw it happen).
-- Kept only by those who knew them. (Split out for HN_News: word of a death that reaches them later.)
function Folk.learns(r, did, name, sees, st)
    local now = Places.now()
    local m = Meet.met(r, did)
    local close = Party.kin(r, did) or Bond.trust(r, did) >= Folk.FRIEND and Grudge.goodLevel(r, did) > 0
    if sees then
        r.sawDeath = now
        if HN.Mood ~= nil then HN.tryOnce("mood.death", HN.Mood.sawDeath, r, st, close) end
    end
    if close or m ~= nil and (m.n or 1) >= 3 then
        r.gone = r.gone or {}
        for i = 1, #r.gone do if r.gone[i].name == name then return end end -- (they knew already)
        r.gone[#r.gone + 1] = { name = name, at = now, close = close or nil, saw = sees or nil }
        if #r.gone > Folk.GONE_MOST then table.remove(r.gone, 1) end
        if close and HN.Mood ~= nil then HN.tryOnce("mood.grief", HN.Mood.grief, r, name) end
        HN.dlog(Store.fullName(r) .. " has lost " .. name .. (close and ", who was close to them" or ""))
    end
end
-- Hook: Folk.hears, fn(r, rec, body) -> does this one know of the death at once, without having
-- seen it? Unset: everybody does, as before. HN_World sets it: only those who were there; the
-- rest when the news reaches them.
Folk.hears = nil
-- Somebody is dead. body: where they fell, or nil far away.
function Folk.died(rec, body)
    local name = Store.fullName(rec)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id then
            local st = HN.RT.walk[id]
            local sees = body ~= nil and st ~= nil and Meet.sees(st, rec.id)
            -- (radio: those with a set go on calling, and only wonder. The rest learn it when they were there or when word reaches them)
            local close = Party.kin(r, rec.id) or Bond.trust(r, rec.id) >= Folk.FRIEND and Grudge.goodLevel(r, rec.id) > 0
            local wonders = not sees and Folk.missHook ~= nil and HN.tryOnce("folk.miss", Folk.missHook, r, rec, close, Meet.met(r, rec.id) ~= nil) == true
            if not wonders and (sees or Folk.hears == nil or Folk.hears(r, rec, body)) then Folk.learns(r, rec.id, name, sees, st) end
        end
    end
end
function Folk.gone(rec)
    local best = nil
    for i = 1, rec.gone ~= nil and #rec.gone or 0 do
        local g = rec.gone[i]
        if best == nil or g.close and not best.close or (g.close == best.close and g.at > best.at) then best = g end
    end
    return best
end

local function pick(c)
    if c.folk ~= nil then return c.folk end
    local f = {}
    c.folk = f
    local rec, bf, br, bs = c.rec, nil, nil, nil
    for who in pairs(rec.gr or {}) do
        if who ~= c.who and Store.get(who) ~= nil then
            local t, h, s = Bond.trust(rec, who), Grudge.level(rec, who), Bond.fear(rec, who)
            if t >= Folk.FRIEND and Grudge.goodLevel(rec, who) > 0 and (bf == nil or t > bf) then f.friend, bf = who, t end
            if h >= Folk.RIVAL and (br == nil or h > br) then f.rival, br = who, h end
            if s >= Folk.FEARED and (bs == nil or s > bs) then f.feared, bs = who, s end
        end
    end
    local x, y, z, bestD = c.body:getX(), c.body:getY(), math.floor(c.body:getZ()), nil
    for id, b in pairs(HN.RT.bodies) do
        if id ~= c.id and Store.get(id) ~= nil and math.floor(b:getZ()) == z then
            local d = HN.dist2(x, y, b:getX(), b:getY())
            if d <= Folk.NEAR * Folk.NEAR and (bestD == nil or d < bestD) and Meet.sees(c.st, id, c.now) then f.other, bestD = id, d end
        end
    end
    return f
end
Folk.pick = pick
local function some(k) return function(c) return pick(c)[k] ~= nil end end
local function named(k) return function(c) local id = pick(c)[k] return id ~= nil and Store.fullName(Store.get(id)) or nil end end
Thread.facts["has.friend"] = some("friend")
Thread.facts["has.rival"] = some("rival")
Thread.facts["has.feared"] = some("feared")
-- (v0.3.0) were they there when it happened?
Thread.facts["gone.fresh"] = function(c) local g = Folk.gone(c.rec) return g ~= nil and c.min - g.at < Folk.FRESH end
Thread.facts["gone.saw"] = function(c) local g = Folk.gone(c.rec) return g ~= nil and g.saw == true end
Thread.facts["has.gone"] = function(c) return Folk.gone(c.rec) ~= nil end
Thread.facts["grief.fresh"] = function(c) local g = Folk.gone(c.rec) return g ~= nil and g.close == true and c.min - g.at < Folk.FRESH end
Thread.facts["grief.old"] = function(c) local g = Folk.gone(c.rec) return g ~= nil and g.close == true and c.min - g.at >= Folk.FRESH end
Thread.facts["saw.death"] = function(c) return c.rec.sawDeath ~= nil and c.min - c.rec.sawDeath < 10 * 1440 end
Thread.facts["other.near"] = some("other")
local function other(fn) return function(c) local id = pick(c).other return id ~= nil and fn(c, id) == true end end
Thread.facts["other.liked"] = other(function(c, id) return Bond.trust(c.rec, id) >= Folk.LIKED end)
Thread.facts["other.disliked"] = other(function(c, id) return Bond.trust(c.rec, id) <= -Folk.LIKED end)
Thread.facts["other.kin"] = other(function(c, id) return Party.kin(c.rec, id) end)
Thread.facts["other.killed"] = other(function(c, id) return Folk.knows(c.rec, id, "killed") end)
Thread.facts["other.stole"] = other(function(c, id) return Folk.knows(c.rec, id, "stole") end)
Thread.facts["other.helped"] = other(function(c, id) return Folk.knows(c.rec, id, "helped") end)
Thread.facts["you.know.other"] = other(function(c, id) return Talk.knowsName(Store.get(id), c.player) end)
Thread.facts["met.often"] = function(c) local m = Meet.met(c.rec, c.who) return m ~= nil and (m.n or 1) >= 4 end
Thread.facts["met.others"] = function(c)
    for who in pairs(c.rec.met or {}) do if who ~= c.who then return true end end
    return false
end
local function lastSeen(c)
    local best, id = nil, nil
    for who, e in pairs(c.st.ppl or {}) do
        if c.now - e.at > Meet.FORGET_MS and (best == nil or e.at > best.at) then best, id = e, who end
    end
    return best, id
end
Thread.facts["seen.other"] = function(c) return lastSeen(c) ~= nil end
Thread.slots["otherway"] = function(c) local e = lastSeen(c) return e ~= nil and getText(Thread.way(e.x - c.body:getX(), e.y - c.body:getY())) or nil end
Thread.slots["friend"] = named("friend")
Thread.slots["rival"] = named("rival")
Thread.slots["feared"] = named("feared")
Thread.slots["other"] = function(c) return c.other or named("other")(c) end
Thread.slots["gone"] = function(c) local g = Folk.gone(c.rec) return g ~= nil and g.name or nil end
Thread.slots["housemate"] = function(c)
    local l = c.rec.hh ~= nil and House.members(c.rec.hh) or {}
    for i = 1, #l do if l[i] ~= c.id then return Store.fullName(Store.get(l[i])) end end
    return nil
end

local function speak(c, k, v)
    local id = pick(c)[k or "other"]
    if id == nil then return end
    local n = HN.Chat.hear(c.rec, c.who, id, v)
    c.rec.heard = c.rec.heard or {}
    c.rec.heard[id] = { by = c.who, v = v, at = c.min }
    HN.log(Store.fullName(c.rec) .. " hears you speak " .. (v > 0 and "well" or "ill") .. " of " .. Store.fullName(Store.get(id)) .. " (" .. HN.round(n * 10) / 10 .. ")")
end
Thread.effects["vouch"] = function(c, word) speak(c, word, Folk.WORD) end
Thread.effects["smear"] = function(c, word) speak(c, word, -Folk.WORD) end

return Folk
