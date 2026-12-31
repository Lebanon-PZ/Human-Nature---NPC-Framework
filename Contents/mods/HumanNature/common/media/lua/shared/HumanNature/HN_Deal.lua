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
Deal.GOODS = { trade = true, gift = true, truce = true }
Deal.WANTS = { trade = true, ask = true, demand = true, raid = true }
Deal.WANT = { "food", "water", "care", "arms", "rounds" }
Deal.MANY = { trade = 2, gift = 2, ask = 2, truce = 2, warn = 2, demand = 4, raid = 4 }
Deal.LEAST = { demand = 2, raid = 2 }
Deal.SCORE = 29
Deal.THINGS = 8
Deal.GATHER_MS = 60000
Deal.HOME = 5
Deal.LEG = 22
Deal.OUT_MS = 240000
Deal.SEE_R, Deal.HOME_R = 25, 14
Deal.LOG = 6
Base.MOST.trade = 2

local function name(rec) return Store.fullName(rec) end

function Deal.gid(key) return Group.of(key) end
function Deal.home(key, side)
    local gid = Deal.gid(key)
    local h = gid ~= nil and Group.knowsHome(gid, side) or nil
    if h ~= nil then return h end
    h = Envoy.place(side)
    local saw = Store.houses("youSaw")[key]
    return h ~= nil and saw ~= nil and saw[h.b] and h or nil
end
function Deal.known(key, x, y)
    local gid, set, out = Deal.gid(key), {}, {}
    if gid ~= nil then set = Envoy.known(gid) end
    for id, g in pairs(Group.all()) do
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
function Deal.word(key, side)
    local e = HN.Parley ~= nil and HN.Parley.knowOf(key, side, false) or nil
    return e ~= nil and e.w or "nothing"
end
function Deal.wares(key, side)
    local gid = Deal.gid(key)
    local g = gid ~= nil and Group.get(gid) or nil
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m == nil then return {} end
    local now = Group.now()
    return { wants = m.wants ~= nil and now - (m.wantsAt or 0) < Envoy.KNOWN_MIN and m.wants or nil, has = m.has ~= nil and now - (m.hasAt or 0) < Envoy.KNOWN_MIN and m.has or nil, log = m.log, shut = Barter.shut(side, gid) }
end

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
function Deal.busy(base, key)
    local gid = Deal.gid(key)
    if gid ~= nil and Envoy.busy(gid) ~= nil then return true end
    for _, r in pairs(Store.records()) do if r.trek ~= nil and Base.get(r.trek.base) == base then return true end end
    return false
end
function Deal.no(id, key, side, k, ids)
    local base = Base.get(id)
    if base == nil then return "gone" end
    if Deal.gid(key) == nil then return "nogroup" end
    if not Group.youLead(Deal.gid(key)) then return "led" end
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
            for k, v in pairs(n) do h[k] = math.max(h[k], v) end
        end
    end
    return h
end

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

local function group(rec)
    local out = {}
    for _, id in ipairs(rec.trek.who) do
        local r = Store.get(id)
        if r ~= nil and not r.dead and r.trek ~= nil and r.trek.n == rec.trek.n then out[#out + 1] = r end
    end
    return out
end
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
            if how == "no" then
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
            t.stage = "back"
            return nil
        end
        if g.lx ~= nil then
            local how = Work.to(body, rec, st, g, g.lx, g.ly, 0, 3, now)
            if how == "way" then return nil end
            g.bad = how == "no" and (g.bad or 0) + 1 or 0
            g.lx = nil
        end
        local x, y = ahead(body:getX(), body:getY(), t.x + (HN.mod(g.bad or 0, 2) == 0 and 1 or -1) * (g.bad or 0) * 40, t.y + (g.bad or 0) * 25)
        if x == nil then return nil end
        g.lx, g.ly = x, y
        return nil
    end,
    ownStop = function(g) if g.st ~= nil then Meal.stop(g.st) end end,
    setOut = function(rec) return "gets ready to go" end,
})

local function ground(x, y) return HN.RT.edgeDist(x, y) >= HN.RT.EDGE_BUILD and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil end
Deal.ground = function(x, y) return ground(x, y) end
local function beyond(x, y, tx, ty)
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    for s = 0, math.floor(d), 6 do
        local px, py = math.floor(x + dx / d * s), math.floor(y + dy / d * s)
        if getCell():getGridSquare(px, py, 0) == nil then return px, py end
    end
    return tx, ty
end
local function away(rec)
    local t = rec.trek
    if ground(rec.x, rec.y) then return end
    local all, now = group(rec), Group.now()
    for i = #all, 1, -1 do
        local r = all[i]
        if HN.RT.bodies[r.id] ~= nil then
            t.gone = t.gone or now
            if r.trek.stage == "out" and now - t.gone < 45 then return end
            r.trek.stage = "back"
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
        all[i].goalX, all[i].goalY, all[i].goalZ, all[i].viaX, all[i].viaY, all[i].viaZ = nil, nil, nil, nil, nil, nil
        Carry.best(all[i], function(x) if x.cg == nil then x.ow = true end return nil end)
        if trip ~= nil then Carry.best(all[i], function(x) if x.cg == "trek" then x.cg = trip.id trip.d.cargo = (trip.d.cargo or 0) + 1 end return nil end)
        else
            Carry.best(all[i], function(x) if x.cg == "trek" then x.cg, x.bs = nil, true end return nil end)
            all[i].trek = { n = t.n, k = t.k, to = t.to, gid = t.gid, base = t.base, x = t.x, y = t.y, who = t.who, at = t.at, stage = "back" }
        end
    end
    if trip ~= nil then trip.d.trek = { n = t.n, k = t.k, to = t.to, want = t.want, kind = t.kind, gid = t.gid, base = t.base, x = t.x, y = t.y, who = t.who, at = t.at } end
    if trip == nil then HN.log("the errand comes to nothing: " .. tostring(why)) Base.tell(t.base, "noway", rec) end
