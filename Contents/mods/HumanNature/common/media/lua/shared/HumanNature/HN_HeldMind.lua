local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Carry = require "HumanNature/HN_Carry"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Meet = require "HumanNature/HN_Meet"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Group = require "HumanNature/HN_Group"
local Paper = require "HumanNature/HN_Paper"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Held = require "HumanNature/HN_Held"
local Yield = require "HumanNature/HN_Yield"

local Mind = {}
HN.HeldMind = Mind

Mind.ON = true
Mind.KEEP = 4
Mind.PLAY = 95
Mind.TRUST = { hour = 0.15, work = 0.6, told = 8, caught = -45 }
Mind.TIP_H = 20
Mind.TIP_AGAIN = 2 * 1440
Mind.TURN = { hour = 0.5, line = 24, loyal = 0.02 }
Mind.TRY = { base = -52, want = 0.5, night = 14, noguard = 14, away = 14, raid = 18, tool = 8, helped = 22, nerve = 0.25, guard = -14, warned = -10, rope = -18, alone = 30, hurt = 0.3 }
Mind.RUN_R = 45
Mind.CATCH_R = 1.9
Mind.CHASE_R = 26
Mind.CHASE_MS = 60000
Mind.ASK = 3 * 1440
Mind.STAY_TRUST = 6
Mind.LONG = 21 * 1440
Mind.more = nil
Mind.last = nil

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function name(rec) return Store.fullName(rec) end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function did(rec, what, more) Mind.last = { id = rec.id, what = what, more = more } end
local function say(rec, thought)
    local body = HN.RT.bodies[rec.id]
    if body ~= nil then Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end
