local HN = require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Bag = require "HumanNature/HN_Bag"
local Goals = require "HumanNature/HN_Goals"
local Fight = require "HumanNature/HN_Fight"
local Talk = require "HumanNature/HN_Talk"
local Thread = require "HumanNature/HN_Thread"
local Paper = require "HumanNature/HN_Paper"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Defend = require "HumanNature/HN_Defend"
local Feud = require "HumanNature/HN_Feud"
local Stance = require "HumanNature/HN_Stance"
local Base = require "HumanNature/HN_Base"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
require "HumanNature/HN_Come"

local Held = {}
HN.Held = Held

Held.ON = true
Held.ROPES = { "Base.Rope" }
Held.SCORE = 97
Held.DROWSY = 60
Held.INSIDE = 72
Held.GAP = 1.9
Held.FAR = 5
Held.LOST = 40
Held.NOBODY_MS = 15000
Held.LOOSE_MIN = 180
Held.PLACE_R = 14
Held.BOUND, Held.BOUND_F = 10, 10
Held.FREED = 12
Held.ALLOWED = { drink = true, eat = true, sleep = true, rest = true, held = true, heldwork = true }
Held.POCKET = { drink = true, eat = true, held = true }
Held.TIE_REACH2 = 9.5
Held.changed = nil
Held.last = nil