end

function Deal.done(t, res)
    if t.d == nil or t.d.you == nil then return end
    res = tostring(res or "off")
    if t.d.met then return end
    local first = nil
    for _, id in ipairs(t.who) do
        local r = Store.get(id)
        if r ~= nil then
            first = first or r
            r.trek = { n = 0, k = t.k, to = t.to, gid = t.from, base = t.d.you, x = t.x, y = t.y, who = { id }, at = Places.now(), stage = "back" }
            Carry.best(r, function(x) if x.ow then x.ow = nil elseif not x.worn then x.bs = true end return nil end)
        end
    end
    if res == "lost" and first ~= nil then res = "beaten" end
    if Deal.TAKES[t.k] and Deal.CAME[res] and Group.get(t.to) ~= nil and Envoy.truce(t.from, t.to) ~= nil then
        local r = { k = "truce", v = -Envoy.BREAKS, by = first ~= nil and first.id or nil, what = "came for what is theirs" }
        Group.note(t.to, t.from, r, Group.now())
    end
    local m = Group.slot(t.from, t.to)
    if m ~= nil then
        m.log = m.log or {}
        m.log[#m.log + 1] = { k = t.k, res = res, at = Group.now() }
        while #m.log > Deal.LOG do table.remove(m.log, 1) end
    end
    local home = Base.get(t.d.you)
    if home ~= nil and first ~= nil and HN.Parley ~= nil and Group.get(t.to) ~= nil then
        HN.Parley.mark(home.who, t.to, t.k, t.k == "ask" and res == "gift" and "gave" or res, "out", Group.now())
        HN.Parley.look(home.who, t.to, Group.now())
    end
    if home ~= nil then Base.tell(t.d.you, first ~= nil and "res_" .. (Deal.RES[res] or "nothing") or "lost", first, Group.isId(t.to) and Group.get(t.to) ~= nil and Group.name(t.to) or nil) end
end
Deal.TAKES = { demand = true, raid = true }
Deal.CAME = { gave = true, won = true, empty = true, refused = true, beaten = true }
Deal.RES = { beaten = "beaten", dear = "dear", swap = "swap", leaned = "swap", none = "none", worth = "worth", shut = "shut", full = "none", nobody = "nobody", held = "held", gone = "gone", off = "off", lost = "lost",
    given = "given", nothing = "nothing", gift = "gift", lent = "lent", no = "refused", truce = "truce", warned = "warned", promised = "promised", gave = "gave", won = "won", empty = "won", refused = "refused" }
Envoy.finished = function(t, res) HN.tryOnce("deal.done", Deal.done, t, res) end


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

function Deal.paper(rec, now)
    local t, h = rec.trek, rec.home
    if h == nil then rec.trek = nil return end
    t.fx, t.fy = t.fx or rec.x, t.fy or rec.y
    local dt = now - (t.t or now)
    t.t = now
    if ground(rec.x, rec.y) then return end
    local dx, dy = h.x - t.fx, h.y - t.fy
    local d = math.sqrt(dx * dx + dy * dy)
    local near = getCell():getGridSquare(h.x, h.y, 0) ~= nil
    if d <= Deal.HOME and not near then
        rec.trek = nil
        Store.setPos(rec, h.x, h.y, h.z or 0)
        return
    end
    if dt <= 0 or d < 1 then return end
    local step = math.min(d, dt / math.max(0.0001, HN.Paper.walkMinutes(1)))
    for s = 4, near and math.floor(step) or 0, 4 do
        if getCell():getGridSquare(math.floor(t.fx + dx / d * s), math.floor(t.fy + dy / d * s), 0) ~= nil then step = s break end
    end
    t.fx, t.fy = t.fx + dx / d * step, t.fy + dy / d * step
    local x, y = math.floor(t.fx), math.floor(t.fy)
    if getCell():getGridSquare(x, y, 0) ~= nil then
        if not ground(x, y) then
            x, y = math.floor(t.fx + dx / d * 16), math.floor(t.fy + dy / d * 16)
        end
        local sq = Body.findFreeSquare(x, y, 0, 0, 5)
        if sq == nil then return end
        x, y = sq:getX(), sq:getY()
        t.fx, t.fy = x, y
    end
    Store.setPos(rec, x, y, 0)
end

function Deal.step(now)
    local p = getSpecificPlayer(0)
    if p == nil then return end
    if Deal.lookAt == nil or now - Deal.lookAt >= 10000 then
        Deal.lookAt = now
        HN.tryOnce("deal.look", Deal.look, p)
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
        if r ~= nil and r.trek ~= nil and r.party ~= nil then Deal.unload(r) r.trek = nil end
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
