-- HN_Moment.lua (v0.2.120): what a survivor has just been through, and how things stand at home
-- and on the road, for the talk to go by.
--
-- Kept: when they last fought, killed one of the dead, ran, brought something home; when you left
-- them to it (rec.mo, game minutes). The rest is read as it is: the hour, the power, their
-- fright, their illness, what is in the larder.
-- You left them to it: they travel with you, fought or were hurt, and you were Moment.LEFT_R tiles
-- off or more.
--
-- Call rate: a note on the news of a fight (HN.news: a kill, a wound, knocked down), once each,
-- and as they stop running. Everything else when a talk asks.
-- Game calls (javap, 42.23): IsoWorld.isHydroPowerOn.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Flee = require "HumanNature/HN_Flee"
local Panic = require "HumanNature/HN_Panic"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Larder = require "HumanNature/HN_Larder"
local Thread = require "HumanNature/HN_Thread"

local Moment = {}
HN.Moment = Moment

Moment.JUST = 60               -- "just now": game minutes
Moment.LEFT_R = 18
Moment.NEW, Moment.LONG = 1440, 7 * 1440 -- together under a day; over a week
Moment.HOME_NEW, Moment.HOME_LONG = 2 * 1440, 14 * 1440

function Moment.note(rec, what)
    rec.mo = rec.mo or {}
    rec.mo[what] = Places.now()
end
local FOUGHT = { kill = true, floored = true, down = true, bitten = true, scratched = true, cut = true, beatenOff = true, cornered = true }
local own = HN.fightNews
HN.fightNews = function(rec, st, what)
    if own ~= nil then own(rec, st, what) end
    if not FOUGHT[what] then return end
    Moment.note(rec, "fought")
    if what == "kill" then Moment.note(rec, "kill") end
    if HN.Mood ~= nil then HN.Mood.strain(rec, what == "kill" and HN.Mood.KILL or HN.Mood.HURT) end -- (v0.2.121)
    if rec.party ~= nil and Party.isYou(rec.party.w) then
        local p, b = getSpecificPlayer(0), HN.RT.bodies[rec.id]
        if p ~= nil and b ~= nil and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) > Moment.LEFT_R * Moment.LEFT_R then Moment.note(rec, "left") end
    end
end

local function just(k, within) return function(c) local m = c.rec.mo return m ~= nil and m[k] ~= nil and c.min - m[k] < (within or Moment.JUST) end end
Thread.facts["just.fought"] = just("fought")
Thread.facts["just.fled"] = just("fled")
Thread.facts["killed.today"] = just("kill", 1000)
Thread.facts["killed.person"] = just("murder", 60 * 1440)
Thread.facts["you.fled"] = just("left", 2 * 1440)
Thread.facts["they.brought"] = just("brought", 900)

local function hour() return HN.hourOfDay() end
Thread.facts["night"] = function() local h = hour() return h >= 22 or h < 5 end
Thread.facts["morning"] = function() local h = hour() return h >= 5 and h < 11 end
Thread.facts["evening"] = function() local h = hour() return h >= 17 and h < 22 end
Thread.facts["power.out"] = function() return not getWorld():isHydroPowerOn() end
Thread.facts["shaken"] = function(c) return Panic.level(c.st) >= 1 or HN.Mood ~= nil and HN.Mood.shaken(c.rec) >= 1 end
Thread.facts["shaken.badly"] = function(c) return Panic.level(c.st) >= 3 or HN.Mood ~= nil and HN.Mood.shaken(c.rec) >= 2 end
Thread.facts["they.ill"] = function(c) return HN.Ill ~= nil and HN.Ill.level(c.rec) >= 1 end
Thread.facts["they.bitten"] = function(c)
    for _, p in pairs(c.rec.hp or {}) do if type(p) == "table" and p.bi ~= nil then return true end end
    return false
end
Thread.facts["know.bare"] = function(c) return c.rec.searched ~= nil and #c.rec.searched > 0 end

