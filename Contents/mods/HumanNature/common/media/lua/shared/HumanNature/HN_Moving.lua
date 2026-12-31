local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Grey = require "HumanNature/HN_Grey"
local Paper = require "HumanNature/HN_Paper"
local Roads = require "HumanNature/HN_Roads"
local News = require "HumanNature/HN_News"
local Travel = require "HumanNature/HN_Travel"
local House = require "HumanNature/HN_House"
local Larder = require "HumanNature/HN_Larder"
local Base = require "HumanNature/HN_Base"
local Ghost = require "HumanNature/HN_Ghost"
local Settle = require "HumanNature/HN_Settle"
local Mission = require "HumanNature/HN_Mission"
local Missions = require "HumanNature/HN_Missions"
local Talk = require "HumanNature/HN_Talk"

local Moving = {}
HN.Moving = Moving

local DAY = 1440
Moving.ON = true
Moving.CROWD = 16
Moving.ROOM, Moving.COUCH = 2, 1
Moving.DRY = 28
Moving.BARE = 14
Moving.WISH = 40
Moving.AGAIN, Moving.BACK = 30, 0.6
Moving.RIVER, Moving.BY_RIVER = 48, 8
Moving.YARD, Moving.GROUND = 30, 6
Moving.FOOD = 6
Moving.LINE, Moving.GREY = 8, 3
Moving.BUILT, Moving.BUILT_MOST = 3, 18
Moving.ROOTS, Moving.ROOTS_MOST = 0.4, 10
Moving.HURT = 60
Moving.HOURS = { water = 26, bed = 28 }
Moving.R = { 160, 350, 700 }
Moving.LOOKS = 60
Moving.NO_MOST = 12
Moving.LEAVE = { 7, 15 }
Moving.LATE = 3 * DAY
Moving.HEAR = 20
Moving.count = { hunts = 0, moves = 0, stays = 0 }

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local function pe(rec, k) return Traits.personality(rec, k) end
local function grid() return HN.Spawn ~= nil and HN.Spawn.grid() or nil end

local facts = {}
local river = {}
local function byWater(x, y)
    local SQ = Roads.SQ
    local gx, gy = floor(x / SQ), floor(y / SQ)
    local k = gx * 100000 + gy
    if river[k] == nil then
        local n, found = floor(Moving.RIVER / SQ), false
        for dx = -n, n do for dy = -n, n do
            if not found then
                local _, _, water = Roads.kind(max(0, (gx + dx) * SQ), max(0, (gy + dy) * SQ))
                if water then found = true end
            end
        end end
        river[k] = found
    end
    return river[k]
end
function Moving.facts(def, in_)
    local b = def:getIDString()
    local f = facts[b]
    if f == nil then
        local x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
        f = { b = b, x = floor((x1 + x2) / 2), y = floor((y1 + y2) / 2), z = 0, area = (x2 - x1) * (y2 - y1) }
        f.river = byWater(f.x, f.y)
        facts[b] = f
    end
    if in_ and f.beds == nil then
        local h = Paper.read(def)
        f.beds, f.n = h ~= nil and h.beds or 0, h ~= nil and h.n or 0
        if h ~= nil then
            local s = h.bed or h
            f.x, f.y, f.z, f.couch, f.foody, f.wet = s.x, s.y, s.z, h.couch, h.foody, h.wet
        end
        local R, g = Moving.YARD, grid()
        local n = g ~= nil and #HN.Spawn.buildingsIn(g, max(0, def:getX() - R), max(0, def:getY() - R), def:getX2() - def:getX() + 2 * R, def:getY2() - def:getY() + 2 * R) - 1 or 3
        f.ground = Moving.GROUND * max(0, 1 - max(0, n) / 3)
    end
    return f
end
function Moving.homeFacts(rec)
    local h, g = rec.home, grid()
    if h == nil or g == nil then return nil end
    if facts[h.b] ~= nil and facts[h.b].beds ~= nil then return facts[h.b] end
    local def = g:getBuildingAt(h.x, h.y)
    if def == nil or def:getIDString() ~= h.b then return nil end
    return Moving.facts(def, true)
end

