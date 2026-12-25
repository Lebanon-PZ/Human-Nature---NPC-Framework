-- HN_FarFolk.lua (v0.2.122, interaction-plan.md P12): people far away live with each other, too.
--
-- Past the loaded area survivors live on paper, once a game hour (HN_Paper). Here they meet. No
-- walk and no fight is played out: dice, by the same natures, needs and memories as near you.
--
--   meeting      two within Far.R tiles of each other, awake, by day: the nearer the likelier
--                (Far.MEET at the same spot). They know each other's face from then on
--   how it goes  a kind and trusting pair, or two who like each other: well. A hard one, hostile by
--                nature, in need, against somebody weaker: badly. Most often: a nod
--     well       a little more for each other, news exchanged, food or water to one who has none
--     badly      one takes food or water off the other; now and then a blow; both remember
--   together     two who both would (HN_House, HN_Party): one moves in with the other, or goes along
--   at home      each day something small: a good evening, or words. Who can't stand it any more
--                moves out (HN_House)
-- So a street you come back to after a month has changed, and people have opinions of each other.
--
-- Nobody dies of a meeting. All numbers are Joe's to change.
-- Hook: Far.meetHook, fn(a, b) -> "well", "badly", "nod" or nil.
-- Call rate: once a game hour per survivor without a body: one look at each of those in the nine
-- squares of Far.R tiles round them (a compare or two each); once a game hour for all, everybody
-- is sorted into those squares (one pass); a meeting, a few times a day.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Defend = require "HumanNature/HN_Defend"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"

local Far = {}
HN.FarFolk = Far

Far.ON = true
Far.R = 90
Far.MEET = 0.09
Far.WELL, Far.BADLY = 14, -16    -- the sum of a meeting: from here well; under here badly
Far.LUCK = 14
Far.BLOW = 0.35                  -- of the bad ones: a wound
Far.FRICTION = 0.10              -- a household's bad day, for two of a middling temper
Far.meetHook = nil
Far.count = { met = 0, well = 0, badly = 0, moved = 0, joined = 0, left = 0 }

local function roll() return ZombRand(10000) / 10000 end
local function pe(rec, k) return Traits.personality(rec, k) end
local function away(id) return HN.RT.bodies[id] == nil end
local function free(rec) return away(rec.id) and not Needs.asleep(rec) end
local function st() return { ppl = {} } end
local function name(rec) return Store.fullName(rec) end
local function strength(rec)
    local wd = 0
    Carry.best(rec, function(x) if x.wd ~= nil and x.wd > wd then wd = x.wd end if x.g then wd = math.max(wd, 3) end return nil end)
    return wd * 12 + Health.overall(rec) * 0.4 + (pe(rec, "nerve") - 50) * 0.3
end

-- What does a want off b? "food", "water" or nil.
local function lacks(a, b)
    for _, k in ipairs({ "water", "food" }) do
        if Needs.level(a, k == "food" and "hunger" or "thirst") >= 1 and Give.spare(a, k) == nil and Give.spare(b, k) ~= nil then return k end
    end
    return nil
end

-- How does it go? Over 0: well.
function Far.sum(a, b)
    local v = (Stance.warmth(a) + Stance.warmth(b)) * 0.5 + (Bond.trust(a, b.id) + Bond.trust(b, a.id)) * 0.8
    for _, x in ipairs({ { a, b }, { b, a } }) do
        if Defend.hostile(x[1]) and strength(x[1]) > strength(x[2]) and Bond.trust(x[1], x[2].id) < 8 then v = v - 30 end
        if lacks(x[1], x[2]) ~= nil and pe(x[1], "honesty") < 40 and pe(x[1], "kindness") < 45 then v = v - 14 end
    end
    return v
end

local function hand(from, to, k, gift)
    local e = Give.spare(from, k)
    if e == nil or not Carry.fits(to, e) or not Carry.drop(from, e) then return nil end
    Carry.put(to, e)
    if gift then Grudge.deed(to, from.id, "gift", nil, { need = k, needV = 6 }) end
    return e
end

function Far.well(a, b)
    Far.count.well = Far.count.well + 1
    for _, x in ipairs({ { a, b }, { b, a } }) do
        Grudge.deed(x[1], x[2].id, "time")
        Grudge.deed(x[1], x[2].id, "word")
        local k = lacks(x[1], x[2])
        if k ~= nil and Give.would(x[2], st(), x[1].id, k, 0.7) ~= nil then
            local e = hand(x[2], x[1], k, true)
            if e ~= nil then HN.dlog(name(x[2]) .. " gives " .. name(x[1]) .. " " .. tostring(e.d)) end
        end
        Party.tell(x[2], x[1], st(), st(), Places.now())
    end
    if HN.Mood ~= nil then HN.Mood.spoke(a) HN.Mood.spoke(b) end
end
function Far.badly(a, b)
    Far.count.badly = Far.count.badly + 1
    if strength(b) > strength(a) then a, b = b, a end -- (a comes out on top)
    local k = lacks(a, b) or Give.spare(b, "food") ~= nil and "food" or nil
    local e = k ~= nil and pe(a, "kindness") < 60 and hand(b, a, k, false) or nil
    local what = e ~= nil and "taking " .. tostring(e.d) .. " from them" or "words that nearly came to blows"
    local harm = e ~= nil and 14 or 6
    if roll() < Far.BLOW and pe(a, "temper") > 45 then
        Health.wound(b, Health.hitPart(), roll() < 0.7 and "sc" or "cu", Health.now(), nil, "a blow")
        harm, what = harm + 12, what .. ", and a blow"
        if HN.Moment ~= nil then HN.Moment.note(a, "fought") HN.Moment.note(b, "fought") end
    end
    Grudge.add(b, a.id, harm, nil, { k = "struck", what = what })
    Grudge.scare(b, a.id, harm * 0.6)
    if e == nil then Grudge.add(a, b.id, harm * 0.5, nil, { k = "struck", what = what }) end
    if HN.Mood ~= nil then HN.Mood.strain(b, 20) end
    HN.log("Far away, " .. name(a) .. " and " .. name(b) .. " fall out: " .. what)