end
local function keepers(rec)
    local out, side = {}, Held.side(rec)
    if side == nil then return out end
    local ids = Group.isId(side) and Group.members(side) or { side }
    for _, id in ipairs(ids) do
        local r = Store.get(id)
        if r ~= nil and r.held == nil and not (HN.RT.bodies[id] ~= nil and HN.RT.walkState(id).asleep) and not Needs.asleep(r) then
            local d2 = HN.dist2(r.x, r.y, rec.x, rec.y)
            if d2 <= 45 * 45 then out[#out + 1] = r end
        end
    end
    return out
end
Mind.keepers = keepers
local function yourKey(rec)
    local side = Held.side(rec)
    if side == nil then return nil end
    if Group.isId(side) then return Group.keys(side)[1] end
    return Party.isYou(side) and side or nil
end
Mind.yourKey = yourKey

function Mind.weigh(rec, now)
    local h = rec.held
    local who = h.who
    local like = who ~= nil and Bond.trust(rec, who, now) or 0
    local fear = who ~= nil and Bond.fear(rec, who, now) or 0
    local grudge = who ~= nil and math.max(0, Grudge.level(rec, who, now) - Grudge.goodLevel(rec, who, now)) or 0
    local own = Group.of(rec)
    local home = own ~= nil and math.min(12, 4 + 2 * Group.size(own)) or 0
    local treated = (Needs.level(rec, "hunger", now) >= 3 or Needs.level(rec, "thirst", now) >= 3) and -10 or 0
    local w = {
        out = 14 + home + (pe(rec, "loyalty") - 50) * 0.15 + (pe(rec, "nerve") - 50) * 0.15 - like * 0.6 - fear * 0.2 - treated,
        freed = 10 + (pe(rec, "honesty") - 50) * 0.2 + (50 - pe(rec, "nerve")) * 0.15 + home * 0.4 + math.max(0, like) * 0.3 + fear * 0.1 + (h.rope and 0 or 5),
        ["in"] = like * 1.1 + (own == nil and 12 or 0) - home * 0.5 - (own ~= nil and (pe(rec, "loyalty") - 50) * 0.2 or 0) + treated * 1.5 + (h.rope and -8 or 4),
        back = grudge * 1.0 + (pe(rec, "temper") - 50) * 0.25 + (pe(rec, "pride") - 50) * 0.25 - 12 - treated * 0.5,
    }
    if h.want ~= nil then w[h.want] = w[h.want] + Mind.KEEP end
    if Mind.more ~= nil then for k in pairs(w) do w[k] = w[k] + (HN.tryOnce("heldmind.more", Mind.more, rec, k) or 0) end end
    return w
end
Mind.WANTS = { "out", "freed", "in", "back" }
function Mind.wants(rec, now)
    local w, best = Mind.weigh(rec, now), nil
    for _, k in ipairs(Mind.WANTS) do if best == nil or w[k] > w[best] then best = k end end
    return best, w[best]
end
function Mind.how(rec, want)
    if want == "in" or want == "freed" then return "earnest" end
    if (100 - pe(rec, "honesty")) + pe(rec, "ambition") * 0.5 + (want == "back" and 15 or 0) >= Mind.PLAY then return "playing" end
    return "sullen"
end

function Mind.guard(rec)
    local l = keepers(rec)
    local side = Held.side(rec)
    for _, r in ipairs(l) do
        local st = HN.RT.bodies[r.id] ~= nil and HN.RT.walkState(r.id) or nil
        if st ~= nil and st.goal ~= nil and (st.goal.name == "watch" or st.goal.name == "guardgang") then return r end
        if st ~= nil and Meet.sees(st, rec.id, HN.now()) then return r end
    end
    if HN.RT.bodies[rec.id] == nil and #l > 0 then
        if #l >= 3 or not Paper.isNight(HN.hourOfDay()) then return l[1] end
    end
    return nil, side
end
function Mind.moment(rec, w, now)
    local T, h = Mind.TRY, rec.held
    local v = T.base + w * T.want + (pe(rec, "nerve") - 50) * T.nerve - (100 - Health.overall(rec)) * T.hurt
    if Goals.isNight() then v = v + T.night end
    local guard = Mind.guard(rec)
    if guard ~= nil and (h.turn == nil or h.turn.id ~= guard.id or not h.turn.done) then v = v + T.guard else v = v + T.noguard end
    local key = yourKey(rec)
    if key ~= nil then
        local p = player()
        if p == nil or HN.dist2(p:getX(), p:getY(), rec.x, rec.y) > 50 * 50 then v = v + T.away
        elseif not p:isAsleep() and HN.dist2(p:getX(), p:getY(), rec.x, rec.y) < 12 * 12 then v = v + T.guard end
    end
    if Store.houseCount("grpVisit") > 0 then
        for _, vis in pairs(Visit.all()) do if vis.k == "raid" and vis.leg == "door" and key ~= nil and vis.to == key then v = v + T.raid break end end
    end
    if Carry.best(rec, function(x) return x.wd ~= nil and 1 or nil end) ~= nil then v = v + T.tool end
    if h.turn ~= nil and h.turn.done then v = v + T.helped end
    if h.warned then v = v + T.warned end
    if h.rope then v = v + T.rope end
    if not h.rope and h.base == nil and h.place == nil then v = v + T.alone end
    return v
end

local function weakest(rec)
    local side, key = Held.side(rec), yourKey(rec)
    local lead = key
    if lead == nil and Group.isId(side) then lead = Group.voice(side) end
    if lead == nil then return nil end
    local best, bv = nil, nil
    for _, r in ipairs(keepers(rec)) do
        if r.id ~= lead then
            local v = Bond.trust(r, lead) + (pe(r, "loyalty") - 50) * 0.3
            if bv == nil or v < bv then best, bv = r, v end
        end
    end
    return best, lead
end
Mind.weakest = weakest

local function work(rec, now)
    local h, T = rec.held, Mind.TURN
    local o, lead = weakest(rec)
    if o == nil then return end
    if h.turn == nil or h.turn.id ~= o.id and not h.turn.done then h.turn = { id = o.id, v = 0 } end
    if h.turn.done then o = Store.get(h.turn.id) if o ~= nil then Bond.deed(o, rec.id, "time", "them") end return end
    Bond.deed(o, rec.id, "time", "them")
    Grudge.add(o, lead, 0.25, nil, { k = "told", what = "what a prisoner says of them" })
    h.turn.v = h.turn.v + T.hour * (1 + (50 - pe(o, "loyalty")) * T.loyal) * (1 + math.max(-0.5, -Bond.trust(o, lead) * 0.04))
    if h.turn.v >= T.line and Bond.trust(o, lead) < Mind.TURN.line then
        h.turn.done = true
        did(rec, "turned", o.id)
        HN.log(name(rec) .. " has talked " .. name(o) .. " round")
    end
end
local function notice(rec, now)
    local h, key = rec.held, yourKey(rec)
    if key == nil then return end
    if h.tip ~= nil and Store.get(h.tip) == nil then h.tip = nil end
    h.odd = (h.odd or 0) + 1
    if h.odd < Mind.TIP_H or h.tip ~= nil or h.tipAt ~= nil and now - h.tipAt < Mind.TIP_AGAIN then return end
    for _, r in ipairs(keepers(rec)) do
        if (h.turn == nil or h.turn.id ~= r.id or pe(r, "loyalty") >= 60) and pe(r, "loyalty") >= 40 then
            h.tip, h.tipAt, h.odd = r.id, now, 0
            did(rec, "noticed", r.id)
            return
        end
    end
end

function Mind.hour(rec, now)
    local h = rec.held
    if h == nil or not Mind.ON then return nil end
    now = now or Group.now()
    if h.run ~= nil then
        if HN.RT.bodies[rec.id] == nil then Mind.away(rec, now) end
        return nil
    end
    local want, w = Mind.wants(rec, now)
    if want ~= h.want then
        h.want = want
        HN.dlog(name(rec) .. " wants " .. want .. " now (" .. HN.round(w) .. ")")
    end
    h.act = Mind.how(rec, want)
    if h.trust == nil then h.trust = 0 end
    if h.act ~= "sullen" then h.trust = math.min(100, h.trust + Mind.TRUST.hour * (h.job and 2 or 1)) end
    if h.who ~= nil and not Needs.asleep(rec) then
        if h.act == "playing" then
            work(rec, now)
            notice(rec, now)
        end
    end
    if h.rope and h.who ~= nil and Party.isYou(h.who) then
        local p = player()
        if p == nil or HN.dist2(p:getX(), p:getY(), rec.x, rec.y) > Held.LOST * Held.LOST then
            h.aloneAt = h.aloneAt or now
            local seen = Mind.guard(rec)
            if seen == nil and now - h.aloneAt >= Held.LOOSE_MIN then
                Held.untie(rec, nil, "worked loose")
                Mind.bolt(rec, now, "nobody is watching them")
                return name(rec) .. " has got the rope off"
            end
        else h.aloneAt = nil end
    end
    if want == "out" or want == "back" then
        local v = Mind.moment(rec, w, now)
        if Group.over(Held.side(rec) and Group.isId(Held.side(rec)) and Held.side(rec) or "none", "held.try|" .. rec.id, "out", v, now) then
            Mind.bolt(rec, now, want == "back" and "they have had enough of it" or "it is a good moment")
            return nil
        end
    end
    if yourKey(rec) == nil and not h.asking then
        local side = Held.side(rec)
        local r = Store.get(h.who or "")
        if want == "in" and Group.isId(side) and r ~= nil and h.kept and h.trust >= 20 and Bond.trust(rec, r.id) >= Mind.STAY_TRUST and House.welcome(r.hh, r, rec) then
            Mind.join(rec, side, r)
            return name(rec) .. " stays with those who held them"
        end
        if now - h.at >= Mind.LONG or (now - h.at >= Mind.LONG / 3 and h.trust >= 25 and r ~= nil and pe(r, "kindness") >= 45) then
            Held.free(rec, "freed")
            return name(rec) .. " is let go"
        end
    end
    return nil
end
Held.hourHook = Mind.hour

function Mind.join(rec, side, with)
    local hh = Group.isId(side) and Group.get(side) ~= nil and Group.get(side).hh or nil
    local key = yourKey(rec)
    if key ~= nil and HN.Recruit ~= nil then
        Held.free(rec, "joined")
        if rec.hh ~= nil then House.leave(rec, "stays with those who held them", true) end
        if HN.Recruit.yourRoof(key) == nil then Party.join(rec, key, "love") return true end
        local hid = House.yours(HN.Recruit.yourRoof(key).b, key)
        if hid == nil then
            hid = House.found(HN.Recruit.yourRoof(key), nil)
            Store.houses("hh")[hid].you = { [key] = true }
            House.touch()
        end
        House.moveIn(rec, hid, "love", key)
        Group.sync()
        return true
    end
    if hh == nil or with == nil then return false end
    Held.free(rec, "joined")
    if rec.hh ~= nil then House.leave(rec, "stays with those who held them", true) end
    House.moveIn(rec, hh, "love", with.id)
    Group.sync()
    return true
end

function Mind.bolt(rec, now, why)
    local h = rec.held
    if h == nil or h.run ~= nil then return false end
    local body = HN.RT.bodies[rec.id]
    local x, y = body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y
    if h.rope then
        h.rope = nil
        local e = Carry.best(rec, function(q) return q.tie and 1 or nil end)
        if e ~= nil and Carry.drop(rec, e) then
            e.tie = nil
            if body ~= nil then HN.Bag.leave(body, { e }) end
        end
    end
    local to = h.home
    if to == nil or HN.dist2(to.x, to.y, x, y) < 100 then
        local hx, hy = Held.holder(h)
        local dx, dy = x - (hx or x - 1), y - (hy or y)
        local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        to = { x = x + dx / d * 200, y = y + dy / d * 200 }
    end
    h.run = { at = now or Group.now(), x = to.x, y = to.y, fx = x, fy = y }
    h.tries = (h.tries or 0) + 1
    h.stay, h.ahead, h.come, h.back, h.job, h.gang = nil, nil, nil, nil, nil, nil
    if h.turn ~= nil and h.turn.done then
        local o = Store.get(h.turn.id)
        if o ~= nil then HN.log(name(o) .. " looks the other way") end
    end
    Goals.news(rec.id)
    did(rec, "runs", why)
    HN.log(name(rec) .. " makes a run for it: " .. tostring(why))
    if body == nil then Mind.away(rec, now) end
    return true
end
function Mind.gone(rec, now)
    local h = rec.held
    local key, who = yourKey(rec), h.who
    local helper = h.turn ~= nil and h.turn.done and Store.get(h.turn.id) or nil
    h.run = nil
    Held.free(rec, "ran")
    did(rec, "gone")
    HN.log(name(rec) .. " has got away")
    if key ~= nil and rec.grp ~= nil and Group.get(rec.grp) ~= nil then Parley.mark(key, rec.grp, "held", "ran", "in", Group.now()) end
    if helper ~= nil and pe(helper, "loyalty") < 40 and (helper.party ~= nil or helper.hh ~= nil) then
        if helper.party ~= nil then Party.leave(helper, "goes off with somebody they were guarding", true) end
        if helper.hh ~= nil then House.leave(helper, "goes off with somebody they were guarding", true) end
        did(rec, "gone", helper.id)
    end
    return who
end
function Mind.caught(rec, by, now)
    local h = rec.held
    if h == nil or h.run == nil then return nil end
    h.run = nil
    h.trust = math.max(0, (h.trust or 0) + Mind.TRUST.caught)
    local again = h.warned
    h.warned, h.want = true, nil
    Held.still(rec)
    local body = HN.RT.bodies[rec.id]
    did(rec, "caught", again and "again" or "warned")
    HN.log(name(rec) .. " is caught" .. (again and ", and it is not the first time" or " and warned"))
    if by ~= nil then
        if again and Yield.DEADLY and Yield.decide(by, rec.id, now) == "kill" and yourKey(rec) == nil then
            say(by, "held.nomercy")
            Held.free(rec, "ran")
            rec.gave = nil
            local ob, st = HN.RT.bodies[by.id], HN.RT.walkState(by.id)
            if ob ~= nil and body ~= nil then HN.Feud.fightOn(ob, by, st, rec.id, "ran once too often", HN.now(), { hostile = true })
            else Health.wound(rec, Health.hitPart(), "dw", Health.now(), nil, "being caught running") end
            return "killed"
        end
        say(by, again and "held.toldyou" or "held.lastwarning")
        if again and not h.rope then Held.tieBy(rec, by) end
        local you = yourKey(rec)
        if you ~= nil then h.who, h.guard = you, by.id else h.who = by.id end
        h.back = not h.rope or nil
    else
        if not h.rope then h.back = true end
        h.who, h.guard = yourKey(rec) or h.who, nil
    end
    Goals.news(rec.id)
    if Held.changed ~= nil then HN.tryOnce("held.changed", Held.changed, rec, "caught", h.who) end
    return again and "again" or "warned"
end
function Mind.away(rec, now)
    local h = rec.held
    local guard = Mind.guard(rec)
    local v = 55 + (pe(rec, "nerve") - 50) * 0.3 - (guard ~= nil and 35 or 0) + (Paper.isNight(HN.hourOfDay()) and 15 or 0) + ((h.turn ~= nil and h.turn.done) and 25 or 0) - (100 - Health.overall(rec)) * 0.4
    local key = yourKey(rec)
    local ok = ZombRand(100) < v
    if ok then Mind.gone(rec, now) else Mind.caught(rec, guard or keepers(rec)[1] or Store.get(h.who or ""), now) end
    if key ~= nil then
        local l = Group.of(key) ~= nil and Group.members(Group.of(key)) or {}
        local by = nil
        for i = 1, #l do local r = Store.get(l[i]) if by == nil and r ~= nil and r.held == nil then by = r end end
        if by ~= nil then Parley.sign(key, { k = "told", from = rec.grp or "none", by = by.id, what = ok and "ranoff" or "rancaught", d = { id = rec.id }, at = now }) end
    end
    return ok
end

Held.runHook = function(body, rec, st, g, now)
    local h = rec.held
    if st.run == nil or st.run.of ~= h.run then st.run = { of = h.run, ms = now } end
    local r, q = h.run, st.run
    local x, y = body:getX(), body:getY()
    local near, nd = nil, nil
    local p = player()
    local key = yourKey(rec)
    if key ~= nil and p ~= nil then
        local d2 = HN.dist2(x, y, p:getX(), p:getY())
        if d2 <= Mind.CATCH_R * Mind.CATCH_R and math.floor(p:getZ()) == math.floor(body:getZ()) and now - q.ms > 4000 then
            say(rec, "held.allright")
            Mind.caught(rec, nil, Group.now())
            return nil
        end
        nd = d2
        if p:CanSee(body) then q.seen = now end
    end
    for _, o in ipairs(keepers(rec)) do
        local ob = HN.RT.bodies[o.id]
        if ob ~= nil and not (h.turn ~= nil and h.turn.done and h.turn.id == o.id) then
            local ost = HN.RT.walkState(o.id)
            local d2 = HN.dist2(x, y, ob:getX(), ob:getY())
            if Meet.sees(ost, rec.id, now) or d2 < 9 then
                q.seen = now
                if not r.cried then
                    r.cried = true
                    say(o, "held.runaway")
                    HN.tryOnce("heldmind.cry", HN.Sound.make, ob, o, ost, "shout", now, ob:getX(), ob:getY(), math.floor(ob:getZ()), false)
                    HN.log(name(o) .. " sees " .. name(rec) .. " run")
                end
                if r.after == nil or r.after == o.id then r.after = o.id Goals.news(o.id) end
            end
            if d2 <= Mind.CATCH_R * Mind.CATCH_R and now - q.ms > 2500 then
                say(rec, "held.allright")
                Mind.caught(rec, o, Group.now())
                return nil
            end
            if nd == nil or d2 < nd then nd, near = d2, o end
        end
    end
    local far = HN.dist2(x, y, r.fx, r.fy) >= Mind.RUN_R * Mind.RUN_R
    if far and (q.seen == nil or now - q.seen > 6000) or HN.dist2(x, y, r.x, r.y) < 25 or now - q.ms > 300000 then
        Mind.gone(rec, Group.now())
        return "is away"
    end
    Party.setPace(body, st, g, HN.Pace.runs(rec) and 1 or 0)
    if rec.goalX ~= nil and g.goAt ~= nil and now - g.goAt < 12000 then return nil end
    if g.goAt ~= nil and now - g.goAt < 1500 then return nil end
    g.goAt = now
    local dx, dy = r.x - x, r.y - y
    local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    for _, a in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
        local c, s = math.cos(a), math.sin(a)
        local step = math.min(d, 22)
        local sq = Body.findFreeSquare(math.floor(x + (dx * c - dy * s) / d * step), math.floor(y + (dx * s + dy * c) / d * step), 0, 0, 3)
        if sq ~= nil then Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ()) return nil end
    end
    Mind.gone(rec, Group.now())
    return "is away"
