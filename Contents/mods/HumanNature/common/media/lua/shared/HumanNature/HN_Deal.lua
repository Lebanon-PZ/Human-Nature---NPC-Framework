-- HN_Deal.lua (v0.3.40, bases-plan.md B10): you deal with other groups, out of your base.
--
-- (Joe, 2026-12-25: "This ui is the hub of your entire base, trading, etc".) What groups do with each other
-- far away is HN_Envoy, HN_Barter and HN_War. This file is your end of it: which groups you know of, what can
-- be sent to them, who of your people would go, and how they set out from a base you are standing in:
--
--   load    for a trade, a gift or an offer of peace they go to the trade stall (HN_Base store "trade") and
--           take what they can carry of what you put there. Real things, off their hands into theirs
--   gather  they wait for each other at the stall
--   out     they walk off towards that house. Once they are out of the part of the world that is there round
--           you, it is an errand of HN_Envoy like any other, from where they are now
--
--   back    when it is over they walk home, on paper as long as they are far from you, and through the world
--           as soon as they are near (Deal.paper, the same goal)
--
-- Follow them, and they are there: an errand whose people get a body goes on in person (Paper.arrive).
-- What they bring for the base is the base's: it goes into the
-- drop box, or the store it belongs in (HN_Zone). What came of it is news of the base (Base.tell) and kept
-- with that group (Deal.log).
--
-- What you know: a group whose face one of you knows. Where they live: one of yours has seen one of them at
-- home, or you have (Deal.look). Without that nobody can be sent.
--
-- Saved: rec.trek = { n, k, to, want, gid, base, x, y, who = { ids }, stage = "load" | "gather" | "out" | "back",
-- at, kind = what they take along, fx, fy, t = where they are on paper, on their way back }; on things: e.cg = "trek" until they are away, then the errand's id; e.bs = true: brought for the base; e.ow = true: their own, while they are away.
-- Store.houses("youSaw")[key] = { [house id] = true }.
-- All numbers are Joe's to change.
--
-- Call rate: Deal.step once a second: over the people with a body, a compare each; the look for homes every
-- ten seconds, over those near you. The goal once a second for those who are setting out. The lists for the
-- screen: twice a second while that tab is open.
--
-- Game calls: none of its own (HN_Zone's cupboards, HN_Goals' walking).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Goals = require "HumanNature/HN_Goals"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Meal = require "HumanNature/HN_Meal"
local Meet = require "HumanNature/HN_Meet"
local Grudge = require "HumanNature/HN_Grudge"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Work = require "HumanNature/HN_Work"
local Zone = require "HumanNature/HN_Zone"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local Barter = require "HumanNature/HN_Barter"
local War = require "HumanNature/HN_War"

local Deal = {}
HN.Deal = Deal

Deal.KINDS = { "trade", "gift", "ask", "truce", "warn", "demand", "raid" }
Deal.GOODS = { trade = true, gift = true, truce = true }   -- these take things along (a truce may do without)
Deal.WANTS = { trade = true, ask = true, demand = true, raid = true } -- ... and these are after something
Deal.WANT = { "food", "water", "care", "arms", "rounds" }
Deal.MANY = { trade = 2, gift = 2, ask = 2, truce = 2, warn = 2, demand = 4, raid = 4 } -- so many go, at most ...
Deal.LEAST = { demand = 2, raid = 2 }                      -- ... and at least
Deal.SCORE = 29               -- over all work, under being hungry
Deal.THINGS = 8               -- things they take along, all together
Deal.GATHER_MS = 60000
Deal.HOME = 5                 -- so near their door they are back
Deal.LEG = 22                 -- so far ahead they look for the next spot on their way out
Deal.OUT_MS = 240000          -- no way out of here in this time: they come back
Deal.SEE_R, Deal.HOME_R = 25, 14
Deal.LOG = 6
Base.MOST.trade = 2

local function name(rec) return Store.fullName(rec) end

---------------------------------------------------------------------------
-- Whom you know
---------------------------------------------------------------------------