local function name(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or Party.isYou(tostring(id)) and "you" or "somebody" end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local count = nil
local function did(rec, what, who)
    count = nil
    Held.last = { id = rec.id, what = what, who = who }
    if Held.changed ~= nil then HN.tryOnce("held.changed", Held.changed, rec, what, who) end
end

function Held.any()
    if count == nil then
        count = 0
        if Store.ready() then for _, r in pairs(Store.records()) do if r.held ~= nil then count = count + 1 end end end
    end
    return count > 0
end
function Held.touch() count = nil end
function Held.side(rec)
    local h = rec.held
    if h == nil then return nil end
    if h.who ~= nil and (Party.isYou(h.who) or Store.get(h.who) ~= nil) then return Group.side(h.who) end
    if h.by ~= nil and (Group.get(h.by) ~= nil) then return h.by end
    return nil
end
function Held.of(side)
    local out = {}
    if not Held.any() then return out end
    side = Group.side(side)
    for _, r in pairs(Store.records()) do if r.held ~= nil and Held.side(r) == side then out[#out + 1] = r end end
    table.sort(out, function(a, b) if a.held.at ~= b.held.at then return a.held.at < b.held.at end return a.id < b.id end)
    return out
end
function Held.yours(rec, key) return rec.held ~= nil and Held.side(rec) == Group.side(key) end

function Held.inside(rec, x, y)
    local h = rec.held
    if h == nil then return nil end
    if h.base ~= nil then
        if Base.get(h.base) == nil then return nil end
        return Base.at(x, y) == h.base
    end
    if h.place ~= nil then return HN.dist2(x, y, h.place.x, h.place.y) <= Held.PLACE_R * Held.PLACE_R end
    return nil
end

local function isRope(t) for i = 1, #Held.ROPES do if Held.ROPES[i] == t then return true end end return false end
function Held.yourRope(p)
    local found, from = nil, nil
    local function look(c)
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if found == nil and isRope(it:getFullType()) then found, from = it, c
            elseif found == nil and it:IsInventoryContainer() then look(it:getInventory()) end
        end
    end
    look(p:getInventory())
    return found, from
end
function Held.ropeOf(rec)
    local e = Carry.best(rec, function(x) return isRope(x.t) and not x.tie and 1 or nil end)
    if e ~= nil then return e, function() return Carry.drop(rec, e) end end
    local gid = rec.grp
    local g = gid ~= nil and Group.get(gid) or nil
    local h = g ~= nil and Group.home(gid) or nil
    if h == nil or HN.dist2(rec.x, rec.y, h.x, h.y) > 400 then return nil end
    for _, x in ipairs(Commons.of(gid) or {}) do if isRope(x.t) then return x, function() return Commons.take(gid, x) end end end
    return nil
end

function Held.still(rec)
    local st, body = HN.RT.walk[rec.id], HN.RT.bodies[rec.id]
    if st == nil then return end
    if (st.wary ~= nil or st.chal ~= nil) and body ~= nil then HN.tryOnce("held.stance", Stance.drop, body, rec, st, HN.now()) end
    st.wary, st.chal = nil, nil
    st.foe, st.warn, st.away, st.feud, st.loot, st.toYou, st.threat = nil, nil, nil, nil, nil, nil, nil
    if st.goal ~= nil then Goals.drop(st, "they are held") end
    if body ~= nil and rec.goalX ~= nil then Walk.halt(body, rec) end
    if body ~= nil then HN.tryOnce("held.pace", Body.setPace, body, 0) end
    Goals.news(rec.id)
end
function Held.disarm(rec)
    local out = {}
    if HN.Keep ~= nil then HN.Keep.let(rec) end
    while true do
        local e = Carry.best(rec, function(x) return (x.wd ~= nil or x.g) and 1 or nil end)
        if e == nil or not Carry.drop(rec, e) then break end
        out[#out + 1] = e
    end
    local body = HN.RT.bodies[rec.id]
    if #out > 0 and body ~= nil then HN.tryOnce("held.arm", Fight.arm, body, rec) end
    return out
end

function Held.noteArms(old, entries, new)
    local l = not new and old or {}
    for i = 1, #entries do l[#l + 1] = { t = entries[i].t, d = entries[i].d, c = entries[i].c } end
    return #l > 0 and l or nil
end
Held.ARMS_R = 40
Held.PACK_R = 6
function Held.findArm(w, side, who, x, y, not_)
    local best, most = nil, w.c or 1000
    local function look(t, c, take)
        c = c or 1000
        if t == w.t and c <= most and (best == nil or c > best.c) then best = { c = c, take = take } end
    end
    local function near(px, py, r) return HN.dist2(px, py, x, y) <= r * r end
    local ids, gid = { who }, Group.isId(side) and side or nil
    for _, id in ipairs(gid ~= nil and Group.members(gid) or { side }) do if id ~= who then ids[#ids + 1] = id end end
    for _, id in ipairs(ids) do
        local r = id ~= not_ and Store.get(id) or nil
        if r ~= nil and r.held == nil and near(r.x, r.y, Held.ARMS_R) then
            local function has(e)
                look(e.t, e.c, function()
                    if not Carry.drop(r, e) then return nil end
                    local b = HN.RT.bodies[r.id]
                    if b ~= nil then HN.tryOnce("held.arm", Fight.arm, b, r) end
                    return e
                end)
                return nil
            end
            Carry.best(r, has)
            for i = 1, r.keeps ~= nil and #r.inv or 0 do if r.inv[i].own ~= nil then has(r.inv[i]) end end
        end
    end
    local home = gid ~= nil and Group.home(gid) or nil
    if home ~= nil and near(home.x, home.y, Held.ARMS_R) then
        for _, e in ipairs(Commons.of(gid) or {}) do look(e.t, e.c, function() return Commons.take(gid, e) and e or nil end) end
    end
    local p = player()
    local key = p ~= nil and Grudge.key(p) or nil
    if key == nil or not_ == key or Group.side(key) ~= side then return best end
    local function things(c, take)
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it:getFullType() == w.t then
                local e = Carry.read(it)
                look(e.t, e.c, function() take(it, c) return e end)
            end
        end
    end
    if near(p:getX(), p:getY(), Held.PACK_R) then
        local function pack(c)
            things(c, function(it, from) p:removeFromHands(it) from:Remove(it) end)
            local items = c:getItems()
            for i = 0, items:size() - 1 do if items:get(i):IsInventoryContainer() then pack(items:get(i):getInventory()) end end
        end
        pack(p:getInventory())
    end
    for _, id in ipairs(HN.Zone ~= nil and Base.of(key) or {}) do
        for _, q in ipairs(Base.get(id).parts or {}) do
            if q.k == "store" and near(q.x, q.y, Held.ARMS_R) then
                local c, _, obj = HN.Zone.open(q)
                if c ~= nil then
                    things(c, function(it)
                        c:DoRemoveItem(it)
                        c:setDrawDirty(true)
                        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
                    end)
                end
            end
        end
    end
    return best
end
function Held.armsBack(list, side, who, x, y, not_)
    local out = {}
    for _, w in ipairs(list or {}) do
        local f = Held.findArm(w, side, who, x, y, not_)
        local e = f ~= nil and f.take() or nil
        if e ~= nil then out[#out + 1] = e end
    end
    return out
end
Held.RETURNS = { freed = true, back = true, joined = true }
local function rearm(rec, h, how)
    local list = rec.arms
    rec.arms = nil
    if list == nil or not Held.RETURNS[how] then return end
    local body = HN.RT.bodies[rec.id]
    local x, y = body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y
    local l = Held.armsBack(list, h.by ~= nil and Group.side(h.who or h.by) or h.by, h.who, x, y, rec.id)
    if #l == 0 then return end
    for i = 1, #l do Carry.put(rec, l[i]) end
    rec.hosAt = Grudge.now()
    if body ~= nil then HN.tryOnce("held.arm", Fight.arm, body, rec) end
    HN.log(Store.fullName(rec) .. " has back what was taken off them: " .. #l .. " weapon(s)")
    if HN.proof ~= nil then HN.proof("a prisoner has their weapon back", rec, tostring(l[1].d)) end
    local p = player()
    if p ~= nil and body ~= nil and Held.byYou(h, p) and not Talk.say(rec.id, body, Talk.wording("fixdoor.armsback", Talk.manner(rec, HN.RT.walkState(rec.id)))) and HaloTextHelper ~= nil then
        HaloTextHelper.addText(p, getText("IGUI_HN_held_armsback", Store.fullName(rec), tostring(l[1].d)))
    end
end
function Held.byYou(h, p) return h.who == Grudge.key(p) or h.by == Group.side(Grudge.key(p)) end

function Held.canTie(rec, p)
    if rec == nil or p == nil then return "far" end
    local h = rec.held
    if h ~= nil and h.rope then return "tied" end
    local key = Grudge.key(p)
    local st, body = HN.RT.walk[rec.id], HN.RT.bodies[rec.id]
    if body == nil or HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) > Held.TIE_REACH2 then return "far" end
    if Party.kin(rec, key) then return "yours" end
    local mine = h ~= nil and Held.yours(rec, key) and h.run == nil
    local gave = rec.gave ~= nil and Group.side(rec.gave.to) == Group.side(key)
    if not mine and not gave and not (st ~= nil and st.down ~= nil) then return "fights" end
    if Held.yourRope(p) == nil then return "norope" end
    return nil
end

function Held.take(rec, who, rope, now)
    now = now or Group.now()
    local p, guard, went = player(), nil, nil
    if p ~= nil and Store.get(who) ~= nil and Party.kin(Store.get(who), Grudge.key(p)) then who, guard = Grudge.key(p), who end
    if rec.party ~= nil then
        went = { w = rec.party.w, why = rec.party.why }
        Party.leave(rec, "taken", true)
    end
    if rec.come ~= nil then HN.Come.stop(rec) end
    for _, id in ipairs(Party.of(rec.id) or {}) do local r = Store.get(id) if r ~= nil then Party.leave(r, "the one they were with was taken", true) end end
    if rec.vis ~= nil then rec.vis = nil end
    if rec.gave ~= nil and HN.Yield ~= nil then HN.Yield.over(rec, "taken") end
    rec.pp, rec.tv, rec.gave = nil, nil, nil
    local h = rec.held
    local first = h == nil or Held.side(rec) ~= Group.side(who)
    if first then
        h = { at = now, home = rec.home or (h ~= nil and h.home) or nil, party = went or (h ~= nil and h.party) or nil, tries = 0, from = { x = rec.x, y = rec.y } }
        rec.held, rec.home = h, nil
    end
    h.who, h.by, h.run, h.back, h.ahead, h.guard = who, Group.side(who), nil, nil, nil, guard
    if rope ~= nil then
        rope.tie = true
        Carry.put(rec, rope)
        h.rope, h.base, h.stay = true, nil, nil
    end
    Held.still(rec)
    if first then
        Grudge.add(rec, who, Held.BOUND, nil, { k = "struck", what = "taking them prisoner" })
        Grudge.scare(rec, who, Held.BOUND_F)
        HN.log(Store.fullName(rec) .. " is held by " .. name(who) .. (h.rope and ", hands tied" or ""))
    end
    did(rec, first and "taken" or "tied", who)
    return h
end
function Held.tie(rec, p)
    if Held.canTie(rec, p) ~= nil then return false end
    local item, from = Held.yourRope(p)
    local e = Carry.read(item)
    from:Remove(item)
    local arms, body = Held.disarm(rec), HN.RT.bodies[rec.id]
    if rec.held == nil then rec.arms = Held.noteArms(rec.arms, arms, rec.gave == nil) end
    if #arms > 0 and body ~= nil then Bag.leave(body, arms) end
    Held.take(rec, Grudge.key(p), e)
    return true
end
function Held.tieBy(rec, captor, now)
    local e, take = Held.ropeOf(captor)
    if e == nil or not take() then return false end
    local arms = Held.disarm(rec)
    if rec.held == nil then rec.arms = Held.noteArms(rec.arms, arms, rec.gave == nil) end
    for _, x in ipairs(arms) do if Carry.fits(captor, x) then Carry.put(captor, x) else
        local body = HN.RT.bodies[rec.id]
        if body ~= nil then Bag.leave(body, { x }) end
    end end
    Held.take(rec, captor.id, e, now)
    return true
end

function Held.untie(rec, to, how)
    local h = rec.held
    if h == nil or not h.rope then return false end
    h.rope, h.stay, h.ahead = nil, nil, nil
    local e = Carry.best(rec, function(x) return x.tie and 1 or nil end)
    if e ~= nil and Carry.drop(rec, e) then
        e.tie = nil
        local item = nil
        if to ~= nil and to.getInventory ~= nil then
            item = Carry.make(e)
            if item ~= nil then to:getInventory():AddItem(item) end
        elseif to ~= nil and Carry.fits(to, e) then Carry.put(to, e)
        elseif HN.RT.bodies[rec.id] ~= nil then Bag.leave(HN.RT.bodies[rec.id], { e })
        else Carry.put(rec, e) end
    end
    local body = HN.RT.bodies[rec.id]
    local x, y = body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y
    local id, base = Base.at(x, y)
    if id ~= nil and Group.side(base.who) == Held.side(rec) then h.base = id end
    h.looseAt = Group.now()
    Goals.news(rec.id)
    HN.log(Store.fullName(rec) .. " has the rope off" .. (h.base ~= nil and ", and the run of the base" or "") .. (how ~= nil and " (" .. how .. ")" or ""))
    did(rec, "untied", h.who)
    return true
end

function Held.free(rec, how)
    local h = rec.held
    if h == nil then return false end
    if h.rope then
        local p, to = player(), nil
        local b = HN.RT.bodies[rec.id]
        if p ~= nil and h.who == Grudge.key(p) then if b ~= nil and HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) <= 36 then to = p end
        elseif h.who ~= nil then to = Store.get(h.who) end
        Held.untie(rec, to, "free")
    end
    rec.held = nil
    count = nil
    local home = h.home
    if home ~= nil and rec.home == nil and how ~= "joined" then
        local taken = false
        for _, r in pairs(Store.records()) do if r ~= rec and r.home ~= nil and r.home.b == home.b and not (r.hh ~= nil and r.hh == rec.hh) then taken = true end end
        if not taken then rec.home = home end
    end
    if how == "freed" then
        Grudge.deed(rec, h.who, "freed")
        if rec.gr ~= nil and rec.gr[h.who] ~= nil then rec.gr[h.who].shy = nil end
    end
    if h.party ~= nil and how ~= "joined" and rec.party == nil and (Party.isYou(h.party.w) or Store.get(h.party.w) ~= nil) then
        Party.join(rec, h.party.w, h.party.why)
        local f = Party.front(h.party.w)
        local b = HN.RT.bodies[rec.id]
        if f == nil or b == nil or HN.dist2(f:getX(), f:getY(), b:getX(), b:getY()) > 900 then rec.party.lost = Places.now() end
    end
    HN.tryOnce("held.rearm", rearm, rec, h, how)
    Goals.news(rec.id)
    HN.log(Store.fullName(rec) .. " is free: " .. tostring(how))
    did(rec, "free", h.who)
    Held.last.how = how
    return true
end
Grudge.DEEDS.freed = { v = Held.FREED, stay = 0.2, words = "let them go when they were a prisoner" }

Held.ORDERS = { with = true, close = true, behind = true, hold = true, ahead = true, run = true }
function Held.order(rec, kind, x, y, z)
    local h = rec.held
    if h == nil or h.run ~= nil or not Held.ORDERS[kind] then return false end
    if h.gang ~= nil then
        h.gang = nil
        local st = HN.RT.walk[rec.id]
        if st ~= nil and st.meal ~= nil then HN.Meal.stop(st) end
        if not h.rope and kind ~= "hold" then h.come = true end
    end
    local body = HN.RT.bodies[rec.id]
    if kind == "hold" then
        if body == nil then return false end
        h.stay, h.ahead = { x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()) }, nil
        if rec.goalX ~= nil then Walk.halt(body, rec) end
    elseif kind == "ahead" then
        if x == nil then return false end
        h.stay, h.ahead = nil, { x = math.floor(x), y = math.floor(y), z = z or 0, at = HN.now() }
    else
        h.stay, h.ahead = nil, nil
        h.come = not h.rope or nil
    end
    Goals.news(rec.id)
    HN.dlog(Store.fullName(rec) .. " does as told: " .. kind)
    return true
end
function Held.led(rec)
    local h = rec.held
    return h ~= nil and h.run == nil and (h.rope == true or h.come == true or h.gang ~= nil or h.stay ~= nil or h.ahead ~= nil or h.base == nil)
end
function Held.near(p, r)
    local out = {}
    if p == nil or not Held.any() then return out end
    for _, rec in ipairs(Held.of(Grudge.key(p))) do
        local b = HN.RT.bodies[rec.id]
        if b ~= nil and Held.led(rec) and HN.dist2(b:getX(), b:getY(), p:getX(), p:getY()) <= (r or 30) ^ 2 then out[#out + 1] = rec end
    end
    return out
end
if HN.Order ~= nil then
    local give = HN.Order.give
    HN.Order.give = function(who, front, kind, way, dx, dy, only)
        local got, all = give(who, front, kind, way, dx, dy, only)
        if front == nil or not Held.any() or not Held.ORDERS[kind] then return got, all end
        HN.tryOnce("held.told", function()
            local x, y, z = front:getX(), front:getY(), math.floor(front:getZ())
            local l = {}
            for _, rec in ipairs(Held.of(who)) do
                local b = HN.RT.bodies[rec.id]
                if b ~= nil and (only == nil and Held.led(rec) or only == rec.id) and HN.dist2(b:getX(), b:getY(), x, y) <= (HN.Order.REACH[way] or 15) ^ 2 then l[#l + 1] = rec end
            end
            local to = kind == "ahead" and #l > 0 and HN.Order.spots(x, y, z, dx, dy, #l) or nil
            for i = 1, #l do
                all = all + 1
                if Held.order(l[i], kind, to ~= nil and to[i][1] or nil, to ~= nil and to[i][2] or nil, z) then got = got + 1 end
            end
        end)
        return got, all
    end
end

function Held.holder(h)
    if h.who == nil then return nil end
    local front = h.guard ~= nil and Party.front(h.guard) or nil
    if front == nil then front = Party.front(h.who) end
    if front == nil then return nil end
    return front:getX(), front:getY(), math.floor(front:getZ()), front
end

function Held.to(body, rec, st, g, x, y, z, r, now, hurry)
    local bx, by = body:getX(), body:getY()
    local d2 = HN.dist2(bx, by, x, y)
    if d2 <= r * r and math.floor(body:getZ()) == z then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        g.fx = nil
        Party.setPace(body, st, g, 0)
        return "there"
    end
    Party.setPace(body, st, g, hurry and 1 or 0)
    if rec.goalX ~= nil and g.fx ~= nil and HN.dist2(x, y, g.fx, g.fy) <= 4 then return "way" end
    if g.goAt ~= nil and now - g.goAt < 900 then return "way" end
    g.goAt, g.fx, g.fy = now, x, y
    local sq = Body.findFreeSquare(math.floor(x), math.floor(y), z, r > 1.5 and 1 or 0, 1) or Body.findFreeSquare(math.floor(x), math.floor(y), z, 0, 2)
    if sq == nil then return "way" end
    Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ())
    return "way"
end

function Held.maySleep(rec, h)
    return h.rope == true and h.run == nil and not h.back and h.ahead == nil and h.gang == nil and Needs.level(rec, "fatigue") >= 2
end
function Held.score(rec, st)
    local h = rec.held
    if h == nil or st == nil or st.asleep then return 0 end
    if Held.maySleep(rec, h) then return Held.DROWSY end
    if h.rope or h.run ~= nil or h.back or h.stay ~= nil or h.ahead ~= nil or h.come or h.gang ~= nil then return Held.SCORE end
    local body = HN.RT.bodies[rec.id]
    local inside = nil
    if body ~= nil then inside = Held.inside(rec, body:getX(), body:getY()) end
    if inside == nil then return Held.SCORE end
    return inside and 0 or Held.INSIDE
end
Held.runHook = nil
Held.gangHook = nil
Held.aheadHook = nil

function Held.near2(rec)
    local side = rec.held.by
    for _, id in ipairs(Group.isId(side) and Group.members(side) or { side }) do
        local r, b = Store.get(id), HN.RT.bodies[id]
        if r ~= nil and r ~= rec and r.held == nil and r.gave == nil then
            local ok = b == nil and HN.RT.bodies[rec.id] == nil or b ~= nil and HN.RT.walkState(id).down == nil
            if ok and HN.dist2(r.x, r.y, rec.x, rec.y) <= 60 * 60 then return r end
        end
    end
    return nil
end
function Held.own(body, rec, st, g, now)
    local h = rec.held
    if h == nil then return "is nobody's prisoner" end
    g.rec, g.paceSt, g.paceBody = rec, st, body
    if h.run ~= nil then return Held.runHook ~= nil and Held.runHook(body, rec, st, g, now) or nil end
    if h.gang ~= nil and Held.gangHook ~= nil and Held.gangHook(body, rec, st, g, now) then return nil end
    local z = math.floor(body:getZ())
    if h.ahead ~= nil then
        if Held.aheadHook ~= nil and Held.aheadHook(body, rec, st, g, now) then return nil end
        if h.ahead == nil then return nil end
        if Held.to(body, rec, st, g, h.ahead.x + 0.5, h.ahead.y + 0.5, h.ahead.z, 1.6, now) == "there" or now - h.ahead.at > 90000 then
            h.stay, h.ahead = { x = math.floor(body:getX()), y = math.floor(body:getY()), z = z }, nil
        end
        return nil
    end
    if h.stay ~= nil then Held.to(body, rec, st, g, h.stay.x + 0.5, h.stay.y + 0.5, h.stay.z, 1.4, now) return nil end
    if not h.rope and not h.come and not h.back then
        local ins = Held.inside(rec, body:getX(), body:getY())
        if ins == true then return "is back where they may be" end
        if ins == false then
            local bx, by, bz = Held.middle(rec, body:getX(), body:getY())
            if bx ~= nil then Held.to(body, rec, st, g, bx + 0.5, by + 0.5, bz, 1.5, now) end
            return nil
        end
    end
    if h.rope and HN.CarTrips ~= nil and HN.tryOnce("held.car", HN.CarTrips.led, body, rec, st, g, now) == true then return nil end
    local x, y, hz = Held.holder(h)
    if x == nil then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        if h.who == nil or not Party.isYou(h.who) then
            g.noneAt = g.noneAt or now
            if now - g.noneAt > Held.NOBODY_MS then
                g.noneAt = nil
                local next2 = Held.near2(rec)
                if next2 ~= nil then h.who = next2.id else Held.free(rec, "nobody") return "has nobody holding them any more" end
            end
        end
        return nil
    end
    g.noneAt = nil
    local d2 = HN.dist2(body:getX(), body:getY(), x, y)
    if d2 > Held.LOST * Held.LOST then
        h.aloneAt = h.aloneAt or Group.now()
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        return nil
    end
    h.aloneAt = nil
    Held.to(body, rec, st, g, x, y, hz, Held.GAP, now, d2 > Held.FAR * Held.FAR)
    if h.come or h.back then
        if h.back and Held.inside(rec, body:getX(), body:getY()) == true then h.back, h.guard = nil, nil return "is back on the land" end
    end
    return nil
end
function Held.middle(rec, x, y)
    local h = rec.held
    if h.place ~= nil then return h.place.x, h.place.y, h.place.z or 0 end
    local base = Base.get(h.base)
    if base == nil then return nil end
    local best, bx, by = nil, nil, nil
    for i = 1, #base.areas do
        local a = base.areas[i]
        local px, py = math.max(a[1] + 1, math.min(a[3] - 1, math.floor(x))), math.max(a[2] + 1, math.min(a[4] - 1, math.floor(y)))
        local d = HN.dist2(x, y, px, py)
        if best == nil or d < best then best, bx, by = d, px, py end
    end
    return bx, by, 0
end

Goals.add({
    name = "held", kind = "held", word = "where they are told to be", keep = 0,
    score = Held.score, own = Held.own,
    ownStop = function(g)
        local st, body = g.paceSt, g.paceBody
        if g.pace ~= nil and g.pace ~= 0 and body ~= nil and body:getCurrentSquare() ~= nil and not Goals.urgent(st) then HN.tryOnce("held.pace", Body.setPace, body, 0) end
        g.pace = nil
    end,
    setOut = function(rec) return rec.held ~= nil and rec.held.run ~= nil and "makes a run for it" or "goes where they are told" end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    local h = rec.held
    if h ~= nil then
        if h.rope or h.run ~= nil or (h.base == nil and h.place == nil) or h.come then
            if goal.name == "sleep" then return Held.maySleep(rec, h) end
            if not Held.POCKET[goal.name] then return false end
            if goal.name == "held" then return true end
            if h.run ~= nil then return false end
            local body = HN.RT.bodies[rec.id]
            return goal.pocket ~= nil and goal.pocket(rec, st, Places.now(), body ~= nil and body:getX() or rec.x, body ~= nil and body:getY() or rec.y) ~= nil
        end
        return Held.ALLOWED[goal.name] == true
    end
    return may == nil or may(rec, st, goal)
end
local lived = Goals.livedHook
Goals.livedHook = function(rec, st, b)
    local h = rec.held
    if h ~= nil then
        if h.base ~= nil then
            local base = Base.get(h.base)
            return base == nil or base.b[b] == nil
        end
        return h.place == nil or h.place.b ~= b
    end
    return lived ~= nil and lived(rec, st, b)
end

local function skips(mod, fn, at)
    if mod == nil or mod[fn] == nil then return end
    local old = mod[fn]
    mod[fn] = function(a, b, ...)
        local rec = a
        if at == 2 then rec = b end
        if rec ~= nil and rec.held ~= nil then return nil end
        return old(a, b, ...)
    end
end
for _, x in ipairs({ { Defend, "update" }, { Defend, "witness" }, { Feud, "think" }, { Stance, "update" }, { HN.WalkUp, "think" }, { Party, "look" }, { House, "look" }, { HN.Tend, "look" }, { Carry, "look" } }) do skips(x[1], x[2], 2) end
for _, x in ipairs({ { HN.FarFolk, "hour" }, { House, "check" }, { Party, "onPaper" } }) do skips(x[1], x[2], 1) end
local wants = Carry.wants
Carry.wants = function(rec, st, item) if rec.held ~= nil then return false end return wants(rec, st, item) end
local struck = Defend.struck
Defend.struck = function(body, rec, st, p, now)
    if rec.held == nil or rec.held.run ~= nil then return struck(body, rec, st, p, now) end
    st.warn, st.foe, st.away = nil, nil, nil
    return "bears it", "their hands are tied"
end
for _, fn in ipairs({ "fightOn", "away" }) do
    local old = Feud[fn]
    Feud[fn] = function(body, rec, st, w, why, now, more)
        if rec.held ~= nil and not rec.held.fights then st.feud = nil return end
        return old(body, rec, st, w, why, now, more)
    end
end
local says = Group.says
Group.says = function(gid, now)
    local s = says(gid, now)
    if s.top ~= nil and Held.any() then
        local r = Store.get(s.top)
        if r ~= nil and r.held ~= nil then
            s.top = nil
            for _, id in ipairs(Group.members(gid)) do
                local o = Store.get(id)
                if o ~= nil and o.held == nil and (s.top == nil or (s.v[id] or 0) > (s.v[s.top] or 0)) then s.top = id end
            end
        end
    end
    return s
end

Held.hourHook = nil
local hour = Paper.hour
Paper.hour = function(rec, now, h)
    if rec == nil or rec.held == nil then return hour(rec, now, h) end
    if Paper.bodies[rec.id] ~= nil then return nil end
    return HN.tryOnce("held.paper", Held.paper, rec, now, h)
end
function Held.paper(rec, now, h0)
    local h = rec.held
    Needs.ensure(rec, now)
    rec.pp, rec.goalX, rec.goalY, rec.goalZ = nil, nil, nil, nil
    if Held.side(rec) == nil then
        Held.free(rec, "nobody")
        return Store.fullName(rec) .. " has nobody holding them any more"
    end
    local w = h.who ~= nil and Store.get(h.who) or nil
    if w ~= nil then
        if not (h.place ~= nil and h.kept) then
            Store.setPos(rec, w.x, w.y, w.z)
            local home = w.grp ~= nil and Group.home(w.grp) or w.home
            if home ~= nil and h.place == nil and HN.dist2(w.x, w.y, home.x, home.y) <= 100 then
                h.place, h.kept = { x = home.x, y = home.y, z = home.z or 0, b = home.b }, true
                Held.untie(rec, w, "at their house")
                h.base = nil
            end
        end
    elseif h.who ~= nil and not Party.isYou(h.who) then
        local r = Held.near2(rec)
        if r == nil then
            Held.free(rec, "nobody")
            return Store.fullName(rec) .. " has nobody holding them any more"
        end
        h.who = r.id
    end
    h.guard = nil
    if Needs.level(rec, "thirst", now) >= 1 then Paper.drink(rec, now) if Needs.level(rec, "thirst", now) >= 2 then Needs.set(rec, "thirst", 0, now) end end
    if Needs.level(rec, "hunger", now) >= 1 then
        Paper.eat(rec, now)
        if Needs.level(rec, "hunger", now) >= 2 then HN.tryOnce("held.feed", Held.feed, rec, now) end
    end
    if rec.hp ~= nil then HN.tryOnce("held.treat", Paper.treat, rec, HN.RT.walkState(rec.id)) end
    if Needs.asleep(rec) then
        if Needs.value(rec, "fatigue", now) <= Paper.RESTED then Needs.wake(rec, now) end
    elseif Needs.level(rec, "fatigue", now) >= 1 and (Paper.isNight(h0) or Needs.level(rec, "fatigue", now) >= 2) then Needs.sleep(rec, Needs.BED.averageBed, now) end
    if Held.hourHook ~= nil then return HN.tryOnce("held.hourHook", Held.hourHook, rec, now) end
    return nil
end
function Held.feed(rec, now)
    local side = Held.side(rec)
    if side == nil then return false end
    if Party.isYou(rec.held.who) or Group.isId(side) and Group.isYours(side) then
        local P = HN.Parley
        local key = Party.isYou(rec.held.who) and rec.held.who or Group.keys(side)[1]
        if P == nil or key == nil or HN.Visit.yourStore(key) == nil then return false end
        for _, s in ipairs(P.signs(key)) do if s.k == "owed" and s.held == rec.id then s.owe = s.owe + 1 Needs.set(rec, "hunger", 0, now) return true end end
        P.sign(key, { k = "owed", from = "none", owe = 1, who = {}, held = rec.id, at = now })
        Needs.set(rec, "hunger", 0, now)
        return true
    end
    if Group.isId(side) then
        for _, e in ipairs(Commons.of(side) or {}) do
            if Commons.kind(e) == "food" and Commons.amount(e, "food", now) > 0 and Commons.take(side, e) then
                Needs.set(rec, "hunger", 0, now)
                return true
            end
        end
        return false
    end
    local w = Store.get(side)
    local e = w ~= nil and Pack.food(w) or nil
    if e ~= nil and Carry.drop(w, e) then Needs.set(rec, "hunger", 0, now) return true end
    return false
end

local remove = Store.remove
Store.remove = function(id) remove(id) count = nil end

Held.TALK = { held = true, aid = true, before = true, feelings = true }
Thread.mayHook = function(c, id)
    local fam = string.match(id, "^(.-)%.") or ""
    if c.rec.held == nil and c.rec.gave == nil then return true end
    if id == "held.others" then return true end
    return Held.TALK[fam] == true
end
local came = Talk.cameHook
Talk.cameHook = function(rec, st)
    if rec.held ~= nil and rec.held.run == nil or rec.gave ~= nil then return true end
    return came ~= nil and came(rec, st) or false
end
if HN.Flow ~= nil then
    local margin = HN.Flow.margin
    HN.Flow.margin = function(body, rec, st, who, skip)
        if rec.held ~= nil or rec.gave ~= nil then return 60, nil end
        return margin(body, rec, st, who, skip)
    end
end

local function mine(c) return c.rec.held ~= nil and Held.yours(c.rec, c.who) and c.rec.held.run == nil end
Thread.facts["held.yours"] = mine
Thread.facts["held.others"] = function(c) return c.rec.held ~= nil and not Held.yours(c.rec, c.who) and c.rec.held.run == nil end
Thread.facts["held.tied"] = function(c) return c.rec.held ~= nil and c.rec.held.rope == true end
Thread.facts["held.waits"] = function(c) return c.rec.held ~= nil and c.rec.held.stay ~= nil end
Thread.facts["held.comes"] = function(c) return c.rec.held ~= nil and (c.rec.held.come == true or c.rec.held.rope == true and c.rec.held.stay == nil) end
Thread.facts["held.onland"] = function(c) return c.rec.held ~= nil and c.rec.held.base ~= nil end
Thread.facts["held.athome"] = function(c)
    if c.body == nil then return false end
    local id, base = Base.at(c.body:getX(), c.body:getY())
    return id ~= nil and Group.side(base.who) == Group.side(c.who)
end
Thread.facts["you.have.rope"] = function(c) return Held.yourRope(c.player) ~= nil end
Thread.facts["held.warned"] = function(c) return c.rec.held ~= nil and c.rec.held.warned == true end
Held.handsHook = nil
Thread.effects["held"] = function(c, word)
    local rec, p = c.rec, c.player
    if word == "tie" then
        if Held.handsHook ~= nil then return Held.handsHook(p, rec.id, function() Held.tie(rec, p) end) end
        Held.tie(rec, p)
    elseif word == "untie" then
        if Held.handsHook ~= nil then return Held.handsHook(p, rec.id, function() Held.untie(rec, p, "by you") end) end
        Held.untie(rec, p, "by you")
    elseif word == "rescue" then
        if Held.handsHook ~= nil then return Held.handsHook(p, rec.id, function() Held.rescue(rec, p) end) end
        Held.rescue(rec, p)
    elseif word == "free" then Held.free(rec, "freed")
    elseif word == "come" then Held.order(rec, "with")
    elseif word == "wait" then
        rec.held.come = nil
        Held.order(rec, "hold")
        if not rec.held.rope and rec.held.base ~= nil then rec.held.stay = nil end
    elseif word == "ahead" then
        local x, y, z = p:getX(), p:getY(), math.floor(p:getZ())
        local to = HN.Order.spots(x, y, z, p:getForwardDirectionX(), p:getForwardDirectionY(), 1)
        Held.order(rec, "ahead", to[1][1], to[1][2], z)
    end
end

function Held.rescue(rec, p)
    local h = rec.held
    if h == nil then return false end
    local key, by = Grudge.key(p), h.by
    if h.rope then Held.untie(rec, p, "by you") end
    Held.free(rec, "rescued")
    Grudge.deed(rec, key, "freed", nil, { words = "got them away from people who held them" })
    for _, id in ipairs(Group.isId(by) and Group.members(by) or { by }) do
        local r = Store.get(id)
        local st = r ~= nil and HN.RT.bodies[id] ~= nil and HN.RT.walkState(id) or nil
        if st ~= nil and st.seesPlayer == true and not st.asleep then Grudge.add(r, key, 12, nil, { k = "saw", what = "setting a prisoner of theirs free" }) end
    end
    return true
end
function Held.describe(rec, me)
    local h = rec.held
    if h == nil then return nil end
    return "Held by " .. (h.who == me and "you" or name(h.who)) .. (h.rope and ", hands tied" or h.base ~= nil and ", has the run of the base" or "") .. (h.run ~= nil and "; getting away" or "")
end

function Held.reset() count = nil end
Events.OnInitGlobalModData.Add(Held.reset)

return Held
