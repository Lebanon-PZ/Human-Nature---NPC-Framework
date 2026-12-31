local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Carry = require "HumanNature/HN_Carry"
local Bag = require "HumanNature/HN_Bag"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Fight = require "HumanNature/HN_Fight"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local Feud = require "HumanNature/HN_Feud"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Held = require "HumanNature/HN_Held"
local Mind = require "HumanNature/HN_HeldMind"

local Work = {}
HN.HeldWork = Work

Work.ON = true
Work.JOBS = { build = true, farm = true }
Work.REACH = 9
Work.SLACK = 14
Work.LOOK = 10
Work.SWING_MS = 1300
Work.SWING = 0.5
Work.LOGS = 4
Work.OUT_H = { 7, 18 }
Work.WOODS = 55
Work.PAPER_H = 5
Work.SHIELD = 0.35
Work.SHIELD_AGAIN = 360
Work.mayHook = nil
Work.last = nil

local function did(rec, what, more) Work.last = { id = rec.id, what = what, more = more } end
local function name(rec) return Store.fullName(rec) end

function Work.may(rec, job)
    local h = rec.held
    if h == nil or not h.job or h.rope or h.base == nil or not Work.JOBS[job] then return false end
    if Work.mayHook ~= nil then
        local v = HN.tryOnce("heldwork.may", Work.mayHook, rec, job)
        if v ~= nil then return v end
    end
    local base = Base.get(h.base)
    return base ~= nil and (base.heldJobs == nil or base.heldJobs[job] ~= false)
end
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if rec.held ~= nil and Work.JOBS[goal.name] and rec.gave == nil then return Work.may(rec, goal.name) end
    return may == nil or may(rec, st, goal)
end
local wbase = Watch.base
Watch.base = function(rec)
    local h = rec.held
    if h ~= nil then
        if h.job and h.base ~= nil and Base.get(h.base) ~= nil then return h.base, Base.get(h.base) end
        return nil
    end
    return wbase(rec)
end

local axes = {}
function Work.axe(t)
    if axes[t] == nil then
        local item = instanceItem(t)
        axes[t] = item ~= nil and instanceof(item, "HandWeapon") and (item:getTreeDamage() or 0) or 0
        if axes[t] < 10 then axes[t] = 0 end
    end
    return axes[t]
end
function Work.axeOn(rec) return Carry.best(rec, function(e) if e.wd == nil then return nil end local v = Work.axe(e.t) return v > 0 and v or nil end) end
function Work.tree(x, y, cx, cy, r, no, gx, gy)
    local cell, best, bd = getCell(), nil, nil
    for dx = -r, r do
        for dy = -r, r do
            local tx, ty = math.floor(cx) + dx, math.floor(cy) + dy
            local d = HN.dist2(x, y, tx, ty)
            if (bd == nil or d < bd) and (gx == nil or HN.dist2(tx, ty, gx, gy) < (Work.REACH - 1.5) ^ 2) and not (no ~= nil and no[tx .. "," .. ty]) then
                local sq = cell:getGridSquare(tx, ty, 0)
                if sq ~= nil and sq:getTree() ~= nil then best, bd = { x = tx, y = ty }, d end
            end
        end
    end
    return best
end
local function isLog(e) return e.t == "Base.Log" end
function Work.logsOn(rec)
    local n = 0
    Carry.best(rec, function(e) if isLog(e) then n = n + 1 end return nil end)
    return n
