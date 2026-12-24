-- HN_Press.lua (v0.2.118, dialogue-plan.md D6, interaction-plan.md P8): pressing somebody in
-- words: a demand, a threat, a hold-up, and the ways out of it.
--
-- Who would win is what both go by, as they judge it (the same sum as for fighting back,
-- Defend.weigh): over Press.CLEAR one way or the other and it shows. Nobody hands anything over
-- to somebody they think they could beat; somebody clearly weaker does, unless they are brave.
-- The words decide what is said; what is done here goes by the same facts (HN_Thread).
--
--   you demand    they hold it against you (Press.ROBBED) and are frightened by it; what they give
--                 up is a real thing out of their pockets. "Leave": they go
--   you threaten  less of both. Threaten somebody who thinks they would win, and is no coward, and
--                 when the talk ends they face you
--   you back off, or put your weapon away: some of it is taken back
--   they rob you  somebody hungry or thirsty who is not kind, not honest, thinks they would win,
--                 and sees that you have it (Press.robs). They say so; what you give counts for
--                 them as taken, not as given
--
-- All numbers are Joe's to change. Hook: Press.robHook, fn(rec, st, who) -> true or false.
-- Call rate: when a talk asks (each fact once per talk step).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Fight = require "HumanNature/HN_Fight"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Party = require "HumanNature/HN_Party"
local Stance = require "HumanNature/HN_Stance"
local Thread = require "HumanNature/HN_Thread"
local Word = require "HumanNature/HN_Word"

local Press = {}
HN.Press = Press

Press.CLEAR = 18              -- the sum of who would win: from here it is clear
Press.ROBBED = 12             -- held against you: a demand ...
Press.THREAT = 4              -- ... and a threat
Press.FEAR, Press.FEAR_THREAT = 14, 8
Press.BACKED = 4              -- taken back when you let it go
Press.KIND, Press.HONEST = 45, 50 -- under both of these somebody in need might rob you
Press.FAR = 14                -- "leave": this far
Press.robHook = nil
Press.last = nil              -- for tests

---------------------------------------------------------------------------
-- Who would win?
---------------------------------------------------------------------------

function Press.odds(c) -- over 0: they would, as they see it
    if c.odds == nil then c.odds = (Defend.weigh(Defend.read(c.body, c.rec, c.st, c.player))) end
    return c.odds
end

local function yours(c, test)
    local found = false
    local function look(list)
        for i = 0, list:size() - 1 do
            local item = list:get(i)
            if test(item) then found = true return end
            if not found and item:IsInventoryContainer() then look(item:getInventory():getItems()) end
        end
    end
    look(c.player:getInventory():getItems())
    return found
end
local function isFood(item) return instanceof(item, "Food") and HN.Places.goodFood(item) == true end
local function isWater(item)
    local f = item:getFluidContainer()
    return f ~= nil and not f:isEmpty() and not f:isPoisonous()
end

-- Would they rob you, now?
function Press.robs(c)
    local rec, st = c.rec, c.st
    if Press.robHook ~= nil then
        local v = HN.tryOnce("press.robHook", Press.robHook, rec, st, c.who)
        if v ~= nil then return v end
    end
    if Party.kin(rec, c.who) or Bond.trust(rec, c.who) > 8 then return false end
    if Traits.personality(rec, "kindness") >= Press.KIND or Traits.personality(rec, "honesty") >= Press.HONEST then return false end
    if Press.odds(c) < Press.CLEAR then return false end
    if Needs.level(rec, "hunger") >= 2 and Thread.fact(c, "you.have.food") then return "food" end
    if Needs.level(rec, "thirst") >= 2 and Thread.fact(c, "you.have.water") then return "water" end
    return false
end

Thread.facts["they.stronger"] = function(c) return Press.odds(c) >= Press.CLEAR end
Thread.facts["you.stronger"] = function(c) return Press.odds(c) <= -Press.CLEAR end
Thread.facts["you.have.food"] = function(c) return yours(c, isFood) end
Thread.facts["you.have.water"] = function(c) return yours(c, isWater) end
Thread.facts["you.have.care"] = function(c) return yours(c, function(i) return i:isCanBandage() and i:getBandagePower() > 1 end) end
Thread.facts["you.have.weapon"] = function(c)
    local held = c.player:getPrimaryHandItem()
    return yours(c, function(i) return i ~= held and instanceof(i, "HandWeapon") and not i:isBroken() end)
end
Thread.facts["they.have.food"] = function(c) return Give.spare(c.rec, "food") ~= nil end
Thread.facts["they.have.water"] = function(c) return Give.spare(c.rec, "water") ~= nil end
Thread.facts["they.have.care"] = function(c) return Give.spare(c.rec, "care") ~= nil end
Thread.facts["they.have.rounds"] = function(c)
    local gun = HN.Gun ~= nil and HN.Gun.has(c.rec) or nil
    return gun ~= nil and ((gun.am or 0) > 0 or gun.at ~= nil and Carry.count(c.rec, gun.at) > 0)