end

local function quarry(rec)
    if not Held.any() or rec.held ~= nil then return nil end
    for _, r in pairs(Store.records()) do
        if r.held ~= nil and r.held.run ~= nil and r.held.run.after == rec.id and HN.RT.bodies[r.id] ~= nil then return r end
    end
    return nil
end
Goals.add({
    name = "chaserun", kind = "chaserun", word = "a runaway", keep = 6,
    score = function(rec, st)
        if st == nil or st.asleep or not Held.any() then return 0 end
        return quarry(rec) ~= nil and 64 or 0
    end,
    own = function(body, rec, st, g, now)
        local q = quarry(rec)
        if q == nil then return "has given up the chase" end
        g.at = g.at or now
        if now - g.at > Mind.CHASE_MS then q.held.run.after = "nobody" return "lets them go" end
        local qb = HN.RT.bodies[q.id]
        g.rec, g.paceSt, g.paceBody = rec, st, body
        Held.to(body, rec, st, g, qb:getX(), qb:getY(), math.floor(qb:getZ()), 1.2, now, true)
        return nil
    end,
    ownStop = function(g) if g.paceBody ~= nil and g.pace ~= nil and g.pace ~= 0 and g.paceBody:getCurrentSquare() ~= nil then HN.tryOnce("heldmind.pace", Body.setPace, g.paceBody, 0) end g.pace = nil end,
    setOut = function() return "goes after somebody who has run" end,
})

