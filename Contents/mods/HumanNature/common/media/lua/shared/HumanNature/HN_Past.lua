-- HN_Past.lua (v0.2.120, dialogue-plan.md section 7): who they were, before.
--
-- Joe, 2026-12-24: made from their real record, once, and never changing. So:
--   the work     the profession the game's own creation gave them (rec.prof), in ten kinds
--   the town     a town of the real map (Past.TOWNS), by the dice of their own id
--   whom they lost, how they got through the first weeks, and what they do not talk about: the
--                same dice, bent by who they are (a loner more often had nobody; a brave one
--                fought; a hard one has something hard to hide)
-- Told only as far as they are open with you: they.open and they.close, by trust, sooner to
-- those they live or travel with.
-- Never a child, here or in the writing.
--
-- To come: people from beyond the edge of the map, with pasts from outside Knox (Joe, the same
-- day; when spawning is built): Past.townHook, fn(rec) -> a town.
-- Call rate: when a talk asks. Only the lost one's name is kept (rec.lost); the rest is dice.

local HN = require "HumanNature/HN_Core"
local Traits = require "HumanNature/HN_Traits"
local Dice = require "HumanNature/HN_Dice"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Thread = require "HumanNature/HN_Thread"

local Past = {}
HN.Past = Past

Past.OPEN, Past.CLOSE = 16, 30 -- trust from which they tell of the past; of the thing they hide
Past.KIN = 10                  -- less of it for somebody they live or travel with
Past.TOWNS = { "Muldraugh", "West Point", "Rosewood", "Riverside", "March Ridge", "Louisville", "Brandenburg", "Ekron", "Irvington", "Fallas Lake", "Valley Station" }
Past.WORK = {
    builder = { "carpenter", "construction", "repair", "electric", "engineer", "metal", "mechanic", "smith" },
    care = { "doctor", "nurse" }, law = { "police", "security" }, army = { "veteran" }, fire = { "fire" },
    land = { "farmer", "fisher", "ranger", "lumber", "rancher" }, kitchen = { "chef", "burger" }, thief = { "burglar" }, nothing = { "unemployed", "none" },
}
Past.townHook = nil

local function pe(rec, what) return Traits.personality(rec, what) end
-- One of a list of { name, weight }, always the same for this person.
local function draw(rec, what, list)
    local all = 0
    for i = 1, #list do all = all + math.max(0, list[i][2]) end
    local r = Dice.for01(rec, "past." .. what, 1) * all
    for i = 1, #list do
        r = r - math.max(0, list[i][2])
        if r < 0 then return list[i][1] end
    end
    return list[#list][1]
end

function Past.work(rec)
    local id = string.lower(tostring(rec.prof or "none"))
    for kind, words in pairs(Past.WORK) do
        for i = 1, #words do if string.find(id, words[i], 1, true) ~= nil then return kind end end
    end
    return "other"
end
function Past.town(rec)
    if Past.townHook ~= nil then
        local t = HN.tryOnce("past.town", Past.townHook, rec)
        if t ~= nil then return t end
    end
    return Past.TOWNS[math.floor(Dice.for01(rec, "past.town", 1) * #Past.TOWNS) + 1]
end
function Past.lost(rec)
    return draw(rec, "lost", { { "partner", 26 }, { "parent", 24 }, { "sibling", 20 }, { "friend", 18 }, { "nobody", 6 + math.max(0, pe(rec, "loner") - 50) * 0.5 } })
end
function Past.lostName(rec)
    if Past.lost(rec) == "nobody" then return nil end
    if rec.lost == nil then
        rec.lost = HN.tryOnce("past.name", function() return SurvivorFactory.getRandomForename(Dice.for01(rec, "past.lostsex", 1) < 0.5) end) or "Terry"
        if rec.lost == rec.first then rec.lost = "Terry" end
    end
    return rec.lost
end
function Past.got(rec)
    local w = Past.work(rec)
    return draw(rec, "got", { { "woods", w == "land" and 60 or w == "army" and 30 or 12 }, { "hid", 20 + (50 - pe(rec, "nerve")) * 0.5 }, { "people", 24 + (50 - pe(rec, "loner")) * 0.5 },
        { "alone", 12 + (pe(rec, "loner") - 50) * 0.6 }, { "fought", 14 + (pe(rec, "nerve") - 50) * 0.4 } })
end
function Past.secret(rec)
    return draw(rec, "secret", { { "left", 34 }, { "killed", 14 + (50 - pe(rec, "kindness")) * 0.4 }, { "stole", 22 + (50 - pe(rec, "honesty")) * 0.4 }, { "lied", 12 + (50 - pe(rec, "honesty")) * 0.5 } })
end

local function trust(c)
    local v = Bond.trust(c.rec, c.who)
    if Party.kin(c.rec, c.who) then v = v + Past.KIN end
    return v
end
Thread.facts["they.open"] = function(c) return trust(c) >= Past.OPEN end
Thread.facts["they.close"] = function(c) return trust(c) >= Past.CLOSE end
local function is(fn, what) return function(c) return fn(c.rec) == what end end
Thread.facts["was.builder"] = is(Past.work, "builder")
Thread.facts["was.care"] = is(Past.work, "care")
Thread.facts["was.law"] = is(Past.work, "law")
Thread.facts["was.army"] = is(Past.work, "army")
Thread.facts["was.fire"] = is(Past.work, "fire")
Thread.facts["was.land"] = is(Past.work, "land")
Thread.facts["was.kitchen"] = is(Past.work, "kitchen")
Thread.facts["was.thief"] = is(Past.work, "thief")
Thread.facts["was.nothing"] = is(Past.work, "nothing")
Thread.facts["was.other"] = is(Past.work, "other")
Thread.facts["lost.partner"] = is(Past.lost, "partner")
Thread.facts["lost.parent"] = is(Past.lost, "parent")
Thread.facts["lost.sibling"] = is(Past.lost, "sibling")
Thread.facts["lost.friend"] = is(Past.lost, "friend")
Thread.facts["lost.nobody"] = is(Past.lost, "nobody")
Thread.facts["got.woods"] = is(Past.got, "woods")
Thread.facts["got.hid"] = is(Past.got, "hid")
Thread.facts["got.people"] = is(Past.got, "people")
Thread.facts["got.alone"] = is(Past.got, "alone")
Thread.facts["got.fought"] = is(Past.got, "fought")
Thread.facts["secret.left"] = is(Past.secret, "left")
Thread.facts["secret.killed"] = is(Past.secret, "killed")
Thread.facts["secret.stole"] = is(Past.secret, "stole")
Thread.facts["secret.lied"] = is(Past.secret, "lied")
Thread.slots["job"] = function(c) return Past.work(c.rec) ~= "nothing" and Traits.profName(c.rec) or nil end
Thread.slots["hometown"] = function(c) return Past.town(c.rec) end
Thread.slots["lost"] = function(c) return Past.lostName(c.rec) end

function Past.describe(rec)
    local lost = Past.lost(rec)
    return "Before: from " .. Past.town(rec) .. "; lost " .. (lost == "nobody" and "nobody" or "a " .. lost .. ", " .. tostring(Past.lostName(rec))) .. "; first weeks: " .. Past.got(rec) .. "; does not talk of: " .. Past.secret(rec)
end

return Past
