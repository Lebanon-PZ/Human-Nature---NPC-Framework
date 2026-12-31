local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Carry = require "HumanNature/HN_Carry"
local Bag = require "HumanNature/HN_Bag"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Defend = require "HumanNature/HN_Defend"
local Fight = require "HumanNature/HN_Fight"
local Signs = require "HumanNature/HN_Signs"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"
local Recruit = require "HumanNature/HN_Recruit"
local Held = require "HumanNature/HN_Held"
local Yield = require "HumanNature/HN_Yield"

local Captive = {}
HN.Captive = Captive

Captive.ON = true
Captive.R = 18
Captive.WAITS = 6
Captive.LEASH = 12
Captive.LEASH_MS = 9000
Captive.GONE = 45
Captive.GONE_MS = 8000
Captive.SCORE = 72
Captive.FEED_MIN = 720
Captive.WORK_MIN, Captive.WORK_DAY = 120, 3
Captive.TRUST = { hour = 0.1, work = 7, told = 12, lie = -30, caught = -40, asked = -1 }
Captive.FREE = 30
Captive.STAY = 45
Captive.TURN = { line = 30, each = 9, loyal = 0.12, again = 360 }
Captive.LIE_MIN = 1440
Captive.LONG = 21 * 1440
Captive.KIND = 45
Captive.changed = nil
Captive.last = nil

local function all() return Store.houses("held") end
local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function did(key, what, more)
    Captive.last = { what = what, more = more }
    if Captive.changed ~= nil then HN.tryOnce("captive.changed", Captive.changed, key, what) end
end
local function say(rec, thought)
    local b = rec ~= nil and HN.RT.bodies[rec.id] or nil
    if b ~= nil then Talk.say(rec.id, b, Talk.wording(thought, Talk.manner(rec, HN.RT.walkState(rec.id)))) end
end
local function halo(p, k) if p ~= nil and HaloTextHelper ~= nil then HN.tryOnce("captive.halo", HaloTextHelper.addText, p, getText("IGUI_HN_captive_" .. k)) end end
Captive.LOOSE = { ran = "ran", ["let go"] = "letgo", paid = "letgo", stay = "stay" }
local live = {}
function Captive.of(key) return key ~= nil and all()[key] or nil end
function Captive.you() local p = player() return p ~= nil and all()[Grudge.key(p)] or nil end
function Captive.bound() local c = Captive.you() return c ~= nil and c.rope == true end