HN.Sched:add({ name = "heldmind.hour", every = 60000, clock = "game", perNpc = false, minRealMs = 1000, why = "prisoners near you, their hour",
    fn = function()
        if not Held.any() then return end
        local now = Group.now()
        for id, b in pairs(HN.RT.bodies) do
            local r = Store.get(id)
            if r ~= nil and r.held ~= nil and Body.isAlive(b) and (r.held.hourAt == nil or now - r.held.hourAt >= 60) then
                r.held.hourAt = now
                HN.tryOnce("heldmind.near", Mind.hour, r, now)
            end
        end
    end })

local function h(c) return c.rec.held end
local function mine(c) return Thread.fact(c, "held.yours") end
Thread.facts["held.wantsin"] = function(c)
    local x = h(c)
    return mine(c) and x.want == "in" and c.rec.held.trust ~= nil and Bond.trust(c.rec, c.who) >= Mind.STAY_TRUST and (x.asked == nil or Group.now() - x.asked >= Mind.ASK)
end
Thread.facts["held.wantsfree"] = function(c)
    local x = h(c)
    return mine(c) and x.want == "freed" and Group.now() - x.at >= 720 and (x.asked == nil or Group.now() - x.asked >= Mind.ASK)
end
Thread.facts["held.bitter"] = function(c) return h(c) ~= nil and h(c).act == "sullen" end
Thread.facts["held.sweet"] = function(c) return h(c) ~= nil and h(c).act == "playing" end
Thread.facts["held.earnest"] = function(c) return h(c) ~= nil and h(c).act == "earnest" end
Thread.facts["held.hashome"] = function(c) return h(c) ~= nil and c.rec.grp ~= nil and Group.home(c.rec.grp) ~= nil end
Thread.facts["held.told"] = function(c) return h(c) ~= nil and h(c).told ~= nil end
Thread.facts["held.toldlie"] = function(c) return h(c) ~= nil and h(c).told == "lie" and h(c).known == true end
function Mind.tell(rec, key, now)
    local x, gid = rec.held, rec.grp
    local home = gid ~= nil and Group.home(gid) or nil
    if home == nil or x.told ~= nil then return nil end
    if x.act == "sullen" and pe(rec, "loyalty") >= 35 then return "no" end
    local lie = x.act == "playing" or pe(rec, "loyalty") >= 70 and pe(rec, "honesty") < 60
    x.told = lie and "lie" or "true"
    local at = { x = home.x, y = home.y }
    if lie then
        local a = (HN.mod(string.byte(rec.id, #rec.id) * 7, 8)) * math.pi / 4
        at = { x = math.floor(home.x + math.cos(a) * 180), y = math.floor(home.y + math.sin(a) * 180) }
        x.lieAt = at
    end
    local e = Parley.knowOf(key, gid, true)
    e.at = at
    Parley.mark(key, gid, "held", "told", "in", now)
    x.trust = math.min(100, (x.trust or 0) + Mind.TRUST.told)
    x.tx, x.ty = at.x, at.y
    did(rec, "tells", x.told)
    return x.told
end
Thread.slots["heldway"] = function(c)
    local x = h(c)
    if x == nil or x.tx == nil or c.body == nil then return nil end
    return getText(Thread.way(x.tx - c.body:getX(), x.ty - c.body:getY()))
end
Thread.effects["heldmind"] = function(c, word)
    local rec, x = c.rec, c.rec.held
    if x == nil then return end
    local t = c.st.talk
    if word == "people" then
        local res = Mind.tell(rec, c.who, Group.now())
        if t ~= nil then t.hres = res end
        c.known["{heldway"] = nil
    elseif word == "asked" then x.asked = Group.now()
    elseif word == "stay" then
        x.asked = Group.now()
        Bond.deed(rec, c.who, "promise", "you")
        Mind.join(rec, Held.side(rec))
    elseif word == "no" then
        x.asked = Group.now()
        x.trust = math.max(0, (x.trust or 0) - 5)
        Grudge.add(rec, c.who, 3, nil, { k = "struck", what = "turning them down when they asked to stay" })
    end
end
local function hres(k) return function(c) return c.st.talk ~= nil and c.st.talk.hres == k end end
Thread.facts["held.tellsno"] = hres("no")

local function tip(c)
    if not Held.any() then return nil end
    for _, r in ipairs(Held.of(c.who)) do if r.held.tip == c.rec.id then return r end end
    return nil
end
Thread.facts["held.tip"] = function(c) return c.rec.held == nil and tip(c) ~= nil end
Thread.slots["prisoner"] = function(c)
    local r = tip(c)
    if r == nil then
        for _, s in ipairs(Parley.signs(c.who)) do if s.k == "told" and s.by == c.rec.id and s.d ~= nil and s.d.id ~= nil then r = Store.get(s.d.id) end end
    end
    return r ~= nil and r.first or nil
end
Thread.effects["heldtip"] = function(c) local r = tip(c) if r ~= nil then r.held.tip = nil r.held.known = true end end
local function newsIs(k) return function(c)
    for _, s in ipairs(Parley.signs(c.who)) do if s.k == "told" and s.by == c.rec.id then return s.what == k end end
    return false
end end
Thread.facts["news.ranoff"] = newsIs("ranoff")
Thread.facts["news.rancaught"] = newsIs("rancaught")
Thread.facts["news.taken"] = newsIs("taken")

function Mind.proved()
    if not Held.any() then return end
    local p = player()
    if p == nil then return end
    local key = Grudge.key(p)
    for _, r in ipairs(Held.of(key)) do
        local x = r.held
        if x.lieAt ~= nil and HN.dist2(p:getX(), p:getY(), x.lieAt.x, x.lieAt.y) <= 400 then
            x.lieAt, x.known, x.trust = nil, true, 0
            if HaloTextHelper ~= nil then HN.tryOnce("heldmind.halo", HaloTextHelper.addText, p, getText("IGUI_HN_held_lied", r.first)) end
            local e = r.grp ~= nil and Parley.knowOf(key, r.grp, false) or nil
            if e ~= nil then e.at = nil end
            did(r, "found out")
        end
    end
end
HN.Sched:add({ name = "heldmind.proved", every = 60000, clock = "game", perNpc = false, minRealMs = 1000, why = "was what a prisoner told you true", fn = function() HN.tryOnce("heldmind.proved", Mind.proved) end })

function Mind.describe(rec)
    local x = rec.held
    if x == nil or x.want == nil then return nil end
    return ({ out = "Wants to get away", freed = "Wants to be let go", ["in"] = "Would rather stay", back = "Wants to get back at whoever holds them" })[x.want] .. (x.act == "playing" and "; shows something else" or "")
end

return Mind
