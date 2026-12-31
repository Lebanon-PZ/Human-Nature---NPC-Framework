local HN = require "HumanNature/HN_Core"
local Stock = require "HumanNature/HN_Stock"
local Fight = require "HumanNature/HN_Fight"
local Defend = require "HumanNature/HN_Defend"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Party = require "HumanNature/HN_Party"
local Thread = require "HumanNature/HN_Thread"

local Want = {}
HN.Want = Want

Want.LINE = 0.45
Want.WEAPON = 0.9
Want.AGAIN = { gift = true, treated = true, saved = true }
Want.KINDS = { "care", "water", "food" }

function Want.need(rec, st, who)
    local best, most = "time", Want.LINE
    for i = 1, #Want.KINDS do
        local v = Give.short(rec, Want.KINDS[i])
        if v > most then best, most = Want.KINDS[i], v end
    end
    local h = Fight.held[rec.id]
    if Want.WEAPON > most and (h == nil or h.item == nil) and Stock.have(rec).weapon == 0 then best, most = "weapon", Want.WEAPON end
    local fear = math.min(1, Bond.fear(rec, who, Grudge.now()) / Bond.line(rec, "fear"))
    if fear > most then best, most = "afraid", fear end
    return best, most
end

function Want.deed(rec, st, who)
    local ok, why = Party.would(rec, st, who)
    if ok then return nil end
    if why == "grudge" then return "angry" end
    if why ~= "dontknow" then return why end
    if Party.isYou(who) and Defend.isHostile(rec, st) then return "time" end
    return (Want.need(rec, st, who))
end

local function wants(c, word)
    if c.want == nil then c.want = Want.deed(c.rec, c.st, c.who) or "nothing" end
    return c.want == word
end
Thread.facts["want.food"] = function(c) return wants(c, "food") end
Thread.facts["want.water"] = function(c) return wants(c, "water") end
Thread.facts["want.care"] = function(c) return wants(c, "care") end
Thread.facts["want.weapon"] = function(c) return wants(c, "weapon") end
Thread.facts["want.afraid"] = function(c) return wants(c, "afraid") end

local deed = Bond.deed
Bond.deed = function(rec, who, kind, whom, body, st, more)
    local got, off = deed(rec, who, kind, whom, body, st, more)
    if Want.AGAIN[kind] and Party.isYou(who) then
        if rec.tk ~= nil then rec.tk["road.come"] = nil end
        if st ~= nil and st.talk ~= nil and st.talk.said ~= nil then st.talk.said["road.come"] = nil end
    end
    return got, off
end

return Want