-- On the road with you
Thread.facts["together.new"] = function(c) return Party.with(c.rec, c.who) and c.rec.party ~= nil and c.min - (c.rec.party.at or 0) < Moment.NEW end
Thread.facts["together.long"] = function(c) return Party.with(c.rec, c.who) and c.rec.party ~= nil and c.min - (c.rec.party.at or 0) > Moment.LONG end
-- (nobody has you following them yet: Moment.leadsHook, fn(rec, who))
Moment.leadsHook = nil
Thread.facts["leads.you"] = function(c) return Moment.leadsHook ~= nil and Moment.leadsHook(c.rec, c.who) == true end

-- At home
local function food(c)
    local h = c.rec.home
    if h == nil then return nil end
    return ((h.box ~= nil and h.box.food or 0) + Larder.stored(c.rec, Needs.now())) / Pack.FOOD_DAY / math.max(1, #House.members(c.rec.hh or ""))
end
Thread.facts["home.foodlow"] = function(c) local f = food(c) return f ~= nil and f < 1 end
Thread.facts["home.foodfull"] = function(c) local f = food(c) return f ~= nil and f > 4 end
Thread.facts["home.waterlow"] = function(c) return c.rec.home ~= nil and Places.known(c.rec, "water", c.min, c.rec.home.x, c.rec.home.y) == nil end
Thread.facts["home.new"] = function(c) return House.with(c.rec, c.who) and c.min - (c.rec.hhAt or 0) < Moment.HOME_NEW end
Thread.facts["home.long"] = function(c) return House.with(c.rec, c.who) and c.min - (c.rec.hhAt or 0) > Moment.HOME_LONG end
Thread.facts["home.many"] = function(c) return c.rec.hh ~= nil and #House.members(c.rec.hh) + (House.with(c.rec, c.who) and 1 or 0) >= 3 end
Thread.facts["home.yours"] = function(c) local h = c.rec.hh ~= nil and Store.houses("hh")[c.rec.hh] or nil return h ~= nil and h.you ~= nil and h.you[c.who] == true end
Thread.facts["home.unsafe"] = function(c)
    local h = c.rec.home
    return h ~= nil and Flee.dangerOn(c.rec, c.st, Flee.worldMinutes(), h.z, h.x, h.y, h.x, h.y, 20) ~= nil
end

-- "six days": how long the two of you have travelled, or lived, together.
Thread.slots["days"] = function(c)
    local at = Party.with(c.rec, c.who) and c.rec.party ~= nil and c.rec.party.at or House.with(c.rec, c.who) and c.rec.hhAt or nil
    if at == nil then return nil end
    local n = math.floor((c.min - at) / 1440)
    if n < 2 then return nil end
    return getText(n <= 10 and "IGUI_HNT_days_" .. n or n < 21 and "IGUI_HNT_days_some" or "IGUI_HNT_days_weeks")
end

-- A swap between you (the panel beside the talk; HN_TradePanel fills these in).
Moment.deal = nil -- fn() -> { id, yours, theirs, verdict } while something lies on both sides
local function deal(c)
    if Moment.deal == nil then return nil end
    local d = HN.tryOnce("moment.deal", Moment.deal)
    return d ~= nil and d.id == c.id and d or nil
end
Thread.facts["deal.open"] = function(c) return deal(c) ~= nil end
Thread.facts["deal.short"] = function(c) local d = deal(c) return d ~= nil and d.verdict == "short" end
Thread.facts["deal.fair"] = function(c) local d = deal(c) return d ~= nil and d.verdict == "fair" end
Thread.facts["deal.rich"] = function(c) local d = deal(c) return d ~= nil and d.verdict == "rich" end
Thread.facts["they.needit"] = function(c) local d = deal(c) return d ~= nil and (d.need or 0) >= 0.5 end
Thread.slots["yours"] = function(c) local d = deal(c) return d ~= nil and d.yours or nil end
Thread.slots["theirs"] = function(c) local d = deal(c) return d ~= nil and d.theirs or nil end
Moment.swap = nil -- fn(): do it
Thread.effects["swap"] = function() if Moment.swap ~= nil then Moment.swap() end end
-- (you say you will put something on top: you do it in the panel)
Thread.effects["better"] = function() end

return Moment