end
Thread.facts["they.loaded"] = function(c) return Carry.load(c.rec) > Carry.limit(c.rec) * 0.75 end
Thread.facts["they.gun"] = function(c) return HN.Gun ~= nil and HN.Gun.has(c.rec) ~= nil end
Thread.facts["they.fear.you"] = function(c) local f = Bond.fear(c.rec, c.who) return f >= 8 and f > Bond.love(c.rec, c.who) end
Thread.facts["they.fond"] = function(c) return Bond.love(c.rec, c.who) >= 12 end
Thread.facts["they.brave"] = function(c) return Traits.personality(c.rec, "nerve") >= 60 end
Thread.facts["they.nervy"] = function(c) return Traits.personality(c.rec, "nerve") <= 35 end
Thread.facts["they.loner"] = function(c) return Traits.personality(c.rec, "loner") >= 65 end
Thread.facts["they.honest"] = function(c) return Traits.personality(c.rec, "honesty") >= 45 end
Thread.facts["they.warned"] = function(c)
    return c.st.warn ~= nil or c.st.chal ~= nil or c.st.chalAt ~= nil and c.now - c.st.chalAt < 600000
end
Thread.facts["gun.on.them"] = function(c) return Defend.aimedAt(c.body, c.st, c.player) == "gun" end
Thread.facts["gun.on.you"] = function(c)
    if c.st.warn == nil and not Thread.fact(c, "they.robbing") then return false end
    local h = Fight.held[c.id]
    return h ~= nil and h.gun == true
end
Thread.facts["you.robbing"] = function(c) return c.st.talk ~= nil and c.st.talk.robbed ~= nil end
Thread.facts["they.robbing"] = function(c)
    local t = c.st.talk
    if t ~= nil and t.robs ~= nil then return t.robs ~= "off" end
    return Press.robs(c) ~= false
end
-- (v0.2.124) They have said so: from now on what you hand over is taken, not given (HN_Give).
Thread.beginHook = function(c, id)
    if id == "hard.robyou" and c.st.talk ~= nil then c.st.talk.robs = "on" end
end
Thread.facts["you.in.home"] = function(c) return c.rec.home ~= nil and not Party.kin(c.rec, c.who) and Defend.inHome(c.rec, c.player) == true end

---------------------------------------------------------------------------
-- What is done
---------------------------------------------------------------------------

local function did(what, c, more)
    Press.last = { what = what, id = c.id, more = more }
    HN.log(Store.fullName(c.rec) .. ": " .. what .. (more ~= nil and " (" .. tostring(more) .. ")" or ""))
end
local function against(c, harm, fear, what)
    Grudge.add(c.rec, c.who, harm * Bond.forgive(c.rec, c.who), nil, { k = "struck", what = what })
    Grudge.scare(c.rec, c.who, fear * (Thread.fact(c, "you.stronger") and 1.5 or Thread.fact(c, "they.stronger") and 0.4 or 1))
    Word.mark(c.rec, c.who, "threat")
end

-- "food", "water", "weapon" or "leave".
Thread.effects["demand"] = function(c, word)
    against(c, Press.ROBBED, Press.FEAR, word == "leave" and "telling them to clear off" or "robbing them")
    if c.st.talk ~= nil then c.st.talk.robbed = word end
    if word == "leave" and not Thread.fact(c, "they.stronger") and not Thread.fact(c, "they.brave") and c.st.talk ~= nil then c.st.talk.go = true end
    did("you demand " .. word, c)
end
Thread.effects["threaten"] = function(c)
    against(c, Press.THREAT, Press.FEAR_THREAT, "threatening them")
    if c.st.talk ~= nil and Thread.fact(c, "they.stronger") and not Thread.fact(c, "they.nervy") then c.st.talk.turn = true end
    did("you threaten them", c)
end
-- They hand it over, because they must.
Thread.effects["yield"] = function(c, word)
    local e
    if word == "weapon" then
        local h = Fight.held[c.id]
        e = h ~= nil and h.e or nil
    else e = Give.spare(c.rec, word) end
    local item = e ~= nil and Carry.make(e) or nil
    if item == nil or not Carry.drop(c.rec, e) then return did("has none to hand over", c, word) end
    if word == "weapon" then HN.tryOnce("press.arm", Fight.arm, c.body, c.rec) end
    c.player:getInventory():AddItem(item)
    Word.turn(c.rec, c.who, nil, 4, true)
    if c.st.talk ~= nil then c.st.talk.robbed = c.st.talk.robbed or word end
    did("hands over what you demand", c, e.d)
end
-- You let it go.
Thread.effects["backoff"] = function(c)
    Grudge.mend(c.rec, c.who, Press.BACKED)
    if c.st.talk ~= nil then c.st.talk.robbed, c.st.talk.turn, c.st.talk.go = nil, nil, nil end
    did("you let it go", c)
end
-- Your weapon goes away.
Thread.effects["lower"] = function(c)
    c.player:setPrimaryHandItem(nil)
    c.player:setSecondaryHandItem(nil)
    c.st.warn, c.st.threat = nil, nil
    if c.st.talk ~= nil then c.st.talk.turn = nil end
    did("you put your weapon away", c)
end

-- The talk is over: what was said in it has its way. (HN_Talk: Talk.finish)
function Press.after(id, t, body, rec, st)
    if t.go and st.foe == nil and st.fleeing ~= true then
        local p = t.player
        st.away = { who = Grudge.key(p), at = HN.now(), legAt = HN.now() }
        Defend.startAway(body, rec, st, p:getX(), p:getY(), HN.now())
    elseif t.turn and st.foe == nil and st.warn == nil then
        st.warn = { who = Grudge.key(t.player), at = HN.now() }
        HN.log(Store.fullName(rec) .. " does not take that, and faces you")
    end
end

return Press