end
function Work.lay(rec)
    local out, body = {}, HN.RT.bodies[rec.id]
    if body == nil then return 0 end
    while true do
        local e = Carry.best(rec, function(x) return isLog(x) and 1 or nil end)
        if e == nil or not Carry.drop(rec, e) then break end
        out[#out + 1] = e
    end
    return #out > 0 and Bag.leave(body, out) or 0
end
function Work.gang(rec, x, y)
    local h = rec.held
    if h == nil or Work.axeOn(rec) == nil then return false end
    h.gang, h.stay, h.ahead = { x = math.floor(x), y = math.floor(y), n = 0 }, nil, nil
    Goals.news(rec.id)
    did(rec, "gang")
    return true
end
function Work.endGang(rec)
    local h = rec.held
    if h == nil or h.gang == nil then return end
    h.gang = nil
    local st = HN.RT.walk[rec.id]
    if st ~= nil and st.meal ~= nil then Meal.stop(st) end
    Goals.news(rec.id)
end

Held.gangHook = function(body, rec, st, g, now)
    local h = rec.held
    local q = h.gang
    local gx, gy, gz = Held.holder(h)
    local x, y = body:getX(), body:getY()
    if gx == nil then Work.endGang(rec) return false end
    if h.kept and (q.done or HN.hourOfDay() >= Work.OUT_H[2]) then Work.endGang(rec) return false end
    local d2 = HN.dist2(x, y, gx, gy)
    if d2 > Work.SLACK * Work.SLACK then
        if (h.want == "out" or h.want == "back") and (g.slackAt == nil or now - g.slackAt > 8000) then
            g.slackAt = now
            local _, w = Mind.wants(rec, Group.now())
            if Mind.moment(rec, w, Group.now()) + 22 > 0 then
                if st.meal ~= nil then Meal.stop(st) end
                Mind.bolt(rec, Group.now(), "nobody is near enough to stop them")
                return true
            end
        end
    end
    if d2 > Work.REACH * Work.REACH then
        if g.chop then g.chop = nil Meal.stop(st) end
        g.tree = nil
        Held.to(body, rec, st, g, gx, gy, gz, Work.REACH - 3, now)
        return true
    end
    if g.pick ~= nil and Work.logsOn(rec) < 3 then
        for dx = -2, 2 do
            for dy = -2, 2 do
                local sq = getCell():getGridSquare(g.pick.x + dx, g.pick.y + dy, 0)
                local w = sq ~= nil and sq:getWorldObjects() or nil
                for i = 0, w ~= nil and w:size() - 1 or -1 do
                    local it = w:get(i):getItem()
                    if it ~= nil and it:getFullType() == "Base.Log" and Carry.fits(rec, Carry.read(it)) then
                        if Held.to(body, rec, st, g, g.pick.x + dx + 0.5, g.pick.y + dy + 0.5, 0, 1.6, now) == "there" then Carry.take(body, rec, st, w:get(i)) end
                        return true
                    end
                end
            end
        end
    end
    g.pick = nil
    local axe = Work.axeOn(rec)
    if axe == nil then Work.endGang(rec) return false end
    if g.tree == nil then
        if g.lookAt ~= nil and now - g.lookAt < 5000 then return true end
        g.lookAt = now
        g.tree = Work.tree(x, y, q.x, q.y, Work.LOOK, g.no, gx, gy)
        if g.tree == nil then q.done = true return true end
        g.sx, g.sy = Places.standBeside(g.tree.x, g.tree.y, 0, x, y)
        if g.sx == nil or HN.dist2(g.sx, g.sy, gx, gy) > Work.REACH * Work.REACH then
            g.no = g.no or {}
            g.no[g.tree.x .. "," .. g.tree.y] = true
            g.tree, g.lookAt = nil, nil
            return true
        end
    end
    local sq = getCell():getGridSquare(g.tree.x, g.tree.y, 0)
    local tree = sq ~= nil and sq:getTree() or nil
    if tree == nil then g.tree, g.chop = nil, nil return true end
    if Held.to(body, rec, st, g, g.sx + 0.5, g.sy + 0.5, 0, 0.9, now) ~= "there" then
        g.wayAt = g.wayAt or now
        if now - g.wayAt > 15000 then g.no = g.no or {} g.no[g.tree.x .. "," .. g.tree.y] = true g.tree, g.wayAt = nil, nil end
        return true
    end
    g.wayAt = nil
    if not g.chop then
        g.chop, g.swingAt = true, now
        body:faceLocationF(g.tree.x + 0.5, g.tree.y + 0.5)
        Meal.start(body, rec, st, { move = "chop", item = Carry.make(axe), right = true }, now)
        return true
    end
    if now - g.swingAt < Work.SWING_MS then return true end
    g.swingAt = now
    tree:setHealth(math.floor(tree:getHealth() - Work.axe(axe.t) * Work.SWING * (1 + 0.1 * (Skills.level(rec, "Axe") or 0))))
    HN.tryOnce("heldwork.chop", function()
        body:getEmitter():playSound("ChopTree")
        addSound(body, math.floor(x), math.floor(y), 0, 20, 20)
    end)
    if tree:getHealth() > 0 then return true end
    Meal.stop(st)
    HN.tryOnce("heldwork.topple", function() tree:toppleTree() end)
    HN.tryOnce("heldwork.skill", Skills.gain, rec, "Axe", 4, "felling")
    q.n = q.n + 1
    g.pick, g.tree, g.chop = g.tree, nil, nil
    h.trust = math.min(100, (h.trust or 0) + Mind.TRUST.work)
    did(rec, "felled", q.n)
    HN.log(name(rec) .. " has felled a tree")
    return true
end
local own = Goals.byName.held.own
Goals.byName.held.own = function(body, rec, st, g, now)
    local h = rec.held
    if h ~= nil and h.gang == nil and h.run == nil and (g.logAt == nil or now - g.logAt > 3000) then
        g.logAt = now
        if Work.logsOn(rec) > 0 then
            local id, base = Base.at(body:getX(), body:getY())
            if id ~= nil and Group.side(base.who) == Held.side(rec) then
                local n = Work.lay(rec)
                if n > 0 then did(rec, "laid", n) HN.log(name(rec) .. " lays down " .. n .. " logs") end
            end
        end
    end
    return own(body, rec, st, g, now)
end
local over = Goals.byName.held.ownStop
Goals.byName.held.ownStop = function(g)
    if g.chop and g.paceSt ~= nil and g.paceSt.meal ~= nil then g.chop = nil Meal.stop(g.paceSt) end
    over(g)
end

function Work.woods(base)
    local x1, y1, x2, y2 = Base.bounds(base)
    local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    local best = nil
    for r = 12, Work.WOODS, 6 do
        for a = 0, 11 do
            local x, y = math.floor(mx + math.cos(a * math.pi / 6) * r), math.floor(my + math.sin(a * math.pi / 6) * r)
            if best == nil and Base.at(x, y) == nil then
                local n = 0
                for dx = -4, 4, 2 do for dy = -4, 4, 2 do
                    local sq = getCell():getGridSquare(x + dx, y + dy, 0)
                    if sq ~= nil and sq:getTree() ~= nil then n = n + 1 end
                end end
                if n >= 3 then
                    local f = Body.freeNear(x, y, 0)
                    if f ~= nil then best = { x = f:getX(), y = f:getY() } end
                end
            end
        end
    end
    return best
end
function Work.canSend(guard, key)
    local id, base = Watch.base(guard)
    if id == nil or guard.held ~= nil then return "noprisoners" end
    local l = {}
    for _, r in ipairs(Held.of(key)) do if r.held.base == id and r.held.run == nil and HN.RT.bodies[r.id] ~= nil and #l < 4 then l[#l + 1] = r end end
    if #l == 0 then return "noprisoners" end
    local h = HN.hourOfDay()
    if h < Work.OUT_H[1] or h >= Work.OUT_H[2] - 2 then return "late" end
    if Fight.weapon(guard.id, HN.RT.bodies[guard.id]) == nil then return "noweapon" end
    local n = 0
    for _, r in ipairs(l) do if Work.axeOn(r) ~= nil then n = n + 1 end end
    if n == 0 and Work.axeOn(guard) == nil then return "noaxe" end
    local w = Work.woods(base)
    if w == nil then return "notrees" end
    return nil, l, w, id
end
function Work.send(guard, key)
    local why, l, w, id = Work.canSend(guard, key)
    if why ~= nil then return why end
    local take = {}
    for _, r in ipairs(l) do
        if Work.axeOn(r) == nil then
            local held = Fight.held[guard.id]
            local e = Carry.best(guard, function(x) return x.wd ~= nil and Work.axe(x.t) > 0 and not (held ~= nil and held.e == x) and 1 or nil end)
            if e ~= nil and Carry.drop(guard, e) then Carry.put(r, e) end
        end
        if Work.axeOn(r) ~= nil then take[#take + 1] = r end
    end
    if #take == 0 then return "noaxe" end
    guard.gangOut = { x = w.x, y = w.y, b = id, ids = {}, at = Group.now(), leg = "out" }
    for i, r in ipairs(take) do
        guard.gangOut.ids[i] = r.id
        r.held.guard, r.held.come, r.held.stay, r.held.gang = guard.id, true, nil, nil
        Goals.news(r.id)
    end
    Goals.news(guard.id)
    did(guard, "sent", #take)
    HN.log(name(guard) .. " takes " .. #take .. " prisoner(s) out to cut wood")
    return nil
end
local function homeFrom(guard, key)
    local o = guard.gangOut
    for _, id in ipairs(o.ids) do
        local r = Store.get(id)
        if r ~= nil and r.held ~= nil then
            Work.endGang(r)
            r.held.come, r.held.guard = nil, nil
            if HN.RT.bodies[id] ~= nil then Work.lay(r) end
        end
    end
    guard.gangOut = nil
end
Goals.add({
    name = "guardgang", kind = "guardgang", word = "the prisoners", keep = 10,
    score = function(rec, st) return rec.gangOut ~= nil and st ~= nil and not st.asleep and 56 or 0 end,
    own = function(body, rec, st, g, now)
        local o = rec.gangOut
        if o == nil then return "has seen to the prisoners" end
        g.rec, g.paceSt, g.paceBody = rec, st, body
        local n, felled, dry = 0, 0, 0
        for _, id in ipairs(o.ids) do
            local r = Store.get(id)
            if r ~= nil and r.held ~= nil and r.held.run == nil and HN.RT.bodies[id] ~= nil then
                n = n + 1
                felled = felled + Work.logsOn(r)
                if r.held.gang ~= nil and r.held.gang.done then dry = dry + 1 end
            end
        end
        local h = HN.hourOfDay()
        if o.leg == "out" then
            if n == 0 then rec.gangOut = nil return "has nobody left to guard" end
            if Held.to(body, rec, st, g, o.x + 0.5, o.y + 0.5, 0, 2, now) == "there" or now - (g.t0 or now) > 90000 then
                o.leg = "work"
                for _, id in ipairs(o.ids) do local r = Store.get(id) if r ~= nil and r.held ~= nil then Work.gang(r, o.x, o.y) end end
            end
            g.t0 = g.t0 or now
            return nil
        end
        if o.leg == "work" then
            for i, id in ipairs(o.ids) do
                local b = HN.RT.bodies[id]
                if b ~= nil and HN.mod(math.floor(now / 4000), #o.ids) == i - 1 then body:faceLocationF(b:getX(), b:getY()) end
            end
            if n == 0 or felled >= math.min(3, Work.LOGS) * n or dry >= n or h >= Work.OUT_H[2] or Group.now() - o.at > 300 then
                o.leg = "back"
                for _, id in ipairs(o.ids) do local r = Store.get(id) if r ~= nil and r.held ~= nil then Work.endGang(r) end end
            end
            return nil
        end
        local base = Base.get(o.b)
        if base == nil then homeFrom(rec) return "has nowhere to take them" end
        local px, py = Held.middle({ held = { base = o.b } }, body:getX(), body:getY())
        local x1, y1, x2, y2 = Base.bounds(base)
        px, py = math.floor((px + (x1 + x2) / 2) / 2), math.floor((py + (y1 + y2) / 2) / 2)
        g.back = g.back or now
        if Held.to(body, rec, st, g, px + 0.5, py + 0.5, 0, 2.5, now) == "there" or now - g.back > 150000 then
            homeFrom(rec)
            did(rec, "home", felled)
            return "has brought the prisoners back"
        end
        return nil
    end,
    ownStop = function(g) if g.paceBody ~= nil and g.pace ~= nil and g.pace ~= 0 and g.paceBody:getCurrentSquare() ~= nil then HN.tryOnce("heldwork.pace", Body.setPace, g.paceBody, 0) end g.pace = nil end,
    setOut = function() return "takes the prisoners out" end,
})

function Work.hour(now)
    if not Work.ON or not Held.any() then return end
    local h = HN.hourOfDay()
    if h < Work.OUT_H[1] or h >= Work.OUT_H[2] then return end
    for _, r in pairs(Store.records()) do
        local x = r.held
        if x ~= nil and x.kept and x.run == nil and HN.RT.bodies[r.id] == nil and not HN.Needs.asleep(r) then
            local side = Held.side(r)
            if Group.isId(side) and not Group.isYours(side) and #Mind.keepers(r) > 0 then
                x.work = (x.work or 0) + 1
                if x.work >= Work.PAPER_H and (Commons.room == nil or Commons.room(side) > 0) then
                    x.work = 0
                    local item = instanceItem("Base.Log")
                    if item ~= nil then
                        Commons.put(side, Carry.read(item), true)
                        x.trust = math.min(100, (x.trust or 0) + Mind.TRUST.work)
                        did(r, "paper")
                    end
                end
            end
        elseif x ~= nil and x.kept and x.run == nil and HN.RT.bodies[r.id] ~= nil and x.gang == nil and x.cutAt ~= math.floor(now / 1440) and h < Work.OUT_H[2] - 1 then
            local k = Mind.keepers(r)[1]
            local b = HN.RT.bodies[r.id]
            if k ~= nil and HN.RT.bodies[k.id] ~= nil and Work.tree(b:getX(), b:getY(), b:getX(), b:getY(), Work.LOOK, nil) ~= nil then
                if Work.axeOn(r) == nil then
                    local e = Work.axeOn(k)
                    if e ~= nil and Carry.drop(k, e) then Carry.put(r, e) end
                end
                x.who, x.cutAt = k.id, math.floor(now / 1440)
                Work.gang(r, b:getX(), b:getY())
            end
        end
    end
end
Group.onHour(function(now) HN.tryOnce("heldwork.hour", Work.hour, now) end)

function Work.shield(rec, p, now)
    local h = rec.held
    if h.shieldAt ~= nil and now - h.shieldAt < Work.SHIELD_AGAIN then return 0 end
    h.shieldAt = now
    local key, n = Grudge.key(p), 0
    Grudge.add(rec, key, 8, nil, { k = "struck", what = "sending them ahead to be killed" })
    for id in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walkState(id)
        if r ~= nil and r ~= rec and st.seesPlayer == true and not st.asleep then
            local k = Traits.personality(r, "kindness") - 50
            if k > 0 then
                Grudge.add(r, key, k * Work.SHIELD, nil, { k = "saw", what = "sending " .. Store.fullName(rec) .. " ahead to be killed" })
                if HN.Folk ~= nil then HN.tryOnce("heldwork.folk", HN.Folk.saw, r, key, "shield") end
                n = n + 1
            end
        end
    end
    did(rec, "shield", n)
    HN.log("You send " .. name(rec) .. " ahead into it: " .. n .. " of those who see it will not forget it")
    return n
end
local function foe(body, rec, st, now)
    local h, best, bd = rec.held, nil, nil
    for id, e in pairs(st.ppl or {}) do
        local o, b = Store.get(id), HN.RT.bodies[id]
        if o ~= nil and b ~= nil and o.gave == nil and o.held == nil and now - e.at < 3000 then
            local s = HN.RT.walkState(id)
            local at = s.foe ~= nil and s.foe.who == h.who or s.feud ~= nil and s.feud.mode ~= "away" and Party.kin(Store.get(s.feud.w) or {}, h.who or "") or o.vis ~= nil and HN.Visit.of(o) ~= nil and HN.Visit.of(o).k == "raid"
            if at then
                local d = HN.dist2(body:getX(), body:getY(), b:getX(), b:getY())
                if d < 144 and (bd == nil or d < bd) then best, bd = o, d end
            end
        end
    end
    return best, best ~= nil and HN.RT.bodies[best.id] or nil, bd
end
function Work.contact(body, rec, st, now, o, dead)
    local h = rec.held
    local hx, hy = Held.holder(h)
    local far = hx == nil or HN.dist2(body:getX(), body:getY(), hx, hy) > 81
    if o ~= nil and Group.side(o.id) == Group.side(rec.id) then
        rec.arms = nil
        Held.free(rec, "back")
        did(rec, "over")
        HN.log(name(rec) .. " goes over to their own people")
        return "over"
    end
    if far and h.want ~= "in" then
        local _, w = Mind.wants(rec, Group.now())
        if Mind.moment(rec, w, Group.now()) + 20 > 0 then Mind.bolt(rec, Group.now(), "sent ahead, and nobody behind them") did(rec, "runs") return "runs" end
    end
    local armed = Fight.weapon(rec.id, body) ~= nil
    local v = (Traits.personality(rec, "nerve") - 50) * 0.5 + (armed and 12 or -10) + (h.want == "in" and 12 or h.want == "freed" and 8 or h.want == "back" and -10 or 0)
    if dead then v = v + 6 end
    if v > 0 then
        if o ~= nil then h.fights = true Feud.fightOn(body, rec, st, o.id, "sent at them", now, { kind = "side" }) end
        did(rec, "fights")
        return "fights"
    end
    did(rec, "stops")
    return "stops"
end
Held.aheadHook = function(body, rec, st, g, now)
    local h = rec.held
    if h.ahead.asked then return false end
    local dead = Goals.zombieNear(st, now, body:getX(), body:getY(), 7)
    local o = foe(body, rec, st, now)
    if not dead and o == nil then return false end
    h.ahead.asked = true
    local p = getSpecificPlayer(0)
    if p ~= nil and h.who == Grudge.key(p) then HN.tryOnce("heldwork.shield", Work.shield, rec, p, Group.now()) end
    local what = Work.contact(body, rec, st, now, o, dead)
    if what == "stops" and rec.held ~= nil then h.ahead = nil h.stay = nil return true end
    return what ~= "fights"
end
local finish = Feud.finish
Feud.finish = function(body, rec, st, why)
    if rec.held ~= nil then rec.held.fights = nil end
    return finish(body, rec, st, why)
end

local function h(c) return c.rec.held end
Thread.facts["held.works"] = function(c) return h(c) ~= nil and h(c).job == true end
Thread.facts["held.trees"] = function(c)
    if h(c) == nil or c.body == nil then return false end
    return Work.tree(c.body:getX(), c.body:getY(), c.body:getX(), c.body:getY(), Work.LOOK, nil) ~= nil
end
local function yourAxe(p)
    local found, from = nil, nil
    local function look(k)
        local items = k:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if found == nil and instanceof(it, "HandWeapon") and not it:isBroken() and (it:getTreeDamage() or 0) >= 10 then found, from = it, k
            elseif found == nil and it:IsInventoryContainer() then look(it:getInventory()) end
        end
    end
    look(p:getInventory())
    return found, from
end
Thread.facts["held.axe"] = function(c) return h(c) ~= nil and (Work.axeOn(c.rec) ~= nil or yourAxe(c.player) ~= nil) end
Thread.facts["held.gang"] = function(c) return h(c) ~= nil and h(c).gang ~= nil end
Thread.facts["held.armed"] = function(c) return h(c) ~= nil and Carry.best(c.rec, function(e) return (e.wd ~= nil or e.g) and 1 or nil end) ~= nil end
local function handOver(p, rec, it, from)
    local e = Carry.read(it)
    if p:getPrimaryHandItem() == it then p:setPrimaryHandItem(nil) end
    if p:getSecondaryHandItem() == it then p:setSecondaryHandItem(nil) end
    from:Remove(it)
    Carry.put(rec, e)
end
Thread.effects["heldwork"] = function(c, word)
    local rec, p, x = c.rec, c.player, c.rec.held
    if x == nil then return end
    if word == "on" then x.job = true Goals.news(rec.id)
    elseif word == "off" then x.job = nil Goals.news(rec.id)
    elseif word == "trees" then
        if Work.axeOn(rec) == nil then
            local it, from = yourAxe(p)
            if it ~= nil then handOver(p, rec, it, from) end
        end
        Work.gang(rec, p:getX(), p:getY())
    elseif word == "stop" then Work.endGang(rec) if not x.rope then x.come = true end
    elseif word == "arm" then
        local held, best, from = p:getPrimaryHandItem(), nil, nil
        local function look(k)
            local items = k:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if best == nil and it ~= held and instanceof(it, "HandWeapon") and not it:isBroken() then best, from = it, k
                elseif best == nil and it:IsInventoryContainer() then look(it:getInventory()) end
            end
        end
        look(p:getInventory())
        if best ~= nil then handOver(p, rec, best, from) end
    elseif word == "disarm" then
        for _, e in ipairs(Held.disarm(rec)) do
            local item = Carry.make(e)
            if item ~= nil then p:getInventory():AddItem(item) end
        end
    end
end
Thread.facts["held.cansend"] = function(c) return c.rec.held == nil and Held.any() and Party.kin(c.rec, c.who) and Watch.base(c.rec) ~= nil and #Held.of(c.who) > 0 end
local function sres(k) return function(c) return c.st.talk ~= nil and c.st.talk.sres == k end end
Thread.facts["held.sent"] = sres("sent")
Thread.facts["held.noaxe"] = sres("noaxe")
Thread.facts["held.noweapon"] = sres("noweapon")
Thread.facts["held.late"] = sres("late")
Thread.facts["held.notrees"] = sres("notrees")
Thread.effects["heldsend"] = function(c)
    local why = Work.send(c.rec, c.who)
    if c.st.talk ~= nil then c.st.talk.sres = why or "sent" end
end

return Work