function Deal.gid(key) return Group.of(key) end
-- Where that side lives, if one of you knows: { b, x, y, z }, or nil.
function Deal.home(key, side)
    local gid = Deal.gid(key)
    local h = gid ~= nil and Group.knowsHome(gid, side) or nil
    if h ~= nil then return h end
    h = Envoy.place(side)
    local saw = Store.houses("youSaw")[key]
    return h ~= nil and saw ~= nil and saw[h.b] and h or nil
end
-- The sides you and yours know of: { { id, home, d2 }, ... }, those whose house you know first.
function Deal.known(key, x, y)
    local gid, set, out = Deal.gid(key), {}, {}
    if gid ~= nil then set = Envoy.known(gid) end
    for id, g in pairs(Group.all()) do -- (whom you have met yourself)
        if id ~= gid and not set[id] then
            for _, m in ipairs(Group.members(id)) do if Meet.met(Store.get(m), key) ~= nil then set[id] = true break end end
        end
    end
    for side in pairs(set) do
        if Group.isId(side) and Group.get(side) ~= nil and side ~= gid and not Group.isYours(side) then
            local h = Deal.home(key, side)
            out[#out + 1] = { id = side, home = h, d2 = h ~= nil and HN.dist2(x, y, h.x, h.y) or nil }
        end
    end
    table.sort(out, function(a, b)
        if (a.d2 ~= nil) ~= (b.d2 ~= nil) then return a.d2 ~= nil end
        if a.d2 ~= nil and a.d2 ~= b.d2 then return a.d2 < b.d2 end
        return a.id < b.id
    end)
    return out
end
-- What they make of you, in a word (never a number): Group.standing's words.
function Deal.word(key, side) -- (as they last showed it: HN_Parley. Nobody can know what they think now)
    local e = HN.Parley ~= nil and HN.Parley.knowOf(key, side, false) or nil
    return e ~= nil and e.w or "nothing"
end
-- What is known of what they have and lack: { wants = kind or nil, has = { [kind] = true/false } }.
function Deal.wares(key, side)
    local gid = Deal.gid(key)
    local g = gid ~= nil and Group.get(gid) or nil
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m == nil then return {} end
    local now = Group.now()
    return { wants = m.wants ~= nil and now - (m.wantsAt or 0) < Envoy.KNOWN_MIN and m.wants or nil, has = m.has ~= nil and now - (m.hasAt or 0) < Envoy.KNOWN_MIN and m.has or nil, log = m.log, shut = Barter.shut(side, gid) }
end

-- Houses where you have seen somebody of a group at home.
function Deal.look(player)
    local key, x, y = Grudge.key(player), player:getX(), player:getY()
    for id, b in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.grp ~= nil and HN.dist2(x, y, b:getX(), b:getY()) <= Deal.SEE_R * Deal.SEE_R and HN.dist2(b:getX(), b:getY(), r.home.x, r.home.y) <= Deal.HOME_R * Deal.HOME_R and Meet.met(r, key) ~= nil then
            local t = Store.houses("youSaw")
            t[key] = t[key] or {}
            t[key][r.home.b] = true
        end
    end
end

---------------------------------------------------------------------------
-- Who would go, and may they
---------------------------------------------------------------------------

-- What lies in the trade stall: { { item, c, obj, p }, ... }, and whether there is one that is there now.
function Deal.stall(base)
    local out, there = {}, false
    for _, p in ipairs(Base.parts(base, "store", "trade")) do
        local c, _, obj = Zone.open(p)
        if c ~= nil then
            there = true
            local items = c:getItems()
            for i = 0, items:size() - 1 do out[#out + 1] = { item = items:get(i), c = c, obj = obj, p = p } end
        end
    end
    return out, there
end
-- Your people of this base: { { r = record, no = why not, or nil }, ... }, the readiest first.
-- "away", "party", "asleep", "hurt", "out" (on their way already), "wont".
function Deal.goers(base, side, k)
    local out, now = {}, Group.now()
    for id, r in pairs(Store.records()) do
        if r.home ~= nil and base.b[r.home.b] ~= nil and not r.dead and Base.theirs(r, base) then
            local v = (k == "demand" or k == "raid") and War.wouldGo(r, side, now, 0) + (k == "demand" and 5 or 0) - War.GO or Envoy.willing(r, side, now)
            local no = nil
            if r.trek ~= nil or r.pp ~= nil and r.pp.trip ~= nil then no = "out"
            elseif r.party ~= nil then no = "party"
            elseif HN.RT.bodies[id] == nil then no = "away"
            elseif HN.Needs.asleep(r) then no = "asleep"
            elseif Health.overall(r) < Envoy.HP then no = "hurt"
            elseif v <= 0 then no = "wont" end
            out[#out + 1] = { r = r, no = no, v = v }
        end
    end
    table.sort(out, function(a, b)
        if (a.no == nil) ~= (b.no == nil) then return a.no == nil end
        if a.v ~= b.v then return a.v > b.v end
        return a.r.id < b.r.id
    end)
    return out
end
-- Somebody of yours on the way there, or setting out: true.
function Deal.busy(base, key)
    local gid = Deal.gid(key)
    if gid ~= nil and Envoy.busy(gid) ~= nil then return true end
    for _, r in pairs(Store.records()) do if r.trek ~= nil and Base.get(r.trek.base) == base then return true end end
    return false
end
-- Why this can't be done now, or nil. ids: who would go (nil: whoever is ready).
function Deal.no(id, key, side, k, ids)
    local base = Base.get(id)
    if base == nil then return "gone" end
    if Deal.gid(key) == nil then return "nogroup" end
    if not Group.youLead(Deal.gid(key)) then return "led" end -- (you live with them, you do not lead them: HN_Lead)
    local h = Deal.home(key, side)
    if h == nil then return "nohome" end
    if Deal.busy(base, key) then return "out" end
    if HN.dist2(base.x, base.y, h.x, h.y) > Envoy.REACH * Envoy.REACH then return "toofar" end
    if getCell():getGridSquare(h.x, h.y, 0) ~= nil then return "nearby" end
    if k == "truce" and Envoy.truce(Deal.gid(key), side) ~= nil then return "peace" end
    if k == "trade" or k == "gift" then
        local l, there = Deal.stall(base)
        if not there then return "nostall" end
        if #l == 0 then return "stallempty" end
    end
    local n = 0
    if ids ~= nil then n = #ids else for _, q in ipairs(Deal.goers(base, side, k)) do if q.no == nil then n = n + 1 end end end
    if n == 0 then return "nobody" end
    if n < (Deal.LEAST[k] or 1) then return "few" end
    return nil
end

-- What lies in your base counts as what your group has (HN_Commons knows only what is in their pockets and
-- in the one cupboard): so a swap is weighed by what you really are short of.
local have = Commons.have
function Commons.have(gid, now)
    local h = have(gid, now)
    if not Group.isYours(gid) then return h end
    for id, base in pairs(Base.all()) do
        local s = Work.supply[id]
        if s ~= nil and s.done and Group.of(base.who) == gid then
            h.food = math.max(h.food, s.food or 0)
            local n = { care = 0, arms = 0, rounds = 0 }
            for t, l in pairs(s.list) do
                local k = Zone.sortOf(t)
                k = k == "meds" and "care" or k == "arms" and "arms" or k == "ammo" and "rounds" or nil
                for i = 1, k ~= nil and #l or 0 do n[k] = n[k] + l[i].n end
            end
            for k, v in pairs(n) do h[k] = math.max(h[k], v) end -- (the greater of the two: some of it they knew of already)
        end
    end
    return h
end

-- What of the stall they take along: things of one kind, for a swap is one kind for another. What those
-- people lack, if it is there; else what there is most of. The kind, and { [kind] = how many }.
function Deal.goods(base, side)
    local l, n = Deal.stall(base), {}
    local ammo = Commons.ammoOf(Group.get(side), Group.members(side))
    for i = 1, #l do
        local k = Commons.kind(Carry.read(l[i].item), ammo)
        l[i].k, n[k] = k, (n[k] or 0) + 1
    end
    local best = nil
    for _, k in ipairs(Commons.KINDS) do
        if n[k] ~= nil and (best == nil or best == "stuff" or k ~= "stuff" and n[k] > n[best]) then best = k end
    end
    local g = Group.get(side)
    local worst, short = Commons.worst(side, Group.now())
    if g ~= nil and worst ~= nil and n[worst] ~= nil and short > 0.3 and worst ~= "stuff" then best = worst end
    return best, n, l
end

-- Off they go. ids: who (nil: the readiest). want: one of Deal.WANT. True; or nil and why.
function Deal.send(id, key, side, k, ids, want)
    local why = Deal.no(id, key, side, k, ids)
    if why ~= nil then return nil, why end
    local base, h = Base.get(id), Deal.home(key, side)
    if ids == nil then
        ids = {}
        for _, q in ipairs(Deal.goers(base, side, k)) do if q.no == nil and #ids < Deal.MANY[k] then ids[#ids + 1] = q.r.id end end
    end
    local t = Store.houses("grpN")
    t.trek = math.floor((t.trek or 0) + 1)
    local take = Deal.GOODS[k] and #(Deal.stall(base)) > 0
    local kind = take and Deal.goods(base, side) or nil
    for i = 1, #ids do
        local r = Store.get(ids[i])
        local who = {}
        for j = 1, #ids do who[j] = ids[j] end
        r.trek = { n = t.trek, k = k, to = side, want = Deal.WANTS[k] and (want or "food") or nil, gid = Deal.gid(key), base = id, x = h.x, y = h.y, who = who, kind = kind, at = Places.now(), stage = take and "load" or "gather" }
        Goals.news(r.id)
    end
    Base.tell(id, "sent_" .. k, Store.get(ids[1]), Group.name(side))
    HN.log("sent to " .. Group.name(side) .. " (" .. k .. "): " .. #ids)
    return true
end
-- Called back, as long as they are not away yet. Those who are: nobody can reach them.
function Deal.callBack(id)
    local n = 0
    for rid, r in pairs(Store.records()) do
        if r.trek ~= nil and r.trek.base == id and r.trek.stage ~= "back" and HN.RT.bodies[rid] ~= nil then
            Deal.unload(r)
            r.trek, n = nil, n + 1
            Goals.news(rid)
        end
    end
    return n
end
-- What they took along is the base's again: into their arms, for where it belongs.
function Deal.unload(rec)
    while true do
        local e = Carry.best(rec, function(x) return (x.cg == "trek" or x.bs) and 1 or nil end)
        if e == nil or not Carry.drop(rec, e) then return end
        e.cg, e.bs = nil, nil
        rec.haul = rec.haul or {}
        local s = Zone.sortOf(e.t)
        rec.haul[#rec.haul + 1] = { e = e, s = s ~= "rest" and s or "drop" }
    end
end

---------------------------------------------------------------------------
-- Setting out
---------------------------------------------------------------------------

local function group(rec) -- those who go together and are still about: { records }
    local out = {}
    for _, id in ipairs(rec.trek.who) do
        local r = Store.get(id)
        if r ~= nil and not r.dead and r.trek ~= nil and r.trek.n == rec.trek.n then out[#out + 1] = r end
    end
    return out
end
-- A spot to walk to on the way out: ahead, as far as there is ground.
local function ahead(x, y, tx, ty)
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 1 then return nil end
    dx, dy = dx / d, dy / d
    for _, far in ipairs({ Deal.LEG, Deal.LEG * 0.6, 7 }) do
        for _, side in ipairs({ 0, 5, -5, 11, -11 }) do
            local px, py = math.floor(x + dx * far - dy * side), math.floor(y + dy * far + dx * side)
            local sq = getCell():getGridSquare(px, py, 0)
            if sq ~= nil and Body.isStandable(sq) and sq:getRoom() == nil then return px, py end
        end
    end
    return nil
end
Deal.ahead = ahead

Goals.add({
    name = "trek", kind = "trek", word = "the way there", keep = 8,
    score = function(rec, st)
        if rec.trek == nil or rec.party ~= nil or st == nil or st.asleep then return 0 end
        return Deal.SCORE
    end,
    own = function(body, rec, st, g, now)
        local t = rec.trek
        g.st, g.who = st, rec.id
        if t == nil then return "stays, then" end
        local base = Base.get(t.base)
        if t.stage == "back" then
            local h = rec.home
            if h == nil then rec.trek = nil return "has no home to go back to" end
            local x, y = body:getX(), body:getY()
            if HN.dist2(x, y, h.x, h.y) <= Deal.HOME * Deal.HOME or base ~= nil and Base.kindAt(t.base, x, y) == "main" then
                rec.trek = nil
                if rec.goalX ~= nil then HN.Walk.halt(body, rec) end
                return "is back"
            end
            local how = Work.to(body, rec, st, g, h.x, h.y, h.z or 0, Deal.HOME, now)
            if how == "no" then -- (from here there is no way: a bit further, and again)
                local ax, ay = ahead(x, y, h.x, h.y)
                g.fails = (g.fails or 0) + 1
                if ax ~= nil and g.fails <= 6 then Goals.go(body, rec, st, g, ax, ay, 0) else rec.trek = nil return "can't find the way home" end
            end
            return nil
        end
        if base == nil or Group.get(t.to) == nil then Deal.unload(rec) rec.trek = nil return "has nobody to go to any more" end
        if t.stage == "load" then
            local _, _, l = Deal.goods(base, t.to)
            for i = #l, 1, -1 do if t.kind ~= nil and l[i].k ~= t.kind then table.remove(l, i) end end
            local mine = 0
            Carry.best(rec, function(x) if x.cg == "trek" then mine = mine + 1 end return nil end)
            local share = math.max(1, math.floor(Deal.THINGS / #t.who))
            if #l == 0 or mine >= share or g.nogo then t.stage = "gather" return nil end
            local p = l[1].p
            local how = Zone.at(body, rec, st, g, p, now)
            if how == nil then return nil end
            if how == false then g.nogo = true return nil end
            for i = 1, #l do
                if mine >= share then break end
                local e = Carry.read(l[i].item)
                if l[i].p == p and Carry.fits(rec, e) then
                    l[i].c:DoRemoveItem(l[i].item)
                    l[i].c:setDrawDirty(true)
                    e.cg = "trek"
                    Carry.put(rec, e)
                    Zone.real[e] = l[i].item
                    mine = mine + 1
                end
            end
            HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(l[1].obj) end)
            Carry.mood(rec, st)
            HN.log(name(rec) .. " takes " .. mine .. " thing(s) out of the trade stall")
            t.stage = "gather"
            return nil
        end
        local all = group(rec)
        if t.stage == "gather" then
            g.waitAt = g.waitAt or now
            local ready = true
            for i = 1, #all do if all[i].trek.stage == "load" then ready = false end end
            if not ready and now - g.waitAt < Deal.GATHER_MS then return nil end
            if t.k == "trade" or t.k == "gift" then
                local n = 0
                for i = 1, #all do Carry.best(all[i], function(x) if x.cg == "trek" then n = n + 1 end return nil end) end
                if n == 0 then
                    for i = 1, #all do all[i].trek = nil Goals.news(all[i].id) end
                    Base.tell(t.base, "empty", rec)
                    return "finds nothing in the stall to take along"
                end
            end
            t.stage, g.outAt = "out", now
            HN.log(name(rec) .. " sets out for " .. Group.name(t.to) .. " (" .. t.k .. ")")
            return nil
        end
        g.outAt = g.outAt or now
        if now - g.outAt > Deal.OUT_MS then
            Base.tell(t.base, "noway", rec)
            t.stage = "back" -- (with what they carry)
            return nil
        end
        if g.lx ~= nil then
            local how = Work.to(body, rec, st, g, g.lx, g.ly, 0, 3, now)
            if how == "way" then return nil end
            g.bad = how == "no" and (g.bad or 0) + 1 or 0
            g.lx = nil
        end
        local x, y = ahead(body:getX(), body:getY(), t.x + (HN.mod(g.bad or 0, 2) == 0 and 1 or -1) * (g.bad or 0) * 40, t.y + (g.bad or 0) * 25)
        if x == nil then return nil end -- (the edge of what is there: they are gone in a moment)
        g.lx, g.ly = x, y
        return nil
    end,
    ownStop = function(g) if g.st ~= nil then Meal.stop(g.st) end end,
    setOut = function(rec) return "gets ready to go" end,
})

-- Is this where people have bodies?
local function ground(x, y) return HN.RT.edgeDist(x, y) >= HN.RT.EDGE_BUILD and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil end
Deal.ground = function(x, y) return ground(x, y) end
-- The first spot from (x, y) towards (tx, ty) that is out of the world round you.
local function beyond(x, y, tx, ty)
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    for s = 0, math.floor(d), 6 do
        local px, py = math.floor(x + dx / d * s), math.floor(y + dy / d * s)
        if getCell():getGridSquare(px, py, 0) == nil then return px, py end
    end
    return tx, ty
end
-- They are out of sight: from now on it is an errand like any other group's.
local function away(rec)
    local t = rec.trek
    if ground(rec.x, rec.y) then return end -- (no body, but only for a moment: the game was just loaded)
    local all, now = group(rec), Group.now()
    for i = #all, 1, -1 do
        local r = all[i]
        if HN.RT.bodies[r.id] ~= nil then
            t.gone = t.gone or now
            if r.trek.stage == "out" and now - t.gone < 45 then return end -- (not all of them yet: they are given a while)
            r.trek.stage = "back" -- (who did not get away in all that time stays)
            table.remove(all, i)
        end
    end
    local d, kind = {}, nil
    for i = 1, #all do Carry.best(all[i], function(x) if x.cg == "trek" then local k = Commons.kind(x, Commons.ammoOf(Group.get(t.to), Group.members(t.to))) d[k] = (d[k] or 0) + 1 end return nil end) end
    for k, n in pairs(d) do if kind == nil or n > d[kind] or n == d[kind] and k < kind then kind = k end end
    local data = { kind = kind, want = t.want, you = t.base }
    if t.k == "ask" or t.k == "demand" or t.k == "raid" then data.kind = t.want end
    if t.k == "demand" or t.k == "raid" then data.why = "need" end
    local trip, why = Envoy.start(t.gid, t.k, t.to, all, data, now, { x = math.floor(rec.x), y = math.floor(rec.y) })
    local bx, by = beyond(rec.x, rec.y, t.x, t.y)
    for i = 1, #all do
        all[i].trek = nil
        if trip ~= nil then Store.setPos(all[i], bx, by, 0) end
        all[i].goalX, all[i].goalY, all[i].goalZ, all[i].viaX, all[i].viaY, all[i].viaZ = nil, nil, nil, nil, nil, nil -- (their walk off your land is over: or they would go on with it when they are back)
        Carry.best(all[i], function(x) if x.cg == nil then x.ow = true end return nil end) -- (their own: what is new when they come back is the base's)
        if trip ~= nil then Carry.best(all[i], function(x) if x.cg == "trek" then x.cg = trip.id trip.d.cargo = (trip.d.cargo or 0) + 1 end return nil end)
        else
            Carry.best(all[i], function(x) if x.cg == "trek" then x.cg, x.bs = nil, true end return nil end)
            all[i].trek = { n = t.n, k = t.k, to = t.to, gid = t.gid, base = t.base, x = t.x, y = t.y, who = t.who, at = t.at, stage = "back" }
        end
    end
    if trip ~= nil then trip.d.trek = { n = t.n, k = t.k, to = t.to, want = t.want, kind = t.kind, gid = t.gid, base = t.base, x = t.x, y = t.y, who = t.who, at = t.at } end
    if trip == nil then HN.log("the errand comes to nothing: " .. tostring(why)) Base.tell(t.base, "noway", rec) end
end

-- It is over, one way or the other (HN_Envoy, before the marks come off the things).
function Deal.done(t, res)
    if t.d == nil or t.d.you == nil then return end
    res = tostring(res or "off")
    if t.d.met then return end -- (you came by: they go on in person)
    local first = nil
    for _, id in ipairs(t.who) do
        local r = Store.get(id)
        if r ~= nil then
            first = first or r
            -- (what they still have of it, and what they got for it, is the base's; only one errand's things, their own stay theirs)
            r.trek = { n = 0, k = t.k, to = t.to, gid = t.from, base = t.d.you, x = t.x, y = t.y, who = { id }, at = Places.now(), stage = "back" }
            Carry.best(r, function(x) if x.ow then x.ow = nil elseif not x.worn then x.bs = true end return nil end)
        end
    end
    if res == "lost" and first ~= nil then res = "beaten" end -- (HN_War's word for a raid that was: they live)
    if Deal.TAKES[t.k] and Deal.CAME[res] and Group.get(t.to) ~= nil and Envoy.truce(t.from, t.to) ~= nil then -- (under a truce: that ends it, and nobody forgets)
        local r = { k = "truce", v = -Envoy.BREAKS, by = first ~= nil and first.id or nil, what = "came for what is theirs" }
        Group.note(t.to, t.from, r, Group.now()) -- (Envoy.weigh sees to the rest)
    end
    local m = Group.slot(t.from, t.to)
    if m ~= nil then
        m.log = m.log or {}
        m.log[#m.log + 1] = { k = t.k, res = res, at = Group.now() }
        while #m.log > Deal.LOG do table.remove(m.log, 1) end
    end
    local home = Base.get(t.d.you)
    if home ~= nil and first ~= nil and HN.Parley ~= nil and Group.get(t.to) ~= nil then -- (they are back and tell you: what passed, and how they were taken)
        HN.Parley.mark(home.who, t.to, t.k, t.k == "ask" and res == "gift" and "gave" or res, "out", Group.now())
        HN.Parley.look(home.who, t.to, Group.now())
    end
    if home ~= nil then Base.tell(t.d.you, first ~= nil and "res_" .. (Deal.RES[res] or "nothing") or "lost", first, Group.isId(t.to) and Group.get(t.to) ~= nil and Group.name(t.to) or nil) end
end
-- What HN_Envoy, HN_Barter and HN_War say came of it -> the words there are for it.
Deal.TAKES = { demand = true, raid = true }
Deal.CAME = { gave = true, won = true, empty = true, refused = true, beaten = true }
Deal.RES = { beaten = "beaten", dear = "dear", swap = "swap", leaned = "swap", none = "none", worth = "worth", shut = "shut", full = "none", nobody = "nobody", held = "held", gone = "gone", off = "off", lost = "lost",
    given = "given", nothing = "nothing", gift = "gift", lent = "lent", no = "refused", truce = "truce", warned = "warned", promised = "promised", gave = "gave", won = "won", empty = "won", refused = "refused" }
Envoy.finished = function(t, res) HN.tryOnce("deal.done", Deal.done, t, res) end


-- Somebody on such an errand gets a body: you are where they are. They, and who is with them, go on in
-- person from here; home again, if it is done.
local arrive = HN.Paper.arrive
function HN.Paper.arrive(rec, now)
    local t = rec.pp ~= nil and rec.pp.trip ~= nil and Envoy.trips()[rec.pp.trip] or nil
    if t ~= nil and t.d ~= nil and t.d.you ~= nil and t.d.trek ~= nil then
        if t.stage == "back" then Envoy.finish(t, t.res) else
            local k = t.d.trek
            for _, id in ipairs(t.who) do
                local r = Store.get(id)
                if r ~= nil and r.pp ~= nil and r.pp.trip == t.id then
                    r.trek = { n = k.n, k = k.k, to = k.to, want = k.want, kind = k.kind, gid = k.gid, base = k.base, x = k.x, y = k.y, who = k.who, at = k.at, stage = "out" }
                    r.pp = nil
                    Carry.best(r, function(x) if x.cg == t.id then x.cg = "trek" end return nil end)
                    if r ~= rec then Store.setPos(r, rec.x, rec.y, 0) end
                end
            end
            Envoy.trips()[t.id] = nil
        end
    end
    return arrive(rec, now)
end

-- On the way back, far from you: so many steps for the minutes that went by.
function Deal.paper(rec, now)
    local t, h = rec.trek, rec.home
    if h == nil then rec.trek = nil return end
    t.fx, t.fy = t.fx or rec.x, t.fy or rec.y
    local dt = now - (t.t or now)
    t.t = now
    if ground(rec.x, rec.y) then return end -- (they get a body here in a moment, and walk the rest)
    local dx, dy = h.x - t.fx, h.y - t.fy
    local d = math.sqrt(dx * dx + dy * dy)
    local near = getCell():getGridSquare(h.x, h.y, 0) ~= nil
    if d <= Deal.HOME and not near then
        rec.trek = nil
        Store.setPos(rec, h.x, h.y, h.z or 0)
        return
    end
    if dt <= 0 or d < 1 then return end
    -- (however long it was since the last look: with you at home, no further than to where you could see them)
    local step = math.min(d, dt / math.max(0.0001, HN.Paper.walkMinutes(1)))
    for s = 4, near and math.floor(step) or 0, 4 do
        if getCell():getGridSquare(math.floor(t.fx + dx / d * s), math.floor(t.fy + dy / d * s), 0) ~= nil then step = s break end
    end
    t.fx, t.fy = t.fx + dx / d * step, t.fy + dy / d * step
    local x, y = math.floor(t.fx), math.floor(t.fy)
    if getCell():getGridSquare(x, y, 0) ~= nil then -- (here they are seen: on a spot where somebody can stand)
        if not ground(x, y) then -- (the rim of what is loaded: a bit further in)
            x, y = math.floor(t.fx + dx / d * 16), math.floor(t.fy + dy / d * 16)
        end
        local sq = Body.findFreeSquare(x, y, 0, 0, 5)
        if sq == nil then return end
        x, y = sq:getX(), sq:getY()
        t.fx, t.fy = x, y
    end
    Store.setPos(rec, x, y, 0)
end

---------------------------------------------------------------------------
-- Once a second
---------------------------------------------------------------------------

function Deal.step(now)
    local p = getSpecificPlayer(0)
    if p == nil then return end
    if Deal.lookAt == nil or now - Deal.lookAt >= 10000 then
        Deal.lookAt = now
        HN.tryOnce("deal.look", Deal.look, p)
        -- (those who set out and are not here any more; once in ten seconds is soon enough for people who walk)
        for _, r in pairs(Store.records()) do
            if r.trek ~= nil and r.trek.stage == "out" and HN.RT.bodies[r.id] == nil then HN.tryOnce("deal.away", away, r) end
        end
    end
    for id, r in pairs(Store.records()) do
        if r.trek ~= nil and r.trek.stage == "back" then
            if HN.RT.bodies[id] ~= nil then r.trek.fx, r.trek.fy, r.trek.t = nil, nil, nil
            elseif r.pp == nil then HN.tryOnce("deal.paper", Deal.paper, r, Group.now()) end
        end
    end
    for id in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.trek ~= nil and r.party ~= nil then Deal.unload(r) r.trek = nil end -- (you took them along)
        -- back, with what they brought: it goes where such things are kept
        if r ~= nil and r.trek == nil and r.home ~= nil and r.party == nil and r.haul == nil then
            local bid = Watch.base(r)
            if bid ~= nil and Base.kindAt(bid, HN.RT.bodies[id]:getX(), HN.RT.bodies[id]:getY()) ~= nil and Carry.best(r, function(x) return x.bs and 1 or nil end) ~= nil then
                Deal.unload(r)
                Goals.news(id)
            end
        end
    end
end
function Deal.reset() Deal.lookAt = nil end

return Deal