end

-- Two of them meet. Returns how it went.
function Far.meet(a, b)
    local now = Places.now()
    Far.count.met = Far.count.met + 1
    Meet.face(a, b.id, now)
    Meet.face(b, a.id, now)
    local how = Far.meetHook ~= nil and HN.tryOnce("far.meetHook", Far.meetHook, a, b) or nil
    if how == nil then
        local v = Far.sum(a, b) + (roll() - 0.5) * 2 * Far.LUCK
        how = v >= Far.WELL and "well" or v <= Far.BADLY and "badly" or "nod"
    end
    if how == "well" then Far.well(a, b) elseif how == "badly" then Far.badly(a, b) end
    HN.dlog("Far away, " .. name(a) .. " meets " .. name(b) .. ": " .. how)
    if how == "well" then Far.closer(a, b) end
    return how
end

-- (they asked, or parted, not long ago)
local function rested(rec, id) return rec.hhNo == nil or rec.hhNo[id] == nil or Places.now() - rec.hhNo[id] >= House.AGAIN_MIN end
-- Would they rather be together from now on?
function Far.closer(a, b)
    if House.share(a, b) or Party.kin(a, b.id) then return nil end
    for _, x in ipairs({ { a, b }, { b, a } }) do
        local host, guest = x[1], x[2]
        local h = House.of(host)
        -- (in a house of yours only you ask people in; somebody who travels with another stays with them)
        if host.home ~= nil and guest.hh == nil and not (h ~= nil and h.you ~= nil) and (guest.party == nil or guest.party.w == host.id) and rested(host, guest.id) and rested(guest, host.id) then
            local ok, why = House.would(guest, st(), host.id, host.home, host.hh)
            if ok and House.welcome(host.hh, host, guest) then
                House.moveIn(guest, host.hh or House.found(host.home, host), why, host.id)
                Far.count.moved = Far.count.moved + 1
                return "moved"
            end
        end
    end
    if a.home == nil and b.home == nil then
        local ok, why = Party.would(a, st(), b.id)
        if ok and Party.would(b, st(), a.id) then
            Party.join(a, b.id, why)
            Far.count.joined = Far.count.joined + 1
            return "joined"
        end
    end
    return nil
end

-- A day under one roof.
function Far.evening(rec)
    local l = House.members(rec.hh)
    for i = 1, #l do
        local o = Store.get(l[i])
        if o ~= nil and o.id ~= rec.id and away(o.id) and HN.dist2(rec.x, rec.y, o.x, o.y) <= Far.R * Far.R then
            local heat = Far.FRICTION * (pe(rec, "temper") + pe(o, "temper")) / 100 * (1 + (#l - 2) * 0.2)
            if roll() < heat then Grudge.add(rec, o.id, 3 + roll() * 5, nil, { k = "struck", what = "a quarrel at home" })
            else Grudge.deed(rec, o.id, "time") end
        end
    end
    local before = rec.hh
    HN.tryOnce("far.check", House.check, rec, st())
    if before ~= nil and rec.hh == nil then Far.count.left = Far.count.left + 1 end
end

-- Who is where, for the hour: everybody sorted into squares of Far.R tiles, once a game hour, so
-- that one person looks only at those in their own square and the eight round it. (Everybody
-- against everybody was fine for a street of people; with 1,500 it was two million looks an hour,
-- most of the far-away work there was.) Somebody who moves in the hour is still found by where
-- they were when it was made: the distance itself is asked of where they are now.
local where, whereHour = nil, nil
local function sorted(now)
    local h = math.floor(now / 60)
    if where ~= nil and whereHour == h then return where end
    where, whereHour = {}, h
    for id, o in pairs(Store.records()) do
        if o.x ~= nil then
            local k = math.floor(o.x / Far.R) * 65536 + math.floor(o.y / Far.R)
            local l = where[k]
            if l == nil then
                l = {}
                where[k] = l
            end
            l[#l + 1] = id
        end
    end
    return where
end
function Far.forget() where, whereHour = nil, nil end

-- Once a game hour for one without a body (HN_Paper).
function Far.hour(rec)
    if not Far.ON then return end
    local hour = HN.hourOfDay()
    if rec.hh ~= nil and math.floor(hour) == 20 then Far.evening(rec) end
    if not free(rec) or hour < 6 or hour >= 22 or rec.x == nil then return end
    local squares = sorted(Places.now())
    local gx, gy = math.floor(rec.x / Far.R), math.floor(rec.y / Far.R)
    -- (every pair is looked at once: by the one whose id comes first)
    for dx = -1, 1 do
        for dy = -1, 1 do
            local l = squares[(gx + dx) * 65536 + gy + dy]
            for i = 1, l ~= nil and #l or 0 do
                local id = l[i]
                local o = Store.get(id)
                if o ~= nil and id > rec.id and free(o) and math.floor(o.z or 0) == math.floor(rec.z or 0) and not Party.kin(rec, id) then
                    local d2 = HN.dist2(rec.x, rec.y, o.x, o.y)
                    if d2 <= Far.R * Far.R and roll() < Far.MEET * (1 - math.sqrt(d2) / Far.R) then
                        Far.meet(rec, o)
                        return
                    end
                end
            end
        end
    end
end

return Far
