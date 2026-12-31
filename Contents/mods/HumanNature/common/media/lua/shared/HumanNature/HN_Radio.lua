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
Radio.OPEN = 88000
Radio.DRAIN = 0.005
Radio.SPARE = 2
Radio.BETTER = 1.8
Radio.HEAVY = 6
Radio.WORTH = 0.55
Radio.JOBS = { ["base:policeofficer"] = 0.3, ["base:fireofficer"] = 0.3, ["base:parkranger"] = 0.3, ["base:securityguard"] = 0.3 }
Radio.JOB_SET = "Base.WalkieTalkie4"
Radio.LOW, Radio.STEP = 89000, 200
Radio.KINDS = 300
Radio.groupHook = nil

local function clamp(v) return math.max(0, math.min(1, v)) end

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

function Radio.power(rd, now)
    if not rd.on then return clamp(rd.p) end
    return clamp(rd.p - math.max(0, (now or Needs.now()) - rd.at) * Radio.DRAIN * rd.u)
end

Radio.SHARES = { 0, 0.1, 0.333, 0.667, 1 }
Radio.SHARE = 0.333
Radio.PAIR = { { "Base.WalkieTalkie1", 0.5 }, { "Base.WalkieTalkie2", 0.85 }, { "Base.WalkieTalkie3", 1 } }
Radio.CELL = "Base.Battery"
local function fromHome(rec)
    local word = rec.hh ~= nil and "h" .. tostring(rec.hh) or rec.id
    if Radio.SHARE <= 0 or Dice.for01({ id = word }, "radio.home", 0) >= Radio.SHARE or Radio.mine(rec) ~= nil then return end
    if rec.hh ~= nil then
        local l, n = HN.House.members(rec.hh), 0
        for i = 1, #l do if l[i] == rec.id then break end n = n + 1 end
        if n >= 2 then return end
    end
    local roll, t = Dice.for01({ id = word }, "radio.kind", 0), nil
    for i = #Radio.PAIR, 1, -1 do if roll < Radio.PAIR[i][2] then t = Radio.PAIR[i][1] end end
    local item = t ~= nil and instanceItem(t) or nil
    if item == nil then return end
    local e = Carry.read(item)
    if e.rd == nil or not Carry.fits(rec, e) then return end
    e.rd.p, e.rd.on = 0.4 + 0.6 * Dice.for01(rec, "radio.full", 0), true
    Carry.put(rec, e)
    local cell = instanceItem(Radio.CELL)
    local c = cell ~= nil and Carry.read(cell) or nil
    if c ~= nil and c.cell ~= nil and Carry.fits(rec, c) then Carry.put(rec, c) end
end

local kept = {}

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

function Radio.set(rec)
    if not Radio.ON or rec == nil then return nil end
    if not rec.radioWork and rec.prof ~= nil then HN.tryOnce("radio.work", fromWork, rec) HN.tryOnce("radio.home", fromHome, rec) end
    local k, v = kept[rec.id], Carry.version(rec)
    if k == nil or k.v ~= v or k.inv ~= rec.inv then
        local e = Carry.best(rec, function(x) return x.rd ~= nil and x.rd.r or nil end)
        k = { v = v, inv = rec.inv, e = e or false }
        kept[rec.id] = k
    end
    local e = k.e
    if not e then return nil end
    local now = Needs.now()
    if not e.rd.on and Needs.asleep(rec) then
        if e.rd.p > 0 then return e.rd, e end
        return nil
    end
    if not e.rd.on then
        if e.rd.p <= 0 and not Radio.change(rec, e, now) then return nil end
        e.rd.on, e.rd.at, e.rd.slept = true, math.floor(now), nil
    elseif Radio.power(e.rd, now) <= 0 and not Radio.change(rec, e, now) then
        return nil
    end
    return e.rd, e
end

local toSleep, toWake = Needs.sleep, Needs.wake
Needs.sleep = function(rec, bed, now)
    local out = toSleep(rec, bed, now)
    local e = Radio.ON and Radio.mine(rec) or nil
    if e ~= nil and e.rd.on then
        now = now or Needs.now()
        e.rd.p, e.rd.at, e.rd.on, e.rd.slept = Radio.power(e.rd, now), math.floor(now), false, true
    end
    return out
end
Needs.wake = function(rec, now)
    local out = toWake(rec, now)
    local e = Radio.ON and Radio.mine(rec) or nil
    if e ~= nil and e.rd.slept then
        e.rd.slept = nil
        if e.rd.p > 0 then e.rd.on, e.rd.at = true, math.floor(now or Needs.now()) end
    end
    return out
end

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

local function circle(rec)
    if rec.grp ~= nil then return "g" .. tostring(rec.grp) end
    if rec.hh ~= nil then return "h" .. tostring(rec.hh) end
    local p = rec.party
    if p ~= nil and not Party.isYou(p.w) then return "p" .. tostring(p.w) end
    if Party.of(rec.id) ~= nil then return "p" .. rec.id end
    return nil
end
local function numberOf(word)
    local h = 7
    for i = 1, string.len(word) do h = HN.mod(h * 31 + string.byte(word, i), 1000003) end
    return h
end
function Radio.ownChannel(word) return Radio.LOW + HN.mod(numberOf(word), Radio.KINDS) * Radio.STEP end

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
    if rec.missing ~= nil then return rec.missing.ch or Radio.OPEN end
    if Radio.yours(rec) then return rec.yourCh or Radio.OPEN end
    local w = circle(rec)
    if w == nil then return Radio.OPEN end
    return Radio.ownChannel(w)
end

function Radio.tune(rec, rd)
    local ch = Radio.channelOf(rec)
    if not Radio.takes(rd, ch) then ch = Radio.OPEN end
    if Radio.takes(rd, ch) then rd.ch = ch end
    return rd.ch
end

function Radio.meetYours(rec, ch)
    if rec.yourCh == ch or not Radio.yours(rec) then return false end
    rec.yourCh = ch
    return true
end

local function players(item)
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    local b = sq ~= nil and sq:getBuilding() or nil
    local def = b ~= nil and b:getDef() or nil
    return def ~= nil and def:isUserDefined()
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
function Radio.mine(rec) return (Carry.best(rec, function(x) return x.rd ~= nil and x.rd.r or nil end)) end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item) return Radio.wants(rec, item) end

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

local onDeath = Carry.onDeath
Carry.onDeath = function(body, rec)
    local e = Radio.mine(rec)
    if e ~= nil and (e.rd.on or e.rd.slept) then
        Radio.tune(rec, e.rd)
        e.rd.was = { id = rec.id, name = Store.fullName(rec) }
    end
    return onDeath(body, rec)
end

function Radio.mhz(ch)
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
