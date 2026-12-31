local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Flee = require "HumanNature/HN_Flee"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Sound = require "HumanNature/HN_Sound"
local Party = require "HumanNature/HN_Party"
local Form = require "HumanNature/HN_Form"
local Order = require "HumanNature/HN_Order"

local Rally = {}
HN.Rally = Rally

Rally.ON = true
Rally.LOOK_MS = 3000
Rally.HALT_MS = 9000
Rally.FAR = 45
Rally.SAY_MS = 240000
Rally.AT = 3
Rally.SCORE, Rally.THERE = 44, 14
Rally.WAIT_MIN = 5 * 60
Rally.LEAD_MIN = 60
Rally.LEAD_CARE = 4
Rally.MOST = 250
Rally.count = { agreed = 0, back = 0, met = 0 }
local said = {}

local function copy(p) return { x = p.x, y = p.y, z = p.z } end
function Rally.of(rec)
    if rec == nil then return nil end
    if rec.party ~= nil then return rec.party.meet end
    return rec.meet
end
function Rally.place(w)
    local r = Store.get(w)
    if r ~= nil and r.meet ~= nil then return r.meet end
    local l = Party.of(w)
    for i = 1, l ~= nil and #l or 0 do
        local p = Store.get(l[i]).party
        if p ~= nil and p.meet ~= nil then return p.meet end
    end
    return nil
end

function Rally.agree(w, by, x, y, z, now)
    local rec, body = Store.get(by), HN.RT.bodies[by]
    local p, n = { x = math.floor(x), y = math.floor(y), z = z }, 0
    local bx, by2, bz = body:getX(), body:getY(), math.floor(body:getZ())
    local lead = Store.get(w)
    if lead ~= nil then local no = lead.meet ~= nil and lead.meet.no or nil lead.meet = copy(p) lead.meet.no = no end
    local l = Party.of(w) or {}
    for i = 1, #l do
        local o, b = Store.get(l[i]), HN.RT.bodies[l[i]]
        if o ~= nil and b ~= nil and o.party.lost == nil then
            local st = HN.RT.walkState(o.id)
            if o.id == by or Order.reach(b, o, st, by, "word", bx, by2, bz, now) > 0 then
                o.party.meet = copy(p)
                n = n + 1
            end
        end
    end
    said[w] = now
    Rally.count.agreed = Rally.count.agreed + 1
    local st = HN.RT.walkState(by)
    Talk.say(by, body, Talk.wording("meethere", Talk.manner(rec, st)))
    HN.tryOnce("rally.noise", Sound.make, body, rec, st, "whisper", now, bx, by2, bz, false)
    HN.log(Store.fullName(rec) .. ": if they get split up, they meet at " .. p.x .. "," .. p.y .. " (" .. n .. " of " .. #l .. " heard it)")
    return n
end

local wanted
local due = 0
function Rally.step(now)
    if not Rally.ON or now < due and due - now <= Rally.LOOK_MS then return end
    due = now + Rally.LOOK_MS
    for w, g in pairs(Form.groups) do
        local t, front = Party.trails[w], (Party.front(w))
        if t ~= nil and front ~= nil and g.halt and not g.alert and #g.ids >= 1 and now - t.movedAt >= Rally.HALT_MS and (said[w] == nil or now - said[w] >= Rally.SAY_MS) and g.kind ~= "door" and (Store.get(w) == nil or wanted(Store.get(w)) == nil) then
            local x, y, z = front:getX(), front:getY(), math.floor(front:getZ())
            local p = Rally.place(w)
            if p == nil or HN.dist2(x, y, p.x, p.y) > Rally.FAR * Rally.FAR then
                local by = Store.get(w) ~= nil and w or HN.Role.second ~= nil and HN.tryOnce("rally.second", HN.Role.second, g.ids) or g.ids[1]
                if by ~= nil and Store.get(by) == nil then by = g.ids[1] end
                local st, b = HN.RT.walkState(by), HN.RT.bodies[by]
                if b ~= nil and not Goals.urgent(st) and not st.asleep and st.talk == nil and HN.dist2(x, y, b:getX(), b:getY()) <= 100 then HN.tryOnce("rally.agree", Rally.agree, w, by, x, y, z, now) end
            end
        end
    end
end

local function missing(rec, st)
    local l = Party.of(rec.id)
    local best, bestV = nil, nil
    for i = 1, l ~= nil and #l or 0 do
        local o = Store.get(l[i])
        if o ~= nil and o.party.lost ~= nil and o.party.meet ~= nil and o.party.why ~= "fear" then
            local v = HN.Bond.trust(rec, o.id) + (HN.Traits.personality(rec, "loyalty") - 50) * HN.Pace.LOYAL
            if bestV == nil or v > bestV then best, bestV = o, v end
        end
    end
    return best, bestV
end

wanted = function(rec, st)
    local p = Rally.of(rec)
    if not Rally.ON or p == nil or p.z == nil then return nil end
    local nowMin = Places.now()
    if rec.party ~= nil then
        if rec.party.lost == nil or p.no ~= nil or rec.party.why == "fear" then return nil end
        return p, Rally.WAIT_MIN
    end
    local who, care = missing(rec, st)
    if who == nil or care < HN.Pace.CARES or p.no ~= nil and nowMin - p.no < 12 * 60 then return nil end
    return p, Rally.LEAD_MIN + care * Rally.LEAD_CARE
end

local function giveUp(rec, st, p, nowMin)
    p.no, st.rally = nowMin, nil
    local body = HN.RT.bodies[rec.id]
    if body ~= nil and not st.asleep then Talk.say(rec.id, body, Talk.wording("meetnobody", Talk.manner(rec, st))) end
    HN.log(Store.fullName(rec) .. " has waited long enough at the place")
end
local function score(rec, st, nowMin, x, y)
    if rec.party == nil and Party.of(rec.id) == nil then return 0 end
    local p, most = wanted(rec, st)
    if p ~= nil and st.rally ~= nil and nowMin - st.rally.at >= most then
        giveUp(rec, st, p, nowMin)
        return 0
    end
    if p == nil or st.asleep then
        if p == nil then st.rally = nil end
        return 0
    end
    if HN.dist2(x, y, p.x, p.y) > Rally.MOST * Rally.MOST then return 0 end
    return st.rally ~= nil and HN.dist2(x, y, p.x, p.y) < 144 and Rally.THERE or Rally.SCORE
end

local function own(body, rec, st, g, now)
    local p, most = wanted(rec, st)
    if p == nil then
        st.rally = nil
        Rally.count.met = Rally.count.met + 1
        return Store.fullName(rec) .. " need not wait any longer"
    end
    local x, y = body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(x, y, p.x + 0.5, p.y + 0.5))
    if d > Rally.AT or math.floor(body:getZ()) ~= p.z then
        if g.pace ~= 0 then g.pace = 0 Body.setPace(body, 0) end
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt >= 3000) then
            g.tries = (g.tries or 0) + 1
            if g.tries > 12 then
                p.no = Places.now()
                return Store.fullName(rec) .. " can't get back to where they were to meet"
            end
            if st.rally == nil and not g.told then
                g.told = true
                Rally.count.back = Rally.count.back + 1
                HN.log(Store.fullName(rec) .. " goes to where they were to meet, " .. HN.round(d) .. " tiles off")
            end
            g.goAt = now
            local sq = Body.findFreeSquare(p.x, p.y, p.z, 0, 2)
            Goals.go(body, rec, st, g, sq ~= nil and sq:getX() or p.x, sq ~= nil and sq:getY() or p.y, p.z)
        end
        return nil
    end
    if rec.goalX ~= nil and d <= Rally.AT * 0.6 then Walk.halt(body, rec) end
    local nowMin = Places.now()
    if st.rally == nil then
        st.rally = { at = nowMin }
        g.tries = 0
        Goals.news(rec.id)
        local alone = true
        for id, e in pairs(st.ppl or {}) do if now - e.at < 5000 and Party.with(rec, id) then alone = false end end
        Talk.say(rec.id, body, Talk.wording(alone and "meetwait" or "meetthere", Talk.manner(rec, st)))
        HN.log(Store.fullName(rec) .. " is where they were to meet, and waits")
    end
    if nowMin - st.rally.at >= most then
        giveUp(rec, st, p, nowMin)
        return Store.fullName(rec) .. " gives up waiting"
    end
    if rec.goalX == nil and (g.lookAt == nil or now - g.lookAt >= 7000) then
        g.lookAt, g.lookN = now, (g.lookN or 0) + 1
        local a = g.lookN * 2.1
        body:faceLocationF(x + math.cos(a) * 5, y + math.sin(a) * 5)
    end
    return nil