function Moving.people(rec)
    if rec.home == nil or rec.dead or not Travel.free(rec) then return nil end
    local out, l = {}, rec.hh ~= nil and House.members(rec.hh) or { rec.id }
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil and not r.dead and r.home ~= nil and r.home.b == rec.home.b then out[#out + 1] = r end
    end
    return out
end
local function base(rec)
    local id, e = Base.house(rec.home.b, nil)
    if e == nil or e.h == nil then return nil end
    return e, id
end
local function made(rec, all, what, piece)
    local e = base(rec)
    if e == nil then return 0 end
    local n = e.did ~= nil and e.did[what] or 0
    if n > 0 then return n end
    return (e.h or 0) >= Moving.HOURS[what] and Settle.can(all, piece) and 1 or 0
end
function Moving.ownWater(rec)
    local all = Moving.people(rec)
    if all == nil then return false end
    local f = Moving.homeFacts(rec)
    return f ~= nil and f.river or made(rec, all, "water", "rain_water") > 0
end
local function room(f) return f.beds * Moving.ROOM + (f.couch and Moving.COUCH or 0) end
function Moving.wrong(rec, all)
    local f = Moving.homeFacts(rec)
    if f == nil then return 0, nil, f end
    local over = #all - room(f)
    if over > 0 then over = over - made(rec, all, "bed", "sleep_single") end
    local crowd, dry = max(0, over) * Moving.CROWD, 0
    if not Paper.mains() and not f.river and made(rec, all, "water", "rain_water") == 0 then
        local empty = 0
        for i = 1, #all do empty = max(empty, all[i].tvE or 0) end
        dry = Moving.DRY + Moving.BARE * (1 - 0.5 ^ empty)
    end
    return crowd + dry, crowd + dry > 0 and (crowd > dry and "crowd" or "dry") or nil, f
end
function Moving.good(rec, all, f)
    local v = (f.foody and Moving.FOOD or 0) + (f.ground or 0) + (f.river and Moving.BY_RIVER or 0)
    if HN.Towns ~= nil then v = v + HN.Towns.points(rec, f.x, f.y) end
    return v
end
local function wrongNew(all, f)
    local v = max(0, #all - room(f)) * Moving.CROWD
    if not Paper.mains() and not f.river then v = v + Moving.DRY end
    return v
end
function Moving.hold(rec, all, now)
    local v, e = 0, base(rec)
    if e ~= nil and e.did ~= nil then
        local n = 0
        for _, k in pairs(e.did) do if type(k) == "number" then n = n + k end end
        v = min(Moving.BUILT_MOST, n * Moving.BUILT)
    end
    v = v + min(Moving.ROOTS_MOST, max(0, now - (rec.home.at or now)) / DAY * Moving.ROOTS)
    for i = 1, #all do
        if all[i].hp ~= nil and Health.overall(all[i]) < Mission.HP then return v + Moving.HURT, true end
    end
    return v, false
end

local function not_(rec, b)
    for i = 1, rec.mvNo ~= nil and #rec.mvNo or 0 do if rec.mvNo[i] == b then return true end end
    return false
end
local function loaded(x, y) return getCell():getGridSquare(x, y, 0) ~= nil end
function Moving.pick(rec, all, why)
    local g, h = grid(), rec.home
    local mine = Moving.homeFacts(rec)
    if g == nil or mine == nil then return nil end
    local left, from = Moving.LOOKS, 0
    for ring = 1, #Moving.R do
        local r, best, bv = Moving.R[ring], nil, nil
        local list = HN.Spawn.buildingsIn(g, max(0, h.x - r), max(0, h.y - r), 2 * r, 2 * r)
        local n = #list
        local step = max(1, floor(n / max(1, left)))
        for i = 1 + floor(HN.Dice.next01(rec, "moving.pick") * step), n, step do
            local def = list[i]
            local x, y = floor((def:getX() + def:getX2()) / 2), floor((def:getY() + def:getY2()) / 2)
            local d2 = HN.dist2(x, y, h.x, h.y)
            if left > 0 and d2 > from * from and d2 <= r * r then
                left = left - 1
                local b = def:getIDString()
                if b ~= h.b and def:isResidential() and not def:isUserDefined() and not def:isHasBeenVisited() and not not_(rec, b) and not Paper.taken(rec, b) and not loaded(x, y) then
                    local f = Moving.facts(def)
                    local v = (f.river and (why == "dry" and 40 or Moving.BY_RIVER) or 0) + (why == "crowd" and min(20, (f.area / max(1, mine.area) - 1) * 20) or 0) - sqrt(d2) / 40
                    if (why ~= "dry" or f.river) and (why ~= "crowd" or f.area > mine.area) and (bv == nil or v > bv) then best, bv = f, v end
                end
            end
        end
        if best ~= nil then return best end
        from, left = r, Moving.LOOKS
    end
    return nil
end

Mission.add({ name = "househunt", word = "to look at another house", why = "to find a better place to live", most = 2, rare = 3,
    wish = function(rec, c)
        if not Moving.ON or rec.mv ~= nil or c.hour > 14 then return nil end
        local all = Moving.people(rec)
        if all == nil then return nil end
        local bad, why = Moving.wrong(rec, all)
        if bad <= 0 then return nil end
        local hold, hurt = Moving.hold(rec, all, c.now)
        if hurt then return nil end
        c.hunt = why
        local since = c.since("househunt")
        return Moving.WISH + bad - hold * 0.5 + (pe(rec, "ambition") - 50) * 0.1 - (since ~= nil and Moving.AGAIN * Moving.BACK ^ since or 0)
    end,
    plan = function(rec, c)
        local all = Moving.people(rec)
        if all == nil or c.hunt == nil then return nil end
        local f = Moving.pick(rec, all, c.hunt)
        if f == nil then return nil end
        Moving.count.hunts = Moving.count.hunts + 1
        return { x = f.x, y = f.y, stay = 40, d = { b = f.b, why = c.hunt } }
    end,
    along = Missions.look,
    there = function(m, recs, now)
        local g = grid()
        local def = g ~= nil and g:getBuildingAt(m.x, m.y) or nil
        if def ~= nil and def:getIDString() == m.d.b then
            Moving.facts(def, true)
            m.d.seen = true
        end
    end,
    home = function(m, recs, now)
        if m.d.seen and recs[1] ~= nil then Moving.decide(recs[1], m.d, now) end
    end,
})

function Moving.decide(rec, d, now)
    local all, f = Moving.people(rec), facts[d.b]
    if all == nil or f == nil or f.beds == nil then return false end
    local bad, why, mine = Moving.wrong(rec, all)
    if mine == nil then return false end
    local no = f.beds == 0 or Paper.taken(rec, d.b) or bad <= 0
    local v, hurt = 0, false
    if not no then
        local hold
        hold, hurt = Moving.hold(rec, all, now)
        local gain = bad - wrongNew(all, f) - hold
        for i = 1, #all do
            local r = all[i]
            v = v + (gain + Moving.good(r, all, f) - Moving.good(r, all, mine) + (pe(r, "ambition") - pe(r, "caution")) * 0.08) / #all
        end
    end
    if no or not Grey.over(rec, HN.RT.walkState(rec.id), "moving", v - Moving.LINE, Moving.GREY, HN.now()) then
        if not hurt then
            rec.mvNo = rec.mvNo or {}
            rec.mvNo[#rec.mvNo + 1] = d.b
            while #rec.mvNo > Moving.NO_MOST do table.remove(rec.mvNo, 1) end
        end
        Moving.count.stays = Moving.count.stays + 1
        HN.log(Store.fullName(rec) .. " has looked at a house at " .. f.x .. "," .. f.y .. ": they stay (" .. HN.round(v) .. ")")
        return false
    end
    local morning = floor(now) + floor(HN.mod(Moving.LEAVE[1] - HN.hourOfDay(), 24) * 60)
    for i = 1, #all do all[i].mv = { at = morning, why = why } end
    rec.mv.to = { b = f.b, x = f.x, y = f.y, z = f.z, wet = f.wet }
    HN.log(Store.fullName(rec) .. " and " .. (#all - 1) .. " more will move to " .. f.x .. "," .. f.y .. " in the morning (" .. why .. ", " .. HN.round(v) .. ")")
    if HN.proof ~= nil then HN.proof("a household decides to move", rec, why) end
    Moving.tell(all, why)
    return true
end
function Moving.tell(all, why)
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() then return end
    for i = 1, #all do
        local r = all[i]
        local b, st = HN.RT.bodies[r.id], HN.RT.walk[r.id]
        if b ~= nil and st ~= nil and not st.asleep and floor(b:getZ()) == floor(p:getZ()) and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) <= Moving.HEAR * Moving.HEAR
            and Talk.say(r.id, b, Talk.wording("moving." .. why, Talk.manner(r, st))) ~= false then return end
    end
end

function Moving.go(rec, now)
    local all, to, why = Moving.people(rec), rec.mv.to, rec.mv.why
    if all == nil then return false end
    local old, e, eid = rec.home, base(rec)
    local h = rec.hh ~= nil and House.of(rec) or nil
    if h ~= nil then h.b, h.x, h.y, h.z, h.at, h.shut = to.b, to.x, to.y, to.z, now, nil end
    local gone = 0
    for i = 1, #all do
        local r = all[i]
        local was = r.home
        r.home = { b = to.b, x = to.x, y = to.y, z = to.z, q = was.q, at = floor(now), wet = to.wet, far = true }
        Larder.move(r, was)
        r.mv, r.mvGo, r.mvNo = nil, true, nil
        gone = gone + 1
    end
    if h ~= nil then h.q = rec.home.q end
    House.touch()
    for i = 1, #all do for j = 1, #all do if i ~= j and HN.Meet ~= nil then HN.Meet.face(all[i], all[j].id, floor(now)).h = to.b end end end
    if e ~= nil and eid ~= nil then
        local plans = {}
        for id, p in pairs(Ghost.all()) do if p.who == e.who then plans[#plans + 1] = id end end
        for i = 1, #plans do Ghost.drop(plans[i]) end
        Base.giveUp(eid)
    end
    Paper.forgetHomes()
    News.note(rec, "left", old.x, old.y, { who = rec.id, wn = Store.fullName(rec), c = "nothing left there", tx = to.x, ty = to.y })
    if HN.Trace ~= nil then HN.tryOnce("moving.trace", HN.Trace.left, rec, old, to.x, to.y, gone - 1, now, why) end
    Moving.count.moves = Moving.count.moves + 1
    HN.log(Store.fullName(rec) .. " and " .. (gone - 1) .. " more leave " .. old.x .. "," .. old.y .. " for good, to live at " .. to.x .. "," .. to.y .. " (" .. why .. ")")
    if HN.proof ~= nil then HN.proof("a household moves house", rec, why .. ", to " .. to.x .. "," .. to.y) end
    for i = 1, #all do Moving.walk(all[i], now) end
    return true
end
function Moving.walk(rec, now)
    local h = rec.home
    if h == nil or rec.party ~= nil or HN.dist2(rec.x, rec.y, h.x, h.y) <= 30 * 30 then rec.mvGo = nil return end
    local hour = HN.hourOfDay()
    if rec.tv ~= nil or rec.pp ~= nil or rec.mis ~= nil or rec.come ~= nil or Needs.asleep(rec) or hour < Moving.LEAVE[1] or hour > Moving.LEAVE[2] + 3 then return end
    Travel.start(rec, "home", h.x, h.y, nil, now)
end

function Moving.hour(id)
    local rec = Store.get(id)
    if rec == nil or rec.mv == nil and rec.mvGo == nil or rec.x == nil or rec.dead then return end
    local now, hour = Places.now(), HN.hourOfDay()
    if rec.mvGo then return Moving.walk(rec, now) end
    local m = rec.mv
    if now > m.at + Moving.LATE or not Travel.free(rec) or rec.home == nil then rec.mv = nil return end
    if m.to == nil or now < m.at or hour < Moving.LEAVE[1] or hour > Moving.LEAVE[2] or Needs.asleep(rec) then return end
    local all = Moving.people(rec)
    local bad = all ~= nil and Moving.wrong(rec, all) or 0
    local _, hurt = Moving.hold(rec, all or {}, now)
    if hurt then return end
    if bad <= 0 or Paper.taken(rec, m.to.b) then
        for i = 1, all ~= nil and #all or 0 do all[i].mv = nil end
        rec.mv = nil
        return
    end
    Moving.go(rec, now)
end
local onHour = Paper.onHour
Paper.onHour = function(id)
    onHour(id)
    if Moving.ON then HN.tryOnce("moving.hour", Moving.hour, id) end
end

function Moving.reset()
    facts, river = {}, {}
    Moving.count = { hunts = 0, moves = 0, stays = 0 }
end
Events.OnGameStart.Add(function() HN.tryOnce("moving.reset", Moving.reset) end)

return Moving