local function keepers(c, p, awake)
    local out = {}
    local ids = Group.isId(c.by) and Group.members(c.by) or { c.who }
    for _, id in ipairs(ids) do
        local r, b = Store.get(id), HN.RT.bodies[id]
        if r ~= nil and b ~= nil and Body.isAlive(b) and r.held == nil and r.gave == nil then
            local st = HN.RT.walkState(id)
            if st.down == nil and not (awake and st.asleep) and not (st.feud ~= nil and st.feud.mode == "away") then out[#out + 1] = { rec = r, body = b, st = st, d2 = HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) } end
        end
    end
    table.sort(out, function(a, b) if a.d2 ~= b.d2 then return a.d2 < b.d2 end return a.rec.id < b.rec.id end)
    return out
end
Captive.keepers = keepers

local function hands(p, free)
    HN.tryOnce("captive.hands", function()
        p:setAuthorizeMeleeAction(free)
        p:setAuthorizeShoveStomp(free)
        if not free and (p:getPrimaryHandItem() ~= nil or p:getSecondaryHandItem() ~= nil) then
            p:setPrimaryHandItem(nil)
            p:setSecondaryHandItem(nil)
        end
    end)
end
local function disarm(p, rec)
    local list, left, took = {}, {}, {}
    local function look(c)
        local items = c:getItems()
        for i = items:size() - 1, 0, -1 do
            local it = items:get(i)
            if it:IsInventoryContainer() then look(it:getInventory())
            elseif instanceof(it, "HandWeapon") then list[#list + 1] = { it = it, c = c } end
        end
    end
    look(p:getInventory())
    p:setPrimaryHandItem(nil)
    p:setSecondaryHandItem(nil)
    for _, q in ipairs(list) do
        local e = Carry.read(q.it)
        q.c:Remove(q.it)
        took[#took + 1] = e
        if e ~= nil then if Carry.fits(rec, e) then Carry.put(rec, e) else left[#left + 1] = e end end
    end
    local b = HN.RT.bodies[rec.id]
    if #left > 0 and b ~= nil then Bag.leave(b, left) end
    local c = all()[Grudge.key(p)]
    if c ~= nil then c.arms = Held.noteArms(c.arms, took, false) end
    return #list
end
function Captive.take(p, rec, now)
    if not Captive.ON or rec == nil then return false end
    local key = Grudge.key(p)
    local home = rec.grp ~= nil and Group.home(rec.grp) or rec.home
    if home == nil or Party.kin(rec, key) then return false end
    local c = all()[key]
    if c == nil then
        local e, take = Held.ropeOf(rec)
        if e == nil or not take() then return false end
        c = { at = now or Group.now(), trust = 0, tries = 0, tie = e }
        Store.markHouse("held", key, c)
        halo(p, "taken")
    end
    c.who, c.by, c.rope, c.there = rec.id, Group.side(rec.id), true, nil
    c.place = { x = home.x, y = home.y, z = home.z or 0, b = home.b }
    live[key] = {}
    disarm(p, rec)
    hands(p, false)
    if rec.grp ~= nil then Parley.mark(key, rec.grp, "held", "tookyou", "in", Group.now()) end
    Visit.memo(rec.grp or rec.id, key).held = Group.now()
    for _, id in ipairs(Party.of(key) or {}) do local r = Store.get(id) if r ~= nil and r.party ~= nil then Party.stay(r, r.x, r.y, r.z) end end
    Goals.news(rec.id)
    did(key, "taken", rec.id)
    HN.log(Store.fullName(rec) .. " has you, hands tied")
    return true
end
Yield.takeYou = function(p, rec) return Captive.take(p, rec) end

function Captive.free(key, how)
    local c = all()[key]
    if c == nil then return false end
    Store.markHouse("held", key, nil)
    live[key] = nil
    local p = player()
    if p ~= nil and Grudge.key(p) == key then
        hands(p, true)
        halo(p, Captive.LOOSE[how] or "loose")
        if c.rope and c.tie ~= nil then local it = Carry.make(c.tie) if it ~= nil then p:getInventory():AddItem(it) end end
        if c.arms ~= nil and (Captive.LOOSE[how] == "letgo" or how == "stay") then
            HN.tryOnce("captive.arms", function()
                local l = Held.armsBack(c.arms, c.by, c.who, p:getX(), p:getY(), key)
                for i = 1, #l do
                    local it = Carry.make(l[i])
                    if it ~= nil then p:getInventory():AddItem(it) end
                end
                if #l > 0 then
                    halo(p, "armsback")
                    HN.log("They give you your weapons back: " .. #l .. " of " .. #c.arms)
                end
            end)
        end
        for id in pairs(HN.RT.bodies) do
            local st = HN.RT.walkState(id)
            if st.foe ~= nil and st.foe.captive then HN.tryOnce("captive.yield", Defend.yield, HN.RT.bodies[id], Store.get(id), st, "it is over") end
        end
    end
    if Group.isId(c.by) and Group.get(c.by) ~= nil then Parley.mark(key, c.by, "held", how == "ran" and "youran" or how == "rescued" and "youran" or "letgo", "in", Group.now()) end
    did(key, "free", how)
    HN.log("You are free: " .. tostring(how))
    return true
end
function Captive.untie(key)
    local c, p = all()[key], player()
    if c == nil or not c.rope then return false end
    c.rope = nil
    if p ~= nil then hands(p, true) end
    local r = Store.get(c.who or "")
    if c.tie ~= nil and r ~= nil then Carry.put(r, c.tie) end
    c.tie = nil
    return true
end
function Captive.caught(key, by)
    local c = all()[key]
    if c == nil then return end
    local L = live[key] or {}
    live[key] = L
    local again = c.warned
    c.warned, c.trust, c.tries = true, math.max(0, c.trust + Captive.TRUST.caught), (c.tries or 0) + 1
    L.running, L.chase, L.warnAt, L.unseenAt = nil, nil, nil, nil
    if by ~= nil then c.who = by.id end
    if not c.rope then
        local r = Store.get(c.who or "")
        local e, take = nil, nil
        if r ~= nil then e, take = Held.ropeOf(r) end
        if e ~= nil and take() then c.tie, c.rope = e, true end
    end
    c.there = nil
    local p = player()
    if p ~= nil then
        if c.rope then hands(p, false) end
        if by ~= nil then disarm(p, by) end
    end
    say(by, again and "held.toldyou" or "held.lastwarning")
    if by ~= nil then Goals.news(by.id) end
    did(key, "caught", again and "again" or "warned")
    HN.log("They have you back" .. (again and ", and it is not the first time" or ", and you are warned"))
end
local gives = Signs.givesHook
Signs.givesHook = function(body, rec, st, p, now)
    local key = Grudge.key(p)
    local c = all()[key]
    if c ~= nil and Group.side(rec.id) == c.by then
        for _, q in ipairs(keepers(c, p, false)) do if q.st.foe ~= nil then HN.tryOnce("captive.yield", Defend.yield, q.body, q.rec, q.st, "you have stopped") end end
        Captive.caught(key, rec)
        return true
    end
    return gives ~= nil and gives(body, rec, st, p, now) or false
end

local function chase(c, key, l, now, why)
    local n = 0
    for _, q in ipairs(l) do
        if n < 2 and not (c.turn ~= nil and c.turn.done and c.turn.id == q.rec.id) and q.st.foe == nil and q.st.feud == nil then
            Held.still(q.rec)
            q.st.foe = { who = key, at = now, hostile = true, armed = Fight.weapon(q.rec.id, q.body) ~= nil, captive = true }
            n = n + 1
        end
    end
    if n > 0 then HN.log("They come after you: " .. why) end
    return n
end
function Captive.step(now)
    if Store.houseCount("held") == 0 then return end
    local p = player()
    if p == nil then return end
    local key = Grudge.key(p)
    local c = all()[key]
    if c == nil then return end
    if live[key] == nil then live[key] = {} end
    local L = live[key]
    if c.rope then hands(p, false) end
    local who = Store.get(c.who or "")
    if Group.isId(c.by) and Group.get(c.by) == nil or not Group.isId(c.by) and Store.get(c.by) == nil then return Captive.free(key, "nobody") end
    if who == nil or who.held ~= nil then
        local l = Group.isId(c.by) and Group.members(c.by) or {}
        c.who = l[1]
        if c.who == nil then return Captive.free(key, "nobody") end
    end
    local near = keepers(c, p, true)
    local px, py = p:getX(), p:getY()
    local seen, close = false, false
    for _, q in ipairs(near) do
        if q.d2 <= 40 * 40 then close = true end
        if (q.st.seesPlayer == true or q.d2 < 6) and not (c.turn ~= nil and c.turn.done and c.turn.id == q.rec.id) then seen = true end
    end
    if seen then L.unseenAt = nil else L.unseenAt = L.unseenAt or now end
    local chased = nil
    for _, q in ipairs(near) do if q.st.foe ~= nil and q.st.foe.captive then chased = q end end
    if L.running and Visit.youDown(p) then
        for _, q in ipairs(near) do if q.st.foe ~= nil then HN.tryOnce("captive.yield", Defend.yield, q.body, q.rec, q.st, "you are down") end end
        if near[1] ~= nil and near[1].d2 < 100 then return Captive.caught(key, (chased or near[1]).rec) end
    end
    if not close and (c.there or L.running) and near[1] == nil then
        L.aloneAt = L.aloneAt or now
        if now - L.aloneAt > 20000 and (L.running or HN.dist2(px, py, c.place.x, c.place.y) <= 60 * 60 and L.fought) then return Captive.free(key, L.fought and "rescued" or "ran") end
    else L.aloneAt = nil end
    if c.there then
        local d2 = HN.dist2(px, py, c.place.x, c.place.y)
        if d2 <= Captive.R * Captive.R then
            if L.running and chased == nil then L.running, L.cried = nil, nil end
            return
        end
        if not L.running then
            L.running, L.runAt = true, now
            did(key, "runs")
            HN.log("You step off their land: you are running")
        end
        if seen and not L.cried then
            L.cried = true
            for _, q in ipairs(near) do if q.st.seesPlayer == true then say(q.rec, "held.runaway") HN.tryOnce("captive.cry", HN.Sound.make, q.body, q.rec, q.st, "shout", now, q.body:getX(), q.body:getY(), math.floor(q.body:getZ()), false) break end end
            chase(c, key, near, now, "you ran")
        end
        if not seen and L.unseenAt ~= nil and now - L.unseenAt > Captive.GONE_MS and d2 > Captive.GONE * Captive.GONE then return Captive.free(key, "ran") end
        return
    end
    local lb = HN.RT.bodies[c.who]
    if lb == nil then
        L.lostAt = L.lostAt or now
        if now - L.lostAt > 30000 then
            if #near > 0 then c.who = near[1].rec.id L.lostAt = nil Goals.news(c.who) else return Captive.free(key, "ran") end
        end
        return
    end
    L.lostAt = nil
    if HN.dist2(lb:getX(), lb:getY(), c.place.x, c.place.y) <= 64 and HN.dist2(px, py, c.place.x, c.place.y) <= Captive.R * Captive.R then
        c.there = true
        if not (c.warned and (c.tries or 0) >= 2) then Captive.untie(key) end
        say(Store.get(c.who), "held.stayhere")
        Goals.news(c.who)
        did(key, "there")
        HN.log("You are at their place" .. (c.rope and ", the rope stays on" or ": the rope comes off"))
        return
    end
    local d2 = HN.dist2(px, py, lb:getX(), lb:getY())
    if d2 <= Captive.LEASH * Captive.LEASH then L.warnAt = nil return end
    if L.warnAt == nil then
        L.warnAt = now
        say(Store.get(c.who), "held.keepup")
    elseif now - L.warnAt > Captive.LEASH_MS then
        if not L.running then L.running = true did(key, "runs") chase(c, key, near, now, "you fell back") end
        if not seen and L.unseenAt ~= nil and now - L.unseenAt > Captive.GONE_MS and d2 > Captive.GONE * Captive.GONE then return Captive.free(key, "ran") end
    end
end

local function leads(rec)
    if Store.houseCount("held") == 0 then return nil end
    local p = player()
    local c = p ~= nil and all()[Grudge.key(p)] or nil
    if c == nil or c.there or c.who ~= rec.id then return nil end
    return c, p
end
Goals.add({
    name = "leadyou", kind = "leadyou", word = "home with you", keep = 10,
    score = function(rec, st) return st ~= nil and not st.asleep and leads(rec) ~= nil and Captive.SCORE or 0 end,
    own = function(body, rec, st, g, now)
        local c, p = leads(rec)
        if c == nil then return "has done with you" end
        local d2 = HN.dist2(body:getX(), body:getY(), p:getX(), p:getY())
        if d2 > Captive.WAITS * Captive.WAITS then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            HN.tryOnce("captive.face", function() body:faceLocationF(p:getX(), p:getY()) end)
            return nil
        end
        if Visit.to(body, rec, st, g, c.place.x, c.place.y, c.place.z or 0, 4, now) == "no" then g.tries = 0 end
        return nil
    end,
    ownStop = function() end,
    setOut = function() return "takes you along" end,
})

function Captive.voice(c)
    if Group.isId(c.by) then return Store.get(Group.voice(c.by) or c.who or "") end
    return Store.get(c.by)
end
function Captive.hour(now)
    if Store.houseCount("held") == 0 then return end
    local p = player()
    if p == nil then return end
    local key = Grudge.key(p)
    local c = all()[key]
    if c == nil or not c.there then return end
    c.trust = math.min(100, c.trust + Captive.TRUST.hour)
    local v = Captive.voice(c)
    if c.fedAt == nil or now - c.fedAt >= Captive.FEED_MIN then
        local got = false
        for _, kind in ipairs({ "food", "water" }) do
            local fed = nil
            if Group.isId(c.by) then
                for _, e in ipairs(Commons.of(c.by) or {}) do if fed == nil and Commons.kind(e) == kind and Commons.amount(e, kind, now) > 0 and Commons.take(c.by, e) then fed = e end end
            end
            if fed == nil and v ~= nil then
                if kind == "food" then fed = HN.Pack.food(v) else fed = Carry.best(v, function(x) return not x.worn and Commons.kind(x) == "water" and Commons.amount(x, "water", now) > 0 and 1 or nil end) end
                if fed ~= nil and not Carry.drop(v, fed) then fed = nil end
            end
            local it = fed ~= nil and Carry.make(fed) or nil
            if it ~= nil then
                p:getInventory():AddItem(it)
                got = true
            end
        end
        if got then
            local l = keepers(c, p, true)
            if l[1] ~= nil and l[1].d2 < 400 then say(l[1].rec, "held.eatthis") end
        end
        c.fedAt = now
    end
    if c.lieAt ~= nil and now - c.lieAt >= Captive.LIE_MIN then
        c.lieAt, c.told = nil, "caught"
        c.trust = math.max(0, c.trust + Captive.TRUST.lie)
        if v ~= nil then Grudge.add(v, key, 8, nil, { k = "struck", what = "a lie you told them" }) say(v, "held.youlied") end
        did(key, "found out")
    end
    if c.work ~= nil and now >= c.work.til then
        c.work = nil
        c.trust = math.min(100, c.trust + Captive.TRUST.work)
        if v ~= nil then Bond.deed(v, key, "time", "you") end
        did(key, "worked")
    end
    if c.turn ~= nil and c.turn.done and c.rope then Captive.untie(key) end
    local kind = pe(v, "kindness")
    if c.trust >= Captive.FREE and kind >= Captive.KIND and now - c.at >= 2 * 1440 or now - c.at >= Captive.LONG then
        say(v, "held.yougo")
        Captive.free(key, "let go")
    end
end
HN.Sched:add({ name = "captive.step", every = 1000, clock = "game", perNpc = false, minRealMs = 200, why = "you, held by others: the rope, their border", fn = function(now) HN.tryOnce("captive.step", Captive.step, now) end })
Group.onHour(function(now) HN.tryOnce("captive.hour", Captive.hour, now) end)

local function with(c2)
    local c = all()[c2.who]
    if c == nil or Group.side(c2.rec.id) ~= c.by or c2.rec.held ~= nil then return nil end
    return c
end
Captive.with = with
Thread.facts["captive.with"] = function(c) return with(c) ~= nil end
Thread.facts["captive.there"] = function(c) local x = with(c) return x ~= nil and x.there == true end
Thread.facts["captive.tied"] = function(c) local x = with(c) return x ~= nil and x.rope == true end
Thread.facts["captive.canwork"] = function(c)
    local x = with(c)
    if x == nil or not x.there or x.rope or x.work ~= nil then return false end
    local day = math.floor(Group.now() / 1440)
    return x.worked == nil or x.worked.day ~= day or x.worked.n < Captive.WORK_DAY
end
Thread.facts["captive.works"] = function(c) local x = with(c) return x ~= nil and x.work ~= nil end
Thread.facts["captive.cantell"] = function(c) local x = with(c) return x ~= nil and x.told == nil and Visit.yourHome(c.who) ~= nil end
Thread.facts["captive.incharge"] = function(c) local x = with(c) return x ~= nil and Captive.voice(x) == c.rec end
Thread.facts["captive.canturn"] = function(c)
    local x = with(c)
    return x ~= nil and x.there == true and Captive.voice(x) ~= c.rec and not (x.turn ~= nil and x.turn.done)
end
Thread.facts["captive.haspeople"] = function(c) local g = Group.of(c.who) return with(c) ~= nil and g ~= nil and #Group.members(g) > 0 and with(c).deal == nil end
local function cres(k) return function(c) return c.st.talk ~= nil and c.st.talk.cres == k end end
Thread.facts["captive.res.yes"] = cres("yes")
Thread.facts["captive.res.soon"] = cres("soon")
Thread.facts["captive.res.stay"] = cres("stay")
Thread.facts["captive.res.listens"] = cres("listens")
Thread.facts["captive.res.helps"] = cres("helps")
Thread.facts["captive.res.again"] = cres("again")

function Captive.talkRound(c, rec, key, now)
    local T = Captive.TURN
    if c.turnAt ~= nil and now - c.turnAt < T.again then return "again" end
    c.turnAt = now
    if c.turn == nil or c.turn.id ~= rec.id then c.turn = { id = rec.id, v = 0 } end
    local v = Captive.voice(c)
    local to = v ~= nil and Bond.trust(rec, v.id) or 0
    local gain = T.each + Bond.trust(rec, key) * 0.4 + (50 - pe(rec, "loyalty")) * T.loyal - to * 0.25 + (pe(rec, "kindness") - 50) * 0.08
    if gain <= 1 then return "never" end
    c.turn.v = c.turn.v + gain
    Grudge.deed(rec, key, "word")
    if c.turn.v >= T.line then
        c.turn.done = true
        did(key, "turned", rec.id)
        HN.log(Store.fullName(rec) .. " will look the other way")
        return "helps"
    end
    return "listens"
end
Thread.effects["captive"] = function(c2, word)
    local c, key, rec, t = with(c2), c2.who, c2.rec, c2.st.talk
    if c == nil then return end
    local now, res = Group.now(), nil
    if word == "work" then
        local day = math.floor(now / 1440)
        if c.worked == nil or c.worked.day ~= day then c.worked = { day = day, n = 0 } end
        c.worked.n = c.worked.n + 1
        c.work = { til = now + Captive.WORK_MIN }
        res = "yes"
    elseif word == "truth" or word == "lie" then
        c.told = word == "truth" and "true" or "lie"
        c.trust = math.min(100, c.trust + Captive.TRUST.told)
        if word == "truth" then
            local home = Visit.yourHome(key)
            if home ~= nil and Group.isId(c.by) then
                Visit.know(c.by, key, home, now)
                local m = Group.slot(c.by, Group.side(key))
                m.has = m.has or {}
                m.has.food, m.hasAt = true, now
            end
        else c.lieAt = now + math.floor((50 - pe(Captive.voice(c), "caution")) * 10) end
        res = "yes"
    elseif word == "turn" then res = Captive.talkRound(c, rec, key, now)
    elseif word == "free" then
        local v = Captive.voice(c)
        if c.trust >= Captive.STAY and v ~= nil and rec.grp ~= nil and HN.tryOnce("captive.welcome", Recruit.welcomeYou, rec.grp, key, now) == true then res = "stay"
        elseif c.trust >= Captive.FREE and pe(v, "kindness") >= Captive.KIND - 10 then
            res = "yes"
            Captive.free(key, "let go")
        else
            c.trust = math.max(0, c.trust + Captive.TRUST.asked)
            res = c.trust >= Captive.FREE * 0.5 and "soon" or "no"
        end
    elseif word == "stay" then
        local gid = rec.grp
        Captive.free(key, "stay")
        if gid ~= nil then HN.tryOnce("captive.stay", Recruit.youJoin, key, gid, now) end
        res = "yes"
    elseif word == "deal" then
        c.deal = now
        res = "yes"
        if HN.Ransom ~= nil then HN.tryOnce("captive.deal", HN.Ransom.sendWord, key, now) end
    elseif word == "untie" then
        if c.there and not c.warned and c.trust >= 3 then Captive.untie(key) res = "yes" else res = "no" end
    end
    if t ~= nil then t.cres = res end
end
local came = Talk.cameHook
Talk.cameHook = function(rec, st)
    if Store.houseCount("held") > 0 then
        local c = Captive.you()
        if c ~= nil and Group.side(rec.id) == c.by then return true end
    end
    return came ~= nil and came(rec, st) or false
end

function Captive.reset() for k in pairs(live) do live[k] = nil end end
Events.OnGameStart.Add(Captive.reset)
Captive.live = live
if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(function(p) HN.tryOnce("captive.dead", function() local k = Grudge.key(p) Store.markHouse("held", k, nil) live[k] = nil end) end) end

return Captive
