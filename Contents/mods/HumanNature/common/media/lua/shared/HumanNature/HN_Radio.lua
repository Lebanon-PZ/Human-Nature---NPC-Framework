-- HN_Radio.lua (radio-plan.md R1): the sets survivors carry.
--
-- No radio, no voice: whoever talks or listens on the air has a real walkie on them, with a real
-- battery in it. It is one of the things they carry (HN_Carry), read off a real item and made into
-- one again, so the walkie on somebody's corpse has the battery that was left and stands on the
-- channel they used.
--   entry.rd = { r = range in tiles, lo, hi = the channels it takes, u = how fast it drains (the
--                item's own number), p = battery, 0 to 1, at = the game minute p was read,
--                ch = channel (88000 = 88.0), on, was = { id, name } whose it was when they died }
--   entry.cell = how full a battery is, 0 to 1
--
-- Rules of the game for a player's set (javap, 42.23), kept for theirs:
--  * It drains only while it is on: 0.01 x its own number a game minute (DeviceData.update). A
--    cheap one lasts 10 days, a military one 5.
--  * Full range as long as there is any battery left.
--  * One that is found stands on any channel (Item.InstanceItem ends in setRandomChannel). 88.0 is one
--    every walkie can be set to, and where strangers have come to look for each other: the open
--    channel. It is always in your list (HN_Air: Air.known).
-- Theirs is on while they carry it. A dead battery is changed for one they have.
--
-- How they come by one: they pick up a walkie they come across, on the floor or in a cupboard, if
-- they have none or it reaches a good deal further, and up to Radio.SPARE batteries for it. Nobody
-- goes out looking for one. And a few who had one at work: 3 in 10 of the game's dead police and
-- firemen wear a walkie, so 3 in 10 of the survivors with such a job still have it (Radio.JOBS).
--
-- Channels (Radio.channelOf). By themselves: 88.0. People who live or travel together and have a
-- set each: one of their own, worked out from who they are together, so nobody has to hand it on.
-- With you, or living with you: whatever your set stands on when you are near each other.
-- Hook: Radio.groupHook, fn(rec) -> channel (a group's own).
--
-- Call rate: Radio.set is one look through what they carry, kept until that changes
-- (Carry.version); then one table read and a sum. Reading and making an item: with HN_Carry, a few
-- calls more for a radio, one compare for anything else. No timer.
--
-- Game calls (javap, 42.23): Radio.getDeviceData; DeviceData getIsTwoWay, getIsPortable,
-- getIsTelevision, getTransmitRange, getMinChannelRange, getMaxChannelRange, getUseDelta,
-- getPower, setPower, getHasBattery, setHasBattery, getChannel, setChannelRaw, getIsTurnedOn,
-- setTurnedOnRaw; InventoryItem.getCurrentUsesFloat.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Dice = require "HumanNature/HN_Dice"
local Carry = require "HumanNature/HN_Carry"
local Give = require "HumanNature/HN_Give"
local Party = require "HumanNature/HN_Party"

local Radio = {}
HN.Radio = Radio

Radio.ON = true
Radio.OPEN = 88000            -- the open channel: every walkie takes it
Radio.DRAIN = 0.01            -- of its own number, a game minute
Radio.SPARE = 2               -- batteries they take along
Radio.BETTER = 1.8            -- another set is worth having when it reaches so many times as far
Radio.HEAVY = 6               -- kilos: nobody lugs a set heavier than this about
Radio.WORTH = 0.55            -- being given one: this much, 0 to 1
Radio.JOBS = { ["base:policeofficer"] = 0.3, ["base:fireofficer"] = 0.3, ["base:parkranger"] = 0.3, ["base:securityguard"] = 0.3 }
Radio.JOB_SET = "Base.WalkieTalkie4" -- the one the game puts on them
Radio.LOW, Radio.STEP = 89000, 200   -- channels people choose for themselves: from here, this far apart ...
Radio.KINDS = 300                    -- ... so many of them (up to 148.8, which every walkie takes)
Radio.groupHook = nil

local function clamp(v) return math.max(0, math.min(1, v)) end

---------------------------------------------------------------------------
-- Reading a set, and making it again (HN_Carry asks HN_Pack, HN_Pack's place is kept)
---------------------------------------------------------------------------

local read, make = Carry.readHook, Carry.makeHook
Carry.readHook = function(item, e)
    if instanceof(item, "Radio") then
        local d = item:getDeviceData()
        if d ~= nil and d:getIsTwoWay() and d:getIsPortable() and not d:getIsTelevision() then
            e.rd = { r = d:getTransmitRange(), lo = d:getMinChannelRange(), hi = d:getMaxChannelRange(), u = d:getUseDelta(),
                p = d:getHasBattery() and d:getPower() or 0, at = math.floor(Needs.now()), ch = d:getChannel(), on = d:getIsTurnedOn() == true }
            if item:hasModData() then
                local w = item:getModData().HumanNatureWas
                if w ~= nil then e.rd.was = { id = w.id, name = w.name } end
            end
        end
        return
    end
    if e.t == "Base.Battery" then
        e.cell = item:getCurrentUsesFloat()
        return
    end
    if read ~= nil then return read(item, e) end
end
Carry.makeHook = function(item, e)
    if e.rd ~= nil then
        local d, rd = item:getDeviceData(), e.rd
        local p = Radio.power(rd)
        d:setHasBattery(p > 0)
        d:setPower(p)
        d:setChannelRaw(rd.ch)
        d:setTurnedOnRaw(rd.on == true and p > 0)
        if rd.was ~= nil then item:getModData().HumanNatureWas = { id = rd.was.id, name = rd.was.name } end
        return
    end
    if make ~= nil then return make(item, e) end
end

---------------------------------------------------------------------------
-- The one they use
---------------------------------------------------------------------------

-- The battery now, 0 to 1.
function Radio.power(rd, now)
    if not rd.on then return clamp(rd.p) end
    return clamp(rd.p - math.max(0, (now or Needs.now()) - rd.at) * Radio.DRAIN * rd.u)
end

local kept = {} -- record id -> { v = Carry.version when looked, e = the entry or false }

-- Those who had one at work, once in their life.
local function fromWork(rec)
    if rec.radioWork then return end
    rec.radioWork = true
    local share = Radio.JOBS[rec.prof]
    if share == nil or not Dice.chance(share, Dice.for01(rec, "radio.work", 0)) then return end
    local item = instanceItem(Radio.JOB_SET)
    if item == nil then return end
    local e = Carry.read(item)
    if e.rd == nil or not Carry.fits(rec, e) then return end
    e.rd.p, e.rd.on = 0.4 + 0.6 * Dice.for01(rec, "radio.full", 0), true
    Carry.put(rec, e)
    HN.log(Store.fullName(rec) .. " still has the walkie from work")
end

-- The set they use, as its entry's rd and the entry; nil: none, or a dead one and no battery.
function Radio.set(rec)
    if not Radio.ON or rec == nil then return nil end
    if not rec.radioWork and rec.prof ~= nil then HN.tryOnce("radio.work", fromWork, rec) end
    local k, v = kept[rec.id], Carry.version(rec)
    if k == nil or k.v ~= v or k.inv ~= rec.inv then
        local e = Carry.best(rec, function(x) return x.rd ~= nil and x.rd.r or nil end)
        k = { v = v, inv = rec.inv, e = e or false }
        kept[rec.id] = k
    end
    local e = k.e
    if not e then return nil end
    local now = Needs.now()
    if not e.rd.on then
        if e.rd.p <= 0 and not Radio.change(rec, e, now) then return nil end
        e.rd.on, e.rd.at = true, math.floor(now)
    elseif Radio.power(e.rd, now) <= 0 and not Radio.change(rec, e, now) then
        return nil
    end
    return e.rd, e
end

-- A new battery out of their pocket. False: they have none.
function Radio.change(rec, e, now)
    local b = Carry.best(rec, function(x) return x.cell ~= nil and x.cell > 0 and x.cell or nil end)
    if b == nil then
        if e.rd.p > 0 then
            e.rd.p, e.rd.at = 0, math.floor(now)
            HN.log("the battery in " .. Store.fullName(rec) .. "'s walkie is dead")
        end
        return false
    end
    Carry.drop(rec, b)
    kept[rec.id] = nil
    e.rd.p, e.rd.at = b.cell, math.floor(now)
    HN.log(Store.fullName(rec) .. " puts a new battery in their walkie")
    return true
end

function Radio.takes(rd, ch) return ch >= rd.lo and ch <= rd.hi end

---------------------------------------------------------------------------
-- Which channel
---------------------------------------------------------------------------

-- Everybody they live or travel with, themselves too, as one word that is the same for each of them.
local function circle(rec)
    if rec.grp ~= nil then return "g" .. tostring(rec.grp) end -- (a group: HN_Group, when it is there)
    if rec.hh ~= nil then return "h" .. tostring(rec.hh) end
    local p = rec.party
    if p ~= nil and not Party.isYou(p.w) then return "p" .. tostring(p.w) end
    if Party.of(rec.id) ~= nil then return "p" .. rec.id end
    return nil
end
-- (the same number for the same word, on any PC)
local function numberOf(word)
    local h = 7
    for i = 1, string.len(word) do h = HN.mod(h * 31 + string.byte(word, i), 1000003) end
    return h
end
function Radio.ownChannel(word) return Radio.LOW + HN.mod(numberOf(word), Radio.KINDS) * Radio.STEP end

-- Are they with you, or living with you?
function Radio.yours(rec)
    if rec.party ~= nil and Party.isYou(rec.party.w) then return true end
    if rec.hh ~= nil then
        local h = HN.House.of(rec)
        return h ~= nil and h.you ~= nil
    end
    return false
end

function Radio.channelOf(rec)
    if Radio.groupHook ~= nil then
        local ch = HN.tryOnce("radio.group", Radio.groupHook, rec)
        if ch ~= nil then return ch end
    end
    if rec.missing ~= nil then return rec.missing.ch or Radio.OPEN end -- (waiting for somebody to answer, HN_Air)
    if Radio.yours(rec) then return rec.yourCh or Radio.OPEN end
    local w = circle(rec)
    if w == nil then return Radio.OPEN end
    return Radio.ownChannel(w)
end

-- They turn to the channel they use, if their set takes it.
function Radio.tune(rec, rd)
    local ch = Radio.channelOf(rec)
    if not Radio.takes(rd, ch) then ch = Radio.OPEN end
    if Radio.takes(rd, ch) then rd.ch = ch end
    return rd.ch
end

-- Near you, with your set on: those of yours use your channel from now on.
function Radio.meetYours(rec, ch)
    if rec.yourCh == ch or not Radio.yours(rec) then return false end
    rec.yourCh = ch
    return true
end

---------------------------------------------------------------------------
-- Wanting one
---------------------------------------------------------------------------

local function players(item)
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    return def ~= nil and def:isUserDefined() -- (a player's own house: theirs)
end
function Radio.wants(rec, item)
    if not Radio.ON then return false end
    if item:getFullType() == "Base.Battery" then
        if Radio.mine(rec) == nil then return false end
        return Carry.count(rec, "Base.Battery") < Radio.SPARE and item:getCurrentUsesFloat() > 0.2 and not players(item)
    end
    if not instanceof(item, "Radio") or item:getActualWeight() > Radio.HEAVY then return false end
    local d = item:getDeviceData()
    if d == nil or not d:getIsTwoWay() or not d:getIsPortable() or d:getIsTelevision() then return false end
    local m = Radio.mine(rec)
    if m ~= nil and d:getTransmitRange() < m.rd.r * Radio.BETTER then return false end
    return not players(item)
end
-- The set they carry, working or not.
function Radio.mine(rec) return (Carry.best(rec, function(x) return x.rd ~= nil and x.rd.r or nil end)) end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Radio.wants(rec, item) end

-- Given one: it is worth having.
local worth = Give.worthHook
Give.worthHook = function(rec, st, e, item)
    if e.rd ~= nil then
        local m = Radio.mine(rec)
        if m == nil or e.rd.r >= m.rd.r * Radio.BETTER then return Radio.WORTH, nil end
        return 0, nil
    end
    if e.cell ~= nil and e.cell > 0.2 and Radio.mine(rec) ~= nil and Carry.count(rec, "Base.Battery") < Radio.SPARE then return Give.USE + 0.05, nil end
    if worth ~= nil then return worth(rec, st, e, item) end
    return nil
end

---------------------------------------------------------------------------
-- They die: whose set it was stays on it
---------------------------------------------------------------------------

local onDeath = Carry.onDeath
Carry.onDeath = function(body, rec)
    local e = Radio.mine(rec)
    if e ~= nil and e.rd.on then
        Radio.tune(rec, e.rd)
        e.rd.was = { id = rec.id, name = Store.fullName(rec) }
    end
    return onDeath(body, rec)
end

function Radio.mhz(ch) -- "88.0" (string.format has no precision in the game)
    local t = math.floor(ch / 100 + 0.5)
    return math.floor(t / 10) .. "." .. HN.mod(t, 10)
end

function Radio.describe(rec)
    local e = Radio.mine(rec)
    if e == nil then return nil end
    local rd = Radio.set(rec)
    if rd == nil then return "Has a walkie with a dead battery" end
    return "Has a walkie on " .. Radio.mhz(Radio.tune(rec, rd)) .. " (" .. rd.r .. " tiles, battery " .. math.floor(Radio.power(rd) * 100) .. "%)"
end

function Radio.reset() for k in pairs(kept) do kept[k] = nil end end
Events.OnGameStart.Add(Radio.reset)

return Radio
