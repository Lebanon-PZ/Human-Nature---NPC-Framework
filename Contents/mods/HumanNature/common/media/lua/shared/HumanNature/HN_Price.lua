local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Skills = require "HumanNature/HN_Skills"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Stock = require "HumanNature/HN_Stock"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"
local Treat = require "HumanNature/HN_Treat"
local Trade = require "HumanNature/HN_Trade"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local Barter = require "HumanNature/HN_Barter"
local Value = require "HumanNature/HN_Value"

local Price = {}
HN.Price = Price

Price.ON = true
Price.PULL = { 0.22, 3.5 }
Price.UNIT = { food = 1 / Pack.FOOD_DAY, water = 0.5, care = 0.6 }
Price.LASTS = 3
Price.BARTER = 0.6
Price.RAW = 0.8
Price.ASKED = { 1, 6 }
Price.WOUND = 2.5
Price.ROLES = {
    arms = { 1, 0.35, 0.06 }, gun = { 1, 0.5, 0.15 }, mag = { 1, 0.6, 0.1 }, bag = { 1, 0.3, 0.06 }, clothes = { 1, 0.5, 0.1 }, tool = { 0, 0.35, 0.08 }, med = { 1, 0.75, 0.2 },
    book = { 0, 0.1, 0.05 }, paper = { 0, 0.5, 0.1 }, stuff = { 0, 0.9, 0.15 }, food = { 0, 0.9, 0.2 },
}
Price.BULK = { 0.05, 2, 0.15 }
Price.ONE = { arms = true, gun = true, bag = true }
Price.CRAFT = {
    heal = { "Doctor" }, shoot = { "Aiming", "Reloading" }, hunt = { "Trapping", "Tracking", "Butchering", "Fishing" }, grow = { "Farming", "Husbandry" },
    build = { "Woodwork", "Masonry", "Carving", "MetalWelding" }, mech = { "Mechanics" }, wire = { "Electricity" }, sew = { "Tailoring" },
    fight = { "Axe", "Blunt", "SmallBlunt", "LongBlade", "SmallBlade", "Spear" },
}
Price.LEARNT = 5
Price.MORE = 2
Price.BED, Price.KILLS = 1, 0.08
Price.FAVOUR = { 0.4, 0.025 }
Price.FAVOUR_MIN = 4 * 1440
Price.FORCED = 0.98
Price.LEAST = 0.01
Price.TELL = 0.25
Price.last = nil

local crafts = {}
function Price.reset() crafts = {} if Price.forget ~= nil then Price.forget() end end

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

