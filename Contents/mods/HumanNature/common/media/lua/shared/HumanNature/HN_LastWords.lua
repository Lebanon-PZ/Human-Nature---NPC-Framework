-- HN_LastWords.lua (radio-plan.md, "Also from the Overhaul"): somebody who knows they are dying
-- tells you something.
--
-- A survivor who is bleeding out, or going from a bite, badly enough (Last.HP), and has you near them and sees you, says
-- so, once. If there is somebody they are close to who is not there, they ask you to tell them
-- (the one they trust most, or somebody they live or travel with). Then it is yours to do: find
-- that person, and say it. It is the kind of thing people do not forget. If they pull through after
-- all, there is nothing to tell.
--
-- Whoever hears it from you learns of the death by it, if they did not know (HN_Air: Air.found).
--
-- Kept with your character: HumanNatureWords[id of whom it is for] = { from, id, at }.
-- On the dying: rec.lastSaid = game minute.
--
-- Call rate: rides on the radio's look at the bodies about, every 5 s (Air.watch): one read each for
-- nearly everybody. All numbers are Joe's to change.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Party = require "HumanNature/HN_Party"
local Folk = require "HumanNature/HN_Folk"
local Air = require "HumanNature/HN_Air"

local Last = {}
HN.LastWords = Last

Last.ON = true
Last.HP = 22                  -- health under this, and still losing blood: they know
Last.R = 7                    -- tiles: you are near enough to hear it
Last.CLOSE = 10               -- trust from which somebody is close to them
Last.WORTH = 12               -- what bringing it is worth to the one it is for
Last.LONG = 40 * 1440         -- after so long it is not said any more

-- Whom would they want to know? An id, or nil.
function Last.whom(rec, st)
    local best, bv = nil, nil
    for id, o in pairs(Store.records()) do
        if id ~= rec.id then
            local v = Bond.trust(rec, id)
            if Party.kin(rec, id) then v = v + 30 elseif rec.gr == nil or rec.gr[id] == nil then v = 0 end
            if v >= Last.CLOSE and not (st.ppl ~= nil and Meet.sees(st, id)) and (bv == nil or v > bv or v == bv and id < best) then best, bv = id, v end
        end
    end
    return best
end

local function book()
    local md = getSpecificPlayer(0):getModData()
    md.HumanNatureWords = md.HumanNatureWords or {}
    return md.HumanNatureWords
end

function Last.look(rec, st, body, player)
    if rec.hp == nil and rec.inf == nil or rec.lastSaid ~= nil or st.asleep or not st.seesPlayer then return false end
    if Health.overall(rec) >= Last.HP or Health.wantsBandage(rec) == nil and rec.inf == nil then return false end
    if HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) > Last.R * Last.R or math.floor(body:getZ()) ~= math.floor(player:getZ()) then return false end
    if Grudge.level(rec, Grudge.key(player)) > Grudge.goodLevel(rec, Grudge.key(player)) + Talk.SOUR then return false end -- (not to you)
    rec.lastSaid = Places.now()
    local whom = Last.whom(rec, st)
    local o = whom ~= nil and Store.get(whom) or nil
    local key, args = Thread.wording({ rec = rec, known = { ["{friend"] = o ~= nil and Store.fullName(o) or nil } }, o ~= nil and "last.tell" or "last.alone", Talk.manner(rec, st))
    if key == nil then return false end
    Talk.say(rec.id, body, key, args)
    if o ~= nil then book()[whom] = { from = Store.fullName(rec), id = rec.id, at = Places.now() } end
    HN.log(Store.fullName(rec) .. " is dying, and says so" .. (o ~= nil and "; they want " .. Store.fullName(o) .. " to know" or ""))
    return true
end

local watch = Air.watch
Air.watch = function(now)
    watch(now)
    local p = getSpecificPlayer(0)
    if not Last.ON or p == nil then return end
    for id, body in pairs(HN.RT.bodies) do
        local rec, st = Store.get(id), HN.RT.walk[id]
        if rec ~= nil and (rec.hp ~= nil or rec.inf ~= nil) and st ~= nil then HN.tryOnce("last.look", Last.look, rec, st, body, p) end
    end
end

-- Is there something you were asked to tell this one? (Only once the one who asked is dead.)
function Last.forOne(rec)
    local w = book()[rec.id]
    if w == nil or Store.get(w.id) ~= nil or Places.now() - w.at > Last.LONG then return nil end
    return w
end
function Last.bring(rec, who)
    local w = Last.forOne(rec)
    if w == nil then return false end
    book()[rec.id] = nil
    if rec.with ~= nil then rec.with[w.id] = nil end -- (HN_Missed: nobody to wait for any more)
    if rec.missing ~= nil and rec.missing.name == w.from then Air.found(rec)
    else
        local knew = false
        for i = 1, #(rec.gone or {}) do if rec.gone[i].name == w.from then knew = true end end
        if not knew then
            rec.gone = rec.gone or {}
            rec.gone[#rec.gone + 1] = { id = w.id, name = w.from, at = Places.now(), close = true }
            if #rec.gone > Folk.GONE_MOST then table.remove(rec.gone, 1) end
            if HN.Mood ~= nil then HN.tryOnce("mood.grief", HN.Mood.grief, rec, w.from) end
        end
    end
    Grudge.deed(rec, who, "news", nil, { v = Last.WORTH, stay = 0.4, words = "brought them the last words of " .. w.from })
    HN.log(Store.fullName(rec) .. " hears what " .. w.from .. " wanted them to know")
    return true
end

Thread.facts["word.for.them"] = function(c) return Last.forOne(c.rec) ~= nil end
Thread.slots["from"] = function(c) local w = Last.forOne(c.rec) return w ~= nil and w.from or c.from end
Thread.effects["bringword"] = function(c) Last.bring(c.rec, c.who) end

return Last