end

Goals.add({ name = "regroup", kind = "company", word = "the others", keep = 6, score = score, own = own,
    setOut = function() return "looks for the others where they were to meet" end })

local describe = Party.describe
Party.describe = function(rec, me)
    local out = describe(rec, me)
    local p = Rally.of(rec)
    if p ~= nil and p.no == nil and rec.party ~= nil and rec.party.lost ~= nil then out[#out + 1] = "Goes to where you were to meet, " .. p.x .. "," .. p.y end
    return out
end
local onPaper = Party.onPaper
Party.onPaper = function(rec)
    onPaper(rec)
    local p = rec.party ~= nil and rec.party.lost ~= nil and rec.party.meet or nil
    if not Rally.ON or p == nil or p.no ~= nil or rec.pp ~= nil or Places.now() - rec.party.lost > Rally.WAIT_MIN then return end
    if HN.dist2(rec.x, rec.y, p.x, p.y) <= Rally.MOST * Rally.MOST then Store.setPos(rec, p.x + 0.5, p.y + 0.5, p.z) end
end
local changed = Party.changed
Party.changed = function(rec, w, what)
    if changed ~= nil then changed(rec, w, what) end
    if what == "found" and rec.party ~= nil and rec.party.meet ~= nil then rec.party.meet.no = nil end
    if what == "found" or what == "joins" then
        local st = HN.RT.walk[rec.id]
        if st ~= nil then st.rally = nil end
        local lead = Store.get(w)
        if lead ~= nil then Goals.news(w) end
    elseif what == "lost" then
        Goals.news(rec.id)
        if Store.get(w) ~= nil then Goals.news(w) end
    end
end

function Rally.reset()
    for k in pairs(said) do said[k] = nil end
    due = 0
    Rally.count.agreed, Rally.count.back, Rally.count.met = 0, 0, 0
end

return Rally