local function people(side)
    if side.rec ~= nil and side.gid == nil then return { side.rec } end
    local out = {}
    for _, id in ipairs(Group.members(side.gid)) do
        local r = Store.get(id)
        if r ~= nil and not r.dead then out[#out + 1] = r end
    end
    if #out == 0 and side.rec ~= nil then out[1] = side.rec end
    return out
end
function Price.side(who)
    if type(who) == "string" then return { gid = who, key = who } end
    local gid = who.grp ~= nil and Group.get(who.grp) ~= nil and Commons.ON and who.grp or nil
    return { rec = who, gid = gid, key = gid or who.id }
end

function Price.crafts(side)
    local list = people(side)
    local h = math.floor(Needs.now() / 60)
    local c = crafts[side.key]
    if c ~= nil and c.h == h and c.n == #list then return c.c end
    local out = {}
    for craft, ids in pairs(Price.CRAFT) do
        local s = 0
        for i = 1, #list do
            for j = 1, #ids do s = s + (Skills.level(list[i], ids[j]) or 0) end
            if craft == "grow" then s = s + math.min(6, #(list[i].beds or {})) * Price.BED end
            if craft == "fight" then s = s + math.min(60, list[i].kills or 0) * Price.KILLS end
        end
        local half = Price.LEARNT * (craft == "fight" and 2 or 1)
        out[craft] = s / (s + half)
    end
    crafts[side.key] = { h = h, n = #list, c = out }
    return out
end

Price.BOOKS = { FirstAid = "Doctor", Carpentry = "Woodwork", Foraging = "PlantScavenging" }
local function learns(list, i)
    local id = Skills.find(Price.BOOKS[i.skill] or i.skill)
    if id == nil then return false end
    for k = 1, #list do
        local lv = (Skills.level(list[k], id) or 0) + 1
        if lv >= (i.from or 1) and lv <= (i.to or 10) then return true end
    end
    return false
end
function Price.bend(i, t, c, list, part)
    if Price.bendHook ~= nil then
        local v, word = Price.bendHook(i, t, c)
        if v ~= nil then return v, word end
    end
    if i.role == "med" then return 0.5 + 1.2 * c.heal, c.heal >= 0.35 and "heal" or "noneofus" end
    if i.role == "round" or i.role == "gun" or i.role == "mag" then return 0.8 + 0.8 * c.shoot + 0.4 * c.hunt, c.hunt > c.shoot and "hunt" or "shoot" end
    if i.role == "food" then
        if i.meat then return 1 - 0.4 * c.hunt, "wehunt" end
        return 1 - 0.4 * c.grow, "wegrow"
    end
    if i.role == "book" then if learns(list, i) then return 1.2, "learn" end return 0.15, "noneofus" end
    if i.role == "arms" and part ~= "tool" then return 0.9 + 0.35 * c.fight, "fight" end
    if i.dc == "Gardening" or i.dc == "GardeningWeapon" then return 0.5 + 1.5 * c.grow, c.grow >= 0.35 and "grow" or "noneofus" end
    if i.dc == "VehicleMaintenance" then return 0.45 + 1.3 * c.mech, c.mech >= 0.4 and "mech" or "noneofus" end
    if i.dc == "Electronics" and Value.DARK[t] == nil then
        return 0.6 + 0.9 * c.wire, c.wire >= 0.45 and "wire" or "noneofus" end
    if i.dc == "Material" or i.dc == "MaterialWeapon" then return 0.65 + 0.9 * math.max(c.build, c.sew * 0.5), c.build >= 0.3 and "build" or "noneofus" end
    if i.dc == "Tool" or i.dc == "ToolWeapon" then
        local b = math.max(c.build, c.mech * 0.9)
        return 0.75 + 0.9 * b, b > c.build and "mech" or "build"
    end
    return 1, nil
end
Price.bendHook = nil

local loose = {}
local function pieces(book, e, out)
    local i, t = Value.of(e.t), e.t
    if i.role == "box" and Trade.base[t] == nil then
        local one = loose[i.box]
        if one == nil then
            one = Carry.read(instanceItem(i.box))
            loose[i.box] = one
        end
        local from = #out + 1
        pieces(book, one, out)
        for k = from, #out do
            local p = out[k]
            if p.kind ~= nil then p.a, p.f = p.a * i.boxN, (p.f or 0) * i.boxN else p.n = (p.n or 1) * i.boxN end
        end
        return
    end
    local today, w = Value.today(t, i, book.world)
    local bend, word = Price.bend(i, t, book.craft, book.list)
    local state, left = Value.state(e, i)
    if book.hurt and Treat.isTool(e) then bend, word = math.max(1, bend) * Price.WOUND, "wound" end
    if word == "noneofus" and book.side.gid ~= nil and Price.askedFor(book, t) ~= nil then word = nil end
    local why = { gone = w.gone, season = w.shift or w.season, power = w.power, mains = w.mains, worn = state }
    if word ~= nil then why[word] = bend end
    local function put(p) p.why = p.why or why out[#out + 1] = p end
    if (i.role == "food" or e.ok ~= nil or e.cn ~= nil or e.rw ~= nil) and Trade.base[t] == nil then
        local can = e.cn ~= nil and Pack.inCan(e.cn) or nil
        local fill = can and can.fill or (e.ok ~= nil and (Pack.fill(e, book.now, 1) or 0) or nil)
        if fill == nil and e.rw ~= nil then
            local d = Pack.daysLeft(e, book.now)
            fill = (d == nil or d > 0) and math.max(0, -(e.h or 0)) * Price.RAW or 0
        end
        if fill ~= nil then
            local k = Value.keeps(e, book.now)
            local bad = math.max(0.3, 1 - 0.5 * Pack.bad(e))
            local fresh = e.cn == nil and Pack.daysLeft(e, book.now) ~= nil
            local more = (book.world.by[i.lt] or 1) / (book.world.by.Food or 1)
            why.stale = k
            if word ~= nil and not fresh then why[word] = nil end
            put({ kind = "food", a = fill * k * bad * more * (fresh and bend or 1), f = Pack.fill(e, book.now, 1) or 0 })
        else put({ role = "food", key = t, v = i.v * today }) end
        return
    end
    if (e.fl or 0) > 0 then
        if e.fp ~= nil then put({ kind = "water", a = e.fl * e.fp * 2 })
        elseif e.ma == nil then put({ role = "stuff", key = "l:" .. tostring(e.ft), v = e.fl * (e.ft == "Petrol" and Value.PETROL * (1 + 0.6 * book.world.power) * Price.petrol(book) or Value.LIQUID), why = { power = e.ft == "Petrol" and 1 + 0.6 * book.world.power or nil } }) end
    end
    if e.bp ~= nil and e.bp > 1 and string.find(e.t, "Dirty", 1, true) == nil and Trade.base[t] == nil then
        put({ kind = "care", a = clamp(e.bp / 4, 0.3, 1) * (e.al and 1.3 or 1), why = { gone = w.gone } })
        return
    end
    if i.role == "round" then
        local n = i.boxN or 1
        put({ round = i.box or t, n = n, v = i.v / n * today * bend })
        return
    end
    local tool = i.tool or 0
    put({ role = i.role, key = Price.ONE[i.role] and i.role or i.role .. ":" .. t, v = (i.v - tool) * today * bend * state * left, t = t, base = i.v, bulk = i.v < Price.BULK[1] or nil })
    if tool > 0 then
        local x, w2 = Price.bend(i, t, book.craft, book.list, "tool")
        put({ role = "tool", key = "tool:" .. t, v = tool * today * x * state, t = t, base = i.v, why = { gone = w.gone, worn = state, [w2 or "gone"] = w2 ~= nil and x or w.gone } })
    end
    if (i.role == "gun" or i.role == "mag") then
        if e.at ~= nil then put({ gunFor = e.at }) end
        local n = (e.am or 0) + (e.ch and 1 or 0)
        local at = e.at or i.at
        if n > 0 and at ~= nil then
            local r = Value.of(at)
            local rb = Price.bend(r, at, book.craft, book.list)
            put({ round = at, n = n, v = r.v * Value.today(at, r, book.world) * rb })
        end
    end
    if e.n ~= nil then for k = 1, #e.n do pieces(book, e.n[k], out) end end
end

function Price.pull(short) return Price.PULL[1] * math.exp(Price.PULL[2] * clamp(short, 0, 1)) end

local function pull(book, kind, a)
    local h = book.h
    local s
    if book.side.rec ~= nil then
        local own = kind == "care" and "bandages" or kind
        local was = h[own]
        h[own] = a + (book.store[kind] or 0)
        s = math.min(1, Give.SHORT[kind](book.side.rec, h, 0))
        h[own] = was
        if book.gh ~= nil then
            local g = Commons.short(book.side.gid, kind, book.now) * Commons.PRICE
            local before = book.gh[kind]
            book.gh[kind] = math.max(0, before + a - book.first[kind])
            local then_ = clamp(Commons.SHORT[kind](book.gh), 0, 1) * Commons.PRICE
            book.gh[kind] = before
            s = math.max(0, (s - g) / (1 - g))
            s = s + (1 - s) * then_
        end
        if kind ~= "care" then
            local day = kind == "food" and Pack.FOOD_DAY or Pack.WATER_DAY
            s = s * (0.4 + 0.6 * math.exp(-(a + (book.store[kind] or 0)) / day / Price.LASTS))
        end
    else
        local was = h[kind]
        h[kind] = a
        s = Commons.SHORT[kind](h)
        h[kind] = was
    end
    return Price.pull(s)
end
local function span(fn, a, b, step)
    if a == b then return 0 end
    local n = math.min(40, math.max(1, math.ceil(math.abs(b - a) / step))) * 2
    local h = (b - a) / n
    local sum = fn(a) + fn(b)
    for i = 1, n - 1 do sum = sum + fn(a + i * h) * (HN.mod(i, 2) == 1 and 4 or 2) end
    return sum * h / 3
end
local function roundsWorth(guns, n)
    if n <= 0 then return 0 end
    if guns <= 0 then return n * Price.BARTER end
    local most = guns * Commons.ROUNDS_ENOUGH * 5
    local function at(x) return math.max(Price.BARTER, Price.pull(math.exp(-(x / guns) / Commons.ROUNDS_ENOUGH))) end
    return span(at, 0, math.min(n, most), guns * 5) + math.max(0, n - most) * at(most)
end

local function perOf(book, role, key)
    local R = Price.ROLES[role] or Price.ROLES.stuff
    return R[1] == 0 and 1 or math.max(1, R[1] * book.heads), R[2], R[3]
end
local function listWorth(book, g)
    if g.bulk then
        local v, n = g.one or 0, g.n
        local bend = Price.BULK[2] / math.max(0.001, v)
        if g.role ~= "stuff" or g.junk then bend = math.min(bend, 10) end
        return v * (Price.BULK[3] * n + (1 - Price.BULK[3]) * bend * (1 - math.exp(-n / bend))) + math.min(n, g.asked or 0) * math.min(Price.ASKED[1], v * Price.ASKED[2])
    end
    local per, f, least = perOf(book, g.role, g.key)
    local sum = 0
    for i = 1, #g.v do
        local x = i <= per and 1 or math.max(least, f ^ (i - per))
        sum = sum + g.v[i] * x
        if g.asked ~= nil and i <= g.asked then sum = sum + math.min(Price.ASKED[1], g.v[i] * Price.ASKED[2]) end
    end
    return sum
end
local function goods(book, p)
    local g = book.goods[p.key]
    if g == nil then
        g = { role = p.role, key = p.key, v = {}, n = 0, had = 0, bulk = p.bulk, junk = p.bulk and (p.why == nil or Value.of(p.t).dc ~= "Material") or nil }
        if p.t ~= nil and not Price.ONE[p.role] and book.side.gid ~= nil then g.asked = Price.askedFor(book, p.t) end
        book.goods[p.key] = g
    end
    return g
end
local function insert(list, v)
    local at = #list + 1
    for i = 1, #list do if v > list[i] then at = i break end end
    table.insert(list, at, v)
end
local function remove(list, v)
    for i = 1, #list do if math.abs(list[i] - v) < 0.000001 then table.remove(list, i) return true end end
    return false
end
function Price.askedFor(book, t)
    if book.asks == nil then
        book.asks = {}
        local g = Group.get(book.side.gid)
        for _, a in pairs(g ~= nil and g.asks or {}) do
            for i = 1, #a.types do book.asks[a.types[i]] = (book.asks[a.types[i]] or 0) + a.n end
        end
    end
    return book.asks[t]
end

local function move(book, p, by, quiet)
    if p.kind ~= nil then
        local a = book.have[p.kind] or 0
        if by < 0 and a < p.a then a = p.a end
        local b = math.max(0, a + p.a * by)
        book.have[p.kind] = b
        if quiet then return 0 end
        local x = Price.UNIT[p.kind] * book.up[p.kind]
        return span(function(v) return pull(book, p.kind, v) end, a, b, p.kind == "care" and 0.5 or p.kind == "food" and 0.3 or 0.5) * x
    end
    if p.round ~= nil or p.gunFor ~= nil then
        local r = book.rounds[p.round or p.gunFor]
        if r == nil then
            r = { n = 0, guns = 0, had = 0 }
            book.rounds[p.round or p.gunFor] = r
        end
        if p.v ~= nil then r.v = p.v elseif r.v == nil then
            local i = Value.of(p.gunFor)
            r.v = i.v / (i.boxN or 1) * Value.today(p.gunFor, i, book.world) * Price.bend(i, p.gunFor, book.craft, book.list)
        end
        if by < 0 and p.round ~= nil and r.n < p.n then r.n = p.n end
        local was = quiet and 0 or roundsWorth(r.guns, r.n) * r.v
        if p.round ~= nil then r.n = math.max(0, r.n + p.n * by) else r.guns = math.max(0, r.guns + by) end
        return quiet and 0 or roundsWorth(r.guns, r.n) * r.v - was
    end
    local g = goods(book, p)
    if g.bulk then g.one = g.one or p.v end
    if by < 0 and g.bulk and g.n < (p.n or 1) then g.n = p.n or 1 end
    local was = quiet and 0 or listWorth(book, g)
    if g.bulk then g.n = g.n + (p.n or 1) * by
    elseif by > 0 then for _ = 1, p.n or 1 do insert(g.v, p.v) end
    else
        local gone = 0
        for _ = 1, p.n or 1 do if not remove(g.v, p.v) then gone = gone + p.v end end
        if gone > 0 then return -gone end
    end
    return quiet and 0 or listWorth(book, g) - was
end

function Price.petrol(book)
    if book.petrol == nil then book.petrol = HN.Fuel ~= nil and book.list ~= nil and HN.tryOnce("price.petrol", HN.Fuel.dear, book.list) or 1 end
    return book.petrol
end

function Price.book(who, now)
    local side = Price.side(who)
    local book = { side = side, now = now or Needs.now(), world = Value.world(), goods = {}, rounds = {}, have = { food = 0, water = 0, care = 0 } }
    book.list = people(side)
    book.heads = math.max(1, #book.list)
    book.craft = Price.crafts(side)
    for _, r in ipairs(book.list) do if r.hp ~= nil then book.hurt = true end end
    book.store = {}
    local w = book.world
    book.up = { food = (w.by.Food or 1) * (1 + Value.COLD_FOOD * w.cold), water = 0.9 + 0.7 * w.mains, care = w.by.Medical or 1 }
    local plain, cares, all = 0, 0, { food = 0, water = 0, care = 0 }
    local same = {}
    local function look(list, mine, by)
        for i = 1, #list do
            local e = list[i]
            if e.own == nil then
            if by ~= nil and Treat.isTool(e) then cares = cares + 1 end
            local key = (e.ok == nil and e.rw == nil and e.fl == nil and e.n == nil and not e.g and e.am == nil) and e.t .. "|" .. tostring(e.c) .. "|" .. tostring(e.u) or nil
            local out = key ~= nil and same[key] or nil
            if out == nil then
                out = {}
                pieces(book, e, out)
                if key ~= nil then same[key] = out end
            end
            for j = 1, #out do
                if out[j].kind == nil or mine then move(book, out[j], 1, true) end
                if out[j].kind ~= nil then
                    all[out[j].kind] = all[out[j].kind] + out[j].a
                    if by and out[j].kind ~= "food" then book.store[out[j].kind] = (book.store[out[j].kind] or 0) + out[j].a / book.heads end
                end
                plain = plain + (out[j].f or 0)
                if out[j].kind == "care" then cares = cares + 1 end
            end
            end
        end
    end
    for _, r in ipairs(book.list) do look(r.inv or {}, side.rec == nil or r == side.rec) end
    if side.gid ~= nil then
        local g = Group.get(side.gid) or {}
        look(g.stock or {}, side.rec == nil, side.rec ~= nil)
        look(g.real or {}, side.rec == nil, side.rec ~= nil)
    end
    local h = nil
    if side.gid ~= nil then
        h = {}
        for k, v in pairs(Commons.have(side.gid, book.now)) do h[k] = v end
        h.food, h.water, h.care = all.food + math.max(0, h.food - plain), math.max(all.water, h.water), all.care + math.max(0, h.care - cares)
    end
    if side.rec ~= nil then
        book.h, book.gh = Stock.have(side.rec), h
    else
        book.h = h
        for k in pairs(book.have) do book.have[k] = h[k] end
    end
    local more = Price.MORE * Pack.FOOD_DAY * (book.craft.hunt + book.craft.grow) * (side.rec ~= nil and 1 or book.heads)
    book.have.food = book.have.food + more
    for _, g in pairs(book.goods) do g.had = g.bulk and g.n or #g.v end
    for _, r in pairs(book.rounds) do r.had = r.n end
    book.first = { food = book.have.food, water = book.have.water, care = book.have.care }
    return book
end

function Price.total(book)
    local sum = 0
    for _, g in pairs(book.goods) do sum = sum + listWorth(book, g) end
    for _, r in pairs(book.rounds) do sum = sum + roundsWorth(r.guns, r.n) * (r.v or 0) end
    for kind, a in pairs(book.have) do sum = sum + span(function(v) return pull(book, kind, v) end, 0, a, 0.5) * Price.UNIT[kind] * book.up[kind] end
    return sum
end

function Price.copy(book)
    local out = {}
    for k, v in pairs(book) do out[k] = v end
    out.goods, out.rounds, out.have, out.h = {}, {}, {}, {}
    for k, g in pairs(book.goods) do
        local n = { role = g.role, key = g.key, asked = g.asked, v = {}, n = g.n, one = g.one, had = g.had, bulk = g.bulk, junk = g.junk }
        for i = 1, #g.v do n.v[i] = g.v[i] end
        out.goods[k] = n
    end
    for k, r in pairs(book.rounds) do out.rounds[k] = { n = r.n, guns = r.guns, v = r.v, had = r.had } end
    for k, v in pairs(book.have) do out.have[k] = v end
    for k, v in pairs(book.h) do out.h[k] = v end
    return out
end

function Price.put(book, e, by)
    if e.kid ~= nil and HN.CarTrade ~= nil then
        local v = HN.tryOnce("price.car", HN.CarTrade.value, book, e)
        if v ~= nil then return v, nil end
    end
    local out = {}
    pieces(book, e, out)
    local sum, most, best = 0, 0, nil
    for i = 1, #out do
        local p = out[i]
        local d = move(book, p, by)
        sum = sum + d
        if best == nil or math.abs(d) > most then
            most, best = math.abs(d), p
            p.d = math.abs(d)
            if p.kind ~= nil then p.enough = pull(book, p.kind, book.first[p.kind]) * book.up[p.kind] < 0.6
            elseif p.round ~= nil then
                local r = book.rounds[p.round]
                p.fits, p.enough = r.guns > 0, r.had >= r.guns * Commons.ROUNDS_ENOUGH
            elseif p.key ~= nil then
                local g = book.goods[p.key]
                p.enough = g ~= nil and g.had >= 1
            end
        end
    end
    return math.max(0, sum * by), best
end

function Price.why(p, up)
    if p == nil then return nil end
    local best, bv = nil, Price.TELL
    local function try(word, x)
        if x == nil or x <= 0 then return end
        local s = math.log(x) * (up and 1 or -1)
        if s > bv + 0.0001 or (best ~= nil and math.abs(s - bv) <= 0.0001 and word < best) then best, bv = word, s end
    end
    for word, x in pairs(p.why or {}) do try(word, x) end
    if p.kind ~= nil then
        local each = p.d / math.max(0.001, p.a * Price.UNIT[p.kind])
        if up or p.enough then try((up and "need" or "plenty") .. p.kind, each / 0.8) end
    elseif p.round ~= nil then
        local each = p.d / math.max(0.0001, p.n * p.v)
        if up then if p.fits then try("needrounds", each / 0.8) end elseif not p.fits then try("nofit", each / 0.8) elseif p.enough then try("plentyrounds", each / 0.8) end
    elseif p.v ~= nil and p.v > 0 then
        local x = p.d / (p.v * (p.n or 1))
        if x > 1.3 then try("asked", x) elseif x < 0.7 and p.enough then try("have", x) end
        if p.role == "arms" or p.role == "gun" or p.role == "bag" or p.role == "tool" then try(up and "good" or "junk", ((p.base or 1) / 1) ^ 0.45) elseif not up and (p.base or 1) < 0.1 then try("junk", 0.3) end
    end
    if best == "season" and not up then best = "summer" end
    return best
end

Price.SAMPLES = { food = "Base.TinnedBeans", water = "Base.WaterBottle", care = "Base.Bandage", medicine = "Base.Antibiotics", seeds = "Base.CarrotBagSeed2", tools = "Base.Hammer", coats = "Base.Jacket_Padded", light = "Base.Battery", weapons = "Base.BaseballBat", parts = "Base.EngineParts" }
Price.samples = {}
function Price.likes(rec)
    local book, best, bv = Price.book(rec), nil, 1.25
    local function try(word, t)
        local e = Price.samples[t]
        if e == nil then
            local item = instanceItem(t)
            e = item ~= nil and Carry.read(item) or false
            Price.samples[t] = e
        end
        if not e then return end
        local _, p = Price.put(Price.copy(book), e, 1)
        if p == nil then return end
        local i = Value.of(t)
        local plain = p.kind ~= nil and p.a * Price.UNIT[p.kind] or p.round ~= nil and p.n * p.v or i.v + (i.warm or 0)
        local x = p.d / math.max(0.0001, plain)
        if (p.kind ~= nil or p.round ~= nil) and (p.enough or x < 1.25) or i.warm ~= nil and (p.why.season or 1) <= 1 then return end
        if x > bv or best ~= nil and x == bv and word < best then best, bv = word, x end
    end
    for word, t in pairs(Price.SAMPLES) do try(word, t) end
    for at, r in pairs(book.rounds) do if r.guns > 0 then try("rounds", at) end end
    return best
end
function Price.forget() Price.samples = {} end
Price.KNOWN = 0.35
function Price.known(rec)
    local best, bv = nil, Price.KNOWN
    for craft, x in pairs(Price.crafts(Price.side(rec))) do
        if craft == "fight" then x = x * 0.8 end
        if x > bv or best ~= nil and x == bv and craft < best then best, bv = craft, x end
    end
    return best
end
Price.SCARCE = 1.3
function Price.scarce()
    local w = Value.world()
    local best, bv = nil, Price.SCARCE
    for _, x in ipairs({ { "warm", 1 + w.cold }, { "rounds", w.gone.Ammo or 1 }, { "medicine", (w.gone.Medical or 1) * 0.99 }, { "tins", w.gone.CannedFood or 1 }, { "light", 1 + Value.POWER * w.power }, { "water", 1 + Value.MAINS * w.mains * 0.98 } }) do
        if x[2] > bv then best, bv = x[1], x[2] end
    end
    return best
end

local function given(slot, now)
    local f = slot ~= nil and slot.fav or nil
    if f == nil then return 0 end
    return math.max(0, f.v - (now - f.at) / Price.FAVOUR_MIN * f.most)
end
function Price.favour(slot, trust, now)
    local most = Price.FAVOUR[1] + Price.FAVOUR[2] * math.max(0, trust)
    return math.max(0, most - given(slot, now)), most
end
local function favoured(slot, trust, short, now)
    local _, most = Price.favour(slot, trust, now)
    local v = given(slot, now) + short
    slot.fav = v > 0.001 and { v = math.min(v, most), at = now, most = most } or nil
end
function Price.want(loss, edge, trust, fear, slot, now)
    local v = loss * (1 + edge)
    if fear > trust and fear > 5 then v = v * (1 - math.min(0.5, fear / Trade.FEAR * 0.5)) end
    if v >= loss then return v, false end
    local even = loss - math.min(loss - v, (Price.favour(slot, trust, now)))
    if fear > trust and fear > 5 and v < even then return v, true end
    return even, false
end

Price.SAME = { tool = true, med = true, stuff = true, paper = true }
local function sort(p) return p.kind or p.round or Price.SAME[p.role] and p.key or p.role or "" end
function Price.weigh(r, rec, st, who, yours, theirs)
    local book = Price.book(rec)
    local got, gave = {}, {}
    local gain, loss, dear, cheap, liked = 0, 0, nil, nil, nil
    for i = 1, #yours do
        local v, p = Price.put(book, yours[i].e, 1)
        gain = gain + v
        if p ~= nil then
            got[sort(p)] = (got[sort(p)] or 0) + v
            p.e = yours[i].e
            if liked == nil or v > liked.all then liked = p p.all = v end
            local why = Price.why(p, false)
            if why ~= nil and (cheap == nil or v < cheap.all) then cheap = { p = p, why = why, all = v } end
        end
    end
    for i = 1, #theirs do
        local v, p = Price.put(book, theirs[i], -1)
        loss = loss + v
        if p ~= nil then
            gave[sort(p)] = (gave[sort(p)] or 0) + v
            p.e = theirs[i]
            local why = Price.why(p, true)
            if why ~= nil and (dear == nil or v > dear.all) then dear = { p = p, why = why, all = v } end
        end
    end
    if loss < Price.LEAST then loss = Price.LEAST end
    local now = Grudge.now()
    local trust, fear = Bond.trust(rec, who), Bond.fear(rec, who)
    local edge = clamp(Trade.EDGE - trust * Trade.TRUST, Trade.EDGE_LEAST, Trade.EDGE_MOST)
    r.alike = Trade.alike(got, gave)
    local rest = math.max(0, 1 - r.alike / loss)
    if edge > 0 then edge = edge * rest end
    local want, pushed = Price.want(loss, edge, trust, fear, rec.deals ~= nil and rec.deals[who] or nil, now)
    want = want * (1 + math.max(0, Grey.own(rec, st, "trade")) * 0.05 * rest)
    if Trade.worthHook ~= nil then want = HN.tryOnce("trade.worthHook", Trade.worthHook, rec, st, who, gain, want) or want end
    r.gain, r.loss, r.want = gain, loss, want
    if gain < want - Trade.HAIR then r.verdict = "short"
    elseif gain > want * Trade.RICH + Trade.RICH_OVER then r.verdict = "rich"
    else r.verdict = "fair" end
    r.forced = r.verdict == "fair" and pushed and gain < loss * Price.FORCED
    if r.verdict == "short" then
        local t = dear
        if t == nil or cheap ~= nil and gain < loss * 0.35 then t = cheap or dear end
        if t ~= nil then r.why, r.what = t.why, t.p.e.d end
    elseif liked ~= nil then
        local w = Price.why(liked, true)
        if w ~= nil then r.why, r.what = w, liked.e.d end
    end
    Price.last = r
    return r
end

local weigh = Trade.weigh
Trade.weigh = function(rec, st, who, yours, theirs)
    local r = weigh(rec, st, who, yours, theirs)
    if not Price.ON or r.verdict ~= "short" and r.verdict ~= "fair" and r.verdict ~= "rich" then return r end
    return HN.tryOnce("price.weigh", Price.weigh, r, rec, st, who, yours, theirs) or r
end
function Price.settled(rec, who, r)
    if rec.deals ~= nil and rec.deals[who] ~= nil and not r.forced then favoured(rec.deals[who], Bond.trust(rec, who), r.loss - r.gain, Grudge.now()) end
end
local seal = Trade.seal
Trade.seal = function(id, player, yours, theirs)
    local v, r = seal(id, player, yours, theirs)
    if v ~= nil and Price.ON and type(r) == "table" then
        HN.tryOnce("price.favour", Price.settled, Store.get(id), Grudge.key(player), r)
    end
    return v, r
end

local function theirsIs(gid, e)
    local g = Group.get(gid)
    if g == nil then return false end
    for _, list in ipairs({ g.stock or {}, g.real or {} }) do for i = 1, #list do if list[i] == e then return true end end end
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and Carry.best(r, function(x) return x == e and 1 or nil end) ~= nil then return true end
    end
    return false
end
function Price.of(who, e, now)
    local book = Price.book(who, now)
    local mine = false
    if type(who) == "string" then mine = theirsIs(who, e) else mine = Carry.best(who, function(x) return x == e and 1 or nil end) ~= nil end
    return Price.put(book, e, mine and -1 or 1)
end
local worth = Barter.worth
function Barter.worth(gid, e, kind, now)
    if Price.ON then
        local v = HN.tryOnce("price.of", Price.of, gid, e, now)
        if v ~= nil then return v end
    end
    return worth(gid, e, kind, now)
end

local function wants(gid, side, loss, now)
    local s = Group.standing(gid, side, now)
    local edge = clamp(Trade.EDGE - s.like * Trade.TRUST, Trade.EDGE_LEAST, Trade.EDGE_MOST)
    local g = Group.get(gid)
    return Price.want(loss, edge, s.like, s.fear, g ~= nil and g.mem ~= nil and g.mem[side] or nil, now)
end
local function stockOf(gid, kind, ammo, now)
    local list = {}
    for _, e in ipairs(Commons.of(gid) or {}) do
        if Commons.kind(e, ammo) == kind and (kind == "stuff" or Commons.amount(e, kind, now) > 0) then list[#list + 1] = e end
    end
    table.sort(list, function(x, y) return Commons.amount(x, kind, now) > Commons.amount(y, kind, now) end)
    return list
end
function Price.offer(a, b, cargo, ka, kw, now, room)
    if Barter.shut(b, a, now) or Barter.shut(a, b, now) then return nil, nil, false, "shut" end
    local ammo = {}
    for _, gid in ipairs({ a, b }) do
        local g = Group.get(gid)
        if g ~= nil then for k in pairs(Commons.ammoOf(g, Group.members(gid))) do ammo[k] = true end end
    end
    local stock = stockOf(b, kw, ammo, now)
    if #stock == 0 or Commons.short(b, kw, now) >= Envoy.ASK then return nil, nil, false, "none" end
    local bookA, bookB = Price.book(a, now), Price.book(b, now)
    local order, each, look = {}, {}, Price.copy(bookB)
    for i = 1, #cargo do
        order[i] = cargo[i]
        each[cargo[i]] = (Price.put(look, cargo[i], 1))
        Price.put(look, cargo[i], -1)
    end
    table.sort(order, function(x, y) return each[x] > each[y] end)
    local dear, why = false, nil
    for n = math.min(#order, Barter.MOST), 1, -1 do
        local A, B = Price.copy(bookA), Price.copy(bookB)
        local gainB, lossA = 0, 0
        for i = 1, n do
            gainB = gainB + (Price.put(B, order[i], 1))
            lossA = lossA + (Price.put(A, order[i], -1))
        end
        local get, lossB, gainA, forced, no = {}, 0, 0, false, {}
        local most = math.min(Barter.MOST, math.max(1, math.ceil(#stock / 2)))
        for i = 1, #stock do
            if #get >= most then break end
            if not no[stock[i].t] and (room == nil or room(stock[i], get)) then
                local cost, p = Price.put(B, stock[i], -1)
                local want, pushed = wants(b, a, lossB + cost, now)
                if want <= gainB then
                    lossB, forced = lossB + cost, pushed
                    gainA = gainA + (Price.put(A, stock[i], 1))
                    get[#get + 1] = stock[i]
                else
                    why = Price.why(p, true) or why
                    no[stock[i].t] = true
                    Price.put(B, stock[i], 1)
                end
            end
        end
        if #get > 0 then
            if gainA >= (wants(a, b, lossA, now)) then
                local give = {}
                for i = 1, n do give[i] = order[i] end
                Price.lastOffer = { gainB = gainB, lossB = lossB, gainA = gainA, lossA = lossA }
                return give, get, forced and gainB < lossB * Price.FORCED, nil
            end
            dear = true
        end
    end
    Price.lastOffer = { why = why }
    return nil, nil, false, dear and "dear" or "worth"
end
local offer = Barter.offer
function Barter.offer(a, b, cargo, ka, kw, now, room)
    if Price.ON and not HN.disabled["price.offer"] then
        local out = HN.tryOnce("price.offer", function() return { Price.offer(a, b, cargo, ka, kw, now, room) } end)
        if out ~= nil then
            Price.agreed = out[1] ~= nil and { a = a, b = b, o = Price.lastOffer } or nil
            return out[1], out[2], out[3], out[4]
        end
    end
    return offer(a, b, cargo, ka, kw, now, room)
end
local done = Barter.done
function Barter.done(a, b, ka, kw, give, get, forced, who, hosts, now)
    done(a, b, ka, kw, give, get, forced, who, hosts, now)
    local g = Price.agreed
    Price.agreed = nil
    if g == nil or g.a ~= a or g.b ~= b then return end
    HN.tryOnce("price.favour", function()
        favoured(Group.slot(a, b), Group.standing(a, b, now).like, g.o.lossA - g.o.gainA, now)
        if not forced then favoured(Group.slot(b, a), Group.standing(b, a, now).like, g.o.lossB - g.o.gainB, now) end
    end)
end

if Events ~= nil and Events.OnGameStart ~= nil then Events.OnGameStart.Add(Price.reset) end

return Price
